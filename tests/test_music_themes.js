const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")
const themes = vm.createContext({})
for (const name of ["WordThemes", "WordArt"]) {
    const source = fs.readFileSync(path.join(__dirname, "../config/quickshell/music/" + name + ".js"), "utf8")
    vm.runInContext(source.replace(/^\.pragma library/, ""), themes)
}

const vocabulary = vm.runInContext("vocabulary", themes)
const seen = new Set()
for (const [kind, entries] of Object.entries(vocabulary)) {
    for (const token of entries.split(" ")) {
        const key = themes.clean(token)
        assert.ok(key && !seen.has(key), "duplicate word " + key)
        seen.add(key)
        assert.equal(themes.themeOf("“" + token.toUpperCase() + "!”"), kind)
    }
}
assert.ok(seen.size >= 1500)
assert.equal(themes.themeOf("flyin’"), "flight")
assert.equal(themes.themeOf("Straße"), "city")
for (const token of ["", "...", "the", "die", "constructor", "highlighted", "sin"])
    assert.equal(themes.themeOf(token), "")

// Four quick words should never show a wall of effects, even after seeking.
const words = ["fall", "Lichter", "storm", "hey"].map((w,i) => ({w, s:i/5, e:(i+1)/5}))
const match = themes.match(words)
assert.equal(match.featured, 1)
assert.deepEqual(Array.from(match.themes), ["fall", "sun", "bolt", "chorus"])
for (let i = 0; i < words.length; i++) {
    assert.equal(themes.strength(words, i, words[i].s), 1)
    assert.equal(themes.strength(words, i, words[i].e + 1), 0)
}
for (let n = 150; n >= -40; n--) {
    const active = words.map((_, i) => themes.strength(words, i, n/100))
    assert.ok(active.every(a => a >= 0 && a <= 1))
    assert.ok(active.filter(a => a > 0).length <= 2)
}

// The original nine animations use the lyric canvas directly. Exercise all
// additional motifs with the same dimensions, timestamps and audio pulse.
const original = new Set(["wave", "flight", "time", "love", "fire", "rain", "stars", "beat", "echo"])
const signatures = new Set()
for (const kind of Object.keys(vocabulary)) {
    if (original.has(kind)) continue
    function snapshot(t) {
        const samples = []
        themes.draw(kind, (ch, x, y, alpha, alternate) => {
            assert.match(ch, /^[ -~]$/)
            assert.ok([x, y, alpha].every(Number.isFinite))
            samples.push([ch, Math.round(x), Math.round(y), Math.round(100*alpha), !!alternate])
        }, 120, 54, t, t, 0.3, 42)
        assert.ok(samples.length && samples.length <= 64, kind)
        return JSON.stringify(samples)
    }
    const start = snapshot(0.05), later = snapshot(0.53)
    assert.notEqual(start, later, kind)
    signatures.add(start)
}
assert.equal(signatures.size, Object.keys(vocabulary).length - original.size)
