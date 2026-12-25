// Sencium: one wedge of the fan switcher: an image clipped between two rays
// from the pivot, with an antialiased hairline along both.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wedge.frag.qsb wedge.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 imageRect;      // where the image sits, in item pixels
    vec4 detailRect;     // same for the full preview
    vec2 size;           // item size
    vec2 pivot;          // in item pixels
    float qt_Opacity;
    float fromAngle;
    float toAngle;
    float light;         // brightness of the image
    float lineWidth;
    float lineAlpha;
    float posterMix;     // 0 = thumbnail, 1 = full size still
    float detail;        // 0 = still, 1 = live preview
    vec2 shade;          // shadow along the from / to edge
    float glow;          // light along the inside of both edges
    float sweep;         // turning speed, -1..1
} ubuf;

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D detailSource;
layout(binding = 3) uniform sampler2D posterSource;

float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }

void main() {
    vec2 px = qt_TexCoord0 * ubuf.size;
    vec2 v = px - ubuf.pivot;
    float d0 = cross2(vec2(cos(ubuf.fromAngle), sin(ubuf.fromAngle)), v);
    float d1 = cross2(v, vec2(cos(ubuf.toAngle), sin(ubuf.toAngle)));
    float d = (ubuf.toAngle - ubuf.fromAngle) < 3.14159265 ? min(d0, d1) : max(d0, d1);
    if (ubuf.toAngle - ubuf.fromAngle > 6.2825) d = 1e4;

    float cover = clamp(d + 0.5, 0.0, 1.0);
    vec2 uv = clamp((px - ubuf.imageRect.xy) / ubuf.imageRect.zw, 0.0, 1.0);
    vec3 col = texture(source, uv).rgb;
    col = mix(col, texture(posterSource, uv).rgb, ubuf.posterMix);
    if (ubuf.detail > 0.0) {
        vec2 duv = clamp((px - ubuf.detailRect.xy) / ubuf.detailRect.zw, 0.0, 1.0);
        col = mix(col, texture(detailSource, duv).rgb, ubuf.detail);
    }
    col *= ubuf.light;

    // Shadows, light and the trail of a moving edge all widen with the distance
    // from the hub, like the wedges do
    float r = length(v);
    float e0 = max(d0, 0.0), e1 = max(d1, 0.0);
    float depth = 14.0 + 0.09 * r;
    col *= 1.0 - 0.62 * ubuf.shade.x * exp(-e0 / depth);
    col *= 1.0 - 0.62 * ubuf.shade.y * exp(-e1 / depth);
    float rim = exp(-min(e0, e1) / (6.0 + 0.02 * r));
    col += vec3(1.0) * (0.10 * ubuf.glow * rim);
    float speed = abs(ubuf.sweep);
    float behind = ubuf.sweep > 0.0 ? e0 : e1;
    float trail = speed * exp(-behind / (4.0 + 0.10 * speed * r));
    col = mix(col, vec3(1.0), 0.30 * trail);
    float line = (1.0 - clamp(d - ubuf.lineWidth + 0.5, 0.0, 1.0)) * min(1.0, ubuf.lineAlpha + 0.4 * speed);
    col = mix(col, vec3(1.0), line);
    fragColor = vec4(col, 1.0) * cover * ubuf.qt_Opacity;
}
