// SW Switcher-styled Slanted Micro-Badge (APPROVED / INSTALLED / STEAM / 18+ / PRIVATE)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: bdg

    property string text: ""
    property color dotColor: "transparent"
    property color bgColor: "#d808080c"
    property color borderColor: "#55ffffff"
    property color textColor: "#f4f4f5"
    property string fontMono: "Monospace"
    property int fontSize: 9
    property real skew: 0.24

    readonly property real slant: height * skew

    implicitHeight: 19
    implicitWidth: innerRow.implicitWidth + 14 + slant
    height: implicitHeight
    width: implicitWidth

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: bdg.bgColor
            strokeColor: bdg.borderColor
            strokeWidth: 1.0
            joinStyle: ShapePath.BevelJoin
            startX: bdg.slant + 0.5; startY: 0.5
            PathLine { x: bdg.width - 0.5; y: 0.5 }
            PathLine { x: bdg.width - bdg.slant - 0.5; y: bdg.height - 0.5 }
            PathLine { x: 0.5; y: bdg.height - 0.5 }
            PathLine { x: bdg.slant + 0.5; y: 0.5 }
        }
    }

    Row {
        id: innerRow
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            visible: bdg.dotColor.a > 0.01
            width: 5; height: 5; radius: 3
            color: bdg.dotColor
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: bdg.text
            color: bdg.textColor
            font.family: bdg.fontMono
            font.pixelSize: bdg.fontSize
            font.weight: Font.Bold
            font.letterSpacing: 0.5
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
