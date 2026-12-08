// sencium — Ask AI bar
//
// A Spotlight-style bar for quick answers and small tasks. bin/sencium-ai
// runs Google Antigravity's CLI (`agy`) in the background, one turn at a time.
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

    readonly property bool expanded: busy || answer.length > 0 || errorText.length > 0 || picking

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
        onExited: (code) => {
            root.capturing = false
            if (code === 0) root.images = root.images.concat([shotProc.target])
            input.forceActiveFocus()
        }
        property string target: ""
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
        } else if (ev.type === "error") {
            errorText = ev.text || "Something went wrong"
            busy = false
            step = ""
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

    // --- Bar ---------------------------------------------------------------
    PanelWindow {
        visible: !root.capturing
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sencium-ai"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        MouseArea { anchors.fill: parent; onClicked: Qt.quit() }

        Rectangle {
            id: bar
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.24)
            width: Math.min(parent.width - 80, 760)
            height: column.height
            radius: 14
            color: root.tBg
            border.width: 1
            border.color: root.tLine
            clip: true
            MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

            Column {
                id: column
                width: parent.width

                // Input row
                Item {
                    width: parent.width
                    height: Math.max(64, input.contentHeight + 40)

                    Rectangle {
                        id: dot
                        x: 24
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8; height: 8; radius: 4
                        color: root.busy ? root.tRed : root.tFg
                        SequentialAnimation on opacity {
                            running: root.busy
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) dot.opacity = 1
                            NumberAnimation { to: 0.25; duration: 500; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                        }
                    }

                    TextEdit {
                        id: input
                        anchors.left: dot.right
                        anchors.leftMargin: 18
                        anchors.right: attachments.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        focus: true
                        color: root.tFg
                        font.family: root.sans
                        font.pixelSize: 20
                        font.weight: Font.Light
                        wrapMode: TextEdit.Wrap
                        selectionColor: root.tFg
                        selectedTextColor: root.tBg
                        Component.onCompleted: forceActiveFocus()

                        Text {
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
                                required property string modelData
                                width: 44; height: 30
                                radius: 4
                                color: "transparent"
                                border.width: 1
                                border.color: root.tLine
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: "file://" + parent.modelData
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
                        height: Math.min(answerCol.implicitHeight + 40, Math.round(bar.parent.height * 0.55))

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
                                    text: root.question
                                    color: root.tMuted
                                    font.family: root.sans
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                }

                                TextEdit {
                                    visible: root.answer.length > 0 && !root.picking
                                    width: parent.width
                                    readOnly: true
                                    selectByMouse: true
                                    textFormat: TextEdit.MarkdownText
                                    text: root.answer
                                    color: root.tFg
                                    selectionColor: root.tFg
                                    selectedTextColor: root.tBg
                                    font.family: root.sans
                                    font.pixelSize: 15
                                    wrapMode: TextEdit.Wrap
                                }

                                Text {
                                    visible: root.busy && !root.picking
                                    text: root.step || (root.answer ? "" : "Thinking")
                                    color: root.tMuted
                                    font.family: root.mono
                                    font.pixelSize: 12
                                }

                                Text {
                                    visible: root.errorText.length > 0 && !root.picking
                                    width: parent.width
                                    text: root.errorText
                                    color: root.tRed
                                    font.family: root.sans
                                    font.pixelSize: 14
                                    wrapMode: Text.Wrap
                                }

                                // Model picker
                                ListView {
                                    id: pickList
                                    visible: root.picking
                                    width: parent.width
                                    height: Math.min(root.models.length, 9) * 30
                                    clip: true
                                    model: root.models
                                    delegate: Item {
                                        id: row
                                        required property var modelData
                                        required property int index
                                        width: ListView.view.width
                                        height: 30
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6
                                            visible: row.index === root.pickIdx
                                            color: Qt.rgba(root.tFg.r, root.tFg.g, root.tFg.b, 0.08)
                                        }
                                        Text {
                                            x: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: row.modelData.label
                                            color: row.modelData.id === root.model ? root.tFg : root.tMuted
                                            font.family: root.sans
                                            font.pixelSize: 14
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
                        x: 24
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.tier === "fast" ? "Fast" : "Smart") + "  ·  " + (root.modelLabel || "default model")
                        color: root.tMuted
                        font.family: root.mono
                        font.pixelSize: 10
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.flash
                              || (root.picking ? "↑↓ choose   ↵ use   esc back"
                                  : root.answer ? "↵ follow up   ⌃y copy   ⌃n new   esc close"
                                  : "⇥ fast/smart   ⌃s screen   ⌃v paste image   esc close")
                        color: root.flash ? root.tFg : root.tMuted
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
