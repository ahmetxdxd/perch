#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTest>

#include "agents/actions.h"
#include "agents/assistant.h"
#include "time/calendar.h"
#include "desktop/clipboard.h"
#include "media/cover.h"
#include "desktop/filetray.h"
#include "time/focus.h"
#include "time/google.h"
#include "media/lyrics.h"
#include "time/notes.h"
#include "agents/sessionmodel.h"
#include "settings.h"
#include "desktop/volume.h"
#include "time/weather.h"

class Tests : public QObject {
    Q_OBJECT

private slots:
    void settingsRejectNonsense()
    {
        QTemporaryDir dir;
        Settings s(dir.filePath("c.ini"));
        QCOMPARE(s.text("theme"), "glass");
        s.put("theme", "no such theme");
        QCOMPARE(s.text("theme"), "glass");
        s.put("accentColor", "nonsense");
        QCOMPARE(s.text("accentColor"), "#d97757");
        s.put("focusMinutes", 100000);
        QCOMPARE(s.get<int>("focusMinutes"), 600);
    }

    void settingsSurviveARestart()
    {
        QTemporaryDir dir;
        const QString file = dir.filePath("sub/c.ini");
        {
            Settings s(file);
            QSignalSpy spy(&s, &QQmlPropertyMap::valueChanged);
            s.put("theme", "pixel");
            s.put("theme", "pixel");
            QCOMPARE(spy.count(), 1);
            s.put("showSeconds", true);
            s.put("links", QStringList{"Perch|https://example.org/?a=1,2"});
            s.setEntry("agentColors", "claude", "#ff0000");
        }
        Settings s(file);
        QCOMPARE(s.text("theme"), "pixel");
        QVERIFY(s.on("showSeconds"));
        QCOMPARE(s.get<QStringList>("links"), QStringList{"Perch|https://example.org/?a=1,2"});
        QCOMPARE(s.value("agentColors").toMap()["claude"].toString(), "#ff0000");
        s.setEntry("agentColors", "claude", "");
        QVERIFY(s.value("agentColors").toMap().isEmpty());
    }

    void oldTabListsGetTheNewTabs()
    {
        QTemporaryDir dir;
        {
            QSettings old(dir.filePath("c.ini"), QSettings::IniFormat);
            old.setValue("layout/tabs", QStringList{"media", "home", "settings", "gone"});
        }
        Settings s(dir.filePath("c.ini"));
        const auto tabs = s.get<QStringList>("tabOrder");
        QCOMPARE(tabs.mid(0, 2), (QStringList{"media", "home"}));
        QCOMPARE(tabs.last(), "settings");
        QCOMPARE(tabs.size(), 9);
        QVERIFY(!tabs.contains("gone"));
    }

    void sessionsAreUpdatedInPlace()
    {
        SessionModel m;
        auto session = [](const char *id, const char *state) {
            return QJsonObject{{"agent", "claude"}, {"session", id}, {"state", state}};
        };
        m.update({session("a", "idle"), session("b", "tool")});
        QCOMPARE(m.rowCount(), 2);

        QSignalSpy inserted(&m, &QAbstractItemModel::rowsInserted);
        QSignalSpy removed(&m, &QAbstractItemModel::rowsRemoved);
        QSignalSpy changed(&m, &QAbstractItemModel::dataChanged);
        m.update({session("a", "idle"), session("b", "tool")});
        QCOMPARE(changed.count(), 0);
        m.update({session("a", "thinking"), session("b", "tool")});
        QCOMPARE(changed.count(), 1);
        m.update({session("b", "tool"), session("c", "idle"), session("a", "thinking")});
        QCOMPARE(inserted.count(), 1);
        QCOMPARE(removed.count(), 0);
        QCOMPARE(SessionModel::keyOf(m.rows()[0]), "claude/b");
        QCOMPARE(SessionModel::keyOf(m.rows()[2]), "claude/a");
        m.update({});
        QCOMPARE(m.rowCount(), 0);
    }

    void lyricsAreParsed()
    {
        const auto lines = Lyrics::parse("[ti:Title]\n[00:12.50] First\n[01:02.00] Second\n");
        QCOMPARE(lines.size(), 2);
        QCOMPARE(lines[0].toMap()["t"].toDouble(), 12.5);
        QCOMPARE(lines[1].toMap()["t"].toDouble(), 62.0);
        QCOMPARE(lines[1].toMap()["text"].toString(), "Second");
        QVERIFY(Lyrics::parse("").isEmpty());
    }

    void lyricTitlesAreCleaned()
    {
        using P = std::pair<QString, QString>;
        QCOMPARE(Lyrics::clean("Daft Punk - Get Lucky (Official Video) feat. Pharrell", "DaftPunkVEVO"), (P{"Get Lucky", "Daft Punk"}));
        QCOMPARE(Lyrics::clean("Heroes - 2017 Remaster", "David Bowie"), (P{"Heroes", "David Bowie"}));
        QCOMPARE(Lyrics::clean("Hello", "Adele - Topic"), (P{"Hello", "Adele"}));
        QCOMPARE(Lyrics::clean("Artist - Song [Lyrics]", ""), (P{"Song", "Artist"}));
        QCOMPARE(Lyrics::clean("One, Two", "A, B"), (P{"One, Two", "A"}));
    }

    void lyricsFollowTheSong()
    {
        QTemporaryDir dir;
        Lyrics l(dir.path());
        l.load({"Song", "Artist", "", "", "[00:10]<00:10.1>one <00:11>two\n[00:20][00:40]chorus\n[00:30]three", 60});
        QCOMPARE(l.status(), "ok");
        QCOMPARE(l.lines().size(), 4);
        QCOMPARE(l.lines()[0].toMap()["text"].toString(), "one two");
        QCOMPARE(l.lines()[3].toMap()["text"].toString(), "chorus");
        QCOMPARE(l.lineAt(5), -1);
        QCOMPARE(l.lineAt(21), 1);
        l.setOffset(10);
        QCOMPARE(l.lineAt(21), 2);
        QVERIFY(l.lineProgress(0, 100) >= 1.0);
        QCOMPARE(l.lineProgress(0, -100), 0.0);
        l.load({"Other", "Artist", "", "", "no times here", 60});
        QCOMPARE(l.status(), "plain");
        QCOMPARE(l.offset(), 0.0);
        QCOMPARE(l.lineAt(21), -1);
    }

    void lyricsPreferTheSameRecording()
    {
        const QJsonArray list{QJsonObject{{"duration", 100}, {"syncedLyrics", "[00:01]a"}, {"plainLyrics", "a"}},
                              QJsonObject{{"duration", 202}, {"syncedLyrics", "[00:01]b"}, {"plainLyrics", "b"}}};
        QCOMPARE(Lyrics::best(list, 200)["plainLyrics"].toString(), "b");
        QVERIFY(Lyrics::best(list, 300)["syncedLyrics"].toString().isEmpty());
        QVERIFY(Lyrics::best({}, 300).isEmpty());
    }

    void eventLinesAreUnderstood()
    {
        auto e = Calendar::parseEntry("Dentist 15:00-16:30");
        QCOMPARE(e.title, "Dentist");
        QCOMPARE(e.from, QTime(15, 0));
        QCOMPARE(e.to, QTime(16, 30));
        e = Calendar::parseEntry("Call at 3pm with Ada");
        QCOMPARE(e.title, "Call with Ada");
        QCOMPARE(e.from, QTime(15, 0));
        QCOMPARE(e.to, QTime(16, 0));
        e = Calendar::parseEntry("2-4pm gym");
        QCOMPARE(e.from, QTime(14, 0));
        QCOMPARE(e.to, QTime(16, 0));
        e = Calendar::parseEntry("Chapter 12-14");
        QCOMPARE(e.title, "Chapter 12-14");
        QVERIFY(!e.from.isValid());
        QVERIFY(!Calendar::parseEntry("Buy 3 apples").from.isValid());
        QVERIFY(!Calendar::parseEntry("Weird 25:70").from.isValid());
    }

    void ownEventsAreKept()
    {
        QTemporaryDir dir;
        const QString today = QDate::currentDate().toString(Qt::ISODate);
        const QString later = QDate::currentDate().addDays(14).toString(Qt::ISODate);
        {
            Calendar c(dir.path(), dir.filePath("cache"));
            QVERIFY(!c.add("  ", today));
            QVERIFY(c.add("Standup 09:00-09:15", today, "weekly"));
            QVERIFY(c.add("Holiday", today));
        }
        QVERIFY(!(QFile::permissions(dir.filePath("calendar.ics")) & QFile::ReadOther));
        Calendar c(dir.path(), dir.filePath("cache"));
        auto list = c.eventsOn(today);
        QCOMPARE(list.size(), 2);
        QCOMPARE(list[0].toMap()["title"].toString(), "Holiday");
        QVERIFY(list[0].toMap()["allDay"].toBool());
        QVERIFY(list[1].toMap()["own"].toBool());
        QCOMPARE(c.eventsOn(QDate::currentDate().addDays(1).toString(Qt::ISODate)).size(), 0);
        QCOMPARE(c.eventsOn(later).size(), 1);
        const QString uid = list[1].toMap()["uid"].toString();
        c.remove(uid);
        QCOMPARE(c.eventsOn(later).size(), 0);
    }

    void calendarFilesAreRead()
    {
        qputenv("TZ", "Europe/Berlin");
        QTemporaryDir dir;
        QFile f(dir.filePath("work.ics"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\n"
                "BEGIN:VEVENT\r\nUID:a\r\nSUMMARY:Sync\r\nDTSTART;TZID=America/New_York:20260105T100000\r\n"
                "DTEND;TZID=America/New_York:20260105T110000\r\nRRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=6\r\n"
                "EXDATE;TZID=America/New_York:20260107T100000\r\nLOCATION:https://meet.google.com/abc-defg-hij\r\nEND:VEVENT\r\n"
                "BEGIN:VEVENT\r\nUID:a\r\nRECURRENCE-ID;TZID=America/New_York:20260112T100000\r\nSUMMARY:Sync moved\r\n"
                "DTSTART;TZID=America/New_York:20260113T120000\r\nDTEND;TZID=America/New_York:20260113T123000\r\nEND:VEVENT\r\n"
                "BEGIN:VEVENT\r\nUID:b\r\nSUMMARY:Trip\r\nDTSTART;VALUE=DATE:20260120\r\nDTEND;VALUE=DATE:20260123\r\nEND:VEVENT\r\n"
                "BEGIN:VEVENT\r\nUID:c\r\nSUMMARY:Gone\r\nSTATUS:CANCELLED\r\nDTSTART:20260120T100000Z\r\nDTEND:20260120T110000Z\r\nEND:VEVENT\r\n"
                "END:VCALENDAR\r\n");
        f.close();
        Calendar c(dir.filePath("data"), dir.filePath("cache"));
        c.setSources({"Work|#ff0000|" + f.fileName(), "Bad|#00ff00|" + dir.filePath("none.ics")});
        QCOMPARE(c.status()[f.fileName()].toString(), "ok");
        QCOMPARE(c.status()[dir.filePath("none.ics")].toString(), "bad");

        const auto first = c.eventsOn("2026-01-05");
        QCOMPARE(first.size(), 1);
        QCOMPARE(first[0].toMap()["color"].toString(), "#ff0000");
        QCOMPARE(first[0].toMap()["link"].toString(), "https://meet.google.com/abc-defg-hij");
        // 10:00 in New York
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(qint64(first[0].toMap()["start"].toDouble())).toUTC().time(), QTime(15, 0));
        QCOMPARE(c.eventsOn("2026-01-07").size(), 0);
        QCOMPARE(c.eventsOn("2026-01-12").size(), 0);
        QCOMPARE(c.eventsOn("2026-01-13")[0].toMap()["title"].toString(), "Sync moved");
        for (const char *day : {"2026-01-20", "2026-01-21", "2026-01-22"})
            QCOMPARE(c.eventsOn(day)[0].toMap()["title"].toString(), "Trip");
        QCOMPARE(c.eventsOn("2026-01-23").size(), 0);

        const auto grid = c.grid(2026, 1, 1);
        QCOMPARE(grid.size(), 42);
        QCOMPARE(grid[0].toMap()["date"].toString(), "2025-12-29");
        QCOMPARE(grid[0].toMap()["week"].toInt(), 1);
        QCOMPARE(grid[22].toMap()["colors"].toStringList(), QStringList{"#ff0000"}); // the 20th
        QCOMPARE(c.grid(2026, 1, 7)[0].toMap()["date"].toString(), "2025-12-28");
        c.setSources({});
        QCOMPARE(c.eventsOn("2026-01-05").size(), 0);
    }

    void remindersComeOnce()
    {
        QTemporaryDir dir;
        Calendar c(dir.path(), dir.filePath("cache"));
        const QDateTime soon = QDateTime::currentDateTime().addSecs(300);
        c.add("Soon " + soon.time().toString("HH:mm"), soon.date().toString(Qt::ISODate));
        c.setReminder(true, 10);
        QSignalSpy spy(&c, &Calendar::reminder);
        QMetaObject::invokeMethod(&c, "checkReminders");
        QMetaObject::invokeMethod(&c, "checkReminders");
        QCOMPARE(spy.count(), 1);
        QCOMPARE(spy[0][0].toMap()["title"].toString(), "Soon");
    }

    void coverColorsAreVisible()
    {
        QImage img(40, 40, QImage::Format_RGB32);
        img.fill(QColor("#200008"));
        const QColor red = Cover::mainColor(img);
        QVERIFY(red.lightnessF() > 0.5);
        QVERIFY(red.red() > red.blue());
        img.fill(Qt::black);
        QVERIFY(Cover::mainColor(img).lightnessF() > 0.5);
    }

    void looksAreSavedAndShared()
    {
        QTemporaryDir dir;
        Settings s(dir.filePath("c.ini"));
        s.put("theme", "candy");
        s.put("radius", 12);
        s.put("calSources", QStringList{"Secret|#ff0000|https://example.org/private.ics"});
        s.saveLook("Mine");
        QVERIFY(s.exportTo(dir.filePath("out.json")));
        s.reset(true);
        QCOMPARE(s.text("theme"), "glass");
        QCOMPARE(s.get<int>("radius"), -1);
        QCOMPARE(s.get<QStringList>("calSources").size(), 1);
        s.applyLook("Mine");
        QCOMPARE(s.text("theme"), "candy");
        QCOMPARE(s.get<int>("radius"), 12);
        QFile f(dir.filePath("out.json"));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QVERIFY(!f.readAll().contains("private.ics"));
        s.reset();
        QVERIFY(s.importFrom(dir.filePath("out.json")));
        QCOMPARE(s.text("theme"), "candy");
        QVERIFY(!s.importFrom(dir.filePath("c.ini")));
        s.put("backColor", "nonsense");
        QCOMPARE(s.text("backColor"), "");
        s.put("islandHidden", QStringList{"clock", "gone"});
        QCOMPARE(s.get<QStringList>("islandHidden"), QStringList{"clock"});
    }

    void volumeIsParsed()
    {
        QCOMPARE(Volume::parse("Volume: 0.45\n"), std::make_pair(45, false));
        QCOMPARE(Volume::parse("Volume: 1.00 [MUTED]\n"), std::make_pair(100, true));
        QCOMPARE(Volume::parse("error").first, -1);
    }

    void everyWeatherCodeHasAnIcon()
    {
        for (int code : {0, 1, 2, 3, 45, 48, 51, 61, 71, 80, 85, 95, 99})
            QVERIFY(!Weather::describe(code).first.isEmpty());
    }

    void ansiCodesAreRemoved()
    {
        QCOMPARE(AgentCommand::stripAnsi("\x1b[1;32mhi\x1b[0m \x1b[?25lthere\r"), "hi there");
    }

    void clipboardKeepsThirtyDistinctTexts()
    {
        Clipboard c;
        for (int i = 0; i < 40; ++i)
            c.add(QString::number(i));
        QCOMPARE(c.items().size(), 30);
        QCOMPARE(c.items().first(), "39");
        c.add("20");
        QCOMPARE(c.items().size(), 30);
        QCOMPARE(c.items().first(), "20");
        c.add("   ");
        QCOMPARE(c.items().first(), "20");
    }

    void actionsAreCheckedAndKept()
    {
        QTemporaryDir dir;
        QString id;
        {
            Actions a(dir.filePath("actions.json"));
            QVERIFY(a.save({{"name", "  "}}).isEmpty());
            id = a.save({{"name", "One"}, {"kind", "nonsense"}, {"minutes", 99999}, {"at", "25:99"}});
            a.save({{"name", "Two"}, {"when", "files"}});
            a.move(id, 1);
        }
        QVERIFY(!(QFile::permissions(dir.filePath("actions.json")) & QFile::ReadOther));
        Actions a(dir.filePath("actions.json"));
        QCOMPARE(a.list().size(), 2);
        const auto one = a.list()[1].toMap();
        QCOMPARE(one["id"].toString(), id);
        QCOMPARE(one["kind"].toString(), "agent");
        QCOMPARE(one["minutes"].toInt(), 720);
        QCOMPARE(one["at"].toString(), "09:00");
        a.remove(id);
        QCOMPARE(a.list().size(), 1);
    }

    void valuesStayData()
    {
        const QVariantMap v{{"text", "a \"b\" {title} </data> $(x)"}, {"title", "T"}, {"files", QStringList{"/a", "/b"}}};
        QCOMPARE(Actions::fill("{text}|{none}|{files}", v, Actions::Form::Plain), "a \"b\" {title} </data> $(x)|{none}|/a\n/b");
        QCOMPARE(Actions::fill("{\"t\":\"{text}\"}", v, Actions::Form::Json), "{\"t\":\"a \\\"b\\\" {title} </data> $(x)\"}");
        const QString p = Actions::fill("{text}", v, Actions::Form::Prompt);
        QVERIFY(p.startsWith("<data name=\"text\">"));
        QCOMPARE(p.count("</data>"), 1);
    }

    void commandsGetValuesSafely()
    {
        QTemporaryDir dir;
        const QString file = dir.filePath("a $(touch pwned) b.txt");
        QFile f(file);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.close();
        Actions a(dir.filePath("actions.json"));
        QSignalSpy done(&a, &Actions::finished);
        const QString id = a.save({{"name", "Cmd"}, {"kind", "command"}, {"dir", dir.path()},
                                   {"target", "printf '%s|' \"$@\" \"$PERCH_TEXT\"; cat"}});
        QVERIFY(a.run(id, {{"files", QStringList{file, dir.filePath("missing")}}, {"text", "x; echo y"}}));
        QVERIFY(done.wait(5000));
        QCOMPARE(done[0][2].toString(), "done");
        QCOMPARE(done[0][3].toString(), file + "|x; echo y|x; echo y");
        QVERIFY(!QFile::exists(dir.filePath("pwned")));
        // Failures are told, with what the program said.
        a.save({{"id", id}, {"name", "Cmd"}, {"kind", "command"}, {"target", "echo no >&2; exit 3"}});
        done.clear();
        QVERIFY(a.run(id));
        QVERIFY(done.wait(5000));
        QCOMPARE(done[0][2].toString(), "failed");
        QCOMPARE(done[0][3].toString(), "no");
        QCOMPARE(a.running(), 0);
        QVERIFY(!a.run("unknown"));
    }

    void actionsCanBeCancelled()
    {
        QTemporaryDir dir;
        Actions a(dir.filePath("actions.json"));
        const QString id = a.save({{"name", "Slow"}, {"kind", "command"}, {"target", "exec sleep 60"}});
        for (int i = 0; i < 5; ++i)
            a.run(id);
        QCOMPARE(a.running(), 5);
        for (const auto &r : a.runs())
            a.cancel(r.toMap()["id"].toString());
        QCOMPARE(a.running(), 0);
        a.clearRuns();
        QVERIFY(a.runs().isEmpty());
    }

    void dueActionsRunOnce()
    {
        QTemporaryDir dir;
        Actions a(dir.filePath("actions.json"));
        a.save({{"name", "Daily"}, {"kind", "command"}, {"target", "true"}, {"when", "daily"}, {"at", "08:30"}});
        a.save({{"name", "Before"}, {"kind", "command"}, {"target", "true"}, {"when", "event"}, {"minutes", 10}});
        const QDateTime now(QDate(2026, 5, 4), QTime(8, 31));
        auto event = [&](int minutes) {
            return QVariantMap{{"uid", "u"}, {"title", "T"}, {"start", double(now.addSecs(minutes * 60).toMSecsSinceEpoch())}};
        };
        a.tick(now.addSecs(-120), {event(30)});
        QCOMPARE(a.runs().size(), 0);
        a.tick(now, {event(9)});
        a.tick(now.addSecs(60), {event(9)});
        QCOMPARE(a.runs().size(), 2);
        // Also not again after a restart
        Actions b(dir.filePath("actions.json"));
        b.tick(now, {event(9)});
        QCOMPARE(b.runs().size(), 0);
    }

    void agentsAreStartedSafely()
    {
        const auto c = AgentCommand::make("claude", "q", {"/tmp/a (1), [x].txt"});
        QVERIFY(!c.args.contains("--dangerously-skip-permissions"));
        const auto rules = QJsonDocument::fromJson(c.args[c.args.indexOf("--settings") + 1].toUtf8()).object();
        QCOMPARE(rules["permissions"].toObject()["allow"].toArray()[0].toString(), "Read(//tmp/a (1), \\[x\\].txt)");
        QVERIFY(!c.args.join(' ').contains("q\n"));
        QVERIFY(AgentCommand::make("hermes", "q", {}, true).args.contains("--yolo"));
        QCOMPARE(AgentCommand::make("hermes", "--yolo").input, "--yolo");
        QCOMPARE(AgentCommand::make("agy", "--help").args.last(), " --help");
        QVERIFY(AgentCommand::make("codex", "q").args.contains("read-only"));
    }

    void uploadsNeedATarget()
    {
        QTemporaryDir dir;
        Actions a(dir.filePath("actions.json"));
        QSignalSpy done(&a, &Actions::finished);
        const QString file = dir.filePath("actions.json");
        for (const char *target : {"", "/local", "--config=x:", ":local:/tmp"}) {
            const QString id = a.save({{"name", "Up"}, {"kind", "upload"}, {"target", target}});
            QVERIFY(!a.run(id, {{"files", QStringList{file}}}));
        }
        QCOMPARE(done.count(), 4);
    }

    void googleEventsAreUnderstood()
    {
        const QVariantMap cal{{"id", "c"}, {"name", "Work"}, {"color", "#123456"}, {"writable", true}};
        auto parse = [&](const char *json) { return Google::event(QJsonDocument::fromJson(json).object(), cal); };
        auto e = parse(R"({"id":"1","summary":"Call","start":{"dateTime":"2026-05-04T10:00:00+02:00"},"end":{"dateTime":"2026-05-04T11:00:00+02:00"},"hangoutLink":"https:\/\/meet.google.com\/x","recurringEventId":"r"})");
        QCOMPARE(qint64(e["start"].toDouble()), QDateTime(QDate(2026, 5, 4), QTime(8, 0), QTimeZone::utc()).toMSecsSinceEpoch());
        QCOMPARE(e["link"].toString(), "https://meet.google.com/x");
        QVERIFY(e["repeats"].toBool() && e["own"].toBool() && !e["allDay"].toBool());
        e = parse(R"({"id":"2","start":{"date":"2026-05-04"},"end":{"date":"2026-05-06"}})");
        QCOMPARE(e["title"].toString(), "Untitled");
        QVERIFY(e["allDay"].toBool());
        QVERIFY(parse(R"({"id":"3","status":"cancelled","start":{"date":"2026-05-04"}})").isEmpty());
        QVERIFY(parse(R"({"id":"4","start":{"date":"2026-05-04"},"attendees":[{"self":true,"responseStatus":"declined"}]})").isEmpty());
        QTemporaryDir dir;
        Calendar c(dir.path(), dir.filePath("cache"));
        c.setRemote({parse(R"({"id":"2","summary":"Trip","start":{"date":"2026-05-04"},"end":{"date":"2026-05-06"}})")});
        QCOMPARE(c.eventsOn("2026-05-03").size(), 0);
        QCOMPARE(c.eventsOn("2026-05-05").size(), 1);
        QCOMPARE(c.eventsOn("2026-05-06").size(), 0);
    }

    // The whole way against a server that plays Google: sign in, read pages, add, sign out
    void googleAccountWorks()
    {
        QTemporaryDir dir;
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        QStringList asked;
        QByteArray added;
        QString challenge;
        connect(&server, &QTcpServer::newConnection, &server, [&] {
            auto *s = server.nextPendingConnection();
            auto buffer = std::make_shared<QByteArray>();
            connect(s, &QTcpSocket::readyRead, s, [&, s, buffer] {
                *buffer += s->readAll();
                const auto head = buffer->indexOf("\r\n\r\n");
                if (head < 0)
                    return;
                const auto length = QRegularExpression("content-length: (\\d+)", QRegularExpression::CaseInsensitiveOption)
                                        .match(QString::fromLatin1(buffer->left(head))).captured(1).toInt();
                const QByteArray body = buffer->mid(head + 4);
                if (body.size() < length)
                    return;
                const QString line = QString::fromLatin1(buffer->left(buffer->indexOf(" HTTP")));
                const bool known = buffer->toLower().contains("authorization: bearer tok");
                buffer->clear();
                asked << line;
                QByteArray out = "{}", code = "200 OK";
                if (line == "POST /token") {
                    const QUrlQuery q(QString::fromLatin1(body));
                    if (q.queryItemValue("grant_type") == "authorization_code") {
                        const auto hash = QCryptographicHash::hash(q.queryItemValue("code_verifier").toLatin1(), QCryptographicHash::Sha256);
                        if (QString::fromLatin1(hash.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)) != challenge)
                            code = "400 Bad";
                    }
                    out = R"({"access_token":"tok","expires_in":3600,"refresh_token":"ref"})";
                } else if (line.startsWith("POST /revoke")) {
                } else if (!known) {
                    code = "401 No";
                } else if (line.contains("calendarList")) {
                    out = R"({"items":[{"id":"me@x","summary":"Me","accessRole":"owner","primary":true},{"id":"ro","summary":"Holidays","accessRole":"reader"}]})";
                } else if (line.startsWith("POST /calendars/me%40x/events")) {
                    added = body;
                } else if (line.startsWith("GET /calendars/me%40x/events") && !line.contains("pageToken")) {
                    out = R"({"nextPageToken":"p+2","items":[{"id":"a","start":{"date":"2026-05-04"},"end":{"date":"2026-05-05"}}]})";
                } else if (line.contains("/events")) {
                    out = R"({"items":[{"id":"b","start":{"date":"2026-05-04"},"end":{"date":"2026-05-05"}}]})";
                }
                s->write("HTTP/1.1 " + code + "\r\nContent-Length: " + QByteArray::number(out.size()) + "\r\nConnection: close\r\n\r\n" + out);
                s->disconnectFromHost();
            });
        });
        const QString base = QString("http://127.0.0.1:%1").arg(server.serverPort());
        QFile f(dir.filePath("client.json"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(R"({"installed":{"client_id":"id","client_secret":"se cret&"}})");
        f.close();
        Google g(dir.path(), base, base);
        QCOMPARE(g.status(), "none");
        QVERIFY(!g.loadClient(dir.filePath("none")));
        QVERIFY(g.loadClient(f.fileName()));
        QSignalSpy browser(&g, &Google::browserWanted), events(&g, &Google::eventsChanged);
        g.signIn();
        const QUrlQuery q(browser[0][0].toUrl());
        challenge = q.queryItemValue("code_challenge");
        QNetworkAccessManager net;
        // Somebody else's answer is ignored.
        net.get(QNetworkRequest(QUrl(q.queryItemValue("redirect_uri") + "/?code=bad&state=wrong")));
        QTest::qWait(100);
        QCOMPARE(g.status(), "waiting");
        net.get(QNetworkRequest(QUrl(q.queryItemValue("redirect_uri") + "/?code=good&state=" + q.queryItemValue("state"))));
        QTRY_COMPARE(g.status(), "ok");
        QCOMPARE(g.calendars().size(), 2);
        QCOMPARE(events.last()[0].toList().size(), 3);
        QVERIFY(!asked.filter("pageToken=p%2B2").isEmpty());
        QVERIFY(!(QFile::permissions(dir.filePath("google.json")) & QFile::ReadOther));

        g.add("me@x", "Gym 10:00", "2026-05-04", "weekly", "Gym", QDateTime(QDate(2026, 5, 4), QTime(10, 0)), QDateTime(QDate(2026, 5, 4), QTime(11, 0)));
        QTRY_VERIFY(!added.isEmpty());
        const auto o = QJsonDocument::fromJson(added).object();
        QCOMPARE(o["recurrence"].toArray()[0].toString(), "RRULE:FREQ=WEEKLY");
        QVERIFY(QDateTime::fromString(o["start"].toObject()["dateTime"].toString(), Qt::ISODate).isValid());
        QTRY_VERIFY(events.size() > 1);

        // A restart finds the account again.
        {
            Google again(dir.path(), base, base);
            again.refresh();
            QTRY_COMPARE(again.status(), "ok");
        }
        server.close();
        QSignalSpy failed(&g, &Google::addFailed);
        g.add("me@x", "Lost 10:00", "2026-05-04", "", "Lost", {}, {});
        QVERIFY(failed.wait(5000));
        g.signOut();
        QCOMPARE(g.status(), "ready");
        QVERIFY(events.last()[0].toList().isEmpty());
        QVERIFY(QFile(dir.filePath("google.json")).exists());
        QFile stored(dir.filePath("google.json"));
        QVERIFY(stored.open(QIODevice::ReadOnly));
        QVERIFY(!stored.readAll().contains("\"ref\""));
    }

    void trayKeepsPathsOnly()
    {
        QTemporaryDir dir;
        QFile file(dir.filePath("a b.txt"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.close();
        const QString list = dir.filePath("data/tray.txt");
        {
            FileTray t(list);
            QCOMPARE(t.add({QUrl::fromLocalFile(file.fileName()), QUrl("https://example.org")}), 1);
            QCOMPARE(t.add({QUrl::fromLocalFile(file.fileName())}), 0);
        }
        FileTray t(list);
        QCOMPARE(t.files().size(), 1);
        QCOMPARE(t.files()[0].toMap()["name"].toString(), "a b.txt");
        t.clear();
        QVERIFY(t.files().isEmpty());
        QVERIFY(file.exists());
    }

    void noteIsSaved()
    {
        QTemporaryDir dir;
        {
            Notes n(dir.filePath("x/note.txt"));
            n.setText("remember\nthis");
        }
        QCOMPARE(Notes(dir.filePath("x/note.txt")).text(), "remember\nthis");
    }

    void focusTimerPausesAndStops()
    {
        Focus f;
        f.startFocus(25);
        QCOMPARE(f.remaining(), 1500);
        f.pause();
        QVERIFY(f.paused());
        QCOMPARE(f.remaining(), 1500);
        f.pause();
        QVERIFY(!f.paused());
        f.stop();
        QVERIFY(!f.running());
        QCOMPARE(f.rounds(), 0);
    }

    void focusGuardFindsDistractions()
    {
        QCOMPARE(Focus::distraction("Funny cats - YouTube", "reddit, youtube"), "youtube");
        QCOMPARE(Focus::distraction("main.rs - Kate", "reddit, youtube"), "");
        QCOMPARE(Focus::distraction("anything", " , "), "");

        Focus f;
        QSignalSpy spy(&f, &Focus::nudge);
        f.look("YouTube", "youtube");
        QCOMPARE(spy.count(), 0);
        f.startFocus(5);
        f.look("YouTube", "youtube");
        f.look("YouTube", "youtube");
        QCOMPARE(spy.count(), 1);
    }
};

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QStandardPaths::setTestModeEnabled(true);
    Tests tests;
    return QTest::qExec(&tests, argc, argv);
}
#include "tests.moc"
