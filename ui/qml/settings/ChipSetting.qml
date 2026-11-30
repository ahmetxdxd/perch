import QtQuick

// A choice between a few values
Item {
    id: cr
    property alias label: lbl.text
    property alias options: chipsItem.options
    property alias current: chipsItem.current
    signal picked(string id)
    width: parent.width
    height: Math.max(26, chipsItem.height)
    SettingLabel { id: lbl; y: 5 }
    Chips {
        id: chipsItem
        x: 138
        y: 1
        width: parent.width - 138
        onPicked: id => cr.picked(id)
    }
}
