// Canvas.fillText shapes and rasterizes even a single character. Bake the
// small ASCII palette once and blit tinted cells from the CPU-side image.
function build(ctx, chars, colors, cellWidth, cellHeight, canvasWidth, canvasHeight) {
    const columns = Math.max(1, Math.min(chars.length, Math.floor(canvasWidth / cellWidth)))
    const rows = Math.ceil(chars.length / columns)
    const w = columns * cellWidth, h = rows * cellHeight * colors.length
    if (w > canvasWidth || h > canvasHeight) return null
    ctx.save()
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    for (let c = 0; c < colors.length; c++) {
        ctx.fillStyle = colors[c]
        for (let i = 0; i < chars.length; i++) {
            ctx.fillText(chars[i], (i % columns + 0.5)*cellWidth,
                         (c*rows + Math.floor(i/columns) + 0.5)*cellHeight)
        }
    }
    const image = ctx.getImageData(0, 0, w, h)
    ctx.clearRect(0, 0, w, h)
    ctx.restore()
    return {image, chars, columns, rows, cellWidth, cellHeight}
}
