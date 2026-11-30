#pragma once
#include <QDateTime>
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <QVariantList>
#include "agentscan.h"

// Quick questions: runs the user's own command line agent once and shows its answer.
class Assistant : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList agents READ agents NOTIFY agentsChanged)
    Q_PROPERTY(QVariantList messages READ messages NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString attachment READ attachment NOTIFY changed)
public:
    explicit Assistant(QObject *parent = nullptr) : QObject(parent)
    {
        m_flush.setSingleShot(true);
        m_flush.setInterval(60);
        connect(&m_flush, &QTimer::timeout, this, &Assistant::changed);
    }
    ~Assistant() override { stop(); }

    QVariantList agents() const { return m_agents; }
    QVariantList messages() const { return m_messages; }
    bool busy() const { return m_proc != nullptr; }
    QString attachment() const { return m_attachment; }

    // Finds out what can be asked; called when the page opens.
    Q_INVOKABLE void refresh()
    {
        QVariantList list;
        for (const auto &[id, name] : {std::pair{"claude", "Claude"}, {"codex", "Codex"}, {"gemini", "Gemini"},
                                       {"opencode", "OpenCode"}})
            if (!AgentScan::findProgram(id).isEmpty())
                list << QVariantMap{{"id", id}, {"label", name}};
        for (const auto &model : std::as_const(m_models))
            list << QVariantMap{{"id", "ollama:" + model}, {"label", model}};
        if (list != m_agents) {
            m_agents = list;
            emit agentsChanged();
        }
        listModels();
    }

    Q_INVOKABLE void send(const QString &agent, const QString &text, const QString &dir)
    {
        const QString prompt = text.trimmed();
        if (prompt.isEmpty() || busy())
            return;
        if (agent != m_agent) {
            m_agent = agent;
            m_resume.clear();
        }
        QString question = prompt;
        if (!m_attachment.isEmpty() && agent == "claude")
            question += "\n\nLook at this screenshot: " + m_attachment;
        m_messages << QVariantMap{{"who", "user"}, {"text", prompt}, {"image", m_attachment}};
        m_messages << QVariantMap{{"who", agent.section(':', 0, 0)}, {"text", ""}, {"error", false}};
        const QString image = agent == "claude" ? m_attachment : QString();
        m_attachment.clear();
        start(agent, question, image, dir);
        emit changed();
    }
    Q_INVOKABLE void stop()
    {
        if (!m_proc)
            return;
        auto *p = m_proc;
        m_proc = nullptr;
        p->disconnect(this);
        connect(p, &QProcess::finished, p, &QObject::deleteLater);
        p->terminate();
        QTimer::singleShot(2000, p, &QProcess::kill);
        if (!QCoreApplication::closingDown())
            emit changed();
        else
            p->waitForFinished(500);
    }
    Q_INVOKABLE void clear()
    {
        stop();
        m_messages.clear();
        m_resume.clear();
        m_attachment.clear();
        emit changed();
    }
    Q_INVOKABLE void dropAttachment()
    {
        QFile::remove(m_attachment);
        m_attachment.clear();
        emit changed();
    }
    // Lets the user pick a part of the screen (Spectacle, or grim and slurp).
    Q_INVOKABLE void takeScreenshot()
    {
        const QString file = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)
                             + QString("/perch-%1.png").arg(QDateTime::currentMSecsSinceEpoch());
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p, file] {
            p->deleteLater();
            if (QFile::exists(file)) {
                QFile::setPermissions(file, QFile::ReadOwner | QFile::WriteOwner);
                m_attachment = file;
            }
            emit changed();
            emit screenshotDone();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p] {
            p->deleteLater();
            emit screenshotDone();
        });
        if (!QStandardPaths::findExecutable("spectacle").isEmpty())
            p->start("spectacle", {"--region", "--background", "--nonotify", "--output", file});
        else
            p->start("sh", {"-c", "grim -g \"$(slurp)\" \"$1\"", "sh", file});
    }

    static QString stripAnsi(QString s)
    {
        static const QRegularExpression re("\x1b(?:\\[[0-9;?]*[ -/]*[@-~]|\\][^\x07]*\x07|[@-_])|\r");
        return s.remove(re);
    }

signals:
    void changed();
    void agentsChanged();
    void screenshotDone();

private:
    void start(const QString &agent, const QString &question, const QString &image, const QString &dir)
    {
        QString program = agent.section(':', 0, 0);
        QStringList args;
        m_json = agent == "claude";
        bool viaStdin = true;
        if (agent == "claude") {
            args << "-p" << "--output-format" << "stream-json" << "--verbose" << "--include-partial-messages";
            if (!m_resume.isEmpty())
                args << "--resume" << m_resume;
            if (!image.isEmpty())
                args << "--allowedTools" << "Read(/" + image + ")";
        } else if (agent == "codex") {
            args << "exec" << "--skip-git-repo-check" << "--sandbox" << "read-only" << "-";
        } else if (agent == "gemini") {
            args << "-p" << question;
            viaStdin = false;
        } else if (agent == "opencode") {
            args << "run" << "--" << question;
            viaStdin = false;
        } else if (program == "ollama") {
            args << "run" << agent.section(':', 1);
        }

        m_proc = new QProcess(this);
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert("PERCH_SKIP", "1");
        env.insert("NO_COLOR", "1");
        // Perch may itself have been started from inside an agent.
        env.remove("CLAUDECODE");
        m_proc->setProcessEnvironment(env);
        m_proc->setWorkingDirectory(!dir.isEmpty() && QDir(dir).exists() ? dir : QDir::homePath());
        m_buffer.clear();
        m_errors.clear();
        connect(m_proc, &QProcess::readyReadStandardOutput, this, [this] { read(m_proc->readAllStandardOutput()); });
        connect(m_proc, &QProcess::readyReadStandardError, this, [this] {
            m_errors = (m_errors + m_proc->readAllStandardError()).right(4000);
        });
        connect(m_proc, &QProcess::finished, this, [this](int code) { finish(code); });
        connect(m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) {
                m_errors = m_proc->errorString().toUtf8();
                finish(127);
            }
        });
        const QString path = AgentScan::findProgram(program);
        m_proc->start(path.isEmpty() ? program : path, args);
        if (viaStdin)
            m_proc->write(question.toUtf8());
        m_proc->closeWriteChannel();
    }

    void read(const QByteArray &data)
    {
        if (!m_json) {
            m_buffer += data;
            return setAnswer(stripAnsi(QString::fromUtf8(m_buffer)).trimmed());
        }
        m_buffer += data;
        qsizetype nl;
        while ((nl = m_buffer.indexOf('\n')) >= 0) {
            const auto o = QJsonDocument::fromJson(m_buffer.left(nl)).object();
            m_buffer.remove(0, nl + 1);
            const QString type = o["type"].toString();
            if (type == "stream_event") {
                const auto ev = o["event"].toObject();
                if (ev["type"].toString() == "content_block_delta")
                    setAnswer(answer() + ev["delta"].toObject()["text"].toString());
            } else if (type == "result") {
                m_resume = o["session_id"].toString();
                const QString text = o["result"].toString();
                if (!text.isEmpty())
                    setAnswer(text);
                if (o["is_error"].toBool())
                    markError();
            }
        }
    }
    void finish(int code)
    {
        auto *p = m_proc;
        m_proc = nullptr;
        p->deleteLater();
        if (answer().isEmpty()) {
            const QString err = stripAnsi(QString::fromUtf8(m_errors)).trimmed();
            setAnswer(err.isEmpty() ? QString("No answer (exit code %1)").arg(code) : err);
            markError();
        }
        emit changed();
    }

    QString answer() const { return m_messages.isEmpty() ? QString() : m_messages.last().toMap()["text"].toString(); }
    void setAnswer(const QString &text)
    {
        if (m_messages.isEmpty())
            return;
        auto m = m_messages.last().toMap();
        m["text"] = text;
        m_messages.last() = m;
        // Text arrives in many small pieces; repaint a few times per second.
        if (!m_flush.isActive())
            m_flush.start();
    }
    void markError()
    {
        auto m = m_messages.last().toMap();
        m["error"] = true;
        m_messages.last() = m;
    }

    void listModels()
    {
        const QString ollama = AgentScan::findProgram("ollama");
        if (ollama.isEmpty() || m_listing)
            return;
        m_listing = true;
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] {
            p->deleteLater();
            m_listing = false;
            QStringList models;
            for (const auto &line : QString::fromUtf8(p->readAllStandardOutput()).split('\n').mid(1))
                if (!line.trimmed().isEmpty() && models.size() < 4)
                    models << line.section(' ', 0, 0);
            if (models != m_models) {
                m_models = models;
                refresh();
            }
        });
        connect(p, &QProcess::errorOccurred, this, [this, p] {
            m_listing = false;
            p->deleteLater();
        });
        p->start(ollama, {"list"});
    }

    QProcess *m_proc = nullptr;
    QTimer m_flush;
    QVariantList m_agents, m_messages;
    QStringList m_models;
    QByteArray m_buffer, m_errors;
    QString m_agent, m_resume, m_attachment;
    bool m_json = false;
    bool m_listing = false;
};
