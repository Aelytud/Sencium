// sencium — Nothing Disk Widget
//
// Style deliberately identical to Letaryat's nothing-ram/cpu widgets:
// ndot font, #1a1a1a pill, dot-matrix canvas.
//
// Difference from CPU/RAM: usage barely changes over time, so a history
// would just be a flat line. Instead the matrix fills column by column
// from the left — each column is a share of the total capacity.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    // Watched mount point — configurable, defaults to root
    property string mountPoint: plasmoid.configuration.mountPoint || "/"

    // Without this, the old value would stick around for up to 30s after
    // changing it in settings. The ready flag prevents the handler from
    // firing during initialization, before the data source exists yet.
    property bool _ready: false
    Component.onCompleted: root._ready = true

    onMountPointChanged: {
        if (!root._ready)
            return
        root.haveData = false
        ds.refresh()
    }

    property real usage: 0.0       // 0..1
    property real usedGiB: 0.0
    property real totalGiB: 0.0
    property bool haveData: false

    FontLoader {
        id: ndotFont
        source: Qt.resolvedUrl("../fonts/ndot.ttf")
    }

    P5Support.DataSource {
        id: ds
        engine: "executable"
        connectedSources: []

        onNewData: (sourceName, data) => {
            if (data && data["exit code"] === 0) {
                root._handleDf(data.stdout || "");
            }
            disconnectSource(sourceName);
        }

        function refresh() {
            // -P: POSIX format, avoids line wraps for long device names
            // -k: 1 KiB blocks, so the unit is fixed
            connectSource("df -Pk " + root.mountPoint);
        }
    }

    function _handleDf(raw) {
        var lines = raw.split("\n");
        if (lines.length < 2)
            return;

        // Line 1 is the header, line 2 is the data
        var cols = lines[1].trim().split(/\s+/);
        if (cols.length < 4)
            return;

        // Columns from `df -Pk`:
        // 0=Filesystem 1=1024-blocks 2=Used 3=Available 4=Capacity 5=Mounted
        var totalK = parseFloat(cols[1]);
        var usedK  = parseFloat(cols[2]);
        var availK = parseFloat(cols[3]);
        if (!(totalK > 0))
            return;

        // Percentage the same way df computes it: against used+available,
        // not against the raw size. Blocks reserved for root don't count as
        // available, otherwise the display would noticeably differ from
        // `df` (e.g. 3% instead of 47%).
        var denom = usedK + availK;
        root.usage = denom > 0 ? (usedK / denom) : 0;
        root.usedGiB = usedK / 1024 / 1024;
        root.totalGiB = totalK / 1024 / 1024;
        root.haveData = true;
    }

    Timer {
        // Usage changes slowly — 30s is enough and goes easy on IO
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ds.refresh()
    }

    fullRepresentation: Item {
        Layout.preferredWidth:  260
        Layout.preferredHeight: 130
        Layout.minimumWidth:    200
        Layout.minimumHeight:   100

        Rectangle {
            anchors.fill: parent
            anchors.margins: 10
            color: "#1a1a1a"
            radius: (width / height) >= 1.8 ? height / 2 : 18
            clip: true

            Column {
                anchors {
                    fill: parent
                    margins: 16
                }
                spacing: 10

                Row {
                    width: parent.width

                    Text {
                        text: "DISK"
                        color: "#ffffff"
                        font.family: ndotFont.name
                        font.pixelSize: 12
                        font.letterSpacing: 3
                        font.weight: Font.Bold
                        opacity: 0.5
                        width: parent.width / 2
                    }

                    Text {
                        text: root.haveData
                              ? Math.round(root.usage * 100) + "% ( "
                                + root.usedGiB.toFixed(1) + " / "
                                + root.totalGiB.toFixed(1) + " )"
                              : "--"
                        color: "#ffffff"
                        font.family: ndotFont.name
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignRight
                        width: parent.width / 2
                    }
                }

                Canvas {
                    id: chart
                    width: parent.width
                    height: parent.height - 30

                    Connections {
                        target: root
                        function onUsageChanged()    { chart.requestPaint() }
                        function onHaveDataChanged() { chart.requestPaint() }
                    }

                    Component.onCompleted: requestPaint()

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);

                        var cols = 40;
                        var rows = 10;
                        var dotR = 2.0;
                        var gapX = width  / cols;
                        var gapY = height / rows;

                        // How many dots are lit in total
                        var total = cols * rows;
                        var lit = Math.round(root.usage * total);

                        var fill = root.usage > 0.90 ? "#FF3B30"
                                 : root.usage > 0.75 ? "#FF9F0A"
                                 : "#ffffff";

                        for (var col = 0; col < cols; col++) {
                            for (var row = 0; row < rows; row++) {
                                // Fill column by column, bottom-left to top-right
                                var idx = col * rows + row;
                                var cx = gapX * col + gapX / 2;
                                var cy = height - (gapY * row + gapY / 2);

                                ctx.beginPath();
                                ctx.arc(cx, cy, dotR, 0, Math.PI * 2);
                                ctx.fillStyle = idx < lit
                                    ? fill
                                    : "rgba(255,255,255,0.08)";
                                ctx.fill();
                            }
                        }
                    }
                }
            }
        }
    }
}
