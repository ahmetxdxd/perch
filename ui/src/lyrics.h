#pragma once
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QRegularExpression>
#include <QUrlQuery>
#include <QVariantList>

// Time-synchronised lyrics from LRCLIB. Off unless the user turns it on, because the
// title and artist of every song are sent to lrclib.net.
class Lyrics : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList lines READ lines NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
public:
    explicit Lyrics(QObject *parent = nullptr) : QObject(parent) { m_net.setTransferTimeout(15000); }

    QVariantList lines() const { return m_lines; }
    QString status() const { return m_status; }

    void load(const QString &title, const QString &artist, const QString &album, double lengthSec)
    {
        const QString key = title + '\n' + artist;
        if (key == m_key)
            return;
        m_key = key;
        m_lines.clear();
        if (title.isEmpty() || artist.isEmpty())
            return setStatus("none");
        setStatus("loading");
        auto enc = [](const QString &s) { return QString::fromLatin1(QUrl::toPercentEncoding(s)); };
        QUrl url("https://lrclib.net/api/get");
        QUrlQuery q;
        q.addQueryItem("track_name", enc(title));
        q.addQueryItem("artist_name", enc(artist));
        if (!album.isEmpty())
            q.addQueryItem("album_name", enc(album));
        if (lengthSec > 0)
            q.addQueryItem("duration", QString::number(qRound(lengthSec)));
        url.setQuery(q);
        QNetworkRequest req(url);
        req.setHeader(QNetworkRequest::UserAgentHeader, "Perch/" PERCH_VERSION);
        auto *r = m_net.get(req);
        connect(r, &QNetworkReply::finished, this, [this, r, key] {
            r->deleteLater();
            if (key != m_key)
                return;
            m_lines = parse(QJsonDocument::fromJson(r->readAll()).object()["syncedLyrics"].toString());
            if (r->error() != QNetworkReply::NoError && r->error() != QNetworkReply::ContentNotFoundError) {
                m_key.clear(); // Try again next time.
                return setStatus("offline");
            }
            setStatus(m_lines.isEmpty() ? "none" : "ok");
        });
    }
    void clear()
    {
        m_key.clear();
        m_lines.clear();
        setStatus("");
    }

    // The line sung at a moment, or -1.
    Q_INVOKABLE int lineAt(double sec) const
    {
        int at = -1;
        for (int i = 0; i < m_lines.size() && m_lines[i].toMap()["t"].toDouble() <= sec + 0.25; ++i)
            at = i;
        return at;
    }

    static QVariantList parse(const QString &lrc)
    {
        static const QRegularExpression stamp(R"(^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$)");
        QVariantList out;
        for (const auto &line : lrc.split('\n')) {
            const auto m = stamp.match(line);
            if (m.hasMatch())
                out << QVariantMap{{"t", m.captured(1).toInt() * 60 + m.captured(2).toDouble()}, {"text", m.captured(3).trimmed()}};
        }
        return out;
    }

signals:
    void changed();

private:
    void setStatus(const QString &s)
    {
        m_status = s;
        emit changed();
    }
    QNetworkAccessManager m_net;
    QVariantList m_lines;
    QString m_key, m_status;
};
