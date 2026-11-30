#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include "assistant.h"
#include "calendar.h"
#include "clipboard.h"
#include "cover.h"
#include "filetray.h"
#include "focus.h"
#include "lyrics.h"
#include "notes.h"
#include "sessionmodel.h"
#include "settings.h"
#include "volume.h"
#include "weather.h"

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
