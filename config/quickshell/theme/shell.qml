// sencium — theme switcher (Slanted Parallelogram Ribbon, Meta+Shift+T)
//
// Complete desktop theme presets (Plasma colours + icons + cursors + window
// decoration + Alacritty + Micro + optional matching wallpaper) plus live
// component tabs with real SVG icons, real Xcursor PNGs, and Aurorae buttons.
// No bottom apply bar: click center slice or press Enter/E to apply.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-theme"

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")

    readonly property var tabs: [
        { key: "presets", label: "Presets" },
        { key: "colors",  label: "Colors" },
        { key: "icons",   label: "Icons" },
        { key: "cursors", label: "Cursors" },
        { key: "decors",  label: "Decor" }
    ]

    // --- State -------------------------------------------------------------
    property var payload: ({ current: {}, presets: [], colors: [], icons: [], cursors: [], decors: [] })
    property string activeTab: "presets"
    property string searchQuery: ""
    property bool searchFocused: false
    property int selectedIndex: 0
    property string focusZone: "banner"   // "banner" | "bottom"
    property int barFocusIdx: 0           // 0..4 instant tabs
    property bool closing: false
    property bool initialized: false
    property real openProgress: 0.0
    property real applyPulse: 0.0
    property string appliedToast: ""

    readonly property int barItemCount: 5

    readonly property var currentState: payload.current || ({})
    readonly property var rawList: {
        if (activeTab === "presets") return payload.presets || []
        if (activeTab === "colors")  return payload.colors || []
        if (activeTab === "icons")   return payload.icons || []
        if (activeTab === "cursors") return payload.cursors || []
        if (activeTab === "decors")  return payload.decors || []
        return []
    }
    readonly property var shown: {
        const q = searchQuery.trim().toLowerCase()
        if (q.length === 0) return rawList
        const out = []
        for (let i = 0; i < rawList.length; i++) {
            const it = rawList[i]
            const hay = ((it.name || "") + " " + (it.id || "")).toLowerCase()
            if (hay.indexOf(q) >= 0) out.push(it)
        }
        return out
    }
    readonly property var selectedItem: (selectedIndex >= 0 && selectedIndex < shown.length)
                                        ? shown[selectedIndex]
                                        : null

    readonly property color activeAccent: {
        if (!selectedItem) return "#ffffff"
        if (selectedItem.colors && selectedItem.colors.accent) return selectedItem.colors.accent
        if (selectedItem.accent) return selectedItem.accent
        return "#e4e4e7"
    }

    function isItemActive(item) {
        if (!item) return false
        if (activeTab === "presets") return item.colorScheme === currentState.colorScheme
        if (activeTab === "colors")  return item.id === currentState.colorScheme
        if (activeTab === "icons")   return item.id === currentState.iconTheme
        if (activeTab === "cursors") return item.id === currentState.cursorTheme
        if (activeTab === "decors")  return item.id === currentState.decor
        return false
    }

    function selectIndex(idx, instant) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        const clamped = Math.max(0, Math.min(shown.length - 1, idx))
        selectedIndex = clamped
        const targetX = clamped * stage.scrollUnit
        if (instant || !initialized) {
            initialized = true
            ribbonScroll.jumpTo(targetX)
        } else {
            ribbonScroll.scrollTo(targetX)
        }
    }

    function selectIndexSilent(idx) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        const clamped = Math.max(0, Math.min(shown.length - 1, idx))
        if (selectedIndex !== clamped) selectedIndex = clamped
    }

    function focusCurrentInTab(instant) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        let idx = 0
        for (let i = 0; i < shown.length; i++) {
            if (isItemActive(shown[i])) { idx = i; break }
        }
        selectIndex(idx, instant)
    }

    function setTab(key) {
        if (activeTab === key) return
        activeTab = key
        const ti = tabs.findIndex(t => t.key === key)
        if (ti >= 0) barFocusIdx = ti
        Qt.callLater(() => focusCurrentInTab(true))
    }

    function cycleTab() {
        const ti = tabs.findIndex(t => t.key === activeTab)
        setTab(tabs[(ti + 1) % tabs.length].key)
    }

    function applySelected() {
        if (!selectedItem || closing) return
        const item = selectedItem
        if (activeTab === "presets") {
            applier.command = [backend, "apply-preset", item.id]
            let next = Object.assign({}, currentState)
            next.colorScheme = item.colorScheme
            if (item.iconTheme) next.iconTheme = item.iconTheme
            if (item.cursorTheme) next.cursorTheme = item.cursorTheme
            if (item.decor) next.decor = item.decor
            payload = Object.assign({}, payload, { current: next })
        } else {
            const map = { colors: "color", icons: "icon", cursors: "cursor", decors: "decor" }
            applier.command = [backend, "set", map[activeTab], item.id]
            let next = Object.assign({}, currentState)
            if (activeTab === "colors") next.colorScheme = item.id
            else if (activeTab === "icons") next.iconTheme = item.id
            else if (activeTab === "cursors") next.cursorTheme = item.id
            else if (activeTab === "decors") next.decor = item.id
            payload = Object.assign({}, payload, { current: next })
        }
        applier.startDetached()
        appliedToast = "Applied " + item.name
        pulseAnim.restart()
        toastTimer.restart()
    }

    function close() {
        if (outro.running) return
        closing = true
        outro.start()
    }

    onSearchQueryChanged: Qt.callLater(() => selectIndex(0, true))

    // --- Backend Processes -------------------------------------------------
    Process {
        command: [root.backend, "list"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.payload = JSON.parse(this.text)
                } catch (e) {
                    console.warn("sencium-theme list failed:", e)
                }
                Qt.callLater(() => root.focusCurrentInTab(true))
            }
        }
    }

    Process { id: applier }

    Timer {
        id: toastTimer
        interval: 1200
        onTriggered: root.appliedToast = ""
    }

    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: root; property: "applyPulse"; from: 0.0; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "applyPulse"; from: 1.0; to: 0.0; duration: 360; easing.type: Easing.OutQuad }
    }

    NumberAnimation {
        running: true
        target: root
        property: "openProgress"
        from: 0.0
        to: 1.0
        duration: 300
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: outro
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 180
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    // --- Full-Screen Overlay -----------------------------------------------
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-theme"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Item {
            id: stage
            anchors.fill: parent
            focus: true

            readonly property int bannerH: Math.max(380, Math.min(540, Math.round(height * 0.54)))
            readonly property int padV: 18
            readonly property int sliceH: bannerH - padV * 2
            readonly property real skew: 0.24
            readonly property int slant: Math.round(sliceH * skew)
            readonly property int baseW: 126
            readonly property int expandedW: Math.max(520, Math.min(680, Math.round(sliceH * 1.42)))
            readonly property int sliceGap: 12
            readonly property int sideInset: 16
            readonly property real scrollUnit: baseW + sliceGap

            readonly property int itemCount: root.shown.length
            readonly property real rawFocusPos: itemCount > 1
                                                ? Math.max(0, Math.min(itemCount - 1, scrollTrack.contentX / scrollUnit))
                                                : 0
            readonly property int floorIdx: Math.floor(rawFocusPos)
            readonly property real frac: rawFocusPos - floorIdx
            readonly property real smoothFrac: frac * frac * (3.0 - 2.0 * frac)
            readonly property int centerIdx: itemCount > 0
                                             ? Math.max(0, Math.min(itemCount - 1, Math.round(rawFocusPos)))
                                             : -1

            function sliceWidthFor(i) {
                if (i === floorIdx) return baseW + (expandedW - baseW) * (1.0 - smoothFrac)
                if (i === floorIdx + 1) return baseW + (expandedW - baseW) * smoothFrac
                return baseW
            }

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

            function focusWeightFor(i) {
                const t = Math.max(0, 1.0 - Math.abs(i - rawFocusPos))
                return t * t * (3.0 - 2.0 * t)
            }

            Component.onCompleted: forceActiveFocus()

            // Light atmospheric scrim so floating slanted theme cards pop over desktop
            Rectangle {
                anchors.fill: parent
                color: "#4a050508"
                opacity: root.openProgress
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }

            // === FLOATING SLANTED THEME STAGE (NO HEAVY BG STRIP) ===========
            Item {
                id: banner
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -14
                height: stage.bannerH
                clip: false
                opacity: root.openProgress
                transform: Scale {
                    origin.x: banner.width * 0.5
                    origin.y: banner.height * 0.5
                    xScale: 1.0
                    yScale: 0.88 + 0.12 * root.openProgress
                }

                Flickable {
                    id: scrollTrack
                    anchors.fill: parent
                    contentWidth: width + Math.max(0, stage.itemCount - 1) * stage.scrollUnit
                    contentHeight: height
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: false

                    onContentXChanged: {
                        if (stage.itemCount <= 0) return
                        if (ribbonScroll.scrolling && !ribbonScroll.easingToTarget) {
                            root.focusZone = "banner"
                            root.selectIndexSilent(stage.centerIdx)
                        }
                    }
                }

                // O(1) 17-slice slanted parallelogram pool
                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: stage.padV
                    height: stage.sliceH

                    Repeater {
                        model: 17

                        Item {
                            id: slot
                            required property int index
                            readonly property int itemIdx: stage.centerIdx + (index - 8)
                            readonly property bool valid: itemIdx >= 0 && itemIdx < stage.itemCount
                            readonly property var item: valid ? root.shown[itemIdx] : null
                            readonly property real weight: valid ? stage.focusWeightFor(itemIdx) : 0
                            readonly property bool isCenter: valid && itemIdx === stage.centerIdx
                            readonly property bool isApplied: valid && root.isItemActive(item)
                            readonly property bool hovered: sliceMA.containsMouse

                            readonly property color cBg: item && item.colors ? item.colors.bg : "#121216"
                            readonly property color cView: item && item.colors ? item.colors.view : "#1b1b22"
                            readonly property color cSurf: item && item.colors ? item.colors.surface : "#282832"
                            readonly property color cAcc: item && item.colors ? item.colors.accent : (item && item.accent ? item.accent : "#e4e4e7")
                            readonly property color cFg: item && item.colors ? item.colors.fg : "#fafafa"

                            readonly property real insetY: (1.0 - weight) * stage.sideInset - (hovered && !isCenter ? 5 : 0)
                            readonly property real cardW: valid ? stage.sliceWidthFor(itemIdx) : stage.baseW
                            readonly property real cardH: Math.max(120, stage.sliceH - Math.max(0, insetY) * 2)
                            readonly property real localSlant: cardH * stage.skew
                            readonly property real screenX: valid ? stage.sliceXFor(itemIdx) : -2000
                            readonly property bool onScreen: valid && (screenX + cardW + localSlant > -40) && (screenX < banner.width + 40)

                            visible: onScreen
                            x: screenX
                            y: Math.max(0, insetY)
                            width: cardW + localSlant
                            height: cardH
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
                                        1, -stage.skew, 0, slot.localSlant,
                                        0,  1,          0, 0,
                                        0,  0,          1, 0,
                                        0,  0,          0, 1
                                    )
                                }

                                Item {
                                    x: 0; y: 0
                                    width: slot.cardW + slot.localSlant
                                    height: slot.cardH

                                    transform: Matrix4x4 {
                                        matrix: Qt.matrix4x4(
                                            1, stage.skew, 0, -slot.localSlant,
                                            0, 1,          0, 0,
                                            0, 0,          1, 0,
                                            0, 0,          0, 1
                                        )
                                    }

                                    Item {
                                        width: stage.expandedW + stage.slant
                                        height: stage.sliceH
                                        anchors.centerIn: parent

                                    // Base multi-stop theme gradient
                                    Rectangle {
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: slot.cBg }
                                            GradientStop { position: 0.55; color: slot.cView }
                                            GradientStop { position: 1.0; color: slot.cSurf }
                                        }
                                    }

                                    // PRESETS: Subtle atmospheric wallpaper backdrop blended into the preset's palette
                                    Image {
                                        visible: root.activeTab === "presets" && Boolean(slot.item && slot.item.wallThumb)
                                        anchors.fill: parent
                                        source: (root.activeTab === "presets" && slot.item && slot.item.wallThumb)
                                                ? ("file://" + slot.item.wallThumb)
                                                : ""
                                        sourceSize.width: 640
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: true
                                        opacity: 0.34 + 0.14 * slot.weight
                                    }

                                    // Palette-tinted dark/light readability veil on presets
                                    Rectangle {
                                        visible: root.activeTab === "presets"
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.45) }
                                            GradientStop { position: 0.6; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.72) }
                                            GradientStop { position: 1.0; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.94) }
                                        }
                                    }

                                    // Subtle accent glow for non-preset tabs
                                    Rectangle {
                                        visible: root.activeTab !== "presets"
                                        width: 340; height: 340; radius: 170
                                        anchors.right: parent.right; anchors.top: parent.top
                                        anchors.rightMargin: -60; anchors.topMargin: -90
                                        color: slot.cAcc
                                        opacity: 0.24 + 0.14 * slot.weight
                                    }

                                    // === 1) PRESETS: Architectural Live Desktop Mockup + Palette Bar + Bold Name ===
                                    Column {
                                        visible: root.activeTab === "presets"
                                        anchors.centerIn: parent
                                        spacing: 18
                                        opacity: Math.max(0, (slot.weight - 0.18) / 0.82)

                                        // Mini Architectural Desktop Window Preview (real preset colors + real icons!)
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 336
                                            height: 176
                                            radius: 6
                                            color: slot.cBg
                                            border.width: 1
                                            border.color: Qt.rgba(slot.cFg.r, slot.cFg.g, slot.cFg.b, 0.22)
                                            clip: true

                                            // Mini titlebar
                                            Rectangle {
                                                id: miniHead
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                                height: 30
                                                color: slot.cView

                                                Row {
                                                    anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 8
                                                    Rectangle { width: 10; height: 10; radius: 2; color: slot.cAcc; anchors.verticalCenter: parent.verticalCenter }
                                                    Rectangle { width: 72; height: 6; radius: 2; color: slot.cFg; opacity: 0.65; anchors.verticalCenter: parent.verticalCenter }
                                                }
                                                Row {
                                                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 5
                                                    Rectangle { width: 8; height: 8; radius: 2; color: slot.cFg; opacity: 0.28 }
                                                    Rectangle { width: 8; height: 8; radius: 2; color: slot.cFg; opacity: 0.28 }
                                                    Rectangle { width: 8; height: 8; radius: 2; color: slot.cAcc; opacity: 0.85 }
                                                }
                                                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: slot.cFg; opacity: 0.1 }
                                            }

                                            // Mini split content (sidebar + app grid + accent highlight)
                                            Row {
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.top: miniHead.bottom; anchors.bottom: miniDock.top
                                                anchors.margins: 10
                                                spacing: 10

                                                // Mini sidebar
                                                Rectangle {
                                                    width: 78; height: parent.height; radius: 4
                                                    color: slot.cView
                                                    Column {
                                                        anchors.fill: parent; anchors.margins: 8; spacing: 7
                                                        Rectangle { width: parent.width; height: 18; radius: 3; color: slot.cAcc; opacity: 0.88 }
                                                        Rectangle { width: parent.width * 0.8; height: 8; radius: 2; color: slot.cFg; opacity: 0.28 }
                                                        Rectangle { width: parent.width * 0.65; height: 8; radius: 2; color: slot.cFg; opacity: 0.20 }
                                                        Rectangle { width: parent.width * 0.75; height: 8; radius: 2; color: slot.cFg; opacity: 0.20 }
                                                    }
                                                }

                                                // Mini main view with real preset icon samples
                                                Rectangle {
                                                    width: parent.width - 88; height: parent.height; radius: 4
                                                    color: slot.cSurf

                                                    Row {
                                                        anchors.centerIn: parent
                                                        spacing: 18
                                                        Repeater {
                                                            model: slot.item && slot.item.iconSamples ? slot.item.iconSamples : []
                                                            Image {
                                                                required property var modelData
                                                                width: 40; height: 40
                                                                source: "file://" + modelData
                                                                sourceSize.width: 80; sourceSize.height: 80
                                                                fillMode: Image.PreserveAspectFit
                                                                asynchronous: true; cache: true
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // Mini docked taskbar strip
                                            Rectangle {
                                                id: miniDock
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                                height: 22
                                                color: slot.cView
                                                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 1; color: slot.cFg; opacity: 0.1 }
                                                Row {
                                                    anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 6
                                                    Rectangle { width: 10; height: 10; radius: 2; color: slot.cAcc }
                                                    Rectangle { width: 22; height: 6; radius: 2; color: slot.cFg; opacity: 0.45; anchors.verticalCenter: parent.verticalCenter }
                                                    Rectangle { width: 16; height: 6; radius: 2; color: slot.cFg; opacity: 0.25; anchors.verticalCenter: parent.verticalCenter }
                                                }
                                                // 4-color architectural palette bar on bottom-right of mini dock
                                                Row {
                                                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 4
                                                    Rectangle { width: 14; height: 6; radius: 2; color: slot.cBg; border.width: 1; border.color: Qt.rgba(slot.cFg.r, slot.cFg.g, slot.cFg.b, 0.35) }
                                                    Rectangle { width: 14; height: 6; radius: 2; color: slot.cSurf }
                                                    Rectangle { width: 18; height: 6; radius: 2; color: slot.cAcc }
                                                    Rectangle { width: 10; height: 6; radius: 2; color: slot.cFg }
                                                }
                                            }
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: slot.item ? slot.item.name : ""
                                            color: slot.cFg
                                            font.family: root.fontSans
                                            font.pixelSize: 28
                                            font.weight: Font.Bold
                                            font.letterSpacing: -0.5
                                        }
                                    }

                                        // === 2) COLORS: Crisp Palette Swatches + Bold Name ===
                                        Column {
                                            visible: root.activeTab === "colors"
                                            anchors.centerIn: parent
                                            spacing: 22
                                            opacity: Math.max(0, (slot.weight - 0.18) / 0.82)

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 12
                                                Rectangle { width: 44; height: 44; radius: 4; color: slot.cBg; border.width: 2; border.color: "#44ffffff" }
                                                Rectangle { width: 44; height: 44; radius: 4; color: slot.cView; border.width: 2; border.color: "#44ffffff" }
                                                Rectangle { width: 44; height: 44; radius: 4; color: slot.cSurf; border.width: 2; border.color: "#44ffffff" }
                                                Rectangle { width: 52; height: 52; radius: 4; color: slot.cAcc; border.width: 2.5; border.color: "#ffffff"; anchors.verticalCenter: parent.verticalCenter }
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: slot.item ? slot.item.name : ""
                                                color: slot.cFg
                                                font.family: root.fontSans
                                                font.pixelSize: 28
                                                font.weight: Font.Bold
                                            }
                                        }

                                        // === 3) ICONS: Crisp Real SVG/PNG Icons on Glass Pedestal ===
                                        Column {
                                            visible: root.activeTab === "icons"
                                            anchors.centerIn: parent
                                            spacing: 22
                                            opacity: Math.max(0.25, slot.weight)

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                height: 112
                                                width: iconSampleRow.implicitWidth + 44
                                                radius: 6
                                                color: "#55060609"
                                                border.width: 1
                                                border.color: "#28ffffff"

                                                Row {
                                                    id: iconSampleRow
                                                    anchors.centerIn: parent
                                                    spacing: 24
                                                    Repeater {
                                                        model: slot.item && slot.item.samples ? slot.item.samples : []
                                                        Image {
                                                            required property var modelData
                                                            width: 70; height: 70
                                                            source: "file://" + modelData
                                                            sourceSize.width: 128; sourceSize.height: 128
                                                            fillMode: Image.PreserveAspectFit
                                                            asynchronous: true; cache: true
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: slot.weight > 0.35
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: slot.item ? slot.item.name : ""
                                                color: "#fafafa"
                                                font.family: root.fontSans
                                                font.pixelSize: 26
                                                font.weight: Font.Bold
                                            }
                                        }

                                        // === 4) CURSORS: REAL Extracted Xcursor PNG on Split Surface ===
                                        Column {
                                            visible: root.activeTab === "cursors"
                                            anchors.centerIn: parent
                                            spacing: 22
                                            opacity: Math.max(0.25, slot.weight)

                                            // Split dark/light pedestal so both light & dark cursors pop cleanly!
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 180; height: 120; radius: 6
                                                color: "#16161c"
                                                border.width: 1; border.color: "#30ffffff"
                                                clip: true

                                                Rectangle {
                                                    anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                    width: parent.width * 0.5
                                                    color: "#e8e8ee"
                                                }

                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 72; height: 72
                                                    source: (slot.item && slot.item.preview) ? ("file://" + slot.item.preview) : ""
                                                    fillMode: Image.PreserveAspectFit
                                                    smooth: true
                                                    cache: true
                                                }
                                            }

                                            Text {
                                                visible: slot.weight > 0.35
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: slot.item ? slot.item.name : ""
                                                color: "#fafafa"
                                                font.family: root.fontSans
                                                font.pixelSize: 26
                                                font.weight: Font.Bold
                                            }
                                        }

                                        // === 5) DECOR: Real Window Header & Aurorae Buttons ===
                                        Column {
                                            visible: root.activeTab === "decors"
                                            anchors.centerIn: parent
                                            spacing: 24
                                            opacity: Math.max(0.3, slot.weight)

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 340; height: 112; radius: 6
                                                color: "#14141a"
                                                border.width: 1; border.color: "#38ffffff"
                                                clip: true

                                                Rectangle {
                                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                                    height: 44
                                                    color: "#202029"

                                                    Text {
                                                        anchors.left: parent.left; anchors.leftMargin: 18; anchors.verticalCenter: parent.verticalCenter
                                                        text: slot.item ? slot.item.name : ""
                                                        color: "#d8d8e4"
                                                        font.family: root.fontSans
                                                        font.pixelSize: 14
                                                        font.weight: Font.Medium
                                                    }

                                                    // Real Aurorae SVGs when available, crisp Breeze dots otherwise
                                                    Row {
                                                        visible: Boolean(slot.item && slot.item.buttons && slot.item.buttons.length > 0)
                                                        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 10
                                                        Repeater {
                                                            model: slot.item && slot.item.buttons ? slot.item.buttons : []
                                                            Image {
                                                                required property var modelData
                                                                width: 22; height: 22
                                                                source: "file://" + modelData
                                                                sourceSize.width: 44; sourceSize.height: 44
                                                                fillMode: Image.PreserveAspectFit
                                                                asynchronous: true; cache: true
                                                            }
                                                        }
                                                    }

                                                    Row {
                                                        visible: !Boolean(slot.item && slot.item.buttons && slot.item.buttons.length > 0)
                                                        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 12
                                                        Text { text: "−"; color: "#b8b8c4"; font.pixelSize: 16 }
                                                        Text { text: "□"; color: "#b8b8c4"; font.pixelSize: 14 }
                                                        Text { text: "×"; color: "#f87171"; font.pixelSize: 18; font.weight: Font.Bold }
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: slot.weight > 0.35
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: slot.item ? slot.item.name : ""
                                                color: "#fafafa"
                                                font.family: root.fontSans
                                                font.pixelSize: 26
                                                font.weight: Font.Bold
                                            }
                                        }

                                        // Accent stripe on unselected narrow slices (non-preset tabs)
                                        Rectangle {
                                            visible: !slot.isCenter && root.activeTab !== "presets"
                                            anchors.centerIn: parent
                                            width: 10; height: 76; radius: 2
                                            color: slot.cAcc
                                            opacity: 0.85
                                        }
                                    }

                                    // Contrast veil on unselected slices
                                    Rectangle {
                                        anchors.fill: parent
                                        color: "#050508"
                                        opacity: Math.max(0, (1.0 - slot.weight) * (slot.hovered ? 0.14 : 0.42))
                                    }
                                }

                                MouseArea {
                                    id: sliceMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.focusZone = "banner"
                                        if (slot.isCenter && Math.abs(stage.rawFocusPos - slot.itemIdx) < 0.15) {
                                            root.applySelected()
                                        } else {
                                            root.selectIndex(slot.itemIdx, false)
                                        }
                                    }
                                    onDoubleClicked: {
                                        root.selectIndex(slot.itemIdx, false)
                                        root.applySelected()
                                    }
                                }
                            }

                            // Exact screen-space anti-aliased parallelogram outline (ZERO corner spikes!)
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: slot.isCenter
                                                 ? (root.focusZone === "banner" ? "#ffffff" : "#88ffffff")
                                                 : (slot.hovered ? "#88ffffff" : "#30ffffff")
                                    strokeWidth: slot.isCenter ? 2.0 : 1.0
                                    joinStyle: ShapePath.BevelJoin
                                    startX: slot.localSlant + 0.5; startY: 0.5
                                    PathLine { x: slot.cardW + slot.localSlant - 0.5; y: 0.5 }
                                    PathLine { x: slot.cardW - 0.5; y: slot.cardH - 0.5 }
                                    PathLine { x: 0.5; y: slot.cardH - 0.5 }
                                    PathLine { x: slot.localSlant + 0.5; y: 0.5 }
                                }
                            }
                        }
                    }
                }

                // Clean empty state when search yields 0 items
                Rectangle {
                    visible: stage.itemCount === 0
                    anchors.centerIn: parent
                    height: 48
                    width: emptyThemeLbl.implicitWidth + 40
                    radius: 4
                    color: "#d80a0a0f"
                    border.width: 1
                    border.color: "#2affffff"
                    z: 20

                    Text {
                        id: emptyThemeLbl
                        anchors.centerIn: parent
                        text: root.searchQuery.length > 0 ? "No matching themes" : "No items"
                        color: "#a1a1aa"
                        font.family: root.fontSans
                        font.pixelSize: 15
                        font.weight: Font.Medium
                    }
                }

                SmoothScroller {
                    id: ribbonScroll
                    flickable: scrollTrack
                    orientation: Qt.Horizontal
                    friction: 4.5
                    wheelStep: 132
                    touchpadScale: 0.85

                    onGlideFinished: {
                        if (stage.itemCount > 0) {
                            const snapIdx = stage.centerIdx
                            root.selectIndexSilent(snapIdx)
                            ribbonScroll.scrollTo(snapIdx * stage.scrollUnit)
                        }
                    }
                }
            }

            // === BOTTOM SLANTED ARCHITECTURAL TAB BAR (reach with ↓ / S) ===
            Item {
                id: bottomBarWrap
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: banner.bottom
                anchors.topMargin: 16 + (1.0 - root.openProgress) * 18
                readonly property int barH: 42
                readonly property real barSlant: barH * stage.skew
                readonly property int coreW: bottomRow.implicitWidth + 24
                width: coreW + barSlant
                height: barH
                opacity: root.openProgress
                scale: (root.focusZone === "bottom" ? 1.02 : 1.0) * (0.94 + 0.06 * root.openProgress)
                z: 15

                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.focusZone === "bottom" ? "#eb0d0d13" : "#d408080c"
                        strokeColor: root.focusZone === "bottom" ? "#99ffffff" : "#33ffffff"
                        strokeWidth: root.focusZone === "bottom" ? 1.5 : 1.0
                        joinStyle: ShapePath.BevelJoin
                        startX: bottomBarWrap.barSlant + 0.5; startY: 0.5
                        PathLine { x: bottomBarWrap.coreW + bottomBarWrap.barSlant - 0.5; y: 0.5 }
                        PathLine { x: bottomBarWrap.coreW - 0.5; y: bottomBarWrap.barH - 0.5 }
                        PathLine { x: 0.5; y: bottomBarWrap.barH - 0.5 }
                        PathLine { x: bottomBarWrap.barSlant + 0.5; y: 0.5 }
                    }
                }

                // Accent scroll progress hairline along bottom edge of bar
                Rectangle {
                    visible: stage.itemCount > 1
                    x: 8
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    height: 2
                    width: stage.itemCount > 1
                           ? Math.max(18, (bottomBarWrap.coreW - 16) * (stage.rawFocusPos / (stage.itemCount - 1)))
                           : 0
                    color: root.activeAccent
                }

                MouseArea { anchors.fill: parent }

                Row {
                    id: bottomRow
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: root.tabs
                        Item {
                            id: tBtn
                            required property var modelData
                            required property int index
                            readonly property bool active: root.activeTab === modelData.key
                            readonly property bool focused: root.focusZone === "bottom" && root.barFocusIdx === index
                            readonly property real itemSlant: height * stage.skew
                            height: 30
                            width: tLbl.implicitWidth + 28

                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    fillColor: tBtn.active ? "#fafafa" : (tBtn.focused || tA.containsMouse ? "#26ffffff" : "transparent")
                                    strokeColor: (tBtn.focused && !tBtn.active) ? "#88ffffff" : "transparent"
                                    strokeWidth: 1
                                    startX: tBtn.itemSlant; startY: 0
                                    PathLine { x: tBtn.width; y: 0 }
                                    PathLine { x: tBtn.width - tBtn.itemSlant; y: tBtn.height }
                                    PathLine { x: 0; y: tBtn.height }
                                    PathLine { x: tBtn.itemSlant; y: 0 }
                                }
                            }

                            Text {
                                id: tLbl
                                anchors.centerIn: parent
                                text: tBtn.modelData.label
                                color: tBtn.active ? "#09090b" : (tBtn.focused ? "#ffffff" : "#c4c4d0")
                                font.family: root.fontSans
                                font.pixelSize: 13
                                font.weight: tBtn.active || tBtn.focused ? Font.DemiBold : Font.Medium
                            }

                            MouseArea {
                                id: tA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusZone = "banner"; root.setTab(tBtn.modelData.key) }
                            }
                        }
                    }
                }
            }

            // Matching slanted parallelogram OLED confirmation pill above banner
            Item {
                id: toastWrap
                visible: root.appliedToast.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: banner.top
                anchors.bottomMargin: 16
                readonly property int pillH: 38
                readonly property real pillSlant: pillH * stage.skew
                readonly property int coreW: toastRow.implicitWidth + 30
                width: coreW + pillSlant
                height: pillH
                z: 40

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "#e80a0a0f"
                        strokeColor: root.activeAccent
                        strokeWidth: 1.2
                        joinStyle: ShapePath.BevelJoin
                        startX: toastWrap.pillSlant + 0.5; startY: 0.5
                        PathLine { x: toastWrap.coreW + toastWrap.pillSlant - 0.5; y: 0.5 }
                        PathLine { x: toastWrap.coreW - 0.5; y: toastWrap.pillH - 0.5 }
                        PathLine { x: 0.5; y: toastWrap.pillH - 0.5 }
                        PathLine { x: toastWrap.pillSlant + 0.5; y: 0.5 }
                    }
                }

                Row {
                    id: toastRow
                    anchors.centerIn: parent
                    spacing: 9
                    Rectangle {
                        width: 6; height: 11; color: root.activeAccent
                        anchors.verticalCenter: parent.verticalCenter
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -stage.skew, 0, 1.5,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                        }
                    }
                    Text {
                        text: root.appliedToast
                        color: "#fafafa"
                        font.family: root.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Quick Search overlay (press `/`)
            Rectangle {
                visible: root.searchFocused || root.searchQuery.length > 0
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 20
                width: 380; height: 42; radius: 6
                color: "#eb111116"
                border.width: 1; border.color: root.searchFocused ? "#ffffff" : "#34343e"
                z: 90

                Row {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14; spacing: 8
                    TextInput {
                        id: searchInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 10
                        color: "#f4f4f5"
                        font.family: root.fontSans; font.pixelSize: 14
                        text: root.searchQuery
                        onTextChanged: if (root.searchQuery !== text) root.searchQuery = text
                        onActiveFocusChanged: root.searchFocused = activeFocus
                        Keys.onEscapePressed: { root.searchQuery = ""; root.searchFocused = false; stage.forceActiveFocus() }
                        Keys.onReturnPressed: root.applySelected()
                        Keys.onEnterPressed: root.applySelected()
                    }
                }
            }

            // 2-zone keyboard navigation (↓/S bottom tabs, ↑/W banner, ←/→ instant tab switch in bottom / browse in banner)
            Keys.onPressed: event => {
                if ((event.key === Qt.Key_Slash && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                    || (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier))) {
                    root.searchFocused = true
                    searchInput.forceActiveFocus()
                    event.accepted = true
                    return
                }
                if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return

                const k = event.key
                const isUp = (k === Qt.Key_Up || k === Qt.Key_W)
                const isDown = (k === Qt.Key_Down || k === Qt.Key_S)
                const isLeft = (k === Qt.Key_Left || k === Qt.Key_A)
                const isRight = (k === Qt.Key_Right || k === Qt.Key_D)
                const isAct = (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_E || k === Qt.Key_Space)

                if (root.focusZone === "bottom") {
                    if (isUp || k === Qt.Key_Escape) { root.focusZone = "banner"; event.accepted = true; return }
                    if (isLeft || isRight) {
                        const step = isLeft ? -1 : 1
                        const next = (root.barFocusIdx + root.barItemCount + step) % root.barItemCount
                        root.barFocusIdx = next
                        // Instant tab switch on Left/Right — no Enter needed!
                        if (next < 5) root.setTab(root.tabs[next].key)
                        event.accepted = true; return
                    }
                    if (isAct) {
                        root.focusZone = "banner"
                        event.accepted = true; return
                    }
                } else {
                    if (isDown) {
                        const ti = root.tabs.findIndex(t => t.key === root.activeTab)
                        if (ti >= 0) root.barFocusIdx = ti
                        root.focusZone = "bottom"
                        event.accepted = true; return
                    }
                    if (isUp)    { event.accepted = true; return }
                    if (isLeft)  { root.selectIndex(root.selectedIndex - 1, false); event.accepted = true; return }
                    if (isRight) { root.selectIndex(root.selectedIndex + 1, false); event.accepted = true; return }
                }

                switch (k) {
                case Qt.Key_Escape:
                    if (root.searchQuery.length > 0) root.searchQuery = ""
                    else root.close()
                    event.accepted = true; break
                case Qt.Key_Q:
                    root.close(); event.accepted = true; break
                case Qt.Key_Return:
                case Qt.Key_Enter:
                case Qt.Key_E:
                    root.applySelected(); event.accepted = true; break
                case Qt.Key_Tab:
                    root.cycleTab(); event.accepted = true; break
                case Qt.Key_1: root.setTab("presets"); event.accepted = true; break
                case Qt.Key_2: root.setTab("colors");  event.accepted = true; break
                case Qt.Key_3: root.setTab("icons");   event.accepted = true; break
                case Qt.Key_4: root.setTab("cursors"); event.accepted = true; break
                case Qt.Key_5: root.setTab("decors");  event.accepted = true; break
                }
            }
        }
    }
}
