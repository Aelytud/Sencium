// The two bars every switcher design shares, plus their keyboard handling.
// Top: search, the selected wallpaper's name and details, favourite, sound.
// Bottom: filters, target, shuffle, store, share. The design between them is
// the "banner" zone and gets ←/→ through `step`.
pragma ComponentBehavior: Bound

import QtQuick
import "../common"

Item {
    id: view

    required property var controller
    property real alpha: 1.0
    property real topY: 28
    property real bottomY: height - 70
    property int current: -1        // selected position, for the counter
    property int count: 0
    property real position: 0       // 0..1, for the scroll hairline
    signal step(int delta)

    // Keyboard focus: "top" | "banner" | "bottom"
    property string focusZone: "banner"
    property int topFocusIdx: 0      // 0:Search 1:Favourite
    property int barFocusIdx: 0      // 0:All 1:Live 2:Static 3:Favs 4:Target 5:Shuffle 6:Store 7:Share

    function activateBarItem(idx) {
        switch (idx) {
        case 0: view.controller.setFilter("all"); break
        case 1: view.controller.setFilter("live"); break
        case 2: view.controller.setFilter("static"); break
        case 3: view.controller.setFilter("fav"); break
        case 4: view.controller.cycleTarget(); break
        case 5:
            view.focusZone = "banner"
            view.controller.pickRandom()
            break
        case 7:
            view.controller.shareSelected()
            break
        case 6:
            view.controller.openWorkshop()
            break
        }
    }

    // Keyboard: three zones stacked like on screen: "top", "banner", "bottom"
    function handleKey(event) {
        const k = event.key
        const isUp = (k === Qt.Key_Up || k === Qt.Key_W)
        const isDown = (k === Qt.Key_Down || k === Qt.Key_S)
        const isLeft = (k === Qt.Key_Left || k === Qt.Key_A)
        const isRight = (k === Qt.Key_Right || k === Qt.Key_D)
        const isAct = (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_E || k === Qt.Key_Space)

        if (focusZone === "banner") {
            if (isDown) {
                const f = view.controller.filter
                barFocusIdx = (f === "live") ? 1 : (f === "static" ? 2 : (f === "fav" ? 3 : 0))
                focusZone = "bottom"
                return true
            }
            if (isUp) {
                topFocusIdx = 0
                focusZone = "top"
                return true
            }
            if (isLeft) { view.step(-1); return true }
            if (isRight) { view.step(1); return true }
            return false
        }

        if (focusZone === "top") {
            if (isDown || k === Qt.Key_Escape) { focusZone = "banner"; return true }
            if (isUp) return true
            if (isLeft || isRight) { topFocusIdx = isLeft ? 0 : 1; return true }
            if (isAct) {
                if (topFocusIdx === 0) focusSearch()
                else view.controller.toggleSelectedFavorite()
                return true
            }
            return false
        }

        if (focusZone === "bottom") {
            if (isUp || k === Qt.Key_Escape) { focusZone = "banner"; return true }
            if (isDown) return true
            if (isLeft || isRight) {
                barFocusIdx = (barFocusIdx + 8 + (isLeft ? -1 : 1)) % 8
                // Left/Right switches the filter right away
                if (barFocusIdx <= 3) view.controller.setFilter(["all", "live", "static", "fav"][barFocusIdx])
                return true
            }
            if (isAct) {
                if (barFocusIdx <= 3) focusZone = "banner"
                else activateBarItem(barFocusIdx)
                return true
            }
            return false
        }

        return false
    }

    // --- Bars ---------------------------------------------------------------
    // Top: search, the selected wallpaper's name and details, favourite.
    // Bottom: filters, target, shuffle, store. ↑/↓ moves between them and the
    // tiles, ←/→ moves inside a bar, Enter activates.
    component Bar: Item {
        id: bar
        property bool focusedZone: false
        default property alias content: row.data
        readonly property int barH: 34
        readonly property int coreW: row.implicitWidth + 28
        width: coreW
        height: barH
        opacity: view.alpha
        z: 15

        Plate {
            anchors.fill: parent
            fill: Look.surface
            stroke: bar.focusedZone ? "#80ffffff" : "transparent"
        }

        MouseArea { anchors.fill: parent }

        Row {
            id: row
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 0
            spacing: 4
        }
    }

    component Meta: Text {
        color: "#8a8a96"
        font.family: view.controller.fontMono
        font.pixelSize: 10
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    }

    readonly property var selWall: view.controller.selectedWall
    function sizeLabel(bytes) {
        if (!bytes) return ""
        return bytes >= 1048576 ? Math.round(bytes / 1048576) + " MB" : Math.max(1, Math.round(bytes / 1024)) + " KB"
    }

    function focusSearch() {
        focusZone = "top"
        topFocusIdx = 0
        searchInput.forceActiveFocus()
    }

    function leaveSearch(clear) {
        if (clear) view.controller.searchQuery = ""
        focusZone = "banner"
        view.controller.returnFocus()
    }

    Bar {
        id: topBar
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.topY - (1.0 - view.alpha) * 18
        focusedZone: view.focusZone === "top"

        // Search (/)
        Item {
            id: searchBox
            readonly property bool focused: view.focusZone === "top" && view.topFocusIdx === 0
            readonly property bool editing: searchInput.activeFocus
            height: 24
            width: view.width < 960 ? 130 : 196

            Plate {
                anchors.fill: parent
                fill: searchBox.editing ? "#14ffffff" : (searchBox.focused || searchMouse.containsMouse ? "#1fffffff" : "transparent")
                stroke: searchBox.editing ? "#fafafa" : (searchBox.focused ? "#b0ffffff" : "#24ffffff")
            }

            Text {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: "/"
                color: searchBox.focused || searchBox.editing ? "#fafafa" : "#6a6a76"
                font.family: view.controller.fontMono
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            TextInput {
                id: searchInput
                x: 34
                width: parent.width - 52
                anchors.verticalCenter: parent.verticalCenter
                color: "#f4f4f5"
                selectionColor: "#40ffffff"
                font.family: view.controller.fontSans
                font.pixelSize: 12
                clip: true
                text: view.controller.searchQuery
                onTextChanged: if (view.controller.searchQuery !== text) view.controller.searchQuery = text
                onActiveFocusChanged: view.controller.searchFocused = activeFocus

                Text {
                    visible: !searchInput.text
                    text: "Search"
                    color: "#6a6a76"
                    font: searchInput.font
                }

                Keys.onPressed: event => {
                    const k = event.key
                    if (k === Qt.Key_Escape) view.leaveSearch(searchInput.text.length === 0)
                    else if (k === Qt.Key_Down || k === Qt.Key_Return || k === Qt.Key_Enter) view.leaveSearch(false)
                    else if (k === Qt.Key_Tab) { view.controller.returnFocus(); view.topFocusIdx = 1 }
                    else return
                    event.accepted = true
                }
            }

            MouseArea {
                id: searchMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.IBeamCursor
                visible: !searchInput.activeFocus
                onClicked: view.focusSearch()
            }
        }

        Divider {}

        // Selected wallpaper
        Item {
            width: Math.max(120, Math.min(330, view.width - 820))
            height: 24
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: nameText
                width: Math.max(0, parent.width - (metaRow.visible ? metaRow.width + 14 : 4))
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                text: view.selWall ? view.controller.prettyName(view.selWall.name) : ""
                color: "#f4f4f5"
                font.family: view.controller.fontSans
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Row {
                id: metaRow
                visible: view.width >= 1080
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    visible: Boolean(view.selWall && view.selWall.path === view.controller.current)
                    width: 6; height: 6; radius: 3
                    color: "#fafafa"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Meta {
                    text: !view.selWall ? ""
                          : [view.selWall.kind === "interactive" ? "Interactive" : view.selWall.kind === "live" ? (view.selWall.hasAudio ? "Live ♪" : "Live") : view.controller.fileExt(view.selWall.path),
                             view.controller.formatDuration(view.selWall.duration),
                             view.sizeLabel(view.selWall.size)].filter(x => x).join(" · ")
                }
            }
        }

        Divider {}

        TextButton {
            text: view.selWall && view.selWall.favorite ? "★" : "☆"
            width: 40
            fontFamily: view.controller.fontSans
            focused: view.focusZone === "top" && view.topFocusIdx === 1
            onClicked: view.controller.toggleSelectedFavorite()
        }

        Divider {}
        WallpaperSoundBar {
            audio: view.controller.sound
            fontFamily: view.controller.fontSans
        }
        Meta {
            leftPadding: 6
            rightPadding: 4
            text: view.count > 0 ? (view.current + 1) + " / " + view.count : "0"
        }
    }

    Bar {
        id: bottomBarWrap
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.bottomY + (1.0 - view.alpha) * 18
        focusedZone: view.focusZone === "bottom"

        Repeater {
            model: view.controller.filters
            TextButton {
                required property var modelData
                required property int index
                text: modelData.label
                active: view.controller.filter === modelData.key
                focused: view.focusZone === "bottom" && view.barFocusIdx === index
                fontFamily: view.controller.fontSans
                onClicked: { view.focusZone = "banner"; view.controller.setFilter(modelData.key) }
            }
        }

        Divider {}

        TextButton {
            text: view.controller.targetDetail(view.controller.target)
            focused: view.focusZone === "bottom" && view.barFocusIdx === 4
            fontFamily: view.controller.fontSans
            onClicked: view.controller.cycleTarget()
        }

        TextButton {
            text: "Shuffle"
            focused: view.focusZone === "bottom" && view.barFocusIdx === 5
            fontFamily: view.controller.fontSans
            onClicked: { view.focusZone = "banner"; view.controller.pickRandom() }
        }

        TextButton {
            text: "Store"
            focused: view.focusZone === "bottom" && view.barFocusIdx === 6
            fontFamily: view.controller.fontSans
            onClicked: view.controller.openWorkshop()
        }

        TextButton {
            text: "Share"
            enabled: !!view.selWall
            focused: view.focusZone === "bottom" && view.barFocusIdx === 7
            fontFamily: view.controller.fontSans
            onClicked: view.controller.shareSelected()
        }

        Row {
            visible: view.controller.privateMode
            spacing: 6
            leftPadding: 8
            rightPadding: 4
            anchors.verticalCenter: parent.verticalCenter
            Meta { text: "Private"; color: "#e4e4ea" }
        }
    }

    // Scroll position, a hairline under the bottom bar
    Item {
        visible: view.count > 1
        anchors.horizontalCenter: bottomBarWrap.horizontalCenter
        anchors.top: bottomBarWrap.bottom
        anchors.topMargin: 10
        width: bottomBarWrap.coreW - 20
        height: 1
        opacity: view.alpha
        Rectangle { anchors.fill: parent; color: "#1affffff" }
        Rectangle {
            width: 18; height: 1
            x: (parent.width - width) * view.position
            color: "#fafafa"
        }
    }
}
