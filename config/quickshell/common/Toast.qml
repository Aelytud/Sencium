// Confirmation after an action.
// Set `text`; it shows while non-empty. `error` turns the marker red.
import QtQuick

Item {
    id: toast

    property string text: ""
    property bool error: false
    property string fontFamily: "Sans"

    readonly property int pillH: 38
    readonly property int coreW: toastRow.implicitWidth + 30

    visible: text.length > 0
    width: coreW
    height: pillH
    z: 120

    PlateFill {
        fill: Look.surface
        stroke: toast.error ? "#fafafa" : "transparent"
        strokeWidth: 1.2
    }

    Row {
        id: toastRow
        anchors.centerIn: parent
        spacing: 9
        Marker {
            color: toast.error ? "#fafafa" : "#fafafa"
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: toast.text
            color: "#fafafa"
            font.family: toast.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.letterSpacing: 0.2
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
