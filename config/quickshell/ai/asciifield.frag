// Sencium — Ask AI: a full-screen field of ASCII glyphs.
//
// A slow plasma drawn in 5x5 bitmap glyphs (. : * o & 8 @ #). `energy` speeds
// it up and brightens it while the AI works, `pulse` sends a ring of glyphs
// out from the bar when an answer lands, and a few cells flicker red.
//
// Compile: /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o asciifield.frag.qsb asciifield.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float energy;    // 0 idle .. 1 working
    float pulse;     // 0 .. 1 ring travelling outwards, 1 = gone
    float glitch;    // 0 .. 1 short burst of noise
    vec2 size;       // pixels
    vec2 center;     // bar centre in 0..1
    vec4 fg;
    vec4 accent;
} ubuf;

const vec2 CELL = vec2(9.0, 12.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// 5x5 glyph bitmaps packed into ints (bit = x + 5 * y)
float glyph(int n, vec2 p) {
    p = floor(p * vec2(-4.0, 4.0) + 2.5);
    if (p.x < 0.0 || p.x > 4.0 || p.y < 0.0 || p.y > 4.0) return 0.0;
    int a = int(p.x + 5.0 * p.y);
    return float((n >> a) & 1);
}

int glyphFor(float v) {
    if (v > 0.86) return 11512810;  // #
    if (v > 0.76) return 13199452;  // @
    if (v > 0.66) return 15252014;  // 8
    if (v > 0.56) return 23385164;  // &
    if (v > 0.46) return 15255086;  // o
    if (v > 0.36) return 332772;    // *
    if (v > 0.26) return 65600;     // :
    if (v > 0.14) return 4096;      // .
    return 0;
}

void main() {
    vec2 px = qt_TexCoord0 * ubuf.size;
    vec2 cell = floor(px / CELL);
    vec2 cuv = (cell + 0.5) * CELL / ubuf.size;
    float aspect = ubuf.size.x / max(ubuf.size.y, 1.0);

    float t = ubuf.time * (0.35 + ubuf.energy * 1.4);
    vec2 q = vec2(cuv.x * aspect, cuv.y);
    float v = sin(q.x * 5.0 + t)
            + sin((q.y * 4.0 - t * 0.8) + sin(q.x * 3.0 + t * 0.6))
            + sin(length(q - vec2(aspect * 0.5, 0.5)) * 9.0 - t * 1.7)
            + sin((q.x + q.y) * 6.0 + t * 1.1);
    v = v * 0.125 + 0.5;

    // Quiet near the bar, fading out towards the screen edges
    vec2 dv = (cuv - ubuf.center) * vec2(aspect, 1.0);
    float d = length(dv * vec2(0.8, 1.6));
    float mask = smoothstep(0.18, 0.42, d) * (1.0 - smoothstep(0.9, 1.6, d));
    v *= mask * (0.55 + 0.45 * ubuf.energy);

    // Answer landed: a ring of dense glyphs runs outwards
    float r = ubuf.pulse * 1.7;
    float ring = exp(-pow((d - r) / 0.05, 2.0)) * (1.0 - ubuf.pulse) * step(0.001, ubuf.pulse);
    v = max(v, ring);

    // Glitch: whole rows jump to random glyphs for a moment
    float row = hash(vec2(cell.y, floor(ubuf.time * 30.0)));
    if (ubuf.glitch > 0.0 && row < ubuf.glitch * 0.35) v = hash(cell + floor(ubuf.time * 30.0));

    // Cell-local -1..1 (y up, as the bitmaps expect), taller than wide
    vec2 local = (fract(px / CELL) * 2.0 - 1.0) * vec2(1.0, -CELL.y / CELL.x);
    float on = glyph(glyphFor(v), local);

    // A few cells flicker in the accent colour
    float flick = step(0.993 - ubuf.energy * 0.012, hash(cell + floor(ubuf.time * 6.0)));
    vec3 col = mix(ubuf.fg.rgb, ubuf.accent.rgb, max(flick, ring * 0.6));
    float alpha = on * clamp(0.25 + v * 0.75, 0.0, 1.0) * (0.35 + 0.65 * max(flick, ring));
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
