pragma ComponentBehavior: Bound
import QtQuick
import "GlyphMotion.js" as Motion
import "WordThemes.js" as Themes

// Original Sencium kinetic typography, scoped to the visible lyric slot.
// The parent steers the entire composition, including its ASCII field.
Item {
    id: root
    required property var entry
    required property string styleName
    required property int seed
    required property real now         // when words light up
    required property real shownNow    // when the line comes in, a little earlier
    required property real fontPx
    required property real gone
    property bool lightSurface: false
    property color foreground: "#fafaff"
    required property color accent
    required property color secondary
    required property real pulse
    required property var bands
    required property string fontPoster
    required property string fontSerif
    required property string sans
    required property string mono
    required property bool leftSide
    required property bool playing
    // Seeking into a line must also advance its entrance animation.
    readonly property real clock: entry ? Math.max(0, shownNow - entry.start + 0.24) : 0

    function kinetic(kind, font, size, track, row, roll, stagger, dur) {
        return {kind, font, size, track, row, roll, stagger, dur, mode: "entry", kinetic: true,
                caps: font === "poster" ? "upper" : font === "mono" ? "lower" : "none",
                weight: font === "serif" || font === "mono" ? Font.Bold : Font.Black,
                italic: font === "serif", emph: kind === "hero" || kind === "warp"}
    }
    readonly property var styles: ({
        // Family, size, tracking, leading, tilt, stagger and entrance duration.
        echo:     kinetic("echo", "poster", 1.25, 0.01, 1.34, -4, 0.022, 0.52),
        prism:    kinetic("prism", "sans", 1.12, 0.05, 1.23, 2, 0.013, 0.46),
        sweep:    kinetic("sweep", "serif", 1.18, 0.01, 1.27, -8, 0.031, 0.59),
        tide:     kinetic("tide", "serif", 1.12, 0.04, 1.48, 0, 0.024, 0.53),
        flip:     kinetic("flip", "mono", 0.96, 0.04, 1.25, 0, 0.032, 0.51),
        spring:   kinetic("spring", "sans", 1.22, 0.04, 1.29, 3, 0.019, 0.43),
        pendulum: kinetic("pendulum", "serif", 1.17, 0.04, 1.34, 0, 0.028, 0.69),
        warp:     kinetic("warp", "poster", 1.13, 0.02, 1.14, -3, 0.015, 0.52),
        cascade:  kinetic("cascade", "mono", 0.99, 0.03, 1.72, 0, 0.038, 0.61),
        signal:   kinetic("signal", "mono", 0.94, 0.09, 1.78, 0, 0.012, 0.33),
        reel:     kinetic("reel", "poster", 1.43, 0.01, 1.42, 0, 0.019, 0.45),
        hero:     kinetic("hero", "serif", 1.18, 0.01, 1.16, -3, 0.021, 0.49),
        split:    kinetic("split", "poster", 1.16, 0.01, 1.18, 0, 0.018, 0.44),
        arc:      kinetic("arc", "sans", 1.11, 0.04, 1.45, 0, 0.03, 0.62),
        steps:    kinetic("steps", "poster", 1.26, 0.03, 1.22, -2, 0.025, 0.43),
        poster:   { font: "poster", weight: Font.Black,      italic: false, caps: "upper", size: 1.25, track: 0.00,  row: 0.92, roll: -3, emph: true,  mode: "entry", stagger: 0.028, dur: 0.45, kind: "drop" },
        serif:    { font: "serif",  weight: Font.DemiBold,   italic: true,  caps: "none",  size: 1.20, track: 0.00,  row: 1.10, roll: 0,  emph: false, mode: "sung",  stagger: 0,     dur: 0.22, kind: "rise" },
        outline:  { font: "sans",   weight: Font.Black,      italic: false, caps: "upper", size: 1.30, track: 0.02,  row: 0.98, roll: 2,  emph: true,  mode: "entry", stagger: 0.016, dur: 0.50, kind: "outline" },
        thin:     { font: "sans",   weight: Font.Medium,     italic: false, caps: "lower", size: 0.95, track: 0.14,  row: 1.30, roll: 0,  emph: false, mode: "entry", stagger: 0.022, dur: 0.60, kind: "slide" },
        scatter:  { font: "sans",   weight: Font.Black,      italic: false, caps: "none",  size: 1.05, track: -0.01, row: 1.12, roll: 0,  emph: true,  mode: "entry", stagger: 0.030, dur: 0.50, kind: "pop", scatter: true },
        type:     { font: "mono",   weight: Font.Bold,       italic: false, caps: "lower", size: 0.62, track: 0.02,  row: 1.40, roll: 0,  emph: false, mode: "sung",  stagger: 0,     dur: 0.01, kind: "type" },
        glitch:   { font: "mono",   weight: Font.Bold,       italic: false, caps: "upper", size: 0.92, track: 0.06,  row: 1.25, roll: 0,  emph: true,  mode: "entry", stagger: 0.035, dur: 0.95, kind: "glitch" },
        vertical: { font: "poster", weight: Font.Black,      italic: false, caps: "upper", size: 1.60, track: 0.02,  row: 1.00, roll: 0,  emph: false, mode: "entry", stagger: 0.022, dur: 0.45, kind: "drop", vertical: true }
    })
    readonly property var themeFonts: ({
        serif:  {font: "serif", weight: Font.Bold, italic: true, caps: "none"},
        mono:   {font: "mono", weight: Font.Bold, italic: false, caps: "upper"},
        poster: {font: "poster", weight: Font.Black, italic: false, caps: "upper"}
    })

    readonly property string ramp: " .:-=+*#%@"
    readonly property string noiseGlyphs: "!<>-_\\/[]{}=+*^?#%@01x$&"

    function hash(n) {
        const v = Math.sin(n * 12.9898 + 78.233) * 43758.5453
        return v - Math.floor(v)
    }
    function familyFor(f) {
        return f === "poster" ? fontPoster : (f === "serif" ? fontSerif : (f === "mono" ? mono : sans))
    }

    // Metrics at 100 px for every family/weight in use; widths are
    // scaled to the letter size.
    FontMetrics { id: fmPoster; font.family: root.fontPoster; font.pixelSize: 100; font.weight: Font.Black }
    FontMetrics { id: fmSerif;  font.family: root.fontSerif;  font.pixelSize: 100; font.italic: true; font.weight: Font.Bold }
    FontMetrics { id: fmBlack;  font.family: root.sans;       font.pixelSize: 100; font.weight: Font.Black }
    FontMetrics { id: fmMedium; font.family: root.sans;       font.pixelSize: 100; font.weight: Font.Medium }
    FontMetrics { id: fmMono;   font.family: root.mono;       font.pixelSize: 100; font.weight: Font.Bold }
    function metrics(f) {
        if (f.font === "poster") return fmPoster
        if (f.font === "serif") return fmSerif
        if (f.font === "mono") return fmMono
        return f.weight === Font.Medium ? fmMedium : fmBlack
    }

    AsciiAura {
        opacity: root.lightSurface ? 0.38 : 1
        anchors.centerIn: parent
        // Bound the backing texture independently of the full-resolution type.
        scale: Math.max(1, root.width/960, root.height/480)
        width: Math.ceil((root.width + root.fontPx * 6) / scale)
        height: Math.ceil((Math.min(root.height, (line.st.vertical ? line.width : line.height) * line.fit) + root.fontPx * 6) / scale)
        targetLine: line
        accent: root.accent
        secondary: root.secondary
        time: root.clock
        now: root.now
        playing: root.playing
        mono: root.mono
        ramp: root.ramp
        noiseGlyphs: root.noiseGlyphs
        bands: root.bands
        pulse: root.pulse
    }

    Item {
        id: line
        anchors.centerIn: parent
        readonly property int lineIdx: root.seed
        readonly property var entry: root.entry
        readonly property string styleName: root.styleName
        readonly property var st: root.styles[styleName] || root.styles.poster
        // Cap the stagger so even fast lines settle before the next lyric.
        readonly property real duration: entry ? Math.min(st.dur, 0.33, Math.max(0.09, (entry.sungEnd - entry.start) * 0.38)) : st.dur
        readonly property real stagger: entry ? Math.min(st.stagger, (entry.sungEnd - entry.start) * 0.36 / Math.max(1, entry.text.length)) : 0
        readonly property real maxW: Math.min(root.width, root.fontPx * 14)
        readonly property real gone: root.gone
        readonly property real age: root.clock
        readonly property bool leftSide: root.leftSide

        // Letters with their place, size and sung time.
        readonly property var layout: {
            const out = { letters: [], boxes: [], w: 1, h: 1 }
            if (!entry || !st) return out
            const fm = root.metrics(st)
            const base = root.fontPx * st.size
            const cased = (w, caps) => caps === "upper" ? w.toUpperCase() : (caps === "lower" ? w.toLowerCase() : w)
            let longest = 0
            for (let i = 1; i < entry.words.length; i++)
                if (entry.words[i].w.length > entry.words[longest].w.length) longest = i
            // A contrasting accent for the key word of a line: a
            // serif word in a poster line, a poster word in a serif
            // line. Song words always get their theme font.
            const accentFor = {
                poster: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                outline: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                thin: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                scatter: { font: "serif", weight: Font.Bold, italic: true, caps: "none" },
                serif: { font: "poster", weight: Font.Black, italic: false, caps: "upper" },
                vertical: { font: "serif", weight: Font.Bold, italic: true, caps: "none" }
            }[styleName]
            const matches = st.vertical ? null : Themes.match(entry.words)
            const words = entry.words.map((wd, i) => {
                const th = matches ? matches.themes[i] : ""
                const featured = matches?.featured === i
                let f = styleName === "hero" && i === longest ? root.styles.poster
                      : styleName === "split" && i % 2 ? root.styles.serif
                      : featured && !st.kinetic ? root.themeFonts[Themes.family(th)]
                      : (accentFor && i === longest && wd.w.length >= 4 && root.hash(lineIdx * 3.7) < 0.75 ? accentFor : null)
                if (f && f.font === st.font && f.italic === st.italic) f = null
                const ff = f || st
                return { text: cased(wd.w, f ? f.caps : st.caps), s: wd.s, e: wd.holdFrom ?? wd.e, th: th,
                         holdUntil: wd.holdFrom !== undefined ? wd.e : 0,
                         fam: ff.font, wt: ff.weight, it: ff.italic, acc: !!f }
            })
            for (let i = 0; i < words.length; i++) {
                const wd = words[i]
                const wfm = wd.acc ? root.metrics({ font: wd.fam, weight: wd.wt }) : fm
                let k = 1
                if (st.scatter) k = 0.72 + root.hash(lineIdx * 31 + i) * 0.85
                else if (st.emph) k = (i === longest && wd.text.length >= 4) ? 1.42 : (wd.text.length <= 2 ? 0.8 : 1)
                if (matches?.featured === i && !st.kinetic) k = Math.max(k, 1.3)
                else if (wd.acc) k *= 1.12
                if (styleName === "hero") k = i === longest ? 1.85 : 0.69
                wd.size = Math.round(base * k)
                wd.idx = i
                wd.em = (styleName === "hero" && i === longest) || (!!st.emph && i === longest && wd.text.length >= 4) || matches?.featured === i
                wd.adv = []
                let w = 0
                for (let c = 0; c < wd.text.length; c++) {
                    const a = wfm.advanceWidth(wd.text[c]) * wd.size / 100 * (wd.it && wd.fam === "serif" ? 1.04 : 1)
                              + (wd.acc ? 0.01 : st.track) * wd.size
                    wd.adv.push(a)
                    w += a
                }
                if (!st.vertical && w > maxW) {
                    const shrink = maxW / w
                    wd.size *= shrink
                    wd.adv = wd.adv.map(a => a * shrink)
                    w = maxW
                }
                wd.w = w
                wd.rot = st.scatter ? (root.hash(lineIdx * 17 + i) - 0.5) * 16 : 0
                wd.dy = st.scatter ? (root.hash(lineIdx * 13 + i) - 0.5) * wd.size * 0.35 : 0
            }
            const stacked = ["reel", "split", "steps"].includes(styleName) && words.length <= 7
            const limit = st.vertical ? 1e9 : stacked && styleName !== "reel" ? maxW * 0.78 : maxW
            const rows = []
            let cur = [], curW = 0
            for (let i = 0; i < words.length; i++) {
                const wd = words[i]
                const space = fm.advanceWidth(" ") * wd.size / 100 * (st.scatter ? 1.25 : 1)
                const separate = stacked || (styleName === "hero" && (i === longest || i === longest + 1))
                if (cur.length && (separate || curW + space + wd.w > limit)) {
                    rows.push({ words: cur, w: curW }); cur = []; curW = 0
                }
                wd.space = cur.length ? space : 0
                curW += wd.space + wd.w
                cur.push(wd)
            }
            if (cur.length) rows.push({ words: cur, w: curW })
            const asc = fm.ascent / 100
            let top = 0, li = 0, widest = 1
            for (let r = 0; r < rows.length; r++) {
                const row = rows[r]
                const big = Math.max.apply(null, row.words.map(wd => wd.size))
                const baseline = top + big * asc
                widest = Math.max(widest, row.w)
                const width = st.vertical ? row.w : maxW
                let x = (width - row.w) / 2
                if (styleName === "split") x = (width - row.w) * (r % 2 ? 0.88 : 0.12)
                if (styleName === "steps") x = (width - row.w) * (r + 0.5) / rows.length
                for (let k = 0; k < row.words.length; k++) {
                    const wd = row.words[k]
                    x += wd.space
                    const n = wd.text.length
                    const topY = baseline - wd.size * (wd.acc ? root.metrics({font: wd.fam, weight: wd.wt}).ascent/100 : asc) + wd.dy
                    out.boxes[wd.idx] = {cx: x + wd.w/2, cy: topY + wd.size*0.56,
                                         w: wd.w, h: wd.size*1.1, th: wd.th, em: wd.em, text: wd.text}
                    for (let c = 0; c < n; c++) {
                        const bend = styleName === "arc" ? (x + wd.adv[c]/2 - width/2) / Math.max(1, row.w) : 0
                        out.letters.push({
                            ch: wd.text[c], x: x, y: topY + bend*bend*big*1.65, size: wd.size,
                            w: wd.adv[c], rot: wd.rot + bend*39, wi: wd.idx, em: wd.em,
                            fam: wd.fam, wt: wd.wt, it: wd.it, th: wd.th,
                            cs: wd.s + (wd.e - wd.s) * c / n, ce: wd.s + (wd.e - wd.s) * (c + 1) / n,
                            holdUntil: wd.holdUntil, i: li++
                        })
                        x += wd.adv[c]
                    }
                }
                top += big * st.row
            }
            out.w = st.vertical ? widest : maxW
            out.h = Math.max(1, top)
            return out
        }

        width: layout.w
        height: layout.h
        readonly property real fit: st.vertical ? Math.min(1, root.height / Math.max(1, width))
                                                : Math.min(1, root.height / Math.max(1, height))
        scale: fit
        rotation: st.vertical ? 90 : st.roll
        transform: Rotation {
            origin.x: line.width / 2
            origin.y: line.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: line.st.vertical ? 0 : (line.leftSide ? 8 : -8) + 1.5 * Math.sin(root.clock * 0.43)
        }

        Repeater {
            model: line.layout.letters
            delegate: Item {
                id: glyph
                required property var modelData
                readonly property var st: line.st
                readonly property real now: root.now
                // a: how far the letter has come in, lit: sung.
                readonly property real a: !st ? 0
                    : (st.mode === "entry"
                       ? Math.max(0, Math.min(1, (line.age - modelData.i * line.stagger) / line.duration))
                       : Math.max(0, Math.min(1, (now - modelData.cs + (kind === "rise" ? 0.09 : 0)) / st.dur)))
                readonly property real lit: Math.max(0, Math.min(1, (now - modelData.cs) / Math.max(0.06, modelData.ce - modelData.cs)))
                readonly property real ea: 1 - Math.pow(1 - a, 3)
                readonly property real back: a >= 1 ? 1 : 1 + 3.4 * Math.pow(a - 1, 3) + 2.4 * Math.pow(a - 1, 2)
                readonly property real bump: lit > 0 && lit < 1 ? Math.sin(Math.PI * lit) : 0
                // Each letter leaves on its own path when the line ends.
                readonly property real g: Math.max(0, Math.min(1, line.gone * 1.65 - 0.37 - root.hash(modelData.i + line.lineIdx * 7) * 0.28))
                readonly property real h1: root.hash(modelData.i * 3.1 + line.lineIdx)
                readonly property real h2: root.hash(modelData.i * 5.7 + line.lineIdx * 2)
                readonly property string kind: st ? st.kind : "drop"
                readonly property real sz: modelData.size
                readonly property bool wild: !root.lightSurface || kind === "glitch"
                readonly property string th: modelData.th || ""
                // Glitch lines and echo words break up for a frame now and then.
                readonly property bool flicker: wild && (kind === "glitch" || th === "echo")
                    && root.hash(Math.floor(root.clock * 9) * 1.37 + modelData.wi * 4.1 + line.lineIdx) < (th === "echo" ? 0.12 : 0.05)
                // Love beats, beat bounces, fire flickers in height.
                readonly property real themeScale: !wild ? 1
                    : th === "love" ? 1 + 0.08 * root.pulse + 0.05 * Math.pow(Math.max(0, Math.sin(root.clock * 5.2)), 8)
                    : th === "fire" ? 1 + 0.05 * Math.sin(root.clock * 13 + modelData.i * 1.7)
                    : 1
                readonly property real themeY: !th ? 0
                    : th === "fall" ? 0.23 * bump * sz
                    : th === "rise" || th === "bounce" ? -0.23 * bump * sz
                    : th === "break" || th === "bolt" ? (modelData.i % 2 ? 1 : -1) * 0.13 * bump * sz
                    : st.kinetic ? 0
                    : th === "beat" ? -(root.pulse * 0.16 + Math.abs(Math.sin(root.clock * 4.2 + modelData.i * 0.55)) * 0.06) * sz
                    : th === "wave" ? Math.sin(modelData.i * 0.79 - root.clock * 2.8) * sz * (0.09 + 0.06 * root.pulse)
                    : th === "flight" ? -sz * (0.13 * lit + 0.075 * Math.sin(root.clock * 2.2))
                    : th === "rain" ? Math.sin(root.clock * 1.3 + modelData.i * 0.8) * sz * 0.06
                    : 0
                // Decode: noise glyphs that settle into the letter; on
                // the way out it falls apart down the density ramp.
                readonly property string shown: {
                    const ch = modelData.ch
                    if (!wild || ch === " ") return ch
                    if (g > 0.47) return root.ramp[Math.max(1, Math.round((1 - g) * 9))]
                    const nz = k => root.noiseGlyphs[Math.floor(root.hash(modelData.i * 7 + k) * root.noiseGlyphs.length)]
                    if (kind === "glitch" && a < 1) return nz(Math.floor(root.clock * 26))
                    if (kind !== "type" && kind !== "rise" && a < 0.7) return nz(Math.floor(root.clock * 22))
                    if (flicker) return nz(Math.floor(root.clock * 30) + 3)
                    return ch
                }
                // The emphasised word hits harder and shakes while sung.
                readonly property real hit: (root.lightSurface ? 0.10 : modelData.em ? 0.6 : 0.3) * bump
                readonly property real shake: wild && modelData.em ? bump * sz * 0.045 : 0
                // Flying in from the camera: big and turned, settling down.
                readonly property real zoomIn: wild && kind !== "type" && kind !== "glitch" ? (1 - ea) * (kind === "rise" ? 0.7 : 1.6) : 0

                readonly property var pose: st.kinetic ? Motion.pose(kind, modelData, root.clock, ea, bump, g,
                    root.bands[modelData.i % 16] || 0, root.pulse, line.leftSide ? 1 : -1, h1) : null
                readonly property var word: line.entry?.words[modelData.wi]
                readonly property color ink: a < 0.7 || g > 0.47 ? root.secondary
                    : root.lightSurface ? (word && now >= word.s && now < word.e ? root.accent : root.foreground)
                    : bump > 0 || (lit > 0 && (modelData.holdUntil ? now < modelData.holdUntil : modelData.em))
                      ? root.accent : root.foreground
                readonly property real focusAmount: kind === "reel" && line.entry ? Math.max(0, 1 - Math.max(0,
                    line.entry.words[modelData.wi].s - now, now - line.entry.words[modelData.wi].e) / 0.32) : 1
                // Each word has its own small, bounded path around its baseline.
                readonly property real phase: line.lineIdx * 1.73 + modelData.wi * 2.4
                readonly property real speed: 0.83 + 0.48*root.hash(modelData.wi + line.lineIdx)
                readonly property real wordTime: root.clock * speed
                x: modelData.x + sz * 0.055 * Math.sin(wordTime + phase)
                y: modelData.y + sz * 0.076 * Math.cos(wordTime * 1.31 + phase)
                width: modelData.w
                height: sz * 1.25

                opacity: (kind === "type" ? (a > 0 ? 1 : 0)
                          : kind === "rise" ? ea
                          : root.lightSurface ? ea * (0.84 + 0.16 * lit)
                          : pose ? ea * (0.72 + 0.28 * lit)
                          : ea * (0.68 + 0.32 * lit)) * (1 - g) * (0.48 + 0.52*focusAmount)
                scale: (0.72 + 0.28*focusAmount) * (pose ? pose.scale : 1) * (kind === "pop" ? Math.max(0, back) : 1)
                       * (pose ? 1 : 1 + zoomIn)
                       * (1 + (kind === "type" ? 0 : pose ? hit*0.38 : hit)) * themeScale
                       * (wild ? 1 + glyph.g * (glyph.h2 * 1.8 - 0.6) : 1)

                transform: [
                    Translate {
                        x: (glyph.pose ? glyph.pose.x * glyph.sz : 0)
                           + (glyph.kind === "slide" ? (1 - glyph.ea) * glyph.sz * (glyph.wild ? 2.6 : 0.9) : 0)
                           + Math.sin(root.clock * 47 + glyph.modelData.i) * glyph.shake
                           + (glyph.flicker ? (root.hash(Math.floor(root.clock * 30) + glyph.modelData.i) - 0.5) * glyph.sz * 0.5 : 0)
                           + (glyph.kind === "glitch" && glyph.a < 1 ? (root.hash(Math.floor(root.clock * 20) + glyph.modelData.i * 3) - 0.5) * glyph.sz * 1.2 * (1 - glyph.a) : 0)
                           + (glyph.wild ? glyph.g * (glyph.h2 - 0.5) * glyph.sz * 2.4 : 0)
                        y: (glyph.pose ? glyph.pose.y * glyph.sz : 0)
                           + (glyph.kind === "drop" || glyph.kind === "outline" ? -(1 - glyph.ea) * glyph.sz * (glyph.wild ? 1.6 : 0.7)
                            : 0)
                           - (glyph.pose ? 0.04 : glyph.wild ? 0.18 : 0.06) * glyph.sz * glyph.bump
                           + Math.cos(root.clock * 53 + glyph.modelData.i) * glyph.shake
                           + glyph.themeY
                           + (glyph.wild ? Math.sin(root.clock * 1.5 + glyph.modelData.i * 0.42 + line.lineIdx) * glyph.sz * 0.04
                                           + Math.sin(root.clock * 0.7 + glyph.modelData.wi * 1.9) * glyph.sz * 0.07 : 0)
                           - (glyph.wild ? glyph.g * (glyph.h1 - 0.5) * glyph.sz * 2.1 : glyph.g * 10)
                    },
                    Rotation {
                        origin.x: glyph.width / 2; origin.y: glyph.height / 2
                        angle: glyph.modelData.rot + (glyph.pose ? glyph.pose.roll : 0)
                               + ((glyph.kind === "drop" || glyph.kind === "outline") ? (1 - glyph.ea) * (glyph.h1 > 0.5 ? 1 : -1) * (glyph.wild ? 75 : 30) : 0)
                               + (glyph.kind === "pop" && glyph.wild ? (1 - glyph.ea) * (glyph.h2 - 0.5) * 90 : 0)
                               + (glyph.wild ? glyph.g * (glyph.h1 - 0.5) * 400
                                               + Math.sin(root.clock * 0.8 + glyph.modelData.wi * 2.3 + line.lineIdx) * 3
                                               + glyph.bump * (glyph.h2 - 0.5) * 14 : 0)
                    },
                    // Letters coming in are turned away in depth too.
                    Rotation {
                        origin.x: glyph.width / 2; origin.y: glyph.height / 2
                        axis { x: glyph.pose ? 1 : 0; y: glyph.pose ? 0 : 1; z: 0 }
                        angle: glyph.pose ? glyph.pose.flip : glyph.wild && glyph.kind !== "type" && glyph.kind !== "glitch" ? (1 - glyph.ea) * (glyph.h2 > 0.5 ? 80 : -80) + glyph.g * 120 : 0
                    }
                ]

                // Columns of falling code and miniature equalizers share the
                // letter's transform, keeping them attached during release.
                Repeater {
                    model: glyph.kind === "cascade" || glyph.kind === "signal" ? 5 : 0
                    Text {
                        required property int index
                        readonly property bool meter: glyph.kind === "signal"
                        readonly property real level: root.bands[glyph.modelData.i % 16] || 0
                        readonly property int tick: Math.floor(root.clock * 9 + glyph.modelData.i * 13)
                        text: meter ? (index === 4 ? "+" : "=") : "10+*:."[ (tick + index) % 6 ]
                        font.family: root.mono
                        font.pixelSize: Math.max(8, glyph.sz * 0.26)
                        color: index % 2 ? root.secondary : root.accent
                        x: (glyph.width - width) / 2
                        y: meter ? glyph.sz * (1.12 + index * 0.12)
                                 : -glyph.sz * (0.19 + index * 0.21 - (root.clock * 2 % 1) * 0.18)
                        opacity: meter ? Math.max(0, Math.min(1, (level + glyph.bump) * 5 - index)) * 0.74
                                       : (1 - index/5) * (0.38 + glyph.bump * 0.5)
                    }
                }

                // Sparks: when a letter is sung, a few flecks burst
                // out of it and fade.
                Repeater {
                    model: glyph.wild && glyph.kind !== "type" && glyph.bump > 0 ? 4 : 0
                    Text {
                        required property int index
                        readonly property real ang: (glyph.h1 * 6.283) + index * 1.571 + root.hash(glyph.modelData.i * 9 + index) * 0.9
                        readonly property real dist: glyph.lit * glyph.sz * (0.55 + root.hash(glyph.modelData.i + index * 3) * 0.8)
                        visible: glyph.lit > 0 && glyph.lit < 1 && glyph.g === 0
                        text: "+.*:"[index]
                        font.family: root.mono
                        font.pixelSize: Math.max(9, glyph.sz * 0.27)
                        color: index % 2 ? root.secondary : root.accent
                        opacity: (1 - glyph.lit) * 0.9
                        x: glyph.width / 2 + Math.cos(ang) * dist - width / 2
                        y: glyph.sz * 0.6 + Math.sin(ang) * dist - height / 2
                    }
                }

                Repeater {
                    model: glyph.kind === "echo" ? 3 : glyph.kind === "prism" ? 2 : 0
                    Text {
                        required property int index
                        readonly property bool echo: glyph.kind === "echo"
                        readonly property real distance: glyph.sz * (0.05 + 0.1*glyph.bump + 0.06*root.pulse)
                        text: glyph.shown
                        font: face.font
                        color: index % 2 ? root.secondary : root.accent
                        opacity: (echo ? 0.32 - index*0.09 : 0.62) * (root.lightSurface ? 0.45 : 1)
                        x: echo ? (index+1)*distance*Math.sin(root.clock*3 + glyph.modelData.i*0.31) : (index ? distance : -distance)
                        y: echo ? (index+1)*(glyph.sz*0.11 + distance) : 0
                    }
                }
                Text {
                    id: face
                    text: glyph.shown
                    readonly property bool outlined: glyph.kind === "outline"
                    color: outlined ? Qt.rgba(glyph.ink.r, glyph.ink.g, glyph.ink.b, glyph.lit) : glyph.ink
                    style: outlined ? Text.Outline : Text.Normal
                    styleColor: glyph.ink
                    font.family: root.familyFor(glyph.modelData.fam || "sans")
                    font.weight: glyph.modelData.wt || Font.Black
                    font.italic: !!glyph.modelData.it
                    font.pixelSize: glyph.sz
                    renderType: Text.QtRendering
                }
            }
        }

        // Typewriter cursor after the last typed letter.
        Rectangle {
            readonly property var lastTyped: {
                if (line.st.kind !== "type") return null
                const ls = line.layout.letters
                const now = root.now
                let last = null
                for (let i = 0; i < ls.length; i++) if (ls[i].cs <= now) last = ls[i]
                return last
            }
            visible: !!line.st && line.st.kind === "type" && line.gone < 0.2
            x: lastTyped ? lastTyped.x + lastTyped.w + 2 : 0
            y: lastTyped ? lastTyped.y + lastTyped.size * 0.18 : 0
            width: Math.max(3, root.fontPx * line.st.size * 0.5)
            height: (lastTyped ? lastTyped.size : root.fontPx) * 1.0
            color: root.accent
            opacity: Math.sin(root.clock * 7) > 0 ? 0.9 : 0.15
        }
    }
}
