// Design: Slanted Banner (Floating Centered Parallelogram Ribbon)
//
// Features:
//  * Pure floating slanted parallelogram cards, zero heavy background strip,
//    zero text/badge clutter on the cards themselves.
//  * Continuous C1-smooth analytical parallelogram layout: the selected slice
//    is ALWAYS dead-center with mathematically exact parallel gaps.
//  * O(1) 19-slice virtualized pool + zero-FBO exact shear/inverse-shear Matrix4x4
//    so every wallpaper stays 100% upright inside its slanted parallelogram.
//  * One persistent zero-audio-latency LiveVideoPreview overlaid on the centered
//    slice for near-instant, stutter-free 4K live video playback.
//  * Keyboard: ↑/W reaches the top bar (search, favourite), ↓/S the bottom
//    bar (filters, target, shuffle, store), ←/→ / A/D moves inside a zone.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../components"
import "../common"

Item {
    id: view

    required property var controller
    readonly property string navMode: "horizontal"
    readonly property int navColumns: 1

    // Generous, bold proportions
    readonly property int bannerH: Math.max(380, Math.min(540, Math.round(height * 0.54)))
    readonly property int padV: 18
    readonly property int sliceH: bannerH - padV * 2
    readonly property real skew: 0.24
    readonly property int slant: Math.round(sliceH * skew)
    readonly property int baseW: 124
    readonly property int expandedW: Math.max(560, Math.min(760, Math.round(sliceH * 1.56)))
    readonly property int sliceGap: 12
    readonly property int sideInset: 14
    readonly property real scrollUnit: baseW + sliceGap

    readonly property int itemCount: view.controller.shown.length
    readonly property real rawFocusPos: itemCount > 1
                                        ? Math.max(0, Math.min(itemCount - 1, scrollTrack.contentX / scrollUnit))
                                        : 0
    readonly property int floorIdx: Math.floor(rawFocusPos)
    readonly property real frac: rawFocusPos - floorIdx
    readonly property real smoothFrac: frac * frac * (3.0 - 2.0 * frac)
    // Follows the selection once it pauses; full size stills load around it
    property int restIdx: 0
    Timer { id: restTimer; interval: 110; onTriggered: view.restIdx = view.centerIdx }
    onCenterIdxChanged: restTimer.restart()

    readonly property int centerIdx: itemCount > 0
                                     ? Math.max(0, Math.min(itemCount - 1, Math.round(rawFocusPos)))
                                     : -1

    property alias focusZone: bars.focusZone
    property bool initialized: false

    anchors.fill: parent

    // Exact analytical width of slice i at current rawFocusPos
    function sliceWidthFor(i) {
        if (i === floorIdx) return baseW + (expandedW - baseW) * (1.0 - smoothFrac)
        if (i === floorIdx + 1) return baseW + (expandedW - baseW) * smoothFrac
        return baseW
    }

    // Exact analytical screen X of slice i so the focused slice is ALWAYS dead-center
    function sliceXFor(i) {
        const cLeft = banner.width * 0.5 - (expandedW + slant) * 0.5
        const xU = cLeft - frac * scrollUnit
        if (i < floorIdx) return xU - (floorIdx - i) * scrollUnit
        if (i === floorIdx) return xU
        const wU = baseW + (expandedW - baseW) * (1.0 - smoothFrac)
        const xU1 = xU + wU + sliceGap
        if (i === floorIdx + 1) return xU1
        const wU1 = baseW + (expandedW - baseW) * smoothFrac
        return xU1 + wU1 + sliceGap + (i - floorIdx - 2) * scrollUnit
    }

    // Smooth 0..1 prominence weight (1 at dead center, 0 once >= 1 slice away)
    function focusWeightFor(i) {
        const t = Math.max(0, 1.0 - Math.abs(i - rawFocusPos))
        return t * t * (3.0 - 2.0 * t)
    }

    function revealIndex(idx, instantOrCenter) {
        if (idx < 0 || idx >= itemCount) return
        const targetX = idx * scrollUnit
        if (!initialized || instantOrCenter) {
            initialized = true
            stripScroll.jumpTo(targetX)
        } else {
            stripScroll.scrollTo(targetX)
        }
    }

    function handleKey(event) { return bars.handleKey(event) }
    function focusSearch() { bars.focusSearch() }

    Connections {
        target: view.controller
        function onRevealSelectedRequested(idx, center) { view.revealIndex(idx, center) }
    }

    Component.onCompleted: {
        if (view.controller.selectedIndex >= 0) {
            revealIndex(view.controller.selectedIndex, true)
        }
    }

    // Open/close & apply animation drivers
    readonly property real openP: view.controller.openProgress
    readonly property real applyPartP: view.controller.applying ? view.controller.applyPart : 0.0
    readonly property real chromeAlpha: view.controller.applying
                                        ? Math.max(0, 1.0 - view.controller.applyPart * 1.55)
                                        : openP

    // Scrim
    Rectangle {
        anchors.fill: parent
        color: "#4a050508"
        opacity: view.chromeAlpha
        MouseArea { anchors.fill: parent; enabled: !view.controller.applying; onClicked: view.controller.close() }
    }

    // Ribbon
    Item {
        id: banner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -14
        height: view.bannerH
        clip: false
        opacity: view.chromeAlpha
        transform: Scale {
            origin.x: banner.width * 0.5
            origin.y: banner.height * 0.5
            xScale: 1.0
            yScale: 0.88 + 0.12 * view.openP
        }

        // Hidden Flickable track driven by 120fps kinetic SmoothScroller
        Flickable {
            id: scrollTrack
            anchors.fill: parent
            contentWidth: width + Math.max(0, view.itemCount - 1) * view.scrollUnit
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            onContentXChanged: {
                if (view.itemCount <= 0) return
                if (stripScroll.scrolling && !stripScroll.easingToTarget) {
                    view.focusZone = "banner"
                    view.controller.selectIndexSilent(view.centerIdx)
                }
            }
        }

        // O(1) virtualized 19-slice parallelogram pool (covers full ultrawide + 4K)
        Item {
            id: sliceStage
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: view.padV
            height: view.sliceH

            Repeater {
                model: 19

                Item {
                    id: slot
                    required property int index
                    // A tile keeps its wallpaper while it is in reach, so
                    // scrolling never reloads the images that stay visible
                    readonly property int wallIdx: {
                        const first = view.centerIdx - 9
                        return first + (((index - first) % 19) + 19) % 19
                    }
                    readonly property int relOffset: wallIdx - view.centerIdx
                    readonly property bool valid: wallIdx >= 0 && wallIdx < view.itemCount
                    readonly property var wall: valid ? view.controller.shown[wallIdx] : null
                    readonly property real weight: valid ? view.focusWeightFor(wallIdx) : 0
                    readonly property bool isCenter: valid && wallIdx === view.centerIdx
                    readonly property bool hovered: sliceMouse.containsMouse
                    readonly property real insetY: (1.0 - weight) * view.sideInset - (hovered && !isCenter ? 4 : 0)
                    readonly property real cardW: valid ? view.sliceWidthFor(wallIdx) : view.baseW
                    readonly property real cardH: Math.max(100, view.sliceH - Math.max(0, insetY) * 2)
                    readonly property real localSlant: cardH * view.skew
                    readonly property real screenX: valid ? view.sliceXFor(wallIdx) : -2000
                    readonly property real partDrift: view.controller.applying
                                                      ? (relOffset < 0 ? -1 : (relOffset > 0 ? 1 : 0))
                                                        * (80 + Math.abs(relOffset) * 26)
                                                        * view.applyPartP
                                                      : 0

                    visible: valid && (screenX + partDrift + cardW + localSlant > -40) && (screenX + partDrift < banner.width + 40)
                    x: screenX + partDrift
                    y: Math.max(0, insetY)
                    width: cardW + localSlant
                    height: cardH
                    scale: view.controller.applying
                           ? (isCenter ? (1.0 + 0.03 * view.applyPartP) : (1.0 - 0.05 * view.applyPartP))
                           : 1.0
                    z: isCenter ? 15 : (hovered ? 8 : 2)

                    // Subtle slanted drop shadow behind floating card
                    Shape {
                        anchors.fill: parent
                        anchors.topMargin: 8
                        anchors.bottomMargin: -8
                        preferredRendererType: Shape.CurveRenderer
                        opacity: 0.35 + slot.weight * 0.25
                        ShapePath {
                            fillColor: "#88000000"
                            strokeColor: "transparent"
                            startX: slot.localSlant; startY: 0
                            PathLine { x: slot.cardW + slot.localSlant; y: 0 }
                            PathLine { x: slot.cardW; y: slot.cardH }
                            PathLine { x: 0; y: slot.cardH }
                            PathLine { x: slot.localSlant; y: 0 }
                        }
                    }

                    // Parallelogram clip
                    Item {
                        width: slot.cardW
                        height: slot.cardH
                        clip: true

                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(
                                1, -view.skew, 0, slot.localSlant,
                                0,  1,         0, 0,
                                0,  0,         1, 0,
                                0,  0,         0, 1
                            )
                        }

                        // Exact inverse shear -> 100% upright artwork
                        Item {
                            x: 0; y: 0
                            width: slot.cardW + slot.localSlant
                            height: slot.cardH

                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(
                                    1, view.skew, 0, -slot.localSlant,
                                    0, 1,         0, 0,
                                    0, 0,         1, 0,
                                    0, 0,         0, 1
                                )
                            }

                            Item {
                                width: view.expandedW + view.slant
                                height: view.sliceH
                                anchors.centerIn: parent
                                scale: 1.0 + slot.weight * 0.025 + (slot.hovered && !slot.isCenter ? 0.015 : 0)
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                Rectangle { anchors.fill: parent; color: "#121217" }

                                WallImage {
                                    anchors.fill: parent
                                    wall: slot.wall
                                    sharp: Math.abs(slot.wallIdx - view.restIdx) <= 3
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "#050508"
                                opacity: Math.max(0, (1.0 - slot.weight) * (slot.hovered ? 0.14 : 0.42))
                            }
                        }

                        MouseArea {
                            id: sliceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                view.focusZone = "banner"
                                if (slot.isCenter && Math.abs(view.rawFocusPos - slot.wallIdx) < 0.15) {
                                    view.controller.apply(slot.wall.path)
                                } else {
                                    view.controller.selectIndex(slot.wallIdx, false)
                                }
                            }
                            onDoubleClicked: {
                                if (slot.wall) view.controller.apply(slot.wall.path)
                            }
                        }
                    }

                    // Border
                    Shape {
                        visible: !(slot.isCenter && centerMediaSlot.visible)
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: slot.isCenter
                                         ? (view.focusZone === "banner" ? "#ffffff" : "#88ffffff")
                                         : (slot.hovered ? "#88ffffff" : "#34ffffff")
                            strokeWidth: slot.isCenter ? 2.0 : 1.0
                            joinStyle: ShapePath.BevelJoin
                            startX: slot.localSlant + 0.5; startY: 0.5
                            PathLine { x: slot.cardW + slot.localSlant - 0.5; y: 0.5 }
                            PathLine { x: slot.cardW - 0.5; y: slot.cardH - 0.5 }
                            PathLine { x: 0.5; y: slot.cardH - 0.5 }
                            PathLine { x: slot.localSlant + 0.5; y: 0.5 }
                        }
                    }

                    // Star on favourited side tiles
                    Item {
                        id: sideFavChip
                        visible: Boolean(slot.wall && slot.wall.favorite && !(slot.isCenter && centerMediaSlot.visible))
                        readonly property int chipH: 22
                        width: 26
                        height: chipH
                        x: slot.cardW + slot.localSlant - width - 10
                        y: 10
                        z: 4

                        Plate {
                            anchors.fill: parent
                            fill: "#d809090d"
                            stroke: "transparent"
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "★"
                            color: "#fafafa"
                            font.family: view.controller.fontSans
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }

        // Clean empty state when filter / search / Private folder has 0 items
        Rectangle {
            visible: view.controller.loaded && view.itemCount === 0
            anchors.centerIn: parent
            height: 48
            width: emptyLbl.implicitWidth + 40
            radius: 4
            color: "#d80a0a0f"
            border.width: 1
            border.color: "#2affffff"
            z: 20

            Text {
                id: emptyLbl
                anchors.centerIn: parent
                text: view.controller.searchQuery.length > 0
                      ? "No matching wallpapers"
                      : (view.controller.filter === "fav" ? "No favourites yet. Press F on any wallpaper" : "No wallpapers")
                color: "#a1a1aa"
                font.family: view.controller.fontSans
                font.pixelSize: 15
                font.weight: Font.Medium
            }
        }

        // Kinetic scrolling; snaps to the nearest tile when it stops
        SmoothScroller {
            id: stripScroll
            flickable: scrollTrack
            orientation: Qt.Horizontal
            friction: 4.5
            wheelStep: 132
            touchpadScale: 0.85

            onGlideFinished: {
                if (view.itemCount > 0) {
                    const snapIdx = view.centerIdx
                    view.controller.selectIndexSilent(snapIdx)
                    stripScroll.scrollTo(snapIdx * view.scrollUnit)
                }
            }
        }
    }

    SwitcherBars {
        id: bars
        anchors.fill: parent
        z: 15
        controller: view.controller
        alpha: view.chromeAlpha
        topY: banner.y - 16 - 34
        bottomY: banner.y + banner.height + 16
        current: view.centerIdx
        count: view.itemCount
        position: view.itemCount > 1 ? view.rawFocusPos / (view.itemCount - 1) : 0
        onStep: delta => view.controller.moveLinear(delta)
    }

    // Live preview of the selected tile (its MediaPlayer is handed to the apply animation)
    Item {
        id: centerMediaSlot
        readonly property bool isApplying: view.controller.applying
        readonly property int idx: view.centerIdx
        readonly property bool valid: idx >= 0 && idx < view.itemCount
        readonly property real weight: valid ? view.focusWeightFor(idx) : 0
        readonly property real insetY: (1.0 - weight) * view.sideInset

        readonly property real curX: valid ? view.sliceXFor(idx) : -2000
        readonly property real curY: banner.y + view.padV + Math.max(0, insetY)
        readonly property real curW: valid ? view.sliceWidthFor(idx) : view.expandedW
        readonly property real curH: Math.max(100, view.sliceH - Math.max(0, insetY) * 2)
        readonly property real curSkew: view.skew
        readonly property real curSlant: curH * curSkew

        visible: valid && weight > 0.35 && view.chromeAlpha > 0.01
        opacity: view.chromeAlpha * Math.max(0, Math.min(1, (weight - 0.35) / 0.45))
        x: curX
        y: curY
        width: curW + curSlant
        height: curH
        z: 18

        transform: Scale {
            origin.x: centerMediaSlot.width * 0.5
            origin.y: (banner.y + banner.height * 0.5) - centerMediaSlot.y
            xScale: centerMediaSlot.isApplying ? (1.0 + 0.03 * view.applyPartP) : 1.0
            yScale: centerMediaSlot.isApplying ? (1.0 + 0.03 * view.applyPartP) : (0.88 + 0.12 * view.openP)
        }

        Item {
            width: centerMediaSlot.curW
            height: centerMediaSlot.curH
            clip: true

            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(
                    1, -centerMediaSlot.curSkew, 0, centerMediaSlot.curSlant,
                    0,  1,                       0, 0,
                    0,  0,                       1, 0,
                    0,  0,                       0, 1
                )
            }

            Item {
                x: 0; y: 0
                width: centerMediaSlot.curW + centerMediaSlot.curSlant
                height: centerMediaSlot.curH

                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(
                        1, centerMediaSlot.curSkew, 0, -centerMediaSlot.curSlant,
                        0, 1,                       0, 0,
                        0, 0,                       1, 0,
                        0, 0,                       0, 1
                    )
                }

                LiveVideoPreview {
                    id: heroLive
                    width: view.expandedW + view.slant
                    height: view.sliceH
                    anchors.centerIn: parent
                    scale: 1.0 + centerMediaSlot.weight * 0.025
                    externalPlayer: view.controller.sharedPlayer
                    wall: (view.controller.applying && view.controller.appliedWall)
                          ? view.controller.appliedWall
                          : view.controller.selectedWall
                    active: view.controller.applying || Math.abs(stripScroll.currentVelocity) < 850
                    closing: view.controller.closing
                    debounceMs: view.controller.applying ? 0 : 140
                    highResWidth: Math.max(1920, view.width)
                    placeholderColor: "transparent"
                    Component.onCompleted: view.controller.cardVideoSink = videoOutputItem
                }
            }
        }

        // Outline
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "transparent"
                strokeColor: view.focusZone === "banner" ? "#ffffff" : "#88ffffff"
                strokeWidth: view.focusZone === "banner" ? 2.0 : 1.5
                joinStyle: ShapePath.BevelJoin
                startX: centerMediaSlot.curSlant + 0.5; startY: 0.5
                PathLine { x: centerMediaSlot.curW + centerMediaSlot.curSlant - 0.5; y: 0.5 }
                PathLine { x: centerMediaSlot.curW - 0.5; y: centerMediaSlot.curH - 0.5 }
                PathLine { x: 0.5; y: centerMediaSlot.curH - 0.5 }
                PathLine { x: centerMediaSlot.curSlant + 0.5; y: 0.5 }
            }
        }

        // Star on the selected tile when it is a favourite (click or press F)
        Item {
            id: centerFavChip
            readonly property var curWall: view.controller.selectedWall
            readonly property bool isFav: Boolean(curWall && curWall.favorite)
            visible: isFav && !view.controller.applying
            readonly property int chipH: 26
            width: 32
            height: chipH
            x: centerMediaSlot.curW + centerMediaSlot.curSlant - width - 14
            y: 12
            z: 6

            Plate {
                anchors.fill: parent
                fill: centerFavMouse.containsMouse ? "#f02a2a2e" : "#dd09090d"
                stroke: "transparent"
            }

            Text {
                anchors.centerIn: parent
                text: "★"
                color: "#fafafa"
                font.family: view.controller.fontSans
                font.pixelSize: 14
            }

            MouseArea {
                id: centerFavMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.controller.toggleSelectedFavorite()
            }
        }
    }
}
