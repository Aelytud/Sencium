const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const t = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../config/quickshell/music/Timing.js"), "utf8"), t)

const lines = t.build([
    [1, "<00:01.00>Hold <00:02.24>on<00:02.90>"],
    [3, "one two"], [3.3, "three"], [4, ""], [9, "again"]
])
assert.equal(lines[0].text, "Hold on")
assert.equal(lines[0].words[1].s, 2.24)
assert.equal(lines[0].sungEnd, 2.90)
assert.equal(t.visibleLine(lines, 0.70), -1)
assert.equal(t.visibleLine(lines, 0.85), 0)
assert.equal(t.visibleLine(lines, 3.22), 1)
assert.equal(t.visibleLine(lines, 3.28), 2)
assert.equal(t.visibleLine(lines, 4), -1)
assert.equal(t.visibleLine(lines, 9), 4)
assert.notEqual(lines[2].group, lines[4].group)
assert.equal(lines[4].within, 0)
assert.equal(t.visibleLine(lines, 1.5), 0)
assert.equal(t.visibleLine([], 10), -1)
const broken = t.build([[2, "<00:02.1>first <00:01.4>last"], [4, "next"]])
assert.equal(broken[0].words[0].s, 2)
assert.ok(broken[0].words[1].e < 4)

// A stray empty stamp must not cut a new line off after just 20 ms.
const markers = t.build([[1, "first"], [1.02, ""], [3, ""], [3, "second"]])
assert.equal(markers.length, 2)
assert.equal(t.visibleLine(markers, 1.5), 0)
assert.equal(t.visibleLine(markers, 3.1), 1)

// Fast passages keep their former spacing. Authored word timings always win.
const fast = t.build([[0, "run now"], [1.6, "three four"], [2.8, "five"]])
assert.equal(fast[0].words[1].s, 0.76)
assert.equal(fast[0].words[1].e, 1.52)
assert.equal(fast[0].words[1].holdFrom, undefined)
const exact = t.build([[1, "<00:01.00>hold <00:01.75>on<00:06.80>"], [14, "back"]])
assert.deepEqual(Array.from(exact[0].words, w => [w.s, w.e]), [[1, 1.75], [1.75, 6.8]])
assert.equal(exact[0].words[1].holdFrom, undefined)

// Previously a change from 3.61 to 3.63 seconds cut the sung part by two seconds.
const lastWord = gap => t.build([[0, "hold on"], [gap, "next"]])[0].words[1]
const before = lastWord(3.61), after = lastWord(3.63)
assert.ok(after.e >= before.e && after.e - before.e < 0.02)
assert.ok(after.s >= before.s && after.s - before.s < 0.02)
assert.ok(before.s < 1.5 && before.holdFrom < before.e)
assert.ok(after.e > 2.5 && after.e < 3.5)
assert.ok(lastWord(20).e < 4)
assert.ok(t.build([[20, "hold on"]], 21.5)[0].sungEnd <= 21.5)

// The same line over an eight-second gap should reach its last word earlier
// in a fast verse. Neither version should fill an instrumental break.
function finalLine(spacing) {
    const input = Array.from({length: 4}, (_, i) => [i * spacing, "we move with light"])
    const line = t.build(input, 3 * spacing + 8)[3]
    const word = line.words[3]
    assert.ok(word.s < word.holdFrom && word.holdFrom < word.e)
    assert.ok(word.e < line.next - 1)
    return word.s - line.start
}
assert.ok(finalLine(2) + 0.8 < finalLine(4))

// The cached position can lag, jump late, or remain stuck after a seek.
let previous = 60
for (const seconds of [102, 33, 60, 0]) {
    const reading = {stamp: 100, seconds}
    const current = t.position(reading, 100, 1, previous)
    assert.equal(current, seconds)
    assert.ok(t.jumped(previous, current, 1/60, 1))
    assert.equal(t.position(reading, 100.25, 1.5, 999), seconds + 0.375)
    assert.equal(t.position(reading, 102, 1, 70), 70)
    previous = current
}
assert.equal(t.position(null, 100, 1, 12), 12)
assert.equal(t.jumped(10, 10.25, 0.25, 1), false)
assert.equal(t.visibleLine(lines, t.position({stamp: 1, seconds: 9}, 1, 1, 3)), 4)
assert.equal(t.visibleLine(lines, t.position({stamp: 2, seconds: 1}, 2, 1, 9)), 0)

// Breaths between lines must not slow the estimate: one tightly packed
// verse shows the real pace, even if most lines are followed by a pause.
const verse = ["we move with light", "they run through rain", "you wait for dawn", "all fades to grey", "the night goes on"]
const paused = t.build([[0, verse[0]], [4, verse[1]], [6, verse[2]], [8, verse[3]], [12, verse[4]], [16, "end"]], 20)
assert.ok(paused[4].words[3].s - paused[4].start < 1.7)

// A repeated line is never slower than its shortest repetition, whatever
// its punctuation. A broken stamp doesn't count as a repetition.
const repeated = t.build([[0, "Embrace me now"], [2, "other words here"], [6, "embrace me, now!"], [12, "end"]], 16)
assert.ok(repeated[2].words[2].holdFrom - repeated[2].start <= 2)
const glitch = t.build([[0, "stay with me"], [0.3, "stay with me"], [6, "end"]], 10)
assert.ok(glitch[1].words[2].s - glitch[1].start > 0.6)
