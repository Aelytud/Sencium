// Sencium window switcher (Alt+Tab)
//
// Arranged like KDE's thumbnail grid: in the middle of the screen, live previews
// with the app icon on their lower edge and the title below. Alt+Tab, Shift, letting go and Esc are handled by KWin.
//
// Arrows / wheel  move            1 - 9   switch to that window
// Click           switch to it    Delete, middle click or the cross  close it
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible

        delegate: PlasmaCore.Dialog {
            location: PlasmaCore.Types.Floating
            backgroundHints: PlasmaCore.Dialog.NoBackground
            visible: true
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + Math.round((tabBox.screenGeometry.width - plate.width) / 2)
            y: tabBox.screenGeometry.y + Math.round((tabBox.screenGeometry.height - plate.height) / 2)

            mainItem: FocusScope {
                id: plate

                // The colours, font and marker of the bar (config/quickshell/shell/Theme.qml)
                readonly property color surface: "#121214"
                readonly property color inset: "#1b1b1e"
                readonly property color hover: "#242428"
                readonly property color active: "#313136"
                readonly property color ink: "#f5f5f5"
                readonly property color muted: "#a9a9ae"
                readonly property string sans: ["IBM Plex Sans", "Geist"].find(f => Qt.fontFamilies().includes(f)) || Kirigami.Theme.defaultFont.family
                readonly property int pad: 8
                readonly property int room: 32    // for the shadow
                readonly property int cellW: 288
                readonly property int cellH: Math.round((cellW - 24) * tabBox.screenGeometry.height / Math.max(1, tabBox.screenGeometry.width)) + 64
                readonly property int widest: Math.max(1, Math.floor((tabBox.screenGeometry.width * 0.9 - 2 * pad) / cellW))
                readonly property int tallest: Math.max(1, Math.floor((tabBox.screenGeometry.height * 0.8 - 2 * pad) / cellH))
                // One row while it fits, then the most even grid with the fewest gaps
                readonly property int columns: {
                    const n = list.count
                    if (n <= widest) return Math.max(1, n)
                    let best = widest
                    for (let c = widest; c >= 2 && c * c > n && Math.ceil(n / c) <= tallest; c--)
                        if (Math.ceil(n / c) * c - n < Math.ceil(n / best) * best - n) best = c
                    return best
                }
                readonly property int rows: Math.ceil(list.count / columns)
                readonly property int shownRows: Math.max(1, Math.min(rows, tallest))
                property real open: 0
                // A pointer that merely rests there must not mark a second window
                property bool pointerMoved: false
                property point pointerStart: Qt.point(-1, -1)
                HoverHandler {
                    onPointChanged: {
                        const at = point.position
                        if (!hovered || plate.pointerMoved) return
                        if (plate.pointerStart.x < 0) plate.pointerStart = at
                        else if (Math.abs(at.x - plate.pointerStart.x) + Math.abs(at.y - plate.pointerStart.y) > 6) plate.pointerMoved = true
                    }
                }

                focus: true
                width: columns * cellW + 2 * pad + 2 * room
                height: shownRows * cellH + 2 * pad + 2 * room
                clip: true
                NumberAnimation on open { from: 0; to: 1; duration: 130; easing.type: Easing.OutCubic }

                function move(step) {
                    const n = list.count
                    if (n > 0) tabBox.currentIndex = ((tabBox.currentIndex + step) % n + n) % n
                }
                function moveRow(step) {
                    const to = tabBox.currentIndex + step * columns
                    if (to >= 0 && to < list.count) tabBox.currentIndex = to
                    else if (step > 0 && Math.floor(tabBox.currentIndex / columns) < rows - 1) tabBox.currentIndex = list.count - 1
                }

                Keys.onPressed: event => {
                    const digit = event.key - Qt.Key_1
                    if (event.key === Qt.Key_Left) move(-1)
                    else if (event.key === Qt.Key_Right) move(1)
                    else if (event.key === Qt.Key_Up) moveRow(-1)
                    else if (event.key === Qt.Key_Down) moveRow(1)
                    else if (digit >= 0 && digit < Math.min(9, list.count)) tabBox.model.activate(digit)
                    else if (event.key === Qt.Key_Delete && list.currentItem?.closeable) tabBox.model.close(tabBox.currentIndex)
                    else return
                    event.accepted = true
                }

                Item {
                    id: sheet
                    width: parent.width
                    height: parent.height
                    opacity: plate.open

                    RectangularShadow {
                        anchors.fill: back
                        radius: back.radius
                        offset.y: 4
                        blur: 24
                        color: "#80000000"
                    }
                    Rectangle {
                        id: back
                        x: plate.room
                        y: plate.room
                        width: parent.width - 2 * plate.room
                        height: list.height + 2 * plate.pad
                        radius: 10
                        color: plate.surface
                    }

                    GridView {
                        id: list
                        x: plate.room + plate.pad
                        y: plate.room + plate.pad
                        width: plate.columns * plate.cellW
                        height: plate.shownRows * plate.cellH
                        cellWidth: plate.cellW
                        cellHeight: plate.cellH
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        model: tabBox.model
                        currentIndex: tabBox.currentIndex
                        highlightFollowsCurrentItem: false
                        onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
                        onCountChanged: positionViewAtIndex(currentIndex, GridView.Contain)

                        delegate: Item {
                            id: card
                            required property int index
                            required property var windowId
                            required property string caption
                            required property var icon
                            required property bool closeable
                            required property bool minimized
                            readonly property bool selected: index === tabBox.currentIndex
                            readonly property bool pointed: plate.pointerMoved && hover.hovered

                            width: plate.cellW
                            height: plate.cellH
                            Accessible.name: caption
                            Accessible.role: Accessible.ListItem

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 7
                                color: card.selected ? plate.active : card.pointed ? plate.hover : "transparent"
                            }
                            HoverHandler { id: hover }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: event => {
                                    if (event.button === Qt.LeftButton) tabBox.model.activate(card.index)
                                    else if (card.closeable) tabBox.model.close(card.index)
                                }
                            }

                            // An even field behind every window, whatever its shape
                            Rectangle {
                                id: stage
                                x: 12
                                y: 12
                                width: parent.width - 24
                                height: parent.height - 12 - 52
                                radius: 5
                                color: card.selected ? plate.surface : plate.inset
                                KWin.WindowThumbnail {
                                    // Whole window, never larger than it is
                                    readonly property real factor: Math.min(1, (parent.width - 12) / Math.max(1, implicitWidth),
                                                                            (parent.height - 12) / Math.max(1, implicitHeight))
                                    anchors.centerIn: parent
                                    width: implicitWidth * factor
                                    height: implicitHeight * factor
                                    wId: card.windowId
                                    opacity: card.minimized && !card.selected ? 0.6 : 1
                                }
                            }

                            Kirigami.Icon {
                                anchors.horizontalCenter: stage.horizontalCenter
                                anchors.verticalCenter: stage.bottom
                                anchors.verticalCenterOffset: -6
                                width: 40
                                height: 40
                                source: card.icon
                            }
                            Text {
                                x: 14
                                width: parent.width - 28
                                y: stage.y + stage.height + 17
                                horizontalAlignment: Text.AlignHCenter
                                text: card.caption
                                textFormat: Text.PlainText
                                color: card.selected ? plate.ink : plate.muted
                                font.family: plate.sans
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            // The same line as under the active app in the taskbar
                            Rectangle {
                                visible: card.selected
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 5
                                width: 24
                                height: 2
                                radius: 1
                                color: "#fafafa"
                            }

                            Rectangle {
                                visible: card.closeable && (card.selected || card.pointed)
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 9
                                width: 26
                                height: 26
                                radius: 6
                                color: cross.containsMouse ? "#5c5c62" : plate.hover
                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: plate.ink
                                    font.family: plate.sans
                                    font.pixelSize: 12
                                }
                                MouseArea {
                                    id: cross
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: tabBox.model.close(card.index)
                                }
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: list.count === 0
                        text: "No open windows"
                        color: plate.ink
                        font.family: plate.sans
                        font.pixelSize: 14
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    property real rest: 0
                    onWheel: wheel => {
                        rest += wheel.angleDelta.y || wheel.angleDelta.x
                        const steps = Math.trunc(rest / 120)
                        rest -= steps * 120
                        if (steps !== 0) plate.move(-steps)
                    }
                }
            }

            onSceneGraphError: () => {
                // Left empty on purpose: without a handler Qt aborts on a graphics reset
            }
        }
    }
}
