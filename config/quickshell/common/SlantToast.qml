// Slanted confirmation pill (same as the wallpaper switcher's).
// Set `text`; it shows while non-empty. `error` turns the marker red.
import QtQuick

Item {
    id: toast

    property string text: ""
    property bool error: false
    property string fontFamily: "Sans"
    property real skew: 0.24

    readonly property int pillH: 38
    readonly property real pillSlant: pillH * skew
    readonly property int coreW: toastRow.implicitWidth + 30

    visible: text.length > 0
    width: coreW + pillSlant
    height: pillH
    z: 120

    SlantFrame {
        skew: toast.skew
        fill: "#e80a0a0f"
        stroke: toast.error ? "#fafafa" : "#a8ffffff"
        strokeWidth: 1.2
    }

    Row {
        id: toastRow
        anchors.centerIn: parent
        spacing: 9
        SlantMarker {
            skew: toast.skew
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
