// A parallelogram outline/fill that fills its parent, leaning like every
// sencium bar: the top edge is shifted right by `slant` (default height * skew).
import QtQuick
import QtQuick.Shapes

Shape {
    id: frame

    property color fill: "#d808080c"
    property color stroke: "#2affffff"
    property real strokeWidth: 1
    property real skew: 0.24
    property real slant: height * skew

    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: frame.fill
        strokeColor: frame.stroke
        strokeWidth: frame.strokeWidth
        joinStyle: ShapePath.BevelJoin
        startX: frame.slant + 0.5; startY: 0.5
        PathLine { x: frame.width - 0.5; y: 0.5 }
        PathLine { x: frame.width - frame.slant - 0.5; y: frame.height - 0.5 }
        PathLine { x: 0.5; y: frame.height - 0.5 }
        PathLine { x: frame.slant + 0.5; y: 0.5 }
    }
}
