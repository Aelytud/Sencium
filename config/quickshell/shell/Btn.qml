// Push button; `primary` is the one filled action of a panel
import QtQuick
import "common"

Item {
    id: btn
    property string text: ""
    property bool primary: false
    signal clicked()

    implicitWidth: label.implicitWidth + 24
    implicitHeight: 28
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()

    Plate {
        anchors.fill: parent
        fill: btn.primary ? (mouse.containsMouse ? "#d9d9dc" : Theme.light) : (mouse.containsMouse ? Theme.hover : "transparent")
        stroke: btn.activeFocus ? (btn.primary ? Theme.live : Theme.ink) : (btn.primary ? "transparent" : Theme.control)
    }
    Label {
        id: label
        anchors.centerIn: parent
        text: btn.text
        color: btn.primary ? Theme.surface : Theme.ink
        font.weight: btn.primary ? Font.DemiBold : Font.Normal
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
