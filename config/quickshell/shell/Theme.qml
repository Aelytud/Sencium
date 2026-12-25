// Colours, fonts and measures shared by every part of the shell.
pragma Singleton
import QtQuick
import Quickshell
import "common"

Singleton {
    readonly property color surface: Look.surface
    readonly property color inset: "#1b1b1e"
    readonly property color hover: "#242428"
    readonly property color active: "#313136"
    readonly property color line: "#2a2a2e"
    readonly property color control: "#5c5c62"
    readonly property color ink: "#f5f5f5"
    readonly property color muted: "#a9a9ae"
    readonly property color subtle: "#8b8b91"
    readonly property color light: "#fafafa"
    // Only for what is happening right now
    readonly property color live: "#f6821f"
    readonly property color bad: "#ff7b7e"

    readonly property var fonts: Qt.fontFamilies()
    function pick(names) { return names.find(name => fonts.indexOf(name) >= 0) || "Sans" }
    readonly property string sans: pick(["IBM Plex Sans", "Geist"])
    readonly property string mono: pick(["IBM Plex Mono", "Geist Mono", "MesloLGS Nerd Font"])

    readonly property int bar: ({ small: 40, large: 56 })[Look.size] || 48
    readonly property int icon: bar - 12
    readonly property int gap: 8          // around a panel
    readonly property int open: 130       // ms
}
