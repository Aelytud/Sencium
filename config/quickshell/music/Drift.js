// Coordinates are fractions of the screen. Keep velocity across retargets,
// including song changes. Use the same speed in pixels on both axes.
function advance(state, target, dt, aspect, calm) {
    const step = Math.min(0.05, Math.max(0, dt))
    const time = state.time + step
    const drift = calm ? 0 : 1
    const x = target.cx + drift * (target.horizontal ? 0.065 : 0.025) * Math.sin(time * 0.053)
    const y = target.y + drift * (target.horizontal ? 0.018 : 0.075) * Math.sin(time * 0.042 + 1.6)
    const dx = (x - state.x) * aspect
    const dy = y - state.y
    const distance = Math.hypot(dx, dy)
    // Approach cruising speed gradually and coast to a stop near the target.
    const limit = calm ? 0.008 : 0.016
    const rate = Math.min(0.16, limit / Math.max(0.001, distance))
    const turn = 1 - Math.exp(-step * 0.48)
    const vx = state.vx + (dx * rate / aspect - state.vx) * turn
    const vy = state.vy + (dy * rate - state.vy) * turn
    return {x: state.x + vx * step, y: state.y + vy * step, vx, vy, time}
}

// A verse has a home, each line has a separate resting point. Positions
// depend only on the track and timestamps, including after a seek.
function place(area, seed, entry, calm) {
    const horizontal = area === "top" || area === "bottom"
    const group = calm || !entry ? 0 : entry.group
    const within = calm || !entry ? 0 : entry.within
    const phase = seed*0.013 + group*2.4
    const side = area === "sides" ? (seed+group)%2 === 0 : area === "left"
    const swing = calm ? 0 : Math.sin(phase + within*2.37)
    const turn = calm ? 0 : Math.cos(phase*1.41 + within*1.72)
    const inset = 0.255 + 0.033*turn
    const homeX = horizontal ? 0.5 + 0.11*Math.sin(phase) : side ? 0.26 : 0.74
    const homeY = horizontal ? (area === "top" ? 0.21 : 0.79) : 0.5 + 0.085*Math.cos(phase)
    return {
        cx: horizontal ? homeX + 0.084*swing : side ? inset : 1-inset,
        y: horizontal ? homeY + 0.024*turn : homeY + 0.105*swing,
        width: horizontal ? 0.49 + 0.04*turn : 0.316 + 0.03*swing,
        horizontal, homeX, homeY
    }
}
