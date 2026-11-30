#include <QApplication>
#include <QDBusMetaType>
#include <QPointer>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSocketNotifier>
#include <LayerShellQt/Window>
#include <csignal>
#include <cstdio>
#include <sys/socket.h>
#include <unistd.h>

#include "agentscan.h"
#include "assistant.h"
#include "battery.h"
#include "bridge.h"
#include "clipboard.h"
#include "dbusapi.h"
#include "filetray.h"
#include "focus.h"
#include "kwin.h"
#include "lyrics.h"
#include "mpris.h"
#include "notes.h"
#include "notifier.h"
#include "radios.h"
#include "settings.h"
#include "sysinfo.h"
#include "tray.h"
#include "volume.h"
#include "weather.h"
#include "windowhelper.h"

namespace {

constexpr auto kUsage = R"(usage: perch                    start the island
       perch toggle             open or close it
       perch open [TAB]         home, agents, ask, media, tools, focus, system, settings
       perch ask [TEXT...]      ask your assistant
       perch focus [MINUTES]    start a focus round
       perch hide | quit
       perch --version
)";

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

// Runs a command against the running island. Returns the exit code.
int remote(const QStringList &args)
{
    const QString cmd = args.value(0);
    const QString rest = args.mid(1).join(' ');
    bool ok = false;
    if (cmd == "toggle" || cmd == "hide" || cmd == "quit")
        ok = DbusApi::call(cmd);
    else if (cmd == "open")
        ok = DbusApi::call("open", {rest});
    else if (cmd == "ask")
        ok = DbusApi::call("ask", {rest});
    else if (cmd == "focus" && (rest.isEmpty() || rest.toInt() > 0))
        ok = DbusApi::call("focus", {rest.toInt()});
    else {
        std::fputs(kUsage, cmd == "--help" || cmd == "-h" ? stdout : stderr);
        return cmd == "--help" || cmd == "-h" ? 0 : 2;
    }
    if (!ok)
        std::fputs("perch: the island is not running\n", stderr);
    return ok ? 0 : 1;
}

QScreen *screenByName(const QString &name)
{
    for (auto *s : QGuiApplication::screens())
        if (s->name() == name)
            return s;
    return QGuiApplication::primaryScreen();
}

void setupLayer(QQuickWindow *win)
{
    auto *ls = LayerShellQt::Window::get(win);
    ls->setLayer(LayerShellQt::Window::LayerOverlay);
    ls->setAnchors(LayerShellQt::Window::AnchorTop);
    ls->setExclusiveZone(-1);
    ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
    ls->setActivateOnShow(false);
    ls->setScope("perch");
}

// Agent ids are lower case; most names only need a capital letter.
QString agentName(const QString &id)
{
    if (id == "opencode")
        return "OpenCode";
    return id.left(1).toUpper() + id.mid(1);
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
            return remote(core.arguments().mid(1));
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

    Settings settings;
    Bridge bridge;
    bridge.setAnswers(settings.on("answerHere"));
    SysInfo sysinfo;
    Mpris mpris;
    Lyrics lyrics;
    Volume volume;
    Weather weather;
    Battery battery;
    Radios radios;
    KWin kwin;
    AgentScan agentScan;
    Assistant assistant;
    Clipboard clipboard;
    FileTray fileTray;
    Notes notes;
    Focus focus;
    Notifier notifier;
    WindowHelper helper;

    QQmlApplicationEngine engine;
    auto *ctx = engine.rootContext();
    const std::initializer_list<std::pair<const char *, QObject *>> objects{
        {"settings", &settings}, {"bridge", &bridge},   {"sysinfo", &sysinfo},     {"mpris", &mpris},
        {"lyrics", &lyrics},     {"volume", &volume},   {"weather", &weather},     {"battery", &battery},
        {"radios", &radios},     {"cursor", &kwin},     {"agentScan", &agentScan}, {"assistant", &assistant},
        {"clipboard", &clipboard}, {"fileTray", &fileTray}, {"notes", &notes},     {"focusTimer", &focus},
        {"windowHelper", &helper},
    };
    for (const auto &[name, object] : objects)
        ctx->setContextProperty(name, object);
    ctx->setContextProperty("appVersion", PERCH_VERSION);

    // All texts of the interface, available everywhere as `i18n`.
    QQmlComponent stringsComponent(&engine, "Perch", "Strings");
    QObject *strings = stringsComponent.create();
    if (!strings) {
        qCritical().noquote() << stringsComponent.errorString();
        return 1;
    }
    strings->setParent(&engine);
    ctx->setContextProperty("i18n", strings);

    engine.loadFromModule("Perch", "Main");
    QPointer<QQuickWindow> win = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!win)
        return 1;
    helper.setWindow(win);
    kwin.setWindow(win);
    QMetaObject::invokeMethod(win, "updateShape");

    QObject::connect(&helper, &WindowHelper::keyboardRequested, &app, [&](bool on) {
        if (win && app.platformName() == "wayland")
            LayerShellQt::Window::get(win)->setKeyboardInteractivity(
                on ? LayerShellQt::Window::KeyboardInteractivityExclusive
                   : LayerShellQt::Window::KeyboardInteractivityOnDemand);
    });

    const bool wayland = app.platformName() == "wayland";
    auto show = [&] {
        if (auto *screen = screenByName(settings.text("screen")))
            win->setScreen(screen);
        if (wayland) {
            LayerShellQt::Window::get(win)->setScreen(win->screen());
            setupLayer(win);
        }
        win->show();
    };
    show();
    kwin.start();

    // ---- reactions to settings ----
    auto loadLyrics = [&] {
        if (settings.on("lyrics"))
            lyrics.load(mpris.title(), mpris.artist(), mpris.album(), mpris.lengthSec());
        else
            lyrics.clear();
    };
    auto guard = [&] { kwin.watchTitles(settings.on("focusGuard") && focus.phase() == "focus"); };
    QObject::connect(&settings, &QQmlPropertyMap::valueChanged, &app, [&](const QString &name) {
        if (name == "city")
            weather.refresh(settings.text("city"));
        else if (name == "answerHere")
            bridge.setAnswers(settings.on("answerHere"));
        else if (name == "clipboardHistory")
            clipboard.setEnabled(wayland && settings.on("clipboardHistory"));
        else if (name == "lyrics")
            loadLyrics();
        else if (name == "focusGuard")
            guard();
        else if (name == "screen" && win) {
            // A layer surface cannot move; it has to be created again.
            win->close();
            win->destroy();
            show();
        }
    });
    QObject::connect(&mpris, &Mpris::changed, &app, loadLyrics);
    QObject::connect(&focus, &Focus::changed, &app, guard);
    QObject::connect(&kwin, &KWin::titleChanged, &app,
                     [&](const QString &title) { focus.look(title, settings.text("focusWords")); });
    weather.refresh(settings.text("city"));
    clipboard.setEnabled(wayland && settings.on("clipboardHistory"));

    // ---- notifications ----
    QObject::connect(&bridge, &Bridge::attention, &app, [&](const QVariantMap &s) {
        const QString state = s["state"].toString();
        const bool waiting = state != "done";
        if (!settings.on(waiting ? "notifyWaiting" : "notifyDone"))
            return;
        QString title = agentName(s["agent"].toString());
        if (!s["project"].toString().isEmpty())
            title += " · " + s["project"].toString();
        QString body = waiting ? s["detail"].toString() : s["reply"].toString().simplified().left(160);
        if (body.isEmpty())
            body = state == "waiting" ? "Needs you" : state == "error" ? "Something went wrong" : "Done";
        notifier.send(SessionModel::keyOf(s), title, body, state == "waiting", settings.on("sound"));
    });
    QObject::connect(&bridge, &Bridge::changed, &app, [&] {
        for (const auto &r : bridge.sessions()->rows())
            if (r["state"].toString() == "thinking" || r["state"].toString() == "tool")
                notifier.close(SessionModel::keyOf(r));
    });
    QObject::connect(&focus, &Focus::finished, &app, [&](const QString &phase) {
        notifier.send("focus", phase == "focus" ? "Focus round finished" : "Break is over",
                      phase == "focus" ? "Time for a break." : "Ready for the next round?", false, settings.on("sound"));
    });
    QObject::connect(&battery, &Battery::low, &app, [&] {
        notifier.send("battery", "Battery low", QString("%1% left").arg(battery.percent()), true, settings.on("sound"));
    });

    // ---- remote control and tray ----
    auto openTab = [&](const QString &tab) { QMetaObject::invokeMethod(win, "openTab", Q_ARG(QVariant, tab)); };
    QObject::connect(&api, &DbusApi::toggleRequested, &app, [&] { QMetaObject::invokeMethod(win, "toggle"); });
    QObject::connect(&api, &DbusApi::openRequested, &app, openTab);
    QObject::connect(&api, &DbusApi::askRequested, &app,
                     [&](const QString &text) { QMetaObject::invokeMethod(win, "ask", Q_ARG(QVariant, text)); });
    QObject::connect(&api, &DbusApi::focusRequested, &app, [&](int minutes) {
        focus.startFocus(minutes > 0 ? minutes : settings.get<int>("focusMinutes"));
    });
    QObject::connect(&api, &DbusApi::quitRequested, &app, &QCoreApplication::quit);
    std::unique_ptr<Tray> tray;
    auto toggleHidden = [&] {
        const bool hidden = !win->property("userHidden").toBool();
        win->setProperty("userHidden", hidden);
        if (tray)
            tray->setHidden(hidden);
    };
    QObject::connect(&api, &DbusApi::hideRequested, &app, toggleHidden);
    if (QSystemTrayIcon::isSystemTrayAvailable() || wayland) {
        tray = std::make_unique<Tray>();
        QObject::connect(tray.get(), &Tray::toggleHidden, &app, toggleHidden);
        QObject::connect(tray.get(), &Tray::openTab, &app, openTab);
    }

    // For developers: `perch --grab DIR` saves a picture of every page and quits.
    if (argc > 2 && qstrcmp(argv[1], "--grab") == 0) {
        const QString dir = QString::fromLocal8Bit(argv[2]);
        QDir().mkpath(dir);
        auto *steps = new QTimer(&app);
        auto pages = std::make_shared<QStringList>(
            QStringList{"", "home", "agents", "ask", "media", "tools", "focus", "system", "settings"});
        QObject::connect(steps, &QTimer::timeout, &app, [&, pages, dir, shown = QString("-")]() mutable {
            if (shown != "-")
                win->grabWindow().save(dir + '/' + (shown.isEmpty() ? QString("closed") : shown) + ".png");
            if (pages->isEmpty())
                return app.quit();
            shown = pages->takeFirst();
            if (!shown.isEmpty())
                openTab(shown);
        });
        steps->start(1500);
    }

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
