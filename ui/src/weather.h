#pragma once
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QTimer>
#include <QUrlQuery>

// Current weather and the next hours from Open-Meteo, which needs no account. Only
// the city name and its coordinates leave the computer; no city, no request.
class Weather : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool ok READ ok NOTIFY changed)
    Q_PROPERTY(double tempC READ tempC NOTIFY changed)
    Q_PROPERTY(QString icon READ icon NOTIFY changed)
    Q_PROPERTY(int kind READ kind NOTIFY changed)
    Q_PROPERTY(QString place READ place NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantList hours READ hours NOTIFY changed)
public:
    explicit Weather(QObject *parent = nullptr) : QObject(parent)
    {
        m_net.setTransferTimeout(15000);
        m_timer.setSingleShot(true);
        connect(&m_timer, &QTimer::timeout, this, [this] { refresh(m_city); });
    }

    bool ok() const { return m_ok; }
    double tempC() const { return m_temp; }
    QString icon() const { return m_icon; }
    int kind() const { return m_kind; }
    QString place() const { return m_place; }
    QString status() const { return m_status; }
    QVariantList hours() const { return m_hours; }

    void refresh(const QString &city)
    {
        if (city != m_city)
            m_ok = false;
        m_city = city;
        m_timer.stop();
        if (city.isEmpty())
            return finish("", false);
        setStatus("loading");
        QUrl url("https://geocoding-api.open-meteo.com/v1/search");
        QUrlQuery q;
        q.addQueryItem("name", QString::fromUtf8(QUrl::toPercentEncoding(city)));
        q.addQueryItem("count", "1");
        url.setQuery(q);
        get(url, city, [this, city](const QJsonObject &o) {
            const auto hits = o["results"].toArray();
            if (hits.isEmpty())
                return finish("notfound", false);
            const auto h = hits[0].toObject();
            forecast(h["latitude"].toDouble(), h["longitude"].toDouble(), h["name"].toString(), city);
        });
    }

    // Turns a WMO weather code into a symbol and a category (0-9).
    static std::pair<QString, int> describe(int code)
    {
        struct Row { int max; const char *icon; int kind; };
        static const Row table[] = {
            {0, "☀", 0},  {2, "⛅", 1}, {3, "☁", 2},  {48, "🌫", 3}, {57, "🌦", 4},
            {67, "🌧", 5}, {77, "❄", 6}, {82, "🌧", 7}, {86, "❄", 8}, {99, "⛈", 9},
        };
        for (const auto &r : table)
            if (code <= r.max)
                return {QString::fromUtf8(r.icon), r.kind};
        return {"?", -1};
    }

signals:
    void changed();

private:
    template<typename F> void get(const QUrl &url, const QString &city, F then)
    {
        auto *r = m_net.get(QNetworkRequest(url));
        connect(r, &QNetworkReply::finished, this, [this, r, city, then] {
            r->deleteLater();
            if (city != m_city)
                return; // The setting changed meanwhile.
            if (r->error() != QNetworkReply::NoError)
                return finish("offline", m_ok);
            then(QJsonDocument::fromJson(r->readAll()).object());
        });
    }

    void forecast(double lat, double lon, const QString &place, const QString &city)
    {
        QUrl url("https://api.open-meteo.com/v1/forecast");
        QUrlQuery q;
        q.addQueryItem("latitude", QString::number(lat));
        q.addQueryItem("longitude", QString::number(lon));
        q.addQueryItem("current", "temperature_2m,weather_code");
        q.addQueryItem("hourly", "temperature_2m,weather_code");
        q.addQueryItem("forecast_hours", "13");
        q.addQueryItem("timezone", "auto");
        url.setQuery(q);
        get(url, city, [this, place](const QJsonObject &o) {
            const auto cur = o["current"].toObject();
            if (cur.isEmpty())
                return finish("offline", m_ok);
            m_temp = cur["temperature_2m"].toDouble();
            std::tie(m_icon, m_kind) = describe(cur["weather_code"].toInt());
            m_place = place;
            m_hours.clear();
            const auto hourly = o["hourly"].toObject();
            const auto times = hourly["time"].toArray(), temps = hourly["temperature_2m"].toArray(),
                       codes = hourly["weather_code"].toArray();
            for (int i = 3; i < times.size() && m_hours.size() < 4; i += 3)
                m_hours << QVariantMap{{"hour", times[i].toString().mid(11, 2).toInt()},
                                       {"tempC", temps[i].toDouble()},
                                       {"icon", describe(codes[i].toInt()).first}};
            finish("ok", true);
        });
    }

    void finish(const QString &status, bool ok)
    {
        m_ok = ok;
        setStatus(status);
        if (status == "ok")
            m_timer.start(15 * 60 * 1000);
        else if (status == "offline")
            m_timer.start(60 * 1000);
    }
    void setStatus(const QString &status)
    {
        m_status = status;
        emit changed();
    }

    QNetworkAccessManager m_net;
    QTimer m_timer;
    QString m_city, m_icon, m_place, m_status;
    QVariantList m_hours;
    int m_kind = -1;
    double m_temp = 0;
    bool m_ok = false;
};
