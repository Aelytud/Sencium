// Sencium — apply animation: the wallpaper assembles from glass shards. Each
// shard grows out of its own centre, turning into place, from the middle out.
// Compile: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o shards.frag.qsb shards.frag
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

const float CELLS = 6.0;

vec2 seed(vec2 id) { return id + 0.5 + (vec2(hash(id), hash(id + 17.3)) - 0.5) * 0.8; }

vec2 nearest(vec2 g) {
    vec2 b = floor(g);
    vec2 best = b;
    float bd = 1e9;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 id = b + vec2(float(i), float(j));
            vec2 d = g - seed(id);
            float dd = dot(d, d);
            if (dd < bd) { bd = dd; best = id; }
        }
    }
    return best;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(ubuf.progress, 0.0, 1.0);
    vec2 scale = vec2(ubuf.aspect, 1.0) * CELLS;
    vec2 g = uv * scale;
    vec2 id = nearest(g);
    vec2 c = seed(id);

    float d = length(c / scale - 0.5) * 1.3;
    float t = easeOut(clamp((p - d * 0.4 - hash(id + 3.1) * 0.18) / 0.42, 0.0, 1.0));

    // Map back into the shard as it was before it settled
    float s = mix(0.15, 1.0, t);
    float a = (1.0 - t) * (hash(id + 9.7) - 0.5) * 2.2;
    vec2 r = g - c;
    r = mat2(cos(a), sin(a), -sin(a), cos(a)) * r / s;
    vec2 q = c + r;
    float inside = (t > 0.999 || all(equal(nearest(q), id))) ? 1.0 : 0.0;

    vec3 col = texture(source, clamp(q / scale, 0.0, 1.0)).rgb;
    float live = 1.0 - smoothstep(0.85, 1.0, p);
    col += vec3(0.9) * (1.0 - t) * step(0.001, t) * 0.5 * live;

    float alpha = inside * smoothstep(0.0, 0.15, t);
    fragColor = vec4(col * alpha, alpha) * ubuf.qt_Opacity;
}
