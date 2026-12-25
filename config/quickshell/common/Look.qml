// The look every overlay and the shell share, set in the settings menu and
// stored in ~/.local/state/sencium/look.json.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    property alias corners: store.corners   // round, square or cut
    property alias size: store.size         // small, normal or large (bar)

    // Bar, panels and menus are one plain surface without outlines
    readonly property color surface: "#121214"
    // For things that can only be clipped round, such as pictures
    function radius(r) { return corners === "round" ? r : 0 }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/sencium/look.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: store
            property string corners: "round"
            property string size: "normal"
        }
    }
}
