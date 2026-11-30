#pragma once
#include <QColor>
#include <QDir>
#include <QFileInfo>
#include <QQmlPropertyMap>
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
        connect(this, &QQmlPropertyMap::valueChanged, this, [this](const QString &name, const QVariant &v) {
            if (const Spec *s = find(name)) {
                m_store.setValue(s->key, v);
                m_store.sync();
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
    };

    static QString defaultFile()
    {
        return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + "/perch/config.ini";
    }

    static const QList<Spec> &specs()
    {
        static const QStringList tabs{"home", "agents", "ask", "media", "tools", "focus", "system", "settings"};
        static const QStringList island{"agents", "clock", "focus", "media", "weather", "battery", "system"};
        static const QList<Spec> list{
            {"theme", "theme", "glass", {"glass", "pixel", "minimal", "terminal"}},
            {"accentMode", "accent/mode", "theme", {"theme", "system", "custom"}},
            {"accentColor", "accent/color", "#d97757"},
            {"avatarStyle", "avatar/style", "square", {"square", "round", "cat", "blob"}},
            {"avatarImages", "avatar/images", QVariantMap()},
            {"outfit", "avatar/outfit", "auto", {"auto", "none", "beanie", "cap", "crown", "party", "bow", "headphones"}},
            {"agentColors", "avatar/colors", QVariantMap()},

            {"defaultTab", "defaultTab", "home", tabs},
            {"tabOrder", "layout/tabs", tabs, tabs},
            {"islandOrder", "layout/island", island, island},

            {"showClock", "widgets/clock", true},
            {"showMedia", "widgets/media", true},
            {"showWeather", "widgets/weather", true},
            {"showAgents", "widgets/agents", true},
            {"showAsk", "widgets/ask", true},
            {"showTools", "widgets/tools", true},
            {"showFocus", "widgets/focus", true},
            {"showSystem", "widgets/system", true},
            {"showBattery", "widgets/battery", true},
            {"showRadios", "widgets/radios", true},

            {"use24h", "clock/use24h", true},
            {"showSeconds", "clock/showSeconds", false},
            {"fahrenheit", "weather/fahrenheit", false},
            {"city", "weather/city", ""},

            {"hideOnFullscreen", "behavior/hideOnFullscreen", true},
            {"autoHide", "behavior/autoHide", false},
            {"floating", "behavior/float", true},
            {"screen", "behavior/screen", ""},
            {"peekAgents", "behavior/peekAgents", true},
            {"peekMedia", "behavior/peekMedia", true},
            {"peekVolume", "behavior/peekVolume", true},

            {"answerHere", "agents/answerHere", true},
            {"notifyWaiting", "notify/waiting", true},
            {"notifyDone", "notify/done", false},
            {"sound", "notify/sound", false},

            {"systemInIsland", "system/inIsland", false},
            {"sysCpu", "system/cpu", true},
            {"sysRam", "system/ram", true},
            {"sysDisk", "system/disk", true},
            {"sysNet", "system/net", true},
            {"sysTemp", "system/temp", true},

            {"lyrics", "media/lyrics", false},
            {"clipboardHistory", "tools/clipboard", true},
            {"links", "tools/links", QStringList()},
            {"toolsView", "tools/view", "files", {"files", "clipboard", "notes"}},

            {"focusMinutes", "focus/minutes", 25},
            {"breakMinutes", "focus/break", 5},
            {"focusGuard", "focus/guard", false},
            {"focusWords", "focus/words", "youtube, reddit, instagram, tiktok, netflix, twitch"},

            {"askAgent", "ask/agent", "claude"},
            {"askDir", "ask/dir", ""},
        };
        return list;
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
            return ok ? qBound(1, v, 600) : s.fallback;
        }
        case QMetaType::QVariantMap:
            return raw.toMap();
        case QMetaType::QStringList: {
            QStringList out;
            for (const auto &id : raw.toStringList())
                if (!out.contains(id) && (s.allowed.isEmpty() || s.allowed.contains(id)))
                    out << id;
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
            if (s.name == QLatin1String("accentColor") && !QColor::isValidColorName(v))
                return s.fallback;
            return v;
        }
        }
    }

    QSettings m_store;
};
