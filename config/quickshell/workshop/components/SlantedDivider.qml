// SW Switcher-styled diagonal divider matching skew 0.24
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: div

    property color lineColor: "#33ffffff"
    property real lineWidth: 1.0

    implicitWidth: 10
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: div.lineColor
            strokeWidth: div.lineWidth
            fillColor: "transparent"
            startX: div.width * 0.72
            startY: 2
            PathLine { x: div.width * 0.22; y: div.height - 2 }
        }
    }
}
