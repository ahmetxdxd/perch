#pragma once
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QObject>
#include <QStandardPaths>
#include <QUrl>
#include <QVariantList>

// Files parked in the island. Only their paths are kept; the files stay where they are.
class FileTray : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList files READ files NOTIFY changed)
public:
    explicit FileTray(const QString &file = defaultFile(), QObject *parent = nullptr) : QObject(parent), m_file(file)
    {
        QFile f(m_file);
        if (f.open(QIODevice::ReadOnly))
            for (const auto &line : QString::fromUtf8(f.readAll()).split('\n', Qt::SkipEmptyParts))
                m_paths << line;
    }
    QVariantList files() const
    {
        static const QMimeDatabase db;
        QVariantList out;
        for (const auto &p : m_paths) {
            const QFileInfo info(p);
            if (!info.exists())
                continue;
            const QString mime = info.isDir() ? "inode/directory" : db.mimeTypeForFile(info).name();
            out << QVariantMap{{"path", p},
                               {"name", info.fileName()},
                               {"url", QUrl::fromLocalFile(p).toString(QUrl::FullyEncoded)},
                               {"image", mime.startsWith("image/")},
                               {"dir", info.isDir()},
                               {"ext", info.suffix().left(4).toUpper()}};
        }
        return out;
    }
    Q_INVOKABLE int add(const QList<QUrl> &urls)
    {
        int n = 0;
        for (const auto &u : urls) {
            const QString p = u.toLocalFile();
            if (p.isEmpty() || !QFileInfo::exists(p) || m_paths.contains(p) || m_paths.size() >= 40)
                continue;
            m_paths << p;
            ++n;
        }
        if (n)
            save();
        return n;
    }
    Q_INVOKABLE void remove(const QString &path)
    {
        if (m_paths.removeAll(path))
            save();
    }
    Q_INVOKABLE void clear()
    {
        m_paths.clear();
        save();
    }
    Q_INVOKABLE void open(const QString &path) { QDesktopServices::openUrl(QUrl::fromLocalFile(path)); }
    Q_INVOKABLE void openFolder(const QString &path)
    {
        QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath()));
    }

signals:
    void changed();

private:
    static QString defaultFile()
    {
        return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/perch/tray.txt";
    }
    void save()
    {
        QDir().mkpath(QFileInfo(m_file).absolutePath());
        QFile f(m_file);
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate))
            f.write(m_paths.join('\n').toUtf8());
        emit changed();
    }
    QString m_file;
    QStringList m_paths;
};
