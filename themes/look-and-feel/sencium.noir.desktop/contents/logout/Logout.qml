// Sencium Noir: logout / power screen.
//
// A ribbon with one slice per action, on the
// monitor in use. When Plasma asks for one specific action it shows only that
// one with Cancel and counts down.
//
// Keys:  ←/→ or A/D  select     Enter/Space  run     Esc  cancel
//        S sleep  H hibernate  R restart  P shut down  L log out
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window

import org.kde.plasma.private.sessions

import "session.js" as Session

Item {
    id: root

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    readonly property var fontList: Qt.fontFamilies()
    readonly property string fontSans: fontList.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (fontList.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")

    readonly property bool showAllOptions: sdtype === ShutdownType.ShutdownTypeDefault

    // --- Actions -----------------------------------------------------------
    readonly property var glyphs: ({
        sleep: [
            "    ###    ",
            "  ###      ",
            " ###       ",
            " ##        ",
            "###        ",
            "###        ",
            "###       #",
            " ###     ##",
            " ######### ",
            "  #######  ",
            "    ###    "],
        hibernate: [
            "     #     ",
            "   # # #   ",
            " #  ###  # ",
            "  #  #  #  ",
            " ### # ### ",
            "    ###    ",
            " ### # ### ",
            "  #  #  #  ",
            " #  ###  # ",
            "   # # #   ",
            "     #     "],
        restart: [
            "   ####   #",
            "  #    #  #",
            " #      # #",
            "#        ##",
            "#     #####",
            "#          ",
            "#          ",
            "#         #",
            " #       # ",
            "  #     #  ",
            "   #####   "],
        halt: [
            "     #     ",
            "     #     ",
            "  #  #  #  ",
            " #   #   # ",
            "#    #    #",
            "#    #    #",
            "#         #",
            "#         #",
            " #       # ",
            "  #     #  ",
            "   #####   "],
        logout: [
            "#####      ",
            "#          ",
            "#       #  ",
            "#        # ",
            "#         #",
            "#   #######",
            "#         #",
            "#        # ",
            "#       #  ",
            "#          ",
            "#####      "],
        cancel: [
            "           ",
            " #       # ",
            "  #     #  ",
            "   #   #   ",
            "    # #    ",
            "     #     ",
            "    # #    ",
            "   #   #   ",
            "  #     #  ",
            " #       # ",
            "           "]
    })

    readonly property var actions: {
        const list = []
        if (showAllOptions) {
            if (spdMethods.SuspendState) list.push({ id: "sleep", label: "Sleep", key: Qt.Key_S })
            if (spdMethods.HibernateState) list.push({ id: "hibernate", label: "Hibernate", key: Qt.Key_H })
        }
        if (maysd && (showAllOptions || sdtype === ShutdownType.ShutdownTypeReboot))
            list.push({ id: "restart", label: "Restart", key: Qt.Key_R })
        if (maysd && (showAllOptions || sdtype === ShutdownType.ShutdownTypeHalt))
            list.push({ id: "halt", label: "Shut Down", key: Qt.Key_P })
        if (canLogout && (showAllOptions || sdtype === ShutdownType.ShutdownTypeNone))
            list.push({ id: "logout", label: "Log Out", key: Qt.Key_L })
        if (!showAllOptions)
            list.push({ id: "cancel", label: "Cancel", key: Qt.Key_C })
        return list
    }

    function run(id) {
        // A specific request (Discover's "restart and update") installs pending
        // updates; picking from the full menu never does.
        const update = softwareUpdatePending && !showAllOptions
        if (id === "sleep") suspendRequested(2)
        else if (id === "hibernate") suspendRequested(4)
        else if (id === "restart") update ? rebootUpdateRequested() : rebootRequested()
        else if (id === "halt") update ? haltUpdateRequested() : haltRequested()
        else if (id === "logout") logoutRequested()
        else cancelRequested()
    }

    // --- Shared between monitors --------------------------------------------
    Component {
        id: stateComponent
        QtObject {
            property Item host: null
            property int selected: 0
            property int remaining: 30
        }
    }

    property QtObject session: null
    readonly property bool isHost: session !== null && session.host === root
    readonly property int selected: session ? session.selected : 0

    function select(idx) {
        if (session && actions.length) session.selected = (idx + actions.length) % actions.length
    }

    Component.onCompleted: {
        if (!Session.state) {
            Session.state = stateComponent.createObject(null)
            Session.state.selected = Math.max(0, actions.findIndex(a => a.id === "halt"))
        }
        session = Session.state
        if (!session.host) session.host = root
        forceActiveFocus()
    }
    Component.onDestruction: if (session && session.host === root) session.host = null

    // The ribbon follows the pointer to another monitor
    HoverHandler {
        onHoveredChanged: {
            if (!hovered || !root.session) return
            root.session.host = root
            if (root.Window.window) root.Window.window.requestActivate()
        }
    }

    Timer {
        running: root.isHost && !root.showAllOptions
        repeat: true
        interval: 1000
        onTriggered: {
            root.session.remaining--
            if (root.session.remaining <= 0) {
                stop()
                root.run(root.actions[0].id)
            }
        }
    }

    // --- Keyboard ------------------------------------------------------------
    focus: true
    Keys.onPressed: event => {
        const k = event.key
        if (k === Qt.Key_Escape) root.cancelRequested()
        else if (k === Qt.Key_Left || k === Qt.Key_A || k === Qt.Key_Backtab) root.select(root.selected - 1)
        else if (k === Qt.Key_Right || k === Qt.Key_D || k === Qt.Key_Tab) root.select(root.selected + 1)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            if (!event.isAutoRepeat && root.actions.length) root.run(root.actions[root.selected].id)
        } else {
            const hit = root.actions.find(a => a.key === k)
            if (!hit || event.isAutoRepeat) return
            root.run(hit.id)
        }
        event.accepted = true
    }

    // --- View ------------------------------------------------------------------
    property real intro: 0
    NumberAnimation on intro { from: 0; to: 1; duration: 260; easing.type: Easing.OutQuint }

    Rectangle {
        anchors.fill: parent
        color: "#c4050508"
        opacity: root.intro
        MouseArea { anchors.fill: parent; onClicked: root.cancelRequested() }
    }

    Row {
        id: ribbon
        readonly property int sliceH: Math.max(200, Math.min(280, Math.round(root.height * 0.25)))

        visible: root.isHost
        opacity: root.intro
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - sliceH) / 2 + (1 - root.intro) * 14)
        spacing: 10

        Repeater {
            model: root.actions

            Item {
                id: slice
                required property var modelData
                required property int index
                readonly property bool sel: index === root.selected

                width: sel ? 212 : 120
                height: ribbon.sliceH
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } }

                Rectangle {
                    anchors.fill: parent
                    color: slice.sel ? "#f0121217" : "#d808080c"
                    border.color: slice.sel ? "#ffffff" : "#34ffffff"
                    border.width: slice.sel ? 2 : 1
                }

                DotGlyph {
                    id: icon
                    x: (slice.width - width) / 2
                    y: Math.round(slice.height * 0.42 - height / 2)
                    rows: root.glyphs[slice.modelData.id]
                    color: slice.sel ? "#ffffff" : "#8a8a96"
                }

                Text {
                    x: (slice.width - width) / 2
                    y: slice.height - height - 30
                    text: slice.modelData.label
                    color: slice.sel ? "#ffffff" : "#8a8a96"
                    font.family: root.fontSans
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }

                MouseArea {
                    width: parent.width
                    height: parent.height
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: root.select(slice.index)
                    onClicked: root.run(slice.modelData.id)
                }
            }
        }
    }

    // Only when there is something to say: countdown, other users, boot target
    SessionsModel {
        id: otherSessions
        includeUnusedSessions: false
        includeOwnSession: false
    }

    Column {
        visible: root.isHost
        opacity: root.intro
        anchors.horizontalCenter: parent.horizontalCenter
        y: ribbon.y + ribbon.sliceH + 28
        spacing: 8

        component Note: Text {
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#b8b8c4"
            textFormat: Text.PlainText
            font.family: root.fontSans
            font.pixelSize: 14
        }

        Note {
            visible: !root.showAllOptions
            readonly property string verb: sdtype === ShutdownType.ShutdownTypeReboot ? "Restarting"
                                           : sdtype === ShutdownType.ShutdownTypeHalt ? "Shutting down" : "Logging out"
            text: (softwareUpdatePending && sdtype !== ShutdownType.ShutdownTypeNone ? "Installing updates and " + verb.toLowerCase() : verb)
                  + " in " + (root.session ? root.session.remaining : 30)
        }
        Note {
            visible: otherSessions.count > 0 && (root.showAllOptions || sdtype !== ShutdownType.ShutdownTypeNone)
            text: otherSessions.count === 1 ? "Another user is still logged in" : otherSessions.count + " other users are still logged in"
        }
        Note {
            visible: rebootToFirmwareSetup
            text: "Restart opens the firmware setup"
        }
        Note {
            visible: rebootToBootLoaderMenu
            text: "Restart opens the boot menu"
        }
        Note {
            visible: rebootToBootLoaderEntry !== ""
            text: "Restart boots " + rebootToBootLoaderEntry
        }
    }
}
