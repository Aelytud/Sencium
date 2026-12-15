// Sencium — SDDM Qt6 Login Theme (1:1 Mirror of LockScreenUi.qml)
//
// Supports 4 switchable lock/login layouts via theme.conf / theme.conf.user:
//   * silent  — SilentSDDM 1.5.1 inspired (avatar ring, frosted pill + submit button)
//   * winter  — qylock Winter inspired (huge thin clock, wide centered underline input)
//   * noir    — Sencium OLED architectural glass card
//   * split   — Side-by-side clock & frosted login column
//
// Fully scaled via responsive `s` so inputs, typography, and controls remain
// generous and crisp across 1080p, 1440p, 4K, HiDPI, and laptop screens.
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import SddmComponents

Item {
    id: root

    width: Screen.width
    height: Screen.height

    TextConstants { id: textConstants }

    // --- Config & Responsive Scale -----------------------------------------
    readonly property string bgFile: (config && config.background) ? String(config.background) : "smoky.jpg"
    readonly property bool bgIsVideo: /\.(mp4|webm|mkv|mov)$/i.test(bgFile)
    readonly property bool startLocked: (config && config.startOnLockScreen !== undefined)
                                        ? (String(config.startOnLockScreen) !== "false")
                                        : true
    readonly property string rawStyle: (config && config.style) ? String(config.style).trim().toLowerCase() : "silent"
    readonly property string activeStyle: (rawStyle === "winter" || rawStyle === "noir" || rawStyle === "split")
                                          ? rawStyle
                                          : "silent"

    readonly property bool isSilent: activeStyle === "silent"
    readonly property bool isWinter: activeStyle === "winter"
    readonly property bool isNoir:   activeStyle === "noir"
    readonly property bool isSplit:  activeStyle === "split"
    readonly property bool splitActive: isSplit && uiVisible && width >= 1000

    // Generous responsive scale across laptops, 1080p, 1440p, 4K & ultrawide
    readonly property real s: Math.max(0.95, Math.min(2.2, Math.min(width / 1600, height / 1080)))

    readonly property var fontList: Qt.fontFamilies()
    readonly property string fontSans: fontList.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (fontList.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: fontList.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (fontList.indexOf("Noto Sans Mono") >= 0 ? "Noto Sans Mono" : "Monospace")

    readonly property color cSurface: isWinter ? "#5e070a11" : "#cc11131a"
    readonly property color cCardBg: "#d60c0d13"
    readonly property color cBorder: isWinter ? "#28cde4ef" : "#36ffffff"
    readonly property color cBorderFocus: isWinter ? "#cde4ef" : "#88ffffff"
    readonly property color cAccent: isWinter ? "#cde4ef" : "#ffffff"
    readonly property color cFg: "#f7f7fa"
    readonly property color cMuted: isWinter ? "#9eb0bd" : "#b0b2bc"
    readonly property color cDim: isWinter ? "#8fa2b0" : "#808294"
    readonly property color cDanger: "#ef5364"
    readonly property color cWarn: "#f6a542"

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
    property string dateStr: Qt.formatDate(new Date(), "dddd, MMMM dd").toUpperCase()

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
    readonly property string curInitial: {
        const t = curDisplayName.trim()
        return t.length > 0 ? t.charAt(0).toUpperCase() : "U"
    }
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
            loginWrap.opacity = 0
            clockBlock.opacity = 0
            bottomBar.opacity = 0
        }
        function onLoginFailed() {
            authWatchdog.stop()
            root.authenticating = false
            root.statusError = true
            root.statusText = root.pamMessage.length > 0
                ? root.pamMessage
                : (root.isWinter ? "ACCESS DENIED" : ((textConstants && textConstants.loginFailed) ? textConstants.loginFailed : "Incorrect password"))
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
            root.dateStr = Qt.formatDate(now, "dddd, MMMM dd").toUpperCase()
            if (keyboard) root.capsLockOn = keyboard.capsLock
        }
    }

    Component.onCompleted: {
        focusTarget()
        Qt.callLater(focusTarget)
    }

    Item { id: focusParking; focus: false }

    // Catches the first key while the UI is hidden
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

    // --- 1. Wallpaper (Video + Instant Poster Fallback) --------------------
    Rectangle { anchors.fill: parent; color: "#060609" }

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

    // --- 2. Interactive Screen Area ----------------------------------------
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
            interval: 22000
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

        // Atmospheric gradient scrim (bottom-weighted like Winter, rich depth on wake)
        Rectangle {
            anchors.fill: parent
            opacity: root.uiVisible ? (root.isWinter ? 0.85 : 0.92) : (root.isWinter ? 0.50 : 0.45)
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.uiVisible ? "#4406070c" : "#1806070c" }
                GradientStop { position: 0.5; color: root.uiVisible ? "#6606070c" : "#1a06070c" }
                GradientStop { position: 1.0; color: root.uiVisible ? "#b805070c" : "#6605070c" }
            }
        }

        // --- 3. Clock & Date -----------------------------------------------
        Column {
            id: clockBlock
            x: root.splitActive
               ? Math.round(parent.width * 0.10)
               : Math.round((parent.width - width) * 0.5)
            y: {
                if (root.splitActive) return Math.round((parent.height - height) * 0.46)
                if (!root.uiVisible) return Math.round(parent.height * (root.isWinter ? 0.22 : 0.25))
                if (root.isWinter) return Math.round(parent.height * 0.09)
                if (root.isNoir) return Math.round(parent.height * 0.10)
                return Math.round(parent.height * 0.08)
            }
            scale: (root.uiVisible && !root.splitActive) ? (root.isWinter ? 0.88 : 0.72) : 1.0
            transformOrigin: root.splitActive ? Item.Left : Item.Top
            spacing: Math.round((root.isWinter ? 10 : 6) * root.s)

            Behavior on x { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            Item {
                id: clockFace
                anchors.horizontalCenter: root.splitActive ? undefined : parent.horizontalCenter
                width: clockRow.implicitWidth
                height: clockRow.implicitHeight
                readonly property int clockPx: Math.round((root.isWinter ? 184 : (root.isSilent ? 166 : (root.isSplit ? 164 : 148))) * root.s)
                readonly property int clockWeight: root.isWinter ? Font.Light : (root.isSilent ? Font.DemiBold : Font.Medium)
                readonly property real clockTracking: (root.isWinter ? -2 : -4) * root.s

                // Soft shadow for readability on bright wallpapers
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(4 * root.s)
                    spacing: Math.round(4 * root.s)
                    opacity: 0.32
                    Text {
                        text: root.hourStr
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                    Text {
                        text: ":"
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Math.round(-8 * root.s)
                    }
                    Text {
                        text: root.minStr
                        color: "#000000"
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                }

                Row {
                    id: clockRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round(4 * root.s)
                    Text {
                        text: root.hourStr
                        color: root.cFg
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                    Text {
                        text: ":"
                        color: root.cFg
                        opacity: 0.78
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Math.round(-8 * root.s)
                    }
                    Text {
                        text: root.minStr
                        color: root.cFg
                        font.family: root.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                }
            }

            Rectangle {
                visible: root.splitActive
                width: Math.round(64 * root.s)
                height: Math.max(2, Math.round(2 * root.s))
                color: root.cAccent
                opacity: 0.55
            }

            Text {
                anchors.horizontalCenter: root.splitActive ? undefined : parent.horizontalCenter
                text: root.dateStr
                color: root.isWinter ? "#e0eef6" : "#d8f5f5f8"
                opacity: root.uiVisible ? 0.80 : 0.96
                Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                font.family: root.fontSans
                font.pixelSize: Math.round((root.isWinter ? 17 : 18) * root.s)
                font.weight: Font.Medium
                font.letterSpacing: (root.isWinter ? 9.5 : 3.6) * root.s
            }
        }

        // SilentSDDM-style subtle bottom hint when locked/idle
        Text {
            id: idleHint
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(52 * root.s)
            text: "PRESS ANY KEY"
            color: "#d4f5f5f8"
            font.family: root.fontSans
            font.pixelSize: Math.round(13 * root.s)
            font.weight: Font.Medium
            font.letterSpacing: 4.5 * root.s
            visible: !root.uiVisible
            opacity: 0.65

            SequentialAnimation on opacity {
                running: !root.uiVisible
                loops: Animation.Infinite
                NumberAnimation { from: 0.35; to: 0.80; duration: 1600; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.80; to: 0.35; duration: 1600; easing.type: Easing.InOutSine }
            }
        }

        // --- 4. Login Container (SilentSDDM / Winter / Noir / Split) -------
        Item {
            id: loginWrap
            readonly property bool showCardChrome: root.isNoir || root.splitActive
            readonly property int padH: showCardChrome ? Math.round(34 * root.s) : 0
            readonly property int padV: showCardChrome ? Math.round(32 * root.s) : 0
            readonly property int innerW: Math.round((root.isWinter ? 468 : (root.isNoir ? 424 : 454)) * root.s)

            width: innerW + padH * 2
            height: loginStack.implicitHeight + padV * 2

            x: root.splitActive
               ? Math.round(parent.width - width - parent.width * 0.09)
               : Math.round((parent.width - width) * 0.5)
            y: {
                const offset = root.uiVisible ? 0 : Math.round(28 * root.s)
                if (root.splitActive) return Math.round((parent.height - height) * 0.48) + offset
                if (root.isWinter) return Math.round(parent.height * 0.51) + offset
                if (root.isNoir) return Math.round(parent.height * 0.42) + offset
                return Math.round(parent.height * 0.36) + offset
            }

            opacity: root.uiVisible ? 1.0 : 0.0
            scale: root.uiVisible ? 1.0 : 0.96
            visible: root.uiVisible || opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }

            // Frosted card chrome for Noir & Split layouts
            Rectangle {
                anchors.fill: parent
                visible: loginWrap.showCardChrome
                radius: Math.round((root.isSplit ? 18 : 14) * root.s)
                color: root.cCardBg
                border.width: 1
                border.color: "#2cffffff"
            }

            Column {
                id: loginStack
                anchors.centerIn: parent
                width: loginWrap.innerW
                spacing: Math.round((root.isWinter ? 22 : 16) * root.s)

                // Circular Avatar Ring (SilentSDDM / Noir / Split)
                Rectangle {
                    id: avatarBadge
                    visible: !root.isWinter
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property int sz: Math.round((root.isNoir ? 74 : (root.isSplit ? 96 : 114)) * root.s)
                    width: sz
                    height: sz
                    radius: sz * 0.5
                    color: avMA.containsMouse && root.userCount > 1 ? "#34ffffff" : "#22ffffff"
                    border.width: Math.max(1.5, Math.round(2 * root.s))
                    border.color: avMA.containsMouse && root.userCount > 1 ? "#88ffffff" : "#44ffffff"
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    // Subtle inner ring
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Math.round(5 * root.s)
                        radius: width * 0.5
                        color: "#960e1018"
                        border.width: 1
                        border.color: "#1effffff"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.curInitial
                        color: root.cFg
                        font.family: root.fontSans
                        font.pixelSize: Math.round(avatarBadge.sz * 0.40)
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: avMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.userCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (root.userCount > 1) root.selectUser(root.userIdx + 1)
                    }
                }

                // Username block (Winter: USER micro-label + uppercase bold; others: crisp bold name)
                Column {
                    visible: root.userCount >= 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round((root.isWinter ? 4 : 8) * root.s)

                    Text {
                        visible: root.isWinter
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "USER"
                        color: root.cMuted
                        opacity: 0.8
                        font.family: root.fontSans
                        font.pixelSize: Math.round(11 * root.s)
                        font.weight: Font.Medium
                        font.letterSpacing: 4.5 * root.s
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.isWinter ? root.curDisplayName.toUpperCase() : root.curDisplayName
                        color: (nameMA.containsMouse && root.userCount > 1) ? root.cAccent : root.cFg
                        font.family: root.fontSans
                        font.pixelSize: Math.round((root.isWinter ? 23 : (root.isNoir ? 22 : 26)) * root.s)
                        font.weight: root.isWinter ? Font.Bold : Font.DemiBold
                        font.letterSpacing: (root.isWinter ? 4.0 : 0.2) * root.s

                        MouseArea {
                            id: nameMA
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: root.userCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (root.userCount > 1) root.selectUser(root.userIdx + 1)
                        }
                    }

                    // Multi-user selector chips
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Math.round(8 * root.s)
                        visible: root.userCount > 1

                        Repeater {
                            model: userModel
                            delegate: Rectangle {
                                id: uChip
                                required property int index
                                required property string name
                                readonly property bool active: index === root.userIdx
                                height: Math.round(30 * root.s)
                                width: uLbl.implicitWidth + Math.round(22 * root.s)
                                radius: Math.round(8 * root.s)
                                color: active ? "#2affffff" : (uA.containsMouse ? "#18ffffff" : "transparent")
                                border.width: 1
                                border.color: active ? root.cBorderFocus : "#22ffffff"
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: uLbl
                                    anchors.centerIn: parent
                                    text: uChip.name
                                    color: uChip.active ? root.cFg : root.cMuted
                                    font.family: root.fontSans
                                    font.pixelSize: Math.round(13 * root.s)
                                    font.weight: uChip.active ? Font.DemiBold : Font.Normal
                                }
                                MouseArea {
                                    id: uA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selectUser(uChip.index)
                                }
                            }
                        }
                    }
                }

                // Fallback manual username field when SDDM hides user list
                Rectangle {
                    visible: root.userCount === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    height: Math.round(54 * root.s)
                    radius: Math.round((root.isWinter ? 8 : 14) * root.s)
                    color: root.cSurface
                    border.width: 1.5
                    border.color: manualUser.activeFocus ? root.cBorderFocus : root.cBorder

                    Text {
                        visible: manualUser.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Math.round(18 * root.s)
                        text: root.isWinter ? "USERNAME" : "Username"
                        color: root.cDim
                        font.family: root.fontSans
                        font.pixelSize: Math.round(15 * root.s)
                        font.letterSpacing: root.isWinter ? 4 * root.s : 0
                    }

                    TextInput {
                        id: manualUser
                        anchors.fill: parent
                        anchors.leftMargin: Math.round(18 * root.s)
                        anchors.rightMargin: Math.round(18 * root.s)
                        verticalAlignment: Text.AlignVCenter
                        color: root.cFg
                        selectionColor: "#48ffffff"
                        selectedTextColor: "#ffffff"
                        font.family: root.fontSans
                        font.pixelSize: Math.round(16 * root.s)
                        KeyNavigation.tab: pwInput
                        Keys.onReturnPressed: pwInput.forceActiveFocus()
                        Keys.onEnterPressed: pwInput.forceActiveFocus()
                    }
                }

                // === PASSWORD INPUT + SUBMIT BUTTON ========================
                Item {
                    id: pwRowWrap
                    width: parent.width
                    height: Math.round((root.isWinter ? 66 : (root.isNoir ? 56 : 60)) * root.s)

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: pwRow; property: "x"; to: -10 * root.s; duration: 42; easing.type: Easing.OutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   8 * root.s; duration: 48; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:  -6 * root.s; duration: 44; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   3 * root.s; duration: 40; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   0;          duration: 38; easing.type: Easing.OutQuad }
                    }

                    Row {
                        id: pwRow
                        x: 0; y: 0
                        width: parent.width
                        height: parent.height
                        spacing: root.isWinter ? 0 : Math.round(10 * root.s)

                        readonly property int submitW: root.isWinter ? 0 : height

                        Rectangle {
                            id: pwBox
                            width: parent.width - (root.isWinter ? 0 : (pwRow.submitW + pwRow.spacing))
                            height: parent.height
                            radius: Math.round((root.isWinter ? 8 : (root.isNoir ? 10 : 15)) * root.s)
                            color: root.cSurface
                            border.width: root.isWinter ? 0 : 1.5
                            border.color: root.statusError
                                          ? root.cDanger
                                          : (pwInput.activeFocus ? root.cBorderFocus : root.cBorder)
                            clip: true
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            // Signature Winter animated bottom underline bar
                            Rectangle {
                                visible: root.isWinter
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                height: Math.max(2, Math.round(2 * root.s))
                                width: pwInput.activeFocus ? parent.width : Math.round(parent.width * 0.34)
                                color: root.statusError ? root.cDanger : root.cAccent
                                opacity: pwInput.activeFocus ? 0.92 : 0.35
                                Behavior on width { NumberAnimation { duration: 340; easing.type: Easing.OutQuart } }
                                Behavior on opacity { NumberAnimation { duration: 300 } }
                                Behavior on color { ColorAnimation { duration: 180 } }
                            }

                            // Progress bar while authenticating
                            Item {
                                visible: root.authenticating
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: Math.max(2, Math.round(3 * root.s)); clip: true
                                Rectangle {
                                    width: Math.round(110 * root.s); height: parent.height
                                    color: root.cAccent
                                    SequentialAnimation on x {
                                        running: root.authenticating
                                        loops: Animation.Infinite
                                        NumberAnimation { from: -120 * root.s; to: pwBox.width + 12 * root.s; duration: 840; easing.type: Easing.InOutCubic }
                                    }
                                }
                            }

                            // Crisp pure-QML vector lock icon (SilentSDDM / Noir / Split)
                            Item {
                                id: lockIcon
                                visible: !root.isWinter
                                anchors.left: parent.left
                                anchors.leftMargin: Math.round(18 * root.s)
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.round(20 * root.s)
                                height: Math.round(22 * root.s)
                                opacity: pwInput.activeFocus ? 0.9 : 0.55
                                Behavior on opacity { NumberAnimation { duration: 160 } }

                                // Shackle
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.round(1 * root.s)
                                    width: Math.round(12 * root.s)
                                    height: Math.round(11 * root.s)
                                    radius: width * 0.5
                                    color: "transparent"
                                    border.width: Math.max(1.5, Math.round(2 * root.s))
                                    border.color: root.cFg
                                }
                                // Lock body
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    width: Math.round(17 * root.s)
                                    height: Math.round(13 * root.s)
                                    radius: Math.round(3 * root.s)
                                    color: root.cFg
                                }
                                // Keyhole dot
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Math.round(4.5 * root.s)
                                    width: Math.round(3.2 * root.s)
                                    height: Math.round(3.2 * root.s)
                                    radius: width * 0.5
                                    color: "#11131a"
                                }
                            }

                            // Placeholder
                            Text {
                                visible: pwInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.horizontalCenter: root.isWinter ? parent.horizontalCenter : undefined
                                anchors.left: root.isWinter ? undefined : lockIcon.right
                                anchors.leftMargin: root.isWinter ? 0 : Math.round(14 * root.s)
                                text: root.isWinter ? "PASSWORD" : "Password"
                                color: root.cDim
                                opacity: pwInput.text.length === 0 ? 0.85 : 0.0
                                font.family: root.fontSans
                                font.pixelSize: Math.round((root.isWinter ? 15 : 16) * root.s)
                                font.italic: root.isSilent || root.isSplit
                                font.letterSpacing: (root.isWinter ? 7 : 0.3) * root.s
                            }

                            TextInput {
                                id: pwInput
                                anchors.fill: parent
                                anchors.leftMargin: root.isWinter ? Math.round(44 * root.s) : Math.round(52 * root.s)
                                anchors.rightMargin: root.isWinter ? Math.round(44 * root.s) : Math.round(18 * root.s)
                                horizontalAlignment: root.isWinter ? TextInput.AlignHCenter : TextInput.AlignLeft
                                verticalAlignment: Text.AlignVCenter
                                echoMode: TextInput.Password
                                passwordCharacter: root.isWinter ? "·" : "●"
                                color: root.cFg
                                selectionColor: "#48ffffff"
                                selectedTextColor: "#ffffff"
                                cursorVisible: root.uiVisible && activeFocus && !root.authenticating
                                font.family: root.fontSans
                                font.pixelSize: Math.round((root.isWinter ? 34 : 20) * root.s)
                                font.letterSpacing: (root.isWinter ? 10 : 4) * root.s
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

                            // Subtle inline arrow for Winter when typing
                            Text {
                                visible: root.isWinter && pwInput.text.length > 0 && !root.authenticating
                                anchors.right: parent.right
                                anchors.rightMargin: Math.round(14 * root.s)
                                anchors.verticalCenter: parent.verticalCenter
                                text: "→"
                                color: winterGoMA.containsMouse ? "#ffffff" : root.cAccent
                                font.family: root.fontSans
                                font.pixelSize: Math.round(22 * root.s)
                                MouseArea {
                                    id: winterGoMA
                                    anchors.fill: parent
                                    anchors.margins: -8
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.doLogin()
                                }
                            }
                        }

                        // Dedicated SilentSDDM-style Submit Button (Silent / Noir / Split)
                        Rectangle {
                            id: submitBtn
                            visible: !root.isWinter
                            width: pwRow.submitW
                            height: parent.height
                            radius: Math.round((root.isNoir ? 10 : 15) * root.s)
                            color: submitMA.containsMouse ? "#f5f5f8" : (pwInput.text.length > 0 ? "#2effffff" : root.cSurface)
                            border.width: 1.5
                            border.color: submitMA.containsMouse ? "#ffffff" : (pwInput.text.length > 0 ? "#66ffffff" : root.cBorder)
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: root.authenticating ? "···" : "→"
                                color: submitMA.containsMouse ? "#0c0d13" : root.cFg
                                font.family: root.fontSans
                                font.pixelSize: Math.round(23 * root.s)
                                font.weight: Font.Medium
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }

                            MouseArea {
                                id: submitMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.doLogin()
                            }
                        }
                    }
                }

                // Status / Caps Lock Row
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.statusText.length > 0 || root.capsLockOn
                    spacing: Math.round(12 * root.s)

                    Rectangle {
                        visible: root.capsLockOn
                        height: Math.round(24 * root.s)
                        width: capsLbl.implicitWidth + Math.round(16 * root.s)
                        radius: Math.round(6 * root.s)
                        color: "#33f6a542"
                        border.width: 1
                        border.color: "#77f6a542"
                        Text {
                            id: capsLbl
                            anchors.centerIn: parent
                            text: "CAPS LOCK"
                            color: root.cWarn
                            font.family: root.fontMono
                            font.pixelSize: Math.round(11 * root.s)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4 * root.s
                        }
                    }

                    Text {
                        visible: root.statusText.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.statusText
                        color: root.statusError ? "#ff8490" : root.cMuted
                        font.family: root.fontSans
                        font.pixelSize: Math.round(14 * root.s)
                        font.weight: Font.Medium
                        font.letterSpacing: (root.isWinter ? 2.5 : 0.3) * root.s
                    }
                }
            }
        }

        // --- 5. Bottom Bar (Session, Keyboard Layout, Power) ---------------
        Item {
            id: bottomBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Math.round(48 * root.s)
            anchors.rightMargin: Math.round(48 * root.s)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round((root.uiVisible ? 34 : 18) * root.s)
            height: Math.round(38 * root.s)
            opacity: root.uiVisible ? 1.0 : 0.0
            visible: root.uiVisible || opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }

            // Left: Session + Keyboard Layout
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(16 * root.s)

                Rectangle {
                    visible: root.sessionCount > 1
                    height: Math.round(34 * root.s)
                    width: sesRow.implicitWidth + Math.round((root.isWinter ? 8 : 26) * root.s)
                    radius: Math.round(10 * root.s)
                    color: root.isWinter ? "transparent" : (sesA.containsMouse || root.sessionMenuOpen ? "#2affffff" : "#8810121a")
                    border.width: root.isWinter ? 0 : 1
                    border.color: (sesA.containsMouse || root.sessionMenuOpen) ? "#66ffffff" : "#26ffffff"
                    Behavior on color { ColorAnimation { duration: 130 } }

                    Row {
                        id: sesRow
                        anchors.centerIn: parent
                        spacing: Math.round(10 * root.s)

                        Text {
                            text: "SESSION"
                            color: root.cMuted
                            font.family: root.fontSans
                            font.pixelSize: Math.round(12 * root.s)
                            font.weight: Font.Medium
                            font.letterSpacing: 2.2 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            width: 1
                            height: Math.round(14 * root.s)
                            color: root.cMuted
                            opacity: 0.45
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.curSessionName.toUpperCase() + " ▾"
                            color: (root.sessionMenuOpen || sesA.containsMouse) ? root.cFg : root.cAccent
                            font.family: root.fontSans
                            font.pixelSize: Math.round(13 * root.s)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: sesA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sessionMenuOpen = !root.sessionMenuOpen
                    }
                }

                Rectangle {
                    visible: keyboard && keyboard.layouts && keyboard.layouts.length > 1
                    height: Math.round(34 * root.s)
                    width: kbTxt.implicitWidth + Math.round((root.isWinter ? 8 : 22) * root.s)
                    radius: Math.round(10 * root.s)
                    color: root.isWinter ? "transparent" : (kbA.containsMouse ? "#2affffff" : "#8810121a")
                    border.width: root.isWinter ? 0 : 1
                    border.color: kbA.containsMouse ? "#66ffffff" : "#26ffffff"
                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        id: kbTxt
                        anchors.centerIn: parent
                        text: (keyboard && keyboard.layouts && keyboard.layouts[keyboard.currentLayout])
                              ? String(keyboard.layouts[keyboard.currentLayout].shortName).toUpperCase()
                              : ""
                        color: kbA.containsMouse ? root.cFg : root.cMuted
                        font.family: root.fontMono
                        font.pixelSize: Math.round(12 * root.s)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.5 * root.s
                    }
                    MouseArea {
                        id: kbA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (keyboard && keyboard.layouts && keyboard.layouts.length > 1) {
                                keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                            }
                            root.focusTarget()
                        }
                    }
                }
            }

            // Right: Power actions
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round((root.isWinter ? 26 : 10) * root.s)

                Repeater {
                    model: [
                        { label: "SLEEP",     act: "suspend",  danger: false, enabled: sddm.canSuspend },
                        { label: "REBOOT",    act: "reboot",   danger: false, enabled: sddm.canReboot },
                        { label: "SHUTDOWN",  act: "poweroff", danger: true,  enabled: sddm.canPowerOff }
                    ]

                    Rectangle {
                        id: pwrPill
                        required property var modelData
                        visible: Boolean(modelData.enabled)
                        height: Math.round(34 * root.s)
                        width: pwrTxt.implicitWidth + Math.round((root.isWinter ? 4 : 24) * root.s)
                        radius: Math.round(10 * root.s)
                        color: root.isWinter
                               ? "transparent"
                               : (pwrA.containsMouse ? (modelData.danger ? "#38ef5364" : "#2affffff") : "#8810121a")
                        border.width: root.isWinter ? 0 : 1
                        border.color: pwrA.containsMouse
                                      ? (modelData.danger ? "#99ef5364" : "#66ffffff")
                                      : "#26ffffff"
                        Behavior on color { ColorAnimation { duration: 130 } }
                        Behavior on border.color { ColorAnimation { duration: 130 } }

                        Text {
                            id: pwrTxt
                            anchors.centerIn: parent
                            text: pwrPill.modelData.label
                            color: pwrA.containsMouse
                                   ? (pwrPill.modelData.danger ? "#ff7684" : root.cFg)
                                   : root.cMuted
                            font.family: root.fontSans
                            font.pixelSize: Math.round(12 * root.s)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 2.2 * root.s
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        MouseArea {
                            id: pwrA
                            anchors.fill: parent
                            anchors.margins: root.isWinter ? -6 : 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                bgPlayer.stop()
                                if (pwrPill.modelData.act === "suspend") sddm.suspend()
                                else if (pwrPill.modelData.act === "reboot") sddm.reboot()
                                else if (pwrPill.modelData.act === "poweroff") sddm.powerOff()
                            }
                        }
                    }
                }
            }
        }

        // --- 6. Upward Session Popup Menu ----------------------------------
        Rectangle {
            visible: root.uiVisible && root.sessionMenuOpen && root.sessionCount > 1
            anchors.left: bottomBar.left
            anchors.bottom: bottomBar.top
            anchors.bottomMargin: Math.round(12 * root.s)
            width: Math.round(260 * root.s)
            height: sesListCol.implicitHeight + Math.round(16 * root.s)
            radius: Math.round(12 * root.s)
            color: "#ea0c0e15"
            border.width: 1
            border.color: root.cBorder
            z: 50

            Column {
                id: sesListCol
                anchors.fill: parent
                anchors.margins: Math.round(8 * root.s)
                spacing: Math.round(4 * root.s)
                Repeater {
                    model: sessionModel
                    delegate: Rectangle {
                        id: sRow
                        required property int index
                        required property string name
                        readonly property bool active: index === root.sessionIdx
                        width: sesListCol.width
                        height: Math.round(38 * root.s)
                        radius: Math.round(8 * root.s)
                        color: active ? "#28ffffff" : (srA.containsMouse ? "#16ffffff" : "transparent")

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: Math.round(14 * root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            text: sRow.name
                            color: sRow.active ? root.cFg : root.cMuted
                            font.family: root.fontSans
                            font.pixelSize: Math.round(14 * root.s)
                            font.weight: sRow.active ? Font.DemiBold : Font.Normal
                        }
                        MouseArea {
                            id: srA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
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
