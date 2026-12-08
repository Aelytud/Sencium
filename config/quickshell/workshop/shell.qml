// sencium — Wallpaper Workshop
//
// Browse Wallpaper Engine's Steam Workshop for video wallpapers and download
// them into wallpapers/Dynamic (or Private). All Steam work happens in
// bin/sencium-workshop; this file is only the window.
//
// Start: sencium-workshop ui   (or B in the wallpaper switcher)
//
// Keys:  arrows / WASD   move          Enter   download, or apply if installed
//        Tab             Browse ↔ Installed       /   search
//        F               filters       Esc     close panel / quit
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-workshop"
    readonly property string wallpaperBin: Quickshell.shellDir + "/../../../bin/sencium-wallpaper"
    readonly property string switcherBin: Quickshell.shellDir + "/../../../bin/sencium-switcher"
    readonly property string themeFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                        + "/sencium/theme.json"

    // --- Look --------------------------------------------------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0 ? "Geist" : "Sans"
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font" : "Monospace"

    // Follows the theme switcher (bin/sencium-theme writes theme.json).
    property color tBg: "#0a0a0e"
    property color tSurface: "#16161c"
    property color tAccent: "#fafafa"
    property color tFg: "#f5f5f7"
    property bool tLight: false
    readonly property color tLine: tLight ? "#22000000" : "#22ffffff"
    readonly property color tMuted: tLight ? "#5a5a68" : "#8e8e9c"
    readonly property color tOnAccent: (0.299 * tAccent.r + 0.587 * tAccent.g + 0.114 * tAccent.b) > 0.55
                                       ? "#09090b" : "#ffffff"

    FileView {
        path: root.themeFile
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.bg) root.tBg = d.bg
                if (d.surface) root.tSurface = d.surface
                if (d.accent) root.tAccent = d.accent
                if (d.fg) root.tFg = d.fg
                if (d.light !== undefined) root.tLight = !!d.light
            } catch (e) {}
        }
    }

    // --- Options -----------------------------------------------------------
    readonly property var sortOptions: [
        { key: "trend",    label: "Popular" },
        { key: "toprated", label: "Top rated" },
        { key: "popular",  label: "Most subscribed" },
        { key: "recent",   label: "Newest" }
    ]
    readonly property var periodOptions: [
        { key: 7,   label: "Week" },
        { key: 30,  label: "Month" },
        { key: 365, label: "Year" },
        { key: -1,  label: "All time" }
    ]
    readonly property var ratingOptions: ["Everyone", "Questionable", "Mature"]
    readonly property var allTags: [
        "Abstract", "Animal", "Anime", "Cartoon", "CGI", "Cyberpunk",
        "Fantasy", "Game", "Girls", "Guys", "Landscape", "Medieval",
        "Memes", "MMD", "Music", "Nature", "Pixel art", "Relaxing",
        "Retro", "Sci-Fi", "Sports", "Technology", "Television",
        "Vehicle", "Unspecified"
    ]
    readonly property var destOptions: [
        { key: "auto",    label: "Auto" },
        { key: "dynamic", label: "Dynamic" },
        { key: "private", label: "Private" }
    ]
    readonly property var targetOptions: [
        { key: "desktop", label: "Desktop" },
        { key: "lock",    label: "Lock" },
        { key: "both",    label: "Both" }
    ]

    // --- State -------------------------------------------------------------
    property string tab: "browse"            // "browse" | "installed"
    property bool filtersOpen: false
    property bool accountOpen: false
    property string searchQuery: ""

    property string sortKey: "trend"
    property int periodDays: 30
    property var selectedRatings: ["Everyone"]
    property var excludeTags: ["Girls", "MMD", "Unspecified"]
    property bool hideInstalled: false
    property string applyTarget: "desktop"
    property string destKey: "auto"
    property bool makeLoop: false
    property var savedFilters: ({})

    property var browseItems: []
    property var installedItems: []
    property int page: 1
    property bool hasMore: false
    property bool loading: false
    property string errorText: ""
    property bool booted: false

    property int selectedIndex: -1
    readonly property var shownItems: {
        if (tab === "browse") return browseItems
        const q = searchQuery.trim().toLowerCase()
        if (!q) return installedItems
        return installedItems.filter(it => ((it.title || "") + " " + (it.author || "")).toLowerCase().indexOf(q) >= 0)
    }
    readonly property var selectedItem: selectedIndex >= 0 && selectedIndex < shownItems.length
                                        ? shownItems[selectedIndex] : null

    // Download
    property string dlId: ""
    property string dlMessage: ""
    property real dlPercent: -1
    property var pendingDownload: null       // waits for a Steam sign-in

    // Steam
    property string downloader: ""
    property string steamUser: ""
    property bool steamAuthed: false
    property int steamLocalCount: 0
    property int pendingSyncCount: 0
    property bool syncStarted: false
    property bool autoPrivateMature: true
    property bool stripAudio: true
    property string qrSvg: ""
    property string qrMessage: ""
    property string qrError: ""
    property real qrProgress: 0
    property int qrRetries: 0

    property string toastText: ""
    property bool toastError: false

    // --- Helpers -----------------------------------------------------------
    function toast(msg, isErr) {
        toastText = msg
        toastError = !!isErr
        toastTimer.restart()
    }

    function shortRes(res) {
        if (!res) return ""
        if (res.indexOf("3840") >= 0) return "4K"
        if (res.indexOf("2560 x 1440") >= 0) return "1440p"
        if (res.indexOf("1920 x 1080") >= 0) return "1080p"
        if (res.indexOf("1280 x 720") >= 0) return "720p"
        return ""
    }

    function metaLine(it) {
        if (!it) return ""
        return [shortRes(it.resolution), it.size_text || ""].filter(s => s).join(" · ")
    }

    function toggled(list, key) {
        const i = list.indexOf(key)
        const out = list.slice()
        if (i >= 0) out.splice(i, 1); else out.push(key)
        return out
    }

    function setFilter(apply) {
        apply()
        persistFilters()
        refreshBrowse()
    }

    function persistFilters() {
        const f = Object.assign({}, savedFilters, {
            sort: sortKey,
            days: periodDays,
            types: ["Video"],
            ratings: selectedRatings,
            exclude_tags: excludeTags,
            hide_installed: hideInstalled,
            apply_target: applyTarget
        })
        savedFilters = f
        filterSaveProc.command = [backend, "config", "--filters-json", JSON.stringify(f)]
        filterSaveProc.running = true
    }

    function loadFilters(f) {
        if (!f) return
        savedFilters = f
        if (f.sort && sortOptions.some(o => o.key === f.sort)) sortKey = f.sort
        if (f.days !== undefined && periodOptions.some(o => o.key === f.days)) periodDays = f.days
        if (Array.isArray(f.ratings) && f.ratings.length) selectedRatings = f.ratings
        if (Array.isArray(f.exclude_tags)) excludeTags = f.exclude_tags
        if (f.hide_installed !== undefined) hideInstalled = !!f.hide_installed
        if (f.apply_target) applyTarget = f.apply_target
    }

    function resetFilters() {
        setFilter(() => {
            sortKey = "trend"
            periodDays = 30
            selectedRatings = ["Everyone"]
            excludeTags = ["Girls", "MMD", "Unspecified"]
            hideInstalled = false
        })
    }

    function switchTab(t) {
        if (t === tab) return
        tab = t
        selectedIndex = shownItems.length ? 0 : -1
        if (t === "installed") refreshInstalled()
    }

    function select(idx) {
        if (!shownItems.length) { selectedIndex = -1; return }
        selectedIndex = Math.max(0, Math.min(shownItems.length - 1, idx))
        grid.positionViewAtIndex(selectedIndex, GridView.Contain)
        if (tab === "browse" && hasMore && selectedIndex >= shownItems.length - grid.columns * 2) loadMore()
    }

    function effectiveDest(item) {
        if (destKey !== "auto") return destKey
        const mature = item && (item.rating === "Mature" || item.rating === "Questionable")
        return (autoPrivateMature && mature) ? "private" : "dynamic"
    }

    function primaryAction(item) {
        if (!item) return
        if (item.installed) applyInstalled(item)
        else download(item, false)
    }

    // --- Backend -----------------------------------------------------------
    function refreshStatus() {
        if (!statusProc.running) statusProc.running = true
    }

    function refreshInstalled() {
        if (!installedProc.running) installedProc.running = true
    }

    function refreshBrowse() {
        page = 1
        fetchPage()
    }

    function loadMore() {
        if (loading || !hasMore) return
        page += 1
        fetchPage()
    }

    function fetchPage() {
        if (browseProc.running) browseProc.running = false
        loading = true
        errorText = ""
        browseProc.command = [
            backend, "browse",
            "--query", searchQuery.trim(),
            "--sort", sortKey,
            "--days", String(periodDays),
            "--types", "Video",
            "--ratings", selectedRatings.join(","),
            "--exclude-tags", excludeTags.join(","),
            "--hide-installed", hideInstalled ? "1" : "0",
            "--page", String(page),
            "--per-page", "30"
        ]
        browseProc.running = true
    }

    function download(item, applyAfter) {
        if (!item || dlProc.running) return
        if (!item.steam_local && !steamAuthed) {
            pendingDownload = { item: item, apply: applyAfter }
            openAccount()
            return
        }
        dlId = item.id
        dlMessage = "Starting…"
        dlPercent = -1
        dlProc.command = [
            backend, "download", item.id,
            "--dest", effectiveDest(item),
            "--title", item.title || "",
            "--rating", item.rating || "Everyone",
            "--author", item.author || "",
            "--resolution", item.resolution || "",
            "--preview-url", item.preview_url || "",
            "--target", applyTarget,
            "--loop", makeLoop ? "1" : "0",
            "--apply", applyAfter ? "1" : "0"
        ]
        dlProc.running = true
    }

    function applyInstalled(item) {
        if (!item || !item.installed_path) return
        applyProc.command = [wallpaperBin, "set", item.installed_path, "--target", applyTarget]
        applyProc.startDetached()
        toast("Applied: " + item.title, false)
    }

    function removeInstalled(item) {
        if (!item || !item.installed || deleteProc.running) return
        deleteProc.command = [backend, "delete", item.id]
        deleteProc.running = true
    }

    function markInstalled(wid, installed, path, bucket) {
        const patch = it => it.id === wid
            ? Object.assign({}, it, { installed: installed, installed_path: path || "", installed_bucket: bucket || "" })
            : it
        browseItems = browseItems.map(patch)
        if (!installed) installedItems = installedItems.filter(it => it.id !== wid)
        if (selectedIndex >= shownItems.length) selectedIndex = shownItems.length - 1
    }

    function openAccount() {
        accountOpen = true
        qrRetries = 0
        refreshStatus()
        if (!steamAuthed) startQr()
    }

    function closeAccount() {
        stopQr()
        accountOpen = false
        pendingDownload = null
        keyRoot.forceActiveFocus()
    }

    function startQr() {
        if (downloader !== "depotdownloader") {
            qrError = "DepotDownloader is missing — run ./install.sh first."
            return
        }
        qrSvg = ""
        qrError = ""
        qrMessage = "Connecting to Steam…"
        qrAnim.stop()
        if (authProc.running) authProc.running = false
        authProc.running = true
    }

    function stopQr() {
        qrAnim.stop()
        if (authProc.running) authProc.running = false
        qrSvg = ""
        qrMessage = ""
    }

    function handleAuthEvent(line) {
        let ev
        try { ev = JSON.parse(line.trim()) } catch (e) { return }
        if (ev.event === "status") {
            qrMessage = ev.message || ""
            if (ev.user) steamUser = ev.user
        } else if (ev.event === "qr") {
            qrRetries = 0
            qrSvg = ev.svg_path || ""
            qrMessage = "Scan with the Steam app"
            qrAnim.duration = Math.max(8000, (ev.ttl || 22) * 1000)
            qrAnim.restart()
        } else if (ev.event === "done") {
            stopQr()
            steamAuthed = true
            if (ev.user) steamUser = ev.user
            accountOpen = false
            toast("Signed in as " + steamUser, false)
            refreshStatus()
            keyRoot.forceActiveFocus()
            const resume = pendingDownload
            pendingDownload = null
            if (resume) Qt.callLater(() => download(resume.item, resume.apply))
        } else if (ev.event === "error") {
            qrAnim.stop()
            qrSvg = ""
            if (ev.code === "qr_expired" && accountOpen && qrRetries < 3) {
                qrRetries++
                Qt.callLater(startQr)
                return
            }
            qrError = ev.message || "Steam sign-in failed"
        }
    }

    function handleDownloadEvent(line) {
        let ev
        try { ev = JSON.parse(line.trim()) } catch (e) { return }
        if (ev.event === "status") {
            dlMessage = ev.message || ""
        } else if (ev.event === "progress") {
            dlPercent = ev.percent !== undefined ? Number(ev.percent) : -1
            dlMessage = dlPercent >= 0 ? Math.round(dlPercent) + " %" : (ev.message || "")
        } else if (ev.event === "done") {
            markInstalled(ev.id, true, ev.path, ev.bucket)
            toast((ev.applied ? "Applied · " : "Saved · ") + (ev.bucket === "private" ? "Private" : "Dynamic"), false)
            dlId = ""
            refreshStatus()
            refreshInstalled()
        } else if (ev.event === "error") {
            toast(ev.message || "Download failed", true)
            if (ev.code === "auth_required") {
                steamAuthed = false
                const item = browseItems.find(it => it.id === ev.id) || selectedItem
                pendingDownload = item ? { item: item, apply: false } : null
                openAccount()
            }
            dlId = ""
        }
    }

    function handleSyncEvent(line) {
        let ev
        try { ev = JSON.parse(line.trim()) } catch (e) { return }
        if (ev.event === "sync_item_done") {
            markInstalled(ev.id, true, ev.path, ev.bucket)
        } else if (ev.event === "sync_done" && ev.synced > 0) {
            toast("Restored " + ev.synced + " wallpaper(s) from the repo", false)
            refreshInstalled()
        }
    }

    Process {
        id: statusProc
        command: [root.backend, "status"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {}
                try { d = JSON.parse(this.text) } catch (e) {}
                root.downloader = d.downloader || ""
                root.steamUser = d.steam_user || ""
                root.steamAuthed = !!d.authenticated
                root.steamLocalCount = d.steam_local_count || 0
                root.pendingSyncCount = d.pending_sync_count || 0
                root.autoPrivateMature = d.auto_private_mature !== false
                root.stripAudio = d.strip_audio !== false
                // Wallpapers listed in the repo manifest but missing on this
                // machine come back by themselves once Steam is signed in.
                if (root.pendingSyncCount > 0 && root.steamAuthed && !root.syncStarted) {
                    root.syncStarted = true
                    syncProc.running = true
                }
                if (!root.booted) {
                    root.booted = true
                    root.loadFilters(d.filters)
                    root.refreshBrowse()
                    root.refreshInstalled()
                }
            }
        }
    }

    Process {
        id: browseProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false
                let d
                try { d = JSON.parse(this.text) } catch (e) { root.errorText = "The workshop backend sent nothing usable."; return }
                if (!d.ok) { root.errorText = d.error || "Could not load the Workshop."; return }
                root.hasMore = !!d.has_more
                const incoming = d.items || []
                if (root.page > 1) {
                    const seen = new Set(root.browseItems.map(it => it.id))
                    root.browseItems = root.browseItems.concat(incoming.filter(it => !seen.has(it.id)))
                } else {
                    root.browseItems = incoming
                    if (root.tab === "browse") root.selectedIndex = incoming.length ? 0 : -1
                    grid.positionViewAtBeginning()
                }
            }
        }
    }

    Process {
        id: installedProc
        command: [root.backend, "installed"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.ok) root.installedItems = d.items || []
                    if (root.tab === "installed" && root.selectedIndex < 0 && root.installedItems.length)
                        root.selectedIndex = 0
                } catch (e) {}
            }
        }
    }

    Process {
        id: dlProc
        stdout: SplitParser { onRead: data => root.handleDownloadEvent(data) }
        onExited: root.dlId = ""
    }

    Process {
        id: deleteProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.ok) { root.markInstalled(d.id, false, "", ""); root.toast("Deleted", false) }
                    else root.toast(d.error || "Could not delete", true)
                } catch (e) {}
            }
        }
    }

    Process {
        id: authProc
        command: [root.backend, "auth-qr"]
        stdout: SplitParser { onRead: data => root.handleAuthEvent(data) }
    }

    Process {
        id: logoutProc
        command: [root.backend, "logout"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.steamAuthed = false
                root.refreshStatus()
                if (root.accountOpen) root.startQr()
            }
        }
    }

    Process {
        id: importProc
        command: [root.backend, "import-steam", "--dest", "auto"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.toast(d.ok ? "Imported " + d.imported + " from Steam" : (d.error || "Import failed"), !d.ok)
                } catch (e) { root.toast("Import failed", true) }
                root.refreshStatus()
                root.refreshInstalled()
            }
        }
    }

    Process {
        id: configProc
        stdout: StdioCollector { onStreamFinished: root.refreshStatus() }
    }

    Process {
        id: syncProc
        command: [root.backend, "sync", "--json"]
        stdout: SplitParser { onRead: data => root.handleSyncEvent(data) }
    }

    Process { id: filterSaveProc }
    Process { id: applyProc }
    Process { id: openProc }
    Process { id: termProc }

    NumberAnimation { id: qrAnim; target: root; property: "qrProgress"; from: 1; to: 0; duration: 22000 }
    Timer { id: toastTimer; interval: 3000; onTriggered: root.toastText = "" }
    Timer { id: searchTimer; interval: 450; onTriggered: if (root.tab === "browse") root.refreshBrowse() }

    // --- Small building blocks ---------------------------------------------
    component Label: Text {
        color: root.tFg
        font.family: root.fontSans
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    component Caption: Text {
        color: root.tMuted
        font.family: root.fontMono
        font.pixelSize: 10
        font.letterSpacing: 1
        font.capitalization: Font.AllUppercase
    }

    component Button: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        property bool active: true
        signal clicked()
        implicitWidth: btnLabel.implicitWidth + 28
        implicitHeight: 32
        radius: 2
        opacity: active ? 1 : 0.4
        color: primary ? root.tAccent : (btnMa.containsMouse ? root.tSurface : "transparent")
        border.width: primary ? 0 : 1
        border.color: root.tLine
        Text {
            id: btnLabel
            anchors.centerIn: parent
            text: btn.text
            color: btn.primary ? root.tOnAccent : root.tFg
            font.family: root.fontSans
            font.pixelSize: 13
            font.weight: btn.primary ? Font.DemiBold : Font.Normal
        }
        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.active
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // A row of words; the current one is bright and underlined.
    component Choice: Row {
        id: choice
        property var options: []
        property var current
        signal picked(var key)
        spacing: 16
        Repeater {
            model: choice.options
            delegate: Item {
                id: opt
                required property var modelData
                readonly property bool on: modelData.key === choice.current
                implicitWidth: optText.implicitWidth
                implicitHeight: 26
                Text {
                    id: optText
                    anchors.verticalCenter: parent.verticalCenter
                    text: opt.modelData.label
                    color: opt.on || optMa.containsMouse ? root.tFg : root.tMuted
                    font.family: root.fontSans
                    font.pixelSize: 13
                }
                Rectangle {
                    visible: opt.on
                    anchors.bottom: parent.bottom
                    width: parent.width; height: 1
                    color: root.tFg
                }
                MouseArea {
                    id: optMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: choice.picked(opt.modelData.key)
                }
            }
        }
    }

    component Check: Item {
        id: chk
        property string text: ""
        property bool checked: false
        signal toggled()
        implicitWidth: 200
        implicitHeight: 26
        Rectangle {
            id: box
            width: 12; height: 12
            anchors.verticalCenter: parent.verticalCenter
            color: chk.checked ? root.tFg : "transparent"
            border.width: 1
            border.color: chk.checked ? root.tFg : root.tMuted
        }
        Text {
            anchors.left: box.right; anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: chk.text
            color: chk.checked ? root.tFg : root.tMuted
            font.family: root.fontSans
            font.pixelSize: 13
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: chk.toggled()
        }
    }

    // --- Window ------------------------------------------------------------
    FloatingWindow {
        title: "Wallpaper Workshop"
        implicitWidth: 1400
        implicitHeight: 880
        minimumSize: Qt.size(900, 560)
        color: root.tBg
        onClosed: Qt.quit()

        Item {
            id: keyRoot
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()

            Keys.onPressed: event => {
                const k = event.key
                if (root.accountOpen) {
                    if (k === Qt.Key_Escape) { root.closeAccount(); event.accepted = true }
                    return
                }
                if ((event.modifiers & Qt.ControlModifier) && k === Qt.Key_Q) { Qt.quit(); event.accepted = true; return }
                const cols = grid.columns
                switch (k) {
                case Qt.Key_Left: case Qt.Key_A: root.select(root.selectedIndex - 1); break
                case Qt.Key_Right: case Qt.Key_D: root.select(root.selectedIndex + 1); break
                case Qt.Key_Up: case Qt.Key_W: root.select(root.selectedIndex - cols); break
                case Qt.Key_Down: case Qt.Key_S: root.select(root.selectedIndex + cols); break
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_E: root.primaryAction(root.selectedItem); break
                case Qt.Key_Tab: root.switchTab(root.tab === "browse" ? "installed" : "browse"); break
                case Qt.Key_F: root.filtersOpen = !root.filtersOpen; break
                case Qt.Key_Slash: searchInput.forceActiveFocus(); break
                case Qt.Key_Escape:
                    if (root.filtersOpen) root.filtersOpen = false
                    else Qt.quit()
                    break
                default: return
                }
                event.accepted = true
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Header: tabs · search · sort · account
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 28
                        anchors.rightMargin: 28
                        spacing: 28

                        Choice {
                            options: [{ key: "browse", label: "Browse" }, { key: "installed", label: "Installed" }]
                            current: root.tab
                            onPicked: key => root.switchTab(key)
                        }

                        // Search
                        Rectangle {
                            Layout.preferredWidth: 280
                            Layout.preferredHeight: 32
                            color: "transparent"
                            border.width: 1
                            border.color: searchInput.activeFocus ? root.tMuted : root.tLine
                            radius: 2
                            TextInput {
                                id: searchInput
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.tFg
                                font.family: root.fontSans
                                font.pixelSize: 13
                                clip: true
                                text: root.searchQuery
                                onTextEdited: { root.searchQuery = text; searchTimer.restart() }
                                Keys.onEscapePressed: keyRoot.forceActiveFocus()
                                Keys.onReturnPressed: { searchTimer.stop(); if (root.tab === "browse") root.refreshBrowse(); keyRoot.forceActiveFocus() }
                                Text {
                                    visible: !searchInput.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Search"
                                    color: root.tMuted
                                    font: searchInput.font
                                }
                            }
                        }

                        Choice {
                            visible: root.tab === "browse"
                            options: root.sortOptions
                            current: root.sortKey
                            onPicked: key => root.setFilter(() => root.sortKey = key)
                        }

                        Item { Layout.fillWidth: true }

                        Label {
                            visible: root.tab === "browse"
                            text: root.filtersOpen ? "Hide filters" : "Filters"
                            color: filterMa.containsMouse || root.filtersOpen ? root.tFg : root.tMuted
                            MouseArea {
                                id: filterMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.filtersOpen = !root.filtersOpen
                            }
                        }

                        Label {
                            text: "Switcher"
                            color: switchMa.containsMouse ? root.tFg : root.tMuted
                            MouseArea {
                                id: switchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { openProc.command = [root.switcherBin, "wallpaper"]; openProc.startDetached() }
                            }
                        }

                        Label {
                            text: root.steamAuthed ? root.steamUser : "Sign in"
                            color: accMa.containsMouse ? root.tFg : root.tMuted
                            MouseArea {
                                id: accMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openAccount()
                            }
                        }
                    }

                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.tLine }

                    // Loading line
                    Rectangle {
                        visible: root.loading || root.dlId.length > 0
                        anchors.bottom: parent.bottom
                        height: 1
                        width: parent.width * 0.2
                        color: root.tFg
                        NumberAnimation on x {
                            running: root.loading || root.dlId.length > 0
                            loops: Animation.Infinite
                            from: -keyRoot.width * 0.2; to: keyRoot.width
                            duration: 1200
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Filters
                    Flickable {
                        visible: root.filtersOpen && root.tab === "browse"
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        contentHeight: filterCol.implicitHeight + 48
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: filterCol
                            x: 28; y: 24
                            width: parent.width - 40
                            spacing: 6

                            Caption { text: "Period" }
                            Column {
                                Repeater {
                                    model: root.periodOptions
                                    delegate: Check {
                                        required property var modelData
                                        text: modelData.label
                                        checked: root.periodDays === modelData.key
                                        onToggled: root.setFilter(() => root.periodDays = modelData.key)
                                    }
                                }
                            }

                            Item { width: 1; height: 14 }
                            Caption { text: "Rating" }
                            Column {
                                Repeater {
                                    model: root.ratingOptions
                                    delegate: Check {
                                        required property string modelData
                                        text: modelData
                                        checked: root.selectedRatings.indexOf(modelData) >= 0
                                        onToggled: {
                                            const next = root.toggled(root.selectedRatings, modelData)
                                            if (next.length) root.setFilter(() => root.selectedRatings = next)
                                        }
                                    }
                                }
                            }

                            Item { width: 1; height: 14 }
                            Check {
                                text: "Hide installed"
                                checked: root.hideInstalled
                                onToggled: root.setFilter(() => root.hideInstalled = !root.hideInstalled)
                            }

                            Item { width: 1; height: 14 }
                            Caption { text: "Tags" }
                            Column {
                                Repeater {
                                    model: root.allTags
                                    delegate: Check {
                                        required property string modelData
                                        text: modelData
                                        checked: root.excludeTags.indexOf(modelData) < 0
                                        onToggled: root.setFilter(() => root.excludeTags = root.toggled(root.excludeTags, modelData))
                                    }
                                }
                            }

                            Item { width: 1; height: 14 }
                            Label {
                                text: "Reset"
                                color: resetMa.containsMouse ? root.tFg : root.tMuted
                                MouseArea {
                                    id: resetMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.resetFilters()
                                }
                            }
                        }
                    }

                    // Grid
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        GridView {
                            id: grid
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 8
                            anchors.topMargin: 16
                            clip: true
                            interactive: false
                            readonly property int columns: Math.max(1, Math.floor(width / 300))
                            cellWidth: Math.floor(width / columns)
                            cellHeight: Math.round((cellWidth - 16) * 9 / 16) + 56
                            model: root.shownItems
                            cacheBuffer: 800
                            onContentYChanged: {
                                if (root.tab === "browse" && contentY + height > contentHeight - cellHeight * 2) root.loadMore()
                            }

                            delegate: Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property bool selected: index === root.selectedIndex
                                width: grid.cellWidth
                                height: grid.cellHeight

                                Item {
                                    id: art
                                    x: 8; y: 0
                                    width: parent.width - 16
                                    height: Math.round(width * 9 / 16)

                                    Rectangle { anchors.fill: parent; color: root.tSurface }
                                    AnimatedImage {
                                        anchors.fill: parent
                                        source: cell.modelData.preview_url
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        playing: cell.selected || cellMa.containsMouse
                                    }
                                    Rectangle {
                                        anchors.fill: parent
                                        color: "transparent"
                                        border.width: cell.selected ? 2 : 0
                                        border.color: root.tFg
                                    }
                                    Rectangle {
                                        visible: root.dlId === cell.modelData.id && root.dlPercent >= 0
                                        anchors.bottom: parent.bottom
                                        height: 2
                                        width: parent.width * root.dlPercent / 100
                                        color: root.tFg
                                    }
                                }

                                Label {
                                    anchors.top: art.bottom; anchors.topMargin: 8
                                    x: 8
                                    width: art.width - metaText.implicitWidth - 12
                                    text: cell.modelData.title || ""
                                    color: cell.selected ? root.tFg : Qt.darker(root.tFg, 1.15)
                                }
                                Text {
                                    id: metaText
                                    anchors.top: art.bottom; anchors.topMargin: 10
                                    anchors.right: art.right
                                    text: cell.modelData.installed && root.tab === "browse" ? "installed" : root.metaLine(cell.modelData)
                                    color: root.tMuted
                                    font.family: root.fontMono
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    id: cellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.selectedIndex = cell.index; keyRoot.forceActiveFocus() }
                                    onDoubleClicked: root.primaryAction(cell.modelData)
                                }
                            }
                        }

                        SmoothScroller {
                            flickable: grid
                            orientation: Qt.Vertical
                            wheelStep: 120
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: root.shownItems.length === 0 && !root.loading
                            color: root.tMuted
                            text: root.errorText
                                  || (root.tab === "installed" ? "Nothing downloaded yet." : "Nothing found.")
                        }
                    }

                    // Details
                    Rectangle {
                        visible: root.selectedItem !== null
                        Layout.preferredWidth: 340
                        Layout.fillHeight: true
                        color: "transparent"

                        Rectangle { width: 1; height: parent.height; color: root.tLine }

                        Flickable {
                            anchors.fill: parent
                            anchors.leftMargin: 1
                            contentHeight: details.implicitHeight + 48
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: details
                                readonly property var item: root.selectedItem || ({})
                                readonly property bool busy: root.dlId === item.id
                                x: 24; y: 24
                                width: parent.width - 48
                                spacing: 14

                                AnimatedImage {
                                    width: parent.width
                                    height: Math.round(width * 9 / 16)
                                    source: details.item.preview_url || ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                Column {
                                    width: parent.width
                                    spacing: 4
                                    Label {
                                        width: parent.width
                                        text: details.item.title || ""
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                    }
                                    Text {
                                        width: parent.width
                                        text: [details.item.author, root.metaLine(details.item), details.item.rating]
                                              .filter(s => s).join(" · ")
                                        color: root.tMuted
                                        font.family: root.fontSans
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }

                                Column {
                                    visible: !details.item.installed
                                    spacing: 2
                                    Caption { text: "Save to" }
                                    Choice {
                                        options: root.destOptions
                                        current: root.destKey
                                        onPicked: key => root.destKey = key
                                    }
                                }

                                Column {
                                    spacing: 2
                                    Caption { text: "Apply to" }
                                    Choice {
                                        options: root.targetOptions
                                        current: root.applyTarget
                                        onPicked: key => { root.applyTarget = key; root.persistFilters() }
                                    }
                                }

                                Check {
                                    visible: !details.item.installed
                                    text: "Seamless loop"
                                    checked: root.makeLoop
                                    onToggled: root.makeLoop = !root.makeLoop
                                }

                                Text {
                                    visible: details.busy
                                    text: root.dlMessage
                                    color: root.tMuted
                                    font.family: root.fontMono
                                    font.pixelSize: 11
                                }

                                Row {
                                    spacing: 8
                                    Button {
                                        primary: true
                                        active: !details.busy
                                        text: details.item.installed ? "Apply" : "Download & apply"
                                        onClicked: details.item.installed ? root.applyInstalled(details.item)
                                                                          : root.download(details.item, true)
                                    }
                                    Button {
                                        visible: !details.item.installed
                                        active: !details.busy
                                        text: "Download"
                                        onClicked: root.download(details.item, false)
                                    }
                                    Button {
                                        visible: !!details.item.installed
                                        text: "Delete"
                                        onClicked: root.removeInstalled(details.item)
                                    }
                                }

                                Label {
                                    text: "Steam page"
                                    color: steamMa.containsMouse ? root.tFg : root.tMuted
                                    font.pixelSize: 12
                                    MouseArea {
                                        id: steamMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            openProc.command = ["xdg-open", "steam://url/CommunityFilePage/" + details.item.id]
                                            openProc.startDetached()
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: !!details.item.description
                                    text: details.item.description || ""
                                    color: root.tMuted
                                    font.family: root.fontSans
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 12
                                    elide: Text.ElideRight
                                    lineHeight: 1.3
                                }
                            }
                        }
                    }
                }
            }

            // Toast
            Rectangle {
                visible: root.toastText.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                width: toastLabel.implicitWidth + 32
                height: 34
                radius: 2
                color: root.tSurface
                border.width: 1
                border.color: root.toastError ? "#d04050" : root.tLine
                Label {
                    id: toastLabel
                    anchors.centerIn: parent
                    text: root.toastText
                }
            }

            // Steam account
            Rectangle {
                visible: root.accountOpen
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.6)
                MouseArea { anchors.fill: parent; onClicked: root.closeAccount() }

                Rectangle {
                    anchors.centerIn: parent
                    width: 380
                    height: account.implicitHeight + 56
                    color: root.tBg
                    border.width: 1
                    border.color: root.tLine
                    MouseArea { anchors.fill: parent }

                    Column {
                        id: account
                        x: 28; y: 28
                        width: parent.width - 56
                        spacing: 16

                        Label {
                            text: "Steam"
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            color: root.tMuted
                            font.family: root.fontSans
                            font.pixelSize: 12
                            text: root.steamAuthed
                                  ? "Signed in as " + root.steamUser + "."
                                  : "Downloads need a Steam account that owns Wallpaper Engine."
                        }

                        // QR code
                        Column {
                            visible: !root.steamAuthed
                            width: parent.width
                            spacing: 8
                            Rectangle {
                                width: 220; height: 220
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: "#ffffff"
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    source: root.qrSvg ? "file://" + root.qrSvg : ""
                                    sourceSize: Qt.size(200, 200)
                                    smooth: false
                                }
                            }
                            Rectangle {
                                width: 220 * root.qrProgress
                                height: 1
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: root.tFg
                                visible: root.qrSvg.length > 0
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: root.qrError || root.qrMessage
                                color: root.qrError ? "#d04050" : root.tMuted
                                font.family: root.fontSans
                                font.pixelSize: 12
                            }
                        }

                        Check {
                            text: "Mature wallpapers to Private"
                            checked: root.autoPrivateMature
                            onToggled: {
                                root.autoPrivateMature = !root.autoPrivateMature
                                configProc.command = [root.backend, "config", "--auto-private", root.autoPrivateMature ? "1" : "0"]
                                configProc.running = true
                            }
                        }
                        Check {
                            text: "Remove audio"
                            checked: root.stripAudio
                            onToggled: {
                                root.stripAudio = !root.stripAudio
                                configProc.command = [root.backend, "config", "--strip-audio", root.stripAudio ? "1" : "0"]
                                configProc.running = true
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 8
                            Button {
                                visible: root.steamAuthed
                                text: "Sign out"
                                onClicked: { root.stopQr(); logoutProc.running = true }
                            }
                            Button {
                                visible: !root.steamAuthed && root.qrError.length > 0
                                text: "Try again"
                                onClicked: root.startQr()
                            }
                            Button {
                                visible: !root.steamAuthed
                                text: "Log in in terminal"
                                onClicked: {
                                    root.stopQr()
                                    termProc.command = ["bash", "-c",
                                        "exec alacritty -T 'Steam login' -e \"$1\" login --user \"$2\" 2>/dev/null || exec konsole -e \"$1\" login --user \"$2\"",
                                        "--", root.backend, root.steamUser]
                                    termProc.startDetached()
                                }
                            }
                            Button {
                                visible: root.steamLocalCount > 0
                                active: !importProc.running
                                text: "Import " + root.steamLocalCount + " from Steam"
                                onClicked: importProc.running = true
                            }
                            Button {
                                text: "Close"
                                onClicked: root.closeAccount()
                            }
                        }
                    }
                }
            }
        }
    }
}
