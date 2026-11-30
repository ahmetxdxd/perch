#pragma once
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>

// One quick note, a plain text file in ~/.local/share/perch.
class Notes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY changed)
public:
    explicit Notes(const QString &file = defaultFile(), QObject *parent = nullptr) : QObject(parent), m_file(file)
    {
        QFile f(m_file);
        if (f.open(QIODevice::ReadOnly))
            m_text = QString::fromUtf8(f.readAll());
        m_timer.setSingleShot(true);
        m_timer.setInterval(800);
        connect(&m_timer, &QTimer::timeout, this, &Notes::save);
    }
    ~Notes() override
    {
        if (m_timer.isActive())
            save();
    }
    QString text() const { return m_text; }
    void setText(const QString &t)
    {
        if (t == m_text)
            return;
        m_text = t;
        m_timer.start();
        emit changed();
    }

signals:
    void changed();

private:
    static QString defaultFile()
    {
        return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/perch/note.txt";
    }
    void save()
    {
        QDir().mkpath(QFileInfo(m_file).absolutePath());
        QSaveFile f(m_file);
        if (f.open(QIODevice::WriteOnly)) {
            f.write(m_text.toUtf8());
            f.commit();
        }
    }
    QString m_file, m_text;
    QTimer m_timer;
};
