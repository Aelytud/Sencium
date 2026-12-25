// Text field; `secret` hides the input and adds the eye button
import QtQuick
import "common"

FocusScope {
    id: field
    property alias text: input.text
    property alias input: input
    property string placeholder: ""
    property bool secret: false
    property bool failed: false
    signal accepted()

    implicitHeight: 28
    Plate {
        anchors.fill: parent
        fill: Theme.inset
        stroke: field.failed ? Theme.bad : (input.activeFocus ? Theme.ink : Theme.control)
    }

    TextInput {
        id: input
        property bool revealed: false
        anchors { left: parent.left; right: eye.visible ? eye.left : parent.right; margins: 8; verticalCenter: parent.verticalCenter }
        clip: true
        focus: true
        color: Theme.ink
        font.family: Theme.sans
        font.pixelSize: 13
        selectionColor: Theme.control
        selectByMouse: true
        echoMode: field.secret && !revealed ? TextInput.Password : TextInput.Normal
        inputMethodHints: field.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
        onAccepted: field.accepted()
        Accessible.name: field.placeholder
    }
    Label {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        visible: input.text === ""
        text: field.placeholder
        color: Theme.subtle
    }
    IconBtn {
        id: eye
        visible: field.secret
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        glyph: "eye"
        label: "Show password"
        onClicked: { input.revealed = !input.revealed; input.forceActiveFocus() }
    }
}
