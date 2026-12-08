// SW Switcher-styled Slanted Parallelogram Checkbox Row
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

Item {
    id: chk

    property string label: ""
    property string hint: ""
    property bool checked: false
    property bool focused: false
    property bool negative: false       // true for "Hide ..." exclusion checkboxes
    property color checkAccent: "transparent" // optional override (e.g. violet for Mature)

    property string fontSans: "Sans"
    property string fontMono: "Monospace"
    property color accentColor: "#fafafa"
    property color accentTextColor: "#09090b"
    property color fgColor: "#f4f4f5"
    property color mutedColor: "#9c9caa"
    property color dimColor: "#686878"
    property color hoverColor: "#18ffffff"
    property color borderStrongColor: "#4dffffff"

    readonly property bool hovered: ma.containsMouse
    readonly property color effectiveAccent: {
        if (checkAccent.a > 0.01) return checkAccent
        if (negative) return "#f87171"
        return accentColor
    }

    signal toggled()
    signal focusEntered(Item item)

    onFocusedChanged: {
        if (focused) focusEntered(chk)
    }

    implicitHeight: 28
    height: implicitHeight

    // Subtle slanted row hover / keyboard focus highlight
    Shape {
        visible: chk.hovered || chk.focused
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: chk.focused ? "#28ffffff" : chk.hoverColor
            strokeColor: chk.focused ? "#bbffffff" : "transparent"
            strokeWidth: chk.focused ? 1.2 : 0
            joinStyle: ShapePath.BevelJoin
            startX: chk.height * 0.24 + 0.5; startY: 0.5
            PathLine { x: chk.width - 0.5; y: 0.5 }
            PathLine { x: chk.width - chk.height * 0.24 - 0.5; y: chk.height - 0.5 }
            PathLine { x: 0.5; y: chk.height - 0.5 }
            PathLine { x: chk.height * 0.24 + 0.5; y: 0.5 }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 9

        // Slanted parallelogram check box
        Item {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 14
            Layout.alignment: Qt.AlignVCenter

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: chk.checked ? chk.effectiveAccent : "transparent"
                    strokeColor: chk.checked ? chk.effectiveAccent : chk.borderStrongColor
                    strokeWidth: 1.1
                    joinStyle: ShapePath.BevelJoin
                    startX: 3.4; startY: 0.5
                    PathLine { x: 15.5; y: 0.5 }
                    PathLine { x: 12.6; y: 13.5 }
                    PathLine { x: 0.5; y: 13.5 }
                    PathLine { x: 3.4; y: 0.5 }
                }
            }

            Text {
                visible: chk.checked
                anchors.centerIn: parent
                text: chk.negative ? "×" : "✓"
                color: chk.negative ? "#09090b" : (chk.checkAccent.a > 0.01 ? "#09090b" : chk.accentTextColor)
                font.family: chk.fontMono
                font.pixelSize: chk.negative ? 11 : 9
                font.weight: Font.Bold
            }
        }

        Text {
            Layout.fillWidth: true
            text: chk.label
            color: chk.checked ? chk.fgColor : chk.mutedColor
            font.family: chk.fontSans
            font.pixelSize: 12
            font.weight: chk.checked ? Font.Medium : Font.Normal
            elide: Text.ElideRight
        }

        Text {
            visible: chk.hint.length > 0
            text: chk.hint
            color: chk.dimColor
            font.family: chk.fontMono
            font.pixelSize: 9
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chk.toggled()
    }
}
