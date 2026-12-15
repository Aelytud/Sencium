// A slanted text button for the sencium bars.
// `active` fills it white (current choice), `focused` outlines it (keyboard),
// `danger` turns the label and outline red, `enabled: false` dims it.
import QtQuick
import QtQuick.Shapes

Item {
    id: btn

    property string text: ""
    property bool active: false
    property bool focused: false
    property bool danger: false
    property string fontFamily: "Sans"
    property real skew: 0.24
    property int fontSize: 13
    signal clicked()

    readonly property real slant: height * skew
    readonly property bool lit: enabled && (focused || mouse.containsMouse)

    height: 30
    width: label.implicitWidth + 28
    opacity: enabled ? 1.0 : 0.38

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: btn.active ? (btn.danger ? "#fafafa" : "#fafafa") : (btn.lit ? "#1fffffff" : "transparent")
            strokeColor: btn.focused
                         ? (btn.active ? (btn.danger ? "#fafafa" : "#fafafa") : (btn.danger ? "#fafafa" : "#b0ffffff"))
                         : (btn.danger && !btn.active ? "#80ffffff" : "transparent")
            strokeWidth: 1
            joinStyle: ShapePath.BevelJoin
            startX: btn.slant + 0.5; startY: 0.5
            PathLine { x: btn.width - 0.5; y: 0.5 }
            PathLine { x: btn.width - btn.slant - 0.5; y: btn.height - 0.5 }
            PathLine { x: 0.5; y: btn.height - 0.5 }
            PathLine { x: btn.slant + 0.5; y: 0.5 }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: btn.text
        color: btn.active ? (btn.danger ? "#ffffff" : "#09090b")
                          : (btn.danger ? "#e4e4ea" : (btn.lit ? "#ffffff" : "#b8b8c4"))
        font.family: btn.fontFamily
        font.pixelSize: btn.fontSize
        font.weight: btn.active || btn.focused ? Font.DemiBold : Font.Medium
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (btn.enabled) btn.clicked()
    }
}
