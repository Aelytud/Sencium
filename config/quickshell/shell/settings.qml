// The settings on their own, for desktops that keep the Plasma panel
// (bin/sencium-shell settings)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"
import "panels"

ShellRoot {
    id: root
    settings.watchFiles: false
    property string page: Quickshell.env("SENCIUM_SETTINGS_PAGE") || "look"
    readonly property bool hasBar: false
    function close() { Qt.quit() }
    PrimaryScreen { id: primary }
    PanelWindow {
        id: win
        screen: primary.screen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-settings"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        property real p: 0
        NumberAnimation on p { from: 0; to: 1; duration: Theme.open; easing.type: Easing.OutCubic }
        MouseArea { anchors.fill: parent; onPressed: root.close() }
        Item {
            x: Math.round((win.width - width) / 2)
            y: Theme.gap - Math.round((1 - win.p) * 12)
            width: panel.panelWidth
            height: panel.height
            opacity: win.p
            Popup { anchors.fill: parent }
            MouseArea { anchors.fill: parent }
            SettingsPanel {
                id: panel
                focus: true
                width: panelWidth
                height: Math.min(implicitHeight, win.height - 2 * Theme.gap)
                shell: root
                Keys.onEscapePressed: root.close()
            }
        }
    }
    IpcHandler {
        target: "settings"
        function close(): void { root.close() }
    }
}
