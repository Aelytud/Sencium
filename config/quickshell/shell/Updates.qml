// Mirrors the state that bin/sencium-update publishes
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string tool: Quickshell.shellDir + "/../../../bin/sencium-update"
    readonly property var state: {
        try { return JSON.parse(file.text()) } catch (e) { return { phase: "idle", packages: [] } }
    }
    readonly property string phase: state.phase || "idle"
    readonly property var packages: state.packages || []
    readonly property int count: packages.length
    readonly property real size: packages.reduce((sum, p) => sum + (p.size || 0), 0)
    readonly property bool running: phase === "running"
    readonly property bool checking: checker.running
    readonly property bool shown: running || phase === "error" || (phase === "idle" && count > 0) || (phase === "done" && !!state.restart)

    property bool restartAfter: true
    property bool verifying: false
    property string problem: ""
    property int countdown: 0
    signal accepted()
    signal finished()
    signal found()

    function check() { if (!running && !checker.running) checker.running = true }
    function start(password) {
        if (verifying || running) return
        problem = ""
        verifying = true
        runner.secret = password
        runner.stdinEnabled = true
        runner.running = true
    }
    function restart() { countdown = 0; Quickshell.execDetached(["qdbus6", "org.kde.Shutdown", "/Shutdown", "logoutAndReboot"]) }
    function sizeText(bytes) { return bytes >= 1e9 ? (bytes / 1e9).toFixed(1) + " GB" : bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : bytes > 0 ? Math.max(1, Math.round(bytes / 1e3)) + " kB" : "" }

    property string lastPhase: ""
    property int lastCount: -1
    onStateChanged: {
        // `state` is new here, the properties derived from it may not be yet
        const before = lastPhase, phase = state.phase || "idle", count = (state.packages || []).length
        lastPhase = phase
        if (before === "running" && phase === "done") {
            if (state.restart && restartAfter) countdown = 10
            finished()
        } else if (before === "running" && phase === "error") finished()
        if (phase === "idle") {
            if (count > 0 && count !== lastCount) found()
            lastCount = count
        }
    }

    FileView {
        id: file
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/sencium-update.json"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
    }
    Process {
        id: checker
        command: [root.tool, "check"]
        onExited: file.reload()
    }
    Process {
        id: runner
        property string secret: ""
        command: [root.tool, "run"]
        onStarted: { write(secret + "\n"); secret = ""; stdinEnabled = false }
        onExited: code => {
            root.verifying = false
            file.reload()
            if (code === 0) root.accepted()
            else root.problem = code === 3 ? "An update check is still running, try again in a moment" : "Wrong password, try again"
        }
    }
    Timer { interval: 8000; running: true; onTriggered: root.check() }
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: root.check() }
    Timer {
        interval: 1000
        repeat: true
        running: root.countdown > 0
        onTriggered: if (--root.countdown === 0) root.restart()
    }
}
