import QtQuick
import QtQuick.Shapes

// Focus timer.
Item {
    id: f
    required property var theme
    implicitHeight: 190
    readonly property color tint: focusTimer.phase === "break" ? theme.ok : theme.accent

    function clock(sec) {
        var m = Math.floor(sec / 60), s = sec % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    // ---- ring ----
    Item {
        id: ring
        width: 172; height: 172
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: f.theme.chip; strokeWidth: 10; fillColor: "transparent"
                PathAngleArc { centerX: 86; centerY: 86; radiusX: 78; radiusY: 78; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: f.tint; strokeWidth: 10; fillColor: "transparent"
                capStyle: f.theme.pixel ? ShapePath.FlatCap : ShapePath.RoundCap
                PathAngleArc { centerX: 86; centerY: 86; radiusX: 78; radiusY: 78; startAngle: -90; sweepAngle: Math.max(0.1, 360 * (focusTimer.running ? 1 - focusTimer.progress : 1)) }
            }
        }
        Column {
            anchors.centerIn: parent
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: focusTimer.running ? f.clock(focusTimer.remaining) : f.clock(settings.focusMinutes * 60)
                color: f.theme.text
                font.family: f.theme.font
                font.pixelSize: 34
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: focusTimer.running ? i18n.tr("focus." + focusTimer.phase) : i18n.tr("focus.ready")
                color: f.theme.dim
                font.family: f.theme.font
                font.pixelSize: 12
            }
        }
    }

    Column {
        x: 212
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Row {
            visible: !focusTimer.running
            spacing: 6
            IconButton { theme: f.theme; icon: "minus"; filled: true; onClicked: settings.focusMinutes = Math.max(5, settings.focusMinutes - 5) }
            Repeater {
                model: [15, 25, 50, 90]
                delegate: TextButton {
                    required property int modelData
                    theme: f.theme
                    primary: settings.focusMinutes === modelData
                    tint: primary ? f.theme.accent : f.theme.text
                    text: modelData
                    onClicked: settings.focusMinutes = modelData
                }
            }
            IconButton { theme: f.theme; icon: "plus"; filled: true; onClicked: settings.focusMinutes = Math.min(240, settings.focusMinutes + 5) }
        }
        Row {
            spacing: 8
            TextButton {
                visible: !focusTimer.running
                theme: f.theme; primary: true; tint: f.theme.accent; icon: "play"
                implicitHeight: 34
                text: i18n.tr("focus.start")
                onClicked: focusTimer.startFocus(settings.focusMinutes)
            }
            TextButton {
                visible: !focusTimer.running
                theme: f.theme; icon: "coffee"
                implicitHeight: 34
                text: i18n.tr("focus.break") + " " + settings.breakMinutes
                onClicked: focusTimer.startBreak(settings.breakMinutes)
            }
            TextButton {
                visible: focusTimer.running
                theme: f.theme; primary: true; tint: f.tint; icon: focusTimer.paused ? "play" : "pause"
                implicitHeight: 34
                text: i18n.tr(focusTimer.paused ? "focus.resume" : "focus.pause")
                onClicked: focusTimer.pause()
            }
            TextButton {
                visible: focusTimer.running
                theme: f.theme; icon: "stop"
                implicitHeight: 34
                text: i18n.tr("focus.stop")
                onClicked: focusTimer.stop()
            }
        }
        Toggle {
            visible: cursor.available
            width: parent.width
            theme: f.theme
            label: i18n.tr("focus.guard")
            checked: settings.focusGuard
            onToggled: v => settings.focusGuard = v
        }
        Field {
            id: words
            visible: cursor.available && settings.focusGuard
            theme: f.theme
            width: parent.width
            text: settings.focusWords
            placeholder: i18n.tr("focus.words")
            input.onEditingFinished: settings.focusWords = text
            onAccepted: input.focus = false
        }
        Text {
            visible: focusTimer.rounds > 0
            text: i18n.count("focus.rounds", focusTimer.rounds)
            color: f.theme.dim
            font.family: f.theme.font
            font.pixelSize: 12
        }
    }
}
