import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import ".."
import "../common"

FocusScope {
    id: panel
    FontMetrics { id: versionFont; font.family: Theme.mono; font.pixelSize: 11 }
    readonly property int versionStep: Math.min(172, Updates.packages.reduce((step, pkg) =>
        Math.max(step, 14 + Math.ceil(versionFont.advanceWidth(pkg.old || "")),
                       14 + Math.ceil(versionFont.advanceWidth(pkg.new || ""))), 115))
    readonly property int panelWidth: 190 + 2 * versionStep + 208
    readonly property var stops: [12, 190, 190 + versionStep, panelWidth - 208, panelWidth - 132, panelWidth]
    property var shell
    property bool asking: false
    readonly property string phase: Updates.phase
    readonly property var s: Updates.state
    readonly property bool ready: phase === "idle"
    readonly property int installed: Updates.packages.filter(p => p.status === "done").length
    implicitHeight: column.implicitHeight

    Connections { target: Updates; function onAccepted() { panel.asking = false } }

    Column {
        id: column
        width: parent.width
        Item {
            width: parent.width; height: 36
            Label {
                id: title
                x: 12; anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 14; font.weight: Font.DemiBold
                text: panel.phase === "running" ? `Updating, ${panel.s.percent}%` : panel.phase === "error" ? "Update stopped" : panel.phase === "done" || !Updates.count ? "System is up to date" : Updates.count === 1 ? "1 update" : `${Updates.count} updates`
            }
            Label {
                anchors { left: title.right; leftMargin: 12; right: parent.right; rightMargin: 12; baseline: title.baseline }
                color: Theme.muted
                text: panel.phase === "running" ? panel.s.step || ""
                    : panel.phase === "done" ? [`${panel.installed} installed`, panel.s.removed.length ? `${panel.s.removed.length} unused removed` : "", panel.s.pacnew.length ? `review ${panel.s.pacnew.join(", ")}` : ""].filter(x => x).join(", ")
                    : panel.phase === "error" ? ""
                    : Updates.count ? [Updates.sizeText(Updates.size), panel.s.restart ? "needs a restart" : ""].filter(x => x).join(", ")
                    : Updates.checking ? "Checking…" : panel.s.offline ? "Could not check, no connection" : ""
            }
        }
        Rectangle {
            width: parent.width; height: 2; color: Theme.line
            Rectangle { height: parent.height; width: parent.width * (panel.s.percent || 0) / 100; color: panel.phase === "error" ? Theme.bad : Theme.live; visible: !panel.ready }
        }

        // Both rows use the same stops, with a gutter before every column.
        component Cell: Label {
            required property int col
            x: panel.stops[col]
            width: panel.stops[col + 1] - x - 12
            horizontalAlignment: col >= 3 ? Text.AlignRight : Text.AlignLeft
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: 12
            HoverHandler { id: hover }
            Controls.ToolTip.visible: truncated && hover.hovered
            Controls.ToolTip.text: text
        }
        Item {
            width: parent.width; height: 23; visible: Updates.count > 0
            Cell { col: 0; text: "Package"; color: Theme.subtle }
            Cell { col: 1; text: "Installed"; color: Theme.subtle }
            Cell { col: 2; text: "New"; color: Theme.subtle }
            Cell { col: 3; text: "Size"; color: Theme.subtle }
            Cell { col: 4; text: panel.ready ? "Source" : "State"; color: Theme.subtle }
            Rectangle { width: parent.width; height: 1; anchors.bottom: parent.bottom; color: Theme.line }
        }
        ListView {
            id: list
            width: parent.width
            height: Math.min(Updates.count, 16) * 23
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Updates.packages
            readonly property int current: Updates.running ? Updates.packages.findIndex(p => p.status === "installing" || p.status === "downloading") : -1
            onModelChanged: if (current >= 0) positionViewAtIndex(current, ListView.Contain)
            delegate: Rectangle {
                id: line
                required property var modelData
                readonly property bool done: modelData.status === "done"
                readonly property bool busy: Updates.running && (modelData.status === "installing" || modelData.status === "downloading")
                width: ListView.view.width; height: 23
                color: busy ? Theme.hover : "transparent"
                Cell { col: 0; text: line.modelData.name; font.weight: line.done ? Font.Normal : Font.Medium; color: line.done ? Theme.subtle : Theme.ink; font.pixelSize: 13 }
                Cell { col: 1; text: line.modelData.old; font: versionFont.font; color: line.done ? Theme.subtle : Theme.muted }
                Cell { col: 2; text: line.modelData.new; font: versionFont.font; color: line.done ? Theme.subtle : Theme.ink }
                Cell { col: 3; text: Updates.sizeText(line.modelData.size); color: line.done ? Theme.subtle : Theme.ink }
                Cell {
                    col: 4
                    text: panel.ready ? line.modelData.source : ({ done: "Installed", installing: "Installing", downloading: "Loading" })[line.modelData.status] || (Updates.running ? "Waiting" : "Skipped")
                    color: line.busy ? Theme.live : line.done ? Theme.subtle : Theme.muted
                }
                Rectangle { width: parent.width; height: 1; anchors.bottom: parent.bottom; color: Theme.hover }
            }
        }
        Label {
            visible: panel.phase === "error"
            x: 12; width: parent.width - 24; topPadding: 12
            wrapMode: Text.Wrap; maximumLineCount: 4
            color: Theme.bad
            text: panel.s.error || ""
        }

        // Footer
        Item {
            width: parent.width; height: 44
            Row {
                visible: panel.asking
                anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 8; bottomMargin: 8 }
                spacing: 8
                Field {
                    id: password
                    width: parent.width - back.width - go.width - 16
                    secret: true
                    placeholder: "Password"
                    failed: Updates.problem !== ""
                    onAccepted: if (text) { Updates.start(text); text = "" }
                }
                Btn { id: back; text: "Back"; onClicked: { panel.asking = false; Updates.problem = "" } }
                Btn { id: go; primary: true; text: Updates.verifying ? "Checking" : "Continue"; onClicked: password.accepted() }
            }
            Item {
                visible: !panel.asking
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                MouseArea {
                    visible: panel.ready && Updates.count > 0
                    width: box.width + boxText.width + 10; height: parent.height
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Updates.restartAfter = !Updates.restartAfter
                    Rectangle {
                        id: box
                        width: 15; height: 15; radius: Look.radius(4); anchors.verticalCenter: parent.verticalCenter
                        color: Updates.restartAfter ? Theme.light : "transparent"
                        border { width: 1; color: Updates.restartAfter ? Theme.light : Theme.control }
                        Glyph { anchors.centerIn: parent; width: 12; height: 12; visible: Updates.restartAfter; name: "check"; color: Theme.surface }
                    }
                    Label { id: boxText; x: 23; anchors.verticalCenter: parent.verticalCenter; text: "Restart when finished, if needed" }
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    color: panel.phase === "running" ? Theme.muted : Theme.ink
                    text: panel.phase === "running" ? (Updates.restartAfter ? "Restarts when finished, if needed" : "Will not restart")
                        : Updates.countdown > 0 ? `Restarting in ${Updates.countdown} s`
                        : panel.phase === "done" && panel.s.restart ? "Restart to use the new versions" : ""
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Btn { visible: panel.ready && !Updates.count; text: "Check again"; onClicked: Updates.check() }
                    Btn { visible: panel.ready && Updates.count > 0; primary: true; text: "Update"; onClicked: { panel.asking = true; password.input.forceActiveFocus() } }
                    Btn { visible: panel.phase === "running"; text: "Hide"; onClicked: panel.shell.close() }
                    Btn { visible: panel.phase === "error"; text: "Open log"; onClicked: { Quickshell.execDetached(["xdg-open", (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/sencium/update.log"]); panel.shell.close() } }
                    Btn { visible: panel.phase === "error"; primary: true; text: "Check again"; onClicked: Updates.check() }
                    Btn { visible: Updates.countdown > 0; text: "Not now"; onClicked: Updates.countdown = 0 }
                    Btn { visible: panel.phase === "done" && !panel.s.restart; text: "Close"; onClicked: panel.shell.close() }
                    Btn { visible: panel.phase === "done" && !!panel.s.restart; primary: true; text: "Restart now"; onClicked: Updates.restart() }
                }
            }
        }
        Label {
            visible: panel.asking
            x: 12; bottomPadding: 10
            color: Updates.problem ? Theme.bad : Theme.subtle
            text: Updates.problem || "Asked once for the whole run. No more questions after this."
        }
    }
}
