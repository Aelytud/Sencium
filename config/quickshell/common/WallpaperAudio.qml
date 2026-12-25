// One audio session per overlay. The backend restores desktop sound on EOF.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Process {
    id: audio
    required property string backend
    required property bool canPreview
    property int volume: 25
    property bool muted: true
    property bool preview: false
    property bool ready: false
    signal notice(string message)

    command: [backend, "audio", "session"]
    stdinEnabled: true
    running: true
    stdout: SplitParser {
        onRead: line => {
            const data = JSON.parse(line)
            audio.volume = data.volume
            audio.muted = data.muted
            audio.preview = data.preview
            if (audio.preview && !audio.canPreview) audio.stopPreview()
            audio.ready = true
        }
    }
    stderr: SplitParser { onRead: line => audio.notice(line) }
    onExited: { ready = false; preview = false }
    onCanPreviewChanged: if (!canPreview) stopPreview()

    function send(action) {
        if (ready) write(action + "\n")
    }
    function stopPreview() {
        if (preview) send("stop")
    }
    function toggleDesktop() {
        stopPreview()
        send("toggle")
    }
    function togglePreview() {
        if (!canPreview) { notice("No audio preview available"); return }
        send(preview ? "stop" : "preview")
    }
    function handleKey(event) {
        switch (event.key) {
        case Qt.Key_M: if (!event.isAutoRepeat) toggleDesktop(); break
        case Qt.Key_P: if (!event.isAutoRepeat) togglePreview(); break
        case Qt.Key_Plus: case Qt.Key_Equal: send("louder"); break
        case Qt.Key_Minus: send("quieter"); break
        default: return false
        }
        return true
    }
}
