// Geometry of the fan, shared by the design and its apply animation.
// Angles are radians, clockwise from "right" (screen y points down).
.pragma library

var RAD = Math.PI / 180;
var middle = -31 * RAD;                 // where the selected wedge points

// Hub position as a fraction of the screen: equally far from left and bottom
function pivot(w, h) {
    var inset = 0.045;                  // of the screen width
    return Qt.vector2d(inset, 1 - inset * w / Math.max(1, h));
}

// Edge at `t` wedges from the selected one: wide around 0, narrow and even
// further out. Small lists get wider wedges so the circle always closes.
function offset(t, count) {
    var swell = 57 * RAD, s = 0.86;
    var half = Math.max(0.5, count / 2);
    var even = Math.max(8 * RAD, (Math.PI - swell * Math.tanh(half / s)) / half);
    var a = even * t + swell * Math.tanh(t / s);
    return Math.max(-Math.PI, Math.min(Math.PI, a));
}

// The same edge while the fan unfolds (p: 0 shut, 1 open): it swings in from
// below; the selected wedge opens first and pushes the others out in order.
function unfold(t, count, p) {
    var g = 1 - Math.pow(1 - Math.max(0, Math.min(1, p)), 3);
    var a = offset(t, count);
    return middle + 0.6 * (1 - g) + (g > 0 ? g * a / (g + 1.4 * (1 - g) * Math.abs(a)) : 0);
}

function edge(t, count) { return middle + offset(t, count); }

// Bounding box of a wedge on a w x h screen, or null when none of it shows
function bounds(px, py, a0, a1, w, h) {
    if (a1 - a0 < 0.0005) return null;
    var x0 = px, x1 = px, y0 = py, y1 = py;
    function add(x, y) {
        x0 = Math.min(x0, x); x1 = Math.max(x1, x);
        y0 = Math.min(y0, y); y1 = Math.max(y1, y);
    }
    function ray(a) {
        var c = Math.cos(a), s = Math.sin(a);
        var tx = c > 1e-6 ? (w - px) / c : (c < -1e-6 ? -px / c : Infinity);
        var ty = s > 1e-6 ? (h - py) / s : (s < -1e-6 ? -py / s : Infinity);
        var t = Math.min(tx, ty);
        add(px + c * t, py + s * t);
    }
    ray(a0); ray(a1);
    [[0, 0], [w, 0], [w, h], [0, h]].forEach(function (c) {
        var d = Math.atan2(c[1] - py, c[0] - px) - a0;
        d -= Math.floor(d / (2 * Math.PI)) * 2 * Math.PI;
        if (d <= a1 - a0) add(c[0], c[1]);
    });
    return Qt.rect(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2);
}
