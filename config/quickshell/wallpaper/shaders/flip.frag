// Sencium — apply animation: slanted tiles flip over one after another in a
// diagonal sweep, the new wallpaper on their back.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o flip.frag.qsb flip.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;      // 0 -> 1
    float aspect;        // width / height
    float time;          // free-running phase
} ubuf;

layout(binding = 1) uniform sampler2D source;

float easeOut(float t) { return 1.0 - pow(1.0 - t, 3.0); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

const float SKEW = 0.24;
const float COLS = 10.0;
const float ROWS = 6.0;

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    float span = ubuf.aspect + SKEW;
    vec2 q = vec2((uv.x * ubuf.aspect + SKEW * uv.y) / span * COLS, uv.y * ROWS);
    vec2 id = floor(q);
    vec2 f = fract(q) - 0.5;

    float order = (id.x / COLS + id.y / ROWS) * 0.5;
    float t = clamp((p - order * 0.45 - hash(id) * 0.08) / 0.4, 0.0, 1.0);
    float sx = sin(t * 1.5707963);              // tile width while it turns

    // A little perspective: the far edge shrinks while the tile turns
    float side = f.x / max(sx * 0.5, 1e-4);     // -1..1 across the turning tile
    float sy = 1.0 - (1.0 - sx) * 0.18 * side;
    float inside = step(abs(f.x), sx * 0.5) * step(abs(f.y), 0.5 * sy);

    vec2 lq = id + 0.5 + vec2(f.x / max(sx, 1e-4), f.y / sy);
    float vy = lq.y / ROWS;
    vec2 suv = vec2((lq.x / COLS * span - SKEW * vy) / ubuf.aspect, vy);
    vec3 col = texture(source, clamp(suv, 0.0, 1.0)).rgb;

    float live = 1.0 - smoothstep(0.85, 1.0, p);
    col *= mix(0.35, 1.0, sx);
    col += vec3(0.9) * smoothstep(0.35, 0.5, abs(f.x) / max(sx, 1e-4)) * (1.0 - sx) * 0.6 * live;

    float alpha = inside * step(0.001, t);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
