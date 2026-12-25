const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const v = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Variation.js"), "utf8"), v)
const entry = {words: Array(4), text: "we move with light", start: 1, sungEnd: 4}
const profile = [0.62, 0.46, 0.14, 0.21]
for (const [draw, expected, windowSize] of [
    [(recent, i) => v.scene(profile, recent, i), 15, 14],
    [(recent, i) => v.typography(entry, profile, recent, i, false, false), 7, 4],
    [(recent, i) => v.typography(entry, profile, recent, i, false, true), 15, 7]
]) {
    const seen = new Set()
    const recent = []
    for (let i = 0; i < 200; i++) {
        const selected = draw(recent, i)
        assert.ok(!recent.includes(selected))
        seen.add(selected)
        recent.push(selected)
        if (recent.length > windowSize) recent.shift()
    }
    assert.equal(seen.size, expected)
}
assert.equal(v.pick([1, 2], [1, 2, 1], 0), 2)
for (let i = 0; i < 100; i++)
    assert.notEqual(v.typography(entry, profile, [], i, true), "vertical")
assert.ok(v.kinetic("poster", entry, false))
assert.ok(!v.kinetic("vertical", entry, true))
assert.ok(!v.kinetic("poster", {text: "A🌙B"}, false))
assert.ok(!v.kinetic("serif", {text: "ليلة"}, false))
assert.ok(!v.kinetic("glitch", {text: "x".repeat(89)}, false))

assert.equal(v.artworkKey("4"), "mixed")
assert.equal(v.artworkKey(4), "mixed")
assert.equal(v.artworkKey("5"), "5")
assert.equal(v.artworkKey("flow"), "flow")
assert.equal(v.artworkOptions.length, 17)
assert.ok(!v.classicScenes.includes(4))

// A steady track should still visit every visualizer, even without audio data.
for (const steady of [[0, 0, 0, 0], [0.8, 0.7, 0, 0.4]]) {
    const visited = []
    for (let i = 0; i < v.sceneIds.length; i++) visited.push(v.scene(steady, visited, i))
    assert.deepEqual(visited.sort((a, b) => a - b), [0, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])
}
assert.equal(v.kinetic("tide", null), false)
assert.ok(!v.kinetic("flip", {text: "A🌙B"}))
assert.ok(!v.kinetic("signal", {text: "ليلة"}))
assert.ok(!v.kinetic("echo", {text: "x".repeat(89)}))
assert.ok(!v.kinetic("plain", entry))

vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/GlyphMotion.js"), "utf8"), v)
const styles = vm.runInContext("additional", v)
assert.equal(styles.length, 15)
const signatures = new Set()
for (const style of styles) {
    assert.ok(v.kinetic(style, entry, false))
    const letter = {i: 3, wi: 1, em: true}
    const sample = (t, arrival, hit, gone) => v.pose(style, letter, t, arrival, hit, gone, 0.41, 0.22, 1, 0.76)
    const poses = [sample(0.1, 0.2, 0, 0), sample(1, 1, 0, 0), sample(1.3, 1, 0.65, 0), sample(2, 1, 1, 0.6)]
    for (const pose of poses) assert.ok(Object.values(pose).every(Number.isFinite))
    assert.notDeepEqual(poses[1], poses[2], style)
    signatures.add(JSON.stringify(poses))
}
assert.equal(signatures.size, styles.length)
