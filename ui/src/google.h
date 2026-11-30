#pragma once
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimeZone>
#include <QTimer>
#include <QUrlQuery>
#include <QVariantList>
#include <functional>
#include <memory>

// Google Calendar, in both directions. Signing in happens in the browser, with an OAuth client
// of the user's own; the tokens are kept in ~/.local/share/perch/google.json (0600).
class Google : public QObject {
    Q_OBJECT
    // "none" (no client yet), "ready" (can sign in), "waiting" (for the browser),
    // "loading", "ok", "offline", "expired" (has to sign in again)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY changed)
public:
    static constexpr int kRefreshMinutes = 5, kDaysBack = 45, kDaysAhead = 400;

    explicit Google(const QString &dataDir = defaultDir(), const QString &api = "https://www.googleapis.com/calendar/v3",
                    const QString &tokens = "https://oauth2.googleapis.com", QObject *parent = nullptr)
        : QObject(parent), m_file(dataDir + "/google.json"), m_api(api), m_tokens(tokens)
    {
        m_net.setTransferTimeout(30000);
        QFile f(m_file);
        if (f.open(QIODevice::ReadOnly)) {
            const auto o = QJsonDocument::fromJson(f.readAll()).object();
            m_client = o["client_id"].toString();
            m_secret = o["client_secret"].toString();
            m_refreshToken = o["refresh_token"].toString();
            m_hidden = o["hidden"].toVariant().toStringList();
        }
        m_status = m_client.isEmpty() ? "none" : m_refreshToken.isEmpty() ? "ready" : "loading";
        connect(&m_timer, &QTimer::timeout, this, &Google::refresh);
        m_timer.start(kRefreshMinutes * 60 * 1000);
        connect(&m_server, &QTcpServer::newConnection, this, &Google::answerBrowser);
        m_giveUp.setSingleShot(true);
        m_giveUp.setInterval(5 * 60 * 1000);
        connect(&m_giveUp, &QTimer::timeout, this, &Google::cancelSignIn);
    }
    QString status() const { return m_status; }
    QString message() const { return m_message; }
    QVariantList calendars() const { return m_calendars; }

    // The client_secret_….json of an OAuth client of the type "Desktop app"
    Q_INVOKABLE bool loadClient(const QString &path)
    {
        QFile f(path);
        const auto o = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.read(100000)).object()["installed"].toObject() : QJsonObject();
        if (o["client_id"].toString().isEmpty() || o["client_secret"].toString().isEmpty()) {
            m_message = "This is not the file of an OAuth client of the type \"Desktop app\"";
            emit changed();
            return false;
        }
        m_client = o["client_id"].toString();
        m_secret = o["client_secret"].toString();
        forget();
        store();
        set("ready");
        return true;
    }
    Q_INVOKABLE void signIn()
    {
        if (m_client.isEmpty())
            return;
        m_server.close();
        if (!m_server.listen(QHostAddress::LocalHost))
            return set("ready", m_server.errorString());
        m_state = random();
        m_verifier = random();
        m_giveUp.start();
        set("waiting");
        emit browserWanted(signInUrl());
    }
    Q_INVOKABLE void cancelSignIn()
    {
        m_server.close();
        m_giveUp.stop();
        set(m_client.isEmpty() ? "none" : m_refreshToken.isEmpty() ? "ready" : "loading");
        refresh();
    }
    // Signs out, here and at Google.
    Q_INVOKABLE void signOut()
    {
        if (!m_refreshToken.isEmpty())
            send("POST", QUrl(m_tokens + "/revoke"), "token=" + QUrl::toPercentEncoding(m_refreshToken), {}, [](int, const QJsonObject &) {});
        forget();
        store();
        set("ready");
        emit eventsChanged({});
    }
    Q_INVOKABLE void show(const QString &id, bool on)
    {
        m_hidden.removeAll(id);
        if (!on)
            m_hidden << id;
        store();
        refresh();
    }

    Q_INVOKABLE void refresh()
    {
        if (m_refreshToken.isEmpty() || m_status == "waiting")
            return;
        const int round = ++m_round;
        pages(url("/users/me/calendarList"), round, {}, [this, round](const QJsonArray &items) {
            m_calendars.clear();
            for (const auto &v : items) {
                const auto c = v.toObject();
                const QString role = c["accessRole"].toString(), id = c["id"].toString();
                m_calendars << QVariantMap{{"id", id},
                                           {"name", c["summaryOverride"].toString(c["summary"].toString())},
                                           {"color", c["backgroundColor"].toString("#4f8cff")},
                                           {"primary", c["primary"].toBool()},
                                           {"writable", role == "owner" || role == "writer"},
                                           {"on", !m_hidden.contains(id) && role != "freeBusyReader"}};
            }
            auto all = std::make_shared<QVariantList>();
            auto left = std::make_shared<int>(1);
            auto one = [this, all, left] {
                if (--*left > 0)
                    return;
                set("ok");
                emit eventsChanged(*all);
            };
            const QDateTime now = QDateTime::currentDateTimeUtc();
            for (const auto &v : std::as_const(m_calendars)) {
                const auto c = v.toMap();
                if (!c["on"].toBool())
                    continue;
                ++*left;
                QUrl u = url("/calendars/" + QString::fromLatin1(QUrl::toPercentEncoding(c["id"].toString())) + "/events");
                u.setQuery(QUrlQuery{{"singleEvents", "true"}, {"maxResults", "2500"},
                                     {"timeMin", now.addDays(-kDaysBack).toString(Qt::ISODate)},
                                     {"timeMax", now.addDays(kDaysAhead).toString(Qt::ISODate)}});
                pages(u, round, {}, [all, c, one](const QJsonArray &events) {
                    for (const auto &e : events)
                        if (const auto m = event(e.toObject(), c); !m.isEmpty())
                            *all << m;
                    one();
                });
            }
            one();
        });
    }

    // Puts a new event into a calendar. If that fails, `addFailed` is sent with the line.
    void add(const QString &calendar, const QString &line, const QString &day, const QString &repeat, const QString &title,
             const QDateTime &from, const QDateTime &to)
    {
        QJsonObject o{{"summary", title}};
        if (from.isValid()) {
            const QString zone = QString::fromLatin1(QTimeZone::systemTimeZoneId());
            auto at = [&](const QDateTime &t) {
                return QJsonObject{{"dateTime", t.toOffsetFromUtc(t.offsetFromUtc()).toString(Qt::ISODate)}, {"timeZone", zone}};
            };
            o["start"] = at(from);
            o["end"] = at(to);
        } else {
            const QDate d = QDate::fromString(day, Qt::ISODate);
            o["start"] = QJsonObject{{"date", day}};
            o["end"] = QJsonObject{{"date", d.addDays(1).toString(Qt::ISODate)}};
        }
        if (!repeat.isEmpty())
            o["recurrence"] = QJsonArray{"RRULE:FREQ=" + repeat.toUpper()};
        change("POST", "/calendars/" + QString::fromLatin1(QUrl::toPercentEncoding(calendar)) + "/events",
               QJsonDocument(o).toJson(QJsonDocument::Compact), [this, line, day, repeat] { emit addFailed(line, day, repeat); });
    }
    // Of a repeated event, only this one time is removed.
    void remove(const QString &calendar, const QString &id)
    {
        change("DELETE",
               "/calendars/" + QString::fromLatin1(QUrl::toPercentEncoding(calendar)) + "/events/" + QString::fromLatin1(QUrl::toPercentEncoding(id)),
               {}, [] {});
    }

    // An event in the form the calendar uses; empty for cancelled and declined ones.
    static QVariantMap event(const QJsonObject &e, const QVariantMap &calendar)
    {
        if (e["status"].toString() == "cancelled" || e["eventType"].toString() == "workingLocation")
            return {};
        for (const auto &a : e["attendees"].toArray())
            if (a.toObject()["self"].toBool() && a.toObject()["responseStatus"].toString() == "declined")
                return {};
        const bool allDay = e["start"].toObject().contains("date");
        auto at = [&](const char *k) {
            const auto o = e[QLatin1String(k)].toObject();
            return allDay ? QDate::fromString(o["date"].toString(), Qt::ISODate).startOfDay()
                          : QDateTime::fromString(o["dateTime"].toString(), Qt::ISODate).toLocalTime();
        };
        const QDateTime start = at("start"), end = at("end");
        if (!start.isValid())
            return {};
        QString link = e["hangoutLink"].toString();
        for (const auto &v : e["conferenceData"].toObject()["entryPoints"].toArray())
            if (link.isEmpty() && v.toObject()["entryPointType"].toString() == "video")
                link = v.toObject()["uri"].toString();
        return {{"uid", e["id"].toString()},
                {"title", e["summary"].toString("Untitled")},
                {"start", double(start.toMSecsSinceEpoch())},
                {"end", double((end.isValid() ? end : start).toMSecsSinceEpoch())},
                {"date", start.date().toString(Qt::ISODate)},
                {"allDay", allDay},
                {"repeats", e.contains("recurringEventId")},
                {"location", e["location"].toString()},
                {"link", link.startsWith("https://") ? link : QString()},
                {"color", calendar["color"]},
                {"source", calendar["name"]},
                {"calendar", calendar["id"]},
                {"own", calendar["writable"].toBool()}};
    }

signals:
    void changed();
    void eventsChanged(const QVariantList &events);
    void addFailed(const QString &line, const QString &day, const QString &repeat);
    void browserWanted(const QUrl &url);

private:
    static QString defaultDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/perch"; }
    static QString random()
    {
        QByteArray b(48, 0);
        QRandomGenerator::system()->generate(b.begin(), b.end());
        return QString::fromLatin1(b.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    }
    QUrl url(const QString &path) const { return QUrl(m_api + path, QUrl::StrictMode); }
    QString redirect() const { return QString("http://127.0.0.1:%1").arg(m_server.serverPort()); }
    void set(const QString &status, const QString &message = {})
    {
        m_status = status;
        m_message = message;
        emit changed();
    }
    void forget()
    {
        ++m_round;
        m_refreshToken.clear();
        m_token.clear();
        m_calendars.clear();
        m_hidden.clear();
    }
    void store()
    {
        QDir().mkpath(QFileInfo(m_file).absolutePath());
        QSaveFile f(m_file);
        if (!f.open(QIODevice::WriteOnly))
            return;
        f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        f.write(QJsonDocument(QJsonObject{{"client_id", m_client},
                                          {"client_secret", m_secret},
                                          {"refresh_token", m_refreshToken},
                                          {"hidden", QJsonArray::fromStringList(m_hidden)}})
                    .toJson());
        f.commit();
    }

    // ---- signing in: the browser comes back to a port on this computer ----
    QUrl signInUrl() const
    {
        const QByteArray hash = QCryptographicHash::hash(m_verifier.toLatin1(), QCryptographicHash::Sha256);
        QUrl u("https://accounts.google.com/o/oauth2/v2/auth");
        u.setQuery(QUrlQuery{{"client_id", m_client},
                             {"redirect_uri", redirect()},
                             {"response_type", "code"},
                             {"scope", "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly"},
                             {"access_type", "offline"},
                             {"prompt", "consent"},
                             {"state", m_state},
                             {"code_challenge_method", "S256"},
                             {"code_challenge", QString::fromLatin1(hash.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals))}});
        return u;
    }
    void answerBrowser()
    {
        while (auto *s = m_server.nextPendingConnection()) {
            connect(s, &QTcpSocket::disconnected, s, &QObject::deleteLater);
            connect(s, &QTcpSocket::readyRead, this, [this, s] {
                const QByteArray line = s->readLine(8192);
                s->readAll();
                const QUrlQuery q(QUrl(QString::fromLatin1(line.split(' ').value(1))));
                const bool ours = m_server.isListening() && q.queryItemValue("state") == m_state && !m_state.isEmpty();
                const bool good = ours && !q.queryItemValue("code").isEmpty();
                const QByteArray text = good ? "Perch is connected. You can close this page." : "Signing in did not work.";
                s->write("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: close\r\n\r\n" + text);
                s->disconnectFromHost();
                if (!ours)
                    return;
                const QString back = redirect();
                m_server.close();
                m_giveUp.stop();
                m_state.clear();
                if (!good)
                    return set(m_refreshToken.isEmpty() ? "ready" : "expired", "Signing in was cancelled");
                exchange({{"grant_type", "authorization_code"},
                          {"code", q.queryItemValue("code", QUrl::FullyDecoded)},
                          {"code_verifier", m_verifier},
                          {"redirect_uri", back}},
                         [this](const QString &problem) {
                             if (!problem.isEmpty())
                                 return set("ready", problem);
                             set("loading");
                             refresh();
                         });
            });
        }
    }
    void exchange(QList<std::pair<QString, QString>> form, const std::function<void(const QString &)> &then)
    {
        form << std::pair{QString("client_id"), m_client} << std::pair{QString("client_secret"), m_secret};
        QByteArray body;
        for (const auto &[k, v] : std::as_const(form))
            body += (body.isEmpty() ? "" : "&") + QUrl::toPercentEncoding(k) + '=' + QUrl::toPercentEncoding(v);
        send("POST", QUrl(m_tokens + "/token"), body, {}, [this, then](int code, const QJsonObject &o) {
            if (code == 200 && !o["access_token"].toString().isEmpty()) {
                m_token = o["access_token"].toString();
                m_until = QDateTime::currentDateTimeUtc().addSecs(o["expires_in"].toInt(3600) - 60);
                if (const QString r = o["refresh_token"].toString(); !r.isEmpty()) {
                    m_refreshToken = r;
                    store();
                }
                return then({});
            }
            then(code == 0 ? "offline" : o["error_description"].toString(o["error"].toString("Google said no")));
        });
    }
    void withToken(const std::function<void(const QString &)> &then)
    {
        if (!m_token.isEmpty() && QDateTime::currentDateTimeUtc() < m_until)
            return then({});
        exchange({{"grant_type", "refresh_token"}, {"refresh_token", m_refreshToken}}, then);
    }
    void problem(const QString &text)
    {
        if (text == "offline")
            set("offline");
        else
            set("expired", text);
    }

    // Reads a list to its last page.
    void pages(const QUrl &u, int round, const QJsonArray &sofar, const std::function<void(const QJsonArray &)> &then, const QString &page = {})
    {
        withToken([=, this](const QString &bad) {
            if (round != m_round)
                return;
            if (!bad.isEmpty())
                return problem(bad);
            QUrl full = u;
            QUrlQuery q(u);
            if (!page.isEmpty())
                q.addQueryItem("pageToken", QString::fromLatin1(QUrl::toPercentEncoding(page)));
            full.setQuery(q);
            send("GET", full, {}, m_token, [=, this](int code, const QJsonObject &o) {
                if (round != m_round)
                    return;
                if (code != 200) {
                    if (code == 401)
                        m_token.clear();
                    return set(code == 401 ? "expired" : "offline", o["error"].toObject()["message"].toString());
                }
                QJsonArray all = sofar;
                for (const auto &v : o["items"].toArray())
                    all << v;
                if (const QString more = o["nextPageToken"].toString(); !more.isEmpty())
                    return pages(u, round, all, then, more);
                then(all);
            });
        });
    }
    void change(const QByteArray &verb, const QString &path, const QByteArray &body, const std::function<void()> &failed)
    {
        withToken([=, this](const QString &bad) {
            if (!bad.isEmpty()) {
                problem(bad);
                return failed();
            }
            send(verb, url(path), body, m_token, [=, this](int code, const QJsonObject &o) {
                // 410: somebody else was faster.
                if ((code >= 200 && code < 300) || code == 410)
                    return refresh();
                set(m_status, code ? o["error"].toObject()["message"].toString("Google said no") : QString("No connection"));
                failed();
            });
        });
    }
    void send(const QByteArray &verb, const QUrl &u, const QByteArray &body, const QString &token,
              const std::function<void(int, const QJsonObject &)> &then)
    {
        QNetworkRequest req(u);
        req.setHeader(QNetworkRequest::UserAgentHeader, "Perch");
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        if (!body.isEmpty())
            req.setHeader(QNetworkRequest::ContentTypeHeader, token.isEmpty() ? "application/x-www-form-urlencoded" : "application/json");
        if (!token.isEmpty())
            req.setRawHeader("Authorization", "Bearer " + token.toLatin1());
        auto *r = m_net.sendCustomRequest(req, verb, body);
        connect(r, &QNetworkReply::finished, this, [r, then] {
            r->deleteLater();
            then(r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(), QJsonDocument::fromJson(r->readAll()).object());
        });
    }

    QNetworkAccessManager m_net;
    QTcpServer m_server;
    QTimer m_timer, m_giveUp;
    QString m_file, m_api, m_tokens, m_client, m_secret, m_refreshToken, m_token, m_state, m_verifier, m_status, m_message;
    QDateTime m_until;
    QStringList m_hidden;
    QVariantList m_calendars;
    int m_round = 0;
};
