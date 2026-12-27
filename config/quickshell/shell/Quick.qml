// What the quick settings and the bar show: sound, network, brightness, night light
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volume: Math.round((sink?.audio?.volume ?? 0) * 100)
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio && n.name !== "ToMic")
    PwObjectTracker { objects: [...root.sinks, ...root.sources, ...root.streams, root.toMic, root.micMix].filter(Boolean) }
    function setVolume(percent) { if (sink?.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(100, percent)) / 100 } }
    function toggleMute() { if (sink?.audio) sink.audio.muted = !sink.audio.muted }
    function useSink(node) { if (mixing) mixer("output", node.name); else Pipewire.preferredDefaultAudioSink = node }

    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && n.name !== "MicMix")
    function useSource(node) { if (mixing) mixer("mic", node.name); else Pipewire.preferredDefaultAudioSource = node }

    // Apps in the microphone (bin/sencium-mixer): others hear MicMix, which is
    // the real microphone plus whatever plays on ToMic
    readonly property var toMic: Pipewire.nodes.values.find(n => n.name === "ToMic" && n.audio) ?? null
    readonly property var micMix: Pipewire.nodes.values.find(n => n.name === "MicMix") ?? null
    readonly property bool mixing: !!toMic && !!micMix
    readonly property var mic: mixing ? Pipewire.linkGroups.values.find(l => l.target === micMix && sources.includes(l.source))?.source ?? null : source
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio)
    // One entry per app. The voice chat is missing on purpose: it would echo.
    readonly property var apps: {
        const found = new Map()
        for (const stream of streams) {
            const p = stream.properties, name = p["application.name"] || stream.description || stream.name
            if (!p["object.serial"] || name === "WEBRTC VoiceEngine") continue
            const app = found.get(name) ?? { name: name, icon: p["application.icon-name"] || p["application.process.binary"] || name.toLowerCase(), serials: [], inMic: false }
            app.serials.push(p["object.serial"])
            if (Pipewire.linkGroups.values.some(l => l.source === stream && l.target === toMic)) app.inMic = true
            found.set(name, app)
        }
        return [...found.values()].sort((a, b) => a.name.localeCompare(b.name))
    }
    // Quickshell does not read the volume of virtual microphones
    property bool micMixMuted: false
    function readMicMix() { micMixReader.running = true }
    function toggleMicMix() { micMixMuted = !micMixMuted; Quickshell.execDetached(["pactl", "set-source-mute", "MicMix", micMixMuted ? "1" : "0"]) }
    Process {
        id: micMixReader
        command: ["pactl", "get-source-mute", "MicMix"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { onStreamFinished: if (text.trim()) root.micMixMuted = /yes/.test(text) }
    }
    function mixer(...args) { Quickshell.execDetached([Quickshell.shellDir + "/../../../bin/sencium-mixer", ...args]) }
    function putInMic(app, on) {
        for (const serial of app.serials) Quickshell.execDetached(["pactl", "move-sink-input", String(serial), on ? "ToMic" : sink?.name ?? "@DEFAULT_SINK@"])
    }

    // PipeWire's own descriptions say little ("Built-in Audio Analog Stereo"),
    // so the device and its socket come from the sound server as well
    property var hardware: ({})
    onSinksChanged: hardwareReader.running = true
    onSourcesChanged: hardwareReader.running = true
    Process {
        id: hardwareReader
        command: ["sh", "-c", "LC_ALL=C pactl -f json list sinks; echo; LC_ALL=C pactl -f json list sources"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {}
                for (const line of text.split("\n")) {
                    let list = []
                    try { list = JSON.parse(line) } catch (error) { continue }
                    for (const d of list) found[d.name] = {
                        product: d.properties?.["device.product.name"] ?? "",
                        port: (d.ports ?? []).find(port => port.name === d.active_port)?.description ?? ""
                    }
                }
                root.hardware = found
            }
        }
    }
    function nameOf(node) {
        const full = node.description || node.nickname || node.name, { product, port } = hardware[node.name] ?? { product: "", port: "" }
        const glyph = !node.isSink ? "mic" : /hdmi|displayport/i.test(node.name) ? "screen" : /headphone|headset|^bluez/i.test(full + " " + port + " " + node.name) ? "headphones" : "speaker"
        // The monitor's name instead of the graphics card's
        if (glyph === "screen") return { title: node.nickname || full, detail: "HDMI / DisplayPort", glyph }
        for (const name of [product, node.nickname]) {
            if (name && full.startsWith(name + " ")) return { title: name, detail: full.slice(name.length + 1), glyph }
        }
        const title = product.replace(/ (HD )?Audio Controller$| Controller$/i, "")
        const parts = /^(.+?) ((?:Analog|Digital|Pro) .+|Mono)$/.exec(full)
        const detail = [title && parts ? parts[1] : "", port || parts?.[2] || ""].filter(Boolean).join(", ")
        return { title: title || (parts ? parts[1] : full), detail, glyph }
    }

    // Keeps the session from dimming, locking and sleeping by itself; off again
    // after a restart of the shell. shell.qml holds the inhibitor.
    property bool awake: false

    readonly property var devices: Networking.devices.values
    readonly property bool wired: devices.some(d => d.type === DeviceType.Wired && d.connected)
    readonly property bool hasWifi: devices.some(d => d.type === DeviceType.Wifi)
    readonly property string wifiName: devices.filter(d => d.type === DeviceType.Wifi && d.connected).map(d => d.networks.values.find(n => n.connected)?.name || "")[0] || ""

    readonly property bool wifiEnabled: Networking.wifiEnabled
    function setWifi(on) { Networking.wifiEnabled = on }

    readonly property var bluetooth: Bluetooth.defaultAdapter
    readonly property string bluetoothName: (bluetooth?.devices.values || []).filter(d => d.connected).map(d => d.name)[0] || ""

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values.find(p => p.trackTitle) || null

    // Every monitor KDE can dim, moved together
    property var displays: []
    property int brightness: -1
    property bool night: false
    function refresh() { reader.running = true }
    function setBrightness(percent) {
        brightness = percent
        if (!setter.running) setter.apply()
        else setter.again = true
    }
    function toggleNight() {
        Quickshell.execDetached(["gdbus", "call", "--session", "-d", "org.kde.kglobalaccel", "-o", "/component/kwin", "-m", "org.kde.kglobalaccel.Component.invokeShortcut", "Toggle Night Color"])
        settle.restart()
    }
    Timer { id: settle; interval: 300; onTriggered: root.refresh() }
    Process {
        id: setter
        property bool again: false
        function apply() {
            again = false
            const calls = root.displays.map(d => `gdbus call --session -d org.kde.ScreenBrightness -o ${d.path} -m org.kde.ScreenBrightness.Display.SetBrightness ${Math.round(d.max * Math.max(1, root.brightness) / 100)} 1`)
            command = ["sh", "-c", calls.join("; ")]
            running = calls.length > 0
        }
        onExited: if (again) apply()
    }
    Process {
        id: reader
        running: true
        command: ["sh", "-c", "for d in $(busctl --user tree --list org.kde.ScreenBrightness 2>/dev/null | grep '/display'); do echo \"$d $(busctl --user get-property org.kde.ScreenBrightness $d org.kde.ScreenBrightness.Display MaxBrightness Brightness | cut -d' ' -f2 | tr '\\n' ' ')\"; done; echo night $(busctl --user get-property org.kde.KWin.NightLight /org/kde/KWin/NightLight org.kde.KWin.NightLight running | cut -d' ' -f2)"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = text.trim().split("\n").map(l => l.trim().split(/\s+/))
                root.night = rows.some(r => r[0] === "night" && r[1] === "true")
                const found = rows.filter(r => r.length === 3 && Number(r[1]) > 0).map(r => ({ path: r[0], max: Number(r[1]), value: Number(r[2]) }))
                root.displays = found
                root.brightness = found.length ? Math.round(100 * found[0].value / found[0].max) : -1
            }
        }
    }
}
