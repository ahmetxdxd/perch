import QtQuick

// Shows the time. The time itself comes from the single clock in Main.qml.
Row {
    id: clock
    required property var theme
    required property date now
    property bool big: false
    property int size: big ? 40 : 14
    spacing: 4

    // The closed island has room for one line of digits or a small dial.
    readonly property string style: !big && (settings.clockStyle === "stacked" || settings.clockStyle === "words") ? "digital" : settings.clockStyle
    readonly property bool digits: style === "digital" || style === "thin"

    function two(n) { return n < 10 ? "0" + n : String(n); }

    // Qt's "hh" is 24 hours without an AM/PM marker, so hours are computed here.
    readonly property string hour: {
        var h = now.getHours();
        return settings.use24h ? two(h) : String(h % 12 === 0 ? 12 : h % 12);
    }
    readonly property string rest: two(now.getMinutes()) + (settings.showSeconds ? ":" + two(now.getSeconds()) : "")
    readonly property string suffix: settings.use24h || !digits ? "" : now.getHours() < 12 ? "AM" : "PM"
    readonly property string words: {
        var names = ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven"];
        var m = Math.round(now.getMinutes() / 5) * 5, h = now.getHours() + (m > 30 ? 1 : 0);
        var parts = { 0: "", 5: "five past ", 10: "ten past ", 15: "quarter past ", 20: "twenty past ", 25: "twenty-five past ",
                      30: "half past ", 35: "twenty-five to ", 40: "twenty to ", 45: "quarter to ", 50: "ten to ", 55: "five to ", 60: "" };
        return parts[m] + names[h % 12] + (m % 60 === 0 ? " o'clock" : "");
    }

    PixelText {
        visible: clock.theme.pixel && clock.digits
        anchors.verticalCenter: parent.verticalCenter
        text: clock.hour + ":" + clock.rest
        px: clock.big ? Math.round(clock.size / 6.7) : 3
        color: clock.theme.text
    }
    Text {
        visible: !clock.theme.pixel && clock.digits
        anchors.verticalCenter: parent.verticalCenter
        text: clock.hour + ":" + clock.rest
        color: clock.theme.text
        font.family: clock.theme.font
        font.pixelSize: clock.size
        font.weight: clock.style === "thin" ? Font.Light : Font.DemiBold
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
    Column {
        visible: clock.style === "stacked"
        spacing: -clock.size * 0.22
        Text { text: clock.hour; color: clock.theme.accent; font.family: clock.theme.font; font.pixelSize: clock.size * 0.9; font.weight: Font.Bold; font.features: { "tnum": 1 } }
        Text { text: clock.rest; color: clock.theme.text; font.family: clock.theme.font; font.pixelSize: clock.size * 0.9; font.weight: Font.Bold; font.features: { "tnum": 1 } }
    }
    Text {
        visible: clock.style === "words"
        anchors.verticalCenter: parent.verticalCenter
        width: clock.style === "words" ? clock.size * 4.6 : 0
        wrapMode: Text.WordWrap
        text: clock.words
        color: clock.theme.text
        font.family: clock.theme.font
        font.pixelSize: clock.size * 0.55
        font.weight: Font.DemiBold
    }
    Rectangle {
        id: dial
        visible: clock.style === "analog"
        anchors.verticalCenter: parent.verticalCenter
        width: clock.big ? clock.size * 1.75 : 20; height: width
        radius: width / 2
        color: clock.theme.chip
        border.width: clock.big ? 2 : 1
        border.color: clock.theme.dim
        component Hand: Rectangle {
            property real angle: 0
            property real len: 0.3
            x: (dial.width - width) / 2
            y: dial.height / 2 - height
            width: clock.big ? 3 : 1.5
            height: dial.height * len
            radius: width / 2
            antialiasing: true
            color: clock.theme.text
            transformOrigin: Item.Bottom
            rotation: angle
        }
        Repeater {
            model: clock.big ? 12 : 0
            Item {
                required property int index
                anchors.fill: parent
                rotation: index * 30
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 5; width: 2; height: parent.parent && index % 3 === 0 ? 6 : 3; color: clock.theme.dim; antialiasing: true }
            }
        }
        Hand { len: 0.26; angle: clock.now.getHours() * 30 + clock.now.getMinutes() / 2 }
        Hand { len: 0.38; angle: clock.now.getMinutes() * 6 }
        Hand { visible: settings.showSeconds; len: 0.4; width: 1; color: clock.theme.accent; angle: clock.now.getSeconds() * 6 }
    }
}
