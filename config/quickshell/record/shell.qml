// Records one screen through KDE's own screencast and encoder (KPipeWire, the
// same as in Spectacle). Started and stopped by bin/sencium-record, one
// process per screen; no window.
import QtQuick
import Quickshell
import Quickshell.Io
import org.kde.taskmanager as Tasks
import org.kde.pipewire.record as Record

ShellRoot {
    id: root
    settings.watchFiles: false
    property bool started: false
    property bool stopping: false

    function fail(text) { console.error("record:", text); Qt.exit(1) }
    function begin() { if (cast.nodeId > 0 && !started && !stopping) recorder.start() }
    function stop() {
        if (stopping) return
        stopping = true
        if (started) recorder.stop()
        else Qt.exit(1)
    }

    Tasks.ScreencastingRequest {
        id: cast
        outputName: Quickshell.env("SENCIUM_RECORD_OUTPUT")
        // Later, when the recorder below has the node as well
        onNodeIdChanged: Qt.callLater(root.begin)
    }
    Record.PipeWireRecord {
        id: recorder
        nodeId: cast.nodeId
        objectSerial: cast.objectSerial
        output: Quickshell.env("SENCIUM_RECORD_FILE")
        encoder: Record.PipeWireRecord.H264Main
        recordSystemAudio: Quickshell.env("SENCIUM_RECORD_SOUND") === "1"
        recordMicrophone: Quickshell.env("SENCIUM_RECORD_MIC") === "1"
        onErrorFound: error => root.fail(error)
        onStateChanged: {
            if (state === Record.PipeWireRecord.Recording) root.started = true
            // Idle again: the file is complete
            else if (state === Record.PipeWireRecord.Idle && root.started) Qt.exit(0)
        }
    }
    Timer { interval: 5000; running: !root.started; onTriggered: root.fail("no picture from " + cast.outputName) }

    IpcHandler {
        target: "record"
        function stop(): void { root.stop() }
        function recording(): bool { return root.started }
    }
}
