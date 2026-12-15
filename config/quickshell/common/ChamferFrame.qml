// A plate for large content (text, grids) that keeps the slant language
// without wasting space: only the top-left and bottom-right corners are cut,
// at the same angle as the parallelogram bars. `cut: 0` gives a plain rectangle.
import QtQuick
import QtQuick.Shapes

Shape {
    id: frame

    property color fill: "#ee08080c"
    property color stroke: "#2affffff"
    property real strokeWidth: 1
    property real cut: 18

    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: frame.fill
        strokeColor: frame.stroke
        strokeWidth: frame.strokeWidth
        joinStyle: ShapePath.BevelJoin
        startX: frame.cut * 0.24 + 0.5; startY: 0.5
        PathLine { x: frame.width - 0.5; y: 0.5 }
        PathLine { x: frame.width - 0.5; y: frame.height - frame.cut - 0.5 }
        PathLine { x: frame.width - frame.cut * 0.24 - 0.5; y: frame.height - 0.5 }
        PathLine { x: 0.5; y: frame.height - 0.5 }
        PathLine { x: 0.5; y: frame.cut + 0.5 }
        PathLine { x: frame.cut * 0.24 + 0.5; y: 0.5 }
    }
}
