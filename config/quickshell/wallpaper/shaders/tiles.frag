// Sencium — apply animation: slanted tiles in the switcher's shape open one
// by one in a loose wave from the centre and flash as they land.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o tiles.frag.qsb tiles.frag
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
const float COLS = 12.0;
const float ROWS = 7.0;

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    vec2 q = vec2((uv.x * ubuf.aspect + SKEW * uv.y) / (ubuf.aspect + SKEW) * COLS, uv.y * ROWS);
    vec2 id = floor(q);
    vec2 f = fract(q) - 0.5;
    float d = length((id + 0.5) / vec2(COLS, ROWS) - 0.5) * 1.4;

    float t = easeOut(clamp((p - d * 0.3 - hash(id) * 0.25) / 0.4, 0.0, 1.0));
    float size = t * 0.5;
    float inside = max(abs(f.x), abs(f.y));
    float reveal = 1.0 - smoothstep(size - 0.01, size + 0.01, inside);
    reveal = max(reveal, step(0.999, t));

    // Tiles flash as they land
    vec3 col = texture(source, uv).rgb;
    float live = 1.0 - smoothstep(0.85, 1.0, p);
    float edge = (1.0 - smoothstep(0.0, 0.02, abs(inside - size))) * step(t, 0.999);
    col += vec3(0.9) * (t * (1.0 - t) * 0.6 + edge * 0.7) * live;

    float alpha = clamp(reveal + edge * 0.6 * live, 0.0, 1.0);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
