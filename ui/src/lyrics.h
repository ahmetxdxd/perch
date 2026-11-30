#pragma once
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QUrlQuery>
#include <QVariantList>

// The words of the song that plays: from the player, from a .lrc file beside the music,
// from earlier, or from LRCLIB. Off unless the user turns it on, because the title and
// artist of every song are sent to lrclib.net.
class Lyrics : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList lines READ lines NOTIFY changed)
    // "", "loading", "ok" (timed), "plain" (without times), "instrumental", "none", "offline"
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QString song READ song NOTIFY changed)
    // Seconds by which the words come earlier (positive) or later
    Q_PROPERTY(double offset READ offset WRITE setOffset NOTIFY offsetChanged)
public:
    explicit Lyrics(const QString &cacheDir = defaultCache(), QObject *parent = nullptr) : QObject(parent), m_cache(cacheDir)
    {
        m_net.setTransferTimeout(15000);
    }

    QVariantList lines() const { return m_lines; }
    QString status() const { return m_status; }
    QString song() const { return m_song; }
    double offset() const { return m_offset; }
    void setOffset(double sec)
    {
        sec = qBound(-30.0, sec, 30.0);
        if (qFuzzyCompare(sec + 100, m_offset + 100))
            return;
        m_offset = sec;
        emit offsetChanged();
    }

    struct Song {
        QString title, artist, album, file, embedded;
        double length = 0;
    };
    void load(const Song &raw)
    {
        const QString key = raw.title + '\n' + raw.artist;
        if (key == m_key)
            return;
        m_key = key;
        m_raw = raw;
        m_status.clear();
        m_lines.clear();
        m_length = raw.length;
        const auto [title, artist] = clean(raw.title, raw.artist);
        m_song = artist.isEmpty() ? title : artist + " – " + title;
        setOffset(0);
        if (title.isEmpty())
            return setStatus("none");
        if (use(raw.embedded, {}) || useFileBeside(raw.file) || useCache())
            return;
        if (artist.isEmpty())
            return setStatus("none");
        setStatus("loading");
        QUrlQuery q;
        q.addQueryItem("track_name", enc(title));
        q.addQueryItem("artist_name", enc(artist));
        if (!raw.album.isEmpty())
            q.addQueryItem("album_name", enc(raw.album));
        if (raw.length > 0)
            q.addQueryItem("duration", QString::number(qRound(raw.length)));
        get("get", q, key, [this, key, title = title, artist = artist](const QJsonDocument &doc) {
            if (take(doc.object(), true))
                return;
            // Not under exactly this name and length: look for something close.
            QUrlQuery s;
            s.addQueryItem("track_name", enc(title));
            s.addQueryItem("artist_name", enc(artist));
            get("search", s, key, [this](const QJsonDocument &list) {
                if (!take(best(list.array(), m_length), true))
                    remember({});
            });
        });
    }
    void clear()
    {
        m_key.clear();
        m_song.clear();
        m_lines.clear();
        setStatus("");
    }

    // The line sung at a moment, or -1.
    Q_INVOKABLE int lineAt(double sec) const
    {
        if (m_status != "ok")
            return -1;
        const double t = sec + m_offset + 0.25;
        int at = -1;
        for (int i = 0; i < m_lines.size() && m_lines[i].toMap()["t"].toDouble() <= t; ++i)
            at = i;
        return at;
    }
    // How much of a line was sung, 0 to 1. Nobody sings a line slower than 0.6 s per
    // word, so that long pauses do not drag it out.
    Q_INVOKABLE double lineProgress(int at, double sec) const
    {
        if (at < 0 || at >= m_lines.size())
            return 0;
        const auto line = m_lines[at].toMap();
        const double start = line["t"].toDouble();
        const double next = at + 1 < m_lines.size() ? m_lines[at + 1].toMap()["t"].toDouble() : start + 4;
        const int words = qMax<int>(1, line["text"].toString().split(' ', Qt::SkipEmptyParts).size());
        const double lasts = qMax(0.4, qMin(next - start, 0.8 + words * 0.6));
        return qBound(0.0, (sec + m_offset + 0.25 - start) / lasts, 1.0);
    }

    static QVariantList parse(const QString &lrc)
    {
        static const QRegularExpression stamp(R"(\G\s*\[(\d+):(\d+(?:[.:]\d+)?)\])");
        static const QRegularExpression word(R"(<\d+:\d+(?:[.:]\d+)?>)");
        static const QRegularExpression shift(R"(^\[offset:\s*([+-]?\d+)\s*\])", QRegularExpression::MultilineOption);
        const double off = shift.match(lrc).captured(1).toDouble() / 1000;
        QVariantList out;
        for (const auto &raw : lrc.split('\n')) {
            // One text may carry several times, for a chorus.
            QList<double> times;
            qsizetype end = 0;
            for (auto m = stamp.match(raw); m.hasMatch(); m = stamp.match(raw, end)) {
                times << m.captured(1).toInt() * 60 + m.captured(2).replace(':', '.').toDouble() - off;
                end = m.capturedEnd();
            }
            const QString text = raw.mid(end).remove(word).simplified();
            for (double t : times)
                out << QVariantMap{{"t", qMax(0.0, t)}, {"text", text}};
        }
        std::stable_sort(out.begin(), out.end(),
                         [](const QVariant &a, const QVariant &b) { return a.toMap()["t"].toDouble() < b.toMap()["t"].toDouble(); });
        return out;
    }

    // Players in the browser report video titles: "Artist - Song (Official Video)".
    static std::pair<QString, QString> clean(QString title, QString artist)
    {
        static const QRegularExpression extra(
            R"(\s*[(\[][^)\]]*\b(official|video|audio|lyrics?|visuali[sz]er|hd|4k|m/?v|remaster(?:ed)?|explicit|live session)\b[^)\]]*[)\]])",
            QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression version(R"(\s+-\s+(\d{4}\s+)?remaster(ed)?(\s+\d{4})?(\s+version)?\s*$)",
                                                QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression guest(R"(\s*[(\[]?\b(feat|ft)\.?\s.*$)", QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression channel(R"((\s+-\s+Topic|\s*VEVO)\s*$)", QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression dash(R"(\s+[-–—]\s+)");
        title.remove(extra).remove(version).remove(guest);
        artist.remove(channel);
        artist = artist.section(", ", 0, 0).trimmed();
        title = title.trimmed();
        if (const auto m = dash.match(title); m.hasMatch()) {
            const QString left = title.left(m.capturedStart()).trimmed(), right = title.mid(m.capturedEnd()).trimmed();
            auto squeeze = [](const QString &s) { return s.toLower().remove(' '); };
            // The uploader is often no artist; the part before the dash is.
            if (artist.isEmpty() || squeeze(left).contains(squeeze(artist)) || squeeze(artist).contains(squeeze(left))) {
                artist = left;
                title = right;
            }
        }
        return {title, artist};
    }

    // Of the search results, the one with times and the closest length.
    static QJsonObject best(const QJsonArray &list, double length)
    {
        QJsonObject found;
        double score = 1e9;
        for (const auto &v : list) {
            const auto o = v.toObject();
            const bool timed = !o["syncedLyrics"].toString().isEmpty();
            if (!timed && o["plainLyrics"].toString().isEmpty())
                continue;
            const double diff = length > 0 ? qAbs(o["duration"].toDouble() - length) : 0;
            // Times only fit a recording of the same length.
            const double s = diff + (timed && diff <= 5 ? 0 : 1000);
            if (s < score) {
                score = s;
                found = o;
            }
        }
        if (score >= 1000)
            found.remove("syncedLyrics");
        return found;
    }

signals:
    void changed();
    void offsetChanged();

private:
    static QString defaultCache() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/perch/lyrics"; }
    static QString enc(const QString &s) { return QString::fromLatin1(QUrl::toPercentEncoding(s)); }

    template<typename F> void get(const QString &path, const QUrlQuery &q, const QString &key, F then)
    {
        QUrl url("https://lrclib.net/api/" + path);
        url.setQuery(q);
        QNetworkRequest req(url);
        req.setHeader(QNetworkRequest::UserAgentHeader, "Perch/" PERCH_VERSION);
        auto *r = m_net.get(req);
        connect(r, &QNetworkReply::finished, this, [this, r, key, then] {
            r->deleteLater();
            if (key != m_key)
                return;
            if (r->error() != QNetworkReply::NoError && r->error() != QNetworkReply::ContentNotFoundError) {
                setStatus("offline");
                // Try again in a while, if it is still the same song.
                QTimer::singleShot(30000, this, [this, key] {
                    if (key != m_key || m_status != "offline")
                        return;
                    m_key.clear();
                    load(Song(m_raw));
                });
                return;
            }
            then(QJsonDocument::fromJson(r->readAll()));
        });
    }

    bool use(const QString &timed, const QString &plain)
    {
        m_lines = parse(timed);
        if (!m_lines.isEmpty()) {
            setStatus("ok");
            return true;
        }
        const QString text = plain.isEmpty() ? timed : plain;
        if (text.trimmed().isEmpty())
            return false;
        for (const auto &line : text.trimmed().split('\n'))
            m_lines << QVariantMap{{"t", -1.0}, {"text", line.trimmed()}};
        setStatus("plain");
        return true;
    }
    bool take(const QJsonObject &o, bool store)
    {
        const bool found = use(o["syncedLyrics"].toString(), o["plainLyrics"].toString());
        if (!found && o["instrumental"].toBool())
            setStatus("instrumental");
        else if (!found)
            return false;
        if (store)
            remember(o);
        return true;
    }
    bool useFileBeside(const QString &url)
    {
        const QUrl u(url);
        if (!u.isLocalFile())
            return false;
        const QFileInfo info(u.toLocalFile());
        QFile f(info.absolutePath() + '/' + info.completeBaseName() + ".lrc");
        return f.size() < 1000000 && f.open(QIODevice::ReadOnly) && use(QString::fromUtf8(f.readAll()), {});
    }

    QString cacheFile() const
    {
        return m_cache + '/' + QString::fromLatin1(QCryptographicHash::hash(m_song.toUtf8(), QCryptographicHash::Sha1).toHex()) + ".json";
    }
    bool useCache()
    {
        QFile f(cacheFile());
        if (!f.open(QIODevice::ReadOnly))
            return false;
        const auto o = QJsonDocument::fromJson(f.readAll()).object();
        if (o.isEmpty()) {
            // Nothing was found; ask again after a week.
            if (QFileInfo(f).lastModified().daysTo(QDateTime::currentDateTime()) >= 7)
                return false;
            setStatus("none");
            return true;
        }
        return take(o, false);
    }
    // Keeps the last 300 songs, so that they need no second request.
    void remember(const QJsonObject &o)
    {
        QDir().mkpath(m_cache);
        QSaveFile f(cacheFile());
        if (f.open(QIODevice::WriteOnly)) {
            QJsonObject keep;
            for (const char *k : {"syncedLyrics", "plainLyrics", "instrumental"})
                if (o.contains(QLatin1String(k)))
                    keep[QLatin1String(k)] = o[QLatin1String(k)];
            f.write(QJsonDocument(keep).toJson(QJsonDocument::Compact));
            f.commit();
        }
        const auto files = QDir(m_cache).entryInfoList({"*.json"}, QDir::Files, QDir::Time);
        for (qsizetype i = 300; i < files.size(); ++i)
            QFile::remove(files[i].filePath());
        if (o.isEmpty())
            setStatus("none");
    }

    void setStatus(const QString &s)
    {
        m_status = s;
        emit changed();
    }
    QNetworkAccessManager m_net;
    Song m_raw;
    QVariantList m_lines;
    QString m_key, m_song, m_status, m_cache;
    double m_offset = 0, m_length = 0;
};
