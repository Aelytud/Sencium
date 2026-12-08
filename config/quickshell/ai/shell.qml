// sencium — Ask AI overlay
//
// Google Antigravity's CLI (`agy`) as an overlay: it looks and works like the
// terminal UI, and everything is reachable from the keyboard. The work is done
// by bin/sencium-ai, which runs one `agy --print` per turn and keeps the
// conversation going with --conversation.
//
// Start: sencium-switcher ai   (Copilot key / F23, or ai_shortcut in install.conf)
//
// Keys:  Enter        send                 Shift+Enter   new line
//        /            commands (Tab / Enter completes, ↑/↓ choose)
//        Shift+Tab    cycle mode: auto → plan → accept edits
//        ↑ / ↓        prompt history       PageUp/Down   scroll
//        Esc          close menu / interrupt / close
//        Ctrl+C       clear input / interrupt / close
//        Ctrl+L       new conversation     Ctrl+Y        copy last answer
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
    readonly property string home: Quickshell.env("HOME")

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string mono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                   ? "MesloLGS Nerd Font" : "Monospace"

    property color tBg: "#0a0a0f"
    property color tAccent: "#f4f4f5"
    property color tFg: "#e8e8ec"
    property bool tLight: false
    readonly property color tLine: tLight ? "#33000000" : "#33ffffff"
    readonly property color tMuted: tLight ? "#5e5e6d" : "#80808e"
    readonly property color tRed: "#e06070"
    readonly property color tGreen: "#7fc98f"
    readonly property color tYellow: "#e0b860"
    readonly property int fontPx: 14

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

    // --- Settings ----------------------------------------------------------
    readonly property var modes: [
        { key: "auto",         label: "auto",         hint: "runs tools on its own" },
        { key: "plan",         label: "plan",         hint: "plans first, asks before acting" },
        { key: "accept-edits", label: "accept edits", hint: "edits files without asking" }
    ]
    readonly property var efforts: ["low", "medium", "high", "xhigh", "max"]
    readonly property var localCommands: [
        { cmd: "/model",  desc: "Choose the model" },
        { cmd: "/mode",   desc: "auto, plan or accept edits (Shift+Tab)" },
        { cmd: "/effort", desc: "Reasoning effort" },
        { cmd: "/resume", desc: "Continue a saved conversation" },
        { cmd: "/new",    desc: "Start a new conversation (Ctrl+L)" },
        { cmd: "/cwd",    desc: "Working directory: /cwd <path>" },
        { cmd: "/usage",  desc: "Show quota usage" },
        { cmd: "/copy",   desc: "Copy the last answer (Ctrl+Y)" },
        { cmd: "/help",   desc: "Keys and commands" },
        { cmd: "/quit",   desc: "Close" }
    ]

    property var models: []
    property var agyCommands: []
    property string model: ""
    property string mode: "auto"
    property string effort: "medium"
    property string cwd: home

    // --- Session -----------------------------------------------------------
    // Entries: { kind: "user"|"ai"|"tool"|"info"|"error", text }
    property var lines: []
    property string conversationId: ""
    property string conversationTitle: ""
    property bool busy: false
    property bool thinking: false
    property double turnStarted: 0
    property int elapsed: 0
    property int spinnerFrame: 0
    readonly property var spinner: ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]

    property var history: []
    property int historyIdx: -1
    property string draft: ""

    // Menu under the prompt: slash completion or a picker opened by a command.
    property string menuKind: ""              // "" | "slash" | "model" | "mode" | "effort" | "resume"
    property var menuItems: []                // { key, label, desc }
    property int menuIdx: 0

    readonly property string modelLabel: {
        const m = models.find(x => x.id === model)
        return m ? m.label : (model || "default model")
    }
    readonly property string cwdLabel: cwd.indexOf(home) === 0 ? "~" + cwd.slice(home.length) : cwd

    // --- Backend -----------------------------------------------------------
    Process {
        command: [root.backend, "meta"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.models = d.models || []
                    root.agyCommands = d.commands || []
                    const s = d.settings || {}
                    if (s.model) root.model = s.model
                    if (s.mode) root.mode = s.mode
                    if (s.effort) root.effort = s.effort
                    if (s.cwd) root.cwd = s.cwd
                } catch (e) {}
            }
        }
    }

    Process {
        id: askProc
        stdout: SplitParser { onRead: data => root.handleEvent(data) }
        onExited: root.finishTurn()
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    const items = (d.conversations || []).map(c => ({
                        key: c.id, label: c.title, desc: c.modified + "  " + c.size }))
                    if (items.length) root.openMenu("resume", items, 0)
                    else root.info("No saved conversations.")
                } catch (e) {}
            }
        }
    }

    Process {
        id: historyProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.lines = (d.messages || []).map(m => ({ kind: m.role, text: m.text }))
                    root.info("Resumed: " + root.conversationTitle)
                } catch (e) {}
            }
        }
    }

    Process {
        id: usageProc
        command: [root.backend, "usage"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.info(JSON.parse(this.text).text) } catch (e) {}
            }
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (!d.ok) root.error(d.error)
                    else if (d.settings) root.cwd = d.settings.cwd
                } catch (e) {}
            }
        }
    }

    Process { id: copyProc }

    Timer {
        interval: 80
        repeat: true
        running: root.busy
        onTriggered: {
            root.spinnerFrame = (root.spinnerFrame + 1) % root.spinner.length
            root.elapsed = Math.floor((Date.now() - root.turnStarted) / 1000)
        }
    }

    // --- Transcript --------------------------------------------------------
    function push(kind, text) {
        lines = lines.concat([{ kind: kind, text: text }])
        Qt.callLater(scrollToBottom)
    }
    function info(text) { push("info", text) }
    function error(text) { push("error", text) }

    function appendAnswer(text) {
        const list = lines.slice()
        const last = list.length - 1
        if (last >= 0 && list[last].kind === "ai" && busy) list[last] = { kind: "ai", text: list[last].text + text }
        else list.push({ kind: "ai", text: text })
        lines = list
        Qt.callLater(scrollToBottom)
    }

    function scrollToBottom() {
        chat.contentY = Math.max(0, chat.contentHeight - chat.height)
    }

    // --- Turns -------------------------------------------------------------
    function send(text) {
        if (busy) return
        push("user", text)
        if (history[history.length - 1] !== text) history = history.concat([text])
        historyIdx = -1
        busy = true
        thinking = true
        turnStarted = Date.now()
        elapsed = 0
        const cmd = [backend, "ask", "--mode", mode, "--effort", effort, "--cwd", cwd]
        if (model) cmd.push("--model", model)
        if (conversationId) cmd.push("--conversation", conversationId)
        cmd.push(text)
        askProc.command = cmd
        askProc.running = true
    }

    function handleEvent(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }
        if (ev.type === "init") {
            conversationId = ev.cid || conversationId
        } else if (ev.type === "thinking") {
            thinking = true
        } else if (ev.type === "tool") {
            thinking = true
            push("tool", ev.label)
        } else if (ev.type === "delta") {
            thinking = false
            appendAnswer(ev.text)
        } else if (ev.type === "done") {
            conversationId = ev.cid || conversationId
            const list = lines.slice()
            const last = list.length - 1
            if (ev.text) {
                if (last >= 0 && list[last].kind === "ai") list[last] = { kind: "ai", text: ev.text }
                else list.push({ kind: "ai", text: ev.text })
                lines = list
            }
            finishTurn()
        } else if (ev.type === "error") {
            error(ev.text || "Request failed")
            finishTurn()
        }
    }

    function finishTurn() {
        if (!busy) return
        busy = false
        thinking = false
        Qt.callLater(scrollToBottom)
    }

    function interrupt() {
        if (!busy) return
        askProc.running = false
        finishTurn()
        info("Interrupted.")
    }

    function newConversation() {
        interrupt()
        lines = []
        conversationId = ""
        conversationTitle = ""
    }

    function copyLast() {
        for (let i = lines.length - 1; i >= 0; i--) {
            if (lines[i].kind === "ai") {
                copyProc.command = ["wl-copy", "--", lines[i].text]
                copyProc.startDetached()
                info("Copied the last answer.")
                return
            }
        }
    }

    function save(key, value) {
        saveProc.command = [backend, "save", key, value]
        saveProc.running = true
    }

    function setMode(m) { mode = m; save("mode", m) }
    function cycleMode() {
        const i = modes.findIndex(m => m.key === mode)
        setMode(modes[(i + 1) % modes.length].key)
    }

    // --- Commands & menus --------------------------------------------------
    readonly property var allCommands: localCommands.concat(agyCommands)

    function openMenu(kind, items, idx) {
        menuKind = kind
        menuItems = items
        menuIdx = Math.max(0, Math.min(items.length - 1, idx))
        menuList.positionViewAtIndex(menuIdx, ListView.Contain)
    }
    function closeMenu() { menuKind = ""; menuItems = [] }

    function updateSlashMenu() {
        const t = input.text
        if (menuKind && menuKind !== "slash") return
        if (!t.startsWith("/") || /\s/.test(t)) { if (menuKind === "slash") closeMenu(); return }
        const items = allCommands.filter(c => c.cmd.indexOf(t) === 0)
                                 .map(c => ({ key: c.cmd, label: c.cmd, desc: c.desc }))
        if (items.length) openMenu("slash", items, 0)
        else closeMenu()
    }

    function acceptMenu() {
        const item = menuItems[menuIdx]
        const kind = menuKind
        closeMenu()
        if (!item) return
        if (kind === "slash") {
            input.text = item.key + " "
            input.cursorPosition = input.text.length
            // Local commands without an argument run right away; agy's own
            // commands and /cwd wait for the rest of the line.
            if (item.key !== "/cwd" && localCommands.some(c => c.cmd === item.key)) submit()
        } else if (kind === "model") {
            model = item.key; save("model", item.key)
        } else if (kind === "mode") {
            setMode(item.key)
        } else if (kind === "effort") {
            effort = item.key; save("effort", item.key)
        } else if (kind === "resume") {
            interrupt()
            conversationId = item.key
            conversationTitle = item.label
            lines = []
            historyProc.command = [backend, "history", item.key]
            historyProc.running = true
        }
    }

    function runLocal(cmd, arg) {
        switch (cmd) {
        case "/model":
            if (!models.length) { error("agy returned no models."); return true }
            openMenu("model", models.map(m => ({ key: m.id, label: m.label, desc: m.id })),
                     models.findIndex(m => m.id === model))
            return true
        case "/mode":
            openMenu("mode", modes.map(m => ({ key: m.key, label: m.label, desc: m.hint })),
                     modes.findIndex(m => m.key === mode))
            return true
        case "/effort":
            openMenu("effort", efforts.map(e => ({ key: e, label: e, desc: "" })), efforts.indexOf(effort))
            return true
        case "/resume": listProc.command = [backend, "conversations"]; listProc.running = true; return true
        case "/new": case "/clear": newConversation(); return true
        case "/cwd":
            if (arg) save("cwd", arg)
            else info("Working directory: " + cwdLabel + "  — change it with /cwd <path>")
            return true
        case "/usage": usageProc.running = true; return true
        case "/copy": copyLast(); return true
        case "/quit": case "/exit": Qt.quit(); return true
        case "/help":
            info("Enter send · Shift+Enter new line · / commands · Shift+Tab mode · ↑↓ history\n"
                 + "Esc interrupt/close · Ctrl+C clear · Ctrl+L new · Ctrl+Y copy · PageUp/PageDown scroll\n\n"
                 + allCommands.map(c => c.cmd + "  " + c.desc).join("\n"))
            return true
        }
        return false
    }

    function submit() {
        const text = input.text.trim()
        if (!text) return
        const m = text.match(/^(\/\S+)\s*([\s\S]*)$/)
        if (m && runLocal(m[1], m[2].trim())) {
            input.text = ""
            return
        }
        if (busy) return
        input.text = ""
        send(text)
    }

    function browseHistory(step) {
        if (!history.length) return false
        if (historyIdx < 0) {
            if (step > 0) return false
            draft = input.text
            historyIdx = history.length - 1
        } else {
            historyIdx += step
            if (historyIdx >= history.length) { historyIdx = -1; input.text = draft; return true }
            historyIdx = Math.max(0, historyIdx)
        }
        input.text = history[historyIdx]
        input.cursorPosition = input.text.length
        return true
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
            color: "#80000000"
            MouseArea { anchors.fill: parent; onClicked: Qt.quit() }
        }

        Rectangle {
            id: term
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 980)
            height: Math.min(parent.height - 120, 720)
            color: root.tBg
            border.width: 1
            border.color: root.tLine
            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

            // Title line
            Text {
                id: title
                x: 20; y: 12
                width: parent.width - 40
                text: "agy" + (root.conversationTitle ? "  ·  " + root.conversationTitle
                                                      : (root.conversationId ? "  ·  " + root.conversationId.slice(0, 8) : ""))
                color: root.tMuted
                font.family: root.mono
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            // Transcript
            Flickable {
                id: chat
                anchors.top: title.bottom
                anchors.bottom: inputBox.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 20
                anchors.topMargin: 12
                anchors.bottomMargin: menuBox.visible ? menuBox.height + 14 : 14
                contentHeight: transcript.implicitHeight
                clip: true
                interactive: false

                Column {
                    id: transcript
                    width: chat.width
                    spacing: 10

                    Text {
                        visible: root.lines.length === 0
                        width: parent.width
                        text: "Ask anything. Type / for commands, /help for keys."
                        color: root.tMuted
                        font.family: root.mono
                        font.pixelSize: root.fontPx
                    }

                    Repeater {
                        model: root.lines
                        delegate: Row {
                            id: entry
                            required property var modelData
                            readonly property string kind: modelData.kind
                            width: transcript.width
                            spacing: 10

                            Text {
                                id: marker
                                text: entry.kind === "user" ? ">" : entry.kind === "ai" ? "✦"
                                    : entry.kind === "tool" ? "●" : entry.kind === "error" ? "✗" : "·"
                                color: entry.kind === "tool" ? root.tGreen : entry.kind === "error" ? root.tRed
                                     : entry.kind === "ai" ? root.tAccent : root.tMuted
                                font.family: root.mono
                                font.pixelSize: root.fontPx
                            }

                            TextEdit {
                                width: entry.width - marker.width - entry.spacing
                                readOnly: true
                                selectByMouse: true
                                textFormat: entry.kind === "ai" ? TextEdit.MarkdownText : TextEdit.PlainText
                                text: entry.modelData.text
                                color: entry.kind === "ai" ? root.tFg : entry.kind === "error" ? root.tRed : root.tMuted
                                selectionColor: root.tAccent
                                selectedTextColor: root.tBg
                                font.family: root.mono
                                font.pixelSize: root.fontPx
                                wrapMode: TextEdit.Wrap
                            }
                        }
                    }

                    // Working line, like the CLI's spinner
                    Text {
                        visible: root.busy
                        text: root.spinner[root.spinnerFrame] + " " + (root.thinking ? "Thinking" : "Writing")
                              + "…  (" + root.elapsed + "s · esc to interrupt)"
                        color: root.tYellow
                        font.family: root.mono
                        font.pixelSize: root.fontPx
                    }
                }
            }

            SmoothScroller {
                anchors.fill: chat
                flickable: chat
                orientation: Qt.Vertical
            }

            // Menu: slash completion or picker
            Rectangle {
                id: menuBox
                visible: root.menuKind.length > 0
                anchors.left: inputBox.left
                anchors.right: inputBox.right
                anchors.bottom: inputBox.top
                anchors.bottomMargin: 6
                height: Math.min(8, root.menuItems.length) * 24 + 10
                color: root.tBg
                border.width: 1
                border.color: root.tLine

                ListView {
                    id: menuList
                    anchors.fill: parent
                    anchors.margins: 5
                    clip: true
                    model: root.menuItems
                    delegate: Item {
                        id: item
                        required property var modelData
                        required property int index
                        readonly property bool on: index === root.menuIdx
                        width: ListView.view.width
                        height: 24
                        Rectangle {
                            anchors.fill: parent
                            visible: item.on
                            color: Qt.rgba(root.tFg.r, root.tFg.g, root.tFg.b, 0.1)
                        }
                        Text {
                            id: itemLabel
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width * 0.45)
                            elide: Text.ElideRight
                            text: item.modelData.label
                            color: item.on ? root.tFg : root.tMuted
                            font.family: root.mono
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.left: itemLabel.right
                            anchors.leftMargin: 16
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: item.modelData.desc
                            color: root.tMuted
                            font.family: root.mono
                            font.pixelSize: 12
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.menuIdx = item.index
                            onClicked: { root.menuIdx = item.index; root.acceptMenu() }
                        }
                    }
                }
            }

            // Prompt
            Rectangle {
                id: inputBox
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: status.top
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                anchors.bottomMargin: 8
                height: Math.min(180, input.contentHeight + 20)
                color: "transparent"
                radius: 6
                border.width: 1
                border.color: root.mode === "plan" ? root.tYellow
                            : root.mode === "accept-edits" ? root.tGreen : root.tMuted

                Text {
                    id: promptMark
                    x: 12; y: 10
                    text: ">"
                    color: root.tAccent
                    font.family: root.mono
                    font.pixelSize: root.fontPx
                }

                TextEdit {
                    id: input
                    anchors.left: promptMark.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 10
                    focus: true
                    color: root.tFg
                    font.family: root.mono
                    font.pixelSize: root.fontPx
                    wrapMode: TextEdit.Wrap
                    selectionColor: root.tAccent
                    selectedTextColor: root.tBg
                    Component.onCompleted: forceActiveFocus()
                    onTextChanged: root.updateSlashMenu()

                    Text {
                        visible: !input.text
                        text: root.busy ? "" : "Type your message or /command"
                        color: root.tMuted
                        font: input.font
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier
                        const shift = event.modifiers & Qt.ShiftModifier
                        const k = event.key
                        const enter = k === Qt.Key_Return || k === Qt.Key_Enter

                        if (root.menuKind) {
                            if (k === Qt.Key_Up) root.menuIdx = (root.menuIdx - 1 + root.menuItems.length) % root.menuItems.length
                            else if (k === Qt.Key_Down) root.menuIdx = (root.menuIdx + 1) % root.menuItems.length
                            else if (k === Qt.Key_Tab && root.menuKind === "slash") {
                                input.text = root.menuItems[root.menuIdx].key + " "
                                input.cursorPosition = input.text.length
                                root.closeMenu()
                            } else if (enter) root.acceptMenu()
                            else if (k === Qt.Key_Escape) root.closeMenu()
                            else if (root.menuKind !== "slash") { event.accepted = true; return }
                            else return
                            menuList.positionViewAtIndex(root.menuIdx, ListView.Contain)
                            event.accepted = true
                            return
                        }

                        if (enter && !shift) root.submit()
                        else if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && shift)) root.cycleMode()
                        else if (k === Qt.Key_Escape) {
                            if (root.busy) root.interrupt()
                            else if (input.text) input.text = ""
                            else Qt.quit()
                        } else if (ctrl && k === Qt.Key_C && !input.selectedText) {
                            if (input.text) input.text = ""
                            else if (root.busy) root.interrupt()
                            else Qt.quit()
                        } else if (k === Qt.Key_Tab) {
                            // no tab characters in the prompt
                        } else if (ctrl && k === Qt.Key_L) root.newConversation()
                        else if (ctrl && k === Qt.Key_Y) root.copyLast()
                        else if (k === Qt.Key_PageUp) chat.contentY = Math.max(0, chat.contentY - chat.height * 0.8)
                        else if (k === Qt.Key_PageDown) chat.contentY = Math.min(Math.max(0, chat.contentHeight - chat.height), chat.contentY + chat.height * 0.8)
                        else if (k === Qt.Key_Up && input.cursorRectangle.y < 4) { if (!root.browseHistory(-1)) return }
                        else if (k === Qt.Key_Down && input.cursorRectangle.y + input.cursorRectangle.height > input.contentHeight - 4) { if (!root.browseHistory(1)) return }
                        else return
                        event.accepted = true
                    }
                }
            }

            // Status line: cwd · mode · model / effort
            Item {
                id: status
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                height: 30

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.cwdLabel
                    color: root.tMuted
                    font.family: root.mono
                    font.pixelSize: 12
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.mode === "plan" ? "plan mode" : root.mode === "accept-edits" ? "accepting edits" : "auto")
                          + "  (shift+tab)"
                    color: root.mode === "plan" ? root.tYellow : root.mode === "accept-edits" ? root.tGreen : root.tMuted
                    font.family: root.mono
                    font.pixelSize: 12
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.modelLabel + " · " + root.effort
                    color: root.tMuted
                    font.family: root.mono
                    font.pixelSize: 12
                }
            }
        }
    }
}
