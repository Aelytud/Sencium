// sencium: music bar + desktop lyrics
//
// While a player (MPRIS: Spotify, browsers, mpv, ...) is playing, a wide bar
// drops down from the top centre: a thin trapezoid with 45° sides hanging
// from the screen edge, showing title, artist and the time. A click (or the
// pointer resting ~200 ms at the top edge over it) opens the controls;
// buttons keep it open, leaving closes it.
//
// Lyrics (bin/sencium-lyrics, synced from LRCLIB) are a desktop decoration:
// by default they live on the desktop layer, behind your windows, and only
// in the area you pick (both sides, left, right, top or bottom), never in the
// middle. Every line floats in at its own spot, words light up as they are
// sung, and the overlay never takes input.
//
// Settings: Super+Shift+L (bin/sencium-music settings), stored in
// ~/.local/state/sencium/music.json.
//
// Settings keys:  ↑ ↓ / W S  row      ← → / A D  choose
//                 Enter      press    Esc / Q    close
//
// Start: quickshell -n -p config/quickshell/music/shell.qml (autostart)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-lyrics"

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string sans: installedFonts.indexOf("Geist") >= 0
                                   ? "Geist"
                                   : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string mono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                   ? "MesloLGS Nerd Font"
                                   : (installedFonts.indexOf("IBM Plex Mono") >= 0 ? "IBM Plex Mono" : "Noto Sans Mono")

    // ── Primary monitor ───────────────────────────────────────────────
    readonly property string xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
    FileView {
        id: kwinOutputFile
        path: root.xdgConfigHome + "/kwinoutputconfig.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: { kwinOutputFile.reload(); screenRecheckTimer.restart() }
    }

    function resolvePrimaryFromKwin(raw) {
        if (!raw) return ""
        let doc
        try { doc = JSON.parse(raw) } catch (e) { return "" }
        if (!Array.isArray(doc)) return ""

        let outputs = null, setups = null
        for (let i = 0; i < doc.length; i++) {
            if (doc[i].name === "outputs") outputs = doc[i].data
            else if (doc[i].name === "setups") setups = doc[i].data
        }
        if (!Array.isArray(outputs) || !Array.isArray(setups)) return ""

        const active = {}
        const activeScreens = Quickshell.screens
        for (let i = 0; i < activeScreens.length; i++)
            active[activeScreens[i].name] = activeScreens[i]
        const activeCount = activeScreens.length

        let bestSetup = null, bestScore = -1
        for (let i = 0; i < setups.length; i++) {
            const s = setups[i]
            if (!Array.isArray(s.outputs)) continue
            const enabled = []
            let allMatch = true, posMatches = 0
            for (let j = 0; j < s.outputs.length; j++) {
                const so = s.outputs[j]
                if (so.enabled === false) continue
                const out = outputs[so.outputIndex]
                const cname = out && out.connectorName ? out.connectorName : ""
                if (!cname || !active[cname]) { allMatch = false; break }
                enabled.push({ cname: cname, prio: Number(so.priority !== undefined ? so.priority : 999999) })
                const sc = active[cname]
                if (so.position && sc.x === so.position.x && sc.y === so.position.y)
                    posMatches++
            }
            if (!allMatch || enabled.length === 0) continue
            let score = (enabled.length === activeCount ? 100 : enabled.length * 10)
                      + posMatches * 2 + (s.lidClosed ? 0 : 1)
            if (score > bestScore) { bestScore = score; bestSetup = enabled }
        }
        if (!bestSetup || !bestSetup.length) return ""

        bestSetup.sort((a, b) => a.prio - b.prio)
        return bestSetup[0].cname
    }

    function resolvePrimaryFromKscreen(raw) {
        if (!raw) return ""
        let doc
        try { doc = JSON.parse(raw) } catch (e) { return "" }
        const outs = doc && Array.isArray(doc.outputs) ? doc.outputs : []
        let best = null, bestPrio = 999999, fallback = ""
        for (let i = 0; i < outs.length; i++) {
            const o = outs[i]
            if (!o.enabled || !o.connected || !o.name) continue
            if (!fallback) fallback = o.name
            const p = Number(o.priority)
            if (p > 0 && p < bestPrio) { bestPrio = p; best = o.name }
        }
        return best || fallback
    }

    property string kwinPrimaryName: resolvePrimaryFromKwin(kwinOutputFile.text())
    property string kscreenPrimaryName: ""
    readonly property string primaryScreenName: kscreenPrimaryName || kwinPrimaryName
    readonly property var targetScreen: {
        const ss = Quickshell.screens
        if (!ss.length) return null
        if (primaryScreenName) {
            for (let i = 0; i < ss.length; i++) {
                if (ss[i].name === primaryScreenName) return ss[i]
            }
        }
        return ss[0]
    }

    Process {
        id: kscreenProc
        running: true
        command: ["kscreen-doctor", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = root.resolvePrimaryFromKscreen(text)
                if (name) root.kscreenPrimaryName = name
            }
        }
    }
    Timer {
        id: screenRecheckTimer
        interval: 250
        onTriggered: {
            root.kwinPrimaryName = root.resolvePrimaryFromKwin(kwinOutputFile.text())
            if (!kscreenProc.running) kscreenProc.running = true
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() { screenRecheckTimer.restart() }
    }

    // ── Settings ──────────────────────────────────────────────────────
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/sencium"
    readonly property var defaults: ({ island: "on", lyrics: "on", layer: "desktop", area: "sides",
                                       size: "m", style: "mixed", motion: "float", offset: 0 })
    property var cfg: {
        let saved = {}
        try { saved = JSON.parse(cfgFile.text() || "{}") } catch (e) {}
        return Object.assign({}, defaults, saved)
    }
    function setCfg(key, value) {
        const c = Object.assign({}, cfg)
        c[key] = value
        cfg = c
        cfgFile.setText(JSON.stringify(c, null, 2) + "\n")
    }
    Process { running: true; command: ["mkdir", "-p", root.stateDir] }
    FileView { id: cfgFile; path: root.stateDir + "/music.json"; blockLoading: true; printErrors: false }

    readonly property bool lyricsOn: cfg.lyrics === "on"
    function toggleLyrics() { setCfg("lyrics", lyricsOn ? "off" : "on") }

    property bool settingsOpen: false
    IpcHandler {
        target: "music"
        function settings(): void { root.settingsOpen = !root.settingsOpen }
        function lyrics(): void { root.toggleLyrics() }
    }

    // ── Player ────────────────────────────────────────────────────────
    readonly property var players: Mpris.players.values
    property var lastPlayer: null
    readonly property var player: {
        const ps = players
        let best = null
        for (let i = 0; i < ps.length; i++) {
            const p = ps[i]
            if (p.isPlaying && (!best || p.identity === "Spotify"))
                best = p
        }
        if (best)
            return best
        if (lastPlayer && ps.indexOf(lastPlayer) >= 0)
            return lastPlayer
        return ps.length ? ps[0] : null
    }
    onPlayerChanged: if (player && player.isPlaying) lastPlayer = player
    onShownChanged: if (!shown) expanded = false

    readonly property bool playing: !!player && player.isPlaying
    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string album: player ? (player.trackAlbum || "") : ""
    readonly property string art: player ? (player.trackArtUrl || "") : ""
    readonly property real length: player ? Math.max(0, player.length || 0) : 0
    readonly property string trackKey: artist + "\n" + title

    // Position and a clock for the motion, read every frame while needed.
    property real pos: 0
    property real clock: 0
    FrameAnimation {
        running: root.player !== null && (root.drop > 0 || root.lyricsVisible || root.settingsOpen)
        onTriggered: {
            root.clock += frameTime
            root.pos = root.player ? root.player.position : 0
            root.updateLine()
        }
    }

    // ── Bar state ─────────────────────────────────────────────────────
    // Shown while playing; after a pause it stays 6 s, then slides away.
    property bool pausedLong: true
    property bool hovered: false
    property bool expanded: false
    readonly property bool shown: cfg.island === "on" && !!player && title !== ""
                                  && (playing || !pausedLong || hovered || settingsOpen)
    property real drop: shown ? 1 : 0
    Behavior on drop { NumberAnimation { duration: 420; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }

    onPlayingChanged: {
        if (playing) { pausedLong = false; hideTimer.stop() }
        else hideTimer.restart()
    }
    onTrackKeyChanged: fetchDelay.restart()
    Timer { id: hideTimer; interval: 6000; onTriggered: root.pausedLong = !root.playing }

    function fmt(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    // ── Lyrics data ───────────────────────────────────────────────────
    property string lyricsFor: ""
    property string lyricsState: ""       // loading | ok | plain | none
    property var timed: []                // [{start, next, sungEnd, text, words:[{w,s,e}]}]
    property int curIdx: -1
    readonly property bool lyricsVisible: lyricsOn && lyricsState === "ok" && !!player

    Timer { id: fetchDelay; interval: 450; onTriggered: root.fetchLyrics() }

    function fetchLyrics() {
        timed = []; curIdx = -1; slotLine = [-1, -1, -1]
        if (!title) { lyricsState = ""; return }
        lyricsFor = trackKey
        lyricsState = "loading"
        lyricsProc.running = false
        lyricsProc.command = [backend, "--artist", artist, "--title", title,
                              "--album", album, "--duration", String(length)]
        lyricsProc.running = true
    }

    Process {
        id: lyricsProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.lyricsFor !== root.trackKey)
                    return
                let res = null
                try { res = JSON.parse(text) } catch (e) {}
                if (!res || !res.ok || !res.synced || !res.lines.length) {
                    root.lyricsState = res && res.ok && res.lines && res.lines.length ? "plain" : "none"
                    return
                }
                root.timed = root.buildTiming(res.lines)
                root.lyricsState = "ok"
            }
        }
    }

    // Words get a share of the line's sung time by length. LRC only has line
    // stamps, so a line is assumed to be sung at about 9 characters a second,
    // never longer than the gap to the next line.
    function buildTiming(lines) {
        const out = []
        for (let i = 0; i < lines.length; i++) {
            const start = lines[i][0]
            const text = String(lines[i][1] || "").trim()
            const next = i + 1 < lines.length ? lines[i + 1][0] : start + 6
            const gap = Math.max(0.3, next - start)
            const dur = Math.max(0.35, Math.min(gap - 0.12, text.length * 0.085 + 0.3))
            const parts = text.length ? text.split(/\s+/) : []
            const total = parts.reduce((a, w) => a + w.length + 1, 0) || 1
            const words = []
            let acc = 0
            for (let j = 0; j < parts.length; j++) {
                const s = start + dur * acc / total
                acc += parts[j].length + 1
                words.push({ w: parts[j], s: s, e: start + dur * acc / total })
            }
            out.push({ start: start, next: next, sungEnd: start + dur, text: text, words: words })
        }
        return out
    }

    readonly property real lead: 0.08 + Number(cfg.offset || 0)

    function updateLine() {
        const t = timed
        if (!t.length || lyricsState !== "ok") {
            if (curIdx !== -1) curIdx = -1
            return
        }
        const p = pos + lead
        let lo = 0, hi = t.length - 1, i = -1
        while (lo <= hi) {
            const m = (lo + hi) >> 1
            if (t[m].start <= p) { i = m; lo = m + 1 } else hi = m - 1
        }
        // Up next, and how long until then (intro, instrumental breaks).
        const nx = i + 1
        breakLeft = nx < t.length ? t[nx].start - p : 0
        nextIdx = nx
        breakLen = nx < t.length ? t[nx].start - (i >= 0 ? t[i].sungEnd : 0) : 0
        // A line goes 1.2 s after it was sung unless the next one is close.
        if (i >= 0 && (!t[i].text || (p > t[i].sungEnd + 1.2 && t[i].next - p > 0.6)))
            i = -1
        // A ping for every word that starts being sung (the ASCII sonar).
        if (i >= 0) {
            const ws = t[i].words
            let w = -1
            for (let k = 0; k < ws.length; k++) if (ws[k].s <= p) w = k
            const key = i * 1000 + w
            if (w >= 0 && key !== lastPing) {
                lastPing = key
                const ps = pings.filter(q => clock - q.t < 3)
                ps.push({ slot: i % 3, wi: w, t: clock, em: ws[w].w.length >= 6 })
                pings = ps
            }
        }
        if (i !== curIdx) {
            curIdx = i
            if (i >= 0) {
                const s = slotLine.slice()
                s[i % 3] = i
                slotLine = s
            }
        }
    }

    // Three line slots take turns, so a line can drift away while the next
    // one comes in.
    property var slotLine: [-1, -1, -1]
    property real breakLeft: 0
    property int nextIdx: 0
    property real breakLen: 0
    property int lastPing: -1
    property var pings: []

    // Where line n floats, inside the chosen area only. Side lines are turned
    // towards the middle of the screen; top and bottom lines tilt back.
    // Returns fractions of the screen: block left edge, vertical centre, width.
    function placeFor(n) {
        const area = cfg.area
        const ys = [0.24, 0.52, 0.76, 0.38, 0.64, 0.30, 0.70]
        if (area === "top" || area === "bottom") {
            const xs = [0.30, 0.70, 0.50]
            const base = area === "top" ? [0.12, 0.19, 0.155] : [0.80, 0.87, 0.835]
            return { cx: xs[n % 3], y: base[n % 3], w: 0.40, align: "center",
                     yaw: 0, pitch: area === "top" ? -10 : 10 }
        }
        let side = area
        if (area === "sides") side = n % 2 ? "right" : "left"
        const y = ys[(area === "sides" ? n >> 1 : n) % ys.length]
        return side === "left"
            ? { cx: 0.05 + 0.13, y: y, w: 0.26, align: "left",  yaw: 14,  pitch: 0 }
            : { cx: 0.95 - 0.13, y: y, w: 0.26, align: "right", yaw: -14, pitch: 0 }
    }

    // ── Small parts ───────────────────────────────────────────────────
    component IconBtn: Item {
        id: ib
        property string kind: "play"
        signal clicked()
        width: 34; height: 30
        readonly property color ink: hov.hovered ? "#ffffff" : "#c8c8d0"

        Rectangle {
            anchors.fill: parent
            color: hov.hovered ? "#1fffffff" : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: ib.clicked() }

        Shape {
            anchors.centerIn: parent
            width: 14; height: 14
            visible: ib.kind !== "pause"
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillColor: ib.ink
                startX: ib.kind === "prev" ? 14 : (ib.kind === "next" ? 0 : 2); startY: 1
                PathLine { x: ib.kind === "prev" ? 4 : (ib.kind === "next" ? 10 : 13); y: 7 }
                PathLine { x: ib.kind === "prev" ? 14 : (ib.kind === "next" ? 0 : 2); y: 13 }
                PathLine { x: ib.kind === "prev" ? 14 : (ib.kind === "next" ? 0 : 2); y: 1 }
            }
            Rectangle {
                visible: ib.kind === "prev" || ib.kind === "next"
                x: ib.kind === "prev" ? 1 : 11; y: 1; width: 2; height: 12
                color: ib.ink
            }
        }
        Row {
            anchors.centerIn: parent
            spacing: 4
            visible: ib.kind === "pause"
            Rectangle { width: 4; height: 13; color: ib.ink }
            Rectangle { width: 4; height: 13; color: ib.ink }
        }
    }

    component Bars: Row {
        id: bars
        property real amp: 1
        spacing: 2
        height: 14
        Repeater {
            model: 4
            Rectangle {
                required property int index
                anchors.bottom: parent ? parent.bottom : undefined
                width: 2.5
                height: 3 + (root.playing ? bars.amp * 10 * Math.abs(Math.sin(root.clock * (2.1 + index * 0.73) + index * 1.7)) : 0)
                color: "#fafafa"
            }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string label: ""
        property bool on: false
        signal clicked()
        width: pillText.implicitWidth + 20
        height: 22
        color: on ? "#fafafa" : (pillHov.hovered ? "#1fffffff" : "transparent")
        border.width: 1
        border.color: on ? "#fafafa" : "#66ffffff"
        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.on ? "#09090b" : "#c8c8d0"
            font.family: root.mono
            font.pixelSize: 9
            font.weight: Font.DemiBold
            font.letterSpacing: 1.4
        }
        HoverHandler { id: pillHov; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: pill.clicked() }
    }

    // ── Bar ───────────────────────────────────────────────────────────
    PanelWindow {
        id: barWin
        screen: root.targetScreen
        anchors.top: true
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: 600
        implicitHeight: 72
        color: "transparent"
        visible: root.drop > 0.001
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sencium-music"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: island }

        Item {
            id: island

            // One shape, one slant: a trapezoid hanging from the screen edge,
            // both sides at 45°, compact or expanded.
            // Compact it is narrow; opened it widens for the controls.
            property real w: root.expanded ? 440 : 280
            Behavior on w { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }
            readonly property real compactH: 20
            readonly property real fullH: 64
            property real h: root.expanded ? fullH : compactH
            Behavior on h { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }

            width: w
            height: h
            x: Math.round((barWin.width - width) / 2)
            y: -(h + 2) * (1 - root.drop)

            // Opens on a click, or when the pointer rests ~200 ms against the
            // very top edge of the screen over the bar. Leaving closes it.
            HoverHandler {
                onHoveredChanged: {
                    root.hovered = hovered
                    if (hovered) collapseTimer.stop()
                    else { edgeTimer.stop(); collapseTimer.restart() }
                }
                onPointChanged: {
                    if (!hovered || root.expanded) return
                    if (point.position.y <= 3) { if (!edgeTimer.running) edgeTimer.restart() }
                    else edgeTimer.stop()
                }
            }
            // A click only ever opens it (so pressing a button inside never
            // folds it away); it closes when the pointer leaves.
            TapHandler { onTapped: root.expanded = true }
            Timer { id: edgeTimer; interval: 200; onTriggered: root.expanded = true }
            Timer { id: collapseTimer; interval: 450; onTriggered: root.expanded = false }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "#ff05050a"
                    strokeColor: "#38ffffff"
                    strokeWidth: 1
                    joinStyle: ShapePath.MiterJoin
                    startX: 0; startY: -1
                    PathLine { x: island.h; y: island.h - 0.5 }
                    PathLine { x: island.w - island.h; y: island.h - 0.5 }
                    PathLine { x: island.w; y: -1 }
                }
            }

            Item {
                id: body
                anchors.fill: parent
                clip: true

                // Line 1 (always): title · artist (scrolls when too long) .. time  bars
                Item {
                    id: marqueeBox
                    anchors.left: parent.left
                    anchors.leftMargin: 24
                    anchors.right: timeRow.left
                    anchors.rightMargin: 12
                    // Kept clear of the bar's bottom border line, so neither
                    // the clip nor the edge fades ever cover it.
                    height: island.compactH - 2
                    clip: true

                    readonly property real gap: 40
                    readonly property bool scrolls: one.implicitWidth > width
                    readonly property real loopW: one.implicitWidth + gap

                    // The text and a copy one gap behind it: moving by exactly
                    // one copy and starting over is seamless.
                    Row {
                        id: marquee
                        height: parent.height
                        spacing: marqueeBox.gap
                        Row {
                            id: one
                            height: parent.height
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.title
                                color: "#ffffff"
                                font.family: root.sans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.artist
                                color: "#9a9aa6"
                                font.family: root.sans
                                font.pixelSize: 12
                                renderType: Text.QtRendering
                            }
                        }
                        Row {
                            visible: marqueeBox.scrolls
                            height: parent.height
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.title
                                color: "#ffffff"
                                font.family: root.sans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.artist
                                color: "#9a9aa6"
                                font.family: root.sans
                                font.pixelSize: 12
                                renderType: Text.QtRendering
                            }
                        }
                    }

                    // Soft edges while it scrolls (the bar is opaque, so fading
                    // to its colour is enough).
                    Rectangle {
                        visible: marqueeBox.scrolls
                        width: 12; height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#ff05050a" }
                            GradientStop { position: 1; color: "#0005050a" }
                        }
                    }
                    Rectangle {
                        visible: marqueeBox.scrolls
                        anchors.right: parent.right
                        width: 12; height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#0005050a" }
                            GradientStop { position: 1; color: "#ff05050a" }
                        }
                    }

                    // Rest at the start, then glide one full copy at a steady
                    // 34 px/s, over and over.
                    SequentialAnimation {
                        id: marqueeAnim
                        running: marqueeBox.scrolls && root.drop > 0
                        loops: Animation.Infinite
                        PropertyAction { target: marquee; property: "x"; value: 0 }
                        PauseAnimation { duration: 2200 }
                        NumberAnimation {
                            target: marquee; property: "x"
                            from: 0; to: -marqueeBox.loopW
                            duration: marqueeBox.loopW / 34 * 1000
                        }
                    }
                    onScrollsChanged: { marquee.x = 0; if (scrolls) marqueeAnim.restart() }
                    Connections {
                        target: root
                        function onTrackKeyChanged() { marquee.x = 0; if (marqueeBox.scrolls) marqueeAnim.restart() }
                    }
                }
                Row {
                    id: timeRow
                    anchors.right: parent.right
                    anchors.rightMargin: 24
                    height: island.compactH
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.fmt(root.pos) + " / " + root.fmt(root.length)
                        color: "#c8c8d0"
                        font.family: root.mono
                        font.pixelSize: 11
                    }
                    Bars { anchors.verticalCenter: parent.verticalCenter; amp: 0.6; height: 10 }
                }

                // Line 2 (expanded): seek bar, controls, lyrics, settings.
                Item {
                    y: island.compactH
                    width: parent.width
                    height: island.fullH - island.compactH
                    opacity: root.expanded ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: root.expanded ? 220 : 80 } }

                    Item {
                        id: seek
                        x: 34
                        width: parent.width - 68
                        y: 0
                        height: 10
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: "#26ffffff" }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.length > 0 ? parent.width * Math.min(1, root.pos / root.length) : 0
                            height: seekHov.hovered ? 4 : 2
                            color: "#fafafa"
                        }
                        HoverHandler { id: seekHov; cursorShape: root.player && root.player.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler {
                            onTapped: (ev) => {
                                if (root.player && root.player.canSeek && root.length > 0)
                                    root.player.position = Math.max(0, Math.min(1, ev.position.x / seek.width)) * root.length
                            }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12
                        spacing: 4
                        IconBtn { kind: "prev"; height: 26; opacity: root.player && root.player.canGoPrevious ? 1 : 0.35; onClicked: if (root.player) root.player.previous() }
                        IconBtn { kind: root.playing ? "pause" : "play"; height: 26; onClicked: if (root.player) root.player.togglePlaying() }
                        IconBtn { kind: "next"; height: 26; opacity: root.player && root.player.canGoNext ? 1 : 0.35; onClicked: if (root.player) root.player.next() }
                    }
                    Row {
                        x: 62
                        y: 16
                        spacing: 6
                        Pill {
                            label: "LYRICS"
                            height: 18
                            on: root.lyricsOn
                            opacity: root.lyricsState === "ok" || root.lyricsState === "loading" ? 1 : 0.45
                            onClicked: root.toggleLyrics()
                        }
                    }
                    Pill {
                        anchors.right: parent.right
                        anchors.rightMargin: 62
                        y: 16
                        height: 18
                        label: "SETTINGS"
                        onClicked: { root.expanded = false; root.settingsOpen = true }
                    }
                }
            }
        }
    }

    // ── Lyrics ────────────────────────────────────────────────────────
    // Every line gets a type style (fixed, or mixed line by line): poster,
    // editorial serif, outline, minimal, scattered words, typewriter, or
    // a vertical line along the screen edge. Letters animate one by one
    // and light up as they are sung; when the next line comes, the old
    // one breaks apart and drifts off.
    readonly property var styles: ({
        poster:   { font: "poster", weight: Font.Black,      italic: false, caps: "upper", size: 1.25, track: 0.00,  row: 0.92, roll: -3, emph: true,  mode: "entry", stagger: 0.028, dur: 0.45, kind: "drop" },
        serif:    { font: "serif",  weight: Font.DemiBold,   italic: true,  caps: "none",  size: 1.20, track: 0.00,  row: 1.10, roll: 0,  emph: false, mode: "sung",  stagger: 0,     dur: 0.22, kind: "rise" },
        outline:  { font: "sans",   weight: Font.Black,      italic: false, caps: "upper", size: 1.30, track: 0.02,  row: 0.98, roll: 2,  emph: true,  mode: "entry", stagger: 0.016, dur: 0.50, kind: "outline" },
        thin:     { font: "sans",   weight: Font.Medium,     italic: false, caps: "lower", size: 0.95, track: 0.14,  row: 1.30, roll: 0,  emph: false, mode: "entry", stagger: 0.022, dur: 0.60, kind: "slide" },
        scatter:  { font: "sans",   weight: Font.Black,      italic: false, caps: "none",  size: 1.05, track: -0.01, row: 1.12, roll: 0,  emph: true,  mode: "entry", stagger: 0.030, dur: 0.50, kind: "pop", scatter: true },
        mono:     { font: "mono",   weight: Font.Bold,       italic: false, caps: "lower", size: 0.62, track: 0.02,  row: 1.40, roll: 0,  emph: false, mode: "sung",  stagger: 0,     dur: 0.01, kind: "type" },
        glitch:   { font: "mono",   weight: Font.Bold,       italic: false, caps: "upper", size: 0.92, track: 0.06,  row: 1.25, roll: 0,  emph: true,  mode: "entry", stagger: 0.035, dur: 0.95, kind: "glitch" },
        vertical: { font: "poster", weight: Font.Black,      italic: false, caps: "upper", size: 1.60, track: 0.02,  row: 1.00, roll: 0,  emph: false, mode: "entry", stagger: 0.022, dur: 0.45, kind: "drop", vertical: true }
    })
    readonly property var mixedOrder: ["poster", "serif", "glitch", "outline", "thin", "scatter", "poster", "mono", "vertical", "serif", "glitch", "outline", "scatter", "thin"]
    readonly property int songSeed: Math.floor(hash(trackKey.length * 7.13) * 12)

    // Words songs use all the time get their own font and ASCII art:
    // love floats <3, fire throws sparks up, rain drips, stars twinkle,
    // dance gets an equaliser, never/forever echo away in glitches.
    readonly property var themeWords: ({
        love: "love", loved: "love", loving: "love", lover: "love", heart: "love", hearts: "love", kiss: "love", baby: "love", babe: "love", darling: "love", liebe: "love", herz: "love",
        fire: "fire", burn: "fire", burning: "fire", flame: "fire", flames: "fire", hot: "fire", heat: "fire", light: "fire", lights: "fire", blaze: "fire", feuer: "fire", sun: "fire",
        rain: "rain", tears: "rain", tear: "rain", cry: "rain", crying: "rain", ocean: "rain", sea: "rain", water: "rain", cold: "rain", drown: "rain", storm: "rain", regen: "rain", snow: "rain",
        star: "stars", stars: "stars", night: "stars", sky: "stars", moon: "stars", dream: "stars", dreams: "stars", heaven: "stars", galaxy: "stars", stern: "stars", nacht: "stars", space: "stars",
        dance: "beat", dancing: "beat", music: "beat", party: "beat", move: "beat", beat: "beat", bass: "beat", jump: "beat", shake: "beat", tanz: "beat", rhythm: "beat", club: "beat",
        never: "echo", forever: "echo", always: "echo", alone: "echo", gone: "echo", lost: "echo", ghost: "echo", nie: "echo", immer: "echo", nothing: "echo", goodbye: "echo", away: "echo"
    })
    // Accent font per theme: { font, weight, italic, caps }.
    readonly property var themeFonts: ({
        love:  { font: "serif",  weight: Font.Bold,  italic: true,  caps: "none" },
        fire:  { font: "poster", weight: Font.Black, italic: false, caps: "upper" },
        rain:  { font: "serif",  weight: Font.DemiBold, italic: true, caps: "lower" },
        stars: { font: "serif",  weight: Font.Bold,  italic: true,  caps: "none" },
        beat:  { font: "poster", weight: Font.Black, italic: false, caps: "upper" },
        echo:  { font: "mono",   weight: Font.Bold,  italic: false, caps: "upper" }
    })
    function themeOf(w) {
        const k = w.toLowerCase().replace(/[^a-zäöüß]/g, "")
        return themeWords[k] || ""
    }

    readonly property string ramp: " .:-=+*#%@"
    readonly property string noiseGlyphs: "!<>-_\\/[]{}=+*^?#%@01x$&"

    function hash(n) {
        const v = Math.sin(n * 12.9898 + 78.233) * 43758.5453
        return v - Math.floor(v)
    }
    function styleFor(n, entry) {
        if (n < 0 || !entry) return "poster"
        if (cfg.style && cfg.style !== "mixed" && styles[cfg.style]) return cfg.style
        let s = mixedOrder[(n + songSeed) % mixedOrder.length]
        if (s === "vertical" && (cfg.area === "top" || cfg.area === "bottom" || entry.text.length > 26))
            s = "poster"
        return s
    }
    readonly property string fontPoster: installedFonts.indexOf("Fira Sans Compressed") >= 0 ? "Fira Sans Compressed"
                                         : (installedFonts.indexOf("Fira Sans Condensed") >= 0 ? "Fira Sans Condensed" : sans)
    readonly property string fontSerif: installedFonts.indexOf("Noto Serif Display") >= 0 ? "Noto Serif Display"
                                        : (installedFonts.indexOf("Noto Serif") >= 0 ? "Noto Serif" : "DejaVu Serif")
    function familyFor(f) {
        return f === "poster" ? fontPoster : (f === "serif" ? fontSerif : (f === "mono" ? mono : sans))
    }

    // Recreated when the layer setting changes (a layer surface cannot move
    // between layers).
    Variants {
        model: [root.cfg.layer]
        delegate: PanelWindow {
            id: lyricsWin
            required property var modelData
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            visible: root.lyricsVisible && stage.opacity > 0.001
            WlrLayershell.layer: modelData === "front" ? WlrLayer.Top : WlrLayer.Bottom
            WlrLayershell.namespace: "sencium-lyrics"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Item {
                id: stage
                anchors.fill: parent
                opacity: root.playing && root.lyricsVisible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

                readonly property real fontPx: Math.round(height * (root.cfg.size === "s" ? 0.030 : (root.cfg.size === "l" ? 0.054 : 0.041)))
                readonly property bool calm: root.cfg.motion === "calm"

                // One soft shadow over everything (a layer per line would clip
                // letters that move past the line and make each line read as
                // a block).
                layer.enabled: lyricsWin.visible
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#c8000000"
                    shadowBlur: 0.7
                    shadowVerticalOffset: 3
                }

                // Metrics at 100 px for every family/weight in use; widths are
                // scaled to the letter size.
                FontMetrics { id: fmPoster; font.family: root.fontPoster; font.pixelSize: 100; font.weight: Font.Black }
                FontMetrics { id: fmSerif;  font.family: root.fontSerif;  font.pixelSize: 100; font.italic: true; font.weight: Font.Bold }
                FontMetrics { id: fmBlack;  font.family: root.sans;       font.pixelSize: 100; font.weight: Font.Black }
                FontMetrics { id: fmMedium; font.family: root.sans;       font.pixelSize: 100; font.weight: Font.Medium }
                FontMetrics { id: fmMono;   font.family: root.mono;       font.pixelSize: 100; font.weight: Font.Bold }
                function metrics(f) {
                    if (f.font === "poster") return fmPoster
                    if (f.font === "serif") return fmSerif
                    if (f.font === "mono") return fmMono
                    return f.weight === Font.Medium ? fmMedium : fmBlack
                }

                // ASCII aura (after KronosUI's ascii engine): a drifting
                // character field around each line, and a sonar ring of
                // ramp glyphs from every word as it is sung. Painted at
                // ~15 fps, only in the cells near the lines.
                Canvas {
                    id: aura
                    anchors.fill: parent
                    visible: !stage.calm
                    renderStrategy: Canvas.Cooperative
                    readonly property real cw: 8
                    readonly property real chh: 15

                    Timer {
                        interval: 66; repeat: true
                        running: aura.visible && lyricsWin.visible && root.playing
                        onTriggered: aura.requestPaint()
                    }

                    function h2(x, y) { const v = Math.sin(x * 127.1 + y * 311.7) * 43758.5453; return v - Math.floor(v) }
                    function noise(x, y) {
                        const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi
                        const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf)
                        const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1)
                        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
                    }
                    function fbm(x, y) { return noise(x, y) * 0.6 + noise(x * 2.1, y * 2.1) * 0.4 }
                    // Rect of a line on screen (vertical lines stand on their side).
                    function rectOf(L) {
                        if (L.st && L.st.vertical) {
                            const cx = L.x + L.width / 2, cy = L.y + L.height / 2
                            return { x: cx - L.height / 2, y: cy - L.width / 2, w: L.height, h: L.width }
                        }
                        return { x: L.x, y: L.y, w: L.width, h: L.height }
                    }

                    // Screen position of a point given in line coordinates.
                    function toScreen(L, px, py) {
                        if (L.st && L.st.vertical) {
                            const cx = L.width / 2, cy = L.height / 2, ox = px - cx, oy = py - cy
                            const sgn = L.leftSide ? -1 : 1
                            px = cx - sgn * oy; py = cy + sgn * ox
                        }
                        return { x: px + L.x, y: py + L.y }
                    }
                    function put(ctx, ch, x, y, a) {
                        if (a <= 0.02 || x < 0 || y < 0 || x > width || y > height) return
                        ctx.globalAlpha = Math.min(1, a)
                        ctx.fillText(ch, x, y)
                    }

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)
                        ctx.font = "12px \"" + root.mono + "\""
                        ctx.fillStyle = "#ffffff"
                        ctx.textBaseline = "top"
                        const t = root.clock
                        const R = root.ramp
                        for (let k = 0; k < 3; k++) {
                            const L = lineRep.itemAt(k)
                            if (!L || !L.visible) continue
                            const fade = (1 - L.gone) * Math.min(1, L.age * 1.5)
                            if (fade < 0.03) continue
                            const r = rectOf(L)
                            const mx = 170, my = 90
                            const x0 = Math.max(0, r.x - mx), x1 = Math.min(width, r.x + r.w + mx)
                            const y0 = Math.max(0, r.y - my), y1 = Math.min(height, r.y + r.h + my)
                            for (let y = Math.floor(y0 / chh) * chh; y < y1; y += chh) {
                                for (let x = Math.floor(x0 / cw) * cw; x < x1; x += cw) {
                                    const dx = x < r.x ? (r.x - x) / mx : (x > r.x + r.w ? (x - r.x - r.w) / mx : 0)
                                    const dy = y < r.y ? (r.y - y) / my : (y > r.y + r.h ? (y - r.y - r.h) / my : 0)
                                    const d = Math.sqrt(dx * dx + dy * dy)
                                    if (d >= 1) continue
                                    const v = fbm(x * 0.011 + t * 0.22, y * 0.02 - t * 0.15)
                                    if (v < 0.5) continue
                                    ctx.globalAlpha = Math.pow(1 - d, 1.4) * fade * Math.min(1, (v - 0.5) * 3) * 0.42
                                    ctx.fillText(R[Math.min(9, 1 + Math.floor((v - 0.5) * 18))], x, y)
                                }
                            }
                        }
                        for (let n = 0; n < root.pings.length; n++) {
                            const p = root.pings[n]
                            const age = t - p.t
                            if (age > 2.2) continue
                            const L = lineRep.itemAt(p.slot)
                            if (!L || !L.visible) continue
                            const ls = L.layout.letters
                            let sx = 0, sy = 0, c = 0
                            for (let i = 0; i < ls.length; i++)
                                if (ls[i].wi === p.wi) { sx += ls[i].x + ls[i].w / 2; sy += ls[i].y + ls[i].size * 0.6; c++ }
                            if (!c) continue
                            let px = sx / c, py = sy / c
                            if (L.st && L.st.vertical) {
                                const cx = L.width / 2, cy = L.height / 2, ox = px - cx, oy = py - cy
                                const sgn = L.leftSide ? -1 : 1
                                px = cx - sgn * oy; py = cy + sgn * ox
                            }
                            px += L.x; py += L.y
                            const rad = age * (p.em ? 340 : 230)
                            const life = Math.exp(-age * (p.em ? 1.3 : 2.0))
                            const band = p.em ? 22 : 14
                            const bx0 = Math.max(0, px - rad - band), bx1 = Math.min(width, px + rad + band)
                            const by0 = Math.max(0, py - rad - band), by1 = Math.min(height, py + rad + band)
                            for (let y = Math.floor(by0 / chh) * chh; y < by1; y += chh) {
                                for (let x = Math.floor(bx0 / cw) * cw; x < bx1; x += cw) {
                                    const dist = Math.hypot((x - px) * 0.9, y - py)
                                    const off = dist - rad
                                    if (off < -band || off > band) continue
                                    const gg = Math.exp(-(off * off) / (band * 6)) * life
                                    if (gg < 0.06) continue
                                    ctx.globalAlpha = Math.min(1, gg) * 0.75
                                    ctx.fillText(R[Math.min(9, 2 + Math.floor(gg * 8))], x, y)
                                }
                            }
                        }

                        const H = (n) => { const v = Math.sin(n * 12.9898 + 78.233) * 43758.5453; return v - Math.floor(v) }
                        const NZ = root.noiseGlyphs
                        for (let k = 0; k < 3; k++) {
                            const L = lineRep.itemAt(k)
                            if (!L || !L.visible || !L.st) continue
                            const r = rectOf(L)
                            const live = 1 - L.gone
                            // Entry: loose noise glyphs drift in from around the line
                            // and settle into it while the letters decode.
                            if (L.age < 0.8 && L.gone === 0) {
                                const k0 = L.age / 0.8
                                const ease = 1 - Math.pow(1 - k0, 3)
                                const n = Math.min(70, Math.floor(r.w / 14))
                                for (let i = 0; i < n; i++) {
                                    const tx = r.x + H(i * 3.7 + L.lineIdx) * r.w
                                    const ty = r.y + H(i * 5.1 + L.lineIdx) * r.h
                                    const ang = H(i * 9.3 + L.lineIdx) * 6.283
                                    const dist = 60 + H(i * 2.2) * 140
                                    const x = tx + Math.cos(ang) * dist * (1 - ease)
                                    const y = ty + Math.sin(ang) * dist * 0.6 * (1 - ease)
                                    put(ctx, NZ[Math.floor(H(i + Math.floor(t * 18)) * NZ.length)], x, y,
                                        Math.sin(Math.PI * k0) * 0.7)
                                }
                            }
                            // Exit: the line crumbles into ramp glyphs that fall.
                            if (L.gone > 0) {
                                const n = Math.min(160, Math.floor(r.w * r.h / 900))
                                for (let i = 0; i < n; i++) {
                                    const sx = r.x + H(i * 1.3 + L.lineIdx) * r.w
                                    const sy = r.y + H(i * 2.9 + L.lineIdx) * r.h
                                    const gl = Math.max(0, L.gone * 1.4 - H(i * 7.7) * 0.4)
                                    if (gl <= 0 || gl >= 1) continue
                                    put(ctx, R[Math.max(1, Math.round((1 - gl) * 9))],
                                        sx + (H(i * 4.1) - 0.5) * 80 * gl, sy + gl * gl * (120 + H(i * 5.3) * 160), (1 - gl) * 0.8)
                                }
                            }
                            // Song words: ASCII art of their own around the word.
                            const ls = L.layout.letters
                            const seen = {}
                            for (let i = 0; i < ls.length; i++) {
                                const th = ls[i].th
                                if (!th || seen[ls[i].wi]) continue
                                seen[ls[i].wi] = true
                                let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9
                                for (let j = 0; j < ls.length; j++) if (ls[j].wi === ls[i].wi) {
                                    x0 = Math.min(x0, ls[j].x); x1 = Math.max(x1, ls[j].x + ls[j].w)
                                    y0 = Math.min(y0, ls[j].y); y1 = Math.max(y1, ls[j].y + ls[j].size * 1.1)
                                }
                                const c = toScreen(L, (x0 + x1) / 2, (y0 + y1) / 2)
                                const ww = x1 - x0, wh = y1 - y0
                                const amp = live * Math.min(1, L.age * 2)
                                const seed = L.lineIdx * 13 + ls[i].wi
                                if (th === "love") {
                                    // little <3 drifting up and swaying
                                    for (let q = 0; q < 9; q++) {
                                        const ph = (t * 0.35 + H(seed + q)) % 1
                                        const x = c.x + (H(seed * 3 + q) - 0.5) * ww * 1.3 + Math.sin(t * 2 + q) * 10
                                        const y = c.y + wh * 0.3 - ph * wh * 2.6
                                        put(ctx, q % 3 ? "<3" : "♥", x, y, Math.sin(Math.PI * ph) * amp * 0.9)
                                    }
                                } else if (th === "fire") {
                                    // sparks and flame tips rising off the word
                                    for (let q = 0; q < 26; q++) {
                                        const ph = (t * (0.9 + H(seed + q * 2) * 0.8) + H(seed + q)) % 1
                                        const x = c.x + (H(seed * 5 + q) - 0.5) * ww + Math.sin(t * 7 + q * 2.3) * 6 * ph
                                        const y = c.y - wh * 0.45 - ph * wh * 1.6
                                        put(ctx, "^'*.`"[Math.min(4, Math.floor(ph * 5))], x, y, (1 - ph) * amp)
                                    }
                                } else if (th === "rain") {
                                    // drops falling through and below the word
                                    for (let q = 0; q < 30; q++) {
                                        const ph = (t * (0.7 + H(seed + q) * 0.5) + H(seed * 2 + q)) % 1
                                        const x = c.x + (H(seed * 7 + q) - 0.5) * ww * 1.5
                                        const y = c.y - wh * 1.4 + ph * wh * 3.4
                                        put(ctx, ph > 0.92 ? "," : (q % 4 ? "|" : "/"), x, y, Math.sin(Math.PI * ph) * amp * 0.7)
                                    }
                                } else if (th === "stars") {
                                    // a sky of twinkling marks around the word
                                    for (let q = 0; q < 22; q++) {
                                        const ang = H(seed + q * 3) * 6.283, rad = 0.6 + H(seed + q * 5) * 0.9
                                        const x = c.x + Math.cos(ang) * ww * 0.7 * rad
                                        const y = c.y + Math.sin(ang) * wh * 1.4 * rad
                                        const tw = Math.pow(Math.max(0, Math.sin(t * (1.5 + H(q) * 2) + q * 1.7)), 3)
                                        put(ctx, tw > 0.7 ? "*" : (tw > 0.3 ? "+" : "."), x, y, (0.2 + tw * 0.8) * amp)
                                    }
                                } else if (th === "beat") {
                                    // an equaliser under the word
                                    const cols = Math.max(6, Math.floor(ww / cw))
                                    for (let q = 0; q < cols; q++) {
                                        const lvl = Math.abs(Math.sin(t * (3 + H(seed + q) * 4) + q * 0.9)) * 5
                                        const x = c.x - ww / 2 + q * cw
                                        for (let b = 0; b < lvl; b++)
                                            put(ctx, b > 3 ? "=" : "#", x, c.y + wh * 0.7 + (4 - b) * (chh * 0.75), amp * (0.35 + b * 0.12))
                                    }
                                } else if (th === "echo") {
                                    // the word repeated in fading noise copies
                                    const txt = ls.filter(z => z.wi === ls[i].wi).map(z => z.ch).join("")
                                    for (let e = 1; e <= 3; e++) {
                                        let ghost = ""
                                        for (let z = 0; z < txt.length; z++)
                                            ghost += H(z + e * 9 + Math.floor(t * 6)) < 0.3 + e * 0.15 ? NZ[Math.floor(H(z * 3 + e + Math.floor(t * 12)) * NZ.length)] : txt[z]
                                        ctx.font = "bold 14px \"" + root.mono + "\""
                                        put(ctx, ghost, c.x - ww / 2 + e * 14, c.y + wh * 0.4 + e * 18, amp * (0.6 - e * 0.15))
                                        ctx.font = "12px \"" + root.mono + "\""
                                    }
                                }
                            }
                        }
                    }
                }

                Repeater {
                    id: lineRep
                    model: 3
                    delegate: Item {
                        id: line
                        required property int index
                        readonly property int lineIdx: root.slotLine[index]
                        readonly property var entry: lineIdx >= 0 && lineIdx < root.timed.length ? root.timed[lineIdx] : null
                        readonly property bool current: lineIdx >= 0 && lineIdx === root.curIdx
                        readonly property var place: root.placeFor(Math.max(0, lineIdx))
                        readonly property string styleName: root.styleFor(lineIdx, entry)
                        readonly property var st: root.styles[styleName]
                        readonly property real maxW: Math.min(stage.width * place.w, stage.fontPx * (place.align === "center" ? 22 : 12))
                        property real gone: 1
                        property real born: 0
                        readonly property real age: root.clock - born

                        onLineIdxChanged: {
                            exitAnim.stop()
                            if (lineIdx < 0) { gone = 1; return }
                            gone = 0
                            born = root.clock
                        }
                        onCurrentChanged: if (!current && lineIdx >= 0 && gone < 1) exitAnim.restart()
                        NumberAnimation { id: exitAnim; target: line; property: "gone"; to: 1; duration: 1100; easing.type: Easing.InOutSine }

                        // Letters with their place, size and sung time.
                        readonly property var layout: {
                            const out = { letters: [], w: 1, h: 1 }
                            if (!entry || !st) return out
                            const fm = stage.metrics(st)
                            const base = stage.fontPx * st.size
                            const cased = (w, caps) => caps === "upper" ? w.toUpperCase() : (caps === "lower" ? w.toLowerCase() : w)
                            let longest = 0
                            for (let i = 1; i < entry.words.length; i++)
                                if (entry.words[i].w.length > entry.words[longest].w.length) longest = i
                            // A contrasting accent for the key word of a line: a
                            // serif word in a poster line, a poster word in a serif
                            // line. Song words always get their theme font.
                            const accentFor = {
                                poster: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                                outline: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                                thin: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                                scatter: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                                serif: { font: "poster", weight: Font.Black, italic: false, caps: "upper" },
                                vertical: { font: "serif", weight: Font.Bold, italic: true, caps: "none" }
                            }[styleName]
                            const words = entry.words.map((wd, i) => {
                                const th = st.vertical ? "" : root.themeOf(wd.w)
                                let f = th ? root.themeFonts[th]
                                      : (accentFor && i === longest && wd.w.length >= 4 && root.hash(lineIdx * 3.7) < 0.75 ? accentFor : null)
                                if (f && f.font === st.font && f.italic === st.italic) f = null
                                const ff = f || st
                                return { text: cased(wd.w, f ? f.caps : st.caps), s: wd.s, e: wd.e, th: th,
                                         fam: ff.font, wt: ff.weight, it: ff.italic, acc: !!f }
                            })
                            for (let i = 0; i < words.length; i++) {
                                const wd = words[i]
                                const wfm = wd.acc ? stage.metrics({ font: wd.fam, weight: wd.wt }) : fm
                                let k = 1
                                if (st.scatter) k = 0.72 + root.hash(lineIdx * 31 + i) * 0.85
                                else if (st.emph) k = (i === longest && wd.text.length >= 4) ? 1.42 : (wd.text.length <= 2 ? 0.8 : 1)
                                if (wd.th) k = Math.max(k, 1.3)
                                else if (wd.acc) k *= 1.12
                                wd.size = Math.round(base * k)
                                wd.idx = i
                                wd.em = (!!st.emph && i === longest && wd.text.length >= 4) || !!wd.th
                                wd.adv = []
                                let w = 0
                                for (let c = 0; c < wd.text.length; c++) {
                                    const a = wfm.advanceWidth(wd.text[c]) * wd.size / 100 * (wd.it && wd.fam === "serif" ? 1.04 : 1)
                                              + (wd.acc ? 0.01 : st.track) * wd.size
                                    wd.adv.push(a)
                                    w += a
                                }
                                wd.w = w
                                wd.rot = st.scatter ? (root.hash(lineIdx * 17 + i) - 0.5) * 16 : 0
                                wd.dy = st.scatter ? (root.hash(lineIdx * 13 + i) - 0.5) * wd.size * 0.35 : 0
                            }
                            const limit = st.vertical ? 1e9 : maxW
                            const rows = []
                            let cur = [], curW = 0
                            for (let i = 0; i < words.length; i++) {
                                const wd = words[i]
                                const space = fm.advanceWidth(" ") * wd.size / 100 * (st.scatter ? 1.25 : 1)
                                if (cur.length && curW + space + wd.w > limit) {
                                    rows.push({ words: cur, w: curW }); cur = []; curW = 0
                                }
                                wd.space = cur.length ? space : 0
                                curW += wd.space + wd.w
                                cur.push(wd)
                            }
                            if (cur.length) rows.push({ words: cur, w: curW })
                            const asc = fm.ascent / 100
                            let top = 0, li = 0, widest = 1
                            for (let r = 0; r < rows.length; r++) {
                                const row = rows[r]
                                const big = Math.max.apply(null, row.words.map(wd => wd.size))
                                const baseline = top + big * asc
                                widest = Math.max(widest, row.w)
                                const width = st.vertical ? row.w : maxW
                                let x = place.align === "left" || st.vertical ? 0
                                      : (place.align === "right" ? width - row.w : (width - row.w) / 2)
                                for (let k = 0; k < row.words.length; k++) {
                                    const wd = row.words[k]
                                    x += wd.space
                                    const n = wd.text.length
                                    for (let c = 0; c < n; c++) {
                                        out.letters.push({
                                            ch: wd.text[c], x: x, y: baseline - wd.size * (wd.acc ? stage.metrics({ font: wd.fam, weight: wd.wt }).ascent / 100 : asc) + wd.dy, size: wd.size,
                                            w: wd.adv[c], rot: wd.rot, wi: wd.idx, em: wd.em,
                                            fam: wd.fam, wt: wd.wt, it: wd.it, th: wd.th,
                                            cs: wd.s + (wd.e - wd.s) * c / n, ce: wd.s + (wd.e - wd.s) * (c + 1) / n,
                                            i: li++
                                        })
                                        x += wd.adv[c]
                                    }
                                }
                                top += big * st.row
                            }
                            out.w = st.vertical ? widest : maxW
                            out.h = Math.max(1, top)
                            return out
                        }

                        readonly property real drift: stage.calm ? 0 : 1
                        readonly property real bob: Math.sin(root.clock * 0.9 + index * 2.1) * 6 * drift

                        width: layout.w
                        height: layout.h
                        // Vertical lines stand along the screen edge on their side.
                        readonly property bool leftSide: place.align === "left" || (place.align === "center" && place.cx < 0.5)
                        x: st && st.vertical
                           ? (leftSide ? stage.width * 0.045 + height / 2 : stage.width * 0.955 - height / 2) - width / 2
                           : (place.align === "left" ? stage.width * (place.cx - place.w / 2)
                              : (place.align === "right" ? stage.width * (place.cx + place.w / 2) - width
                                 : stage.width * place.cx - width / 2))
                        y: (st && st.vertical ? stage.height / 2 - height / 2
                            : Math.max(stage.height * 0.06, Math.min(stage.height * 0.94 - height, place.y * stage.height - height / 2))) + bob
                        visible: !!entry && gone < 1
                        readonly property real arrive: Math.min(1, age / 0.8)
                        scale: stage.calm ? 1
                               : (arrive >= 1 ? 1 : 1 + 1.9 * Math.pow(arrive - 1, 3) + 0.9 * Math.pow(arrive - 1, 2)) * 0.62 + 0.38
                                 + gone * 0.25

                        transform: [
                            Rotation {
                                origin.x: line.width / 2; origin.y: line.height / 2
                                angle: line.st ? (line.st.vertical ? (line.leftSide ? -90 : 90) : line.st.roll * (1 - 0.5 * (stage.calm ? 1 : 0))) : 0
                            },
                            Rotation {
                                origin.x: line.place.align === "left" ? 0 : (line.place.align === "right" ? line.width : line.width / 2)
                                origin.y: line.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: line.st && line.st.vertical ? 0 : line.drift * (line.place.yaw * 0.7 + Math.sin(root.clock * 0.43 + line.index) * 1.5)
                            },
                            Rotation {
                                origin.x: line.width / 2; origin.y: line.height / 2
                                axis { x: 1; y: 0; z: 0 }
                                angle: line.drift * (line.place.pitch + Math.sin(root.clock * 0.31 + line.index * 1.3) * 2)
                            }
                        ]


                        Repeater {
                            model: line.layout.letters
                            delegate: Item {
                                id: glyph
                                required property var modelData
                                readonly property var st: line.st
                                readonly property real now: root.pos + root.lead
                                // a: how far the letter has come in, lit: sung.
                                readonly property real a: !st ? 0
                                    : (st.mode === "entry"
                                       ? Math.max(0, Math.min(1, (line.age - modelData.i * st.stagger) / st.dur))
                                       : Math.max(0, Math.min(1, (now - modelData.cs) / st.dur)))
                                readonly property real lit: Math.max(0, Math.min(1, (now - modelData.cs) / Math.max(0.06, modelData.ce - modelData.cs)))
                                readonly property real ea: 1 - Math.pow(1 - a, 3)
                                readonly property real back: a >= 1 ? 1 : 1 + 3.4 * Math.pow(a - 1, 3) + 2.4 * Math.pow(a - 1, 2)
                                readonly property real bump: lit > 0 && lit < 1 ? Math.sin(Math.PI * lit) : 0
                                // Each letter leaves on its own path when the line ends.
                                readonly property real g: Math.max(0, Math.min(1, line.gone * 1.5 - root.hash(modelData.i + line.lineIdx * 7) * 0.5))
                                readonly property real h1: root.hash(modelData.i * 3.1 + line.lineIdx)
                                readonly property real h2: root.hash(modelData.i * 5.7 + line.lineIdx * 2)
                                readonly property string kind: st ? st.kind : "drop"
                                readonly property real sz: modelData.size
                                readonly property bool wild: !stage.calm
                                readonly property string th: modelData.th || ""
                                // Glitch lines and echo words break up for a frame now and then.
                                readonly property bool flicker: wild && (kind === "glitch" || th === "echo")
                                    && root.hash(Math.floor(root.clock * 9) * 1.37 + modelData.wi * 4.1 + line.lineIdx) < (th === "echo" ? 0.12 : 0.05)
                                // Love beats, beat bounces, fire flickers in height.
                                readonly property real themeScale: !wild ? 1
                                    : th === "love" ? 1 + 0.10 * Math.pow(Math.max(0, Math.sin(root.clock * 5.2)), 8)
                                    : th === "fire" ? 1 + 0.05 * Math.sin(root.clock * 13 + modelData.i * 1.7)
                                    : 1
                                readonly property real themeY: !wild ? 0
                                    : th === "beat" ? -Math.abs(Math.sin(root.clock * 4.2 + modelData.i * 0.55)) * sz * 0.16
                                    : th === "rain" ? Math.sin(root.clock * 1.3 + modelData.i * 0.8) * sz * 0.06
                                    : 0
                                // Decode: noise glyphs that settle into the letter; on
                                // the way out it falls apart down the density ramp.
                                readonly property string shown: {
                                    const ch = modelData.ch
                                    if (!wild || ch === " ") return ch
                                    if (g > 0.12) return root.ramp[Math.max(1, Math.round((1 - g) * 9))]
                                    const nz = k => root.noiseGlyphs[Math.floor(root.hash(modelData.i * 7 + k) * root.noiseGlyphs.length)]
                                    if (kind === "glitch" && a < 1) return nz(Math.floor(root.clock * 26))
                                    if (kind !== "type" && kind !== "rise" && a < 0.7) return nz(Math.floor(root.clock * 22))
                                    if (flicker) return nz(Math.floor(root.clock * 30) + 3)
                                    return ch
                                }
                                // The emphasised word hits harder and shakes while sung.
                                readonly property real hit: (modelData.em ? 0.6 : 0.3) * bump
                                readonly property real shake: wild && modelData.em ? bump * sz * 0.045 : 0
                                // Flying in from the camera: big and turned, settling down.
                                readonly property real zoomIn: wild && kind !== "type" && kind !== "glitch" ? (1 - ea) * (kind === "rise" ? 0.7 : 1.6) : 0

                                x: modelData.x
                                y: modelData.y
                                width: modelData.w
                                height: sz * 1.25

                                opacity: (kind === "type" ? (a > 0 ? 1 : 0)
                                          : kind === "rise" ? ea
                                          : ea * (0.30 + 0.70 * lit)) * (1 - g)
                                scale: (kind === "pop" ? Math.max(0, back) : 1)
                                       * (1 + zoomIn)
                                       * (1 + (kind === "type" ? 0 : hit)) * themeScale
                                       * (wild ? 1 + glyph.g * (glyph.h2 * 1.8 - 0.6) : 1)

                                transform: [
                                    Translate {
                                        x: (glyph.kind === "slide" ? (1 - glyph.ea) * glyph.sz * (glyph.wild ? 2.6 : 0.9) : 0)
                                           + Math.sin(root.clock * 47 + glyph.modelData.i) * glyph.shake
                                           + (glyph.flicker ? (root.hash(Math.floor(root.clock * 30) + glyph.modelData.i) - 0.5) * glyph.sz * 0.5 : 0)
                                           + (glyph.kind === "glitch" && glyph.a < 1 ? (root.hash(Math.floor(root.clock * 20) + glyph.modelData.i * 3) - 0.5) * glyph.sz * 1.2 * (1 - glyph.a) : 0)
                                           + (glyph.wild ? glyph.g * (glyph.h2 - 0.5) * glyph.sz * 5 : 0)
                                        y: (glyph.kind === "drop" || glyph.kind === "outline" ? -(1 - glyph.ea) * glyph.sz * (glyph.wild ? 1.6 : 0.7)
                                            : glyph.kind === "rise" ? (1 - glyph.ea) * glyph.sz * (glyph.wild ? 0.7 : 0.3) : 0)
                                           - (glyph.wild ? 0.18 : 0.06) * glyph.sz * glyph.bump
                                           + Math.cos(root.clock * 53 + glyph.modelData.i) * glyph.shake
                                           + glyph.themeY
                                           + (glyph.wild ? Math.sin(root.clock * 1.5 + glyph.modelData.i * 0.42 + line.index) * glyph.sz * 0.04
                                                           + Math.sin(root.clock * 0.7 + glyph.modelData.wi * 1.9) * glyph.sz * 0.07 : 0)
                                           - (glyph.wild ? glyph.g * (glyph.sz * 1.2 + glyph.h1 * glyph.sz * 3.2) : glyph.g * 10)
                                    },
                                    Rotation {
                                        origin.x: glyph.width / 2; origin.y: glyph.height / 2
                                        angle: glyph.modelData.rot
                                               + ((glyph.kind === "drop" || glyph.kind === "outline") ? (1 - glyph.ea) * (glyph.h1 > 0.5 ? 1 : -1) * (glyph.wild ? 75 : 30) : 0)
                                               + (glyph.kind === "pop" && glyph.wild ? (1 - glyph.ea) * (glyph.h2 - 0.5) * 90 : 0)
                                               + (glyph.wild ? glyph.g * (glyph.h1 - 0.5) * 400
                                                               + Math.sin(root.clock * 0.8 + glyph.modelData.wi * 2.3 + line.index) * 3
                                                               + glyph.bump * (glyph.h2 - 0.5) * 14 : 0)
                                    },
                                    // Letters coming in are turned away in depth too.
                                    Rotation {
                                        origin.x: glyph.width / 2; origin.y: glyph.height / 2
                                        axis { x: 0; y: 1; z: 0 }
                                        angle: glyph.wild && glyph.kind !== "type" && glyph.kind !== "glitch" ? (1 - glyph.ea) * (glyph.h2 > 0.5 ? 80 : -80) + glyph.g * 120 : 0
                                    }
                                ]

                                // Sparks: when a letter is sung, a few flecks burst
                                // out of it and fade.
                                Repeater {
                                    model: glyph.wild && glyph.kind !== "type" ? 4 : 0
                                    Rectangle {
                                        required property int index
                                        readonly property real ang: (glyph.h1 * 6.283) + index * 1.571 + root.hash(glyph.modelData.i * 9 + index) * 0.9
                                        readonly property real dist: glyph.lit * glyph.sz * (0.55 + root.hash(glyph.modelData.i + index * 3) * 0.8)
                                        visible: glyph.lit > 0 && glyph.lit < 1 && glyph.g === 0
                                        width: Math.max(2, glyph.sz * 0.06)
                                        height: width
                                        rotation: 45
                                        color: "#ffffff"
                                        opacity: (1 - glyph.lit) * 0.9
                                        x: glyph.width / 2 + Math.cos(ang) * dist - width / 2
                                        y: glyph.sz * 0.6 + Math.sin(ang) * dist - height / 2
                                    }
                                }

                                Text {
                                    text: glyph.shown
                                    color: glyph.kind === "outline" ? "transparent" : "#ffffff"
                                    style: glyph.kind === "outline" ? Text.Outline : Text.Normal
                                    styleColor: "#ffffff"
                                    font.family: root.familyFor(glyph.modelData.fam || "sans")
                                    font.weight: glyph.modelData.wt || Font.Black
                                    font.italic: !!glyph.modelData.it
                                    font.pixelSize: glyph.sz
                                    renderType: Text.QtRendering
                                }
                                // Outline letters fill in as they are sung.
                                Text {
                                    visible: glyph.kind === "outline"
                                    opacity: glyph.lit
                                    text: glyph.modelData.ch
                                    color: "#ffffff"
                                    font.family: root.familyFor("sans")
                                    font.weight: Font.Black
                                    font.pixelSize: glyph.sz
                                    renderType: Text.QtRendering
                                }
                            }
                        }

                        // Typewriter cursor after the last typed letter.
                        Rectangle {
                            readonly property var lastTyped: {
                                const ls = line.layout.letters
                                const now = root.pos + root.lead
                                let last = null
                                for (let i = 0; i < ls.length; i++) if (ls[i].cs <= now) last = ls[i]
                                return last
                            }
                            visible: !!line.st && line.st.kind === "type" && line.gone < 0.2
                            x: lastTyped ? lastTyped.x + lastTyped.w + 2 : 0
                            y: lastTyped ? lastTyped.y + lastTyped.size * 0.18 : 0
                            width: Math.max(3, stage.fontPx * line.st.size * 0.5)
                            height: (lastTyped ? lastTyped.size : stage.fontPx) * 1.0
                            color: "#ffffff"
                            opacity: Math.sin(root.clock * 7) > 0 ? 0.9 : 0.15
                        }
                    }
                }

                // Intro / instrumental break, where the next line will appear:
                // an ASCII scene (one of six, picked per break), bright up to how
                // far the break has got, with "instrumental" above it.
                Item {
                    id: breakBox
                    readonly property bool on: root.curIdx === -1 && root.lyricsState === "ok" && root.breakLeft > 0.4 && root.breakLen > 5
                                                && (root.nextIdx === 0 || root.breakLen - root.breakLeft > 2.4)
                    readonly property var place: root.placeFor(Math.max(0, root.nextIdx))
                    readonly property real frac: root.breakLen > 0 ? Math.max(0, Math.min(1, 1 - root.breakLeft / root.breakLen)) : 0
                    // 1 while playing, down to 0 in the last 1.2 s.
                    readonly property real live: Math.max(0, Math.min(1, (root.breakLeft - 0.5) / 1.2))
                    opacity: on ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 600 } }
                    width: Math.round(stage.width * place.w * 0.9)
                    height: waveCol.height
                    x: place.align === "right" ? stage.width * (place.cx + place.w / 2) - width
                       : (place.align === "left" ? stage.width * (place.cx - place.w / 2) : stage.width * place.cx - width / 2)
                    y: place.y * stage.height - height / 2

                    readonly property real cellPx: Math.max(12, Math.round(stage.fontPx * 0.5))
                    readonly property int cols: Math.max(16, Math.floor(width / (cellPx * 0.6)))
                    // Every break gets one of six ASCII scenes, all on the same
                    // character grid. The part of the grid left of the progress
                    // is bright, the rest dim; in the last second the scene
                    // dissolves cell by cell.
                    readonly property var kinds: ["spectrum", "tide", "rain", "orbit", "sonar", "contour"]
                    readonly property string kind: kinds[Math.floor(root.hash(root.nextIdx * 3.3 + root.songSeed + 0.5) * kinds.length)]
                    readonly property int nRows: 9
                    readonly property var rows: {
                        const C = cols, R = nRows, mid = (R - 1) / 2
                        const t = root.clock, H = root.hash, RA = root.ramp, NZ = root.noiseGlyphs
                        const beat = Math.pow(Math.max(0, Math.sin(t * Math.PI * 2.0)), 4)
                        const g = []
                        for (let r = 0; r < R; r++) { g.push([]); for (let c = 0; c < C; c++) g[r].push(" ") }
                        const set = (r, c, ch) => { if (r >= 0 && r < R && c >= 0 && c < C) g[r][c] = ch }

                        if (kind === "spectrum") {
                            // mirrored levels, thick in the middle
                            for (let c = 0; c < C; c++) {
                                const u = c / (C - 1)
                                const env = 0.35 + 0.65 * Math.sin(Math.PI * u)
                                const w = 0.5 + 0.5 * Math.sin(c * 0.33 - t * 5.5) * Math.cos(c * 0.11 + t * 1.3)
                                const lv = Math.min(1, env * (0.25 + 0.55 * w + 0.35 * beat + H(c * 1.7 + Math.floor(t * 8)) * 0.25))
                                for (let r = 0; r < R; r++) {
                                    const v = lv * 1.15 - Math.abs(r - mid) / (mid + 0.5)
                                    if (v > 0) set(r, c, RA[Math.min(9, 1 + Math.floor(v * 12))])
                                    else if (r === mid) set(r, c, "-")
                                }
                            }
                        } else if (kind === "tide") {
                            // three swells rolling past, the front one foams
                            const layers = [["~", 0.18, 1.6, 2.2], ["-", 0.11, -1.1, 1.6], ["_", 0.07, 0.7, 1.1]]
                            for (let k = layers.length - 1; k >= 0; k--) {
                                const L = layers[k]
                                for (let c = 0; c < C; c++) {
                                    const y = mid + Math.sin(c * L[1] - t * L[2] + k * 2) * L[3] + (k - 1) * 1.6 + Math.sin(c * 0.05 + t * 0.4) * 0.8
                                    const ry = Math.round(y)
                                    set(ry, c, k === 0 && H(c + Math.floor(t * 6)) < 0.25 + beat * 0.3 ? "*" : L[0])
                                    if (k === 0) for (let r = ry + 1; r < R; r++)
                                        if (H(c * 7 + r * 13 + Math.floor(t * 3)) < 0.35 - (r - ry) * 0.05) set(r, c, r - ry < 2 ? ":" : ".")
                                }
                            }
                        } else if (kind === "rain") {
                            // code rain: bright heads, trails fading down the ramp
                            for (let c = 0; c < C; c += 2) {
                                const sp = 3 + H(c * 3.1) * 7
                                const len = 3 + Math.floor(H(c * 5.3) * 5)
                                const head = (t * sp + H(c) * 40) % (R + len + 4)
                                for (let k = 0; k <= len; k++) {
                                    const r = Math.floor(head) - k
                                    if (k === 0) set(r, c, NZ[Math.floor(H(c + Math.floor(t * 14)) * NZ.length)])
                                    else set(r, c, "%*+=:-."[Math.min(6, Math.floor(k / len * 7))])
                                }
                            }
                        } else if (kind === "orbit") {
                            // two rings spinning in depth, front marks dense, back faint
                            const z = []
                            for (let r = 0; r < R; r++) { z.push([]); for (let c = 0; c < C; c++) z[r].push(-9) }
                            const cx = (C - 1) / 2, rx = Math.min(C * 0.42, R * 3.2)
                            for (let ring = 0; ring < 2; ring++) {
                                const tilt = 0.9 + Math.sin(t * 0.5 + ring * 1.4) * 0.5
                                for (let k = 0; k < 90; k++) {
                                    const a = k / 90 * 6.283 + t * (ring ? -1.1 : 1.4)
                                    let x = Math.cos(a), y = Math.sin(a) * Math.cos(tilt), d = Math.sin(a) * Math.sin(tilt)
                                    if (ring) { const tx = x; x = y; y = tx * 0.9 }
                                    const c = Math.round(cx + x * rx), r = Math.round(mid + y * mid)
                                    if (r < 0 || r >= R || c < 0 || c >= C || d <= z[r][c]) continue
                                    z[r][c] = d
                                    set(r, c, RA[Math.max(1, Math.min(9, Math.round(5 + d * 4.5)))])
                                }
                            }
                            set(Math.round(mid), Math.round(cx), beat > 0.5 ? "@" : "+")
                        } else if (kind === "sonar") {
                            // rings going out from the middle on every beat
                            const cx = (C - 1) / 2
                            for (let r = 0; r < R; r++)
                                for (let c = 0; c < C; c++) {
                                    const d = Math.hypot((c - cx) * 0.55, (r - mid) * 1.05)
                                    let v = 0
                                    for (let k = 0; k < 3; k++) {
                                        const rad = ((t * 6 + k * 7) % 21)
                                        v += Math.exp(-Math.pow(d - rad, 2) / 1.2) * (1 - rad / 21)
                                    }
                                    if (v > 0.12) set(r, c, RA[Math.min(9, 1 + Math.floor(v * 9))])
                                    else if (c % 6 === 0 && r % 2 === 0) set(r, c, ".")
                                }
                        } else {
                            // drifting height lines, like a contour map
                            for (let r = 0; r < R; r++)
                                for (let c = 0; c < C; c++) {
                                    const h = Math.sin(c * 0.09 + t * 0.6) + Math.sin(r * 0.55 - t * 0.45 + c * 0.03) * 0.8
                                              + Math.sin((c + r * 2) * 0.05 - t * 0.3) * 0.9
                                    const f = (h * 2.2) - Math.floor(h * 2.2)
                                    if (f < 0.14) set(r, c, Math.floor(h * 2.2) % 2 ? "#" : ":")
                                    else if (f < 0.2) set(r, c, ".")
                                }
                        }

                        const cut = Math.round(frac * C)
                        return g.map((row, r) => {
                            let str = ""
                            for (let c = 0; c < C; c++)
                                str += row[c] !== " " && H(c * 1.31 + r * 7.7) > live ? " " : row[c]
                            return [str.slice(0, cut), str.slice(cut)]
                        })
                    }

                    Text {
                        id: breakLabel
                        anchors.bottom: waveCol.top
                        anchors.bottomMargin: 4
                        x: breakBox.place.align === "right" ? breakBox.width - width : 0
                        text: "instrumental"
                        color: "#f2f2f6"
                        opacity: 0.85 * breakBox.live
                        font.family: root.fontSerif
                        font.italic: true
                        font.weight: Font.Bold
                        font.pixelSize: Math.round(stage.fontPx * 0.62)
                    }

                    Column {
                        id: waveCol
                        width: parent.width
                        Repeater {
                            model: breakBox.nRows
                            Row {
                                required property int index
                                Text {
                                    text: breakBox.rows[parent.index][0]
                                    color: "#ffffff"
                                    font.family: root.mono
                                    font.weight: Font.Bold
                                    font.pixelSize: breakBox.cellPx
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: Math.round(breakBox.cellPx * 1.05)
                                }
                                Text {
                                    text: breakBox.rows[parent.index][1]
                                    color: "#ffffff"
                                    opacity: 0.3
                                    font.family: root.mono
                                    font.weight: Font.Bold
                                    font.pixelSize: breakBox.cellPx
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: Math.round(breakBox.cellPx * 1.05)
                                }
                            }
                        }
                    }

                }
            }
        }
    }

    // ── Settings (Super+Shift+L) ──────────────────────────────────────
    readonly property var rows: [
        { key: "island", label: "Music bar",    opts: [["on", "Show"], ["off", "Hide"]] },
        { key: "lyrics", label: "Lyrics",       opts: [["on", "On"], ["off", "Off"]] },
        { key: "layer",  label: "Lyrics layer", opts: [["desktop", "On the desktop"], ["front", "Over windows"]] },
        { key: "area",   label: "Lyrics area",  opts: [["sides", "Both sides"], ["left", "Left"], ["right", "Right"], ["top", "Top"], ["bottom", "Bottom"]] },
        { key: "size",   label: "Text size",    opts: [["s", "Small"], ["m", "Medium"], ["l", "Large"]] },
        { key: "style",  label: "Type",         opts: [["mixed", "Mixed"], ["poster", "Poster"], ["serif", "Editorial"], ["outline", "Outline"], ["thin", "Minimal"], ["glitch", "Glitch"]] },
        { key: "motion", label: "Motion",       opts: [["float", "Floating"], ["calm", "Calm"]] },
        { key: "offset", label: "Timing",       opts: [["-", "Earlier"], ["0", "Reset"], ["+", "Later"]] }
    ]
    property int rowIdx: 0
    property int colIdx: 0
    property real openP: settingsOpen ? 1 : 0
    Behavior on openP { NumberAnimation { duration: root.settingsOpen ? 310 : 190; easing.type: root.settingsOpen ? Easing.OutQuint : Easing.InCubic } }

    onSettingsOpenChanged: if (settingsOpen) { rowIdx = 0; colIdx = activeCol(0) }

    function activeCol(r) {
        const row = rows[r]
        if (row.key === "offset") return 1
        const i = row.opts.findIndex(o => o[0] === cfg[row.key])
        return Math.max(0, i)
    }
    function choose(r, c) {
        const row = rows[r]
        const v = row.opts[c][0]
        if (row.key === "offset") {
            const cur = Number(cfg.offset || 0)
            const next = v === "0" ? 0 : Math.max(-2, Math.min(2, cur + (v === "+" ? 0.25 : -0.25)))
            setCfg("offset", next)
        } else {
            setCfg(row.key, v)
        }
    }
    function offsetText() {
        const o = Number(cfg.offset || 0)
        return (o > 0 ? "+" : "") + o.toFixed(2) + " s"
    }

    PanelWindow {
        id: settingsWin
        screen: root.targetScreen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: root.openP > 0.001
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-music-settings"
        WlrLayershell.keyboardFocus: root.settingsOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: "#8a050508"
            opacity: root.openP
            MouseArea { anchors.fill: parent; onClicked: root.settingsOpen = false }
        }

        Item {
            id: panel
            focus: true
            width: 640
            height: content.implicitHeight + 64
            anchors.centerIn: parent
            anchors.verticalCenterOffset: (1 - root.openP) * 18
            opacity: root.openP
            transform: Scale { origin.x: panel.width / 2; origin.y: panel.height / 2; yScale: 0.88 + 0.12 * root.openP }

            MouseArea { anchors.fill: parent }
            ChamferFrame { cut: 22; fill: "#f608080c" }

            Keys.onPressed: (event) => {
                const n = root.rows.length
                const opts = root.rows[root.rowIdx].opts.length
                switch (event.key) {
                case Qt.Key_Escape: case Qt.Key_Q:
                    root.settingsOpen = false; break
                case Qt.Key_Up: case Qt.Key_W:
                    root.rowIdx = (root.rowIdx + n - 1) % n; root.colIdx = root.activeCol(root.rowIdx); break
                case Qt.Key_Down: case Qt.Key_S: case Qt.Key_Tab:
                    root.rowIdx = (root.rowIdx + 1) % n; root.colIdx = root.activeCol(root.rowIdx); break
                case Qt.Key_Left: case Qt.Key_A:
                    root.colIdx = Math.max(0, root.colIdx - 1)
                    if (root.rows[root.rowIdx].key !== "offset") root.choose(root.rowIdx, root.colIdx)
                    break
                case Qt.Key_Right: case Qt.Key_D:
                    root.colIdx = Math.min(opts - 1, root.colIdx + 1)
                    if (root.rows[root.rowIdx].key !== "offset") root.choose(root.rowIdx, root.colIdx)
                    break
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: case Qt.Key_E:
                    root.choose(root.rowIdx, root.colIdx); break
                default:
                    return
                }
                event.accepted = true
            }

            Column {
                id: content
                x: 36
                y: 32
                width: panel.width - 72
                spacing: 6

                Row {
                    spacing: 10
                    SlantMarker { anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: "Music & lyrics"
                        color: "#ffffff"
                        font.family: root.sans
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                    }
                }
                Text {
                    width: parent.width
                    text: !root.player ? "Nothing playing"
                          : (root.title + "  ·  " + root.artist + "  ·  "
                             + (root.lyricsState === "ok" ? "synced lyrics"
                                : root.lyricsState === "loading" ? "looking for lyrics"
                                : root.lyricsState === "plain" ? "lyrics without timing (not shown)"
                                : "no lyrics found"))
                    color: "#8a8a96"
                    font.family: root.mono
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    bottomPadding: 14
                }

                Repeater {
                    model: root.rows
                    Item {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property bool focusedRow: root.rowIdx === index
                        width: content.width
                        height: 42

                        Rectangle {
                            anchors.fill: parent
                            color: rowItem.focusedRow ? "#0fffffff" : "transparent"
                        }
                        Rectangle {
                            visible: rowItem.focusedRow
                            width: 2; height: parent.height
                            color: "#fafafa"
                        }
                        Text {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowItem.modelData.label
                            color: rowItem.focusedRow ? "#ffffff" : "#a1a1aa"
                            font.family: root.sans
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                visible: rowItem.modelData.key === "offset"
                                anchors.verticalCenter: parent.verticalCenter
                                rightPadding: 12
                                text: root.offsetText()
                                color: "#c8c8d0"
                                font.family: root.mono
                                font.pixelSize: 12
                            }
                            Repeater {
                                model: rowItem.modelData.opts
                                SlantButton {
                                    required property var modelData
                                    required property int index
                                    text: modelData[1]
                                    fontFamily: root.sans
                                    active: rowItem.modelData.key !== "offset" && root.cfg[rowItem.modelData.key] === modelData[0]
                                    focused: rowItem.focusedRow && root.colIdx === index
                                    onClicked: { root.rowIdx = rowItem.index; root.colIdx = index; root.choose(rowItem.index, index) }
                                }
                            }
                        }
                    }
                }

                Text {
                    topPadding: 14
                    text: "↑↓ row   ←→ choose   Enter press   Esc close"
                    color: "#5a5a66"
                    font.family: root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 0.6
                }
            }
        }
    }
}
