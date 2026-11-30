#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QObject>
#include <QPointer>
#include <QScreen>
#include <QStandardPaths>
#include <QWindow>

// Things a Wayland client cannot know by itself: the cursor outside its own window,
// full screen windows and the active window. KWin scripts report them over D-Bus.
// On other compositors everything just stays inactive.
class KWin : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.perch.KWin")
    Q_PROPERTY(double localX READ localX NOTIFY moved)
    Q_PROPERTY(double localY READ localY NOTIFY moved)
    Q_PROPERTY(bool active READ active NOTIFY moved)
    Q_PROPERTY(bool fullscreenHere READ fullscreenHere NOTIFY fullscreenChanged)
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
public:
    explicit KWin(QObject *parent = nullptr) : QObject(parent) {}

    double localX() const { return m_x; }
    double localY() const { return m_y; }
    bool active() const { return m_active; }
    bool available() const { return m_available; }
    bool fullscreenHere() const { return m_win && m_win->screen() && m_full == m_win->screen()->name(); }
    void setWindow(QWindow *w)
    {
        m_win = w;
        connect(w, &QWindow::screenChanged, this, &KWin::fullscreenChanged);
    }

    void start()
    {
        auto bus = QDBusConnection::sessionBus();
        bus.registerObject("/KWin", this, QDBusConnection::ExportAllSlots);
        auto *watcher = new QDBusServiceWatcher("org.kde.KWin", bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &KWin::loadAll);
        connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
            m_active = false;
            setAvailable(false);
            emit moved();
        });
        connect(qApp, &QGuiApplication::aboutToQuit, this, [this] {
            for (const auto &name : std::as_const(m_loaded))
                QDBusConnection::sessionBus().call(scripting("unloadScript", {name}), QDBus::Block, 300);
        });
        loadAll();
    }

    void setPosition(const QString &p) { m_side = p == "left" ? 0.0 : p == "right" ? 1.0 : 0.5; }

    // Reports the title of the active window; only runs while the focus guard needs it.
    void watchTitles(bool on)
    {
        if (on == m_titles)
            return;
        m_titles = on;
        if (on)
            load("perch_titles", kTitles);
        else
            unload("perch_titles");
    }

    // Brings the window to the front that a process runs in, for example its terminal.
    Q_INVOKABLE void raiseProcess(double pid)
    {
        QJsonArray pids;
        for (qint64 p = qint64(pid); p > 1 && pids.size() < 32; p = parentOf(p))
            pids << p;
        if (pids.isEmpty())
            return;
        const QString source = QString::fromLatin1(kRaise).arg(
            QString::fromLatin1(QJsonDocument(pids).toJson(QJsonDocument::Compact)));
        load("perch_raise", source);
    }

public slots:
    // KWin sends numbers as int or double.
    void pos(int x, int y) { update(x, y); }
    void pos(double x, double y) { update(x, y); }
    void fullscreen(const QString &output)
    {
        if (output == m_full)
            return;
        m_full = output;
        emit fullscreenChanged();
    }
    void title(const QString &text)
    {
        if (m_titles)
            emit titleChanged(text);
    }

signals:
    void moved();
    void fullscreenChanged();
    void availableChanged();
    void titleChanged(const QString &text);

private:
    static constexpr auto kCursor = R"JS(
var last = 0, lx = -9999, ly = -9999;
function send() {
    var p = workspace.cursorPos;
    if (Math.abs(p.x - lx) < 2 && Math.abs(p.y - ly) < 2) return;
    lx = p.x; ly = p.y;
    callDBus("org.perch.Ui", "/KWin", "org.perch.KWin", "pos", p.x, p.y);
}
workspace.cursorPosChanged.connect(function () {
    var now = Date.now();
    if (now - last < 33) return;
    last = now;
    send();
});
send();
)JS";
    static constexpr auto kFullscreen = R"JS(
var sent = null, watched = null;
function report() {
    var w = workspace.activeWindow;
    var out = (w && w.fullScreen && w.output) ? String(w.output.name) : "";
    if (out === sent) return;
    sent = out;
    callDBus("org.perch.Ui", "/KWin", "org.perch.KWin", "fullscreen", out);
}
function watch(w) {
    if (watched) {
        try { watched.fullScreenChanged.disconnect(report); } catch (e) {}
        try { watched.outputChanged.disconnect(report); } catch (e) {}
    }
    watched = w;
    if (w) {
        w.fullScreenChanged.connect(report);
        if (w.outputChanged) w.outputChanged.connect(report);
    }
    report();
}
workspace.windowActivated.connect(watch);
watch(workspace.activeWindow);
)JS";
    static constexpr auto kTitles = R"JS(
var watched = null;
function report() {
    var w = workspace.activeWindow;
    if (w) callDBus("org.perch.Ui", "/KWin", "org.perch.KWin", "title", String(w.resourceClass) + " " + String(w.caption));
}
function watch(w) {
    if (watched) { try { watched.captionChanged.disconnect(report); } catch (e) {} }
    watched = w;
    if (w) w.captionChanged.connect(report);
    report();
}
workspace.windowActivated.connect(watch);
watch(workspace.activeWindow);
)JS";
    static constexpr auto kRaise = R"JS(
var pids = %1, best = null, rank = 99;
workspace.windowList().forEach(function (w) {
    var i = pids.indexOf(w.pid);
    if (i >= 0 && i < rank && w.normalWindow) { best = w; rank = i; }
});
if (best) {
    if (best.minimized) best.minimized = false;
    workspace.activeWindow = best;
}
)JS";

    static qint64 parentOf(qint64 pid)
    {
        QFile f(QString("/proc/%1/stat").arg(pid));
        if (!f.open(QIODevice::ReadOnly))
            return 0;
        const QByteArray stat = f.readAll();
        const auto rest = stat.mid(stat.lastIndexOf(')') + 2).split(' ');
        return rest.value(1).toLongLong();
    }

    void update(double gx, double gy)
    {
        if (!m_win || !m_win->screen())
            return;
        // The layer surface is anchored to the top, on one side or centred.
        const QRect g = m_win->screen()->geometry();
        m_x = gx - g.x() - (g.width() - m_win->width()) * m_side;
        m_y = gy - g.y();
        m_active = true;
        emit moved();
    }

    void setAvailable(bool on)
    {
        if (on == m_available)
            return;
        m_available = on;
        emit availableChanged();
    }

    void loadAll()
    {
        load("perch_cursor", kCursor);
        load("perch_fullscreen", kFullscreen);
        if (m_titles)
            load("perch_titles", kTitles);
    }

    static QDBusMessage scripting(const char *method, const QVariantList &args)
    {
        auto msg = QDBusMessage::createMethodCall("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", method);
        msg.setArguments(args);
        return msg;
    }

    void load(const QString &name, const QString &source)
    {
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/perch";
        QDir().mkpath(dir);
        QFile f(dir + "/kwin-" + name + ".js");
        if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
            return;
        f.write(source.toUtf8());
        f.close();

        auto bus = QDBusConnection::sessionBus();
        // Left over from an earlier run, perhaps.
        bus.asyncCall(scripting("unloadScript", {name}));
        auto *w = new QDBusPendingCallWatcher(bus.asyncCall(scripting("loadScript", {f.fileName(), name})), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, name](QDBusPendingCallWatcher *call) {
            call->deleteLater();
            QDBusPendingReply<int> id = *call;
            if (id.isError() || id.value() < 0)
                return;
            m_loaded.insert(name);
            setAvailable(true);
            auto run = QDBusMessage::createMethodCall("org.kde.KWin", QString("/Scripting/Script%1").arg(id.value()),
                                                      "org.kde.kwin.Script", "run");
            QDBusConnection::sessionBus().asyncCall(run);
        });
    }
    void unload(const QString &name)
    {
        m_loaded.remove(name);
        QDBusConnection::sessionBus().asyncCall(scripting("unloadScript", {name}));
    }

    QPointer<QWindow> m_win;
    QSet<QString> m_loaded;
    QString m_full;
    double m_x = 0, m_y = 0, m_side = 0.5;
    bool m_active = false;
    bool m_available = false;
    bool m_titles = false;
};
