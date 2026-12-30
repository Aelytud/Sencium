// Menu of a tray icon, or the window list of a taskbar entry
import QtQuick
import Quickshell
import org.kde.taskmanager as TaskManager
import ".."

Column {
    id: panel
    property int panelWidth: 230
    property var shell
    readonly property var target: shell.menuTarget
    property var path: []
    // What the app itself offers, such as a private window. "New window" has its own row.
    readonly property var actions: {
        DesktopEntries.applications.values   // read in the background, so look again once it is there
        const id = /^applications:(.+)\.desktop$/.exec(target.url || "")?.[1]
        const entry = id ? DesktopEntries.byId(id) : null
        return entry ? entry.actions.filter(a => !/^(open )?(a )?new window$/i.test(a.name)) : []
    }
    topPadding: 5
    bottomPadding: 5

    component Line: Rectangle { width: panel.width; height: 9; color: "transparent"; Rectangle { y: 4; width: parent.width; height: 1; color: Theme.line } }

    // Tray icon
    QsMenuOpener { id: opener; menu: panel.path.length ? panel.path[panel.path.length - 1] : (panel.target.tray?.menu ?? null) }
    Row1 { visible: panel.path.length > 0; width: panel.width; height: 26; text: "‹  Back"; onClicked: panel.path = panel.path.slice(0, -1) }
    Repeater {
        model: panel.target.tray ? opener.children : null
        Loader {
            id: slot
            required property var modelData
            width: panel.width
            sourceComponent: modelData.isSeparator ? line : entry
            Component { id: line; Line {} }
            Component {
                id: entry
                Row1 {
                    height: 26
                    text: slot.modelData.text.replace(/_(?!_)|&(?!&)/g, "")
                    dim: !slot.modelData.enabled
                    hint: slot.modelData.hasChildren ? "›" : slot.modelData.checkState === Qt.Checked ? "✓" : ""
                    onClicked: {
                        if (slot.modelData.hasChildren) panel.path = panel.path.concat([slot.modelData])
                        else { slot.modelData.triggered(); panel.shell.close() }
                    }
                }
            }
        }
    }

    // Taskbar entry
    Repeater {
        model: panel.target.task ? panel.target.windows : []
        Row1 {
            id: win
            required property var modelData
            width: panel.width; height: 26
            text: modelData.title
            selected: modelData.active
            onClicked: { panel.shell.tasks.requestActivate(modelData.index); panel.shell.close() }
            IconBtn { visible: win.containsMouse; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } glyph: "close"; label: "Close window"; onClicked: { panel.shell.tasks.requestClose(win.modelData.index); panel.shell.close() } }
        }
    }
    Line { visible: !!panel.target.task && panel.target.windows.length > 0 }
    Row1 { visible: !!panel.target.task; width: panel.width; height: 26; text: panel.target.windows?.length ? "New window" : "Open"; onClicked: { panel.shell.tasks.requestNewInstance(panel.target.task); panel.shell.close() } }
    Repeater {
        model: panel.actions
        Row1 {
            required property var modelData
            width: panel.width; height: 26
            text: modelData.name
            onClicked: { modelData.execute(); panel.shell.close() }
        }
    }
    Line { visible: panel.actions.length > 0 }
    Row1 { visible: !!panel.target.url; width: panel.width; height: 26; text: panel.target.pinned ? "Remove from bar" : "Keep in bar"; onClicked: { panel.shell.pin(panel.target.url, !panel.target.pinned); panel.shell.close() } }
    Row1 { visible: !!panel.target.task && panel.target.windows.length > 0; width: panel.width; height: 26; text: panel.target.windows?.length > 1 ? "Close all windows" : "Close window"; onClicked: { panel.shell.tasks.requestClose(panel.target.task); panel.shell.close() } }
    Row1 { visible: !!panel.target.task && panel.shell.pidsOf(panel.target.windows).length > 0; width: panel.width; height: 26; text: "Force quit"; onClicked: { panel.shell.forceQuit(panel.target.windows); panel.shell.close() } }
}
