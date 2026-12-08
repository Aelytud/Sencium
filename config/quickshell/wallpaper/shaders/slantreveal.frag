// Sencium — apply animation: the new wallpaper opens in slanted strips.
//
// The screen is cut into parallelogram strips with the same slant as the
// switcher's tiles. Strips open from the middle outwards, each one wiping
// in from the top or the bottom in turn. The wiping edge glows and splits the
// colours a little; the whole image settles from a slight zoom.
//
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o slantreveal.frag.qsb slantreveal.frag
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

const float SKEW = 0.24;     // same slant as the switcher tiles
const float STRIPS = 9.0;
const float STAGGER = 0.42;  // how much later the outermost strip starts
const float EDGE = 0.012;    // softness of the wipe edge

float easeOut(float t) { return 1.0 - pow(1.0 - t, 3.0); }

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);

    // Slanted coordinate across the screen, 0..1
    float u = (uv.x * ubuf.aspect + SKEW * uv.y) / (ubuf.aspect + SKEW);
    float idx = floor(u * STRIPS);
    float local = fract(u * STRIPS);

    // Middle strips first
    float fromCenter = abs(idx + 0.5 - STRIPS * 0.5) / (STRIPS * 0.5);
    float lp = easeOut(clamp((p - fromCenter * STAGGER) / (1.0 - STAGGER), 0.0, 1.0));

    // Even strips wipe down, odd strips wipe up
    bool down = mod(idx, 2.0) < 0.5;
    float along = down ? uv.y : 1.0 - uv.y;
    float edge = along - lp * (1.0 + 2.0 * EDGE);
    float reveal = 1.0 - smoothstep(-EDGE, EDGE, edge);

    float live = 1.0 - smoothstep(0.85, 1.0, p);
    float glow = exp(-pow(edge / 0.018, 2.0)) * live * step(0.001, lp) * step(lp, 0.999);

    // Slight zoom that settles, plus a smear along the wipe right behind the edge
    float zoom = 1.0 + 0.07 * (1.0 - easeOut(p));
    vec2 suv = (uv - 0.5) / zoom + 0.5;
    float smear = exp(-max(0.0, -edge) * 22.0) * live * 0.035;
    suv.y += (down ? -smear : smear);

    // Colour split at the edge, sideways along the slant
    vec2 split = vec2(0.006, 0.0) * glow;
    vec3 col;
    col.r = texture(source, clamp(suv - split, 0.0, 1.0)).r;
    col.g = texture(source, clamp(suv, 0.0, 1.0)).g;
    col.b = texture(source, clamp(suv + split, 0.0, 1.0)).b;

    // Thin dark seams between strips while they open
    float seam = (1.0 - smoothstep(0.0, 0.012, local)) + smoothstep(0.988, 1.0, local);
    col *= 1.0 - seam * 0.7 * live;

    col += vec3(0.85, 0.87, 0.92) * glow * 0.55;

    float alpha = clamp(reveal + glow * 0.5, 0.0, 1.0);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
