// Outlines as SVG path strings
.pragma library

// Corner from (x1,y1) round the point (cx,cy) to (x2,y2)
function corner(kind, r, cx, cy, x1, y1, x2, y2, clockwise) {
    if (r <= 0 || kind === "square") return "L" + cx + "," + cy;
    var end = x2 + "," + y2;
    return "L" + x1 + "," + y1 + (kind === "cut" ? "L" + end : "A" + r + "," + r + " 0 0 " + (clockwise ? 1 : 0) + " " + end);
}

// A box
function box(w, h, r, kind) {
    var a = 0.5, x = w - 0.5, y = h - 0.5;
    r = kind === "square" ? 0 : Math.max(0, Math.min(r, w / 2 - 1, h / 2 - 1));
    return "M" + (a + r) + "," + a
        + corner(kind, r, x, a, x - r, a, x, a + r, true)
        + corner(kind, r, x, y, x, y - r, x - r, y, true)
        + corner(kind, r, a, y, a + r, y, a, y - r, true)
        + corner(kind, r, a, a, a, a + r, a + r, a, true) + "Z";
}

// A panel growing out of an edge at height `base`; `up` for one at the bottom.
// Sides that touch the screen edge (0 or `screen`) stay straight.
function bump(x0, x1, base, h, up, screen, r, kind) {
    if (h < 1) return "";
    var s = up ? -1 : 1, top = base + s * (h - 0.5), left = x0 > 0, right = x1 < screen;
    r = kind === "square" ? 0 : Math.min(r, h / 2 - 0.5);
    var a = left ? x0 + 0.5 : -1, b = right ? x1 - 0.5 : screen + 1;
    var d = "M" + (left ? a - r : a) + "," + base;
    if (left) d += corner(kind, r, a, base, a - r, base, a, base + s * r, !up);
    d += left ? corner(kind, r, a, top, a, top - s * r, a + r, top, up) : "L" + a + "," + top;
    d += right ? corner(kind, r, b, top, b - r, top, b, top - s * r, up) : "L" + b + "," + top;
    if (right) d += corner(kind, r, b, base, b, base + s * r, b + r, base, !up);
    else d += "L" + b + "," + base;
    return d;
}
