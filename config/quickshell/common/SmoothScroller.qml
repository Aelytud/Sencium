// Silky 120fps kinetic / inertial scroller for QtQuick Flickables.
// Emits glideFinished() when momentum naturally settles (used by centered
// carousels like SlantedBanner for magnetic snap-to-center).
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: scroller

    required property Flickable flickable
    property int orientation: Qt.Vertical
    property real friction: 4.8         // exponential decay rate (1/s)
    property real wheelStep: 95         // pixels per discrete mouse wheel notch
    property real touchpadScale: 0.9    // multiplier for touchpad pixel deltas
    property real maxVelocity: 5200     // px/s clamp

    readonly property bool gliding: frameAnim.running
    readonly property bool scrolling: frameAnim.running || touchpadActive
    readonly property real currentVelocity: velocity

    property real velocity: 0
    property real targetPos: 0
    property bool easingToTarget: false
    property double lastEventMs: 0
    property real emaVelocity: 0
    property bool touchpadActive: false
    property bool sawMomentum: false

    signal glideFinished()

    anchors.fill: parent

    function isHorizontal() {
        return orientation === Qt.Horizontal
    }

    function minPos() {
        if (!flickable) return 0
        return isHorizontal() ? flickable.originX : flickable.originY
    }

    function maxPos() {
        if (!flickable) return 0
        if (isHorizontal()) {
            return Math.max(flickable.originX, flickable.originX + flickable.contentWidth - flickable.width)
        }
        return Math.max(flickable.originY, flickable.originY + flickable.contentHeight - flickable.height)
    }

    function currentPos() {
        if (!flickable) return 0
        return isHorizontal() ? flickable.contentX : flickable.contentY
    }

    function setPos(p) {
        if (!flickable) return 0
        const clamped = Math.max(minPos(), Math.min(maxPos(), p))
        if (isHorizontal()) flickable.contentX = clamped
        else flickable.contentY = clamped
        return clamped
    }

    function stop() {
        velocity = 0
        emaVelocity = 0
        easingToTarget = false
        touchpadActive = false
        frameAnim.running = false
        touchpadWatchdog.stop()
    }

    function jumpTo(pos) {
        if (!flickable) return
        stop()
        setPos(pos)
    }

    function scrollTo(pos) {
        if (!flickable) return
        const clamped = Math.max(minPos(), Math.min(maxPos(), pos))
        velocity = 0
        emaVelocity = 0
        touchpadActive = false
        touchpadWatchdog.stop()
        if (Math.abs(clamped - currentPos()) < 0.75) {
            setPos(clamped)
            easingToTarget = false
            frameAnim.running = false
            return
        }
        targetPos = clamped
        easingToTarget = true
        frameAnim.running = true
    }

    function launchTouchpadGlide() {
        touchpadActive = false
        touchpadWatchdog.stop()
        if (sawMomentum) {
            emaVelocity = 0
            glideFinished()
            return
        }
        const now = Date.now()
        if ((now - lastEventMs) < 110 && Math.abs(emaVelocity) > 50) {
            velocity = Math.max(-maxVelocity, Math.min(maxVelocity, emaVelocity))
            easingToTarget = false
            frameAnim.running = true
        } else {
            velocity = 0
            glideFinished()
        }
        emaVelocity = 0
    }

    // Safety net if Wayland compositor omits ScrollEnd after finger lift.
    Timer {
        id: touchpadWatchdog
        interval: 60
        repeat: false
        onTriggered: scroller.launchTouchpadGlide()
    }

    FrameAnimation {
        id: frameAnim
        running: false

        onTriggered: {
            if (!scroller.flickable) {
                running = false
                return
            }
            const dt = Math.min(0.05, Math.max(0.001, frameTime))

            if (scroller.easingToTarget) {
                const cur = scroller.currentPos()
                const diff = scroller.targetPos - cur
                if (Math.abs(diff) < 0.5) {
                    scroller.setPos(scroller.targetPos)
                    scroller.easingToTarget = false
                    running = false
                } else {
                    const factor = 1.0 - Math.exp(-15.5 * dt)
                    scroller.setPos(cur + diff * factor)
                }
                return
            }

            const cur = scroller.currentPos()
            const lo = scroller.minPos()
            const hi = scroller.maxPos()
            const next = cur + scroller.velocity * dt

            if (next <= lo && scroller.velocity < 0) {
                scroller.setPos(lo)
                scroller.velocity = 0
                running = false
                scroller.glideFinished()
                return
            }
            if (next >= hi && scroller.velocity > 0) {
                scroller.setPos(hi)
                scroller.velocity = 0
                running = false
                scroller.glideFinished()
                return
            }

            scroller.setPos(next)
            scroller.velocity *= Math.exp(-scroller.friction * dt)

            if (Math.abs(scroller.velocity) < 14) {
                scroller.velocity = 0
                running = false
                scroller.glideFinished()
            }
        }
    }

    WheelHandler {
        id: wheel
        target: null
        blocking: true
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        onWheel: event => {
            if (!scroller.flickable) return
            event.accepted = true

            const pxX = event.pixelDelta.x
            const pxY = event.pixelDelta.y
            const angX = event.angleDelta.x
            const angY = event.angleDelta.y

            let px = 0
            let ang = 0
            if (scroller.isHorizontal()) {
                px = Math.abs(pxX) >= Math.abs(pxY) ? pxX : pxY
                ang = Math.abs(angX) >= Math.abs(angY) ? angX : angY
            } else {
                px = pxY
                ang = angY
            }

            const phase = event.phase
            const isTouchpad = (phase !== Qt.NoScrollPhase) || (px !== 0)
            const now = Date.now()

            if (isTouchpad) {
                if (phase === Qt.ScrollBegin) {
                    scroller.velocity = 0
                    scroller.easingToTarget = false
                    frameAnim.running = false
                    scroller.touchpadActive = true
                    scroller.sawMomentum = false
                    scroller.emaVelocity = 0
                    scroller.lastEventMs = now
                    touchpadWatchdog.restart()
                    return
                }

                if (phase === Qt.ScrollEnd) {
                    scroller.launchTouchpadGlide()
                    return
                }

                const delta = (px !== 0 ? -px : (-ang / 120.0) * scroller.wheelStep) * scroller.touchpadScale

                if (phase === Qt.ScrollMomentum) {
                    scroller.sawMomentum = true
                    scroller.easingToTarget = false
                    scroller.velocity = 0
                    frameAnim.running = false
                    touchpadWatchdog.restart()
                    scroller.setPos(scroller.currentPos() + delta)
                    return
                }

                scroller.easingToTarget = false
                scroller.velocity = 0
                frameAnim.running = false
                scroller.setPos(scroller.currentPos() + delta)

                const elapsed = now - scroller.lastEventMs
                if (scroller.lastEventMs > 0 && elapsed > 0 && elapsed < 120) {
                    const dt = Math.max(0.004, elapsed / 1000.0)
                    const instVel = delta / dt
                    scroller.emaVelocity = scroller.emaVelocity === 0
                        ? instVel
                        : (scroller.emaVelocity * 0.42 + instVel * 0.58)
                } else {
                    scroller.emaVelocity = delta / 0.016
                }
                scroller.lastEventMs = now
                scroller.touchpadActive = true
                touchpadWatchdog.restart()
                return
            }

            if (ang === 0) return
            const step = (-ang / 120.0) * scroller.wheelStep
            scroller.easingToTarget = false
            scroller.touchpadActive = false
            touchpadWatchdog.stop()

            if ((scroller.velocity > 0 && step < 0) || (scroller.velocity < 0 && step > 0)) {
                scroller.velocity = 0
            }
            const nextVel = scroller.velocity + step * scroller.friction
            scroller.velocity = Math.max(-scroller.maxVelocity, Math.min(scroller.maxVelocity, nextVel))
            frameAnim.running = true
        }
    }
}
