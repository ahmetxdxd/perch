#pragma once
#include <QColor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlPropertyMap>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>

// User settings, stored in ~/.config/perch/config.ini. Every entry of `specs` is a
// property of the same name in QML; assigning it validates, stores and announces it.
class Settings : public QQmlPropertyMap {
    Q_OBJECT
public:
    explicit Settings(const QString &file = defaultFile(), QObject *parent = nullptr)
        : QQmlPropertyMap(this, parent), m_store(file, QSettings::IniFormat)
    {
        QDir().mkpath(QFileInfo(file).absolutePath());
        for (const auto &s : specs()) {
            const QVariant stored = m_store.value(s.key);
            insert(s.name, stored.isValid() ? clean(s, stored) : s.fallback);
        }
        protect();
        connect(this, &QQmlPropertyMap::valueChanged, this, [this](const QString &name, const QVariant &v) {
            if (const Spec *s = find(name)) {
                m_store.setValue(s->key, v);
                m_store.sync();
                protect();
            }
        });
    }

    template<typename T> T get(const char *name) const { return value(QLatin1String(name)).template value<T>(); }
    bool on(const char *name) const { return value(QLatin1String(name)).toBool(); }
    QString text(const char *name) const { return value(QLatin1String(name)).toString(); }

    // Changes one entry of a map setting; an empty value removes it.
    Q_INVOKABLE void setEntry(const QString &name, const QString &key, const QString &entry)
    {
        auto map = value(name).toMap();
        if (entry.isEmpty())
            map.remove(key);
        else
            map[key] = entry;
        put(name, map);
    }
    Q_INVOKABLE void put(const QString &name, const QVariant &v)
    {
        const QVariant next = updateValue(name, v);
        if (next == value(name))
            return;
        insert(name, next);
        emit valueChanged(name, next);
    }

    // Back to the defaults: everything, or only what belongs to the look.
    Q_INVOKABLE void reset(bool lookOnly = false)
    {
        for (const auto &s : specs())
            if (!lookOnly || isLook(s))
                put(s.name, s.fallback);
    }

    // ---- saved looks: all settings that make up the appearance, under a name ----
    Q_INVOKABLE void saveLook(const QString &name)
    {
        if (!name.trimmed().isEmpty())
            setEntry("looks", name.trimmed(), QString::fromUtf8(QJsonDocument(pack(true)).toJson(QJsonDocument::Compact)));
    }
    Q_INVOKABLE void applyLook(const QString &name)
    {
        unpack(QJsonDocument::fromJson(value("looks").toMap().value(name).toString().toUtf8()).object(), true);
    }

    // ---- everything as a file, without the private calendar addresses ----
    Q_INVOKABLE bool exportTo(const QString &file) const
    {
        QSaveFile f(file);
        if (!f.open(QIODevice::WriteOnly))
            return false;
        QJsonObject o = pack(false);
        o.remove("calSources");
        f.write(QJsonDocument(o).toJson());
        return f.commit();
    }
    Q_INVOKABLE bool importFrom(const QString &file)
    {
        QFile f(file);
        if (!f.open(QIODevice::ReadOnly))
            return false;
        const auto doc = QJsonDocument::fromJson(f.readAll());
        if (!doc.isObject())
            return false;
        unpack(doc.object(), false);
        return true;
    }

protected:
    QVariant updateValue(const QString &name, const QVariant &input) override
    {
        const Spec *s = find(name);
        return s ? clean(*s, input) : value(name);
    }

private:
    struct Spec {
        QString name;
        QString key;
        QVariant fallback;
        // For texts: the allowed values. For lists: all known entries.
        QStringList allowed = {};
        // For numbers: the range.
        int min = 1, max = 600;
        // For lists: whether entries that are missing are added.
        bool complete = true;
    };

    static QString defaultFile()
    {
        return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + "/perch/config.ini";
    }

    static const QList<Spec> &specs()
    {
        static const QStringList tabs{"home", "agents", "ask", "media", "calendar", "tools", "focus", "system", "settings"};
        static const QStringList island{"agents", "clock", "date", "event", "focus", "media", "lyrics", "weather", "battery", "system", "actions"};
        static const QList<Spec> list{
            // ---- look ----
            {"theme", "theme", "glass", {"glass", "pixel", "minimal", "terminal", "midnight", "frost", "candy", "paper", "desktop"}},
            {"accentMode", "accent/mode", "theme", {"theme", "system", "cover", "custom"}},
            {"accentColor", "accent/color", "#d97757"},
            // An empty colour and a negative number mean: as in the theme.
            {"backColor", "look/back", ""},
            {"textColor", "look/text", ""},
            {"borderColor", "look/border", ""},
            {"borderWidth", "look/borderWidth", -1, {}, -1, 6},
            {"radius", "look/radius", -1, {}, -1, 48},
            {"opacity", "look/opacity", -1, {}, -1, 100},
            {"blur", "look/blur", true},
            {"fill", "look/fill", "plain", {"plain", "gradient", "image", "cover"}},
            {"gradientColor", "look/gradient", "#5b3a8c"},
            {"gradientAcross", "look/gradientAcross", true},
            {"fillImage", "look/image", ""},
            {"fillDim", "look/dim", 55, {}, 0, 95},
            {"effect", "look/effect", "none", {"none", "live", "stars", "snow", "rain", "bubbles", "embers", "aurora"}},
            {"effectAmount", "look/effectAmount", 24, {}, 4, 60},
            {"fontFamily", "look/font", ""},
            {"uiScale", "look/scale", 100, {}, 70, 160},
            {"motion", "look/motion", "normal", {"off", "calm", "normal", "fast", "bouncy"}},
            {"looks", "look/saved", QVariantMap()},

            // ---- character ----
            {"avatarStyle", "avatar/style", "square", {"square", "round", "cat", "blob", "ghost", "bunny", "bear", "robot"}},
            {"avatarImages", "avatar/images", QVariantMap()},
            {"outfit", "avatar/outfit", "auto", {"auto", "none", "beanie", "cap", "crown", "party", "bow", "headphones", "glasses",
                                                 "halo", "flower", "santa", "witch"}},
            {"agentColors", "avatar/colors", QVariantMap()},
            {"eyeColor", "avatar/eyes", "#1a1a1a"},
            {"blink", "avatar/blink", true},
            {"followCursor", "avatar/follow", true},
            {"dance", "avatar/dance", true},
            {"sleepMinutes", "avatar/sleep", 5, {}, 0, 120},

            // ---- island ----
            {"defaultTab", "defaultTab", "home", tabs},
            {"tabOrder", "layout/tabs", tabs, tabs},
            {"islandOrder", "layout/island", island, island},
            {"islandHidden", "layout/islandHidden", QStringList{"date"}, island, 1, 600, false},
            {"homeWidgets", "layout/widgets", QStringList{"clock:wide", "wifi:small", "bluetooth:small", "weather:wide", "volume:wide",
                                                          "event:wide", "media:wide", "limits:wide", "focus:small", "battery:small"}},
            {"islandHeight", "island/height", 36, {}, 28, 56},
            {"islandSpacing", "island/spacing", 12, {}, 4, 32},
            {"openWidth", "island/width", 580, {}, 520, 760},
            {"maxHeight", "island/maxHeight", 400, {}, 300, 560},
            {"position", "island/position", "center", {"left", "center", "right"}},
            {"edgeGap", "island/gap", 8, {}, 0, 60},
            {"openOn", "island/openOn", "hover", {"hover", "click"}},
            {"hoverDelay", "island/hoverDelay", 110, {}, 0, 1000},
            {"closeDelay", "island/closeDelay", 350, {}, 100, 3000},
            {"hideOnFullscreen", "behavior/hideOnFullscreen", true},
            {"autoHide", "behavior/autoHide", false},
            {"floating", "behavior/float", true},
            {"screen", "behavior/screen", ""},
            {"peekAgents", "behavior/peekAgents", true},
            {"peekMedia", "behavior/peekMedia", true},
            {"peekVolume", "behavior/peekVolume", true},
            {"peekEvents", "behavior/peekEvents", true},
            {"peekActions", "behavior/peekActions", true},
            {"peekSeconds", "behavior/peekSeconds", 9, {}, 2, 30},

            // ---- pages ----
            {"showClock", "widgets/clock", true},
            {"showMedia", "widgets/media", true},
            {"showCalendar", "widgets/calendar", true},
            {"showWeather", "widgets/weather", true},
            {"showAgents", "widgets/agents", true},
            {"showAsk", "widgets/ask", true},
            {"showTools", "widgets/tools", true},
            {"showFocus", "widgets/focus", true},
            {"showSystem", "widgets/system", true},
            {"showBattery", "widgets/battery", true},
            {"showRadios", "widgets/radios", true},

            // ---- clock and weather ----
            {"use24h", "clock/use24h", true},
            {"showSeconds", "clock/showSeconds", false},
            {"clockStyle", "clock/style", "digital", {"digital", "thin", "stacked", "analog", "words"}},
            {"dateFormat", "clock/date", "dddd, d MMMM", {"dddd, d MMMM", "ddd d MMM", "d MMMM yyyy", "dd.MM.yyyy", "MM/dd/yyyy", "yyyy-MM-dd"}},
            {"zones", "clock/zones", QStringList()},
            {"fahrenheit", "weather/fahrenheit", false},
            {"city", "weather/city", ""},

            // ---- calendar ----
            {"calSources", "calendar/sources", QStringList()},
            // Where new events go: empty for this computer, or the id of a Google calendar
            {"calTarget", "calendar/target", ""},
            {"calOwnColor", "calendar/color", "#4f8cff"},
            {"calRemind", "calendar/remind", true},
            {"calMinutes", "calendar/minutes", 10, {}, 0, 120},
            {"weekStart", "calendar/weekStart", "monday", {"monday", "sunday", "saturday"}},
            {"weekNumbers", "calendar/weekNumbers", false},

            // ---- media ----
            {"lyrics", "media/lyrics", false},
            {"lyricsSize", "media/lyricsSize", 17, {}, 12, 28},
            {"lyricsAlign", "media/lyricsAlign", "center", {"left", "center"}},
            {"lyricsFill", "media/lyricsFill", true},
            {"lyricsWidth", "media/lyricsWidth", 260, {}, 120, 420},
            {"lyricsOffsets", "media/lyricsOffsets", QVariantMap()},
            {"mediaPart", "media/part", "bars", {"bars", "cover", "both"}},
            {"barStyle", "media/bars", "bars", {"bars", "wave", "dots"}},
            {"barCount", "media/barCount", 3, {}, 3, 12},
            {"coverStyle", "media/cover", "square", {"square", "circle", "vinyl"}},

            // ---- agents and notifications ----
            {"answerHere", "agents/answerHere", true},
            {"notifyWaiting", "notify/waiting", true},
            {"notifyDone", "notify/done", false},
            {"notifyEvents", "notify/events", true},
            {"notifyActions", "notify/actions", true},
            {"sound", "notify/sound", false},
            {"soundWaiting", "notify/soundWaiting", "message-attention"},
            {"soundDone", "notify/soundDone", "message-new-instant"},

            // ---- system, tools, focus, ask ----
            {"systemInIsland", "system/inIsland", false},
            {"sysCpu", "system/cpu", true},
            {"sysRam", "system/ram", true},
            {"sysDisk", "system/disk", true},
            {"sysNet", "system/net", true},
            {"sysTemp", "system/temp", true},

            {"clipboardHistory", "tools/clipboard", true},
            {"links", "tools/links", QStringList()},
            {"toolsView", "tools/view", "files", {"files", "actions", "clipboard", "notes"}},
            // What happens to dropped files: empty to keep them, or the id of an action
            {"dropAction", "tools/drop", ""},

            {"focusMinutes", "focus/minutes", 25},
            {"breakMinutes", "focus/break", 5},
            {"focusGuard", "focus/guard", false},
            {"focusWords", "focus/words", "youtube, reddit, instagram, tiktok, netflix, twitch"},

            {"askAgent", "ask/agent", "claude"},
            {"askDir", "ask/dir", ""},
        };
        return list;
    }

    // Calendar addresses in the file are secrets.
    void protect() const { QFile::setPermissions(m_store.fileName(), QFile::ReadOwner | QFile::WriteOwner); }

    static bool isLook(const Spec &s)
    {
        return s.name != "looks"
            && (s.key.startsWith("look/") || s.key.startsWith("accent/") || s.key == "theme" || s.name == "avatarStyle"
                || s.name == "outfit" || s.name == "eyeColor" || s.name == "clockStyle" || s.name == "barStyle"
                || s.name == "barCount" || s.name == "coverStyle" || s.name == "floating");
    }
    QJsonObject pack(bool lookOnly) const
    {
        QJsonObject o;
        for (const auto &s : specs())
            if (!lookOnly || isLook(s))
                o[s.name] = QJsonValue::fromVariant(value(s.name));
        return o;
    }
    void unpack(const QJsonObject &o, bool lookOnly)
    {
        for (const auto &s : specs())
            if (o.contains(s.name) && (!lookOnly || isLook(s)))
                put(s.name, o[s.name].toVariant());
    }

    static const Spec *find(const QString &name)
    {
        for (const auto &s : specs())
            if (s.name == name)
                return &s;
        return nullptr;
    }

    static QVariant clean(const Spec &s, const QVariant &raw)
    {
        switch (s.fallback.typeId()) {
        case QMetaType::Bool:
            return raw.toBool();
        case QMetaType::Int: {
            bool ok = false;
            const int v = raw.toInt(&ok);
            return ok ? qBound(s.min, v, s.max) : s.fallback;
        }
        case QMetaType::QVariantMap:
            return raw.toMap();
        case QMetaType::QStringList: {
            QStringList out;
            for (const auto &id : raw.toStringList())
                if (!out.contains(id) && (s.allowed.isEmpty() || s.allowed.contains(id)))
                    out << id;
            if (!s.complete)
                return out;
            // Entries added by a newer version go before "settings", which stays last.
            for (const auto &id : s.allowed) {
                if (out.contains(id))
                    continue;
                const qsizetype last = out.indexOf(QLatin1String("settings"));
                out.insert(last < 0 ? out.size() : last, id);
            }
            return out;
        }
        default: {
            const QString v = raw.toString().trimmed();
            if (!s.allowed.isEmpty() && !s.allowed.contains(v))
                return s.fallback;
            // Colours are valid, or empty where the theme's own one is meant.
            if (s.name.endsWith(QLatin1String("Color")) && !QColor::isValidColorName(v))
                return v.isEmpty() && s.fallback.toString().isEmpty() ? v : s.fallback.toString();
            return v;
        }
        }
    }

    QSettings m_store;
};
