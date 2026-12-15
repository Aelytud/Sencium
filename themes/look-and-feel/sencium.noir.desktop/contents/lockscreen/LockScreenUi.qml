// Sencium — KDE Plasma 6 Lock Screen (1:1 Mirror of themes/sddm/sencium/Main.qml)
//
// Reads the active lock style ("silent" | "winter" | "noir" | "split") from
// StyleConfig.js so SDDM (boot login) and Plasma lock screen stay 1:1 in sync.
// Authentication follows Plasma's PamAuthenticators flow (heartbeat timer,
// promptForSecret, pamTimeout, QTBUG-55460 focus parking, 8 s safety watchdog).
pragma ComponentBehavior: Bound

import QtQml
import QtQuick

import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.private.sessions
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n
import "StyleConfig.js" as LockStyle

Item {
    id: lockScreenUi

    // --- Style & Responsive Scale (1:1 with Main.qml) ----------------------
    readonly property string rawStyle: (LockStyle && LockStyle.style) ? String(LockStyle.style).trim().toLowerCase() : "silent"
    readonly property string activeStyle: (rawStyle === "winter" || rawStyle === "noir" || rawStyle === "split")
                                          ? rawStyle
                                          : "silent"

    readonly property bool isSilent: activeStyle === "silent"
    readonly property bool isWinter: activeStyle === "winter"
    readonly property bool isNoir:   activeStyle === "noir"
    readonly property bool isSplit:  activeStyle === "split"
    readonly property bool splitActive: isSplit && lockScreenRoot.uiVisible && width >= 1000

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

    // --- State (1:1 with Main.qml) -----------------------------------------
    property bool justWoke: false
    property bool authenticating: false
    property bool hasPendingPassword: false
    property string pendingPassword: ""
    property string statusText: ""
    property string pamMessage: ""
    property bool statusError: false

    property string hourStr: Qt.formatTime(new Date(), "hh")
    property string minStr: Qt.formatTime(new Date(), "mm")
    property string dateStr: Qt.formatDate(new Date(), "dddd, MMMM dd").toUpperCase()

    readonly property string displayName: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName)
                                          ? String(kscreenlocker_userName)
                                          : "User"
    readonly property string curInitial: {
        const t = displayName.trim()
        return t.length > 0 ? t.charAt(0).toUpperCase() : "U"
    }

    function focusTarget() {
        if (lockScreenUi.Window.window) lockScreenUi.Window.window.requestActivate()
        if (!lockScreenRoot.uiVisible) {
            idleKeyCatcher.forceActiveFocus()
            return
        }
        if (lockScreenUi.authenticating) {
            focusParking.forceActiveFocus()
            return
        }
        pwInput.forceActiveFocus()
        pwInput.cursorPosition = pwInput.text.length
    }

    function wakeUi() {
        if (!lockScreenRoot.uiVisible) {
            justWoke = true
            wakeGuardTimer.restart()
            lockScreenRoot.uiVisible = true
        }
        focusTarget()
        Qt.callLater(focusTarget)
    }

    function wakeWithChar(ch) {
        if (!lockScreenRoot.uiVisible) lockScreenRoot.uiVisible = true
        if (ch && ch.length === 1 && ch.charCodeAt(0) >= 32 && ch.charCodeAt(0) !== 127) {
            pwInput.text += ch
        }
        focusTarget()
        Qt.callLater(focusTarget)
    }

    function tryFlushPending() {
        if (!authenticating || !hasPendingPassword) return
        const hasPrompt = Boolean(authenticator.promptForSecret && authenticator.promptForSecret.length > 0)
        if (!authenticator.pamTimeout && hasPrompt) {
            const pw = pendingPassword
            pendingPassword = ""
            hasPendingPassword = false
            authenticator.respond(pw)
        }
    }

    function submitPassword() {
        if (authenticating) return
        if (justWoke && pwInput.text.length === 0) return
        const pw = pwInput.text
        authenticating = true
        statusError = false
        statusText = ""
        pamMessage = ""
        focusParking.forceActiveFocus()
        authWatchdog.restart()
        const hasPrompt = Boolean(authenticator.promptForSecret && authenticator.promptForSecret.length > 0)
        if (authenticator.pamTimeout || !hasPrompt) {
            pendingPassword = pw
            hasPendingPassword = true
            authenticator.startAuthenticating()
        } else {
            authenticator.respond(pw)
        }
    }

    SessionManagement { id: sessionManagement }
    KeyboardIndicator.KeyState { id: capsLockState; key: Qt.Key_CapsLock }

    Timer {
        id: wakeGuardTimer
        interval: 220
        repeat: false
        onTriggered: lockScreenUi.justWoke = false
    }

    Timer {
        id: authWatchdog
        interval: 8000
        repeat: false
        onTriggered: {
            if (lockScreenUi.authenticating) {
                lockScreenUi.authenticating = false
                lockScreenUi.hasPendingPassword = false
                lockScreenUi.pendingPassword = ""
                lockScreenUi.statusError = true
                lockScreenUi.statusText = "Authentication timed out"
                authenticator.startAuthenticating()
                lockScreenUi.focusTarget()
                Qt.callLater(lockScreenUi.focusTarget)
            }
        }
    }

    Timer {
        interval: 120
        running: true
        repeat: false
        onTriggered: lockScreenUi.focusTarget()
    }
    Timer {
        interval: 450
        running: true
        repeat: false
        onTriggered: {
            if (!idleKeyCatcher.activeFocus && !pwInput.activeFocus) {
                lockScreenUi.focusTarget()
            }
        }
    }

    Connections {
        target: lockScreenUi.Window.window
        function onActiveChanged() {
            if (lockScreenUi.Window.window && lockScreenUi.Window.window.active) {
                lockScreenUi.focusTarget()
            }
        }
    }

    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0) return
            authWatchdog.stop()
            lockScreenUi.authenticating = false
            lockScreenUi.hasPendingPassword = false
            lockScreenUi.pendingPassword = ""
            lockScreenUi.statusError = true
            lockScreenUi.statusText = lockScreenUi.pamMessage.length > 0
                ? lockScreenUi.pamMessage
                : (lockScreenUi.isWinter
                   ? "ACCESS DENIED"
                   : i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Incorrect password"))
            lockScreenUi.pamMessage = ""
            pwInput.text = ""
            shakeAnim.restart()
            lockScreenRoot.uiVisible = true
            authenticator.startAuthenticating()
            lockScreenUi.focusTarget()
            Qt.callLater(lockScreenUi.focusTarget)
        }
        function onSucceeded() {
            authWatchdog.stop()
            lockScreenUi.hasPendingPassword = false
            lockScreenUi.pendingPassword = ""
            authenticator.stopAuthenticating()
            Qt.quit()
        }
        function onInfoMessageChanged() {
            const clean = (authenticator.infoMessage || "").trim()
            if (clean) {
                if (lockScreenUi.pamMessage.length === 0) {
                    lockScreenUi.pamMessage = clean
                } else if (lockScreenUi.pamMessage.indexOf(clean) === -1) {
                    lockScreenUi.pamMessage = lockScreenUi.pamMessage + " " + clean
                }
                lockScreenUi.statusError = false
                lockScreenUi.statusText = lockScreenUi.pamMessage
                lockScreenRoot.uiVisible = true
            }
        }
        function onErrorMessageChanged() {
            const clean = (authenticator.errorMessage || "").trim()
            if (clean) {
                if (lockScreenUi.pamMessage.length === 0) {
                    lockScreenUi.pamMessage = clean
                } else if (lockScreenUi.pamMessage.indexOf(clean) === -1) {
                    lockScreenUi.pamMessage = lockScreenUi.pamMessage + " " + clean
                }
                lockScreenUi.statusError = true
                lockScreenUi.statusText = lockScreenUi.pamMessage
                lockScreenRoot.uiVisible = true
            }
        }
        function onPromptChanged() {
            if (authenticator.prompt) {
                lockScreenUi.statusError = false
                lockScreenUi.statusText = authenticator.prompt
                lockScreenRoot.uiVisible = true
            }
        }
        function onPromptForSecretChanged() {
            const hasPrompt = Boolean(authenticator.promptForSecret && authenticator.promptForSecret.length > 0)
            if (hasPrompt) {
                if (lockScreenUi.hasPendingPassword) {
                    lockScreenUi.tryFlushPending()
                } else if (lockScreenRoot.uiVisible && !lockScreenUi.authenticating) {
                    lockScreenUi.focusTarget()
                }
            }
        }
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true
        function onPamTimeoutChanged() {
            lockScreenUi.tryFlushPending()
        }
    }

    Connections {
        target: root
        function onClearPassword() {
            authWatchdog.stop()
            lockScreenUi.authenticating = false
            lockScreenUi.hasPendingPassword = false
            lockScreenUi.pendingPassword = ""
            pwInput.text = ""
            lockScreenUi.statusText = ""
            lockScreenUi.statusError = false
            if (lockScreenRoot.uiVisible) {
                lockScreenUi.focusTarget()
                Qt.callLater(lockScreenUi.focusTarget)
            }
        }
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            authWatchdog.stop()
            lockScreenUi.authenticating = false
            lockScreenUi.hasPendingPassword = false
            lockScreenUi.pendingPassword = ""
            pwInput.text = ""
            lockScreenUi.statusText = ""
            lockScreenUi.statusError = false
            lockScreenRoot.uiVisible = false
        }
    }

    Component.onCompleted: {
        focusTarget()
        Qt.callLater(focusTarget)
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const now = new Date()
            lockScreenUi.hourStr = Qt.formatTime(now, "hh")
            lockScreenUi.minStr = Qt.formatTime(now, "mm")
            lockScreenUi.dateStr = Qt.formatDate(now, "dddd, MMMM dd").toUpperCase()
        }
    }

    Item { id: focusParking; focus: false }

    // Catches the first key while the UI is hidden
    Item {
        id: idleKeyCatcher
        focus: !lockScreenRoot.uiVisible
        Keys.onReturnPressed: event => {
            if (!lockScreenRoot.uiVisible) {
                lockScreenUi.wakeUi()
                event.accepted = true
            }
        }
        Keys.onEnterPressed: event => {
            if (!lockScreenRoot.uiVisible) {
                lockScreenUi.wakeUi()
                event.accepted = true
            }
        }
        Keys.onSpacePressed: event => {
            if (!lockScreenRoot.uiVisible) {
                lockScreenUi.wakeUi()
                event.accepted = true
            }
        }
        Keys.onPressed: event => {
            if (!lockScreenRoot.uiVisible) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    lockScreenUi.wakeUi()
                    event.accepted = true
                    return
                }
                if (event.text && event.text.length === 1
                    && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                    lockScreenUi.wakeWithChar(event.text)
                    event.accepted = true
                }
            }
        }
    }

    // --- UI (1:1 visual mirror of Main.qml) --------------------------------
    Item {
        id: lockScreenRoot
        anchors.fill: parent

        property bool uiVisible: false
        readonly property bool keepAwake: pwInput.text.length > 0 || lockScreenUi.authenticating || Keyboards.KWinVirtualKeyboard.visible

        // Plasma 6 PAM heartbeat
        Timer {
            interval: 1000
            running: !authenticator.unlocked && lockScreenRoot.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        onUiVisibleChanged: {
            if (uiVisible) {
                authenticator.startAuthenticating()
                lockScreenUi.focusTarget()
                Qt.callLater(lockScreenUi.focusTarget)
                if (!keepAwake) fadeoutTimer.restart()
            } else {
                fadeoutTimer.stop()
                lockScreenUi.statusText = ""
                lockScreenUi.statusError = false
                idleKeyCatcher.forceActiveFocus()
                Qt.callLater(lockScreenUi.focusTarget)
            }
        }

        onKeepAwakeChanged: {
            if (keepAwake) fadeoutTimer.stop()
            else if (uiVisible) fadeoutTimer.restart()
        }

        Timer {
            id: fadeoutTimer
            interval: 22000
            onTriggered: {
                if (!lockScreenRoot.keepAwake) {
                    lockScreenRoot.uiVisible = false
                }
            }
        }

        ScreenLocker.ActiveScreenMonitor {
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) lockScreenRoot.uiVisible = false
                else lockScreenUi.focusTarget()
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: lockScreenRoot.uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
            property bool seenPositionChange: false

            onPressed: {
                if (!lockScreenRoot.uiVisible) {
                    lockScreenUi.wakeUi()
                } else {
                    lockScreenUi.focusTarget()
                }
            }
            onPositionChanged: {
                if (!lockScreenRoot.uiVisible && seenPositionChange) {
                    lockScreenUi.wakeUi()
                }
                seenPositionChange = true
            }
        }

        // Atmospheric gradient scrim (1:1 with Main.qml)
        Rectangle {
            anchors.fill: parent
            opacity: lockScreenRoot.uiVisible ? (lockScreenUi.isWinter ? 0.85 : 0.92) : (lockScreenUi.isWinter ? 0.50 : 0.45)
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: lockScreenRoot.uiVisible ? "#4406070c" : "#1806070c" }
                GradientStop { position: 0.5; color: lockScreenRoot.uiVisible ? "#6606070c" : "#1a06070c" }
                GradientStop { position: 1.0; color: lockScreenRoot.uiVisible ? "#b805070c" : "#6605070c" }
            }
        }

        // Clock & Date
        Column {
            id: clockBlock
            x: lockScreenUi.splitActive
               ? Math.round(parent.width * 0.10)
               : Math.round((parent.width - width) * 0.5)
            y: {
                if (lockScreenUi.splitActive) return Math.round((parent.height - height) * 0.46)
                if (!lockScreenRoot.uiVisible) return Math.round(parent.height * (lockScreenUi.isWinter ? 0.22 : 0.25))
                if (lockScreenUi.isWinter) return Math.round(parent.height * 0.09)
                if (lockScreenUi.isNoir) return Math.round(parent.height * 0.10)
                return Math.round(parent.height * 0.08)
            }
            scale: (lockScreenRoot.uiVisible && !lockScreenUi.splitActive) ? (lockScreenUi.isWinter ? 0.88 : 0.72) : 1.0
            transformOrigin: lockScreenUi.splitActive ? Item.Left : Item.Top
            spacing: Math.round((lockScreenUi.isWinter ? 10 : 6) * lockScreenUi.s)

            Behavior on x { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }

            Item {
                id: clockFace
                anchors.horizontalCenter: lockScreenUi.splitActive ? undefined : parent.horizontalCenter
                width: clockRow.implicitWidth
                height: clockRow.implicitHeight
                readonly property int clockPx: Math.round((lockScreenUi.isWinter ? 184 : (lockScreenUi.isSilent ? 166 : (lockScreenUi.isSplit ? 164 : 148))) * lockScreenUi.s)
                readonly property int clockWeight: lockScreenUi.isWinter ? Font.Light : (lockScreenUi.isSilent ? Font.DemiBold : Font.Medium)
                readonly property real clockTracking: (lockScreenUi.isWinter ? -2 : -4) * lockScreenUi.s

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(4 * lockScreenUi.s)
                    spacing: Math.round(4 * lockScreenUi.s)
                    opacity: 0.32
                    Text {
                        text: lockScreenUi.hourStr
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                    Text {
                        text: ":"
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Math.round(-8 * lockScreenUi.s)
                    }
                    Text {
                        text: lockScreenUi.minStr
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                }

                Row {
                    id: clockRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round(4 * lockScreenUi.s)
                    Text {
                        text: lockScreenUi.hourStr
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                    Text {
                        text: ":"
                        color: lockScreenUi.cFg
                        opacity: 0.78
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Math.round(-8 * lockScreenUi.s)
                    }
                    Text {
                        text: lockScreenUi.minStr
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: clockFace.clockWeight; font.letterSpacing: clockFace.clockTracking
                    }
                }
            }

            Rectangle {
                visible: lockScreenUi.splitActive
                width: Math.round(64 * lockScreenUi.s)
                height: Math.max(2, Math.round(2 * lockScreenUi.s))
                color: lockScreenUi.cAccent
                opacity: 0.55
            }

            Text {
                anchors.horizontalCenter: lockScreenUi.splitActive ? undefined : parent.horizontalCenter
                text: lockScreenUi.dateStr
                color: lockScreenUi.isWinter ? "#e0eef6" : "#d8f5f5f8"
                opacity: lockScreenRoot.uiVisible ? 0.80 : 0.96
                Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                font.family: lockScreenUi.fontSans
                font.pixelSize: Math.round((lockScreenUi.isWinter ? 17 : 18) * lockScreenUi.s)
                font.weight: Font.Medium
                font.letterSpacing: (lockScreenUi.isWinter ? 9.5 : 3.6) * lockScreenUi.s
            }
        }

        // Idle hint
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(52 * lockScreenUi.s)
            text: "PRESS ANY KEY"
            color: "#d4f5f5f8"
            font.family: lockScreenUi.fontSans
            font.pixelSize: Math.round(13 * lockScreenUi.s)
            font.weight: Font.Medium
            font.letterSpacing: 4.5 * lockScreenUi.s
            visible: !lockScreenRoot.uiVisible
            opacity: 0.65

            SequentialAnimation on opacity {
                running: !lockScreenRoot.uiVisible
                loops: Animation.Infinite
                NumberAnimation { from: 0.35; to: 0.80; duration: 1600; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.80; to: 0.35; duration: 1600; easing.type: Easing.InOutSine }
            }
        }

        // Login Container (1:1 with Main.qml)
        Item {
            id: loginWrap
            readonly property bool showCardChrome: lockScreenUi.isNoir || lockScreenUi.splitActive
            readonly property int padH: showCardChrome ? Math.round(34 * lockScreenUi.s) : 0
            readonly property int padV: showCardChrome ? Math.round(32 * lockScreenUi.s) : 0
            readonly property int innerW: Math.round((lockScreenUi.isWinter ? 468 : (lockScreenUi.isNoir ? 424 : 454)) * lockScreenUi.s)

            width: innerW + padH * 2
            height: loginStack.implicitHeight + padV * 2

            x: lockScreenUi.splitActive
               ? Math.round(parent.width - width - parent.width * 0.09)
               : Math.round((parent.width - width) * 0.5)
            y: {
                const offset = lockScreenRoot.uiVisible ? 0 : Math.round(28 * lockScreenUi.s)
                if (lockScreenUi.splitActive) return Math.round((parent.height - height) * 0.48) + offset
                if (lockScreenUi.isWinter) return Math.round(parent.height * 0.51) + offset
                if (lockScreenUi.isNoir) return Math.round(parent.height * 0.42) + offset
                return Math.round(parent.height * 0.36) + offset
            }

            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            scale: lockScreenRoot.uiVisible ? 1.0 : 0.96
            visible: lockScreenRoot.uiVisible || opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }

            Rectangle {
                anchors.fill: parent
                visible: loginWrap.showCardChrome
                radius: Math.round((lockScreenUi.isSplit ? 18 : 14) * lockScreenUi.s)
                color: lockScreenUi.cCardBg
                border.width: 1
                border.color: "#2cffffff"
            }

            Column {
                id: loginStack
                anchors.centerIn: parent
                width: loginWrap.innerW
                spacing: Math.round((lockScreenUi.isWinter ? 22 : 16) * lockScreenUi.s)

                // Circular Avatar Ring
                Rectangle {
                    id: avatarBadge
                    visible: !lockScreenUi.isWinter
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property int sz: Math.round((lockScreenUi.isNoir ? 74 : (lockScreenUi.isSplit ? 96 : 114)) * lockScreenUi.s)
                    width: sz
                    height: sz
                    radius: sz * 0.5
                    color: "#22ffffff"
                    border.width: Math.max(1.5, Math.round(2 * lockScreenUi.s))
                    border.color: "#44ffffff"

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Math.round(5 * lockScreenUi.s)
                        radius: width * 0.5
                        color: "#960e1018"
                        border.width: 1
                        border.color: "#1effffff"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: lockScreenUi.curInitial
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans
                        font.pixelSize: Math.round(avatarBadge.sz * 0.40)
                        font.weight: Font.Medium
                    }
                }

                // Username block
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round((lockScreenUi.isWinter ? 4 : 6) * lockScreenUi.s)

                    Text {
                        visible: lockScreenUi.isWinter
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "USER"
                        color: lockScreenUi.cMuted
                        opacity: 0.8
                        font.family: lockScreenUi.fontSans
                        font.pixelSize: Math.round(11 * lockScreenUi.s)
                        font.weight: Font.Medium
                        font.letterSpacing: 4.5 * lockScreenUi.s
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: lockScreenUi.isWinter ? lockScreenUi.displayName.toUpperCase() : lockScreenUi.displayName
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans
                        font.pixelSize: Math.round((lockScreenUi.isWinter ? 23 : (lockScreenUi.isNoir ? 22 : 26)) * lockScreenUi.s)
                        font.weight: lockScreenUi.isWinter ? Font.Bold : Font.DemiBold
                        font.letterSpacing: (lockScreenUi.isWinter ? 4.0 : 0.2) * lockScreenUi.s
                    }
                }

                // === PASSWORD INPUT + SUBMIT BUTTON ========================
                Item {
                    id: pwRowWrap
                    width: parent.width
                    height: Math.round((lockScreenUi.isWinter ? 66 : (lockScreenUi.isNoir ? 56 : 60)) * lockScreenUi.s)

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: pwRow; property: "x"; to: -10 * lockScreenUi.s; duration: 42; easing.type: Easing.OutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   8 * lockScreenUi.s; duration: 48; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:  -6 * lockScreenUi.s; duration: 44; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   3 * lockScreenUi.s; duration: 40; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: pwRow; property: "x"; to:   0;                  duration: 38; easing.type: Easing.OutQuad }
                    }

                    Row {
                        id: pwRow
                        x: 0; y: 0
                        width: parent.width
                        height: parent.height
                        spacing: lockScreenUi.isWinter ? 0 : Math.round(10 * lockScreenUi.s)

                        readonly property int submitW: lockScreenUi.isWinter ? 0 : height

                        Rectangle {
                            id: pwBox
                            width: parent.width - (lockScreenUi.isWinter ? 0 : (pwRow.submitW + pwRow.spacing))
                            height: parent.height
                            radius: Math.round((lockScreenUi.isWinter ? 8 : (lockScreenUi.isNoir ? 10 : 15)) * lockScreenUi.s)
                            color: lockScreenUi.cSurface
                            border.width: lockScreenUi.isWinter ? 0 : 1.5
                            border.color: lockScreenUi.statusError
                                          ? lockScreenUi.cDanger
                                          : (pwInput.activeFocus ? lockScreenUi.cBorderFocus : lockScreenUi.cBorder)
                            clip: true
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            // Signature Winter animated bottom underline bar
                            Rectangle {
                                visible: lockScreenUi.isWinter
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                height: Math.max(2, Math.round(2 * lockScreenUi.s))
                                width: pwInput.activeFocus ? parent.width : Math.round(parent.width * 0.34)
                                color: lockScreenUi.statusError ? lockScreenUi.cDanger : lockScreenUi.cAccent
                                opacity: pwInput.activeFocus ? 0.92 : 0.35
                                Behavior on width { NumberAnimation { duration: 340; easing.type: Easing.OutQuart } }
                                Behavior on opacity { NumberAnimation { duration: 300 } }
                                Behavior on color { ColorAnimation { duration: 180 } }
                            }

                            // Progress bar while authenticating
                            Item {
                                visible: lockScreenUi.authenticating
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: Math.max(2, Math.round(3 * lockScreenUi.s)); clip: true
                                Rectangle {
                                    width: Math.round(110 * lockScreenUi.s); height: parent.height
                                    color: lockScreenUi.cAccent
                                    SequentialAnimation on x {
                                        running: lockScreenUi.authenticating
                                        loops: Animation.Infinite
                                        NumberAnimation { from: -120 * lockScreenUi.s; to: pwBox.width + 12 * lockScreenUi.s; duration: 840; easing.type: Easing.InOutCubic }
                                    }
                                }
                            }

                            // Crisp vector lock icon
                            Item {
                                id: lockIcon
                                visible: !lockScreenUi.isWinter
                                anchors.left: parent.left
                                anchors.leftMargin: Math.round(18 * lockScreenUi.s)
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.round(20 * lockScreenUi.s)
                                height: Math.round(22 * lockScreenUi.s)
                                opacity: pwInput.activeFocus ? 0.9 : 0.55
                                Behavior on opacity { NumberAnimation { duration: 160 } }

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.round(1 * lockScreenUi.s)
                                    width: Math.round(12 * lockScreenUi.s)
                                    height: Math.round(11 * lockScreenUi.s)
                                    radius: width * 0.5
                                    color: "transparent"
                                    border.width: Math.max(1.5, Math.round(2 * lockScreenUi.s))
                                    border.color: lockScreenUi.cFg
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    width: Math.round(17 * lockScreenUi.s)
                                    height: Math.round(13 * lockScreenUi.s)
                                    radius: Math.round(3 * lockScreenUi.s)
                                    color: lockScreenUi.cFg
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Math.round(4.5 * lockScreenUi.s)
                                    width: Math.round(3.2 * lockScreenUi.s)
                                    height: Math.round(3.2 * lockScreenUi.s)
                                    radius: width * 0.5
                                    color: "#11131a"
                                }
                            }

                            // Placeholder
                            Text {
                                visible: pwInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.horizontalCenter: lockScreenUi.isWinter ? parent.horizontalCenter : undefined
                                anchors.left: lockScreenUi.isWinter ? undefined : lockIcon.right
                                anchors.leftMargin: lockScreenUi.isWinter ? 0 : Math.round(14 * lockScreenUi.s)
                                text: lockScreenUi.isWinter
                                      ? "PASSWORD"
                                      : i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Password")
                                color: lockScreenUi.cDim
                                opacity: pwInput.text.length === 0 ? 0.85 : 0.0
                                font.family: lockScreenUi.fontSans
                                font.pixelSize: Math.round((lockScreenUi.isWinter ? 15 : 16) * lockScreenUi.s)
                                font.italic: lockScreenUi.isSilent || lockScreenUi.isSplit
                                font.letterSpacing: (lockScreenUi.isWinter ? 7 : 0.3) * lockScreenUi.s
                            }

                            TextInput {
                                id: pwInput
                                anchors.fill: parent
                                anchors.leftMargin: lockScreenUi.isWinter ? Math.round(44 * lockScreenUi.s) : Math.round(52 * lockScreenUi.s)
                                anchors.rightMargin: lockScreenUi.isWinter ? Math.round(44 * lockScreenUi.s) : Math.round(18 * lockScreenUi.s)
                                horizontalAlignment: lockScreenUi.isWinter ? TextInput.AlignHCenter : TextInput.AlignLeft
                                verticalAlignment: Text.AlignVCenter
                                echoMode: TextInput.Password
                                passwordCharacter: lockScreenUi.isWinter ? "·" : "●"
                                color: lockScreenUi.cFg
                                selectionColor: "#48ffffff"
                                selectedTextColor: "#ffffff"
                                cursorVisible: lockScreenRoot.uiVisible && activeFocus && !lockScreenUi.authenticating
                                font.family: lockScreenUi.fontSans
                                font.pixelSize: Math.round((lockScreenUi.isWinter ? 34 : 20) * lockScreenUi.s)
                                font.letterSpacing: (lockScreenUi.isWinter ? 10 : 4) * lockScreenUi.s
                                enabled: !lockScreenUi.authenticating
                                clip: true

                                onTextChanged: {
                                    if (lockScreenUi.statusError && text.length > 0) {
                                        lockScreenUi.statusError = false
                                        lockScreenUi.statusText = ""
                                    }
                                }
                                Keys.onEscapePressed: event => {
                                    pwInput.text = ""
                                    lockScreenUi.statusText = ""
                                    lockScreenUi.statusError = false
                                    if (Keyboards.KWinVirtualKeyboard.visible) {
                                        Keyboards.KWinVirtualKeyboard.active = false
                                    }
                                    lockScreenRoot.uiVisible = false
                                    event.accepted = true
                                }
                                Keys.onReturnPressed: event => {
                                    if (lockScreenRoot.uiVisible) {
                                        lockScreenUi.submitPassword()
                                        event.accepted = true
                                    }
                                }
                                Keys.onEnterPressed: event => {
                                    if (lockScreenRoot.uiVisible) {
                                        lockScreenUi.submitPassword()
                                        event.accepted = true
                                    }
                                }
                            }

                            // Inline arrow for Winter when typing
                            Text {
                                visible: lockScreenUi.isWinter && pwInput.text.length > 0 && !lockScreenUi.authenticating
                                anchors.right: parent.right
                                anchors.rightMargin: Math.round(14 * lockScreenUi.s)
                                anchors.verticalCenter: parent.verticalCenter
                                text: "→"
                                color: winterGoMA.containsMouse ? "#ffffff" : lockScreenUi.cAccent
                                font.family: lockScreenUi.fontSans
                                font.pixelSize: Math.round(22 * lockScreenUi.s)
                                MouseArea {
                                    id: winterGoMA
                                    anchors.fill: parent
                                    anchors.margins: -8
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: lockScreenUi.submitPassword()
                                }
                            }
                        }

                        // Dedicated SilentSDDM-style Submit Button
                        Rectangle {
                            id: submitBtn
                            visible: !lockScreenUi.isWinter
                            width: pwRow.submitW
                            height: parent.height
                            radius: Math.round((lockScreenUi.isNoir ? 10 : 15) * lockScreenUi.s)
                            color: submitMA.containsMouse ? "#f5f5f8" : (pwInput.text.length > 0 ? "#2effffff" : lockScreenUi.cSurface)
                            border.width: 1.5
                            border.color: submitMA.containsMouse ? "#ffffff" : (pwInput.text.length > 0 ? "#66ffffff" : lockScreenUi.cBorder)
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: lockScreenUi.authenticating ? "···" : "→"
                                color: submitMA.containsMouse ? "#0c0d13" : lockScreenUi.cFg
                                font.family: lockScreenUi.fontSans
                                font.pixelSize: Math.round(23 * lockScreenUi.s)
                                font.weight: Font.Medium
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }

                            MouseArea {
                                id: submitMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: lockScreenUi.submitPassword()
                            }
                        }
                    }
                }

                // Status / Caps Lock Row
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: lockScreenUi.statusText.length > 0 || capsLockState.locked
                    spacing: Math.round(12 * lockScreenUi.s)

                    Rectangle {
                        visible: capsLockState.locked
                        height: Math.round(24 * lockScreenUi.s)
                        width: capsLbl.implicitWidth + Math.round(16 * lockScreenUi.s)
                        radius: Math.round(6 * lockScreenUi.s)
                        color: "#33f6a542"
                        border.width: 1
                        border.color: "#77f6a542"
                        Text {
                            id: capsLbl
                            anchors.centerIn: parent
                            text: "CAPS LOCK"
                            color: lockScreenUi.cWarn
                            font.family: lockScreenUi.fontMono
                            font.pixelSize: Math.round(11 * lockScreenUi.s)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4 * lockScreenUi.s
                        }
                    }

                    Text {
                        visible: lockScreenUi.statusText.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: lockScreenUi.statusText
                        color: lockScreenUi.statusError ? "#ff8490" : lockScreenUi.cMuted
                        font.family: lockScreenUi.fontSans
                        font.pixelSize: Math.round(14 * lockScreenUi.s)
                        font.weight: Font.Medium
                        font.letterSpacing: (lockScreenUi.isWinter ? 2.5 : 0.3) * lockScreenUi.s
                    }
                }
            }
        }
    }
}
