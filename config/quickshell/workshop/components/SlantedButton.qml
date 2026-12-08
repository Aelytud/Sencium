// SW Switcher-styled Slanted Parallelogram Button / Tab / Pill (skew 0.24)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: btn

    property string text: ""
    property string prefixText: ""
    property string suffixText: ""
    property string badgeText: ""
    property color dotColor: "transparent"

    property bool active: false
    property bool focused: false
    property bool excluded: false
    property bool primary: false
    property bool danger: false
    property bool ghost: false
    property bool mono: false
    property bool enabled: true

    property real skew: 0.24
    property int padH: 22
    property int fontSize: 12
    property string fontSans: "Sans"
    property string fontMono: "Monospace"

    // Theme tokens (passed from shell or defaults matching SW Switcher OLED Glass)
    property color accentColor: "#fafafa"
    property color accentTextColor: "#09090b"
    property color fgColor: "#f4f4f5"
    property color mutedColor: "#b4b4c2"
    property color dimColor: "#747484"
    property color glassColor: "#d408080c"
    property color hoverColor: "#26ffffff"
    property color borderColor: "#33ffffff"
    property color borderStrongColor: "#99ffffff"

    readonly property bool hovered: ma.containsMouse && enabled
    readonly property real slant: height * skew

    signal clicked()
    signal rightClicked()

    implicitHeight: 30
    implicitWidth: Math.max(44, contentRow.implicitWidth + padH + slant)
    height: implicitHeight
    width: implicitWidth
    opacity: enabled ? 1.0 : 0.45

    readonly property color fillCol: {
        if (primary) return (hovered || focused) ? Qt.lighter(accentColor, 1.06) : accentColor
        if (active) return accentColor
        if (excluded) return (hovered || focused) ? "#38ef4444" : "#22ef4444"
        if (danger) return (hovered || focused) ? "#2cef4444" : "#14ef4444"
        if (ghost) return focused ? "#2cffffff" : (hovered ? hoverColor : "transparent")
        return focused ? "#2cffffff" : (hovered ? hoverColor : glassColor)
    }

    readonly property color strokeCol: {
        if (focused && !active && !primary) return "#ffffff"
        if (primary || active) return focused ? "#ffffff" : accentColor
        if (excluded) return hovered ? "#fca5a5" : "#99f87171"
        if (danger) return hovered ? "#f87171" : "#66ef4444"
        if (ghost) return hovered ? borderColor : "transparent"
        return hovered ? borderStrongColor : borderColor
    }

    readonly property color labelCol: {
        if (primary || active) return accentTextColor
        if (excluded || danger) return "#fecaca"
        if (hovered || focused) return fgColor
        return ghost ? mutedColor : fgColor
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: btn.fillCol
            strokeColor: btn.strokeCol
            strokeWidth: btn.focused ? 1.6 : ((btn.active || btn.primary) ? 1.2 : 1.0)
            joinStyle: ShapePath.BevelJoin
            startX: btn.slant + 0.5; startY: 0.5
            PathLine { x: btn.width - 0.5; y: 0.5 }
            PathLine { x: btn.width - btn.slant - 0.5; y: btn.height - 0.5 }
            PathLine { x: 0.5; y: btn.height - 0.5 }
            PathLine { x: btn.slant + 0.5; y: 0.5 }
        }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            visible: btn.dotColor.a > 0.01
            width: 6; height: 6; radius: 3
            color: btn.dotColor
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: btn.prefixText.length > 0
            text: btn.prefixText
            color: (btn.active || btn.primary) ? btn.accentTextColor : btn.dimColor
            font.family: btn.fontMono
            font.pixelSize: Math.max(9, btn.fontSize - 2)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: btn.text.length > 0
            text: btn.text
            color: btn.labelCol
            font.family: btn.mono ? btn.fontMono : btn.fontSans
            font.pixelSize: btn.fontSize
            font.weight: (btn.active || btn.primary || btn.hovered) ? Font.DemiBold : Font.Medium
            font.strikeout: btn.excluded
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: btn.badgeText.length > 0
            text: btn.badgeText
            color: (btn.active || btn.primary) ? btn.accentTextColor : btn.dimColor
            font.family: btn.fontMono
            font.pixelSize: Math.max(9, btn.fontSize - 2)
            font.weight: Font.Bold
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: btn.suffixText.length > 0
            text: btn.suffixText
            color: (btn.active || btn.primary) ? btn.accentTextColor : btn.dimColor
            font.family: btn.fontMono
            font.pixelSize: Math.max(9, btn.fontSize - 2)
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: btn.enabled
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) btn.rightClicked()
            else btn.clicked()
        }
    }
}
