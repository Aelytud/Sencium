// Administrator password prompt. It comes from the top edge, in its own window
// on the overlay layer so that it also shows above full-screen apps.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "common"

PanelWindow {
    id: win
    required property var flow
    readonly property int panelWidth: 400
    readonly property bool failed: flow?.failed ?? false
    readonly property real tall: body.implicitHeight
    readonly property int room: 32        // for the shadow
    property real p: 0

    anchors.top: true
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: panelWidth + 2 * room
    implicitHeight: Math.ceil(tall) + Theme.gap + room
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "sencium-auth"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    NumberAnimation on p { from: 0; to: 1; duration: Theme.open; easing.type: Easing.OutCubic }

    Item {
        id: sheet
        x: win.room; y: Theme.gap - Math.round((1 - win.p) * 12)
        width: win.panelWidth
        height: win.tall
        opacity: win.p
        Popup { anchors.fill: parent }
        FocusScope {
            focus: true
            anchors.fill: parent
            Keys.onEscapePressed: win.flow?.cancelAuthenticationRequest()
            Column {
                id: body
                x: 14
                width: win.panelWidth - 28
                topPadding: 12
                bottomPadding: 12
                spacing: 10
                Column {
                    width: parent.width
                    spacing: 3
                    Label { text: "Administrator password"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Label { width: parent.width; text: win.flow?.message ?? ""; color: Theme.muted; wrapMode: Text.Wrap; maximumLineCount: 5 }
                    Label { width: parent.width; text: win.flow?.actionId ?? ""; color: Theme.subtle; font.family: Theme.mono; font.pixelSize: 11 }
                }
                Field {
                    id: field
                    focus: true
                    width: parent.width
                    secret: !(win.flow?.responseVisible ?? false)
                    placeholder: (win.flow?.inputPrompt || "Password").replace(/:\s*$/, "")
                    failed: win.failed
                    onAccepted: if (text && win.flow?.isResponseRequired) { win.flow.submit(text); text = "" }
                }
                Item {
                    width: parent.width; height: 28
                    Label {
                        anchors { left: parent.left; right: buttons.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: win.flow?.supplementaryMessage || (win.failed ? "Wrong password, try again" : "")
                        color: win.failed || win.flow?.supplementaryIsError ? Theme.bad : Theme.muted
                    }
                    Row {
                        id: buttons
                        anchors.right: parent.right
                        spacing: 8
                        Btn { text: "Cancel"; onClicked: win.flow?.cancelAuthenticationRequest() }
                        Btn { primary: true; text: "Allow"; onClicked: field.accepted() }
                    }
                }
            }
        }
    }
}
