// Sencium — apply animation: a dot matrix grows from the centre until the
// dots merge into the wallpaper, like Nothing's glyph displays.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o dots.frag.qsb dots.frag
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

const float ROWS = 30.0;

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    vec2 g = vec2(uv.x * ubuf.aspect, uv.y) * ROWS;
    vec2 cell = floor(g) + 0.5;
    vec2 centre = vec2(ubuf.aspect, 1.0) * ROWS * 0.5;
    float d = length(cell - centre) / length(centre);

    // Each dot starts a little later the further out it is, then grows.
    float t = clamp((p - d * 0.5 - hash(cell) * 0.06) / 0.42, 0.0, 1.0);
    float r = easeOut(t) * 0.75;
    float dist = length(g - cell);
    float reveal = 1.0 - smoothstep(r - 0.05, r + 0.02, dist);
    reveal = max(reveal, step(0.999, t));

    vec3 col = texture(source, uv).rgb;
    float spark = t * (1.0 - t) * 4.0 * (1.0 - smoothstep(0.85, 1.0, p));
    col += vec3(0.9) * spark * 0.35;

    fragColor = vec4(col * reveal, reveal) * ubuf.qt_Opacity;
}
