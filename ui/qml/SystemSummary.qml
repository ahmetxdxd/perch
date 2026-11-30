import QtQuick

// The chosen measurements in one line, wrapped if a width is set.
Flow {
    id: r
    required property var theme
    property bool compact: false
    readonly property int px: compact ? 11 : 13
    readonly property bool any: settings.sysCpu || settings.sysRam || settings.sysDisk || settings.sysNet || settings.sysTemp
    spacing: compact ? 9 : 14

    component Item2: Row {
        property string k
        property string v
        spacing: 3
        Text { text: k; color: r.theme.dim; font.family: r.theme.font; font.pixelSize: r.px - 1 }
        Text { text: v; color: r.theme.text; font.family: r.theme.font; font.pixelSize: r.px; font.features: { "tnum": 1 } }
    }

    Item2 { visible: settings.sysCpu; k: "CPU"; v: Math.round(sysinfo.cpu) + "%" }
    Item2 { visible: settings.sysRam; k: "RAM"; v: Math.round(sysinfo.ramPercent) + "%" }
    Item2 { visible: settings.sysDisk; k: i18n.tr("sys.disk"); v: Math.round(sysinfo.diskPercent) + "%" }
    Item2 { visible: settings.sysNet; k: "↓"; v: sysinfo.formatRate(sysinfo.netDown, true) }
    Item2 { visible: settings.sysNet; k: "↑"; v: sysinfo.formatRate(sysinfo.netUp, true) }
    Item2 {
        visible: settings.sysTemp && sysinfo.hasTemp
        k: ""
        v: settings.fahrenheit ? Math.round(sysinfo.tempC * 9 / 5 + 32) + "°F" : Math.round(sysinfo.tempC) + "°C"
    }
}
