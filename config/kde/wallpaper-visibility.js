// Subtract each visible window from the usable desktop. Tiled windows can
// cover a screen together, even when no individual window is maximized.
function subtract(rect, windowRect) {
    const left = Math.max(rect.x, windowRect.x)
    const top = Math.max(rect.y, windowRect.y)
    const right = Math.min(rect.x + rect.width, windowRect.x + windowRect.width)
    const bottom = Math.min(rect.y + rect.height, windowRect.y + windowRect.height)
    if (right <= left || bottom <= top) return [rect]
    return [
        {x: rect.x, y: rect.y, width: rect.width, height: top - rect.y},
        {x: rect.x, y: bottom, width: rect.width, height: rect.y + rect.height - bottom},
        {x: rect.x, y: top, width: left - rect.x, height: bottom - top},
        {x: right, y: top, width: rect.x + rect.width - right, height: bottom - top}
    ].filter(r => r.width > 0 && r.height > 0)
}

function visibleOn(screen, windows) {
    const desktop = workspace.currentDesktopForScreen
        ? workspace.currentDesktopForScreen(screen) : workspace.currentDesktop
    let remaining = [workspace.clientArea(KWin.MaximizeArea, screen, desktop)]
    for (const w of windows) {
        // Shell layers can cover a whole output with a transparent surface.
        // Counting the picker or lyrics would hide their own wallpaper.
        if (w.deleted || w.desktopWindow || w.dock || w.resourceClass === "quickshell") continue
        if ((!w.normalWindow && !w.fullScreen && !w.dialog) || w.minimized || w.hidden || w.opacity < 1) continue
        if (w.desktops.length && !w.desktops.includes(desktop)) continue
        if (w.activities.length && !w.activities.includes(workspace.currentActivity)) continue
        let next = []
        for (const rect of remaining) next = next.concat(subtract(rect, w.frameGeometry))
        remaining = next
        if (!remaining.length) return false
    }
    return true
}

let previous
function refresh() {
    const windows = workspace.windowList()
    // Output names match Quickshell even if Plasma's numeric order changes.
    // A swap of free and covered screens keeps the aggregate unchanged.
    const outputs = Object.create(null)
    for (const screen of workspace.screens) {
        if (screen.name) outputs[screen.name] = workspace.showingDesktop || visibleOn(screen, windows)
    }
    const snapshot = JSON.stringify(outputs)
    if (previous === snapshot) return
    previous = snapshot
    callDBus("org.sencium.Wallpaper", "/Wallpaper", "org.sencium.Wallpaper", "Outputs", snapshot)
}

function watchWindow(w) {
    for (const signal of ["minimizedChanged", "fullScreenChanged", "frameGeometryChanged",
                          "desktopsChanged", "activitiesChanged", "hiddenChanged", "opacityChanged", "outputChanged"]) {
        if (w[signal]) w[signal].connect(refresh)
    }
}
workspace.windowList().forEach(watchWindow)
workspace.windowAdded.connect(w => { watchWindow(w); refresh() })
for (const signal of ["windowRemoved", "screensChanged", "showingDesktopChanged",
                      "currentDesktopChanged", "currentActivityChanged", "virtualScreenGeometryChanged",
                      "currentDesktopForScreenChanged", "clientAreaChanged"]) {
    if (workspace[signal]) workspace[signal].connect(refresh)
}
refresh()
