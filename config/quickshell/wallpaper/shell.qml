// sencium — wallpaper switcher (Slanted Parallelogram Banner)
//
// Start: quickshell -p <repo>/config/quickshell/wallpaper/shell.qml
//        (Meta+Shift+W, or hold AltGr while opening for wallpapers/Private/)
//
// Keys:  ←/→ / A/D      glide wallpapers    ↑/↓ / W/S   top & bottom menus
//        E / Enter      apply & close       F           toggle favourite
//        Tab / 1-4      all/live/static/fav Shift+Tab   desktop/lock/both
//        /              search filter       R           random pick
//        B              workshop store      Q / Esc     close
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "designs"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-wallpaper"
    readonly property string switcherBin: Quickshell.shellDir + "/../../../bin/sencium-switcher"

    // --- Fonts -------------------------------------------------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (installedFonts.indexOf("IBM Plex Mono") >= 0 ? "IBM Plex Mono" : "Noto Sans Mono")

    readonly property var filters: [
        { key: "all",    label: "All" },
        { key: "live",   label: "Live" },
        { key: "static", label: "Static" },
        { key: "fav",    label: "★ Favs" }
    ]

    readonly property var targets: [
        { key: "desktop", label: "Desktop", detail: "Desktop" },
        { key: "lock",    label: "Lock",    detail: "Lock & login" },
        { key: "both",    label: "Both",    detail: "Desktop & lock" }
    ]

    // --- State -------------------------------------------------------------
    property var walls: []
    property string current: ""
    property string filter: "all"
    property string target: "both"
    property string searchQuery: ""
    property bool searchFocused: false
    property bool privateMode: Quickshell.env("SENCIUM_WALLPAPER_PRIVATE") === "1"

    // Apply animations (shaders/*.frag). Each apply picks one at random, never
    // the one used last time; the last one is remembered across launches.
    readonly property var applyAnimations: ["slantreveal", "ripple", "dots", "scan", "tiles"]
    property string applyAnimation: "slantreveal"
    readonly property string lastAnimFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                           + "/sencium/last-apply-animation"

    FileView {
        id: lastAnim
        path: root.lastAnimFile
        printErrors: false
    }

    function pickApplyAnimation() {
        const last = lastAnim.loaded ? lastAnim.text().trim() : ""
        const pool = applyAnimations.filter(a => a !== last)
        applyAnimation = pool[Math.floor(Math.random() * pool.length)]
        lastAnim.setText(applyAnimation + "\n")
    }
    property bool launchWindowOpen: true
    property bool loaded: false
    property bool closing: false
    property bool applying: false
    property var appliedWall: null
    property string toastText: ""
    property int selectedIndex: -1

    // Open/close and apply animation drivers (0..1)
    property real openProgress: 0.0
    property real applyPart: 0.0
    property real applyExpand: 0.0
    property real applyPhase: 0.0
    property real applyFadeOut: 0.0

    // One MediaPlayer, handed from the selected tile to the apply animation
    readonly property alias sharedPlayer: sharedMediaPlayer
    property var cardVideoSink: null

    MediaPlayer {
        id: sharedMediaPlayer
        loops: MediaPlayer.Infinite
        videoOutput: root.applying ? waveVideoOut : root.cardVideoSink
        onErrorOccurred: (error, errorString) => {
            if (error !== MediaPlayer.NoError) {
                console.warn("sencium-wallpaper MediaPlayer:", errorString)
            }
        }
    }

    readonly property var shown: {
        const q = searchQuery.trim().toLowerCase()
        const out = []
        for (let i = 0; i < walls.length; i++) {
            const w = walls[i]
            if (filter === "fav") {
                if (!w.favorite) continue
            } else if (filter !== "all" && w.kind !== filter) {
                continue
            }
            if (q.length > 0 && w.name.toLowerCase().indexOf(q) < 0) continue
            out.push(w)
        }
        return out
    }

    readonly property int favoriteCount: {
        let n = 0
        for (let i = 0; i < walls.length; i++) {
            if (walls[i] && walls[i].favorite) n++
        }
        return n
    }

    readonly property var selectedWall: (selectedIndex >= 0 && selectedIndex < shown.length)
                                        ? shown[selectedIndex]
                                        : null

    signal revealSelectedRequested(int idx, bool center)

    // --- Helpers -----------------------------------------------------------
    function targetLabel(key) {
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].key === key) return targets[i].label
        }
        return key
    }

    function targetDetail(key) {
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].key === key) return targets[i].detail
        }
        return key
    }

    function prettyName(name) {
        if (!name) return ""
        return name.replace(/[-_]+/g, " ").replace(/\s+/g, " ").trim()
    }

    function fileExt(path) {
        if (!path) return ""
        const dot = path.lastIndexOf(".")
        return dot >= 0 ? path.slice(dot + 1).toUpperCase() : ""
    }

    function formatDuration(secs) {
        if (!secs || secs <= 0) return ""
        const total = Math.round(secs)
        const m = Math.floor(total / 60)
        const s = total % 60
        return m + ":" + (s < 10 ? "0" + s : String(s))
    }

    function selectIndex(idx, center) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        const clamped = Math.max(0, Math.min(shown.length - 1, idx))
        selectedIndex = clamped
        revealSelectedRequested(clamped, !!center)
    }

    function selectIndexSilent(idx) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        const clamped = Math.max(0, Math.min(shown.length - 1, idx))
        if (selectedIndex !== clamped) selectedIndex = clamped
    }

    function moveLinear(delta) {
        if (shown.length === 0) return
        if (selectedIndex < 0) selectIndex(0, true)
        else selectIndex(selectedIndex + delta, false)
    }

    function setFilter(f) {
        if (f === filter) return
        const keepPath = selectedWall ? selectedWall.path : current
        filter = f
        Qt.callLater(() => reselectPath(keepPath, true))
    }

    function cycleFilter() {
        const idx = filters.findIndex(e => e.key === filter)
        setFilter(filters[(idx + 1) % filters.length].key)
    }

    function setTarget(t) {
        if (t === target) return
        target = t
        saver.command = [backend, "target", t]
        saver.startDetached()
    }

    function cycleTarget() {
        const idx = targets.findIndex(e => e.key === target)
        setTarget(targets[(idx + 1) % targets.length].key)
    }

    function reselectPath(path, center) {
        if (shown.length === 0) {
            selectedIndex = -1
            return
        }
        const i = shown.findIndex(w => w.path === path)
        selectedIndex = i >= 0 ? i : 0
        revealSelectedRequested(selectedIndex, !!center)
    }

    function showToast(msg) {
        toastText = msg
        toastHideTimer.restart()
    }

    function toggleFavorite(path) {
        if (!path || closing || applying) return
        const prevIdx = selectedIndex
        let nextFav = false
        let found = false
        const updated = []
        for (let i = 0; i < walls.length; i++) {
            const w = walls[i]
            if (w.path === path) {
                found = true
                nextFav = !w.favorite
                updated.push(Object.assign({}, w, { favorite: nextFav }))
            } else {
                updated.push(w)
            }
        }
        if (!found) return
        walls = updated

        // Keep selection stable (or clamp cleanly if un-favouriting while inside Favs filter)
        if (filter === "fav" && !nextFav) {
            if (shown.length === 0) {
                selectedIndex = -1
            } else {
                const clamped = Math.max(0, Math.min(shown.length - 1, prevIdx))
                selectedIndex = clamped
                revealSelectedRequested(clamped, false)
            }
        }

        favSaver.command = [backend, "favorite", path, "--set", nextFav ? "1" : "0"]
        favSaver.startDetached()
        showToast(nextFav ? "★ Added to Favourites" : "Removed from Favourites")
    }

    function toggleSelectedFavorite() {
        if (selectedWall) toggleFavorite(selectedWall.path)
    }

    function pickRandom() {
        if (shown.length === 0) return
        if (shown.length === 1) {
            selectIndex(0, true)
            return
        }
        let next = selectedIndex
        let guard = 0
        while (next === selectedIndex && guard < 12) {
            next = Math.floor(Math.random() * shown.length)
            guard++
        }
        selectIndex(next, false)
    }

    function enterPrivateMode() {
        if (privateMode) return
        privateMode = true
        loaded = false
        walls = []
        selectedIndex = -1
        privateListProc.running = true
    }

    // Apply: the tile expands to full screen and crossfades into the wallpaper
    function apply(path) {
        if (!path || closing || applying) return
        const wall = shown.find(w => w.path === path) || selectedWall
        appliedWall = wall
        setter.command = [backend, "set", path, "--target", target]

        if (target === "lock") {
            // Desktop wallpaper doesn't change: apply, show the toast and close
            closing = true
            toastText = "Applied to Lock & Login"
            setter.startDetached()
            lockToastOutro.start()
            return
        }

        pickApplyAnimation()
        applying = true
        applySequence.start()
    }

    function applySelected() {
        if (selectedWall) apply(selectedWall.path)
    }

    function close() {
        if (outro.running || applying) return
        closing = true
        outro.start()
    }

    function openWorkshop() {
        if (closing || applying) return
        workshopLauncher.command = [switcherBin, "workshop"]
        workshopLauncher.startDetached()
        Qt.quit()
    }

    onSearchQueryChanged: {
        const keepPath = selectedWall ? selectedWall.path : current
        Qt.callLater(() => reselectPath(keepPath, false))
    }

    // Tight launch-only window (350ms) to detect AltGr already held when clicked/launched.
    // Never reacts to pressing AltGr once the menu is open.
    Timer {
        interval: 350
        running: true
        repeat: false
        onTriggered: root.launchWindowOpen = false
    }

    // --- Backend Processes -------------------------------------------------
    Process {
        id: normalListProc
        command: [root.backend, "list"]
        running: !root.privateMode
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.privateMode) return
                try {
                    const data = JSON.parse(this.text)
                    if (data.target) root.target = data.target
                    root.current = data.current || ""
                    root.walls = data.walls || []
                } catch (e) {
                    console.warn("sencium-wallpaper list failed:", e)
                }
                root.loaded = true
                Qt.callLater(() => root.reselectPath(root.current, true))
            }
        }
    }

    Process {
        id: privateListProc
        command: [root.backend, "list", "--private"]
        running: root.privateMode
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text)
                    if (data.target) root.target = data.target
                    root.current = data.current || ""
                    root.walls = data.walls || []
                } catch (e) {
                    console.warn("sencium-wallpaper list --private failed:", e)
                }
                root.loaded = true
                Qt.callLater(() => root.reselectPath(root.current, true))
            }
        }
    }

    Process { id: setter }
    Process { id: saver }
    Process { id: favSaver }
    Process { id: workshopLauncher }

    Timer {
        id: toastHideTimer
        interval: 1400
        repeat: false
        onTriggered: if (!root.closing) root.toastText = ""
    }

    // --- Animations --------------------------------------------------------
    NumberAnimation {
        id: introAnim
        running: true
        target: root
        property: "openProgress"
        from: 0.0
        to: 1.0
        duration: 310
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: outro
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 190
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    SequentialAnimation {
        id: lockToastOutro
        PauseAnimation { duration: 420 }
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 200
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    // Apply:
    // 1) start the backend right away while the tiles part and the scrim goes
    // 2) the new wallpaper is revealed by a random apply animation (shaders/)
    // 3) our cover fades into the real wallpaper underneath
    SequentialAnimation {
        id: applySequence
        ScriptAction { script: setter.startDetached() }
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "applyPart"
                from: 0.0
                to: 1.0
                duration: 320
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root
                property: "applyExpand"
                from: 0.0
                to: 1.0
                duration: 1150
                easing.type: Easing.Linear
            }
            NumberAnimation {
                target: root
                property: "applyPhase"
                from: 0.0
                to: 3.2
                duration: 1150
                easing.type: Easing.Linear
            }
        }
        NumberAnimation {
            target: root
            property: "applyFadeOut"
            from: 0.0
            to: 1.0
            duration: 280
            easing.type: Easing.InOutCubic
        }
        ScriptAction { script: { sharedMediaPlayer.stop(); Qt.quit() } }
    }

    // --- Apply animation, on the background layer behind panels and windows ---
    PanelWindow {
        id: revealWin
        visible: root.applying && root.appliedWall !== null
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "sencium-wallpaper-reveal"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: waveMediaHost
            anchors.fill: parent

            // Cached thumb fallback only until live/hi-res frame is painted
            Image {
                anchors.fill: parent
                source: root.appliedWall && root.appliedWall.thumb ? "file://" + root.appliedWall.thumb : ""
                sourceSize.width: 520
                fillMode: Image.PreserveAspectCrop
                cache: true
            }

            // Full-res static wallpaper (served instantly from Qt pixmap cache)
            Image {
                anchors.fill: parent
                visible: root.appliedWall !== null && root.appliedWall.kind === "static"
                source: (root.appliedWall && root.appliedWall.kind === "static")
                        ? "file://" + root.appliedWall.path
                        : ""
                sourceSize.width: Math.max(1920, revealWin.width)
                fillMode: Image.PreserveAspectCrop
                cache: true
            }

            // Video output, handed over from sharedMediaPlayer without a restart
            VideoOutput {
                id: waveVideoOut
                anchors.fill: parent
                visible: root.appliedWall !== null && root.appliedWall.kind === "live"
                fillMode: VideoOutput.PreserveAspectCrop
            }
        }

        ShaderEffectSource {
            id: revealTex
            sourceItem: waveMediaHost
            live: revealWin.visible
            hideSource: true
            smooth: true
            visible: false
        }

        ShaderEffect {
            id: revealOverlay
            anchors.fill: parent
            opacity: 1.0 - root.applyFadeOut

            property variant source: revealTex
            property real progress: root.applyExpand
            property real aspect: width / Math.max(1, height)
            property real time: root.applyPhase

            fragmentShader: Qt.resolvedUrl("shaders/" + root.applyAnimation + ".frag.qsb")
        }
    }

    // --- Full-Screen Wayland Picker Overlay (fades away cleanly on Apply) ---
    PanelWindow {
        id: pickerWin
        visible: !root.applying || root.applyPart < 0.99
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-wallpaper"
        WlrLayershell.keyboardFocus: root.applying ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        Item {
            id: keyRoot
            anchors.fill: parent
            focus: true

            Component.onCompleted: forceActiveFocus()

            // Detect AltGr ALREADY HELD at the exact moment the overlay opens (e.g. launcher click)
            HoverHandler {
                blocking: false
                onHoveredChanged: {
                    if (hovered && root.launchWindowOpen && !root.privateMode
                        && (point.modifiers & Qt.GroupSwitchModifier)) {
                        root.enterPrivateMode()
                    }
                }
            }

            SlantedBanner {
                id: bannerView
                anchors.fill: parent
                controller: root
            }

            // Quick Search Bar overlay (press `/` or Ctrl+F)
            Rectangle {
                id: quickSearchBar
                visible: !root.applying && (root.searchFocused || root.searchQuery.length > 0)
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 20
                width: 380
                height: 42
                radius: 6
                color: "#eb111116"
                border.width: 1
                border.color: root.searchFocused ? "#ffffff" : "#34343e"
                opacity: root.openProgress
                z: 90

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "/"
                        color: "#8e8e96"
                        font.family: root.fontMono
                        font.pixelSize: 13
                    }

                    TextInput {
                        id: globalSearchInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 54
                        color: "#f4f4f5"
                        selectionColor: "#40ffffff"
                        font.family: root.fontSans
                        font.pixelSize: 14
                        text: root.searchQuery
                        onTextChanged: if (root.searchQuery !== text) root.searchQuery = text
                        onActiveFocusChanged: root.searchFocused = activeFocus
                        Keys.onEscapePressed: {
                            root.searchQuery = ""
                            root.searchFocused = false
                            keyRoot.forceActiveFocus()
                        }
                        Keys.onReturnPressed: root.applySelected()
                        Keys.onEnterPressed: root.applySelected()
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.shown.length
                        color: "#71717a"
                        font.family: root.fontMono
                        font.pixelSize: 12
                    }
                }
            }

            // Matching slanted parallelogram OLED confirmation pill (e.g. Lock & Login apply)
            Item {
                id: toastWrap
                visible: root.toastText.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.verticalCenter
                anchors.bottomMargin: Math.round(Math.max(380, Math.min(540, parent.height * 0.54)) * 0.5) + 28
                readonly property int pillH: 38
                readonly property real pillSlant: pillH * 0.24
                readonly property int coreW: toastRow.implicitWidth + 30
                width: coreW + pillSlant
                height: pillH
                opacity: root.openProgress
                scale: 0.94 + 0.06 * root.openProgress
                z: 120

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "#e80a0a0f"
                        strokeColor: "#a8ffffff"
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
                        width: 6; height: 11; color: "#fafafa"
                        anchors.verticalCenter: parent.verticalCenter
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.24, 0, 1.5,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                        }
                    }
                    Text {
                        text: root.toastText
                        color: "#fafafa"
                        font.family: root.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // ONLY catch release of an AltGr key that was already held during launch (350ms window).
            // Pressing AltGr inside the menu does nothing.
            Keys.onReleased: event => {
                if (root.launchWindowOpen && !root.privateMode
                    && (event.key === Qt.Key_AltGr || event.key === Qt.Key_Mode_switch)) {
                    root.enterPrivateMode()
                    event.accepted = true
                }
            }

            Keys.onPressed: event => {
                if (root.applying) {
                    event.accepted = true
                    return
                }

                if ((event.key === Qt.Key_Slash && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                    || (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier))) {
                    root.searchFocused = true
                    globalSearchInput.forceActiveFocus()
                    event.accepted = true
                    return
                }

                if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return

                if (bannerView.handleKey(event)) {
                    event.accepted = true
                    return
                }

                switch (event.key) {
                case Qt.Key_Escape:
                    if (root.searchQuery.length > 0) root.searchQuery = ""
                    else root.close()
                    event.accepted = true
                    break
                case Qt.Key_Q:
                    root.close()
                    event.accepted = true
                    break
                case Qt.Key_Return:
                case Qt.Key_Enter:
                case Qt.Key_E:
                    root.applySelected()
                    event.accepted = true
                    break
                case Qt.Key_Tab:
                    root.cycleFilter()
                    event.accepted = true
                    break
                case Qt.Key_Backtab:
                    root.cycleTarget()
                    event.accepted = true
                    break
                case Qt.Key_1:
                    root.setFilter("all")
                    event.accepted = true
                    break
                case Qt.Key_2:
                    root.setFilter("live")
                    event.accepted = true
                    break
                case Qt.Key_3:
                    root.setFilter("static")
                    event.accepted = true
                    break
                case Qt.Key_4:
                    root.setFilter("fav")
                    event.accepted = true
                    break
                case Qt.Key_F:
                    root.toggleSelectedFavorite()
                    event.accepted = true
                    break
                case Qt.Key_R:
                    root.pickRandom()
                    event.accepted = true
                    break
                case Qt.Key_B:
                    root.openWorkshop()
                    event.accepted = true
                    break
                case Qt.Key_Home:
                    root.selectIndex(0, false)
                    event.accepted = true
                    break
                case Qt.Key_End:
                    root.selectIndex(root.shown.length - 1, false)
                    event.accepted = true
                    break
                case Qt.Key_PageUp:
                    root.moveLinear(-5)
                    event.accepted = true
                    break
                case Qt.Key_PageDown:
                    root.moveLinear(5)
                    event.accepted = true
                    break
                }
            }
        }
    }
}
