import QtQuick

// A number with its slider. `none` is the text for -1, where the theme decides.
Item {
    id: nr
    property string key
    property alias label: nrLabel.text
    property int from: 0
    property int to: 100
    property int step: 1
    property string unit: ""
    property string none: ""
    readonly property int value: settings[key]
    width: parent.width
    height: 26
    SettingLabel { id: nrLabel; y: 5 }
    Slider {
        x: 138
        width: parent.width - x - 96
        anchors.verticalCenter: parent.verticalCenter
        thick: true
        value: nr.value < nr.from ? 0 : (nr.value - nr.from) / (nr.to - nr.from)
        onMoved: v => settings.put(nr.key, Math.round((nr.from + v * (nr.to - nr.from)) / nr.step) * nr.step)
    }
    Text {
        anchors.right: parent.right
        anchors.rightMargin: nr.none !== "" ? 30 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: nr.value < nr.from ? nr.none : nr.value + nr.unit
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 11
        font.features: { "tnum": 1 }
    }
    IconButton {
        visible: nr.none !== "" && nr.value >= nr.from
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        icon: "close"; size: 24; iconSize: 11; tint: Theme.dim
        onClicked: settings.put(nr.key, -1)
    }
}
