import QtQuick

// The time and the weather on the left; switches, volume, limits and links on the right.
Item {
    id: h
    required property var theme
    required property date now
    implicitHeight: Math.max(leftCol.implicitHeight, rightCol.implicitHeight, 150)

    function until(sec) {
        var m = Math.max(0, Math.round((sec * 1000 - h.now.getTime()) / 60000));
        return m < 60 ? m + "m" : m < 1440 ? Math.floor(m / 60) + "h " + (m % 60) + "m" : Math.round(m / 1440) + "d";
    }

    component Tile: Rectangle {
        id: tile
        property string icon
        property string title
        property string sub
        property bool on
        signal toggled()
        signal more()
        height: 46
        radius: h.theme.round(12)
        color: tileMa.containsMouse ? h.theme.chipHover : h.theme.chip
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            id: dot
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30
            radius: h.theme.round(15)
            color: tile.on ? h.theme.accent : h.theme.chip
            Behavior on color { ColorAnimation { duration: 150 } }
            Icon { anchors.centerIn: parent; name: tile.icon; size: 16; color: tile.on ? h.theme.accentText : h.theme.dim }
        }
        Column {
            x: 46
            width: parent.width - 54
            anchors.verticalCenter: parent.verticalCenter
            Text { width: parent.width; text: tile.title; color: h.theme.text; font.family: h.theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight }
            Text { width: parent.width; text: tile.sub; color: h.theme.dim; font.family: h.theme.font; font.pixelSize: 11; elide: Text.ElideRight }
        }
        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            // The round sign switches; the rest opens the desktop's own page.
            onClicked: m => m.button === Qt.LeftButton && m.x < 44 ? tile.toggled() : tile.more()
        }
    }

    Column {
        id: leftCol
        width: 220
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Column {
            visible: settings.showClock
            spacing: 4
            ClockWidget { theme: h.theme; now: h.now; big: true }
            Text {
                text: h.now.toLocaleDateString(Qt.locale("en_GB"), "dddd, d MMMM")
                color: h.theme.dim
                font.family: h.theme.font
                font.pixelSize: 13
            }
        }
        WeatherWidget { theme: h.theme; visible: settings.showWeather && weather.ok }
        Row {
            visible: settings.showWeather && weather.ok && weather.hours.length > 0
            spacing: 14
            Repeater {
                model: weather.hours
                delegate: Column {
                    id: hour
                    required property var modelData
                    spacing: 1
                    readonly property int deg: Math.round(settings.fahrenheit ? modelData.tempC * 9 / 5 + 32 : modelData.tempC)
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: ("0" + hour.modelData.hour).slice(-2) + ":00"; color: h.theme.dim; font.family: h.theme.font; font.pixelSize: 10 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.icon; color: h.theme.text; font.pixelSize: 14 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: hour.deg + "°"; color: h.theme.text; font.family: h.theme.font; font.pixelSize: 11 }
                }
            }
        }
        SystemSummary { theme: h.theme; compact: true; width: leftCol.width; visible: settings.showSystem && any && !(settings.showWeather && weather.ok) }
    }

    Column {
        id: rightCol
        x: 240
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Row {
            id: tiles
            readonly property var shown: [radios.hasWifi, radios.hasBluetooth].filter(x => x).length
            visible: settings.showRadios && shown > 0
            width: parent.width
            spacing: 8
            Tile {
                visible: radios.hasWifi
                width: (tiles.width - (tiles.shown - 1) * 8) / Math.max(1, tiles.shown)
                icon: "wifi"
                title: i18n.tr("home.wifi")
                sub: radios.wifi ? (radios.network || i18n.tr("home.on")) : i18n.tr("home.off")
                on: radios.wifi
                onToggled: radios.toggleWifi()
                onMore: radios.openSettings("wifi")
            }
            Tile {
                visible: radios.hasBluetooth
                width: (tiles.width - (tiles.shown - 1) * 8) / Math.max(1, tiles.shown)
                icon: "bluetooth"
                title: i18n.tr("home.bluetooth")
                sub: radios.bluetooth ? (radios.device || i18n.tr("home.on")) : i18n.tr("home.off")
                on: radios.bluetooth
                onToggled: radios.toggleBluetooth()
                onMore: radios.openSettings("bluetooth")
            }
        }

        Rectangle {
            visible: volume.available
            width: parent.width; height: 40
            radius: h.theme.round(12)
            color: h.theme.chip
            IconButton {
                id: mute
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                theme: h.theme
                size: 30
                icon: volume.muted ? "muted" : "volume"
                tint: volume.muted ? h.theme.dim : h.theme.text
                onClicked: volume.toggleMute()
            }
            Slider {
                x: 48
                width: parent.width - x - 52
                anchors.verticalCenter: parent.verticalCenter
                theme: h.theme
                thick: true
                tint: volume.muted ? h.theme.dim : h.theme.accent
                value: volume.level / 100
                onMoved: v => volume.level = Math.round(v * 100)
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: volume.level
                color: h.theme.dim
                font.family: h.theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }

        // ---- Claude's account limits ----
        Rectangle {
            id: limits
            readonly property var claude: bridge.usage.claude || ({})
            readonly property var rows: ["five_hour", "seven_day"].filter(k => claude[k] && claude[k].resets * 1000 > h.now.getTime())
            visible: settings.showAgents && rows.length > 0
            width: parent.width
            height: limitCol.implicitHeight + 20
            radius: h.theme.round(12)
            color: h.theme.chip
            Column {
                id: limitCol
                x: 12; y: 10
                width: parent.width - 24
                spacing: 6
                Repeater {
                    model: limits.rows
                    delegate: Item {
                        id: lim
                        required property string modelData
                        readonly property var w: limits.claude[modelData] || ({ used: 0, resets: 0 })
                        width: limitCol.width; height: 16
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: i18n.tr("home." + lim.modelData)
                            color: h.theme.dim; font.family: h.theme.font; font.pixelSize: 11
                        }
                        Rectangle {
                            x: 60
                            width: parent.width - 60 - 118
                            height: 5
                            anchors.verticalCenter: parent.verticalCenter
                            radius: h.theme.round(2.5)
                            color: h.theme.chip
                            Rectangle {
                                width: parent.width * Math.min(1, lim.w.used / 100); height: parent.height
                                radius: parent.radius
                                color: lim.w.used >= 85 ? h.theme.danger : lim.w.used >= 60 ? h.theme.warn : h.theme.accent
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(lim.w.used) + "% · " + h.until(lim.w.resets)
                            color: h.theme.text; font.family: h.theme.font; font.pixelSize: 11
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }

        // ---- the user's links ----
        Flow {
            visible: settings.links.length > 0
            width: parent.width
            spacing: 6
            Repeater {
                model: settings.links
                delegate: TextButton {
                    required property string modelData
                    theme: h.theme
                    icon: "link"
                    text: modelData.split("|")[0]
                    onClicked: Qt.openUrlExternally(modelData.split("|").slice(1).join("|"))
                }
            }
        }
    }
}
