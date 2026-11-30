#pragma once
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QObject>
#include <QStorageInfo>
#include <QTimer>

// Processor, memory, disk, network and temperature, from /proc and /sys.
class SysInfo : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(double cpu READ cpu NOTIFY changed)
    Q_PROPERTY(QVariantList cpuHistory READ cpuHistory NOTIFY changed)
    Q_PROPERTY(double ramPercent READ ramPercent NOTIFY changed)
    Q_PROPERTY(double ramUsedGb READ ramUsedGb NOTIFY changed)
    Q_PROPERTY(double ramTotalGb READ ramTotalGb NOTIFY changed)
    Q_PROPERTY(double diskPercent READ diskPercent NOTIFY changed)
    Q_PROPERTY(double diskUsedGb READ diskUsedGb NOTIFY changed)
    Q_PROPERTY(double diskTotalGb READ diskTotalGb NOTIFY changed)
    Q_PROPERTY(double netDown READ netDown NOTIFY changed)
    Q_PROPERTY(double netUp READ netUp NOTIFY changed)
    Q_PROPERTY(double tempC READ tempC NOTIFY changed)
    Q_PROPERTY(bool hasTemp READ hasTemp NOTIFY changed)
public:
    explicit SysInfo(QObject *parent = nullptr) : QObject(parent)
    {
        m_timer.setInterval(2000);
        connect(&m_timer, &QTimer::timeout, this, &SysInfo::sample);
        m_tempFile = findSensor();
    }
    bool active() const { return m_timer.isActive(); }
    // Only measures while somebody looks.
    void setActive(bool on)
    {
        if (on == active())
            return;
        if (on) {
            m_clock.invalidate();
            sample();
            QTimer::singleShot(400, this, [this] { if (active()) sample(); });
            m_timer.start();
        } else {
            m_timer.stop();
        }
        emit activeChanged();
    }
    double cpu() const { return m_cpu; }
    QVariantList cpuHistory() const { return m_history; }
    double ramPercent() const { return m_ramTotal > 0 ? m_ramUsed / m_ramTotal * 100 : 0; }
    double ramUsedGb() const { return m_ramUsed; }
    double ramTotalGb() const { return m_ramTotal; }
    double diskPercent() const { return m_diskTotal > 0 ? m_diskUsed / m_diskTotal * 100 : 0; }
    double diskUsedGb() const { return m_diskUsed; }
    double diskTotalGb() const { return m_diskTotal; }
    double netDown() const { return m_down; }
    double netUp() const { return m_up; }
    double tempC() const { return m_temp; }
    bool hasTemp() const { return !m_tempFile.isEmpty(); }

    Q_INVOKABLE static QString formatRate(double bytes, bool compact = false)
    {
        static const char *units[] = {"B", "K", "M", "G"};
        int u = 0;
        while (bytes >= 1000 && u < 3) {
            bytes /= 1024;
            ++u;
        }
        const QString n = QString::number(bytes, 'f', u > 0 && bytes < 10 ? 1 : 0);
        return compact ? n + units[u] : n + ' ' + units[u] + (u ? "B/s" : "/s");
    }

signals:
    void changed();
    void activeChanged();

private:
    static QByteArray slurp(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }

    // The processor's own sensor; the generic ACPI one only if there is nothing better.
    static QString findSensor()
    {
        QString fallback;
        for (const auto &hw : QDir("/sys/class/hwmon").entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString dir = "/sys/class/hwmon/" + hw + '/';
            const QByteArray name = slurp(dir + "name").trimmed();
            if (!QFile::exists(dir + "temp1_input"))
                continue;
            if (name == "coretemp" || name == "k10temp" || name == "zenpower" || name == "cpu_thermal")
                return dir + "temp1_input";
            if (name == "acpitz")
                fallback = dir + "temp1_input";
        }
        return fallback;
    }

    void sample()
    {
        const auto cpu = slurp("/proc/stat").split('\n').value(0).simplified().split(' ');
        qint64 total = 0;
        // guest time (9, 10) is already part of user time
        for (int i = 1; i < qMin<qsizetype>(cpu.size(), 9); ++i)
            total += cpu[i].toLongLong();
        const qint64 idle = cpu.value(4).toLongLong() + cpu.value(5).toLongLong();
        if (m_total > 0 && total > m_total)
            m_cpu = qBound(0.0, 100.0 * (1.0 - double(idle - m_idle) / double(total - m_total)), 100.0);
        m_total = total;
        m_idle = idle;
        m_history << m_cpu;
        if (m_history.size() > 60)
            m_history.removeFirst();

        double avail = 0;
        for (const auto &line : slurp("/proc/meminfo").split('\n')) {
            const double gb = line.simplified().split(' ').value(1).toDouble() / 1024 / 1024;
            if (line.startsWith("MemTotal:"))
                m_ramTotal = gb;
            else if (line.startsWith("MemAvailable:"))
                avail = gb;
        }
        m_ramUsed = m_ramTotal - avail;

        const QStorageInfo disk(QDir::homePath());
        m_diskTotal = disk.bytesTotal() / 1e9;
        m_diskUsed = (disk.bytesTotal() - disk.bytesAvailable()) / 1e9;

        qint64 rx = 0, tx = 0;
        for (const auto &line : slurp("/proc/net/dev").split('\n')) {
            const auto colon = line.indexOf(':');
            if (colon < 0 || isVirtual(line.left(colon).trimmed()))
                continue;
            const auto f = line.mid(colon + 1).simplified().split(' ');
            rx += f.value(0).toLongLong();
            tx += f.value(8).toLongLong();
        }
        if (m_clock.isValid()) {
            const double sec = qMax(0.05, m_clock.elapsed() / 1000.0);
            m_down = qMax(0.0, (rx - m_rx) / sec);
            m_up = qMax(0.0, (tx - m_tx) / sec);
        }
        m_rx = rx;
        m_tx = tx;
        m_clock.start();

        if (hasTemp())
            m_temp = slurp(m_tempFile).trimmed().toDouble() / 1000;
        emit changed();
    }
    static bool isVirtual(const QByteArray &name)
    {
        for (const char *p : {"lo", "veth", "virbr", "vnet", "docker", "br-", "tun", "tap", "wg"})
            if (name.startsWith(p))
                return true;
        return false;
    }

    QTimer m_timer;
    QElapsedTimer m_clock;
    QString m_tempFile;
    QVariantList m_history;
    qint64 m_total = 0, m_idle = 0, m_rx = 0, m_tx = 0;
    double m_cpu = 0, m_ramUsed = 0, m_ramTotal = 0, m_diskUsed = 0, m_diskTotal = 0;
    double m_down = 0, m_up = 0, m_temp = 0;
};
