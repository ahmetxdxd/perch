import QtQuick

// One month with a dot for every calendar that has something on a day.
Item {
    id: g
    required property var theme
    required property date now
    property int year: now.getFullYear()
    property int month: now.getMonth() + 1
    property string selected: ""
    property bool small: false
    signal picked(string day)
    readonly property int firstDay: settings.weekStart === "sunday" ? 7 : settings.weekStart === "saturday" ? 6 : 1
    readonly property bool weeks: settings.weekNumbers && !small
    readonly property string today: Qt.formatDate(now, "yyyy-MM-dd")
    readonly property var cells: { var _ = calendar.revision; return calendar.grid(year, month, firstDay); }
    readonly property real weekW: weeks ? 24 : 0
    readonly property real cw: (width - weekW) / 7
    readonly property real headH: small ? 15 : 20
    readonly property real ch: (height - headH) / 6

    Row {
        x: g.weekW
        Repeater {
            model: 7
            Text {
                required property int index
                width: g.cw
                horizontalAlignment: Text.AlignHCenter
                text: i18n.tr("day." + ((g.firstDay - 1 + index) % 7 + 1))
                color: g.theme.dim
                font.family: g.theme.font
                font.pixelSize: g.small ? 9 : 11
            }
        }
    }
    Repeater {
        model: g.weeks ? 6 : 0
        Text {
            required property int index
            y: g.headH + index * g.ch
            width: g.weekW - 4; height: g.ch
            verticalAlignment: Text.AlignVCenter
            text: g.cells[index * 7].week
            color: g.theme.dim
            opacity: 0.7
            font.family: g.theme.font
            font.pixelSize: 9
        }
    }
    Repeater {
        model: g.cells
        Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool isToday: modelData.date === g.today
            readonly property bool isPicked: modelData.date === g.selected
            x: g.weekW + (index % 7) * g.cw
            y: g.headH + Math.floor(index / 7) * g.ch
            width: g.cw; height: g.ch
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width - 2, parent.height + 8); height: parent.height - 2
                radius: g.theme.round(g.small ? 6 : 9)
                color: cell.isToday ? g.theme.accent : cell.isPicked ? g.theme.chipHover : hov.hovered ? g.theme.chip : "transparent"
                border.width: cell.isPicked && cell.isToday ? 2 : 0
                border.color: g.theme.text
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: (parent.height - height) / 2 - (g.small ? 1 : 3)
                text: cell.modelData.day
                color: cell.isToday ? g.theme.accentText : cell.modelData.inMonth && !cell.modelData.weekend ? g.theme.text : g.theme.dim
                opacity: cell.modelData.inMonth ? 1 : 0.45
                font.family: g.theme.font
                font.pixelSize: g.small ? 10 : 12
                font.weight: cell.isToday ? Font.DemiBold : Font.Normal
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - (g.small ? 5 : 9)
                spacing: 2
                Repeater {
                    model: cell.modelData.colors
                    Rectangle {
                        required property string modelData
                        width: g.small ? 3 : 4; height: width; radius: g.theme.round(2)
                        color: cell.isToday ? g.theme.accentText : modelData || g.theme.accent
                    }
                }
            }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: g.picked(cell.modelData.date) }
        }
    }
}
