// Sencium — Ask AI: expanding opening ring of 5x5 ASCII glyphs.
//
// Compile: /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o asciifield.frag.qsb asciifield.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pulse;     // 0 .. 1 ring travelling outwards on open
    vec2 size;       // viewport pixels
    vec2 center;     // panel centre in 0..1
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

    vec2 dv = (cuv - ubuf.center) * vec2(aspect, 1.0);
    float d = length(dv * vec2(0.8, 1.6));

    float r = ubuf.pulse * 1.75;
    float wave = exp(-pow((d - r) / 0.055, 2.0));
    float trail = exp(-pow((r - d) / 0.14, 2.0)) * smoothstep(r + 0.01, r - 0.02, d) * 0.42;
    float env = smoothstep(0.0, 0.06, ubuf.pulse) * pow(max(0.0, 1.0 - ubuf.pulse), 1.35);
    float hole = smoothstep(0.10, 0.24, d);

    float v = clamp((wave + trail) * env * hole * (0.85 + 0.15 * hash(cell)), 0.0, 1.0);

    // Cell-local -1..1 (y up, as the bitmaps expect), taller than wide
    vec2 local = (fract(px / CELL) * 2.0 - 1.0) * vec2(1.0, -CELL.y / CELL.x);
    float on = glyph(glyphFor(v), local);

    vec3 col = mix(ubuf.fg.rgb, ubuf.accent.rgb, clamp(wave * 0.65, 0.0, 1.0));
    float alpha = on * clamp(v * 0.95, 0.0, 1.0);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
