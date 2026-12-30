// Video preview for the selected tile. One MediaPlayer is kept alive and
// switched between files with optional audio; it starts on the frame the still
// underneath shows and fades in over it.
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import "../common"

Item {
    id: root

    property var wall: null
    property bool active: true
    property bool closing: false
    property int debounceMs: 55
    property int mixMs: 320      // fade from the still to the video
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
    // Where the poster was taken; the video starts on the same frame
    readonly property int startMs: (wall?.posterAt || 0) * 1000
    // Latched once the video shows its own frames, until the source changes
    property bool frameVisible: false
    property real videoMix: 0

    function checkFrame() {
        if (desiredVideoUrl.length === 0 || mp.source.toString() !== desiredVideoUrl) {
            frameVisible = false
        } else if (!frameVisible) {
            frameVisible = mp.hasVideo && mp.playbackState === MediaPlayer.PlayingState
                           && mp.position > 0 && mp.position >= startMs
        }
    }
    function alignStart() {
        if (startMs > 0 && mp.seekable && mp.position < startMs && !frameVisible
            && mp.source.toString() === desiredVideoUrl) mp.position = startMs
    }
    onFrameVisibleChanged: {
        mixFade.stop()
        if (!frameVisible) { videoMix = 0; return }
        mixFade.start()
    }
    NumberAnimation {
        id: mixFade
        target: root
        property: "videoMix"
        to: 1
        duration: root.mixMs
        easing.type: Easing.InOutQuad
    }
    Connections {
        target: root.mp
        function onSeekableChanged() { root.alignStart() }
        function onPlaybackStateChanged() { root.alignStart(); root.checkFrame() }
        function onSourceChanged() { root.checkFrame() }
    }
    Connections {
        target: videoOut.videoSink
        function onVideoFrameChanged() { if (!root.frameVisible) root.checkFrame() }
    }
    readonly property bool playingLive: frameVisible

    clip: true

    Rectangle {
        anchors.fill: parent
        color: root.placeholderColor
    }

    // The still is always underneath: zero blank frames
    WallImage {
        anchors.fill: parent
        wall: root.wall
        sharp: true
    }

    // The original image, where the poster is too small for the screen
    FadeImage {
        readonly property bool wanted: root.wall?.kind === "static" && (!root.wall.poster || root.highResWidth > 1920)
        anchors.fill: parent
        source: wanted ? "file://" + root.wall.path : ""
        sourceSize.width: root.highResWidth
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
        opacity: root.videoMix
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

    onDesiredVideoUrlChanged: { checkFrame(); syncVideo() }
    onClosingChanged: if (closing) { switchTimer.stop(); root.mp.stop() }
    Component.onCompleted: syncVideo()
    Component.onDestruction: { if (!root.externalPlayer) internalPlayer.stop() }
}
