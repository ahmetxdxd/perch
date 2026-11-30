#pragma once
#include <QColor>
#include <QImage>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QUrl>

// The colours of the cover of the song that plays.
class Cover : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool ok READ ok NOTIFY changed)
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor back READ back NOTIFY changed)
public:
    explicit Cover(QObject *parent = nullptr) : QObject(parent) { m_net.setTransferTimeout(10000); }
    bool ok() const { return m_ok; }
    QColor accent() const { return m_accent; }
    QColor back() const { return m_back; }

    void load(const QString &url)
    {
        if (url == m_url)
            return;
        m_url = url;
        if (url.isEmpty())
            return clear();
        auto *r = m_net.get(QNetworkRequest(QUrl(url)));
        connect(r, &QNetworkReply::finished, this, [this, r, url] {
            r->deleteLater();
            if (url != m_url)
                return;
            const QImage img = QImage::fromData(r->readAll());
            if (img.isNull())
                return clear();
            m_accent = mainColor(img);
            m_back = QColor::fromHslF(qMax(0.f, m_accent.hslHueF()), m_accent.hslSaturationF() * 0.55f, 0.13f);
            m_ok = true;
            emit changed();
        });
    }

    // The most striking colour, made light enough to be seen on black.
    static QColor mainColor(const QImage &img)
    {
        const QImage small = img.scaled(32, 32, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
        struct Bin { double w = 0, r = 0, g = 0, b = 0; } bins[12];
        double grey = 0;
        for (int y = 0; y < small.height(); ++y) {
            for (int x = 0; x < small.width(); ++x) {
                const QColor c = small.pixelColor(x, y);
                const double w = c.hsvSaturationF() * c.hsvSaturationF() * c.valueF();
                grey += c.valueF();
                if (c.hsvHue() < 0)
                    continue;
                auto &bin = bins[(c.hsvHue() / 30) % 12];
                bin.w += w;
                bin.r += c.redF() * w;
                bin.g += c.greenF() * w;
                bin.b += c.blueF() * w;
            }
        }
        const Bin *top = std::max_element(std::begin(bins), std::end(bins), [](const Bin &a, const Bin &b) { return a.w < b.w; });
        const int pixels = small.width() * small.height();
        if (pixels == 0 || top->w < pixels * 0.01) {
            const int v = qBound(170, pixels ? int(grey / pixels * 255) : 200, 235);
            return QColor(v, v, v);
        }
        const QColor c = QColor::fromRgbF(top->r / top->w, top->g / top->w, top->b / top->w);
        // Blue looks much darker than yellow of the same lightness.
        float light = qBound(0.55f, c.lightnessF(), 0.75f);
        QColor out;
        do {
            out = QColor::fromHslF(qMax(0.f, c.hslHueF()), qMax(0.35f, c.hslSaturationF()), light);
            light += 0.03f;
        } while (light < 0.9f && 0.299 * out.redF() + 0.587 * out.greenF() + 0.114 * out.blueF() < 0.52);
        return out;
    }

signals:
    void changed();

private:
    void clear()
    {
        m_ok = false;
        emit changed();
    }
    QNetworkAccessManager m_net;
    QString m_url;
    QColor m_accent, m_back;
    bool m_ok = false;
};
