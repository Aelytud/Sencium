// The monitor KDE marks as primary
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root
    property string name: ""
    readonly property var screen: Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0] || null
    readonly property var layout: Quickshell.screens.map(s => s.name + s.x + s.y).join()
    onLayoutChanged: delay.restart()
    property Timer delay: Timer { interval: 400; onTriggered: root.query.running = true }
    property FileView config: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kwinoutputconfig.json"
        watchChanges: true
        printErrors: false
        onFileChanged: root.delay.restart()
    }
    property Process query: Process {
        running: true
        command: ["kscreen-doctor", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const on = JSON.parse(text).outputs.filter(o => o.enabled && o.connected && o.priority > 0)
                    root.name = on.sort((a, b) => a.priority - b.priority)[0]?.name || ""
                } catch (e) { root.name = "" }
            }
        }
    }
}
