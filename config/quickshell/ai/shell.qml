// sencium — Ask AI overlay
//
// A prompt over the desktop that sends questions to Google Antigravity
// (`agy`) through bin/sencium-ai and streams the answer back.
//
// Start: sencium-switcher ai   (Copilot key / F23, or ai_shortcut in install.conf)
//
// Keys:  Enter      send              Shift+Enter   new line
//        Ctrl+M     pick model        Ctrl+N        new conversation
//        Ctrl+Shift+C  copy last answer
//        Esc        stop / close
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-ai"
    readonly property string themeFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                        + "/sencium/theme.json"

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0 ? "Geist" : "Sans"
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font" : "Monospace"

    property color tBg: "#0a0a0f"
    property color tAccent: "#f4f4f5"
    property color tFg: "#f5f5f7"
    property bool tLight: false
    readonly property color tLine: tLight ? "#22000000" : "#22ffffff"
    readonly property color tMuted: tLight ? "#5e5e6d" : "#8e8e9c"
    readonly property color tOnAccent: (0.299 * tAccent.r + 0.587 * tAccent.g + 0.114 * tAccent.b) > 0.55
                                       ? "#09090b" : "#ffffff"

    FileView {
        path: root.themeFile
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.bg) root.tBg = d.bg
                if (d.accent) root.tAccent = d.accent
                if (d.fg) root.tFg = d.fg
                if (d.light !== undefined) root.tLight = !!d.light
            } catch (e) {}
        }
    }

    // --- State -------------------------------------------------------------
    property var models: []
    property string model: ""                 // "" = agy's default
    property bool pickingModel: false
    property int pickIdx: 0

    property string conversationId: ""
    property var messages: []                 // { role: "user"|"ai"|"error", text }
    property bool busy: false
    property string activity: ""
    property int copiedIdx: -1

    readonly property bool expanded: messages.length > 0
    readonly property string modelLabel: {
        const m = models.find(x => x.id === model)
        return m ? m.label : (model || "Default model")
    }

    Process {
        command: [root.backend, "models"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.models = d.models || []
                    if (d.model) root.model = d.model
                } catch (e) {}
            }
        }
    }

    Process {
        id: askProc
        stdout: SplitParser { onRead: data => root.handleLine(data) }
        onExited: { root.busy = false; root.activity = "" }
    }

    Process { id: copyProc }
    Timer { id: copiedTimer; interval: 1500; onTriggered: root.copiedIdx = -1 }

    function updateLast(patch) {
        const list = messages.slice()
        const last = list.length - 1
        if (last < 0 || list[last].role !== "ai") return
        list[last] = Object.assign({}, list[last], patch)
        messages = list
        Qt.callLater(scrollToBottom)
    }

    function send(raw) {
        const text = raw.trim()
        if (!text || busy) return
        messages = messages.concat([{ role: "user", text: text }, { role: "ai", text: "" }])
        busy = true
        activity = "Thinking"
        const cmd = [backend, "ask"]
        if (model) cmd.push("--model", model)
        if (conversationId) cmd.push("--conversation", conversationId)
        cmd.push(text)
        askProc.command = cmd
        askProc.running = true
        input.text = ""
        Qt.callLater(scrollToBottom)
    }

    function handleLine(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }
        if (ev.type === "init") {
            conversationId = ev.cid || conversationId
        } else if (ev.type === "activity") {
            activity = ev.label
        } else if (ev.type === "delta") {
            activity = ""
            updateLast({ text: (messages[messages.length - 1].text || "") + ev.text })
        } else if (ev.type === "done") {
            conversationId = ev.cid || conversationId
            if (ev.text) updateLast({ text: ev.text })
            busy = false
            activity = ""
        } else if (ev.type === "error") {
            const list = messages.slice()
            if (list.length && list[list.length - 1].role === "ai" && !list[list.length - 1].text) list.pop()
            list.push({ role: "error", text: ev.text || "Request failed" })
            messages = list
            busy = false
            activity = ""
        }
    }

    function stop() {
        if (!busy) return
        askProc.running = false
        busy = false
        activity = ""
    }

    function newConversation() {
        stop()
        conversationId = ""
        messages = []
        input.text = ""
    }

    function copy(idx) {
        const m = messages[idx]
        if (!m || !m.text) return
        copyProc.command = ["wl-copy", "--", m.text]
        copyProc.startDetached()
        copiedIdx = idx
        copiedTimer.restart()
    }

    function copyLast() {
        for (let i = messages.length - 1; i >= 0; i--) {
            if (messages[i].role === "ai" && messages[i].text) { copy(i); return }
        }
    }

    function openPicker() {
        if (!models.length) return
        pickIdx = Math.max(0, models.findIndex(m => m.id === model))
        pickingModel = true
        modelList.positionViewAtIndex(pickIdx, ListView.Center)
    }

    function pick(idx) {
        if (idx >= 0 && idx < models.length) model = models[idx].id
        pickingModel = false
        input.forceActiveFocus()
    }

    function scrollToBottom() {
        chat.contentY = Math.max(0, chat.contentHeight - chat.height)
    }

    // --- Overlay -----------------------------------------------------------
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            color: "#66000000"
            MouseArea {
                anchors.fill: parent
                onClicked: root.pickingModel ? root.pickingModel = false : Qt.quit()
            }
        }

        Rectangle {
            id: sheet
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - 64, 760)
            height: root.expanded ? Math.min(parent.height - 160, 640) : composer.height
            y: root.expanded ? Math.round((parent.height - height) / 2) : Math.round(parent.height * 0.3)
            color: root.tBg
            border.width: 1
            border.color: root.tLine
            clip: true
            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

            // Transcript
            Flickable {
                id: chat
                visible: root.expanded
                anchors.top: parent.top
                anchors.bottom: composer.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 1
                contentHeight: transcript.implicitHeight + 48
                clip: true
                interactive: false

                Column {
                    id: transcript
                    x: 28; y: 24
                    width: chat.width - 56
                    spacing: 22

                    Repeater {
                        model: root.messages
                        delegate: Column {
                            id: msg
                            required property var modelData
                            required property int index
                            readonly property bool last: index === root.messages.length - 1
                            width: transcript.width
                            spacing: 6

                            Text {
                                visible: msg.modelData.role === "user"
                                width: parent.width
                                text: msg.modelData.text
                                color: root.tMuted
                                font.family: root.fontSans
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                            }

                            Text {
                                visible: msg.modelData.role === "error"
                                width: parent.width
                                text: msg.modelData.text
                                color: "#e06070"
                                font.family: root.fontSans
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                            }

                            Text {
                                visible: msg.modelData.role === "ai" && msg.last && root.activity.length > 0
                                text: root.activity + "…"
                                color: root.tMuted
                                font.family: root.fontMono
                                font.pixelSize: 11
                            }

                            TextEdit {
                                visible: msg.modelData.role === "ai" && !!msg.modelData.text
                                width: parent.width
                                readOnly: true
                                selectByMouse: true
                                textFormat: TextEdit.MarkdownText
                                text: msg.modelData.text || ""
                                color: root.tFg
                                selectionColor: root.tAccent
                                selectedTextColor: root.tOnAccent
                                font.family: root.fontSans
                                font.pixelSize: 14
                                wrapMode: TextEdit.Wrap
                            }

                            Text {
                                visible: msg.modelData.role === "ai" && !!msg.modelData.text && !(msg.last && root.busy)
                                text: root.copiedIdx === msg.index ? "Copied" : "Copy"
                                color: copyMa.containsMouse ? root.tFg : root.tMuted
                                font.family: root.fontSans
                                font.pixelSize: 11
                                MouseArea {
                                    id: copyMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copy(msg.index)
                                }
                            }
                        }
                    }
                }
            }

            SmoothScroller {
                visible: root.expanded
                anchors.fill: chat
                flickable: chat
                orientation: Qt.Vertical
            }

            // Composer
            Item {
                id: composer
                anchors.bottom: parent.bottom
                width: parent.width
                height: Math.max(56, Math.min(160, input.contentHeight + 34))

                Rectangle {
                    visible: root.expanded
                    width: parent.width; height: 1
                    color: root.tLine
                }

                TextEdit {
                    id: input
                    anchors.left: parent.left
                    anchors.right: modelText.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 22
                    anchors.rightMargin: 16
                    focus: true
                    color: root.tFg
                    font.family: root.fontSans
                    font.pixelSize: 15
                    wrapMode: TextEdit.Wrap
                    selectionColor: root.tAccent
                    selectedTextColor: root.tOnAccent
                    Component.onCompleted: forceActiveFocus()

                    Text {
                        visible: !input.text
                        text: root.busy ? "" : (root.expanded ? "Reply" : "Ask anything")
                        color: root.tMuted
                        font: input.font
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier
                        if (root.pickingModel) {
                            if (event.key === Qt.Key_Up) root.pickIdx = Math.max(0, root.pickIdx - 1)
                            else if (event.key === Qt.Key_Down) root.pickIdx = Math.min(root.models.length - 1, root.pickIdx + 1)
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.pick(root.pickIdx)
                            else if (event.key === Qt.Key_Escape) root.pickingModel = false
                            else return
                            modelList.positionViewAtIndex(root.pickIdx, ListView.Contain)
                            event.accepted = true
                            return
                        }
                        if (event.key === Qt.Key_Escape) {
                            root.busy ? root.stop() : Qt.quit()
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                   && !(event.modifiers & Qt.ShiftModifier)) {
                            root.send(input.text)
                        } else if (ctrl && event.key === Qt.Key_M) {
                            root.openPicker()
                        } else if (ctrl && event.key === Qt.Key_N) {
                            root.newConversation()
                        } else if (ctrl && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_C) {
                            root.copyLast()
                        } else if (event.key === Qt.Key_PageUp) {
                            chat.contentY = Math.max(0, chat.contentY - chat.height * 0.8)
                        } else if (event.key === Qt.Key_PageDown) {
                            root.scrollToBottom()
                        } else {
                            return
                        }
                        event.accepted = true
                    }
                }

                Text {
                    id: modelText
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.modelLabel
                    color: modelMa.containsMouse || root.pickingModel ? root.tFg : root.tMuted
                    font.family: root.fontMono
                    font.pixelSize: 11
                    MouseArea {
                        id: modelMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pickingModel ? root.pickingModel = false : root.openPicker()
                    }
                }
            }
        }

        // Model list, under the sheet's right edge
        Rectangle {
            visible: root.pickingModel
            x: sheet.x + sheet.width - width
            y: sheet.y + sheet.height + 8
            width: 280
            height: Math.min(360, root.models.length * 30 + 12)
            color: root.tBg
            border.width: 1
            border.color: root.tLine

            ListView {
                id: modelList
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                model: root.models
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 30
                    color: index === root.pickIdx ? Qt.rgba(root.tFg.r, root.tFg.g, root.tFg.b, 0.08) : "transparent"
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 12
                        text: row.modelData.label
                        color: row.modelData.id === root.model ? root.tFg : root.tMuted
                        font.family: root.fontSans
                        font.pixelSize: 13
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: root.pickIdx = row.index
                        onClicked: root.pick(row.index)
                    }
                }
            }
        }
    }
}
