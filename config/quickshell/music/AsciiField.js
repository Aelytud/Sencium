.pragma library

// The two octaves drift over the same lattice across all active lines.
// Only interpolation changes from frame to frame.
const lattice = new Float32Array(64*64)
for (let i = 0; i < lattice.length; i++) {
    const v = Math.sin((i % 64)*127.1 + (Math.floor(i/64) - 16)*311.7)*43758.5453
    lattice[i] = v - Math.floor(v)
}

function noise(x, y) {
    const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi
    const u = xf*xf*(3 - 2*xf), v = yf*yf*(3 - 2*yf)
    const top = ((yi+16) & 63)*64, bottom = ((yi+17) & 63)*64
    const left = xi & 63, right = (xi+1) & 63
    const a = lattice[top+left], b = lattice[top+right]
    const c = lattice[bottom+left], d = lattice[bottom+right]
    return a + (b-a)*u + (c-a)*v + (a-b-c+d)*u*v
}

function draw(put, ramp, t, gain, width, height, rx, ry, dx, dy) {
    if (gain <= 0.02) return
    const cx = width/2, cy = height/2
    for (let y = dy; y < height; y += dy) {
        const yy = ((y-cy)/ry)**2
        if (yy >= 1) continue
        const sy = y*0.02 - t*0.15
        const half = Math.sqrt(1-yy)*rx
        const end = Math.min(cx+half, width)
        for (let x = Math.max(dx, Math.ceil((cx-half)/dx)*dx); x < end; x += dx) {
            const sx = x*0.011 + t*0.22
            const v = 0.6*noise(sx, sy) + 0.4*noise(sx*2.1, sy*2.1) - 0.48
            if (v <= 0) continue
            const alpha = (1 - Math.sqrt(((x-cx)/rx)**2 + yy))*gain*Math.min(1, v*3)
            if (alpha > 0.02) put(ramp[Math.min(9, 1 + Math.floor(v*18))], x, y, alpha)
        }
    }
}
