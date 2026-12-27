// Line icon on a 24 px grid
import QtQuick
import QtQuick.Shapes

Item {
    id: glyph
    property string name: ""
    property color color: Theme.ink
    property bool filled: false
    readonly property var paths: ({
        apps: "M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M14 14h6v6h-6z",
        up: "M12 20V5 M5.5 11.5L12 5l6.500 6.500",
        sliders: "M3 7h4m4 0h10M3 17h10m4 0h4M7 7a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M13 17a2 2 0 1 0 4 0a2 2 0 1 0 -4 0",
        wifi: "M2.500 9.500c5.500-5 13.500-5 19 0 M6 13.200c3.500-3 8.500-3 12 0 M9.300 16.700c1.700-1.300 3.700-1.300 5.400 0 M11 19.700h2",
        wired: "M9 3.500h6v5H9z M3.500 15.500h6v5h-6z M14.500 15.500h6v5h-6z M12 8.500v3.500 M6.500 15.500V12h11v3.500",
        volume: "M4 9.500h3.500L12 6v12l-4.500-3.500H4z M15.500 9c1.700 1.800 1.700 4.200 0 6 M18.300 6.500c3 3.200 3 7.800 0 11",
        muted: "M4 9.500h3.500L12 6v12l-4.500-3.500H4z M16 9.500l5 5 M21 9.500l-5 5",
        sun: "M12 8a4 4 0 1 1 0 8a4 4 0 1 1 0-8z M12 2.500v3 M12 18.500v3 M2.500 12h3 M18.500 12h3 M5.300 5.300l2 2 M16.700 16.700l2 2 M5.300 18.700l2-2 M16.700 7.300l2-2",
        bluetooth: "M7 8l10 8-5 4.500v-17L17 8 7 16",
        moon: "M19.500 14.500A8 8 0 0 1 9.500 4.500a8 8 0 1 0 10 10z",
        cup: "M5 9h11v6a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z M16 10.500h1.500a2.500 2.500 0 0 1 0 5H16 M8.500 3v3 M12.500 3v3",
        bell: "M6 17v-6a6 6 0 0 1 12 0v6l1.500 1.500h-15z M10.500 21h3",
        eye: "M3 12c4.500-6.500 13.500-6.500 18 0-4.500 6.500-13.500 6.500-18 0z M12 9.500a2.500 2.500 0 1 1 0 5a2.500 2.500 0 1 1 0-5z",
        previous: "M18 5v14L8 12z M6 5v14",
        play: "M7 4.500v15L19 12z",
        pause: "M8 5v14 M16 5v14",
        next: "M6 5v14l10-7z M18 5v14",
        speaker: "M7 3.5h10v17H7z M12 11.5a2.500 2.500 0 1 1 0 5a2.500 2.500 0 1 1 0-5z M12 7h.1",
        screen: "M3 5h18v11.500H3z M9 20h6",
        headphones: "M4 19v-6a8 8 0 0 1 16 0v6 M4 14h3.500v5.500H4z M16.500 14H20v5.500h-3.500z",
        mic: "M9 5.500a3 3 0 0 1 6 0V11a3 3 0 0 1-6 0z M5.500 11a6.500 6.500 0 0 0 13 0 M12 17.500V21",
        micoff: "M9 5.500a3 3 0 0 1 6 0V11a3 3 0 0 1-6 0z M5.500 11a6.500 6.500 0 0 0 13 0 M12 17.500V21 M4 4l16 16",
        close: "M6 6l12 12 M18 6L6 18",
        star: "M12 3.500l2.600 5.500 6 .800-4.400 4.200 1.100 6L12 17.100 6.700 20l1.100-6-4.400-4.200 6-.800z",
        trash: "M4 6.500h16 M9 6.500V4h6v2.500 M6 6.500l1 13.500h10l1-13.500 M10 10.500v5.500 M14 10.500v5.500",
        check: "M5 12.500l4.500 4.500L19 7",
        right: "M9 5l7 7-7 7",
        left: "M15 5l-7 7 7 7"
    })
    implicitWidth: 16
    implicitHeight: 16
    Shape {
        width: 24; height: 24
        scale: glyph.width / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: glyph.color
            strokeWidth: 1.7
            fillColor: glyph.filled ? glyph.color : "transparent"
            joinStyle: ShapePath.MiterJoin
            PathSvg { path: glyph.paths[glyph.name] || "" }
        }
    }
}
