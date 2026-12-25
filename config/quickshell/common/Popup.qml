// Background of a free-standing panel: one surface with a soft shadow
import QtQuick
import QtQuick.Effects

Item {
    property alias fill: plate.fill
    property alias radius: plate.radius
    RectangularShadow {
        anchors.fill: parent
        radius: Look.radius(plate.radius)
        offset.y: 4
        blur: 24
        color: "#80000000"
    }
    PanelPlate { id: plate }
}
