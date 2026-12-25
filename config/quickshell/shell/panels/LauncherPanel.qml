// The start menu, arranged like KDE's: search on top, categories on the left,
// favourites as a grid or apps as a list on the right, session buttons below
//
// Icons have the sizes of Kickoff: 48 in the grid, 32 in the list, 22 for categories.
// Typing searches, the arrows move, Enter starts, Tab changes the category.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import org.kde.coreaddons as CoreAddons
import org.kde.kirigami as Kirigami
import ".."
import "../common"

FocusScope {
    id: panel
    property int panelWidth: 720
    property var shell
    implicitHeight: 600

    readonly property int side: 186
    property bool places: false
    // Without favourites the list of all apps is the better start
    property int category: Apps.favorites.count ? 0 : 1
    readonly property bool searching: search.text.trim() !== ""
    readonly property bool tiles: !searching && !places && category === 0
    readonly property var entries: {
        if (searching) { Apps.runner.count; return Apps.runner.modelForRow(0) }
        if (places) return category === 0 ? Apps.computer : Apps.files
        if (category === 0) return Apps.favorites
        Apps.menu.count
        return Apps.menu.modelForRow(category)
    }
    readonly property var view: tiles ? grid : list
    onCategoryChanged: reset()
    onPlacesChanged: { category = 0; reset() }
    function reset() { more.target = null; grid.currentIndex = list.currentIndex = 0; list.positionViewAtBeginning() }
    function start(index) {
        if (index < 0 || !entries) return
        entries.trigger(index, "", null)
        shell.close()
    }
    function turn(step) {
        const n = sidebar.count
        search.text = ""
        let to = category
        do to = (to + step + n) % n; while (!places && !Apps.menu.labelForRow(to))
        category = to
    }

    CoreAddons.KUser { id: user }

    // ── Search ────────────────────────────────────────────────────────
    Rectangle {
        x: 14; y: 11; width: 30; height: 30; radius: Look.radius(15)
        color: Theme.active
        Label { anchors.centerIn: parent; text: (user.fullName || user.loginName).charAt(0).toUpperCase(); font.weight: Font.DemiBold }
    }
    Label { x: 53; y: 11; width: panel.side - 49; height: 30; font.pixelSize: 14; text: user.fullName || user.loginName; font.weight: Font.Medium }
    Field {
        id: search
        focus: true
        x: panel.side + 12; y: 10
        height: 32
        input.font.pixelSize: 14
        width: parent.width - x - 10
        placeholder: "Search"
        onTextChanged: { Apps.runner.query = text; panel.reset() }
        onAccepted: panel.start(panel.view.currentIndex)
        Component.onDestruction: Apps.runner.query = ""
        Keys.onPressed: event => {
            const k = event.key
            if (more.target && k === Qt.Key_Escape) more.target = null
            else if (k === Qt.Key_Tab) panel.turn(1)
            else if (k === Qt.Key_Backtab) panel.turn(-1)
            else if (k === Qt.Key_Down) panel.tiles ? grid.moveCurrentIndexDown() : list.incrementCurrentIndex()
            else if (k === Qt.Key_Up) panel.tiles ? grid.moveCurrentIndexUp() : list.decrementCurrentIndex()
            else if (panel.tiles && k === Qt.Key_Right) grid.moveCurrentIndexRight()
            else if (panel.tiles && k === Qt.Key_Left) grid.moveCurrentIndexLeft()
            else return
            event.accepted = true
        }
    }

    // ── Categories ────────────────────────────────────────────────────
    ListView {
        id: sidebar
        x: 8; y: 52
        width: panel.side - 4
        height: footer.y - y - 6
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: panel.places ? placesModel : Apps.menu
        delegate: Row1 {
            required property var model
            required property int index
            width: ListView.view.width
            // The model separates the categories with an empty row
            readonly property bool gap: !model.display
            height: gap ? 9 : 33
            enabled: !gap
            // KDE's category icons are grey in smaller sizes
            iconSize: 22
            fontSize: 14
            icon: model.decoration
            text: model.display || ""
            Rectangle { visible: parent.gap; x: 10; y: 4; width: parent.width - 20; height: 1; color: Theme.line }
            selected: !panel.searching && index === panel.category
            onClicked: { search.text = ""; panel.category = index }
        }
        ListModel {
            id: placesModel
            ListElement { display: "Places"; decoration: "folder" }
            ListElement { display: "Recent files"; decoration: "document-open-recent" }
        }
    }

    // ── Content ───────────────────────────────────────────────────────
    GridView {
        id: grid
        visible: panel.tiles
        x: search.x; y: 52
        width: search.width
        height: sidebar.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor(width / 5); cellHeight: 102
        highlightMoveDuration: 0
        model: panel.tiles ? panel.entries : null
        delegate: Item {
            id: tile
            required property var model
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Accessible.role: Accessible.Button
            Accessible.name: model.display
            Plate {
                anchors { fill: parent; margins: 2 }
                fill: tile.GridView.isCurrentItem ? Theme.active : tileMouse.containsMouse ? Theme.hover : "transparent"
            }
            Kirigami.Icon { y: 14; width: 48; height: 48; anchors.horizontalCenter: parent.horizontalCenter; source: tile.model.decoration }
            Label { x: 5; y: 69; width: parent.width - 10; height: 20; horizontalAlignment: Text.AlignHCenter; text: tile.model.display }
            MouseArea {
                id: tileMouse
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? more.open(tile, tile.model, mouse) : panel.start(tile.index)
            }
        }
    }
    ListView {
        id: list
        visible: !panel.tiles
        x: search.x; y: 52
        width: search.width
        height: sidebar.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        model: panel.tiles ? null : panel.entries
        section.property: !panel.searching && !panel.places && panel.category === 1 ? "group" : ""
        section.delegate: Label {
            required property string section
            x: 10; height: 28; text: section; color: Theme.subtle; font.pixelSize: 13; font.weight: Font.DemiBold
        }
        delegate: Row1 {
            id: entry
            required property var model
            required property int index
            width: ListView.view.width
            height: 42
            iconSize: 32
            fontSize: 14
            icon: model.decoration
            text: model.display || ""
            hint: panel.searching ? model.group || "" : model.description || ""
            selected: ListView.isCurrentItem
            onClicked: panel.start(index)
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => more.open(entry, entry.model, point.position) }
        }
    }
    Label {
        visible: panel.view.count === 0
        x: search.x + 10; y: 62
        text: panel.searching ? (Apps.runner.querying ? "Searching…" : "Nothing found") : panel.tiles ? "Right-click an app to add it here" : "Empty"
        color: Theme.muted
    }

    // ── Footer ────────────────────────────────────────────────────────
    Item {
        id: footer
        width: parent.width; height: 44
        anchors.bottom: parent.bottom
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Row {
            x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            TextButton { text: "Applications"; fontFamily: Theme.sans; fontSize: 13; active: !panel.places; onClicked: panel.places = false }
            TextButton { text: "Places"; fontFamily: Theme.sans; fontSize: 13; active: panel.places; onClicked: { search.text = ""; panel.places = true } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            component Session: TextButton { property var command; fontFamily: Theme.sans; fontSize: 13; onClicked: { panel.shell.close(); Quickshell.execDetached(command) } }
            component Leave: Session { property string call; command: ["qdbus6", "org.kde.LogoutPrompt", "/LogoutPrompt", call] }
            Session { text: "Lock"; command: ["loginctl", "lock-session"] }
            Session { text: "Sleep"; command: ["systemctl", "suspend"] }
            Leave { text: "Log out"; call: "promptLogout" }
            Leave { text: "Restart"; call: "promptReboot" }
            Leave { text: "Shut down"; call: "promptShutDown" }
        }
    }

    // ── Right-click menu of an app ────────────────────────────────────
    MouseArea { anchors.fill: parent; visible: more.visible; acceptedButtons: Qt.AllButtons; onPressed: more.target = null }
    Popup {
        id: more
        property var target: null
        property string app: ""
        property bool favorite: false
        readonly property string url: "applications:" + app
        readonly property bool pinned: panel.shell.pins.includes(url)
        function open(item, model, at) {
            const id = String(model.favoriteId || "").replace(/^applications:/, "")
            if (!id.endsWith(".desktop")) return
            app = id
            favorite = Apps.favorites.isFavorite(model.favoriteId)
            target = model.favoriteId
            const p = item.mapToItem(panel, at.x, at.y)
            x = Math.min(p.x, panel.width - width - 8)
            y = Math.min(p.y, panel.height - height - 8)
        }
        visible: target !== null
        width: 180; height: 64
        fill: Theme.active
        radius: 8
        MouseArea { anchors.fill: parent }
        Column {
            x: 4; y: 4; width: parent.width - 8
            Row1 {
                width: parent.width; height: 28
                text: more.favorite ? "Remove from favorites" : "Add to favorites"
                onClicked: { more.favorite ? Apps.favorites.removeFavorite(more.target) : Apps.favorites.addFavorite(more.target); more.target = null }
            }
            Row1 {
                width: parent.width; height: 28
                text: more.pinned ? "Unpin from taskbar" : "Pin to taskbar"
                onClicked: { panel.shell.pin(more.url, !more.pinned); more.target = null }
            }
        }
    }
}
