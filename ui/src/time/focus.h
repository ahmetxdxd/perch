#pragma once
#include <QDateTime>
#include <QObject>
#include <QTimer>

// Focus timer with breaks, and a guard that speaks up when the active window looks
// like a distraction.
class Focus : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(bool paused READ paused NOTIFY changed)
    Q_PROPERTY(int remaining READ remaining NOTIFY tick)
    Q_PROPERTY(double progress READ progress NOTIFY tick)
    Q_PROPERTY(int rounds READ rounds NOTIFY changed)
public:
    explicit Focus(QObject *parent = nullptr) : QObject(parent)
    {
        m_timer.setInterval(250);
        connect(&m_timer, &QTimer::timeout, this, [this] {
            const int left = remaining();
            if (left != m_shown) {
                m_shown = left;
                emit tick();
            }
            if (left <= 0)
                finish();
        });
    }
    QString phase() const { return m_phase; }
    bool running() const { return !m_phase.isEmpty(); }
    bool paused() const { return m_pausedLeft > 0; }
    int rounds() const { return m_rounds; }
    int remaining() const
    {
        if (!running())
            return 0;
        const qint64 ms = paused() ? m_pausedLeft : m_end - QDateTime::currentMSecsSinceEpoch();
        return int(qMax<qint64>(0, (ms + 999) / 1000));
    }
    double progress() const { return m_total > 0 && running() ? 1.0 - double(remaining()) / m_total : 0; }

    Q_INVOKABLE void startFocus(int minutes) { start("focus", minutes); }
    Q_INVOKABLE void startBreak(int minutes) { start("break", minutes); }
    Q_INVOKABLE void pause()
    {
        if (!running())
            return;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        if (paused()) {
            m_end = now + m_pausedLeft;
            m_pausedLeft = 0;
            m_timer.start();
        } else {
            m_pausedLeft = qMax<qint64>(1, m_end - now);
            m_timer.stop();
        }
        emit changed();
        emit tick();
    }
    Q_INVOKABLE void stop()
    {
        m_phase.clear();
        m_pausedLeft = 0;
        m_timer.stop();
        emit changed();
        emit tick();
    }

    // Called with the title of every window the user goes to.
    void look(const QString &title, const QString &words)
    {
        if (m_phase != "focus" || paused())
            return;
        const QString hit = distraction(title, words);
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        if (hit.isEmpty() || now - m_lastNudge < 60000)
            return;
        m_lastNudge = now;
        emit nudge(hit);
    }
    static QString distraction(const QString &title, const QString &words)
    {
        for (const auto &w : words.split(',', Qt::SkipEmptyParts))
            if (!w.trimmed().isEmpty() && title.contains(w.trimmed(), Qt::CaseInsensitive))
                return w.trimmed();
        return {};
    }

signals:
    void changed();
    void tick();
    void finished(const QString &phase);
    void nudge(const QString &word);

private:
    void start(const QString &phase, int minutes)
    {
        m_phase = phase;
        m_total = qBound(1, minutes, 600) * 60;
        m_end = QDateTime::currentMSecsSinceEpoch() + qint64(m_total) * 1000;
        m_pausedLeft = 0;
        m_shown = -1;
        m_lastNudge = 0;
        m_timer.start();
        emit changed();
        emit tick();
    }
    void finish()
    {
        const QString done = m_phase;
        if (done == "focus")
            ++m_rounds;
        stop();
        emit finished(done);
    }

    QTimer m_timer;
    QString m_phase;
    qint64 m_end = 0, m_pausedLeft = 0, m_lastNudge = 0;
    int m_total = 0, m_shown = -1, m_rounds = 0;
};
