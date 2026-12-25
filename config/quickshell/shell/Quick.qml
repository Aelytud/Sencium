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
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker { objects: root.sinks }
    function setVolume(percent) { if (sink?.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(100, percent)) / 100 } }
    function toggleMute() { if (sink?.audio) sink.audio.muted = !sink.audio.muted }
    function nextSink() { if (sinks.length > 1) Pipewire.preferredDefaultAudioSink = sinks[(sinks.indexOf(sink) + 1) % sinks.length] }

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
