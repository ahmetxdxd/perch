#pragma once
#include <QDir>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QObject>
#include <QStandardPaths>
#include <QTimer>
#include <unistd.h>
#include "agents/sessionmodel.h"

// Connection to perchd; reconnects by itself.
class Bridge : public QObject {
    Q_OBJECT
    Q_PROPERTY(SessionModel *sessions READ sessions CONSTANT)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(QStringList agentIds READ agentIds NOTIFY changed)
    Q_PROPERTY(QVariantMap headline READ headline NOTIFY changed)
    Q_PROPERTY(int waiting READ waiting NOTIFY changed)
    Q_PROPERTY(QVariantMap usage READ usage NOTIFY changed)
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    // The only session the closed island shows; empty for all of them.
    Q_PROPERTY(QString focusKey READ focusKey WRITE setFocusKey NOTIFY focusKeyChanged)
public:
    explicit Bridge(QObject *parent = nullptr) : QObject(parent)
    {
        qRegisterMetaType<SessionModel *>();
        connect(&m_sock, &QLocalSocket::connected, this, [this] {
            subscribe();
            emit connectedChanged();
        });
        connect(&m_sock, &QLocalSocket::disconnected, this, [this] {
            m_known.clear();
            m_first = true;
            m_sessions.update({});
            emit changed();
            emit connectedChanged();
        });
        connect(&m_sock, &QLocalSocket::readyRead, this, &Bridge::read);
        connect(&m_retry, &QTimer::timeout, this, &Bridge::open);
        m_retry.start(2000);
        QTimer::singleShot(0, this, &Bridge::open);
    }
    // The socket reports its end while the members it would touch are already gone.
    ~Bridge() override { m_sock.disconnect(this); }

    SessionModel *sessions() { return &m_sessions; }
    int count() const { return m_sessions.rowCount(); }
    bool connected() const { return m_sock.state() == QLocalSocket::ConnectedState; }
    QVariantMap usage() const { return m_usage; }
    QString focusKey() const { return m_focus; }
    void setFocusKey(const QString &key)
    {
        if (key == m_focus)
            return;
        m_focus = key;
        emit focusKeyChanged();
    }
    // Whether questions may be answered from the island.
    void setAnswers(bool on)
    {
        if (on == m_answers)
            return;
        m_answers = on;
        // The daemon reads this when subscribing.
        if (connected())
            m_sock.disconnectFromServer();
        QTimer::singleShot(100, this, &Bridge::open);
    }

    QStringList agentIds() const
    {
        QStringList ids;
        for (const auto &r : m_sessions.rows())
            if (!ids.contains(r["agent"].toString()))
                ids << r["agent"].toString();
        return ids;
    }
    int waiting() const
    {
        int n = 0;
        for (const auto &r : m_sessions.rows())
            n += r["state"].toString() == "waiting";
        return n;
    }
    // What matters most right now: waiting before errors before work, newest first.
    QVariantMap headline() const
    {
        static const QStringList order{"waiting", "error", "tool", "thinking"};
        const QVariantMap *best = nullptr;
        for (const auto &r : m_sessions.rows()) {
            const auto rank = order.indexOf(r["state"].toString());
            if (rank < 0 || (!m_focus.isEmpty() && rank > 1 && SessionModel::keyOf(r) != m_focus))
                continue;
            if (!best) {
                best = &r;
                continue;
            }
            const auto bestRank = order.indexOf((*best)["state"].toString());
            if (rank < bestRank || (rank == bestRank && r["since"].toDouble() > (*best)["since"].toDouble()))
                best = &r;
        }
        return best ? *best : QVariantMap();
    }

    Q_INVOKABLE bool instruct(const QString &agent, const QString &session, const QString &text)
    {
        if (text.trimmed().isEmpty())
            return false;
        return send({{"type", "instruct"}, {"agent", agent}, {"session", session}, {"text", text}});
    }
    Q_INVOKABLE bool key(const QString &agent, const QString &session, const QString &key)
    {
        return send({{"type", "key"}, {"agent", agent}, {"session", session}, {"key", key}});
    }
    Q_INVOKABLE bool decide(const QString &agent, const QString &session, double id, const QVariantMap &decision)
    {
        return send({{"type", "answer"},
                     {"agent", agent},
                     {"session", session},
                     {"id", id},
                     {"decision", decision.isEmpty() ? QJsonValue() : QJsonObject::fromVariantMap(decision)}});
    }
    Q_INVOKABLE bool dismiss(const QString &agent, const QString &session)
    {
        return send({{"type", "dismiss"}, {"agent", agent}, {"session", session}});
    }

signals:
    void changed();
    void connectedChanged();
    void focusKeyChanged();
    // A session started waiting, failed or finished.
    void attention(const QVariantMap &session);

private:
    static QString path()
    {
        const QString dir = qEnvironmentVariable("XDG_RUNTIME_DIR");
        return dir.isEmpty() ? QString("/tmp/perch-%1.sock").arg(getuid()) : dir + "/perch.sock";
    }
    void open()
    {
        if (m_sock.state() == QLocalSocket::UnconnectedState)
            m_sock.connectToServer(path());
    }
    void subscribe() { send({{"type", "subscribe"}, {"answers", m_answers}}); }
    bool send(const QJsonObject &msg)
    {
        if (!connected())
            return false;
        m_sock.write(QJsonDocument(msg).toJson(QJsonDocument::Compact) + '\n');
        return true;
    }

    void read()
    {
        // Only the newest snapshot matters.
        QByteArray last;
        while (m_sock.canReadLine())
            last = m_sock.readLine();
        const auto obj = QJsonDocument::fromJson(last).object();
        if (obj["type"].toString() != "snapshot")
            return;
        m_usage = obj["usage"].toObject().toVariantMap();
        m_sessions.update(obj["sessions"].toArray());

        QHash<QString, QString> now;
        QList<QVariantMap> news;
        for (const auto &r : m_sessions.rows()) {
            const QString key = SessionModel::keyOf(r), state = r["state"].toString();
            now[key] = state;
            // The first snapshot is the past, not news.
            if (!m_first && m_known.value(key) != state
                && (state == "waiting" || state == "error" || state == "done"))
                news << r;
        }
        m_known = now;
        m_first = false;
        if (!m_focus.isEmpty() && !now.contains(m_focus))
            setFocusKey({});
        emit changed();
        for (const auto &r : news)
            emit attention(r);
    }

    QLocalSocket m_sock;
    QTimer m_retry;
    SessionModel m_sessions;
    QVariantMap m_usage;
    QHash<QString, QString> m_known;
    QString m_focus;
    bool m_first = true;
    bool m_answers = true;
};
