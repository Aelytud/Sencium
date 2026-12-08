// Design: Slanted Banner (Floating Centered Parallelogram Ribbon)
//
// Features:
//  * Pure floating slanted parallelogram cards — zero heavy background strip,
//    zero text/badge clutter on the cards themselves.
//  * Continuous C1-smooth analytical parallelogram layout: the selected slice
//    is ALWAYS dead-center with mathematically exact parallel gaps.
//  * O(1) 19-slice virtualized pool + zero-FBO exact shear/inverse-shear Matrix4x4
//    so every wallpaper stays 100% upright inside its slanted parallelogram.
//  * One persistent zero-audio-latency LiveVideoPreview overlaid on the centered
//    slice for near-instant, stutter-free 4K live video playback.
//  * 2-zone spatial keyboard navigation: ↓/S focuses the bottom control bar,
//    ↑/W returns to the cards, ←/→ / A/D navigates within each zone.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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
    readonly property int centerIdx: itemCount > 0
                                     ? Math.max(0, Math.min(itemCount - 1, Math.round(rawFocusPos)))
                                     : -1

    // 2-zone spatial keyboard focus: "banner" | "bottom"
    property string focusZone: "banner"
    property int barFocusIdx: 0      // 0:All 1:Live 2:Static 3:Favs 4:Target 5:Shuffle 6:Store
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

    function activateBarItem(idx) {
        switch (idx) {
        case 0: view.controller.setFilter("all"); break
        case 1: view.controller.setFilter("live"); break
        case 2: view.controller.setFilter("static"); break
        case 3: view.controller.setFilter("fav"); break
        case 4: view.controller.cycleTarget(); break
        case 5:
            view.focusZone = "banner"
            view.controller.pickRandom()
            break
        case 6:
            view.controller.openWorkshop()
            break
        }
    }

    // Spatial 2-zone keyboard handler (↓ / S focuses bottom bar, ↑ / W returns to banner)
    function handleKey(event) {
        const k = event.key
        const isUp = (k === Qt.Key_Up || k === Qt.Key_W)
        const isDown = (k === Qt.Key_Down || k === Qt.Key_S)
        const isLeft = (k === Qt.Key_Left || k === Qt.Key_A)
        const isRight = (k === Qt.Key_Right || k === Qt.Key_D)
        const isAct = (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_E || k === Qt.Key_Space)

        if (focusZone === "banner") {
            if (isDown) {
                const f = view.controller.filter
                barFocusIdx = (f === "live") ? 1 : (f === "static" ? 2 : (f === "fav" ? 3 : 0))
                focusZone = "bottom"
                return true
            }
            if (isUp) return true
            if (isLeft) {
                view.controller.moveLinear(-1)
                return true
            }
            if (isRight) {
                view.controller.moveLinear(1)
                return true
            }
            return false
        }

        if (focusZone === "bottom") {
            if (isUp) {
                focusZone = "banner"
                return true
            }
            if (isDown) return true
            if (isLeft || isRight) {
                const step = isLeft ? -1 : 1
                barFocusIdx = (barFocusIdx + 7 + step) % 7
                // Instant filter switch on Left/Right — no Enter needed!
                if (barFocusIdx === 0) view.controller.setFilter("all")
                else if (barFocusIdx === 1) view.controller.setFilter("live")
                else if (barFocusIdx === 2) view.controller.setFilter("static")
                else if (barFocusIdx === 3) view.controller.setFilter("fav")
                return true
            }
            if (isAct) {
                if (barFocusIdx <= 3) focusZone = "banner"
                else activateBarItem(barFocusIdx)
                return true
            }
            if (k === Qt.Key_Escape) {
                focusZone = "banner"
                return true
            }
            return false
        }

        return false
    }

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

    // Light atmospheric scrim so floating slanted cards pop cleanly over the live desktop
    Rectangle {
        anchors.fill: parent
        color: "#4a050508"
        opacity: view.chromeAlpha
        MouseArea { anchors.fill: parent; enabled: !view.controller.applying; onClicked: view.controller.close() }
    }

    // === FLOATING CENTERED SLANTED PARALLELOGRAM STAGE (NO BG STRIP!) =======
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
                    readonly property int relOffset: index - 9
                    readonly property int wallIdx: view.centerIdx + relOffset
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

                    // Zero-FBO exact parallelogram clip (120fps rock-solid!)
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

                                Image {
                                    anchors.fill: parent
                                    source: slot.wall && slot.wall.thumb ? "file://" + slot.wall.thumb : ""
                                    sourceSize.width: 560
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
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

                    // Razor-sharp screen-space CurveRenderer border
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

                    // Discreet gold slanted star marker on favourited side cards
                    Item {
                        id: sideFavChip
                        visible: Boolean(slot.wall && slot.wall.favorite && !(slot.isCenter && centerMediaSlot.visible))
                        readonly property int chipH: 22
                        readonly property real chipSlant: chipH * view.skew
                        width: 24 + chipSlant
                        height: chipH
                        x: slot.cardW + slot.localSlant - width - 10
                        y: 10
                        z: 4

                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                fillColor: "#d809090d"
                                strokeColor: "#99fbbf24"
                                strokeWidth: 1.0
                                joinStyle: ShapePath.BevelJoin
                                startX: sideFavChip.chipSlant + 0.5; startY: 0.5
                                PathLine { x: sideFavChip.width - 0.5; y: 0.5 }
                                PathLine { x: sideFavChip.width - sideFavChip.chipSlant - 0.5; y: sideFavChip.chipH - 0.5 }
                                PathLine { x: 0.5; y: sideFavChip.chipH - 0.5 }
                                PathLine { x: sideFavChip.chipSlant + 0.5; y: 0.5 }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "★"
                            color: "#fbbf24"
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
                      : (view.controller.filter === "fav" ? "No favourites yet — press F on any wallpaper" : "No wallpapers")
                color: "#a1a1aa"
                font.family: view.controller.fontSans
                font.pixelSize: 15
                font.weight: Font.Medium
            }
        }

        // 120fps kinetic horizontal scroller + magnetic snap-to-center on rest!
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

    // === BOTTOM SLANTED-ACCENT ARCHITECTURAL CONTROL BAR (reach with ↓ / S) ===
    Item {
        id: bottomBarWrap
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: banner.bottom
        anchors.topMargin: 16 + (1.0 - view.chromeAlpha) * 18
        readonly property int barH: 42
        readonly property real barSlant: barH * view.skew
        readonly property int coreW: bottomRow.implicitWidth + 24
        width: coreW + barSlant
        height: barH
        opacity: view.chromeAlpha
        scale: (view.focusZone === "bottom" ? 1.02 : 1.0) * (0.94 + 0.06 * view.chromeAlpha)
        z: 15

        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Matching slanted parallelogram glass backdrop
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: view.focusZone === "bottom" ? "#eb0d0d13" : "#d408080c"
                strokeColor: view.focusZone === "bottom" ? "#99ffffff" : "#33ffffff"
                strokeWidth: view.focusZone === "bottom" ? 1.5 : 1.0
                joinStyle: ShapePath.BevelJoin
                startX: bottomBarWrap.barSlant + 0.5; startY: 0.5
                PathLine { x: bottomBarWrap.coreW + bottomBarWrap.barSlant - 0.5; y: 0.5 }
                PathLine { x: bottomBarWrap.coreW - 0.5; y: bottomBarWrap.barH - 0.5 }
                PathLine { x: 0.5; y: bottomBarWrap.barH - 0.5 }
                PathLine { x: bottomBarWrap.barSlant + 0.5; y: 0.5 }
            }
        }

        // Subtle inline scroll position accent hairline along the bottom slanted edge
        Rectangle {
            visible: view.itemCount > 1
            x: 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            height: 2
            width: view.itemCount > 1
                   ? Math.max(18, (bottomBarWrap.coreW - 16) * (view.rawFocusPos / (view.itemCount - 1)))
                   : 0
            color: "#88ffffff"
        }

        MouseArea { anchors.fill: parent }

        Row {
            id: bottomRow
            anchors.centerIn: parent
            spacing: 4

            // Items 0, 1, 2: Filters (All / Live / Static)
            Repeater {
                model: view.controller.filters
                Item {
                    id: fBtn
                    required property var modelData
                    required property int index
                    readonly property bool active: view.controller.filter === modelData.key
                    readonly property bool focused: view.focusZone === "bottom" && view.barFocusIdx === index
                    readonly property real itemSlant: height * view.skew
                    height: 30
                    width: fTxt.implicitWidth + 28

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: fBtn.active ? "#fafafa" : (fBtn.focused || fA.containsMouse ? "#26ffffff" : "transparent")
                            strokeColor: (fBtn.focused && !fBtn.active) ? "#88ffffff" : "transparent"
                            strokeWidth: 1
                            startX: fBtn.itemSlant; startY: 0
                            PathLine { x: fBtn.width; y: 0 }
                            PathLine { x: fBtn.width - fBtn.itemSlant; y: fBtn.height }
                            PathLine { x: 0; y: fBtn.height }
                            PathLine { x: fBtn.itemSlant; y: 0 }
                        }
                    }

                    Text {
                        id: fTxt
                        anchors.centerIn: parent
                        text: fBtn.modelData.label
                        color: fBtn.active ? "#09090b" : (fBtn.focused ? "#ffffff" : "#c4c4d0")
                        font.family: view.controller.fontSans
                        font.pixelSize: 13
                        font.weight: fBtn.active || fBtn.focused ? Font.DemiBold : Font.Medium
                    }

                    MouseArea {
                        id: fA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.focusZone = "banner"
                            view.controller.setFilter(fBtn.modelData.key)
                        }
                    }
                }
            }

            // Slanted divider matching card geometry
            Item {
                width: 10; height: 22; anchors.verticalCenter: parent.verticalCenter
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: "#33ffffff"; strokeWidth: 1; fillColor: "transparent"
                        startX: 7; startY: 2; PathLine { x: 2; y: 20 }
                    }
                }
            }

            // Item 4: Target
            Item {
                id: targetBtn
                readonly property bool focused: view.focusZone === "bottom" && view.barFocusIdx === 4
                readonly property real itemSlant: height * view.skew
                height: 30
                width: tTxt.implicitWidth + 28

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: targetBtn.focused ? "#2cffffff" : (tA.containsMouse ? "#20ffffff" : "transparent")
                        strokeColor: targetBtn.focused ? "#99ffffff" : "transparent"
                        strokeWidth: 1
                        startX: targetBtn.itemSlant; startY: 0
                        PathLine { x: targetBtn.width; y: 0 }
                        PathLine { x: targetBtn.width - targetBtn.itemSlant; y: targetBtn.height }
                        PathLine { x: 0; y: targetBtn.height }
                        PathLine { x: targetBtn.itemSlant; y: 0 }
                    }
                }

                Text {
                    id: tTxt
                    anchors.centerIn: parent
                    text: view.controller.targetDetail(view.controller.target)
                    color: targetBtn.focused ? "#ffffff" : "#d4d4de"
                    font.family: view.controller.fontSans
                    font.pixelSize: 13
                    font.weight: targetBtn.focused ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: tA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { view.focusZone = "banner"; view.controller.cycleTarget() }
                }
            }

            // Item 5: Shuffle
            Item {
                id: shuffleBtn
                readonly property bool focused: view.focusZone === "bottom" && view.barFocusIdx === 5
                readonly property real itemSlant: height * view.skew
                height: 30
                width: rTxt.implicitWidth + 26

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: shuffleBtn.focused ? "#2cffffff" : (rA.containsMouse ? "#20ffffff" : "transparent")
                        strokeColor: shuffleBtn.focused ? "#99ffffff" : "transparent"
                        strokeWidth: 1
                        startX: shuffleBtn.itemSlant; startY: 0
                        PathLine { x: shuffleBtn.width; y: 0 }
                        PathLine { x: shuffleBtn.width - shuffleBtn.itemSlant; y: shuffleBtn.height }
                        PathLine { x: 0; y: shuffleBtn.height }
                        PathLine { x: shuffleBtn.itemSlant; y: 0 }
                    }
                }

                Text {
                    id: rTxt
                    anchors.centerIn: parent
                    text: "Shuffle"
                    color: shuffleBtn.focused ? "#ffffff" : "#d4d4de"
                    font.family: view.controller.fontSans
                    font.pixelSize: 13
                    font.weight: shuffleBtn.focused ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: rA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { view.focusZone = "banner"; view.controller.pickRandom() }
                }
            }

            // Item 6: Workshop Store
            Item {
                id: workshopBtn
                readonly property bool focused: view.focusZone === "bottom" && view.barFocusIdx === 6
                readonly property real itemSlant: height * view.skew
                height: 30
                width: wsTxt.implicitWidth + 26

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: workshopBtn.focused ? "#2cffffff" : (wsA.containsMouse ? "#20ffffff" : "transparent")
                        strokeColor: workshopBtn.focused ? "#99ffffff" : "transparent"
                        strokeWidth: 1
                        startX: workshopBtn.itemSlant; startY: 0
                        PathLine { x: workshopBtn.width; y: 0 }
                        PathLine { x: workshopBtn.width - workshopBtn.itemSlant; y: workshopBtn.height }
                        PathLine { x: 0; y: workshopBtn.height }
                        PathLine { x: workshopBtn.itemSlant; y: 0 }
                    }
                }

                Text {
                    id: wsTxt
                    anchors.centerIn: parent
                    text: "Store"
                    color: workshopBtn.focused ? "#ffffff" : "#d4d4de"
                    font.family: view.controller.fontSans
                    font.pixelSize: 13
                    font.weight: workshopBtn.focused ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: wsA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.controller.openWorkshop()
                }
            }

            // Discreet private indicator when opened via AltGr
            Rectangle {
                visible: view.controller.privateMode
                height: 24
                width: privTxt.implicitWidth + 16
                radius: 3
                color: "#24a78bfa"
                border.width: 1
                border.color: "#66a78bfa"
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    id: privTxt
                    anchors.centerIn: parent
                    text: "PRIVATE"
                    color: "#ddd6fe"
                    font.family: view.controller.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                }
            }
        }
    }

    // === SINGLE PERSISTENT LIVE PREVIEW (SHARES MediaPlayer WITH BOTTOM SHOCKWAVE) ===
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
                    debounceMs: view.controller.applying ? 0 : 45
                    highResWidth: Math.max(1920, view.width)
                    placeholderColor: "transparent"
                    Component.onCompleted: view.controller.cardVideoSink = videoOutputItem
                }
            }
        }

        // Crisp screen-space parallelogram outline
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

        // Sleek slanted Favourite star chip on centered card (click or press F)
        Item {
            id: centerFavChip
            readonly property var curWall: view.controller.selectedWall
            readonly property bool isFav: Boolean(curWall && curWall.favorite)
            visible: isFav && !view.controller.applying
            readonly property int chipH: 26
            readonly property real chipSlant: chipH * view.skew
            width: 32 + chipSlant
            height: chipH
            x: centerMediaSlot.curW + centerMediaSlot.curSlant - width - 14
            y: 12
            z: 6

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: centerFavMouse.containsMouse ? "#f0121218" : "#dd09090d"
                    strokeColor: "#ccfbbf24"
                    strokeWidth: 1.2
                    joinStyle: ShapePath.BevelJoin
                    startX: centerFavChip.chipSlant + 0.5; startY: 0.5
                    PathLine { x: centerFavChip.width - 0.5; y: 0.5 }
                    PathLine { x: centerFavChip.width - centerFavChip.chipSlant - 0.5; y: centerFavChip.chipH - 0.5 }
                    PathLine { x: 0.5; y: centerFavChip.chipH - 0.5 }
                    PathLine { x: centerFavChip.chipSlant + 0.5; y: 0.5 }
                }
            }

            Text {
                anchors.centerIn: parent
                text: "★"
                color: "#fbbf24"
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
