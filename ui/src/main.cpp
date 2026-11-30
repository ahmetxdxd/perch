#include <QApplication>
#include <QDBusMetaType>
#include <QProcess>
#include <QSocketNotifier>
#include <csignal>
#include <sys/socket.h>
#include <unistd.h>

#include "app.h"
#include "cli.h"

namespace {

int signalFd[2];

// Quits cleanly on SIGTERM and SIGINT, so that the KWin scripts are removed.
void installSignalHandlers(QObject *parent)
{
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, signalFd) != 0)
        return;
    auto *notifier = new QSocketNotifier(signalFd[1], QSocketNotifier::Read, parent);
    QObject::connect(notifier, &QSocketNotifier::activated, qApp, &QCoreApplication::quit);
    auto handler = [](int) {
        const char c = 1;
        [[maybe_unused]] auto n = ::write(signalFd[0], &c, 1);
    };
    std::signal(SIGTERM, handler);
    std::signal(SIGINT, handler);
}

} // namespace

int main(int argc, char *argv[])
{
    // Arguments are handled before anything needs a display.
    if (argc > 1) {
        const QString first = QString::fromLocal8Bit(argv[1]);
        if (first == "--version") {
            std::puts("perch " PERCH_VERSION);
            return 0;
        }
        if (first != "--grab") {
            QCoreApplication core(argc, argv);
            return Cli::remote(core.arguments().mid(1));
        }
    }

    QApplication app(argc, argv);
    app.setApplicationName("perch");
    app.setApplicationDisplayName("Perch");
    app.setApplicationVersion(PERCH_VERSION);
    app.setDesktopFileName("perch");
    app.setQuitOnLastWindowClosed(false);
    app.setWindowIcon(QIcon::fromTheme("perch", Tray::icon()));
    qDBusRegisterMetaType<Radios::Interfaces>();
    qDBusRegisterMetaType<Radios::Objects>();

    DbusApi api;
    if (!api.start()) {
        DbusApi::call("open", {QString()});
        return 0;
    }

    App island(api);
    if (!island.start())
        return 1;
    if (argc > 2 && qstrcmp(argv[1], "--grab") == 0)
        island.grab(QString::fromLocal8Bit(argv[2]));

    installSignalHandlers(&app);
    const int code = app.exec();
    if (app.property("restart").toBool()) {
        // systemd would end a program started from here; it restarts us itself.
        if (qEnvironmentVariableIsSet("INVOCATION_ID"))
            return 75;
        // Give up the name first, or the new island would hand over to this one.
        QDBusConnection::sessionBus().unregisterService(DbusApi::kService);
        QProcess::startDetached(QCoreApplication::applicationFilePath(), {});
    }
    return code;
}
