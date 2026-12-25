// Music chooses compatible compositions. Prefer the least recently seen
// candidates in that set, using a stable seed to break ties.
function pick(pool, recent, seed) {
    const fresh = pool.filter(id => !recent.includes(id))
    if (!fresh.length)
        return pool.reduce((a, b) => recent.lastIndexOf(a) < recent.lastIndexOf(b) ? a : b)
    const x = Math.sin(seed * 13.517) * 19743.12
    return fresh[Math.floor((x - Math.floor(x)) * fresh.length)]
}

// Scene numbers are persisted in music.json. Keep them stable as the
// catalogue changes, and use the same list for settings and rotation.
var sceneNames = {
    0: "Flow", 1: "Stars", 2: "Aurora", 3: "Bloom", 5: "Sonar", 6: "Helix",
    7: "Spectrum", 8: "Rain", 9: "Orbit", 10: "Contours", 11: "Spiral",
    12: "Rays", 13: "Torus", 14: "Peaks", 15: "Tunnel"
}
var sceneIds = Object.keys(sceneNames).map(Number)
var classicScenes = [7, 8, 13, 14, 15]
var artworkOptions = [["mixed", "Mixed"], ["classic", "Classic Mix"]].concat(
    sceneIds.map(id => [id === 0 ? "flow" : String(id), sceneNames[id]]))

function artworkKey(saved) {
    const key = String(saved)
    return artworkOptions.some(option => option[0] === key) ? key : "mixed"
}

function scene(profile, recent, seed) {
    const [power, bass, air, attack] = profile
    const pool = [0]
    if (attack < 0.25 || power < 0.46) pool.push(1, 2, 5, 6, 10)
    if (bass > 0.36) pool.push(3, 7, 9, 11)
    if (air > 0.075) pool.push(2, 8, 12)
    if (attack > 0.12) pool.push(7, 9, 12)
    if (bass > 0.36) pool.push(13)
    if (power < 0.46 || attack < 0.25) pool.push(14)
    if (air > 0.075 || attack > 0.12) pool.push(15)
    // Exhaust the catalogue even when a song keeps the same spectral balance.
    const preferred = sceneIds.filter(i => pool.includes(i) && !recent.includes(i))
    return pick(preferred.length ? preferred : sceneIds, recent, seed)
}

const originals = ["poster", "serif", "outline", "thin", "scatter", "type", "glitch", "vertical"]

const additional = ["echo", "prism", "sweep", "tide", "flip", "spring", "pendulum", "warp",
                    "cascade", "signal", "hero", "split", "arc", "steps", "reel"]

function typography(entry, profile, recent, seed, horizontal, alternate) {
    const n = entry.words.length
    const length = entry.text.length
    const seconds = entry.sungEnd - entry.start
    const pace = seconds / Math.max(1, n)
    if (!alternate) {
        const pool = ["poster", "serif", "outline", "thin", "scatter", "type"]
        if (seconds > 1.2 && (profile[3] > 0.09 || profile[1] > 0.35)) pool.push("glitch")
        // Rotated text is available explicitly, never in automatic rotation.
        return pick(pool, recent.filter(name => originals.includes(name)).slice(-4), seed)
    }
    const pool = ["sweep", "prism", "tide", "spring", "signal", "cascade"]
    if (seconds > 1.2) pool.push("flip", "pendulum", "warp")
    if (length <= 36 && seconds > 1.2) pool.push("echo")
    if (pace >= 0.26 && n >= 2 && n <= 7) {
        pool.push("hero", "split")
        if (n <= 5) pool.push("arc", "steps")
        if (pace > 0.41) pool.push("reel")
    }
    return pick(pool, recent.filter(name => !originals.includes(name)), seed)
}

function kinetic(style, entry, horizontal) {
    if (!entry || (!originals.includes(style) && !additional.includes(style)) || entry.text.length > 88) return false
    if (style === "vertical" && (horizontal || entry.text.length > 26)) return false
    // Retain Qt shaping for combining characters, emoji and joined scripts.
    return !/[\u0300-\u036f\u0590-\u1cff\ud800-\udfff]/.test(entry.text)
}
