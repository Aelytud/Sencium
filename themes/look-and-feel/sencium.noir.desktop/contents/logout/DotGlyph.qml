// An 11x11 dot-matrix icon. `rows` are strings, "#" is a dot.
import QtQuick

Item {
    id: glyph

    property var rows: []
    property color color: "#fafafa"
    property real pitch: 5
    property real dot: 3.4

    readonly property var dots: {
        const out = []
        for (let y = 0; y < rows.length; y++)
            for (let x = 0; x < rows[y].length; x++)
                if (rows[y][x] === "#") out.push(Qt.point(x, y))
        return out
    }

    width: 11 * pitch
    height: 11 * pitch

    Repeater {
        model: glyph.dots
        Rectangle {
            required property point modelData
            x: modelData.x * glyph.pitch + (glyph.pitch - width) / 2
            y: modelData.y * glyph.pitch + (glyph.pitch - height) / 2
            width: glyph.dot
            height: glyph.dot
            radius: glyph.dot / 2
            color: glyph.color
            antialiasing: true
        }
    }
}
