// sencium — Ask AI overlay
//
// A clean, Spotlight-style AI command & chat overlay backed by Google
// Antigravity's CLI (`agy`) via bin/sencium-ai. Opens with an expanding
// 5x5 ASCII glyph ring wave (asciifield.frag), then stays quiet and readable.
//
// Start: sencium-switcher ai   (Copilot key / F23, or ai_shortcut in install.conf)
//
// Keys:  Enter      ask / follow up          Shift+Enter  new line
//        Tab        fast ↔ smart model       Ctrl+M       pick model for tier
//        Ctrl+S     attach a screen region   Ctrl+V       paste text or image
//        Ctrl+Y     copy latest answer       Ctrl+N       new conversation
//        ↑ / ↓      recall previous prompts  PgUp / PgDn  scroll conversation
//        Esc        stop / close
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "common"

ShellRoot {
    id: root

    readonly property string backend: Quickshell.shellDir + "/../../../bin/sencium-ai"
    readonly property string themeFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                        + "/sencium/theme.json"
    readonly property string shotDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/sencium-ai"

    // --- Typography & Theme ------------------------------------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string sans: installedFonts.indexOf("Geist") >= 0 ? "Geist" : "Sans"
    readonly property string mono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0 ? "MesloLGS Nerd Font" : "Monospace"

    property color tBg: "#0a0a0e"
    property color tSurface: "#14141b"
    property color tAccent: "#fafafa"
    property color tFg: "#f4f4f5"
    property bool tLight: false
    readonly property color tRed: "#d71921"

    readonly property color panelBg: Qt.rgba(tBg.r, tBg.g, tBg.b, tLight ? 0.95 : 0.92)
    readonly property color cardBg: tLight ? Qt.rgba(0, 0, 0, 0.045) : Qt.rgba(1, 1, 1, 0.045)
    readonly property color cardHover: tLight ? Qt.rgba(0, 0, 0, 0.09) : Qt.rgba(1, 1, 1, 0.095)
    readonly property color codeBg: tLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(0, 0, 0, 0.38)
    readonly property color tLine: tLight ? "#1f000000" : "#22ffffff"
    readonly property color tLineStrong: tLight ? "#3a000000" : "#44ffffff"
    readonly property color tMuted: tLight ? "#5e5e6c" : "#8a8a96"
    readonly property color tSubtle: tLight ? "#888896" : "#5e5e6c"
    readonly property color tOnAccent: (0.299 * tAccent.r + 0.587 * tAccent.g + 0.114 * tAccent.b) > 0.55
                                       ? "#09090b" : "#ffffff"

    FileView {
        path: root.themeFile
        printErrors: false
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

    // --- State -------------------------------------------------------------
    property var models: []
    property var tierModel: ({ fast: "", smart: "" })
    property string tier: "fast"
    readonly property string model: tierModel[tier] || ""
    readonly property string modelLabel: {
        const m = models.find(x => x.id === model)
        return m ? m.label : model
    }

    // Conversation turns: { role: "user"|"assistant", text, images?, error?, model? }
    property var history: []
    property string activeAnswer: ""
    property string activeModelLabel: ""
    property string step: ""
    property bool busy: false
    property string conversationId: ""
    property var images: []
    property var asked: []
    property int askedIdx: -1
    property bool capturing: false
    property bool picking: false
    property int pickIdx: 0
    property bool pinToBottom: true
    property string flash: ""
    property bool closing: false

    readonly property bool hasConversation: history.length > 0 || busy
    readonly property bool expanded: hasConversation || picking
    readonly property var activeBlocks: toBlocks(activeAnswer)

    // --- Animation drivers -------------------------------------------------
    property real openProgress: 0.0
    property real pulse: 0.0
    property real expandBlend: expanded ? 1.0 : 0.0

    Behavior on expandBlend {
        NumberAnimation { duration: 240; easing.type: Easing.OutQuint }
    }

    NumberAnimation {
        running: true
        target: root
        property: "openProgress"
        from: 0.0
        to: 1.0
        duration: 310
        easing.type: Easing.OutQuint
    }

    NumberAnimation {
        id: pulseAnim
        target: root
        property: "pulse"
        from: 0.001
        to: 1.0
        duration: 1100
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: outro
        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0.0
            duration: 180
            easing.type: Easing.InCubic
        }
        ScriptAction { script: Qt.quit() }
    }

    Component.onCompleted: pulseAnim.start()

    // --- Helpers -----------------------------------------------------------
    function close() {
        if (closing || outro.running) return
        closing = true
        if (busy) askProc.running = false
        outro.start()
    }

    function toBlocks(text) {
        if (!text) return []
        const out = []
        const re = /```([\w+-]*)[^\n]*\n?([\s\S]*?)(?:```|$)/g
        let last = 0
        let m
        const pushProse = chunk => {
            const parts = chunk.split(/\n\s*\n/)
            for (let i = 0; i < parts.length; i++) {
                const p = parts[i].trim()
                if (p) out.push({ code: false, lang: "", text: p })
            }
        }
        while ((m = re.exec(text)) !== null) {
            if (m.index === re.lastIndex) { re.lastIndex++; continue }
            pushProse(text.slice(last, m.index))
            out.push({ code: true, lang: m[1] || "", text: m[2].replace(/\n$/, "") })
            last = re.lastIndex
        }
        pushProse(text.slice(last))
        return out
    }

    function latestAnswerText() {
        if (activeAnswer.trim().length > 0) return activeAnswer.trim()
        for (let i = history.length - 1; i >= 0; i--) {
            const h = history[i]
            if (h.role === "assistant" && h.text && h.text.trim().length > 0) {
                return h.text.trim()
            }
        }
        return ""
    }

    function notify(text) {
        flash = text
        flashTimer.restart()
    }

    function copyText(str, msg) {
        if (!str) return
        copyProc.command = ["wl-copy", "--", str]
        copyProc.startDetached()
        notify(msg || "Copied")
    }

    function copyAnswer() {
        const txt = latestAnswerText()
        if (!txt) return
        copyText(txt, "Copied")
    }

    function saveSetting(key, value) {
        saveProc.command = [backend, "save", key, value]
        saveProc.running = true
    }

    function finishTurn(finalText, errText) {
        const cleaned = (finalText || "").trim()
        if (cleaned.length > 0 || (errText && errText.length > 0)) {
            history = history.concat([{
                role: "assistant",
                text: cleaned,
                error: errText || "",
                model: activeModelLabel || modelLabel || tier
            }])
        }
        activeAnswer = ""
        step = ""
        busy = false
        if (pinToBottom) Qt.callLater(scrollChatToBottom)
    }

    function scrollChatToBottom() {
        const target = Math.max(0, chatFlick.contentHeight - chatFlick.height)
        chatScroller.jumpTo(target)
    }

    function ask() {
        if (closing || busy) return
        const text = input.text.trim()
        if (!text && !images.length) return

        const promptText = text || "What is this?"
        const attached = images.slice()
        if (text && asked[asked.length - 1] !== text) asked = asked.concat([text])
        askedIdx = -1

        history = history.concat([{ role: "user", text: promptText, images: attached }])
        activeAnswer = ""
        activeModelLabel = modelLabel || (tier === "smart" ? "Smart" : "Fast")
        step = ""
        picking = false
        pinToBottom = true
        busy = true

        const cmd = [backend, "ask"]
        if (model) cmd.push("--model", model)
        if (conversationId) cmd.push("--conversation", conversationId)
        for (let i = 0; i < attached.length; i++) cmd.push("--image", attached[i])
        cmd.push(text)

        images = []
        input.text = ""
        askProc.command = cmd
        askProc.running = true
        Qt.callLater(scrollChatToBottom)
    }

    function handleEvent(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }
        if (ev.type === "init") {
            conversationId = ev.cid || conversationId
        } else if (ev.type === "step") {
            step = ev.label || ""
        } else if (ev.type === "delta") {
            step = ""
            activeAnswer += ev.text
        } else if (ev.type === "done") {
            conversationId = ev.cid || conversationId
            finishTurn(ev.text || activeAnswer, "")
        } else if (ev.type === "error") {
            finishTurn(activeAnswer, ev.text || "Something went wrong")
        }
    }

    function stop() {
        if (!busy) return
        askProc.running = false
        finishTurn(activeAnswer, "")
    }

    function reset() {
        if (busy) askProc.running = false
        busy = false
        step = ""
        activeAnswer = ""
        history = []
        conversationId = ""
        images = []
        picking = false
        askedIdx = -1
        input.text = ""
        input.forceActiveFocus()
    }

    function setTier(nextTier) {
        if (tier === nextTier) return
        tier = nextTier
        saveSetting("tier", tier)
        if (picking) {
            pickIdx = Math.max(0, models.findIndex(m => m.id === model))
            pickList.positionViewAtIndex(pickIdx, ListView.Contain)
        }
    }

    function toggleTier() {
        setTier(tier === "fast" ? "smart" : "fast")
    }

    function openPicker() {
        if (picking) {
            picking = false
            return
        }
        if (!models.length) {
            notify("No models available")
            return
        }
        pickIdx = Math.max(0, models.findIndex(m => m.id === model))
        picking = true
        Qt.callLater(() => pickList.positionViewAtIndex(pickIdx, ListView.Center))
    }

    function pick(idx) {
        const m = models[idx]
        picking = false
        if (!m) return
        const next = Object.assign({}, tierModel)
        next[tier] = m.id
        tierModel = next
        saveSetting(tier, m.id)
        notify(m.label)
        input.forceActiveFocus()
    }

    function captureRegion() {
        if (capturing) return
        capturing = true
        shotProc.target = shotDir + "/shot-" + Date.now() + ".png"
        shotProc.command = [
            "bash", "-c",
            'mkdir -p "$(dirname "$1")" && sleep 0.15 && spectacle -b -n -r -o "$1" && test -s "$1"',
            "--", shotProc.target
        ]
        shotProc.running = true
    }

    function pasteClipboard() {
        pasteProc.target = shotDir + "/paste-" + Date.now() + ".png"
        pasteProc.command = [
            "bash", "-c",
            'if wl-paste --list-types 2>/dev/null | grep -q "^image/"; then mkdir -p "$(dirname "$1")" && wl-paste --type image/png > "$1" && echo image; else echo text; fi',
            "--", pasteProc.target
        ]
        pasteProc.running = true
    }

    function removeImage(idx) {
        const next = images.slice()
        next.splice(idx, 1)
        images = next
        input.forceActiveFocus()
    }

    // --- Backend Processes -------------------------------------------------
    Process {
        command: [root.backend, "meta"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.models = d.models || []
                    const s = d.settings || {}
                    root.tierModel = { fast: s.fast || "", smart: s.smart || "" }
                    if (s.tier === "smart" || s.tier === "fast") root.tier = s.tier
                } catch (e) {}
            }
        }
    }

    Process {
        id: askProc
        stdout: SplitParser { onRead: data => root.handleEvent(data) }
        onExited: {
            if (root.busy) root.finishTurn(root.activeAnswer, "")
        }
    }

    Process { id: saveProc }
    Process { id: copyProc }

    Process {
        id: shotProc
        property string target: ""
        onExited: code => {
            root.capturing = false
            if (code === 0) root.images = root.images.concat([shotProc.target])
            input.forceActiveFocus()
        }
    }

    Process {
        id: pasteProc
        property string target: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() === "image") root.images = root.images.concat([pasteProc.target])
                else input.paste()
            }
        }
    }

    Timer { id: flashTimer; interval: 1500; onTriggered: root.flash = "" }

    // --- Inline Components -------------------------------------------------
    component SlantPill: Item {
        id: pill
        property string label: ""
        property bool selected: false
        signal clicked()

        readonly property real skew: 0.18
        readonly property real slant: height * skew
        readonly property bool hovered: pillMa.containsMouse

        height: 26
        width: pillLbl.implicitWidth + 22 + slant

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: pill.selected ? root.tAccent : (pill.hovered ? root.cardHover : "transparent")
                strokeColor: pill.selected ? root.tAccent : (pill.hovered ? root.tLineStrong : "transparent")
                strokeWidth: 1
                joinStyle: ShapePath.BevelJoin
                startX: pill.slant + 0.5; startY: 0.5
                PathLine { x: pill.width - 0.5; y: 0.5 }
                PathLine { x: pill.width - pill.slant - 0.5; y: pill.height - 0.5 }
                PathLine { x: 0.5; y: pill.height - 0.5 }
                PathLine { x: pill.slant + 0.5; y: 0.5 }
            }
        }

        Text {
            id: pillLbl
            anchors.centerIn: parent
            text: pill.label
            color: pill.selected ? root.tOnAccent : (pill.hovered ? root.tFg : root.tMuted)
            font.family: root.sans
            font.pixelSize: 12
            font.weight: pill.selected ? Font.DemiBold : Font.Medium
        }

        MouseArea {
            id: pillMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    component SlantDivider: Item {
        width: 12
        height: 18
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.tLineStrong
                strokeWidth: 1
                fillColor: "transparent"
                startX: 8; startY: 2
                PathLine { x: 4; y: 16 }
            }
        }
    }

    component GhostChip: Rectangle {
        id: chip
        property string label: ""
        property string badge: ""
        property bool highlighted: false
        property bool bordered: false
        signal clicked()

        readonly property bool hovered: chipMa.containsMouse

        implicitHeight: 26
        implicitWidth: chipRow.implicitWidth + (badge ? 16 : 18)
        radius: 6
        color: highlighted ? root.cardHover : (hovered ? root.cardBg : "transparent")
        border.width: (highlighted || bordered || hovered) ? 1 : 0
        border.color: highlighted ? root.tLineStrong : root.tLine

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: (chip.highlighted || chip.hovered) ? root.tFg : root.tMuted
                font.family: root.sans
                font.pixelSize: 12
                font.weight: chip.highlighted ? Font.Medium : Font.Normal
            }

            Text {
                visible: chip.badge.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: chip.badge
                color: root.tSubtle
                font.family: root.mono
                font.pixelSize: 10
            }
        }

        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component BlockView: Item {
        id: blk
        required property var blockData

        implicitHeight: blockData.code ? codeCard.implicitHeight : proseEdit.implicitHeight
        height: implicitHeight

        TextEdit {
            id: proseEdit
            visible: !blk.blockData.code
            width: parent.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.MarkdownText
            text: blk.blockData.code ? "" : blk.blockData.text
            color: root.tFg
            selectionColor: root.tAccent
            selectedTextColor: root.tOnAccent
            font.family: root.sans
            font.pixelSize: 14
            wrapMode: TextEdit.Wrap
        }

        Rectangle {
            id: codeCard
            visible: blk.blockData.code
            width: parent.width
            implicitHeight: codeCol.implicitHeight
            height: implicitHeight
            radius: 8
            color: root.codeBg
            border.width: 1
            border.color: root.tLine
            clip: true

            Column {
                id: codeCol
                width: parent.width

                Item {
                    width: parent.width
                    height: 30

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: blk.blockData.lang || "code"
                        color: root.tMuted
                        font.family: root.mono
                        font.pixelSize: 10
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: codeCopyLbl.implicitWidth + 14
                        height: 20
                        radius: 4
                        color: codeCopyMa.containsMouse ? root.cardHover : "transparent"

                        Text {
                            id: codeCopyLbl
                            anchors.centerIn: parent
                            text: "Copy"
                            color: codeCopyMa.containsMouse ? root.tFg : root.tMuted
                            font.family: root.sans
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: codeCopyMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyText(blk.blockData.text, "Code copied")
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: root.tLine }

                Item {
                    width: parent.width
                    height: codeEdit.implicitHeight + 22

                    TextEdit {
                        id: codeEdit
                        x: 12
                        y: 11
                        width: parent.width - 24
                        readOnly: true
                        selectByMouse: true
                        text: blk.blockData.code ? blk.blockData.text : ""
                        color: root.tFg
                        selectionColor: root.tAccent
                        selectedTextColor: root.tOnAccent
                        font.family: root.mono
                        font.pixelSize: 13
                        wrapMode: TextEdit.WrapAnywhere
                    }
                }
            }
        }
    }

    // --- Window ------------------------------------------------------------
    PanelWindow {
        id: win
        visible: !root.capturing
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        // Dim scrim
        Rectangle {
            anchors.fill: parent
            color: root.tLight ? "#38050508" : "#56050508"
            opacity: root.openProgress
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        // Expanding opening glyph ring wave (zero GPU cost once done)
        ShaderEffect {
            anchors.fill: parent
            visible: root.pulse > 0.001 && root.pulse < 0.999
            opacity: root.openProgress
            property real pulse: root.pulse
            property size size: Qt.size(width, height)
            property point center: Qt.point(0.5, (panel.y + panel.height * 0.5) / Math.max(1, height))
            property color fg: root.tFg
            property color accent: root.tRed
            fragmentShader: Qt.resolvedUrl("asciifield.frag.qsb")
        }

        // Main floating overlay card
        Rectangle {
            id: panel

            readonly property real compactY: Math.round(win.height * 0.27)
            readonly property real expandedY: Math.max(36, Math.round((win.height - height) * 0.42))
            readonly property real targetY: compactY + (expandedY - compactY) * root.expandBlend

            width: Math.min(win.width - 72, 760)
            height: mainCol.implicitHeight
            x: Math.round((win.width - width) / 2)
            y: targetY + (1.0 - root.openProgress) * 14
            radius: 12
            color: root.panelBg
            border.width: 1
            border.color: root.busy ? Qt.rgba(root.tRed.r, root.tRed.g, root.tRed.b, 0.55) : root.tLine
            clip: true
            opacity: root.openProgress
            scale: 0.97 + 0.03 * root.openProgress

            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

            // Subtle top inner sheen
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.tLight ? "#10ffffff" : "#18ffffff"
                z: 5
            }

            Column {
                id: mainCol
                width: parent.width

                // 1. Header bar
                Item {
                    width: parent.width
                    height: 46

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        // Nothing-style status dot
                        Rectangle {
                            id: statusDot
                            width: 6; height: 6; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: root.busy ? root.tRed : Qt.rgba(root.tFg.r, root.tFg.g, root.tFg.b, 0.35)

                            SequentialAnimation on opacity {
                                running: root.busy
                                loops: Animation.Infinite
                                onRunningChanged: if (!running) statusDot.opacity = 1.0
                                NumberAnimation { to: 0.35; duration: 480; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 480; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Ask AI"
                            color: root.tFg
                            font.family: root.sans
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        SlantPill {
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Fast"
                            selected: root.tier === "fast"
                            onClicked: { root.setTier("fast"); input.forceActiveFocus() }
                        }

                        SlantPill {
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Smart"
                            selected: root.tier === "smart"
                            onClicked: { root.setTier("smart"); input.forceActiveFocus() }
                        }

                        SlantDivider { anchors.verticalCenter: parent.verticalCenter }

                        GhostChip {
                            anchors.verticalCenter: parent.verticalCenter
                            label: (root.modelLabel || "Default") + " ▾"
                            highlighted: root.picking
                            bordered: true
                            onClicked: { root.openPicker(); input.forceActiveFocus() }
                        }

                        GhostChip {
                            visible: root.hasConversation
                            anchors.verticalCenter: parent.verticalCenter
                            label: "New"
                            bordered: true
                            onClicked: root.reset()
                        }
                    }
                }

                // 2. Expandable body (model picker OR conversation)
                Item {
                    id: bodyWrap
                    width: parent.width
                    clip: true
                    readonly property int maxChatH: Math.round(win.height * 0.50)
                    readonly property int desiredH: !root.expanded
                                                    ? 0
                                                    : (root.picking
                                                       ? pickerBox.implicitHeight
                                                       : Math.min(chatCol.implicitHeight + 36, maxChatH))
                    height: desiredH
                    visible: height > 0.5

                    Behavior on height {
                        NumberAnimation { duration: 190; easing.type: Easing.OutQuint }
                    }

                    Rectangle { width: parent.width; height: 1; color: root.tLine; z: 3 }

                    // Model picker view
                    Column {
                        id: pickerBox
                        visible: root.picking
                        width: parent.width
                        topPadding: 8
                        bottomPadding: 10

                        Item {
                            width: parent.width
                            height: 30

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                text: "MODEL FOR " + root.tier.toUpperCase() + " TIER"
                                color: root.tMuted
                                font.family: root.mono
                                font.pixelSize: 10
                                font.letterSpacing: 1
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                text: "↑↓ · ↵ · ESC"
                                color: root.tSubtle
                                font.family: root.mono
                                font.pixelSize: 10
                                font.letterSpacing: 1
                            }
                        }

                        Text {
                            visible: root.models.length === 0
                            width: parent.width - 32
                            x: 16
                            height: 44
                            verticalAlignment: Text.AlignVCenter
                            text: "No models reported by agy"
                            color: root.tMuted
                            font.family: root.sans
                            font.pixelSize: 13
                        }

                        Item {
                            visible: root.models.length > 0
                            width: parent.width
                            height: Math.min(root.models.length, 8) * 38

                            ListView {
                                id: pickList
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 2
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds
                                model: root.models

                                delegate: Item {
                                    id: pickRow
                                    required property var modelData
                                    required property int index
                                    readonly property bool isSelected: index === root.pickIdx
                                    readonly property bool isAssigned: modelData.id === root.model

                                    width: ListView.view.width
                                    height: 36

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: pickRow.isSelected ? root.cardHover : "transparent"

                                        Rectangle {
                                            visible: pickRow.isSelected
                                            anchors.left: parent.left
                                            anchors.leftMargin: 4
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 3
                                            height: 16
                                            radius: 1.5
                                            color: root.tRed
                                        }

                                        RowLayout {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 14
                                            anchors.right: pickIdText.left
                                            anchors.rightMargin: 12
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8

                                            Rectangle {
                                                visible: pickRow.isAssigned
                                                Layout.preferredWidth: 6
                                                Layout.preferredHeight: 6
                                                Layout.alignment: Qt.AlignVCenter
                                                radius: 3
                                                color: root.tAccent
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                text: pickRow.modelData.label
                                                color: (pickRow.isSelected || pickRow.isAssigned) ? root.tFg : root.tMuted
                                                font.family: root.sans
                                                font.pixelSize: 13
                                                font.weight: (pickRow.isSelected || pickRow.isAssigned) ? Font.Medium : Font.Normal
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Text {
                                            id: pickIdText
                                            anchors.right: parent.right
                                            anchors.rightMargin: 12
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: pickRow.modelData.id
                                            color: root.tSubtle
                                            font.family: root.mono
                                            font.pixelSize: 11
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: root.pickIdx = pickRow.index
                                        onClicked: root.pick(pickRow.index)
                                    }
                                }
                            }

                            SmoothScroller {
                                anchors.fill: pickList
                                flickable: pickList
                                orientation: Qt.Vertical
                            }
                        }
                    }

                    // Conversation view
                    Item {
                        id: chatContainer
                        visible: !root.picking && root.hasConversation
                        anchors.fill: parent

                        Flickable {
                            id: chatFlick
                            anchors.fill: parent
                            anchors.topMargin: 18
                            anchors.bottomMargin: 18
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            contentWidth: width
                            contentHeight: chatCol.implicitHeight
                            clip: true
                            interactive: false
                            boundsBehavior: Flickable.StopAtBounds

                            onContentHeightChanged: {
                                if (root.busy && root.pinToBottom) {
                                    chatScroller.jumpTo(Math.max(0, contentHeight - height))
                                }
                            }
                            onHeightChanged: {
                                if (root.busy && root.pinToBottom) {
                                    chatScroller.jumpTo(Math.max(0, contentHeight - height))
                                }
                            }
                            onContentYChanged: {
                                if (!root.busy) return
                                const maxY = Math.max(0, contentHeight - height)
                                if (chatScroller.scrolling && contentY < maxY - 24) root.pinToBottom = false
                                else if (contentY >= maxY - 8) root.pinToBottom = true
                            }

                            Column {
                                id: chatCol
                                width: chatFlick.width
                                spacing: 18

                                // Committed turns
                                Repeater {
                                    model: root.history

                                    delegate: Item {
                                        id: turnItem
                                        required property var modelData
                                        readonly property bool isUser: modelData.role === "user"
                                        width: chatCol.width
                                        height: isUser ? userWrap.height : assistantCol.implicitHeight

                                        // User bubble (right-aligned)
                                        Item {
                                            id: userWrap
                                            visible: turnItem.isUser
                                            width: parent.width
                                            height: userBubble.height

                                            Text {
                                                id: userMeasure
                                                visible: false
                                                font.family: root.sans
                                                font.pixelSize: 14
                                                text: turnItem.modelData.text || ""
                                            }

                                            readonly property real maxInnerW: Math.max(80, turnItem.width * 0.82 - 28)
                                            readonly property real innerW: Math.min(maxInnerW, Math.max(userMeasure.implicitWidth, userThumbs.implicitWidth))

                                            Rectangle {
                                                id: userBubble
                                                anchors.right: parent.right
                                                width: Math.max(64, userWrap.innerW + 28)
                                                height: userContent.implicitHeight + 20
                                                radius: 10
                                                color: root.cardBg
                                                border.width: 1
                                                border.color: root.tLine

                                                Column {
                                                    id: userContent
                                                    x: 14
                                                    y: 10
                                                    width: userWrap.innerW
                                                    spacing: 8

                                                    Row {
                                                        id: userThumbs
                                                        visible: Boolean(turnItem.modelData.images && turnItem.modelData.images.length > 0)
                                                        spacing: 6
                                                        Repeater {
                                                            model: turnItem.modelData.images || []
                                                            delegate: Rectangle {
                                                                id: uThumb
                                                                required property string modelData
                                                                width: 56; height: 38
                                                                radius: 5
                                                                color: root.tSurface
                                                                border.width: 1
                                                                border.color: root.tLine
                                                                clip: true
                                                                Image {
                                                                    anchors.fill: parent
                                                                    anchors.margins: 1
                                                                    source: "file://" + uThumb.modelData
                                                                    fillMode: Image.PreserveAspectCrop
                                                                    sourceSize.width: 112
                                                                }
                                                            }
                                                        }
                                                    }

                                                    TextEdit {
                                                        id: userPromptTxt
                                                        width: userWrap.innerW
                                                        readOnly: true
                                                        selectByMouse: true
                                                        text: turnItem.modelData.text || ""
                                                        color: root.tFg
                                                        selectionColor: root.tAccent
                                                        selectedTextColor: root.tOnAccent
                                                        font.family: root.sans
                                                        font.pixelSize: 14
                                                        wrapMode: TextEdit.Wrap
                                                    }
                                                }
                                            }
                                        }

                                        // Assistant message (editorial full-width)
                                        Column {
                                            id: assistantCol
                                            visible: !turnItem.isUser
                                            width: parent.width
                                            spacing: 10

                                            Item {
                                                width: parent.width
                                                height: 20

                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: (turnItem.modelData.model || "Assistant").toUpperCase()
                                                    color: root.tSubtle
                                                    font.family: root.mono
                                                    font.pixelSize: 10
                                                    font.letterSpacing: 1
                                                }

                                                Rectangle {
                                                    visible: Boolean(turnItem.modelData.text && turnItem.modelData.text.length > 0)
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: msgCopyLbl.implicitWidth + 14
                                                    height: 20
                                                    radius: 4
                                                    color: msgCopyMa.containsMouse ? root.cardBg : "transparent"

                                                    Text {
                                                        id: msgCopyLbl
                                                        anchors.centerIn: parent
                                                        text: "Copy"
                                                        color: msgCopyMa.containsMouse ? root.tFg : root.tMuted
                                                        font.family: root.sans
                                                        font.pixelSize: 11
                                                    }

                                                    MouseArea {
                                                        id: msgCopyMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.copyText(turnItem.modelData.text, "Copied")
                                                    }
                                                }
                                            }

                                            Repeater {
                                                model: turnItem.isUser ? [] : root.toBlocks(turnItem.modelData.text || "")
                                                delegate: BlockView {
                                                    required property var modelData
                                                    width: assistantCol.width
                                                    blockData: modelData
                                                }
                                            }

                                            Rectangle {
                                                visible: Boolean(turnItem.modelData.error && turnItem.modelData.error.length > 0)
                                                width: parent.width
                                                height: errTxt.implicitHeight + 18
                                                radius: 8
                                                color: Qt.rgba(root.tRed.r, root.tRed.g, root.tRed.b, 0.12)
                                                border.width: 1
                                                border.color: Qt.rgba(root.tRed.r, root.tRed.g, root.tRed.b, 0.4)

                                                Text {
                                                    id: errTxt
                                                    x: 12
                                                    y: 9
                                                    width: parent.width - 24
                                                    text: turnItem.modelData.error || ""
                                                    color: root.tFg
                                                    font.family: root.sans
                                                    font.pixelSize: 13
                                                    wrapMode: Text.Wrap
                                                }
                                            }
                                        }
                                    }
                                }

                                // Live active streaming turn
                                Column {
                                    visible: root.busy
                                    width: chatCol.width
                                    spacing: 10

                                    // Calm thinking indicator (before first delta)
                                    Row {
                                        visible: root.activeAnswer.length === 0
                                        spacing: 10
                                        topPadding: 2

                                        Row {
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4
                                            Repeater {
                                                model: 3
                                                Rectangle {
                                                    id: pulseDot
                                                    required property int index
                                                    width: 5; height: 5; radius: 2.5
                                                    color: index === 0 ? root.tRed : root.tFg
                                                    opacity: 0.25

                                                    SequentialAnimation on opacity {
                                                        running: root.busy && root.activeAnswer.length === 0
                                                        loops: Animation.Infinite
                                                        PauseAnimation { duration: pulseDot.index * 160 }
                                                        NumberAnimation { to: 0.95; duration: 360; easing.type: Easing.InOutSine }
                                                        NumberAnimation { to: 0.25; duration: 360; easing.type: Easing.InOutSine }
                                                        PauseAnimation { duration: (2 - pulseDot.index) * 160 }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.step || "Thinking…"
                                            color: root.tMuted
                                            font.family: root.sans
                                            font.pixelSize: 13
                                        }
                                    }

                                    // Streaming response header + blocks
                                    Item {
                                        visible: root.activeAnswer.length > 0
                                        width: parent.width
                                        height: 20

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (root.activeModelLabel || "Assistant").toUpperCase()
                                            color: root.tSubtle
                                            font.family: root.mono
                                            font.pixelSize: 10
                                            font.letterSpacing: 1
                                        }

                                        Text {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.step ? root.step.toUpperCase() : "STREAMING"
                                            color: root.tRed
                                            font.family: root.mono
                                            font.pixelSize: 10
                                            font.letterSpacing: 1
                                        }
                                    }

                                    Repeater {
                                        model: root.activeAnswer.length > 0 ? root.activeBlocks : []
                                        delegate: BlockView {
                                            required property var modelData
                                            width: chatCol.width
                                            blockData: modelData
                                        }
                                    }
                                }
                            }
                        }

                        SmoothScroller {
                            id: chatScroller
                            anchors.fill: chatFlick
                            flickable: chatFlick
                            orientation: Qt.Vertical
                        }

                        // Slim scrollbar thumb when overflowed
                        Rectangle {
                            visible: chatFlick.contentHeight > chatFlick.height + 2
                            anchors.right: parent.right
                            anchors.rightMargin: 5
                            width: 3
                            radius: 1.5
                            color: root.tLineStrong
                            height: Math.max(24, (chatFlick.height / Math.max(1, chatFlick.contentHeight)) * (parent.height - 20))
                            y: 10 + (chatFlick.contentY / Math.max(1, chatFlick.contentHeight - chatFlick.height))
                                    * Math.max(0, parent.height - 20 - height)
                        }
                    }
                }

                // 3. Input composer
                Rectangle { width: parent.width; height: 1; color: root.tLine }

                Column {
                    width: parent.width

                    // Attached image thumbnails
                    Item {
                        visible: root.images.length > 0
                        width: parent.width
                        height: 54

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Repeater {
                                model: root.images
                                delegate: Rectangle {
                                    id: attThumb
                                    required property string modelData
                                    required property int index
                                    width: 56; height: 38
                                    radius: 6
                                    color: root.tSurface
                                    border.width: 1
                                    border.color: root.tLine
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: "file://" + attThumb.modelData
                                        fillMode: Image.PreserveAspectCrop
                                        sourceSize.width: 112
                                    }

                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 2
                                        width: 14; height: 14; radius: 7
                                        color: "#cc0a0a0e"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: "#ffffff"
                                            font.family: root.sans
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.removeImage(attThumb.index)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Prompt text field + Send / Stop button
                    Item {
                        width: parent.width
                        height: inputRow.implicitHeight + 20

                        RowLayout {
                            id: inputRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12

                            Flickable {
                                id: inputFlick
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(136, Math.max(32, Math.ceil(input.contentHeight)))
                                contentWidth: width
                                contentHeight: input.contentHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                TextEdit {
                                    id: input
                                    width: inputFlick.width
                                    topPadding: 5
                                    bottomPadding: 5
                                    focus: true
                                    color: root.tFg
                                    font.family: root.sans
                                    font.pixelSize: 15
                                    wrapMode: TextEdit.Wrap
                                    selectionColor: root.tAccent
                                    selectedTextColor: root.tOnAccent
                                    Component.onCompleted: forceActiveFocus()

                                    onCursorRectangleChanged: {
                                        const r = cursorRectangle
                                        if (r.y < inputFlick.contentY) inputFlick.contentY = r.y
                                        else if (r.y + r.height > inputFlick.contentY + inputFlick.height) {
                                            inputFlick.contentY = r.y + r.height - inputFlick.height
                                        }
                                    }

                                    Text {
                                        x: 2
                                        y: input.topPadding
                                        visible: !input.text
                                        text: root.hasConversation ? "Ask a follow-up…" : "Ask anything…"
                                        color: root.tMuted
                                        font: input.font
                                    }

                                    Keys.onPressed: event => {
                                        const ctrl = event.modifiers & Qt.ControlModifier
                                        const k = event.key
                                        const enter = k === Qt.Key_Return || k === Qt.Key_Enter

                                        if (root.picking) {
                                            if (k === Qt.Key_Up) root.pickIdx = Math.max(0, root.pickIdx - 1)
                                            else if (k === Qt.Key_Down) root.pickIdx = Math.min(root.models.length - 1, root.pickIdx + 1)
                                            else if (enter) root.pick(root.pickIdx)
                                            else if (k === Qt.Key_Escape || (ctrl && k === Qt.Key_M)) root.picking = false
                                            pickList.positionViewAtIndex(root.pickIdx, ListView.Contain)
                                            event.accepted = true
                                            return
                                        }

                                        if (enter && !(event.modifiers & Qt.ShiftModifier)) {
                                            root.ask()
                                        } else if (k === Qt.Key_Escape) {
                                            if (root.busy) root.stop()
                                            else root.close()
                                        } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
                                            root.toggleTier()
                                        } else if (ctrl && k === Qt.Key_M) {
                                            root.openPicker()
                                        } else if (ctrl && k === Qt.Key_S) {
                                            root.captureRegion()
                                        } else if (ctrl && k === Qt.Key_V) {
                                            root.pasteClipboard()
                                        } else if (ctrl && k === Qt.Key_Y) {
                                            root.copyAnswer()
                                        } else if (ctrl && k === Qt.Key_C && !input.selectedText && !input.text) {
                                            root.copyAnswer()
                                        } else if (ctrl && k === Qt.Key_N) {
                                            root.reset()
                                        } else if (k === Qt.Key_Up && root.asked.length && (!input.text || (root.askedIdx >= 0 && input.text === root.asked[root.askedIdx]))) {
                                            root.askedIdx = root.askedIdx < 0 ? root.asked.length - 1 : Math.max(0, root.askedIdx - 1)
                                            input.text = root.asked[root.askedIdx]
                                            input.cursorPosition = input.text.length
                                        } else if (k === Qt.Key_Down && root.askedIdx >= 0 && input.text === root.asked[root.askedIdx]) {
                                            if (root.askedIdx < root.asked.length - 1) {
                                                root.askedIdx++
                                                input.text = root.asked[root.askedIdx]
                                                input.cursorPosition = input.text.length
                                            } else {
                                                root.askedIdx = -1
                                                input.text = ""
                                            }
                                        } else if (k === Qt.Key_Backspace && !input.text && root.images.length) {
                                            root.images = root.images.slice(0, -1)
                                        } else if (k === Qt.Key_PageUp) {
                                            chatScroller.scrollTo(Math.max(0, chatFlick.contentY - chatFlick.height * 0.8))
                                        } else if (k === Qt.Key_PageDown) {
                                            chatScroller.scrollTo(Math.min(Math.max(0, chatFlick.contentHeight - chatFlick.height),
                                                                           chatFlick.contentY + chatFlick.height * 0.8))
                                        } else {
                                            return
                                        }
                                        event.accepted = true
                                    }
                                }
                            }

                            // Send / Stop action button
                            Rectangle {
                                id: sendBtn
                                readonly property bool canSend: input.text.trim().length > 0 || root.images.length > 0
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                Layout.alignment: Qt.AlignBottom
                                radius: 8
                                color: root.busy
                                       ? Qt.rgba(root.tRed.r, root.tRed.g, root.tRed.b, 0.16)
                                       : (canSend ? root.tAccent : root.cardBg)
                                border.width: 1
                                border.color: root.busy
                                              ? Qt.rgba(root.tRed.r, root.tRed.g, root.tRed.b, 0.45)
                                              : (canSend ? root.tAccent : root.tLine)

                                Text {
                                    anchors.centerIn: parent
                                    text: root.busy ? "■" : "↑"
                                    color: root.busy ? root.tRed : (sendBtn.canSend ? root.tOnAccent : root.tMuted)
                                    font.family: root.sans
                                    font.pixelSize: root.busy ? 11 : 15
                                    font.weight: Font.Bold
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: (root.busy || sendBtn.canSend) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (root.busy) root.stop()
                                        else if (sendBtn.canSend) root.ask()
                                    }
                                }
                            }
                        }
                    }
                }

                // 4. Footer action bar
                Rectangle {
                    width: parent.width
                    height: 36
                    color: root.cardBg

                    Rectangle { width: parent.width; height: 1; color: root.tLine }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        GhostChip {
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Screen"
                            badge: "⌃S"
                            onClicked: root.captureRegion()
                        }

                        GhostChip {
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Paste"
                            badge: "⌃V"
                            onClicked: root.pasteClipboard()
                        }

                        GhostChip {
                            visible: root.latestAnswerText().length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Copy"
                            badge: "⌃Y"
                            onClicked: root.copyAnswer()
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.flash
                              || (root.picking
                                  ? "↑↓ CHOOSE  ·  ↵ USE  ·  ESC BACK"
                                  : "⇥ TIER  ·  ⌃M MODEL  ·  ESC CLOSE")
                        color: root.flash ? root.tRed : root.tSubtle
                        font.family: root.mono
                        font.pixelSize: 10
                        font.letterSpacing: 1
                    }
                }
            }
        }
    }
}
