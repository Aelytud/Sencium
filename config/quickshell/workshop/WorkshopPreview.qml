pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell.Widgets
import "common"

ClippingRectangle {
    id: panel
    required property bool loading
    required property real shimmer
    required property WallpaperAudio audio
    required property var wallpaper
    required property string previewUrl
    required property string fontFamily
    required property string gifUrl
    required property url videoUrl
    required property bool engineAvailable
    property bool crop: false
    property bool expanded: false
    readonly property bool interactive: ["Scene", "Web"].includes(wallpaper?.wp_type)
                                       || !!wallpaper?.installed_path?.endsWith("/project.json")
    signal openPage()

    visible: loading || !!wallpaper
    color: Look.surface
    radius: Look.radius(14)
    MouseArea { anchors.fill: parent }

    component Label: Text {
        Layout.fillWidth: true
        visible: text.length > 0
        textFormat: Text.PlainText
        font.family: panel.fontFamily
        font.pixelSize: 14
        color: "#b8b8c4"
        elide: Text.ElideRight
    }

    // Drop the previous frame immediately, even when Listen is on. Delay
    // opening the new file until navigation has settled.
    onVideoUrlChanged: reloadVideo()
    function reloadVideo() {
        settle.stop()
        player.source = ""
        localVideo.clearOutput()
        if (panel.videoUrl.toString()) settle.start()
    }
    Timer {
        id: settle
        interval: 160
        onTriggered: player.source = panel.videoUrl
    }
    MediaPlayer {
        id: player
        autoPlay: true
        loops: MediaPlayer.Infinite
        videoOutput: localVideo
        audioOutput: WallpaperPreviewOutput {
            audio: panel.audio
            current: player.playing && player.source === panel.videoUrl
        }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia && player.source === panel.videoUrl && !hasAudio && panel.audio.preview) {
                panel.audio.notice("No audio track in the saved file")
                panel.audio.stopPreview()
            }
        }
        onErrorOccurred: {
            if (!panel.videoUrl.toString() || player.source !== panel.videoUrl) return
            panel.audio.notice("Could not play saved video")
            panel.audio.stopPreview()
        }
    }

    // The image spans both grid cards, including the gap between them.
    Rectangle {
        id: preview
        width: panel.width
        height: panel.expanded ? panel.height : Math.min(panel.height * 0.67, Math.round(width * 9 / 16))
        color: "#060609"
        clip: true

        SkeletonCard {
            anchors.fill: parent
            phase: panel.shimmer
            visible: panel.loading || (!localVideo.visible && !animation.visible && (still.status === Image.Loading
                      || (still.status === Image.Ready && still.opacity < 1)))
        }

        Image {
            id: still
            anchors.fill: parent
            source: panel.previewUrl
            asynchronous: true
            fillMode: panel.crop ? Image.PreserveAspectCrop : Image.PreserveAspectFit
            visible: !localVideo.visible && animation.status !== Image.Ready
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity {
                enabled: still.status === Image.Ready
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }
        }

        AnimatedImage {
            id: animation
            anchors.fill: parent
            source: panel.gifUrl || (/^file:.*\.gif$/i.test(panel.previewUrl) ? panel.previewUrl : "")
            asynchronous: true
            cache: false
            playing: visible
            visible: !localVideo.visible && status === Image.Ready
            fillMode: panel.crop ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        }

        Text {
            anchors.centerIn: parent
            visible: !panel.loading && still.visible && (still.status === Image.Error || still.status === Image.Null)
            text: "Preview unavailable"
            font.family: panel.fontFamily
            color: "#a1a1aa"
        }

        VideoOutput {
            id: localVideo
            anchors.fill: parent
            fillMode: panel.crop ? VideoOutput.PreserveAspectCrop : VideoOutput.PreserveAspectFit
            visible: player.hasVideo && player.playing && player.position > 0 && player.source === panel.videoUrl
        }
        MouseArea {
            anchors.fill: parent
            enabled: !panel.loading
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.expanded = !panel.expanded
        }
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            visible: !panel.loading && (localVideo.visible || still.status === Image.Ready || animation.visible)
            width: mode.implicitWidth + 24
            height: 30
            radius: 5
            color: "#df08090d"
            Text {
                id: mode
                anchors.centerIn: parent
                text: panel.crop ? "Fit" : "Fill"
                color: "white"
                font.family: panel.fontFamily
                font.pixelSize: 14
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.crop = !panel.crop
            }
        }
    }

    Flickable {
        id: info
        visible: !panel.expanded
        anchors.top: preview.bottom
        anchors.bottom: actions.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 16
        clip: true
        contentWidth: width
        contentHeight: details.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            visible: panel.loading
            width: info.width
            spacing: 14
            Repeater {
                model: [0.68, 0.32, 0.48, 0.93, 0.82, 0.57]
                SkeletonCard {
                    required property int index
                    required property real modelData
                    width: info.width * modelData
                    height: index === 0 ? 22 : 14
                    phase: panel.shimmer
                    offset: 0.04 * (index + 1)
                }
            }
        }

        ColumnLayout {
            visible: !panel.loading
            id: details
            width: info.width
            spacing: 10

            Label {
                text: panel.wallpaper?.title || "Untitled"
                font.pixelSize: 22
                font.weight: Font.DemiBold
                color: "#fafafa"
                maximumLineCount: 2
                wrapMode: Text.Wrap
            }
            Label { text: panel.wallpaper?.author || "" }
            Label {
                text: !panel.interactive ? "" : panel.engineAvailable ? "Interactive · Desktop only"
                      : "Playback requires wallpaper-engine-kde-plugin-new-fork"
                wrapMode: Text.Wrap
                color: panel.engineAvailable ? "#65f5ce" : "#ffd28a"
            }
            Label {
                text: [panel.wallpaper?.wp_type, panel.wallpaper?.resolution,
                       panel.wallpaper?.size_text, panel.wallpaper?.rating].filter(x => x).join("  ·  ")
                color: "#e4e4ea"
            }
            Label {
                text: panel.wallpaper?.description || ""
                wrapMode: Text.Wrap
                clip: true
            }
        }
    }

    onWallpaperChanged: { info.contentY = 0; if (!wallpaper) expanded = false }
    Connections {
        target: panel.audio
        function onPreviewChanged() {
            if (panel.audio.preview && player.mediaStatus === MediaPlayer.BufferedMedia && !player.hasAudio) {
                panel.audio.notice("No audio track in the saved file")
                panel.audio.stopPreview()
            }
        }
    }

    RowLayout {
        id: actions
        visible: !panel.loading && !panel.expanded
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        TextButton {
            Layout.preferredWidth: 100
            text: "Expand"
            fontFamily: panel.fontFamily
            onClicked: panel.expanded = true
        }
        Item { Layout.fillWidth: true }
        TextButton {
            Layout.preferredWidth: 160
            Layout.preferredHeight: 30
            text: "Open Steam page"
            fontFamily: panel.fontFamily
            active: true
            onClicked: panel.openPage()
        }
    }
}
