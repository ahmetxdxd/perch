import QtQuick

// File tray, clipboard history and a quick note.
Item {
    id: t
    required property var theme
    property bool dropping: false
    signal askWanted()
    readonly property bool zoneDrag: zones.over
    // Between two zones nothing contains the cursor for a moment.
    readonly property bool choosing: dropping || zones.over || grace.running
    onDroppingChanged: if (!dropping) grace.restart()
    Timer { id: grace; interval: 180 }
    implicitHeight: 290
    readonly property var fileActions: actions.list.filter(a => a.when === "files")
    property var picked: []
    function paths() { return (picked.length > 0 ? fileTray.files.filter(f => picked.indexOf(f.path) >= 0) : fileTray.files).map(f => f.path); }
    function ask(files) {
        assistant.attach(files);
        t.askWanted();
    }

    Chips {
        id: chips
        theme: t.theme
        width: parent.width - 100
        options: ["files", "actions", "clipboard", "notes"].map(id => ({ id: id, label: i18n.tr("tools." + id) }))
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
              || (settings.toolsView === "actions" && actions.runs.length > 0)
        text: i18n.tr("tools.clear")
        onClicked: {
            if (settings.toolsView === "files") fileTray.clear();
            else if (settings.toolsView === "actions") actions.clearRuns();
            else clipboard.clear();
        }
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
                width: parent.width
                height: parent.height - (sendBar.visible ? sendBar.height + 8 : 0)
                cellWidth: Math.floor(width / 6)
                cellHeight: 98
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: fileTray.files
                delegate: Item {
                    id: file
                    required property var modelData
                    readonly property bool on: t.picked.indexOf(modelData.path) >= 0
                    width: grid.cellWidth; height: grid.cellHeight
                    Rectangle {
                        id: tile
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: t.theme.round(10)
                        color: fileHover.hovered ? t.theme.chipHover : t.theme.chip
                        border.width: file.on ? 2 : 0
                        border.color: t.theme.accent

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
                            visible: fileHover.hovered || file.on
                            theme: t.theme; icon: "check"; size: 20; iconSize: 11; filled: true
                            tint: file.on ? t.theme.accent : t.theme.dim
                            onClicked: t.picked = file.on ? t.picked.filter(x => x !== file.modelData.path) : t.picked.concat([file.modelData.path])
                        }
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

        // Where the files in the tray, or the marked ones, can go
        Flow {
            id: sendBar
            visible: settings.toolsView === "files" && fileTray.files.length > 0
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 6
            TextButton { theme: t.theme; icon: "ask"; text: i18n.tr("act.askAgent"); onClicked: t.ask(t.paths()) }
            Repeater {
                model: t.fileActions
                TextButton {
                    required property var modelData
                    theme: t.theme
                    icon: modelData.icon
                    text: modelData.name
                    onClicked: { actions.run(modelData.id, { files: t.paths() }); t.picked = []; }
                }
            }
        }

        // While files are dragged: a place for each thing that can happen to them
        Rectangle {
            id: zones
            readonly property bool over: { for (var i = 0; i < zoneRep.count; i++) if (zoneRep.itemAt(i) && zoneRep.itemAt(i).hot) return true; return false; }
            visible: settings.toolsView === "files" && t.choosing
            anchors.fill: parent
            color: Qt.alpha(t.theme.base, 1)
            Flow {
                id: zoneFlow
                anchors.fill: parent
                spacing: 8
                readonly property int n: zoneRep.count
                readonly property int cols: n <= 4 ? n : Math.ceil(n / 2)
                Repeater {
                    id: zoneRep
                    model: [{ id: "keep", name: i18n.tr("act.keep"), icon: "tools" }, { id: "ask", name: i18n.tr("act.askAgent"), icon: "ask" }].concat(t.fileActions).slice(0, 10)
                    delegate: Rectangle {
                        id: spot
                        required property var modelData
                        readonly property bool hot: spotDrop.containsDrag
                        width: Math.floor((zoneFlow.width - 8 * (zoneFlow.cols - 1)) / zoneFlow.cols)
                        height: zoneFlow.n <= 4 ? zoneFlow.height : (zoneFlow.height - 8) / 2
                        radius: t.theme.round(12)
                        color: hot ? Qt.alpha(t.theme.accent, 0.22) : t.theme.chip
                        border.width: hot ? 2 : 0
                        border.color: t.theme.accent
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            spacing: 8
                            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: spot.modelData.icon; size: 28; color: spot.hot ? t.theme.accent : t.theme.dim }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: spot.modelData.name; textFormat: Text.PlainText; color: t.theme.text; font.family: t.theme.font; font.pixelSize: 12 }
                        }
                        DropArea {
                            id: spotDrop
                            anchors.fill: parent
                            onDropped: d => {
                                d.accept(Qt.CopyAction);
                                var files = windowHelper.localPaths(d.urls);
                                if (spot.modelData.id === "keep") fileTray.add(d.urls);
                                else if (spot.modelData.id === "ask") t.ask(files);
                                else actions.run(spot.modelData.id, { files: files });
                            }
                        }
                    }
                }
            }
        }

        // ---- actions ----
        Item {
            id: actionView
            visible: settings.toolsView === "actions"
            anchors.fill: parent
            onVisibleChanged: if (visible) actions.refresh()
            readonly property var byHand: actions.list.filter(a => ["manual", "text", "daily"].indexOf(a.when) >= 0)
            Field {
                id: about
                theme: t.theme
                width: parent.width
                placeholder: i18n.tr("act.about")
            }
            Flow {
                id: buttons
                y: 38
                width: parent.width
                spacing: 6
                Repeater {
                    model: actionView.byHand
                    TextButton {
                        required property var modelData
                        theme: t.theme
                        icon: modelData.icon
                        text: modelData.name
                        onClicked: {
                            actions.run(modelData.id, about.text.trim() !== "" ? { text: about.text } : modelData.when === "text" ? { text: clipboard.items[0] || "" } : {});
                            about.text = "";
                        }
                    }
                }
            }
            Text {
                visible: actions.list.length === 0 && actions.runs.length === 0
                anchors.centerIn: parent
                width: 360
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: i18n.tr("act.empty")
                color: t.theme.dim
                font.family: t.theme.font
                font.pixelSize: 12
            }
            ListView {
                id: runList
                property string openRun: ""
                y: buttons.y + buttons.height + 10
                width: parent.width
                height: parent.height - y
                clip: true
                spacing: 5
                boundsBehavior: Flickable.StopAtBounds
                model: actions.runs
                delegate: Rectangle {
                    id: run
                    required property var modelData
                    readonly property bool busy: modelData.state === "running" || modelData.state === "queued"
                    readonly property bool unfolded: runList.openRun === modelData.id
                    width: runList.width
                    height: unfolded ? Math.max(34, output.implicitHeight + 44) : 34
                    radius: t.theme.round(9)
                    color: runHover.hovered ? t.theme.chipHover : t.theme.chip
                    clip: true
                    HoverHandler { id: runHover; cursorShape: Qt.PointingHandCursor }
                    Item {
                        width: parent.width; height: 34
                        TapHandler { onTapped: runList.openRun = run.unfolded ? "" : run.modelData.id }
                    }
                    Rectangle { visible: run.busy && run.modelData.percent >= 0; height: 34; width: parent.width * run.modelData.percent / 100; radius: parent.radius; color: Qt.alpha(t.theme.accent, 0.2) }
                    Icon { x: 10; y: 9; name: run.modelData.icon; size: 16; color: run.modelData.state === "failed" ? t.theme.danger : run.busy ? t.theme.accent : t.theme.ok }
                    Text { x: 36; y: 9; width: 170; text: run.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: t.theme.text; font.family: t.theme.font; font.pixelSize: 12 }
                    Text { x: 214; y: 10; width: parent.width - x - 66; text: run.busy || run.modelData.output === "" ? i18n.tr("run." + run.modelData.state) : run.modelData.output.replace(/\s+/g, " ").slice(0, 200); textFormat: Text.PlainText; maximumLineCount: 1; elide: Text.ElideRight; color: t.theme.dim; font.family: t.theme.font; font.pixelSize: 11 }
                    TextEdit {
                        id: output
                        visible: run.unfolded
                        x: 12; y: 36
                        width: parent.width - 24
                        readOnly: true
                        selectByMouse: true
                        activeFocusOnPress: false
                        wrapMode: TextEdit.Wrap
                        text: run.unfolded ? run.modelData.output : ""
                        textFormat: TextEdit.MarkdownText
                        color: t.theme.text
                        selectionColor: t.theme.accent
                        font.family: t.theme.font
                        font.pixelSize: 12
                        onLinkActivated: url => Qt.openUrlExternally(url)
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        y: 4
                        IconButton { visible: !run.busy && runHover.hovered && run.modelData.output !== ""; theme: t.theme; icon: "copy"; size: 26; iconSize: 13; tint: t.theme.dim; onClicked: clipboard.copy(run.modelData.output) }
                        IconButton { visible: run.busy; theme: t.theme; icon: "stop"; size: 26; iconSize: 14; tint: t.theme.danger; onClicked: actions.cancel(run.modelData.id) }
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
                    width: parent.width - 104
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
                        visible: clipHover.hovered && actions.list.length > 0
                        theme: t.theme; icon: "bolt"; size: 24; iconSize: 13; tint: t.theme.dim
                        onClicked: menu.show("text", { text: clipRow.modelData }, clipRow.modelData)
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
    ActionMenu { id: menu; theme: t.theme; width: parent.width; anchors.bottom: parent.bottom }
}
