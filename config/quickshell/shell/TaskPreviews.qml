// Live previews of an app's windows above its taskbar entry, while the pointer
// rests on it. A click shows the window; middle click or the cross closes it.
import QtQuick
import Quickshell
import org.kde.kirigami as Kirigami
import org.kde.pipewire as PipeWire
import org.kde.taskmanager as TaskManager
import "common"

Item {
    id: view
    required property var shell
    readonly property var tasks: shell.tasks
    property Item task: null              // the bar entry being shown
    property Item waiting: null           // the one the pointer went to
    readonly property bool open: task !== null && ids.length > 0 && !shell.panel
    // Closed windows leave by themselves, the others keep their picture
    property var windows: ({})
    property var ids: []
    property real middle: 0

    function enter(item) {
        leaving.stop()
        waiting = item
        if (!item.open) return leave(item)
        // Once open it follows the pointer along the bar
        if (open && task !== item) switching.restart()
        else if (!open) opening.restart()
    }
    // The next entry may report the pointer before the last one lets go of it
    function leave(item) {
        if (waiting !== item) return
        opening.stop()
        switching.stop()
        waiting = null
        leaving.restart()
    }
    function close() { opening.stop(); switching.stop(); leaving.stop(); waiting = null; task = null }
    function show() {
        if (!waiting || shell.panel) return
        task = waiting
        refresh()
    }
    function refresh() {
        if (!task || !task.open) { task = null; return }
        const R = TaskManager.AbstractTasksModel, found = {}, order = []
        for (const w of shell.windowsOf(task.index)) {
            const id = String(tasks.data(w.index, R.WinIdList)?.[0] ?? "")
            if (!id) continue
            found[id] = { index: w.index, title: w.title, active: w.active, minimized: !!tasks.data(w.index, R.IsMinimized) }
            order.push(id)
        }
        windows = found
        if (order.join() !== ids.join()) ids = order
        middle = task.mapToItem(null, task.width / 2, 0).x
    }

    Timer { id: opening; interval: 350; onTriggered: view.show() }
    Timer { id: switching; interval: 70; onTriggered: view.show() }
    // Time to move from the bar to the previews
    Timer { id: leaving; interval: 280; onTriggered: if (!over.hovered && !view.waiting) view.close() }
    Timer { id: changed; interval: 60; onTriggered: view.refresh() }
    Connections {
        target: view.task ? view.tasks : null
        function onDataChanged() { changed.restart() }
        function onRowsInserted() { changed.restart() }
        function onRowsRemoved() { changed.restart() }
        function onRowsMoved() { changed.restart() }
    }
    Connections {
        target: view.shell
        function onPanelChanged() { if (view.shell.panel) view.close() }
    }

    // One row while it fits, then smaller cards, then more rows
    readonly property int room: (parent?.width ?? 0) - 2 * Theme.gap - 12
    readonly property int cardWidth: Math.max(150, Math.min(232, Math.floor(room / Math.max(1, ids.length))))
    readonly property int columns: Math.max(1, Math.min(ids.length, Math.floor(room / cardWidth)))
    width: columns * cardWidth + 12
    height: grid.implicitHeight + 12
    x: Math.round(Math.max(Theme.gap, Math.min((parent?.width ?? 0) - width - Theme.gap, middle - width / 2)))
    visible: opacity > 0
    enabled: open
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: view.open ? Theme.open : 80; easing.type: Easing.OutCubic } }

    Popup { anchors.fill: parent }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    HoverHandler { id: over; onHoveredChanged: hovered ? leaving.stop() : leaving.restart() }

    Grid {
        id: grid
        x: 6
        y: 6
        columns: view.columns
        Repeater {
            model: ScriptModel { values: view.ids }
            Item {
                id: card
                required property string modelData
                readonly property var win: view.windows[modelData] ?? ({ title: "", active: false, minimized: false })
                width: view.cardWidth
                height: stage.height + 40
                Accessible.role: Accessible.Button
                Accessible.name: win.title

                Rectangle {
                    anchors.fill: parent
                    radius: Look.radius(7)
                    color: mouse.containsMouse || cross.containsMouse ? Theme.active : card.win.active ? Theme.hover : "transparent"
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: event => {
                        if (event.button === Qt.MiddleButton) return view.tasks.requestClose(card.win.index)
                        view.tasks.requestActivate(card.win.index)
                        view.close()
                    }
                }
                Label {
                    x: 9
                    width: parent.width - 9 - (cross.visible ? 34 : 9)
                    height: 32
                    text: card.win.title
                    color: card.win.active || mouse.containsMouse ? Theme.ink : Theme.muted
                }
                Rectangle {
                    id: stage
                    x: 6
                    y: 32
                    width: parent.width - 12
                    height: Math.round(width * 10 / 16)
                    radius: Look.radius(5)
                    color: Theme.inset
                    // A minimized window has no picture to show
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        visible: !(live.item?.ready ?? false)
                        width: 48
                        height: 48
                        source: view.task?.model.decoration ?? ""
                        opacity: card.win.minimized ? 0.6 : 1
                    }
                    Loader {
                        id: live
                        // Drawn larger and shrunk with mipmaps, or text turns into noise
                        readonly property int factor: 3
                        anchors.centerIn: parent
                        width: (parent.width - 8) * factor
                        height: (parent.height - 8) * factor
                        scale: 1 / factor
                        active: view.visible && !card.win.minimized
                        sourceComponent: PipeWire.PipeWireSourceItem {
                            layer.enabled: true
                            layer.smooth: true
                            layer.mipmap: true
                            nodeId: cast.nodeId
                            TaskManager.ScreencastingRequest { id: cast; uuid: card.modelData }
                        }
                    }
                }
                MouseArea {
                    id: cross
                    visible: mouse.containsMouse || containsMouse
                    anchors { right: parent.right; rightMargin: 5; top: parent.top; topMargin: 4 }
                    width: 25
                    height: 25
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Close window"
                    onClicked: view.tasks.requestClose(card.win.index)
                    Rectangle { anchors.fill: parent; radius: Look.radius(5); color: cross.containsMouse ? Theme.control : "transparent" }
                    Glyph { anchors.centerIn: parent; name: "close"; color: Theme.ink }
                }
            }
        }
    }
}
