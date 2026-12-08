// sencium — Plasma panel auto-hide delay
//
// Invisible 0x0 helper applet for auto-hiding KDE Plasma panels.
// Plasma's PanelView keeps the panel open while any applet reports
// NeedsAttentionStatus (without stealing focus) and restores auto-hide once
// status drops back to PassiveStatus. We watch pointer hover on the full panel
// window via a non-blocking HoverHandler and keep the panel visible for
// `delaySeconds` (default 10 s) after the cursor leaves.

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.status: keepOpen ? PlasmaCore.Types.NeedsAttentionStatus
                              : PlasmaCore.Types.PassiveStatus

    Layout.minimumWidth: 0
    Layout.maximumWidth: 0
    Layout.preferredWidth: 0
    Layout.minimumHeight: 0
    Layout.maximumHeight: 0
    Layout.preferredHeight: 0
    implicitWidth: 0
    implicitHeight: 0

    readonly property int delayMs: Math.max(1, Plasmoid.configuration.delaySeconds) * 1000
    property bool keepOpen: false

    // Non-blocking HoverHandler parented to the full PanelView contentItem so
    // hover anywhere on the taskbar resets the countdown without intercepting
    // clicks, drags, or wheel events.
    Item {
        id: panelWatcher
        parent: root.Window.contentItem ?? root
        x: 0
        y: 0
        width: parent ? parent.width : 0
        height: parent ? parent.height : 0
        visible: root.Window.contentItem !== null

        HoverHandler {
            id: panelHover
            blocking: false
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop()
                    root.keepOpen = true
                } else if (root.keepOpen) {
                    hideTimer.restart()
                }
            }
        }
    }

    Timer {
        id: hideTimer
        interval: root.delayMs
        repeat: false
        onTriggered: {
            if (!panelHover.hovered) {
                root.keepOpen = false
            }
        }
    }

    Component.onCompleted: {
        keepOpen = true
        hideTimer.restart()
    }

    Component.onDestruction: {
        hideTimer.stop()
        panelWatcher.parent = root
    }

    fullRepresentation: Item {
        implicitWidth: 0
        implicitHeight: 0
    }
}
