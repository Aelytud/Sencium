// Sencium Noir — SDDM Qt6 Theme (1:1 Mirror of KDE Lock Screen)
//
//  * Minimal architectural OLED glass matching Sencium's system palette
//    (BlackGlass / SenciumGlass: sharp radius 6, Geist typography, zero bloat).
//  * Uniform-weight Clock over crisp wallpaper (image or video + instant poster).
//  * Wakes cleanly on Enter, Space, any character key, click, or mouse move.
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import SddmComponents

Item {
    id: root

    width: Screen.width
    height: Screen.height

    TextConstants { id: textConstants }

    // --- Config & System Palette (BlackGlass.colors / ai/shell.qml) --------
    readonly property string bgFile: (config && config.background) ? String(config.background) : "smoky.jpg"
    readonly property bool bgIsVideo: /\.(mp4|webm|mkv|mov)$/i.test(bgFile)
    readonly property bool startLocked: (config && config.startOnLockScreen !== undefined)
                                        ? (String(config.startOnLockScreen) !== "false")
                                        : true

    readonly property var fontList: Qt.fontFamilies()
    readonly property string fontSans: fontList.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (fontList.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: fontList.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (fontList.indexOf("Noto Sans Mono") >= 0 ? "Noto Sans Mono" : "Monospace")

    readonly property color cSurface: "#d80e0e12"
    readonly property color cBorder: "#24ffffff"
    readonly property color cBorderFocus: "#52ffffff"
    readonly property color cFg: "#f5f5f8"
    readonly property color cMuted: "#a2a4ac"
    readonly property color cDim: "#626273"
    readonly property color cDanger: "#e14b5a"
    readonly property color cWarn: "#f69c37"

    // --- State (1:1 with LockScreenUi.qml) ---------------------------------
    property bool uiVisible: !startLocked
    property bool justWoke: false
    property bool authenticating: false
    property bool sessionMenuOpen: false
    property bool capsLockOn: keyboard ? keyboard.capsLock : false
    property string statusText: ""
    property string pamMessage: ""
    property bool statusError: false
    property bool videoFailed: false

    property string hourStr: Qt.formatTime(new Date(), "hh")
    property string minStr: Qt.formatTime(new Date(), "mm")
    property string dateStr: Qt.formatDate(new Date(), "dddd  ·  dd. MMMM").toUpperCase()

    // --- SDDM Models (named roles via Instantiator) ------------------------
    Instantiator {
        id: userInst
        model: userModel
        delegate: QtObject {
            required property int index
            required property var name
            required property var realName
        }
    }

    Instantiator {
        id: sessionInst
        model: sessionModel
        delegate: QtObject {
            required property int index
            required property var name
            required property var file
        }
    }

    readonly property int userCount: userInst.count
    readonly property int sessionCount: sessionInst.count

    property int userIdx: {
        const last = (userModel && userModel.lastIndex !== undefined) ? userModel.lastIndex : 0
        if (userCount <= 0) return 0
        return (last >= 0 && last < userCount) ? last : 0
    }
    property int sessionIdx: {
        const last = (sessionModel && sessionModel.lastIndex !== undefined) ? sessionModel.lastIndex : 0
        if (sessionCount <= 0) return 0
        return (last >= 0 && last < sessionCount) ? last : 0
    }

    readonly property var curUserObj: userCount > 0 ? userInst.objectAt(Math.max(0, Math.min(userIdx, userCount - 1))) : null
    readonly property var curSessionObj: sessionCount > 0 ? sessionInst.objectAt(Math.max(0, Math.min(sessionIdx, sessionCount - 1))) : null

    readonly property string curUserName: curUserObj ? String(curUserObj.name || "") : (manualUser.text || (userModel && userModel.lastUser ? String(userModel.lastUser) : ""))
    readonly property string curRealName: curUserObj ? String(curUserObj.realName || "") : ""
    readonly property string curDisplayName: curRealName.length > 0 ? curRealName : (curUserName || "User")
    readonly property string curSessionName: curSessionObj && curSessionObj.name ? String(curSessionObj.name) : "Plasma"

    function focusTarget() {
        if (root.Window.window) root.Window.window.requestActivate()
        if (!root.uiVisible) {
            idleKeyCatcher.forceActiveFocus()
            return
        }
        if (root.authenticating) {
            focusParking.forceActiveFocus()
            return
        }
        if (root.userCount === 0 && manualUser.text.trim().length === 0) {
            manualUser.forceActiveFocus()
        } else {
            pwInput.forceActiveFocus()
            pwInput.cursorPosition = pwInput.text.length
        }
    }

    function wakeUi() {
        if (!uiVisible) {
            justWoke = true
            wakeGuardTimer.restart()
            uiVisible = true
        }
        focusTarget()
        Qt.callLater(focusTarget)
    }

    function wakeWithChar(ch) {
        if (!uiVisible) uiVisible = true
        if (ch && ch.length === 1 && ch.charCodeAt(0) >= 32 && ch.charCodeAt(0) !== 127) {
            pwInput.text += ch
        }
        focusTarget()
        Qt.callLater(focusTarget)
    }

    function selectUser(idx) {
        if (userCount <= 0) return
        userIdx = ((idx % userCount) + userCount) % userCount
        statusText = ""
        pamMessage = ""
        statusError = false
        pwInput.text = ""
        focusTarget()
        Qt.callLater(focusTarget)
    }

    function doLogin() {
        if (authenticating) return
        if (justWoke && pwInput.text.length === 0) return
        const u = curUserName.trim()
        if (!u) {
            statusText = "Username required"
            statusError = true
            shakeAnim.restart()
            focusTarget()
            return
        }
        const pw = pwInput.text
        const sIdx = sessionCount > 0 ? Math.max(0, Math.min(sessionIdx, sessionCount - 1)) : 0
        authenticating = true
        statusText = ""
        pamMessage = ""
        statusError = false
        sessionMenuOpen = false
        focusParking.forceActiveFocus()
        authWatchdog.restart()
        sddm.login(u, pw, sIdx)
    }

    Timer {
        id: wakeGuardTimer
        interval: 220
        repeat: false
        onTriggered: root.justWoke = false
    }

    Timer {
        id: authWatchdog
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                root.authenticating = false
                root.statusError = true
                root.statusText = "Authentication timed out"
                root.uiVisible = true
                pwInput.text = ""
                root.focusTarget()
                Qt.callLater(root.focusTarget)
            }
        }
    }

    Timer {
        interval: 120
        running: true
        repeat: false
        onTriggered: root.focusTarget()
    }
    Timer {
        interval: 450
        running: true
        repeat: false
        onTriggered: {
            if (!idleKeyCatcher.activeFocus && !pwInput.activeFocus && !manualUser.activeFocus) {
                root.focusTarget()
            }
        }
    }

    Connections {
        target: root.Window.window
        function onActiveChanged() {
            if (root.Window.window && root.Window.window.active) {
                root.focusTarget()
            }
        }
    }

    Connections {
        target: sddm
        function onLoginSucceeded() {
            authWatchdog.stop()
            bgPlayer.stop()
            loginStack.opacity = 0
            clockBlock.opacity = 0
            bottomBar.opacity = 0
        }
        function onLoginFailed() {
            authWatchdog.stop()
            root.authenticating = false
            root.statusError = true
            root.statusText = root.pamMessage.length > 0
                ? root.pamMessage
                : ((textConstants && textConstants.loginFailed) ? textConstants.loginFailed : "Incorrect password")
            root.pamMessage = ""
            root.uiVisible = true
            pwInput.text = ""
            shakeAnim.restart()
            root.focusTarget()
            Qt.callLater(root.focusTarget)
        }
        function onInformationMessage(msg) {
            const clean = (msg || "").trim()
            if (!clean) return
            if (root.pamMessage.length === 0) {
                root.pamMessage = clean
            } else if (root.pamMessage.indexOf(clean) === -1) {
                root.pamMessage = root.pamMessage + " " + clean
            }
            root.statusError = false
            root.statusText = root.pamMessage
            root.uiVisible = true
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const now = new Date()
            root.hourStr = Qt.formatTime(now, "hh")
            root.minStr = Qt.formatTime(now, "mm")
            root.dateStr = Qt.formatDate(now, "dddd  ·  dd. MMMM").toUpperCase()
            if (keyboard) root.capsLockOn = keyboard.capsLock
        }
    }

    Component.onCompleted: {
        focusTarget()
        Qt.callLater(focusTarget)
    }

    Item { id: focusParking; focus: false }

    // Dedicated always-visible idle key catcher (Enter / Space / any char wakes cleanly)
    Item {
        id: idleKeyCatcher
        focus: !root.uiVisible
        Keys.onReturnPressed: event => {
            if (!root.uiVisible) {
                root.wakeUi()
                event.accepted = true
            }
        }
        Keys.onEnterPressed: event => {
            if (!root.uiVisible) {
                root.wakeUi()
                event.accepted = true
            }
        }
        Keys.onSpacePressed: event => {
            if (!root.uiVisible) {
                root.wakeUi()
                event.accepted = true
            }
        }
        Keys.onPressed: event => {
            if (!root.uiVisible) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.wakeUi()
                    event.accepted = true
                    return
                }
                if (event.text && event.text.length === 1
                    && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                    root.wakeWithChar(event.text)
                    event.accepted = true
                }
            }
        }
    }

    // === 1. WALLPAPER (VIDEO + INSTANT POSTER FALLBACK) ====================
    Rectangle { anchors.fill: parent; color: "#060608" }

    Image {
        id: bgImage
        anchors.fill: parent
        visible: !root.bgIsVideo || root.videoFailed || bgPlayer.playbackState !== MediaPlayer.PlayingState
        source: root.bgIsVideo ? "backgrounds/poster.jpg" : ("backgrounds/" + root.bgFile)
        fillMode: Image.PreserveAspectCrop
        cache: true
        smooth: true
        asynchronous: false
        onStatusChanged: {
            if (status === Image.Error && source.toString().indexOf("smoky.jpg") < 0) {
                source = "backgrounds/smoky.jpg"
            }
        }
    }

    MediaPlayer {
        id: bgPlayer
        source: (root.bgIsVideo && !root.videoFailed) ? Qt.resolvedUrl("backgrounds/" + root.bgFile) : ""
        loops: MediaPlayer.Infinite
        videoOutput: bgVideoOut
        onErrorOccurred: (error, errorString) => {
            root.videoFailed = true
        }
        Component.onCompleted: if (root.bgIsVideo && !root.videoFailed) play()
        Component.onDestruction: stop()
    }

    VideoOutput {
        id: bgVideoOut
        anchors.fill: parent
        visible: root.bgIsVideo && !root.videoFailed
        fillMode: VideoOutput.PreserveAspectCrop
    }

    // === 2. INTERACTION LAYER ==============================================
    Item {
        id: screenArea
        anchors.fill: parent

        readonly property bool keepAwake: pwInput.text.length > 0 || root.authenticating || root.sessionMenuOpen

        Connections {
            target: root
            function onUiVisibleChanged() {
                if (root.uiVisible) {
                    root.focusTarget()
                    Qt.callLater(root.focusTarget)
                    if (!screenArea.keepAwake) idleTimer.restart()
                } else {
                    idleTimer.stop()
                    root.sessionMenuOpen = false
                    root.statusText = ""
                    root.statusError = false
                    idleKeyCatcher.forceActiveFocus()
                    Qt.callLater(root.focusTarget)
                }
            }
        }

        onKeepAwakeChanged: {
            if (keepAwake) idleTimer.stop()
            else if (root.uiVisible) idleTimer.restart()
        }

        Timer {
            id: idleTimer
            interval: 18000
            onTriggered: {
                if (!screenArea.keepAwake) root.uiVisible = false
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: root.uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
            property bool seenPositionChange: false

            onPressed: {
                if (!root.uiVisible) {
                    root.wakeUi()
                } else {
                    root.sessionMenuOpen = false
                    root.focusTarget()
                }
            }
            onPositionChanged: {
                if (!root.uiVisible && seenPositionChange) {
                    root.wakeUi()
                }
                seenPositionChange = true
            }
        }

        // Clean uniform atmospheric dim
        Rectangle {
            anchors.fill: parent
            color: "#060609"
            opacity: root.uiVisible ? 0.40 : 0.12
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        }

        // === 3. UNIFORM-WEIGHT CLOCK (1:1 WITH LOCK SCREEN) ================
        Column {
            id: clockBlock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * (root.uiVisible ? 0.21 : 0.34))
            scale: root.uiVisible ? 0.86 : 1.0
            transformOrigin: Item.Top
            spacing: 8
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            Item {
                id: clockFace
                anchors.horizontalCenter: parent.horizontalCenter
                width: clockRow.implicitWidth
                height: clockRow.implicitHeight
                readonly property int clockPx: Math.max(84, Math.min(124, Math.round(root.height * 0.115)))

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 2
                    spacing: 4
                    opacity: 0.25
                    Text {
                        text: root.hourStr
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                    Text {
                        text: ":"
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -6
                    }
                    Text {
                        text: root.minStr
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                }

                Row {
                    id: clockRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    Text {
                        text: root.hourStr
                        color: root.cFg
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                    Text {
                        text: ":"
                        color: root.cFg
                        opacity: 0.82
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -6
                    }
                    Text {
                        text: root.minStr
                        color: root.cFg
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dateStr
                color: "#c8f5f5f8"
                opacity: root.uiVisible ? 0.72 : 1.0
                Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                font.family: root.fontSans; font.pixelSize: 12
                font.weight: Font.Medium; font.letterSpacing: 3.2
            }
        }

        // === 4. CLEAN NATIVE SENCIUM PASSWORD INPUT ========================
        Column {
            id: loginStack
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.53) + (root.uiVisible ? 0 : 24)
            width: 240
            spacing: 10
            scale: root.uiVisible ? 1.0 : 0.96
            opacity: root.uiVisible ? 1.0 : 0.0
            visible: root.uiVisible || opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }

            // Clean username label (or sharp minimal switcher when >1 user)
            Text {
                visible: root.userCount === 1
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.curDisplayName
                color: root.cMuted
                font.family: root.fontSans; font.pixelSize: 13
                font.weight: Font.Medium
            }

            Rectangle {
                visible: root.userCount === 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: 240; height: 36; radius: 6
                color: root.cSurface
                border.width: 1
                border.color: manualUser.activeFocus ? root.cBorderFocus : root.cBorder

                Text {
                    visible: manualUser.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.leftMargin: 13
                    text: "Username"
                    color: root.cDim
                    font.family: root.fontSans; font.pixelSize: 13
                }

                TextInput {
                    id: manualUser
                    anchors.fill: parent; anchors.leftMargin: 13; anchors.rightMargin: 13
                    verticalAlignment: Text.AlignVCenter
                    color: root.cFg
                    selectionColor: "#48ffffff"
                    selectedTextColor: "#ffffff"
                    font.family: root.fontSans; font.pixelSize: 13
                    KeyNavigation.tab: pwInput
                    Keys.onReturnPressed: pwInput.forceActiveFocus()
                    Keys.onEnterPressed: pwInput.forceActiveFocus()
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                visible: root.userCount > 1

                Repeater {
                    model: userModel
                    delegate: Rectangle {
                        id: uChip
                        required property int index
                        required property string name
                        readonly property bool active: index === root.userIdx
                        height: 24; width: uLbl.implicitWidth + 16; radius: 4
                        color: active ? "#24ffffff" : (uA.containsMouse ? "#14ffffff" : "transparent")
                        border.width: 1
                        border.color: active ? root.cBorderFocus : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Text {
                            id: uLbl; anchors.centerIn: parent; text: uChip.name
                            color: uChip.active ? root.cFg : root.cMuted
                            font.family: root.fontSans; font.pixelSize: 12
                            font.weight: uChip.active ? Font.Medium : Font.Normal
                        }
                        MouseArea {
                            id: uA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectUser(uChip.index)
                        }
                    }
                }
            }

            // Sharp OLED glass password box (matches quickSearchBar & BlackGlass)
            Item {
                width: 240
                height: 38

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: pwBox; property: "x"; to: -8; duration: 42; easing.type: Easing.OutQuad }
                    NumberAnimation { target: pwBox; property: "x"; to: 6;  duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwBox; property: "x"; to: -4; duration: 44; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwBox; property: "x"; to: 2;  duration: 40; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwBox; property: "x"; to: 0;  duration: 38; easing.type: Easing.OutQuad }
                }

                Rectangle {
                    id: pwBox
                    x: 0; y: 0
                    width: parent.width
                    height: parent.height
                    radius: 6
                    color: root.cSurface
                    border.width: 1
                    border.color: root.statusError
                                  ? root.cDanger
                                  : (pwInput.activeFocus ? root.cBorderFocus : root.cBorder)
                    clip: true
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    // Clean minimal progress line while authenticating
                    Item {
                        visible: root.authenticating
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        height: 2; clip: true
                        Rectangle {
                            width: 72; height: 2
                            color: root.cFg
                            SequentialAnimation on x {
                                running: root.authenticating
                                loops: Animation.Infinite
                                NumberAnimation { from: -76; to: pwBox.width + 8; duration: 820; easing.type: Easing.InOutCubic }
                            }
                        }
                    }

                    Text {
                        visible: pwInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 14
                        text: "Password"
                        color: root.cDim
                        font.family: root.fontSans; font.pixelSize: 13
                    }

                    TextInput {
                        id: pwInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: Text.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: root.cFg
                        selectionColor: "#48ffffff"
                        selectedTextColor: "#ffffff"
                        cursorVisible: root.uiVisible && activeFocus && !root.authenticating
                        font.family: root.fontSans
                        font.pixelSize: 14
                        enabled: !root.authenticating
                        clip: true

                        onTextChanged: {
                            if (root.statusError && text.length > 0) {
                                root.statusError = false
                                root.statusText = ""
                            }
                        }
                        Keys.onEscapePressed: event => {
                            pwInput.text = ""
                            root.sessionMenuOpen = false
                            root.uiVisible = false
                            event.accepted = true
                        }
                        Keys.onReturnPressed: event => {
                            if (root.uiVisible) {
                                root.doLogin()
                                event.accepted = true
                            }
                        }
                        Keys.onEnterPressed: event => {
                            if (root.uiVisible) {
                                root.doLogin()
                                event.accepted = true
                            }
                        }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Tab && root.userCount > 1) {
                                root.selectUser(root.userIdx + 1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Backtab && root.userCount > 1) {
                                root.selectUser(root.userIdx - 1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Left && pwInput.text.length === 0 && root.userCount > 1) {
                                root.selectUser(root.userIdx - 1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Right && pwInput.text.length === 0 && root.userCount > 1) {
                                root.selectUser(root.userIdx + 1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_CapsLock) {
                                if (keyboard) root.capsLockOn = keyboard.capsLock
                            }
                        }
                    }
                }
            }

            // Quiet status / Caps Lock text (no badge bloat)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.statusText.length > 0 || root.capsLockOn
                spacing: 10

                Text {
                    visible: root.capsLockOn
                    text: "CAPS LOCK"
                    color: root.cWarn
                    font.family: root.fontMono; font.pixelSize: 10; font.weight: Font.Medium
                    font.letterSpacing: 1
                }

                Text {
                    visible: root.statusText.length > 0
                    text: root.statusText
                    color: root.statusError ? "#f08c96" : root.cMuted
                    font.family: root.fontSans; font.pixelSize: 12
                }
            }
        }

        // === 5. MINIMAL FLAT BOTTOM ACTIONS ================================
        Item {
            id: bottomBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 32
            anchors.rightMargin: 32
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.uiVisible ? 22 : 12
            height: 24
            opacity: root.uiVisible ? 1.0 : 0.0
            visible: root.uiVisible || opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }

            // Only shown when there are actually multiple sessions or keyboard layouts
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                Text {
                    visible: root.sessionCount > 1
                    text: root.curSessionName + " ▾"
                    color: (root.sessionMenuOpen || sesA.containsMouse) ? root.cFg : root.cMuted
                    font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                    MouseArea {
                        id: sesA; anchors.fill: parent; anchors.margins: -6
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.sessionMenuOpen = !root.sessionMenuOpen
                    }
                }

                Text {
                    visible: keyboard && keyboard.layouts && keyboard.layouts.length > 1
                    text: (keyboard && keyboard.layouts && keyboard.layouts[keyboard.currentLayout])
                          ? String(keyboard.layouts[keyboard.currentLayout].shortName).toUpperCase()
                          : ""
                    color: kbA.containsMouse ? root.cFg : root.cMuted
                    font.family: root.fontMono; font.pixelSize: 11; font.weight: Font.Medium
                    MouseArea {
                        id: kbA; anchors.fill: parent; anchors.margins: -6
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (keyboard && keyboard.layouts && keyboard.layouts.length > 1) {
                                keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                            }
                            root.focusTarget()
                        }
                    }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18

                Repeater {
                    model: [
                        { label: "Sleep",     act: "suspend",  danger: false, enabled: sddm.canSuspend },
                        { label: "Reboot",    act: "reboot",   danger: false, enabled: sddm.canReboot },
                        { label: "Shut Down", act: "poweroff", danger: true,  enabled: sddm.canPowerOff }
                    ]

                    Text {
                        id: pwrTxt
                        required property var modelData
                        visible: Boolean(modelData.enabled)
                        text: modelData.label
                        color: pwrA.containsMouse
                               ? (modelData.danger ? root.cDanger : root.cFg)
                               : "#88f5f5f8"
                        font.family: root.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                        Behavior on color { ColorAnimation { duration: 110 } }

                        MouseArea {
                            id: pwrA; anchors.fill: parent; anchors.margins: -6
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                bgPlayer.stop()
                                if (pwrTxt.modelData.act === "suspend") sddm.suspend()
                                else if (pwrTxt.modelData.act === "reboot") sddm.reboot()
                                else if (pwrTxt.modelData.act === "poweroff") sddm.powerOff()
                            }
                        }
                    }
                }
            }
        }

        // === 6. UPWARD SESSION MENU (ONLY WHEN >1 SESSION) =================
        Rectangle {
            visible: root.uiVisible && root.sessionMenuOpen && root.sessionCount > 1
            anchors.left: bottomBar.left
            anchors.bottom: bottomBar.top
            anchors.bottomMargin: 8
            width: 204
            height: sesListCol.implicitHeight + 10
            radius: 6
            color: "#e60e0e12"
            border.width: 1; border.color: root.cBorder
            z: 50

            Column {
                id: sesListCol
                anchors.fill: parent; anchors.margins: 5; spacing: 2
                Repeater {
                    model: sessionModel
                    delegate: Rectangle {
                        id: sRow
                        required property int index
                        required property string name
                        readonly property bool active: index === root.sessionIdx
                        width: sesListCol.width; height: 30; radius: 4
                        color: active ? "#22ffffff" : (srA.containsMouse ? "#12ffffff" : "transparent")

                        Text {
                            anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            text: sRow.name
                            color: sRow.active ? root.cFg : root.cMuted
                            font.family: root.fontSans; font.pixelSize: 12
                            font.weight: sRow.active ? Font.Medium : Font.Normal
                        }
                        MouseArea {
                            id: srA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.sessionIdx = sRow.index
                                root.sessionMenuOpen = false
                                root.focusTarget()
                                Qt.callLater(root.focusTarget)
                            }
                        }
                    }
                }
            }
        }
    }
}
