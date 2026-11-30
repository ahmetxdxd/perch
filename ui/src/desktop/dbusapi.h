#pragma once
#include <QDBusConnection>
#include <QDBusMessage>
#include <QObject>
#include <functional>

// Remote control: `perch toggle`, `perch open agents`, ... talk to the running island,
// so that the desktop's own shortcuts can be used.
class DbusApi : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.perch.Island")
public:
    static constexpr auto kService = "org.perch.Ui";

    using QObject::QObject;
    // False if an island is already running.
    bool start()
    {
        auto bus = QDBusConnection::sessionBus();
        return bus.registerObject("/Island", this, QDBusConnection::ExportAllSlots) && bus.registerService(kService);
    }
    // False if there is no island, or if it could not do it.
    static bool call(const QString &method, const QVariantList &args = {})
    {
        auto msg = QDBusMessage::createMethodCall(kService, "/Island", "org.perch.Island", method);
        msg.setArguments(args);
        msg.setAutoStartService(false);
        const auto reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 2000);
        return reply.type() == QDBusMessage::ReplyMessage && (reply.arguments().isEmpty() || reply.arguments().first().toBool());
    }

    std::function<bool(const QString &, const QStringList &)> onRun;
    std::function<bool(const QString &)> onEvent;

public slots:
    void toggle() { emit toggleRequested(); }
    void open(const QString &tab) { emit openRequested(tab); }
    void ask(const QString &text) { emit askRequested(text); }
    void focus(int minutes) { emit focusRequested(minutes); }
    void settings() { emit settingsRequested(); }
    void hide() { emit hideRequested(); }
    void quit() { emit quitRequested(); }
    void drop(const QStringList &files) { emit dropRequested(files); }
    void say(const QString &text) { emit sayRequested(text); }
    bool run(const QString &action, const QStringList &files) { return onRun && onRun(action, files); }
    bool addEvent(const QString &line) { return onEvent && onEvent(line); }

signals:
    void toggleRequested();
    void openRequested(const QString &tab);
    void askRequested(const QString &text);
    void focusRequested(int minutes);
    void settingsRequested();
    void hideRequested();
    void quitRequested();
    void dropRequested(const QStringList &files);
    void sayRequested(const QString &text);
};
