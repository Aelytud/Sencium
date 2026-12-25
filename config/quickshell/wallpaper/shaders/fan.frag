// Sencium: apply animation of the fan switcher: the selected wedge opens
// around its pivot until it covers the screen.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o fan.frag.qsb fan.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;      // 0 -> 1
    float aspect;        // width / height
    float time;          // free-running phase
    vec2 pivot;          // fraction of the screen
    float fromAngle;     // the wedge at progress 0
    float toAngle;
} ubuf;

layout(binding = 1) uniform sampler2D source;

const float PI = 3.14159265;

float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    vec4 tex = texture(source, uv);
    if (p >= 0.999) { fragColor = tex * ubuf.qt_Opacity; return; }

    // Starts and ends without a jolt
    float e = p * p * p * (p * (p * 6.0 - 15.0) + 10.0);
    float middle = (ubuf.fromAngle + ubuf.toAngle) * 0.5;
    float a0 = mix(ubuf.fromAngle, middle - PI, e);
    float a1 = mix(ubuf.toAngle, middle + PI, e);

    vec2 v = (uv - ubuf.pivot) * vec2(ubuf.aspect, 1.0);
    float d0 = cross2(vec2(cos(a0), sin(a0)), v);
    float d1 = cross2(v, vec2(cos(a1), sin(a1)));
    float d = (a1 - a0) < PI ? min(d0, d1) : max(d0, d1);

    float px = max(fwidth(v.y), 1e-5);
    float cover = clamp(d / px + 0.5, 0.0, 1.0);
    // A bright edge with light trailing behind it, strongest while it is fast
    float speed = 4.0 * p * (1.0 - p);
    float fade = 1.0 - smoothstep(0.75, 1.0, p);
    float line = (1.0 - clamp(d / px - 1.5, 0.0, 1.0)) * fade;
    float trail = exp(-max(d, 0.0) / (0.004 + 0.16 * speed * length(v))) * speed * fade;
    vec3 col = mix(tex.rgb, vec3(1.0), max(line, 0.38 * trail));
    fragColor = vec4(col, 1.0) * cover * ubuf.qt_Opacity;
}
