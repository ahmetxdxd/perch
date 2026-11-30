import QtQuick
import QtQuick.Effects

// What lies between the island's colour and its contents: a gradient, a picture, the cover
// of the song and moving effects, cut to the island's corners.
Item {
    id: b
    property real radius: 0
    property real topRadius: radius
    property bool running: false
    readonly property string image: settings.fill === "cover" && Theme.coverOn ? mpris.artUrl
                                  : settings.fill === "image" && settings.fillImage !== "" ? windowHelper.fileUrl(settings.fillImage) : ""
    readonly property bool used: image !== "" || settings.fill === "gradient" || settings.effect !== "none"
    visible: used

    Rectangle {
        id: shape
        anchors.fill: parent
        radius: b.radius
        topLeftRadius: b.topRadius
        topRightRadius: b.topRadius
        layer.enabled: b.used
        visible: false
    }
    Item {
        anchors.fill: parent
        layer.enabled: b.used
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
        Rectangle {
            visible: settings.fill === "gradient"
            anchors.fill: parent
            opacity: Theme.alpha
            gradient: Gradient {
                orientation: settings.gradientAcross ? Gradient.Horizontal : Gradient.Vertical
                GradientStop { position: 0; color: Theme.base }
                GradientStop { position: 1; color: settings.gradientColor }
            }
        }
        Image {
            id: pic
            visible: b.image !== ""
            anchors.fill: parent
            source: b.image
            // A tiny cover becomes a soft cloud of its colours.
            sourceSize: settings.fill === "cover" ? Qt.size(8, 8) : Qt.size(1520, 1200)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
        }
        Rectangle {
            visible: pic.visible && pic.status === Image.Ready
            anchors.fill: parent
            color: Theme.base
            opacity: settings.fillDim / 100
        }
        Effects {
            anchors.fill: parent
            kind: settings.effect
            running: b.running && b.visible && !Theme.still
        }
    }
}
