// Background of panels, buttons and list rows, with the corners set in Look
import QtQuick
import QtQuick.Shapes
import "Plate.js" as Outline

Shape {
    id: plate
    property color fill: "transparent"
    property color stroke: "transparent"
    property real strokeWidth: 1
    property real radius: 7

    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: plate.fill
        strokeColor: plate.stroke
        strokeWidth: plate.stroke.a > 0 ? plate.strokeWidth : -1
        joinStyle: ShapePath.MiterJoin
        PathSvg { path: Outline.box(plate.width, plate.height, plate.radius, Look.corners) }
    }
}
