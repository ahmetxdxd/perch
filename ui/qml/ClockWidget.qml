import QtQuick

// Shows the time. The time itself comes from the single clock in Main.qml.
Row {
    id: clock
    required property var theme
    required property date now
    property bool big: false
    spacing: 4

    function two(n) { return n < 10 ? "0" + n : String(n); }

    // Qt's "hh" is 24 hours without an AM/PM marker, so hours are computed here.
    readonly property string digits: {
        var h = now.getHours();
        var hh = settings.use24h ? two(h) : String(h % 12 === 0 ? 12 : h % 12);
        return hh + ":" + two(now.getMinutes()) + (settings.showSeconds ? ":" + two(now.getSeconds()) : "");
    }
    readonly property string suffix: {
        if (settings.use24h) return "";
        return now.getHours() < 12 ? "AM" : "PM";
    }

    PixelText {
        visible: clock.theme.pixel
        anchors.verticalCenter: parent.verticalCenter
        text: clock.digits
        px: clock.big ? 6 : 3
        color: clock.theme.text
    }
    Text {
        visible: !clock.theme.pixel
        anchors.verticalCenter: parent.verticalCenter
        text: clock.digits
        color: clock.theme.text
        font.family: clock.theme.font
        font.pixelSize: clock.big ? 40 : 14
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    Text {
        visible: clock.suffix !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: clock.suffix
        color: clock.theme.dim
        font.family: clock.theme.font
        font.pixelSize: clock.big ? 13 : 10
    }
}
