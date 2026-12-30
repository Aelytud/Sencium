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
// Settings: a page of the settings menu (Super+Shift+D), stored in
// ~/.local/state/sencium/music.json.
//
// Settings keys:  ↑ ↓ / W S  row      ← → / A D  choose
//                 Enter      press    Esc / Q    close
//
// Start: quickshell -n -p config/quickshell/music/shell.qml (autostart)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "common"
import "common/Plate.js" as Outline
import "Sources.js" as Sources
import "Drift.js" as Drift
import "Timing.js" as Timing
import "Variation.js" as Variation
import "Options.js" as Options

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
        // Without monitors Qt offers a placeholder without a name. A window
        // put on it stays invisible after they return.
        const ss = Quickshell.screens.filter(s => s && s.name)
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
    property var cfg: Options.read(cfgFile.text())
    function setCfg(key, value) { cfgFile.setText(JSON.stringify(Object.assign({}, cfg, { [key]: value }), null, 2) + "\n") }
    // The settings menu writes the same file
    function load() {
        if (!cfg) return    // still starting, the binding reads the file
        const next = Options.read(cfgFile.text())
        if (next.contrast !== cfg.contrast) portalStopped = false
        const refetch = next.align !== cfg.align
        cfg = next
        if (refetch) commitTrack()
    }
    Process { running: true; command: ["mkdir", "-p", root.stateDir] }
    FileView { id: cfgFile; path: root.stateDir + "/music.json"; blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: root.load()
        onSaved: root.load()
    }

    readonly property bool lyricsOn: cfg.lyrics === "on"
    function toggleLyrics() { setCfg("lyrics", lyricsOn ? "off" : "on") }

    property bool hasCoverTint: false
    IpcHandler {
        target: "music"
        function lyrics(): void { root.toggleLyrics() }
        function status(): string {
            return JSON.stringify({source: root.sourceKey, enabled: root.lyricsVisible,
                lyrics: root.lyricsState, position: root.lyricPos, line: root.curIdx,
                clock: root.reading && Date.now()/1000 - root.reading.stamp <= 1.25 ? "mpris" : "local",
                contrast: root.lightGrid ? "screen" : root.cfg.contrast !== "auto" ? root.cfg.contrast
                    : root.lightStatus,
                switching: root.switching, coverColor: root.hasCoverTint,
                audio: !root.audioFrame.bands ? "idle" : root.audioFrame.isolated ? "player" : "output"})
        }
    }

    // ── Player ────────────────────────────────────────────────────────
    readonly property var players: Mpris.players.values
    property var lastPlayer: null
    readonly property var player: {
        const active = Sources.playingPlayer(players, cfg)
        if (active) return active
        if (lastPlayer && players.indexOf(lastPlayer) >= 0) return lastPlayer
        return players.length ? players[0] : null
    }
    onPlayerChanged: {
        if (player && player.isPlaying) lastPlayer = player
    }
    onShownChanged: if (!shown) expanded = false

    readonly property bool playing: !!player && player.isPlaying
    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string album: player ? (player.trackAlbum || "") : ""
    readonly property string art: player ? (player.trackArtUrl || "") : ""
    readonly property real length: player ? Math.max(0, player.length || 0) : 0
    readonly property string sourceKey: Sources.identify(player)
    readonly property bool sourceEnabled: cfg[sourceKey] === "on"
    readonly property string trackKey: sourceKey + "\n" + artist + "\n" + title
    property string visualKey: ""
    readonly property bool switching: visualKey !== trackKey
    property real lyricPos: 0
    property string visualCover: ""
    onArtChanged: if (!switching && art) visualCover = art

    // Follow the player directly. Quickshell's extrapolated position can
    // stay on the old timeline indefinitely when Seeked is missing.
    readonly property string clockPlayer: playing && renderLyrics && lyricsState === "ok" && !switching
        ? (player?.dbusName || "") : ""
    property var reading: null
    onClockPlayerChanged: reading = null
    Variants {
        model: root.clockPlayer ? [root.clockPlayer] : []
        delegate: Process {
            id: positionReader
            required property string modelData
            command: ["python3", Quickshell.shellDir + "/../../../bin/sencium_position.py", modelData]
            running: true
            stdout: SplitParser {
                onRead: data => {
                    if (root.clockPlayer !== positionReader.modelData) return
                    const [stamp, seconds] = data.trim().split(" ").map(Number)
                    if (Number.isFinite(stamp) && Number.isFinite(seconds))
                        root.reading = {stamp, seconds}
                }
            }
        }
    }
    function playbackPosition() {
        return Timing.position(reading, Date.now()/1000, player?.rate || 1, player?.position || 0)
    }

    // The bar only needs a smooth clock while the seek control is open.
    property real pos: 0
    Timer {
        running: root.drop > 0 && !!root.player
        interval: root.expanded ? 50 : 250
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pos = root.playbackPosition()
    }

    // Stop the frame clock on pause, instrumental tracks and hidden lyrics.
    // Sample at up to 60 Hz, including on high-refresh desktops.
    FrameAnimation {
        running: root.playing && root.renderLyrics && root.lyricsState === "ok" && !root.switching
        property real elapsed: 0
        property real previous: -1
        onRunningChanged: { previous = -1; elapsed = 0 }
        onTriggered: {
            elapsed += frameTime
            if (elapsed < 0.015 && previous >= 0) return
            const dt = elapsed
            elapsed = 0
            const raw = root.playbackPosition()
            const rate = root.player?.rate || 1
            if (Timing.jumped(previous < 0 ? root.lyricPos : previous, raw, dt, rate)) {
                lyricSlots.clear()
                root.curIdx = -1
            }
            root.lyricPos = raw
            previous = raw
            root.updateLine()
        }
    }

    // ── Bar state ─────────────────────────────────────────────────────
    // Shown while playing; after a pause it stays 6 s, then slides away.
    property bool pausedLong: true
    property bool hovered: false
    property bool expanded: false
    readonly property bool shown: cfg.island === "on" && !!player && title !== ""
                                  && (playing || !pausedLong || hovered)
    property real drop: shown ? 1 : 0
    Behavior on drop { NumberAnimation { duration: 420; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }

    onPlayingChanged: {
        if (playing) { pausedLong = false; hideTimer.stop() }
        else hideTimer.restart()
    }
    // Keep the outgoing layout and its timing intact while it fades. Restarting
    // the debounce also absorbs staggered title/artist updates and quick skips.
    onTrackKeyChanged: {
        if (lyricsProc.running && lyricsFor !== trackKey) lyricsProc.running = false
        if (lyricsVisible) fetchDelay.restart()
    }
    onLyricsVisibleChanged: {
        if (lyricsVisible) fetchDelay.restart()
        else {
            fetchDelay.stop()
            lyricsProc.running = false
        }
    }

    function commitTrack() {
        if (!lyricsVisible) return
        lyricsState = ""
        lyricSlots.clear()
        timed = []
        recentStyles = []
        curIdx = -1
        visualKey = trackKey
        visualCover = art
        fetchLyrics()
    }
    Timer { id: hideTimer; interval: 6000; onTriggered: root.pausedLong = !root.playing }

    function fmt(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    // ── Lyrics data ───────────────────────────────────────────────────
    property string lyricsFor: ""
    property string lyricsState: ""       // loading | ok | plain | none
    property bool aligned: false          // bin/sencium-align learned the words
    property var timed: []                // [{start, next, sungEnd, text, words:[{w,s,e}]}]
    property int curIdx: -1
    readonly property bool lyricsVisible: lyricsOn && sourceEnabled && title !== "" && !!player
    property var audioFrame: ({})
    readonly property string audioPlayer: player ? player.identity + "\n" + player.desktopEntry : ""
    DesktopVisibility { id: desktops }
    readonly property bool renderLyrics: lyricsVisible && !desktops.snapshot?.locked
        && (cfg.layer === "front" || desktops.exposed(targetScreen))
    readonly property bool listening: playing && lyricsVisible && !desktops.snapshot?.locked && (renderLyrics || shown)
    Component.onCompleted: {
        keepStage = showStage
        restartAudio()
        if (lyricsVisible) fetchDelay.restart()
    }
    onAudioPlayerChanged: restartAudio()
    onListeningChanged: restartAudio()
    function restartAudio() {
        audioRetry.stop()
        audioStart.stop()
        if (analyser.running) analyser.running = false
        audioFrame = {}
        if (listening) audioStart.restart()
    }
    Timer {
        id: audioStart
        interval: 150
        onTriggered: {
            if (!root.listening) return
            if (analyser.running) { restart(); return }
            analyser.command = ["python3", Quickshell.shellDir + "/../../../bin/sencium_spectrum.py",
                                root.player.identity, root.player.desktopEntry]
            analyser.running = true
        }
    }
    Process {
        id: analyser
        stdout: SplitParser {
            onRead: data => {
                if (!root.listening) return
                let frame
                try { frame = JSON.parse(data) } catch (e) { return }
                root.audioFrame = frame?.bands?.length === 16 ? frame : {}
                audioTimeout.restart()
            }
        }
        onExited: {
            root.audioFrame = {}
            if (root.listening) audioRetry.restart()
        }
    }
    Timer { id: audioRetry; interval: 3000; onTriggered: if (root.listening) audioStart.restart() }
    Timer { id: audioTimeout; interval: 700; onTriggered: root.audioFrame = {} }

    Timer { id: fetchDelay; interval: 580; onTriggered: root.commitTrack() }

    function fetchLyrics() {
        if (!title || !player?.positionSupported || !artist) { lyricsState = "none"; return }
        if (lyricsProc.running) {
            lyricsProc.running = false
            fetchDelay.restart()
            return
        }
        lyricsFor = trackKey
        lyricsState = "loading"
        lyricsProc.command = [backend, "--artist", artist, "--title", title,
                              "--album", album, "--duration", String(length)]
                             .concat(cfg.align === "on" ? ["--experimental"] : [])
        lyricsProc.running = true
    }

    Process {
        id: lyricsProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.lyricsVisible || root.lyricsFor !== root.trackKey)
                    return
                let res = null
                try { res = JSON.parse(text) } catch (e) {}
                // Also for versions with the text of the original but no times
                if (res?.ok && (res.synced || res.draft) && !res.analysed && root.cfg.align === "on") root.learn()
                if (!res || !res.ok || !res.synced || !res.lines?.length) {
                    root.lyricsState = res && res.ok && res.lines && res.lines.length ? "plain" : "none"
                    return
                }
                root.timed = Timing.build(res.lines, root.length)
                root.lyricPos = root.playbackPosition()
                root.lyricsState = root.timed.some(line => line.text.length > 0) ? "ok" : "none"
                root.aligned = !!res.aligned
                if (root.renderLyrics) root.updateLine()
            }
        }
    }

    // Listens along and quits by itself; it decides whether memory, games and
    // the settings allow it. Detached, because it finishes after the song.
    function learn() {
        Quickshell.execDetached([Quickshell.shellDir + "/../../../bin/sencium-align", "listen", "--player", player.dbusName,
            "--name=" + player.identity, "--name=" + player.desktopEntry, "--artist=" + artist, "--title=" + title,
            "--album=" + album, "--duration", String(length)])
    }

    // A line comes in shortly before its time stamp (Timing.visibleLine). Words
    // light up a little after theirs: measured against the singing, the stamps
    // are early by 0.02 to 0.33 s.
    readonly property real lead: Number(cfg.offset || 0)
    // Learned times need no more than the delay of the recognition.
    readonly property real wordLead: lead - (aligned ? 0.05 : 0.10)
    property var recentStyles: []
    ListModel { id: lyricSlots }
    property int sequence: 0

    function updateLine() {
        const i = lyricsState === "ok" ? Timing.visibleLine(timed, lyricPos + lead) : -1
        if (i === curIdx) return
        curIdx = i
        if (i < 0) return
        const horizontal = cfg.area === "top" || cfg.area === "bottom"
        const profile = audioFrame.profile || [0, 0, 0, 0]
        const seed = songSeed + i * 31
        const classic = Variation.typography(timed[i], profile, recentStyles, seed, horizontal, false)
        const look = (songSeed + i) % 2 === 1
            ? Variation.typography(timed[i], profile, recentStyles, seed, horizontal, true) : classic
        recentStyles = recentStyles.concat([cfg.style === "classic" ? classic : look]).slice(-24)
        // Normal line transitions keep the outgoing delegates until fade-out.
        sequence++
        lyricSlots.append({number: i, serial: sequence, classic, selected: look})
    }

    function retire(serial) {
        for (let i = 0; i < lyricSlots.count; i++) {
            if (lyricSlots.get(i).serial === serial) {
                lyricSlots.remove(i)
                return
            }
        }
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
                height: 3 + (root.playing ? bars.amp * 10 * (root.audioFrame.bands?.[index * 4 + 1] || 0) : 0)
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
        visible: root.targetScreen !== null && root.drop > 0.001
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-music"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: island }

        Item {
            id: island

            // Hangs from the screen edge, compact or expanded.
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
                    fillColor: Look.surface
                    strokeWidth: -1
                    PathSvg { path: Outline.bump(1, island.w - 1, 0, island.h, false, island.w, 9, Look.corners) }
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
                    onScrollsChanged: { marquee.x = 0; if (scrolls && root.drop > 0) marqueeAnim.restart() }
                    Connections {
                        target: root
                        function onTrackKeyChanged() { marquee.x = 0; if (marqueeBox.scrolls && root.drop > 0) marqueeAnim.restart() }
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
                            opacity: root.lyricsOn ? 1 : 0.45
                            onClicked: root.toggleLyrics()
                        }
                    }
                    Pill {
                        anchors.right: parent.right
                        anchors.rightMargin: 62
                        y: 16
                        height: 18
                        label: "SETTINGS"
                        onClicked: { root.expanded = false; Quickshell.execDetached([Quickshell.shellDir + "/../../../bin/sencium-shell", "settings", "music"]) }
                    }
                }
            }
        }
    }

    // ── Desktop visualizer ────────────────────────────────────────────
    readonly property int songSeed: {
        let seed = 17
        for (let i = 0; i < visualKey.length; i++)
            seed = (seed * 31 + visualKey.charCodeAt(i)) % 10000019
        return seed
    }

    readonly property string fontPoster: installedFonts.indexOf("Fira Sans Compressed") >= 0 ? "Fira Sans Compressed"
                                         : (installedFonts.indexOf("Fira Sans Condensed") >= 0 ? "Fira Sans Condensed" : sans)
    readonly property string fontSerif: installedFonts.indexOf("Noto Serif Display") >= 0 ? "Noto Serif Display"
                                        : (installedFonts.indexOf("Noto Serif") >= 0 ? "Noto Serif" : "DejaVu Serif")
    // Keep the outgoing fade on a short pause. Release window buffers,
    // canvases and letter delegates once the desktop stays covered.
    property bool keepStage: false
    readonly property bool showStage: playing && renderLyrics
    property var lightGrid: null
    property string lightStatus: "fallback"
    property bool portalStopped: false
    readonly property bool sampleLight: cfg.contrast === "auto" && keepStage && renderLyrics
    Process {
        id: brightness
        command: ["python3", Quickshell.shellDir + "/../../../bin/sencium_brightness.py",
                  root.stateDir + "/music-screen-token"]
        running: root.sampleLight && !root.portalStopped
        stdout: SplitParser {
            onRead: data => {
                if (!root.sampleLight) return
                const result = JSON.parse(data)
                if (Array.isArray(result)) root.lightGrid = result
                else root.lightStatus = result.status
            }
        }
        onExited: {
            root.lightGrid = null
            // Respect cancellation. Selecting Auto explicitly retries the portal.
            if (root.sampleLight) root.portalStopped = true
            else root.lightStatus = "fallback"
        }
    }
    onShowStageChanged: {
        if (showStage) {
            releaseStage.stop()
            keepStage = true
        } else if (keepStage) {
            releaseStage.restart()
        }
    }
    Timer {
        id: releaseStage
        interval: 1200
        onTriggered: {
            if (root.showStage) return
            root.keepStage = false
            lyricSlots.clear()
            root.curIdx = -1
        }
    }
    // Recreated when the layer setting changes (a layer surface cannot move
    // between layers).
    Variants {
        model: root.keepStage ? [root.cfg.layer] : []
        delegate: PanelWindow {
            id: lyricsWin
            required property var modelData
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            visible: root.targetScreen !== null && stage.opacity > 0.001
            WlrLayershell.layer: modelData === "front" ? WlrLayer.Overlay : WlrLayer.Bottom
            WlrLayershell.namespace: "sencium-lyrics"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Item {
                id: stage
                anchors.fill: parent
                opacity: root.playing && root.renderLyrics && root.visualKey !== "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 850; easing.type: Easing.InOutSine } }
                property real vocalOpacity: root.switching ? 0 : 1
                Behavior on vocalOpacity { NumberAnimation { duration: 500; easing.type: Easing.InOutSine } }

                // For the lyrics and the visualizer alike
                readonly property real sizeFactor: root.cfg.size === "s" ? 0.73 : root.cfg.size === "l" ? 1.32 : 1
                readonly property real fontPx: Math.round(height * 0.041 * sizeFactor)
                readonly property bool calm: root.cfg.motion === "calm"
                CoverTint {
                    id: cover
                    source: root.lyricsVisible ? root.visualCover : ""
                    fallback: Qt.hsva(0.52 + (root.songSeed % 20) / 100, 0.39, 1, 1)
                    onTintChanged: root.hasCoverTint = tint !== fallback
                }
                property color tint: cover.tint
                Behavior on tint { ColorAnimation { duration: 1800; easing.type: Easing.InOutSine } }
                readonly property color companion: Qt.hsva((tint.hsvHue + 0.12) % 1, 0.43, 1, 1)
                // Only the artwork drifts. A distant change of position
                // happens while it is invisible, never across the desktop.
                property var home: null
                property var flight: null
                property real presence: 1
                readonly property var place: Drift.place(root.cfg.area, root.songSeed,
                    root.curIdx >= 0 ? root.timed[root.curIdx] : null, calm)
                function moveArt() {
                    home = {cx: place.homeX, y: place.homeY, horizontal: place.horizontal}
                    flight = {x: home.cx, y: home.y, vx: 0, vy: 0, time: flight?.time || 0}
                }
                onPlaceChanged: {
                    if (!home) moveArt()
                    else if ((root.curIdx >= 0 || home.horizontal !== place.horizontal || root.lyricsState !== "ok")
                             && (home.cx !== place.homeX || home.y !== place.homeY || home.horizontal !== place.horizontal))
                        relocate.restart()
                }
                SequentialAnimation {
                    id: relocate
                    NumberAnimation { target: stage; property: "presence"; to: 0; duration: 720; easing.type: Easing.InOutSine }
                    ScriptAction { script: stage.moveArt() }
                    NumberAnimation { target: stage; property: "presence"; to: 1; duration: 1250; easing.type: Easing.InOutSine }
                }
                VisualizerPalette {
                    id: artPalette
                    mode: root.cfg.contrast
                    grid: root.lightGrid
                    cx: Math.round((stage.flight?.x || 0.5) * 16) / 16
                    cy: Math.round((stage.flight?.y || 0.5) * 9) / 9
                    tint: stage.tint
                    companion: stage.companion
                }
                SoundArt {
                    id: soundField
                    onAdvanced: dt => {
                        if (!stage.home) stage.moveArt()
                        if (stage.height > 0 && stage.width > 0 && !stage.calm)
                            stage.flight = Drift.advance(stage.flight, stage.home, dt, stage.width / stage.height, false)
                    }
                    active: root.playing && root.renderLyrics && lyricsWin.visible
                    song: root.songSeed
                    collection: root.cfg.artwork
                    mono: root.mono
                    signalData: root.audioFrame
                    foreground: artPalette.ink
                    accent: artPalette.accent
                    secondary: artPalette.secondary
                    calm: stage.calm
                    horizontal: stage.home?.horizontal || false
                    // Keep the same number of ASCII cells on a 4K desktop
                    // without uploading a 4K-scale texture on every beat.
                    readonly property real fit: Math.max(1, stage.height/1080, stage.width/2400)
                    // The size setting enlarges the picture together with its characters
                    scale: fit * stage.sizeFactor
                    width: Math.round(stage.width * (horizontal ? 0.63 : 0.46) / fit)
                    height: Math.round(stage.height * (horizontal ? 0.39 : 0.76) / fit)
                    // Stays on the screen at the large size
                    function center(at, size, room) { const half = Math.min(size * scale, room) / 2; return Math.max(half, Math.min(room - half, at * room)) }
                    x: Math.round(center(stage.flight?.x || 0.5, width, stage.width) - width / 2)
                    y: Math.round(center(stage.flight?.y || 0.5, height, stage.height) - height / 2)
                    property real strength: (root.switching || root.curIdx < 0 ? 0.32 : 0.13) * (calm ? 0.46 : 1)
                    opacity: strength * stage.presence * (artPalette.lightSurface && root.curIdx >= 0 ? 0.5 : 1)
                    Behavior on strength { NumberAnimation { duration: 2100; easing.type: Easing.InOutSine } }
                }

                Repeater {
                    model: lyricSlots
                    delegate: Item {
                        id: phrase
                        required property int number
                        required property int serial
                        required property string classic
                        required property string selected
                        readonly property var entry: root.timed[number]
                        readonly property var spot: Drift.place(root.cfg.area, root.songSeed, entry, stage.calm)
                        readonly property bool current: !!entry && serial === root.sequence && number === root.curIdx
                        readonly property string look: root.cfg.style === "classic" ? classic
                            : root.cfg.style === "mixed" ? (stage.calm ? "plain" : selected) : root.cfg.style
                        readonly property bool kinetic: !stage.calm && Variation.kinetic(look, entry, spot.horizontal)
                        readonly property real span: entry ? Math.max(0.1, entry.next - entry.start) : 1
                        property real arrival
                        property real release
                        readonly property real reveal: arrival * (1 - release)
                        NumberAnimation on arrival { from: 0; to: 1; duration: Math.min(240, phrase.span*450); easing.type: Easing.InOutSine }
                        NumberAnimation on release {
                            running: !phrase.current
                            from: 0; to: 1; duration: Math.min(860, 300 + phrase.span*330); easing.type: Easing.InOutSine
                            onFinished: {
                                // A seek can finish multiple fades in one frame.
                                // Separate callbacks keep Qt.callLater from merging them.
                                const retired = phrase.serial
                                Qt.callLater(() => root.retire(retired))
                            }
                        }
                        visible: !!entry && reveal > 0.001
                        opacity: reveal * stage.vocalOpacity
                        z: current ? 1 : 0
                        width: stage.width * spot.width
                        height: Math.min(stage.height * (spot.horizontal ? 0.26 : 0.46), stage.fontPx * 9)
                        x: stage.width * spot.cx - width / 2
                        y: stage.height * spot.y - height / 2

                        VisualizerPalette {
                            id: textPalette
                            mode: root.cfg.contrast
                            grid: root.lightGrid
                            cx: phrase.spot.cx
                            cy: phrase.spot.y
                            tint: stage.tint
                            companion: stage.companion
                        }
                        Loader {
                            anchors.fill: parent
                            active: phrase.kinetic && phrase.visible
                            sourceComponent: ClassicLyric {
                                entry: phrase.entry
                                lightSurface: textPalette.lightSurface
                                foreground: textPalette.ink
                                accent: textPalette.accent
                                secondary: textPalette.secondary
                                seed: root.songSeed + phrase.number
                                styleName: phrase.look
                                gone: phrase.release
                                now: root.lyricPos + root.wordLead
                                shownNow: root.lyricPos + root.lead
                                fontPx: stage.fontPx
                                pulse: soundField.pulse
                                bands: root.audioFrame.bands || []
                                fontPoster: root.fontPoster
                                fontSerif: root.fontSerif
                                sans: root.sans
                                mono: root.mono
                                leftSide: phrase.spot.cx < 0.5
                                playing: root.playing && root.renderLyrics
                            }
                        }
                        WordScene {
                            anchors.fill: parent
                            visible: !phrase.kinetic
                            entry: visible ? phrase.entry : null
                            styleName: phrase.look
                            now: root.lyricPos + root.wordLead
                            px: stage.fontPx
                            sans: root.sans
                            serif: root.fontSerif
                            poster: root.fontPoster
                            foreground: textPalette.ink
                            accent: textPalette.accent
                        }
                    }
                }
            }
        }
    }
}
