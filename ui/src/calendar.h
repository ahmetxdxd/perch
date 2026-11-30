#pragma once
#include <KCalendarCore/Event>
#include <KCalendarCore/ICalFormat>
#include <KCalendarCore/MemoryCalendar>
#include <KCalendarCore/OccurrenceIterator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QTimeZone>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

// Events from iCalendar addresses (Google, Nextcloud, iCloud, ...), from .ics files and
// folders, and the user's own ones, which are kept in ~/.local/share/perch/calendar.ics.
// Events of a Google account come from google.h. Nothing is ever written to the others.
class Calendar : public QObject {
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(QVariantList upcoming READ upcoming NOTIFY changed)
    Q_PROPERTY(QVariantMap next READ next NOTIFY changed)
    Q_PROPERTY(QVariantMap status READ status NOTIFY changed)
public:
    static constexpr int kRefreshMinutes = 15;

    explicit Calendar(const QString &dataDir = defaultDir(), const QString &cacheDir = defaultCache(), QObject *parent = nullptr)
        : QObject(parent), m_file(dataDir + "/calendar.ics"), m_cache(cacheDir)
    {
        m_net.setTransferTimeout(30000);
        m_own = read(slurp(m_file));
        if (!m_own)
            m_own = empty();
        connect(&m_refresh, &QTimer::timeout, this, &Calendar::refresh);
        m_refresh.start(kRefreshMinutes * 60 * 1000);
        // Once a minute, right after the minute begins
        m_minute.setSingleShot(true);
        connect(&m_minute, &QTimer::timeout, this, &Calendar::everyMinute);
        everyMinute();
    }

    int revision() const { return m_revision; }
    QVariantList upcoming() const { return m_upcoming; }
    QVariantMap next() const { return m_upcoming.value(0).toMap(); }
    // For each address: "ok", "loading", "offline" or "bad"
    QVariantMap status() const { return m_status; }

    void setReminder(bool on, int minutes)
    {
        m_remind = on;
        m_before = minutes;
    }
    void setOwnColor(const QString &color)
    {
        m_ownColor = color;
        rebuild();
    }

    // Each source: "name|#colour|address or path"
    void setSources(const QStringList &list)
    {
        QList<Source> next;
        for (const auto &line : list) {
            Source s{line.section('|', 0, 0), line.section('|', 1, 1), line.section('|', 2), {}, {}};
            if (s.address.isEmpty())
                continue;
            for (const auto &old : std::as_const(m_sources)) {
                if (old.address == s.address) {
                    s.calendars = old.calendars;
                    s.stamp = old.stamp;
                }
            }
            // Until the first answer, what was known last time
            if (s.calendars.isEmpty() && isWeb(s.address))
                if (auto c = read(slurp(cacheFile(s.address))))
                    s.calendars << c;
            next << s;
        }
        for (const auto &old : std::as_const(m_sources)) {
            const bool kept = std::any_of(next.cbegin(), next.cend(), [&](const Source &s) { return s.address == old.address; });
            if (!kept) {
                QFile::remove(cacheFile(old.address));
                m_status.remove(old.address);
            }
        }
        m_sources = next;
        refresh();
        rebuild();
    }

    Q_INVOKABLE void refresh()
    {
        for (const auto &s : std::as_const(m_sources)) {
            if (isWeb(s.address))
                fetch(s.address);
            else
                readLocal(s.address);
        }
    }

    // All events that touch a day, in order; "day" is yyyy-MM-dd.
    Q_INVOKABLE QVariantList eventsOn(const QString &day) const
    {
        const QDate d = QDate::fromString(day, Qt::ISODate);
        return d.isValid() ? between(d.startOfDay(), d.addDays(1).startOfDay()) : QVariantList();
    }

    // Six weeks around a month; firstDay is 1 (Monday) to 7 (Sunday).
    Q_INVOKABLE QVariantList grid(int year, int month, int firstDay) const
    {
        const QDate first(year, month, 1);
        if (!first.isValid())
            return {};
        const QDate start = first.addDays(-((first.dayOfWeek() - firstDay + 7) % 7));
        QList<QStringList> colors(42);
        for (const auto &v : between(start.startOfDay(), start.addDays(42).startOfDay())) {
            const auto e = v.toMap();
            const QDate from = QDateTime::fromMSecsSinceEpoch(qint64(e["start"].toDouble())).date();
            // The end itself no longer belongs to the event.
            const QDate to = QDateTime::fromMSecsSinceEpoch(qMax(qint64(e["end"].toDouble()) - 1, qint64(e["start"].toDouble()))).date();
            for (QDate d = qMax(from, start); d <= to && start.daysTo(d) < 42; d = d.addDays(1)) {
                auto &c = colors[start.daysTo(d)];
                if (c.size() < 3 && !c.contains(e["color"].toString()))
                    c << e["color"].toString();
            }
        }
        QVariantList out;
        for (int i = 0; i < 42; ++i) {
            const QDate d = start.addDays(i);
            out << QVariantMap{{"date", d.toString(Qt::ISODate)}, {"day", d.day()}, {"inMonth", d.month() == month},
                               {"colors", colors[i]}, {"week", d.addDays(3).weekNumber()}, {"weekend", d.dayOfWeek() >= 6}};
        }
        return out;
    }

    // Events of the Google account, in the form that `between` returns
    void setRemote(const QVariantList &events)
    {
        m_remote = events;
        rebuild();
    }
    // The Google calendar that new events go to; empty for this computer.
    void setTarget(const QString &calendar) { m_target = calendar; }

    // Adds an event from a line like "Dentist 15:00-16:00". Without a time it lasts the
    // whole day.
    Q_INVOKABLE bool add(const QString &line, const QString &day, const QString &repeat = {})
    {
        const QDate date = QDate::fromString(day, Qt::ISODate);
        const Entry e = parseEntry(line);
        if (!date.isValid() || e.title.isEmpty())
            return false;
        if (m_target.isEmpty())
            return addHere(line, day, repeat);
        emit addWanted(m_target, line, day, repeat);
        return true;
    }
    bool addHere(const QString &line, const QString &day, const QString &repeat)
    {
        const QDate date = QDate::fromString(day, Qt::ISODate);
        const Entry e = parseEntry(line);
        KCalendarCore::Event::Ptr ev(new KCalendarCore::Event);
        ev->setSummary(e.title);
        if (e.from.isValid()) {
            const QDateTime from(date, e.from);
            QDateTime to(date, e.to);
            if (to <= from)
                to = to.addDays(1);
            ev->setDtStart(from);
            ev->setDtEnd(to);
        } else {
            ev->setDtStart(QDateTime(date, QTime(0, 0)));
            ev->setDtEnd(QDateTime(date, QTime(0, 0)));
            ev->setAllDay(true);
        }
        if (repeat == "daily")
            ev->recurrence()->setDaily(1);
        else if (repeat == "weekly")
            ev->recurrence()->setWeekly(1);
        else if (repeat == "monthly")
            ev->recurrence()->setMonthly(1);
        else if (repeat == "yearly")
            ev->recurrence()->setYearly(1);
        m_own->addEvent(ev);
        save();
        rebuild();
        return true;
    }
    Q_INVOKABLE void remove(const QString &uid, const QString &calendar = {})
    {
        if (!calendar.isEmpty())
            return emit removeWanted(calendar, uid);
        if (auto ev = m_own->event(uid)) {
            m_own->deleteEvent(ev);
            save();
            rebuild();
        }
    }

    // The time in another zone, for the world clock
    Q_INVOKABLE QString zoneTime(const QString &zone, double ms, bool h24) const
    {
        const QTimeZone tz(zone.toLatin1());
        if (!tz.isValid())
            return {};
        return QLocale::c().toString(QDateTime::fromMSecsSinceEpoch(qint64(ms)).toTimeZone(tz).time(), h24 ? "HH:mm" : "h:mm AP");
    }
    Q_INVOKABLE QString findZone(const QString &text) const
    {
        const QString want = text.trimmed().replace(' ', '_');
        if (want.isEmpty())
            return {};
        const auto ids = QTimeZone::availableTimeZoneIds();
        for (const auto &id : ids)
            if (QString::fromLatin1(id).compare(want, Qt::CaseInsensitive) == 0
                || QString::fromLatin1(id).section('/', -1).compare(want, Qt::CaseInsensitive) == 0)
                return QString::fromLatin1(id);
        for (const auto &id : ids)
            if (QString::fromLatin1(id).contains(want, Qt::CaseInsensitive))
                return QString::fromLatin1(id);
        return {};
    }

    struct Entry {
        QString title;
        QTime from, to;
    };
    static Entry parseEntry(const QString &line)
    {
        static const QRegularExpression range(
            R"(\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*[-–]\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?![\w:]))",
            QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression single(R"((?:\bat\s+)?\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?![\w:]))",
                                               QRegularExpression::CaseInsensitiveOption);
        auto time = [](const QString &h, const QString &m, const QString &half) {
            int hour = h.toInt();
            if (!half.isEmpty()) {
                if (hour < 1 || hour > 12)
                    return QTime();
                hour = hour % 12 + (half.compare("pm", Qt::CaseInsensitive) == 0 ? 12 : 0);
            }
            return QTime(hour, m.toInt());
        };
        Entry e;
        // A bare number is no time: it needs minutes, or am or pm.
        auto use = [&](const QRegularExpressionMatch &m, QTime from, QTime to) {
            e.from = from;
            e.to = to;
            e.title = (line.left(m.capturedStart()) + ' ' + line.mid(m.capturedEnd())).simplified();
        };
        for (auto it = range.globalMatch(line); it.hasNext();) {
            const auto m = it.next();
            if (m.captured(2).isEmpty() && m.captured(3).isEmpty() && m.captured(5).isEmpty() && m.captured(6).isEmpty())
                continue;
            const QTime from = time(m.captured(1), m.captured(2), m.captured(3).isEmpty() ? m.captured(6) : m.captured(3));
            const QTime to = time(m.captured(4), m.captured(5), m.captured(6));
            if (from.isValid() && to.isValid()) {
                use(m, from, to);
                return e;
            }
        }
        for (auto it = single.globalMatch(line); it.hasNext();) {
            const auto m = it.next();
            if (m.captured(2).isEmpty() && m.captured(3).isEmpty())
                continue;
            const QTime from = time(m.captured(1), m.captured(2), m.captured(3));
            if (from.isValid()) {
                use(m, from, from.addSecs(3600));
                return e;
            }
        }
        e.title = line.simplified();
        return e;
    }

    // The address of a video call, or else of any page that belongs to the event
    static QString linkIn(const QStringList &texts)
    {
        static const QRegularExpression call(
            R"(https://[^\s\x22\x27<>]*(?:meet\.google\.com|zoom\.us|teams\.microsoft\.com|teams\.live\.com|webex\.com|meet\.jit\.si|whereby\.com|discord\.(?:gg|com))[^\s\x22\x27<>]*)");
        static const QRegularExpression any(R"(https?://[^\s\x22\x27<>]+)");
        for (const auto *re : {&call, &any})
            for (const auto &t : texts)
                if (const auto m = re->match(t); m.hasMatch())
                    return m.captured(0);
        return {};
    }

signals:
    void changed();
    void reminder(const QVariantMap &event);
    void addWanted(const QString &calendar, const QString &line, const QString &day, const QString &repeat);
    void removeWanted(const QString &calendar, const QString &uid);

private:
    using Ptr = KCalendarCore::MemoryCalendar::Ptr;
    struct Source {
        QString name, color, address;
        QList<Ptr> calendars;
        QString stamp; // of local files: changes when they do
    };

    static QString defaultDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/perch"; }
    static QString defaultCache() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/perch/calendar"; }
    static QByteArray slurp(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    static Ptr empty() { return Ptr(new KCalendarCore::MemoryCalendar(QTimeZone::systemTimeZone())); }
    static Ptr read(const QByteArray &ics)
    {
        if (!ics.contains("BEGIN:VCALENDAR"))
            return {};
        auto cal = empty();
        KCalendarCore::ICalFormat format;
        return format.fromRawString(cal, ics) ? cal : Ptr();
    }
    static bool isWeb(const QString &address)
    {
        return address.startsWith("http://") || address.startsWith("https://") || address.startsWith("webcal://");
    }
    QString cacheFile(const QString &address) const
    {
        return m_cache + '/' + QString::fromLatin1(QCryptographicHash::hash(address.toUtf8(), QCryptographicHash::Sha1).toHex()) + ".ics";
    }
    static bool store(const QString &path, const QByteArray &data)
    {
        QDir().mkpath(QFileInfo(path).absolutePath());
        QSaveFile f(path);
        if (!f.open(QIODevice::WriteOnly))
            return false;
        f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        f.write(data);
        return f.commit();
    }
    void save()
    {
        KCalendarCore::ICalFormat format;
        store(m_file, format.toString(m_own).toUtf8());
    }

    void setStatus(const QString &address, const QString &status)
    {
        if (m_status.value(address).toString() == status)
            return;
        m_status[address] = status;
        emit changed();
    }
    void replace(const QString &address, const QList<Ptr> &calendars, const QString &stamp = {})
    {
        for (auto &s : m_sources) {
            if (s.address == address) {
                s.calendars = calendars;
                s.stamp = stamp;
            }
        }
        rebuild();
    }

    void fetch(const QString &address)
    {
        QUrl url(address);
        if (url.scheme() == "webcal")
            url.setScheme("https");
        if (!m_status.contains(address))
            setStatus(address, "loading");
        QNetworkRequest req(url);
        req.setHeader(QNetworkRequest::UserAgentHeader, "Perch/" PERCH_VERSION);
        auto *r = m_net.get(req);
        connect(r, &QNetworkReply::finished, this, [this, r, address] {
            r->deleteLater();
            const bool wanted = std::any_of(m_sources.cbegin(), m_sources.cend(), [&](const Source &s) { return s.address == address; });
            if (!wanted)
                return;
            if (r->error() != QNetworkReply::NoError) {
                const int code = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                return setStatus(address, code >= 400 && code < 500 ? "bad" : "offline");
            }
            const QByteArray body = r->readAll();
            auto cal = read(body);
            if (!cal)
                return setStatus(address, "bad");
            store(cacheFile(address), body);
            m_status[address] = "ok";
            replace(address, {cal});
        });
    }
    void readLocal(const QString &address)
    {
        const QString path = address.startsWith("file://") ? QUrl(address).toLocalFile() : address;
        QFileInfoList files;
        if (QFileInfo(path).isDir())
            files = QDir(path).entryInfoList({"*.ics"}, QDir::Files, QDir::Name);
        else if (QFileInfo::exists(path))
            files << QFileInfo(path);
        QString stamp;
        for (const auto &f : std::as_const(files))
            stamp += f.fileName() + QString::number(f.lastModified().toMSecsSinceEpoch()) + ';';
        for (const auto &s : std::as_const(m_sources))
            if (s.address == address && s.stamp == stamp && !stamp.isEmpty())
                return;
        QList<Ptr> calendars;
        for (const auto &f : std::as_const(files))
            if (auto c = read(slurp(f.filePath())))
                calendars << c;
        m_status[address] = calendars.isEmpty() ? "bad" : "ok";
        replace(address, calendars, stamp);
    }

    QVariantList between(const QDateTime &from, const QDateTime &to) const
    {
        QVariantList out;
        collect(m_own, {}, m_ownColor, true, from, to, out);
        for (const auto &s : m_sources)
            for (const auto &c : s.calendars)
                collect(c, s.name, s.color, false, from, to, out);
        const double first = double(from.toMSecsSinceEpoch()), last = double(to.toMSecsSinceEpoch());
        for (const auto &v : m_remote) {
            const double start = v.toMap()["start"].toDouble(), end = v.toMap()["end"].toDouble();
            if (start < last && (end > first || (end == start && start >= first)))
                out << v;
        }
        std::stable_sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
            const auto x = a.toMap(), y = b.toMap();
            if (x["allDay"].toBool() != y["allDay"].toBool())
                return x["allDay"].toBool();
            return x["start"].toDouble() < y["start"].toDouble();
        });
        return out;
    }
    static void collect(const Ptr &cal, const QString &source, const QString &color, bool own, const QDateTime &from,
                        const QDateTime &to, QVariantList &out)
    {
        // Repeated events are found by their start, so longer ones need a look back.
        KCalendarCore::OccurrenceIterator it(*cal, from.addDays(-31), to);
        while (it.hasNext()) {
            it.next();
            const auto ev = it.incidence().dynamicCast<KCalendarCore::Event>();
            if (!ev || ev->status() == KCalendarCore::Incidence::StatusCanceled)
                continue;
            const bool allDay = ev->allDay();
            QDateTime start, end;
            if (allDay) {
                // Days have no time zone; the last day is part of the event.
                const QDate first = it.occurrenceStartDate().date();
                const qint64 days = ev->dtStart().date().daysTo(ev->dtEnd().date());
                start = first.startOfDay();
                end = first.addDays(qMax<qint64>(0, days) + 1).startOfDay();
            } else {
                start = it.occurrenceStartDate().toLocalTime();
                end = start.addSecs(qMax<qint64>(0, ev->dtStart().secsTo(ev->dtEnd())));
            }
            if (start >= to || end < from || (end == from && start != from))
                continue;
            out << QVariantMap{
                {"uid", ev->uid()},
                {"title", ev->summary().isEmpty() ? QString("Untitled") : ev->summary()},
                {"start", double(start.toMSecsSinceEpoch())},
                {"end", double(end.toMSecsSinceEpoch())},
                {"date", start.date().toString(Qt::ISODate)},
                {"allDay", allDay},
                {"repeats", ev->recurs()},
                {"location", ev->location()},
                {"link", linkIn({ev->url().toString(), ev->location(), ev->description(), ev->customProperty("ICAL", "X-GOOGLE-CONFERENCE"),
                                 ev->nonKDECustomProperty("X-GOOGLE-CONFERENCE")})},
                {"color", color},
                {"source", source},
                {"own", own},
            };
        }
    }

    void rebuild()
    {
        ++m_revision;
        pickUpcoming();
        emit changed();
    }
    // What is still to come in the next two weeks, timed events that are running included
    void pickUpcoming()
    {
        const QDateTime now = QDateTime::currentDateTime();
        QVariantList list = between(now, now.addDays(14));
        std::stable_sort(list.begin(), list.end(),
                         [](const QVariant &a, const QVariant &b) { return a.toMap()["start"].toDouble() < b.toMap()["start"].toDouble(); });
        m_upcoming = list.mid(0, 12);
    }
    void everyMinute()
    {
        const QDateTime now = QDateTime::currentDateTime();
        for (const auto &s : std::as_const(m_sources))
            if (!isWeb(s.address))
                readLocal(s.address);
        checkReminders();
        pickUpcoming();
        emit changed();
        m_minute.start(60000 - int(now.toMSecsSinceEpoch() % 60000) + 20);
    }
    Q_INVOKABLE void checkReminders()
    {
        const QDateTime now = QDateTime::currentDateTime();
        if (m_remind) {
            for (const auto &v : between(now.addSecs(-60), now.addSecs(m_before * 60 + 1))) {
                const auto e = v.toMap();
                const QDateTime start = QDateTime::fromMSecsSinceEpoch(qint64(e["start"].toDouble()));
                const QString key = e["uid"].toString() + QString::number(e["start"].toLongLong());
                if (e["allDay"].toBool() || start < now.addSecs(-60) || start > now.addSecs(m_before * 60 + 1) || m_reminded.contains(key))
                    continue;
                m_reminded.insert(key);
                emit reminder(e);
            }
        }
    }

    QNetworkAccessManager m_net;
    QTimer m_refresh, m_minute;
    QString m_file, m_cache, m_target, m_ownColor = "#4f8cff";
    Ptr m_own;
    QList<Source> m_sources;
    QVariantList m_upcoming, m_remote;
    QVariantMap m_status;
    QSet<QString> m_reminded;
    int m_revision = 0, m_before = 10;
    bool m_remind = false;
};
