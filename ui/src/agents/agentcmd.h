#pragma once
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QStringList>
#include "agents/agentscan.h"

// How a command line agent is started for a single answer.
struct AgentCommand {
    QString program;
    QStringList args;
    QByteArray input;
    // Claude's answer comes as a stream of JSON objects, the others write plain text.
    bool json = false;

    struct Known {
        QString id, name;
    };
    static const QList<Known> &known()
    {
        static const QList<Known> list{{"claude", "Claude"}, {"hermes", "Hermes"}, {"codex", "Codex"}, {"gemini", "Gemini"},
                                       {"agy", "Antigravity"}, {"opencode", "OpenCode"}};
        return list;
    }
    static QStringList images(const QStringList &files)
    {
        static const QStringList kinds{"png", "jpg", "jpeg", "webp", "gif"};
        QStringList out;
        for (const auto &f : files)
            if (kinds.contains(QFileInfo(f).suffix().toLower()))
                out << f;
        return out;
    }

    // `agent` is an id from above or "ollama:model". With `free` the agent may act without
    // being asked for permission; otherwise it can only do what its own settings allow.
    static AgentCommand make(const QString &agent, QString question, const QStringList &files = {}, bool free = false,
                             const QString &resume = {})
    {
        AgentCommand c;
        const QString name = agent.section(':', 0, 0);
        c.program = AgentScan::findProgram(name);
        if (c.program.isEmpty())
            c.program = name;
        if (!files.isEmpty() && name != "ollama")
            question += "\n\nFiles:\n" + files.join('\n');
        if (agent == "claude") {
            c.json = true;
            c.args << "-p" << "--output-format" << "stream-json" << "--verbose" << "--include-partial-messages";
            if (!resume.isEmpty())
                c.args << "--resume" << resume;
            if (free)
                c.args << "--dangerously-skip-permissions";
            else if (!files.isEmpty())
                c.args << "--settings" << readRules(files);
            c.input = question.toUtf8();
        } else if (agent == "hermes") {
            c.args << "chat" << "-Q" << "--source" << "tool" << "--query-file" << "-";
            if (!resume.isEmpty())
                c.args << "--resume" << resume;
            if (free)
                c.args << "--yolo";
            if (const auto list = images(files); !list.isEmpty())
                c.args << "--image" << list.first();
            c.input = question.toUtf8();
        } else if (agent == "codex") {
            c.args << "exec" << "--skip-git-repo-check" << "--sandbox" << (free ? "workspace-write" : "read-only");
            for (const auto &f : images(files))
                c.args << "--image=" + f;
            c.args << "-";
            c.input = question.toUtf8();
        } else if (agent == "gemini") {
            for (const auto &d : folders(files))
                c.args << "--include-directories" << d;
            if (free)
                c.args << "--approval-mode" << "yolo";
            c.args << "-p" << argument(question);
        } else if (agent == "agy") {
            for (const auto &d : folders(files))
                c.args << "--add-dir" << d;
            if (free)
                c.args << "--dangerously-skip-permissions";
            c.args << "-p" << argument(question);
        } else if (agent == "opencode") {
            c.args << "run";
            if (free)
                c.args << "--auto";
            for (const auto &f : files)
                c.args << "--file=" + f;
            c.args << "--" << question;
        } else if (name == "ollama") {
            // It has no tools, so texts are part of the question.
            for (const auto &f : files) {
                QFile file(f);
                if (QFileInfo(f).isFile() && file.open(QIODevice::ReadOnly)) {
                    const QByteArray head = file.read(100000);
                    question += "\n\n" + QFileInfo(f).fileName() + ":\n" + (head.contains('\0') ? f : QString::fromUtf8(head));
                }
            }
            c.args << "run" << agent.section(':', 1);
            c.input = question.toUtf8();
        }
        return c;
    }
    static QProcessEnvironment environment()
    {
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert("PERCH_SKIP", "1");
        env.insert("NO_COLOR", "1");
        // Perch may itself have been started from inside an agent.
        env.remove("CLAUDECODE");
        return env;
    }
    static QString stripAnsi(QString s)
    {
        static const QRegularExpression re("\x1b(?:\\[[0-9;?]*[ -/]*[@-~]|\\][^\x07]*\x07|[@-_])|\r");
        return s.remove(re);
    }

    // Settings for Claude that allow reading these files and nothing else. As an option
    // `--allowedTools` would split rules at brackets in file names.
    static QString readRules(const QStringList &files)
    {
        static const QRegularExpression special(R"(([\\*?\[\]!#]))");
        QJsonArray allow;
        for (auto f : files) {
            const bool dir = QFileInfo(f).isDir();
            f.replace(special, "\\\\1");
            allow << "Read(/" + f + (dir ? "/**)" : ")");
        }
        return QJsonDocument(QJsonObject{{"permissions", QJsonObject{{"allow", allow}}}}).toJson(QJsonDocument::Compact);
    }

private:
    // Text that could be taken for an option
    static QString argument(const QString &s) { return s.startsWith('-') ? ' ' + s : s; }
    static QStringList folders(const QStringList &files)
    {
        QStringList out;
        for (const auto &f : files) {
            const QString d = QFileInfo(f).isDir() ? f : QFileInfo(f).absolutePath();
            if (!out.contains(d))
                out << d;
        }
        return out;
    }
};
