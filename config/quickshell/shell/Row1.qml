// One line of a list: icon, text, quiet text on the right
import QtQuick
import "common"
import org.kde.kirigami as Kirigami

Item {
    id: row
    property var icon: null
    property string text: ""
    property string hint: ""
    property bool selected: false
    property bool dim: false
    property int inset: 10
    property int iconSize: 18
    property int fontSize: 13
    property alias containsMouse: mouse.containsMouse
    signal clicked()

    implicitHeight: 28
    Plate {
        anchors.fill: parent
        fill: row.selected ? Theme.active : (mouse.containsMouse ? Theme.hover : "transparent")
    }
    Kirigami.Icon {
        id: image
        visible: !!row.icon
        width: row.iconSize; height: row.iconSize
        anchors { left: parent.left; leftMargin: row.inset; verticalCenter: parent.verticalCenter }
        source: row.icon || ""
    }
    Label {
        anchors { left: image.visible ? image.right : parent.left; leftMargin: image.visible ? 9 : row.inset; right: hint.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        text: row.text
        color: row.dim ? Theme.subtle : Theme.ink
        font.pixelSize: row.fontSize
    }
    Label {
        id: hint
        anchors { right: parent.right; rightMargin: row.inset; verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, row.width * 0.42)
        text: row.hint
        color: Theme.subtle
        font.pixelSize: row.fontSize - 1
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; enabled: !row.dim; cursorShape: Qt.PointingHandCursor; onClicked: row.clicked() }
}
