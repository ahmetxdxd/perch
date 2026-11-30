#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include "assistant.h"
#include "clipboard.h"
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
        QCOMPARE(tabs.size(), 8);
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
        QCOMPARE(Assistant::stripAnsi("\x1b[1;32mhi\x1b[0m \x1b[?25lthere\r"), "hi there");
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
