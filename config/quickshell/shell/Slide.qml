// A slider from 0 to 100 with a button in front and the number behind it
import QtQuick
import "common"

Item {
    id: slide
    property string glyph
    property int value
    signal moved(int value)
    property string iconLabel: ""
    signal pressedIcon()
    height: 30
    IconBtn { id: icon; x: -5; anchors.verticalCenter: parent.verticalCenter; glyph: slide.glyph; label: slide.iconLabel; onClicked: slide.pressedIcon() }
    Item {
        id: track
        anchors { left: icon.right; leftMargin: 4; right: number.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        height: 24
        readonly property real at: Math.max(0, Math.min(1, slide.value / 100))
        Rectangle { width: parent.width; height: 6; radius: Look.radius(3); anchors.verticalCenter: parent.verticalCenter; color: Theme.active }
        Rectangle { width: parent.width * track.at; height: 6; radius: Look.radius(3); anchors.verticalCenter: parent.verticalCenter; color: Theme.light }
        Rectangle { x: (parent.width - 4) * track.at; width: 4; height: 14; radius: Look.radius(2); anchors.verticalCenter: parent.verticalCenter; color: Theme.light }
        MouseArea {
            anchors.fill: parent; anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            function send(x) { slide.moved(Math.round(100 * Math.max(0, Math.min(1, (x - 4) / track.width)))) }
            onPressed: mouse => send(mouse.x)
            onPositionChanged: mouse => { if (pressed) send(mouse.x) }
            onWheel: wheel => slide.moved(Math.max(0, Math.min(100, slide.value + (wheel.angleDelta.y > 0 ? 5 : -5))))
        }
    }
    Label { id: number; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 28; horizontalAlignment: Text.AlignRight; text: slide.value }
}
