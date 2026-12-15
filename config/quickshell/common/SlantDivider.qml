// The thin separator used between groups inside a SlantBar; it leans with
// `skew` (0.24 like the bars, 0 for an upright line).
import QtQuick
import QtQuick.Shapes

Item {
    id: div
    property real skew: 0.24
    readonly property real lean: 2.5 * skew / 0.24
    width: 12
    height: 22
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "#2effffff"; strokeWidth: 1; fillColor: "transparent"
            startX: 5.5 + div.lean; startY: 2; PathLine { x: 5.5 - div.lean; y: 20 }
        }
    }
}
