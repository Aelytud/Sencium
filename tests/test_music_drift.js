const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const ctx = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Drift.js"), "utf8"), ctx)

for (const aspect of [4 / 3, 16 / 9, 21 / 9]) {
    for (const fps of [30, 60, 144]) {
        let state = {x: 0.24, y: 0.45, vx: 0, vy: 0, time: 0}
        for (let frame = 0; frame < fps * 150; ++frame) {
            const seconds = frame / fps
            const target = seconds < 6 || seconds > 10
                ? {cx: 0.75, y: 0.65} : {cx: 0.25, y: 0.38}
            const dt = frame === fps * 8 ? 2 : 1 / fps
            const next = ctx.advance(state, target, dt, aspect, false)
            const step = Math.min(dt, 0.05)
            const distance = Math.hypot((next.x - state.x) * aspect, next.y - state.y)
            const change = Math.hypot((next.vx - state.vx) * aspect, next.vy - state.vy)
            assert.ok(distance <= step * 0.016001)
            assert.ok(change < step * 0.0154)
            if (frame === fps * 6) assert.ok(next.vx > 0, "reversal must retain momentum")
            state = next
        }
        assert.ok(Math.abs(state.x - 0.75) < 0.04)
    }
}

for (const area of ["left", "right", "sides", "top", "bottom"]) {
    for (let seed = 0; seed < 100; seed++) {
        const a = ctx.place(area, seed, {group: 0, within: 0}, false)
        const b = ctx.place(area, seed, {group: 0, within: 1}, false)
        const c = ctx.place(area, seed, {group: 1, within: 0}, false)
        assert.equal(a.homeX, b.homeX)
        assert.equal(a.homeY, b.homeY)
        assert.notEqual(a.cx, b.cx)
        if (area === "sides") assert.notEqual(a.cx < 0.5, c.cx < 0.5)
        for (const point of [a, b, c]) {
            assert.ok(point.cx > point.width / 2 && point.cx < 1 - point.width / 2)
            assert.ok(Math.min(point.y, 1 - point.y) > (point.horizontal ? 0.13 : 0.23))
        }
        assert.deepEqual(ctx.place(area, seed, null, true), ctx.place(area, seed, {group: 2, within: 3}, true))
    }
}
