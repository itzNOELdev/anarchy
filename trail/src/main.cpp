// trail: reads the Anarchy manual, in the desktop's theme.

#include <QDesktopServices>
#include <QGuiApplication>
#include <QIcon>
#include <QKeySequence>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>
#include <cstdio>

#include "backend.h"
#include "pictures.h"
#include "scroller.h"
#include "sidebuttons.h"
#include "theme.h"
#include "translator.h"

namespace {

const char version[] = "0.1.0";

// One window per user: a second launch hands the chapter it was asked for to
// the open one. The socket is in the runtime folder, which only this user can
// enter; without one, every launch is its own window.
QString instanceSocket() {
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    return runtime.isEmpty() ? QString() : runtime + "/trail.sock";
}

bool handToOpenWindow(const QString &target) {
    QLocalSocket socket;
    socket.connectToServer(instanceSocket());
    if (!socket.waitForConnected(500))
        return false;
    socket.write((target + "\n").toUtf8());
    socket.waitForBytesWritten(500);
    // Hyprland doesn't let a window raise itself, so this launch does it.
    QProcess::execute("hyprctl", {"-q", "dispatch", R"(hl.dsp.focus({ window = "class:^(trail)$" }))"});
    return true;
}

} // namespace

int main(int argc, char *argv[]) {
    const QString target = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QString();
    // Answered before there is an app, which can't start without a display.
    if (target == "--version") {
        std::printf("trail %s\n", version);
        return 0;
    }
    if (target.startsWith('-')) {
        const bool help = target == "--help" || target == "-h";
        std::fputs("Usage: trail [chapter[#heading] | words to search for]\n\n"
                   "Reads the Anarchy manual: trail hotkeys, trail themes, trail \"screen recording\"\n",
                   help ? stdout : stderr);
        return help ? 0 : 2;
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName("trail");
    app.setApplicationVersion(version);

    const bool look = qEnvironmentVariableIsSet("ANARCHY_LOOK_SCREENSHOT");
    if (!look && !instanceSocket().isEmpty() && handToOpenWindow(target))
        return 0;

    // Matches the window to trail.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("trail");
    app.setWindowIcon(QIcon::fromTheme("trail", QIcon(":/trail.svg")));

    QQuickStyle::setStyle("Material");

    // Supplies the English plural forms of counted strings.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;
    auto *pictures = new Pictures(&theme, Backend::defaultDirectory()); // the engine's once it is added

    qmlRegisterType<Scroller>("Trail", 1, 0, "Scroller");
    qmlRegisterType<MovingPicture>("Trail", 1, 0, "MovingPicture");
    QQmlApplicationEngine engine;
    engine.addImageProvider("manual", pictures);
    engine.rootContext()->setContextProperty("pictures", pictures);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (auto *window = qobject_cast<QWindow *>(engine.rootObjects().constFirst()))
        new SideButtons(window);
    if (!target.isEmpty())
        backend.open(target);
    QObject::connect(&backend, &Backend::outside, &QDesktopServices::openUrl);

    // Later launches arrive here, one line each: the chapter to show.
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!look && !instanceSocket().isEmpty()) {
        QLocalServer::removeServer(instanceSocket()); // nothing answered on it, so it is left over
        server.listen(instanceSocket());
    }
    QObject::connect(&server, &QLocalServer::newConnection, &server, [&server, &backend] {
        while (QLocalSocket *client = server.nextPendingConnection()) {
            auto read = [client, &backend] {
                while (client->canReadLine())
                    if (const QString wanted = QString::fromUtf8(client->readLine()).trimmed(); !wanted.isEmpty())
                        backend.open(wanted);
            };
            QObject::connect(client, &QLocalSocket::readyRead, client, read);
            QObject::connect(client, &QLocalSocket::disconnected, client, &QObject::deleteLater);
            read();
        }
    });

    // `anarchy agent look app` runs the app offscreen with these set, to see
    // the window without a display: size it to ANARCHY_LOOK_SIZE when given,
    // press the keys in ANARCHY_LOOK_KEYS through the window's Shortcuts,
    // save it once it has settled, and quit.
    if (const QString shot = qEnvironmentVariable("ANARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("ANARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("ANARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("ANARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("ANARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
