import QtQuick
import Quickshell
import org.kde.kirigami as Kirigami
import ".."
import "../common"

Column {
    id: panel
    property int panelWidth: 360
    property var shell
    Component.onCompleted: Quick.refresh()

    component Tile: Item {
        id: tile
        property string glyph
        property string text
        property bool on: false
        property string settings: ""
        signal toggled()
        width: (panel.width - 24 - 4) / 2; height: 34
        Plate {
            anchors.fill: parent
            fill: tile.on ? (area.containsMouse ? "#e2e2e5" : Theme.light) : (area.containsMouse ? Theme.hover : Theme.inset)
        }
        readonly property color ink: on ? Theme.surface : Theme.muted
        Accessible.role: Accessible.CheckBox
        Accessible.name: text
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; name: tile.glyph; color: tile.ink }
        Label { x: 34; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; text: tile.text; color: tile.ink; font.weight: tile.on ? Font.Medium : Font.Normal }
        MouseArea {
            id: area
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) tile.toggled()
                else if (tile.settings) { Quickshell.execDetached(["systemsettings", tile.settings]); panel.shell.close() }
            }
        }
    }
    component Slide: Item {
        id: slide
        property string glyph
        property int value
        signal moved(int value)
        signal pressedIcon()
        x: 12; width: panel.width - 24; height: 30
        IconBtn { id: icon; x: -5; anchors.verticalCenter: parent.verticalCenter; glyph: slide.glyph; onClicked: slide.pressedIcon() }
        Item {
            id: track
            anchors { left: icon.right; leftMargin: 4; right: number.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            height: 24
            readonly property real at: Math.max(0, Math.min(1, slide.value / 100))
            Rectangle { width: parent.width; height: 6; radius: Look.radius(3); anchors.verticalCenter: parent.verticalCenter; color: Theme.active }
            Rectangle { width: parent.width * track.at; height: 6; radius: Look.radius(3); anchors.verticalCenter: parent.verticalCenter; color: Theme.light }
            Rectangle { x: (parent.width - 4) * track.at; width: 4; height: 14; radius: Look.radius(2); anchors.verticalCenter: parent.verticalCenter; color: Theme.light }
            MouseArea {
                anchors.fill: parent; anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                function send(x) { slide.moved(Math.round(100 * Math.max(0, Math.min(1, (x - 4) / track.width)))) }
                onPressed: mouse => send(mouse.x)
                onPositionChanged: mouse => { if (pressed) send(mouse.x) }
                onWheel: wheel => slide.moved(Math.max(0, Math.min(100, slide.value + (wheel.angleDelta.y > 0 ? 5 : -5))))
            }
        }
        Label { id: number; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 28; horizontalAlignment: Text.AlignRight; text: slide.value }
    }

    Grid {
        x: 12; topPadding: 12; bottomPadding: 6; columns: 2; spacing: 4
        Tile {
            glyph: Quick.wired ? "wired" : "wifi"
            text: Quick.wired ? "Wired" : Quick.wifiName || "Wi-Fi"
            on: Quick.wired || Quick.wifiEnabled
            settings: "kcm_networkmanagement"
            onToggled: if (Quick.hasWifi) Quick.setWifi(!Quick.wifiEnabled)
        }
        Tile {
            glyph: "bluetooth"; text: Quick.bluetoothName || "Bluetooth"; on: Quick.bluetooth?.enabled ?? false; settings: "kcm_bluetooth"
            onToggled: if (Quick.bluetooth) Quick.bluetooth.enabled = !Quick.bluetooth.enabled
        }
        Tile { glyph: "moon"; text: "Night light"; on: Quick.night; settings: "kcm_nightlight"; onToggled: Quick.toggleNight() }
        Tile { glyph: "bell"; text: "Do not disturb"; on: Notifications.quiet; settings: "kcm_notifications"; onToggled: Notifications.quiet = !Notifications.quiet }
    }
    Slide { glyph: Quick.muted ? "muted" : "volume"; value: Quick.volume; onMoved: v => Quick.setVolume(v); onPressedIcon: Quick.toggleMute() }
    Slide { visible: Quick.brightness >= 0; glyph: "sun"; value: Quick.brightness; onMoved: v => Quick.setBrightness(v) }
    Row1 {
        width: parent.width; height: 28; inset: 12
        text: Quick.sink?.description || "No sound output"
        hint: Quick.sinks.length > 1 ? "Switch" : ""
        onClicked: Quick.nextSink()
    }
    Item {
        visible: !!Quick.player
        width: parent.width; height: 50
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Image { id: cover; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; fillMode: Image.PreserveAspectCrop; sourceSize.width: 76; asynchronous: true; source: Quick.player?.trackArtUrl || "" }
        Column {
            anchors { left: cover.right; leftMargin: 9; right: controls.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: Quick.player?.trackTitle || Quick.player?.identity || "" }
            Label { width: parent.width; text: Quick.player?.trackArtist || ""; color: Theme.muted }
        }
        Row {
            id: controls
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            IconBtn { glyph: "previous"; label: "Previous"; onClicked: if (Quick.player.canGoPrevious) Quick.player.previous() }
            IconBtn { glyph: Quick.player?.isPlaying ? "pause" : "play"; label: "Play or pause"; onClicked: Quick.player.togglePlaying() }
            IconBtn { glyph: "next"; label: "Next"; onClicked: if (Quick.player.canGoNext) Quick.player.next() }
        }
    }
    Item {
        width: parent.width; height: 44
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Btn { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Settings"; onClicked: panel.shell.openSettings("") }
    }
}
