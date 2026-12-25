// Thin separator between groups inside a bar
import QtQuick

Item {
    width: 12
    height: 22
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: "#2effffff" }
}
