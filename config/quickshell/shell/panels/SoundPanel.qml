// Where sound comes out and which microphone is used. One click picks a device;
// the panel stays open to try another one.
import QtQuick
import Quickshell
import ".."
import "../common"

Column {
    id: panel
    property int panelWidth: 360
    property var shell

    component Heading: Label { x: 12; height: 34; verticalAlignment: Text.AlignBottom; bottomPadding: 6; color: Theme.muted; font.pixelSize: 12 }
    component Device: Item {
        id: device
        required property var modelData
        property bool selected: false
        readonly property var name: Quick.nameOf(modelData)
        signal picked()
        x: 6
        width: panel.width - 12
        height: 44
        Accessible.role: Accessible.RadioButton
        Accessible.name: name.title + " " + name.detail
        Accessible.checked: selected
        Plate { anchors.fill: parent; fill: device.selected ? Theme.active : area.containsMouse ? Theme.hover : "transparent" }
        Glyph { id: glyph; x: 10; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; name: device.name.glyph; color: device.selected ? Theme.ink : Theme.muted }
        Column {
            anchors { left: glyph.right; leftMargin: 12; right: check.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: device.name.title; color: device.selected || area.containsMouse ? Theme.ink : Theme.muted; font.weight: device.selected ? Font.Medium : Font.Normal }
            Label { width: parent.width; visible: text !== ""; text: device.name.detail; color: Theme.subtle; font.pixelSize: 11 }
        }
        Glyph { id: check; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check"; visible: device.selected; color: Theme.ink }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: device.picked() }
    }

    Heading { text: "Output" }
    Repeater {
        model: ScriptModel { values: Quick.sinks }
        Device { selected: modelData === Quick.sink; onPicked: Quick.useSink(modelData) }
    }
    Label { visible: Quick.sinks.length === 0; x: 12; height: 34; text: "No sound output" }
    Slide { visible: !!Quick.sink; x: 12; width: panel.width - 24; height: 40; iconLabel: "Mute"; glyph: Quick.muted ? "muted" : "volume"; value: Quick.volume; onMoved: v => Quick.setVolume(v); onPressedIcon: Quick.toggleMute() }

    Rectangle { visible: Quick.sources.length > 0; width: parent.width; height: 1; color: Theme.line }
    Heading { visible: Quick.sources.length > 0; text: "Microphone" }
    Repeater {
        model: ScriptModel { values: Quick.sources }
        Device { selected: modelData === Quick.source; onPicked: Quick.useSource(modelData) }
    }
    Slide { visible: !!Quick.source; x: 12; width: panel.width - 24; height: 40; iconLabel: "Mute microphone"; glyph: Quick.micMuted ? "micoff" : "mic"; value: Quick.micVolume; onMoved: v => Quick.setMicVolume(v); onPressedIcon: Quick.toggleMic() }

    Item {
        width: parent.width; height: 44
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Btn { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Sound settings"; onClicked: { Quickshell.execDetached(["systemsettings", "kcm_pulseaudio"]); panel.shell.close() } }
    }
}
