import QtQuick

Row {
    id: w
    property bool compact: false
    spacing: compact ? 5 : 10
    visible: weather.ok

    function deg(c) { return Math.round(settings.fahrenheit ? c * 9 / 5 + 32 : c); }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: weather.icon
        color: Theme.text
        font.pixelSize: w.compact ? 13 : 26
    }
    PixelText {
        visible: Theme.pixel
        anchors.verticalCenter: parent.verticalCenter
        text: String(w.deg(weather.tempC))
        px: w.compact ? 2 : 4
        color: Theme.text
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Theme.pixel ? "°" : w.deg(weather.tempC) + "°"
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: w.compact ? 13 : 24
        font.weight: Font.DemiBold
    }
    Column {
        visible: !w.compact
        anchors.verticalCenter: parent.verticalCenter
        Text { text: weather.place; color: Theme.text; font.family: Theme.font; font.pixelSize: 12 }
        Text { text: weather.kind >= 0 ? i18n.tr("wx." + weather.kind) : ""; color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
    }
}
