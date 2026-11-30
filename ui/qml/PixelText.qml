import QtQuick

// Digits in a 3 × 5 pixel font, for the clock and the temperature.
Canvas {
    id: c
    property string text: ""
    property int px: 3
    property color color: "white"

    readonly property var glyphs: ({
        "0": ["111","101","101","101","111"], "1": ["010","110","010","010","111"],
        "2": ["111","001","111","100","111"], "3": ["111","001","111","001","111"],
        "4": ["101","101","111","001","001"], "5": ["111","100","111","001","111"],
        "6": ["111","100","111","101","111"], "7": ["111","001","001","001","001"],
        "8": ["111","101","111","101","111"], "9": ["111","101","111","001","111"],
        ":": ["0","1","0","1","0"],           "-": ["000","000","111","000","000"],
        " ": ["00","00","00","00","00"]
    })

    function glyphWidth(ch) { var g = glyphs[ch]; return g ? g[0].length : 0; }
    readonly property int cols: {
        var n = 0;
        for (var i = 0; i < text.length; i++) n += glyphWidth(text[i]) + 1;
        return Math.max(0, n - 1);
    }
    width: cols * px
    height: 5 * px

    onTextChanged: requestPaint()
    onColorChanged: requestPaint()
    onPxChanged: requestPaint()
    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        ctx.fillStyle = color;
        var x = 0;
        for (var i = 0; i < text.length; i++) {
            var g = glyphs[text[i]];
            if (!g) continue;
            for (var r = 0; r < 5; r++)
                for (var k = 0; k < g[r].length; k++)
                    if (g[r][k] === "1") ctx.fillRect((x + k) * px, r * px, px, px);
            x += g[0].length + 1;
        }
    }
}
