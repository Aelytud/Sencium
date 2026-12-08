// Sencium Noir — Architectural OLED Glass Logout / Power Dialog
// Matches Sencium's SDDM Login, Lock Screen, and Application Launcher.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kirigami as Kirigami

Item {
    id: root
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    function sleepRequested() { root.suspendRequested(2) }
    function hibernateRequested() { root.suspendRequested(4) }

    readonly property var fontList: Qt.fontFamilies()
    readonly property string fontSans: fontList.indexOf("Geist") >= 0
                                       ? "Geist"
                                       : (fontList.indexOf("IBM Plex Sans") >= 0 ? "IBM Plex Sans" : "Sans")
    readonly property string fontMono: fontList.indexOf("MesloLGS Nerd Font") >= 0
                                       ? "MesloLGS Nerd Font"
                                       : (fontList.indexOf("Noto Sans Mono") >= 0 ? "Noto Sans Mono" : "Monospace")

    property real timeout: 30
    property real remainingTime: root.timeout
    property real introProgress: 0.0
    property int focusedIdx: 0

    readonly property bool showAllOptions: typeof sdtype === "undefined" || sdtype === ShutdownType.ShutdownTypeDefault

    readonly property var actions: {
        const list = []
        if (typeof canSuspend === "undefined" || canSuspend)
            list.push({ id: "sleep",    label: "Sleep",     key: "S", danger: false, run: () => root.sleepRequested() })
        if (typeof canReboot === "undefined" || canReboot)
            list.push({ id: "reboot",   label: "Reboot",    key: "R", danger: false, run: () => root.rebootRequested() })
        if (typeof canShutdown === "undefined" || canShutdown)
            list.push({ id: "halt",     label: "Shut Down", key: "P", danger: true,  run: () => root.haltRequested() })
        if (typeof canLogout === "undefined" || canLogout)
            list.push({ id: "logout",   label: "Log Out",   key: "L", danger: false, run: () => root.logoutRequested() })
        return list
    }

    NumberAnimation {
        running: true
        target: root
        property: "introProgress"
        from: 0.0; to: 1.0
        duration: 220
        easing.type: Easing.OutQuint
    }

    Timer {
        id: countDownTimer
        running: !root.showAllOptions
        repeat: true
        interval: 1000
        onTriggered: {
            root.remainingTime--
            if (root.remainingTime <= 0) {
                if (typeof sdtype !== "undefined" && sdtype === ShutdownType.ShutdownTypeReboot) root.rebootRequested()
                else if (typeof sdtype !== "undefined" && sdtype === ShutdownType.ShutdownTypeHalt) root.haltRequested()
                else root.logoutRequested()
            }
        }
    }

    // Atmospheric OLED scrim
    Rectangle {
        anchors.fill: parent
        color: "#b8040407"
        opacity: root.introProgress
        MouseArea { anchors.fill: parent; onClicked: root.cancelRequested() }
    }

    // Floating OLED glass power sheet
    Rectangle {
        id: dialogCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 64, 520)
        height: cardCol.implicitHeight + 48
        radius: 10
        color: "#e60a0a0f"
        border.width: 1
        border.color: "#2effffff"
        opacity: root.introProgress
        scale: 0.95 + 0.05 * root.introProgress
        focus: true

        Component.onCompleted: forceActiveFocus()

        Keys.onPressed: event => {
            const cnt = root.actions.length
            if (event.key === Qt.Key_Escape) { root.cancelRequested(); event.accepted = true }
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                if (cnt > 0) root.focusedIdx = (root.focusedIdx - 1 + cnt) % cnt
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                if (cnt > 0) root.focusedIdx = (root.focusedIdx + 1) % cnt
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (cnt > 0 && root.focusedIdx >= 0 && root.focusedIdx < cnt) root.actions[root.focusedIdx].run()
                event.accepted = true
            }
        }

        // Subtle vertical glass sheen
        Rectangle {
            anchors.fill: parent; radius: 10
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#14ffffff" }
                GradientStop { position: 0.4; color: "transparent" }
                GradientStop { position: 1.0; color: "#06ffffff" }
            }
        }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: cardCol
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 28; anchors.rightMargin: 28
            spacing: 20

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    implicitWidth: 9; implicitHeight: 16; color: "#fafafa"
                    transform: Matrix4x4 {
                        matrix: Qt.matrix4x4(1, -0.34, 0, 2,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                    }
                }
                Text {
                    text: "Session"
                    color: "#fafafa"
                    font.family: root.fontSans; font.pixelSize: 19; font.weight: Font.Bold
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: !root.showAllOptions
                    text: Math.max(0, Math.round(root.remainingTime)) + "s"
                    color: "#9a9aa8"
                    font.family: root.fontMono; font.pixelSize: 12
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: "#18ffffff" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: root.actions
                    Rectangle {
                        id: aTile
                        required property var modelData
                        required property int index
                        readonly property bool sel: index === root.focusedIdx
                        Layout.fillWidth: true
                        implicitHeight: 68
                        radius: 6
                        color: (sel || aMa.containsMouse)
                               ? (modelData.danger ? "#44ef4444" : "#22ffffff")
                               : "#14ffffff"
                        border.width: 1
                        border.color: (sel || aMa.containsMouse)
                                      ? (modelData.danger ? "#aaef4444" : "#66ffffff")
                                      : "#20ffffff"
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: aTile.modelData.label
                                color: aTile.modelData.danger && (aTile.sel || aMa.containsMouse) ? "#fecaca" : "#fafafa"
                                font.family: root.fontSans; font.pixelSize: 14; font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: aTile.modelData.key
                                color: "#888898"
                                font.family: root.fontMono; font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: aMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: root.focusedIdx = aTile.index
                            onClicked: aTile.modelData.run()
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "←/→ select  ·  enter confirm  ·  esc cancel"
                color: "#6e6e7c"
                font.family: root.fontMono; font.pixelSize: 10
            }
        }
    }
}
