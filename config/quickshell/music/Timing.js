// Enhanced LRC marks the start of each sung segment and sometimes its end.
// Keep the whole line intact if the marks are incomplete or out of order.
function segments(raw, start, next) {
    const stamp = /<(\d+):(\d+(?:\.\d+)?)>/g
    const text = raw.replace(stamp, "").trim()
    const marks = []
    let m
    while ((m = stamp.exec(raw)) !== null)
        marks.push({at: m.index, end: stamp.lastIndex, time: Number(m[1])*60 + Number(m[2])})
    const words = []
    if (!marks.length || raw.slice(0, marks[0].at).trim()) return {text, words}
    for (let i = 0; i < marks.length; i++) {
        const mark = marks[i], following = marks[i+1]
        const w = raw.slice(mark.end, following ? following.at : raw.length).trim()
        const s = mark.time
        if (!w && !following) break
        const e = following ? following.time : Math.min(next, s + 0.65)
        if (!w || s < start - 0.05 || e <= s || e > next + 0.05) return {text, words: []}
        words.push({w, s, e})
    }
    return {text, words}
}

// Give short words a minimum share and avoid stretching long spellings.
function weight(word) {
    const vowels = word.toLowerCase().match(/[aeiouyà-öø-ÿ]+/g)
    return 0.55 + 0.68 * (vowels ? vowels.length : 1) + 0.11 * Math.min(10, word.length)
}

// Value at a given share of the sorted samples, interpolated.
function quantile(samples, share) {
    const sorted = samples.slice().sort((a, b) => a - b)
    const at = (sorted.length - 1) * share, low = Math.floor(at)
    return sorted[low] + (sorted[Math.min(low + 1, sorted.length - 1)] - sorted[low]) * (at - low)
}

// Seconds per weight unit in the lines from..to. A gap covers the singing
// and the breath after it, so the tightly packed lines show the real pace.
function paceOf(rows, from, to, skip) {
    const samples = []
    for (let i = Math.max(0, from); i <= Math.min(rows.length - 1, to); i++) {
        const row = rows[i], marked = row.words
        if (i === skip || row.weights.length < 3) continue
        if (!marked.length && i === rows.length - 1) continue
        const span = marked.length ? marked[marked.length-1].e - marked[0].s
                                   : row.next - row.start - 0.16
        if (span > 0) samples.push(Math.max(0.09, Math.min(0.40, (span - 0.45) / row.total)))
    }
    if (!samples.length) return 0.28
    return 0.28 + (quantile(samples, 0.3) - 0.28) * Math.min(1, samples.length / 3)
}

// The song sets the pace, the neighbouring lines adjust it for fast verses.
function nearbyPace(rows, index, songPace) {
    return Math.min(songPace * 1.15, paceOf(rows, index - 4, index + 4, index))
}

// A line can't take longer to sing than its shortest repetition.
function shortestRepeats(rows) {
    const key = row => row.text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim()
    const shortest = {}
    rows.forEach((row, i) => {
        // The end of the last line is only a guess. Under 0.8 s is a bad stamp.
        const gap = row.next - row.start
        if (i < rows.length - 1 && gap >= 0.8)
            shortest[key(row)] = Math.min(shortest[key(row)] ?? Infinity, gap)
    })
    return rows.map(row => shortest[key(row)] ?? Infinity)
}

function estimateWords(rows, index, songPace, shortest) {
    const {start, next, parts, weights, total} = rows[index]
    const gap = Math.max(0, next - start)
    const available = gap - Math.min(0.16, gap * 0.05)
    let body = available, sustain = 0
    // Keep the existing rhythm for tightly packed lines. With more room,
    // let the last word carry most of the extra time. Saturate smoothly
    // so a small timestamp change can't cut the estimate by two seconds.
    const pace = nearbyPace(rows, index, songPace)
    const normal = Math.min(Math.max(1.6, parts.length * 0.24, 0.45 + total * pace),
                            shortest - Math.min(0.16, shortest * 0.05))
    if (available > normal) {
        const spare = available - normal
        const limit = Math.max(0.7, Math.min(1.9, pace * 4.5))
        body = normal
        sustain = limit * (1 - Math.exp(-spare / limit))
    }
    let acc = 0
    return parts.map((w, i) => {
        const s = start + body * acc / total
        acc += weights[i]
        const e = start + body * acc / total
        // Finish the letters before the hold. Keep the whole word lit while
        // the singer sustains the note instead of stretching its spelling.
        if (i === parts.length - 1 && sustain > 0)
            return {w, s, e: e + sustain, holdFrom: e}
        return {w, s, e}
    })
}

function build(input, trackLength) {
    // Some files place a blank end marker just milliseconds after a
    // lyric, or at the exact start of the next one. Ignore those markers.
    const lines = input.filter((line, i) => {
        if (String(line[1] || "").trim()) return true
        const before = input[i-1], after = input[i+1]
        return !(before && line[0] - before[0] < 0.25) && !(after && after[0] - line[0] < 0.25)
    })
    const rows = lines.map(([start, raw], i) => {
        const next = i + 1 < lines.length ? lines[i+1][0]
                   : trackLength > start ? trackLength : start + 6
        const {text, words} = segments(String(raw || ""), start, next)
        const parts = text ? text.split(/\s+/) : []
        const weights = parts.map(weight)
        const total = weights.reduce((a, b) => a + b, 0)
        return {start, next, text, words, parts, weights, total}
    })
    const songPace = paceOf(rows, 0, rows.length - 1, -1)
    const shortest = shortestRepeats(rows)
    const out = []
    let group = 0, first = 0
    for (let i = 0; i < rows.length; i++) {
        const {start, next, text} = rows[i]
        const words = rows[i].words.length || !text ? rows[i].words : estimateWords(rows, i, songPace, shortest[i])
        if (i && (start - out[i-1].sungEnd > 2.1 || !out[i-1].text ||
                  (i-first >= 3 + group%3 && start - lines[first][0] >= 8))) {
            group++
            first = i
        }
        const sungEnd = words.length ? words[words.length-1].e : start
        out.push({start, next, sungEnd, text, words, group, within: i-first})
    }
    return out
}

// A small preroll lets the letters form before the first syllable. Never
// spend more than a fifth of a rapid line bringing in its successor.
function visibleLine(lines, now) {
    let lo = 0, hi = lines.length - 1, i = -1
    while (lo <= hi) {
        const m = (lo + hi) >> 1
        const line = lines[m]
        const lead = m ? Math.min(0.24, (line.start - lines[m-1].start)*0.2) : 0.24
        if (line.start - (line.text ? lead : 0) <= now) { i = m; lo = m+1 }
        else hi = m-1
    }
    if (i < 0 || !lines[i].text) return -1
    const line = lines[i]
    return now > line.sungEnd + 1.2 && (i === lines.length-1 || line.next - line.sungEnd > 1.8) ? -1 : i
}

// Interpolate only between recent player readings. Never add a persistent
// correction to an independently moving clock.
function position(reading, now, rate, fallback) {
    if (reading) {
        const age = now - reading.stamp
        if (age >= -0.01 && age <= 1.25)
            return Math.max(0, reading.seconds + Math.max(0, age) * rate)
    }
    return Math.max(0, fallback)
}

function jumped(previous, current, dt, rate) {
    return Math.abs(current - previous - dt * rate) > 0.35
}
