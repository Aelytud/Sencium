// Live keys for OpenDeck: CPU, GPU, RAM, waiting updates, media,
// mute, RGB, clips and screen recording.
// Only polls while one of its keys is on the page that is showing.
import { execFile, spawn } from "node:child_process"
import { readFileSync, readdirSync } from "node:fs"
import { connect } from "node:net"
import { totalmem } from "node:os"

const arg = name => process.argv[process.argv.indexOf(name) + 1]
const read = path => { try { return readFileSync(path, "utf8").trim() } catch { return null } }
// As close as this display gets to the orange of the keyboard (rgb/sencium-rgbd)
const ORANGE = "#ff5a00"
// Written by bin/sencium-deck: where the sencium repository is
const repo = JSON.parse(read(new URL("config.json", import.meta.url)) || "{}").repo || ""

function hwmon(names) {
    for (const dir of readdirSync("/sys/class/hwmon")) {
        const path = `/sys/class/hwmon/${dir}`
        if (names.includes(read(`${path}/name`)) && read(`${path}/temp1_input`)) return `${path}/temp1_input`
    }
    return null
}
const cpuTemp = hwmon(["k10temp", "zenpower", "coretemp"]), gpuTemp = hwmon(["amdgpu"])
const gpuLoad = readdirSync("/sys/class/drm").filter(d => /^card\d+$/.test(d))
    .map(d => `/sys/class/drm/${d}/device/gpu_busy_percent`).find(read)
const degrees = path => { const t = path && read(path); return t ? `${Math.round(t / 1000)}°` : "" }

let last = null
function cpu() {
    const t = read("/proc/stat").split("\n")[0].split(/\s+/).slice(1, 9).map(Number)
    const now = { idle: t[3] + t[4], all: t.reduce((a, b) => a + b, 0) }
    const load = last && now.all > last.all ? 100 * (1 - (now.idle - last.idle) / (now.all - last.all)) : 0
    last = now
    return { name: "CPU", share: load, value: `${Math.round(load)}%`, extra: degrees(cpuTemp) }
}
function gpu() {
    const load = gpuLoad ? Number(read(gpuLoad)) : null
    return { name: "GPU", share: load ?? 0, value: load === null ? "–" : `${load}%`, extra: degrees(gpuTemp) }
}
function ram() {
    const free = Number(/MemAvailable:\s+(\d+)/.exec(read("/proc/meminfo"))[1]) * 1024
    const used = totalmem() - free
    return { name: "RAM", share: 100 * used / totalmem(), value: `${(used / 2 ** 30).toFixed(1)}`, extra: "GB" }
}
let waiting = null
function countUpdates() {
    execFile(`${repo}/bin/sencium-shell`, ["status"], { timeout: 5000 }, (error, out) => {
        try { waiting = JSON.parse(out.slice(out.indexOf("{"))).updates } catch { waiting = null }
        draw()
    })
}
const updates = () => ({ name: "Updates", share: null, value: waiting === null ? "–" : String(waiting), extra: "", live: waiting > 0 })

// Screen recording (bin/sencium-record)
let record = { screens: [], recordings: {} }
function readRecordings() {
    execFile(`${repo}/bin/sencium-record`, ["status"], { timeout: 5000 }, (error, out) => {
        try { record = JSON.parse(out) } catch { }
        draw()
    })
}
const screen = number => () => {
    const name = record.screens[number - 1], since = name && record.recordings[name]?.since
    const seconds = since ? Math.max(0, Math.floor(Date.now() / 1000 - since)) : 0
    const count = record.screens.length
    // Counted from the left
    const place = count === 3 ? ["Left", "Middle", "Right"][number - 1] : count === 2 ? ["Left", "Right"][number - 1] : "Record"
    return { screen: number, there: !!name, place, time: since ? `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}` : "" }
}

// RGB lighting (rgb/sencium-rgbd) and clips (bin/sencium-clip)
let light = null, clip = {}
function rgb(word) {
    const socket = connect("/run/sencium-rgb/control", () => socket.write(word))
    socket.setTimeout(2000, () => socket.destroy())
    socket.on("data", reply => { light = String(reply).trim(); socket.destroy(); draw() })
    socket.on("error", () => { light = null; draw() })
}
function readClip() {
    execFile(`${repo}/bin/sencium-clip`, ["status"], { timeout: 5000 }, (error, out) => {
        try { clip = JSON.parse(out) } catch { clip = {} }
        draw()
    })
}
const isSwitch = kind => kind === "rgb" || kind === "clip"
const readSwitch = kind => kind === "rgb" ? rgb("status") : readClip()
let flash = 0    // a clip was just saved
function press(kind, long) {
    if (kind === "rgb") return rgb(light === "off" ? "magma" : "off")
    if (clip.on && !long) { flash = Date.now(); draw(); setTimeout(draw, 1600) }
    execFile(`${repo}/bin/sencium-clip`, [long ? "stop" : "save"], { timeout: 15000 }, readClip)
}
function switchPicture({ kind, on, label }) {
    const tone = on ? ORANGE : "#a9a9ae"
    const path = {
        rgb: "M9 17.500c0-2.500-3-3.500-3-7.500a6 6 0 0 1 12 0c0 4-3 5-3 7.500z M9.500 20.500h5",
        clip: "M4 12a8 8 0 1 0 2.500-5.800 M6.500 2.500v4h4 M12 7.500V12l3 2"
    }[kind]
    return `<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" font-family="IBM Plex Sans, Geist, sans-serif">
        <g transform="translate(32 16) scale(3.333)" fill="none" stroke="${tone}" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"><path d="${path}"/></g>
        <text x="72" y="130" font-size="21" fill="#a9a9ae" text-anchor="middle">${label}</text></svg>`
}

// Media: the player that is playing, otherwise the last one, otherwise Spotify.
// Browsers offer a player too, often before the music app.
const BUS = "org.mpris.MediaPlayer2", PLAYER = `${BUS}.Player`
const bus = (...args) => new Promise(done => execFile("busctl", ["--user", "--json=short", ...args], { timeout: 3000, maxBuffer: 4e6 },
    (error, out) => { try { done(error ? null : JSON.parse(out || "{}")) } catch { done(null) } }))
const MEDIA = ["play", "previous", "next", "shuffle", "repeat"], isMedia = kind => MEDIA.includes(kind)
let player = null, media = {}, cover = { url: "", data: "" }, asking = false
async function readMedia() {
    if (asking) return
    asking = true
    try {
        const names = (await bus("call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames"))?.data[0] ?? []
        const found = (await Promise.all(names.filter(n => n.startsWith(`${BUS}.`)).map(async name => {
            const all = (await bus("call", name, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "GetAll", "s", PLAYER))?.data[0]
            return all && { name, playing: all.PlaybackStatus?.data === "Playing", shuffle: !!all.Shuffle?.data, loop: all.LoopStatus?.data ?? "None",
                art: all.Metadata?.data["mpris:artUrl"]?.data ?? "" }
        }))).filter(Boolean)
        const playing = found.filter(p => p.playing)
        const best = playing.find(p => p.name === player) ?? playing[0] ?? found.find(p => p.name === player)
            ?? found.find(p => /spotify/i.test(p.name)) ?? found.find(p => !/chrom|firefox|brave|helium|plasma-browser/i.test(p.name)) ?? found[0]
        player = best?.name ?? null
        media = best ?? {}
        if ((media.art ?? "") !== cover.url) {
            cover = { url: media.art ?? "", data: "" }
            readCover(cover)
        }
    } finally { asking = false }
    draw()
}
async function readCover(wanted) {
    try {
        let bytes
        if (wanted.url.startsWith("file:")) bytes = readFileSync(new URL(wanted.url))
        else if (/^https?:/.test(wanted.url)) bytes = Buffer.from(await (await fetch(wanted.url, { signal: AbortSignal.timeout(8000) })).arrayBuffer())
        else return
        if (bytes.length > 4e6) return
        wanted.data = `data:image/${bytes[0] === 0x89 ? "png" : bytes[0] === 0x52 ? "webp" : "jpeg"};base64,${bytes.toString("base64")}`
        draw()
    } catch { }
}
async function control(kind) {
    await readMedia()
    if (!player) return start(`${repo}/bin/sencium-shell`, ["open", "spotify"])
    const at = [player, "/org/mpris/MediaPlayer2"]
    if (kind === "shuffle") await bus("set-property", ...at, PLAYER, "Shuffle", "b", String(!media.shuffle))
    else if (kind === "repeat") await bus("set-property", ...at, PLAYER, "LoopStatus", "s", { None: "Playlist", Playlist: "Track" }[media.loop] ?? "None")
    else await bus("call", ...at, PLAYER, { play: "PlayPause", next: "Next", previous: "Previous" }[kind])
    setTimeout(readMedia, 250)
    setTimeout(readMedia, 1000)
}
const mediaKey = kind => () => ({ media: kind, there: !!player, playing: !!media.playing, shuffle: !!media.shuffle, loop: media.loop ?? "None", cover: kind === "play" ? cover.data : "" })
function mediaPicture(m) {
    const lit = m.media === "shuffle" ? m.shuffle : m.media === "repeat" ? m.loop !== "None" : false
    const label = { shuffle: "Shuffle", repeat: { Playlist: "All", Track: "One" }[m.loop] ?? "Repeat" }[m.media]
    const path = { previous: "M18 5v14L8 12z M6 5v14", next: "M6 5v14l10-7z M18 5v14", play: m.playing ? "M8 5v14 M16 5v14" : "M7 4.500v15L19 12z",
        shuffle: "M3 7h4l10 10h4 M18 14l3 3-3 3 M3 17h4l3-3 M14 10l3-3h4 M18 4l3 3-3 3", repeat: "M4 11V7h15 M16 4l3 3-3 3 M20 13v4H5 M8 14l-3 3 3 3" }[m.media]
    const tone = !m.there ? "#5c5c62" : lit ? ORANGE : label ? "#a9a9ae" : "#f5f5f5"
    return `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="144" height="144" font-family="IBM Plex Sans, Geist, sans-serif">
        ${m.cover ? `<image width="144" height="144" preserveAspectRatio="xMidYMid slice" opacity="0.5" href="${m.cover}" xlink:href="${m.cover}"/>` : ""}
        <g transform="translate(32 ${label ? 16 : 32}) scale(3.333)" fill="none" stroke="${tone}" stroke-width="${m.media === "play" ? 2 : 1.6}" stroke-linejoin="round" stroke-linecap="round"><path d="${path}"/></g>
        ${label ? `<text x="72" y="130" font-size="21" fill="#a9a9ae" text-anchor="middle">${label}</text>` : ""}</svg>`
}

// Mute keys: microphone, sound and the Discord voice chat (no login needed)
const MUTES = ["mic", "sound", "voice"], isMute = kind => MUTES.includes(kind)
const pactl = (...args) => new Promise(done => execFile("pactl", args, { timeout: 3000, maxBuffer: 4e6, env: { ...process.env, LC_ALL: "C" } },
    (error, out) => done(error ? null : out)))
let levels = {}, pending = null
async function voiceStreams() {
    try { return JSON.parse(await pactl("-f", "json", "list", "sink-inputs")).filter(s => s.properties["application.name"] === "WEBRTC VoiceEngine") } catch { return [] }
}
const percent = text => Number(/(\d+)%/.exec(text ?? "")?.[1] ?? NaN)
async function readLevels() {
    const [micMute, mic, soundMute, sound, voice] = await Promise.all([pactl("get-source-mute", "@DEFAULT_SOURCE@"), pactl("get-source-volume", "@DEFAULT_SOURCE@"),
        pactl("get-sink-mute", "@DEFAULT_SINK@"), pactl("get-sink-volume", "@DEFAULT_SINK@"), voiceStreams()])
    levels = {
        mic: mic && { muted: /yes/.test(micMute), level: percent(mic) },
        sound: sound && { muted: /yes/.test(soundMute), level: percent(sound) },
        voice: voice.length ? { muted: voice.every(s => s.mute), level: percent(Object.values(voice[0].volume)[0]?.value_percent) } : null
    }
    draw()
}
async function mute(kind) {
    if (kind === "mic") await pactl("set-source-mute", "@DEFAULT_SOURCE@", "toggle")
    else if (kind === "sound") await pactl("set-sink-mute", "@DEFAULT_SINK@", "toggle")
    else {
        const streams = await voiceStreams(), on = streams.every(s => s.mute) ? "0" : "1"
        await Promise.all(streams.map(s => pactl("set-sink-input-mute", String(s.index), on)))
    }
    readLevels()
}
// PipeWire says when something changed
function watchLevels() {
    const watch = spawn("pactl", ["subscribe"], { stdio: ["ignore", "pipe", "ignore"], env: { ...process.env, LC_ALL: "C" } })
    watch.stdout.on("data", text => {
        if (!/sink|source|server/.test(text) || ![...keys.values()].some(isMute)) return
        pending ??= setTimeout(() => { pending = null; readLevels() }, 80)
    })
    watch.on("error", () => {})
    watch.on("close", () => setTimeout(watchLevels, 5000))
    process.once("exit", () => watch.kill())
}
const muteKey = kind => () => ({ mute: kind, ...(levels[kind] ?? { off: true }) })
function mutePicture({ mute, muted, level, off }) {
    const tone = off ? "#5c5c62" : muted ? "#ff7b7e" : "#f5f5f5"
    const path = {
        mic: "M9 5.500a3 3 0 0 1 6 0V11a3 3 0 0 1-6 0z M5.500 11a6.500 6.500 0 0 0 13 0 M12 17.500V21",
        sound: muted ? "M4 9.500h3.500L12 6v12l-4.500-3.500H4z M15.500 9.500l5 5 M20.500 9.500l-5 5" : "M4 9.500h3.500L12 6v12l-4.500-3.500H4z M15.500 9c1.700 1.800 1.700 4.200 0 6 M18.300 6.500c3 3.200 3 7.800 0 11",
        voice: "M4 19v-6a8 8 0 0 1 16 0v6 M4 14h3.500v5.500H4z M16.500 14H20v5.500h-3.500z"
    }[mute]
    // The slash gets a dark edge, so that it stands apart from the icon
    const slash = muted && mute !== "sound" ? `<path d="M4.500 3.500l15.500 17" stroke="#000" stroke-width="5"/><path d="M4.500 3.500l15.500 17"/>` : ""
    const label = muted ? "Muted" : mute === "voice" ? "Discord" : off ? "–" : `${level}%`
    return `<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" font-family="IBM Plex Sans, Geist, sans-serif">
        <g transform="translate(32 16) scale(3.333)" fill="none" stroke="${tone}" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"><path d="${path}"/>${slash}</g>
        <text x="72" y="130" font-size="21" fill="${muted ? tone : "#a9a9ae"}" text-anchor="middle">${label}</text></svg>`
}

const values = { ...Object.fromEntries(MUTES.map(kind => [kind, muteKey(kind)])), ...Object.fromEntries(MEDIA.map(kind => [kind, mediaKey(kind)])), rgb: () => ({ kind: "rgb", on: light && light !== "off", label: light ? "RGB" : "No RGB" }),
    clip: () => ({ kind: "clip", on: clip.on, label: Date.now() - flash < 1500 ? "Saved" : clip.on ? "Clip" : "Clip off" }),
    cpu, gpu, ram, updates, screen1: screen(1), screen2: screen(2), screen3: screen(3) }
function screenPicture({ screen, there, time, place }) {
    const tone = time ? "#ff7b7e" : there ? "#f5f5f5" : "#5c5c62"
    return `<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" font-family="IBM Plex Sans, Geist, sans-serif" text-anchor="middle">
        <path d="M30 24h84v58H30z M56 97h32" fill="none" stroke="${tone}" stroke-width="5.300" stroke-linejoin="round" stroke-linecap="round"/>
        <text x="72" y="65" font-size="34" font-weight="600" fill="${tone}">${screen}</text>
        ${time ? `<circle cx="42" cy="123" r="7" fill="${tone}"/><text x="82" y="131" font-size="23" fill="${tone}">${time}</text>`
            : `<text x="72" y="130" font-size="21" fill="#a9a9ae">${there ? place : "No screen"}</text>`}</svg>`
}
function picture({ name, share, value, extra, live }) {
    const tone = live || share >= 90 ? ORANGE : "#f5f5f5"
    const bar = share === null ? "" : `<rect x="16" y="116" width="112" height="8" rx="4" fill="#313136"/>
        <rect x="16" y="116" width="${Math.max(8, 1.12 * Math.min(100, share)).toFixed(1)}" height="8" rx="4" fill="${tone}"/>`
    return `<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" font-family="IBM Plex Sans, Geist, sans-serif">
        <text x="16" y="38" font-size="22" fill="#a9a9ae">${name}</text>
        <text x="128" y="38" font-size="22" fill="#a9a9ae" text-anchor="end">${extra}</text>
        <text x="16" y="94" font-size="46" font-weight="600" fill="${tone}">${value}</text>${bar}</svg>`
}

const held = new Map()    // context → when it was pressed
const keys = new Map(), shown = new Map()    // context → kind, context → last picture
const socket = new WebSocket(`ws://127.0.0.1:${arg("-port")}`)
const send = message => socket.send(JSON.stringify(message))
function draw() {
    const now = {}
    for (const [context, kind] of keys) {
        const image = "data:image/svg+xml," + encodeURIComponent((isSwitch(kind) ? switchPicture : isMute(kind) ? mutePicture : isMedia(kind) ? mediaPicture : kind.startsWith("screen") ? screenPicture : picture)(now[kind] ??= values[kind]()))
        if (shown.get(context) === image) continue
        shown.set(context, image)
        send({ event: "setImage", context, payload: { image } })
    }
}
const start = (command, args) => spawn(command, args, { detached: true, stdio: "ignore" }).on("error", () => {}).unref()

socket.onopen = () => send({ event: arg("-registerEvent"), uuid: arg("-pluginUUID") })
socket.onclose = () => process.exit()
socket.onmessage = ({ data }) => {
    const { event, context, action } = JSON.parse(data)
    const kind = action?.split(".").pop()
    if (event === "willAppear" && values[kind]) {
        keys.set(context, kind)
        shown.delete(context)
        if (kind === "updates") countUpdates()
        if (kind.startsWith("screen")) readRecordings()
        if (isMedia(kind)) readMedia()
        if (isMute(kind)) readLevels()
        if (isSwitch(kind)) readSwitch(kind)
        draw()
    } else if (event === "willDisappear") keys.delete(context)
    else if (event === "keyDown") held.set(context, Date.now())
    else if (event === "keyUp" && isSwitch(kind)) press(kind, Date.now() - (held.get(context) ?? Date.now()) > 700)
    else if (event === "keyUp" && isMedia(kind)) control(kind)
    else if (event === "keyUp" && isMute(kind)) mute(kind)
    else if (event === "keyUp" && kind === "updates") start(`${repo}/bin/sencium-shell`, ["toggle", "update"])
    else if (event === "keyUp" && kind?.startsWith("screen")) {
        start(`${repo}/bin/sencium-record`, [kind.slice(-1)])
        setTimeout(readRecordings, 700)
    } else if (event === "keyUp" && values[kind]) start("plasma-systemmonitor", [])
}
start(`${repo}/bin/sencium-clip`, ["resume"])
watchLevels()
setInterval(() => { for (const kind of new Set(keys.values())) if (isSwitch(kind)) readSwitch(kind) }, 3000)
setInterval(() => { if (keys.size) draw() }, 2000)
setInterval(() => { if ([...keys.values()].some(kind => kind.startsWith("screen"))) readRecordings() }, 1500)
setInterval(() => { if ([...keys.values()].some(isMedia)) readMedia() }, 2000)
setInterval(() => { if ([...keys.values()].includes("updates")) countUpdates() }, 60000)
