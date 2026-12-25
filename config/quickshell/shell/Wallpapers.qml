// The wallpapers of bin/sencium-wallpaper
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string tool: Quickshell.shellDir + "/../../../bin/sencium-wallpaper"
    property var walls: []
    property string current: ""
    property string target: ""             // desktop, lock or both
    property string problem: ""
    readonly property bool busy: setter.running
    function load() { problem = ""; if (!setter.running) lister.running = true }
    function set(path) {
        if (setter.running) return
        problem = ""
        setter.command = [tool, "set", path, "--target", target || "desktop"]
        if (target !== "lock") current = path
        setter.running = true
    }
    function setTarget(name) { target = name; Quickshell.execDetached([tool, "target", name]) }
    Process {
        id: lister
        command: [root.tool, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    root.walls = data.walls; root.current = data.current; root.target = data.target
                } catch (e) { console.warn("sencium-wallpaper list:", e) }
            }
        }
    }
    Process {
        id: setter
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (code !== 0) root.problem = errors.text.trim().split("\n").pop() || "Could not set the wallpaper"
            lister.running = true
        }
    }
}
