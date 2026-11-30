#pragma once
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

// Wi-Fi (NetworkManager) and Bluetooth (BlueZ) switches.
class Radios : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active MEMBER m_active WRITE setActive)
    Q_PROPERTY(bool hasWifi READ hasWifi NOTIFY changed)
    Q_PROPERTY(bool wifi READ wifi NOTIFY changed)
    Q_PROPERTY(QString network READ network NOTIFY changed)
    Q_PROPERTY(bool hasBluetooth READ hasBluetooth NOTIFY changed)
    Q_PROPERTY(bool bluetooth READ bluetooth NOTIFY changed)
    Q_PROPERTY(QString device READ device NOTIFY changed)
public:
    using Interfaces = QMap<QString, QVariantMap>;
    using Objects = QMap<QDBusObjectPath, Interfaces>;

    explicit Radios(QObject *parent = nullptr) : QObject(parent)
    {
        connect(&m_timer, &QTimer::timeout, this, &Radios::refresh);
        m_timer.setInterval(4000);
    }
    // Only polls while somebody looks.
    void setActive(bool on)
    {
        if (on == m_active)
            return;
        m_active = on;
        if (on) {
            refresh();
            m_timer.start();
        } else {
            m_timer.stop();
        }
    }
    bool hasWifi() const { return m_hasWifi; }
    bool wifi() const { return m_wifi; }
    QString network() const { return m_network; }
    bool hasBluetooth() const { return !m_adapter.isEmpty(); }
    bool bluetooth() const { return m_bluetooth; }
    QString device() const { return m_device; }

    Q_INVOKABLE void toggleWifi()
    {
        m_wifi = !m_wifi;
        emit changed();
        set(kNm, kNmPath, kNm, "WirelessEnabled", m_wifi);
    }
    Q_INVOKABLE void toggleBluetooth()
    {
        m_bluetooth = !m_bluetooth;
        emit changed();
        set("org.bluez", m_adapter, "org.bluez.Adapter1", "Powered", m_bluetooth);
    }
    // The desktop's own pages, to pick a network or pair a device.
    Q_INVOKABLE void openSettings(const QString &what)
    {
        const bool bt = what == "bluetooth";
        const QString kde = QStandardPaths::findExecutable("systemsettings");
        const QString gnome = QStandardPaths::findExecutable("gnome-control-center");
        if (!kde.isEmpty())
            QProcess::startDetached(kde, {bt ? "kcm_bluetooth" : "kcm_networkmanagement"});
        else if (!gnome.isEmpty())
            QProcess::startDetached(gnome, {bt ? "bluetooth" : "wifi"});
    }

signals:
    void changed();

private:
    static constexpr auto kNm = "org.freedesktop.NetworkManager";
    static constexpr auto kNmPath = "/org/freedesktop/NetworkManager";

    template<typename T, typename F> void call(const QDBusMessage &msg, F then)
    {
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 3000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [then](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            QDBusPendingReply<T> r = *c;
            if (!r.isError())
                then(r.value());
        });
    }
    void set(const QString &service, const QString &path, const char *iface, const char *name, bool on)
    {
        auto msg = QDBusMessage::createMethodCall(service, path, "org.freedesktop.DBus.Properties", "Set");
        msg.setArguments({QString(iface), QString(name), QVariant::fromValue(QDBusVariant(on))});
        // An error (no permission, blocked by a switch) shows up in the next refresh.
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *c) {
            c->deleteLater();
            QTimer::singleShot(600, this, &Radios::refresh);
        });
    }
    static QDBusMessage getAll(const QString &path, const QString &iface)
    {
        auto msg = QDBusMessage::createMethodCall(kNm, path, "org.freedesktop.DBus.Properties", "GetAll");
        msg.setArguments({iface});
        return msg;
    }

    void refresh()
    {
        call<QVariantMap>(getAll(kNmPath, kNm), [this](const QVariantMap &p) {
            m_wifi = p.value("WirelessEnabled").toBool();
            m_hasWifi = p.value("WirelessHardwareEnabled").toBool() && hasWirelessDevice(p);
            const QString primary = p.value("PrimaryConnection").value<QDBusObjectPath>().path();
            if (primary.size() <= 1) {
                m_network.clear();
                return emit changed();
            }
            call<QVariantMap>(getAll(primary, "org.freedesktop.NetworkManager.Connection.Active"),
                              [this](const QVariantMap &c) {
                                  m_network = c.value("Id").toString();
                                  emit changed();
                              });
        });
        call<Objects>(QDBusMessage::createMethodCall("org.bluez", "/", "org.freedesktop.DBus.ObjectManager",
                                                     "GetManagedObjects"),
                      [this](const Objects &objects) { readBluez(objects); });
    }
    // RadioFlags bit 1: a Wi-Fi device exists (NetworkManager 1.38 or newer).
    static bool hasWirelessDevice(const QVariantMap &p)
    {
        return !p.contains("RadioFlags") || (p.value("RadioFlags").toUInt() & 1);
    }
    void readBluez(const Objects &objects)
    {
        m_adapter.clear();
        m_device.clear();
        for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
            if (it->contains("org.bluez.Adapter1") && m_adapter.isEmpty()) {
                m_adapter = it.key().path();
                m_bluetooth = it->value("org.bluez.Adapter1").value("Powered").toBool();
            }
            const auto dev = it->value("org.bluez.Device1");
            if (dev.value("Connected").toBool() && m_device.isEmpty()) {
                m_device = dev.value("Alias").toString();
                const auto bat = it->value("org.bluez.Battery1").value("Percentage");
                if (bat.isValid())
                    m_device += QString(" · %1%").arg(bat.toInt());
            }
        }
        emit changed();
    }

    QTimer m_timer;
    QString m_network, m_device, m_adapter;
    bool m_active = false;
    bool m_hasWifi = false;
    bool m_wifi = false;
    bool m_bluetooth = false;
};
Q_DECLARE_METATYPE(Radios::Interfaces)
Q_DECLARE_METATYPE(Radios::Objects)
