// The music settings, shared with the music overlay through their file
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "music/Options.js" as Options

Singleton {
    readonly property var rows: Options.rows
    readonly property var players: Options.players
    readonly property bool canLearn: ready.loaded    // bin/sencium-align is installed
    function look() { ready.reload() }
    readonly property var cfg: Options.read(file.text())
    function set(key, value) { file.setText(JSON.stringify(Object.assign({}, cfg, { [key]: value }), null, 2) + "\n") }
    // Seconds the lyrics run ahead; a tenth per step, 0 resets
    function shift(step) {
        const next = step ? Math.max(-2, Math.min(2, Number(cfg.offset || 0) + step * 0.1)) : 0
        set("offset", Math.round(next * 100) / 100)
    }
    FileView {
        id: ready
        path: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/sencium/align/ready"
        printErrors: false
    }
    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/sencium/music.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
}
