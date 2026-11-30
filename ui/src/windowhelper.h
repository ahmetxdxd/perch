#pragma once
#include <QFileDialog>
#include <QGuiApplication>
#include <QObject>
#include <QPainterPath>
#include <QPointer>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>
#ifdef HAVE_KWINDOWSYSTEM
#include <KWindowEffects>
#endif

// What QML cannot do with its window: the clickable area, the blur behind it and
// the screen it is on.
class WindowHelper : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool blurAvailable READ blurAvailable CONSTANT)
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
    Q_INVOKABLE void setShape(qreal x, qreal y, qreal w, qreal h, qreal r, qreal gap, bool input, bool blur)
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
            path.addRoundedRect(rect, r, r);
            region = QRegion(path.toFillPolygon().toPolygon());
        }
        KWindowEffects::enableBlurBehind(m_win, blur, region);
#else
        Q_UNUSED(r)
        Q_UNUSED(blur)
#endif
    }

    Q_INVOKABLE QString pickImage(const QString &title)
    {
        return QFileDialog::getOpenFileName(nullptr, title, QDir::homePath(),
                                            "Images (*.png *.jpg *.jpeg *.svg *.webp *.gif)");
    }
    Q_INVOKABLE QString pickFolder(const QString &title)
    {
        return QFileDialog::getExistingDirectory(nullptr, title, QDir::homePath());
    }

    // Takes the keyboard without a click, for the global shortcuts.
    Q_INVOKABLE void grabKeyboard(bool on) { emit keyboardRequested(on); }

signals:
    void screensChanged();
    void keyboardRequested(bool on);

private:
    QPointer<QQuickWindow> m_win;
    QRect m_mask;
    QRect m_blurRect;
    bool m_blur = false;
};
