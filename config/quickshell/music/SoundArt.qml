import QtQuick
import "GlyphAtlas.js" as Atlas
import "SoundGrid.js" as Grid
import "Variation.js" as Variation

Canvas {
    id: art
    required property var signalData
    property color foreground: "#fcfaff"
    required property color accent
    required property color secondary
    required property bool calm
    required property bool active
    required property bool horizontal
    property real phase: 0
    property real energy: 0
    property real pulse: 0
    property real low: 0
    property real high: 0
    property var bands: Array(16).fill(0)
    property real lastFrame: 0
    property string mono: "monospace"

    property int song: 0
    property string collection: "mixed"
    property int scene: 0
    property int previousScene: 0
    property real fade: 1
    property real activity: 0
    property real dwell: 0
    property var recent: []
    property bool changePending: true
    onSongChanged: changePending = true
    onCollectionChanged: {
        recent = []
        changePending = true
    }

    function chooseScene(dt, profile) {
        fade = Math.min(1, fade + dt / 5.4)
        dwell += dt
        activity += dt * (energy + pulse * 1.9)
        const enoughMusic = dwell > 8 && ((activity > 6 && pulse > 0.32) || dwell > 14)
        if (fade < 1 || dwell < 0.8 || (!changePending && (!enoughMusic || calm))) return
        let next = 0
        if (Variation.sceneIds.includes(Number(collection))) next = Number(collection)
        else if (collection !== "flow") {
            const seed = song + Math.floor(phase * 19)
            next = collection === "classic"
                ? Variation.pick(Variation.classicScenes, recent, seed)
                : Variation.scene(profile || [0.3, 0, 0, 0], recent, seed)
        }
        changePending = false
        activity = dwell = 0
        // Start a fresh shuffle after a full pass, keeping the last scene
        // out of the first draw so the boundary also gets a transition.
        const count = collection === "classic" ? Variation.classicScenes.length : Variation.sceneIds.length
        recent = recent.length + 1 >= count ? [next] : recent.concat([next])
        if (next === scene) return
        previousScene = scene
        scene = next
        fade = 0
    }

    // The analyser sends 25 blocks/s. Keep brief peaks even if two
    // packets arrive between paints, without polling on every display frame.
    signal advanced(real dt)
    property real peak: 0
    onSignalDataChanged: peak = Math.max(peak, signalData.pulse || 0)
    Timer {
        interval: art.calm ? 66 : 40
        running: art.active && art.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const now = Date.now() / 1000
            const dt = Math.min(0.1, Math.max(0, now - art.lastFrame))
            art.lastFrame = now
            art.advance(dt)
            art.advanced(dt)
            art.requestPaint()
        }
    }

    function advance(dt) {
        const data = signalData, profile = data.profile
        const smooth = 1 - Math.exp(-dt * 14)
        energy += ((data.energy || 0) - energy) * smooth
        // Immediate attack, then a short release, so a kick survives a quiet frame.
        pulse = Math.max(peak, pulse * Math.exp(-dt * 8))
        peak = 0
        for (let i = 0; i < 16; i++)
            bands[i] += ((data.bands ? data.bands[i] : 0) - bands[i]) * smooth
        low = Math.max(bands[1], bands[2], bands[3], bands[4])
        high = (bands[10] + bands[11] + bands[12] + bands[13] + bands[14]) / 5
        chooseScene(dt, profile)
        phase += dt * 0.65 * (0.34 + energy * 0.71 + pulse * 0.64 + high * 0.38) * (calm ? 0.35 : 1)
    }

    property var atlas: null
    property var grid: null
    readonly property string atlasKey: mono + foreground + accent + secondary + width + "/" + height
    onAtlasKeyChanged: atlas = null
    onWidthChanged: grid = null
    onHeightChanged: grid = null
    onMonoChanged: grid = null

    // One character per cell. Both sides of a transition use the same grid.
    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        if (!width || !height) return
        if (!grid || !atlas) {
            const size = Math.max(11, Math.round(Math.max(width / 55, height / 46)))
            ctx.font = size + 'px "' + mono + '"'
            if (!grid) grid = Grid.build(width, height, Math.max(size*0.63, ctx.measureText("M").width), size*1.05)
            atlas = Atlas.build(ctx, ".:-=+*#%@|01/<>X\\", [String(accent), String(secondary), String(foreground)],
                                Math.ceil(grid.dx)+2, Math.ceil(grid.dy)+4, width, height)
        }
        if (!atlas) return
        const kick = pulse * (calm ? 0.12 : 1)
        if (fade < 1) Grid.draw(ctx, grid, atlas, previousScene, 1-fade, false, phase, energy, bands, low, kick)
        Grid.draw(ctx, grid, atlas, scene, fade, true, phase, energy, bands, low, kick)
    }
}
