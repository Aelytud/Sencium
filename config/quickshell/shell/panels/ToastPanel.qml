import QtQuick
import org.kde.kirigami as Kirigami
import ".."

Column {
    id: panel
    property int panelWidth: 360
    property var shell

    component Entry: Item {
        id: entry
        property var icon
        property string title
        property string body
        property var actions: []
        property bool last: false
        signal clicked()
        signal dismissed()
        width: panel.width
        height: text.height + 20
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: entry.clicked() }
        Kirigami.Icon { x: 12; y: 11; width: 22; height: 22; source: entry.icon }
        Column {
            id: text
            x: 44; y: 10; width: parent.width - 44 - 38; spacing: 1
            Label { width: parent.width; text: entry.title; font.weight: Font.Medium }
            Label { visible: text !== ""; width: parent.width; text: entry.body; color: Theme.muted; wrapMode: Text.Wrap; maximumLineCount: 4 }
            Row {
                visible: entry.actions.length > 0; topPadding: 6; spacing: 6
                Repeater { model: entry.actions; Btn { required property var modelData; text: modelData.text; onClicked: modelData.run() } }
            }
        }
        IconBtn { anchors { right: parent.right; rightMargin: 6; top: parent.top; topMargin: 6 } glyph: "close"; label: "Dismiss"; onClicked: entry.dismissed() }
        Rectangle { visible: !entry.last; width: parent.width; height: 1; anchors.bottom: parent.bottom; color: Theme.line }
    }

    Repeater {
        model: Notifications.popups
        Entry {
            required property var modelData
            required property int index
            readonly property var n: modelData.n
            icon: Notifications.icon(n)
            title: n.summary || n.appName
            body: Notifications.plain(n.body)
            actions: n.actions.filter(a => a.identifier !== "default").slice(0, 3).map(a => ({ text: a.text, run: () => { a.invoke(); Notifications.hide(n) } }))
            last: index === Notifications.popups.length - 1 && !panel.shell.updateToast
            onClicked: Notifications.activate(n)
            onDismissed: Notifications.dismiss(n)
        }
    }
    Entry {
        visible: panel.shell.updateToast
        icon: "system-software-update"
        title: Updates.phase === "error" ? "Update stopped" : Updates.phase === "done" ? "Update finished" : Updates.count === 1 ? "1 update available" : `${Updates.count} updates available`
        body: Updates.phase === "idle" && Updates.state.restart ? "Needs a restart afterwards" : ""
        last: true
        onClicked: panel.shell.toggle("update")
        onDismissed: panel.shell.updateToast = false
    }
}
