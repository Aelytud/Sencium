// sencium — Nothing Network Widget
//
// Stil identisch zu den nothing-ram/cpu-Widgets: ndot-Font, #1a1a1a-Pill,
// Punktmatrix-Canvas.
//
// Zwei gestapelte Matrizen: oben Download, unten Upload. Die Skala passt
// sich automatisch dem beobachteten Maximum an — feste Mbit/s-Grenzen wären
// je nach Anschluss entweder ständig voll oder immer leer.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property int maxHistory: 40
    readonly property int intervalMs: 1000

    property real rxRate: 0     // Bytes/s
    property real txRate: 0
    property var rxHistory: []
    property var txHistory: []

    // Rollendes Maximum für die Skalierung, mit sinnvoller Untergrenze,
    // damit Rauschen bei Leerlauf die Matrix nicht vollständig füllt.
    property real scaleMax: 131072   // 128 KiB/s ~ 1 Mbit/s

    // Letzte Zählerstände zur Delta-Bildung
    property real _lastRx: -1
    property real _lastTx: -1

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
                root._handleNetDev(data.stdout || "");
            }
            disconnectSource(sourceName);
        }

        function refresh() {
            connectSource("cat /proc/net/dev");
        }
    }

    function _formatRate(bytesPerSec) {
        var bits = bytesPerSec * 8;
        if (bits >= 1000000000) return (bits / 1000000000).toFixed(1) + "G";
        if (bits >= 1000000)    return (bits / 1000000).toFixed(1) + "M";
        if (bits >= 1000)       return (bits / 1000).toFixed(0) + "K";
        return Math.round(bits) + "b";
    }

    function _handleNetDev(raw) {
        var lines = raw.split("\n");
        var rxSum = 0, txSum = 0;

        // Erste zwei Zeilen sind Kopfzeilen
        for (var i = 2; i < lines.length; i++) {
            var line = lines[i].trim();
            if (line === "")
                continue;

            var parts = line.split(":");
            if (parts.length < 2)
                continue;

            var iface = parts[0].trim();
            // Loopback und virtuelle Interfaces ausklammern, sonst zählt
            // lokaler Traffic doppelt und Docker-Bridges verfälschen alles.
            if (iface === "lo"
                || iface.indexOf("docker") === 0
                || iface.indexOf("veth") === 0
                || iface.indexOf("br-") === 0
                || iface.indexOf("virbr") === 0)
                continue;

            var fields = parts[1].trim().split(/\s+/);
            if (fields.length < 9)
                continue;

            rxSum += parseFloat(fields[0]);   // empfangene Bytes
            txSum += parseFloat(fields[8]);   // gesendete Bytes
        }

        if (root._lastRx >= 0) {
            var dt = root.intervalMs / 1000;
            // Bei Interface-Reset kann das Delta negativ werden
            var dRx = Math.max(0, rxSum - root._lastRx) / dt;
            var dTx = Math.max(0, txSum - root._lastTx) / dt;

            root.rxRate = dRx;
            root.txRate = dTx;

            var rh = root.rxHistory.slice();
            var th = root.txHistory.slice();
            rh.push(dRx);
            th.push(dTx);
            if (rh.length > root.maxHistory) rh.shift();
            if (th.length > root.maxHistory) th.shift();
            root.rxHistory = rh;
            root.txHistory = th;

            // Skala am Maximum der sichtbaren Historie ausrichten
            var peak = 131072;
            for (var j = 0; j < rh.length; j++) peak = Math.max(peak, rh[j]);
            for (var k = 0; k < th.length; k++) peak = Math.max(peak, th[k]);
            root.scaleMax = peak;
        }

        root._lastRx = rxSum;
        root._lastTx = txSum;
    }

    Timer {
        interval: root.intervalMs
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
                spacing: 8

                Row {
                    width: parent.width

                    Text {
                        text: "NET"
                        color: "#ffffff"
                        font.family: ndotFont.name
                        font.pixelSize: 12
                        font.letterSpacing: 3
                        font.weight: Font.Bold
                        opacity: 0.5
                        width: parent.width / 2
                    }

                    Text {
                        text: "\u2193 " + root._formatRate(root.rxRate)
                              + "  \u2191 " + root._formatRate(root.txRate)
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
                    height: parent.height - 28

                    Connections {
                        target: root
                        function onRxHistoryChanged() { chart.requestPaint() }
                    }

                    Component.onCompleted: requestPaint()

                    // Zeichnet eine Punktmatrix-Hälfte.
                    // flip=false: wächst nach oben (Download, obere Hälfte)
                    // flip=true:  wächst nach unten (Upload, untere Hälfte)
                    function drawMatrix(ctx, hist, yTop, hHalf, color, flip) {
                        var cols = root.maxHistory;
                        var rows = 5;
                        var dotR = 2.0;
                        var gapX = width / cols;
                        var gapY = hHalf / rows;

                        for (var col = 0; col < cols; col++) {
                            var idx = hist.length - cols + col;
                            var val = (idx >= 0 && idx < hist.length) ? hist[idx] : 0;
                            var norm = root.scaleMax > 0
                                       ? Math.min(1, val / root.scaleMax) : 0;
                            var lit = Math.round(norm * rows);

                            for (var row = 0; row < rows; row++) {
                                var cx = gapX * col + gapX / 2;
                                var cy = flip
                                    ? yTop + (gapY * row + gapY / 2)
                                    : yTop + hHalf - (gapY * row + gapY / 2);

                                ctx.beginPath();
                                ctx.arc(cx, cy, dotR, 0, Math.PI * 2);
                                ctx.fillStyle = row < lit
                                    ? color
                                    : "rgba(255,255,255,0.08)";
                                ctx.fill();
                            }
                        }
                    }

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);

                        var half = (height - 4) / 2;
                        // Download in Weiss, Upload im Nothing-Rot
                        drawMatrix(ctx, root.rxHistory, 0, half, "#ffffff", false);
                        drawMatrix(ctx, root.txHistory, half + 4, half, "#FF3B30", true);
                    }
                }
            }
        }
    }
}
