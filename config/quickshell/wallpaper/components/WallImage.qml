// The still of a wallpaper: its small thumbnail, and with `sharp` the full size
// poster over it. Both show the same frame, so the poster only adds sharpness.
import QtQuick
import "../common"

Item {
    id: still

    property var wall: null
    property bool sharp: false

    FadeImage {
        anchors.fill: parent
        source: still.wall?.thumb ? "file://" + still.wall.thumb : ""
        sourceSize.width: 520
    }
    FadeImage {
        anchors.fill: parent
        source: still.sharp && still.wall?.poster ? "file://" + still.wall.poster : ""
    }
}
