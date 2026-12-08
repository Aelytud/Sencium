// Sencium Noir — KDE Plasma 6 Lock Screen UI (1:1 Mirror of SDDM)
//
//  * Minimal architectural OLED glass matching Sencium's system palette
//    (BlackGlass / SenciumGlass: sharp radius 6, Geist typography, zero bloat).
//  * Uniform-weight Clock over crisp unblurred wallpaper.
//  * Wakes cleanly on Enter, Space, any character key, click, or mouse move.
//  * Hang-proof Plasma 6 PamAuthenticators flow with official heartbeat timer,
//    live promptForSecret + pamTimeout checks, QTBUG-55460 focus parking,
//    and an 8s safety watchdog.
pragma ComponentBehavior: Bound

import QtQml
import QtQuick

import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.private.sessions
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n

Item {
    id: lockScreenUi

    // --- System Palette (BlackGlass.colors / ai/shell.qml) -----------------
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
    property string dateStr: Qt.formatDate(new Date(), "dddd  ·  dd. MMMM").toUpperCase()

    readonly property string displayName: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName)
                                          ? String(kscreenlocker_userName)
                                          : "User"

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
                : i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Incorrect password")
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
            lockScreenUi.dateStr = Qt.formatDate(now, "dddd  ·  dd. MMMM").toUpperCase()
        }
    }

    Item { id: focusParking; focus: false }

    // Dedicated always-visible idle key catcher (Enter / Space / any char wakes cleanly)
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

    // === INTERACTION LAYER (1:1 WITH SDDM) =================================
    Item {
        id: lockScreenRoot
        anchors.fill: parent

        property bool uiVisible: false
        readonly property bool keepAwake: pwInput.text.length > 0 || lockScreenUi.authenticating || Keyboards.KWinVirtualKeyboard.visible

        // Official Plasma 6 PAM heartbeat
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
            interval: 18000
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

        // Clean uniform atmospheric dim
        Rectangle {
            anchors.fill: parent
            color: "#060609"
            opacity: lockScreenRoot.uiVisible ? 0.40 : 0.12
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        }

        // === 1. UNIFORM-WEIGHT CLOCK (1:1 WITH SDDM) =======================
        Column {
            id: clockBlock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * (lockScreenRoot.uiVisible ? 0.21 : 0.34))
            scale: lockScreenRoot.uiVisible ? 0.86 : 1.0
            transformOrigin: Item.Top
            spacing: 8
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }

            Item {
                id: clockFace
                anchors.horizontalCenter: parent.horizontalCenter
                width: clockRow.implicitWidth
                height: clockRow.implicitHeight
                readonly property int clockPx: Math.max(84, Math.min(124, Math.round(lockScreenRoot.height * 0.115)))

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 2
                    spacing: 4
                    opacity: 0.25
                    Text {
                        text: lockScreenUi.hourStr
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                    Text {
                        text: ":"
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -6
                    }
                    Text {
                        text: lockScreenUi.minStr
                        color: "#000000"
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                }

                Row {
                    id: clockRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    Text {
                        text: lockScreenUi.hourStr
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                    Text {
                        text: ":"
                        color: lockScreenUi.cFg
                        opacity: 0.82
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -6
                    }
                    Text {
                        text: lockScreenUi.minStr
                        color: lockScreenUi.cFg
                        font.family: lockScreenUi.fontSans; font.pixelSize: clockFace.clockPx
                        font.weight: Font.Medium; font.letterSpacing: -3
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockScreenUi.dateStr
                color: "#c8f5f5f8"
                opacity: lockScreenRoot.uiVisible ? 0.72 : 1.0
                Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                font.family: lockScreenUi.fontSans; font.pixelSize: 12
                font.weight: Font.Medium; font.letterSpacing: 3.2
            }
        }

        // === 2. CLEAN NATIVE SENCIUM PASSWORD INPUT (1:1 WITH SDDM) ========
        Column {
            id: loginStack
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.53) + (lockScreenRoot.uiVisible ? 0 : 24)
            width: 240
            spacing: 10
            scale: lockScreenRoot.uiVisible ? 1.0 : 0.96
            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            visible: lockScreenRoot.uiVisible || opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 460; easing.type: Easing.OutExpo } }
            Behavior on scale { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockScreenUi.displayName
                color: lockScreenUi.cMuted
                font.family: lockScreenUi.fontSans; font.pixelSize: 13
                font.weight: Font.Medium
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
                    color: lockScreenUi.cSurface
                    border.width: 1
                    border.color: lockScreenUi.statusError
                                  ? lockScreenUi.cDanger
                                  : (pwInput.activeFocus ? lockScreenUi.cBorderFocus : lockScreenUi.cBorder)
                    clip: true
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    // Clean minimal progress line while authenticating
                    Item {
                        visible: lockScreenUi.authenticating
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        height: 2; clip: true
                        Rectangle {
                            width: 72; height: 2
                            color: lockScreenUi.cFg
                            SequentialAnimation on x {
                                running: lockScreenUi.authenticating
                                loops: Animation.Infinite
                                NumberAnimation { from: -76; to: pwBox.width + 8; duration: 820; easing.type: Easing.InOutCubic }
                            }
                        }
                    }

                    Text {
                        visible: pwInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 14
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Password")
                        color: lockScreenUi.cDim
                        font.family: lockScreenUi.fontSans; font.pixelSize: 13
                    }

                    TextInput {
                        id: pwInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: Text.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: lockScreenUi.cFg
                        selectionColor: "#48ffffff"
                        selectedTextColor: "#ffffff"
                        cursorVisible: lockScreenRoot.uiVisible && activeFocus && !lockScreenUi.authenticating
                        font.family: lockScreenUi.fontSans
                        font.pixelSize: 14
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
                }
            }

            // Quiet status / Caps Lock text
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: lockScreenUi.statusText.length > 0 || capsLockState.locked
                spacing: 10

                Text {
                    visible: capsLockState.locked
                    text: "CAPS LOCK"
                    color: lockScreenUi.cWarn
                    font.family: lockScreenUi.fontMono; font.pixelSize: 10; font.weight: Font.Medium
                    font.letterSpacing: 1
                }

                Text {
                    visible: lockScreenUi.statusText.length > 0
                    text: lockScreenUi.statusText
                    color: lockScreenUi.statusError ? "#f08c96" : lockScreenUi.cMuted
                    font.family: lockScreenUi.fontSans; font.pixelSize: 12
                }
            }
        }
    }
}
