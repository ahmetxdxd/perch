#pragma once
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QElapsedTimer>
#include <QObject>
#include <QTimer>

// The media player that plays right now (Spotify, Firefox, mpv, ...), over MPRIS.
class Mpris : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool playing READ playing NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(QString artist READ artist NOTIFY changed)
    Q_PROPERTY(QString album READ album NOTIFY changed)
    Q_PROPERTY(QString artUrl READ artUrl NOTIFY changed)
    Q_PROPERTY(QString player READ player NOTIFY changed)
    Q_PROPERTY(bool canNext READ canNext NOTIFY changed)
    Q_PROPERTY(bool canPrevious READ canPrevious NOTIFY changed)
    Q_PROPERTY(bool canControl READ canControl NOTIFY changed)
    Q_PROPERTY(bool canSeek READ canSeek NOTIFY changed)
    Q_PROPERTY(bool hasShuffle READ hasShuffle NOTIFY changed)
    Q_PROPERTY(bool shuffle READ shuffle NOTIFY changed)
    Q_PROPERTY(bool hasLoop READ hasLoop NOTIFY changed)
    Q_PROPERTY(QString loop READ loop NOTIFY changed)
    Q_PROPERTY(double lengthSec READ lengthSec NOTIFY changed)
    Q_PROPERTY(double positionSec READ positionSec NOTIFY progressChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
public:
    explicit Mpris(QObject *parent = nullptr) : QObject(parent)
    {
        m_refresh.setSingleShot(true);
        m_refresh.setInterval(60);
        connect(&m_refresh, &QTimer::timeout, this, &Mpris::refresh);
        m_tick.setInterval(500);
        connect(&m_tick, &QTimer::timeout, this, &Mpris::progressChanged);
        // Players may drift away from the position that was worked out here.
        m_check.setInterval(10000);
        connect(&m_check, &QTimer::timeout, this, [this] { if (m_fine && playing()) later(); });
        m_check.start();

        auto bus = QDBusConnection::sessionBus();
        bus.connect("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged", this,
                    SLOT(onOwner(QString, QString, QString)));
        bus.connect({}, kPath, "org.freedesktop.DBus.Properties", "PropertiesChanged", this, SLOT(later()));
        bus.connect({}, kPath, kPlayer, "Seeked", this, SLOT(later()));
        refresh();
    }

    bool available() const { return !m_service.isEmpty(); }
    bool playing() const { return m_props.value("PlaybackStatus").toString() == "Playing"; }
    QString title() const { return m_meta.value("xesam:title").toString(); }
    QString artist() const { return joined(m_meta.value("xesam:artist")); }
    QString album() const { return m_meta.value("xesam:album").toString(); }
    QString artUrl() const { return m_meta.value("mpris:artUrl").toString(); }
    QString player() const { return m_service.mid(int(strlen(kPrefix))).section('.', 0, 0); }
    bool canNext() const { return m_props.value("CanGoNext").toBool(); }
    bool canPrevious() const { return m_props.value("CanGoPrevious").toBool(); }
    bool canControl() const { return m_props.value("CanControl", true).toBool(); }
    bool canSeek() const { return m_props.value("CanSeek").toBool() && lengthSec() > 0; }
    bool hasShuffle() const { return m_props.contains("Shuffle"); }
    bool shuffle() const { return m_props.value("Shuffle").toBool(); }
    bool hasLoop() const { return m_props.contains("LoopStatus"); }
    QString loop() const { return m_props.value("LoopStatus").toString(); }
    double lengthSec() const { return m_meta.value("mpris:length").toLongLong() / 1e6; }
    double positionSec() const
    {
        const double run = playing() ? m_since.elapsed() / 1000.0 * m_props.value("Rate", 1.0).toDouble() : 0;
        const double pos = m_position + run;
        return lengthSec() > 0 ? qMin(pos, lengthSec()) : pos;
    }
    double progress() const { return lengthSec() > 0 ? qBound(0.0, positionSec() / lengthSec(), 1.0) : 0; }

    QString trackUrl() const { return m_meta.value("xesam:url").toString(); }
    QString trackText() const { return m_meta.value("xesam:asText").toString(); }
    // Lyrics need the position often and exactly.
    void setFine(bool on)
    {
        if (on == m_fine)
            return;
        m_fine = on;
        m_tick.setInterval(on ? 100 : 500);
        if (on)
            later();
    }

    Q_INVOKABLE void seekToSec(double sec)
    {
        if (lengthSec() > 0)
            seekTo(sec / lengthSec());
    }
    Q_INVOKABLE void playPause() { call("PlayPause"); }
    Q_INVOKABLE void next() { call("Next"); }
    Q_INVOKABLE void previous() { call("Previous"); }
    Q_INVOKABLE void seekTo(double fraction)
    {
        if (!canSeek())
            return;
        const auto track = m_meta.value("mpris:trackid");
        const QString id = track.canConvert<QDBusObjectPath>() ? track.value<QDBusObjectPath>().path() : track.toString();
        const double sec = qBound(0.0, fraction, 1.0) * lengthSec();
        m_position = sec;
        m_since.restart();
        emit progressChanged();
        call("SetPosition", {QVariant::fromValue(QDBusObjectPath(id.isEmpty() ? "/" : id)), qlonglong(sec * 1e6)});
    }
    Q_INVOKABLE void toggleShuffle() { setProperty("Shuffle", !shuffle()); }
    Q_INVOKABLE void cycleLoop()
    {
        const QString now = loop();
        setProperty("LoopStatus", now == "None" ? "Playlist" : now == "Playlist" ? "Track" : "None");
    }

signals:
    void changed();
    void progressChanged();
    void trackChanged();

private slots:
    void onOwner(const QString &name, const QString &, const QString &)
    {
        if (name.startsWith(QLatin1String(kPrefix)))
            later();
    }
    void later() { m_refresh.start(); }

private:
    static constexpr auto kPrefix = "org.mpris.MediaPlayer2.";
    static constexpr auto kPlayer = "org.mpris.MediaPlayer2.Player";
    static constexpr auto kPath = "/org/mpris/MediaPlayer2";

    static QString joined(const QVariant &v)
    {
        if (v.canConvert<QDBusArgument>())
            return qdbus_cast<QStringList>(v.value<QDBusArgument>()).join(", ");
        if (v.typeId() == QMetaType::QStringList)
            return v.toStringList().join(", ");
        return v.toString();
    }

    void call(const char *method, const QVariantList &args = {})
    {
        if (m_service.isEmpty())
            return;
        auto msg = QDBusMessage::createMethodCall(m_service, kPath, kPlayer, method);
        msg.setArguments(args);
        QDBusConnection::sessionBus().asyncCall(msg);
        QTimer::singleShot(200, this, &Mpris::later);
    }
    void setProperty(const char *name, const QVariant &v)
    {
        auto msg = QDBusMessage::createMethodCall(m_service, kPath, "org.freedesktop.DBus.Properties", "Set");
        msg.setArguments({QString(kPlayer), QString(name), QVariant::fromValue(QDBusVariant(v))});
        QDBusConnection::sessionBus().asyncCall(msg);
        QTimer::singleShot(200, this, &Mpris::later);
    }

    // Asks every player for its state, without blocking, and picks the best one.
    void refresh()
    {
        const int round = ++m_round;
        auto list = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                                   "org.freedesktop.DBus", "ListNames");
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(list), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, round](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            if (round != m_round)
                return;
            QDBusPendingReply<QStringList> names = *c;
            m_found.clear();
            m_open = 0;
            for (const auto &n : names.value()) {
                if (n.startsWith(QLatin1String(kPrefix)) && !n.endsWith("playerctld")) {
                    ++m_open;
                    readPlayer(n, round);
                }
            }
            if (m_open == 0)
                choose();
        });
    }
    void readPlayer(const QString &name, int round)
    {
        auto msg = QDBusMessage::createMethodCall(name, kPath, "org.freedesktop.DBus.Properties", "GetAll");
        msg.setArguments({QString(kPlayer)});
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 1500), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, name, round](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            if (round != m_round)
                return;
            QDBusPendingReply<QVariantMap> r = *c;
            if (!r.isError())
                m_found[name] = r.value();
            if (--m_open == 0)
                choose();
        });
    }
    void choose()
    {
        // The current player keeps its place unless another one plays instead.
        QString best = m_found.contains(m_service) ? m_service : QString();
        auto plays = [this](const QString &n) { return m_found[n].value("PlaybackStatus").toString() == "Playing"; };
        if (best.isEmpty() || !plays(best)) {
            for (auto it = m_found.cbegin(); it != m_found.cend(); ++it)
                if (best.isEmpty() || (plays(it.key()) && !plays(best)))
                    best = it.key();
        }
        const QString oldTrack = title() + artist();
        m_service = best;
        m_props = m_found.value(best);
        const auto md = m_props.value("Metadata");
        m_meta = md.canConvert<QDBusArgument>() ? qdbus_cast<QVariantMap>(md.value<QDBusArgument>()) : md.toMap();
        m_position = m_props.value("Position").toLongLong() / 1e6;
        m_since.restart();
        if (playing())
            m_tick.start();
        else
            m_tick.stop();
        emit changed();
        emit progressChanged();
        if (title() + artist() != oldTrack && !title().isEmpty())
            emit trackChanged();
    }

    QTimer m_refresh, m_tick, m_check;
    QElapsedTimer m_since;
    QHash<QString, QVariantMap> m_found;
    QString m_service;
    QVariantMap m_props, m_meta;
    double m_position = 0;
    int m_round = 0;
    int m_open = 0;
    bool m_fine = false;
};
