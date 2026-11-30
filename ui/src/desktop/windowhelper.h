#pragma once
#include <QFileDialog>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QObject>
#include <QPainterPath>
#include <QPointer>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>
#include <QUrl>
#ifdef HAVE_KWINDOWSYSTEM
#include <KWindowEffects>
#include <functional>
#endif

// What QML cannot do with its window: the clickable area, the blur behind it and
// the screen it is on.
class WindowHelper : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool blurAvailable READ blurAvailable CONSTANT)
    Q_PROPERTY(bool choosing READ choosing NOTIFY choosingChanged)
    Q_PROPERTY(QStringList screens READ screens NOTIFY screensChanged)
public:
    explicit WindowHelper(QObject *parent = nullptr) : QObject(parent)
    {
        connect(qApp, &QGuiApplication::screenAdded, this, &WindowHelper::screensChanged);
        connect(qApp, &QGuiApplication::screenRemoved, this, &WindowHelper::screensChanged);
    }
    void setWindow(QQuickWindow *w) { m_win = w; }

    bool blurAvailable() const
    {
#ifdef HAVE_KWINDOWSYSTEM
        return qApp->platformName() == "wayland" && KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
#else
        return false;
#endif
    }
    QStringList screens() const
    {
        QStringList names;
        for (const auto *s : QGuiApplication::screens())
            names << s->name();
        return names;
    }

    // Only the island takes input; everything else goes to the windows below. `gap` is
    // the space above a floating island, where the cursor counts as being on it.
    Q_INVOKABLE void setShape(qreal x, qreal y, qreal w, qreal h, qreal r, qreal gap, bool input, bool blur, bool flatTop = false)
    {
        if (!m_win)
            return;
        const QRect rect(qFloor(x), qFloor(y), qMax(1, qCeil(w)), qMax(1, qCeil(h)));
        const QRect mask = rect.adjusted(0, -qRound(gap), 0, 0);
        if (input && mask != m_mask) {
            m_mask = mask;
            m_win->setMask(QRegion(mask));
        } else if (!input && m_mask != QRect(0, 0, 1, 1)) {
            // An empty mask would mean "no mask".
            m_mask = QRect(0, 0, 1, 1);
            m_win->setMask(QRegion(m_mask));
        }
#ifdef HAVE_KWINDOWSYSTEM
        blur = blur && input;
        if (blur == m_blur && (!blur || rect == m_blurRect))
            return;
        m_blur = blur;
        m_blurRect = rect;
        QRegion region;
        if (blur) {
            QPainterPath path;
            if (flatTop)
                path.addRoundedRect(rect.adjusted(0, -qCeil(r), 0, 0), r, r);
            else
                path.addRoundedRect(rect, r, r);
            path = path.intersected([&] { QPainterPath p; p.addRect(rect); return p; }());
            region = QRegion(path.toFillPolygon().toPolygon());
        }
        KWindowEffects::enableBlurBehind(m_win, blur, region);
#else
        Q_UNUSED(r)
        Q_UNUSED(blur)
        Q_UNUSED(flatTop)
#endif
    }

    // ---- dialogs; while one is open, the island stays open behind it ----
    Q_INVOKABLE QString pickImage(const QString &title) { return pick(title, "Images (*.png *.jpg *.jpeg *.svg *.webp *.gif)"); }
    Q_INVOKABLE QString pickCalendar(const QString &title) { return pick(title, "Calendars (*.ics)"); }
    Q_INVOKABLE QString pickJson(const QString &title) { return pick(title, "JSON (*.json)"); }
    Q_INVOKABLE QString pickSound(const QString &title) { return pick(title, "Sounds (*.ogg *.oga *.wav *.mp3 *.flac)"); }
    Q_INVOKABLE QString pickSettings(const QString &title, bool save)
    {
        if (!save)
            return pickJson(title);
        return whileChoosing([&] {
            return QFileDialog::getSaveFileName(nullptr, title, QDir::homePath() + "/perch-settings.json", "Settings (*.json)");
        });
    }
    Q_INVOKABLE QString pickFolder(const QString &title)
    {
        return whileChoosing([&] { return QFileDialog::getExistingDirectory(nullptr, title, QDir::homePath()); });
    }
    bool choosing() const { return m_choosing; }

    Q_INVOKABLE QStringList fonts() const { return QFontDatabase::families(); }
    Q_INVOKABLE static QString fileUrl(const QString &path) { return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded); }
    Q_INVOKABLE static QStringList localPaths(const QList<QUrl> &urls)
    {
        QStringList out;
        for (const auto &u : urls)
            if (u.isLocalFile())
                out << u.toLocalFile();
        return out;
    }
    // Takes the keyboard without a click, for the global shortcuts.
    Q_INVOKABLE void grabKeyboard(bool on) { emit keyboardRequested(on); }

signals:
    void screensChanged();
    void keyboardRequested(bool on);
    void choosingChanged();

private:
    QString whileChoosing(const std::function<QString()> &dialog)
    {
        m_choosing = true;
        emit choosingChanged();
        const QString path = dialog();
        m_choosing = false;
        emit choosingChanged();
        return path;
    }
    QString pick(const QString &title, const QString &filter)
    {
        return whileChoosing([&] { return QFileDialog::getOpenFileName(nullptr, title, QDir::homePath(), filter); });
    }

    bool m_choosing = false;
    QPointer<QQuickWindow> m_win;
    QRect m_mask;
    QRect m_blurRect;
    bool m_blur = false;
};
