import QtQuick
import "Contrast.js" as Contrast

QtObject {
    id: palette
    required property real cx
    required property real cy
    required property string mode
    required property var grid
    required property color tint
    required property color companion
    // An app can show a white page even when the desktop theme is dark.
    // Until a monitor is available, use midtones visible on both extremes.
    readonly property bool fallback: mode === "auto" && !grid?.length
    property bool dark: false
    readonly property bool systemLight: Qt.styleHints.colorScheme === Qt.Light
    function refresh() {
        dark = mode === "dark" || (mode === "auto" && grid
            ? Contrast.darkInk(grid, cx, cy, dark)
            : (mode === "system" || mode === "auto") && systemLight)
    }
    onGridChanged: refresh()
    onModeChanged: refresh()
    onSystemLightChanged: refresh()
    onCxChanged: refresh()
    onCyChanged: refresh()
    Component.onCompleted: refresh()
    // A consistent cool ink palette keeps warm cover colors from turning
    // brown on paper-white backgrounds.
    readonly property bool lightSurface: dark && !fallback
    readonly property color ink: fallback ? "#73737b" : dark ? "#232633" : "#fafaff"
    readonly property color accent: fallback ? "#666fa2" : dark ? "#4356ae" : tint
    readonly property color secondary: fallback ? "#686e97" : dark ? "#59637c" : companion
}
