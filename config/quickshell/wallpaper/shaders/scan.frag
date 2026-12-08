// Sencium — apply animation: a scan line runs down the screen; just above it
// the picture tears sideways in thin slices and splits its colours.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o scan.frag.qsb scan.frag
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

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    float line = easeOut(p) * 1.12 - 0.04;
    float behind = line - uv.y;                       // > 0: already revealed
    float reveal = smoothstep(-0.004, 0.004, behind);

    float live = 1.0 - smoothstep(0.85, 1.0, p);
    float zone = exp(-max(behind, 0.0) * 9.0) * live;  // strongest right at the line
    float slice = floor(uv.y * 90.0);
    float jitter = (hash(vec2(slice, floor(ubuf.time * 14.0))) - 0.5) * step(0.55, hash(vec2(slice, 7.0)));
    vec2 suv = uv + vec2(jitter * 0.06 * zone, 0.0);

    float split = 0.008 * zone;
    vec3 col;
    col.r = texture(source, clamp(suv - vec2(split, 0.0), 0.0, 1.0)).r;
    col.g = texture(source, clamp(suv, 0.0, 1.0)).g;
    col.b = texture(source, clamp(suv + vec2(split, 0.0), 0.0, 1.0)).b;

    // Faint scan lines over the fresh part, gone by the end
    col *= 1.0 - 0.18 * live * step(0.5, fract(uv.y * 240.0)) * zone;
    float glow = exp(-pow(behind / 0.006, 2.0)) * live;
    col += vec3(0.92, 0.93, 0.96) * glow;

    float alpha = clamp(reveal + glow, 0.0, 1.0);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
