// What the music page of the settings menu offers. The choices live in
// ~/.local/state/sencium/music.json.
.pragma library
.import "Sources.js" as Sources
.import "Variation.js" as Variation

var defaults = { island: "on", lyrics: "on", layer: "desktop", area: "sides", contrast: "auto", size: "m",
                 style: "mixed", motion: "float", artwork: "mixed", offset: 0, align: "off", alignGames: "on" }

function read(text) {
    let saved = {}
    try { saved = JSON.parse(text || "{}") } catch (e) {}
    const settings = Object.assign({}, defaults, saved)
    settings.artwork = Variation.artworkKey(settings.artwork)
    return Sources.configure(settings)
}

var rows = [
    { key: "island", label: "Music bar", opts: [["on", "Show"], ["off", "Hide"]] },
    { key: "lyrics", label: "Visualizer and lyrics", opts: [["on", "On"], ["off", "Off"]] },
    { key: "layer", label: "Lyrics layer", opts: [["desktop", "On the desktop"], ["front", "Over windows"]] },
    { key: "contrast", label: "Text color", opts: [["auto", "Auto"], ["system", "System"], ["dark", "Dark"], ["light", "Light"]] },
    { key: "area", label: "Lyrics area", opts: [["sides", "Both sides"], ["left", "Left"], ["right", "Right"], ["top", "Top"], ["bottom", "Bottom"]] },
    { key: "size", label: "Text and visualizer size", opts: [["s", "Small"], ["m", "Medium"], ["l", "Large"]] },
    { key: "style", label: "Type", opts: [["mixed", "Mixed"], ["classic", "Original ASCII"], ["poster", "Poster"], ["serif", "Editorial"], ["outline", "Outline"], ["thin", "Minimal"], ["glitch", "Glitch"],
        ["type", "Typewriter"], ["scatter", "Scatter"], ["steps", "Steps"], ["vertical", "Vertical"],
        ["echo", "Echo"], ["prism", "Prism"], ["sweep", "Sweep"], ["arc", "Arc"], ["hero", "Keyword"],
        ["reel", "Reel"], ["split", "Duet"], ["tide", "Tide"], ["flip", "Flip"], ["spring", "Spring"],
        ["pendulum", "Pendulum"], ["warp", "Warp"], ["cascade", "Cascade"], ["signal", "Signal"], ["plain", "Simple"]] },
    { key: "artwork", label: "ASCII visualizer", opts: Variation.artworkOptions },
    { key: "motion", label: "Motion", opts: [["float", "Floating"], ["calm", "Calm"]] }
]
var players = Object.keys(Sources.labels).map(key => ({ key, label: Sources.labels[key], opts: [["on", "On"], ["off", "Off"]] }))
