// Video preview for the selected tile. One MediaPlayer is kept alive and
// switched between files (no audio output); the frame fades in over the
// thumbnail once it is ready.
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia

Item {
    id: root

    property var wall: null
    property bool active: true
    property bool closing: false
    property int debounceMs: 55
    property int radius: 0
    property color cornerColor: "transparent"
    property color placeholderColor: "#121212"
    property int highResWidth: 1440
    property MediaPlayer externalPlayer: null

    readonly property alias videoOutputItem: videoOut
    readonly property MediaPlayer mp: externalPlayer ? externalPlayer : internalPlayer

    readonly property bool isLiveWall: wall !== null && wall.kind === "live"
    readonly property string desiredVideoUrl: (active && !closing && isLiveWall)
                                              ? ("file://" + wall.path)
                                              : ""
    readonly property bool frameVisible: desiredVideoUrl.length > 0
                                         && mp.source.toString() === desiredVideoUrl
                                         && mp.hasVideo
                                         && mp.playbackState === MediaPlayer.PlayingState
                                         && (mp.position > 0 || mp.mediaStatus === MediaPlayer.BufferedMedia)
    readonly property bool playingLive: frameVisible

    clip: true

    Rectangle {
        anchors.fill: parent
        color: root.placeholderColor
    }

    // Instant cached thumbnail underneath: zero blank frames ever.
    Image {
        anchors.fill: parent
        source: root.wall && root.wall.thumb ? "file://" + root.wall.thumb : ""
        sourceSize.width: 520
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    // Full-resolution static image overlay for static wallpapers.
    Image {
        anchors.fill: parent
        visible: root.wall !== null && root.wall.kind === "static"
        source: (root.wall && root.wall.kind === "static") ? "file://" + root.wall.path : ""
        sourceSize.width: root.highResWidth
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    // Internal fallback MediaPlayer (unused when externalPlayer is supplied)
    MediaPlayer {
        id: internalPlayer
        loops: MediaPlayer.Infinite
        videoOutput: root.externalPlayer ? null : videoOut
        onErrorOccurred: (error, errorString) => {
            if (error !== MediaPlayer.NoError) {
                console.warn("LiveVideoPreview:", errorString)
            }
        }
    }

    VideoOutput {
        id: videoOut
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        opacity: root.frameVisible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
    }

    readonly property int effRadius: Math.max(0, Math.min(radius, Math.floor(Math.min(width, height) / 2)))
    Rectangle {
        visible: root.effRadius > 0 && root.cornerColor.a > 0
        anchors.fill: parent
        anchors.margins: -root.effRadius
        color: "transparent"
        border.width: root.effRadius
        border.color: root.cornerColor
        radius: root.effRadius * 2
        antialiasing: true
    }

    Timer {
        id: switchTimer
        interval: root.debounceMs
        repeat: false
        onTriggered: {
            if (root.desiredVideoUrl.length > 0) {
                if (root.mp.source.toString() !== root.desiredVideoUrl) {
                    root.mp.source = root.desiredVideoUrl
                }
                root.mp.play()
            } else {
                root.mp.stop()
            }
        }
    }

    function syncVideo() {
        switchTimer.stop()
        if (root.closing || !root.active || !root.isLiveWall) {
            root.mp.stop()
            return
        }
        if (root.mp.source.toString() === root.desiredVideoUrl) {
            root.mp.play()
            return
        }
        if (root.debounceMs <= 0) {
            root.mp.source = root.desiredVideoUrl
            root.mp.play()
        } else {
            switchTimer.restart()
        }
    }

    onDesiredVideoUrlChanged: syncVideo()
    onClosingChanged: if (closing) { switchTimer.stop(); root.mp.stop() }
    Component.onCompleted: syncVideo()
    Component.onDestruction: { if (!root.externalPlayer) internalPlayer.stop() }
}
