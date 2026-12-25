// Notification server: `popups` are on screen, `history` stays in the calendar panel
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root
    property bool quiet: false
    property var popups: []
    readonly property var history: server.trackedNotifications.values.slice().reverse()

    function hide(n) { popups = popups.filter(p => p.n !== n) }
    function dismiss(n) { hide(n); n.dismiss() }
    function clear() { popups = []; history.forEach(n => n.dismiss()) }
    function activate(n) {
        const action = n.actions.find(a => a.identifier === "default")
        if (action) action.invoke()
        dismiss(n)
    }
    function icon(n) {
        if (n.image) return n.image
        if (n.appIcon) return n.appIcon
        return DesktopEntries.heuristicLookup(n.desktopEntry || n.appName)?.icon || "dialog-information"
    }
    // Bodies may carry simple markup; show the words only
    function plain(text) { return text.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&amp;/g, "&").trim() }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true
            n.closed.connect(() => root.hide(n))
            const critical = n.urgency === NotificationUrgency.Critical
            if (n.lastGeneration || (root.quiet && !critical)) return
            const time = critical ? 0 : (n.expireTimeout > 0 ? Math.max(3000, n.expireTimeout * (n.expireTimeout < 100 ? 1000 : 1)) : 6000)
            root.popups = root.popups.filter(p => p.n !== n).concat([{ n: n, until: time ? Date.now() + time : 0 }]).slice(-3)
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: root.popups.some(p => p.until)
        onTriggered: {
            const late = root.popups.filter(p => p.until && p.until < Date.now())
            if (!late.length) return
            root.popups = root.popups.filter(p => !late.includes(p))
            late.forEach(p => { if (p.n.transient) p.n.expire() })
        }
    }
}
