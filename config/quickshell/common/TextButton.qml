// A text button for the sencium bars.
// `active` fills it white (current choice), `focused` outlines it (keyboard),
// `danger` emphasizes an unselected action, `enabled: false` dims it.
import QtQuick

Item {
    id: btn

    property string text: ""
    property bool active: false
    property bool focused: false
    property bool danger: false
    property string fontFamily: "Sans"
    property int fontSize: 12
    signal clicked()

    readonly property bool lit: enabled && (focused || mouse.containsMouse)

    height: 24
    width: label.implicitWidth + 20
    opacity: enabled ? 1.0 : 0.38

    Plate {
        anchors.fill: parent
        fill: btn.active ? "#fafafa" : (btn.lit ? "#1fffffff" : "transparent")
        stroke: btn.focused ? (btn.active || btn.danger ? "#fafafa" : "#b0ffffff")
                            : (btn.danger && !btn.active ? "#80ffffff" : "transparent")
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: btn.text
        color: btn.active ? (btn.danger ? "#000000" : "#09090b")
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
