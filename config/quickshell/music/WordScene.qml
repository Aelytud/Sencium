pragma ComponentBehavior: Bound
import QtQuick

// Whole-word compositions keep shaping and kerning intact.
Item {
    id: scene
    required property var entry
    required property real now
    required property real px
    required property string sans
    required property string serif
    required property string poster
    property color foreground: "#fafaff"
    required property color accent
    readonly property var words: entry ? entry.words : []
    readonly property int count: words.length
    readonly property int current: {
        let i = -1
        while (i + 1 < count && words[i + 1].s <= now) i++
        if (i >= 0 && words[i].holdFrom !== undefined && now >= words[i].e) return -1
        return i
    }
    required property string styleName

    // Calm mode and complex scripts keep Qt's whole-line shaping.
    Text {
        id: caption
        anchors.fill: parent
        readonly property bool outline: scene.styleName === "outline"
        readonly property bool minimal: scene.styleName === "thin"
        readonly property bool display: scene.styleName === "poster" || outline
        readonly property bool glitch: scene.styleName === "glitch"
        readonly property bool editorial: scene.styleName === "serif"
        textFormat: Text.StyledText
        text: {
            if (!visible) return ""
            const active = scene.current
            return scene.words.map((item, i) => {
                const raw = display || glitch ? item.w.toUpperCase() : item.w
                const word = raw.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
                return i === active ? '<font color="' + scene.accent + '">' + word + '</font>' : word
            }).join(" ")
        }
        color: outline ? "transparent" : scene.foreground
        style: outline ? Text.Outline : Text.Normal
        styleColor: scene.foreground
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.family: editorial ? scene.serif : display ? scene.poster : glitch ? "monospace" : scene.sans
        font.weight: minimal ? Font.Light : display ? Font.Black : Font.DemiBold
        font.italic: editorial
        font.letterSpacing: minimal ? scene.px * 0.07 : 0
        font.pixelSize: Math.round(scene.px * (display ? 1.36 : editorial ? 1.21 : 1.04))
        fontSizeMode: Text.Fit
        minimumPixelSize: 8
    }
}
