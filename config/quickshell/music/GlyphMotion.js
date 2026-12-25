// Additional letter choreography in em units. Arrival, voice and release
// use separate clocks so a held note keeps moving after the line settles.
function pose(kind, letter, t, arrival, hit, gone, band, pulse, side, seed) {
    const i = letter.i, parity = i % 2 ? 1 : -1
    const wave = Math.sin(0.61*i - t*3.4)
    const start = 1 - arrival
    const beat = 0.15*hit + 0.08*pulse
    let x = 0, y = 0, roll = 0, flip = 0, scale = 1
    switch (kind) {
    case "echo":
        y = -beat + 0.09*wave
        x = side*start + 0.05*wave
        break
    case "prism":
        x = parity*(1.6*start + gone)
        y = parity*(0.08*wave + beat)
        roll = parity*start*65
        break
    case "sweep":
        x = side*(3.4*start - 2*gone)
        y = -0.16*wave - beat
        roll = -side*(start*36 + wave*6)
        break
    case "tide":
        y = (0.24 + band*0.16)*wave - beat
        roll = 12*Math.cos(i*0.61 - t*3.4)
        break
    case "flip":
        flip = parity*(start*175 + hit*34 + 12*wave + gone*160)
        y = parity*(0.68*start + beat)
        break
    case "spring":
        y = -1.6*start - (0.08 + hit*0.35)*Math.abs(Math.sin(t*5 - i*0.41))
        scale = 1 + 0.11*wave + beat
        break
    case "pendulum": {
        const swing = Math.sin(t*2.65 + letter.wi*1.2)
        roll = swing*(13 + 20*start + 8*hit)
        x = swing*(0.24 + start)
        y = -0.18*swing*swing - beat
        break
    }
    case "warp":
        x = (seed-0.5)*start*6
        y = parity*start*1.6
        scale = 1 + start*2.5 + 0.09*wave + beat
        roll = 120*parity*start
        break
    case "cascade":
        y = -start*(2 + seed*2) + gone*4 + 0.12*wave - beat
        roll = 40*start*parity
        break
    case "signal":
        y = -band*(0.22 + 0.29*hit) - beat
        x = parity*pulse*0.08
        scale = 1 + 0.15*band
        break
    case "reel":
        y = -hit*0.15 + 0.06*wave
        flip = -85*start + 9*wave + 75*gone
        scale = 1 + 0.08*hit
        break
    case "hero":
        scale = letter.em ? 1 + 0.06*wave + beat + 0.9*start : 1
        y = letter.em ? -beat : parity*(start + 0.06*wave)
        break
    case "split":
        x = (letter.wi % 2 ? 1 : -1)*(start*2.4 + 0.12*wave + beat + gone)
        y = -hit*0.18
        break
    case "arc":
        y = -0.14*wave - beat - start*1.8
        roll = wave*7 + (seed-0.5)*start*100
        break
    case "steps":
        x = -side*start*1.3
        y = -Math.abs(Math.sin(t*3 - letter.wi))*(0.1 + beat)
        roll = -side*(hit*12 + start*28)
        break
    }
    return {x, y, roll, flip, scale}
}
