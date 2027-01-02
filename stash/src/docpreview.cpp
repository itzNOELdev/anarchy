#include "docpreview.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QXmlStreamReader>
#include <QtEndian>
#include <algorithm>
#include <cmath>
#include <limits>

namespace DocPreview {

namespace {

QByteArray runBounded(const QString &exe, const QStringList &args, int timeoutMs, int maxBytes) {
    if (exe.isEmpty())
        return {};
    QProcess proc;
    proc.start(exe, args);
    if (!proc.waitForStarted(1000))
        return {};
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        proc.waitForFinished(200);
        return {};
    }
    if (proc.exitStatus() != QProcess::NormalExit || proc.exitCode() != 0)
        return {};
    QByteArray out = proc.readAllStandardOutput();
    if (out.size() > maxBytes)
        out.truncate(maxBytes);
    return out;
}

QString xmlToPlainText(const QByteArray &xmlBytes, int maxChars) {
    QXmlStreamReader xml(xmlBytes);
    xml.setNamespaceProcessing(false);
    QString out;
    out.reserve(qMin(maxChars, xmlBytes.size() / 2));
    while (!xml.atEnd() && out.size() < maxChars) {
        const auto tok = xml.readNext();
        if (tok == QXmlStreamReader::Characters && !xml.isWhitespace()) {
            const QString t = xml.text().toString();
            if (!t.isEmpty()) {
                out.append(t);
                out.append(QLatin1Char(' '));
            }
        } else if (tok == QXmlStreamReader::EndElement) {
            const QStringView name = xml.name();
            if (name == QLatin1String("p") || name == QLatin1String("tr") || name == QLatin1String("h")) {
                if (!out.endsWith(QLatin1Char('\n')))
                    out.append(QLatin1Char('\n'));
            }
        }
    }
    return out.trimmed();
}

quint16 readU16(const uchar *p, bool le) {
    return le ? qFromLittleEndian<quint16>(p) : qFromBigEndian<quint16>(p);
}

quint32 readU32(const uchar *p, bool le) {
    return le ? qFromLittleEndian<quint32>(p) : qFromBigEndian<quint32>(p);
}

void scanTiffIfd(QFile &f, quint32 ifdOffset, bool le, int depth,
                 quint32 &bestOff, quint32 &bestLen) {
    if (depth > 4 || ifdOffset < 8 || ifdOffset > quint32(f.size()) - 2)
        return;
    if (!f.seek(ifdOffset))
        return;
    uchar cntBuf[2];
    if (f.read(reinterpret_cast<char *>(cntBuf), 2) != 2)
        return;
    const quint16 count = readU16(cntBuf, le);
    if (count == 0 || count > 256)
        return;
    const QByteArray entries = f.read(qint64(count) * 12);
    if (entries.size() < qint64(count) * 12)
        return;

    quint32 jpegOff = 0, jpegLen = 0;
    QList<quint32> subIfds;
    for (quint16 i = 0; i < count; ++i) {
        const uchar *e = reinterpret_cast<const uchar *>(entries.constData()) + i * 12;
        const quint16 tag = readU16(e, le);
        const quint32 cnt = readU32(e + 4, le);
        const quint32 val = readU32(e + 8, le);
        if (tag == 0x0201) jpegOff = val;           // JPEGInterchangeFormat
        else if (tag == 0x0202) jpegLen = val;      // JPEGInterchangeFormatLength
        else if (tag == 0x014A && cnt == 1) subIfds.append(val); // SubIFDs
    }
    if (jpegOff > 0 && jpegLen > bestLen && qint64(jpegOff) + qint64(jpegLen) <= f.size()) {
        bestOff = jpegOff;
        bestLen = jpegLen;
    }
    for (quint32 sub : subIfds)
        scanTiffIfd(f, sub, le, depth + 1, bestOff, bestLen);
}

struct Vec3 { float x = 0, y = 0, z = 0; };

QVariantMap finalizeMesh(const QString &format, int vertices, int faces,
                         const Vec3 &mn, const Vec3 &mx,
                         const QVector<QPair<Vec3, Vec3>> &rawEdges, int maxEdges) {
    QVariantMap out{
        {QStringLiteral("format"), format},
        {QStringLiteral("vertices"), vertices},
        {QStringLiteral("faces"), faces},
    };
    const bool validBounds = (mn.x <= mx.x && mn.y <= mx.y && mn.z <= mx.z);
    if (validBounds) {
        out.insert(QStringLiteral("boundsMin"), QStringLiteral("%1, %2, %3").arg(mn.x, 0, 'f', 2).arg(mn.y, 0, 'f', 2).arg(mn.z, 0, 'f', 2));
        out.insert(QStringLiteral("boundsMax"), QStringLiteral("%1, %2, %3").arg(mx.x, 0, 'f', 2).arg(mx.y, 0, 'f', 2).arg(mx.z, 0, 'f', 2));
    }
    out.insert(QStringLiteral("summary"),
               QObject::tr("%1 · %2 vertices · %3 faces").arg(format).arg(vertices).arg(faces));

    QVariantList edges;
    if (validBounds && !rawEdges.isEmpty()) {
        const float cx = (mn.x + mx.x) * 0.5f;
        const float cy = (mn.y + mx.y) * 0.5f;
        const float cz = (mn.z + mx.z) * 0.5f;
        const float span = qMax(qMax(mx.x - mn.x, mx.y - mn.y), mx.z - mn.z);
        const float scale = span > 1e-6f ? (2.0f / span) : 1.0f;
        const int step = qMax(1, int(rawEdges.size()) / qMax(1, maxEdges));
        for (int i = 0; i < rawEdges.size() && edges.size() < maxEdges; i += step) {
            const auto &e = rawEdges.at(i);
            edges.append(QVariant(QVariantList{
                (e.first.x - cx) * scale, (e.first.y - cy) * scale, (e.first.z - cz) * scale,
                (e.second.x - cx) * scale, (e.second.y - cy) * scale, (e.second.z - cz) * scale,
            }));
        }
    }
    out.insert(QStringLiteral("edges"), edges);
    return out;
}

} // namespace

bool isOfficeExtension(const QString &ext) {
    const QString e = ext.toLower();
    return e == QLatin1String("docx") || e == QLatin1String("odt")
           || e == QLatin1String("pptx") || e == QLatin1String("odp")
           || e == QLatin1String("xlsx") || e == QLatin1String("ods");
}

bool isRawExtension(const QString &ext) {
    const QString e = ext.toLower();
    return e == QLatin1String("cr2") || e == QLatin1String("nef")
           || e == QLatin1String("arw") || e == QLatin1String("dng")
           || e == QLatin1String("rw2") || e == QLatin1String("pef");
}

bool isMeshExtension(const QString &ext) {
    const QString e = ext.toLower();
    return e == QLatin1String("stl") || e == QLatin1String("obj")
           || e == QLatin1String("gltf") || e == QLatin1String("glb")
           || e == QLatin1String("3mf");
}

QString extractOfficeText(const QString &path, int maxBytes) {
    const QString ext = QFileInfo(path).suffix().toLower();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty() || !QFileInfo(path).isFile())
        return {};
    QString member;
    if (ext == QLatin1String("docx")) member = QStringLiteral("word/document.xml");
    else if (ext == QLatin1String("odt") || ext == QLatin1String("odp") || ext == QLatin1String("ods"))
        member = QStringLiteral("content.xml");
    else if (ext == QLatin1String("pptx")) member = QStringLiteral("ppt/slides/slide1.xml");
    else if (ext == QLatin1String("xlsx")) member = QStringLiteral("xl/sharedStrings.xml");
    else return {};
    const QByteArray xml = runBounded(bsdtar, {QStringLiteral("-xOf"), path, member}, 2000, maxBytes * 2);
    if (xml.isEmpty())
        return {};
    return xmlToPlainText(xml, maxBytes);
}

QString extractPdfText(const QString &path, int maxBytes) {
    const QString exe = QStandardPaths::findExecutable(QStringLiteral("pdftotext"));
    if (exe.isEmpty() || !QFileInfo(path).isFile())
        return {};
    const QByteArray out = runBounded(exe, {QStringLiteral("-l"), QStringLiteral("10"), QStringLiteral("-nopgbrk"),
                                            QStringLiteral("--"), path, QStringLiteral("-")}, 2000, maxBytes);
    return QString::fromUtf8(out).trimmed();
}

QString extractDiskImageSummary(const QString &path) {
    if (!QFileInfo(path).isFile())
        return {};
    QStringList sections;
    const QString isoinfo = QStandardPaths::findExecutable(QStringLiteral("isoinfo"));
    if (!isoinfo.isEmpty() && path.endsWith(QLatin1String(".iso"), Qt::CaseInsensitive)) {
        const QByteArray out = runBounded(isoinfo, {QStringLiteral("-d"), QStringLiteral("-i"), path}, 2000, 16384);
        if (!out.isEmpty())
            sections << QObject::tr("ISO Volume Header:\n%1").arg(QString::fromUtf8(out).trimmed());
    }
    const QString sfdisk = QStandardPaths::findExecutable(QStringLiteral("sfdisk"));
    if (!sfdisk.isEmpty()) {
        const QByteArray out = runBounded(sfdisk, {QStringLiteral("-d"), QStringLiteral("--"), path}, 2000, 16384);
        if (!out.isEmpty())
            sections << QObject::tr("Partition Table:\n%1").arg(QString::fromUtf8(out).trimmed());
    }
    if (sections.isEmpty()) {
        const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
        if (!bsdtar.isEmpty()) {
            const QByteArray out = runBounded(bsdtar, {QStringLiteral("-tvf"), path}, 2000, 16384);
            if (!out.isEmpty())
                sections << QObject::tr("Image Entries:\n%1").arg(QString::fromUtf8(out).trimmed());
        }
    }
    return sections.join(QStringLiteral("\n\n"));
}

QByteArray extractRawPreviewJpeg(const QString &path, int maxJpegBytes) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() < 16)
        return {};
    uchar hdr[8];
    if (f.read(reinterpret_cast<char *>(hdr), 8) != 8)
        return {};
    bool le = false;
    if (hdr[0] == 'I' && hdr[1] == 'I') le = true;
    else if (hdr[0] == 'M' && hdr[1] == 'M') le = false;
    else return {};
    const quint16 magic = readU16(hdr + 2, le);
    if (magic != 42)
        return {};
    const quint32 firstIfd = readU32(hdr + 4, le);
    quint32 bestOff = 0, bestLen = 0;
    scanTiffIfd(f, firstIfd, le, 0, bestOff, bestLen);
    if (bestOff == 0 || bestLen < 4 || bestLen > quint32(maxJpegBytes))
        return {};
    if (!f.seek(bestOff))
        return {};
    const QByteArray jpeg = f.read(bestLen);
    if (jpeg.size() >= 2 && uchar(jpeg[0]) == 0xFF && uchar(jpeg[1]) == 0xD8)
        return jpeg;
    return {};
}

QVariantMap parseMeshSummary(const QString &path, int maxEdges) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QString ext = QFileInfo(path).suffix().toLower();
    Vec3 mn{std::numeric_limits<float>::max(), std::numeric_limits<float>::max(), std::numeric_limits<float>::max()};
    Vec3 mx{-std::numeric_limits<float>::max(), -std::numeric_limits<float>::max(), -std::numeric_limits<float>::max()};
    auto expand = [&](const Vec3 &v) {
        mn.x = qMin(mn.x, v.x); mn.y = qMin(mn.y, v.y); mn.z = qMin(mn.z, v.z);
        mx.x = qMax(mx.x, v.x); mx.y = qMax(mx.y, v.y); mx.z = qMax(mx.z, v.z);
    };

    if (ext == QLatin1String("stl")) {
        const QByteArray header = f.read(84);
        if (header.size() == 84) {
            const quint32 triCount = qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(header.constData() + 80));
            const qint64 expectedSize = 84LL + qint64(triCount) * 50LL;
            if (triCount > 0 && triCount <= 2000000 && expectedSize == f.size()) {
                // Binary STL
                QVector<QPair<Vec3, Vec3>> edges;
                const quint32 sampleMax = qMin<quint32>(triCount, 20000);
                const quint32 stride = qMax<quint32>(1, triCount / qMax<quint32>(1, sampleMax));
                for (quint32 i = 0; i < triCount; i += stride) {
                    if (!f.seek(84LL + qint64(i) * 50LL + 12LL))
                        break;
                    uchar vb[36];
                    if (f.read(reinterpret_cast<char *>(vb), 36) != 36)
                        break;
                    Vec3 v[3];
                    for (int k = 0; k < 3; ++k) {
                        v[k].x = qFromLittleEndian<float>(vb + k * 12 + 0);
                        v[k].y = qFromLittleEndian<float>(vb + k * 12 + 4);
                        v[k].z = qFromLittleEndian<float>(vb + k * 12 + 8);
                        expand(v[k]);
                    }
                    if (edges.size() < maxEdges * 4) {
                        edges.append({v[0], v[1]});
                        edges.append({v[1], v[2]});
                    }
                }
                return finalizeMesh(QStringLiteral("STL (binary)"), int(triCount) * 3, int(triCount), mn, mx, edges, maxEdges);
            }
        }
        // ASCII STL fallback
        f.seek(0);
        const QByteArray body = f.read(4 * 1024 * 1024);
        QVector<Vec3> verts;
        QVector<QPair<Vec3, Vec3>> edges;
        int faces = 0;
        const QList<QByteArray> lines = body.split('\n');
        for (const QByteArray &rawLine : lines) {
            const QByteArray line = rawLine.trimmed();
            if (line.startsWith("facet")) {
                ++faces;
            } else if (line.startsWith("vertex ")) {
                const QList<QByteArray> parts = line.simplified().split(' ');
                if (parts.size() >= 4) {
                    Vec3 v{parts[1].toFloat(), parts[2].toFloat(), parts[3].toFloat()};
                    expand(v);
                    verts.append(v);
                    if (verts.size() == 3) {
                        if (edges.size() < maxEdges * 4) {
                            edges.append({verts[0], verts[1]});
                            edges.append({verts[1], verts[2]});
                        }
                        verts.clear();
                    }
                }
            }
        }
        return finalizeMesh(QStringLiteral("STL (ASCII)"), faces * 3, faces, mn, mx, edges, maxEdges);
    }

    if (ext == QLatin1String("obj")) {
        const QByteArray body = f.read(4 * 1024 * 1024);
        QVector<Vec3> verts;
        QVector<QPair<Vec3, Vec3>> edges;
        int faces = 0;
        for (const QByteArray &rawLine : body.split('\n')) {
            const QByteArray line = rawLine.trimmed();
            if (line.startsWith("v ")) {
                const QList<QByteArray> p = line.simplified().split(' ');
                if (p.size() >= 4) {
                    Vec3 v{p[1].toFloat(), p[2].toFloat(), p[3].toFloat()};
                    expand(v);
                    verts.append(v);
                }
            } else if (line.startsWith("f ")) {
                ++faces;
                const QList<QByteArray> p = line.simplified().split(' ');
                if (p.size() >= 4 && edges.size() < maxEdges * 4) {
                    auto idxOf = [&](const QByteArray &tok) -> int {
                        const int i = tok.split('/').first().toInt();
                        return i > 0 ? i - 1 : (i < 0 ? verts.size() + i : -1);
                    };
                    const int i0 = idxOf(p[1]), i1 = idxOf(p[2]), i2 = idxOf(p[3]);
                    if (i0 >= 0 && i0 < verts.size() && i1 >= 0 && i1 < verts.size())
                        edges.append({verts[i0], verts[i1]});
                    if (i1 >= 0 && i1 < verts.size() && i2 >= 0 && i2 < verts.size())
                        edges.append({verts[i1], verts[i2]});
                }
            }
        }
        return finalizeMesh(QStringLiteral("OBJ"), int(verts.size()), faces, mn, mx, edges, maxEdges);
    }

    if (ext == QLatin1String("gltf") || ext == QLatin1String("glb")) {
        QByteArray jsonBytes;
        if (ext == QLatin1String("glb")) {
            const QByteArray h = f.read(20);
            if (h.size() < 20 || h.left(4) != "glTF")
                return {};
            const quint32 chunkLen = qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(h.constData() + 12));
            if (chunkLen <= 2 * 1024 * 1024)
                jsonBytes = f.read(chunkLen);
        } else {
            jsonBytes = f.read(2 * 1024 * 1024);
        }
        const QJsonObject obj = QJsonDocument::fromJson(jsonBytes).object();
        const int meshes = obj.value(QStringLiteral("meshes")).toArray().size();
        const int nodes = obj.value(QStringLiteral("nodes")).toArray().size();
        const int mats = obj.value(QStringLiteral("materials")).toArray().size();
        return {
            {QStringLiteral("format"), ext.toUpper()},
            {QStringLiteral("meshes"), meshes},
            {QStringLiteral("nodes"), nodes},
            {QStringLiteral("materials"), mats},
            {QStringLiteral("summary"), QObject::tr("%1 · %2 meshes · %3 nodes · %4 materials").arg(ext.toUpper()).arg(meshes).arg(nodes).arg(mats)},
            {QStringLiteral("edges"), QVariantList{}},
        };
    }

    if (ext == QLatin1String("3mf")) {
        const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
        const QByteArray xml = bsdtar.isEmpty() ? QByteArray{} : runBounded(bsdtar, {QStringLiteral("-xOf"), path, QStringLiteral("3D/3dmodel.model")}, 2000, 1024 * 1024);
        int verts = 0, tris = 0;
        QXmlStreamReader xr(xml);
        while (!xr.atEnd()) {
            if (xr.readNext() == QXmlStreamReader::StartElement) {
                if (xr.name() == QLatin1String("vertex")) ++verts;
                else if (xr.name() == QLatin1String("triangle")) ++tris;
            }
        }
        return {
            {QStringLiteral("format"), QStringLiteral("3MF")},
            {QStringLiteral("vertices"), verts},
            {QStringLiteral("faces"), tris},
            {QStringLiteral("summary"), QObject::tr("3MF · %1 vertices · %2 faces").arg(verts).arg(tris)},
            {QStringLiteral("edges"), QVariantList{}},
        };
    }
    return {};
}

QVariantList extractAudioWaveform(const QString &path, int bins) {
    const QString ffmpeg = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    if (ffmpeg.isEmpty() || bins <= 0 || !QFileInfo(path).isFile())
        return {};
    const QByteArray pcm = runBounded(ffmpeg, {
        QStringLiteral("-nostdin"), QStringLiteral("-hide_banner"), QStringLiteral("-loglevel"), QStringLiteral("error"),
        QStringLiteral("-t"), QStringLiteral("120"), QStringLiteral("-i"), path,
        QStringLiteral("-ac"), QStringLiteral("1"), QStringLiteral("-ar"), QStringLiteral("400"),
        QStringLiteral("-f"), QStringLiteral("s16le"), QStringLiteral("-")
    }, 2500, 512 * 1024);
    const int sampleCount = int(pcm.size() / 2);
    if (sampleCount < bins)
        return {};
    const auto *samples = reinterpret_cast<const qint16 *>(pcm.constData());
    const int perBin = qMax(1, sampleCount / bins);
    QVector<float> peaks(bins, 0.0f);
    float maxPeak = 1.0f;
    for (int b = 0; b < bins; ++b) {
        const int start = b * perBin;
        const int end = qMin(sampleCount, start + perBin);
        float p = 0.0f;
        for (int i = start; i < end; ++i)
            p = qMax(p, float(std::abs(int(samples[i]))));
        peaks[b] = p;
        maxPeak = qMax(maxPeak, p);
    }
    QVariantList out;
    out.reserve(bins);
    for (float p : peaks)
        out.append(double(p / maxPeak));
    return out;
}

QVariantList extractVideoThumbnails(const QString &path, int count) {
    QVariantList out;
    const QString ffmpeg = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    const QString ffprobe = QStandardPaths::findExecutable(QStringLiteral("ffprobe"));
    if (ffmpeg.isEmpty() || ffprobe.isEmpty() || count <= 0 || !QFileInfo(path).isFile())
        return out;
    const QByteArray durBytes = runBounded(ffprobe, {
        QStringLiteral("-v"), QStringLiteral("error"),
        QStringLiteral("-show_entries"), QStringLiteral("format=duration"),
        QStringLiteral("-of"), QStringLiteral("default=noprint_wrappers=1:nokey=1"),
        path
    }, 1500, 64);
    bool ok = false;
    const double duration = QString::fromUtf8(durBytes).trimmed().toDouble(&ok);
    if (!ok || duration <= 0.1)
        return out;
    for (int i = 0; i < count; ++i) {
        const double ts = duration * (double(i) + 0.5) / double(count);
        const QByteArray jpg = runBounded(ffmpeg, {
            QStringLiteral("-nostdin"), QStringLiteral("-hide_banner"), QStringLiteral("-loglevel"), QStringLiteral("error"),
            QStringLiteral("-ss"), QString::number(ts, 'f', 2),
            QStringLiteral("-i"), path,
            QStringLiteral("-frames:v"), QStringLiteral("1"),
            QStringLiteral("-vf"), QStringLiteral("scale=160:-1"),
            QStringLiteral("-f"), QStringLiteral("image2pipe"),
            QStringLiteral("-vcodec"), QStringLiteral("mjpeg"),
            QStringLiteral("-")
        }, 2000, 64 * 1024);
        if (jpg.size() >= 4 && uchar(jpg[0]) == 0xFF && uchar(jpg[1]) == 0xD8) {
            out.append(QVariantMap{
                {QStringLiteral("time"), ts},
                {QStringLiteral("src"), QStringLiteral("data:image/jpeg;base64,") + QString::fromLatin1(jpg.toBase64())},
            });
        }
    }
    return out;
}

} // namespace DocPreview
