import QtQuick

Item {
    id: btn
    property string glyph: ""
    property string label: ""
    property bool filled: false
    property color color: mouse.containsMouse || activeFocus ? Theme.ink : Theme.muted
    signal clicked()
    implicitWidth: 26
    implicitHeight: 26
    Accessible.role: Accessible.Button
    Accessible.name: label
    Glyph { anchors.centerIn: parent; name: btn.glyph; filled: btn.filled; color: btn.color }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
}
