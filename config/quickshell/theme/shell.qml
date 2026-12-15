// sencium: theme switcher (Meta+Shift+T)
//
// Three focused tabs on the slanted ribbon:
//   1. Lock:   switches SDDM (after boot) and KDE Lock Screen together
//   2. Global: switches full desktop themes (Sencium & KDE global themes)
//   3. Cursor: switches Xcursor themes, with a Default option that always
//               follows the active Global theme's cursor
//
// Keys:  ←/→ / A/D  move     ↑/↓ / W/S  ribbon ↔ tab bar     Enter / E  apply
//        1 / 2 / 3  tabs     /          search               Esc / Q    close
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
        { key: "lock",    label: "Lock" },
        { key: "global",  label: "Global" },
        { key: "cursors", label: "Cursor" }
    ]

    // --- State -------------------------------------------------------------
    property var payload: ({ current: {}, locks: [], globals: [], cursors: [] })
    property string activeTab: "lock"
    property string searchQuery: ""
    property bool searchFocused: false
    property int selectedIndex: 0
    property string focusZone: "banner"   // "banner" | "bottom"
    property int barFocusIdx: 0           // 0..2 instant tabs
    property bool closing: false
    property bool initialized: false
    property real openProgress: 0.0
    property real applyPulse: 0.0
    property string appliedToast: ""

    readonly property int barItemCount: tabs.length

    readonly property var currentState: payload.current || ({})
    readonly property var rawList: {
        if (activeTab === "lock")    return payload.locks || []
        if (activeTab === "global")  return payload.globals || []
        if (activeTab === "cursors") return payload.cursors || []
        return []
    }
    readonly property var shown: {
        const q = searchQuery.trim().toLowerCase()
        if (q.length === 0) return rawList
        const out = []
        for (let i = 0; i < rawList.length; i++) {
            const it = rawList[i]
            const hay = ((it.name || "") + " " + (it.id || "") + " " + (it.tagline || "")).toLowerCase()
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
        if (activeTab === "lock") return item.id === currentState.lockTheme
        if (activeTab === "global") return item.id === currentState.globalTheme
        if (activeTab === "cursors") {
            if (item.isDefault || item.id === "default") {
                return (currentState.cursorMode || "default") === "default"
            }
            return currentState.cursorMode === "custom" && item.id === currentState.cursorTheme
        }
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
        let next = Object.assign({}, currentState)
        let nextCursors = payload.cursors || []

        if (activeTab === "lock") {
            applier.command = [backend, "set", "lock", item.id]
            next.lockTheme = item.id
            appliedToast = "Lock & SDDM → " + item.name
        } else if (activeTab === "global") {
            applier.command = [backend, "set", "global", item.id]
            next.globalTheme = item.id
            next.colorScheme = item.colorScheme
            if (item.iconTheme) next.iconTheme = item.iconTheme
            if (item.decor) next.decor = item.decor
            if (item.cursorTheme) {
                next.globalCursorTheme = item.cursorTheme
                if ((next.cursorMode || "default") === "default") {
                    next.cursorTheme = item.cursorTheme
                }
                // Keep Default cursor card preview in sync immediately
                if (nextCursors.length > 0 && nextCursors[0].isDefault) {
                    const matched = nextCursors.find(c => !c.isDefault && c.id === item.cursorTheme)
                    const updatedDefault = Object.assign({}, nextCursors[0], {
                        resolvedCursor: item.cursorTheme,
                        resolvedName: matched ? matched.name : item.cursorTheme,
                        tagline: "Global Theme · " + (matched ? matched.name : item.cursorTheme),
                        preview: matched ? matched.preview : nextCursors[0].preview
                    })
                    nextCursors = [updatedDefault].concat(nextCursors.slice(1))
                }
            }
            appliedToast = "Global Theme → " + item.name
        } else if (activeTab === "cursors") {
            applier.command = [backend, "set", "cursor", item.id]
            if (item.isDefault || item.id === "default") {
                next.cursorMode = "default"
                next.cursorOverride = ""
                next.cursorTheme = item.resolvedCursor || next.globalCursorTheme || next.cursorTheme
                appliedToast = "Cursor → Default (" + (item.resolvedName || next.cursorTheme) + ")"
            } else {
                next.cursorMode = "custom"
                next.cursorOverride = item.id
                next.cursorTheme = item.id
                appliedToast = "Cursor → " + item.name
            }
        }

        payload = Object.assign({}, payload, { current: next, cursors: nextCursors })
        applier.startDetached()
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
        interval: 1500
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

            // Scrim
            Rectangle {
                anchors.fill: parent
                color: "#4a050508"
                opacity: root.openProgress
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }

            // Ribbon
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

                // Fixed pool of slanted parallelogram slices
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

                            // Parallelogram clip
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

                                        Rectangle { anchors.fill: parent; color: slot.cBg }

                                        // Backdrop preview image (Lock wallpaper / Global wallpaper or KDE preview)
                                        Image {
                                            readonly property string bgSrc: {
                                                if (!slot.item) return ""
                                                if (root.activeTab === "lock" && slot.item.preview) return "file://" + slot.item.preview
                                                if (root.activeTab === "global" && slot.item.wallThumb) return "file://" + slot.item.wallThumb
                                                return ""
                                            }
                                            visible: bgSrc.length > 0
                                            anchors.fill: parent
                                            source: bgSrc
                                            sourceSize.width: 640
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: true
                                            opacity: root.activeTab === "lock" ? (0.38 + 0.16 * slot.weight) : (0.30 + 0.14 * slot.weight)
                                        }

                                        // Palette-tinted readability veil
                                        Rectangle {
                                            visible: root.activeTab === "lock" || root.activeTab === "global"
                                            anchors.fill: parent
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.42) }
                                                GradientStop { position: 0.6; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.72) }
                                                GradientStop { position: 1.0; color: Qt.rgba(slot.cBg.r, slot.cBg.g, slot.cBg.b, 0.94) }
                                            }
                                        }

                                        // === 1) LOCK TAB: Live SDDM + Lock Screen Layout Mockup ===
                                        Column {
                                            visible: root.activeTab === "lock"
                                            anchors.centerIn: parent
                                            spacing: 16
                                            opacity: Math.max(0, (slot.weight - 0.15) / 0.85)

                                            // Mini screen frame (16:9 preview of the exact lock/SDDM layout)
                                            Rectangle {
                                                id: lockFrame
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 316
                                                height: 178
                                                radius: 8
                                                color: "#090a10"
                                                border.width: 1
                                                border.color: slot.isApplied ? "#aaffffff" : "#34ffffff"
                                                clip: true

                                                readonly property string st: slot.item && slot.item.style ? slot.item.style : ""
                                                readonly property bool isExt: slot.item && slot.item.kind === "sddm"

                                                Image {
                                                    visible: Boolean(slot.item && slot.item.preview)
                                                    anchors.fill: parent
                                                    source: (slot.item && slot.item.preview) ? ("file://" + slot.item.preview) : ""
                                                    sourceSize.width: 480
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    cache: true
                                                    opacity: lockFrame.isExt ? 0.92 : 0.62
                                                }

                                                Rectangle {
                                                    visible: !lockFrame.isExt
                                                    anchors.fill: parent
                                                    gradient: Gradient {
                                                        GradientStop { position: 0.0; color: "#2a06070c" }
                                                        GradientStop { position: 1.0; color: "#a805070c" }
                                                    }
                                                }

                                                // Mockup: Sencium Silent (SilentSDDM)
                                                Column {
                                                    visible: lockFrame.st === "silent"
                                                    anchors.centerIn: parent
                                                    spacing: 7
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: "09:42"
                                                        color: "#ffffff"
                                                        font.family: root.fontSans; font.pixelSize: 22; font.weight: Font.DemiBold
                                                    }
                                                    Rectangle {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 30; height: 30; radius: 15
                                                        color: "#2cffffff"; border.width: 1; border.color: "#77ffffff"
                                                        Text { anchors.centerIn: parent; text: "E"; color: "#ffffff"; font.pixelSize: 12; font.weight: Font.Medium }
                                                    }
                                                    Row {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        spacing: 5
                                                        Rectangle {
                                                            width: 120; height: 22; radius: 6
                                                            color: "#cc11131a"; border.width: 1; border.color: "#66ffffff"
                                                            Text { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10; text: "● ● ● ● ●"; color: "#f5f5f8"; font.pixelSize: 7 }
                                                        }
                                                        Rectangle {
                                                            width: 22; height: 22; radius: 6
                                                            color: "#f5f5f8"
                                                            Text { anchors.centerIn: parent; text: "→"; color: "#0c0d13"; font.pixelSize: 10; font.weight: Font.Bold }
                                                        }
                                                    }
                                                }

                                                // Mockup: Sencium Winter (qylock Winter)
                                                Column {
                                                    visible: lockFrame.st === "winter"
                                                    anchors.centerIn: parent
                                                    spacing: 12
                                                    Column {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        spacing: 2
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            text: "09:42"
                                                            color: "#ffffff"
                                                            font.family: root.fontSans; font.pixelSize: 36; font.weight: Font.Light
                                                        }
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            text: "TUESDAY, DECEMBER 15"
                                                            color: "#cde4ef"
                                                            font.family: root.fontSans; font.pixelSize: 6; font.letterSpacing: 3
                                                        }
                                                    }
                                                    Column {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        spacing: 4
                                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "USER"; color: "#9eb0bd"; font.pixelSize: 5; font.letterSpacing: 2 }
                                                        Item {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 146; height: 22
                                                            Rectangle { anchors.fill: parent; radius: 3; color: "#55070a11" }
                                                            Text { anchors.centerIn: parent; text: "·  ·  ·  ·  ·"; color: "#ffffff"; font.pixelSize: 13 }
                                                            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1.5; color: "#cde4ef" }
                                                        }
                                                    }
                                                }

                                                // Mockup: Sencium Noir (OLED Card)
                                                Column {
                                                    visible: lockFrame.st === "noir"
                                                    anchors.centerIn: parent
                                                    spacing: 10
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: "09:42"
                                                        color: "#ffffff"
                                                        font.family: root.fontSans; font.pixelSize: 22; font.weight: Font.Medium
                                                    }
                                                    Rectangle {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 162; height: 74; radius: 7
                                                        color: "#dc0c0d13"; border.width: 1; border.color: "#36ffffff"
                                                        Column {
                                                            anchors.centerIn: parent; spacing: 7
                                                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 20; height: 20; radius: 10; color: "#2affffff"; border.width: 1; border.color: "#55ffffff" }
                                                            Row {
                                                                spacing: 4
                                                                Rectangle { width: 104; height: 20; radius: 4; color: "#cc151722"; border.width: 1; border.color: "#44ffffff" }
                                                                Rectangle { width: 20; height: 20; radius: 4; color: "#2affffff"; Text { anchors.centerIn: parent; text: "→"; color: "#ffffff"; font.pixelSize: 9 } }
                                                            }
                                                        }
                                                    }
                                                }

                                                // Mockup: Sencium Split (Side-by-side)
                                                Row {
                                                    visible: lockFrame.st === "split"
                                                    anchors.centerIn: parent
                                                    spacing: 24
                                                    Column {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 4
                                                        Text { text: "09:42"; color: "#ffffff"; font.family: root.fontSans; font.pixelSize: 30; font.weight: Font.Medium }
                                                        Rectangle { width: 28; height: 1.5; color: "#88ffffff" }
                                                        Text { text: "DEC 15"; color: "#c8c8d4"; font.pixelSize: 7; font.letterSpacing: 2 }
                                                    }
                                                    Rectangle {
                                                        width: 126; height: 96; radius: 8
                                                        color: "#d40c0d13"; border.width: 1; border.color: "#33ffffff"
                                                        Column {
                                                            anchors.centerIn: parent; spacing: 8
                                                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 26; height: 26; radius: 13; color: "#2affffff"; border.width: 1; border.color: "#66ffffff" }
                                                            Row {
                                                                anchors.horizontalCenter: parent.horizontalCenter; spacing: 4
                                                                Rectangle { width: 76; height: 18; radius: 5; color: "#cc151722"; border.width: 1; border.color: "#55ffffff" }
                                                                Rectangle { width: 18; height: 18; radius: 5; color: "#f5f5f8"; Text { anchors.centerIn: parent; text: "→"; color: "#0c0d13"; font.pixelSize: 8 } }
                                                            }
                                                        }
                                                    }
                                                }

                                                // External SDDM theme without screenshot fallback
                                                Text {
                                                    visible: lockFrame.isExt && !(slot.item && slot.item.preview)
                                                    anchors.centerIn: parent
                                                    text: "SDDM"
                                                    color: "#88ffffff"
                                                    font.family: root.fontSans; font.pixelSize: 22; font.weight: Font.DemiBold; font.letterSpacing: 4
                                                }

                                                // Active badge inside frame
                                                Rectangle {
                                                    visible: slot.isApplied
                                                    anchors.top: parent.top; anchors.right: parent.right
                                                    anchors.margins: 8
                                                    height: 18; width: actLockLbl.implicitWidth + 12; radius: 4
                                                    color: "#e6fafafa"
                                                    Text {
                                                        id: actLockLbl
                                                        anchors.centerIn: parent
                                                        text: "ACTIVE"
                                                        color: "#09090b"
                                                        font.family: root.fontSans; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 0.8
                                                    }
                                                }
                                            }

                                            Column {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 4
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: slot.item ? slot.item.name : ""
                                                    color: slot.cFg
                                                    font.family: root.fontSans
                                                    font.pixelSize: 26
                                                    font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: slot.item ? (slot.item.tagline || "") : ""
                                                    color: "#b4b6c4"
                                                    font.family: root.fontSans
                                                    font.pixelSize: 12
                                                }
                                            }
                                        }

                                        // === 2) GLOBAL TAB: Full Desktop Theme Card ===
                                        Column {
                                            visible: root.activeTab === "global"
                                            anchors.centerIn: parent
                                            spacing: 16
                                            opacity: Math.max(0, (slot.weight - 0.18) / 0.82)

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 18
                                                Repeater {
                                                    model: slot.item && slot.item.iconSamples ? slot.item.iconSamples : []
                                                    Image {
                                                        required property var modelData
                                                        width: 46; height: 46
                                                        source: "file://" + modelData
                                                        sourceSize.width: 92; sourceSize.height: 92
                                                        fillMode: Image.PreserveAspectFit
                                                        asynchronous: true; cache: true
                                                    }
                                                }
                                            }

                                            Column {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 4
                                                Row {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    spacing: 10
                                                    Text {
                                                        text: slot.item ? slot.item.name : ""
                                                        color: slot.cFg
                                                        font.family: root.fontSans
                                                        font.pixelSize: 28
                                                        font.weight: Font.DemiBold
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Rectangle {
                                                        visible: slot.isApplied
                                                        height: 20; width: actGlobLbl.implicitWidth + 12; radius: 4
                                                        color: slot.cAcc
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Text {
                                                            id: actGlobLbl
                                                            anchors.centerIn: parent
                                                            text: "ACTIVE"
                                                            color: (slot.item && slot.item.light) ? "#ffffff" : "#09090b"
                                                            font.family: root.fontSans; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 0.8
                                                        }
                                                    }
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: slot.item
                                                          ? ((slot.item.tagline || "") + (slot.item.cursorName ? ("  ·  Cursor: " + slot.item.cursorName) : ""))
                                                          : ""
                                                    color: Qt.rgba(slot.cFg.r, slot.cFg.g, slot.cFg.b, 0.70)
                                                    font.family: root.fontSans
                                                    font.pixelSize: 12
                                                }
                                            }

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: [slot.cBg, slot.cView, slot.cSurf, slot.cAcc]
                                                    Rectangle {
                                                        required property color modelData
                                                        width: 26; height: 7; radius: 2
                                                        color: modelData
                                                        border.width: 1
                                                        border.color: Qt.rgba(slot.cFg.r, slot.cFg.g, slot.cFg.b, 0.22)
                                                    }
                                                }
                                            }
                                        }

                                        // === 3) CURSOR TAB: Default (Global Theme) + Xcursor PNGs ===
                                        Column {
                                            visible: root.activeTab === "cursors"
                                            anchors.centerIn: parent
                                            spacing: 18
                                            opacity: Math.max(0.25, slot.weight)

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 196; height: 128; radius: 8
                                                color: "#16161c"
                                                border.width: slot.isApplied ? 2 : 1
                                                border.color: slot.isApplied ? "#ffffff" : "#30ffffff"
                                                clip: true

                                                Rectangle {
                                                    anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                    width: parent.width * 0.5
                                                    color: "#e8e8ee"
                                                }

                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 74; height: 74
                                                    source: (slot.item && slot.item.preview) ? ("file://" + slot.item.preview) : ""
                                                    fillMode: Image.PreserveAspectFit
                                                    smooth: true
                                                    cache: true
                                                }

                                                Rectangle {
                                                    visible: Boolean(slot.item && slot.item.isDefault)
                                                    anchors.top: parent.top; anchors.left: parent.left
                                                    anchors.margins: 7
                                                    height: 18; width: defTag.implicitWidth + 10; radius: 4
                                                    color: "#dd0b0c12"
                                                    border.width: 1; border.color: "#44ffffff"
                                                    Text {
                                                        id: defTag
                                                        anchors.centerIn: parent
                                                        text: "AUTO"
                                                        color: "#fafafa"
                                                        font.family: root.fontSans; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1
                                                    }
                                                }

                                                Rectangle {
                                                    visible: slot.isApplied
                                                    anchors.bottom: parent.bottom; anchors.right: parent.right
                                                    anchors.margins: 7
                                                    height: 18; width: actCurLbl.implicitWidth + 10; radius: 4
                                                    color: "#e6fafafa"
                                                    Text {
                                                        id: actCurLbl
                                                        anchors.centerIn: parent
                                                        text: "ACTIVE"
                                                        color: "#09090b"
                                                        font.family: root.fontSans; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 0.8
                                                    }
                                                }
                                            }

                                            Column {
                                                visible: slot.weight > 0.35
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 4
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: slot.item ? slot.item.name : ""
                                                    color: "#fafafa"
                                                    font.family: root.fontSans
                                                    font.pixelSize: 26
                                                    font.weight: Font.Bold
                                                }
                                                Text {
                                                    visible: Boolean(slot.item && slot.item.isDefault && slot.item.tagline)
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: slot.item ? (slot.item.tagline || "") : ""
                                                    color: "#b0b2c0"
                                                    font.family: root.fontSans
                                                    font.pixelSize: 12
                                                }
                                            }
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

                            // Parallelogram outline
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

                // Empty search state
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

            // Tab bar (↓ / S): Lock · Global · Cursor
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
                z: 15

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
                            width: tLbl.implicitWidth + 32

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

            // Confirmation toast after applying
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

            // Search (/)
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

            // Keys: ↑/↓ switch between ribbon and tab bar, ←/→ move inside them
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
                        if (next < root.tabs.length) root.setTab(root.tabs[next].key)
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
                case Qt.Key_1: root.setTab("lock");    event.accepted = true; break
                case Qt.Key_2: root.setTab("global");  event.accepted = true; break
                case Qt.Key_3: root.setTab("cursors"); event.accepted = true; break
                }
            }
        }
    }
}
