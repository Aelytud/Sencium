// Themes, login screens, cursors and wallpaper switchers of bin/sencium-theme
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string tool: Quickshell.shellDir + "/../../../bin/sencium-theme"
    property var data: ({})
    readonly property var current: data.current || {}
    // [section, title, entries, chosen id]
    readonly property var groups: [
        { kind: "global", title: "Desktop theme", items: data.globals || [], value: current.globalTheme || "" },
        { kind: "lock", title: "Login and lock screen", items: data.locks || [], value: current.lockTheme || "" },
        { kind: "cursor", title: "Cursor", items: data.cursors || [], value: current.cursorMode === "custom" ? current.cursorOverride : "default" },
        { kind: "switcher", title: "Wallpaper switcher", items: data.switchers || [], value: current.wallpaperSwitcher || "" }
    ]
    function load() { if (!setter.running) lister.running = true }
    function set(kind, id) {
        if (setter.running) return
        setter.command = [tool, "set", kind, id]
        setter.running = true
    }
    readonly property bool busy: setter.running
    Process {
        id: lister
        command: [root.tool, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.data = JSON.parse(text) } catch (e) { console.warn("sencium-theme list:", e) } } }
    }
    Process { id: setter; onExited: lister.running = true }
}
