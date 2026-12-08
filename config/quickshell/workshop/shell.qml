// sencium — Wallpaper Engine Store UI (SW Switcher Components & Spatial WASD Nav)
//
// Exact Wallpaper Engine Store layout & filter semantics (Installed | Discover | Workshop,
// Workshop sub-toolbar: Filter Results · Search · Sort By · Reset Filters,
// Filter Results sidebar: Show Only · Type · Age Rating · Resolution · Tags)
// rendered with Sencium Wallpaper Switcher components (0.24 slanted parallelograms,
// CurveRenderer hairlines, zero-FBO slanted hero cards & OLED glass) and full
// Arrow / WASD spatial navigation across every zone.
//
// Start: sencium-workshop ui   (or from Wallpaper Switcher: Store button / B)
//
// Keys:  Arrows / WASD  spatial nav across Tabs · Toolbar · Filters · Cards · Inspector
//        Enter / E      activate / apply / download     Space   toggle / download only
//        1 / 2 / 3      Installed / Discover / Workshop Tab     cycle tabs
//        / or Ctrl+F    focus search                    F       toggle Filter Results
//        R              reset filters / refresh         B       open Wallpaper Switcher
//        Esc            back / close drawer             Q / Ctrl+Q  quit
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "common"
import "components"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-workshop"
    readonly property string wallpaperBin: Quickshell.shellDir + "/../../../bin/sencium-wallpaper"
    readonly property string switcherBin: Quickshell.shellDir + "/../../../bin/sencium-switcher"
    readonly property string themeFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                        + "/sencium/theme.json"

    // --- Fonts (matching Sencium SW Switcher typography) -------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (installedFonts.indexOf("IBM Plex Mono") >= 0 ? "IBM Plex Mono" : "Noto Sans Mono")

    // --- Theme-Adaptive OLED Glass Palette (SW Switcher DNA) ---------------
    property color tBg: "#0a0a0e"
    property color tView: "#121218"
    property color tSurface: "#1e1e26"
    property color tAccent: "#fafafa"
    property color tFg: "#f5f5f7"
    property bool tLight: false

    readonly property color tBorder: tLight ? "#22000000" : "#26ffffff"
    readonly property color tBorderStrong: tLight ? "#44000000" : "#52ffffff"
    readonly property color tMuted: tLight ? "#5a5a68" : "#9c9caa"
    readonly property color tDim: tLight ? "#7c7c8c" : "#6c6c7c"
    readonly property color tHover: tLight ? "#14000000" : "#1effffff"
    readonly property color tGlass: tLight ? "#e6ffffff" : "#d408080c"
    readonly property color tGlassStrong: tLight ? "#f4ffffff" : "#eb0d0d13"
    readonly property color tCardBg: tLight ? "#ecffffff" : "#dc0b0b10"
    readonly property color tOnAccent: {
        const lum = 0.299 * tAccent.r + 0.587 * tAccent.g + 0.114 * tAccent.b
        return lum > 0.55 ? "#09090b" : "#ffffff"
    }

    FileView {
        path: root.themeFile
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.bg) root.tBg = d.bg
                if (d.view) root.tView = d.view
                if (d.surface) root.tSurface = d.surface
                if (d.accent) root.tAccent = d.accent
                if (d.fg) root.tFg = d.fg
                if (d.light !== undefined) root.tLight = !!d.light
            } catch (e) {}
        }
    }

    // --- Exact Wallpaper Engine Store Catalogs -----------------------------
    readonly property var navTabs: [
        { key: "installed", label: "Installed" },
        { key: "discover",  label: "Discover" },
        { key: "workshop",  label: "Workshop" }
    ]
    readonly property var sortOptions: [
        { key: "trend",       label: "Popular" },
        { key: "toprated",    label: "Top Rated" },
        { key: "popular",     label: "Most Subscribed" },
        { key: "recent",      label: "Newest" },
        { key: "lastupdated", label: "Last Updated" }
    ]
    readonly property var periodOptions: [
        { days: 1,   label: "Today" },
        { days: 7,   label: "This Week" },
        { days: 30,  label: "This Month" },
        { days: 90,  label: "3 Months" },
        { days: 365, label: "This Year" },
        { days: -1,  label: "All Time" }
    ]
    readonly property var typeOptions: [
        { key: "Scene",       label: "Scene" },
        { key: "Video",       label: "Video" },
        { key: "Web",         label: "Web" },
        { key: "Application", label: "Application" }
    ]
    readonly property var ratingOptions: [
        { key: "Everyone",     label: "Everyone",     hint: "" },
        { key: "Questionable", label: "Questionable", hint: "" },
        { key: "Mature",       label: "Mature",       hint: "→ Private" }
    ]
    readonly property var resolutionOptions: [
        { key: "Standard Definition",   label: "Standard Definition" },
        { key: "1280 x 720",            label: "1280 x 720" },
        { key: "1366 x 768",            label: "1366 x 768" },
        { key: "1920 x 1080",           label: "1920 x 1080" },
        { key: "2560 x 1440",           label: "2560 x 1440" },
        { key: "3840 x 2160",           label: "3840 x 2160 (4K)" },
        { key: "Ultrawide 2560 x 1080", label: "Ultrawide 2560 x 1080" },
        { key: "Ultrawide 3440 x 1440", label: "Ultrawide 3440 x 1440" },
        { key: "Dual 3840 x 1080",      label: "Dual 3840 x 1080" },
        { key: "Dual 5120 x 1440",      label: "Dual 5120 x 1440" },
        { key: "Portrait 1080 x 1920",  label: "Portrait 1080 x 1920" },
        { key: "Portrait 2160 x 3840",  label: "Portrait 2160 x 3840" }
    ]
    readonly property var allTags: [
        "Abstract", "Animal", "Anime", "Cartoon", "CGI", "Cyberpunk",
        "Fantasy", "Game", "Girls", "Guys", "Landscape", "Medieval",
        "Memes", "MMD", "Music", "Nature", "Pixel art", "Relaxing",
        "Retro", "Sci-Fi", "Sports", "Technology", "Television",
        "Vehicle", "Unspecified"
    ]
    readonly property var targetOptions: [
        { key: "desktop", label: "Desktop" },
        { key: "lock",    label: "Lock" },
        { key: "both",    label: "Both" }
    ]

    // --- Navigation & Wallpaper Engine Filter State ------------------------
    property string activeTab: "discover"     // "installed" | "discover" | "workshop"
    property bool sidebarOpen: true
    property bool inspectorOpen: true         // docked WP Engine properties panel (prevents grid reflow!)
    property bool resSectionOpen: false
    property bool tagsSectionOpen: true
    property string openMenu: ""              // "" | "sort" | "period"
    property int menuFocusIdx: 0

    property string searchQuery: ""
    property string sortKey: "trend"
    property int periodDays: 30
    property var selectedTypes: ["Video"]
    property var selectedRatings: ["Everyone"]
    property var selectedResolutions: []
    property var excludeTags: ["Girls", "MMD", "Unspecified"]   // unchecked checkboxes in Tags
    property bool approvedOnly: false
    property bool audioResponsive: false
    property bool hideInstalled: false
    property string applyTarget: "desktop"

    // --- Spatial Keyboard Focus State (SW Switcher-style Arrow / WASD) -----
    // Zones: "tabs" | "toolbar" | "sidebar" | "discover" | "grid" | "inspector"
    property string focusZone: "discover"
    property int tabFocusIdx: 1               // 0:Installed 1:Discover 2:Workshop 3:Switcher 4:Setup
    property int toolbarFocusIdx: 0           // Workshop: 0:Filters 1:Search 2:Sort 3:Period(opt) 4:Reset
    property int sidebarFocusIdx: 0           // flat index into sidebarItems
    property int discoverRow: 0               // 0:Approved Spotlight ribbon, 1..N:shelves
    property int discoverCol: 0
    property real discoverAnchorX: -1         // sticky visual screen X for vertical ↑/↓ shelf nav
    property int inspectorFocusIdx: 0

    // Workshop paging state
    property int currentPage: 1
    property int totalCount: 0
    property bool hasMore: false

    // Data collections
    property var discoverFeatured: []
    property var discoverShelves: []
    property bool discoverLoading: false
    property bool discoverLoaded: false
    property bool discoverStale: false
    property string discoverError: ""

    property var workshopItems: []
    property var installedItems: []
    readonly property var shownItems: {
        if (activeTab === "workshop") return workshopItems
        if (activeTab === "installed") {
            const q = searchQuery.trim().toLowerCase()
            if (!q) return installedItems
            const out = []
            for (let i = 0; i < installedItems.length; i++) {
                const it = installedItems[i]
                const hay = ((it.title || "") + " " + (it.author || "") + " " + (it.id || "")).toLowerCase()
                if (hay.indexOf(q) >= 0) out.push(it)
            }
            return out
        }
        return []
    }

    property int selectedIndex: -1
    property var selectedItem: null

    property bool bootReady: false
    property bool loading: false
    property bool loadingMore: false
    property bool pendingBrowse: false
    property bool pendingAppend: false
    property string errorText: ""

    // Download state
    property string dlId: ""
    property string dlStage: ""
    property string dlMessage: ""
    property real dlPercent: -1
    property bool dlMakeLoop: false
    property string dlDestOverride: "auto"
    property string activeDownloadDest: ""

    // Status / Steam Auth / Settings state
    property bool settingsOpen: false
    property string downloaderKind: ""
    property string steamUser: ""
    property bool steamAuthed: false
    property bool hasApiKey: false
    property string apiKeyMasked: ""
    property int steamLocalCount: 0
    property int installedCount: 0
    property int pendingSyncCount: 0
    property bool syncingManifest: false
    property bool autoSyncTriggered: false
    property bool autoPrivateMature: true
    property bool stripAudio: true
    property bool importingSteam: false

    // Native in-app Steam QR Login state
    property bool qrActive: false
    property string qrStage: ""        // "" | "connecting" | "ready" | "refreshing" | "verifying" | "error"
    property string qrSvgPath: ""
    property string qrMessage: ""
    property string qrError: ""
    property int qrSeq: 0
    property real qrProgress: 0.0
    property bool qrRestartPending: false
    property int qrAutoRetries: 0
    property var pendingDownloadItem: null
    property string pendingDownloadDest: ""

    // UI feedback
    property string toastText: ""
    property bool toastError: false

    readonly property bool downloaderReady: downloaderKind.length > 0 && steamAuthed
    readonly property bool isBusy: loading || loadingMore || discoverLoading || dlId.length > 0 || importingSteam || (qrActive && qrStage === "connecting")

    // Flat virtual list of keyboard-navigable Filter Results items
    readonly property var sidebarItems: {
        const list = [
            { kind: "approved" },
            { kind: "audio" },
            { kind: "hide_sub" }
        ]
        for (let i = 0; i < typeOptions.length; i++) list.push({ kind: "type", key: typeOptions[i].key })
        for (let j = 0; j < ratingOptions.length; j++) list.push({ kind: "rating", key: ratingOptions[j].key })
        list.push({ kind: "res_toggle" })
        if (resSectionOpen) {
            for (let r = 0; r < resolutionOptions.length; r++) list.push({ kind: "res", key: resolutionOptions[r].key })
        }
        list.push({ kind: "tags_toggle" })
        if (tagsSectionOpen) {
            for (let t = 0; t < allTags.length; t++) list.push({ kind: "tag", key: allTags[t] })
        }
        return list
    }

    function sidebarIndexOf(kind, key) {
        const list = sidebarItems
        for (let i = 0; i < list.length; i++) {
            if (list[i].kind === kind && (key === undefined || list[i].key === key)) return i
        }
        return -1
    }

    readonly property int activeFilterCount: {
        let n = 0
        if (approvedOnly) n++
        if (audioResponsive) n++
        if (hideInstalled) n++
        if (selectedTypes.length !== 1 || selectedTypes[0] !== "Video") n++
        if (selectedRatings.length !== 1 || selectedRatings[0] !== "Everyone") n++
        if (selectedResolutions.length > 0) n += selectedResolutions.length
        if (excludeTags.length !== 3 || !isTagExcluded("Girls") || !isTagExcluded("MMD") || !isTagExcluded("Unspecified")) n++
        return n
    }

    readonly property string currentSortLabel: {
        for (let i = 0; i < sortOptions.length; i++) {
            if (sortOptions[i].key === sortKey) return sortOptions[i].label
        }
        return "Popular"
    }

    readonly property string currentPeriodLabel: {
        for (let i = 0; i < periodOptions.length; i++) {
            if (periodOptions[i].days === periodDays) return periodOptions[i].label
        }
        return "This Month"
    }

    // Signals for smooth horizontal shelf scrolling
    signal revealDiscoverCard(int row, int col, bool minimalNudge)

    // --- Filter Helpers (Exact Wallpaper Engine Semantics) -----------------
    function showToast(msg, isErr) {
        toastText = msg
        toastError = !!isErr
        toastTimer.restart()
    }

    function formatCount(n) {
        if (!n || n <= 0) return "0"
        if (n >= 1000000) return (n / 1000000).toFixed(1) + "M"
        if (n >= 1000) return (n / 1000).toFixed(1) + "k"
        return String(n)
    }

    function shortRes(res) {
        if (!res) return ""
        return res.replace("3840 x 2160", "4K")
                  .replace("2560 x 1440", "1440p")
                  .replace("1920 x 1080", "1080p")
                  .replace("Ultrawide ", "UW ")
                  .replace("Portrait 1080 x 1920", "Portrait")
                  .replace("Portrait 2160 x 3840", "Portrait 4K")
    }

    function cardMeta(it) {
        if (!it) return ""
        const r = shortRes(it.resolution)
        const s = it.size_text || ""
        if (r && s) return r + " · " + s
        if (r) return r
        if (s) return s
        if (it.subscriptions > 0) return formatCount(it.subscriptions) + " subs"
        return ""
    }

    function hasType(key) {
        return selectedTypes.indexOf(key) >= 0
    }

    function toggleType(key) {
        const next = []
        let found = false
        for (let i = 0; i < selectedTypes.length; i++) {
            if (selectedTypes[i] === key) found = true
            else next.push(selectedTypes[i])
        }
        if (!found) next.push(key)
        selectedTypes = next
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function hasRating(key) {
        return selectedRatings.indexOf(key) >= 0
    }

    function toggleRating(key) {
        const next = []
        let found = false
        for (let i = 0; i < selectedRatings.length; i++) {
            if (selectedRatings[i] === key) found = true
            else next.push(selectedRatings[i])
        }
        if (!found) next.push(key)
        if (next.length === 0) next.push("Everyone")
        selectedRatings = next
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function hasResolution(key) {
        return selectedResolutions.indexOf(key) >= 0
    }

    function toggleResolution(key) {
        const next = []
        let found = false
        for (let i = 0; i < selectedResolutions.length; i++) {
            if (selectedResolutions[i] === key) found = true
            else next.push(selectedResolutions[i])
        }
        if (!found) next.push(key)
        selectedResolutions = next
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function isTagExcluded(tag) {
        const low = tag.toLowerCase()
        for (let i = 0; i < excludeTags.length; i++) {
            if (excludeTags[i].toLowerCase() === low) return true
        }
        return false
    }

    // Exact Wallpaper Engine Tags checkbox: checked = included, unchecked = excluded
    function isTagChecked(tag) {
        return !isTagExcluded(tag)
    }

    function toggleTag(tag) {
        const low = tag.toLowerCase()
        const next = []
        let wasExcluded = false
        for (let i = 0; i < excludeTags.length; i++) {
            if (excludeTags[i].toLowerCase() === low) wasExcluded = true
            else next.push(excludeTags[i])
        }
        if (!wasExcluded) next.push(tag)
        excludeTags = next
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function selectAllTags() {
        excludeTags = []
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function selectNoTags() {
        excludeTags = allTags.slice()
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function selectOnlyTag(tag) {
        const exc = []
        for (let i = 0; i < allTags.length; i++) {
            if (allTags[i].toLowerCase() !== tag.toLowerCase()) exc.push(allTags[i])
        }
        excludeTags = exc
        discoverStale = true
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
    }

    function resetFilters() {
        sortKey = "trend"
        periodDays = 30
        selectedTypes = ["Video"]
        selectedRatings = ["Everyone"]
        selectedResolutions = []
        excludeTags = ["Girls", "MMD", "Unspecified"]
        approvedOnly = false
        audioResponsive = false
        hideInstalled = false
        searchQuery = ""
        discoverStale = true
        if (typeof searchInput !== "undefined" && searchInput) searchInput.text = ""
        scheduleSaveFilters()
        if (activeTab === "workshop") refreshBrowse()
        else if (activeTab === "discover") refreshDiscover(false)
        showToast("Filters reset", false)
    }

    function cycleSort(step) {
        let idx = 0
        for (let i = 0; i < sortOptions.length; i++) {
            if (sortOptions[i].key === sortKey) { idx = i; break }
        }
        const next = (idx + sortOptions.length + step) % sortOptions.length
        sortKey = sortOptions[next].key
        scheduleSaveFilters()
        refreshBrowse()
    }

    function cyclePeriod(step) {
        let idx = 0
        for (let i = 0; i < periodOptions.length; i++) {
            if (periodOptions[i].days === periodDays) { idx = i; break }
        }
        const next = (idx + periodOptions.length + step) % periodOptions.length
        periodDays = periodOptions[next].days
        scheduleSaveFilters()
        refreshBrowse()
    }

    function scheduleSaveFilters() {
        if (!bootReady) return
        saveFiltersTimer.restart()
    }

    function persistFiltersNow() {
        if (filterSaveProc.running) return
        const payload = JSON.stringify({
            schema_version: 3,
            sort: sortKey,
            days: periodDays,
            types: selectedTypes,
            ratings: selectedRatings,
            resolutions: selectedResolutions,
            exclude_tags: excludeTags,
            approved_only: approvedOnly,
            audio_responsive: audioResponsive,
            hide_installed: hideInstalled,
            sidebar_open: sidebarOpen,
            apply_target: applyTarget
        })
        filterSaveProc.command = [backend, "config", "--filters-json", payload]
        filterSaveProc.running = true
    }

    function applySavedFilters(f) {
        if (!f) return
        if (f.sort && f.sort !== "balanced") sortKey = f.sort
        if (f.days !== undefined) periodDays = Number(f.days)
        if (Array.isArray(f.types)) selectedTypes = f.types
        if (Array.isArray(f.ratings) && f.ratings.length > 0) selectedRatings = f.ratings
        if (Array.isArray(f.resolutions)) selectedResolutions = f.resolutions
        if (Array.isArray(f.exclude_tags)) excludeTags = f.exclude_tags
        if (f.approved_only !== undefined) approvedOnly = !!f.approved_only
        if (f.audio_responsive !== undefined) audioResponsive = !!f.audio_responsive
        if (f.hide_installed !== undefined) hideInstalled = !!f.hide_installed
        if (f.sidebar_open !== undefined) sidebarOpen = !!f.sidebar_open
        if (f.apply_target) applyTarget = f.apply_target
    }

    function isMatureItem(item) {
        if (!item) return false
        if (String(item.rating || "").toLowerCase() === "mature") return true
        const tags = item.tags || []
        for (let i = 0; i < tags.length; i++) {
            if (String(tags[i] || "").toLowerCase() === "mature") return true
        }
        return false
    }

    function effectiveDestFor(item, forcedDest) {
        // Mature / NSFW wallpapers ALWAYS go into wallpapers/Private/, even on normal E download
        if (isMatureItem(item)) return "private"
        if (forcedDest === "private") return "private"
        if (forcedDest === "dynamic") return "dynamic"
        if (dlDestOverride === "private") return "private"
        if (dlDestOverride === "dynamic") return "dynamic"
        return "dynamic"
    }

    // --- Tab & Navigation Helpers ------------------------------------------
    function switchTab(tab, keepTabsZone) {
        openMenu = ""
        const changed = (activeTab !== tab)
        activeTab = tab
        if (tab === "installed") tabFocusIdx = 0
        else if (tab === "discover") tabFocusIdx = 1
        else if (tab === "workshop") tabFocusIdx = 2

        if (!keepTabsZone) {
            focusZone = (tab === "discover") ? "discover" : "grid"
        }
        if (typeof keyRoot !== "undefined" && keyRoot) keyRoot.forceActiveFocus()

        if (changed) {
            selectedIndex = -1
            if (tab === "installed") {
                if (installedItems.length > 0) Qt.callLater(() => selectCard(0))
                refreshInstalled()
            } else if (tab === "discover") {
                if (!discoverLoaded || discoverStale) refreshDiscover(false)
                else Qt.callLater(() => syncDiscoverSelection())
            } else if (tab === "workshop") {
                if (typeof gridScroller !== "undefined" && gridScroller) gridScroller.jumpTo(0)
                if (workshopItems.length === 0 && !loading) refreshBrowse()
                else if (workshopItems.length > 0) Qt.callLater(() => selectCard(0))
            }
        }
    }

    function openShelfInWorkshop(action) {
        if (!action) return
        if (action.sort) sortKey = action.sort
        if (action.days !== undefined) periodDays = Number(action.days)
        approvedOnly = !!action.approved_only
        searchQuery = ""
        if (typeof searchInput !== "undefined" && searchInput) searchInput.text = ""
        if (action.genre && action.genre.length > 0) {
            const exc = []
            for (let i = 0; i < allTags.length; i++) {
                if (allTags[i].toLowerCase() !== action.genre.toLowerCase()) exc.push(allTags[i])
            }
            excludeTags = exc
        }
        scheduleSaveFilters()
        activeTab = "workshop"
        tabFocusIdx = 2
        focusZone = "grid"
        selectedIndex = -1
        refreshBrowse()
    }

    function filterByTag(tag) {
        if (!tag) return
        activeTab = "workshop"
        tabFocusIdx = 2
        focusZone = "grid"
        selectOnlyTag(tag)
    }

    function selectItemObj(item, gridIdx) {
        const changed = (!selectedItem && item) || (selectedItem && (!item || selectedItem.id !== item.id))
        selectedItem = item || null
        selectedIndex = (gridIdx !== undefined && gridIdx !== null) ? gridIdx : -1
        if (item) {
            inspectorOpen = true
            if (changed && typeof detailScroller !== "undefined" && detailScroller) {
                detailScroller.jumpTo(0)
            }
        }
        dlDestOverride = "auto"
        dlMakeLoop = false
        if (selectedIndex >= 0) ensureCardVisible(selectedIndex)
    }

    function selectCard(idx) {
        if (idx < 0 || idx >= shownItems.length) {
            selectedIndex = -1
            selectedItem = null
            return
        }
        selectItemObj(shownItems[idx], idx)
    }

    function ensureCardVisible(idx) {
        if (typeof grid === "undefined" || !grid || typeof gridScroller === "undefined" || !gridScroller || gridArea.cols <= 0) return
        const row = Math.floor(idx / gridArea.cols)
        const pad = 18
        const cardTop = Math.max(0, row * grid.cellHeight - pad)
        const cardBottom = (row + 1) * grid.cellHeight + pad
        const viewTop = gridScroller.easingToTarget ? gridScroller.targetPos : grid.contentY
        const viewBottom = viewTop + grid.height
        if (cardTop < viewTop) {
            gridScroller.scrollTo(cardTop)
        } else if (cardBottom > viewBottom) {
            gridScroller.scrollTo(cardBottom - grid.height)
        }
    }

    function discoverRowItems(row) {
        if (row === 0) return discoverFeatured || []
        const sIdx = row - 1
        if (sIdx >= 0 && sIdx < discoverShelves.length) return discoverShelves[sIdx].items || []
        return []
    }

    function discoverListForRow(row) {
        if (row === 0) return (typeof heroRibbon !== "undefined") ? heroRibbon : null
        if (typeof shelfRepeater === "undefined" || !shelfRepeater) return null
        const blk = shelfRepeater.itemAt(row - 1)
        return blk ? blk.listViewItem : null
    }

    function discoverCardMetrics(row) {
        if (row === 0) {
            const cardW = 320 + 188 * 0.24
            return { cardW: cardW, stride: cardW - 26 }
        }
        return { cardW: 248, stride: 260 }
    }

    function discoverCardScreenCenterX(row, col) {
        const lv = discoverListForRow(row)
        const m = discoverCardMetrics(row)
        const contentCenter = col * m.stride + m.cardW * 0.5
        if (!lv) return contentCenter + 18
        let cx = lv.contentX
        if (row === 0 && typeof heroGlideAnim !== "undefined" && heroGlideAnim.running) {
            cx = heroGlideAnim.to
        } else if (row > 0 && typeof shelfRepeater !== "undefined" && shelfRepeater) {
            const blk = shelfRepeater.itemAt(row - 1)
            if (blk) cx = blk.effectiveContentX
        }
        return contentCenter - cx
    }

    function findClosestColInRow(row, targetScreenX) {
        const items = discoverRowItems(row)
        if (items.length <= 1) return 0
        const lv = discoverListForRow(row)
        const m = discoverCardMetrics(row)
        let curContentX = lv ? lv.contentX : -18
        if (row === 0 && typeof heroGlideAnim !== "undefined" && heroGlideAnim.running) {
            curContentX = heroGlideAnim.to
        } else if (row > 0 && typeof shelfRepeater !== "undefined" && shelfRepeater) {
            const blk = shelfRepeater.itemAt(row - 1)
            if (blk) curContentX = blk.effectiveContentX
        }
        const targetContentCenter = targetScreenX + curContentX
        const best = Math.round((targetContentCenter - m.cardW * 0.5) / m.stride)
        return Math.max(0, Math.min(items.length - 1, best))
    }

    function moveDiscoverVertical(deltaRow) {
        const maxRow = discoverShelves.length
        const nextRow = discoverRow + deltaRow
        if (nextRow < 0 || nextRow > maxRow) return
        if (discoverAnchorX < 0) {
            discoverAnchorX = discoverCardScreenCenterX(discoverRow, discoverCol)
        }
        const nextCol = findClosestColInRow(nextRow, discoverAnchorX)
        discoverRow = nextRow
        discoverCol = nextCol
        syncDiscoverSelection(true)
    }

    function scrollDiscoverToRow(row) {
        if (typeof discoverFlick === "undefined" || !discoverFlick || typeof discoverScroller === "undefined") return
        if (row <= 0) {
            discoverScroller.scrollTo(0)
            return
        }
        if (typeof shelfRepeater === "undefined" || !shelfRepeater) return
        const target = shelfRepeater.itemAt(row - 1)
        if (!target) return
        const rowTop = target.y - 22
        const rowBottom = target.y + target.height + 28
        const viewTop = discoverScroller.easingToTarget ? discoverScroller.targetPos : discoverFlick.contentY
        const viewBottom = viewTop + discoverFlick.height
        if (rowTop < viewTop) {
            discoverScroller.scrollTo(Math.max(0, rowTop))
        } else if (rowBottom > viewBottom) {
            discoverScroller.scrollTo(Math.max(0, rowBottom - discoverFlick.height))
        }
    }

    function syncDiscoverSelection(minimalNudge) {
        const maxRow = discoverShelves.length
        if (discoverRow < 0) discoverRow = 0
        if (discoverRow > maxRow) discoverRow = maxRow
        let rowItems = discoverRowItems(discoverRow)
        if (rowItems.length === 0 && maxRow > 0) {
            for (let r = 0; r <= maxRow; r++) {
                const cand = discoverRowItems(r)
                if (cand.length > 0) { discoverRow = r; rowItems = cand; break }
            }
        }
        if (rowItems.length === 0) return
        if (discoverCol < 0) discoverCol = 0
        if (discoverCol >= rowItems.length) discoverCol = rowItems.length - 1
        selectItemObj(rowItems[discoverCol], -1)
        revealDiscoverCard(discoverRow, discoverCol, !!minimalNudge)
        scrollDiscoverToRow(discoverRow)
    }

    function scrollSidebarToItem(item) {
        if (!item || typeof filterFlick === "undefined" || !filterFlick || typeof filterScroller === "undefined") return
        const pt = item.mapToItem(filterCol, 0, 0)
        const pad = 28
        const top = Math.max(0, pt.y - pad)
        const bottom = pt.y + item.height + pad
        const viewTop = filterScroller.easingToTarget ? filterScroller.targetPos : filterFlick.contentY
        const viewBottom = viewTop + filterFlick.height
        if (top < viewTop) {
            filterScroller.scrollTo(top)
        } else if (bottom > viewBottom) {
            filterScroller.scrollTo(bottom - filterFlick.height)
        }
    }

    function scrollInspectorToItem(item) {
        if (!item || typeof detailFlick === "undefined" || !detailFlick || typeof detailScroller === "undefined") return
        const pt = item.mapToItem(detailCol, 0, 0)
        const pad = 24
        const top = Math.max(0, pt.y - pad)
        const bottom = pt.y + item.height + pad
        const viewTop = detailScroller.easingToTarget ? detailScroller.targetPos : detailFlick.contentY
        const viewBottom = viewTop + detailFlick.height
        if (top < viewTop) {
            detailScroller.scrollTo(top)
        } else if (bottom > viewBottom) {
            detailScroller.scrollTo(bottom - detailFlick.height)
        }
    }

    function openSortMenu() {
        let idx = 0
        for (let i = 0; i < sortOptions.length; i++) {
            if (sortOptions[i].key === sortKey) { idx = i; break }
        }
        menuFocusIdx = idx
        openMenu = "sort"
    }

    function openPeriodMenu() {
        let idx = 0
        for (let i = 0; i < periodOptions.length; i++) {
            if (periodOptions[i].days === periodDays) { idx = i; break }
        }
        menuFocusIdx = idx
        openMenu = "period"
    }

    function activateSidebarItem(idx) {
        if (idx < 0 || idx >= sidebarItems.length) return
        const entry = sidebarItems[idx]
        if (entry.kind === "approved") {
            approvedOnly = !approvedOnly
            scheduleSaveFilters()
            refreshBrowse()
        } else if (entry.kind === "audio") {
            audioResponsive = !audioResponsive
            scheduleSaveFilters()
            refreshBrowse()
        } else if (entry.kind === "hide_sub") {
            hideInstalled = !hideInstalled
            discoverStale = true
            scheduleSaveFilters()
            refreshBrowse()
        } else if (entry.kind === "type") {
            toggleType(entry.key)
        } else if (entry.kind === "rating") {
            toggleRating(entry.key)
        } else if (entry.kind === "res_toggle") {
            resSectionOpen = !resSectionOpen
        } else if (entry.kind === "res") {
            toggleResolution(entry.key)
        } else if (entry.kind === "tags_toggle") {
            tagsSectionOpen = !tagsSectionOpen
        } else if (entry.kind === "tag") {
            toggleTag(entry.key)
        }
    }

    function toolbarItemList() {
        if (activeTab === "installed") return ["search"]
        const items = ["filters", "search", "sort"]
        if (sortKey === "trend") items.push("period")
        items.push("reset")
        return items
    }

    function activateToolbarItem(kind) {
        if (kind === "filters") {
            sidebarOpen = !sidebarOpen
            scheduleSaveFilters()
        } else if (kind === "search") {
            searchInput.forceActiveFocus()
            searchInput.selectAll()
        } else if (kind === "sort") {
            if (openMenu === "sort") openMenu = ""
            else openSortMenu()
        } else if (kind === "period") {
            if (openMenu === "period") openMenu = ""
            else openPeriodMenu()
        } else if (kind === "reset") {
            resetFilters()
        }
    }

    function inspectorRows() {
        if (!selectedItem) return []
        const rows = []
        if (!selectedItem.installed) {
            if (!isMatureItem(selectedItem)) rows.push("folder")
            rows.push("loop")
            rows.push("download")
            if (!isMatureItem(selectedItem) && effectiveDestFor(selectedItem, "") !== "private") {
                rows.push("download_private")
            }
        } else {
            rows.push("delete")
        }
        rows.push("steam")
        return rows
    }

    function cycleFolder(step) {
        const opts = ["auto", "dynamic", "private"]
        const idx = Math.max(0, opts.indexOf(dlDestOverride))
        dlDestOverride = opts[(idx + opts.length + step) % opts.length]
    }

    function downloadOrNotify(item, forcedDest) {
        if (!item) return
        if (item.installed) {
            const where = item.installed_bucket === "private" ? "Private/" : "Dynamic/"
            showToast("Already downloaded in wallpapers/" + where, false)
            return
        }
        const destArg = forcedDest || ""
        if (!item.steam_local && !steamAuthed) {
            pendingDownloadItem = item
            pendingDownloadDest = destArg
            openAccountModal(true)
            return
        }
        startDownload(item, false, destArg)
    }

    function openAccountModal(autoStartQr) {
        openMenu = ""
        settingsOpen = true
        qrAutoRetries = 0
        refreshStatus()
        if ((autoStartQr || !steamAuthed) && downloaderKind === "depotdownloader") {
            startQrAuth()
        }
    }

    function closeAccountModal() {
        stopQrAuth()
        settingsOpen = false
        pendingDownloadItem = null
        pendingDownloadDest = ""
        if (typeof keyRoot !== "undefined" && keyRoot) keyRoot.forceActiveFocus()
    }

    function startQrAuth() {
        if (downloaderKind !== "depotdownloader") {
            qrStage = "error"
            qrError = "DepotDownloader not installed — run ./install.sh first."
            return
        }
        qrCountdownAnim.stop()
        qrProgress = 0.0
        qrSeq = 0
        qrActive = true
        qrStage = "connecting"
        qrSvgPath = ""
        qrError = ""
        qrMessage = "Connecting to Steam…"
        if (authQrProc.running) {
            // Wait for old process to exit cleanly before spawning a new one (prevents same-tick restart race)
            qrRestartPending = true
            authQrProc.running = false
        } else {
            qrRestartPending = false
            authQrProc.command = [backend, "auth-qr"]
            authQrProc.running = true
        }
    }

    function stopQrAuth() {
        qrRestartPending = false
        qrCountdownAnim.stop()
        qrProgress = 0.0
        if (authQrProc.running) authQrProc.running = false
        qrActive = false
        qrStage = ""
        qrSvgPath = ""
        qrMessage = ""
        qrError = ""
        qrSeq = 0
    }

    function signOutSteam() {
        if (logoutProc.running) return
        stopQrAuth()
        logoutProc.command = [backend, "logout"]
        logoutProc.running = true
    }

    function handleAuthQrEvent(line) {
        const t = line.trim()
        if (!t) return
        try {
            const ev = JSON.parse(t)
            if (ev.event === "status") {
                qrStage = ev.stage || "connecting"
                qrMessage = ev.message || "Connecting to Steam…"
                if (ev.user) steamUser = ev.user
                if (qrStage === "verifying") qrCountdownAnim.stop()
            } else if (ev.event === "qr") {
                qrAutoRetries = 0
                qrStage = "ready"
                qrSeq = ev.seq || (qrSeq + 1)
                qrSvgPath = ev.svg_path || ""
                qrMessage = ev.message || "Scan with Steam Mobile App"
                qrError = ""
                qrCountdownAnim.duration = Math.max(8000, (ev.ttl || 22) * 1000)
                qrCountdownAnim.restart()
            } else if (ev.event === "done") {
                qrCountdownAnim.stop()
                qrProgress = 0.0
                steamAuthed = true
                if (ev.user) steamUser = ev.user
                qrActive = false
                qrStage = ""
                qrSvgPath = ""
                qrError = ""
                qrSeq = 0
                settingsOpen = false
                showToast(ev.message || ("Signed in as " + steamUser), false)
                refreshStatus()
                if (typeof keyRoot !== "undefined" && keyRoot) keyRoot.forceActiveFocus()
                const resume = pendingDownloadItem
                const resumeDest = pendingDownloadDest
                pendingDownloadItem = null
                pendingDownloadDest = ""
                if (resume) {
                    Qt.callLater(() => startDownload(resume, false, resumeDest))
                } else if (pendingSyncCount > 0 && !syncProc.running) {
                    Qt.callLater(() => startManifestSync())
                }
            } else if (ev.event === "error") {
                qrCountdownAnim.stop()
                qrProgress = 0.0
                qrSvgPath = ""
                if (ev.code === "qr_expired" && settingsOpen && qrAutoRetries < 3) {
                    qrAutoRetries++
                    qrStage = "connecting"
                    qrMessage = "Refreshing expired QR session…"
                    Qt.callLater(() => startQrAuth())
                    return
                }
                qrActive = false
                qrStage = "error"
                qrError = ev.message || "Steam sign-in failed"
            }
        } catch (e) {}
    }

    function activateInspectorRow(kind) {
        if (!selectedItem) return
        if (kind === "folder") {
            cycleFolder(1)
        } else if (kind === "loop") {
            dlMakeLoop = !dlMakeLoop
        } else if (kind === "download") {
            downloadOrNotify(selectedItem, "")
        } else if (kind === "download_private") {
            downloadOrNotify(selectedItem, "private")
        } else if (kind === "delete") {
            deleteInstalled(selectedItem)
        } else if (kind === "steam") {
            openInSteam(selectedItem)
        }
    }

    // --- Backend Requests --------------------------------------------------
    function refreshDiscover(forceRefresh) {
        if (discoverProc.running) return
        discoverLoading = true
        discoverError = ""
        discoverStale = false
        discoverProc.command = [
            backend, "discover",
            "--types", selectedTypes.join(","),
            "--resolutions", selectedResolutions.join(","),
            "--ratings", selectedRatings.join(","),
            "--exclude-tags", excludeTags.join(","),
            "--hide-installed", hideInstalled ? "1" : "0",
            "--refresh", forceRefresh ? "1" : "0"
        ]
        discoverProc.running = true
    }

    function fetchPage(page, append) {
        const targetPage = Math.max(1, page)
        if (browseProc.running) {
            pendingBrowse = true
            pendingAppend = !!append
            currentPage = targetPage
            browseProc.running = false
            return
        }
        currentPage = targetPage
        loadingMore = !!append
        loading = !append
        errorText = ""
        if (!append) selectedIndex = -1
        browseProc.command = [
            backend, "browse",
            "--query", searchQuery.trim(),
            "--sort", sortKey,
            "--days", String(periodDays),
            "--types", selectedTypes.join(","),
            "--resolutions", selectedResolutions.join(","),
            "--ratings", selectedRatings.join(","),
            "--exclude-tags", excludeTags.join(","),
            "--approved", approvedOnly ? "1" : "0",
            "--audio-responsive", audioResponsive ? "1" : "0",
            "--hide-installed", hideInstalled ? "1" : "0",
            "--page", String(targetPage),
            "--per-page", "30"
        ]
        browseProc.running = true
    }

    function refreshBrowse() {
        fetchPage(1, false)
    }

    function loadMore() {
        if (activeTab !== "workshop" || loading || loadingMore || !hasMore) return
        fetchPage(currentPage + 1, true)
    }

    function refreshStatus() {
        if (statusProc.running) return
        statusProc.command = [backend, "status"]
        statusProc.running = true
    }

    function refreshInstalled() {
        if (installedProc.running) return
        installedProc.command = [backend, "installed"]
        installedProc.running = true
    }

    function saveSettings(user, apiKey, autoPriv, stripAud) {
        if (configProc.running) return
        const cmd = [
            backend, "config",
            "--steam-user", user,
            "--auto-private", autoPriv ? "1" : "0",
            "--strip-audio", stripAud ? "1" : "0"
        ]
        if (apiKey !== null && apiKey !== undefined) {
            cmd.push("--api-key", apiKey)
        }
        configProc.command = cmd
        configProc.running = true
    }

    function startDownload(item, applyAfter, forcedDest) {
        if (!item || dlProc.running) return
        const dest = effectiveDestFor(item, forcedDest || "")
        activeDownloadDest = dest
        dlId = item.id
        dlStage = "downloading"
        dlMessage = item.steam_local
                    ? (dest === "private" ? "Importing to Private…" : "Importing from Steam…")
                    : (dest === "private" ? "Downloading to Private…" : "Starting download…")
        dlPercent = -1
        dlProc.command = [
            backend, "download", item.id,
            "--dest", dest,
            "--title", item.title || "",
            "--rating", item.rating || "Everyone",
            "--author", item.author || "",
            "--resolution", item.resolution || "",
            "--preview-url", item.preview_url || "",
            "--target", applyTarget,
            "--loop", dlMakeLoop ? "1" : "0",
            "--apply", applyAfter ? "1" : "0"
        ]
        dlProc.running = true
    }

    function applyInstalled(item) {
        if (!item || !item.installed_path) return
        applyProc.command = [wallpaperBin, "set", item.installed_path, "--target", applyTarget]
        applyProc.startDetached()
        const tgt = applyTarget === "both" ? "Desktop & Lock" : (applyTarget === "lock" ? "Lock & Login" : "Desktop")
        showToast("Applied to " + tgt + ": " + item.title, false)
    }

    function deleteInstalled(item) {
        if (!item || !item.installed || deleteProc.running) return
        deleteProc.command = [backend, "delete", item.id]
        deleteProc.running = true
    }

    function openInSteam(item) {
        if (!item) return
        openProc.command = ["xdg-open", "steam://url/CommunityFilePage/" + item.id]
        openProc.startDetached()
        showToast("Opening in Steam…", false)
    }

    function launchTerminalLogin() {
        stopQrAuth()
        loginTermProc.command = [
            "bash", "-c",
            "if command -v alacritty >/dev/null 2>&1; then exec alacritty -T 'Sencium Workshop Setup' -e \"$1\" login --user \"$2\"; " +
            "elif command -v konsole >/dev/null 2>&1; then exec konsole -e \"$1\" login --user \"$2\"; " +
            "else exec xdg-terminal-exec \"$1\" login --user \"$2\"; fi",
            "--", backend, root.steamUser
        ]
        loginTermProc.startDetached()
        showToast("Opened terminal for Steam Guard login", false)
    }

    function importFromSteam() {
        if (importProc.running) return
        importingSteam = true
        importProc.command = [backend, "import-steam", "--dest", "auto"]
        importProc.running = true
    }

    function openLocalSwitcher() {
        switchProc.command = [switcherBin, "wallpaper"]
        switchProc.startDetached()
    }

    function patchListInstalled(list, wid, installed, path, bucket) {
        const out = []
        for (let i = 0; i < list.length; i++) {
            const it = list[i]
            if (it.id === wid) {
                out.push(Object.assign({}, it, {
                    installed: installed,
                    installed_path: path || "",
                    installed_bucket: bucket || ""
                }))
            } else {
                out.push(it)
            }
        }
        return out
    }

    function updateItemInstalled(wid, installed, path, bucket) {
        workshopItems = patchListInstalled(workshopItems, wid, installed, path, bucket)
        discoverFeatured = patchListInstalled(discoverFeatured, wid, installed, path, bucket)
        const nextShelves = []
        for (let s = 0; s < discoverShelves.length; s++) {
            const sh = discoverShelves[s]
            nextShelves.push(Object.assign({}, sh, {
                items: patchListInstalled(sh.items || [], wid, installed, path, bucket)
            }))
        }
        discoverShelves = nextShelves

        if (selectedItem && selectedItem.id === wid) {
            selectedItem = Object.assign({}, selectedItem, {
                installed: installed,
                installed_path: path || "",
                installed_bucket: bucket || ""
            })
        }

        if (!installed) {
            const rem = []
            for (let j = 0; j < installedItems.length; j++) {
                if (installedItems[j].id !== wid) rem.push(installedItems[j])
            }
            installedItems = rem
            if (activeTab === "installed" && selectedIndex >= installedItems.length) {
                selectedIndex = installedItems.length - 1
                selectedItem = selectedIndex >= 0 ? installedItems[selectedIndex] : null
            }
        }
    }

    function handleDownloadEvent(line) {
        const t = line.trim()
        if (!t) return
        try {
            const ev = JSON.parse(t)
            if (ev.event === "status") {
                dlStage = ev.stage || "downloading"
                dlMessage = ev.message || "Working…"
            } else if (ev.event === "progress") {
                dlStage = "downloading"
                dlPercent = ev.percent !== undefined ? Number(ev.percent) : -1
                dlMessage = ev.message || ("Downloading " + Math.round(dlPercent) + "%")
            } else if (ev.event === "done") {
                updateItemInstalled(ev.id, true, ev.path, ev.bucket)
                const where = ev.bucket === "private" ? "Private" : "Dynamic"
                showToast(ev.applied ? ("Downloaded & applied (" + where + ")") : ("Saved to wallpapers/" + where), false)
                dlId = ""
                dlStage = ""
                dlMessage = ""
                dlPercent = -1
                refreshStatus()
                refreshInstalled()
            } else if (ev.event === "error") {
                const code = ev.code || "failed"
                showToast(ev.message || "Download failed", true)
                if (code === "no_downloader" || code === "auth_required") {
                    if (code === "auth_required") {
                        steamAuthed = false
                        pendingDownloadItem = selectedItem
                        pendingDownloadDest = activeDownloadDest
                    }
                    openAccountModal(true)
                }
                dlId = ""
                dlStage = ""
                dlMessage = ""
                dlPercent = -1
            }
        } catch (e) {}
    }

    function startManifestSync() {
        if (syncProc.running || pendingSyncCount <= 0) return
        autoSyncTriggered = true
        syncingManifest = true
        syncProc.command = [backend, "sync", "--json"]
        syncProc.running = true
    }

    function handleSyncEvent(line) {
        const t = line.trim()
        if (!t) return
        try {
            const ev = JSON.parse(t)
            if (ev.event === "sync_start") {
                showToast("Restoring " + ev.total + " Workshop wallpaper(s) from dotfiles…", false)
            } else if (ev.event === "sync_item_done") {
                updateItemInstalled(ev.id, true, ev.path, ev.bucket)
                if (pendingSyncCount > 0) pendingSyncCount--
            } else if (ev.event === "sync_done") {
                syncingManifest = false
                if (ev.synced > 0) {
                    showToast("Restored " + ev.synced + " Workshop wallpaper(s) automatically", false)
                    refreshInstalled()
                    refreshStatus()
                }
            }
        } catch (e) {}
    }

    function close() {
        stopQrAuth()
        Qt.quit()
    }

    // --- Backend Processes -------------------------------------------------
    Process {
        id: statusProc
        command: [root.backend, "status"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.downloaderKind = d.downloader || ""
                    root.steamUser = d.steam_user || ""
                    root.steamAuthed = !!d.authenticated
                    root.hasApiKey = !!d.has_api_key
                    root.apiKeyMasked = d.api_key_masked || ""
                    root.steamLocalCount = d.steam_local_count || 0
                    root.installedCount = d.installed_count || 0
                    root.pendingSyncCount = d.pending_sync_count || 0
                    root.autoPrivateMature = d.auto_private_mature !== undefined ? !!d.auto_private_mature : true
                    root.stripAudio = d.strip_audio !== undefined ? !!d.strip_audio : true
                    if (root.pendingSyncCount > 0 && root.steamAuthed && !root.autoSyncTriggered && !syncProc.running) {
                        Qt.callLater(() => root.startManifestSync())
                    }
                    if (!root.bootReady) {
                        if (d.filters) root.applySavedFilters(d.filters)
                        root.bootReady = true
                        root.refreshDiscover(false)
                        root.refreshInstalled()
                    }
                } catch (e) {
                    if (!root.bootReady) {
                        root.bootReady = true
                        root.refreshDiscover(false)
                    }
                }
            }
        }
    }

    Timer {
        interval: 900
        running: !root.bootReady
        repeat: false
        onTriggered: {
            if (!root.bootReady) {
                root.bootReady = true
                root.refreshDiscover(false)
                root.refreshInstalled()
            }
        }
    }

    Process {
        id: discoverProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.discoverLoading = false
                try {
                    const d = JSON.parse(this.text)
                    if (!d.ok) {
                        root.discoverError = d.error || "Failed to load Discover feed"
                        return
                    }
                    root.discoverFeatured = d.featured || []
                    root.discoverShelves = d.shelves || []
                    root.discoverLoaded = true
                    if (root.activeTab === "discover") {
                        Qt.callLater(() => root.syncDiscoverSelection())
                    }
                } catch (e) {
                    root.discoverError = "Invalid Discover response"
                }
            }
        }
    }

    Process {
        id: configProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.downloaderKind = d.downloader || ""
                    root.steamUser = d.steam_user || ""
                    root.hasApiKey = !!d.has_api_key
                    root.apiKeyMasked = d.api_key_masked || ""
                    root.autoPrivateMature = !!d.auto_private_mature
                    root.stripAudio = !!d.strip_audio
                    root.showToast("Settings saved", false)
                } catch (e) {}
            }
        }
    }

    Process { id: filterSaveProc; running: false }

    Timer {
        id: saveFiltersTimer
        interval: 280
        repeat: false
        onTriggered: root.persistFiltersNow()
    }

    Process {
        id: installedProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.ok && d.items) {
                        root.installedItems = d.items
                        root.installedCount = d.items.length
                        if (root.activeTab === "installed" && root.selectedIndex < 0 && d.items.length > 0) {
                            Qt.callLater(() => root.selectCard(0))
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: browseProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.pendingBrowse) return
                const wasAppend = root.loadingMore
                root.loading = false
                root.loadingMore = false
                try {
                    const d = JSON.parse(this.text)
                    if (!d.ok) {
                        root.errorText = d.error || "Failed to load Workshop items"
                        if (!wasAppend) root.workshopItems = []
                        root.hasMore = false
                        return
                    }
                    root.totalCount = d.total || 0
                    root.hasMore = !!d.has_more
                    const incoming = d.items || []
                    if (wasAppend && root.currentPage > 1 && root.workshopItems.length > 0) {
                        const seen = {}
                        const merged = []
                        for (let i = 0; i < root.workshopItems.length; i++) {
                            seen[root.workshopItems[i].id] = true
                            merged.push(root.workshopItems[i])
                        }
                        for (let j = 0; j < incoming.length; j++) {
                            if (!seen[incoming[j].id]) merged.push(incoming[j])
                        }
                        root.workshopItems = merged
                    } else {
                        root.workshopItems = incoming
                        if (typeof gridScroller !== "undefined" && gridScroller) gridScroller.jumpTo(0)
                        if (root.activeTab === "workshop" && incoming.length > 0) {
                            Qt.callLater(() => root.selectCard(0))
                        }
                    }
                } catch (e) {
                    root.errorText = "Invalid response from workshop backend"
                }
            }
        }
        onExited: {
            if (root.pendingBrowse) {
                const ap = root.pendingAppend
                const pg = root.currentPage
                root.pendingBrowse = false
                root.pendingAppend = false
                Qt.callLater(() => root.fetchPage(pg, ap))
            }
        }
    }

    Process {
        id: dlProc
        running: false
        stdout: SplitParser { onRead: data => root.handleDownloadEvent(data) }
        onExited: {
            if (root.dlId.length > 0) {
                root.dlId = ""
                root.dlStage = ""
                root.dlMessage = ""
                root.dlPercent = -1
            }
        }
    }

    Process {
        id: deleteProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.ok) {
                        root.updateItemInstalled(d.id, false, "", "")
                        root.showToast("Removed from library", false)
                        root.refreshStatus()
                    } else {
                        root.showToast(d.error || "Could not delete", true)
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: importProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.importingSteam = false
                try {
                    const d = JSON.parse(this.text)
                    if (d.ok) {
                        root.showToast("Imported " + d.imported + " video(s) from Steam", false)
                        root.refreshStatus()
                        root.refreshInstalled()
                        if (root.activeTab === "workshop") root.refreshBrowse()
                    } else {
                        root.showToast(d.error || "Import failed", true)
                    }
                } catch (e) {
                    root.showToast("Import failed", true)
                }
            }
        }
    }

    Process {
        id: authQrProc
        running: false
        stdout: SplitParser { onRead: data => root.handleAuthQrEvent(data) }
        onExited: {
            if (root.qrRestartPending) {
                root.qrRestartPending = false
                if (root.settingsOpen) {
                    Qt.callLater(() => {
                        authQrProc.command = [root.backend, "auth-qr"]
                        authQrProc.running = true
                    })
                }
                return
            }
            if (root.qrActive && root.qrStage !== "error") {
                qrCountdownAnim.stop()
                root.qrProgress = 0.0
                // Never leave a dead/frozen QR SVG on screen after the process exits
                root.qrSvgPath = ""
                root.qrActive = false
                root.qrStage = "error"
                root.qrError = "QR session expired — click Try Again"
            }
        }
    }

    NumberAnimation {
        id: qrCountdownAnim
        target: root
        property: "qrProgress"
        from: 1.0
        to: 0.0
        duration: 22000
    }

    Process {
        id: logoutProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.steamAuthed = false
                root.showToast("Signed out of Steam", false)
                root.refreshStatus()
                if (root.settingsOpen && root.downloaderKind === "depotdownloader") {
                    root.startQrAuth()
                }
            }
        }
    }

    Process {
        id: syncProc
        running: false
        stdout: SplitParser { onRead: data => root.handleSyncEvent(data) }
        onExited: root.syncingManifest = false
    }

    Process { id: applyProc }
    Process { id: openProc }
    Process { id: loginTermProc }
    Process { id: switchProc }

    Timer {
        id: toastTimer
        interval: 3200
        repeat: false
        onTriggered: root.toastText = ""
    }

    Timer {
        interval: 2500
        running: root.settingsOpen && !root.qrActive
        repeat: true
        onTriggered: root.refreshStatus()
    }

    // --- Standalone Resizable Desktop Window -------------------------------
    FloatingWindow {
        id: appWin
        title: "Wallpaper Workshop"
        implicitWidth: 1460
        implicitHeight: 900
        minimumSize: Qt.size(960, 580)
        color: root.tBg
        onClosed: Qt.quit()

        Item {
            id: keyRoot
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()

            Rectangle {
                id: shellFrame
                anchors.fill: parent
                color: root.tBg
                clip: true

                // Subtle top specular hairline
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: 36; anchors.rightMargin: 36
                    height: 1; z: 30
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: root.tBorderStrong }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // Sweeping 2px activity indicator
                Item {
                    visible: root.isBusy
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: 2; z: 35; clip: true
                    Rectangle {
                        width: Math.max(160, shellFrame.width * 0.22)
                        height: 2; color: root.tAccent
                        SequentialAnimation on x {
                            running: root.isBusy
                            loops: Animation.Infinite
                            NumberAnimation { from: -260; to: shellFrame.width + 60; duration: 960; easing.type: Easing.InOutCubic }
                        }
                    }
                }

                // Dismiss open dropdown when clicking anywhere outside
                MouseArea {
                    anchors.fill: parent
                    visible: root.openMenu.length > 0
                    z: 45
                    onClicked: {
                        root.openMenu = ""
                        keyRoot.forceActiveFocus()
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // === 1. TOP TAB HEADER (EXACT WP ENGINE: Installed | Discover | Workshop) ===
                    Rectangle {
                        id: headerBar
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54
                        color: Qt.rgba(root.tView.r, root.tView.g, root.tView.b, 0.92)
                        z: 20

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            // Sencium Slanted Brand Mark
                            Row {
                                spacing: 9
                                Layout.alignment: Qt.AlignVCenter
                                Rectangle {
                                    width: 6; height: 18
                                    color: root.tAccent
                                    anchors.verticalCenter: parent.verticalCenter
                                    transform: Matrix4x4 {
                                        matrix: Qt.matrix4x4(1, -0.24, 0, 2.2,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                    }
                                }
                                Text {
                                    text: "WORKSHOP"
                                    color: root.tFg
                                    font.family: root.fontSans
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.8
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            SlantedDivider {
                                Layout.alignment: Qt.AlignVCenter
                                lineColor: root.tBorderStrong
                            }

                            // SW Switcher Architectural Slanted Tab Dock
                            Item {
                                id: tabDock
                                Layout.alignment: Qt.AlignVCenter
                                readonly property int dockH: 38
                                readonly property real dockSlant: dockH * 0.24
                                Layout.preferredHeight: dockH
                                Layout.preferredWidth: tabDockRow.implicitWidth + 18 + dockSlant

                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        fillColor: root.focusZone === "tabs" ? root.tGlassStrong : root.tGlass
                                        strokeColor: root.focusZone === "tabs" ? "#99ffffff" : root.tBorder
                                        strokeWidth: root.focusZone === "tabs" ? 1.4 : 1.0
                                        joinStyle: ShapePath.BevelJoin
                                        startX: tabDock.dockSlant + 0.5; startY: 0.5
                                        PathLine { x: tabDock.width - 0.5; y: 0.5 }
                                        PathLine { x: tabDock.width - tabDock.dockSlant - 0.5; y: tabDock.dockH - 0.5 }
                                        PathLine { x: 0.5; y: tabDock.dockH - 0.5 }
                                        PathLine { x: tabDock.dockSlant + 0.5; y: 0.5 }
                                    }
                                }

                                Row {
                                    id: tabDockRow
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Repeater {
                                        model: root.navTabs
                                        SlantedButton {
                                            id: navBtn
                                            required property var modelData
                                            required property int index
                                            height: 28
                                            padH: 22
                                            ghost: true
                                            active: root.activeTab === modelData.key
                                            focused: root.focusZone === "tabs" && root.tabFocusIdx === index
                                            text: modelData.label
                                            badgeText: (modelData.key === "installed" && root.installedCount > 0)
                                                       ? String(root.installedCount) : ""
                                            fontSans: root.fontSans
                                            fontMono: root.fontMono
                                            accentColor: root.tAccent
                                            accentTextColor: root.tOnAccent
                                            fgColor: root.tFg
                                            mutedColor: root.tMuted
                                            dimColor: root.tDim
                                            hoverColor: root.tHover
                                            borderColor: root.tBorder
                                            borderStrongColor: root.tBorderStrong
                                            onClicked: root.switchTab(navBtn.modelData.key, false)
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Local SW Switcher shortcut (Tab focus idx 3)
                            SlantedButton {
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 18
                                focused: root.focusZone === "tabs" && root.tabFocusIdx === 3
                                text: "Switcher"
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tMuted
                                glassColor: root.tGlass
                                borderColor: root.tBorder
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: root.openLocalSwitcher()
                            }

                            // Steam Account / Sign-In Slanted Pill (Tab focus idx 4)
                            SlantedButton {
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 18
                                focused: root.focusZone === "tabs" && root.tabFocusIdx === 4
                                dotColor: root.steamAuthed ? "#34d399" : "#f59e0b"
                                text: root.steamAuthed ? (root.steamUser || "Steam") : "Sign in"
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tFg
                                glassColor: root.settingsOpen ? root.tHover : root.tGlass
                                borderColor: root.settingsOpen ? root.tAccent : root.tBorder
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: {
                                    if (root.settingsOpen) root.closeAccountModal()
                                    else root.openAccountModal(false)
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 1; color: root.tBorder
                        }
                    }

                    // === 2. WP ENGINE SUB-TOOLBAR (Filter Results · Search · Sort By · Reset Filters) ===
                    // Shown on Workshop & Installed (NOT on Discover, matching real Wallpaper Engine!)
                    Rectangle {
                        id: subToolbar
                        visible: root.activeTab === "workshop" || root.activeTab === "installed"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        color: Qt.rgba(root.tView.r, root.tView.g, root.tView.b, 0.62)
                        z: 18

                        readonly property var tbKinds: root.toolbarItemList()
                        readonly property string focusedKind: (root.focusZone === "toolbar" && root.toolbarFocusIdx >= 0 && root.toolbarFocusIdx < tbKinds.length)
                                                              ? tbKinds[root.toolbarFocusIdx] : ""

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 16
                            spacing: 9

                            // 1) Filter Results Toggle Button (Exact WP Engine far-left spot!)
                            SlantedButton {
                                visible: root.activeTab === "workshop"
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 18
                                active: root.sidebarOpen
                                focused: subToolbar.focusedKind === "filters"
                                prefixText: root.sidebarOpen ? "◂" : "▸"
                                text: "Filter Results"
                                badgeText: root.activeFilterCount > 0 ? String(root.activeFilterCount) : ""
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tFg
                                glassColor: root.tGlass
                                borderColor: root.tBorderStrong
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: {
                                    root.sidebarOpen = !root.sidebarOpen
                                    root.scheduleSaveFilters()
                                }
                            }

                            // 2) Search Box (Exact WP Engine position right after Filter Results)
                            Item {
                                id: searchBox
                                Layout.preferredWidth: root.activeTab === "workshop" ? 300 : 340
                                Layout.minimumWidth: 180
                                Layout.preferredHeight: 32
                                Layout.alignment: Qt.AlignVCenter
                                readonly property real slant: height * 0.24
                                readonly property bool kbFocused: subToolbar.focusedKind === "search"

                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        fillColor: root.tGlassStrong
                                        strokeColor: (searchInput.activeFocus || searchBox.kbFocused) ? "#ffffff" : root.tBorder
                                        strokeWidth: (searchInput.activeFocus || searchBox.kbFocused) ? 1.6 : 1.0
                                        joinStyle: ShapePath.BevelJoin
                                        startX: searchBox.slant + 0.5; startY: 0.5
                                        PathLine { x: searchBox.width - 0.5; y: 0.5 }
                                        PathLine { x: searchBox.width - searchBox.slant - 0.5; y: searchBox.height - 0.5 }
                                        PathLine { x: 0.5; y: searchBox.height - 0.5 }
                                        PathLine { x: searchBox.slant + 0.5; y: 0.5 }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 15
                                    anchors.rightMargin: 14
                                    spacing: 7

                                    Text {
                                        text: "/"
                                        color: root.tDim
                                        font.family: root.fontMono
                                        font.pixelSize: 11
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        color: root.tFg
                                        selectionColor: Qt.rgba(root.tAccent.r, root.tAccent.g, root.tAccent.b, 0.28)
                                        font.family: root.fontSans
                                        font.pixelSize: 12
                                        clip: true
                                        text: root.searchQuery
                                        onTextChanged: if (root.searchQuery !== text) root.searchQuery = text
                                        Keys.onReturnPressed: {
                                            if (root.activeTab === "workshop") root.refreshBrowse()
                                            root.focusZone = "grid"
                                            keyRoot.forceActiveFocus()
                                        }
                                        Keys.onEnterPressed: {
                                            if (root.activeTab === "workshop") root.refreshBrowse()
                                            root.focusZone = "grid"
                                            keyRoot.forceActiveFocus()
                                        }
                                        Keys.onEscapePressed: {
                                            root.focusZone = "grid"
                                            keyRoot.forceActiveFocus()
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: !searchInput.text && !searchInput.activeFocus
                                            text: root.activeTab === "installed" ? "Search installed…" : "Search…"
                                            color: root.tDim
                                            font: searchInput.font
                                        }
                                    }

                                    Text {
                                        visible: root.searchQuery.length > 0
                                        text: "×"
                                        color: root.tMuted
                                        font.pixelSize: 14
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.searchQuery = ""
                                                searchInput.text = ""
                                                if (root.activeTab === "workshop") root.refreshBrowse()
                                            }
                                        }
                                    }
                                }
                            }

                            // 3) Sort By Dropdown (Exact WP Engine: Popular / Top Rated / Most Subscribed / Newest / Last Updated)
                            SlantedButton {
                                id: sortMenuBtn
                                visible: root.activeTab === "workshop"
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 18
                                focused: subToolbar.focusedKind === "sort"
                                prefixText: "Sort By:"
                                text: root.currentSortLabel
                                suffixText: "▾"
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tFg
                                dimColor: root.tDim
                                glassColor: root.openMenu === "sort" ? root.tHover : root.tGlass
                                borderColor: root.openMenu === "sort" ? root.tBorderStrong : root.tBorder
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: {
                                    keyRoot.forceActiveFocus()
                                    if (root.openMenu === "sort") root.openMenu = ""
                                    else root.openSortMenu()
                                }
                            }

                            // Period Dropdown (shown when Sort By = Popular)
                            SlantedButton {
                                id: periodMenuBtn
                                visible: root.activeTab === "workshop" && root.sortKey === "trend"
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 16
                                mono: true
                                focused: subToolbar.focusedKind === "period"
                                text: root.currentPeriodLabel
                                suffixText: "▾"
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tMuted
                                dimColor: root.tDim
                                glassColor: root.openMenu === "period" ? root.tHover : root.tGlass
                                borderColor: root.openMenu === "period" ? root.tBorderStrong : root.tBorder
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: {
                                    keyRoot.forceActiveFocus()
                                    if (root.openMenu === "period") root.openMenu = ""
                                    else root.openPeriodMenu()
                                }
                            }

                            // 4) Reset Filters Button (Exact WP Engine toolbar button!)
                            SlantedButton {
                                visible: root.activeTab === "workshop"
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                padH: 16
                                focused: subToolbar.focusedKind === "reset"
                                text: "Reset Filters"
                                fontSans: root.fontSans
                                fontMono: root.fontMono
                                accentColor: root.tAccent
                                accentTextColor: root.tOnAccent
                                fgColor: root.tMuted
                                glassColor: root.tGlass
                                borderColor: root.tBorder
                                borderStrongColor: root.tBorderStrong
                                hoverColor: root.tHover
                                onClicked: root.resetFilters()
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.activeTab === "workshop"
                                      ? (root.totalCount > 0 ? root.formatCount(root.totalCount) + " results" : "")
                                      : (root.shownItems.length + " installed")
                                color: root.tDim
                                font.family: root.fontMono
                                font.pixelSize: 10
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 1; color: root.tBorder
                        }
                    }

                    // === 3. MAIN WORKSPACE (WP Engine 3-Pane / Discover Store) ===
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // --- LEFT COLLAPSIBLE "FILTER RESULTS" SIDEBAR (EXACT WP ENGINE!) ---
                        Rectangle {
                            id: filterSidebar
                            visible: root.activeTab === "workshop" && root.sidebarOpen
                            Layout.preferredWidth: 256
                            Layout.fillHeight: true
                            color: Qt.rgba(root.tView.r, root.tView.g, root.tView.b, 0.56)

                            Flickable {
                                id: filterFlick
                                anchors.fill: parent
                                anchors.margins: 12
                                contentWidth: width
                                contentHeight: filterCol.implicitHeight + 18
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds

                                Column {
                                    id: filterCol
                                    width: filterFlick.width
                                    spacing: 14

                                    // 1. SHOW ONLY (Exact Wallpaper Engine section!)
                                    Column {
                                        width: parent.width
                                        spacing: 2

                                        Text {
                                            text: "SHOW ONLY"
                                            color: root.tDim
                                            font.family: root.fontMono
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 1.1
                                            bottomPadding: 4
                                        }

                                        SlantedCheck {
                                            width: parent.width
                                            label: "Approved"
                                            checked: root.approvedOnly
                                            focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("approved")
                                            onFocusEntered: item => root.scrollSidebarToItem(item)
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                            hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                            onToggled: {
                                                keyRoot.forceActiveFocus()
                                                root.approvedOnly = !root.approvedOnly
                                                root.scheduleSaveFilters()
                                                root.refreshBrowse()
                                            }
                                        }

                                        SlantedCheck {
                                            width: parent.width
                                            label: "Audio Responsive"
                                            checked: root.audioResponsive
                                            focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("audio")
                                            onFocusEntered: item => root.scrollSidebarToItem(item)
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                            hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                            onToggled: {
                                                keyRoot.forceActiveFocus()
                                                root.audioResponsive = !root.audioResponsive
                                                root.scheduleSaveFilters()
                                                root.refreshBrowse()
                                            }
                                        }

                                        SlantedCheck {
                                            width: parent.width
                                            label: "Hide Subscribed"
                                            checked: root.hideInstalled
                                            focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("hide_sub")
                                            onFocusEntered: item => root.scrollSidebarToItem(item)
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                            hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                            onToggled: {
                                                keyRoot.forceActiveFocus()
                                                root.hideInstalled = !root.hideInstalled
                                                root.discoverStale = true
                                                root.scheduleSaveFilters()
                                                root.refreshBrowse()
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    // 2. TYPE (Exact Wallpaper Engine multi-checkboxes!)
                                    Column {
                                        width: parent.width
                                        spacing: 2

                                        Text {
                                            text: "TYPE"
                                            color: root.tDim
                                            font.family: root.fontMono
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 1.1
                                            bottomPadding: 4
                                        }

                                        Repeater {
                                            model: root.typeOptions
                                            SlantedCheck {
                                                id: typeChk
                                                required property var modelData
                                                width: filterCol.width
                                                label: modelData.label
                                                checked: root.hasType(modelData.key)
                                                focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("type", modelData.key)
                                                onFocusEntered: item => root.scrollSidebarToItem(item)
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                                hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                                onToggled: { keyRoot.forceActiveFocus(); root.toggleType(typeChk.modelData.key) }
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    // 3. AGE RATING (Exact Wallpaper Engine multi-checkboxes!)
                                    Column {
                                        width: parent.width
                                        spacing: 2

                                        Text {
                                            text: "AGE RATING"
                                            color: root.tDim
                                            font.family: root.fontMono
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 1.1
                                            bottomPadding: 4
                                        }

                                        Repeater {
                                            model: root.ratingOptions
                                            SlantedCheck {
                                                id: ratChk
                                                required property var modelData
                                                width: filterCol.width
                                                label: modelData.label
                                                hint: modelData.hint
                                                checked: root.hasRating(modelData.key)
                                                focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("rating", modelData.key)
                                                onFocusEntered: item => root.scrollSidebarToItem(item)
                                                checkAccent: modelData.key === "Mature" ? "#a78bfa" : "transparent"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                                hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                                onToggled: { keyRoot.forceActiveFocus(); root.toggleRating(ratChk.modelData.key) }
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    // 4. RESOLUTION (Exact Wallpaper Engine collapsible checkbox list!)
                                    Column {
                                        width: parent.width
                                        spacing: 2

                                        Item {
                                            id: resHdr
                                            width: parent.width
                                            height: 26
                                            readonly property bool focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("res_toggle")
                                            onFocusedChanged: if (focused) root.scrollSidebarToItem(resHdr)

                                            Shape {
                                                visible: resHdr.focused || resHdrMa.containsMouse
                                                anchors.fill: parent
                                                preferredRendererType: Shape.CurveRenderer
                                                ShapePath {
                                                    fillColor: resHdr.focused ? "#28ffffff" : root.tHover
                                                    strokeColor: resHdr.focused ? "#bbffffff" : "transparent"
                                                    strokeWidth: resHdr.focused ? 1.2 : 0
                                                    startX: 26 * 0.24 + 0.5; startY: 0.5
                                                    PathLine { x: resHdr.width - 0.5; y: 0.5 }
                                                    PathLine { x: resHdr.width - 26 * 0.24 - 0.5; y: 25.5 }
                                                    PathLine { x: 0.5; y: 25.5 }
                                                    PathLine { x: 26 * 0.24 + 0.5; y: 0.5 }
                                                }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 6; anchors.rightMargin: 6
                                                Text {
                                                    text: (root.resSectionOpen ? "▾ " : "▸ ") + "RESOLUTION"
                                                    color: root.tDim
                                                    font.family: root.fontMono
                                                    font.pixelSize: 10
                                                    font.weight: Font.Bold
                                                    font.letterSpacing: 1.1
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    visible: root.selectedResolutions.length > 0
                                                    text: String(root.selectedResolutions.length)
                                                    color: root.tFg
                                                    font.family: root.fontMono
                                                    font.pixelSize: 10
                                                    font.weight: Font.Bold
                                                }
                                            }

                                            MouseArea {
                                                id: resHdrMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.resSectionOpen = !root.resSectionOpen
                                            }
                                        }

                                        Repeater {
                                            model: root.resSectionOpen ? root.resolutionOptions : []
                                            SlantedCheck {
                                                id: resChk
                                                required property var modelData
                                                width: filterCol.width
                                                label: modelData.label
                                                checked: root.hasResolution(modelData.key)
                                                focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("res", modelData.key)
                                                onFocusEntered: item => root.scrollSidebarToItem(item)
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                                hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                                onToggled: { keyRoot.forceActiveFocus(); root.toggleResolution(resChk.modelData.key) }
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    // 5. TAGS (EXACT Wallpaper Engine 25 Tags checkboxes + All / None!)
                                    Column {
                                        width: parent.width
                                        spacing: 2

                                        RowLayout {
                                            width: parent.width
                                            spacing: 4

                                            Item {
                                                id: tagsHdr
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 26
                                                readonly property bool focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("tags_toggle")
                                                onFocusedChanged: if (focused) root.scrollSidebarToItem(tagsHdr)

                                                Shape {
                                                    visible: tagsHdr.focused || tagsHdrMa.containsMouse
                                                    anchors.fill: parent
                                                    preferredRendererType: Shape.CurveRenderer
                                                    ShapePath {
                                                        fillColor: tagsHdr.focused ? "#28ffffff" : root.tHover
                                                        strokeColor: tagsHdr.focused ? "#bbffffff" : "transparent"
                                                        strokeWidth: tagsHdr.focused ? 1.2 : 0
                                                        startX: 26 * 0.24 + 0.5; startY: 0.5
                                                        PathLine { x: tagsHdr.width - 0.5; y: 0.5 }
                                                        PathLine { x: tagsHdr.width - 26 * 0.24 - 0.5; y: 25.5 }
                                                        PathLine { x: 0.5; y: 25.5 }
                                                        PathLine { x: 26 * 0.24 + 0.5; y: 0.5 }
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left; anchors.leftMargin: 6
                                                    text: (root.tagsSectionOpen ? "▾ " : "▸ ") + "TAGS"
                                                    color: root.tDim
                                                    font.family: root.fontMono
                                                    font.pixelSize: 10
                                                    font.weight: Font.Bold
                                                    font.letterSpacing: 1.1
                                                }

                                                MouseArea {
                                                    id: tagsHdrMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.tagsSectionOpen = !root.tagsSectionOpen
                                                }
                                            }

                                            SlantedButton {
                                                height: 20; padH: 10; fontSize: 10; mono: true; ghost: true
                                                text: "All"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                fgColor: root.tFg; mutedColor: root.tMuted; hoverColor: root.tHover
                                                onClicked: root.selectAllTags()
                                            }

                                            SlantedButton {
                                                height: 20; padH: 10; fontSize: 10; mono: true; ghost: true
                                                text: "None"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                fgColor: root.tFg; mutedColor: root.tMuted; hoverColor: root.tHover
                                                onClicked: root.selectNoTags()
                                            }
                                        }

                                        Repeater {
                                            model: root.tagsSectionOpen ? root.allTags : []
                                            SlantedCheck {
                                                id: tagChk
                                                required property string modelData
                                                width: filterCol.width
                                                label: modelData
                                                checked: root.isTagChecked(modelData)
                                                focused: root.focusZone === "sidebar" && root.sidebarFocusIdx === root.sidebarIndexOf("tag", modelData)
                                                onFocusEntered: item => root.scrollSidebarToItem(item)
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; mutedColor: root.tMuted; dimColor: root.tDim
                                                hoverColor: root.tHover; borderStrongColor: root.tBorderStrong
                                                onToggled: { keyRoot.forceActiveFocus(); root.toggleTag(tagChk.modelData) }
                                            }
                                        }
                                    }
                                }
                            }

                            SmoothScroller {
                                id: filterScroller
                                flickable: filterFlick
                                orientation: Qt.Vertical
                                friction: 5.5
                                wheelStep: 90
                            }

                            Rectangle {
                                anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
                                width: 1; color: root.tBorder
                            }
                        }

                        // --- CENTER STAGE: DISCOVER STOREFRONT (Clean WP Engine Discover!) ---
                        Item {
                            id: discoverArea
                            visible: root.activeTab === "discover"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            Flickable {
                                id: discoverFlick
                                anchors.fill: parent
                                contentWidth: width
                                contentHeight: discoverColumn.implicitHeight + 36
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds

                                Column {
                                    id: discoverColumn
                                    width: discoverFlick.width
                                    topPadding: 18
                                    spacing: 24

                                    // Row 0: APPROVED SPOTLIGHT (SW Switcher Floating Slanted Hero Ribbon)
                                    Column {
                                        visible: root.discoverFeatured.length > 0
                                        width: parent.width
                                        spacing: 12

                                        RowLayout {
                                            width: parent.width - 36
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            spacing: 10

                                            Rectangle {
                                                width: 5; height: 18; color: root.tAccent
                                                transform: Matrix4x4 {
                                                    matrix: Qt.matrix4x4(1, -0.24, 0, 2.0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                                }
                                            }

                                            Column {
                                                spacing: 1
                                                Text {
                                                    text: "APPROVED"
                                                    color: root.tFg
                                                    font.family: root.fontSans
                                                    font.pixelSize: 14
                                                    font.weight: Font.Bold
                                                    font.letterSpacing: 1.2
                                                }
                                                Text {
                                                    text: "Curated Wallpaper Engine picks"
                                                    color: root.tDim
                                                    font.family: root.fontMono
                                                    font.pixelSize: 10
                                                }
                                            }

                                            Item { Layout.fillWidth: true }

                                            SlantedButton {
                                                height: 26; padH: 16; fontSize: 11
                                                text: "See All"
                                                suffixText: "→"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; glassColor: root.tGlass
                                                borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                                hoverColor: root.tHover
                                                onClicked: root.openShelfInWorkshop({ sort: "popular", days: -1, genre: "", approved_only: true })
                                            }
                                        }

                                        Item {
                                            width: parent.width
                                            height: 204
                                            clip: true

                                            ListView {
                                                id: heroRibbon
                                                anchors.fill: parent
                                                anchors.topMargin: 4
                                                anchors.bottomMargin: 8
                                                orientation: ListView.Horizontal
                                                leftMargin: 18
                                                rightMargin: 40
                                                spacing: -26
                                                clip: false
                                                focus: false
                                                keyNavigationEnabled: false
                                                interactive: true
                                                boundsBehavior: Flickable.StopAtBounds
                                                model: root.discoverFeatured

                                                NumberAnimation {
                                                    id: heroGlideAnim
                                                    target: heroRibbon
                                                    property: "contentX"
                                                    duration: 210
                                                    easing.type: Easing.OutCubic
                                                }

                                                Connections {
                                                    target: root
                                                    function onRevealDiscoverCard(row, col, minimalNudge) {
                                                        if (row !== 0 || col < 0 || col >= heroRibbon.count) return
                                                        const cardW = 320 + 188 * 0.24
                                                        const stride = cardW - 26
                                                        const cardLeft = col * stride
                                                        const cardRight = cardLeft + cardW
                                                        const minX = heroRibbon.originX
                                                        const maxX = Math.max(minX, heroRibbon.originX + heroRibbon.contentWidth - heroRibbon.width)
                                                        const curX = heroGlideAnim.running ? heroGlideAnim.to : heroRibbon.contentX
                                                        let desired = curX
                                                        if (minimalNudge) {
                                                            const pad = 26
                                                            if (cardLeft < curX + pad) desired = cardLeft - pad
                                                            else if (cardRight > curX + heroRibbon.width - pad) desired = cardRight - heroRibbon.width + pad
                                                        } else {
                                                            const pad = 56
                                                            if (cardLeft < curX + pad) desired = cardLeft - pad
                                                            else if (cardRight > curX + heroRibbon.width - pad) desired = cardRight - heroRibbon.width + pad
                                                        }
                                                        desired = Math.max(minX, Math.min(maxX, desired))
                                                        if (Math.abs(desired - heroRibbon.contentX) < 1.0) return
                                                        heroGlideAnim.stop()
                                                        heroGlideAnim.from = heroRibbon.contentX
                                                        heroGlideAnim.to = desired
                                                        heroGlideAnim.start()
                                                    }
                                                }

                                                delegate: SlantedHeroCard {
                                                    id: heroCard
                                                    required property var modelData
                                                    required property int index
                                                    itemData: modelData
                                                    cardW: 320
                                                    cardH: 188
                                                    selected: root.selectedItem !== null && root.selectedItem.id === modelData.id
                                                    keyboardFocused: root.focusZone === "discover" && root.discoverRow === 0 && root.discoverCol === index
                                                    downloading: root.dlId === modelData.id
                                                    dlMessage: root.dlMessage
                                                    dlPercent: root.dlPercent
                                                    metaText: root.cardMeta(modelData)
                                                    fontSans: root.fontSans
                                                    fontMono: root.fontMono
                                                    accentColor: root.tAccent
                                                    accentTextColor: root.tOnAccent
                                                    z: (keyboardFocused || selected) ? 20 : (hovered ? 8 : 2)
                                                    onClicked: {
                                                        root.openMenu = ""
                                                        root.focusZone = "discover"
                                                        root.discoverRow = 0
                                                        root.discoverCol = heroCard.index
                                                        root.discoverAnchorX = -1
                                                        root.inspectorOpen = true
                                                        keyRoot.forceActiveFocus()
                                                        root.selectItemObj(heroCard.modelData, -1)
                                                    }
                                                    onDoubleClicked: {
                                                        root.selectItemObj(heroCard.modelData, -1)
                                                        root.downloadOrNotify(heroCard.modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Rows 1..N: CURATED DISCOVER SHELVES
                                    Repeater {
                                        id: shelfRepeater
                                        model: root.discoverShelves

                                        Column {
                                            id: shelfBlock
                                            required property var modelData
                                            required property int index
                                            readonly property int rowNum: index + 1
                                            readonly property alias listViewItem: shelfList
                                            readonly property real effectiveContentX: shelfGlideAnim.running ? shelfGlideAnim.to : shelfList.contentX
                                            width: discoverColumn.width
                                            spacing: 10

                                            RowLayout {
                                                width: parent.width - 36
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 10

                                                Rectangle {
                                                    width: 4; height: 15
                                                    color: (root.focusZone === "discover" && root.discoverRow === shelfBlock.rowNum)
                                                           ? root.tAccent : root.tBorderStrong
                                                    transform: Matrix4x4 {
                                                        matrix: Qt.matrix4x4(1, -0.24, 0, 1.8,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                                    }
                                                }

                                                Column {
                                                    spacing: 1
                                                    Text {
                                                        text: shelfBlock.modelData.title || ""
                                                        color: root.tFg
                                                        font.family: root.fontSans
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        text: shelfBlock.modelData.subtitle || ""
                                                        color: root.tDim
                                                        font.family: root.fontMono
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Item { Layout.fillWidth: true }

                                                SlantedButton {
                                                    height: 24; padH: 14; fontSize: 11
                                                    text: "See All"
                                                    suffixText: "→"
                                                    fontSans: root.fontSans; fontMono: root.fontMono
                                                    accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                    fgColor: root.tMuted; glassColor: root.tGlass
                                                    borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                                    hoverColor: root.tHover
                                                    onClicked: root.openShelfInWorkshop(shelfBlock.modelData.action)
                                                }
                                            }

                                            ListView {
                                                id: shelfList
                                                width: parent.width
                                                height: 192
                                                orientation: ListView.Horizontal
                                                leftMargin: 18
                                                rightMargin: 28
                                                spacing: 12
                                                clip: false
                                                focus: false
                                                keyNavigationEnabled: false
                                                interactive: true
                                                boundsBehavior: Flickable.StopAtBounds
                                                model: shelfBlock.modelData.items || []

                                                NumberAnimation {
                                                    id: shelfGlideAnim
                                                    target: shelfList
                                                    property: "contentX"
                                                    duration: 210
                                                    easing.type: Easing.OutCubic
                                                }

                                                Connections {
                                                    target: root
                                                    function onRevealDiscoverCard(row, col, minimalNudge) {
                                                        if (row !== shelfBlock.rowNum || col < 0 || col >= shelfList.count) return
                                                        const stride = 248 + 12
                                                        const cardLeft = col * stride
                                                        const cardRight = cardLeft + 248
                                                        const minX = shelfList.originX
                                                        const maxX = Math.max(minX, shelfList.originX + shelfList.contentWidth - shelfList.width)
                                                        const curX = shelfGlideAnim.running ? shelfGlideAnim.to : shelfList.contentX
                                                        let desired = curX
                                                        if (minimalNudge) {
                                                            const pad = 22
                                                            if (cardLeft < curX + pad) desired = cardLeft - pad
                                                            else if (cardRight > curX + shelfList.width - pad) desired = cardRight - shelfList.width + pad
                                                        } else {
                                                            const pad = 52
                                                            if (cardLeft < curX + pad) desired = cardLeft - pad
                                                            else if (cardRight > curX + shelfList.width - pad) desired = cardRight - shelfList.width + pad
                                                        }
                                                        desired = Math.max(minX, Math.min(maxX, desired))
                                                        if (Math.abs(desired - shelfList.contentX) < 1.0) return
                                                        shelfGlideAnim.stop()
                                                        shelfGlideAnim.from = shelfList.contentX
                                                        shelfGlideAnim.to = desired
                                                        shelfGlideAnim.start()
                                                    }
                                                }

                                                delegate: StoreCard {
                                                    id: shelfCard
                                                    required property var modelData
                                                    required property int index
                                                    y: 8
                                                    width: 248
                                                    height: 174
                                                    z: (keyboardFocused || selected) ? 20 : (hovered ? 8 : 1)
                                                    itemData: modelData
                                                    selected: root.selectedItem !== null && root.selectedItem.id === modelData.id
                                                    keyboardFocused: root.focusZone === "discover" && root.discoverRow === shelfBlock.rowNum && root.discoverCol === index
                                                    downloading: root.dlId === modelData.id
                                                    dlMessage: root.dlMessage
                                                    dlPercent: root.dlPercent
                                                    metaText: root.cardMeta(modelData)
                                                    fontSans: root.fontSans
                                                    fontMono: root.fontMono
                                                    bgColor: root.tCardBg
                                                    footerColor: root.tGlassStrong
                                                    accentColor: root.tAccent
                                                    accentTextColor: root.tOnAccent
                                                    fgColor: root.tFg
                                                    dimColor: root.tDim
                                                    borderColor: root.tBorder
                                                    borderHoverColor: root.tBorderStrong
                                                    onClicked: {
                                                        root.openMenu = ""
                                                        root.focusZone = "discover"
                                                        root.discoverRow = shelfBlock.rowNum
                                                        root.discoverCol = shelfCard.index
                                                        root.discoverAnchorX = -1
                                                        root.inspectorOpen = true
                                                        keyRoot.forceActiveFocus()
                                                        root.selectItemObj(shelfCard.modelData, -1)
                                                    }
                                                    onDoubleClicked: {
                                                        root.selectItemObj(shelfCard.modelData, -1)
                                                        root.downloadOrNotify(shelfCard.modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SmoothScroller {
                                id: discoverScroller
                                flickable: discoverFlick
                                orientation: Qt.Vertical
                                friction: 5.0
                                wheelStep: 120
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 12
                                visible: root.discoverLoading || (root.discoverError.length > 0 && root.discoverFeatured.length === 0)

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.discoverLoading ? "Loading Discover…" : root.discoverError
                                    color: root.discoverError.length > 0 ? "#fca5a5" : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 13; font.weight: Font.Medium
                                }

                                SlantedButton {
                                    visible: !root.discoverLoading && root.discoverError.length > 0
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    height: 30; padH: 20
                                    text: "Retry"
                                    fontSans: root.fontSans; fontMono: root.fontMono
                                    accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                    fgColor: root.tFg; glassColor: root.tGlass
                                    borderColor: root.tBorderStrong; hoverColor: root.tHover
                                    onClicked: root.refreshDiscover(true)
                                }
                            }
                        }

                        // --- CENTER STAGE: WORKSHOP / INSTALLED GRID -------
                        Item {
                            id: gridArea
                            visible: root.activeTab === "workshop" || root.activeTab === "installed"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            readonly property int cols: Math.max(2, Math.min(5, Math.floor((width - 28) / 252)))

                            GridView {
                                id: grid
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 12
                                anchors.topMargin: 14
                                anchors.bottomMargin: 10
                                clip: true
                                focus: false
                                keyNavigationEnabled: false
                                interactive: false
                                model: root.shownItems
                                cellWidth: Math.max(190, Math.floor(width / gridArea.cols))
                                cellHeight: Math.round((cellWidth - 12) * 9 / 16) + 46
                                cacheBuffer: 600

                                delegate: Item {
                                    id: cardWrap
                                    required property var modelData
                                    required property int index

                                    width: grid.cellWidth
                                    height: grid.cellHeight
                                    z: (root.selectedItem !== null && root.selectedItem.id === modelData.id) ? 20 : 1

                                    StoreCard {
                                        anchors.fill: parent
                                        anchors.rightMargin: 12
                                        anchors.bottomMargin: 12
                                        itemData: cardWrap.modelData
                                        selected: root.selectedItem !== null && root.selectedItem.id === cardWrap.modelData.id
                                        keyboardFocused: root.focusZone === "grid" && root.selectedIndex === cardWrap.index
                                        downloading: root.dlId === cardWrap.modelData.id
                                        dlMessage: root.dlMessage
                                        dlPercent: root.dlPercent
                                        metaText: root.cardMeta(cardWrap.modelData)
                                        fontSans: root.fontSans
                                        fontMono: root.fontMono
                                        bgColor: root.tCardBg
                                        footerColor: root.tGlassStrong
                                        accentColor: root.tAccent
                                        accentTextColor: root.tOnAccent
                                        fgColor: root.tFg
                                        dimColor: root.tDim
                                        borderColor: root.tBorder
                                        borderHoverColor: root.tBorderStrong
                                        onClicked: {
                                            root.openMenu = ""
                                            root.focusZone = "grid"
                                            root.inspectorOpen = true
                                            keyRoot.forceActiveFocus()
                                            root.selectCard(cardWrap.index)
                                        }
                                        onDoubleClicked: {
                                            root.focusZone = "grid"
                                            root.selectCard(cardWrap.index)
                                            root.downloadOrNotify(cardWrap.modelData)
                                        }
                                    }
                                }

                                footer: Item {
                                    width: grid.width
                                    height: (root.activeTab === "workshop" && root.shownItems.length > 0) ? 64 : 0
                                    visible: root.activeTab === "workshop" && root.shownItems.length > 0

                                    SlantedButton {
                                        visible: root.hasMore
                                        anchors.centerIn: parent
                                        height: 34; padH: 28
                                        enabled: !root.loadingMore
                                        text: root.loadingMore ? "Loading…" : ("Load More  ·  Page " + (root.currentPage + 1))
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        fgColor: root.tFg; glassColor: root.tGlassStrong
                                        borderColor: root.tBorderStrong; hoverColor: root.tHover
                                        onClicked: root.loadMore()
                                    }

                                    Text {
                                        visible: !root.hasMore && !root.loading
                                        anchors.centerIn: parent
                                        text: "End of results"
                                        color: root.tDim
                                        font.family: root.fontMono; font.pixelSize: 10
                                    }
                                }
                            }

                            SmoothScroller {
                                id: gridScroller
                                flickable: grid
                                orientation: Qt.Vertical
                                friction: 5.0
                                wheelStep: 120
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 12
                                visible: (root.activeTab === "workshop" && (root.loading || root.errorText.length > 0 || root.shownItems.length === 0))
                                         || (root.activeTab === "installed" && root.shownItems.length === 0)

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: {
                                        if (root.activeTab === "installed") {
                                            return root.searchQuery.length > 0
                                                   ? "No installed wallpapers match your search"
                                                   : "No Workshop wallpapers installed yet"
                                        }
                                        if (root.loading) return "Loading Steam Workshop…"
                                        if (root.errorText.length > 0) return root.errorText
                                        return "No wallpapers match the current filters"
                                    }
                                    color: (root.activeTab === "workshop" && root.errorText.length > 0) ? "#fca5a5" : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 13; font.weight: Font.Medium
                                }

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 8

                                    SlantedButton {
                                        visible: root.activeTab === "workshop" && !root.loading && root.errorText.length > 0
                                        height: 30; padH: 20; text: "Retry"
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        fgColor: root.tFg; glassColor: root.tGlass
                                        borderColor: root.tBorderStrong; hoverColor: root.tHover
                                        onClicked: root.refreshBrowse()
                                    }

                                    SlantedButton {
                                        visible: root.activeTab === "workshop" && !root.loading && root.errorText.length === 0
                                        height: 30; padH: 20; text: "Reset Filters"
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        fgColor: root.tFg; glassColor: root.tGlass
                                        borderColor: root.tBorderStrong; hoverColor: root.tHover
                                        onClicked: root.resetFilters()
                                    }

                                    SlantedButton {
                                        visible: root.activeTab === "installed" && root.searchQuery.length === 0
                                        height: 32; padH: 22; primary: true; text: "Explore Discover"
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        onClicked: root.switchTab("discover", false)
                                    }
                                }
                            }
                        }

                        // --- RIGHT DETAILS INSPECTOR (Docked WP Engine Properties Panel) ---
                        Rectangle {
                            id: detailDrawer
                            visible: root.inspectorOpen
                            Layout.preferredWidth: 356
                            Layout.fillHeight: true
                            color: Qt.rgba(root.tView.r, root.tView.g, root.tView.b, 0.92)

                            readonly property var iRows: root.inspectorRows()
                            readonly property string focusedRow: (root.focusZone === "inspector" && root.inspectorFocusIdx >= 0 && root.inspectorFocusIdx < iRows.length)
                                                                 ? iRows[root.inspectorFocusIdx] : ""

                            Rectangle {
                                anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left
                                width: root.focusZone === "inspector" ? 2 : 1
                                color: root.focusZone === "inspector" ? "#ffffff" : root.tBorder
                            }

                            // Clean minimal empty state when nothing is selected yet
                            Column {
                                visible: root.selectedItem === null
                                anchors.centerIn: parent
                                width: parent.width - 40
                                spacing: 10
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 10; height: 26; color: root.tBorderStrong
                                    transform: Matrix4x4 {
                                        matrix: Qt.matrix4x4(1, -0.24, 0, 3.0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                    }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Select a wallpaper"
                                    color: root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 13; font.weight: Font.Medium
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Use WASD / Arrows to browse"
                                    color: root.tDim
                                    font.family: root.fontMono; font.pixelSize: 10
                                }
                            }

                            Flickable {
                                id: detailFlick
                                visible: root.selectedItem !== null
                                anchors.fill: parent
                                anchors.margins: 16
                                contentWidth: width
                                contentHeight: detailCol.implicitHeight + 14
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds

                                Column {
                                    id: detailCol
                                    width: detailFlick.width
                                    spacing: 13

                                    readonly property var it: root.selectedItem
                                    readonly property bool isThisDl: Boolean(it && root.dlId === it.id)
                                    readonly property bool isVideo: !it || it.wp_type === "Video" || it.wp_type === "Unknown"
                                    readonly property bool isMature: root.isMatureItem(it)

                                    // Inspector Top Bar
                                    RowLayout {
                                        width: parent.width
                                        Row {
                                            spacing: 7
                                            Rectangle {
                                                width: 4; height: 11; color: root.tAccent
                                                anchors.verticalCenter: parent.verticalCenter
                                                transform: Matrix4x4 {
                                                    matrix: Qt.matrix4x4(1, -0.24, 0, 1.3,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                                }
                                            }
                                            Text {
                                                text: detailCol.it ? ("WORKSHOP · " + detailCol.it.id) : ""
                                                color: root.tDim
                                                font.family: root.fontMono; font.pixelSize: 10; font.letterSpacing: 0.8
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        SlantedButton {
                                            height: 22; padH: 10; ghost: true; text: "×"; fontSize: 13
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            fgColor: root.tMuted; hoverColor: root.tHover
                                            onClicked: {
                                                keyRoot.forceActiveFocus()
                                                root.inspectorOpen = false
                                                if (root.focusZone === "inspector") {
                                                    root.focusZone = (root.activeTab === "discover") ? "discover" : "grid"
                                                }
                                            }
                                        }
                                    }

                                    // Large Live Animated Preview
                                    Rectangle {
                                        width: parent.width
                                        height: Math.round(width * 9 / 16)
                                        radius: 2
                                        color: root.tBg
                                        border.width: 1; border.color: root.tBorderStrong
                                        clip: true

                                        AnimatedImage {
                                            id: inspectorPreview
                                            anchors.fill: parent
                                            source: detailCol.it ? (detailCol.it.preview_url || "") : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            playing: true
                                            paused: false
                                            cache: true
                                            smooth: true
                                            onStatusChanged: {
                                                if (status === AnimatedImage.Ready) {
                                                    playing = true
                                                    paused = false
                                                }
                                            }
                                        }

                                        Row {
                                            anchors.top: parent.top; anchors.left: parent.left; anchors.margins: 8
                                            spacing: 5
                                            SlantedBadge {
                                                visible: Boolean(detailCol.it && detailCol.it.approved)
                                                text: "APPROVED"
                                                dotColor: "#fafafa"
                                                borderColor: "#88ffffff"
                                                fontMono: root.fontMono
                                            }
                                            SlantedBadge {
                                                visible: Boolean(detailCol.it && detailCol.it.installed)
                                                text: "INSTALLED"
                                                dotColor: "#34d399"
                                                borderColor: "#7734d399"
                                                fontMono: root.fontMono
                                            }
                                        }
                                    }

                                    // Title & Author
                                    Column {
                                        width: parent.width
                                        spacing: 3
                                        Text {
                                            width: parent.width
                                            text: detailCol.it ? detailCol.it.title : ""
                                            color: root.tFg
                                            font.family: root.fontSans; font.pixelSize: 15; font.weight: Font.DemiBold
                                            wrapMode: Text.Wrap
                                        }
                                        Text {
                                            visible: detailCol.it && (detailCol.it.author || "").length > 0
                                            text: detailCol.it ? ("by " + detailCol.it.author) : ""
                                            color: root.tMuted
                                            font.family: root.fontSans; font.pixelSize: 12
                                        }
                                    }

                                    // Non-Video Notice
                                    Rectangle {
                                        visible: detailCol.it && !detailCol.isVideo
                                        width: parent.width
                                        height: warnTxt.implicitHeight + 14
                                        radius: 2
                                        color: "#1cf59e0b"
                                        border.width: 1; border.color: "#66f59e0b"
                                        Text {
                                            id: warnTxt
                                            anchors.fill: parent; anchors.margins: 7
                                            text: detailCol.it
                                                  ? (detailCol.it.wp_type + " wallpaper — Sencium plays Video wallpapers natively.")
                                                  : ""
                                            color: "#fde68a"
                                            font.family: root.fontSans; font.pixelSize: 11
                                            wrapMode: Text.Wrap
                                        }
                                    }

                                    // Slanted Metadata Strip
                                    Flow {
                                        width: parent.width
                                        spacing: 5
                                        Repeater {
                                            model: {
                                                if (!detailCol.it) return []
                                                const out = []
                                                if (detailCol.it.wp_type && detailCol.it.wp_type !== "Unknown") out.push(detailCol.it.wp_type)
                                                if (detailCol.it.resolution) out.push(root.shortRes(detailCol.it.resolution))
                                                if (detailCol.it.size_text) out.push(detailCol.it.size_text)
                                                if (detailCol.it.rating) out.push(detailCol.it.rating)
                                                if (detailCol.it.subscriptions > 0) out.push(root.formatCount(detailCol.it.subscriptions) + " subs")
                                                if (detailCol.it.score_pct > 0) out.push(detailCol.it.score_pct + "%")
                                                return out
                                            }
                                            SlantedBadge {
                                                required property string modelData
                                                text: modelData
                                                bgColor: root.tGlass
                                                borderColor: root.tBorder
                                                textColor: root.tMuted
                                                fontMono: root.fontMono
                                                fontSize: 9
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    // Destination Folder Row (Inspector keyboard row: "folder")
                                    Rectangle {
                                        id: inspFolderRow
                                        visible: detailCol.it && !detailCol.it.installed
                                        width: parent.width; height: 32; radius: 2
                                        readonly property bool rowFocused: detailDrawer.focusedRow === "folder"
                                        onRowFocusedChanged: if (rowFocused) root.scrollInspectorToItem(inspFolderRow)
                                        color: rowFocused ? "#1effffff" : "transparent"
                                        border.width: rowFocused ? 1 : 0
                                        border.color: "#99ffffff"

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4
                                            Text {
                                                text: "Folder"
                                                color: detailDrawer.focusedRow === "folder" ? root.tFg : root.tMuted
                                                font.family: root.fontSans; font.pixelSize: 12
                                            }
                                            Item { Layout.fillWidth: true }
                                            Row {
                                                visible: !detailCol.isMature
                                                spacing: 3
                                                Repeater {
                                                    model: [
                                                        { key: "auto",    label: "Auto" },
                                                        { key: "dynamic", label: "Dynamic" },
                                                        { key: "private", label: "Private" }
                                                    ]
                                                    SlantedButton {
                                                        id: dstBtn
                                                        required property var modelData
                                                        height: 24; padH: 13; fontSize: 11
                                                        active: root.dlDestOverride === modelData.key
                                                        text: modelData.label
                                                        fontSans: root.fontSans; fontMono: root.fontMono
                                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                        fgColor: root.tMuted; glassColor: root.tGlass
                                                        borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                                        hoverColor: root.tHover
                                                        onClicked: root.dlDestOverride = dstBtn.modelData.key
                                                    }
                                                }
                                            }
                                            SlantedBadge {
                                                visible: detailCol.isMature
                                                text: "PRIVATE (NSFW)"
                                                dotColor: "#f87171"
                                                bgColor: "#24f87171"
                                                borderColor: "#88f87171"
                                                textColor: "#fecaca"
                                                fontMono: root.fontMono
                                                fontSize: 9
                                            }
                                        }
                                    }

                                    // Seamless Loop Toggle Row (Inspector keyboard row: "loop")
                                    Rectangle {
                                        id: inspLoopRow
                                        visible: detailCol.it && !detailCol.it.installed
                                        width: parent.width; height: 30; radius: 2
                                        readonly property bool rowFocused: detailDrawer.focusedRow === "loop"
                                        onRowFocusedChanged: if (rowFocused) root.scrollInspectorToItem(inspLoopRow)
                                        color: rowFocused ? "#1effffff" : "transparent"
                                        border.width: rowFocused ? 1 : 0
                                        border.color: "#99ffffff"

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4
                                            Text {
                                                text: "Bake seamless crossfade loop"
                                                color: detailDrawer.focusedRow === "loop" ? root.tFg : root.tMuted
                                                font.family: root.fontSans; font.pixelSize: 12
                                            }
                                            Item { Layout.fillWidth: true }
                                            SlantedToggle {
                                                checked: root.dlMakeLoop
                                                accentColor: root.tAccent
                                                accentTextColor: root.tOnAccent
                                                surfaceColor: root.tSurface
                                                borderColor: root.tBorderStrong
                                                knobOffColor: root.tMuted
                                                onToggled: root.dlMakeLoop = !root.dlMakeLoop
                                            }
                                        }
                                    }

                                    // Live Download Progress Strip
                                    Column {
                                        visible: detailCol.isThisDl
                                        width: parent.width
                                        spacing: 6
                                        Text {
                                            text: root.dlMessage || "Downloading…"
                                            color: root.tFg
                                            font.family: root.fontMono; font.pixelSize: 11
                                        }
                                        Rectangle {
                                            width: parent.width; height: 3; color: root.tBorder; clip: true
                                            Rectangle {
                                                height: parent.height; color: root.tAccent
                                                width: root.dlPercent >= 0
                                                       ? parent.width * (root.dlPercent / 100.0)
                                                       : parent.width * 0.45
                                            }
                                        }
                                    }

                                    // Download / Delete & Steam Slanted Actions (Store = Download only!)
                                    Column {
                                        width: parent.width
                                        spacing: 8

                                        RowLayout {
                                            visible: Boolean(detailCol.it && !detailCol.it.installed)
                                            width: parent.width
                                            spacing: 6

                                            SlantedButton {
                                                id: inspDownloadBtn
                                                Layout.fillWidth: true
                                                height: 36
                                                primary: true
                                                focused: detailDrawer.focusedRow === "download"
                                                onFocusedChanged: if (focused) root.scrollInspectorToItem(inspDownloadBtn)
                                                enabled: root.dlId.length === 0
                                                text: {
                                                    if (!detailCol.it) return "Download [E]"
                                                    const toPriv = root.effectiveDestFor(detailCol.it, "") === "private"
                                                    if (detailCol.it.steam_local) {
                                                        return toPriv ? "Import → Private [E]" : "Import [E]"
                                                    }
                                                    return toPriv ? "Download → Private [E]" : "Download [E]"
                                                }
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                onClicked: {
                                                    keyRoot.forceActiveFocus()
                                                    root.downloadOrNotify(detailCol.it, "")
                                                }
                                            }

                                            SlantedButton {
                                                id: inspPrivateBtn
                                                visible: Boolean(detailCol.it && !detailCol.isMature && root.effectiveDestFor(detailCol.it, "") !== "private")
                                                Layout.preferredWidth: 112
                                                height: 36; padH: 12
                                                focused: detailDrawer.focusedRow === "download_private"
                                                onFocusedChanged: if (focused) root.scrollInspectorToItem(inspPrivateBtn)
                                                enabled: root.dlId.length === 0
                                                text: "Private [R]"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; glassColor: root.tGlass
                                                borderColor: root.tBorderStrong; borderStrongColor: root.tBorderStrong
                                                hoverColor: root.tHover
                                                onClicked: {
                                                    keyRoot.forceActiveFocus()
                                                    root.downloadOrNotify(detailCol.it, "private")
                                                }
                                            }
                                        }

                                        RowLayout {
                                            width: parent.width
                                            spacing: 6

                                            SlantedButton {
                                                id: inspDeleteBtn
                                                visible: Boolean(detailCol.it && detailCol.it.installed)
                                                Layout.fillWidth: true
                                                height: 32
                                                danger: true
                                                focused: detailDrawer.focusedRow === "delete"
                                                onFocusedChanged: if (focused) root.scrollInspectorToItem(inspDeleteBtn)
                                                enabled: root.dlId.length === 0
                                                text: "Delete"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tFg; glassColor: root.tGlass
                                                borderColor: root.tBorderStrong; hoverColor: root.tHover
                                                onClicked: {
                                                    keyRoot.forceActiveFocus()
                                                    root.deleteInstalled(detailCol.it)
                                                }
                                            }

                                            SlantedButton {
                                                id: inspSteamBtn
                                                Layout.fillWidth: !(detailCol.it && detailCol.it.installed)
                                                Layout.preferredWidth: 118
                                                height: 32; padH: 14
                                                focused: detailDrawer.focusedRow === "steam"
                                                onFocusedChanged: if (focused) root.scrollInspectorToItem(inspSteamBtn)
                                                text: "Open Steam"
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tMuted; glassColor: root.tGlass
                                                borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                                hoverColor: root.tHover
                                                onClicked: {
                                                    keyRoot.forceActiveFocus()
                                                    root.openInSteam(detailCol.it)
                                                }
                                            }
                                        }
                                    }

                                    // Installed Path Note
                                    Text {
                                        visible: Boolean(detailCol.it && detailCol.it.installed && (detailCol.it.installed_path || "").length > 0)
                                        width: parent.width
                                        text: detailCol.it ? ("Saved in wallpapers/" + (detailCol.it.installed_bucket === "private" ? "Private/" : "Dynamic/")) : ""
                                        color: "#6ee7b7"
                                        font.family: root.fontMono; font.pixelSize: 10
                                    }

                                    // Clickable Workshop Tags
                                    Flow {
                                        visible: Boolean(detailCol.it && (detailCol.it.tags || []).length > 0)
                                        width: parent.width; spacing: 4
                                        Repeater {
                                            model: detailCol.it ? (detailCol.it.tags || []) : []
                                            SlantedButton {
                                                id: tgBtn
                                                required property string modelData
                                                height: 21; padH: 10; fontSize: 10; mono: true
                                                text: "#" + modelData
                                                fontSans: root.fontSans; fontMono: root.fontMono
                                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                                fgColor: root.tDim; glassColor: root.tGlass
                                                borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                                hoverColor: root.tHover
                                                onClicked: root.filterByTag(tgBtn.modelData)
                                            }
                                        }
                                    }

                                    // Description
                                    Text {
                                        visible: Boolean(detailCol.it && (detailCol.it.description || "").length > 0)
                                        width: parent.width
                                        text: (detailCol.it && detailCol.it.description) ? detailCol.it.description : ""
                                        color: root.tMuted
                                        font.family: root.fontSans; font.pixelSize: 12
                                        lineHeight: 1.38
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            SmoothScroller {
                                id: detailScroller
                                flickable: detailFlick
                                orientation: Qt.Vertical
                                friction: 5.5
                                wheelStep: 90
                            }
                        }
                    }

                    // === 4. BOTTOM STATUS & KEYBIND BAR ====================
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        color: Qt.rgba(root.tView.r, root.tView.g, root.tView.b, 0.80)

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            height: 1; color: root.tBorder
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            Text {
                                text: {
                                    if (root.activeTab === "installed") return root.installedCount + " installed"
                                    if (root.activeTab === "discover") {
                                        return "Discover  ·  " + root.discoverFeatured.length + " approved  ·  "
                                               + root.discoverShelves.length + " shelves"
                                    }
                                    return (root.totalCount > 0 ? root.formatCount(root.totalCount) + " results" : "Steam Workshop")
                                           + "  ·  " + root.currentSortLabel
                                           + (root.approvedOnly ? "  ·  Approved" : "")
                                }
                                color: root.tDim
                                font.family: root.fontMono; font.pixelSize: 10
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "←↑↓→ / WASD Browse   ·   E Download   ·   R Private   ·   Space Details   ·   F Filters   ·   / Search   ·   1-3 Tabs   ·   Q Quit"
                                color: root.tDim
                                font.family: root.fontMono; font.pixelSize: 10
                            }
                        }
                    }
                }

                // === DROPDOWN POPOVERS (Sort By & Period) ==================
                Rectangle {
                    visible: root.openMenu === "sort"
                    x: (root.openMenu === "sort" && shellFrame.width > 0)
                       ? Math.min(shellFrame.width - width - 12, sortMenuBtn.mapToItem(shellFrame, 0, sortMenuBtn.height + 5).x)
                       : 0
                    y: root.openMenu === "sort"
                       ? sortMenuBtn.mapToItem(shellFrame, 0, sortMenuBtn.height + 5).y
                       : 0
                    width: 196
                    height: sortMenuCol.implicitHeight + 12
                    radius: 2
                    color: root.tGlassStrong
                    border.width: 1; border.color: root.tBorderStrong
                    z: 60

                    Column {
                        id: sortMenuCol
                        anchors.fill: parent; anchors.margins: 6; spacing: 3
                        Repeater {
                            model: root.sortOptions
                            SlantedButton {
                                id: smBtn
                                required property var modelData
                                required property int index
                                width: parent.width; height: 28; padH: 14; ghost: true
                                active: root.sortKey === modelData.key
                                focused: root.openMenu === "sort" && root.menuFocusIdx === index
                                text: modelData.label
                                fontSans: root.fontSans; fontMono: root.fontMono
                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                fgColor: root.tFg; mutedColor: root.tFg; hoverColor: root.tHover
                                onClicked: {
                                    root.openMenu = ""
                                    keyRoot.forceActiveFocus()
                                    if (root.sortKey !== smBtn.modelData.key) {
                                        root.sortKey = smBtn.modelData.key
                                        root.scheduleSaveFilters()
                                        root.refreshBrowse()
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: root.openMenu === "period"
                    x: (root.openMenu === "period" && shellFrame.width > 0)
                       ? Math.min(shellFrame.width - width - 12, periodMenuBtn.mapToItem(shellFrame, 0, periodMenuBtn.height + 5).x)
                       : 0
                    y: root.openMenu === "period"
                       ? periodMenuBtn.mapToItem(shellFrame, 0, periodMenuBtn.height + 5).y
                       : 0
                    width: 152
                    height: periodMenuCol.implicitHeight + 12
                    radius: 2
                    color: root.tGlassStrong
                    border.width: 1; border.color: root.tBorderStrong
                    z: 60

                    Column {
                        id: periodMenuCol
                        anchors.fill: parent; anchors.margins: 6; spacing: 3
                        Repeater {
                            model: root.periodOptions
                            SlantedButton {
                                id: pmBtn
                                required property var modelData
                                required property int index
                                width: parent.width; height: 28; padH: 14; ghost: true; mono: true; fontSize: 11
                                active: root.periodDays === modelData.days
                                focused: root.openMenu === "period" && root.menuFocusIdx === index
                                text: modelData.label
                                fontSans: root.fontSans; fontMono: root.fontMono
                                accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                fgColor: root.tFg; mutedColor: root.tFg; hoverColor: root.tHover
                                onClicked: {
                                    root.openMenu = ""
                                    keyRoot.forceActiveFocus()
                                    if (root.periodDays !== pmBtn.modelData.days) {
                                        root.periodDays = pmBtn.modelData.days
                                        root.scheduleSaveFilters()
                                        root.refreshBrowse()
                                    }
                                }
                            }
                        }
                    }
                }

                // === NATIVE IN-APP STEAM QR LOGIN & ACCOUNT MODAL ==========
                Rectangle {
                    visible: root.settingsOpen
                    anchors.fill: parent
                    color: "#bf050508"
                    z: 80

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.closeAccountModal()
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(600, parent.width - 40)
                        height: modalCol.implicitHeight + 44
                        radius: 2
                        color: root.tGlassStrong
                        border.width: 1; border.color: root.tBorderStrong
                        clip: true

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.leftMargin: 24; anchors.rightMargin: 24; height: 1
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 0.5; color: root.tBorderStrong }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }

                        MouseArea { anchors.fill: parent }

                        Column {
                            id: modalCol
                            anchors.fill: parent; anchors.margins: 22
                            spacing: 16

                            // Modal Header
                            RowLayout {
                                width: parent.width
                                Row {
                                    spacing: 9
                                    Rectangle {
                                        width: 5; height: 16; color: root.tAccent
                                        anchors.verticalCenter: parent.verticalCenter
                                        transform: Matrix4x4 {
                                            matrix: Qt.matrix4x4(1, -0.24, 0, 1.8,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                        }
                                    }
                                    Text {
                                        text: (!root.steamAuthed || root.qrActive) ? "Sign in to Steam" : "Steam Account"
                                        color: root.tFg
                                        font.family: root.fontSans; font.pixelSize: 16; font.weight: Font.DemiBold
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                SlantedButton {
                                    height: 24; padH: 10; ghost: true; text: "×"; fontSize: 15
                                    fgColor: root.tMuted; hoverColor: root.tHover
                                    onClicked: root.closeAccountModal()
                                }
                            }

                            // Missing downloader notice
                            Rectangle {
                                visible: !root.downloaderKind
                                width: parent.width
                                height: missTxt.implicitHeight + 16
                                radius: 2
                                color: "#22f59e0b"
                                border.width: 1; border.color: "#77f59e0b"
                                Text {
                                    id: missTxt
                                    anchors.fill: parent; anchors.margins: 8
                                    text: "DepotDownloader is missing — run ./install.sh (installs steamdepotdownloader-bin)."
                                    color: "#fde68a"; font.family: root.fontMono; font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                }
                            }

                            // === STATE A: NATIVE STEAM QR CODE SIGN-IN ===
                            RowLayout {
                                visible: root.downloaderKind.length > 0 && (!root.steamAuthed || root.qrActive)
                                width: parent.width
                                spacing: 20

                                // Crisp Native White-Framed SVG QR Card
                                Rectangle {
                                    Layout.preferredWidth: 216
                                    Layout.preferredHeight: 216
                                    Layout.alignment: Qt.AlignTop
                                    radius: 3
                                    color: root.qrSvgPath.length > 0 ? "#ffffff" : Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.94)
                                    border.width: root.qrSvgPath.length > 0 ? 2 : 1
                                    border.color: root.qrSvgPath.length > 0 ? "#ffffff" : root.tBorderStrong
                                    clip: true

                                    Image {
                                        visible: root.qrSvgPath.length > 0
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        source: root.qrSvgPath.length > 0 ? ("file://" + root.qrSvgPath) : ""
                                        sourceSize.width: 420
                                        sourceSize.height: 420
                                        fillMode: Image.PreserveAspectFit
                                        smooth: false
                                        cache: false
                                    }

                                    // Connecting / Verifying / Error overlay inside QR box
                                    Column {
                                        visible: root.qrSvgPath.length === 0 || root.qrStage === "verifying"
                                        anchors.centerIn: parent
                                        width: parent.width - 28
                                        spacing: 10

                                        Rectangle {
                                            visible: root.qrStage !== "error"
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 10; height: 24
                                            color: root.qrStage === "verifying" ? "#34d399" : root.tAccent
                                            transform: Matrix4x4 {
                                                matrix: Qt.matrix4x4(1, -0.24, 0, 3.0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                            }
                                            SequentialAnimation on opacity {
                                                running: root.settingsOpen && (root.qrStage === "connecting" || root.qrStage === "verifying")
                                                loops: Animation.Infinite
                                                NumberAnimation { from: 0.3; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                                                NumberAnimation { from: 1.0; to: 0.3; duration: 650; easing.type: Easing.InOutSine }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: {
                                                if (root.qrStage === "error") return root.qrError || "Sign-in failed"
                                                if (root.qrStage === "verifying") return root.qrMessage || "Approving sign-in…"
                                                if (root.qrActive) return root.qrMessage || "Generating Steam QR…"
                                                return "Ready to generate QR"
                                            }
                                            color: root.qrStage === "error" ? "#fca5a5" : root.tFg
                                            font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                                            wrapMode: Text.Wrap
                                        }

                                        SlantedButton {
                                            visible: !root.qrActive
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            height: 28; padH: 16; primary: true
                                            text: root.qrStage === "error" ? "Try Again" : "Generate QR"
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            onClicked: root.startQrAuth()
                                        }
                                    }

                                    // Dim veil when phone approved & verifying
                                    Rectangle {
                                        visible: root.qrSvgPath.length > 0 && root.qrStage === "verifying"
                                        anchors.fill: parent
                                        color: "#e00a0a0f"
                                    }

                                    // Live 22s auto-rotation progress strip along bottom of QR card
                                    Rectangle {
                                        visible: root.qrSvgPath.length > 0 && (root.qrStage === "ready" || root.qrStage === "refreshing")
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 3
                                        color: "#2209090b"
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: parent.width * Math.max(0, Math.min(1, root.qrProgress))
                                            color: root.qrStage === "refreshing" ? "#f59e0b" : "#10b981"
                                        }
                                    }
                                }

                                // Right Side: Clean 3-Step Guide & Security Transparency
                                Column {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignTop
                                    spacing: 12

                                    SlantedBadge {
                                        text: {
                                            if (root.qrStage === "ready") return root.qrSeq > 1 ? ("LIVE QR · REFRESHED #" + root.qrSeq) : "LIVE QR · SCAN WITH STEAM APP"
                                            if (root.qrStage === "refreshing") return "REFRESHING QR CODE…"
                                            if (root.qrStage === "verifying") return "SIGNING IN…"
                                            if (root.qrStage === "error") return "SIGN-IN ERROR"
                                            return "CONNECTING TO STEAM…"
                                        }
                                        dotColor: root.qrStage === "ready" || root.qrStage === "verifying"
                                                  ? "#34d399"
                                                  : (root.qrStage === "error" ? "#f87171" : "#f59e0b")
                                        borderColor: root.tBorderStrong
                                        fontMono: root.fontMono
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 8

                                        Repeater {
                                            model: [
                                                { num: "01", txt: "Open the Steam Mobile App on your phone" },
                                                { num: "02", txt: "Tap the Steam Guard shield icon → Scan QR" },
                                                { num: "03", txt: "Scan this code & tap Approve — downloads unlock automatically" }
                                            ]
                                            RowLayout {
                                                id: stepRow
                                                required property var modelData
                                                width: parent.width
                                                spacing: 10
                                                Text {
                                                    text: stepRow.modelData.num
                                                    color: root.tAccent
                                                    font.family: root.fontMono; font.pixelSize: 11; font.weight: Font.Bold
                                                    Layout.alignment: Qt.AlignTop
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: stepRow.modelData.txt
                                                    color: root.tFg
                                                    font.family: root.fontSans; font.pixelSize: 12
                                                    wrapMode: Text.Wrap
                                                }
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: root.tBorder }

                                    Text {
                                        width: parent.width
                                        text: "Direct Steam auth via DepotDownloader. No password is entered or stored — only a local Steam refresh token is cached."
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 11
                                        lineHeight: 1.35
                                        wrapMode: Text.Wrap
                                    }

                                    Row {
                                        spacing: 8
                                        SlantedButton {
                                            visible: root.qrActive && root.qrStage !== "verifying"
                                            height: 28; padH: 14; fontSize: 11
                                            text: "New QR"
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tFg; glassColor: root.tGlass
                                            borderColor: root.tBorderStrong; borderStrongColor: root.tBorderStrong
                                            hoverColor: root.tHover
                                            onClicked: root.startQrAuth()
                                        }
                                        SlantedButton {
                                            height: 28; padH: 14; fontSize: 11
                                            text: "Password / Guard (Terminal)"
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tMuted; glassColor: root.tGlass
                                            borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                            hoverColor: root.tHover
                                            onClicked: root.launchTerminalLogin()
                                        }
                                        SlantedButton {
                                            visible: root.steamAuthed && root.qrActive
                                            height: 28; padH: 14; fontSize: 11
                                            text: "Back"
                                            fontSans: root.fontSans; fontMono: root.fontMono
                                            accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                            fgColor: root.tMuted; glassColor: root.tGlass
                                            borderColor: root.tBorder; borderStrongColor: root.tBorderStrong
                                            hoverColor: root.tHover
                                            onClicked: root.stopQrAuth()
                                        }
                                    }
                                }
                            }

                            // === STATE B: VERIFIED SIGNED-IN ACCOUNT CARD ===
                            Rectangle {
                                visible: root.steamAuthed && !root.qrActive
                                width: parent.width
                                height: acctRow.implicitHeight + 24
                                radius: 2
                                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.88)
                                border.width: 1; border.color: "#5534d399"

                                RowLayout {
                                    id: acctRow
                                    anchors.fill: parent; anchors.margins: 12
                                    spacing: 12

                                    Rectangle {
                                        width: 8; height: 8; radius: 4
                                        color: "#34d399"
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            text: root.steamUser ? ("Signed in as " + root.steamUser) : "Signed in to Steam"
                                            color: root.tFg
                                            font.family: root.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold
                                        }
                                        Text {
                                            text: "Steam session active · 1-click Workshop downloads ready"
                                            color: root.tDim
                                            font.family: root.fontMono; font.pixelSize: 10
                                        }
                                    }

                                    SlantedButton {
                                        height: 28; padH: 14; fontSize: 11
                                        text: "Switch Account"
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        fgColor: root.tFg; glassColor: root.tGlass
                                        borderColor: root.tBorderStrong; hoverColor: root.tHover
                                        onClicked: root.startQrAuth()
                                    }

                                    SlantedButton {
                                        height: 28; padH: 14; fontSize: 11; danger: true
                                        text: "Sign out"
                                        fontSans: root.fontSans; fontMono: root.fontMono
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        fgColor: root.tFg; glassColor: root.tGlass
                                        borderColor: root.tBorderStrong; hoverColor: root.tHover
                                        onClicked: root.signOutSteam()
                                    }
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: root.tBorder }

                            // Download Preferences (auto-save instantly on toggle!)
                            Column {
                                width: parent.width
                                spacing: 10

                                Text {
                                    text: "DOWNLOAD PREFERENCES"
                                    color: root.tDim
                                    font.family: root.fontMono; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.1
                                }

                                RowLayout {
                                    width: parent.width
                                    Text {
                                        text: "Mature (NSFW) wallpapers always save to wallpapers/Private/"
                                        color: root.tMuted; font.family: root.fontSans; font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    SlantedBadge {
                                        text: "ALWAYS ON"
                                        dotColor: "#34d399"
                                        bgColor: "#1c34d399"
                                        borderColor: "#6634d399"
                                        textColor: "#a7f3d0"
                                        fontMono: root.fontMono
                                        fontSize: 9
                                    }
                                }

                                RowLayout {
                                    width: parent.width
                                    Text {
                                        text: "Strip audio tracks from downloaded videos"
                                        color: root.tFg; font.family: root.fontSans; font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    SlantedToggle {
                                        checked: root.stripAudio
                                        accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                        surfaceColor: root.tSurface; borderColor: root.tBorderStrong; knobOffColor: root.tMuted
                                        onToggled: {
                                            root.stripAudio = !root.stripAudio
                                            root.saveSettings(root.steamUser, null, root.autoPrivateMature, root.stripAudio)
                                        }
                                    }
                                }

                                SlantedButton {
                                    visible: root.steamLocalCount > 0
                                    width: parent.width; height: 32
                                    enabled: !root.importingSteam
                                    text: root.importingSteam
                                          ? "Importing local Steam videos…"
                                          : ("Import Video Wallpapers from Local Steam (" + root.steamLocalCount + ")")
                                    fontSans: root.fontSans; fontMono: root.fontMono
                                    accentColor: root.tAccent; accentTextColor: root.tOnAccent
                                    fgColor: root.tFg; glassColor: root.tGlass
                                    borderColor: root.tBorderStrong; hoverColor: root.tHover
                                    onClicked: root.importFromSteam()
                                }
                            }
                        }
                    }
                }

                // === FLOATING SW SWITCHER SLANTED PARALLELOGRAM TOAST ======
                Item {
                    id: toastWrap
                    visible: root.toastText.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 40
                    readonly property int pillH: 36
                    readonly property real pillSlant: pillH * 0.24
                    readonly property int coreW: toastRow.implicitWidth + 30
                    width: coreW + pillSlant
                    height: pillH
                    z: 120

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: root.toastError ? "#f02c0a0a" : "#eb0a0a0f"
                            strokeColor: root.toastError ? "#aaef4444" : "#a8ffffff"
                            strokeWidth: 1.2
                            joinStyle: ShapePath.BevelJoin
                            startX: toastWrap.pillSlant + 0.5; startY: 0.5
                            PathLine { x: toastWrap.coreW + toastWrap.pillSlant - 0.5; y: 0.5 }
                            PathLine { x: toastWrap.coreW - 0.5; y: toastWrap.pillH - 0.5 }
                            PathLine { x: 0.5; y: toastWrap.pillH - 0.5 }
                            PathLine { x: toastWrap.pillSlant + 0.5; y: 0.5 }
                        }
                    }

                    Row {
                        id: toastRow
                        anchors.centerIn: parent
                        spacing: 9
                        Rectangle {
                            width: 5; height: 11
                            color: root.toastError ? "#f87171" : "#fafafa"
                            anchors.verticalCenter: parent.verticalCenter
                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(1, -0.24, 0, 1.4,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                            }
                        }
                        Text {
                            text: root.toastText
                            color: root.toastError ? "#fecaca" : "#fafafa"
                            font.family: root.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // === FULL SPATIAL KEYBOARD HANDLER (SW Switcher Arrows + WASD) ===
            Keys.onPressed: event => {
                const typing = searchInput.activeFocus
                const k = event.key
                const hasMod = !!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                const hasShift = !!(event.modifiers & Qt.ShiftModifier)

                if (k === Qt.Key_Q && (event.modifiers & Qt.ControlModifier)) {
                    root.close()
                    event.accepted = true
                    return
                }

                // Q always quits cleanly when not typing in a text field
                if (k === Qt.Key_Q && !typing && !hasMod) {
                    root.close()
                    event.accepted = true
                    return
                }

                // Focus Search (/ or Ctrl+F)
                if ((k === Qt.Key_Slash && !typing && !hasMod)
                    || (k === Qt.Key_F && (event.modifiers & Qt.ControlModifier))) {
                    root.settingsOpen = false
                    root.openMenu = ""
                    if (root.activeTab === "discover") root.switchTab("workshop", false)
                    searchInput.forceActiveFocus()
                    searchInput.selectAll()
                    event.accepted = true
                    return
                }

                if (k === Qt.Key_Escape) {
                    if (root.openMenu.length > 0) {
                        root.openMenu = ""
                        keyRoot.forceActiveFocus()
                    } else if (root.settingsOpen) {
                        root.closeAccountModal()
                    } else if (typing) {
                        keyRoot.forceActiveFocus()
                    } else if (root.focusZone !== "discover" && root.focusZone !== "grid") {
                        root.focusZone = (root.activeTab === "discover") ? "discover" : "grid"
                    } else if (root.inspectorOpen) {
                        root.inspectorOpen = false
                    }
                    event.accepted = true
                    return
                }

                // Ctrl+R refreshes Discover or resets Workshop filters (plain R downloads directly to Private)
                if (k === Qt.Key_R && (event.modifiers & Qt.ControlModifier) && !typing && !root.settingsOpen) {
                    if (root.activeTab === "discover") root.refreshDiscover(true)
                    else if (root.activeTab === "workshop") root.resetFilters()
                    event.accepted = true
                    return
                }

                if (typing || root.settingsOpen) return
                if (hasMod) return

                const isUp    = (k === Qt.Key_Up    || k === Qt.Key_W)
                const isDown  = (k === Qt.Key_Down  || k === Qt.Key_S)
                const isLeft  = (k === Qt.Key_Left  || k === Qt.Key_A)
                const isRight = (k === Qt.Key_Right || k === Qt.Key_D)
                const isAct   = (k === Qt.Key_Return || k === Qt.Key_Enter)
                const isSpace = (k === Qt.Key_Space)

                // Dedicated E shortcut: normal download (Mature / NSFW always goes to wallpapers/Private/)
                if (k === Qt.Key_E && root.openMenu === "") {
                    if (root.selectedItem) root.downloadOrNotify(root.selectedItem, "")
                    event.accepted = true
                    return
                }

                // Dedicated R shortcut: directly download into wallpapers/Private/ (also for non-Mature)
                if (k === Qt.Key_R && root.openMenu === "") {
                    if (root.selectedItem) root.downloadOrNotify(root.selectedItem, "private")
                    event.accepted = true
                    return
                }

                // --- ACTIVE DROPDOWN POPOVER (Sort By / Period) ---
                if (root.openMenu === "sort" || root.openMenu === "period") {
                    const opts = root.openMenu === "sort" ? root.sortOptions : root.periodOptions
                    if (isUp) {
                        root.menuFocusIdx = (root.menuFocusIdx + opts.length - 1) % opts.length
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        root.menuFocusIdx = (root.menuFocusIdx + 1) % opts.length
                        event.accepted = true
                        return
                    }
                    if (isAct || isSpace) {
                        if (root.openMenu === "sort") {
                            const chosen = opts[root.menuFocusIdx]
                            if (chosen && root.sortKey !== chosen.key) {
                                root.sortKey = chosen.key
                                root.scheduleSaveFilters()
                                root.refreshBrowse()
                            }
                        } else {
                            const chosenP = opts[root.menuFocusIdx]
                            if (chosenP && root.periodDays !== chosenP.days) {
                                root.periodDays = chosenP.days
                                root.scheduleSaveFilters()
                                root.refreshBrowse()
                            }
                        }
                        root.openMenu = ""
                        event.accepted = true
                        return
                    }
                    if (isLeft || isRight) {
                        root.openMenu = ""
                        event.accepted = true
                        return
                    }
                    return
                }

                // Global single-key shortcuts (matching SW Switcher)
                if (k === Qt.Key_Q) {
                    root.close()
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_B) {
                    root.openLocalSwitcher()
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_1) {
                    root.switchTab("installed", false)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_2) {
                    root.switchTab("discover", false)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_3) {
                    root.switchTab("workshop", false)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_Tab) {
                    if (root.activeTab === "installed") root.switchTab("discover", false)
                    else if (root.activeTab === "discover") root.switchTab("workshop", false)
                    else root.switchTab("installed", false)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_I) {
                    if (root.focusZone === "inspector") {
                        root.focusZone = (root.activeTab === "discover") ? "discover" : "grid"
                    } else if (hasShift) {
                        root.inspectorOpen = !root.inspectorOpen
                    } else {
                        root.inspectorOpen = true
                        if (root.selectedItem !== null) {
                            root.focusZone = "inspector"
                            root.inspectorFocusIdx = 0
                        }
                    }
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_F && root.activeTab === "workshop") {
                    if (hasShift) {
                        root.sidebarOpen = !root.sidebarOpen
                        if (!root.sidebarOpen && root.focusZone === "sidebar") root.focusZone = "grid"
                        root.scheduleSaveFilters()
                    } else if (root.focusZone === "sidebar") {
                        root.focusZone = "grid"
                    } else {
                        if (!root.sidebarOpen) {
                            root.sidebarOpen = true
                            root.scheduleSaveFilters()
                        }
                        root.focusZone = "sidebar"
                        root.sidebarFocusIdx = Math.max(0, Math.min(root.sidebarItems.length - 1, root.sidebarFocusIdx))
                    }
                    event.accepted = true
                    return
                }

                // --- ZONE 1: TOP TABS BAR ---
                if (root.focusZone === "tabs") {
                    if (isLeft || isRight) {
                        const step = isLeft ? -1 : 1
                        root.tabFocusIdx = (root.tabFocusIdx + 5 + step) % 5
                        if (root.tabFocusIdx === 0) root.switchTab("installed", true)
                        else if (root.tabFocusIdx === 1) root.switchTab("discover", true)
                        else if (root.tabFocusIdx === 2) root.switchTab("workshop", true)
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        if (root.activeTab === "discover") {
                            root.focusZone = "discover"
                            root.syncDiscoverSelection()
                        } else {
                            root.focusZone = "toolbar"
                            root.toolbarFocusIdx = 0
                        }
                        event.accepted = true
                        return
                    }
                    if (isAct || isSpace) {
                        if (root.tabFocusIdx === 0) root.switchTab("installed", false)
                        else if (root.tabFocusIdx === 1) { root.switchTab("discover", false); root.syncDiscoverSelection() }
                        else if (root.tabFocusIdx === 2) root.switchTab("workshop", false)
                        else if (root.tabFocusIdx === 3) root.openLocalSwitcher()
                        else if (root.tabFocusIdx === 4) { root.openAccountModal(false) }
                        event.accepted = true
                        return
                    }
                    return
                }

                // --- ZONE 2: WORKSHOP / INSTALLED SUB-TOOLBAR ---
                if (root.focusZone === "toolbar") {
                    const tb = root.toolbarItemList()
                    const clampedIdx = Math.max(0, Math.min(tb.length - 1, root.toolbarFocusIdx))
                    const curKind = tb[clampedIdx]
                    if (isUp) {
                        root.focusZone = "tabs"
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        if (curKind === "filters" && root.activeTab === "workshop" && root.sidebarOpen) {
                            root.focusZone = "sidebar"
                            root.sidebarFocusIdx = 0
                        } else {
                            root.focusZone = "grid"
                            if (root.selectedIndex < 0 && root.shownItems.length > 0) root.selectCard(0)
                        }
                        event.accepted = true
                        return
                    }
                    if (isLeft || isRight) {
                        const step = isLeft ? -1 : 1
                        root.toolbarFocusIdx = (clampedIdx + tb.length + step) % tb.length
                        event.accepted = true
                        return
                    }
                    if (isAct || isSpace) {
                        root.activateToolbarItem(curKind)
                        event.accepted = true
                        return
                    }
                    return
                }

                // --- ZONE 3: FILTER RESULTS SIDEBAR ---
                if (root.focusZone === "sidebar") {
                    const n = root.sidebarItems.length
                    if (isUp) {
                        if (root.sidebarFocusIdx > 0) {
                            root.sidebarFocusIdx--
                        } else {
                            root.focusZone = "toolbar"
                            root.toolbarFocusIdx = 0
                        }
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        if (root.sidebarFocusIdx < n - 1) {
                            root.sidebarFocusIdx++
                        }
                        event.accepted = true
                        return
                    }
                    if (isRight) {
                        root.focusZone = "grid"
                        if (root.selectedIndex < 0 && root.shownItems.length > 0) root.selectCard(0)
                        event.accepted = true
                        return
                    }
                    if (isAct || isSpace) {
                        root.activateSidebarItem(root.sidebarFocusIdx)
                        event.accepted = true
                        return
                    }
                    return
                }

                // --- ZONE 4: DISCOVER STOREFRONT (Spatial X-Projection + Silky Glide) ---
                if (root.focusZone === "discover") {
                    const maxRow = root.discoverShelves.length
                    const curRowItems = root.discoverRowItems(root.discoverRow)
                    if (isUp) {
                        if (root.discoverRow === 0) {
                            root.discoverAnchorX = -1
                            root.focusZone = "tabs"
                            root.tabFocusIdx = 1
                        } else {
                            root.moveDiscoverVertical(-1)
                        }
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        if (root.discoverRow < maxRow) {
                            root.moveDiscoverVertical(1)
                        } else {
                            root.syncDiscoverSelection(true)
                        }
                        event.accepted = true
                        return
                    }
                    if (isLeft) {
                        if (curRowItems.length > 0) {
                            root.discoverAnchorX = -1
                            root.discoverCol = Math.max(0, root.discoverCol - 1)
                            root.syncDiscoverSelection(false)
                        }
                        event.accepted = true
                        return
                    }
                    if (isRight) {
                        if (curRowItems.length > 0) {
                            root.discoverAnchorX = -1
                            root.discoverCol = Math.min(curRowItems.length - 1, root.discoverCol + 1)
                            root.syncDiscoverSelection(false)
                        }
                        event.accepted = true
                        return
                    }
                    if (isAct && root.selectedItem) {
                        root.downloadOrNotify(root.selectedItem)
                        event.accepted = true
                        return
                    }
                    if (isSpace && root.selectedItem) {
                        root.inspectorOpen = true
                        root.focusZone = "inspector"
                        root.inspectorFocusIdx = 0
                        event.accepted = true
                        return
                    }
                    return
                }

                // --- ZONE 5: RIGHT INSPECTOR PANEL (Zero-Trap: Left ALWAYS exits!) ---
                if (root.focusZone === "inspector") {
                    const rows = root.inspectorRows()
                    if (rows.length === 0) {
                        root.focusZone = (root.activeTab === "discover") ? "discover" : "grid"
                        return
                    }
                    const clamped = Math.max(0, Math.min(rows.length - 1, root.inspectorFocusIdx))
                    const curKind = rows[clamped]
                    if (isUp) {
                        if (clamped > 0) root.inspectorFocusIdx = clamped - 1
                        else root.focusZone = "tabs"
                        event.accepted = true
                        return
                    }
                    if (isDown) {
                        if (clamped < rows.length - 1) root.inspectorFocusIdx = clamped + 1
                        event.accepted = true
                        return
                    }
                    if (isLeft) {
                        root.focusZone = (root.activeTab === "discover") ? "discover" : "grid"
                        event.accepted = true
                        return
                    }
                    if (isRight) {
                        if (curKind === "folder") root.cycleFolder(1)
                        event.accepted = true
                        return
                    }
                    if (isAct || isSpace) {
                        root.activateInspectorRow(curKind)
                        event.accepted = true
                        return
                    }
                    return
                }

                // --- ZONE 6: WORKSHOP / INSTALLED 2D GRID (Clean, Predictable, Zero Hijacks!) ---
                const count = root.shownItems.length
                const cols = Math.max(1, gridArea.cols)

                if (isUp) {
                    if (root.selectedIndex < 0 || root.selectedIndex < cols) {
                        root.focusZone = "toolbar"
                        root.toolbarFocusIdx = root.activeTab === "workshop" ? 1 : 0
                    } else {
                        root.selectCard(root.selectedIndex - cols)
                    }
                    event.accepted = true
                    return
                }
                if (isDown) {
                    if (count === 0) return
                    if (root.selectedIndex < 0) {
                        root.selectCard(0)
                    } else if (root.selectedIndex + cols < count) {
                        root.selectCard(root.selectedIndex + cols)
                    } else if (root.activeTab === "workshop" && root.hasMore && !root.loadingMore) {
                        root.loadMore()
                    } else {
                        root.selectCard(count - 1)
                    }
                    event.accepted = true
                    return
                }
                if (isLeft) {
                    if (count === 0) return
                    if (root.selectedIndex < 0) root.selectCard(0)
                    else if (root.selectedIndex > 0) root.selectCard(root.selectedIndex - 1)
                    event.accepted = true
                    return
                }
                if (isRight) {
                    if (count === 0) return
                    if (root.selectedIndex < 0) root.selectCard(0)
                    else if (root.selectedIndex < count - 1) root.selectCard(root.selectedIndex + 1)
                    else if (root.activeTab === "workshop" && root.hasMore && !root.loadingMore) root.loadMore()
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_Home && count > 0) {
                    root.selectCard(0)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_End && count > 0) {
                    root.selectCard(count - 1)
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_PageUp && count > 0) {
                    root.selectCard(Math.max(0, (root.selectedIndex < 0 ? 0 : root.selectedIndex) - cols * 3))
                    event.accepted = true
                    return
                }
                if (k === Qt.Key_PageDown && count > 0) {
                    root.selectCard(Math.min(count - 1, (root.selectedIndex < 0 ? 0 : root.selectedIndex) + cols * 3))
                    event.accepted = true
                    return
                }
                if (isAct && root.selectedItem) {
                    root.downloadOrNotify(root.selectedItem)
                    event.accepted = true
                    return
                }
                if (isSpace && root.selectedItem) {
                    root.inspectorOpen = true
                    root.focusZone = "inspector"
                    root.inspectorFocusIdx = 0
                    event.accepted = true
                    return
                }
            }
        }
    }
}
