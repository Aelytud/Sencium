// Wallpaper Engine Store 16:9 Card in SW Switcher OLED Glass Style
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: wrap

    required property var itemData
    property bool selected: false
    property bool keyboardFocused: false
    property bool downloading: false
    property string dlMessage: ""
    property real dlPercent: -1
    property string metaText: ""

    property string fontSans: "Sans"
    property string fontMono: "Monospace"
    property color bgColor: "#0c0c10"
    property color footerColor: "#eb0d0d13"
    property color accentColor: "#fafafa"
    property color accentTextColor: "#09090b"
    property color fgColor: "#f4f4f5"
    property color dimColor: "#808092"
    property color borderColor: "#2effffff"
    property color borderHoverColor: "#88ffffff"

    readonly property bool hovered: cardMa.containsMouse
    readonly property bool activeCard: selected || keyboardFocused

    signal clicked()
    signal doubleClicked()

    scale: activeCard ? 1.032 : (hovered ? 1.012 : 1.0)
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    // Crisp outer luminous halo behind selected/focused card (instant visual lock)
    Rectangle {
        visible: wrap.activeCard
        anchors.fill: parent
        anchors.margins: -3
        radius: 4
        color: "transparent"
        border.width: 3
        border.color: wrap.keyboardFocused ? "#52ffffff" : "#34ffffff"
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: 2
        color: wrap.bgColor
        border.width: wrap.activeCard ? 2.5 : 1
        border.color: wrap.keyboardFocused
                      ? "#ffffff"
                      : (wrap.selected ? wrap.accentColor : (wrap.hovered ? wrap.borderHoverColor : wrap.borderColor))
        clip: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Clean 16:9 artwork stage
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Rectangle { anchors.fill: parent; color: wrap.bgColor }

                Item {
                    anchors.fill: parent
                    scale: wrap.activeCard ? 1.035 : (wrap.hovered ? 1.02 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    AnimatedImage {
                        anchors.fill: parent
                        source: wrap.itemData ? (wrap.itemData.preview_url || "") : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        playing: wrap.hovered || wrap.selected || wrap.keyboardFocused
                        paused: !(wrap.hovered || wrap.selected || wrap.keyboardFocused)
                        smooth: true
                        onStatusChanged: {
                            if (status === AnimatedImage.Ready && (wrap.hovered || wrap.selected || wrap.keyboardFocused)) {
                                playing = true
                                paused = false
                            }
                        }
                    }
                }

                // Contrast veil on unselected cards so the active card pops unmistakably
                Rectangle {
                    anchors.fill: parent
                    color: "#050508"
                    opacity: wrap.activeCard ? 0.0 : (wrap.hovered ? 0.06 : 0.28)
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                // Inner dark contrast hairline so the white selection border pops even on bright snow/white wallpapers!
                Rectangle {
                    visible: wrap.activeCard
                    anchors.fill: parent
                    anchors.margins: 2
                    color: "transparent"
                    border.width: 1
                    border.color: "#b8050508"
                }

                // Bottom edge gradient
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    height: 28
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: "#66000000" }
                    }
                }

                // Top-left APPROVED badge
                SlantedBadge {
                    visible: Boolean(wrap.itemData && wrap.itemData.approved)
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 7
                    text: "APPROVED"
                    dotColor: "#fafafa"
                    borderColor: "#70ffffff"
                    fontMono: wrap.fontMono
                    fontSize: 8
                }

                // Top-right INSTALLED / STEAM badge
                SlantedBadge {
                    visible: Boolean(wrap.itemData && (wrap.itemData.installed || wrap.itemData.steam_local))
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 7
                    text: wrap.itemData && wrap.itemData.installed ? "INSTALLED" : "STEAM"
                    dotColor: wrap.itemData && wrap.itemData.installed ? "#34d399" : wrap.accentColor
                    borderColor: wrap.itemData && wrap.itemData.installed ? "#7734d399" : "#55ffffff"
                    fontMono: wrap.fontMono
                    fontSize: 8
                }

                // Bottom-left 18+ or Non-Video badge
                Row {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.margins: 7
                    spacing: 4

                    SlantedBadge {
                        visible: Boolean(wrap.itemData && wrap.itemData.rating === "Mature")
                        text: "18+"
                        bgColor: "#d8140e24"
                        borderColor: "#88a78bfa"
                        textColor: "#ddd6fe"
                        fontMono: wrap.fontMono
                        fontSize: 8
                    }

                    SlantedBadge {
                        visible: Boolean(wrap.itemData && wrap.itemData.wp_type
                                 && wrap.itemData.wp_type !== "Video"
                                 && wrap.itemData.wp_type !== "Unknown")
                        text: wrap.itemData ? wrap.itemData.wp_type.toUpperCase() : ""
                        bgColor: "#d81a1408"
                        borderColor: "#77f59e0b"
                        textColor: "#fde68a"
                        fontMono: wrap.fontMono
                        fontSize: 8
                    }
                }

                // Live download progress overlay
                Rectangle {
                    visible: wrap.downloading
                    anchors.fill: parent
                    color: "#dc08080c"
                    Column {
                        anchors.centerIn: parent
                        spacing: 8
                        width: parent.width - 28
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: wrap.dlMessage || "Downloading…"
                            color: "#fafafa"
                            font.family: wrap.fontSans; font.pixelSize: 11; font.weight: Font.DemiBold
                        }
                        Rectangle {
                            width: parent.width; height: 2; color: "#28ffffff"; clip: true
                            Rectangle {
                                height: parent.height; color: wrap.accentColor
                                width: wrap.dlPercent >= 0
                                       ? parent.width * (wrap.dlPercent / 100.0)
                                       : parent.width * 0.42
                            }
                        }
                    }
                }
            }

            // SW Switcher Footer Strip — INVERTED crisp #fafafa/#09090b when selected!
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                color: wrap.activeCard ? wrap.accentColor : wrap.footerColor

                Rectangle {
                    visible: !wrap.activeCard
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: 1; color: "#1effffff"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 7

                    // Signature SW Switcher slanted selection bar
                    Rectangle {
                        visible: wrap.activeCard
                        Layout.preferredWidth: 4
                        Layout.preferredHeight: 12
                        color: wrap.accentTextColor
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.24, 0, 1.4,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: wrap.itemData ? (wrap.itemData.title || "") : ""
                        color: wrap.activeCard ? wrap.accentTextColor : wrap.fgColor
                        font.family: wrap.fontSans
                        font.pixelSize: 12
                        font.weight: wrap.activeCard ? Font.Bold : Font.Medium
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: wrap.metaText.length > 0
                        text: wrap.metaText
                        color: wrap.activeCard ? Qt.rgba(wrap.accentTextColor.r, wrap.accentTextColor.g, wrap.accentTextColor.b, 0.72) : wrap.dimColor
                        font.family: wrap.fontMono
                        font.pixelSize: 9
                        font.weight: wrap.activeCard ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }

        MouseArea {
            id: cardMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: wrap.clicked()
            onDoubleClicked: wrap.doubleClicked()
        }
    }
}
