import QtQuick

// Placeholder card while a tile (or a whole page) is still loading: the
// tile's own dark face with a soft light band sweeping across. `phase`
// is shared, `offset` staggers the band so a grid of them ripples.
Item {
    id: sk
    property real phase: 0
    property real offset: 0
    clip: true
    Rectangle { anchors.fill: parent; color: "#121217" }
    Rectangle {
        // phase runs to 1.6, so after each sweep the card rests a moment
        readonly property real p: Math.max(0, Math.min(1, sk.phase - sk.offset))
        width: Math.max(80, sk.width * 0.55)
        height: sk.height
        x: -width + (sk.width + width * 2) * p
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#00ffffff" }
            GradientStop { position: 0.5; color: "#12ffffff" }
            GradientStop { position: 1.0; color: "#00ffffff" }
        }
    }
}
