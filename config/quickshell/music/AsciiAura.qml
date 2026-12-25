import QtQuick
import "AsciiField.js" as Field
import "WordThemes.js" as Themes
import "WordArt.js" as Art
import "GlyphAtlas.js" as Atlas

// The original noise field, sonar rings and themed ASCII art, in a canvas
// that travels with the line instead of repainting the entire desktop.
Canvas {
    id: aura
    required property color accent
    required property color secondary
    required property var targetLine
    required property real time
    required property real now
    required property bool playing
    required property string mono
    required property string ramp
    required property string noiseGlyphs
    required property var bands
    required property real pulse
    readonly property real cw: 8
    readonly property real chh: 15

    property var atlas: null
    readonly property string atlasKey: mono + accent + secondary
    onAtlasKeyChanged: atlas = null
    Timer {
        interval: 66
        repeat: true
        running: aura.visible && aura.playing && aura.targetLine.gone < 0.91
        onTriggered: aura.requestPaint()
    }

    function h2(x, y) { const v = Math.sin(x * 127.1 + y * 311.7) * 43758.5453; return v - Math.floor(v) }
    function toScreen(L, x, y) {
        return L.mapToItem(aura, x, y)
    }
    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        const L = targetLine
        if (!L || !L.entry || !L.layout.letters.length) return
        ctx.font = '12px "' + mono + '"'
        ctx.fillStyle = String(accent)
        ctx.textBaseline = "top"
        const t = time, R = ramp, NZ = noiseGlyphs
        if (!atlas) atlas = Atlas.build(ctx, R + NZ + "~v',|`3()oO$", [String(accent), String(secondary)],
                                        10, 18, width, height)
        let tintIndex = 0
        const cache = atlas, wCanvas = width, hCanvas = height, seedLine = L.lineIdx
        const H = n => h2(n, seedLine)
        function put(ch, x, y, alpha, alternate) {
            const margin = Math.min(x, y, wCanvas - x, hCanvas - y)
            if (alpha <= 0.02 || margin <= 0) return
            ctx.globalAlpha = Math.min(1, alpha) * Math.min(1, margin / 36)
            const k = cache && ch.length === 1 ? cache.chars.indexOf(ch) : -1
            if (k >= 0) {
                const w = cache.cellWidth, h = cache.cellHeight
                const tint = alternate ? 1 - tintIndex : tintIndex
                ctx.drawImage(cache.image, (k % cache.columns)*w, (tint*cache.rows + Math.floor(k/cache.columns))*h,
                              w, h, Math.round(x - 1), Math.round(y - 1), w, h)
            } else {
                ctx.fillText(ch, x, y)
            }
        }
        const live = 1 - L.gone
        const fade = live * Math.min(1, L.age * 1.5)
        const box = L.mapToItem(aura, 0, 0, L.width, L.height)
        const r = {x: box.x, y: box.y, w: box.width, h: box.height}
        const rx = r.w / 2 + 150, ry = r.h / 2 + 100
        Field.draw(put, R, t, fade * (0.47 + pulse * 0.17), width, height, rx, ry, cw, chh)

        tintIndex = 1
        ctx.fillStyle = String(secondary)
        // Derive ring age from the word timestamp. Seeking leaves no stale rings.
        const boxes = L.layout.boxes
        for (let wi = 0; wi < L.entry.words.length; wi++) {
            const word = L.entry.words[wi]
            const age = now - word.s
            if (age < 0 || age > 1.6) continue
            const box = boxes[wi]
            if (!box) continue
            const origin = toScreen(L, box.cx, box.cy)
            const emph = box.em || word.w.length >= 6
            const rad = age * (emph ? 340 : 230)
            const life = live * Math.exp(-age * (emph ? 1.3 : 2.0))
            const band = emph ? 22 : 14
            const count = Math.ceil(2 * Math.PI * rad / cw)
            for (let i = 0; i < count; i++) {
                const angle = i / count * Math.PI * 2
                const dist = rad + (H(i + wi) - 0.5) * band
                const x = origin.x + Math.cos(angle) * dist * 1.12
                const y = origin.y + Math.sin(angle) * dist
                put(R[Math.min(9, 1 + Math.floor(life * 8 + H(i) * 2))],
                    Math.round(x / cw) * cw, Math.round(y / chh) * chh, life * 0.73)
            }
        }

        ctx.fillStyle = String(accent)
        tintIndex = 0
        // Entry: loose noise glyphs drift in from around the line
        // and settle into it while the letters decode.
        if (L.age < 0.8 && L.gone === 0) {
            const k0 = L.age / 0.8
            const ease = 1 - Math.pow(1 - k0, 3)
            const n = Math.min(70, Math.floor(r.w / 14))
            for (let i = 0; i < n; i++) {
                const tx = r.x + H(i * 3.7 + L.lineIdx) * r.w
                const ty = r.y + H(i * 5.1 + L.lineIdx) * r.h
                const ang = H(i * 9.3 + L.lineIdx) * 6.283
                const dist = 60 + H(i * 2.2) * 140
                const x = tx + Math.cos(ang) * dist * (1 - ease)
                const y = ty + Math.sin(ang) * dist * 0.6 * (1 - ease)
                put(NZ[Math.floor(H(i + Math.floor(t * 18)) * NZ.length)], x, y,
                    Math.sin(Math.PI * k0) * 0.7)
            }
        }
        // Exit: the line crumbles into ramp glyphs that fall.
        if (L.gone > 0) {
            const n = Math.min(160, Math.floor(r.w * r.h / 900))
            for (let i = 0; i < n; i++) {
                const sx = r.x + H(i * 1.3 + L.lineIdx) * r.w
                const sy = r.y + H(i * 2.9 + L.lineIdx) * r.h
                const gl = Math.max(0, L.gone * 1.4 - H(i * 7.7) * 0.4)
                if (gl <= 0 || gl >= 1) continue
                put(R[Math.max(1, Math.round((1 - gl) * 9))],
                    sx + (H(i * 4.1) - 0.5) * 80 * gl, sy + gl * gl * (120 + H(i * 5.3) * 160), (1 - gl) * 0.8)
            }
        }
        // Song words: ASCII art of their own around the word.
        for (let i = 0; i < boxes.length; i++) {
            const box = boxes[i]
            if (!box || !box.th) continue
            const th = box.th
            const amp = live * Math.min(1, L.age * 3) * Themes.strength(L.entry.words, i, now)
            if (amp < 0.02) continue
            const c = toScreen(L, box.cx, box.cy)
            const ww = box.w * L.fit / scale, wh = box.h * L.fit / scale
            tintIndex = i % 2
            ctx.fillStyle = String(tintIndex ? secondary : accent)
            const seed = seedLine * 13 + i
            if (th === "wave") {
                for (let q = -10; q <= 10; q++) {
                    const y = c.y + wh * (0.66 + 0.14 * Math.sin(q * 0.7 - t * 3))
                    put(q % 3 ? "~" : ".", c.x + q * ww * 0.073, y, amp * (1 - Math.abs(q) / 11))
                }
            } else if (th === "flight") {
                for (let q = 0; q < 6; q++) {
                    const ph = (t * 0.29 + H(seed + q)) % 1
                    const x = c.x + ww * (H(seed + q * 7) - 0.5 + ph * 0.36)
                    put(Math.sin(t * 4 + q) > 0 ? "\\/" : "v", x, c.y - wh * (0.4 + ph * 2),
                        Math.sin(Math.PI * ph) * amp)
                }
            } else if (th === "time") {
                for (let q = 0; q < 12; q++) {
                    const a = Math.PI * q / 6
                    const tick = q === Math.floor(now * 2) % 12
                    put(tick ? "+" : ".", c.x + (ww * 0.56 + cw) * Math.sin(a),
                        c.y - wh * 0.86 * Math.cos(a), amp * (tick ? 1 : 0.57))
                }
            } else if (th === "love") {
                // little <3 drifting up and swaying
                for (let q = 0; q < 9; q++) {
                    const ph = (t * 0.35 + H(seed + q)) % 1
                    const x = c.x + (H(seed * 3 + q) - 0.5) * ww * 1.3 + Math.sin(t * 2 + q) * 10
                    const y = c.y + wh * 0.3 - ph * wh * 2.6
                    put(q % 3 ? "<3" : "*", x, y, Math.sin(Math.PI * ph) * amp * 0.9)
                }
            } else if (th === "fire") {
                // sparks and flame tips rising off the word
                for (let q = 0; q < 26; q++) {
                    const ph = (t * (0.9 + H(seed + q * 2) * 0.8) + H(seed + q)) % 1
                    const x = c.x + (H(seed * 5 + q) - 0.5) * ww + Math.sin(t * 7 + q * 2.3) * 6 * ph
                    const y = c.y - wh * 0.45 - ph * wh * 1.6
                    put("^'*.`"[Math.min(4, Math.floor(ph * 5))], x, y, (1 - ph) * amp)
                }
            } else if (th === "rain") {
                // drops falling through and below the word
                for (let q = 0; q < 30; q++) {
                    const ph = (t * (0.7 + H(seed + q) * 0.5) + H(seed * 2 + q)) % 1
                    const x = c.x + (H(seed * 7 + q) - 0.5) * ww * 1.5
                    const y = c.y - wh * 1.4 + ph * wh * 3.4
                    put(ph > 0.92 ? "," : (q % 4 ? "|" : "/"), x, y, Math.sin(Math.PI * ph) * amp * 0.7)
                }
            } else if (th === "stars") {
                // a sky of twinkling marks around the word
                for (let q = 0; q < 22; q++) {
                    const ang = H(seed + q * 3) * 6.283, rad = 0.6 + H(seed + q * 5) * 0.9
                    const x = c.x + Math.cos(ang) * ww * 0.7 * rad
                    const y = c.y + Math.sin(ang) * wh * 1.4 * rad
                    const tw = Math.pow(Math.max(0, Math.sin(t * (1.5 + H(q) * 2) + q * 1.7)), 3)
                    put(tw > 0.7 ? "*" : (tw > 0.3 ? "+" : "."), x, y, (0.2 + tw * 0.8) * amp)
                }
            } else if (th === "beat") {
                // an equaliser under the word
                const cols = Math.max(6, Math.floor(ww / cw))
                for (let q = 0; q < cols; q++) {
                    const lvl = (bands[Math.floor(q * 16 / cols)] || 0) * 5 + pulse
                    const x = c.x - ww / 2 + q * cw
                    for (let b = 0; b < lvl; b++)
                        put(b > 3 ? "=" : "#", x, c.y + wh * 0.7 + (4 - b) * (chh * 0.75), amp * (0.35 + b * 0.12))
                }
            } else if (th === "echo") {
                // the word repeated in fading noise copies
                const txt = box.text
                for (let e = 1; e <= 3; e++) {
                    let ghost = ""
                    for (let z = 0; z < txt.length; z++)
                        ghost += H(z + e * 9 + Math.floor(t * 6)) < 0.3 + e * 0.15 ? NZ[Math.floor(H(z * 3 + e + Math.floor(t * 12)) * NZ.length)] : txt[z]
                    ctx.font = "bold 14px \"" + mono + "\""
                    put(ghost, c.x - ww / 2 + e * 14, c.y + wh * 0.4 + e * 18, amp * (0.6 - e * 0.15))
                    ctx.font = "12px \"" + mono + "\""
                }
            } else {
                const plot = (ch, dx, dy, alpha, alt) => put(ch, c.x+dx, c.y+dy, amp*alpha, alt)
                Art.draw(th, plot, ww, wh, t, now - L.entry.words[i].s, pulse, seed)
            }
        }
    }
}
