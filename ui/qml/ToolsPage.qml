import QtQuick

// File tray, clipboard history and a quick note.
Item {
    id: t
    required property var theme
    property bool dropping: false
    implicitHeight: 250

    Chips {
        id: chips
        theme: t.theme
        width: parent.width - 100
        options: ["files", "clipboard", "notes"].map(id => ({ id: id, label: i18n.tr("tools." + id) }))
        current: settings.toolsView
        onPicked: id => settings.toolsView = id
    }
    TextButton {
        anchors.right: parent.right
        implicitHeight: 24
        theme: t.theme
        tint: t.theme.dim
        visible: (settings.toolsView === "files" && fileTray.files.length > 0)
              || (settings.toolsView === "clipboard" && clipboard.items.length > 0)
        text: i18n.tr("tools.clear")
        onClicked: settings.toolsView === "files" ? fileTray.clear() : clipboard.clear()
    }

    Item {
        id: view
        y: 36
        width: parent.width
        height: parent.height - y

        // ---- files ----
        Rectangle {
            visible: settings.toolsView === "files"
            anchors.fill: parent
            radius: t.theme.round(12)
            color: t.dropping ? Qt.alpha(t.theme.accent, 0.15) : fileTray.files.length === 0 ? t.theme.chip : "transparent"
            border.width: t.dropping ? 2 : 0
            border.color: t.theme.accent
            Column {
                visible: fileTray.files.length === 0
                anchors.centerIn: parent
                spacing: 6
                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "tools"; size: 32; color: t.dropping ? t.theme.accent : t.theme.dim }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.tr("tools.dropHere"); color: t.theme.text; font.family: t.theme.font; font.pixelSize: 13 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.tr("tools.filesHint"); color: t.theme.dim; font.family: t.theme.font; font.pixelSize: 11 }
            }
            GridView {
                id: grid
                anchors.fill: parent
                cellWidth: Math.floor(width / 6)
                cellHeight: 98
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: fileTray.files
                delegate: Item {
                    id: file
                    required property var modelData
                    width: grid.cellWidth; height: grid.cellHeight
                    Rectangle {
                        id: tile
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: t.theme.round(10)
                        color: fileHover.hovered ? t.theme.chipHover : t.theme.chip

                        Drag.active: drag.active
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction
                        Drag.mimeData: ({ "text/uri-list": file.modelData.url + "\r\n", "text/plain": file.modelData.path })
                        DragHandler { id: drag; target: null }

                        Rectangle {
                            x: 8; y: 8
                            width: parent.width - 16; height: 52
                            radius: t.theme.round(6)
                            color: file.modelData.image ? "transparent" : t.theme.chip
                            clip: true
                            Image {
                                visible: file.modelData.image
                                anchors.fill: parent
                                source: file.modelData.image ? file.modelData.url : ""
                                sourceSize: Qt.size(160, 120)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            Icon {
                                visible: !file.modelData.image
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: ext.visible ? -6 : 0
                                name: file.modelData.dir ? "folder" : "file"
                                size: 24
                                color: t.theme.accent
                            }
                            Text {
                                id: ext
                                visible: !file.modelData.image && !file.modelData.dir && text !== ""
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 36
                                text: file.modelData.ext
                                color: t.theme.dim
                                font.family: t.theme.font
                                font.pixelSize: 9
                            }
                        }
                        Text {
                            x: 6; y: 66
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            text: file.modelData.name
                            textFormat: Text.PlainText
                            color: t.theme.text
                            font.family: t.theme.font
                            font.pixelSize: 10
                            elide: Text.ElideMiddle
                        }
                        HoverHandler { id: fileHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: fileTray.open(file.modelData.path) }
                        IconButton {
                            visible: fileHover.hovered
                            anchors.right: parent.right
                            theme: t.theme; icon: "close"; size: 20; iconSize: 11; filled: true
                            onClicked: fileTray.remove(file.modelData.path)
                        }
                    }
                }
            }
        }

        // ---- clipboard ----
        Text {
            visible: settings.toolsView === "clipboard" && clipboard.items.length === 0
            anchors.centerIn: parent
            text: i18n.tr(!clipboard.available ? "tools.clipMissing" : !settings.clipboardHistory ? "tools.clipOff" : "tools.clipEmpty")
            color: t.theme.dim
            font.family: t.theme.font
            font.pixelSize: 12
        }
        ListView {
            id: clips
            visible: settings.toolsView === "clipboard"
            anchors.fill: parent
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: clipboard.items
            property int copied: -1
            Timer { id: copiedTimer; interval: 1200; onTriggered: clips.copied = -1 }
            delegate: Rectangle {
                id: clipRow
                required property string modelData
                required property int index
                width: clips.width; height: 34
                radius: t.theme.round(9)
                color: clipHover.hovered ? t.theme.chipHover : t.theme.chip
                Text {
                    x: 12
                    width: parent.width - 80
                    anchors.verticalCenter: parent.verticalCenter
                    text: clipRow.modelData.slice(0, 300).replace(/\s+/g, " ").trim()
                    textFormat: Text.PlainText
                    color: t.theme.text
                    font.family: t.theme.font
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                HoverHandler { id: clipHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        clipboard.copy(clipRow.modelData);
                        clips.copied = 0;
                        copiedTimer.restart();
                        clips.positionViewAtBeginning();
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    Icon {
                        visible: clips.copied === clipRow.index
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"; size: 15
                        color: t.theme.ok
                    }
                    IconButton {
                        visible: clipHover.hovered
                        theme: t.theme; icon: "close"; size: 24; iconSize: 12; tint: t.theme.dim
                        onClicked: clipboard.remove(clipRow.index)
                    }
                }
            }
        }

        // ---- note ----
        Rectangle {
            visible: settings.toolsView === "notes"
            anchors.fill: parent
            radius: t.theme.round(12)
            color: t.theme.chip
            border.width: edit.activeFocus ? 1 : 0
            border.color: t.theme.accent
            Flickable {
                id: noteFlick
                anchors.fill: parent
                anchors.margins: 12
                contentHeight: Math.max(edit.implicitHeight, height)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                function follow(r) {
                    if (contentY >= r.y) contentY = r.y;
                    else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height;
                }
                TextEdit {
                    id: edit
                    width: noteFlick.width
                    height: Math.max(implicitHeight, noteFlick.height)
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    color: t.theme.text
                    selectionColor: t.theme.accent
                    selectedTextColor: t.theme.accentText
                    font.family: t.theme.font
                    font.pixelSize: 13
                    selectByMouse: true
                    Component.onCompleted: text = notes.text
                    onTextChanged: notes.text = text
                    onCursorRectangleChanged: noteFlick.follow(cursorRectangle)
                    Keys.onEscapePressed: focus = false
                }
                Text {
                    visible: edit.text === ""
                    text: i18n.tr("tools.notePlaceholder")
                    color: t.theme.dim
                    font.family: t.theme.font
                    font.pixelSize: 13
                }
            }
        }
    }
}
