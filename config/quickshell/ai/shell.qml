// sencium: Ask AI
//
// A panel above the bar. It starts as one line to type in and grows
// upwards with the conversation; the rest of the
// screen stays visible. Backed by Google Antigravity's CLI via bin/sencium-ai.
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

    readonly property color cFg: "#f4f4f5"
    readonly property color cSoft: "#b8b8c4"
    readonly property color cMuted: "#8a8a96"
    readonly property color cSubtle: "#5e5e6c"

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
    // A quiet word that acts as a button
    component TextLink: Text {
        id: link
        signal clicked()
        color: linkMa.containsMouse ? "#ffffff" : root.cMuted
        font.family: root.sans
        font.pixelSize: 13
        MouseArea {
            id: linkMa
            anchors.fill: parent
            anchors.margins: -8
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { link.clicked(); input.forceActiveFocus() }
        }
    }

    // An attached image
    component Thumb: Item {
        id: thumb
        required property string path
        property bool removable: false
        signal removed()
        width: 78
        height: 46

        Image {
            anchors.fill: parent
            source: "file://" + thumb.path
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 256
            asynchronous: true
        }

        PlateFill {
            fill: thumbMa.containsMouse ? "#b0000000" : "transparent"
            stroke: thumbMa.containsMouse ? "#fafafa" : "#50ffffff"
        }
        Text {
            visible: thumbMa.containsMouse
            anchors.centerIn: parent
            text: "Remove"
            color: "#ffffff"
            font.family: root.sans
            font.pixelSize: 12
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

    // Read-only text that can be selected
    component Prose: TextEdit {
        readOnly: true
        selectByMouse: true
        color: "#dcdce2"
        selectionColor: "#fafafa"
        selectedTextColor: "#09090b"
        font.family: root.sans
        font.pixelSize: 13
        wrapMode: TextEdit.Wrap
    }

    component BlockView: Item {
        id: blk
        required property var blockData

        implicitHeight: blockData.code ? codeBox.height : proseEdit.implicitHeight
        height: implicitHeight

        Prose {
            id: proseEdit
            visible: !blk.blockData.code
            width: parent.width
            textFormat: TextEdit.MarkdownText
            text: blk.blockData.code ? "" : blk.blockData.text
        }

        Rectangle {
            id: codeBox
            radius: Look.radius(7)
            visible: blk.blockData.code
            width: parent.width
            height: visible ? codeEdit.implicitHeight + 18 : 0
            color: "#18181e"

            HoverHandler { id: codeHover }

            Prose {
                id: codeEdit
                x: 11
                y: 9
                width: parent.width - 32
                textFormat: TextEdit.PlainText
                text: blk.blockData.code ? blk.blockData.text : ""
                color: root.cFg
                font.family: root.mono
                font.pixelSize: 13
                wrapMode: TextEdit.WrapAnywhere
            }

            Rectangle {
                visible: codeHover.hovered
                radius: Look.radius(7)
                anchors.right: parent.right
                width: codeCopy.implicitWidth + 32
                height: Math.min(40, parent.height)
                color: parent.color
                TextLink {
                    id: codeCopy
                    anchors.centerIn: parent
                    text: "Copy"
                    onClicked: root.copyText(blk.blockData.text, "Code copied")
                }
            }
        }
    }

    // --- Window ------------------------------------------------------------
    // The panel sits above the bar and grows upwards, as far as the
    // conversation (or the model list) needs. The rest of the screen is left
    // alone, so you can read what you are asking about.
    PanelWindow {
        id: win
        visible: !root.capturing
        anchors { top: true; bottom: true; left: true; right: true }
        // Ends at the bar, whichever one is in use
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        readonly property int pad: 16
        // Panel width
        readonly property real topW: Math.min(660, width * 0.5)
        readonly property real textW: topW - pad * 2

        readonly property real panelX: Math.round((width - topW) / 2)
        readonly property real textX: panelX + pad

        readonly property real bodyMax: height * 0.8 - composer.tall
        readonly property real bodyWanted: root.picking ? root.models.length * pickList.rowH + 16
                                         : root.hasConversation ? chatCol.implicitHeight : 0
        property real body: Math.min(bodyMax, bodyWanted)
        Behavior on body { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        readonly property real panelBottom: composer.tall + body

        MouseArea { anchors.fill: parent; onClicked: root.close() }

        Item {
            id: panel
            width: win.width
            height: win.height
            y: Math.round(win.height - win.panelBottom - 8 + (1.0 - root.openProgress) * 12)
            opacity: root.openProgress

            Popup {
                x: win.panelX
                width: win.topW
                height: win.panelBottom
            }
            MouseArea {
                x: win.panelX
                width: win.topW
                height: win.panelBottom
                onClicked: input.forceActiveFocus()
            }
            Rectangle {
                x: win.panelX
                y: composer.topY
                width: win.topW
                height: 1
                visible: win.body > 1
                color: "#2a2a2e"
            }

            // On the lower edge: a light running along it while the model works
            Rectangle {
                id: glint
                property real run: 0
                visible: root.busy
                x: win.panelX + 16 + run * (win.topW - 32 - width)
                y: win.panelBottom - 2
                width: 130
                height: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#00ffffff" }
                    GradientStop { position: 0.5; color: "#ffffff" }
                    GradientStop { position: 1; color: "#00ffffff" }
                }
                NumberAnimation on run {
                    running: root.busy
                    from: 0; to: 1
                    duration: 1300
                    loops: Animation.Infinite
                    easing.type: Easing.InOutSine
                }
            }
            // The scroll position of a long conversation
            Rectangle {
                readonly property real range: chatFlick.contentHeight - chatFlick.height
                visible: chat.visible && range > 2
                x: win.panelX + win.topW - 8
                width: 3
                height: 44
                radius: 1.5
                y: 8 + (composer.topY - height - 16) * Math.max(0, Math.min(1, chatFlick.contentY / Math.max(1, range)))
                color: "#5c5c62"
            }

            // ── Conversation ──────────────────────────────────────────────
            Item {
                id: chat
                visible: root.hasConversation && !root.picking
                width: win.width
                height: composer.topY

                Flickable {
                    id: chatFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: chatCol.implicitHeight
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds

                    function follow() {
                        if (root.pinToBottom) chatScroller.jumpTo(Math.max(0, contentHeight - height))
                    }
                    onContentHeightChanged: follow()
                    onHeightChanged: follow()
                    onContentYChanged: {
                        const maxY = Math.max(0, contentHeight - height)
                        if (chatScroller.scrolling && contentY < maxY - 24) root.pinToBottom = false
                        else if (contentY >= maxY - 8) root.pinToBottom = true
                    }

                    Column {
                        id: chatCol
                        width: chatFlick.width
                        topPadding: 14
                        bottomPadding: 14
                        spacing: 9


                        Repeater {
                            model: root.history

                            delegate: Column {
                                id: turn
                                required property var modelData
                                required property int index
                                readonly property bool isUser: modelData.role === "user"
                                width: chatCol.width
                                topPadding: isUser && index > 0 ? 14 : 0
                                spacing: 8

                                Row {
                                    visible: Boolean(turn.modelData.images && turn.modelData.images.length)
                                    x: win.textX
                                    spacing: 6
                                    Repeater {
                                        model: turn.modelData.images || []
                                        delegate: Thumb {
                                            required property string modelData
                                            path: modelData
                                        }
                                    }
                                }

                                Prose {
                                    visible: turn.isUser
                                    x: win.textX
                                    width: win.textW
                                    textFormat: TextEdit.PlainText
                                    text: turn.isUser ? turn.modelData.text : ""
                                    color: "#ffffff"
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                Repeater {
                                    model: turn.isUser ? [] : root.toBlocks(turn.modelData.text || "")
                                    delegate: BlockView {
                                        required property var modelData
                                        x: win.textX
                                        width: win.textW
                                        blockData: modelData
                                    }
                                }

                                Text {
                                    visible: Boolean(turn.modelData.error)
                                    x: win.textX
                                    width: win.textW
                                    text: turn.modelData.error || ""
                                    textFormat: Text.PlainText
                                    color: root.cMuted
                                    font.family: root.sans
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                TextLink {
                                    visible: !turn.isUser && Boolean(turn.modelData.text)
                                    x: win.textX
                                    text: "Copy"
                                    onClicked: root.copyText(turn.modelData.text, "Answer copied")
                                }
                            }
                        }

                        // Streaming answer
                        Column {
                            id: live
                            visible: root.busy
                            width: chatCol.width
                            spacing: 8

                            Repeater {
                                model: root.activeAnswer.length > 0 ? root.activeBlocks : []
                                delegate: BlockView {
                                    required property var modelData
                                    x: win.textX
                                    width: win.textW
                                    blockData: modelData
                                }
                            }

                            Text {
                                visible: root.step.length > 0 || root.activeAnswer.length === 0
                                x: win.textX
                                width: win.textW
                                text: root.step || "Thinking"
                                textFormat: Text.PlainText
                                color: root.cMuted
                                font.family: root.sans
                                font.pixelSize: 13
                                elide: Text.ElideRight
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
            }

            // ── Models, in place of the conversation ──────────────────────
            ListView {
                id: pickList
                readonly property int rowH: 28
                visible: root.picking
                y: 8
                width: win.width
                height: Math.max(0, composer.topY - 8 - y)
                clip: true
                model: root.models
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: root.pickIdx
                highlightFollowsCurrentItem: false
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                onVisibleChanged: if (visible) positionViewAtIndex(currentIndex, ListView.Contain)

                delegate: Item {
                    id: pickRow
                    required property var modelData
                    required property int index
                    readonly property bool isSet: modelData.id === root.model
                    readonly property bool lit: index === root.pickIdx
                    width: pickList.width
                    height: pickList.rowH

                    // ListView owns the row's x, so the offset is in here
                    Item {
                        x: win.textX - 8
                        width: win.textW + 16
                        height: parent.height

                        PlateFill {
                            visible: pickRow.isSet || pickRow.lit
                            fill: pickRow.isSet ? "#fafafa" : "#1cffffff"
                            stroke: "transparent"
                        }
                        Text {
                            x: 8
                            width: parent.width - 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: pickRow.modelData.label
                            color: pickRow.isSet ? "#09090b" : pickRow.lit ? "#ffffff" : root.cSoft
                            font.family: root.sans
                            font.pixelSize: 13
                            font.weight: pickRow.isSet ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: root.pickIdx = pickRow.index
                            onClicked: root.pick(pickRow.index)
                        }
                    }
                }
            }

            // ── Composer: attachments, the question, one row of controls ──
            Item {
                id: composer
                // Height from the line above the input to the panel's lower edge
                readonly property real tall: Math.round(10 + tools.height + 10 + inputFlick.height + 13 + (root.images.length ? 9 + 46 : 0))
                readonly property real toolsY: win.panelBottom - 10 - tools.height
                readonly property real inputY: toolsY - 10 - inputFlick.height
                readonly property real thumbsY: inputY - 9 - 46
                readonly property real topY: win.panelBottom - tall
                anchors.fill: parent

                Row {
                    x: win.textX
                    y: composer.thumbsY
                    spacing: 6
                    Repeater {
                        model: root.images
                        delegate: Thumb {
                            required property string modelData
                            required property int index
                            path: modelData
                            removable: true
                            onRemoved: root.removeImage(index)
                        }
                    }
                }

                Flickable {
                    id: inputFlick
                    x: win.textX
                    y: composer.inputY
                    width: win.textW
                    height: Math.min(170, Math.max(20, Math.ceil(input.contentHeight)))
                    contentWidth: width
                    contentHeight: input.contentHeight
                    clip: true
                    interactive: false

                    TextEdit {
                        id: input
                        // Not bound to the flickable: its x depends on the
                        // text height, which would loop
                        width: win.topW - win.pad * 2
                        focus: true
                        textFormat: TextEdit.PlainText
                        color: "#ffffff"
                        font.family: root.sans
                        font.pixelSize: 14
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
                            visible: !input.text
                            text: root.hasConversation ? "Follow up" : "Ask anything"
                            color: root.cSubtle
                            font: input.font
                        }

                        Keys.onPressed: event => root.handleKey(event)
                    }
                }

                Row {
                    id: tools
                    x: win.textX - 8
                    y: composer.toolsY
                    height: 24
                    spacing: 2

                    TextButton {
                        text: "Fast"
                        active: root.tier === "fast"
                        fontFamily: root.sans
                        onClicked: { root.setTier("fast"); input.forceActiveFocus() }
                    }
                    TextButton {
                        text: "Smart"
                        active: root.tier === "smart"
                        fontFamily: root.sans
                        onClicked: { root.setTier("smart"); input.forceActiveFocus() }
                    }
                    Item { width: 8; height: 1 }
                    // The model behind the tier; short confirmations take its place
                    TextLink {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.flash || root.modelLabel
                        color: root.flash || root.picking ? "#ffffff" : root.cMuted
                        onClicked: root.openPicker()
                    }
                }

                Row {
                    x: win.panelX + win.topW - win.pad + 8 - width
                    y: composer.toolsY
                    spacing: 2

                    TextButton {
                        visible: root.hasConversation && !root.busy
                        text: "New"
                        fontFamily: root.sans
                        onClicked: root.reset()
                    }
                    TextButton {
                        visible: !root.busy
                        text: "Select area"
                        fontFamily: root.sans
                        onClicked: root.captureRegion()
                    }
                    TextButton {
                        visible: root.busy
                        text: "Stop"
                        fontFamily: root.sans
                        onClicked: root.stop()
                    }
                }
            }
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
