#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QObject>
#include <QVariantMap>

// Desktop notifications. Each kind replaces its previous one.
class Notifier : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    void send(const QString &kind, const QString &title, const QString &body, bool urgent, const QString &sound)
    {
        QVariantMap hints{{"desktop-entry", "perch"}, {"urgency", QVariant::fromValue<uchar>(urgent ? 2 : 1)}};
        // A name from the sound theme, or a file
        if (sound.isEmpty())
            hints["suppress-sound"] = true;
        else
            hints[sound.startsWith('/') ? "sound-file" : "sound-name"] = sound;
        auto msg = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                                  "org.freedesktop.Notifications", "Notify");
        msg.setArguments({"Perch", m_ids.value(kind, 0u), "perch", title, body.toHtmlEscaped(), QStringList(), hints,
                          urgent ? 0 : 6000});
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, kind](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            QDBusPendingReply<uint> id = *c;
            if (!id.isError())
                m_ids[kind] = id.value();
        });
    }
    // Takes a notification back, for example once the question was answered.
    void close(const QString &kind)
    {
        const uint id = m_ids.take(kind);
        if (!id)
            return;
        auto msg = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                                  "org.freedesktop.Notifications", "CloseNotification");
        msg.setArguments({id});
        QDBusConnection::sessionBus().asyncCall(msg);
    }

private:
    QHash<QString, uint> m_ids;
};
