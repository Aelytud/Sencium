// A floating bar holding a row of SlantButtons, Dividers and
// Meta labels. `focusedZone` brightens it while the keyboard is inside.
import QtQuick

Item {
    id: bar

    property bool focusedZone: false
    property int padding: 16
    default property alias content: row.data
    readonly property int barH: 34
    readonly property int coreW: row.implicitWidth + padding

    width: coreW
    height: barH
    z: 15

    PlateFill {
        fill: Look.surface
        stroke: bar.focusedZone ? "#80ffffff" : "transparent"
    }

    MouseArea { anchors.fill: parent }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
    }
}
