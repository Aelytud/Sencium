// Design: Fan
//
// Wallpapers are wedges around a hub in the lower left corner, separated by
// hairlines. The selected one is wide open and shows its wallpaper exactly
// where it would sit on the desktop, so applying only has to open the wedge
// the rest of the way (shaders/fan.frag). The list wraps around.
//
// Keys and bars come from SwitcherBars and match the slanted design.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../components"
import "../common"
import "FanMath.js" as FanMath

Item {
    id: view

    required property var controller
    readonly property int count: controller.shown.length
    readonly property vector2d pivot: FanMath.pivot(width, height)
    readonly property real pivotX: width * pivot.x
    readonly property real pivotY: height * pivot.y

    readonly property real openP: controller.openProgress
    // Bright early, so that the unfolding can be seen
    readonly property real shownP: { const t = Math.min(1, openP * 2.4); return t * (2 - t) }
    readonly property real chromeAlpha: controller.applying ? Math.max(0, 1.0 - controller.applyPart * 1.55) : shownP

    // Position in wedges. Unbounded: `target` keeps counting past the ends so
    // the fan always turns the short way round.
    property int target: 0
    property real pos: 0
    readonly property int centre: Math.round(pos)
    property bool initialized: false

    // A critically damped spring: every step keeps the current speed, so
    // holding a key or spinning the wheel is one continuous turn. It follows
    // `aim`, which glides to the target, so a turn also starts softly.
    property real velocity: 0
    property real aim: 0
    // Speed for the light on the moving edges, -1..1
    readonly property real sweep: { const v = velocity / 7; return v / Math.sqrt(1 + v * v) }
    FrameAnimation {
        id: turn
        readonly property real stiffness: 15
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            view.aim += (view.target - view.aim) * (1 - Math.exp(-28 * dt))
            const x = view.pos - view.aim
            const c = view.velocity + stiffness * x
            const decay = Math.exp(-stiffness * dt)
            const next = (x + c * dt) * decay
            view.velocity = (view.velocity - stiffness * c * dt) * decay
            if (Math.abs(next) + Math.abs(view.target - view.aim) < 0.0004 && Math.abs(view.velocity) < 0.01) {
                view.velocity = 0
                view.pos = view.target
                stop()
            } else {
                view.pos = view.aim + next
            }
        }
    }

    // The next image or video loads as soon as the last one has faded out
    // (`detail` below), so a video already moves when its wedge opens. While
    // the target keeps changing nothing is loaded.
    readonly property bool settled: controller.applying || Math.abs(target - pos) < 0.06
                                    || (!spinning.running && Math.abs(pos - previewAt) >= 0.4)
    Timer { id: spinning; interval: 80 }
    property int previewAt: 0
    property var previewWall: null
    property real previewFade: 0
    NumberAnimation on previewFade {
        id: fadeIn
        running: false
        from: 0
        to: 1
        duration: 160
        easing.type: Easing.InOutSine
    }
    function syncPreview() {
        if (!settled) return
        const wall = controller.applying && controller.appliedWall ? controller.appliedWall
                                                                   : (controller.shown[wrap(target)] || null)
        const changed = wall?.path !== previewWall?.path
        previewAt = target
        previewWall = wall
        if (changed) fadeIn.restart()
    }
    onSettledChanged: Qt.callLater(syncPreview)
    onTargetChanged: { spinning.restart(); Qt.callLater(syncPreview); restTimer.restart() }

    // Follows the target once it pauses; full size stills load around it
    property int restAt: 0
    Timer { id: restTimer; interval: 110; onTriggered: view.restAt = view.target }
    Connections {
        target: view.controller
        function onShownChanged() { Qt.callLater(view.syncPreview) }
        function onAppliedWallChanged() { Qt.callLater(view.syncPreview) }
    }

    function wrap(i) { return count > 0 ? ((i % count) + count) % count : -1 }

    function turnTo(next, instant) {
        target = next
        if (instant || !initialized) {
            turn.stop()
            initialized = true
            velocity = 0
            aim = next
            pos = next
        } else {
            turn.start()
        }
    }

    function step(delta) {
        if (count < 2) return
        turnTo(target + delta, false)
        controller.selectIndexSilent(wrap(target))
    }

    function revealIndex(idx, instant) {
        if (idx < 0 || idx >= count) return
        let delta = idx - wrap(target)
        if (delta > count / 2) delta -= count
        else if (delta < -count / 2) delta += count
        if (instant) turnTo(idx, true)
        else turnTo(target + delta, false)
    }

    function handleKey(event) { return bars.handleKey(event) }
    function focusSearch() { bars.focusSearch() }

    // Which wedge is under a point; null over the hub
    function wedgeAt(x, y) {
        if (count === 0) return null
        const dx = x - pivotX, dy = y - pivotY
        if (dx * dx + dy * dy < hub.width * hub.width / 4) return null
        let a = Math.atan2(dy, dx) - FanMath.middle
        a -= Math.round(a / (2 * Math.PI)) * 2 * Math.PI
        for (let k = centre - 15; k <= centre + 15; k++) {
            if (a >= FanMath.offset(k - 0.5 - pos, count) && a < FanMath.offset(k + 0.5 - pos, count)) return k
        }
        return null
    }

    Connections {
        target: view.controller
        function onRevealSelectedRequested(idx, center) { view.revealIndex(idx, center) }
    }
    Component.onCompleted: if (controller.selectedIndex >= 0) revealIndex(controller.selectedIndex, true)

    Rectangle {
        anchors.fill: parent
        color: "#b0050508"
        opacity: view.chromeAlpha
    }

    // Selected wallpaper at screen size: thumbnail, then full image or video
    LiveVideoPreview {
        id: preview
        anchors.fill: parent
        externalPlayer: view.controller.sharedPlayer
        wall: view.previewWall
        closing: view.controller.closing
        debounceMs: view.controller.sound.preview && !view.controller.applying ? 125 : 0
        mixMs: 160
        highResWidth: Math.max(1920, view.width)
        Component.onCompleted: view.controller.cardVideoSink = videoOutputItem
    }
    ShaderEffectSource {
        id: previewTexture
        sourceItem: preview
        hideSource: true
        visible: false
    }

    Item {
        anchors.fill: parent
        opacity: view.chromeAlpha

        Repeater {
            model: 31

            Item {
                id: slot
                required property int index
                // A slot keeps its wedge until that leaves the pool, so turning
                // never reloads the images that stay visible
                readonly property int k: {
                    const first = view.centre - 15
                    return first + (((index - first) % 31) + 31) % 31
                }
                readonly property var wall: view.count > 0 ? view.controller.shown[view.wrap(k)] : null
                readonly property real rel: k - view.pos
                readonly property bool isCentre: k === view.centre
                readonly property real weight: {
                    const t = Math.max(0, 1 - Math.abs(rel))
                    return t * t * (3 - 2 * t)
                }
                // Short lists repeat inside the pool; past half a turn a copy is not drawn
                readonly property real half: Math.max(0.5, view.count / 2)
                readonly property real a0: FanMath.unfold(Math.max(-half, Math.min(half, rel - 0.5)), view.count, view.openP)
                readonly property real a1: FanMath.unfold(Math.max(-half, Math.min(half, rel + 0.5)), view.count, view.openP)
                readonly property var box: wall ? FanMath.bounds(view.pivotX, view.pivotY, a0, a1, view.width, view.height) : null
                // How much of the full preview shows over the thumbnail
                readonly property real detail: {
                    if (!isCentre || !wall || wall.path !== view.previewWall?.path) return 0
                    const t = Math.max(0, Math.min(1, (1 - Math.abs(rel) - 0.6) / 0.3))
                    return view.previewFade * t * t * (3 - 2 * t)
                }
                property real hover: k === pointer.wedge ? 1 : 0
                Behavior on hover { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                visible: box !== null

                // Same settings as in WallImage: one cached image each
                FadeImage {
                    id: thumb
                    visible: false
                    source: slot.wall?.thumb ? "file://" + slot.wall.thumb : ""
                    sourceSize.width: 520
                }
                FadeImage {
                    id: poster
                    visible: false
                    source: Math.abs(slot.k - view.restAt) <= 2 && slot.wall?.poster ? "file://" + slot.wall.poster : ""
                }

                ShaderEffect {
                    x: slot.box ? slot.box.x : 0
                    y: slot.box ? slot.box.y : 0
                    width: slot.box ? slot.box.width : 0
                    height: slot.box ? slot.box.height : 0
                    visible: thumb.status === Image.Ready
                    opacity: thumb.shown

                    property variant source: thumb
                    property variant posterSource: poster.status === Image.Ready ? poster : thumb
                    property real posterMix: poster.shown
                    property variant detailSource: previewTexture
                    property real detail: slot.detail
                    property vector2d size: Qt.vector2d(width, height)
                    property vector2d pivot: Qt.vector2d(view.pivotX - x, view.pivotY - y)
                    property real fromAngle: slot.a0
                    property real toAngle: slot.a1
                    property real light: Math.max(0.5 + 0.3 * slot.hover, 0.5 + 0.5 * slot.weight)
                    property real lineWidth: 0.5 + slot.weight
                    // Each wedge lies under the one nearer to the selected
                    property vector2d shade: Qt.vector2d(Math.max(0, Math.min(1, slot.rel)), Math.max(0, Math.min(1, -slot.rel)))
                    property real glow: slot.weight
                    property real sweep: view.sweep
                    property real lineAlpha: bars.focusZone === "banner" ? 0.4 + 0.6 * slot.weight : 0.4
                    // Every image stays where it would sit on the desktop; only
                    // the wedge edges move over it while the fan turns
                    property vector4d detailRect: Qt.vector4d(-x, -y, view.width, view.height)
                    // The thumbnail sits exactly under the preview
                    property vector4d imageRect: {
                        const a = Math.max(0.01, thumb.implicitWidth / Math.max(1, thumb.implicitHeight))
                        const iw = Math.max(view.width, view.height * a), ih = iw / a
                        return Qt.vector4d((view.width - iw) / 2 - x, (view.height - ih) / 2 - y, iw, ih)
                    }

                    fragmentShader: Qt.resolvedUrl("../shaders/wedge.frag.qsb")
                }
            }
        }

        // Hub
        Rectangle {
            id: hub
            x: view.pivotX - width / 2
            y: view.pivotY - height / 2
            width: 84
            height: 84
            radius: 42
            color: "#0a0a0e"
            border.width: 1
            border.color: "#80ffffff"
            scale: view.shownP

            // Goes round once per list and turns with the fan
            Shape {
                anchors.fill: parent
                visible: view.count > 1
                preferredRendererType: Shape.CurveRenderer
                rotation: view.count > 0 ? (view.pos % view.count) * 360 / view.count : 0
                ShapePath {
                    strokeColor: "#ffffff"
                    strokeWidth: 3
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        readonly property real part: Math.max(16, 360 / Math.max(1, view.count)) + 30 * Math.abs(view.sweep)
                        centerX: 42; centerY: 42
                        radiusX: 40.5; radiusY: 40.5
                        startAngle: -90 - part / 2
                        sweepAngle: part
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                // The number rolls along with the turn
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 60
                    height: 32
                    clip: true
                    Repeater {
                        model: view.count > 0 ? 2 : 0
                        Text {
                            required property int index
                            readonly property int at: Math.floor(view.pos) + index
                            readonly property real away: at - view.pos
                            width: parent.width
                            height: parent.height
                            y: away * height
                            opacity: 1 - Math.abs(away)
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: String(view.wrap(at) + 1).padStart(2, "0")
                            color: "#ffffff"
                            font.family: view.controller.fontSans
                            font.pixelSize: 26
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: view.count > 0
                    text: view.count
                    color: "#8a8a96"
                    font.family: view.controller.fontMono
                    font.pixelSize: 11
                }
            }
        }

        Text {
            visible: view.controller.loaded && view.count === 0
            anchors.centerIn: parent
            text: view.controller.searchQuery.length > 0 ? "No matching wallpapers" : "No wallpapers"
            color: "#a1a1aa"
            font.family: view.controller.fontSans
            font.pixelSize: 15
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: !view.controller.applying
        hoverEnabled: true
        cursorShape: wedge !== null ? Qt.PointingHandCursor : Qt.ArrowCursor
        readonly property var wedge: containsMouse ? view.wedgeAt(mouseX, mouseY) : null
        property real wheelRest: 0

        onClicked: mouse => {
            const k = view.wedgeAt(mouse.x, mouse.y)
            bars.focusZone = "banner"
            if (k === null) { view.controller.close(); return }
            if (k === view.target && Math.abs(view.pos - k) < 0.15) view.controller.apply(view.controller.shown[view.wrap(k)].path)
            else view.step(k - view.target)
        }
        onWheel: wheel => {
            wheelRest += Math.abs(wheel.angleDelta.y) >= Math.abs(wheel.angleDelta.x) ? wheel.angleDelta.y : wheel.angleDelta.x
            const n = Math.trunc(wheelRest / 120)
            if (n === 0) return
            wheelRest -= n * 120
            bars.focusZone = "banner"
            view.step(-n)
        }
    }

    SwitcherBars {
        id: bars
        anchors.fill: parent
        controller: view.controller
        alpha: view.chromeAlpha
        topY: 28
        bottomY: height - 28 - 34 - 12
        current: view.wrap(view.centre)
        count: view.count
        position: view.count > 1 ? current / (view.count - 1) : 0
        onStep: delta => view.step(delta)
    }
}
