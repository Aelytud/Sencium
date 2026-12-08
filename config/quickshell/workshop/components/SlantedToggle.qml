// SW Switcher-styled Slanted Parallelogram Toggle Switch
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: tog

    property bool checked: false
    property color accentColor: "#fafafa"
    property color accentTextColor: "#09090b"
    property color surfaceColor: "#1a1a22"
    property color borderColor: "#4dffffff"
    property color knobOffColor: "#9c9caa"
    property real skew: 0.24

    readonly property real slant: height * skew

    signal toggled()

    implicitWidth: 38
    implicitHeight: 18
    width: implicitWidth
    height: implicitHeight

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: tog.checked ? tog.accentColor : tog.surfaceColor
            strokeColor: tog.checked ? tog.accentColor : tog.borderColor
            strokeWidth: 1.0
            joinStyle: ShapePath.BevelJoin
            startX: tog.slant + 0.5; startY: 0.5
            PathLine { x: tog.width - 0.5; y: 0.5 }
            PathLine { x: tog.width - tog.slant - 0.5; y: tog.height - 0.5 }
            PathLine { x: 0.5; y: tog.height - 0.5 }
            PathLine { x: tog.slant + 0.5; y: 0.5 }
        }
    }

    // Slanted sliding thumb
    Item {
        id: thumb
        width: 15
        height: 12
        y: 3
        x: tog.checked ? (tog.width - width - 4) : 4
        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: tog.checked ? tog.accentTextColor : tog.knobOffColor
                strokeColor: "transparent"
                startX: 12 * tog.skew; startY: 0
                PathLine { x: thumb.width; y: 0 }
                PathLine { x: thumb.width - 12 * tog.skew; y: thumb.height }
                PathLine { x: 0; y: thumb.height }
                PathLine { x: 12 * tog.skew; y: 0 }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tog.toggled()
    }
}
