// The settings of sencium on one panel
//
// Tab or a click changes the page, Up / Down the row, Left / Right the choice.
// Enter picks a theme or opens the row.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."
import "../common"

FocusScope {
    id: panel
    property int panelWidth: 820
    property var shell
    implicitHeight: 540

    readonly property var pages: [["look", "Look"], ["themes", "Themes"], ["music", "Music"], ["updates", "Updates"], ["system", "System"], ["shortcuts", "Shortcuts"], ["experimental", "Experimental"]]
    readonly property int pageIndex: Math.max(0, pages.findIndex(p => p[0] === shell.page))
    property int row: 0
    function rows() { return page.item ? Array.from(page.item.children).filter(c => c.isRow && c.visible) : [] }
    function select(item) { row = rows().indexOf(item) }
    readonly property var at: { page.item?.children.length; return rows()[row] ?? null }
    function move(step) {
        const n = rows().length
        if (!n) return
        // Inside a grid the arrows first go through its lines
        if (!at?.stepLine?.(step)) row = Math.max(0, Math.min(n - 1, row + step))
        const top = at.y + (at.focusTop ?? 0), tall = at.focusTall ?? at.height, last = Math.max(0, flick.contentHeight - flick.height)
        if (top < flick.contentY + 40) flick.contentY = Math.max(0, top - 40)
        else if (top + tall > flick.contentY + flick.height - 20) flick.contentY = Math.min(last, top + tall - flick.height + 20)
    }
    function turn(step) { shell.page = pages[(pageIndex + step + pages.length) % pages.length][0] }
    function run(command) { shell.close(); Quickshell.execDetached(command) }

    Keys.onPressed: event => {
        const k = event.key
        if (k === Qt.Key_Tab || k === Qt.Key_PageDown) turn(1)
        else if (k === Qt.Key_Backtab || k === Qt.Key_PageUp) turn(-1)
        else if (k === Qt.Key_Down) move(1)
        else if (k === Qt.Key_Up) move(-1)
        else if (k === Qt.Key_Left) at?.step(-1)
        else if (k === Qt.Key_Right) at?.step(1)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) at?.activate()
        else return
        event.accepted = true
    }

    // ── Rows ──────────────────────────────────────────────────────────
    component Line: Item {
        id: line
        readonly property bool isRow: true
        readonly property bool chosen: panel.at === line
        property string text
        function step(by) {}
        function activate() {}
        width: parent?.width ?? 0
        height: 32
        Plate { anchors.fill: parent; fill: line.chosen ? Theme.inset : "transparent" }
        MouseArea { anchors.fill: parent; onPressed: panel.select(line) }
        Label { x: 10; height: 32; text: line.text }
    }
    // One of a few values; many become a value with arrows
    component Choice: Line {
        id: choice
        property string value
        property var options            // [[value, label], …]
        signal picked(string value)
        readonly property bool many: options.length > 6
        readonly property int index: Math.max(0, options.findIndex(o => o[0] === value))
        function step(by) {
            const n = options.length, to = many ? (index + by + n) % n : Math.max(0, Math.min(n - 1, index + by))
            if (to !== index) picked(options[to][0])
        }
        Row {
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            spacing: 2
            Repeater {
                model: choice.many ? [] : choice.options
                TextButton {
                    required property var modelData
                    text: modelData[1]
                    fontFamily: Theme.sans
                    active: choice.value === modelData[0]
                    onClicked: { panel.select(choice); choice.picked(modelData[0]) }
                }
            }
            IconBtn { visible: choice.many; glyph: "left"; label: "Previous"; onClicked: { panel.select(choice); choice.step(-1) } }
            Label { visible: choice.many; width: 130; height: 24; horizontalAlignment: Text.AlignHCenter; text: choice.options[choice.index][1] }
            IconBtn { visible: choice.many; glyph: "right"; label: "Next"; onClicked: { panel.select(choice); choice.step(1) } }
        }
    }
    // Something to open
    component Open: Line {
        id: open
        property string hint
        signal clicked()
        function activate() { clicked() }
        Label { anchors { right: parent.right; rightMargin: 10 } height: 32; text: open.hint; color: Theme.subtle }
        Plate { z: -1; anchors.fill: parent; fill: mouse.containsMouse ? Theme.hover : "transparent" }
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: open.clicked() }
    }
    // Named cards; the keyboard moves a frame, Enter picks
    component Pick: Line {
        id: pick
        property var items
        property string value
        property int cursor: Math.max(0, items.findIndex(i => i.id === value))
        signal picked(string id)
        function step(by) { cursor = Math.max(0, Math.min(items.length - 1, cursor + by)) }
        function activate() { if (items[cursor]) picked(items[cursor].id) }
        height: 32 + flow.height + 8
        Flow {
            id: flow
            x: 10; y: 32
            width: parent.width - 20
            spacing: 4
            Repeater {
                model: pick.items
                Item {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData.id === pick.value
                    width: Math.floor((flow.width - 12) / 4); height: 28
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name
                    Plate {
                        anchors.fill: parent
                        fill: card.on ? Theme.light : cardMouse.containsMouse ? Theme.active : Theme.hover
                        stroke: pick.chosen && pick.cursor === card.index && !card.on ? Theme.muted : "transparent"
                    }
                    Row {
                        id: swatches
                        x: 9; anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: pick.text === "Desktop theme" && card.modelData.colors ? ["bg", "surface", "accent"].map(k => card.modelData.colors[k]).filter(c => c) : []
                            Rectangle { required property string modelData; width: 9; height: 9; radius: Look.radius(5); color: modelData; border { width: 1; color: card.on ? "#40000000" : "#40ffffff" } }
                        }
                    }
                    Label {
                        anchors { left: swatches.right; leftMargin: swatches.width ? 7 : 0; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: card.modelData.name
                        color: card.on ? Theme.surface : Theme.ink
                        font.weight: card.on ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { panel.select(pick); pick.cursor = card.index; pick.picked(card.modelData.id) }
                    }
                }
            }
        }
    }
    // Wallpapers as pictures; a click or Enter sets one
    component Walls: Line {
        id: walls
        readonly property int columns: 4
        readonly property real cardW: Math.floor((width - 20 - 3 * 6) / columns)
        readonly property real cardH: Math.round(cardW * 9 / 16)
        property int cursor: 0
        readonly property real focusTop: 32 + Math.floor(cursor / columns) * (cardH + 6)
        readonly property real focusTall: cardH
        function step(by) { cursor = Math.max(0, Math.min(Wallpapers.walls.length - 1, cursor + by)) }
        function stepLine(by) {
            const to = cursor + by * columns
            if (to < 0 || to >= Wallpapers.walls.length) return false
            cursor = to
            return true
        }
        function activate() { if (Wallpapers.walls[cursor]) Wallpapers.set(Wallpapers.walls[cursor].path) }
        text: "Wallpaper"
        height: 32 + grid.height + 10
        Label {
            anchors { right: parent.right; rightMargin: 10 }
            height: 32
            text: Wallpapers.busy ? "Setting…" : Wallpapers.problem
            color: Wallpapers.busy ? Theme.subtle : Theme.bad
        }
        Grid {
            id: grid
            x: 10; y: 32
            columns: walls.columns
            spacing: 6
            Repeater {
                model: Wallpapers.walls
                Item {
                    id: wall
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData.path === Wallpapers.current
                    width: walls.cardW; height: walls.cardH
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: Look.radius(6)
                        color: Theme.hover
                        Image { anchors.fill: parent; source: wall.modelData.thumb ? "file://" + wall.modelData.thumb : ""; sourceSize.width: 360; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    }
                    // Marks the wallpaper in use, and what the pointer or the keyboard is on
                    Rectangle {
                        anchors.fill: parent
                        radius: Look.radius(6)
                        color: "transparent"
                        visible: wall.on || wallMouse.containsMouse || (walls.chosen && walls.cursor === wall.index)
                        border { width: 2; color: wall.on ? Theme.light : "#80ffffff" }
                    }
                    MouseArea {
                        id: wallMouse
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { panel.select(walls); walls.cursor = wall.index; Wallpapers.set(wall.modelData.path) }
                    }
                }
            }
        }
    }
    component Note: Label { x: 10; width: parent.width - 20; topPadding: 10; bottomPadding: 4; color: Theme.subtle; wrapMode: Text.Wrap }

    // ── Pages ─────────────────────────────────────────────────────────
    Component {
        id: look
        Column {
            Component.onCompleted: Wallpapers.load()
            Choice { text: "Corners"; value: Look.corners; options: [["round", "Round"], ["square", "Square"], ["cut", "Cut"]]; onPicked: v => Look.corners = v }
            Choice { text: "Bar size"; value: Look.size; options: [["small", "Small"], ["normal", "Normal"], ["large", "Large"]]; onPicked: v => Look.size = v }
            Choice {
                text: "Use wallpapers for"; value: Wallpapers.target
                options: [["desktop", "Desktop"], ["lock", "Login and lock screen"], ["both", "Both"]]
                onPicked: v => Wallpapers.setTarget(v)
            }
            Walls {}
            Open { text: "Large wallpaper switcher"; hint: Shortcuts.keysOf(Shortcuts.own.find(k => k.file === "sencium-wallpaper-switcher")); onClicked: panel.run([Shortcuts.bin + "sencium-switcher", "wallpaper"]) }
            Open { text: "Get wallpapers from the Workshop"; onClicked: panel.run([Shortcuts.bin + "sencium-switcher", "workshop"]) }
        }
    }
    Component {
        id: themes
        Column {
            Component.onCompleted: Themes.load()
            Repeater {
                model: Themes.groups
                Pick {
                    required property var modelData
                    text: modelData.title
                    items: modelData.items
                    value: modelData.value
                    onPicked: id => Themes.set(modelData.kind, id)
                }
            }
            Open { text: "Themes with previews"; hint: Shortcuts.keysOf(Shortcuts.own.find(k => k.file === "sencium-theme-switcher")); onClicked: panel.run([Shortcuts.bin + "sencium-switcher", "theme"]) }
        }
    }
    Component {
        id: music
        Column {
            Repeater {
                model: Music.rows
                Choice {
                    required property var modelData
                    text: modelData.label; options: modelData.opts
                    value: Music.cfg[modelData.key]
                    onPicked: v => Music.set(modelData.key, v)
                }
            }
            Line {
                text: "Lyrics timing"
                function step(by) { Music.shift(-by) }
                function activate() { Music.shift(0) }
                Row {
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Label {
                        readonly property real offset: Number(Music.cfg.offset || 0)
                        height: 24; rightPadding: 10; color: Theme.muted
                        text: offset ? Math.abs(offset).toFixed(1) + (offset > 0 ? " s earlier" : " s later") : "In time"
                    }
                    TextButton { fontFamily: Theme.sans; text: "Earlier"; onClicked: Music.shift(1) }
                    TextButton { fontFamily: Theme.sans; text: "Reset"; onClicked: Music.shift(0) }
                    TextButton { fontFamily: Theme.sans; text: "Later"; onClicked: Music.shift(-1) }
                }
            }
            Note { text: "Show lyrics and the visualizer for" }
            Repeater {
                model: Music.players
                Choice {
                    required property var modelData
                    text: modelData.label; options: modelData.opts
                    value: Music.cfg[modelData.key]
                    onPicked: v => Music.set(modelData.key, v)
                }
            }
        }
    }
    Component {
        id: experimental
        Column {
            Component.onCompleted: Music.look()
            Choice {
                text: "Exact lyrics and remixes"
                value: Music.cfg.align
                options: [["on", "On"], ["off", "Off"]]
                onPicked: v => Music.set("align", v)
            }
            Choice {
                visible: Music.canLearn && Music.cfg.align === "on"
                text: "Learn during games"
                value: Music.cfg.alignGames
                options: [["on", "On"], ["off", "Off"]]
                onPicked: v => Music.set("alignGames", v)
            }
            Note { text: Music.canLearn
                ? "Listens to a new song once and works out afterwards when each word is sung, on this computer. Waits while little memory is free."
                : "Uses the songs learned on your other computers. To learn new ones here, run ./install.sh --lyrics-align (2 GB, for fast computers)." }
        }
    }
    Component {
        id: updates
        Column {
            Open {
                text: Updates.running ? `Updating, ${Updates.state.percent}%` : Updates.checking ? "Checking for updates…" : Updates.count === 1 ? "1 update" : Updates.count ? `${Updates.count} updates` : "Everything is up to date"
                hint: Updates.running || (Updates.count && panel.shell.hasBar) ? "Show" : "Check now"
                onClicked: hint === "Show" && panel.shell.hasBar ? panel.shell.toggle("update") : Updates.check()
            }
            Choice {
                text: "Restart when finished, if needed"
                value: Updates.restartAfter ? "on" : "off"
                options: [["on", "On"], ["off", "Off"]]
                onPicked: v => Updates.restartAfter = v === "on"
            }
        }
    }
    Component {
        id: system
        Column {
            Choice {
                visible: panel.shell.hasBar     // the inhibitor belongs to the shell
                text: "Lock and sleep automatically"
                value: Quick.awake ? "off" : "on"
                options: [["on", "On"], ["off", "Off until restart"]]
                onPicked: v => Quick.awake = v === "off"
            }
            Repeater {
                model: [["Displays", "kcm_kscreen"], ["Sound", "kcm_pulseaudio"], ["Network", "kcm_networkmanagement"], ["Bluetooth", "kcm_bluetooth"], ["Energy", "kcm_powerdevilprofilesconfig"],
                        ["Keyboard", "kcm_keyboard"], ["Mouse", "kcm_mouse"], ["Notifications", "kcm_notifications"], ["Default apps", "kcm_componentchooser"], ["All system settings", ""]]
                Open {
                    required property var modelData
                    text: modelData[0]
                    onClicked: panel.run(modelData[1] ? ["systemsettings", modelData[1]] : ["systemsettings"])
                }
            }
        }
    }
    Component {
        id: shortcuts
        Column {
            Repeater {
                model: Shortcuts.own.concat(Shortcuts.fixed)
                Line {
                    id: key
                    required property var modelData
                    height: 28
                    text: modelData.name
                    Label { anchors { right: parent.right; rightMargin: 10 } height: 32; color: Theme.muted; text: key.modelData.keys.split("\t").join("   ") || "None" }
                }
            }
            Note { text: "Free with Meta+Shift:  " + Shortcuts.free }
            Open { text: "Change shortcuts"; onClicked: panel.run(["systemsettings", "kcm_keys"]) }
        }
    }

    // ── Layout ────────────────────────────────────────────────────────
    Column {
        id: nav
        x: 8; y: 8
        width: 148
        spacing: 1
        Label { x: 10; height: 32; text: "Settings"; font.pixelSize: 14; font.weight: Font.DemiBold }
        Repeater {
            model: panel.pages
            Row1 {
                required property var modelData
                width: nav.width
                text: modelData[1]
                selected: panel.shell.page === modelData[0]
                onClicked: panel.shell.page = modelData[0]
            }
        }
    }
    Rectangle { x: 164; y: 12; width: 1; height: parent.height - 24; color: Theme.line }
    Flickable {
        id: flick
        x: 173; y: 8
        width: parent.width - x - 10
        height: parent.height - 16
        contentHeight: page.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Loader {
            id: page
            width: flick.width
            sourceComponent: ({ look, themes, music, updates, system, shortcuts, experimental })[panel.pages[panel.pageIndex][0]]
            onSourceComponentChanged: { panel.row = 0; flick.contentY = 0 }
        }
    }
    Rectangle {
        visible: flick.contentHeight > flick.height
        x: parent.width - 7; width: 3; radius: 1.5
        height: Math.max(30, flick.height * flick.visibleArea.heightRatio)
        y: flick.y + flick.height * flick.visibleArea.yPosition
        color: Theme.control
    }
}
