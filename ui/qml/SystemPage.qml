import QtQuick

// The chosen measurements with bars, and the processor's last two minutes.
Column {
    id: s
    required property var theme
    spacing: 8
    readonly property bool any: settings.sysCpu || settings.sysRam || settings.sysDisk || settings.sysNet || settings.sysTemp

    function gb(v) { return v >= 100 ? Math.round(v) : v.toFixed(1); }
    function temp(c) { return settings.fahrenheit ? Math.round(c * 9 / 5 + 32) + " °F" : Math.round(c) + " °C"; }

    component Metric: Item {
        id: m
        property string label
        property real fraction: 0
        property string valueText
        property bool showBar: true
        width: s.width
        height: 24
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: m.label
            color: s.theme.dim
            font.family: s.theme.font
            font.pixelSize: 12
        }
        Rectangle {
            visible: m.showBar
            x: 96
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 130
            height: 6
            radius: s.theme.round(3)
            color: s.theme.chip
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, m.fraction)); height: parent.height
                radius: parent.radius
                color: m.fraction >= 0.85 ? s.theme.danger : s.theme.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: m.valueText
            color: s.theme.text
            font.family: s.theme.font
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
    }

    Canvas {
        id: graph
        visible: settings.sysCpu
        width: s.width
        height: visible ? 48 : 0
        readonly property var values: sysinfo.cpuHistory
        readonly property color line: s.theme.accent
        onValuesChanged: if (visible) requestPaint()
        onLineChanged: requestPaint()
        onPaint: {
            var c = getContext("2d");
            c.reset();
            if (values.length < 2) return;
            var step = width / 59, x0 = width - (values.length - 1) * step;
            function y(v) { return height - 3 - v / 100 * (height - 6); }
            c.beginPath();
            for (var i = 0; i < values.length; i++) c.lineTo(x0 + i * step, y(values[i]));
            c.strokeStyle = line;
            c.lineWidth = 2;
            c.lineJoin = "round";
            c.stroke();
            c.lineTo(width, height);
            c.lineTo(x0, height);
            c.closePath();
            c.fillStyle = Qt.alpha(line, 0.15);
            c.fill();
        }
    }
    Metric { visible: settings.sysCpu; label: i18n.tr("sys.cpu"); fraction: sysinfo.cpu / 100; valueText: Math.round(sysinfo.cpu) + "%" }
    Metric {
        visible: settings.sysRam
        label: i18n.tr("sys.ram")
        fraction: sysinfo.ramPercent / 100
        valueText: s.gb(sysinfo.ramUsedGb) + " / " + s.gb(sysinfo.ramTotalGb) + " GB"
    }
    Metric {
        visible: settings.sysDisk
        label: i18n.tr("sys.disk")
        fraction: sysinfo.diskPercent / 100
        valueText: s.gb(sysinfo.diskUsedGb) + " / " + s.gb(sysinfo.diskTotalGb) + " GB"
    }
    Metric {
        visible: settings.sysNet
        label: i18n.tr("sys.net")
        showBar: false
        valueText: "↓ " + sysinfo.formatRate(sysinfo.netDown) + "     ↑ " + sysinfo.formatRate(sysinfo.netUp)
    }
    Metric {
        visible: settings.sysTemp
        label: i18n.tr("sys.temp")
        showBar: sysinfo.hasTemp
        fraction: (sysinfo.tempC - 30) / 70
        valueText: sysinfo.hasTemp ? s.temp(sysinfo.tempC) : i18n.tr("sys.nosensor")
    }
    Text {
        visible: !s.any
        width: s.width
        topPadding: 60
        horizontalAlignment: Text.AlignHCenter
        text: i18n.tr("sys.none")
        color: s.theme.dim
        font.family: s.theme.font
        font.pixelSize: 12
    }
}
