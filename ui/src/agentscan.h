#pragma once
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantList>

// Which agents this computer has, which of them run, and whether their hooks are set up.
class AgentScan : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList agents READ agents NOTIFY changed)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString message READ message NOTIFY changed)
public:
    explicit AgentScan(QObject *parent = nullptr) : QObject(parent)
    {
        m_timer.setInterval(5000);
        connect(&m_timer, &QTimer::timeout, this, &AgentScan::scan);
        scan();
        readHooks();
    }
    QVariantList agents() const { return m_agents; }
    QString message() const { return m_message; }
    bool active() const { return m_timer.isActive(); }
    void setActive(bool on)
    {
        if (on == active())
            return;
        if (on) {
            scan();
            readHooks();
            m_timer.start();
        } else {
            m_timer.stop();
        }
        emit activeChanged();
    }

    // Finds a program, also in places a desktop session may not have in its PATH.
    static QString findProgram(const QString &name)
    {
        const QString found = QStandardPaths::findExecutable(name);
        if (!found.isEmpty())
            return found;
        const QString home = QDir::homePath();
        return QStandardPaths::findExecutable(
            name, {home + "/.local/bin", home + "/.npm-global/bin", home + "/.cargo/bin", home + "/.bun/bin",
                   home + "/.opencode/bin", home + "/bin", "/usr/local/bin"});
    }

    // Adds or removes the hooks of an agent; perch-hook keeps a backup of the settings.
    Q_INVOKABLE void setHooks(const QString &id, bool on)
    {
        QStringList args{QString(on ? "install-" : "uninstall-") + id};
        if (on && id == "claude")
            args << "--statusline";
        auto *p = new QProcess(this);
        p->setProcessChannelMode(QProcess::MergedChannels);
        connect(p, &QProcess::finished, this, [this, p] {
            p->deleteLater();
            m_message = QString::fromUtf8(p->readAll()).trimmed();
            readHooks();
            emit changed();
        });
        p->start(hookProgram(), args);
    }

signals:
    void changed();
    void activeChanged();

private:
    struct Agent {
        const char *id, *name;
        const char *program;
        bool hooks;
    };
    static const QList<Agent> &catalog()
    {
        static const QList<Agent> list{
            {"claude", "Claude Code", "claude", true}, {"codex", "Codex", "codex", true},
            {"opencode", "OpenCode", "opencode", false}, {"gemini", "Gemini", "gemini", false},
            {"antigravity", "Antigravity", "agy", false}, {"hermes", "Hermes", "hermes", false},
            {"ollama", "Ollama", "ollama", false}, {"aider", "Aider", "aider", false},
            {"cursor", "Cursor", "cursor-agent", false}, {"copilot", "Copilot", "copilot", false},
            {"amp", "Amp", "amp", false},
        };
        return list;
    }

    static QString hookProgram()
    {
        const QString own = QCoreApplication::applicationDirPath() + "/perch-hook";
        return QFile::exists(own) ? own : "perch-hook";
    }

    static QSet<QString> runningPrograms()
    {
        QSet<QString> names;
        for (const auto &pid : QDir("/proc").entryList(QDir::Dirs)) {
            if (!pid[0].isDigit())
                continue;
            QFile f("/proc/" + pid + "/cmdline");
            if (!f.open(QIODevice::ReadOnly))
                continue;
            const auto argv = f.readAll().split('\0');
            names << QString::fromUtf8(argv.value(0)).section('/', -1);
            // Scripts: "node /usr/bin/codex"
            const QString prog = QString::fromUtf8(argv.value(0)).section('/', -1);
            if (prog.startsWith("node") || prog.startsWith("python") || prog == "bun" || prog == "deno")
                names << QString::fromUtf8(argv.value(1)).section('/', -1);
        }
        return names;
    }

    void scan()
    {
        const auto running = runningPrograms();
        QVariantList list;
        for (const auto &a : catalog()) {
            const bool installed = !findProgram(a.program).isEmpty();
            list << QVariantMap{{"id", a.id},
                                {"name", a.name},
                                {"installed", installed},
                                {"running", installed && running.contains(a.program)},
                                {"hooks", a.hooks},
                                {"connected", m_hooks.value(a.id).toBool()}};
        }
        if (list != m_agents) {
            m_agents = list;
            emit changed();
        }
    }
    void readHooks()
    {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] {
            p->deleteLater();
            m_hooks = QJsonDocument::fromJson(p->readAllStandardOutput()).object().toVariantMap();
            scan();
        });
        connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
        p->start(hookProgram(), {"status"});
    }

    QTimer m_timer;
    QVariantList m_agents;
    QVariantMap m_hooks;
    QString m_message;
};
