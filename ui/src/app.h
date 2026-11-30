#pragma once
#include <QApplication>
#include <QDesktopServices>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickWindow>
#include <LayerShellQt/Window>
#include <memory>

#include "agents/actions.h"
#include "agents/agentscan.h"
#include "agents/assistant.h"
#include "desktop/battery.h"
#include "agents/bridge.h"
#include "time/calendar.h"
#include "desktop/clipboard.h"
#include "media/cover.h"
#include "desktop/dbusapi.h"
#include "desktop/filetray.h"
#include "time/focus.h"
#include "time/google.h"
#include "desktop/kwin.h"
#include "media/lyrics.h"
#include "media/mpris.h"
#include "time/notes.h"
#include "desktop/notifier.h"
#include "desktop/radios.h"
#include "settings.h"
#include "desktop/sysinfo.h"
#include "desktop/tray.h"
#include "desktop/volume.h"
#include "time/weather.h"
#include "desktop/windowhelper.h"

// The services, the window, and everything that connects them.
class App : public QObject {
    Q_OBJECT
public:
    explicit App(DbusApi &dbus) : api(dbus) {}

    bool start()
    {
        bridge.setAnswers(settings.on("answerHere"));
        if (!load())
            return false;
        helper.setWindow(win);
        kwin.setWindow(win);
        QMetaObject::invokeMethod(win, "updateShape");
        connect(&helper, &WindowHelper::keyboardRequested, this, [this](bool on) {
            if (win && wayland())
                LayerShellQt::Window::get(win)->setKeyboardInteractivity(
                    on ? LayerShellQt::Window::KeyboardInteractivityExclusive
                       : LayerShellQt::Window::KeyboardInteractivityOnDemand);
        });
        show();
        kwin.start();
        connectSettings();
        connectGoogle();
        connectActions();
        connectNotifications();
        connectRemote();
        return true;
    }

    // For developers: saves a picture of every page and quits.
    void grab(const QString &dir)
    {
        QDir().mkpath(dir);
        auto *steps = new QTimer(this);
        auto pages = std::make_shared<QStringList>(
            QStringList{"", "home", "agents", "ask", "media", "calendar", "tools:files", "tools:actions",
                            "tools:clipboard", "tools:notes", "focus", "system", "settings:look", "settings:character",
                            "settings:island", "settings:home", "settings:pages", "settings:clock", "settings:calendar",
                            "settings:music", "settings:actions", "settings:agents", "settings:more"});
        connect(steps, &QTimer::timeout, this, [this, pages, dir, shown = QString("-")]() mutable {
            if (shown != "-")
                win->grabWindow().save(dir + '/' + (shown.isEmpty() ? QString("closed") : shown) + ".png");
            if (pages->isEmpty())
                return qApp->quit();
            shown = pages->takeFirst();
            if (!shown.isEmpty())
                openTab(shown);
        });
        steps->start(1500);
    }

private:
    // ---- the interface ----
    bool load()
    {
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
        QQmlComponent component(&engine, "Perch", "Strings");
        QObject *strings = component.create();
        if (!strings) {
            qCritical().noquote() << component.errorString();
            return false;
        }
        strings->setParent(&engine);
        ctx->setContextProperty("i18n", strings);

        engine.loadFromModule("Perch", "Main");
        win = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
        return win != nullptr;
    }
    static bool wayland() { return QGuiApplication::platformName() == "wayland"; }
    void show()
    {
        const auto screens = QGuiApplication::screens();
        QScreen *screen = QGuiApplication::primaryScreen();
        for (auto *s : screens)
            if (s->name() == settings.text("screen"))
                screen = s;
        if (screen)
            win->setScreen(screen);
        if (wayland()) {
            LayerShellQt::Window::get(win)->setScreen(win->screen());
            setupLayer(win, settings.text("position"));
        }
        win->show();
    }
    static void setupLayer(QQuickWindow *win, const QString &position)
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

    void openTab(const QString &tab) { QMetaObject::invokeMethod(win, "openTab", Q_ARG(QVariant, tab)); }
    void openSettings() { QMetaObject::invokeMethod(win, "openSettings"); }
    void toggleHidden()
    {
        const bool hidden = !win->property("userHidden").toBool();
        win->setProperty("userHidden", hidden);
        if (tray)
            tray->setHidden(hidden);
    }
    // Shows a text in the island for a moment.
    void say(const QString &icon, const QString &title, const QString &text)
    {
        QMetaObject::invokeMethod(win, "say", Q_ARG(QVariant, icon), Q_ARG(QVariant, title), Q_ARG(QVariant, text));
    }
    QString sound(const char *which) const { return settings.on("sound") ? settings.text(which) : QString(); }
    // Agent ids are lower case; most names only need a capital letter.
    static QString agentName(const QString &id) { return id == "opencode" ? QString("OpenCode") : id.left(1).toUpper() + id.mid(1); }

    void loadLyrics()
    {
        if (settings.on("lyrics"))
            lyrics.load({mpris.title(), mpris.artist(), mpris.album(), mpris.trackUrl(), mpris.trackText(), mpris.lengthSec()});
        else
            lyrics.clear();
        cover.load(mpris.artUrl());
    }
    void updateGuard() { kwin.watchTitles(settings.on("focusGuard") && focus.phase() == "focus"); }

    // What follows from settings, at the start and when they change
    void connectSettings()
    {
        // The correction of a song's timing is remembered.
        connect(&lyrics, &Lyrics::changed, this, [this, song = QString()]() mutable {
            mpris.setFine(lyrics.status() == "ok");
            if (song == lyrics.song())
                return;
            song = lyrics.song();
            lyrics.setOffset(settings.value("lyricsOffsets").toMap().value(song).toDouble());
        });
        connect(&lyrics, &Lyrics::offsetChanged, this, [this] {
            const double stored = settings.value("lyricsOffsets").toMap().value(lyrics.song()).toDouble();
            if (!lyrics.song().isEmpty() && (lyrics.status() == "ok") && !qFuzzyCompare(stored + 100, lyrics.offset() + 100))
                settings.setEntry("lyricsOffsets", lyrics.song(), qFuzzyIsNull(lyrics.offset()) ? QString() : QString::number(lyrics.offset()));
        });
        kwin.setPosition(settings.text("position"));
        calendar.setOwnColor(settings.text("calOwnColor"));
        calendar.setReminder(settings.on("calRemind"), settings.get<int>("calMinutes"));
        calendar.setSources(settings.get<QStringList>("calSources"));
        calendar.setTarget(settings.text("calTarget"));
        connect(&settings, &QQmlPropertyMap::valueChanged, this, [this](const QString &name) {
            if (name == "city")
                weather.refresh(settings.text("city"));
            else if (name == "answerHere")
                bridge.setAnswers(settings.on("answerHere"));
            else if (name == "clipboardHistory")
                clipboard.setEnabled(wayland() && settings.on("clipboardHistory"));
            else if (name == "lyrics")
                loadLyrics();
            else if (name == "focusGuard")
                updateGuard();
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
        connect(&mpris, &Mpris::changed, this, &App::loadLyrics);
        connect(&focus, &Focus::changed, this, &App::updateGuard);
        connect(&kwin, &KWin::titleChanged, this,
                         [this](const QString &title) { focus.look(title, settings.text("focusWords")); });
        weather.refresh(settings.text("city"));
        clipboard.setEnabled(wayland() && settings.on("clipboardHistory"));
    }

    // New and removed events go to Google, all events come from there.
    void connectGoogle()
    {
        connect(&google, &Google::browserWanted, this, [](const QUrl &url) { QDesktopServices::openUrl(url); });
        connect(&google, &Google::eventsChanged, &calendar, &Calendar::setRemote);
        connect(&calendar, &Calendar::addWanted, &google,
                         [this](const QString &target, const QString &line, const QString &day, const QString &repeat) {
                             const auto e = Calendar::parseEntry(line);
                             const QDate date = QDate::fromString(day, Qt::ISODate);
                             QDateTime from, to;
                             if (e.from.isValid()) {
                                 from = QDateTime(date, e.from);
                                 to = QDateTime(date.addDays(e.to <= e.from ? 1 : 0), e.to);
                             }
                             google.add(target, line, day, repeat, e.title, from, to);
                         });
        connect(&calendar, &Calendar::removeWanted, &google, &Google::remove);
        // Nothing that was typed gets lost.
        connect(&google, &Google::addFailed, this, [this](const QString &line, const QString &day, const QString &repeat) {
            calendar.addHere(line, day, repeat);
            say("calendar", "Saved on this computer", "Google Calendar could not be reached.");
        });
        google.refresh();
    }

    // What actions know, when they start and how they report back
    void connectActions()
    {
        actions.context = [this] {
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
        connect(&calendar, &Calendar::changed, this,
                         [this] { actions.tick(QDateTime::currentDateTime(), calendar.upcoming()); });
        connect(&bridge, &Bridge::attention, this, [this](const QVariantMap &s) {
            actions.trigger(s["state"].toString(), {{"agent", agentName(s["agent"].toString())},
                                                    {"project", s["project"]},
                                                    {"reply", s["state"].toString() == "done" ? s["reply"] : s["detail"]}});
        });
        connect(&actions, &Actions::finished, this,
                         [this](const QString &name, const QString &icon, const QString &state, const QString &output) {
                             const QString text = output.simplified().left(200);
                             if (settings.on("peekActions"))
                                 say(icon, state == "done" ? name : name + " did not work", text);
                             if (settings.on("notifyActions"))
                                 notifier.send("action", state == "done" ? name : name + " did not work", text, false,
                                               sound("soundDone"));
                         });
        actions.refresh();
    }

    // Notifications of the desktop
    void connectNotifications()
    {
        connect(&bridge, &Bridge::attention, this, [this](const QVariantMap &s) {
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
        connect(&bridge, &Bridge::changed, this, [this] {
            for (const auto &r : bridge.sessions()->rows())
                if (r["state"].toString() == "thinking" || r["state"].toString() == "tool")
                    notifier.close(SessionModel::keyOf(r));
        });
        connect(&focus, &Focus::finished, this, [this](const QString &phase) {
            notifier.send("focus", phase == "focus" ? "Focus round finished" : "Break is over",
                          phase == "focus" ? "Time for a break." : "Ready for the next round?", false, sound("soundDone"));
        });
        connect(&battery, &Battery::low, this, [this] {
            notifier.send("battery", "Battery low", QString("%1% left").arg(battery.percent()), true, sound("soundWaiting"));
        });
        connect(&calendar, &Calendar::reminder, this, [this](const QVariantMap &e) {
            if (!settings.on("notifyEvents"))
                return;
            const auto start = QDateTime::fromMSecsSinceEpoch(qint64(e["start"].toDouble()));
            QString body = QLocale::c().toString(start.time(), settings.on("use24h") ? "HH:mm" : "h:mm AP");
            if (!e["location"].toString().isEmpty() && !e["location"].toString().startsWith("http"))
                body += " · " + e["location"].toString();
            notifier.send("event", e["title"].toString(), body, false, sound("soundWaiting"));
        });
    }

    // Command line and tray
    void connectRemote()
    {
        connect(&api, &DbusApi::toggleRequested, this, [this] { QMetaObject::invokeMethod(win, "toggle"); });
        connect(&api, &DbusApi::openRequested, this, &App::openTab);
        connect(&api, &DbusApi::askRequested, this,
                         [this](const QString &text) { QMetaObject::invokeMethod(win, "ask", Q_ARG(QVariant, text)); });
        connect(&api, &DbusApi::focusRequested, this, [this](int minutes) {
            focus.startFocus(minutes > 0 ? minutes : settings.get<int>("focusMinutes"));
        });
        api.onRun = [this](const QString &name, const QStringList &files) {
            QVariantMap what;
            if (!files.isEmpty())
                what["files"] = files;
            return actions.runByName(name, what);
        };
        api.onEvent = [this](const QString &line) { return calendar.add(line, QDate::currentDate().toString(Qt::ISODate)); };
        connect(&api, &DbusApi::dropRequested, this, [this](const QStringList &files) {
            QList<QUrl> urls;
            for (const auto &f : files)
                urls << QUrl::fromLocalFile(f);
            fileTray.add(urls);
        });
        connect(&api, &DbusApi::sayRequested, this, [this](const QString &text) { say("bolt", text, {}); });
        connect(&api, &DbusApi::settingsRequested, this, &App::openSettings);
        connect(&api, &DbusApi::quitRequested, this, &QCoreApplication::quit);
        connect(&api, &DbusApi::hideRequested, this, &App::toggleHidden);
        if (QSystemTrayIcon::isSystemTrayAvailable() || wayland()) {
            tray = std::make_unique<Tray>();
            connect(tray.get(), &Tray::toggleHidden, this, &App::toggleHidden);
            connect(tray.get(), &Tray::openTab, this, &App::openTab);
            connect(tray.get(), &Tray::settingsWanted, this, &App::openSettings);
        }
    }

    DbusApi &api;
    Settings settings;
    Bridge bridge;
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

    std::unique_ptr<Tray> tray;
    QPointer<QQuickWindow> win;
    // Last, so that the interface goes before the services it shows
    QQmlApplicationEngine engine;
};
