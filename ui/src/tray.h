#pragma once
#include <QApplication>
#include <QIcon>
#include <QMenu>
#include <QPainter>
#include <QProcess>
#include <QSystemTrayIcon>

// Tray icon with the few things needed when the island itself is hidden.
class Tray : public QObject {
    Q_OBJECT
public:
    explicit Tray(QObject *parent = nullptr) : QObject(parent)
    {
        m_show = m_menu.addAction("Hide island", this, &Tray::toggleHidden);
        m_menu.addAction("Settings", this, [this] { emit settingsWanted(); });
        m_menu.addSeparator();
        m_menu.addAction("Restart", this, [] {
            qApp->setProperty("restart", true);
            qApp->quit();
        });
        m_menu.addAction("Quit", qApp, &QApplication::quit);
        m_icon.setIcon(icon());
        m_icon.setToolTip("Perch");
        m_icon.setContextMenu(&m_menu);
        connect(&m_icon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason r) {
            if (r == QSystemTrayIcon::Trigger)
                emit openTab({});
        });
        m_icon.show();
    }
    void setHidden(bool hidden) { m_show->setText(hidden ? "Show island" : "Hide island"); }

    static QIcon icon()
    {
        QPixmap px(64, 64);
        px.fill(Qt::transparent);
        QPainter p(&px);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QColor("#d97757"));
        p.drawRoundedRect(QRectF(4, 10, 56, 44), 14, 14);
        p.setBrush(QColor("#1a1a1a"));
        p.drawRoundedRect(QRectF(17, 22, 10, 20), 5, 5);
        p.drawRoundedRect(QRectF(37, 22, 10, 20), 5, 5);
        return px;
    }

signals:
    void toggleHidden();
    void openTab(const QString &tab);
    void settingsWanted();

private:
    QMenu m_menu;
    QSystemTrayIcon m_icon;
    QAction *m_show;
};
