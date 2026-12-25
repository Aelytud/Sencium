pragma ComponentBehavior: Bound
import QtQuick

Row {
    id: bar
    required property var audio
    required property string fontFamily
    enabled: audio.ready
    spacing: 2

    TextButton {
        text: active ? "Audio on" : "Audio off"
        width: 110
        active: !bar.audio.muted && bar.audio.volume > 0
        fontFamily: bar.fontFamily
        onClicked: bar.audio.toggleDesktop()
    }
    TextButton {
        text: "−"
        width: 30
        fontFamily: bar.fontFamily
        onClicked: bar.audio.send("quieter")
    }
    Item {
        id: slider
        width: 86
        height: 24
        readonly property int level: drag.pressed ? drag.value : bar.audio.volume

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 3
            radius: 1.5
            color: "#3affffff"
            Rectangle {
                width: parent.width * slider.level / 100
                height: parent.height
                color: "#fafafa"
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: parent.width * slider.level / 100 - radius
                width: drag.containsMouse || drag.pressed ? 11 : 8
                height: width
                radius: width / 2
                color: "#fafafa"
            }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            readonly property int value: Math.round(Math.max(0, Math.min(1, mouseX / width)) * 100)
            onReleased: bar.audio.send(String(value))
            onWheel: event => {
                bar.audio.send(event.angleDelta.y > 0 ? "louder" : "quieter")
                event.accepted = true
            }
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: 42
        horizontalAlignment: Text.AlignHCenter
        text: slider.level + "%"
        color: "#e4e4ea"
        font.family: bar.fontFamily
        font.pixelSize: 12
    }
    TextButton {
        text: "+"
        width: 30
        fontFamily: bar.fontFamily
        onClicked: bar.audio.send("louder")
    }
    TextButton {
        text: active ? "Stop" : "Listen"
        width: 72
        enabled: bar.audio.canPreview
        active: bar.audio.preview
        fontFamily: bar.fontFamily
        onClicked: bar.audio.togglePreview()
    }
}
