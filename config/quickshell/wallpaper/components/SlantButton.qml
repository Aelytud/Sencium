// A slanted text button for the switcher's bars.
// `active` fills it white (current filter), `focused` outlines it (keyboard).
import QtQuick
import QtQuick.Shapes

Item {
    id: btn

    property string text: ""
    property bool active: false
    property bool focused: false
    property string fontFamily: "Sans"
    property real skew: 0.24
    signal clicked()

    readonly property real slant: height * skew
    readonly property bool lit: focused || mouse.containsMouse

    height: 30
    width: label.implicitWidth + 28

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: btn.active ? "#fafafa" : (btn.lit ? "#1fffffff" : "transparent")
            strokeColor: btn.focused ? (btn.active ? "#fafafa" : "#b0ffffff") : "transparent"
            strokeWidth: 1
            joinStyle: ShapePath.BevelJoin
            startX: btn.slant + 0.5; startY: 0.5
            PathLine { x: btn.width - 0.5; y: 0.5 }
            PathLine { x: btn.width - btn.slant - 0.5; y: btn.height - 0.5 }
            PathLine { x: 0.5; y: btn.height - 0.5 }
            PathLine { x: btn.slant + 0.5; y: 0.5 }
        }
    }

    // Keyboard focus marker under the label, Nothing-style
    Rectangle {
        visible: btn.focused && !btn.active
        anchors.horizontalCenter: label.horizontalCenter
        anchors.top: label.bottom
        anchors.topMargin: 2
        width: 4; height: 4; radius: 2
        color: "#d71921"
    }

    Text {
        id: label
        anchors.centerIn: parent
        anchors.verticalCenterOffset: btn.focused && !btn.active ? -2 : 0
        text: btn.text
        color: btn.active ? "#09090b" : (btn.lit ? "#ffffff" : "#b8b8c4")
        font.family: btn.fontFamily
        font.pixelSize: 13
        font.weight: btn.active || btn.focused ? Font.DemiBold : Font.Medium
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 120 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
