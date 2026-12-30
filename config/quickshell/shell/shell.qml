// sencium shell: a bar and its panels, arranged like in KDE
//
// What belongs to a place on the bar opens above it: launcher (Meta), update,
// sound, network, Bluetooth, quick, calendar, toast and menu. What only a shortcut opens comes from the top
// edge: settings (Meta+Shift+D) and the password prompt.
//
// Corners and bar size: common/Look.qml, set in the settings.
//
// Start, stop, switch back to the Plasma panel: bin/sencium-shell
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import org.kde.plasma.private.clipboard as Clipboard
import org.kde.taskmanager as TaskManager
import "common"
import "panels"

ShellRoot {
    id: root

    // Quickshell 0.3.2 crashes when it moves open windows into a reloaded
    // config. After editing: systemctl --user restart sencium-shell
    settings.watchFiles: false

    property string panel: ""             // the panel the user opened
    property string page: "look"          // of the settings
    readonly property bool hasBar: true
    property bool updateToast: false
    property var menuTarget: ({})
    property real menuX: 0
    readonly property date now: clock.date
    readonly property alias tasks: tasks
    readonly property alias clipboard: history
    readonly property var pins: store.pins
    readonly property string shown: panel || (Notifications.popups.length || updateToast ? "toast" : "")

    function toggle(name) { panel = panel === name ? "" : name; updateToast = false }
    function close() { panel = "" }
    function openSettings(name) {
        const other = name && name !== page
        if (other) page = name
        if (!other || panel !== "settings") toggle("settings")
    }

    PrimaryScreen { id: primary }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Clipboard.HistoryModel { id: history }

    // ── Windows ───────────────────────────────────────────────────────
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/sencium/shell.json"
        blockLoading: true
        printErrors: false
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: store
            property var pins: ["applications:systemsettings.desktop", "applications:org.kde.konsole.desktop", "preferred://filemanager", "applications:dev.zed.Zed.desktop", "applications:bitwarden.desktop", "applications:steam.desktop", "applications:discord.desktop", "applications:helium.desktop", "applications:spotify.desktop"]
        }
    }
    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }
    TaskManager.TasksModel {
        id: tasks
        launcherList: store.pins
        virtualDesktop: desktops.currentDesktop
        activity: activities.currentActivity
        filterByVirtualDesktop: true
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupApplications
        groupingWindowTasksThreshold: -1
        sortMode: TaskManager.TasksModel.SortManual
        launchInPlace: true
        separateLaunchers: true
        hideActivatedLaunchers: true
    }
    function pin(url, on) {
        const list = store.pins.filter(p => p !== url)
        store.pins = on ? list.concat([url]) : list
    }
    function windowsOf(row) {
        const R = TaskManager.AbstractTasksModel, parent = tasks.makeModelIndex(row), n = tasks.rowCount(parent)
        const info = i => ({ index: i, title: tasks.data(i, Qt.DisplayRole) || "", active: !!tasks.data(i, R.IsActive), used: tasks.data(i, R.LastActivated), pid: tasks.data(i, R.AppPid) || 0 })
        if (n > 0) return Array.from({ length: n }, (_, i) => info(tasks.makeModelIndex(row, i)))
        return tasks.data(parent, R.IsLauncher) ? [] : [info(parent)]
    }
    // For apps that no longer react: ends their processes at once, unsaved work is lost
    function pidsOf(windows) { return [...new Set((windows || []).map(w => w.pid))].filter(pid => pid > 1 && pid !== Quickshell.processId) }
    function forceQuit(windows) {
        const pids = pidsOf(windows)
        if (pids.length) Quickshell.execDetached(["kill", "-KILL", ...pids.map(String)])
    }
    // A click on a group goes round its windows
    function cycle(row) {
        const list = windowsOf(row), at = list.findIndex(w => w.active)
        const next = at >= 0 ? list[(at + 1) % list.length] : list.reduce((a, b) => b.used > a.used ? b : a)
        tasks.requestActivate(next.index)
    }
    // For keys outside the bar (Stream Deck): like a click on the app in the
    // taskbar, on every desktop. False when the app has no window.
    TaskManager.TasksModel { id: allWindows; groupMode: TaskManager.TasksModel.GroupDisabled }
    function raiseApp(app) {
        const R = TaskManager.AbstractTasksModel, wanted = app.toLowerCase(), found = []
        for (let i = 0; i < allWindows.count; i++) {
            const at = allWindows.makeModelIndex(i)
            const names = [allWindows.data(at, R.AppId), allWindows.data(at, R.LauncherUrlWithoutIcon)]
                .map(name => String(name || "").replace(/^applications:/, "").replace(/\.desktop$/, "").toLowerCase())
            if (allWindows.data(at, R.IsWindow) && names.includes(wanted))
                found.push({ index: at, active: !!allWindows.data(at, R.IsActive), used: allWindows.data(at, R.LastActivated) })
        }
        if (!found.length) return false
        const at = found.findIndex(w => w.active)
        if (at >= 0 && found.length === 1) allWindows.requestToggleMinimized(found[0].index)
        else allWindows.requestActivate((at >= 0 ? found[(at + 1) % found.length] : found.reduce((a, b) => b.used > a.used ? b : a)).index)
        return true
    }
    function openMenu(target, item) {
        const same = panel === "menu" && menuTarget.owner === target.owner
        menuX = item.mapToItem(null, item.width / 2, 0).x
        panel = ""
        menuTarget = target
        if (!same) panel = "menu"
    }
    function taskMenu(row, item) {
        const at = tasks.makeModelIndex(row), url = String(tasks.data(at, TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon) || "")
        openMenu({ owner: item, task: at, windows: windowsOf(row), url: url, pinned: tasks.launcherPosition(url) >= 0 }, item)
    }
    function trayMenu(entry, item) { openMenu({ owner: item, tray: entry }, item) }

    // ── Updates and passwords ─────────────────────────────────────────
    Connections {
        target: Updates
        function onFound() { if (!Notifications.quiet) { root.updateToast = true; toastTimer.restart() } }
        function onFinished() {
            // The countdown must be seen, so it opens by itself
            if (Updates.countdown > 0) root.panel = "update"
            else if (root.panel !== "update") root.updateToast = true
        }
    }
    Timer { id: toastTimer; interval: 8000; onTriggered: root.updateToast = false }

    // A second agent would steal the prompts of the running session
    readonly property bool testing: Quickshell.env("SENCIUM_SHELL_TEST") === "1"
    Loader {
        id: agent
        active: !root.testing
        sourceComponent: PolkitAgent {}
    }
    readonly property var authFlow: agent.item?.isActive ? agent.item.flow : null
    LazyLoader {
        active: root.authFlow !== null
        AuthWindow { screen: primary.screen; flow: root.authFlow }
    }

    // ── Reserved edge: maximised windows end at the bar ───────────────
    PanelWindow {
        screen: primary.screen
        visible: primary.screen !== null
        anchors { bottom: true; left: true; right: true }
        implicitHeight: Theme.bar
        exclusiveZone: Theme.bar
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "sencium-edge"
    }

    // ── Bar and panels ────────────────────────────────────────────────
    PanelWindow {
        id: win
        screen: primary.screen
        visible: primary.screen !== null
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // An open panel also shows above a full-screen window
        WlrLayershell.layer: root.panel ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.namespace: "sencium-shell"
        WlrLayershell.keyboardFocus: root.panel ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // While a panel is open the whole screen listens, so a click beside it closes it
        mask: Region {
            item: root.panel ? backdrop : barArea
            Region { item: slot }
            Region { item: previews.open ? previews : null }
        }

        readonly property bool hanging: loader.name === "settings"
        property real p: 0
        // Panels keep the same distance to the bar and to the screen edges
        readonly property var spot: {
            const gap = Theme.gap, name = loader.name
            const w = loader.item?.panelWidth ?? 0, h = Math.min(loader.item?.implicitHeight ?? 0, height - Theme.bar - 2 * gap)
            const right = width - w - gap, middle = (name === "menu" ? root.menuX : width / 2) - w / 2
            const x = name === "launcher" ? gap : name === "menu" || hanging ? Math.max(gap, Math.min(right, middle)) : right
            return { x: Math.round(x), y: hanging ? gap : height - Theme.bar - gap - h, w: w, h: h }
        }

        MouseArea { id: backdrop; anchors.fill: parent; enabled: root.panel !== ""; acceptedButtons: Qt.AllButtons; onPressed: root.close() }

        Item {
            id: barArea
            y: win.height - Theme.bar
            width: win.width; height: Theme.bar
            Rectangle { anchors.fill: parent; color: Theme.surface }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => mouse.button === Qt.RightButton ? root.openSettings("") : root.close()
            }
            Bar { anchors.fill: parent; shell: root; previews: previews }
        }
        TaskPreviews {
            id: previews
            shell: root
            y: win.height - Theme.bar - Theme.gap - height
        }

        Item {
            id: slot
            readonly property var spot: win.spot
            x: spot.x
            // Fades in with a short move away from its edge
            y: spot.y + (win.hanging ? -1 : 1) * Math.round((1 - win.p) * 12)
            width: spot.w
            height: spot.h
            opacity: win.p
            visible: loader.item !== null
            Popup { anchors.fill: parent }
            MouseArea { anchors.fill: parent }
            FocusScope {
                focus: true
                width: parent.width
                height: parent.height
                Keys.onEscapePressed: root.close()
                Loader {
                    id: loader
                    readonly property var panels: ({ launcher: launcher, clipboard: clipboardPanel, update: update, quick: quick, network: network, bluetooth: bluetooth, sound: sound, calendar: calendar, toast: toast, menu: menu, settings: settings })
                    property string name: ""
                    focus: true
                    anchors.fill: parent
                    sourceComponent: panels[name] ?? null
                }
            }
        }
        Component { id: launcher; LauncherPanel { focus: true; shell: root } }
        Component { id: clipboardPanel; ClipboardPanel { focus: true; shell: root } }
        Component { id: update; UpdatePanel { focus: true; shell: root } }
        Component { id: quick; QuickPanel { shell: root } }
        Component { id: network; ConnectionsPanel { shell: root; focus: true } }
        Component { id: bluetooth; ConnectionsPanel { shell: root; focus: true; bluetooth: true } }
        Component { id: sound; SoundPanel { shell: root } }
        Component { id: calendar; CalendarPanel { shell: root } }
        Component { id: toast; ToastPanel { shell: root } }
        Component { id: menu; MenuPanel { shell: root } }
        Component { id: settings; SettingsPanel { focus: true; shell: root } }

        Connections {
            target: root
            function onShownChanged() {
                if (root.shown) {
                    closing.stop()
                    loader.name = ""
                    loader.name = root.shown
                    opening.restart()
                } else closing.restart()
            }
        }
        NumberAnimation { id: opening; target: win; property: "p"; from: 0; to: 1; duration: Theme.open; easing.type: Easing.OutCubic }
        SequentialAnimation {
            id: closing
            NumberAnimation { target: win; property: "p"; to: 0; duration: 80; easing.type: Easing.InQuad }
            ScriptAction { script: loader.name = "" }
        }
    }

    IdleInhibitor { window: win; enabled: Quick.awake }

    IpcHandler {
        target: "shell"
        function toggle(name: string): void { root.toggle(name) }
        function settings(page: string): void { root.openSettings(page) }
        function close(): void { root.close() }
        function raise(app: string): bool { return root.raiseApp(app) }
        function awake(on: bool): void { Quick.awake = on }
        function check(): void { Updates.check() }
        function status(): string {
            return JSON.stringify({ panel: root.shown, tasks: tasks.count, clipboard: history.count, favorites: Apps.favorites.count, updates: Updates.count, phase: Updates.phase, awake: Quick.awake,
                                    polkit: agent.item?.isRegistered ?? false, asking: root.authFlow !== null, tray: SystemTray.items.values.length, screen: primary.screen?.name ?? "", height: win.spot.h })
        }
    }
}
