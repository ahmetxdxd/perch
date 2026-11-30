#include <QApplication>
#include <QDBusMetaType>
#include <QDesktopServices>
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

#include "actions.h"
#include "agentscan.h"
#include "assistant.h"
#include "battery.h"
#include "bridge.h"
#include "calendar.h"
#include "clipboard.h"
#include "cover.h"
#include "dbusapi.h"
#include "filetray.h"
#include "focus.h"
#include "google.h"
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
       perch open [TAB]         home, agents, ask, media, calendar, tools, focus,
                                system, settings
       perch ask [TEXT...]      ask your assistant
       perch focus [MINUTES]    start a focus round
       perch run ACTION [FILE...]   start one of your actions
       perch drop FILE...       put files into the tray
       perch event LINE...      add an event for today, like: Dentist 15:00-16:00
       perch say TEXT...        show a text for a moment
       perch settings           open the settings window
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

QStringList absolute(QStringList files)
{
    for (auto &f : files)
        f = QFileInfo(f).absoluteFilePath();
    return files;
}

// Runs a command against the running island. Returns the exit code.
int remote(const QStringList &args)
{
    const QString cmd = args.value(0);
    const QString rest = args.mid(1).join(' ');
    bool ok = false;
    if (cmd == "toggle" || cmd == "settings" || cmd == "hide" || cmd == "quit")
        ok = DbusApi::call(cmd);
    else if (cmd == "open")
        ok = DbusApi::call("open", {rest});
    else if (cmd == "ask")
        ok = DbusApi::call("ask", {rest});
    else if (cmd == "focus" && (rest.isEmpty() || rest.toInt() > 0))
        ok = DbusApi::call("focus", {rest.toInt()});
    else if (cmd == "run" && args.size() > 1)
        ok = DbusApi::call("run", {args[1], absolute(args.mid(2))});
    else if (cmd == "drop" && args.size() > 1)
        ok = DbusApi::call("drop", {absolute(args.mid(1))});
    else if (cmd == "event" && !rest.isEmpty())
        ok = DbusApi::call("addEvent", {rest});
    else if (cmd == "say" && !rest.isEmpty())
        ok = DbusApi::call("say", {rest});
    else {
        std::fputs(kUsage, cmd == "--help" || cmd == "-h" ? stdout : stderr);
        return cmd == "--help" || cmd == "-h" ? 0 : 2;
    }
    if (!ok)
        std::fputs(cmd == "run" ? "perch: no such action, or the island is not running\n"
                                : "perch: the island is not running\n", stderr);
    return ok ? 0 : 1;
}

QScreen *screenByName(const QString &name)
{
    for (auto *s : QGuiApplication::screens())
        if (s->name() == name)
            return s;
    return QGuiApplication::primaryScreen();
}

void setupLayer(QQuickWindow *win, const QString &position)
{
    auto *ls = LayerShellQt::Window::get(win);
    ls->setLayer(LayerShellQt::Window::LayerOverlay);
    LayerShellQt::Window::Anchors anchors = LayerShellQt::Window::AnchorTop;
    if (position == "left")
        anchors |= LayerShellQt::Window::AnchorLeft;
    else if (position == "right")
        anchors |= LayerShellQt::Window::AnchorRight;
    ls->setAnchors(anchors);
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
    Cover cover;
    Calendar calendar;
    Google google;
    Actions actions;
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
        {"windowHelper", &helper}, {"cover", &cover},       {"calendar", &calendar},
        {"google", &google},     {"actions", &actions},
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
            setupLayer(win, settings.text("position"));
        }
        win->show();
    };
    show();
    kwin.start();

    // ---- reactions to settings ----
    auto loadLyrics = [&] {
        if (settings.on("lyrics"))
            lyrics.load({mpris.title(), mpris.artist(), mpris.album(), mpris.trackUrl(), mpris.trackText(), mpris.lengthSec()});
        else
            lyrics.clear();
        cover.load(mpris.artUrl());
    };
    // The correction of a song's timing is remembered.
    QObject::connect(&lyrics, &Lyrics::changed, &app, [&, song = QString()]() mutable {
        mpris.setFine(lyrics.status() == "ok");
        if (song == lyrics.song())
            return;
        song = lyrics.song();
        lyrics.setOffset(settings.value("lyricsOffsets").toMap().value(song).toDouble());
    });
    QObject::connect(&lyrics, &Lyrics::offsetChanged, &app, [&] {
        const double stored = settings.value("lyricsOffsets").toMap().value(lyrics.song()).toDouble();
        if (!lyrics.song().isEmpty() && (lyrics.status() == "ok") && !qFuzzyCompare(stored + 100, lyrics.offset() + 100))
            settings.setEntry("lyricsOffsets", lyrics.song(), qFuzzyIsNull(lyrics.offset()) ? QString() : QString::number(lyrics.offset()));
    });
    kwin.setPosition(settings.text("position"));
    calendar.setOwnColor(settings.text("calOwnColor"));
    calendar.setReminder(settings.on("calRemind"), settings.get<int>("calMinutes"));
    calendar.setSources(settings.get<QStringList>("calSources"));
    calendar.setTarget(settings.text("calTarget"));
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
        else if (name == "calSources")
            calendar.setSources(settings.get<QStringList>("calSources"));
        else if (name == "calTarget")
            calendar.setTarget(settings.text("calTarget"));
        else if (name == "calOwnColor")
            calendar.setOwnColor(settings.text("calOwnColor"));
        else if (name == "calRemind" || name == "calMinutes")
            calendar.setReminder(settings.on("calRemind"), settings.get<int>("calMinutes"));
        else if ((name == "screen" || name == "position") && win) {
            kwin.setPosition(settings.text("position"));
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

    // ---- Google calendar ----
    QObject::connect(&google, &Google::browserWanted, &app, [](const QUrl &url) { QDesktopServices::openUrl(url); });
    QObject::connect(&google, &Google::eventsChanged, &calendar, &Calendar::setRemote);
    QObject::connect(&calendar, &Calendar::addWanted, &google,
                     [&](const QString &target, const QString &line, const QString &day, const QString &repeat) {
                         const auto e = Calendar::parseEntry(line);
                         const QDate date = QDate::fromString(day, Qt::ISODate);
                         QDateTime from, to;
                         if (e.from.isValid()) {
                             from = QDateTime(date, e.from);
                             to = QDateTime(date.addDays(e.to <= e.from ? 1 : 0), e.to);
                         }
                         google.add(target, line, day, repeat, e.title, from, to);
                     });
    QObject::connect(&calendar, &Calendar::removeWanted, &google, &Google::remove);
    auto say = [&](const QString &icon, const QString &title, const QString &text) {
        QMetaObject::invokeMethod(win, "say", Q_ARG(QVariant, icon), Q_ARG(QVariant, title), Q_ARG(QVariant, text));
    };
    // Nothing that was typed gets lost.
    QObject::connect(&google, &Google::addFailed, &app, [&](const QString &line, const QString &day, const QString &repeat) {
        calendar.addHere(line, day, repeat);
        say("calendar", "Saved on this computer", "Google Calendar could not be reached.");
    });
    google.refresh();

    // ---- actions ----
    actions.context = [&] {
        QStringList today;
        for (const auto &v : calendar.eventsOn(QDate::currentDate().toString(Qt::ISODate))) {
            const auto e = Actions::eventData(v.toMap());
            today << e["start"].toString() + ' ' + e["title"].toString();
        }
        return QVariantMap{{"song", mpris.title()},
                           {"artist", mpris.artist()},
                           {"clipboard", clipboard.items().value(0)},
                           {"note", notes.text()},
                           {"today", today.isEmpty() ? QString("No events") : today.join('\n')}};
    };
    QObject::connect(&calendar, &Calendar::changed, &app,
                     [&] { actions.tick(QDateTime::currentDateTime(), calendar.upcoming()); });
    QObject::connect(&bridge, &Bridge::attention, &app, [&](const QVariantMap &s) {
        actions.trigger(s["state"].toString(), {{"agent", agentName(s["agent"].toString())},
                                                {"project", s["project"]},
                                                {"reply", s["state"].toString() == "done" ? s["reply"] : s["detail"]}});
    });
    QObject::connect(&actions, &Actions::finished, &app,
                     [&](const QString &name, const QString &icon, const QString &state, const QString &output) {
                         const QString text = output.simplified().left(200);
                         if (settings.on("peekActions"))
                             say(icon, state == "done" ? name : name + " did not work", text);
                         if (settings.on("notifyActions"))
                             notifier.send("action", state == "done" ? name : name + " did not work", text, false,
                                           settings.on("sound") ? settings.text("soundDone") : QString());
                     });
    actions.refresh();

    // ---- notifications ----
    auto sound = [&](const char *which) { return settings.on("sound") ? settings.text(which) : QString(); };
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
        notifier.send(SessionModel::keyOf(s), title, body, state == "waiting",
                      sound(waiting ? "soundWaiting" : "soundDone"));
    });
    QObject::connect(&bridge, &Bridge::changed, &app, [&] {
        for (const auto &r : bridge.sessions()->rows())
            if (r["state"].toString() == "thinking" || r["state"].toString() == "tool")
                notifier.close(SessionModel::keyOf(r));
    });
    QObject::connect(&focus, &Focus::finished, &app, [&](const QString &phase) {
        notifier.send("focus", phase == "focus" ? "Focus round finished" : "Break is over",
                      phase == "focus" ? "Time for a break." : "Ready for the next round?", false, sound("soundDone"));
    });
    QObject::connect(&battery, &Battery::low, &app, [&] {
        notifier.send("battery", "Battery low", QString("%1% left").arg(battery.percent()), true, sound("soundWaiting"));
    });
    QObject::connect(&calendar, &Calendar::reminder, &app, [&](const QVariantMap &e) {
        if (!settings.on("notifyEvents"))
            return;
        const auto start = QDateTime::fromMSecsSinceEpoch(qint64(e["start"].toDouble()));
        QString body = QLocale::c().toString(start.time(), settings.on("use24h") ? "HH:mm" : "h:mm AP");
        if (!e["location"].toString().isEmpty() && !e["location"].toString().startsWith("http"))
            body += " · " + e["location"].toString();
        notifier.send("event", e["title"].toString(), body, false, sound("soundWaiting"));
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
    api.onRun = [&](const QString &name, const QStringList &files) {
        QVariantMap what;
        if (!files.isEmpty())
            what["files"] = files;
        return actions.runByName(name, what);
    };
    api.onEvent = [&](const QString &line) { return calendar.add(line, QDate::currentDate().toString(Qt::ISODate)); };
    QObject::connect(&api, &DbusApi::dropRequested, &app, [&](const QStringList &files) {
        QList<QUrl> urls;
        for (const auto &f : files)
            urls << QUrl::fromLocalFile(f);
        fileTray.add(urls);
    });
    QObject::connect(&api, &DbusApi::sayRequested, &app, [&](const QString &text) { say("bolt", text, {}); });
    auto openSettings = [&] { QMetaObject::invokeMethod(win, "openSettings"); };
    QObject::connect(&api, &DbusApi::settingsRequested, &app, openSettings);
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
        QObject::connect(tray.get(), &Tray::settingsWanted, &app, openSettings);
    }

    // For developers: `perch --grab DIR` saves a picture of every page and quits.
    if (argc > 2 && qstrcmp(argv[1], "--grab") == 0) {
        const QString dir = QString::fromLocal8Bit(argv[2]);
        QDir().mkpath(dir);
        auto *steps = new QTimer(&app);
        auto pages = std::make_shared<QStringList>(
            QStringList{"", "home", "agents", "ask", "media", "calendar", "tools", "focus", "system", "settings"});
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
