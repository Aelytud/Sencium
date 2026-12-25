// Clipboard history, arranged like KDE's: search on top, pictures and copied
// files as previews, star and remove on the row under the pointer.
import QtQuick
import org.kde.kitemmodels as Models
import "../common"
import ".."

FocusScope {
    id: panel
    property int panelWidth: 400
    property var shell
    readonly property var history: shell.clipboard
    readonly property int previewHeight: 80
    // Keeps its height while searching, so the search field stays put
    readonly property real wanted: list.y + Math.max(32, list.height) + 6
    property real settled: 0
    implicitHeight: search.text || history.starredOnly ? Math.max(settled, wanted) : wanted
    Timer { interval: 150; running: !search.text && !panel.history.starredOnly && panel.settled !== panel.wanted; onTriggered: panel.settled = panel.wanted }

    function choose() {
        if (list.currentItem) { history.moveToTop(list.currentItem.model.uuid); shell.close() }
    }
    function starredOnly(on) { history.starredOnly = on; list.currentIndex = 0; search.forceActiveFocus() }
    Component.onDestruction: history.starredOnly = false

    Models.KSortFilterProxyModel {
        id: filtered
        sourceModel: panel.history
        filterRoleName: "display"
        filterString: search.text
        filterCaseSensitivity: Qt.CaseInsensitive
        onFilterStringChanged: list.currentIndex = 0
    }
    Field {
        id: search
        focus: true
        anchors { left: parent.left; right: clear.left; top: parent.top; margins: 6 }
        placeholder: "Search"
        onAccepted: panel.choose()
        Keys.onUpPressed: list.decrementCurrentIndex()
        Keys.onDownPressed: list.incrementCurrentIndex()
        Keys.onDeletePressed: event => { if (text === "" && list.currentItem) panel.history.remove(list.currentItem.model.uuid); else event.accepted = false }
    }
    IconBtn {
        id: clear
        anchors { right: parent.right; rightMargin: 6; verticalCenter: search.verticalCenter }
        glyph: "trash"; label: "Clear history"
        onClicked: panel.history.clearHistory()
    }
    Row {
        id: tabs
        visible: panel.history.starredCount > 0 || panel.history.starredOnly
        x: 6; y: 40
        spacing: 4
        TextButton { fontFamily: Theme.sans; text: "All history"; active: !panel.history.starredOnly; onClicked: panel.starredOnly(false) }
        TextButton { fontFamily: Theme.sans; text: "Starred only"; active: panel.history.starredOnly; onClicked: panel.starredOnly(true) }
    }
    ListView {
        id: list
        x: 6; y: tabs.visible ? 70 : 40
        width: parent.width - 12
        height: Math.min(contentHeight, 480)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        model: filtered
        delegate: Item {
            id: entry
            required property var model
            required property int index
            readonly property string content: String(model.display || "").trim()
            readonly property bool picture: !!model.imageSize && model.imageSize.width > 0
            readonly property var files: !picture && /^file:\/\/\S+(\s+file:\/\/\S+)*$/.test(content) ? content.split(/\s+/) : []
            readonly property bool selected: index === list.currentIndex
            width: ListView.view.width
            height: (picture ? shot.height : files.length ? panel.previewHeight : words.height) + 12
            Accessible.role: Accessible.ListItem
            Accessible.name: picture ? "Image" : content

            Plate { anchors.fill: parent; fill: entry.selected ? Theme.active : over.hovered ? Theme.hover : "transparent" }
            HoverHandler { id: over }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { list.currentIndex = entry.index; panel.choose() } }

            Image {
                id: shot
                readonly property real factor: entry.picture ? Math.min(1, panel.previewHeight / entry.model.imageSize.height, (parent.width - 20) / entry.model.imageSize.width) : 0
                visible: entry.picture
                x: 10; y: 6
                width: entry.picture ? Math.max(1, Math.round(entry.model.imageSize.width * factor)) : 0
                height: entry.picture ? Math.max(16, Math.round(entry.model.imageSize.height * factor)) : 0
                source: entry.picture ? entry.model.decoration : ""
                sourceSize.height: panel.previewHeight * 2
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
            }
            Row {
                x: 10; y: 6
                spacing: 8
                Repeater {
                    model: entry.files.slice(0, 3)
                    Column {
                        required property string modelData
                        width: 88
                        spacing: 4
                        Image {
                            width: parent.width; height: panel.previewHeight - 20
                            // KDE's provider: a thumbnail, or the icon of the file type
                            source: "image://klipperpreview/" + parent.modelData
                            sourceSize: Qt.size(width * 2, height * 2)
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                        }
                        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; text: { const name = parent.modelData.split("/").pop(); try { return decodeURIComponent(name) } catch (e) { return name } } }
                    }
                }
                Label { visible: entry.files.length > 3; anchors.verticalCenter: parent.verticalCenter; text: "+" + (entry.files.length - 3); color: Theme.muted }
            }
            Label {
                id: words
                visible: !entry.picture && !entry.files.length
                anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: entry.content.slice(0, 400)
                wrapMode: Text.Wrap
                maximumLineCount: 3
            }
            Plate {
                visible: over.hovered || entry.selected
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: tools.width + 8
                fill: entry.selected ? Theme.active : Theme.hover
                Row {
                    id: tools
                    anchors.centerIn: parent
                    IconBtn {
                        glyph: "star"; filled: !!entry.model.starred
                        label: entry.model.starred ? "Remove star" : "Star"
                        onClicked: entry.model.starred = !entry.model.starred
                    }
                    IconBtn { glyph: "close"; label: "Remove from history"; onClicked: panel.history.remove(entry.model.uuid) }
                }
            }
            Glyph { visible: !!entry.model.starred && !over.hovered && !entry.selected; anchors { right: parent.right; rightMargin: 35; verticalCenter: parent.verticalCenter } name: "star"; filled: true; color: Theme.muted }
        }
    }
    Label { visible: !list.count; x: 16; y: list.y + 6; text: search.text ? "Nothing found" : "Clipboard is empty"; color: Theme.muted }
}
