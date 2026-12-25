pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// The KWin watcher publishes this small snapshot atomically. If the watcher
// is unavailable or a display just appeared, let the compositor handle it.
FileView {
    id: state
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""
    path: runtime ? runtime + "/sencium-outputs.json" : ""
    watchChanges: true
    blockLoading: true
    printErrors: false
    onFileChanged: reload()
    readonly property var snapshot: {
        try { return JSON.parse(state.text()) }
        catch (error) { return null }
    }
    function exposed(screen) {
        return !snapshot?.locked && snapshot?.outputs?.[screen?.name] !== false
    }
}
