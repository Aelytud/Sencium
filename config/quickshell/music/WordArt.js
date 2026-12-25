.pragma library

// Local coordinates relative to the centre of a sung word. Everything is
// drawn through the lyric canvas's glyph atlas, without new QML objects.
const tau = Math.PI * 2
function draw(kind, plot, width, height, t, age, pulse, seed) {
    const sin = Math.sin, cos = Math.cos, abs = Math.abs
    const w = Math.max(24, width * 0.52), h = Math.max(15, height * 0.54)
    const k = Math.max(0, age)
    const hit = Math.exp(-k * 4) + 0.45 * pulse
    const turn = t * 2 + seed
    const top = -h - 10, floor = h + 6
    function noise(i) {
        const v = sin(seed * 1.971 + i * 12.77) * 43758.54
        return v - Math.floor(v)
    }
    function pair(mark, x, y, alpha) {
        plot(mark, x, y, alpha, false)
        plot(mark, -x, y, alpha, true)
    }
    switch (kind) {
    case "break": {
        const d = 7 + (1 - Math.exp(-k*6))*18
        plot("<", -d, top, 1)
        plot("/", 0, top, 0.8, true)
        plot("3", d, top, 1)
        for (let i = 0; i < 14; i++) {
            const p = (k*1.4 + i*0.14) % 1
            plot(i%2 ? "/" : "'", (noise(i)-0.5)*w*2*p, top - 36*p + 80*p*p, 1-p, i%2)
        }
        break
    }
    case "eyes": {
        const blink = Math.min(1, abs(sin(3*t + seed))*3)
        for (let i = -5; i <= 5; i++) {
            const y = (1 - (i/5)**2)*12*blink
            plot("_", i*6, top - 15 - y, 0.85)
            plot(".", i*6, top - 14 + y, 0.7)
        }
        plot("@", sin(turn)*13, top-11, blink, true)
        break
    }
    case "voice":
        for (let i = 0; i < 4; i++) {
            const p = (t*1.6 + i/4) % 1
            for (const side of [-1, 1]) {
                const x = side*(w + 8 + 36*p)
                plot(side === 1 ? ")" : "(", x, 0, 1-p, i%2)
                for (const sign of [-1, 1])
                    plot(".", x - side*4, sign*h*(0.28+p), 1-p, i%2)
            }
        }
        break
    case "hush":
        for (let i = 0; i < 12; i++) {
            const p = (t*0.54 + i/12) % 1
            pair(i%3 ? "." : "-", 4+w*(1-p), floor + 7*sin(i-t*2), (1-p)*0.8)
        }
        break
    case "bolt":
        for (let i = 0; i < 12; i++) {
            const phase = (i/12 + t*1.5) % 1
            const offset = (i%4 < 2 ? 1 : -1)*8 + 5*sin(t*11 + i)
            pair(i%4 === 1 ? "_" : i%4 < 2 ? "/" : "\\", w + 17 + offset,
                 (i-6)*h/4, 0.28 + 0.7*phase + 0.2*pulse)
        }
        break
    case "wind":
        for (let i = 0; i < 25; i++) {
            const p = (0.64*t + noise(i)) % 1
            const y = top - i%3*9 + 9*sin(5*p + turn + i%3)
            plot(i%4 ? "-" : "~", (p-0.5)*(2*w+60), y, sin(Math.PI*p), i%3 === 1)
        }
        break
    case "fall":
    case "rise": {
        const dir = kind === "rise" ? -1 : 1
        for (let i = -2; i <= 2; i++) {
            const p = (t*0.83 + 0.13*(2-abs(i))) % 1
            const y = dir*(h + 8 + 50*(dir > 0 ? p*p : p*(2-p)))
            plot(dir > 0 ? "v" : "^", i*w/2, y, 1-p, i%2)
            plot("|", i*w/2, y-13*dir, (1-p)*0.6)
        }
        break
    }
    case "speed":
        for (let i = 0; i < 5; i++) {
            const p = (t*(1.2 + 0.1*i) + noise(i)) % 1
            const x = (p*2-1)*(w+25), y = i%2 ? top-i*4 : floor+i*4
            for (let j = 0; j < 5; j++)
                plot(j ? "-" : ">", x-j*8, y, sin(Math.PI*p)*(1-j/5), i%2)
        }
        break
    case "stay":
        for (const side of [-1, 1]) {
            const x = side*(w + 11 + 24*hit)
            for (let i = -2; i <= 2; i++) plot("|", x, i*h/2, 0.7)
            for (const sign of [-1, 1]) plot("-", x - side*7, sign*h, 0.95, true)
            plot("|", side*5, top - 3, 0.78 + 0.18*sin(turn))
        }
        break
    case "away":
        for (let i = 0; i < 18; i++) {
            const p = (noise(i)+t*0.67)%1
            plot(p < 0.28 ? ">" : p < 0.5 ? ":" : ".", w*(0.3 + p) + 48*p*p,
                 (noise(i+37)-0.5)*(h*2 + 54*p), 1-p, i%2)
        }
        break
    case "back":
        for (let i = 0; i < 6; i++) {
            const p = (t*0.9 + i/6)%1
            plot("<", w*(1-2*p), floor, sin(Math.PI*p), true)
            plot("<", w*(1-2*p)+7, floor, sin(Math.PI*p)*0.63)
        }
        break
    case "touch":
        for (let i = 0; i < 10; i++) {
            const p = (t*0.75 + i/10)%1
            pair(p > 0.83 ? "+" : ".", w*(1-p), top + 13*sin(p*tau + t)*(1-p), p)
        }
        plot("*", 0, top, 0.6 + hit)
        break
    case "alone":
        plot("*", 0, top, 0.72 + 0.25*cos(turn))
        for (let i = 0; i < 15; i++) {
            const a = i*tau/15 + t*0.25, d = 1 + 0.2*sin(turn)
            plot(".", (w+28)*cos(a)*d, (h+28)*sin(a)*d, 0.44, true)
        }
        break
    case "dream":
        for (let i = 0; i < 12; i++) {
            const p = (noise(i) + t*(0.28 + i%3*0.1))%1
            plot(p < 0.5 ? "o" : p < 0.9 ? "O" : "*", w*(noise(i+45)*2-1) + 10*sin(turn+i),
                 top + 12 - p*65, sin(Math.PI*p), i%2)
        }
        break
    case "moon":
        for (let i = -4; i <= 4; i++) {
            const x = Math.sqrt(16-i*i)*4
            plot("(", -x, top - 18 + i*4, 0.86)
            plot("(", -x*cos(turn), top - 18 + i*4, 0.68, true)
        }
        plot("*", cos(turn)*37, top - 18 + sin(turn)*9, 1, true)
        break
    case "sun":
        for (let i = 0; i <= 12; i++) {
            const a = i*Math.PI/12, d = 28 + 7*sin(i*3+turn) + 8*hit
            plot("*", cos(a)*15, top - sin(a)*15, 0.88, true)
            plot(i%2 ? "." : "+", cos(a)*d, top - sin(a)*d, 0.84)
        }
        break
    case "shadow":
        for (let i = -6; i <= 6; i++) {
            const p = (noise(i)+t*0.55)%1
            for (let j = 0; j < 3; j++)
                plot(j ? ":" : "|", i*w/6 + j*4, floor + j*p*19, (1-p*0.8)*(1-j*0.25), j%2)
        }
        break
    case "snow":
        for (let i = 0; i < 22; i++) {
            const p = (noise(i) + t*(0.24+0.15*noise(i+1)))%1
            plot(i%4 ? "." : (sin(turn+i)>0 ? "*" : "+"), (noise(i+2)*2-1)*(w+25) + 12*cos(p*tau+i),
                 (2*p-1)*(h+46), sin(Math.PI*p)*0.9, i%2)
        }
        break
    case "flower":
        for (let i = -1; i <= 1; i++) {
            const x = i*w*0.72 + 4*sin(turn+i), y = top - 14 + abs(i)*6
            plot("|", x, y + 13, 0.8, true)
            plot("@", x, y, 1)
            for (let j = 0; j < 6; j++) {
                const a = j*tau/6 + t*0.5, r = 9 + 3*cos(turn+i) + 3*pulse
                plot("*", x + r*cos(a), y + r*sin(a), 0.74, j%2)
            }
        }
        break
    case "city":
        for (let i = -6; i <= 6; i++) {
            const x = i*w/6, levels = 1 + Math.floor(noise(i)*4)
            for (let j = 0; j < levels; j++) {
                const lit = sin(i*7+j*11+t*4) > 0.4
                plot(lit ? "#" : ":", x, top-j*9, 0.52 + 0.33*lit, lit)
            }
            plot("_", x, top-levels*9, 0.75)
        }
        break
    case "home":
        for (let i = 0; i < 6; i++) {
            plot("/", -i*6, top-27+i*5, 0.9)
            plot("\\", i*6, top-27+i*5, 0.9)
        }
        pair("|", 23, top+3, 0.9)
        pair("#", 10, top-3, 0.7+0.25*sin(turn))
        for (let i = 0; i < 4; i++) {
            const p = (t*0.67 + i/4)%1
            plot("~", 18 + 6*sin(p*6 + turn), top-22-24*p, 1-p, true)
        }
        break
    case "crown":
        for (let i = -4; i <= 4; i++) {
            const y = top + 3*cos(turn) - 3
            plot("=", i*7, y, 0.8)
            plot(i%2 ? "v" : "^", i*7, y-9, 0.9)
            if (i%2 === 0) plot("*", i*7, y-18, 0.7+0.3*cos(i+turn), true)
        }
        break
    case "money":
        for (let i = 0; i < 10; i++) {
            const p = (noise(i)+t*0.85)%1
            plot(abs(sin(turn*2+i)) < 0.45 ? "|" : "$", (noise(i+4)*2-1)*(w+8),
                 top - 120*p*(1-p), sin(p*Math.PI), i%2)
        }
        break
    case "world":
        for (let i = 0; i < 24; i++) {
            const a = i*tau/24
            plot(".", cos(a)*(w+18), sin(a)*(h+14), 0.85)
            plot(i%4 ? ":" : "+", cos(a)*(w+18)*sin(turn), sin(a)*(h+14), 0.6, true)
        }
        break
    case "mind":
        for (let i = 0; i < 24; i++) {
            const a = i*0.51 + turn*1.6
            plot(i%5 ? "." : "?", cos(a)*(8+i*1.7), top-13 + sin(a)*(5+i*0.6), 0.9-i*0.024, i%3)
        }
        break
    case "color":
        for (let i = -7; i <= 7; i++) {
            const y = top - 24*(1-(i/7)**2) + 4*sin(turn+i*0.4)
            for (let j = 0; j < 3; j++)
                plot("-=~"[j], i*w/7, y-j*8, 0.65+0.25*sin(turn+i-j), j%2)
        }
        break
    case "free":
        for (let i = 0; i < 5; i++) {
            const p = (t*0.7)%1
            pair(i%2 ? "-" : "o", 6 + 9*i + 36*p*p, floor + 10*sin(i-turn)*p, 1-p)
        }
        break
    case "chorus":
        for (let i = -4; i <= 4; i++) {
            const a = i*0.32, jump = abs(sin(5*t+i))*12 + 10*hit
            plot(i%2 ? "!" : "+", sin(a)*(w+10), top - cos(a)*(10+jump), 0.84, i%2)
            plot(".", sin(a)*(w+16), top - cos(a)*(26+jump), 0.54)
        }
        break
    case "search":
        for (const x of [-1, 1]) for (const y of [-1, 1]) {
            plot(x < 0 ? "[" : "]", x*(w+9+hit*12), y*h, 0.76)
        }
        for (let j = -2; j <= 2; j++)
            plot(j ? ":" : "+", w*sin(turn), j*h*0.64, j ? 0.42 : 0.92, true)
        break
    case "halo":
        for (let i = 0; i < 20; i++) {
            const a = i*tau/20 + t*0.7
            plot(i%5 ? "-" : "+", cos(a)*w*0.78, top-9 + sin(a)*7 + sin(turn)*4,
                 0.75 + 0.25*cos(a*2), i%5 === 0)
        }
        break
    case "fear":
        for (let i = -1; i <= 1; i++)
            for (let j = 0; j < 6; j++)
                plot("/", i*16 - j*5 + 3*sin(turn*4+i), top-20+j*8,
                     0.57+0.35*sin(t*8-j), i===0)
        break
    case "smile":
        pair(abs(sin(turn)) > 0.25 ? "^" : "-", 13, top-17, 1)
        for (let i = -4; i <= 4; i++)
            plot(".", i*5, top - (i*i)*0.55 + 3*sin(turn), 0.9, true)
        pair("*", 31, top-9, 0.65 + 0.3*cos(turn))
        break
    case "spin":
        for (let j = 0; j < 3; j++)
            for (let i = 0; i < 8; i++) {
                const a = turn*2 + j*tau/3 - i*0.18
                plot(i ? "." : "@", cos(a)*(w+12), sin(a)*(h+9), 1-i/8, j%2)
            }
        break
    case "phone":
        for (let i = -1; i <= 1; i++)
            plot(".", i*11, top-8-6*sin(t*6-i), 0.98)
        pair("|", 28, top-8, 0.7)
        for (let i = -3; i <= 3; i++) {
            plot("-", i*8, top-20, 0.68, true)
            plot(i === -2 ? "v" : "-", i*8, top+1, 0.68, true)
        }
        break
    case "want":
        for (let i = 0; i < 12; i++) {
            const p = (noise(i)+t*0.87)%1
            pair(i%3 ? "." : "+", w + 6 + 45*(1-p)**2, (1-p)*32*sin(i*2+turn), sin(Math.PI*p))
        }
        break
    case "truth":
        for (let i = -6; i <= 6; i++) {
            const d = abs(i - 6*sin(turn))
            plot(d < 1 ? "?" : noise(i+Math.floor(t*5)) > 0.5 ? "1" : "0",
                 i*w/6, floor, 0.32 + 0.68/(1+d), d < 1.5)
        }
        break
    case "life":
        for (let i = -14; i <= 14; i++) {
            const d = i - 32*((t*0.85)%1 - 0.5)
            const y = 19*sin(1.6*d)*Math.exp(-d*d/5)*(1+0.5*pulse)
            plot(abs(y) < 2 ? "-" : y*d > 0 ? "/" : "\\", i*(w+18)/14, floor+y, 0.8, abs(d)<3)
        }
        break
    case "bounce":
        for (let i = -4; i <= 4; i++) {
            const p = abs(sin(t*5+i*0.6))
            plot(i%2 ? "o" : "*", i*w/4, top-p*(14+12*hit), 0.88, i%2)
            plot("_", i*w/4, top+2, 0.85-p*0.65)
        }
        break
    }
}
