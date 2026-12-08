// sencium — Ask AI bar (experimental ASCII edition)
//
// A Spotlight-style bar for quick answers and small tasks. bin/sencium-ai
// runs Google Antigravity's CLI (`agy`) in the background, one turn at a time.
//
// The screen behind it turns into a field of ASCII glyphs (asciifield.frag)
// that speeds up while the AI works and sends a ring out when the answer
// lands. A spinning ASCII donut stands in for "thinking", and streamed text
// resolves out of glyph noise.
//
// Start: sencium-switcher ai   (Copilot key / F23, or ai_shortcut in install.conf)
//
// Keys:  Enter      ask / follow up          Shift+Enter  new line
//        Tab        fast ↔ smart model       Ctrl+M       choose the model for this tier
//        Ctrl+S     attach a screen region   Ctrl+V       paste text or an image
//        Ctrl+Y     copy the answer          Ctrl+N       start over
//        ↑          last question            Esc          stop / close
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
    readonly property string shotDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/sencium-ai"

    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string sans: installedFonts.indexOf("Geist") >= 0 ? "Geist" : "Sans"
    readonly property string mono: installedFonts.indexOf("MesloLGS Nerd Font") >= 0 ? "MesloLGS Nerd Font" : "Monospace"

    property color tBg: "#0b0b0e"
    property color tFg: "#ededf0"
    property bool tLight: false
    readonly property color tLine: tLight ? "#1f000000" : "#1fffffff"
    readonly property color tMuted: tLight ? "#6a6a78" : "#7c7c88"
    readonly property color tRed: "#d71921"

    FileView {
        path: root.themeFile
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.bg) root.tBg = d.bg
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

    property string question: ""            // the question being answered
    property string answer: ""
    property string step: ""                // what agy is doing right now
    property string errorText: ""
    property bool busy: false
    property string conversationId: ""
    property var images: []
    property var asked: []                  // earlier questions, for ↑
    property bool capturing: false
    property bool picking: false
    property int pickIdx: 0
    property string flash: ""               // short confirmation in the footer

    readonly property string dots: ["·  ", "·· ", "···", " ··", "  ·", "   "][Math.floor(clock * 6) % 6]
    readonly property bool expanded: busy || answer.length > 0 || errorText.length > 0 || picking

    // --- Animation drivers ---------------------------------------------------
    property real clock: 0                  // seconds since open
    property real energy: 0                 // eases towards busy ? 1 : 0
    property real pulse: 0                  // answer ring, 0 -> 1
    property real glitch: 0                 // noise burst, 1 -> 0
    property real opened: 0                 // intro, 0 -> 1

    Behavior on energy { NumberAnimation { duration: 900; easing.type: Easing.InOutCubic } }
    NumberAnimation on opened { from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }
    Component.onCompleted: pulseAnim.start()      // the field boots with a ring
    NumberAnimation { id: pulseAnim; target: root; property: "pulse"; from: 0.001; to: 1; duration: 1300; easing.type: Easing.OutCubic }
    NumberAnimation { id: glitchAnim; target: root; property: "glitch"; from: 1; to: 0; duration: 380; easing.type: Easing.OutQuad }

    FrameAnimation {
        running: true
        onTriggered: root.clock += frameTime
    }

    onBusyChanged: energy = busy ? 1 : 0

    function landed(ok) {
        glitchAnim.restart()
        if (ok) pulseAnim.restart()
    }

    // Random glyph noise for decode effects
    readonly property string noise: "!<>-_\\/[]{}=+*^?#%&@$~:;01"
    function noiseChar() { return noise.charAt(Math.floor(Math.random() * noise.length)) }

    // Replace the last `n` characters with noise that thins out towards the
    // front, so streamed text looks like it resolves out of static.
    function scrambleTail(text, n) {
        if (!text) return ""
        const cut = Math.max(0, text.length - n)
        let tail = ""
        for (let i = cut; i < text.length; i++) {
            const c = text.charAt(i)
            const depth = (i - cut) / Math.max(1, n)
            tail += (c === "\n" || c === " " || c === "`" || Math.random() > depth) ? c : noiseChar()
        }
        return text.slice(0, cut) + tail
    }

    // Split an answer into paragraphs and fenced code blocks. An unclosed
    // fence (still streaming) runs to the end.
    function toBlocks(text) {
        const out = []
        const re = /```([\w+-]*)[^\n]*\n?([\s\S]*?)(?:```|$)/g
        let last = 0
        let m
        const prose = chunk => chunk.split(/\n\s*\n/).forEach(par => {
            if (par.trim()) out.push({ code: false, lang: "", text: par.trim() })
        })
        while ((m = re.exec(text)) !== null) {
            if (m.index === re.lastIndex) { re.lastIndex++; continue }
            prose(text.slice(last, m.index))
            out.push({ code: true, lang: m[1] || "", text: m[2].replace(/\n$/, "") })
            last = re.lastIndex
        }
        prose(text.slice(last))
        return out
    }

    readonly property var answerBlocks: toBlocks(busy ? shownAnswer : answer)

    // --- Backend -------------------------------------------------------------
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
        onExited: { root.busy = false; root.step = "" }
    }

    Process { id: saveProc }
    Process { id: copyProc }

    Process {
        id: shotProc
        property string target: ""
        onExited: (code) => {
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

    function save(key, value) {
        saveProc.command = [backend, "save", key, value]
        saveProc.running = true
    }

    function notify(text) {
        flash = text
        flashTimer.restart()
    }

    function ask() {
        const text = input.text.trim()
        if ((!text && !images.length) || busy) return
        question = text || "What is this?"
        answer = ""
        shownAnswer = ""
        errorText = ""
        step = ""
        if (text && asked[asked.length - 1] !== text) asked = asked.concat([text])
        const cmd = [backend, "ask"]
        if (model) cmd.push("--model", model)
        if (conversationId) cmd.push("--conversation", conversationId)
        for (const img of images) cmd.push("--image", img)
        cmd.push(text)
        askProc.command = cmd
        askProc.running = true
        busy = true
        images = []
        input.text = ""
        glitchAnim.restart()
    }

    function handleEvent(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }
        if (ev.type === "init") conversationId = ev.cid || conversationId
        else if (ev.type === "step") step = ev.label
        else if (ev.type === "delta") { step = ""; answer += ev.text }
        else if (ev.type === "done") {
            conversationId = ev.cid || conversationId
            if (ev.text) answer = ev.text
            busy = false
            step = ""
            landed(true)
        } else if (ev.type === "error") {
            errorText = ev.text || "Something went wrong"
            busy = false
            step = ""
            landed(false)
        }
    }

    function stop() {
        askProc.running = false
        busy = false
        step = ""
    }

    function reset() {
        stop()
        question = ""
        answer = ""
        errorText = ""
        conversationId = ""
        images = []
        input.text = ""
        glitchAnim.restart()
    }

    function copyAnswer() {
        if (!answer) return
        copyProc.command = ["wl-copy", "--", answer]
        copyProc.startDetached()
        notify("Copied")
    }

    function toggleTier() {
        tier = tier === "fast" ? "smart" : "fast"
        save("tier", tier)
        glitchAnim.restart()
    }

    function openPicker() {
        if (!models.length) return
        pickIdx = Math.max(0, models.findIndex(m => m.id === model))
        picking = true
        pickList.positionViewAtIndex(pickIdx, ListView.Center)
    }

    function pick(idx) {
        const m = models[idx]
        picking = false
        if (!m) return
        const next = Object.assign({}, tierModel)
        next[tier] = m.id
        tierModel = next
        save(tier, m.id)
    }

    function captureRegion() {
        capturing = true
        shotProc.target = shotDir + "/shot-" + Date.now() + ".png"
        shotProc.command = ["bash", "-c", 'mkdir -p "$(dirname "$1")" && sleep 0.15 && spectacle -b -n -r -o "$1" && test -s "$1"',
                            "--", shotProc.target]
        shotProc.running = true
    }

    function pasteClipboard() {
        pasteProc.target = shotDir + "/paste-" + Date.now() + ".png"
        pasteProc.command = ["bash", "-c",
            'if wl-paste --list-types 2>/dev/null | grep -q "^image/"; then mkdir -p "$(dirname "$1")" && wl-paste --type image/png > "$1" && echo image; else echo text; fi',
            "--", pasteProc.target]
        pasteProc.running = true
    }

    // --- ASCII donut (the classic spinning torus, shaded with .,-~:;=!*#$@) --
    property string donut: ""
    property real donutA: 0
    property real donutB: 0

    function renderDonut() {
        const W = 44, H = 15
        const out = new Array(W * H).fill(" ")
        const zb = new Array(W * H).fill(0)
        const cA = Math.cos(donutA), sA = Math.sin(donutA)
        const cB = Math.cos(donutB), sB = Math.sin(donutB)
        const shade = ".,-~:;=!*#$@"
        for (let j = 0; j < 6.28; j += 0.09) {
            const ct = Math.cos(j), st = Math.sin(j)
            for (let i = 0; i < 6.28; i += 0.03) {
                const sp = Math.sin(i), cp = Math.cos(i)
                const h = ct + 2
                const D = 1 / (sp * h * sA + st * cA + 5)
                const t = sp * h * cA - st * sA
                const x = Math.floor(W / 2 + 24 * D * (cp * h * cB - t * sB))
                const y = Math.floor(H / 2 + 9 * D * (cp * h * sB + t * cB))
                const o = x + W * y
                const L = Math.floor(8 * ((st * sA - sp * ct * cA) * cB - sp * ct * sA - st * cA - cp * ct * sB))
                if (y >= 0 && y < H && x >= 0 && x < W && D > zb[o]) {
                    zb[o] = D
                    out[o] = shade.charAt(Math.max(0, L))
                }
            }
        }
        let s = ""
        for (let r = 0; r < H; r++) s += out.slice(r * W, (r + 1) * W).join("") + "\n"
        donut = s
    }

    Timer {
        interval: 50
        repeat: true
        running: root.busy && !root.answer
        triggeredOnStart: true
        onTriggered: {
            root.donutA += 0.07
            root.donutB += 0.035
            root.renderDonut()
        }
    }

    // Streamed answer with a noisy tail
    property string shownAnswer: ""
    Timer {
        interval: 40
        repeat: true
        running: root.busy && root.answer.length > 0
        triggeredOnStart: true
        onTriggered: root.shownAnswer = root.scrambleTail(root.answer, 28)
    }

    // --- Window ----------------------------------------------------------------
    PanelWindow {
        id: win
        visible: !root.capturing
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            color: root.tBg
            opacity: 0.55 * root.opened
        }

        ShaderEffect {
            anchors.fill: parent
            opacity: root.opened
            property real time: root.clock
            property real energy: root.energy
            property real pulse: root.pulse
            property real glitch: root.glitch
            property size size: Qt.size(width, height)
            property point center: Qt.point(0.5, (bar.y + 32) / Math.max(1, height))
            property color fg: root.tFg
            property color accent: root.tRed
            fragmentShader: Qt.resolvedUrl("asciifield.frag.qsb")
        }

        MouseArea { anchors.fill: parent; onClicked: Qt.quit() }

        // Corner ticks just outside the bar
        Repeater {
            model: 4
            Item {
                id: tick
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                readonly property int len: 12
                x: atRight ? bar.x + bar.width + 5 - len : bar.x - 5
                y: atBottom ? bar.y + bar.height + 5 - len : bar.y - 5
                width: len; height: len
                opacity: root.opened
                Rectangle { width: tick.len; height: 1; y: tick.atBottom ? tick.len - 1 : 0; color: root.busy ? root.tRed : root.tFg }
                Rectangle { width: 1; height: tick.len; x: tick.atRight ? tick.len - 1 : 0; color: root.busy ? root.tRed : root.tFg }
            }
        }

        Rectangle {
            id: bar
            x: Math.round((parent.width - width) / 2)
            y: Math.round(parent.height * 0.3) + (1 - root.opened) * 16
            width: Math.min(parent.width - 80, 780)
            height: column.height
            color: root.tBg
            border.width: 1
            border.color: root.glitch > 0.5 ? root.tRed : root.tLine
            clip: true
            opacity: root.opened
            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

            Column {
                id: column
                width: parent.width

                // Input row
                Item {
                    width: parent.width
                    height: Math.max(64, input.contentHeight + 40)

                    Text {
                        id: prompt
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property string frames: "⣾⣽⣻⢿⡿⣟⣯⣷"
                        text: root.busy ? frames.charAt(Math.floor(root.clock * 12) % frames.length) : "❯"
                        color: root.busy ? root.tRed : root.tFg
                        font.family: root.mono
                        font.pixelSize: 20
                        font.weight: Font.Bold
                    }

                    TextEdit {
                        id: input
                        anchors.left: prompt.right
                        anchors.leftMargin: 16
                        anchors.right: attachments.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        focus: true
                        color: root.tFg
                        font.family: root.mono
                        font.pixelSize: 16
                        wrapMode: TextEdit.Wrap
                        selectionColor: root.tFg
                        selectedTextColor: root.tBg
                        cursorDelegate: Rectangle {
                            width: 8
                            color: root.tRed
                            visible: input.activeFocus
                            opacity: Math.floor(root.clock * 2) % 2 === 0 ? 1 : 0.15
                        }
                        Component.onCompleted: forceActiveFocus()

                        Text {
                            x: 14
                            visible: !input.text
                            text: root.answer || root.busy ? "Follow up" : "Ask anything"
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
                            if (enter && !(event.modifiers & Qt.ShiftModifier)) root.ask()
                            else if (k === Qt.Key_Escape) { if (root.busy) root.stop(); else Qt.quit() }
                            else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) root.toggleTier()
                            else if (ctrl && k === Qt.Key_M) root.openPicker()
                            else if (ctrl && k === Qt.Key_S) root.captureRegion()
                            else if (ctrl && k === Qt.Key_V) root.pasteClipboard()
                            else if (ctrl && k === Qt.Key_Y) root.copyAnswer()
                            else if (ctrl && k === Qt.Key_C && !input.selectedText && !input.text) root.copyAnswer()
                            else if (ctrl && k === Qt.Key_N) root.reset()
                            else if (k === Qt.Key_Up && !input.text && root.asked.length) {
                                input.text = root.asked[root.asked.length - 1]
                                input.cursorPosition = input.text.length
                            } else if (k === Qt.Key_Backspace && !input.text && root.images.length) {
                                root.images = root.images.slice(0, -1)
                            } else if (k === Qt.Key_PageUp) answerFlick.contentY = Math.max(0, answerFlick.contentY - answerFlick.height * 0.8)
                            else if (k === Qt.Key_PageDown) answerFlick.contentY = Math.min(Math.max(0, answerFlick.contentHeight - answerFlick.height), answerFlick.contentY + answerFlick.height * 0.8)
                            else return
                            event.accepted = true
                        }
                    }

                    // Attached images
                    Row {
                        id: attachments
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Repeater {
                            model: root.images
                            delegate: Rectangle {
                                id: thumb
                                required property string modelData
                                width: 44; height: 30
                                color: "transparent"
                                border.width: 1
                                border.color: root.tFg
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    source: "file://" + thumb.modelData
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 88
                                }
                            }
                        }
                    }
                }

                // Answer
                Item {
                    visible: root.expanded
                    width: parent.width
                    height: visible ? answerBox.height : 0

                    Rectangle { width: parent.width; height: 1; color: root.tLine }

                    Item {
                        id: answerBox
                        width: parent.width
                        height: Math.min(answerCol.implicitHeight + 40, Math.round(win.height * 0.5))

                        Flickable {
                            id: answerFlick
                            anchors.fill: parent
                            anchors.margins: 20
                            anchors.leftMargin: 50
                            anchors.rightMargin: 28
                            contentHeight: answerCol.implicitHeight
                            clip: true
                            interactive: false
                            onContentHeightChanged: if (root.busy) contentY = Math.max(0, contentHeight - height)

                            Column {
                                id: answerCol
                                width: answerFlick.width
                                spacing: 12

                                Text {
                                    visible: root.question.length > 0 && !root.picking
                                    width: parent.width
                                    text: "> " + root.question
                                    color: root.tMuted
                                    font.family: root.mono
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                }

                                // Thinking: spinning donut + current step
                                Column {
                                    visible: root.busy && !root.answer && !root.picking
                                    width: parent.width
                                    spacing: 4
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.donut
                                        color: root.tFg
                                        opacity: 0.75
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        lineHeight: 0.9
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: (root.step || "thinking") + "   " + root.dots
                                        color: root.tMuted
                                        font.family: root.mono
                                        font.pixelSize: 11
                                        font.capitalization: Font.AllUppercase
                                        font.letterSpacing: 1
                                    }
                                }

                                // Answer: paragraphs and code blocks; while streaming the
                                // tail resolves out of noise
                                Repeater {
                                    model: root.picking ? [] : root.answerBlocks
                                    delegate: Item {
                                        id: block
                                        required property var modelData
                                        width: answerCol.width
                                        height: modelData.code ? codeBox.height : para.implicitHeight

                                        TextEdit {
                                            id: para
                                            visible: !block.modelData.code
                                            width: parent.width
                                            readOnly: true
                                            selectByMouse: true
                                            textFormat: TextEdit.MarkdownText
                                            text: block.modelData.code ? "" : block.modelData.text
                                            color: root.tFg
                                            selectionColor: root.tFg
                                            selectedTextColor: root.tBg
                                            font.family: root.mono
                                            font.pixelSize: 14
                                            wrapMode: TextEdit.Wrap
                                        }

                                        Rectangle {
                                            id: codeBox
                                            visible: block.modelData.code
                                            width: parent.width
                                            height: code.implicitHeight + 24
                                            color: Qt.rgba(root.tFg.r, root.tFg.g, root.tFg.b, 0.04)
                                            border.width: 1
                                            border.color: root.tLine

                                            Rectangle { width: 2; height: parent.height; color: root.tRed }

                                            TextEdit {
                                                id: code
                                                x: 16
                                                y: 12
                                                width: parent.width - 32
                                                readOnly: true
                                                selectByMouse: true
                                                text: block.modelData.code ? block.modelData.text : ""
                                                color: root.tFg
                                                selectionColor: root.tFg
                                                selectedTextColor: root.tBg
                                                font.family: root.mono
                                                font.pixelSize: 13
                                                wrapMode: TextEdit.WrapAnywhere
                                            }

                                            Text {
                                                visible: block.modelData.lang.length > 0
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: 6
                                                text: block.modelData.lang
                                                color: root.tMuted
                                                font.family: root.mono
                                                font.pixelSize: 9
                                                font.capitalization: Font.AllUppercase
                                                font.letterSpacing: 1
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: root.errorText.length > 0 && !root.picking
                                    width: parent.width
                                    text: "✗ " + root.errorText
                                    color: root.tRed
                                    font.family: root.mono
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                // Model picker
                                ListView {
                                    id: pickList
                                    visible: root.picking
                                    width: parent.width
                                    height: Math.min(root.models.length, 9) * 28
                                    clip: true
                                    model: root.models
                                    delegate: Item {
                                        id: row
                                        required property var modelData
                                        required property int index
                                        readonly property bool sel: index === root.pickIdx
                                        width: ListView.view.width
                                        height: 28
                                        Rectangle {
                                            anchors.fill: parent
                                            visible: row.sel
                                            color: root.tFg
                                        }
                                        Text {
                                            x: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (row.sel ? "▶ " : "  ") + row.modelData.label
                                                  + (row.modelData.id === root.model ? "  ◆" : "")
                                            color: row.sel ? root.tBg : (row.modelData.id === root.model ? root.tFg : root.tMuted)
                                            font.family: root.mono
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

                        SmoothScroller {
                            anchors.fill: answerFlick
                            flickable: answerFlick
                            orientation: Qt.Vertical
                        }
                    }
                }

                // Footer
                Item {
                    width: parent.width
                    height: 34

                    Rectangle { width: parent.width; height: 1; color: root.tLine }

                    Text {
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: "[" + (root.tier === "fast" ? "■□" : "■■") + "] "
                              + (root.tier === "fast" ? "fast" : "smart") + " · " + (root.modelLabel || "default model")
                        color: root.tMuted
                        font.family: root.mono
                        font.pixelSize: 10
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.flash
                              || (root.picking ? "↑↓ choose   ↵ use   esc back"
                                  : root.answer ? "↵ follow up   ⌃y copy   ⌃n new   esc close"
                                  : "⇥ fast/smart   ⌃s screen   ⌃v paste image   esc close")
                        color: root.flash ? root.tRed : root.tMuted
                        font.family: root.mono
                        font.pixelSize: 10
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1
                    }
                }
            }
        }
    }
}
