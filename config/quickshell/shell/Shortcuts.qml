// The shortcuts of sencium, and which Meta+Shift keys nothing uses yet
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string bin: Quickshell.shellDir + "/../../../bin/"
    // `keys` holds until the user changes it in the system settings
    readonly property var own: [
        { file: "sencium-shell-launcher", name: "Apps", keys: "Meta" },
        { file: "sencium-settings", name: "Settings", keys: "Meta+Shift+D" },
        { file: "sencium-theme-switcher", name: "Themes with previews", keys: "Meta+Shift+T" },
        { file: "sencium-wallpaper-switcher", name: "Wallpaper", keys: "Meta+Shift+W" },
        { file: "sencium-wallpaper-switcher-private", name: "Private wallpapers", keys: "Meta+§\tMeta+Shift+§\tMeta+Alt+Shift+W" },
        { file: "sencium-ai-ask", name: "Ask AI", keys: "F23\tMeta+Shift+F23" },
        { file: "sencium-shell-clipboard", name: "Clipboard", keys: "Meta+V" }
    ].map(s => Object.assign(s, { keys: keysOf(s) }))
    readonly property var fixed: [
        { name: "Switch windows", keys: "Alt+Tab" },
        { name: "Screenshot", keys: "Print" },
        { name: "Screenshot of an area", keys: "Meta+Shift+S" },
        { name: "Move window to the other screen", keys: "Meta+Shift+Left / Right" }
    ]
    readonly property string free: {
        // Spectacle keeps S and R in its own desktop file
        const used = (file.text() + own.map(s => s.keys).join("\t")).match(/Meta\+Shift\+[A-Z](?![A-Za-z0-9])/g) || []
        const taken = used.map(k => k.slice(-1)).concat(["S", "R"])
        return "ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("").filter(c => !taken.includes(c)).join("  ")
    }
    function keysOf(s) {
        const at = file.text().split(`[services][${s.file}.desktop]\n`)[1]
        const line = at && at.split("\n[")[0].match(/^_launch=(.*)$/m)
        return line ? line[1].replace(/\\t/g, "\t") : s.keys
    }
    FileView {
        id: file
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kglobalshortcutsrc"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
}
