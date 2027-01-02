#pragma once

#include <QByteArray>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

// Safe, read-only, bounded extractors shared by content search (Phase 10.5)
// and extended Quick Look previews (Phase 12.3). Never mounts images, runs
// macros/scripts, or fetches external resources.
namespace DocPreview {

// Plain-text extraction for .docx, .odt, .pptx, .odp via bsdtar + QXmlStreamReader.
QString extractOfficeText(const QString &path, int maxBytes = 256 * 1024);

// Bounded PDF text extraction (first 10 pages) via pdftotext when installed.
QString extractPdfText(const QString &path, int maxBytes = 256 * 1024);

// Read-only disk image (.iso / .img) partition and volume summary.
QString extractDiskImageSummary(const QString &path);

// Safe pure-C++ TIFF/IFD JPEG preview extractor for RAW photos (.cr2/.nef/.arw/.dng/.rw2).
QByteArray extractRawPreviewJpeg(const QString &path, int maxJpegBytes = 20 * 1024 * 1024);

// Safe pure-C++ 3D mesh inspector (.stl, .obj, .gltf, .glb, .3mf).
// Returns {format, vertices, faces, boundsMin, boundsMax, summary, edges}
// where `edges` holds up to 400 normalized [-1,1] line segments for wireframe preview.
QVariantMap parseMeshSummary(const QString &path, int maxEdges = 400);

// Optional real audio waveform peak amplitudes (64 normalized values 0..1) via ffmpeg.
QVariantList extractAudioWaveform(const QString &path, int bins = 64);

// Optional video timeline scrub-thumbnails (data:image/jpeg;base64,... URLs) via ffmpeg.
QVariantList extractVideoThumbnails(const QString &path, int count = 4);

// Returns true for extensions handled by extractOfficeText().
bool isOfficeExtension(const QString &ext);
// Returns true for extensions handled by extractRawPreviewJpeg().
bool isRawExtension(const QString &ext);
// Returns true for extensions handled by parseMeshSummary().
bool isMeshExtension(const QString &ext);

} // namespace DocPreview
