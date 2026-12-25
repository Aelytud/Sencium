import QtQuick
import org.kde.kirigami as Kirigami
import ".."
import "../common"

Column {
    id: panel
    property int panelWidth: 290
    property var shell
    property int offset: 0
    readonly property date today: shell.now
    readonly property date month: new Date(today.getFullYear(), today.getMonth() + offset, 1)
    readonly property int lead: (month.getDay() + 6) % 7
    readonly property int days: new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate()

    Item {
        width: parent.width; height: 36
        Label { x: 12; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(panel.month, "MMMM yyyy"); font.pixelSize: 14; font.weight: Font.DemiBold }
        Row {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            IconBtn { glyph: "left"; label: "Previous month"; onClicked: panel.offset-- }
            IconBtn { glyph: "right"; label: "Next month"; onClicked: panel.offset++ }
        }
    }
    Grid {
        x: 8; columns: 7; bottomPadding: 8
        Repeater {
            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
            Label { required property string modelData; width: (panel.width - 16) / 7; height: 22; horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.subtle; font.pixelSize: 12 }
        }
        Repeater {
            model: Math.ceil((panel.lead + panel.days) / 7) * 7
            Item {
                id: day
                required property int index
                readonly property int number: index - panel.lead + 1
                readonly property bool isToday: panel.offset === 0 && number === panel.today.getDate()
                width: (panel.width - 16) / 7; height: 26
                Plate { visible: day.isToday; anchors.fill: parent; anchors.margins: 1; fill: Theme.light }
                Label { anchors.centerIn: parent; visible: day.number > 0 && day.number <= panel.days; text: day.number; color: day.isToday ? Theme.surface : Theme.ink; font.weight: day.isToday ? Font.DemiBold : Font.Normal }
            }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    Item {
        width: parent.width; height: 34
        Label { x: 12; anchors.verticalCenter: parent.verticalCenter; text: Notifications.history.length ? "Notifications" : "No notifications"; color: Notifications.history.length ? Theme.ink : Theme.muted; font.weight: Notifications.history.length ? Font.Medium : Font.Normal }
        Label {
            visible: Notifications.history.length > 0
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            text: "Clear"; color: clear.containsMouse ? Theme.ink : Theme.muted
            MouseArea { id: clear; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifications.clear() }
        }
    }
    ListView {
        width: parent.width
        height: Math.min(contentHeight, 300)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Notifications.history
        delegate: Item {
            id: entry
            required property var modelData
            width: ListView.view.width; height: text.height + 14
            Rectangle { anchors.fill: parent; color: mouse.containsMouse ? Theme.hover : "transparent" }
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Notifications.activate(entry.modelData); panel.shell.close() } }
            Kirigami.Icon { x: 12; y: 9; width: 18; height: 18; source: Notifications.icon(entry.modelData) }
            Column {
                id: text
                x: 39; y: 7; width: parent.width - 39 - 36
                Label { width: parent.width; text: entry.modelData.summary || entry.modelData.appName; font.weight: Font.Medium }
                Label { visible: text !== ""; width: parent.width; text: Notifications.plain(entry.modelData.body); color: Theme.muted; wrapMode: Text.Wrap; maximumLineCount: 2 }
            }
            IconBtn { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } glyph: "close"; label: "Dismiss"; onClicked: Notifications.dismiss(entry.modelData) }
        }
    }
}
