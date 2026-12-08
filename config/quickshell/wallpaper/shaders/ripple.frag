// Sencium — apply animation: a ripple from the centre reveals the wallpaper.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o ripple.frag.qsb ripple.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;      // 0.0 -> 1.0 radial shockwave expansion
    float aspect;        // viewport width / height
    float time;          // continuous subtle fluid phase
} ubuf;

layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 center = vec2(0.5, 0.5);
    vec2 delta = qt_TexCoord0 - center;
    vec2 p = vec2(delta.x * ubuf.aspect, delta.y);

    float dist = length(p);
    // progress arrives linear; ease it out like the other animations
    float prog = 1.0 - pow(1.0 - clamp(ubuf.progress, 0.0, 1.0), 4.0);
    float maxRadius = length(vec2(0.5 * ubuf.aspect, 0.5)) + 0.16;

    // Gentle organic fluid modulation along the wavefront (settles cleanly to 0 at start & end)
    float angle = atan(p.y, p.x);
    float env = sin(clamp(prog, 0.0, 1.0) * 3.14159265);
    float organic = (
        sin(angle * 3.0 + ubuf.time * 2.2) * 0.011 +
        sin(angle * 5.0 - ubuf.time * 2.9 + 1.3) * 0.0065 +
        cos(angle * 8.0 + ubuf.time * 1.7) * 0.0035
    ) * env;

    float waveR = prog * maxRadius;
    float edge = (dist + organic) - waveR;

    // Reveal mask (1 inside the wavefront, 0 outside)
    float reveal = 1.0 - smoothstep(-0.022, 0.010, edge);

    // Start/end envelopes: ripples fade in and settle on the plain image
    float fadeStart = smoothstep(0.0, 0.07, prog);
    float fadeEnd = 1.0 - smoothstep(0.84, 1.0, prog);
    float strength = fadeStart * fadeEnd;

    // Damped liquid ripple train trailing just behind the leading wavefront
    float behind = max(0.0, -edge);
    float waveDecay = exp(-behind * 14.5) * step(edge, 0.018);
    float ripple = sin(behind * 50.0 - ubuf.time * 4.0) * waveDecay * strength;

    // Primary refractive glass lens crest right at the leading edge
    float crest = exp(-pow(edge / 0.026, 2.0)) * strength;

    vec2 dir = dist > 0.0001 ? normalize(delta) : vec2(0.0);
    vec2 refractOffset = dir * (ripple * 0.013 + crest * 0.018);

    // Delicate chromatic prism dispersion ONLY along the moving glass wavefront
    float ca = (crest * 0.0085 + abs(ripple) * 0.0035) * fadeEnd;
    vec2 uvR = clamp(qt_TexCoord0 - refractOffset - dir * ca, vec2(0.0), vec2(1.0));
    vec2 uvG = clamp(qt_TexCoord0 - refractOffset,            vec2(0.0), vec2(1.0));
    vec2 uvB = clamp(qt_TexCoord0 - refractOffset + dir * ca, vec2(0.0), vec2(1.0));

    vec3 col;
    col.r = texture(source, uvR).r;
    col.g = texture(source, uvG).g;
    col.b = texture(source, uvB).b;

    // Subtle specular glass highlight along the crest (monochrome Sencium OLED sheen)
    float rim = exp(-pow((edge + 0.003) / 0.011, 2.0)) * strength;
    col += vec3(0.30, 0.32, 0.36) * rim;

    // Premultiplied alpha output for clean blending over live Wayland desktop
    float alpha = clamp(reveal + rim * 0.24, 0.0, 1.0);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
