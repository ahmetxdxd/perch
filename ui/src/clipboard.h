#pragma once
#include <QObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantList>

// Clipboard history of texts, kept in memory only. Uses wl-clipboard, because a
// Wayland client may not read the clipboard while it has no focus. Copies that a
// password manager marks as sensitive are skipped.
class Clipboard : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList items READ items NOTIFY changed)
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit Clipboard(QObject *parent = nullptr) : QObject(parent)
    {
        m_paste = QStandardPaths::findExecutable("wl-paste");
        connect(&m_watch, &QProcess::readyReadStandardOutput, this, [this] {
            m_buffer += m_watch.readAllStandardOutput();
            qsizetype nl;
            while ((nl = m_buffer.indexOf('\n')) >= 0) {
                add(QString::fromUtf8(QByteArray::fromBase64(m_buffer.left(nl))));
                m_buffer.remove(0, nl + 1);
            }
        });
        connect(&m_watch, &QProcess::finished, this, [this] {
            if (m_on)
                QTimer::singleShot(5000, this, &Clipboard::start);
        });
    }
    ~Clipboard() override { setEnabled(false); }

    bool available() const { return !m_paste.isEmpty(); }
    QStringList items() const { return m_items; }
    void setEnabled(bool on)
    {
        if (on == m_on)
            return;
        m_on = on;
        if (on) {
            start();
        } else {
            m_watch.kill();
            m_watch.waitForFinished(300);
            m_items.clear();
            emit changed();
        }
    }
    Q_INVOKABLE void copy(const QString &text)
    {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, p, &QObject::deleteLater);
        p->start("wl-copy", {"--type", "text/plain;charset=utf-8"});
        p->write(text.toUtf8());
        p->closeWriteChannel();
    }
    Q_INVOKABLE void remove(int i)
    {
        if (i < 0 || i >= m_items.size())
            return;
        m_items.removeAt(i);
        emit changed();
    }
    Q_INVOKABLE void clear()
    {
        m_items.clear();
        emit changed();
    }

    void add(const QString &text)
    {
        if (text.trimmed().isEmpty() || (!m_items.isEmpty() && m_items.first() == text))
            return;
        m_items.removeAll(text);
        m_items.prepend(text);
        if (m_items.size() > 30)
            m_items.removeLast();
        emit changed();
    }

signals:
    void changed();

private:
    void start()
    {
        if (!m_on || !available() || m_watch.state() != QProcess::NotRunning)
            return;
        m_buffer.clear();
        // One base64 line per copied text. Older wl-clipboard versions do not set
        // CLIPBOARD_STATE, so the list of types is checked as well.
        const QString script = "if [ \"$CLIPBOARD_STATE\" = sensitive ] || "
                               "wl-paste --list-types 2>/dev/null | grep -q x-kde-passwordManagerHint; "
                               "then cat >/dev/null; else head -c 20000 | base64 -w0; echo; cat >/dev/null; fi";
        m_watch.start(m_paste, {"--no-newline", "--type", "text", "--watch", "sh", "-c", script});
    }

    QString m_paste;
    QProcess m_watch;
    QByteArray m_buffer;
    QStringList m_items;
    bool m_on = false;
};
