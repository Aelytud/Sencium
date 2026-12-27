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
        property string destination: ""
        signal toggled()
        width: (panel.width - 24 - 4) / 2; height: 34
        Plate {
            anchors.fill: parent
            fill: tile.on ? (area.containsMouse ? "#e2e2e5" : Theme.light) : (area.containsMouse ? Theme.hover : Theme.inset)
        }
        readonly property color ink: on ? Theme.surface : Theme.muted
        Accessible.role: destination ? Accessible.Button : Accessible.CheckBox
        Accessible.name: text
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; name: tile.glyph; color: tile.ink }
        Label { x: 34; width: parent.width - (tile.destination ? 60 : 40); anchors.verticalCenter: parent.verticalCenter; text: tile.text; color: tile.ink; font.weight: tile.on ? Font.Medium : Font.Normal }
        Glyph { visible: !!tile.destination; name: "right"; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } color: tile.ink }
        MouseArea {
            id: area
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) { if (tile.destination) panel.shell.toggle(tile.destination); else tile.toggled() }
                else if (tile.settings) { Quickshell.execDetached(["systemsettings", tile.settings]); panel.shell.close() }
            }
        }
    }
    Grid {
        x: 12; topPadding: 12; bottomPadding: 4; columns: 2; spacing: 4
        Tile {
            glyph: Quick.wired ? "wired" : "wifi"
            text: Quick.wired ? "Wired" : Quick.wifiName || "Wi-Fi"
            on: Quick.wired || Quick.wifiEnabled
            settings: "kcm_networkmanagement"
            destination: "network"
        }
        Tile {
            glyph: "bluetooth"; text: Quick.bluetoothName || "Bluetooth"; on: Quick.bluetooth?.enabled ?? false; settings: "kcm_bluetooth"
            destination: "bluetooth"
        }
        Tile { glyph: "moon"; text: "Night light"; on: Quick.night; settings: "kcm_nightlight"; onToggled: Quick.toggleNight() }
        Tile { glyph: "bell"; text: "Do not disturb"; on: Notifications.quiet; settings: "kcm_notifications"; onToggled: Notifications.quiet = !Notifications.quiet }
    }
    Tile { x: 12; width: panel.width - 24; glyph: "cup"; text: Quick.awake ? "Auto lock and sleep are off" : "Turn off auto lock and sleep"; on: Quick.awake; settings: "kcm_powerdevilprofilesconfig"; onToggled: Quick.awake = !Quick.awake }
    Item { width: 1; height: 6 }
    Slide { x: 12; width: panel.width - 24; iconLabel: "Mute"; glyph: Quick.muted ? "muted" : "volume"; value: Quick.volume; onMoved: v => Quick.setVolume(v); onPressedIcon: Quick.toggleMute() }
    Slide { x: 12; width: panel.width - 24; visible: Quick.brightness >= 0; glyph: "sun"; value: Quick.brightness; onMoved: v => Quick.setBrightness(v) }
    Row1 {
        width: parent.width; height: 28; inset: 12
        text: Quick.sink ? Quick.nameOf(Quick.sink).title : "No sound output"
        hint: "Choose  ›"
        onClicked: panel.shell.toggle("sound")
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
