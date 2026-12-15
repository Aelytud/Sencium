// sencium: Ask AI
//
// Same language as the wallpaper switcher: a full-screen scrim, one leaning
// prompt bar, the conversation on a chamfered plate underneath and a floating
// tool bar below. Backed by Google Antigravity's CLI (`agy`) via bin/sencium-ai.
//
// Start: sencium-switcher ai   (Copilot key / F23, or ai_shortcut in install.conf)
//
// Keys:  Enter      ask / follow up          Shift+Enter  new line
//        Tab        fast ↔ smart             Ctrl+M       pick model for tier
//        Ctrl+S     attach a screen region   Ctrl+V       paste text or image
//        Ctrl+Y     copy latest answer       Ctrl+N       new conversation
//        ↑ / ↓      recall previous prompts  PgUp / PgDn  scroll conversation
//        Esc        back / stop / close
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
    readonly property string shotDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/sencium-ai"

    // --- Look (same as the wallpaper switcher) -----------------------------
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string sans: installedFonts.indexOf("Geist") >= 0
                                   ? "Geist"
                                   : (installedFonts.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string mono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0
                                   ? "MesloLGS Nerd Font"
                                   : (installedFonts.indexOf("IBM Plex Mono") >= 0 ? "IBM Plex Mono" : "Noto Sans Mono")

    readonly property real skew: 0.24
    // Slanted like the switcher until the first question; from then on the
    // whole overlay straightens out into plain horizontal bars.
    property real lean: hasConversation ? 0 : skew
    Behavior on lean { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
    readonly property color cFg: "#f4f4f5"
    readonly property color cSoft: "#b8b8c4"
    readonly property color cMuted: "#8a8a96"
    readonly property color cSubtle: "#5e5e6c"
    readonly property color cLine: "#1cffffff"
    readonly property color cRed: "#fafafa"

    // --- State -------------------------------------------------------------
    property var models: []
    property var tierModel: ({ fast: "", smart: "" })
    property string tier: "fast"
    readonly property string model: tierModel[tier] || ""
    readonly property string modelLabel: {
        const m = models.find(x => x.id === model)
        return m ? m.label : (model || "Default")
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
    readonly property string latestAnswer: {
        if (activeAnswer.trim().length > 0) return activeAnswer.trim()
        for (let i = history.length - 1; i >= 0; i--) {
            const h = history[i]
            if (h.role === "assistant" && h.text && h.text.trim().length > 0) return h.text.trim()
        }
        return ""
    }

    // --- Open / close ------------------------------------------------------
    property real openProgress: 0.0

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
        if (closing || outro.running) return
        closing = true
        if (busy) askProc.running = false
        outro.start()
    }

    // --- Helpers -----------------------------------------------------------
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
        if (latestAnswer) copyText(latestAnswer, "Answer copied")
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
        chatScroller.jumpTo(Math.max(0, chatFlick.contentHeight - chatFlick.height))
    }

    function ask() {
        if (closing || busy) return
        const text = input.text.trim()
        if (!text && !images.length) return

        const attached = images.slice()
        if (text && asked[asked.length - 1] !== text) asked = asked.concat([text])
        askedIdx = -1

        history = history.concat([{ role: "user", text: text || "What is this?", images: attached }])
        activeAnswer = ""
        activeModelLabel = modelLabel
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
        if (picking) pickIdx = Math.max(0, models.findIndex(m => m.id === model))
    }

    function toggleTier() {
        setTier(tier === "fast" ? "smart" : "fast")
    }

    function openPicker() {
        if (picking) { picking = false; return }
        if (!models.length) { notify("No models reported by agy"); return }
        pickIdx = Math.max(0, models.findIndex(m => m.id === model))
        picking = true
    }

    function pick(idx) {
        const m = models[idx]
        picking = false
        if (!m) return
        const next = Object.assign({}, tierModel)
        next[tier] = m.id
        tierModel = next
        saveSetting(tier, m.id)
        notify((tier === "smart" ? "Smart · " : "Fast · ") + m.label)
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

    // --- Backend -----------------------------------------------------------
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
        onExited: if (root.busy) root.finishTurn(root.activeAnswer, "")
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

    Timer { id: flashTimer; interval: 1400; onTriggered: root.flash = "" }

    // --- Small pieces ------------------------------------------------------
    component Meta: Text {
        color: root.cMuted
        font.family: root.mono
        font.pixelSize: 10
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
    }

    // An uppercase mono word that acts as a button ("COPY")
    component MetaLink: Text {
        id: link
        signal clicked()
        color: linkMa.containsMouse ? "#ffffff" : root.cSubtle
        font.family: root.mono
        font.pixelSize: 10
        font.letterSpacing: 1.2
        font.capitalization: Font.AllUppercase
        MouseArea {
            id: linkMa
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }

    // A leaning image thumbnail (attachments)
    component Thumb: Item {
        id: thumb
        required property string path
        property bool removable: false
        signal removed()
        readonly property int coreW: 52
        readonly property real slant: height * root.lean
        width: coreW + slant
        height: 32

        Item {
            width: thumb.coreW
            height: thumb.height
            clip: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -root.lean, 0, thumb.slant,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
            }
            Item {
                width: thumb.width
                height: thumb.height
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, root.lean, 0, -thumb.slant,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                }
                Image {
                    anchors.fill: parent
                    source: "file://" + thumb.path
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 128
                    asynchronous: true
                }
            }
        }

        SlantFrame { skew: root.lean;
            fill: "transparent"
            stroke: thumbMa.containsMouse ? "#fafafa" : "#44ffffff"
        }

        MouseArea {
            id: thumbMa
            anchors.fill: parent
            hoverEnabled: thumb.removable
            enabled: thumb.removable
            cursorShape: Qt.PointingHandCursor
            onClicked: thumb.removed()
        }
    }

    component BlockView: Item {
        id: blk
        required property var blockData

        implicitHeight: blockData.code ? codeBox.height : proseEdit.implicitHeight
        height: implicitHeight

        TextEdit {
            id: proseEdit
            visible: !blk.blockData.code
            width: parent.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.MarkdownText
            text: blk.blockData.code ? "" : blk.blockData.text
            color: root.cFg
            selectionColor: "#fafafa"
            selectedTextColor: "#09090b"
            font.family: root.sans
            font.pixelSize: 14
            wrapMode: TextEdit.Wrap
        }

        Rectangle {
            id: codeBox
            visible: blk.blockData.code
            width: parent.width
            height: visible ? codeEdit.implicitHeight + 50 : 0
            color: "#b0000000"
            border.width: 1
            border.color: root.cLine

            Meta {
                x: 14
                y: 11
                text: blk.blockData.lang || "code"
                color: root.cSubtle
            }

            MetaLink {
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 11
                text: "Copy"
                onClicked: root.copyText(blk.blockData.text, "Code copied")
            }

            TextEdit {
                id: codeEdit
                x: 14
                y: 34
                width: parent.width - 28
                readOnly: true
                selectByMouse: true
                text: blk.blockData.code ? blk.blockData.text : ""
                color: root.cFg
                selectionColor: "#fafafa"
                selectedTextColor: "#09090b"
                font.family: root.mono
                font.pixelSize: 13
                wrapMode: TextEdit.WrapAnywhere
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

        readonly property real alpha: root.openProgress
        readonly property int blockW: Math.min(width - 160, 860)
        readonly property int edge: Math.max(44, Math.round(height * 0.07))
        readonly property real slideIn: (1.0 - alpha) * 18

        // Scrim
        Rectangle {
            anchors.fill: parent
            color: "#9a050508"
            opacity: win.alpha
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        // ── Prompt bar ────────────────────────────────────────────────────
        Item {
            id: promptBar

            // Before the first question: centred like a launcher. In a
            // conversation: at the bottom, under the answers, like any chat.
            readonly property real restY: root.hasConversation
                                          ? win.height - win.edge - height
                                          : Math.round(win.height * 0.30)
            readonly property real slant: height * root.lean
            property real animY: restY
            Behavior on animY { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

            width: win.blockW
            height: Math.max(58, Math.min(170, Math.ceil(input.contentHeight) + 30))
            x: Math.round((win.width - width) / 2)
            y: animY - win.slideIn
            opacity: win.alpha
            z: 20
            transform: Scale {
                origin.x: promptBar.width * 0.5
                origin.y: promptBar.height * 0.5
                yScale: 0.88 + 0.12 * win.alpha
            }

            SlantFrame { skew: root.lean;
                fill: "#f00a0a0f"
                stroke: root.busy ? root.cRed : "#9cffffff"
                strokeWidth: 1.4
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: input.forceActiveFocus()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: promptBar.slant + 18
                anchors.rightMargin: promptBar.slant + 10
                spacing: 12

                // Leading mark: red while working
                SlantMarker { skew: root.lean;
                    id: leadMark
                    Layout.alignment: Qt.AlignVCenter
                    width: 7
                    height: 14
                    color: root.busy ? root.cRed : "#fafafa"

                    SequentialAnimation on opacity {
                        running: root.busy
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) leadMark.opacity = 1
                        NumberAnimation { to: 0.25; duration: 420; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 420; easing.type: Easing.InOutSine }
                    }
                }

                Repeater {
                    model: root.images
                    delegate: Thumb {
                        required property string modelData
                        required property int index
                        Layout.alignment: Qt.AlignVCenter
                        path: modelData
                        removable: true
                        onRemoved: root.removeImage(index)
                    }
                }

                Flickable {
                    id: inputFlick
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredHeight: Math.min(140, Math.max(28, Math.ceil(input.contentHeight)))
                    contentWidth: width
                    contentHeight: input.contentHeight
                    clip: true
                    interactive: false

                    TextEdit {
                        id: input
                        width: inputFlick.width
                        topPadding: 4
                        bottomPadding: 4
                        focus: true
                        color: root.cFg
                        font.family: root.sans
                        font.pixelSize: 17
                        wrapMode: TextEdit.Wrap
                        selectionColor: "#fafafa"
                        selectedTextColor: "#09090b"
                        Component.onCompleted: forceActiveFocus()

                        onCursorRectangleChanged: {
                            const r = cursorRectangle
                            if (r.y < inputFlick.contentY) inputFlick.contentY = r.y
                            else if (r.y + r.height > inputFlick.contentY + inputFlick.height)
                                inputFlick.contentY = r.y + r.height - inputFlick.height
                        }

                        Text {
                            y: input.topPadding
                            visible: !input.text
                            text: root.hasConversation ? "Follow up" : "Ask"
                            color: root.cSubtle
                            font: input.font
                        }

                        Keys.onPressed: event => root.handleKey(event)
                    }
                }

                // Busy step / current tier, right-aligned
                Meta {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: 220
                    elide: Text.ElideRight
                    text: root.busy ? (root.step || "Working") : (root.tier + " · " + root.modelLabel)
                    color: root.busy ? "#e4e4ea" : root.cSubtle
                }

                SlantButton { skew: root.lean;
                    Layout.alignment: Qt.AlignVCenter
                    readonly property bool canSend: input.text.trim().length > 0 || root.images.length > 0
                    text: root.busy ? "Stop" : "Ask"
                    active: !root.busy && canSend
                    danger: root.busy
                    enabled: root.busy || canSend
                    fontFamily: root.sans
                    onClicked: root.busy ? root.stop() : root.ask()
                }
            }
        }

        // Hairline under the prompt: sweeps while the model works
        SweepLine {
            x: promptBar.x + 14
            y: promptBar.y + promptBar.height + 7
            width: promptBar.width - promptBar.slant - 28
            visible: root.busy
            running: root.busy
            color: root.cRed
            trackColor: "transparent"
            segment: 42
            opacity: win.alpha
        }

        // ── Conversation / model plate ────────────────────────────────────
        Item {
            id: plate

            // In a conversation the plate fills the space between the tool bar
            // (top) and the prompt (bottom); before that it only opens under
            // the prompt for the model picker.
            x: root.hasConversation ? promptBar.x + promptBar.slant : promptBar.x
            y: root.hasConversation ? toolBar.y + toolBar.height + 16
                                    : promptBar.y + promptBar.height + 16
            width: promptBar.width - promptBar.slant
            height: root.hasConversation ? Math.max(0, promptBar.y - 16 - y)
                                         : (root.picking ? pickerCol.implicitHeight + 28 : 0)
            visible: height > 1
            opacity: win.alpha
            clip: true

            ChamferFrame { cut: 22 * root.lean / root.skew; fill: "#fa08080c" }

            // Model picker
            Column {
                id: pickerCol
                visible: root.picking
                x: 22
                y: 16
                width: parent.width - 44
                spacing: 6

                Meta {
                    text: "Model for " + root.tier
                    bottomPadding: 6
                }

                Repeater {
                    model: root.models
                    delegate: Item {
                        id: pickRow
                        required property var modelData
                        required property int index
                        readonly property bool isSel: index === root.pickIdx
                        readonly property bool isSet: modelData.id === root.model
                        width: pickerCol.width
                        height: 34

                        SlantFrame { skew: root.lean;
                            fill: pickRow.isSel ? "#1fffffff" : "transparent"
                            stroke: pickRow.isSel ? "#b0ffffff" : "transparent"
                        }

                        SlantMarker { skew: root.lean;
                            visible: pickRow.isSet
                            x: 18
                            anchors.verticalCenter: parent.verticalCenter
                            color: root.cRed
                        }

                        Text {
                            x: 36
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 36 - pickId.implicitWidth - 36
                            text: pickRow.modelData.label
                            color: pickRow.isSel || pickRow.isSet ? "#ffffff" : root.cSoft
                            font.family: root.sans
                            font.pixelSize: 14
                            font.weight: pickRow.isSel || pickRow.isSet ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                        }

                        Meta {
                            id: pickId
                            anchors.right: parent.right
                            anchors.rightMargin: 22
                            anchors.verticalCenter: parent.verticalCenter
                            text: pickRow.modelData.id
                            font.capitalization: Font.MixedCase
                            color: root.cSubtle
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
            }

            // Conversation
            Item {
                visible: !root.picking && root.hasConversation
                anchors.fill: parent

                Flickable {
                    id: chatFlick
                    anchors.fill: parent
                    anchors.topMargin: 22
                    anchors.bottomMargin: 22
                    anchors.leftMargin: 26
                    anchors.rightMargin: 26
                    contentWidth: width
                    contentHeight: chatCol.implicitHeight
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds

                    function follow() {
                        if (root.busy && root.pinToBottom) chatScroller.jumpTo(Math.max(0, contentHeight - height))
                    }
                    onContentHeightChanged: follow()
                    onHeightChanged: follow()
                    onContentYChanged: {
                        if (!root.busy) return
                        const maxY = Math.max(0, contentHeight - height)
                        if (chatScroller.scrolling && contentY < maxY - 24) root.pinToBottom = false
                        else if (contentY >= maxY - 8) root.pinToBottom = true
                    }

                    Column {
                        id: chatCol
                        width: chatFlick.width
                        spacing: 22

                        Repeater {
                            model: root.history

                            delegate: Item {
                                id: turn
                                required property var modelData
                                required property int index
                                readonly property bool isUser: modelData.role === "user"
                                width: chatCol.width
                                height: isUser ? userCol.implicitHeight : answerCol.implicitHeight

                                // Prompt: muted, behind a leaning mark
                                Column {
                                    id: userCol
                                    visible: turn.isUser
                                    width: parent.width
                                    spacing: 8

                                    Item {
                                        // hairline between exchanges
                                        visible: turn.index > 0
                                        width: parent.width
                                        height: 9
                                        Rectangle { width: parent.width; height: 1; color: root.cLine }
                                    }

                                    Row {
                                        visible: Boolean(turn.modelData.images && turn.modelData.images.length)
                                        leftPadding: 20
                                        spacing: 8
                                        Repeater {
                                            model: turn.modelData.images || []
                                            delegate: Thumb {
                                                required property string modelData
                                                path: modelData
                                            }
                                        }
                                    }

                                    Item {
                                        width: parent.width
                                        height: promptTxt.implicitHeight

                                        SlantMarker { skew: root.lean; x: 1; y: 5; color: root.cRed }

                                        TextEdit {
                                            id: promptTxt
                                            x: 20
                                            width: parent.width - 20
                                            readOnly: true
                                            selectByMouse: true
                                            text: turn.modelData.text || ""
                                            color: "#ffffff"
                                            selectionColor: "#fafafa"
                                            selectedTextColor: "#09090b"
                                            font.family: root.sans
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                            wrapMode: TextEdit.Wrap
                                        }
                                    }
                                }

                                // Answer
                                Column {
                                    id: answerCol
                                    visible: !turn.isUser
                                    width: parent.width
                                    spacing: 12

                                    Item {
                                        width: parent.width
                                        height: 14
                                        Meta {
                                            text: turn.modelData.model || "Answer"
                                            color: root.cSubtle
                                        }
                                        MetaLink {
                                            visible: Boolean(turn.modelData.text)
                                            anchors.right: parent.right
                                            text: "Copy"
                                            onClicked: root.copyText(turn.modelData.text, "Answer copied")
                                        }
                                    }

                                    Repeater {
                                        model: turn.isUser ? [] : root.toBlocks(turn.modelData.text || "")
                                        delegate: BlockView {
                                            required property var modelData
                                            width: answerCol.width
                                            blockData: modelData
                                        }
                                    }

                                    Item {
                                        visible: Boolean(turn.modelData.error)
                                        width: parent.width
                                        height: errTxt.implicitHeight
                                        SlantMarker { skew: root.lean; x: 1; y: 4; color: root.cRed }
                                        Text {
                                            id: errTxt
                                            x: 20
                                            width: parent.width - 20
                                            text: turn.modelData.error || ""
                                            color: "#c8c8d0"
                                            font.family: root.sans
                                            font.pixelSize: 13
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }
                            }
                        }

                        // Streaming answer
                        Column {
                            visible: root.busy
                            width: chatCol.width
                            spacing: 12

                            Item {
                                width: parent.width
                                height: 14
                                Meta {
                                    text: root.activeModelLabel || "Answer"
                                    color: root.cSubtle
                                }
                                Meta {
                                    anchors.right: parent.right
                                    text: root.step || (root.activeAnswer.length ? "Writing" : "Thinking")
                                    color: "#e4e4ea"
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

                // Scroll position, hairline on the right edge
                Rectangle {
                    visible: chatFlick.contentHeight > chatFlick.height + 2
                    x: parent.width - 9
                    y: 22 + (chatFlick.contentY / Math.max(1, chatFlick.contentHeight - chatFlick.height))
                           * Math.max(0, chatFlick.height - height)
                    width: 1
                    height: 18
                    color: "#fafafa"
                }
            }
        }

        // ── Tool bar ──────────────────────────────────────────────────────
        SlantBar { skew: root.lean;
            id: toolBar
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.hasConversation
               ? win.edge - win.slideIn
               : (plate.visible ? plate.y + plate.height : promptBar.y + promptBar.height) + 18 + win.slideIn
            opacity: win.alpha
            Behavior on y { enabled: win.alpha > 0.99; NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }

            SlantButton { skew: root.lean;
                text: "Fast"
                active: root.tier === "fast"
                fontFamily: root.sans
                onClicked: { root.setTier("fast"); input.forceActiveFocus() }
            }
            SlantButton { skew: root.lean;
                text: "Smart"
                active: root.tier === "smart"
                fontFamily: root.sans
                onClicked: { root.setTier("smart"); input.forceActiveFocus() }
            }

            SlantDivider { skew: root.lean;}

            SlantButton { skew: root.lean;
                text: root.modelLabel
                focused: root.picking
                fontFamily: root.sans
                onClicked: { root.openPicker(); input.forceActiveFocus() }
            }

            SlantDivider { skew: root.lean;}

            SlantButton { skew: root.lean;
                text: "Screen"
                fontFamily: root.sans
                onClicked: root.captureRegion()
            }
            SlantButton { skew: root.lean;
                text: "Paste"
                fontFamily: root.sans
                onClicked: { root.pasteClipboard(); input.forceActiveFocus() }
            }
            SlantButton { skew: root.lean;
                text: "Copy"
                enabled: root.latestAnswer.length > 0
                fontFamily: root.sans
                onClicked: { root.copyAnswer(); input.forceActiveFocus() }
            }
            SlantButton { skew: root.lean;
                text: "New"
                enabled: root.hasConversation
                fontFamily: root.sans
                onClicked: root.reset()
            }
        }

        SlantToast { skew: root.lean;
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.hasConversation ? promptBar.y + promptBar.height + 14 : toolBar.y + toolBar.height + 16
            text: root.flash
            fontFamily: root.sans
            opacity: win.alpha
        }
    }

    // --- Keyboard ----------------------------------------------------------
    function handleKey(event) {
        const ctrl = event.modifiers & Qt.ControlModifier
        const k = event.key
        const enter = k === Qt.Key_Return || k === Qt.Key_Enter

        if (picking) {
            if (k === Qt.Key_Up) pickIdx = Math.max(0, pickIdx - 1)
            else if (k === Qt.Key_Down) pickIdx = Math.min(models.length - 1, pickIdx + 1)
            else if (enter) pick(pickIdx)
            else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) toggleTier()
            else if (k === Qt.Key_Escape || (ctrl && k === Qt.Key_M)) picking = false
            else return
            event.accepted = true
            return
        }

        if (enter && !(event.modifiers & Qt.ShiftModifier)) {
            ask()
        } else if (k === Qt.Key_Escape) {
            if (busy) stop()
            else close()
        } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            toggleTier()
        } else if (ctrl && k === Qt.Key_M) {
            openPicker()
        } else if (ctrl && k === Qt.Key_S) {
            captureRegion()
        } else if (ctrl && k === Qt.Key_V) {
            pasteClipboard()
        } else if (ctrl && k === Qt.Key_Y) {
            copyAnswer()
        } else if (ctrl && k === Qt.Key_C && !input.selectedText && !input.text) {
            copyAnswer()
        } else if (ctrl && k === Qt.Key_N) {
            reset()
        } else if (k === Qt.Key_Up && asked.length && (!input.text || (askedIdx >= 0 && input.text === asked[askedIdx]))) {
            askedIdx = askedIdx < 0 ? asked.length - 1 : Math.max(0, askedIdx - 1)
            input.text = asked[askedIdx]
            input.cursorPosition = input.text.length
        } else if (k === Qt.Key_Down && askedIdx >= 0 && input.text === asked[askedIdx]) {
            if (askedIdx < asked.length - 1) {
                askedIdx++
                input.text = asked[askedIdx]
                input.cursorPosition = input.text.length
            } else {
                askedIdx = -1
                input.text = ""
            }
        } else if (k === Qt.Key_Backspace && !input.text && images.length) {
            images = images.slice(0, -1)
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
