// Sencium — apply animation: slanted strips slide in along their own slant,
// alternately from above and below, left to right, with a touch of motion blur.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o slide.frag.qsb slide.frag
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
const float STRIPS = 12.0;

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    float u = (uv.x * ubuf.aspect + SKEW * uv.y) / (ubuf.aspect + SKEW);
    float idx = floor(u * STRIPS);
    float local = fract(u * STRIPS);

    float t = clamp((p - idx / STRIPS * 0.4 - hash(vec2(idx, 2.0)) * 0.08) / 0.48, 0.0, 1.0);
    float e = 1.0 - pow(1.0 - t, 4.0);
    float dir = mod(idx, 2.0) < 0.5 ? 1.0 : -1.0;
    float off = (1.0 - e) * 1.15 * dir;          // how far the strip still has to go
    float speed = 4.0 * pow(1.0 - t, 3.0);       // derivative of e, for the blur

    // Moving along the strip keeps u constant: dx = -SKEW * dy / aspect
    vec2 along = vec2(-SKEW / ubuf.aspect, 1.0);
    vec2 suv = uv + along * off;
    float inside = step(0.0, suv.y) * step(suv.y, 1.0) * step(0.001, t);

    vec3 col = vec3(0.0);
    for (int i = 0; i < 5; i++) {
        float k = (float(i) / 4.0 - 0.5) * 0.03 * speed;
        col += texture(source, clamp(suv + along * k, 0.0, 1.0)).rgb;
    }
    col /= 5.0;

    float live = 1.0 - smoothstep(0.85, 1.0, p);
    float seam = (1.0 - smoothstep(0.0, 0.03, local)) + smoothstep(0.97, 1.0, local);
    col *= 1.0 - seam * 0.6 * live;
    float lead = dir > 0.0 ? suv.y : 1.0 - suv.y;          // leading edge glow
    col += vec3(0.9) * exp(-lead * 60.0) * (1.0 - e) * live;

    fragColor = vec4(col * inside, inside) * ubuf.qt_Opacity;
}
