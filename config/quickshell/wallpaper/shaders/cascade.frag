// Sencium — apply animation: small tiles drop in from above, column by column,
// bottom row first, and bounce once when they land.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o cascade.frag.qsb cascade.frag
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

const float COLS = 22.0;

// How far above its row a tile still is: it falls from above the screen
// until t = 0.7, then makes one small hop.
float lift(float t, float row) {
    if (t < 0.7) return (1.0 - (t / 0.7) * (t / 0.7)) * (row + 2.0);
    return 0.3 * sin((t - 0.7) / 0.3 * 3.14159265);
}

float progressOf(vec2 id, float rows, float p) {
    float delay = (rows - 1.0 - id.y) / rows * 0.4 + hash(vec2(id.x, 5.0)) * 0.12 + hash(id) * 0.06;
    return clamp((p - delay) / 0.4, 0.0, 1.0);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    float rows = floor(COLS / ubuf.aspect + 0.5);
    vec2 g = uv * vec2(COLS, rows);
    float colI = floor(g.x);

    // Which tile is passing through this pixel? Tiles only ever sit above
    // their final row, so look downwards from here.
    float found = -1.0;
    float ft = 0.0;
    float fy = 0.0;
    for (int i = 0; i < 24; i++) {
        float k = floor(g.y) + float(i);
        if (k >= rows) break;
        float t = progressOf(vec2(colI, k), rows, p);
        float top = k - lift(t, k);
        if (t > 0.0 && g.y >= top && g.y < top + 1.0) { found = k; ft = t; fy = g.y - top; break; }
    }
    if (found < 0.0) { fragColor = vec4(0.0); return; }

    vec2 f = vec2(fract(g.x), fy);
    float gap = 0.05 * (1.0 - smoothstep(0.9, 1.0, ft));
    float inside = step(gap, f.x) * step(f.x, 1.0 - gap) * step(gap, f.y) * step(f.y, 1.0 - gap);

    vec2 suv = vec2(colI + f.x, found + f.y) / vec2(COLS, rows);
    vec3 col = texture(source, clamp(suv, 0.0, 1.0)).rgb;
    float live = 1.0 - smoothstep(0.85, 1.0, p);
    col += vec3(0.9) * smoothstep(0.6, 0.75, ft) * (1.0 - smoothstep(0.75, 1.0, ft)) * 0.5 * live;

    fragColor = vec4(col * inside, inside) * ubuf.qt_Opacity;
}
