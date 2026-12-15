// sencium: Wallpaper Workshop (store)
//
// Same language as the wallpaper switcher, sized for browsing: a large grid of
// 16:9 tiles, details on top, actions underneath. All Steam work happens in
// bin/sencium-workshop; this file is only the overlay.
//
// Start: sencium-workshop ui   (or B in the wallpaper switcher)
//
// Keys:  arrows / WASD   move (past the edge rows: top & bottom bars)
//        E / Enter      get, or apply if saved        G   get without applying
//        Tab            Browse ↔ Saved      /           search
//        F              filters             L           seamless loop
//        R              random pick         1-4         Mix / For you / Popular / Newest
//        Shift+Tab      desktop/lock/both   Delete      delete saved
//        O              Steam page          B           back to the switcher
//        Q / Esc        close
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-workshop"
    readonly property string wallpaperBin: Quickshell.shellDir + "/../../../bin/sencium-wallpaper"
    readonly property string switcherBin: Quickshell.shellDir + "/../../../bin/sencium-switcher"

    // --- Look (same as the wallpaper switcher) -----------------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (installedFonts.indexOf("IBM Plex Mono") >= 0 ? "IBM Plex Mono" : "Noto Sans Mono")
    readonly property real skew: 0.24
    readonly property color cRed: "#fafafa"

    // --- Options -----------------------------------------------------------
    readonly property var sortOptions: [
        { key: "mix",      label: "Mix" },
        { key: "foryou",   label: "For you" },
        { key: "trend",    label: "Popular" },
        { key: "toprated", label: "Top rated" },
        { key: "popular",  label: "Most subscribed" },
        { key: "recent",   label: "Newest" }
    ]
    // Quick sorts (keys 1-4); also in the filter menu's Sort row.
    readonly property var presets: [
        { key: "mix",    label: "Mix" },
        { key: "foryou", label: "For you" },
        { key: "trend",  label: "Popular" },
        { key: "recent", label: "Newest" }
    ]
    function applyPreset(i) {
        if (i < 0 || i >= presets.length) return
        if (tab !== "browse") switchTab("browse")
        const k = presets[i].key
        if (k !== sortKey) setFilter(() => sortKey = k)
    }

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
        { key: "auto",    label: "Auto folder" },
        { key: "dynamic", label: "Dynamic" },
        { key: "private", label: "Private" }
    ]
    readonly property var targetOptions: [
        { key: "desktop", label: "Desktop" },
        { key: "lock",    label: "Lock & login" },
        { key: "both",    label: "Desktop & lock" }
    ]

    // --- State -------------------------------------------------------------
    property string tab: "browse"            // "browse" | "installed"
    property bool filtersOpen: false
    property bool accountOpen: false
    property string searchQuery: ""

    property string sortKey: "mix"
    property var tasteTags: []
    property int periodDays: 30
    property var selectedRatings: ["Everyone"]
    property var excludeTags: ["Girls", "MMD", "Unspecified"]
    property bool hideInstalled: false
    // Variety: no single tag (mostly Anime) fills more than ~30 % of a page.
    property bool variety: true
    property string applyTarget: "desktop"
    property string destKey: "auto"
    property bool makeLoop: false
    property var savedFilters: ({})

    property var browseItems: []
    property var installedItems: []
    property int page: 1
    property bool hasMore: false
    property bool loading: false
    // Infinite scroll: the next page is fetched in the background as soon as
    // the current one is in, and appended the moment the grid gets near its
    // end. gen drops answers that belong to an older query.
    property int gen: 0
    property var ahead: null            // { page, items, hasMore }
    property bool waitingMore: false    // grid reached the end before `ahead` was ready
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

    signal revealRequested(int idx, bool instant)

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

    // --- Open / close ------------------------------------------------------
    property real openProgress: 0.0
    property bool closing: false

    NumberAnimation {
        running: true
        target: root
        property: "openProgress"
        from: 0.0
        to: 1.0
        duration: 310
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: outro
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 190
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    function close() {
        if (closing) return
        closing = true
        outro.start()
    }

    // --- Helpers -----------------------------------------------------------
    function toast(msg, isErr) {
        toastText = msg
        toastError = !!isErr
        toastTimer.restart()
    }

    readonly property string previewCacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/sencium/workshop-previews"
    // $1 url, $2 cache dir. Prints the cached path if the preview is a GIF.
    readonly property string gifFetchScript:
        'u="$1"; d="$2"; mkdir -p "$d"; f="$d/$(printf %s "$u" | md5sum | cut -c1-32)"; ' +
        'if [ ! -e "$f" ]; then curl -sfL --max-time 40 -o "$f.part" "$u" && mv -f "$f.part" "$f" || { rm -f "$f.part"; exit 0; }; ' +
        '[ "$(head -c3 "$f")" = GIF ] || : > "$f"; fi; ' +
        '[ -s "$f" ] && echo "$f"; exit 0'
    // Old previews go after a month.
    Process {
        running: true
        command: ["sh", "-c", 'd="$1"; [ -d "$d" ] && find "$d" -type f -mtime +30 -delete; exit 0', "--", root.previewCacheDir]
    }

    function imageSource(u) {
        if (!u) return ""
        return u.charAt(0) === "/" ? "file://" + u : u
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
        return [shortRes(it.resolution), it.size_text || "",
                it.rating && it.rating !== "Everyone" ? it.rating : ""].filter(s => s).join(" · ")
    }

    function labelFor(options, key) {
        const o = options.find(x => x.key === key)
        return o ? o.label : String(key)
    }

    function cycle(options, key) {
        const i = options.findIndex(x => x.key === key)
        return options[(i + 1) % options.length].key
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
            variety: variety,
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
        if (f.variety !== undefined) variety = !!f.variety
        if (f.apply_target) applyTarget = f.apply_target
    }

    function resetFilters() {
        setFilter(() => {
            sortKey = "mix"
            periodDays = 30
            selectedRatings = ["Everyone"]
            excludeTags = ["Girls", "MMD", "Unspecified"]
            hideInstalled = false
            variety = true
        })
    }

    function switchTab(t) {
        if (t === tab) return
        tab = t
        filtersOpen = false
        selectedIndex = shownItems.length ? 0 : -1
        revealRequested(Math.max(0, selectedIndex), true)
        if (t === "installed") refreshInstalled()
    }

    function selectIndex(idx, instant) {
        if (!shownItems.length) { selectedIndex = -1; return }
        selectedIndex = Math.max(0, Math.min(shownItems.length - 1, idx))
        revealRequested(selectedIndex, !!instant)
    }

    function selectIndexSilent(idx) {
        if (!shownItems.length) { selectedIndex = -1; return }
        const c = Math.max(0, Math.min(shownItems.length - 1, idx))
        if (c !== selectedIndex) selectedIndex = c
    }

    function pickRandom() {
        const n = shownItems.length
        if (n < 2) return
        let next = selectedIndex
        while (next === selectedIndex) next = Math.floor(Math.random() * n)
        selectIndex(next, false)
    }

    function moveLinear(delta) {
        if (!shownItems.length) return
        selectIndex(selectedIndex < 0 ? 0 : selectedIndex + delta, false)
    }

    function effectiveDest(item) {
        if (destKey !== "auto") return destKey
        const mature = item && (item.rating === "Mature" || item.rating === "Questionable")
        return (autoPrivateMature && mature) ? "private" : "dynamic"
    }

    function primaryAction(item) {
        if (!item) return
        if (item.installed) applyInstalled(item)
        else download(item, true)
    }

    function openSwitcher() {
        launcher.command = [switcherBin, "wallpaper"]
        launcher.startDetached()
        close()
    }

    function openSteamPage(item) {
        if (!item) return
        launcher.command = ["xdg-open", "steam://url/CommunityFilePage/" + item.id]
        launcher.startDetached()
        close()
    }

    // --- Backend -----------------------------------------------------------
    function refreshStatus() {
        if (!statusProc.running) statusProc.running = true
    }

    function refreshInstalled() {
        if (!installedProc.running) installedProc.running = true
    }

    function refreshBrowse() {
        gen += 1
        ahead = null
        waitingMore = false
        if (prefetchProc.running) prefetchProc.running = false
        page = 1
        fetchPage()
    }

    function loadMore() {
        if (!hasMore || tab !== "browse" || loading) return
        if (ahead) { consumeAhead(); return }
        waitingMore = true
        startPrefetch()
    }

    function startPrefetch() {
        if (!hasMore || ahead || prefetchProc.running || loading) return
        prefetchProc.forGen = gen
        prefetchProc.forPage = page + 1
        prefetchProc.command = browseCommand(page + 1)
        prefetchProc.running = true
    }

    function consumeAhead() {
        const a = ahead
        ahead = null
        waitingMore = false
        page = a.page
        hasMore = a.hasMore
        const seen = new Set(browseItems.map(it => it.id))
        browseItems = browseItems.concat(a.items.filter(it => !seen.has(it.id)))
        startPrefetch()
    }

    function fetchPage() {
        if (browseProc.running) browseProc.running = false
        loading = true
        errorText = ""
        browseProc.command = browseCommand(page)
        browseProc.running = true
    }

    function browseCommand(pg) {
        return [
            backend, "browse",
            "--query", searchQuery.trim(),
            "--sort", sortKey,
            "--days", String(periodDays),
            "--types", "Video",
            "--ratings", selectedRatings.join(","),
            "--exclude-tags", excludeTags.join(","),
            "--hide-installed", hideInstalled ? "1" : "0",
            "--variety", variety ? "1" : "0",
            "--page", String(pg),
            "--per-page", "30"
        ]
    }

    function download(item, applyAfter) {
        if (!item) return
        if (item.installed) { if (applyAfter) applyInstalled(item); return }
        if (dlProc.running) {
            toast(dlId === item.id ? "Already downloading · " + (dlMessage || "working")
                                   : "Wait for the current download", false)
            return
        }
        if (!item.steam_local && !steamAuthed) {
            pendingDownload = { item: item, apply: applyAfter }
            openAccount()
            return
        }
        dlId = item.id
        dlMessage = "Starting"
        dlPercent = -1
        toast((applyAfter ? "Getting & applying · " : "Getting · ") + (item.title || "wallpaper"), false)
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
        toast("Applied to " + labelFor(targetOptions, applyTarget), false)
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
        if (selectedIndex >= shownItems.length) selectIndex(shownItems.length - 1, true)
    }

    function openAccount() {
        filtersOpen = false
        accountOpen = true
        qrRetries = 0
        refreshStatus()
        if (!steamAuthed) startQr()
    }

    function closeAccount() {
        stopQr()
        accountOpen = false
        pendingDownload = null
    }

    function startQr() {
        if (downloader !== "depotdownloader") {
            qrError = "DepotDownloader is missing. Run ./install.sh first."
            return
        }
        qrSvg = ""
        qrError = ""
        qrMessage = "Connecting to Steam"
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

    function setConfig(flag, on) {
        configProc.command = [backend, "config", flag, on ? "1" : "0"]
        configProc.running = true
    }

    function terminalLogin() {
        stopQr()
        launcher.command = ["bash", "-c",
            "exec alacritty -T 'Steam login' -e \"$1\" login --user \"$2\" 2>/dev/null || exec konsole -e \"$1\" login --user \"$2\"",
            "--", backend, steamUser]
        launcher.startDetached()
        close()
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
            toast("Restored " + ev.synced + " from the repo", false)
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
                try { d = JSON.parse(this.text) } catch (e) { root.errorText = "The workshop backend sent nothing usable"; return }
                if (!d.ok) { root.errorText = d.error || "Could not load the Workshop"; return }
                root.hasMore = !!d.has_more
                root.tasteTags = d.taste || []
                const incoming = d.items || []
                if (root.page > 1) {
                    const seen = new Set(root.browseItems.map(it => it.id))
                    root.browseItems = root.browseItems.concat(incoming.filter(it => !seen.has(it.id)))
                } else {
                    root.browseItems = incoming
                    if (root.tab === "browse") root.selectIndex(0, true)
                }
                root.startPrefetch()
            }
        }
    }

    // The page after the current one, fetched ahead of time.
    Process {
        id: prefetchProc
        property int forGen: -1
        property int forPage: 0
        stdout: StdioCollector {
            onStreamFinished: {
                if (prefetchProc.forGen !== root.gen) return
                let d
                try { d = JSON.parse(this.text) } catch (e) { d = null }
                if (!d || !d.ok) {
                    if (root.waitingMore) {
                        root.waitingMore = false
                        root.errorText = (d && d.error) || "Could not load more"
                    }
                    return
                }
                root.ahead = { page: prefetchProc.forPage, items: d.items || [], hasMore: !!d.has_more }
                if (root.waitingMore) root.consumeAhead()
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
                    if (root.tab === "installed" && (root.selectedIndex < 0 || root.selectedIndex >= root.shownItems.length))
                        root.selectIndex(0, true)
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
    Process { id: launcher }

    NumberAnimation { id: qrAnim; target: root; property: "qrProgress"; from: 1; to: 0; duration: 22000 }
    Timer { id: toastTimer; interval: 2200; onTriggered: root.toastText = "" }
    Timer { id: searchTimer; interval: 400; onTriggered: if (root.tab === "browse") root.refreshBrowse() }

    // Placeholder card while a tile (or a whole page) is still loading: the
    // tile's own dark face with a soft light band sweeping across. `phase`
    // is shared, `offset` staggers the band so a grid of them ripples.
    component SkeletonCard: Item {
        id: sk
        property real phase: 0
        property real offset: 0
        clip: true
        Rectangle { anchors.fill: parent; color: "#121217" }
        Rectangle {
            // phase runs to 1.6, so after each sweep the card rests a moment
            readonly property real p: Math.max(0, Math.min(1, sk.phase - sk.offset))
            width: Math.max(80, sk.width * 0.55)
            height: sk.height
            x: -width + (sk.width + width * 2) * p
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: "#12ffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: "#14ffffff" }
    }

    // One clock for every skeleton, so they sweep in step.
    property real shimmer: 0
    NumberAnimation on shimmer {
        from: 0; to: 1.6; duration: 1700
        loops: Animation.Infinite
        running: !root.closing
    }

    component Meta: Text {
        color: "#8a8a96"
        font.family: root.fontMono
        font.pixelSize: 10
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    }

    // --- Bars' contents ----------------------------------------------------
    // Bottom bar: one list for drawing and keyboard focus. "div" = divider.
    readonly property var bottomItems: {
        const it = selectedItem
        const busy = !!(it && dlId === it.id)
        const out = []
        if (it && it.installed) {
            out.push({ id: "apply", label: "Apply", primary: true })
            out.push({ id: "delete", label: "Delete", danger: true })
        } else {
            out.push({ id: "getapply", label: busy ? (dlMessage || "Working") : "Get & apply", primary: true, enabled: !!it && !dlId })
            out.push({ id: "get", label: "Get", enabled: !!it && !dlId })
            out.push({ id: "div" })
            out.push({ id: "dest", label: labelFor(destOptions, destKey) })
            out.push({ id: "loop", label: "Loop", toggle: makeLoop })
        }
        out.push({ id: "div" })
        out.push({ id: "target", label: labelFor(targetOptions, applyTarget) })
        out.push({ id: "div" })
        if (tab === "browse") out.push({ id: "filters", label: "Filters", toggle: filtersOpen })
        out.push({ id: "steam", label: steamAuthed ? (steamUser || "Steam") : "Sign in" })
        out.push({ id: "switcher", label: "Switcher" })
        let n = 0
        for (let i = 0; i < out.length; i++) if (out[i].id !== "div") out[i].focusIdx = n++
        return out
    }
    readonly property int bottomCount: bottomItems.filter(x => x.id !== "div").length

    function activateBottom(id) {
        const it = selectedItem
        switch (id) {
        case "apply": applyInstalled(it); break
        case "delete": removeInstalled(it); break
        case "getapply": download(it, true); break
        case "get": download(it, false); break
        case "dest": destKey = cycle(destOptions, destKey); break
        case "loop": makeLoop = !makeLoop; break
        case "target": applyTarget = cycle(targetOptions, applyTarget); persistFilters(); break
        case "filters": filtersOpen = !filtersOpen; break
        case "steam": openAccount(); break
        case "switcher": openSwitcher(); break
        }
    }

    // Filter panel rows: { label, items: [{ kind, key, label, on }] }
    readonly property var filterRows: {
        const rows = []
        rows.push({ label: "Sort", items: sortOptions.map(o => ({ kind: "sort", key: o.key,
            label: o.key === "foryou" && tasteTags.length && sortKey === "foryou" ? "For you · " + tasteTags.slice(0, 2).join(", ") : o.label,
            on: sortKey === o.key })) })
        rows.push({ label: "Period", items: periodOptions.map(o => ({ kind: "days", key: o.key, label: o.label, on: periodDays === o.key })) })
        const rate = ratingOptions.map(r => ({ kind: "rating", key: r, label: r, on: selectedRatings.indexOf(r) >= 0 }))
        rate.push({ kind: "hide", key: "", label: "Hide saved", on: hideInstalled })
        rate.push({ kind: "variety", key: "", label: "Variety", on: variety })
        rows.push({ label: "Rating", items: rate })
        const tags = allTags.map(t => ({ kind: "tag", key: t, label: t, on: excludeTags.indexOf(t) < 0 }))
        rows.push({ label: "Tags", items: tags.slice(0, 9) })
        rows.push({ label: "", items: tags.slice(9, 17) })
        rows.push({ label: "", items: tags.slice(17) })
        rows.push({ label: "", items: [{ kind: "reset", key: "", label: "Reset", on: false },
                                       { kind: "done", key: "", label: "Done", on: false }] })
        return rows
    }

    function activateFilter(f) {
        switch (f.kind) {
        case "sort": setFilter(() => sortKey = f.key); break
        case "days": setFilter(() => periodDays = f.key); break
        case "rating": {
            const next = toggled(selectedRatings, f.key)
            if (next.length) setFilter(() => selectedRatings = next)
            break
        }
        case "hide": setFilter(() => hideInstalled = !hideInstalled); break
        case "variety": setFilter(() => variety = !variety); break
        case "tag": setFilter(() => excludeTags = toggled(excludeTags, f.key)); break
        case "reset": resetFilters(); break
        case "done": filtersOpen = false; break
        }
    }

    // --- Window ------------------------------------------------------------
    PanelWindow {
        id: win
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-workshop"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Item {
            id: view
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()

            readonly property real openP: root.openProgress
            readonly property real slideIn: (1.0 - openP) * 18

            // Keyboard zones: "top" | "grid" | "bottom"; plus the panels
            property string focusZone: "grid"
            property int topFocusIdx: 0          // 0 Browse, 1 Saved, 2 Search
            property int barFocusIdx: 0
            property int fRow: 0
            property int fCol: 0

            // ── Grid geometry ────────────────────────────────────────────
            // Plain 16:9 tiles with sharp corners.
            readonly property int gap: 14
            readonly property int cols: Math.max(4, Math.floor(gridArea.width / 280))
            readonly property real cellW: Math.floor(gridArea.width / cols)
            readonly property real tileH: Math.round((cellW - gap) * 9 / 16)
            readonly property real cellH: tileH + gap
            readonly property int itemCount: root.shownItems.length

            function revealIndex(idx, instant) {
                if (idx < 0 || idx >= itemCount) return
                const row = Math.floor(idx / cols)
                const top = row * cellH
                const bottom = top + cellH
                const viewH = grid.height
                let target = grid.contentY
                if (top < grid.contentY + cellH * 0.3) target = top - cellH * 0.3
                else if (bottom > grid.contentY + viewH - cellH * 0.3) target = bottom - viewH + cellH * 0.3
                target = Math.max(0, Math.min(Math.max(0, grid.contentHeight - viewH), target))
                if (instant) gridScroll.jumpTo(target)
                else if (Math.abs(target - grid.contentY) > 0.5) gridScroll.scrollTo(target)
            }

            function maybeLoadMore() {
                if (root.tab !== "browse" || !root.hasMore || root.loading || root.waitingMore) return
                // Well before the end, so the next rows are there before you are.
                if (grid.contentY + grid.height > grid.contentHeight - cellH * 5
                    || root.selectedIndex >= itemCount - cols * 5) root.loadMore()
            }

            Connections {
                target: root
                function onRevealRequested(idx, instant) { view.revealIndex(idx, instant) }
            }

            function focusSearch() {
                focusZone = "top"
                topFocusIdx = 2
                searchInput.forceActiveFocus()
            }

            function leaveSearch(clear) {
                if (clear && root.searchQuery.length) {
                    root.searchQuery = ""
                    searchTimer.stop()
                    if (root.tab === "browse") root.refreshBrowse()
                }
                focusZone = "grid"
                view.forceActiveFocus()
            }

            // ── Keyboard ──────────────────────────────────────────────────
            Keys.onPressed: event => {
                const k = event.key
                const isUp = k === Qt.Key_Up || k === Qt.Key_W
                const isDown = k === Qt.Key_Down || k === Qt.Key_S
                const isLeft = k === Qt.Key_Left || k === Qt.Key_A
                const isRight = k === Qt.Key_Right || k === Qt.Key_D
                const isAct = k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_E || k === Qt.Key_Space
                event.accepted = true

                if (root.closing) return

                if (root.accountOpen) {
                    if (k === Qt.Key_Escape || k === Qt.Key_Q) root.closeAccount()
                    return
                }

                if (root.filtersOpen) {
                    const rows = root.filterRows
                    if (k === Qt.Key_Escape || k === Qt.Key_F || k === Qt.Key_Q) root.filtersOpen = false
                    else if (isUp) { view.fRow = Math.max(0, view.fRow - 1); view.fCol = Math.min(view.fCol, rows[view.fRow].items.length - 1) }
                    else if (isDown) { view.fRow = Math.min(rows.length - 1, view.fRow + 1); view.fCol = Math.min(view.fCol, rows[view.fRow].items.length - 1) }
                    else if (isLeft) view.fCol = Math.max(0, view.fCol - 1)
                    else if (isRight) view.fCol = Math.min(rows[view.fRow].items.length - 1, view.fCol + 1)
                    else if (isAct) root.activateFilter(rows[view.fRow].items[view.fCol])
                    return
                }

                if ((k === Qt.Key_Slash && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier)))
                    || (k === Qt.Key_F && (event.modifiers & Qt.ControlModifier))) {
                    view.focusSearch()
                    return
                }
                if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
                    event.accepted = false
                    return
                }

                if (view.focusZone === "top") {
                    if (isDown || k === Qt.Key_Escape) view.focusZone = "grid"
                    else if (isLeft) view.topFocusIdx = Math.max(0, view.topFocusIdx - 1)
                    else if (isRight) view.topFocusIdx = Math.min(2, view.topFocusIdx + 1)
                    else if (isAct) {
                        if (view.topFocusIdx === 2) view.focusSearch()
                        else root.switchTab(view.topFocusIdx === 0 ? "browse" : "installed")
                    } else if (k === Qt.Key_Tab) root.switchTab(root.tab === "browse" ? "installed" : "browse")
                    return
                }

                if (view.focusZone === "bottom") {
                    if (isUp || k === Qt.Key_Escape) view.focusZone = "grid"
                    else if (isLeft) view.barFocusIdx = (view.barFocusIdx + root.bottomCount - 1) % root.bottomCount
                    else if (isRight) view.barFocusIdx = (view.barFocusIdx + 1) % root.bottomCount
                    else if (isAct) {
                        const item = root.bottomItems.find(x => x.focusIdx === view.barFocusIdx)
                        if (item && item.enabled !== false) root.activateBottom(item.id)
                    }
                    return
                }

                // grid: ↑ in the first row reaches the top bar, ↓ in the last the bottom bar
                switch (k) {
                case Qt.Key_Left: case Qt.Key_A: root.moveLinear(-1); break
                case Qt.Key_Right: case Qt.Key_D: root.moveLinear(1); break
                case Qt.Key_Up: case Qt.Key_W:
                    if (root.selectedIndex >= view.cols) root.moveLinear(-view.cols)
                    else {
                        view.topFocusIdx = root.tab === "browse" ? 0 : 1
                        view.focusZone = "top"
                    }
                    break
                case Qt.Key_Down: case Qt.Key_S:
                    if (root.selectedIndex >= 0 && Math.floor(root.selectedIndex / view.cols)
                        < Math.floor((view.itemCount - 1) / view.cols)) {
                        root.moveLinear(Math.min(view.cols, view.itemCount - 1 - root.selectedIndex))
                    } else {
                        view.barFocusIdx = 0
                        view.focusZone = "bottom"
                    }
                    break
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_E:
                    root.primaryAction(root.selectedItem)
                    break
                case Qt.Key_G: root.download(root.selectedItem, false); break
                case Qt.Key_Delete: root.removeInstalled(root.selectedItem); break
                case Qt.Key_Tab: root.switchTab(root.tab === "browse" ? "installed" : "browse"); break
                case Qt.Key_Backtab: root.activateBottom("target"); break
                case Qt.Key_F:
                    if (root.tab === "browse") { view.fRow = 0; view.fCol = 0; root.filtersOpen = true }
                    break
                case Qt.Key_L: root.makeLoop = !root.makeLoop; break
                case Qt.Key_R: root.pickRandom(); break
                case Qt.Key_1: root.applyPreset(0); break
                case Qt.Key_2: root.applyPreset(1); break
                case Qt.Key_3: root.applyPreset(2); break
                case Qt.Key_4: root.applyPreset(3); break
                case Qt.Key_O: root.openSteamPage(root.selectedItem); break
                case Qt.Key_B: root.openSwitcher(); break
                case Qt.Key_Home: root.selectIndex(0, false); break
                case Qt.Key_End: root.selectIndex(view.itemCount - 1, false); break
                case Qt.Key_PageUp: root.moveLinear(-view.cols * 3); break
                case Qt.Key_PageDown: root.moveLinear(view.cols * 3); break
                case Qt.Key_Escape:
                    if (root.searchQuery.length) view.leaveSearch(true)
                    else root.close()
                    break
                case Qt.Key_Q: root.close(); break
                default: event.accepted = false
                }
            }

            // ── Scrim ─────────────────────────────────────────────────────
            Rectangle {
                anchors.fill: parent
                color: "#b8050508"
                opacity: view.openP
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }

            // ── Grid ──────────────────────────────────────────────────────
            Item {
                id: gridArea
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: topBar.bottom
                anchors.topMargin: 20
                anchors.bottom: bottomBar.top
                anchors.bottomMargin: 20
                width: Math.min(parent.width - 120, 2600)
                opacity: view.openP * (root.filtersOpen || root.accountOpen ? 0.25 : 1.0)
                transform: Scale {
                    origin.x: gridArea.width * 0.5
                    origin.y: gridArea.height * 0.5
                    xScale: 0.97 + 0.03 * view.openP
                    yScale: 0.94 + 0.06 * view.openP
                }

                GridView {
                    id: grid
                    anchors.fill: parent
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    cellWidth: view.cellW
                    cellHeight: view.cellH
                    model: tileModel
                    cacheBuffer: Math.max(0, Math.round(view.cellH * 3))
                    onContentYChanged: view.maybeLoadMore()

                    // Next page on its way: a row of skeleton cards under the last row.
                    footer: Row {
                        width: grid.width
                        height: root.waitingMore && root.tab === "browse" ? view.cellH : 0
                        visible: height > 0
                        Repeater {
                            model: view.cols
                            Item {
                                id: ftCell
                                required property int index
                                width: view.cellW
                                height: view.cellH
                                SkeletonCard {
                                    x: view.gap / 2
                                    y: view.gap / 2
                                    width: view.cellW - view.gap
                                    height: view.tileH
                                    phase: root.shimmer
                                    offset: ftCell.index * 0.07
                                }
                            }
                        }
                    }

                    delegate: Item {
                        id: tile
                        required property int index
                        readonly property var modelData: root.shownItems[index] || ({})
                        readonly property bool selected: index === root.selectedIndex
                        readonly property bool hovered: tileMouse.containsMouse
                        readonly property real tw: view.cellW - view.gap
                        readonly property real th: view.tileH
                        readonly property bool busy: root.dlId === modelData.id
                        // Every tile on screen plays its live preview. Tiles in the
                        // cache buffer (off screen) drop the GIF; a short settle
                        // delay keeps a fast scroll from starting dozens of decoders.
                        readonly property bool onScreen: y + height > grid.contentY && y < grid.contentY + grid.height
                        property bool live: false
                        onOnScreenChanged: { if (onScreen) liveDelay.restart(); else { liveDelay.stop(); live = false } }
                        Component.onCompleted: if (onScreen) liveDelay.restart()
                        Timer { id: liveDelay; interval: 140; onTriggered: tile.live = tile.onScreen }

                        // Qt can only loop a GIF it can rewind, which a network
                        // stream is not: previews are fetched once into
                        // ~/.cache/sencium/workshop-previews and played from disk.
                        // Non-GIF previews (stills) are remembered as empty files.
                        readonly property string previewUrl: modelData.preview_url || ""
                        property string gifPath: ""
                        onPreviewUrlChanged: { gifPath = ""; gifFetch.running = false; if (live) fetchGif() }
                        onLiveChanged: if (live) fetchGif()
                        function fetchGif() {
                            if (gifPath || gifFetch.running || !previewUrl || previewUrl.charAt(0) === "/") return
                            gifFetch.command = ["sh", "-c", root.gifFetchScript, "--", previewUrl, root.previewCacheDir]
                            gifFetch.running = true
                        }
                        Process {
                            id: gifFetch
                            stdout: StdioCollector { onStreamFinished: tile.gifPath = text.trim() }
                        }

                        width: view.cellW
                        height: view.cellH

                        Item {
                            id: card
                            x: view.gap / 2
                            y: view.gap / 2
                            width: tile.tw
                            height: tile.th

                            Item {
                                anchors.fill: parent
                                clip: true

                                SkeletonCard {
                                    anchors.fill: parent
                                    visible: still.opacity < 1
                                    phase: root.shimmer
                                    offset: (tile.index % view.cols) * 0.07 + Math.floor(tile.index / view.cols) * 0.04
                                }

                                Image {
                                    id: still
                                    anchors.fill: parent
                                    source: root.imageSource(tile.modelData.preview_url)
                                    sourceSize.width: 480
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                                }

                                // Live preview while the tile is on screen; the still
                                // above stays as the placeholder until it is decoded.
                                AnimatedImage {
                                    anchors.fill: parent
                                    visible: tile.live && status === AnimatedImage.Ready
                                    source: tile.live && !root.closing && tile.gifPath ? "file://" + tile.gifPath : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    playing: visible && !root.closing
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    color: "#050508"
                                    opacity: tile.selected ? 0 : (tile.hovered ? 0.08 : 0.26)
                                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    id: tileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        view.focusZone = "grid"
                                        if (tile.selected) root.primaryAction(tile.modelData)
                                        else root.selectIndex(tile.index, false)
                                    }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.width: tile.selected ? 2 : 1
                                border.color: tile.selected
                                              ? (view.focusZone === "grid" ? "#ffffff" : "#99ffffff")
                                              : (tile.hovered ? "#88ffffff" : "#26ffffff")
                            }

                            // Already saved
                            Item {
                                id: savedChip
                                visible: Boolean(tile.modelData.installed && root.tab === "browse")
                                readonly property int chipH: 22
                                readonly property real chipSlant: chipH * root.skew
                                width: 24 + chipSlant
                                height: chipH
                                x: tile.tw - width - 10
                                y: 9
                                SlantFrame { fill: "#d809090d"; stroke: "#66ffffff" }
                                Text {
                                    anchors.centerIn: parent
                                    text: "✓"
                                    color: "#fafafa"
                                    font.family: root.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                }
                            }

                            // Download progress along the bottom edge
                            Rectangle {
                                visible: tile.busy
                                x: 1
                                y: tile.th - 3
                                height: 3
                                width: (tile.tw - 2) * Math.max(0.02, root.dlPercent / 100)
                                color: root.cRed
                            }
                        }
                    }
                }

                SmoothScroller {
                    id: gridScroll
                    flickable: grid
                    orientation: Qt.Vertical
                    wheelStep: 150
                    enabled: !root.filtersOpen && !root.accountOpen
                }

                // First page loading: the grid is already there, as skeletons.
                Grid {
                    id: skeletonGrid
                    visible: view.itemCount === 0 && root.loading
                    columns: view.cols
                    Repeater {
                        model: skeletonGrid.visible ? view.cols * Math.ceil(gridArea.height / view.cellH) : 0
                        Item {
                            id: skCell
                            required property int index
                            width: view.cellW
                            height: view.cellH
                            opacity: 0
                            Component.onCompleted: skIn.start()
                            NumberAnimation {
                                id: skIn
                                target: skCell; property: "opacity"; to: 1
                                duration: 260; easing.type: Easing.OutCubic
                            }
                            SkeletonCard {
                                x: view.gap / 2
                                y: view.gap / 2
                                width: view.cellW - view.gap
                                height: view.tileH
                                phase: root.shimmer
                                offset: (skCell.index % view.cols) * 0.07 + Math.floor(skCell.index / view.cols) * 0.04
                            }
                        }
                    }
                }

                // Empty / error
                Item {
                    visible: view.itemCount === 0 && !root.loading
                    anchors.centerIn: parent
                    width: emptyRow.implicitWidth + 40 + 48 * root.skew
                    height: 48
                    z: 20

                    SlantFrame { fill: "#d80a0a0f"; stroke: root.errorText ? "#80ffffff" : "#2affffff" }

                    Column {
                        id: emptyRow
                        anchors.centerIn: parent
                        spacing: 7
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: (root.errorText || (root.tab === "installed"
                                                        ? (root.searchQuery ? "Nothing saved matches" : "Nothing saved yet")
                                                        : "Nothing found"))
                            color: "#a1a1aa"
                            font.family: root.fontSans
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                    }
                }
            }

            // Rows only (the data comes from root.shownItems): appending keeps the
            // scroll position when the next Workshop page arrives.
            ListModel { id: tileModel }
            property string firstId: ""
            function syncTiles() {
                const items = root.shownItems
                const first = items.length ? String(items[0].id) : ""
                if (first !== firstId || items.length < tileModel.count) {
                    firstId = first
                    tileModel.clear()
                }
                while (tileModel.count < items.length) tileModel.append({})
            }
            Connections {
                target: root
                function onShownItemsChanged() { view.syncTiles(); Qt.callLater(view.maybeLoadMore) }
            }

            Connections {
                target: root
                function onSelectedItemChanged() { view.maybeLoadMore() }
            }

            // ── Top bar: tabs · search · selected · count ─────────────────
            SlantBar {
                id: topBar
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 40 - view.slideIn
                opacity: view.openP
                focusedZone: view.focusZone === "top"

                SlantButton {
                    text: root.tab === "browse" ? "Browse · " + root.labelFor(root.sortOptions, root.sortKey) : "Browse"
                    active: root.tab === "browse"
                    focused: view.focusZone === "top" && view.topFocusIdx === 0
                    fontFamily: root.fontSans
                    onClicked: root.switchTab("browse")
                }
                SlantButton {
                    text: "Saved"
                    active: root.tab === "installed"
                    focused: view.focusZone === "top" && view.topFocusIdx === 1
                    fontFamily: root.fontSans
                    onClicked: root.switchTab("installed")
                }

                SlantDivider {}

                Item {
                    id: searchBox
                    readonly property bool focused: view.focusZone === "top" && view.topFocusIdx === 2
                    readonly property bool editing: searchInput.activeFocus
                    height: 30
                    width: 196
                    anchors.verticalCenter: parent.verticalCenter

                    SlantFrame {
                        fill: searchBox.editing ? "#14ffffff" : (searchBox.focused || searchMouse.containsMouse ? "#1fffffff" : "transparent")
                        stroke: searchBox.editing ? "#fafafa" : (searchBox.focused ? "#b0ffffff" : "#24ffffff")
                    }

                    Text {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: "/"
                        color: searchBox.focused || searchBox.editing ? root.cRed : "#6a6a76"
                        font.family: root.fontMono
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }

                    TextInput {
                        id: searchInput
                        x: 34
                        width: parent.width - 52
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#f4f4f5"
                        selectionColor: "#40ffffff"
                        font.family: root.fontSans
                        font.pixelSize: 13
                        clip: true
                        text: root.searchQuery
                        onTextEdited: { root.searchQuery = text; searchTimer.restart() }

                        Text {
                            visible: !searchInput.text
                            text: root.tab === "browse" ? "Search Workshop" : "Search saved"
                            color: "#6a6a76"
                            font: searchInput.font
                        }

                        Keys.onPressed: event => {
                            const k = event.key
                            if (k === Qt.Key_Escape) view.leaveSearch(searchInput.text.length === 0)
                            else if (k === Qt.Key_Down || k === Qt.Key_Return || k === Qt.Key_Enter) {
                                if (searchTimer.running) { searchTimer.stop(); if (root.tab === "browse") root.refreshBrowse() }
                                view.leaveSearch(false)
                            } else return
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

                SlantDivider {}

                // Selected wallpaper (click: Steam page)
                Item {
                    width: 360
                    height: 30
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        width: parent.width - metaRow.width - 14
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.selectedItem ? (root.selectedItem.title || "Untitled") : ""
                        color: titleMa.containsMouse ? "#ffffff" : "#f4f4f5"
                        font.family: root.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        font.underline: titleMa.containsMouse
                        elide: Text.ElideRight

                        MouseArea {
                            id: titleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: root.selectedItem !== null
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openSteamPage(root.selectedItem)
                        }
                    }

                    Row {
                        id: metaRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            visible: Boolean(root.selectedItem && root.selectedItem.installed && root.tab === "browse")
                            width: 6; height: 6; radius: 3
                            color: root.cRed
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Meta { text: root.metaLine(root.selectedItem) }
                    }
                }

                SlantDivider {}

                Meta {
                    visible: root.dlId.length > 0
                    leftPadding: 4
                    rightPadding: 4
                    text: "Downloading " + (root.dlPercent >= 0 ? Math.round(root.dlPercent) + " %" : (root.dlMessage || ""))
                    color: "#e4e4ea"
                }

                SlantDivider { visible: root.dlId.length > 0 }

                Meta {
                    leftPadding: 4
                    rightPadding: 6
                    text: view.itemCount > 0
                          ? (Math.max(0, root.selectedIndex) + 1) + " / " + view.itemCount + (root.tab === "browse" && root.hasMore ? "+" : "")
                          : "0"
                }
            }

            // ── Bottom bar: actions ───────────────────────────────────────
            SlantBar {
                id: bottomBar
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 52 - view.slideIn
                opacity: view.openP
                focusedZone: view.focusZone === "bottom"

                Repeater {
                    model: root.bottomItems
                    delegate: Item {
                        id: cell
                        required property var modelData
                        readonly property bool isDiv: modelData.id === "div"
                        width: isDiv ? div.width : btn.width
                        height: 30
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                        SlantDivider { id: div; visible: cell.isDiv }

                        SlantButton {
                            id: btn
                            visible: !cell.isDiv
                            text: cell.modelData.label || ""
                            active: !!cell.modelData.primary || !!cell.modelData.toggle
                            danger: !!cell.modelData.danger
                            enabled: cell.modelData.enabled !== false
                            focused: view.focusZone === "bottom" && view.barFocusIdx === cell.modelData.focusIdx
                            fontFamily: root.fontSans
                            onClicked: root.activateBottom(cell.modelData.id)
                        }
                    }
                }
            }

            // Scroll position, a hairline under the bottom bar
            SweepLine {
                visible: grid.contentHeight > grid.height
                anchors.horizontalCenter: bottomBar.horizontalCenter
                anchors.top: bottomBar.bottom
                anchors.topMargin: 10
                width: bottomBar.coreW - 20
                position: grid.contentHeight > grid.height ? grid.contentY / (grid.contentHeight - grid.height) : 0
                running: root.waitingMore
                opacity: view.openP
            }

            SlantToast {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: bottomBar.top
                anchors.bottomMargin: 16
                text: root.toastText
                error: root.toastError
                fontFamily: root.fontSans
                opacity: view.openP
            }

            // Darkens everything behind an open panel
            Rectangle {
                anchors.fill: parent
                color: "#050508"
                visible: opacity > 0.01
                opacity: (root.filtersOpen || root.accountOpen) ? 0.82 * view.openP : 0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                z: 25
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.accountOpen ? root.closeAccount() : (root.filtersOpen = false)
                }
            }

            // ── Filters: a leaning stack of bars over the dimmed grid ─────
            Item {
                id: filterPanel
                visible: opacity > 0.01
                opacity: root.filtersOpen ? view.openP : 0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                anchors.centerIn: gridArea
                width: filterCol.width
                height: filterCol.height
                z: 30

                MouseArea { anchors.fill: parent; enabled: root.filtersOpen }

                Column {
                    id: filterCol
                    spacing: 10
                    width: {
                        let w = 0
                        for (let i = 0; i < children.length; i++) w = Math.max(w, children[i].width + (children[i].lean || 0))
                        return w
                    }
                    transform: Translate { y: root.filtersOpen ? 0 : 12; Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } } }

                    Repeater {
                        model: root.filterRows
                        delegate: SlantBar {
                            id: fbar
                            required property var modelData
                            required property int index
                            readonly property real lean: (root.filterRows.length - 1 - index) * (42 + 10) * root.skew
                            x: lean
                            focusedZone: view.fRow === index

                            Text {
                                width: 64
                                text: fbar.modelData.label
                                color: "#8a8a96"
                                font.family: root.fontMono
                                font.pixelSize: 10
                                font.letterSpacing: 1.2
                                font.capitalization: Font.AllUppercase
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Repeater {
                                model: fbar.modelData.items
                                delegate: SlantButton {
                                    required property var modelData
                                    required property int index
                                    text: modelData.label
                                    active: modelData.on
                                    focused: view.fRow === fbar.index && view.fCol === index
                                    fontFamily: root.fontSans
                                    onClicked: {
                                        view.fRow = fbar.index
                                        view.fCol = index
                                        root.activateFilter(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Steam account ─────────────────────────────────────────────
            Item {
                id: accountPanel
                visible: opacity > 0.01
                opacity: root.accountOpen ? view.openP : 0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                anchors.centerIn: gridArea
                width: 460
                height: accCol.implicitHeight + 56
                z: 40

                MouseArea { anchors.fill: parent; enabled: root.accountOpen }

                ChamferFrame { cut: 24; fill: "#f408080c"; stroke: "#55ffffff" }

                Column {
                    id: accCol
                    x: 30
                    y: 28
                    width: parent.width - 60
                    spacing: 16

                    Row {
                        spacing: 10
                        SlantMarker { anchors.verticalCenter: parent.verticalCenter; color: root.steamAuthed ? "#fafafa" : root.cRed }
                        Text {
                            text: root.steamAuthed ? root.steamUser : "Steam sign-in"
                            color: "#f4f4f5"
                            font.family: root.fontSans
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: "#8a8a96"
                        font.family: root.fontSans
                        font.pixelSize: 13
                        text: root.steamAuthed
                              ? "Downloads use this account."
                              : "Downloads need a Steam account that owns Wallpaper Engine."
                    }

                    Column {
                        visible: !root.steamAuthed
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            width: 212; height: 212
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: root.qrSvg ? "#ffffff" : "#0dffffff"
                            Image {
                                anchors.fill: parent
                                anchors.margins: 10
                                source: root.qrSvg ? "file://" + root.qrSvg : ""
                                sourceSize: Qt.size(192, 192)
                                smooth: false
                            }
                            SweepLine {
                                visible: !root.qrSvg && !root.qrError
                                anchors.centerIn: parent
                                width: 120
                                running: visible
                            }
                        }
                        Rectangle {
                            visible: root.qrSvg.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 212 * root.qrProgress
                            height: 1
                            color: "#fafafa"
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: root.qrError || root.qrMessage
                            color: root.qrError ? "#c8c8d0" : "#8a8a96"
                            font.family: root.fontSans
                            font.pixelSize: 12
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        SlantButton {
                            text: "Mature to Private"
                            active: root.autoPrivateMature
                            fontFamily: root.fontSans
                            onClicked: { root.autoPrivateMature = !root.autoPrivateMature; root.setConfig("--auto-private", root.autoPrivateMature) }
                        }
                        SlantButton {
                            text: "Remove audio"
                            active: root.stripAudio
                            fontFamily: root.fontSans
                            onClicked: { root.stripAudio = !root.stripAudio; root.setConfig("--strip-audio", root.stripAudio) }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: "#1cffffff" }

                    Flow {
                        width: parent.width
                        spacing: 6
                        SlantButton {
                            visible: root.steamAuthed
                            text: "Sign out"
                            danger: true
                            fontFamily: root.fontSans
                            onClicked: { root.stopQr(); logoutProc.running = true }
                        }
                        SlantButton {
                            visible: !root.steamAuthed && root.qrError.length > 0
                            text: "Try again"
                            fontFamily: root.fontSans
                            onClicked: root.startQr()
                        }
                        SlantButton {
                            visible: !root.steamAuthed
                            text: "Terminal login"
                            fontFamily: root.fontSans
                            onClicked: root.terminalLogin()
                        }
                        SlantButton {
                            visible: root.steamLocalCount > 0
                            enabled: !importProc.running
                            text: "Import " + root.steamLocalCount + " from Steam"
                            fontFamily: root.fontSans
                            onClicked: importProc.running = true
                        }
                        SlantButton {
                            text: "Close"
                            active: true
                            fontFamily: root.fontSans
                            onClicked: root.closeAccount()
                        }
                    }
                }
            }
        }
    }
}
