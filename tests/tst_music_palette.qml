import QtQuick
import QtTest
import "../config/quickshell/music" as Music

TestCase {
    name: "MusicPalette"
    Music.VisualizerPalette {
        id: palette
        mode: "auto"
        grid: null
        cx: 0.5
        cy: 0.5
        tint: "#ffcc92"
        companion: "#ffef9b"
    }

    function test_screenLifecycle() {
        // A dark desktop theme cannot tell us whether a browser tab is white.
        verify(palette.fallback)
        const fallback = String(palette.ink)
        verify(palette.ink.hsvValue < 0.5)
        palette.grid = [[255, 253, 253, 255, 254]]
        verify(!palette.fallback)
        verify(palette.lightSurface)
        compare(String(palette.ink), "#232633")
        compare(String(palette.accent), "#4356ae")
        compare(String(palette.secondary), "#59637c")
        palette.grid = [[20, 14, 19, 23, 12]]
        verify(!palette.lightSurface)
        verify(palette.ink.hsvValue > 0.95)
        compare(String(palette.accent), "#ffcc92")
        palette.grid = null
        compare(String(palette.ink), fallback)
    }
}
