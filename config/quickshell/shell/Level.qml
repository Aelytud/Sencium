// Thin live level of a sound device; only listens while it is on screen
import QtQuick
import Quickshell.Services.Pipewire
import "common"

Rectangle {
    id: level
    property var node: null
    property bool muted: false
    height: 3
    radius: Look.radius(1.5)
    color: Theme.inset
    PwNodePeakMonitor { id: monitor; node: level.node; enabled: level.visible && !!level.node }
    // 60 dB, so that quiet speech still shows
    readonly property real share: muted || !(monitor.peak > 0) ? 0 : Math.max(0, Math.min(1, 1 + Math.log10(monitor.peak) / 3))
    Rectangle {
        height: parent.height
        radius: parent.radius
        width: parent.width * level.share
        color: level.share > 0.97 ? Theme.bad : Theme.live
        Behavior on width { NumberAnimation { duration: 70 } }
    }
}
