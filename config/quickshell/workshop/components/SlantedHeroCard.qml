// SW Switcher Zero-FBO Slanted Parallelogram Hero Card (exact SlantedBanner.qml technique)
// Used in Discover tab's Featured Spotlight Ribbon so the store shares the SW Switcher DNA.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Item {
    id: hero

    required property var itemData
    property bool selected: false
    property bool keyboardFocused: false
    property bool downloading: false
    property string dlMessage: ""
    property real dlPercent: -1

    property real cardW: 316
    property real cardH: 186
    property real skew: 0.24
    readonly property real localSlant: cardH * skew

    property string fontSans: "Sans"
    property string fontMono: "Monospace"
    property color accentColor: "#fafafa"
    property color accentTextColor: "#09090b"
    property string metaText: ""

    readonly property bool hovered: heroMa.containsMouse
    readonly property bool activeCard: selected || keyboardFocused

    signal clicked()
    signal doubleClicked()

    width: cardW + localSlant
    height: cardH

    scale: activeCard ? 1.036 : (hovered ? 1.012 : 1.0)
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // Subtle slanted drop shadow behind floating card
    Shape {
        anchors.fill: parent
        anchors.topMargin: 6
        anchors.bottomMargin: -6
        preferredRendererType: Shape.CurveRenderer
        opacity: hero.activeCard ? 0.65 : (hero.hovered ? 0.48 : 0.34)
        ShapePath {
            fillColor: "#88000000"
            strokeColor: "transparent"
            startX: hero.localSlant; startY: 0
            PathLine { x: hero.cardW + hero.localSlant; y: 0 }
            PathLine { x: hero.cardW; y: hero.cardH }
            PathLine { x: 0; y: hero.cardH }
            PathLine { x: hero.localSlant; y: 0 }
        }
    }

    // Outer luminous slanted halo on selected/focused card
    Shape {
        visible: hero.activeCard
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: hero.keyboardFocused ? "#50ffffff" : "#32ffffff"
            strokeWidth: 7.0
            joinStyle: ShapePath.BevelJoin
            startX: hero.localSlant + 0.5; startY: 0.5
            PathLine { x: hero.cardW + hero.localSlant - 0.5; y: 0.5 }
            PathLine { x: hero.cardW - 0.5; y: hero.cardH - 0.5 }
            PathLine { x: 0.5; y: hero.cardH - 0.5 }
            PathLine { x: hero.localSlant + 0.5; y: 0.5 }
        }
    }

    // Zero-FBO exact parallelogram clip (120fps rock-solid, upright artwork!)
    Item {
        width: hero.cardW
        height: hero.cardH
        clip: true

        transform: Matrix4x4 {
            matrix: Qt.matrix4x4(
                1, -hero.skew, 0, hero.localSlant,
                0,  1,         0, 0,
                0,  0,         1, 0,
                0,  0,         0, 1
            )
        }

        // Exact inverse shear -> 100% upright artwork & overlays
        Item {
            x: 0; y: 0
            width: hero.cardW + hero.localSlant
            height: hero.cardH

            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(
                    1, hero.skew, 0, -hero.localSlant,
                    0, 1,         0, 0,
                    0, 0,         1, 0,
                    0, 0,         0, 1
                )
            }

            Rectangle { anchors.fill: parent; color: "#101015" }

            Item {
                anchors.fill: parent
                scale: hero.activeCard ? 1.04 : (hero.hovered ? 1.02 : 1.0)
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                AnimatedImage {
                    anchors.fill: parent
                    source: hero.itemData ? (hero.itemData.preview_url || "") : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    playing: hero.hovered || hero.selected || hero.keyboardFocused
                    paused: !(hero.hovered || hero.selected || hero.keyboardFocused)
                    smooth: true
                    onStatusChanged: {
                        if (status === AnimatedImage.Ready && (hero.hovered || hero.selected || hero.keyboardFocused)) {
                            playing = true
                            paused = false
                        }
                    }
                }
            }

            // Contrast veil (lifts smoothly on selection like SlantedBanner.qml)
            Rectangle {
                anchors.fill: parent
                color: "#050508"
                opacity: hero.activeCard ? 0.0 : (hero.hovered ? 0.10 : 0.34)
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }

            // Bottom title strip (inverted crisp #fafafa bar when active!)
            Rectangle {
                visible: !hero.activeCard
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 68
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.45; color: "#8806060a" }
                    GradientStop { position: 1.0; color: "#e606060a" }
                }
            }

            Rectangle {
                visible: hero.activeCard
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 46
                color: hero.accentColor
            }

            // Live download overlay
            Rectangle {
                visible: hero.downloading
                anchors.fill: parent
                color: "#d408080c"
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    width: hero.cardW - 44
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: hero.dlMessage || "Downloading…"
                        color: "#fafafa"
                        font.family: hero.fontSans; font.pixelSize: 11; font.weight: Font.DemiBold
                    }
                    Rectangle {
                        width: parent.width; height: 2; color: "#28ffffff"; clip: true
                        Rectangle {
                            height: parent.height; color: hero.accentColor
                            width: hero.dlPercent >= 0 ? parent.width * (hero.dlPercent / 100.0) : parent.width * 0.42
                        }
                    }
                }
            }
        }

        MouseArea {
            id: heroMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: hero.clicked()
            onDoubleClicked: hero.doubleClicked()
        }
    }

    // Upright badges positioned safely inside parallelogram bounds
    Row {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 10
        anchors.leftMargin: Math.round(hero.localSlant) + 10
        spacing: 5

        SlantedBadge {
            visible: Boolean(hero.itemData && hero.itemData.approved)
            text: "APPROVED"
            dotColor: "#fafafa"
            borderColor: "#88ffffff"
            fontMono: hero.fontMono
        }

        SlantedBadge {
            visible: Boolean(hero.itemData && (hero.itemData.installed || hero.itemData.steam_local))
            text: hero.itemData && hero.itemData.installed ? "INSTALLED" : "STEAM"
            dotColor: hero.itemData && hero.itemData.installed ? "#34d399" : hero.accentColor
            borderColor: hero.itemData && hero.itemData.installed ? "#7734d399" : "#66ffffff"
            fontMono: hero.fontMono
        }
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: Math.round(hero.localSlant) + 14
        anchors.bottomMargin: 8
        spacing: 1

        Text {
            width: parent.width
            text: hero.itemData ? (hero.itemData.title || "") : ""
            color: hero.activeCard ? hero.accentTextColor : "#fafafa"
            font.family: hero.fontSans
            font.pixelSize: 13
            font.weight: hero.activeCard ? Font.Bold : Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            visible: text.length > 0
            width: parent.width
            text: hero.metaText
            color: hero.activeCard
                   ? Qt.rgba(hero.accentTextColor.r, hero.accentTextColor.g, hero.accentTextColor.b, 0.72)
                   : "#b4b4c4"
            font.family: hero.fontMono
            font.pixelSize: 10
            font.weight: hero.activeCard ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
        }
    }

    // Inner dark contrast hairline so white outline pops on bright wallpapers too
    Shape {
        visible: hero.activeCard
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: "#b8050508"
            strokeWidth: 4.4
            joinStyle: ShapePath.BevelJoin
            startX: hero.localSlant + 1.0; startY: 1.0
            PathLine { x: hero.cardW + hero.localSlant - 1.0; y: 1.0 }
            PathLine { x: hero.cardW - 1.0; y: hero.cardH - 1.0 }
            PathLine { x: 1.0; y: hero.cardH - 1.0 }
            PathLine { x: hero.localSlant + 1.0; y: 1.0 }
        }
    }

    // Razor-sharp screen-space CurveRenderer border
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: hero.keyboardFocused ? "#ffffff" : (hero.selected ? hero.accentColor : (hero.hovered ? "#99ffffff" : "#34ffffff"))
            strokeWidth: hero.activeCard ? 2.5 : 1.0
            joinStyle: ShapePath.BevelJoin
            startX: hero.localSlant + 0.5; startY: 0.5
            PathLine { x: hero.cardW + hero.localSlant - 0.5; y: 0.5 }
            PathLine { x: hero.cardW - 0.5; y: hero.cardH - 0.5 }
            PathLine { x: 0.5; y: hero.cardH - 0.5 }
            PathLine { x: hero.localSlant + 0.5; y: 0.5 }
        }
    }
}
