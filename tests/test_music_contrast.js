const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const t = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Contrast.js"), "utf8"), t)

const split = Array.from({length: 9}, () => Array.from({length: 16}, (_, x) => x < 8 ? 245 : 15))
split[4][4] = 10
assert.equal(t.darkInk(split, 0.25, 0.5, false), true)
assert.equal(t.darkInk(split, 0.75, 0.5, true), false)
for (const previous of [true, false]) {
    assert.equal(t.darkInk([[125]], 0, 0, previous), previous)
    assert.equal(t.darkInk(null, 0, 0, previous), previous)
}
