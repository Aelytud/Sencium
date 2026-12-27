// Sound: the output, the microphone and the apps that others hear through it.
// One click picks a device or an app; the panel stays open to try another one.
import QtQuick
import Quickshell
import org.kde.kirigami as Kirigami
import ".."
import "../common"

Column {
    id: panel
    property int panelWidth: 360
    property var shell
    property string open: ""       // the device list that is unfolded

    component Heading: Label { x: 12; height: 32; verticalAlignment: Text.AlignBottom; bottomPadding: 6; color: Theme.muted; font.pixelSize: 12 }
    component Line: Rectangle { width: panel.width; height: 1; color: Theme.line }
    component Entry: Item {
        id: entry
        property string glyph: ""
        property string icon: ""
        property string title: ""
        property string detail: ""
        property string mark: selected ? "check" : ""
        property bool selected: false
        property int role: Accessible.RadioButton
        signal picked()
        x: 6
        width: panel.width - 12
        height: 44
        Accessible.role: role
        Accessible.name: title + " " + detail
        Accessible.checked: selected
        Plate { anchors.fill: parent; fill: entry.selected ? Theme.active : area.containsMouse ? Theme.hover : "transparent" }
        Glyph { visible: !entry.icon; x: 10; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; name: entry.glyph; color: entry.selected ? Theme.ink : Theme.muted }
        Kirigami.Icon { visible: !!entry.icon; x: 9; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter; source: entry.icon; fallback: "audio-x-generic" }
        Column {
            anchors { left: parent.left; leftMargin: 42; right: mark.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: entry.title; color: entry.selected || area.containsMouse ? Theme.ink : Theme.muted; font.weight: entry.selected ? Font.Medium : Font.Normal }
            Label { width: parent.width; visible: text !== ""; text: entry.detail; color: Theme.subtle; font.pixelSize: 11 }
        }
        Glyph { id: mark; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: entry.mark; color: entry.selected ? Theme.ink : Theme.subtle }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: entry.picked() }
    }
    // The device in use; a click unfolds the others
    component Devices: Column {
        id: devices
        required property string name
        required property var all
        required property var current
        property string none: ""
        signal picked(var node)
        readonly property bool unfolded: panel.open === name
        width: panel.width
        Repeater {
            model: ScriptModel { values: devices.unfolded || !devices.current ? devices.all : [devices.current] }
            Entry {
                required property var modelData
                readonly property var label: Quick.nameOf(modelData)
                glyph: label.glyph
                title: label.title
                detail: label.detail
                selected: devices.unfolded && modelData === devices.current
                mark: selected ? "check" : devices.unfolded || devices.all.length < 2 ? "" : "right"
                onPicked: if (devices.unfolded || !devices.current) devices.picked(modelData); else panel.open = devices.name
            }
        }
        Label { visible: devices.all.length === 0; x: 12; height: 34; text: devices.none }
    }
    component Fader: Item {
        id: fader
        property var node: null
        property string on: "volume"
        property string off: "muted"
        property string label: "Mute"
        readonly property bool muted: node?.audio?.muted ?? false
        x: 12
        width: panel.width - 24
        height: 40
        visible: !!node
        Slide {
            width: parent.width; height: 32
            iconLabel: fader.label
            glyph: fader.muted ? fader.off : fader.on
            value: Math.round((fader.node?.audio?.volume ?? 0) * 100)
            onMoved: v => { fader.node.audio.muted = false; fader.node.audio.volume = v / 100 }
            onPressedIcon: fader.node.audio.muted = !fader.muted
        }
        // Under the track of the slider
        Level { x: 25; y: 31; width: parent.width - 61; node: fader.node; muted: fader.muted }
    }

    Heading { text: "Output" }
    Devices { name: "output"; all: Quick.sinks; current: Quick.sink; none: "No sound output"; onPicked: node => Quick.useSink(node) }
    Fader { node: Quick.sink }

    Line { visible: Quick.sources.length > 0 }
    Heading { visible: Quick.sources.length > 0; text: "Microphone" }
    Devices { visible: Quick.sources.length > 0; name: "microphone"; all: Quick.sources; current: Quick.mic; onPicked: node => Quick.useSource(node) }
    Fader { node: Quick.mic; on: "mic"; off: "micoff"; label: "Mute your voice" }

    Column {
        visible: Quick.mixing
        width: parent.width
        Line {}
        Heading { text: "Apps in the microphone" }
        Repeater {
            model: ScriptModel { values: Quick.apps; objectProp: "name" }
            Entry {
                required property var modelData
                icon: modelData.icon
                title: modelData.name
                detail: modelData.inMic ? "You and others hear it" : "Only you hear it"
                selected: modelData.inMic
                role: Accessible.CheckBox
                onPicked: Quick.putInMic(modelData, !modelData.inMic)
            }
        }
        Label { visible: Quick.apps.length === 0; x: 12; height: 30; text: "No app is playing"; color: Theme.subtle }
        Fader { visible: Quick.apps.some(app => app.inMic); node: Quick.toMic; label: "Mute these apps" }
        // The microphone key of the Stream Deck switches this as well
        Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: Quick.mixing; onTriggered: Quick.readMicMix() }
        Line {}
        Item { width: 1; height: 6 }
        Entry {
            glyph: Quick.micMixMuted ? "micoff" : "mic"
            title: Quick.micMixMuted ? "Others hear nothing" : "Others can hear you"
            detail: Quick.micMixMuted ? "Click to unmute voice and apps" : "Click to mute voice and apps"
            selected: Quick.micMixMuted
            mark: ""
            role: Accessible.CheckBox
            onPicked: Quick.toggleMicMix()
        }
        Item { width: 1; height: 6 }
    }

    Item {
        width: parent.width; height: 44
        Line {}
        Btn { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Sound settings"; onClicked: { Quickshell.execDetached(["systemsettings", "kcm_pulseaudio"]); panel.shell.close() } }
    }
}
