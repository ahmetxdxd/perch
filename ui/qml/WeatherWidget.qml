import QtQuick

Row {
    id: w
    required property var theme
    property bool compact: false
    spacing: compact ? 5 : 10
    visible: weather.ok

    function deg(c) { return Math.round(settings.fahrenheit ? c * 9 / 5 + 32 : c); }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: weather.icon
        color: w.theme.text
        font.pixelSize: w.compact ? 13 : 26
    }
    PixelText {
        visible: w.theme.pixel
        anchors.verticalCenter: parent.verticalCenter
        text: String(w.deg(weather.tempC))
        px: w.compact ? 2 : 4
        color: w.theme.text
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: w.theme.pixel ? "°" : w.deg(weather.tempC) + "°"
        color: w.theme.text
        font.family: w.theme.font
        font.pixelSize: w.compact ? 13 : 24
        font.weight: Font.DemiBold
    }
    Column {
        visible: !w.compact
        anchors.verticalCenter: parent.verticalCenter
        Text { text: weather.place; color: w.theme.text; font.family: w.theme.font; font.pixelSize: 12 }
        Text { text: weather.kind >= 0 ? i18n.tr("wx." + weather.kind) : ""; color: w.theme.dim; font.family: w.theme.font; font.pixelSize: 11 }
    }
}
