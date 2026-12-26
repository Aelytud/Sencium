pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import ".."

FocusScope {
    id: panel
    property var shell
    property bool bluetooth: false
    readonly property int panelWidth: 380
    readonly property var adapter: Quick.bluetooth
    readonly property bool powered: bluetooth ? !!adapter?.enabled : Quick.wifiEnabled
    readonly property var wifi: Quick.devices.filter(d => d.type === DeviceType.Wifi)
    readonly property var wired: Quick.devices.filter(d => d.type === DeviceType.Wired)
    property var joining: null
    property string error: ""
    implicitHeight: header.height + list.height + footer.height

    function settings() {
        Quickshell.execDetached(["systemsettings", bluetooth ? "kcm_bluetooth" : "kcm_networkmanagement"])
        shell.close()
    }
    function reset() {
        joining = null
        error = ""
    }
    onPoweredChanged: {
        if (!powered) scan.stop()
        reset()
    }
    onJoiningChanged: if (!joining) {
        password.text = ""
        password.input.revealed = false
    }
    function choose(item) {
        reset()
        if (item.connected) item.disconnect()
        else if (bluetooth) {
            if (item.pairing) item.cancelPair()
            else if (item.paired) item.connect()
            else item.pair()
        } else if (item.known || item.security === WifiSecurityType.Open || item.security === WifiSecurityType.Owe) {
            item.connect()
        } else if ([WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(item.security)) {
            joining = item
            password.input.forceActiveFocus()
        } else settings()
    }

    // Keep scanning scoped to the open panel. Restore the previous scanner state on exit.
    Instantiator {
        model: ScriptModel { values: !panel.bluetooth && panel.powered ? panel.wifi : [] }
        delegate: Binding {
            required property var modelData
            Component.onDestruction: when = false
            target: modelData
            property: "scannerEnabled"
            value: true
        }
    }
    Timer { id: scan; interval: 30000 }
    Binding {
        Component.onDestruction: when = false
        target: panel.adapter
        property: "discovering"
        when: panel.bluetooth && panel.powered && scan.running
        value: true
    }

    Column {
        id: header
        width: parent.width
        Item {
            width: parent.width; height: 48
            Label { x: 12; anchors.verticalCenter: parent.verticalCenter; text: panel.bluetooth ? "Bluetooth" : "Network"; font.pixelSize: 15; font.weight: Font.DemiBold }
            Btn {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                visible: panel.bluetooth ? !!panel.adapter : Quick.hasWifi
                text: "Turn " + (panel.bluetooth ? "Bluetooth" : "Wi-Fi") + (panel.powered ? " off" : " on")
                onClicked: {
                    scan.stop()
                    if (panel.bluetooth) panel.adapter.enabled = !panel.powered
                    else Quick.setWifi(!panel.powered)
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Repeater {
            model: ScriptModel { values: panel.bluetooth ? [] : panel.wired }
            Item {
                id: ethernet
                required property var modelData
                width: panel.width; height: 42
                Label {
                    x: 12; width: parent.width - 132; anchors.verticalCenter: parent.verticalCenter
                    text: "Wired · " + (ethernet.modelData.connected ? "Connected" : ethernet.modelData.hasLink ? "Disconnected" : "Cable unplugged")
                }
                Btn {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: ethernet.modelData.hasLink
                    text: ethernet.modelData.connected ? "Disconnect" : "Connect"
                    onClicked: {
                        const device = ethernet.modelData
                        if (device.connected) device.disconnect()
                        else if (device.network) device.network.connect()
                        else panel.settings()
                    }
                }
            }
        }
        Label {
            x: 12; width: parent.width - 24; height: 32; color: Theme.muted; font.pixelSize: 12
            text: panel.bluetooth
                ? !panel.adapter ? "No Bluetooth adapter" : !panel.powered ? "Bluetooth is off" : scan.running ? "Looking for nearby devices…" : panel.entries.length ? "Devices" : "Scan to find nearby devices"
                : !Quick.hasWifi ? "No Wi-Fi adapter" : !Networking.wifiHardwareEnabled ? "Wi-Fi blocked by hardware" : !panel.powered ? "Wi-Fi is off" : panel.entries.length ? "Wi-Fi networks" : "No visible Wi-Fi networks"
        }
    }
    readonly property var entries: {
        if (!panel.powered) return []
        if (panel.bluetooth) return (panel.adapter?.devices.values || []).filter(d => !d.blocked && (d.paired || d.connected || d.pairing || d.deviceName))
            .sort((a,b) => b.connected - a.connected || b.paired - a.paired || a.name.localeCompare(b.name))
        return panel.wifi.reduce((all, d) => all.concat(d.networks.values.filter(n => n.name)), [])
            .sort((a,b) => b.connected - a.connected || b.known - a.known || b.signalStrength - a.signalStrength)
    }
    ListView {
        id: list
        y: header.height; width: parent.width; height: Math.min(panel.entries.length, 8) * 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { values: panel.entries }
        delegate: Item {
            id: row
            required property var modelData
            readonly property var device: modelData
            readonly property bool busy: panel.bluetooth ? device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting : device.stateChanging
            width: list.width; height: 48
            Connections {
                target: panel.bluetooth ? null : row.device
                function onConnectionFailed(reason) {
                    panel.error = reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout
                        ? "Check the password in Network settings." : "Connection failed. Try again or open Network settings."
                }
            }
            Glyph {
                x: 12; anchors.verticalCenter: parent.verticalCenter
                name: row.device.connected ? "check" : panel.bluetooth ? "bluetooth" : "wifi"
                color: row.device.connected ? Theme.live : Theme.muted
            }
            Column {
                anchors { left: parent.left; leftMargin: 40; right: action.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: row.device.name; font.weight: Font.Medium }
                Label {
                    width: parent.width; font.pixelSize: 11; color: Theme.muted
                    text: {
                        const d = row.device
                        if (row.busy) return d.state === (panel.bluetooth ? BluetoothDeviceState.Disconnecting : ConnectionState.Disconnecting) ? "Disconnecting…" : "Connecting…"
                        if (panel.bluetooth) return d.pairing ? "Pairing…" : d.connected ? "Connected" : d.paired ? "Paired" : "Nearby"
                        const security = d.security === WifiSecurityType.Open ? "Open" : "Secured"
                        return (d.connected ? "Connected" : d.known ? "Saved" : security) + " · " + Math.round(d.signalStrength * 100) + "%"
                    }
                }
            }
            Btn {
                id: action
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                enabled: !row.busy
                opacity: enabled ? 1 : 0.5
                text: row.device.connected ? "Disconnect" : panel.bluetooth && row.device.pairing ? "Cancel" : panel.bluetooth && !row.device.paired ? "Pair" : "Connect"
                onClicked: panel.choose(row.device)
            }
        }
    }
    Column {
        id: footer
        y: list.y + list.height; width: parent.width
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Label { x: 12; width: parent.width - 24; height: 30; visible: !!panel.error; text: panel.error; color: Theme.bad; font.pixelSize: 12 }
        Label { x: 12; width: parent.width - 24; height: 30; visible: !!panel.joining; text: "Join " + (panel.joining?.name || "") }
        Row {
            x: 12; spacing: 6; visible: !!panel.joining
            Field {
                id: password
                width: panel.width - 36 - cancel.width - join.width
                secret: true; placeholder: "Wi-Fi password"
                onAccepted: if (panel.joining && text) {
                    panel.joining.connectWithPsk(text)
                    panel.reset()
                }
            }
            Btn { id: cancel; text: "Cancel"; onClicked: panel.reset() }
            Btn { id: join; text: "Join"; primary: true; onClicked: password.accepted() }
        }
        Item {
            width: parent.width; height: 46
            Btn { x: 12; anchors.verticalCenter: parent.verticalCenter; text: panel.bluetooth ? "Bluetooth settings" : "Network settings"; onClicked: panel.settings() }
            Btn {
                visible: panel.bluetooth && panel.powered
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: scan.running ? "Stop scan" : "Scan"
                onClicked: scan.running ? scan.stop() : scan.start()
            }
        }
    }
}
