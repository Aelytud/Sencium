// sencium — Google Antigravity (agy) Native UI Overlay
//
// 1:1 `agy` CLI capabilities rendered with crisp native UI components:
//   - Real `agy models`, `--mode` (Auto / Plan / Edit), `--effort` (Low..Max), `--cwd`
//   - Real `agy conversations list` + `--conversation` resume with full transcript
//   - Real `agy` slash commands (/plan /boost /browser /grill-me /goal /teamwork /compact)
//   - Live streaming Markdown responses & tool/thinking activity trace
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-ai"
    readonly property string agyLogo: Quickshell.shellDir + "/../../../icons/antigravity.png"
    readonly property string themeFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                        + "/sencium/theme.json"

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string fontSans: installedFonts.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (installedFonts.indexOf("Noto Sans Mono") >= 0 ? "Noto Sans Mono" : "Monospace")

    // --- Theme-Adaptive Sharp OLED Palette ---
    property color tBg: "#0a0a0f"
    property color tSurface: "#14141c"
    property color tAccent: "#f4f4f5"
    property color tFg: "#f5f5f7"
    property bool tLight: false

    readonly property color tBorder: tLight ? "#22000000" : "#22ffffff"
    readonly property color tBorderStrong: tLight ? "#44000000" : "#40ffffff"
    readonly property color tMuted: tLight ? "#5e5e6d" : "#9292a3"
    readonly property color tDim: tLight ? "#848494" : "#626273"
    readonly property color tHover: tLight ? "#10000000" : "#16ffffff"
    readonly property color tOnAccent: {
        const lum = 0.299 * tAccent.r + 0.587 * tAccent.g + 0.114 * tAccent.b
        return lum > 0.55 ? "#09090b" : "#ffffff"
    }

    // --- 1:1 agy CLI State ---
    property var models: [
        { id: "gemini-4-carbon-medium",       label: "Gemini 4 Carbon (Medium)", tag: "Carbon" },
        { id: "gemini-4-carbon-low",          label: "Gemini 4 Carbon (Low)",    tag: "Fast" },
        { id: "gemini-4-neon-high",           label: "Gemini 4 Neon (High)",     tag: "Neon" },
        { id: "gemini-4-neon-xhigh",          label: "Gemini 4 Neon (XHigh)",    tag: "Max" },
        { id: "gemini-4-hydrogen-medium",     label: "Gemini 4 Hydrogen (Med)",  tag: "Balanced" },
        { id: "claude-sonnet-5-5-medium",     label: "Claude Sonnet 5.5 (Med)",  tag: "Sonnet" },
        { id: "claude-opus-5-5-high",         label: "Claude Opus 5.5 (High)",   tag: "Opus" }
    ]
    readonly property var modes: [
        { id: "auto",         label: "Auto" },
        { id: "plan",         label: "Plan" },
        { id: "accept-edits", label: "Edit" }
    ]
    readonly property var effortOptions: [
        { id: "low",    label: "Low",    desc: "Fastest response" },
        { id: "medium", label: "Medium", desc: "Balanced reasoning" },
        { id: "high",   label: "High",   desc: "Deeper analysis" },
        { id: "xhigh",  label: "XHigh",  desc: "Thorough multi-step reasoning" },
        { id: "max",    label: "Max",    desc: "Maximum reasoning budget" }
    ]
    property var workspaces: [
        { path: Quickshell.env("HOME") + "/sencium", label: "~/sencium" },
        { path: Quickshell.env("HOME"),              label: "~" }
    ]
    property var agySlashCommands: [
        { cmd: "/plan",     desc: "Step-by-step plan before execution" },
        { cmd: "/boost",    desc: "Deep thinking, multiple perspectives & verification" },
        { cmd: "/browser",  desc: "Web browsing & interactive web tasks" },
        { cmd: "/grill-me", desc: "Interactive interview to resolve design decisions" },
        { cmd: "/goal",     desc: "Thorough autonomous run until goal is achieved" },
        { cmd: "/teamwork", desc: "Multi-agent team for larger projects" },
        { cmd: "/compact",  desc: "Compact conversation context" }
    ]
    readonly property var allSlashCommands: {
        const list = []
        for (let i = 0; i < agySlashCommands.length; i++) {
            list.push({ cmd: agySlashCommands[i].cmd, desc: agySlashCommands[i].desc, local: false })
        }
        list.push({ cmd: "/new",   desc: "Start a fresh conversation", local: true })
        list.push({ cmd: "/clear", desc: "Clear current conversation", local: true })
        return list
    }

    property var conversations: []
    property var promptHistory: []
    property int historyCursor: -1

    property int modelIdx: 0
    property int modeIdx: 0
    property int effortIdx: 1
    property int workspaceIdx: 0

    // Active dropdown popover: "" | "model" | "effort" | "workspace" | "sessions"
    property string activeMenu: ""
    property int menuIdx: 0
    property int slashIdx: 0

    property string conversationId: ""
    property string conversationTitle: ""
    property var messages: []
    property bool busy: false
    property string liveActivity: ""
    property int copiedMsgIdx: -1
    property bool closing: false
    property real openProgress: 0.0

    readonly property var activeModel: models[Math.max(0, Math.min(models.length - 1, modelIdx))]
    readonly property var activeMode: modes[Math.max(0, Math.min(modes.length - 1, modeIdx))]
    readonly property var activeEffort: effortOptions[Math.max(0, Math.min(effortOptions.length - 1, effortIdx))]
    readonly property var activeWorkspace: workspaces[Math.max(0, Math.min(workspaces.length - 1, workspaceIdx))]
    readonly property bool expanded: messages.length > 0 || conversationId.length > 0

    readonly property var filteredSlash: {
        const txt = promptInput ? (promptInput.text || "") : ""
        if (activeMenu.length > 0 || !txt.startsWith("/") || txt.indexOf(" ") >= 0 || txt.indexOf("\n") >= 0) return []
        const q = txt.toLowerCase()
        const out = []
        for (let i = 0; i < allSlashCommands.length; i++) {
            if (allSlashCommands[i].cmd.indexOf(q) === 0) out.push(allSlashCommands[i])
        }
        return out
    }

    onFilteredSlashChanged: {
        if (slashIdx >= filteredSlash.length) slashIdx = 0
    }

    FileView {
        path: root.themeFile
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.bg) root.tBg = d.bg
                if (d.view) root.tSurface = d.view
                if (d.accent) root.tAccent = d.accent
                if (d.fg) root.tFg = d.fg
                if (d.light !== undefined) root.tLight = !!d.light
            } catch (e) {}
        }
    }

    Process {
        id: metaProc
        command: [root.backend, "meta"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.models && d.models.length > 0) {
                        root.models = d.models
                        const pref = d.models.findIndex(m => m.id === "gemini-4-carbon-medium")
                        if (pref >= 0) root.modelIdx = pref
                    }
                    if (d.conversations) root.conversations = d.conversations
                    if (d.workspaces && d.workspaces.length > 0) root.workspaces = d.workspaces
                    if (d.slashCommands && d.slashCommands.length > 0) root.agySlashCommands = d.slashCommands
                } catch (e) {}
            }
        }
    }

    Process {
        id: histProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.model) {
                        const mi = root.models.findIndex(m => m.id === d.model)
                        if (mi >= 0) root.modelIdx = mi
                    }
                    if (d.ok && d.messages && d.messages.length > 0) {
                        root.messages = d.messages
                        Qt.callLater(root.scrollToBottom)
                    } else {
                        root.messages = [{ role: "system", text: "Resumed conversation: " + root.conversationTitle }]
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: aiProc
        running: false
        stdout: SplitParser { onRead: data => root.handleStreamLine(data) }
        onExited: {
            root.busy = false
            root.liveActivity = ""
        }
    }

    Process { id: copyProc }

    Timer {
        id: copiedResetTimer
        interval: 1500
        onTriggered: root.copiedMsgIdx = -1
    }

    function shortModelLabel(lbl) {
        if (!lbl) return "Model"
        return lbl.replace("(Medium)", "(Med)").replace("(Standard)", "(Std)")
    }

    function toggleMenu(kind) {
        if (activeMenu === kind) {
            activeMenu = ""
            promptInput.forceActiveFocus()
            return
        }
        activeMenu = kind
        if (kind === "model") menuIdx = modelIdx
        else if (kind === "effort") menuIdx = effortIdx
        else if (kind === "workspace") menuIdx = workspaceIdx
        else menuIdx = 0
    }

    function activeMenuCount() {
        if (activeMenu === "model") return models.length
        if (activeMenu === "effort") return effortOptions.length
        if (activeMenu === "workspace") return workspaces.length
        if (activeMenu === "sessions") return conversations.length + 1
        return 0
    }

    function confirmMenu(idx) {
        const i = (idx !== undefined) ? idx : menuIdx
        if (activeMenu === "model" && i >= 0 && i < models.length) {
            modelIdx = i
        } else if (activeMenu === "effort" && i >= 0 && i < effortOptions.length) {
            effortIdx = i
        } else if (activeMenu === "workspace" && i >= 0 && i < workspaces.length) {
            workspaceIdx = i
        } else if (activeMenu === "sessions") {
            if (i === 0) resetChat()
            else if (i - 1 >= 0 && i - 1 < conversations.length) resumeConversation(conversations[i - 1])
        }
        activeMenu = ""
        promptInput.forceActiveFocus()
    }

    function resumeConversation(conv) {
        if (!conv || !conv.id) return
        stopRequest()
        conversationId = conv.id
        conversationTitle = conv.title || conv.id.slice(0, 8)
        messages = [{ role: "system", text: "Loading conversation…" }]
        histProc.command = [backend, "history", conv.id]
        histProc.running = true
        promptInput.forceActiveFocus()
    }

    function resetChat() {
        stopRequest()
        activeMenu = ""
        conversationId = ""
        conversationTitle = ""
        messages = []
        liveActivity = ""
        copiedMsgIdx = -1
        promptInput.text = ""
        historyCursor = -1
        promptInput.forceActiveFocus()
    }

    function stopRequest() {
        if (!busy) return
        aiProc.running = false
        busy = false
        liveActivity = ""
    }

    function copyText(txt, idx) {
        if (!txt) return
        copyProc.command = ["wl-copy", "--", txt]
        copyProc.startDetached()
        copiedMsgIdx = idx
        copiedResetTimer.restart()
    }

    function copyLastAnswer() {
        for (let i = messages.length - 1; i >= 0; i--) {
            if (messages[i].role === "ai" && messages[i].text.length > 0) {
                copyText(messages[i].text, i)
                return
            }
        }
    }

    function scrollToBottom() {
        if (chatFlick.contentHeight > chatFlick.height) {
            chatScroll.scrollTo(chatFlick.contentHeight - chatFlick.height)
        }
    }

    function scrollTranscriptBy(delta) {
        if (!expanded) return
        const maxY = Math.max(0, chatFlick.contentHeight - chatFlick.height)
        chatScroll.scrollTo(Math.max(0, Math.min(maxY, chatFlick.contentY + delta)))
    }

    function sendPrompt(raw) {
        const text = raw.trim()
        if (!text) return
        if (text === "/new" || text === "/clear") {
            resetChat()
            return
        }
        if (busy) return
        activeMenu = ""

        const hist = promptHistory.slice()
        if (hist.length === 0 || hist[hist.length - 1] !== text) hist.push(text)
        promptHistory = hist
        historyCursor = -1

        const list = messages.slice()
        list.push({ role: "user", text: text })
        list.push({ role: "ai", text: "", activity: "Thinking…", tools: [] })
        messages = list
        busy = true
        liveActivity = "Thinking…"

        const cmd = [
            backend, "ask",
            "--model", activeModel.id,
            "--effort", activeEffort.id,
            "--mode", activeMode.id,
            "--cwd", activeWorkspace.path
        ]
        if (conversationId.length > 0) cmd.push("--conversation", conversationId)
        cmd.push(text)

        aiProc.command = cmd
        aiProc.running = true
        Qt.callLater(scrollToBottom)
    }

    function handleStreamLine(line) {
        if (!line) return
        let ev = null
        try { ev = JSON.parse(line) } catch (e) { return }

        if (ev.type === "init" && ev.cid) {
            conversationId = ev.cid
        } else if (ev.type === "activity" && ev.label) {
            liveActivity = ev.label
            const list = messages.slice()
            if (list.length > 0 && list[list.length - 1].role === "ai") {
                const last = Object.assign({}, list[list.length - 1])
                last.activity = ev.label
                let tools = (last.tools || []).slice()
                if (ev.label !== "Thinking…" && (tools.length === 0 || tools[tools.length - 1] !== ev.label)) {
                    tools.push(ev.label)
                    if (tools.length > 5) tools = tools.slice(-5)
                }
                last.tools = tools
                list[list.length - 1] = last
                messages = list
                Qt.callLater(scrollToBottom)
            }
        } else if (ev.type === "delta" && ev.text) {
            liveActivity = ""
            const list = messages.slice()
            if (list.length > 0 && list[list.length - 1].role === "ai") {
                const last = Object.assign({}, list[list.length - 1])
                last.text = (last.text || "") + ev.text
                last.activity = ""
                list[list.length - 1] = last
                messages = list
                Qt.callLater(scrollToBottom)
            }
        } else if (ev.type === "done") {
            if (ev.cid) conversationId = ev.cid
            const list = messages.slice()
            if (list.length > 0 && list[list.length - 1].role === "ai" && ev.text) {
                const last = Object.assign({}, list[list.length - 1])
                last.text = ev.text
                last.activity = ""
                list[list.length - 1] = last
                messages = list
            }
            busy = false
            liveActivity = ""
            Qt.callLater(scrollToBottom)
        } else if (ev.type === "error") {
            const list = messages.slice()
            if (list.length > 0 && list[list.length - 1].role === "ai" && !list[list.length - 1].text) {
                list[list.length - 1] = { role: "error", text: ev.text || "Request failed" }
            } else {
                list.push({ role: "error", text: ev.text || "Request failed" })
            }
            messages = list
            busy = false
            liveActivity = ""
        }
    }

    function close() {
        if (outro.running) return
        closing = true
        stopRequest()
        outro.start()
    }

    NumberAnimation {
        running: true
        target: root
        property: "openProgress"
        from: 0.0; to: 1.0
        duration: 180
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: outro
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 120
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    // === FULL-SCREEN OVERLAY ===============================================
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Item {
            id: overlayRoot
            anchors.fill: parent

            // Dim scrim — click outside closes menu first, then overlay
            Rectangle {
                anchors.fill: parent
                color: "#68040407"
                opacity: root.openProgress
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.activeMenu.length > 0) {
                            root.activeMenu = ""
                            promptInput.forceActiveFocus()
                        } else {
                            root.close()
                        }
                    }
                }
            }

            // === MAIN NATIVE WINDOW SHEET ==================================
            Rectangle {
                id: sheet
                readonly property int composerH: Math.max(40, Math.min(116, Math.ceil(promptInput.contentHeight) + 18))
                readonly property int targetW: Math.min(parent.width - 64, root.expanded ? 860 : 740)
                readonly property int targetH: root.expanded
                    ? Math.min(parent.height - 96, 650)
                    : (44 + composerH + 22 + 44)

                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round((parent.height - height) * (root.expanded ? 0.46 : 0.28)) + (1.0 - root.openProgress) * 14
                width: targetW
                height: targetH
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.97)
                border.width: 1
                border.color: root.tBorder
                opacity: root.openProgress
                scale: 0.98 + 0.02 * root.openProgress
                clip: true

                Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutQuint } }
                Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutQuint } }
                Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutQuint } }

                // Subtle top specular hairline
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: 20; anchors.rightMargin: 20; height: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: root.tBorderStrong }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // Subtle streaming progress bar at top edge
                Item {
                    visible: root.busy
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: 2; z: 20; clip: true
                    Rectangle {
                        width: Math.max(140, sheet.width * 0.26)
                        height: 2; color: root.tAccent
                        SequentialAnimation on x {
                            running: root.busy
                            loops: Animation.Infinite
                            NumberAnimation { from: -220; to: sheet.width + 60; duration: 920; easing.type: Easing.InOutCubic }
                        }
                    }
                }

                // Dismiss open dropdown when clicking inside sheet background
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.activeMenu.length > 0) root.activeMenu = ""
                        promptInput.forceActiveFocus()
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // === 1. NATIVE HEADER BAR ==============================
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 44

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 12
                            spacing: 10

                            Image {
                                width: 18; height: 18
                                source: "file://" + root.agyLogo
                                sourceSize.width: 36; sourceSize.height: 36
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Text {
                                text: "Antigravity"
                                color: root.tFg
                                font.family: root.fontSans
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }

                            Text {
                                visible: root.conversationTitle.length > 0
                                Layout.fillWidth: true
                                text: "/  " + root.conversationTitle
                                color: root.tMuted
                                font.family: root.fontSans
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            Item {
                                visible: root.conversationTitle.length === 0
                                Layout.fillWidth: true
                            }

                            // Sessions dropdown button
                            Rectangle {
                                id: sessionsBtn
                                implicitHeight: 26
                                implicitWidth: sessBtnRow.implicitWidth + 18
                                radius: 4
                                color: root.activeMenu === "sessions" || sessBtnMa.containsMouse
                                       ? root.tHover : "transparent"
                                border.width: 1
                                border.color: root.activeMenu === "sessions" ? root.tBorderStrong : root.tBorder

                                Row {
                                    id: sessBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Rectangle {
                                        visible: root.conversationId.length > 0
                                        width: 6; height: 6; radius: 3
                                        color: root.tAccent
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "Sessions"
                                        color: root.activeMenu === "sessions" ? root.tFg : root.tMuted
                                        font.family: root.fontSans; font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "▾"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: sessBtnMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMenu("sessions")
                                }
                            }

                            // New conversation button (when chat active)
                            Rectangle {
                                visible: root.expanded
                                implicitHeight: 26
                                implicitWidth: newBtnLbl.implicitWidth + 16
                                radius: 4
                                color: newBtnMa.containsMouse ? root.tHover : "transparent"
                                border.width: 1
                                border.color: root.tBorder

                                Text {
                                    id: newBtnLbl
                                    anchors.centerIn: parent
                                    text: "+ New"
                                    color: newBtnMa.containsMouse ? root.tFg : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 12
                                }
                                MouseArea {
                                    id: newBtnMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.resetChat()
                                }
                            }

                            // Close button
                            Rectangle {
                                implicitWidth: 26; implicitHeight: 26
                                radius: 4
                                color: closeMa.containsMouse ? root.tHover : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: closeMa.containsMouse ? root.tFg : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 16
                                }
                                MouseArea {
                                    id: closeMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.close()
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 1; color: root.tBorder
                        }
                    }

                    // === 2. CONVERSATION STREAM ============================
                    Item {
                        visible: root.expanded
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Flickable {
                            id: chatFlick
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 14
                            anchors.bottomMargin: 10
                            contentWidth: width
                            contentHeight: chatCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: chatCol
                                width: chatFlick.width
                                spacing: 14

                                Repeater {
                                    model: root.messages

                                    Item {
                                        id: mWrap
                                        required property var modelData
                                        required property int index
                                        readonly property bool isUser: modelData.role === "user"
                                        readonly property bool isSys: modelData.role === "system"
                                        readonly property bool isErr: modelData.role === "error"
                                        readonly property bool isAi: modelData.role === "ai"
                                        readonly property bool showActivity: isAi && Boolean(modelData.activity) && !modelData.text

                                        width: chatCol.width
                                        height: isUser ? uBox.height
                                                       : (isSys ? (sysLbl.implicitHeight + 4)
                                                                : (aiCol.implicitHeight + 2))

                                        // System info line
                                        Text {
                                            id: sysLbl
                                            visible: mWrap.isSys
                                            width: parent.width
                                            text: mWrap.modelData.text || ""
                                            color: root.tMuted
                                            font.family: root.fontSans; font.pixelSize: 12
                                            wrapMode: Text.Wrap
                                        }

                                        // User message card
                                        Rectangle {
                                            id: uBox
                                            visible: mWrap.isUser
                                            width: parent.width
                                            height: uText.implicitHeight + 20
                                            radius: 4
                                            color: Qt.rgba(root.tSurface.r, root.tSurface.g, root.tSurface.b, 0.92)
                                            border.width: 1; border.color: root.tBorder

                                            Rectangle {
                                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                width: 2; color: root.tAccent
                                            }

                                            Text {
                                                id: uText
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: 14; anchors.rightMargin: 14
                                                text: mWrap.modelData.text || ""
                                                color: root.tFg
                                                font.family: root.fontSans; font.pixelSize: 14; font.weight: Font.Medium
                                                wrapMode: Text.Wrap
                                            }
                                        }

                                        // AI response + tool steps + copy button
                                        Column {
                                            id: aiCol
                                            visible: mWrap.isAi || mWrap.isErr
                                            width: parent.width
                                            spacing: 8

                                            // Completed tool trace pills
                                            Column {
                                                visible: Boolean(mWrap.modelData.tools && mWrap.modelData.tools.length > 0)
                                                width: parent.width
                                                spacing: 3
                                                Repeater {
                                                    model: mWrap.modelData.tools || []
                                                    Row {
                                                        required property var modelData
                                                        spacing: 6
                                                        Text {
                                                            text: "✓"
                                                            color: root.tDim
                                                            font.family: root.fontSans; font.pixelSize: 11
                                                        }
                                                        Text {
                                                            text: String(modelData || "")
                                                            color: root.tMuted
                                                            font.family: root.fontSans; font.pixelSize: 12
                                                        }
                                                    }
                                                }
                                            }

                                            // Live thinking / tool status row
                                            Row {
                                                visible: mWrap.showActivity
                                                spacing: 8
                                                Rectangle {
                                                    width: 7; height: 7; radius: 3.5
                                                    color: root.tAccent
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    SequentialAnimation on opacity {
                                                        running: mWrap.showActivity
                                                        loops: Animation.Infinite
                                                        NumberAnimation { from: 0.25; to: 1.0; duration: 550; easing.type: Easing.InOutQuad }
                                                        NumberAnimation { from: 1.0; to: 0.25; duration: 550; easing.type: Easing.InOutQuad }
                                                    }
                                                }
                                                Text {
                                                    text: mWrap.modelData.activity || "Thinking…"
                                                    color: root.tMuted
                                                    font.family: root.fontSans; font.pixelSize: 13
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }

                                            // Error box or Markdown response
                                            Rectangle {
                                                visible: mWrap.isErr
                                                width: parent.width
                                                height: errLbl.implicitHeight + 16
                                                radius: 4
                                                color: "#22ef4444"
                                                border.width: 1; border.color: "#55ef4444"
                                                Text {
                                                    id: errLbl
                                                    anchors.left: parent.left; anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.margins: 12
                                                    text: mWrap.modelData.text || ""
                                                    color: "#fca5a5"
                                                    font.family: root.fontSans; font.pixelSize: 13
                                                    wrapMode: Text.Wrap
                                                }
                                            }

                                            TextEdit {
                                                visible: mWrap.isAi && Boolean(mWrap.modelData.text && mWrap.modelData.text.length > 0)
                                                width: parent.width
                                                readOnly: true
                                                selectByMouse: true
                                                textFormat: TextEdit.MarkdownText
                                                text: mWrap.modelData.text || ""
                                                color: root.tFg
                                                selectedTextColor: root.tOnAccent
                                                selectionColor: root.tAccent
                                                font.family: root.fontSans
                                                font.pixelSize: 14
                                                wrapMode: TextEdit.Wrap
                                            }

                                            // Compact copy action under completed AI response
                                            Rectangle {
                                                visible: mWrap.isAi && Boolean(mWrap.modelData.text && mWrap.modelData.text.length > 0)
                                                         && (!root.busy || mWrap.index < root.messages.length - 1)
                                                height: 22
                                                width: copyLbl.implicitWidth + 14
                                                radius: 4
                                                color: copyMa.containsMouse ? root.tHover : "transparent"
                                                border.width: 1; border.color: root.tBorder
                                                Text {
                                                    id: copyLbl
                                                    anchors.centerIn: parent
                                                    text: root.copiedMsgIdx === mWrap.index ? "✓ Copied" : "Copy"
                                                    color: root.copiedMsgIdx === mWrap.index ? root.tFg : root.tMuted
                                                    font.family: root.fontSans; font.pixelSize: 11
                                                }
                                                MouseArea {
                                                    id: copyMa; anchors.fill: parent; hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.copyText(mWrap.modelData.text, mWrap.index)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        SmoothScroller {
                            id: chatScroll
                            flickable: chatFlick
                            orientation: Qt.Vertical
                            friction: 5.0
                            wheelStep: 110
                        }
                    }

                    // === 3. NATIVE PROMPT COMPOSER =========================
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: sheet.composerH + 22

                        Rectangle {
                            visible: root.expanded
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            height: 1; color: root.tBorder
                        }

                        Rectangle {
                            id: inputFrame
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            anchors.topMargin: 11; anchors.bottomMargin: 11
                            radius: 4
                            color: Qt.rgba(root.tSurface.r, root.tSurface.g, root.tSurface.b, 0.9)
                            border.width: 1
                            border.color: promptInput.activeFocus ? root.tBorderStrong : root.tBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 6
                                anchors.topMargin: 5; anchors.bottomMargin: 5
                                spacing: 8

                                Flickable {
                                    id: inputFlick
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentWidth: width
                                    contentHeight: Math.max(height, promptInput.contentHeight)
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    Text {
                                        visible: promptInput.text.length === 0
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.busy
                                              ? (root.liveActivity || "Thinking…")
                                              : "Ask Antigravity… (type / for commands)"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 14
                                    }

                                    TextEdit {
                                        id: promptInput
                                        width: inputFlick.width
                                        height: Math.max(inputFlick.height, contentHeight)
                                        verticalAlignment: contentHeight <= inputFlick.height ? TextEdit.AlignVCenter : TextEdit.AlignTop
                                        color: root.tFg
                                        selectionColor: root.tAccent
                                        selectedTextColor: root.tOnAccent
                                        font.family: root.fontSans; font.pixelSize: 14
                                        wrapMode: TextEdit.Wrap
                                        focus: true

                                        Component.onCompleted: forceActiveFocus()

                                        onCursorRectangleChanged: {
                                            if (cursorRectangle.y < inputFlick.contentY) {
                                                inputFlick.contentY = cursorRectangle.y
                                            } else if (cursorRectangle.y + cursorRectangle.height > inputFlick.contentY + inputFlick.height) {
                                                inputFlick.contentY = cursorRectangle.y + cursorRectangle.height - inputFlick.height
                                            }
                                        }

                                        Keys.onPressed: event => {
                                            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
                                            const shift = (event.modifiers & Qt.ShiftModifier) !== 0

                                            // Open dropdown navigation
                                            if (root.activeMenu.length > 0) {
                                                const cnt = root.activeMenuCount()
                                                if (event.key === Qt.Key_Escape) {
                                                    root.activeMenu = ""
                                                    event.accepted = true; return
                                                }
                                                if (event.key === Qt.Key_Up) {
                                                    if (cnt > 0) root.menuIdx = (root.menuIdx - 1 + cnt) % cnt
                                                    event.accepted = true; return
                                                }
                                                if (event.key === Qt.Key_Down) {
                                                    if (cnt > 0) root.menuIdx = (root.menuIdx + 1) % cnt
                                                    event.accepted = true; return
                                                }
                                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Tab) {
                                                    root.confirmMenu(root.menuIdx)
                                                    event.accepted = true; return
                                                }
                                            }

                                            // Slash command popover navigation
                                            if (root.filteredSlash.length > 0 && !root.busy) {
                                                const sc = root.filteredSlash.length
                                                if (event.key === Qt.Key_Up) {
                                                    root.slashIdx = (root.slashIdx - 1 + sc) % sc
                                                    slashList.positionViewAtIndex(root.slashIdx, ListView.Contain)
                                                    event.accepted = true; return
                                                }
                                                if (event.key === Qt.Key_Down) {
                                                    root.slashIdx = (root.slashIdx + 1) % sc
                                                    slashList.positionViewAtIndex(root.slashIdx, ListView.Contain)
                                                    event.accepted = true; return
                                                }
                                                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                    const picked = root.filteredSlash[root.slashIdx]
                                                    if (picked.local) {
                                                        text = ""
                                                        root.resetChat()
                                                    } else {
                                                        text = picked.cmd + " "
                                                        cursorPosition = text.length
                                                    }
                                                    event.accepted = true; return
                                                }
                                            }

                                            // Enter sends; Shift+Enter inserts newline
                                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !shift) {
                                                const q = text
                                                text = ""
                                                root.sendPrompt(q)
                                                event.accepted = true; return
                                            }

                                            if (event.key === Qt.Key_Escape) {
                                                if (text.length > 0 && text.startsWith("/")) text = ""
                                                else if (root.busy) root.stopRequest()
                                                else root.close()
                                                event.accepted = true; return
                                            }

                                            if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && shift)) {
                                                root.modeIdx = (root.modeIdx + 1) % root.modes.length
                                                event.accepted = true; return
                                            }
                                            if (ctrl && event.key === Qt.Key_N) {
                                                root.resetChat(); event.accepted = true; return
                                            }
                                            if (ctrl && shift && event.key === Qt.Key_C && root.messages.length > 0) {
                                                root.copyLastAnswer(); event.accepted = true; return
                                            }
                                            if (event.key === Qt.Key_PageUp) {
                                                root.scrollTranscriptBy(-220); event.accepted = true; return
                                            }
                                            if (event.key === Qt.Key_PageDown) {
                                                root.scrollTranscriptBy(220); event.accepted = true; return
                                            }

                                            // Recall previous prompt with Up/Down when input is empty or browsing history
                                            if (event.key === Qt.Key_Up && root.promptHistory.length > 0 && (text.length === 0 || root.historyCursor >= 0)) {
                                                if (root.historyCursor < 0) root.historyCursor = root.promptHistory.length - 1
                                                else root.historyCursor = Math.max(0, root.historyCursor - 1)
                                                text = root.promptHistory[root.historyCursor]
                                                cursorPosition = text.length
                                                event.accepted = true; return
                                            }
                                            if (event.key === Qt.Key_Down && root.historyCursor >= 0) {
                                                if (root.historyCursor < root.promptHistory.length - 1) {
                                                    root.historyCursor++
                                                    text = root.promptHistory[root.historyCursor]
                                                } else {
                                                    root.historyCursor = -1
                                                    text = ""
                                                }
                                                cursorPosition = text.length
                                                event.accepted = true; return
                                            }
                                        }
                                    }
                                }

                                // Native Send / Stop button
                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    implicitWidth: 28; implicitHeight: 28
                                    radius: 4
                                    readonly property bool canSend: promptInput.text.trim().length > 0
                                    color: root.busy
                                           ? (sendMa.containsMouse ? "#44ef4444" : "#28ef4444")
                                           : (canSend ? root.tAccent : root.tHover)
                                    border.width: root.busy ? 1 : 0
                                    border.color: "#77ef4444"

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.busy ? "■" : "↑"
                                        color: root.busy ? "#fca5a5" : (parent.canSend ? root.tOnAccent : root.tDim)
                                        font.family: root.fontSans
                                        font.pixelSize: root.busy ? 11 : 15
                                        font.weight: Font.Bold
                                    }

                                    MouseArea {
                                        id: sendMa; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: (root.busy || parent.canSend) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (root.busy) {
                                                root.stopRequest()
                                            } else if (promptInput.text.trim().length > 0) {
                                                const q = promptInput.text
                                                promptInput.text = ""
                                                root.sendPrompt(q)
                                            }
                                            promptInput.forceActiveFocus()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // === 4. NATIVE BOTTOM CONTROL BAR ======================
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        color: Qt.rgba(root.tSurface.r, root.tSurface.g, root.tSurface.b, 0.55)

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            height: 1; color: root.tBorder
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            spacing: 8

                            // Model selector button
                            Rectangle {
                                id: modelBtn
                                implicitHeight: 28
                                implicitWidth: Math.min(250, modelBtnRow.implicitWidth + 18)
                                radius: 4
                                color: root.activeMenu === "model" || modelBtnMa.containsMouse
                                       ? root.tHover : Qt.rgba(root.tSurface.r, root.tSurface.g, root.tSurface.b, 0.9)
                                border.width: 1
                                border.color: root.activeMenu === "model" ? root.tBorderStrong : root.tBorder

                                Row {
                                    id: modelBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: root.shortModelLabel(root.activeModel.label)
                                        color: root.tFg
                                        font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                                        elide: Text.ElideRight
                                        width: Math.min(implicitWidth, 212)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "▾"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: modelBtnMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMenu("model")
                                }
                            }

                            // Native 3-way Segmented Mode Switch (Auto | Plan | Edit)
                            Rectangle {
                                implicitHeight: 28
                                implicitWidth: modeSegRow.implicitWidth + 4
                                radius: 4
                                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.7)
                                border.width: 1; border.color: root.tBorder

                                Row {
                                    id: modeSegRow
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Repeater {
                                        model: root.modes
                                        Rectangle {
                                            id: segBtn
                                            required property var modelData
                                            required property int index
                                            readonly property bool active: index === root.modeIdx
                                            height: 22
                                            width: segLbl.implicitWidth + 16
                                            radius: 3
                                            color: active ? root.tAccent : (segMa.containsMouse ? root.tHover : "transparent")

                                            Text {
                                                id: segLbl
                                                anchors.centerIn: parent
                                                text: segBtn.modelData.label
                                                color: segBtn.active ? root.tOnAccent : root.tMuted
                                                font.family: root.fontSans; font.pixelSize: 12
                                                font.weight: segBtn.active ? Font.DemiBold : Font.Normal
                                            }
                                            MouseArea {
                                                id: segMa; anchors.fill: parent; hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.modeIdx = segBtn.index
                                                    root.activeMenu = ""
                                                    promptInput.forceActiveFocus()
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Effort dropdown button
                            Rectangle {
                                id: effortBtn
                                implicitHeight: 28
                                implicitWidth: effortBtnRow.implicitWidth + 18
                                radius: 4
                                color: root.activeMenu === "effort" || effortBtnMa.containsMouse
                                       ? root.tHover : Qt.rgba(root.tSurface.r, root.tSurface.g, root.tSurface.b, 0.9)
                                border.width: 1
                                border.color: root.activeMenu === "effort" ? root.tBorderStrong : root.tBorder

                                Row {
                                    id: effortBtnRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        text: "Effort:"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: root.activeEffort.label
                                        color: root.tFg
                                        font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "▾"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: effortBtnMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMenu("effort")
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Workspace selector button
                            Rectangle {
                                id: wsBtn
                                implicitHeight: 28
                                implicitWidth: wsBtnRow.implicitWidth + 16
                                radius: 4
                                color: root.activeMenu === "workspace" || wsBtnMa.containsMouse
                                       ? root.tHover : "transparent"
                                border.width: 1
                                border.color: root.activeMenu === "workspace" ? root.tBorderStrong : root.tBorder

                                Row {
                                    id: wsBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: root.activeWorkspace.label
                                        color: root.activeMenu === "workspace" ? root.tFg : root.tMuted
                                        font.family: root.fontMono; font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "▾"
                                        color: root.tDim
                                        font.family: root.fontSans; font.pixelSize: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: wsBtnMa; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMenu("workspace")
                                }
                            }
                        }
                    }
                }
            }

            // === FLOATING DROPDOWN POPOVERS (OUTSIDE SHEET CLIP) ===========

            // 1. Slash command popover (when typing `/`)
            Rectangle {
                id: slashPopover
                visible: root.filteredSlash.length > 0 && !root.busy && root.activeMenu.length === 0
                z: 50
                width: Math.min(440, sheet.width - 24)
                height: Math.min(280, root.filteredSlash.length * 34 + 12)
                x: sheet.x + 12
                y: (sheet.y + sheet.height + height + 14 <= overlayRoot.height)
                   ? (sheet.y + sheet.height + 6)
                   : Math.max(12, sheet.y + sheet.height - 44 - sheet.composerH - 16 - height)
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.99)
                border.width: 1; border.color: root.tBorderStrong

                ListView {
                    id: slashList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: root.filteredSlash
                    currentIndex: root.slashIdx
                    spacing: 2

                    delegate: Rectangle {
                        id: sRow
                        required property var modelData
                        required property int index
                        readonly property bool sel: index === root.slashIdx
                        width: slashList.width
                        height: 32
                        radius: 4
                        color: sel || sMa.containsMouse ? root.tHover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 10
                            Text {
                                Layout.preferredWidth: 86
                                text: sRow.modelData.cmd
                                color: sRow.sel ? root.tFg : root.tMuted
                                font.family: root.fontMono; font.pixelSize: 12; font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: sRow.modelData.desc
                                color: sRow.sel ? root.tMuted : root.tDim
                                font.family: root.fontSans; font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: root.slashIdx = sRow.index
                            onClicked: {
                                if (sRow.modelData.local) {
                                    promptInput.text = ""
                                    root.resetChat()
                                } else {
                                    promptInput.text = sRow.modelData.cmd + " "
                                    promptInput.cursorPosition = promptInput.text.length
                                }
                                promptInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // 2. Model dropdown popover
            Rectangle {
                visible: root.activeMenu === "model"
                z: 50
                width: 340
                height: Math.min(312, root.models.length * 34 + 12)
                x: sheet.x + 12
                y: (sheet.y + sheet.height + height + 14 <= overlayRoot.height)
                   ? (sheet.y + sheet.height + 6)
                   : Math.max(12, sheet.y + sheet.height - 44 - height - 6)
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.99)
                border.width: 1; border.color: root.tBorderStrong

                ListView {
                    id: modelList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: root.models
                    spacing: 2

                    delegate: Rectangle {
                        id: modRow
                        required property var modelData
                        required property int index
                        readonly property bool sel: index === root.menuIdx
                        readonly property bool cur: index === root.modelIdx
                        width: modelList.width
                        height: 32
                        radius: 4
                        color: sel || modMa.containsMouse ? root.tHover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 8
                            Text {
                                Layout.preferredWidth: 14
                                text: modRow.cur ? "✓" : ""
                                color: root.tAccent
                                font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modRow.modelData.label || ""
                                color: modRow.sel || modRow.cur ? root.tFg : root.tMuted
                                font.family: root.fontSans; font.pixelSize: 13
                                font.weight: modRow.cur ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modRow.modelData.tag || ""
                                color: root.tDim
                                font.family: root.fontSans; font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: modMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: root.menuIdx = modRow.index
                            onClicked: root.confirmMenu(modRow.index)
                        }
                    }
                }
            }

            // 3. Effort dropdown popover
            Rectangle {
                visible: root.activeMenu === "effort"
                z: 50
                width: 260
                height: root.effortOptions.length * 36 + 12
                x: Math.min(sheet.x + sheet.width - width - 12, sheet.x + 12 + effortBtn.x)
                y: (sheet.y + sheet.height + height + 14 <= overlayRoot.height)
                   ? (sheet.y + sheet.height + 6)
                   : Math.max(12, sheet.y + sheet.height - 44 - height - 6)
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.99)
                border.width: 1; border.color: root.tBorderStrong

                Column {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 2

                    Repeater {
                        model: root.effortOptions
                        Rectangle {
                            id: effRow
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === root.menuIdx
                            readonly property bool cur: index === root.effortIdx
                            width: parent.width
                            height: 34
                            radius: 4
                            color: sel || effMa.containsMouse ? root.tHover : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 8
                                Text {
                                    Layout.preferredWidth: 14
                                    text: effRow.cur ? "✓" : ""
                                    color: root.tAccent
                                    font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Bold
                                }
                                Text {
                                    text: effRow.modelData.label
                                    color: effRow.sel || effRow.cur ? root.tFg : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 13
                                    font.weight: effRow.cur ? Font.DemiBold : Font.Normal
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: effRow.modelData.desc
                                    color: root.tDim
                                    font.family: root.fontSans; font.pixelSize: 11
                                }
                            }

                            MouseArea {
                                id: effMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: root.menuIdx = effRow.index
                                onClicked: root.confirmMenu(effRow.index)
                            }
                        }
                    }
                }
            }

            // 4. Workspace dropdown popover
            Rectangle {
                visible: root.activeMenu === "workspace"
                z: 50
                width: 290
                height: Math.min(240, root.workspaces.length * 36 + 12)
                x: sheet.x + sheet.width - width - 12
                y: (sheet.y + sheet.height + height + 14 <= overlayRoot.height)
                   ? (sheet.y + sheet.height + 6)
                   : Math.max(12, sheet.y + sheet.height - 44 - height - 6)
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.99)
                border.width: 1; border.color: root.tBorderStrong

                Column {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 2

                    Repeater {
                        model: root.workspaces
                        Rectangle {
                            id: wsRow
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === root.menuIdx
                            readonly property bool cur: index === root.workspaceIdx
                            width: parent.width
                            height: 34
                            radius: 4
                            color: sel || wsMa.containsMouse ? root.tHover : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 8
                                Text {
                                    Layout.preferredWidth: 14
                                    text: wsRow.cur ? "✓" : ""
                                    color: root.tAccent
                                    font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Bold
                                }
                                Text {
                                    text: wsRow.modelData.label
                                    color: wsRow.sel || wsRow.cur ? root.tFg : root.tMuted
                                    font.family: root.fontMono; font.pixelSize: 12
                                    font.weight: wsRow.cur ? Font.DemiBold : Font.Normal
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: wsRow.modelData.path
                                    color: root.tDim
                                    font.family: root.fontMono; font.pixelSize: 11
                                    elide: Text.ElideMiddle
                                    Layout.maximumWidth: 135
                                }
                            }

                            MouseArea {
                                id: wsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: root.menuIdx = wsRow.index
                                onClicked: root.confirmMenu(wsRow.index)
                            }
                        }
                    }
                }
            }

            // 5. Sessions dropdown popover (header right)
            Rectangle {
                visible: root.activeMenu === "sessions"
                z: 50
                width: 360
                height: Math.min(340, (root.conversations.length + 1) * 38 + 20)
                x: sheet.x + sheet.width - width - 12
                y: sheet.y + 40
                radius: 6
                color: Qt.rgba(root.tBg.r, root.tBg.g, root.tBg.b, 0.99)
                border.width: 1; border.color: root.tBorderStrong

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    // Row 0: + New conversation
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 4
                        color: root.menuIdx === 0 || newSessMa.containsMouse ? root.tHover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 8
                            Text {
                                Layout.preferredWidth: 14
                                text: "+"
                                color: root.tAccent
                                font.family: root.fontSans; font.pixelSize: 14; font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "New conversation"
                                color: root.tFg
                                font.family: root.fontSans; font.pixelSize: 13; font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: newSessMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: root.menuIdx = 0
                            onClicked: root.confirmMenu(0)
                        }
                    }

                    Rectangle {
                        visible: root.conversations.length > 0
                        Layout.fillWidth: true; implicitHeight: 1; color: root.tBorder
                    }

                    ListView {
                        id: sessList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: root.conversations
                        spacing: 2

                        Text {
                            visible: sessList.count === 0
                            anchors.centerIn: parent
                            text: "No saved conversations"
                            color: root.tDim
                            font.family: root.fontSans; font.pixelSize: 12
                        }

                        delegate: Rectangle {
                            id: convRow
                            required property var modelData
                            required property int index
                            readonly property bool sel: (index + 1) === root.menuIdx
                            readonly property bool cur: modelData.id === root.conversationId
                            width: sessList.width
                            height: 36
                            radius: 4
                            color: sel || convMa.containsMouse ? root.tHover : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 8
                                Text {
                                    Layout.preferredWidth: 14
                                    text: convRow.cur ? "✓" : ""
                                    color: root.tAccent
                                    font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Bold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: convRow.modelData.title || ""
                                    color: convRow.sel || convRow.cur ? root.tFg : root.tMuted
                                    font.family: root.fontSans; font.pixelSize: 13
                                    font.weight: convRow.cur ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: (convRow.modelData.modified || "").slice(5)
                                    color: root.tDim
                                    font.family: root.fontMono; font.pixelSize: 11
                                }
                            }

                            MouseArea {
                                id: convMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: root.menuIdx = convRow.index + 1
                                onClicked: root.confirmMenu(convRow.index + 1)
                            }
                        }
                    }
                }
            }
        }
    }
}
