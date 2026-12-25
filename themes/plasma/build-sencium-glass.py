#!/usr/bin/env python3
"""Builds the SVGs of the SenciumGlass Plasma style.

Run it after changing something here; it rewrites SenciumGlass/**/*.svgz,
except widgets/viewitem.svgz (hover and selection of icons and rows), which is
kept as it was.
Everything uses the colour classes of the active colour scheme, so the style
follows every Sencium theme, light ones included. What has to be seen at a
glance (selection, levels, focus) is drawn in the text colour, the one colour
that is readable on the background in all of them.

Plates are round with a hairline outline, like the Quickshell overlays; the
slider handle is an upright bar.
"""

import gzip
from pathlib import Path

OUT = Path(__file__).resolve().parent / "SenciumGlass"
TEXT, BACK = "ColorScheme-Text", "ColorScheme-Background"

# Placeholder colours; Plasma replaces this block with the active scheme
STYLE = """<style type="text/css" id="current-color-scheme">
.ColorScheme-Text { color:#f5f5f7; stop-color:#f5f5f7; }
.ColorScheme-Background { color:#121215; stop-color:#121215; }
.ColorScheme-NegativeText { color:#e14b5a; stop-color:#e14b5a; }
.ColorScheme-NeutralText { color:#f69c37; stop-color:#f69c37; }
</style>"""


class Svg:
    """Collects elements left to right; Plasma finds them by id."""

    def __init__(self):
        self.defs, self.body, self.x, self.h = [], [], 0, 0

    def add(self, name, w, h, content):
        self.body.append(f'<g id="{name}" transform="translate({self.x},0)">'
                         f'<rect width="{w}" height="{h}" fill="#000" opacity="0"/>{content}</g>')
        self.x += w + 4
        self.h = max(self.h, h)

    def hint(self, name, w=4, h=4):
        self.body.append(f'<rect id="{name}" x="{self.x}" y="0" width="{w}" height="{h}" fill="none"/>')
        self.x += max(w, 1) + 4

    def margins(self, prefix, left, top, right, bottom, kind="margin"):
        p = f"{prefix}-" if prefix else ""
        # 0 is not a valid size for an element
        for side, w, h in (("left", left, 4), ("right", right, 4), ("top", 4, top), ("bottom", 4, bottom)):
            self.hint(f"{p}hint-{side}-{kind}", w or 0.0001, h or 0.0001)

    def save(self, *names):
        svg = (f'<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" '
               f'width="{self.x}" height="{self.h}" viewBox="0 0 {self.x} {self.h}">\n<defs>\n{STYLE}\n'
               + "\n".join(self.defs) + "\n</defs>\n" + "\n".join(self.body) + "\n</svg>\n")
        for name in names:
            path = OUT / f"{name}.svgz"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(gzip.compress(svg.encode(), 9, mtime=0))


def paint(opacity, cls=TEXT):
    return f'class="{cls}" fill="currentColor" opacity="{opacity}"'


def rect(x, y, w, h, opacity, cls=TEXT):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" {paint(opacity, cls)}/>'


# Centre of the arc within the tile, in tile sizes
CORNERS = {"topleft": (1, 1), "topright": (0, 1), "bottomleft": (1, 0), "bottomright": (0, 0)}


def corner(name, c, fill, line, cls):
    cx, cy = (v * c for v in CORNERS[name])
    ex, ey = c - cx, c - cy    # the two outer edges
    turn = 1 if (cx > 0) == (cy > 0) else 0
    def arc(r, start, sweep):
        px, py = (cx, cy + (r if ey else -r)), (cx + (r if ex else -r), cy)
        a, b = (px, py) if start else (py, px)
        return a, b, f"A{r},{r} 0 0 {sweep} {b[0]},{b[1]}"
    body = ""
    a, b, path = arc(c, True, 1 - turn)
    if fill:
        body += f'<path d="M{cx},{cy}L{a[0]},{a[1]}{path}Z" {paint(fill, cls)}/>'
    if line:
        ia, ib, back = arc(c - 1, False, turn)
        body += f'<path d="M{a[0]},{a[1]}{path}L{ia[0]},{ia[1]}{back}Z" {paint(line)}/>'
    return body


def frame(svg, prefix, fill, line=0.0, size=6, cls=BACK, bar=None, mid=32):
    """A nine-part frame, `size` px round at the corners. `line` is the opacity of
    the 1 px outline, `bar` = (side, thickness, opacity) an accent along one side;
    a frame with nothing but a bar is a plain edge and stays square.
    Nothing may reach outside its tile, or Plasma scales it and seams show."""
    p = f"{prefix}-" if prefix else ""
    c = size
    for name, w, h in (("center", mid, mid), ("top", mid, c), ("bottom", mid, c), ("left", c, mid), ("right", c, mid),
                       ("topleft", c, c), ("topright", c, c), ("bottomleft", c, c), ("bottomright", c, c)):
        if "-" not in name and name in CORNERS and (fill or line):
            svg.add(p + name, w, h, corner(name, c, fill, line, cls))
            continue
        body = rect(0, 0, w, h, fill, cls) if fill else ""
        for side, t, opacity in [(e, 1, line) for e in ("top", "bottom", "left", "right") if line] + ([bar] if bar else []):
            if side not in name:
                continue
            inset = 1 if t == 1 and side in ("left", "right") else 0    # no double corner pixels
            top = inset if "top" in name else 0
            bottom = inset if "bottom" in name else 0
            body += {"top": rect(0, 0, w, t, opacity), "bottom": rect(0, h - t, w, t, opacity),
                     "left": rect(0, top, t, h - top - bottom, opacity),
                     "right": rect(w - t, top, t, h - top - bottom, opacity)}[side]
        svg.add(p + name, w, h, body)


def disc(r, opacity, cls=TEXT):
    return f'<circle cx="9" cy="9" r="{r}" {paint(opacity, cls)}/>'


def shadow(svg, s, strength):
    stops = "".join(f'<stop offset="{o}" stop-color="#000" stop-opacity="{round(strength * a, 4)}"/>'
                    for o, a in ((0, 1), (.28, .52), (.56, .2), (.8, .05), (1, 0)))
    m = 32
    for name, x1, y1, x2, y2 in (("top", 0, s, 0, 0), ("bottom", 0, 0, 0, s), ("left", s, 0, 0, 0), ("right", 0, 0, s, 0)):
        svg.defs.append(f'<linearGradient id="sh-{name}" gradientUnits="userSpaceOnUse" '
                        f'x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{stops}</linearGradient>')
        w, h = (m, s) if name in ("top", "bottom") else (s, m)
        svg.add(f"shadow-{name}", w, h, f'<rect width="{w}" height="{h}" fill="url(#sh-{name})"/>')
    for name, cx, cy in (("topleft", s, s), ("topright", 0, s), ("bottomleft", s, 0), ("bottomright", 0, 0)):
        svg.defs.append(f'<radialGradient id="sh-{name}" gradientUnits="userSpaceOnUse" '
                        f'cx="{cx}" cy="{cy}" r="{s}">{stops}</radialGradient>')
        svg.add(f"shadow-{name}", s, s, f'<rect width="{s}" height="{s}" fill="url(#sh-{name})"/>')
    svg.add("shadow-center", m, m, "")
    svg.margins("shadow", s, s, s, s)
    svg.margins("shadow", s, s, s, s, "inset")


def plate(alpha, margin, shade=None, thick=False, line=0.17):
    """A window background: frame, blur mask and shadow."""
    svg = Svg()
    svg.hint("hint-tile-center")
    frame(svg, "", alpha, line, size=12)
    svg.margins("", *[margin] * 4)
    svg.margins("", 0, 0, 0, 0, "inset")
    frame(svg, "mask", 1, size=12)
    if shade:
        shadow(svg, *shade)
    if thick:
        svg.add("thick-center", 32, 32, "")
        svg.margins("thick", 8, 8, 8, 8)
    return svg


def build():
    shade = (16, 0.38)
    plate(0.94, 8, shade).save("dialogs/background", "opaque/dialogs/background", "widgets/translucentbackground")
    plate(0.90, 8, shade).save("translucent/dialogs/background")
    plate(1, 8).save("solid/dialogs/background")
    plate(0.94, 10, shade).save("widgets/background")
    plate(0.90, 10, shade).save("translucent/widgets/background")
    plate(0.94, 4, (14, 0.3), thick=True).save("widgets/panel-background", "opaque/widgets/panel-background")
    plate(0.86, 4, (14, 0.3), thick=True).save("translucent/widgets/panel-background")
    plate(0.98, 7, (12, 0.34), line=0.24).save("widgets/tooltip", "translucent/widgets/tooltip")

    s = Svg()
    s.hint("hint-tile-center")
    for name, fill in (("normal", 0), ("pressed", 0.17), ("section", 0.05)):
        frame(s, name, fill, cls=TEXT, bar=("left", 3, 0.95) if name == "pressed" else None)
        s.margins(name, 8, 5, 8, 5)
    s.add("separator", 32, 1, rect(0, 0, 32, 1, 0.12))
    s.save("widgets/listitem")

    s = Svg()
    s.hint("hint-tile-center")
    for name, fill, line in (("normal", 0.07, 0.2), ("hover", 0, 0.6), ("pressed", 0.24, 0.6), ("focus", 0, 0.85),
                             ("toolbutton-hover", 0.12, 0), ("toolbutton-pressed", 0.22, 0), ("toolbutton-focus", 0, 0.85)):
        frame(s, name, fill, line, cls=TEXT)
        s.margins(name, 9, 6, 9, 6)
    frame(s, "shadow", 0)
    s.margins("shadow", 0, 0, 0, 0)
    s.save("widgets/button")

    s = Svg()
    s.hint("hint-tile-center")
    s.hint("hint-focus-over-base")
    frame(s, "base", 0.06, 0.22, cls=TEXT)
    s.margins("base", 10, 7, 10, 7)
    frame(s, "hover", 0, 0.45)
    frame(s, "focus", 0, 0.45, bar=("bottom", 2, 0.95))
    s.save("widgets/lineedit")

    s = Svg()
    s.hint("hint-tile-center")
    for name, fill, line in (("plain", 0, 0.14), ("sunken", 0.05, 0.12), ("raised", 0.08, 0.2)):
        frame(s, name, fill, line, cls=TEXT)
        s.margins(name, 6, 6, 6, 6)
    s.save("widgets/frame")

    s = Svg()
    s.add("horizontal-line", 32, 1, rect(0, 0, 32, 1, 0.12))
    s.add("vertical-line", 1, 32, rect(0, 0, 1, 32, 0.12))
    s.save("widgets/line")

    # Header and footer strips: only a hairline towards the content
    s = Svg()
    s.hint("hint-stretch-borders")
    frame(s, "header", 0, bar=("bottom", 1, 0.12))
    frame(s, "footer", 0, bar=("top", 1, 0.12))
    s.margins("", 8, 8, 8, 8)
    s.save("widgets/plasmoidheading")

    # Levels
    for axis in ("horizontal", "vertical"):
        s = Svg()
        s.hint("hint-tile-center", 2, 2)
        s.hint("hint-bar-size", 6, 6)
        frame(s, "bar-inactive", 0.2, cls=TEXT, size=3, mid=6)
        frame(s, "bar-active", 0.95, cls=TEXT, size=3, mid=6)
        s.save(f"widgets/bar_meter_{axis}")

    s = Svg()
    s.hint("hint-tile-center", 2, 2)
    s.hint("hint-handle-size", 18, 18)
    frame(s, "groove", 0.2, cls=TEXT, size=2, mid=4)
    frame(s, "groove-highlight", 0.95, cls=TEXT, size=2, mid=4)
    # An upright marker, with a rim to stand off the filled part
    marker = "M6,1H12V17H6Z"
    rim = f'<path d="{marker}" class="{BACK}" stroke="currentColor" stroke-width="4" fill="currentColor"/>'
    for axis in ("horizontal", "vertical"):
        turn = "" if axis == "horizontal" else ' transform="matrix(0 1 1 0 0 0)"'
        s.add(f"{axis}-slider-handle", 18, 18, f"<g{turn}>{rim}<path d=\"{marker}\" {paint(1)}/></g>")
        for state in ("hover", "focus"):
            s.add(f"{axis}-slider-{state}", 18, 18,
                  f'<g{turn}><path d="M4.5,0H13.5V18H4.5Z" {paint(1)}/></g>')
        s.add(f"{axis}-slider-shadow", 18, 18, "")
    s.save("widgets/slider")

    # On is a filled track, off a faint one; the outlined handle stands off both
    s = Svg()
    s.hint("hint-stretch-borders")
    s.hint("hint-bar-size", 36, 18)
    for name, opacity in (("inactive", 0.25), ("active", 0.95)):
        for part, w in (("left", 9), ("center", 18), ("right", 9)):
            shape = {"left": "M9,0A9,9 0 0 0 9,18Z", "center": "M0,0H18V18H0Z", "right": "M0,0A9,9 0 0 1 0,18Z"}[part]
            s.add(f"{name}-{part}", w, 18, f'<path d="{shape}" {paint(opacity)}/>')
    s.add("handle", 18, 18, disc(9, 1) + disc(7, 1, BACK))
    for state in ("hover", "focus", "pressed"):
        s.add(f"handle-{state}", 18, 18, disc(9, 1) + disc(6, 1, BACK))
    s.add("handle-shadow", 18, 18, "")
    s.save("widgets/switch")

    s = Svg()
    s.hint("hint-tile-center", 3, 3)
    s.hint("hint-scrollbar-size", 10, 10)
    for axis in ("vertical", "horizontal"):
        frame(s, f"background-{axis}", 0, size=3, mid=4)
        s.margins(f"background-{axis}", 1, 1, 1, 1, "inset")
    for name, opacity in (("slider", 0.35), ("mouseover-slider", 0.7), ("sunken-slider", 0.95)):
        frame(s, name, opacity, cls=TEXT, size=3, mid=4)
        s.margins(name, 2, 2, 2, 2, "inset")
    s.save("widgets/scrollbar")

    # Task manager: open apps get a short edge, the active one a full one
    s = Svg()
    s.hint("hint-tile-center")
    for prefix, side in (("", "bottom"), ("north-", "top"), ("east-", "right"), ("west-", "left"), ("south-", "bottom")):
        frame(s, f"{prefix}normal", 0, bar=(side, 2, 0.35))
        frame(s, f"{prefix}minimized", 0, bar=(side, 2, 0.14))
        frame(s, f"{prefix}hover", 0.1, cls=TEXT, bar=(side, 2, 0.7))
        frame(s, f"{prefix}focus", 0.14, cls=TEXT, bar=(side, 2, 1))
        frame(s, f"{prefix}attention", 0.3, cls="ColorScheme-NeutralText", bar=(side, 2, 1))
        frame(s, f"{prefix}progress", 0.22, cls=TEXT)
    s.margins("normal", 4, 4, 4, 4)
    for side in ("top", "bottom", "left", "right"):
        s.add(f"group-expander-{side}", 8, 8, '<path d="M4,1V7M1,4H7" class="ColorScheme-Text" stroke="currentColor" stroke-width="1.4"/>')
    s.save("widgets/tasks")


if __name__ == "__main__":
    build()
