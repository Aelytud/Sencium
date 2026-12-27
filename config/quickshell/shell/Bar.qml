import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import org.kde.kirigami as Kirigami
import "common"

Item {
    id: bar
    required property var shell
    required property var previews

    property Item tipOf: null
    property bool tipReady: false
    onTipOfChanged: { tipReady = false; if (tipOf) tipDelay.restart(); else tipDelay.stop() }
    Timer { id: tipDelay; interval: 400; onTriggered: bar.tipReady = true }
    Item {
        visible: bar.tipReady && bar.tipOf !== null && !bar.shell.panel
        width: tipText.implicitWidth + 20
        height: 28
        x: visible ? Math.round(Math.max(Theme.gap, Math.min(bar.width - width - Theme.gap, bar.tipOf.mapToItem(bar, bar.tipOf.width / 2, 0).x - width / 2))) : 0
        y: -height - Theme.gap
        Popup { anchors.fill: parent }
        Label { id: tipText; anchors.centerIn: parent; text: bar.tipOf?.tip ?? "" }
    }

    component BarText: Label { font.pixelSize: Theme.bar < 48 ? 14 : 16 }
    component Slot: Item {
        id: slot
        property bool lit: false
        property alias hovered: mouse.containsMouse
        property string label: ""
        property string tip: label      // shown above the bar while the pointer rests here
        default property alias content: row.data
        signal pressed(var mouse)
        signal wheel(int step)
        // Icons stand in a square, entries with text are as wide as they need
        property bool square: true
        height: Theme.bar - 4
        width: square ? height : row.implicitWidth + 24
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        Accessible.role: Accessible.Button
        Accessible.name: label
        Plate { anchors.fill: parent; fill: slot.lit ? Theme.active : mouse.containsMouse ? Theme.hover : "transparent" }
        Row { id: row; anchors.centerIn: parent; spacing: 9 }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => slot.pressed(event)
            onWheel: event => slot.wheel(event.angleDelta.y > 0 ? 1 : -1)
            onContainsMouseChanged: if (containsMouse && slot.tip) bar.tipOf = slot; else if (bar.tipOf === slot) bar.tipOf = null
        }
    }

    Row {
        id: left
        anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
        height: parent.height
        Slot {
            label: "Apps"
            lit: bar.shell.panel === "launcher"
            onPressed: bar.shell.toggle("launcher")
            Glyph { name: "apps"; width: 24; height: 24 }
        }
        Repeater {
            model: bar.shell.tasks
            Slot {
                id: task
                required property var model
                required property int index
                readonly property bool open: !model.IsLauncher
                label: model.display || ""
                tip: ""
                lit: open && model.IsActive
                visible: !model.SkipTaskbar
                onHoveredChanged: hovered ? bar.previews.enter(task) : bar.previews.leave(task)
                Kirigami.Icon { width: Theme.icon; height: Theme.icon; source: task.model.decoration }
                Rectangle {
                    visible: task.open
                    parent: task
                    width: task.lit ? 24 : 10
                    height: 2
                    radius: Look.radius(1)
                    x: (parent.width - width) / 2
                    y: parent.height - 1
                    color: task.model.IsDemandingAttention ? Theme.live : task.lit ? Theme.light : Theme.control
                }
                onPressed: event => {
                    bar.previews.close()
                    const tasks = bar.shell.tasks, at = tasks.makeModelIndex(task.index)
                    if (event.button === Qt.RightButton) bar.shell.taskMenu(task.index, task)
                    else if (event.button === Qt.MiddleButton) tasks.requestNewInstance(at)
                    else if (task.model.IsGroupParent) bar.shell.cycle(task.index)
                    else if (task.model.IsActive) tasks.requestToggleMinimized(at)
                    else tasks.requestActivate(at)
                    if (event.button !== Qt.RightButton) bar.shell.close()
                }
            }
        }
    }

    Row {
        anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
        height: parent.height
        Repeater {
            // The shell has its own update entry
            model: SystemTray.items.values.filter(i => i.status !== Status.Passive && !/arch-update|cachy-update/i.test(i.id + i.title))
            Slot {
                id: tray
                required property var modelData
                height: Theme.icon
                label: modelData.title || modelData.id
                lit: bar.shell.panel === "menu" && bar.shell.menuTarget.tray === modelData
                Image { width: 22; height: 22; sourceSize: Qt.size(44, 44); source: tray.modelData.icon; fillMode: Image.PreserveAspectFit }
                onPressed: event => {
                    if (event.button === Qt.MiddleButton) modelData.secondaryActivate()
                    else if (modelData.hasMenu && (event.button === Qt.RightButton || modelData.onlyMenu)) bar.shell.trayMenu(modelData, tray)
                    else { modelData.activate(); bar.shell.close() }
                }
            }
        }
        Slot {
            visible: Updates.shown
            label: Updates.running ? `Updating ${Updates.state.percent}%` : Updates.phase === "error" ? "Update stopped" : Updates.phase === "done" ? "Restart needed" : Updates.count === 1 ? "1 update" : `${Updates.count} updates`
            lit: bar.shell.panel === "update"
            onPressed: bar.shell.toggle("update")
            Glyph { name: "up"; width: 22; height: 22; color: Updates.running ? Theme.live : Updates.phase === "error" ? Theme.bad : Theme.ink }
        }
        // Click: devices, middle click: mute, wheel: volume
        Slot {
            label: "Sound"
            square: false
            lit: bar.shell.panel === "sound"
            onPressed: event => event.button === Qt.MiddleButton ? Quick.toggleMute() : bar.shell.toggle("sound")
            onWheel: step => Quick.setVolume(Quick.volume + 5 * step)
            Glyph { name: Quick.muted ? "muted" : "volume"; width: 22; height: 22 }
            BarText { anchors.verticalCenter: parent.verticalCenter; text: Quick.volume; width: 29 }
        }
        Slot {
            label: "Network"
            lit: bar.shell.panel === "network"
            onPressed: bar.shell.toggle("network")
            Glyph { name: Quick.wired ? "wired" : "wifi"; width: 22; height: 22; color: Quick.wired || Quick.wifiName ? Theme.ink : Theme.subtle }
        }
        Slot {
            visible: !!Quick.bluetooth
            label: "Bluetooth"
            lit: bar.shell.panel === "bluetooth"
            onPressed: bar.shell.toggle("bluetooth")
            Glyph { name: "bluetooth"; width: 22; height: 22; color: Quick.bluetoothName ? Theme.live : Quick.bluetooth?.enabled ? Theme.ink : Theme.subtle }
        }
        Slot {
            // Only a reminder while it is on; the switch is in the quick settings
            visible: Quick.awake
            label: "Auto lock and sleep are off. Click to turn them back on"
            onPressed: Quick.awake = false
            Glyph { name: "cup"; width: 22; height: 22; color: Theme.live }
        }
        Slot {
            label: "Quick settings"
            lit: bar.shell.panel === "quick"
            onPressed: bar.shell.toggle("quick")
            Glyph { name: Notifications.quiet ? "moon" : "sliders"; width: 22; height: 22 }
        }
        Slot {
            label: "Calendar and notifications"
            square: false
            lit: bar.shell.panel === "calendar"
            onPressed: bar.shell.toggle("calendar")
            Rectangle { visible: Notifications.history.length > 0; width: 6; height: 6; radius: Look.radius(3); color: Theme.live; anchors.verticalCenter: parent.verticalCenter }
            BarText { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(bar.shell.now, "dd.MM.yyyy"); color: Theme.muted }
            BarText { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatTime(bar.shell.now, "HH:mm"); font.weight: Font.DemiBold }
        }
    }
}
