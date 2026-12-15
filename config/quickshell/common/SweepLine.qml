// A 1px hairline track with a short segment: either sweeping back and forth
// (`running`, for "busy") or sitting at `position` 0..1 (scroll position).
import QtQuick

Item {
    id: line

    property bool running: false
    property real position: 0
    property color color: "#fafafa"
    property color trackColor: "#1affffff"
    property int segment: 18
    property real sweep: 0

    height: 1

    Rectangle { anchors.fill: parent; color: line.trackColor }

    Rectangle {
        width: line.segment
        height: 1
        color: line.color
        x: (line.width - width) * (line.running ? line.sweep : line.position)
    }

    SequentialAnimation on sweep {
        running: line.running && line.visible
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 760; easing.type: Easing.InOutCubic }
        NumberAnimation { from: 1; to: 0; duration: 760; easing.type: Easing.InOutCubic }
    }
}
