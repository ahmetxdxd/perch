#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QObject>
#include <QVariantMap>

// The laptop battery, from UPower.
class Battery : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool present READ present NOTIFY changed)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    Q_PROPERTY(bool charging READ charging NOTIFY changed)
public:
    explicit Battery(QObject *parent = nullptr) : QObject(parent)
    {
        QDBusConnection::systemBus().connect(kService, kPath, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                                             this, SLOT(refresh()));
        refresh();
    }
    bool present() const { return m_present; }
    int percent() const { return m_percent; }
    bool charging() const { return m_charging; }

signals:
    void changed();
    void low();

public slots:
    void refresh()
    {
        auto msg = QDBusMessage::createMethodCall(kService, kPath, "org.freedesktop.DBus.Properties", "GetAll");
        msg.setArguments({QString("org.freedesktop.UPower.Device")});
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 3000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            QDBusPendingReply<QVariantMap> r = *c;
            if (r.isError())
                return;
            const auto p = r.value();
            const int before = m_percent;
            const uint state = p.value("State").toUInt();
            m_present = p.value("IsPresent").toBool() && p.value("Type").toUInt() == 2;
            m_percent = qRound(p.value("Percentage").toDouble());
            m_charging = state == 1 || state == 4 || state == 5; // charging, full, pending charge
            emit changed();
            for (int mark : {20, 10, 5})
                if (m_present && !m_charging && before > mark && m_percent <= mark)
                    return emit low();
        });
    }

private:
    static constexpr auto kService = "org.freedesktop.UPower";
    static constexpr auto kPath = "/org/freedesktop/UPower/devices/DisplayDevice";
    bool m_present = false;
    bool m_charging = false;
    int m_percent = 0;
};
