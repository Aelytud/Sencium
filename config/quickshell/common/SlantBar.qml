// A floating parallelogram bar holding a row of SlantButtons, Dividers and
// Meta labels. `focusedZone` brightens it while the keyboard is inside.
import QtQuick

Item {
    id: bar

    property bool focusedZone: false
    property real skew: 0.24
    property int padding: 28
    default property alias content: row.data
    readonly property int barH: 42
    readonly property real barSlant: barH * skew
    readonly property int coreW: row.implicitWidth + padding

    width: coreW + barSlant
    height: barH
    z: 15

    SlantFrame {
        skew: bar.skew
        fill: bar.focusedZone ? "#f00c0c11" : "#d808080c"
        stroke: bar.focusedZone ? "#80ffffff" : "#2affffff"
    }

    MouseArea { anchors.fill: parent }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
    }
}
