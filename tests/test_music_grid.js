// Check actual atlas draws, including every scene at the same audio phase.
const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const sound = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/SoundGrid.js"), "utf8"), sound)
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Variation.js"), "utf8"), sound)
const grid = sound.build(884, 820, 11, 19)
const chars = ".:-=+*#%@|01/<>X\\"
const atlas = {chars, columns: chars.length, rows: 1, cellWidth: 13, cellHeight: 23}
function draw(mode, kick, mix = 1, incoming = true) {
    const cells = []
    const ctx = {drawImage(_, sx, sy, w, h, x, y) {
        assert.ok(sx >= 0 && sx < chars.length * w && sy >= 0 && sy < 3 * h, "unknown glyph or tint")
        assert.ok(Number.isFinite(x) && Number.isFinite(y))
        assert.ok(this.globalAlpha > 0 && this.globalAlpha <= 1)
        cells.push([x, y, sx, sy, Math.round(100 * this.globalAlpha)])
    }}
    sound.draw(ctx, grid, atlas, mode, mix, incoming, 0.9, 0.6, Array(16).fill(0.45), 0.45, kick)
    return cells
}
for (const mode of sound.sceneIds) {
    const base = draw(mode, 0)
    const beat = draw(mode, 0.8)
    assert.ok(base.length > 10 && beat.length > 10, "empty scene " + mode)
    assert.notDeepEqual(base, beat, "no response to a beat in scene " + mode)
    assert.ok(draw(mode, 0.5, 0.5, false).length > 0)
    assert.equal(draw(mode, 0, 0).length, 0)
}
