// Median across the line, with separate thresholds to avoid flicker when
// animated letters or scrolling content pass through a mid-tone background.
function darkInk(grid, x, y, previous) {
    if (!grid?.length) return previous
    const row = Math.floor(y * grid.length)
    const col = Math.floor(x * grid[0].length)
    const samples = []
    for (let r = Math.max(0, row - 1); r <= Math.min(grid.length - 1, row + 1); r++)
        for (let c = Math.max(0, col - 2); c <= Math.min(grid[r].length - 1, col + 2); c++)
            samples.push(grid[r][c])
    samples.sort((a, b) => a - b)
    return samples[Math.floor(samples.length / 2)] > (previous ? 112 : 140)
}
