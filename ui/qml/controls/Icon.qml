import QtQuick
import QtQuick.Shapes

// Line icons on a 24 × 24 grid.
Item {
    id: icon
    property string name
    property color color: "white"
    property real size: 16
    property real stroke: 2
    implicitWidth: size
    implicitHeight: size

    readonly property var paths: ({
        home: "M4 11 12 4l8 7M6 9.5V20h12V9.5",
        agents: "M5 8h14v11H5zM12 8V4M9.5 12.5v2M14.5 12.5v2M2.5 12v4M21.5 12v4",
        ask: "M4 5h16v11H11l-5 4v-4H4z",
        media: "M9 18V6l11-2v12M9 18a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0M20 16a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0",
        tools: "M4 13 6.5 5h11L20 13v6H4zM4 13h5l1.5 2.5h3L15 13h5",
        focus: "M12 13V9M9.5 2.5h5M20 13a8 8 0 1 1-16 0a8 8 0 1 1 16 0",
        system: "M3 12h4l3-8 4 16 3-8h4",
        settings: "M4 7h9M17 7h3M4 17h3M11 17h9M17 7a2 2 0 1 1-4 0a2 2 0 1 1 4 0M11 17a2 2 0 1 1-4 0a2 2 0 1 1 4 0",
        wifi: "M2.5 9a14 14 0 0 1 19 0M6 13a9 9 0 0 1 12 0M9.3 16.6a4 4 0 0 1 5.4 0M12 20v.1",
        bluetooth: "M6.5 7.5l11 9L12 21V3l5.5 4.5-11 9",
        volume: "M4 9.5h3.5L12 5.5v13L7.5 14.5H4zM15.5 9a4.5 4.5 0 0 1 0 6M18.3 6.5a8 8 0 0 1 0 11",
        muted: "M4 9.5h3.5L12 5.5v13L7.5 14.5H4zM16 9.5l5 5M21 9.5l-5 5",
        battery: "M3 8h15v8H3zM21 11v2",
        play: "M8 5l11 7-11 7z",
        pause: "M8 5v14M16 5v14",
        stop: "M7 7h10v10H7z",
        next: "M6 5l9 7-9 7zM18 5v14",
        previous: "M18 5l-9 7 9 7zM6 5v14",
        shuffle: "M3 7h4l9 10h5M3 17h4l2.5-2.8M13.5 9.8 16 7h5M18.5 4.5 21 7l-2.5 2.5M18.5 14.5 21 17l-2.5 2.5",
        repeat: "M5 12V9.5A2.5 2.5 0 0 1 7.5 7H20M17 4l3 3-3 3M19 12v2.5a2.5 2.5 0 0 1-2.5 2.5H4M7 14l-3 3 3 3",
        lyrics: "M4 6h16M4 11h10M4 16h13",
        check: "M5 12.5 10 17.5 19.5 7",
        close: "M6 6l12 12M18 6 6 18",
        plus: "M12 5v14M5 12h14",
        minus: "M5 12h14",
        send: "M12 20V5M6 11l6-6 6 6",
        camera: "M4 8V5h3M17 5h3v3M20 16v3h-3M7 19H4v-3M9 12a3 3 0 1 1 6 0a3 3 0 1 1-6 0",
        trash: "M4 7h16M9 7V4h6v3M6.5 7l1 13h9l1-13",
        copy: "M8 8h12v12H8zM4 16V4h12",
        folder: "M3 6h6l2 2.5h10V19H3z",
        file: "M6 3h8l4 4v14H6zM14 3v4h4",
        link: "M10 14 14 10M8.5 11.5 6 14a3.5 3.5 0 0 0 5 5l2.5-2.5M15.5 12.5 18 10a3.5 3.5 0 0 0-5-5l-2.5 2.5",
        terminal: "M4 6l6 6-6 6M12 18h8",
        eye: "M2 12q10-14 20 0q-10 14-20 0M14.5 12a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0",
        calendar: "M4 6h16v14H4zM4 10.5h16M8.5 3v5M15.5 3v5",
        left: "M14 6l-6 6 6 6",
        right: "M10 6l6 6-6 6",
        pencil: "M5 19l1-4L16 5l3 3L9 18zM14 7l3 3",
        size: "M5 10V5h5M19 14v5h-5M5 5l6 6M19 19l-6-6",
        globe: "M21 12a9 9 0 1 1-18 0a9 9 0 1 1 18 0M3 12h18M12 3q-8 9 0 18M12 3q8 9 0 18",
        chevron: "M7 10l5 5 5-5",
        coffee: "M5 9h11v6a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4zM16 10h2a2 2 0 0 1 0 5h-2M8 6V3.5M12.5 6V3.5",
        note: "M5 4h14v11l-5 5H5zM14 20v-5h5M8.5 8.5h7M8.5 12h4",
        cloud: "M7 19a4.5 4.5 0 0 1-.5-9 6 6 0 0 1 11.5 1.5A3.8 3.8 0 0 1 17.5 19zM12 17v-6M9.5 13.2 12 10.8l2.5 2.4",
        actions: "M13 3 5 13.5h6L10 21l9-11h-6z",
        plug: "M9 3v5M15 3v5M6 8h12v3a6 6 0 0 1-12 0zM12 17v4",
        bolt: "M13 3 5 13.5h6L10 21l9-11h-6z",
        alert: "M12 4 22 20H2zM12 10v4M12 17v.1"
    })

    Shape {
        width: 24; height: 24
        scale: icon.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: icon.color
            strokeWidth: icon.stroke * Math.max(1, 16 / icon.size)
            fillColor: icon.name === "play" || icon.name === "next" || icon.name === "previous" ? icon.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: icon.paths[icon.name] || "" }
        }
    }
}
