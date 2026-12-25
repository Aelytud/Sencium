import QtQuick

// Sample only on cover changes. Canvas can read remote MPRIS artwork as well
// as local image files. Late image loads cannot overwrite the current track.
Canvas {
    id: sample
    required property string source
    required property color fallback
    property string pending: ""
    property color tint: fallback
    width: 24
    height: 24
    opacity: 0

    function sync() {
        if (!available || pending === source) return
        if (pending) unloadImage(pending)
        pending = source
        tint = fallback
        if (pending && /^(https?|file):/.test(pending)) loadImage(pending, Qt.size(width, height))
    }
    onSourceChanged: sync()
    onAvailableChanged: sync()
    onImageLoaded: requestPaint()
    onPaint: {
        if (!pending || !isImageLoaded(pending)) return
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.drawImage(pending, 0, 0, width, height)
        const pixels = ctx.getImageData(0, 0, width, height).data
        const hues = Array(24).fill(0)
        for (let i = 0; i < pixels.length; i += 4) {
            const c = Qt.rgba(pixels[i] / 255, pixels[i+1] / 255, pixels[i+2] / 255, 1)
            if (c.hsvSaturation < 0.14 || c.hsvValue < 0.13) continue
            hues[Math.round(c.hsvHue * 24) % 24] += c.hsvSaturation * c.hsvValue
        }
        const best = Math.max(...hues)
        tint = best > 1 ? Qt.hsva(hues.indexOf(best) / 24, 0.4, 1, 1) : fallback
        ctx.clearRect(0, 0, width, height)
    }
}
