#pragma once
#include <QObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>

// Master volume through WirePlumber (wpctl); changes by others arrive via `pactl subscribe`.
class Volume : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(int level READ level WRITE setLevel NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
public:
    explicit Volume(QObject *parent = nullptr) : QObject(parent)
    {
        m_wpctl = QStandardPaths::findExecutable("wpctl");
        if (m_wpctl.isEmpty())
            return;
        m_read.setSingleShot(true);
        m_read.setInterval(80);
        connect(&m_read, &QTimer::timeout, this, &Volume::read);
        m_write.setSingleShot(true);
        m_write.setInterval(40);
        connect(&m_write, &QTimer::timeout, this, [this] {
            m_own = true;
            QProcess::startDetached(m_wpctl, {"set-volume", kSink, QString("%1%").arg(m_level)});
        });
        connect(&m_watch, &QProcess::readyReadStandardOutput, this, [this] {
            const auto out = m_watch.readAllStandardOutput();
            if (out.contains("on sink") || out.contains("on server"))
                m_read.start();
        });
        // The sound server was restarted.
        connect(&m_watch, &QProcess::finished, this, [this] { QTimer::singleShot(5000, this, &Volume::watch); });
        watch();
        read();
    }
    ~Volume() override
    {
        disconnect(&m_watch, nullptr, this, nullptr);
        m_watch.kill();
        m_watch.waitForFinished(300);
    }

    bool available() const { return m_level >= 0; }
    int level() const { return qMax(0, m_level); }
    bool muted() const { return m_muted; }
    void setLevel(int v)
    {
        v = qBound(0, v, 100);
        if (!available() || v == m_level)
            return;
        m_level = v;
        m_write.start();
        emit changed();
    }
    Q_INVOKABLE void toggleMute()
    {
        m_own = true;
        QProcess::startDetached(m_wpctl, {"set-mute", kSink, "toggle"});
        m_muted = !m_muted;
        emit changed();
    }

    // Parses "Volume: 0.65 [MUTED]"; -1 if it is something else.
    static std::pair<int, bool> parse(const QString &out)
    {
        static const QRegularExpression re(R"(Volume:\s*(\d+(?:\.\d+)?))");
        const auto m = re.match(out);
        return {m.hasMatch() ? qRound(m.captured(1).toDouble() * 100) : -1, out.contains("[MUTED]")};
    }

signals:
    void changed();
    // Changed by something other than Perch, such as the volume keys.
    void changedOutside();

private:
    static constexpr auto kSink = "@DEFAULT_AUDIO_SINK@";

    void watch()
    {
        const QString pactl = QStandardPaths::findExecutable("pactl");
        if (!pactl.isEmpty()) {
            auto env = QProcessEnvironment::systemEnvironment();
            env.insert("LC_ALL", "C");
            m_watch.setProcessEnvironment(env);
            m_watch.start(pactl, {"subscribe"});
        }
    }
    void read()
    {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] {
            p->deleteLater();
            const auto [level, muted] = parse(QString::fromUtf8(p->readAllStandardOutput()));
            if (level < 0 || m_write.isActive() || (level == m_level && muted == m_muted)) {
                m_own = false;
                return;
            }
            const bool news = m_level >= 0 && !m_own;
            m_own = false;
            m_level = level;
            m_muted = muted;
            emit changed();
            if (news)
                emit changedOutside();
        });
        connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
        p->start(m_wpctl, {"get-volume", kSink});
    }

    QString m_wpctl;
    QProcess m_watch;
    QTimer m_read, m_write;
    int m_level = -1;
    bool m_muted = false;
    bool m_own = false;
};
