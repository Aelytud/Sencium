// Cache polar coordinates and per-cell randomness for the lifetime of a
// grid. The two scenes in a transition share the same geometry.
function hash(i) {
    const n = Math.sin(i * 73.71 + 94.3) * 43758.54
    return n - Math.floor(n)
}

function level(bands, u) {
    const f = Math.min(1, u)*15, i = Math.floor(f)
    return bands[i] + (bands[Math.min(i+1, 15)] - bands[i]) * (f-i)
}

function build(width, height, dx, dy) {
    const w = width/2, h = height/2
    const cols = Math.floor(w/dx - 0.5), rows = Math.floor(h/dy - 0.5)
    const columns = []
    for (let i = -cols; i <= cols; i++) {
        const x = i*dx/w, cells = []
        for (let j = -rows; j <= rows; j++) {
            const y = j*dy/h
            const radius = Math.sqrt(x*x + y*y)
            const grain = hash(i + 173*j)
            const distance = radius - 0.58 - 0.29*grain
            if (distance >= 0.165) continue
            cells.push({j, y, radius, a: Math.atan2(y, x), grain, distance,
                        star: hash(i + j*101), py: Math.round(h + j*dy)})
        }
        if (cells.length) columns.push({i, x, cells, strand: hash(i), offset: hash(i+133), px: Math.round(w + i*dx)})
    }
    return {columns, dx, dy}
}

function draw(ctx, grid, cache, mode, mix, incoming, t, energy, bands, low, kick) {
    if (mix < 0.005) return
    const pi = Math.PI, sin = Math.sin, cos = Math.cos, abs = Math.abs
    const gain = 0.68 + energy*0.32
    const ramp = ".:-=+*#%@"
    const tilt = 0.55 + sin(t*0.83)*0.32
    const spin = t*0.58
    const inset = [3, 9, 12, 13].includes(mode) ? 1.24 : 1
    const overlap = (incoming ? 4 : -4)*mix*(1-mix)
    const cw = cache.cellWidth, chh = cache.cellHeight
    const ox = Math.round(cw/2), oy = Math.round(chh/2)
    for (const column of grid.columns) {
        const i = column.i, strand = column.strand
        const x = column.x * inset, u = abs(x), b = level(bands, u)
        const head = ((t*(0.27 + strand*0.43) + column.offset) % 1)*2.85 - 1
        const wave = sin(5*x - t*2)*(0.23 + b*0.26 + kick*0.15)
        const weave = 0.13*cos(10*x + t)
        const curtain = 0.32*cos(x*4 + t) + 0.12*sin(11*x - t*2)
        const span = sin(7*x - t*2)*(0.35 + b*0.25 + kick*0.15)
        const ridges = []
        if (mode === 14) {
            for (let k = 0; k < 5; k++) {
                const q = 6*x + k*2 + t*(0.5 + k*0.25)
                const ridge = -0.33 + k*0.27 - (0.19 + b*0.24 + kick*0.17)*abs(cos(q)) + u*0.15
                ridges.push({ridge, mark: sin(q*2) > 0 ? "\\" : "/"})
            }
        }
        for (const cell of column.cells) {
            const j = cell.j, y = cell.y * inset, v = abs(y)
            const r = cell.radius * inset, a = cell.a, grain = cell.grain
            let ink = 0, color = y < 0 ? 0 : 1, ch = ""
            switch (mode) {
            case 0: { // Two woven streams
                const d = y - wave
                const e = y + wave - weave
                ink = Math.max(1 - abs(d)/(0.1 + b*0.24), 1 - abs(e)/0.15)
                color = abs(d) < abs(e) ? 0 : 1
                break
            }
            case 1: { // Twinkling star field
                const seed = cell.star
                if (seed < 0.85 - kick*0.14) continue
                ink = (0.5 + kick*0.45 + 0.5*cos(t*4 + seed*237)) * (0.6 + b + kick)
                ch = ink > 0.92 ? "*" : ink > 0.6 ? "+" : "."
                color = seed > 0.96 ? 2 : i & 1
                break
            }
            case 2: { // Curtains of northern light
                const d = curtain - y - kick*(0.1 + b*0.1)
                ink = (1 - abs(d - 0.09)/(d > 0 ? 0.68 : 0.21))
                    * (0.58 + 0.29*sin(i*2 + t*3) + b*0.49)
                color = d > 0.23 ? 1 : 0
                if (d > 0.17 && ink > 0.44) ch = "|"
                break
            }
            case 3: { // Six rotating petals
                const petal = 0.38 + 0.24*cos(6*a + t) + low*0.14 + kick*0.08
                ink = Math.max(1 - abs(r - petal)/0.15, 1 - r/0.24)
                color = r < 0.22 ? 2 : r < petal ? 0 : 1
                break
            }
            case 5: { // Sonar
                const d = r*3 - t*1.7 - kick*0.34 - 0.11*sin(4*a + t)
                ink = (1 - abs(d - Math.round(d))*2) ** 3 * (1.35 - r + kick)
                color = Math.abs(Math.round(d)) % 2
                break
            }
            case 6: { // Twisted double helix
                ink = 1 - abs(v - abs(span))/0.12
                color = y*span > 0 ? 0 : 1
                if (ink < 0.2 && v < abs(span) && i % 3 === 0) { ink = 0.45; ch = ":" }
                break
            }
            case 7:
                ink = (0.07 + b*0.67 + kick*0.24 - v)*5
                if (ink > 0) ch = ramp[Math.min(8, Math.floor(2 + 8*v + b*2))]
                color = j === 0 ? 2 : i & 1
                break
            case 8: {
                const tail = head - y + kick*(0.12 + strand*0.09)
                if (tail < 0 || tail > 0.72 || strand < 0.35) continue
                ink = (1 - tail/0.72)*(0.67 + b)
                color = tail < 0.08 ? 2 : i & 1
                ch = "01/<>:+*"[Math.floor(hash(i*97 + j + Math.floor(t*6))*8)]
                break
            }
            case 9: { // Three inclined orbits
                for (let k = 0; k < 3; k++) {
                    const q = a + spin + k*pi/3
                    const d = Math.hypot(r*cos(q)/0.73, r*sin(q)/(0.17 + low*0.13 + kick*0.09))
                    const value = 1 - abs(d - 1)*5
                    if (value > ink) { ink = value; color = k }
                }
                if (r < 0.1 + kick*0.09) { ink = 1; ch = "@" }
                break
            }
            case 10: { // Topographic islands
                const z = 2*sin(x*3 + t)*cos(y*4 - t*0.4) + sin(x*5 + y*3 + t) + b + kick*0.38
                ink = (1 - abs(z - Math.round(z))*2) ** 2 * (1.15 - r*0.63)
                color = z > 0 ? 0 : 1
                break
            }
            case 11:
                ink = (0.5 + 0.5*cos(3*a + r*15 - t*3 - kick*1.25)) ** 2 * (1.24 - r + low*0.15)
                color = sin(3*a + r*15 - t*3 - kick*1.25) > 0 ? 1 : 0
                break
            case 12: {
                const ray = a*12/pi
                const reach = 0.33 + level(bands, abs(a)/pi)*0.49 + kick*0.21
                if (r < 0.17) continue
                ink = (1 - abs(ray - Math.round(ray))*2) * (1.3 - r*0.6) * Math.min(1, (reach-r)*8)
                color = r > reach - 0.08 ? 2 : Math.abs(Math.round(ray)) % 2
                break
            }
            case 13: { // Shaded rotating torus
                const q = a - spin
                const d = Math.hypot(r*cos(q), r*sin(q)/tilt) - 0.55
                const tube = 0.17 + low*0.09 + kick*0.09
                if (abs(d) >= tube) continue
                const z = Math.sqrt(1 - (d/tube)**2)
                ink = (0.26 + z*0.46 + 0.28*cos(q + t*2 + d*6))*Math.min(1, z*2)
                color = sin(q) > 0 ? 1 : 0
                break
            }
            case 14: {
                for (let k = 0; k < 5; k++) {
                    const d = y - ridges[k].ridge
                    if (d < 0) continue
                    ink = 1 - d/0.25
                    color = k % 2
                    ch = d < 0.07 ? ridges[k].mark : d < 0.14 ? ":" : "."
                }
                break
            }
            case 15: {
                const z = Math.log(0.06 + r)*3.5 - t*3 - kick*0.34
                const spoke = a*8/pi + r*2 - t
                ink = (1 - abs(z - Math.round(z))*2) * (0.62 + 0.4*cos(spoke*pi*2) + b*0.26)
                color = Math.abs(Math.round(z)) % 2
                ch = ink > 0.8 ? "X" : ink > 0.5 ? "+" : "."
                break
            }
            }
            if (ink <= 0) continue
            // Only evaluate the cloud boundary and transition for occupied cells.
            let distance = cell.distance
            if (distance > -0.24) {
                distance -= 0.055*sin(5*a + t*0.8) + 0.035*cos(9*a - t*0.53)
                if (distance >= 0.075) continue
            }
            let life = 1
            if (overlap) {
                const delay = 0.15*sin(column.x*5 + cell.y*3 + t*0.35) + 0.09*(grain - 0.5)
                const blend = mix + overlap*delay
                life = blend*blend*(3 - 2*blend)
            }
            // A beat pushes denser glyphs through the shape, leaving the
            // surrounding space and overall layer opacity unchanged.
            const density = Math.min(1, ink * (1 + 0.55*kick)) * Math.min(1, (0.075-distance)/0.22)
            const strength = density * Math.sqrt(life)
            if (strength < 0.035) continue
            const mark = strength < 0.26 ? (strength < 0.14 ? "." : ":")
                : ch || ramp[Math.floor(strength*8)]
            const c = ink > 1.1 - 0.32*kick ? 2 : color
            const k = cache.chars.indexOf(mark)
            ctx.globalAlpha = gain * life * Math.min(1, density*1.45)
            ctx.drawImage(cache.image, (k % cache.columns)*cw, (c*cache.rows + Math.floor(k/cache.columns))*chh,
                          cw, chh, column.px - ox, cell.py - oy, cw, chh)
        }
    }
}
