// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

float ridge(float2 p) {
    float n = vnoise(p) * 0.6 + vnoise(p * 2.1 + 3.7) * 0.4;
    return 1.0 - abs(n * 2.0 - 1.0);
}

// ---------------------------------------------------------------- deep-space starfield & cosmic nebula backdrop

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y depth/intensity (0..1), z world units per pixel, w sectorIndex
    float4 level;      // xy arena size, z displayMode (0=modern,1=crt,2=micro), w unused
    float4 rockA;      // nebula upper tint
    float4 rockB;      // deep void tint
    float4 rockC;      // accent nebula / rim glow tint
    float4 edge;       // arena rail colour
    float4 skyTop;     // secondary nebula / planet limb highlight
    float4 skyBottom;
    float4 cave;       // side panel colour
    float4 planet;     // xyz = planet centre x, y, radius
    float4 lightPos[6];
    float4 lightCol[6];
};

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    float t = u.params.x;
    float sectorScale = u.params.y;
    float2 arena = u.level.xy;
    int mode = int(u.level.z + 0.5);
    float sy = clamp(w.y / arena.y, 0.0, 1.0);

    float3 col;
    if (mode >= 1) {
        // Authentic 1979/1982 Galaxian pure jet-black space void
        col = float3(0.0);
    } else {
        // PS5-ready deep-space vista: void gradient + drifting cosmic nebula + distant planet limb
        col = mix(u.rockB.rgb, u.rockA.rgb, pow(sy, 1.35) * 0.55);

        float neb1 = fbm(float2(w.x * 0.0028 + t * 0.004, w.y * 0.0028 + t * 0.012));
        float neb2 = fbm(float2(w.x * 0.0052 - t * 0.003 + 7.1, w.y * 0.0048 + t * 0.020));
        float nebula = smoothstep(0.42, 0.85, neb1 * 0.65 + neb2 * 0.35);
        col += u.rockC.rgb * nebula * (0.14 + 0.08 * sectorScale);
        col += u.skyTop.rgb * smoothstep(0.55, 0.92, neb2) * 0.08;

        // Subtle curved distant horizon planet in the far lower deep
        float2 pCenter = float2(arena.x * 0.68, -320.0);
        float pRadius = 460.0;
        float pd = length(w - pCenter);
        if (pd < pRadius) {
            float rim = smoothstep(pRadius - 26.0, pRadius, pd);
            float shadow = smoothstep(arena.x * 0.2, arena.x * 0.95, w.x);
            float3 planetCol = mix(u.rockB.rgb * 0.6, u.skyTop.rgb * 0.22, rim) * (0.25 + 0.75 * shadow);
            col = mix(col, planetCol, 0.75);
        } else {
            float atmo = exp(-(pd - pRadius) * 0.045) * smoothstep(arena.x * 0.15, arena.x * 0.95, w.x);
            col += u.rockC.rgb * atmo * 0.18;
        }

        // Distant micro-starfield pinpoints
        for (int L = 0; L < 2; L++) {
            float sc = L == 0 ? 22.0 : 13.0;
            float2 p = float2(w.x, w.y + t * (L == 0 ? 12.0 : 28.0)) / sc;
            float2 cell = floor(p);
            float h = hash21(cell + float(L) * 19.0);
            if (h < (L == 0 ? 0.045 : 0.025)) {
                float2 o = float2(hash21(cell + 4.0), hash21(cell + 9.0)) * 0.8 + 0.1;
                float d = length(fract(p) - o);
                float tw = 0.55 + 0.45 * sin(t * (1.2 + h * 8.0) + h * 30.0);
                col += mix(float3(0.85, 0.92, 1.0), u.rockC.rgb, 0.35) * smoothstep(0.09, 0.0, d) * tw * (L == 0 ? 0.32 : 0.55);
            }
        }

        // Combat illumination scattering subtly across space haze
        for (int i = 0; i < 6; i++) {
            float4 lp = u.lightPos[i];
            if (lp.w <= 0.0) { continue; }
            float dist = length(lp.xy - w);
            if (dist > lp.z) { continue; }
            float att = 1.0 - dist / lp.z;
            col += u.lightCol[i].rgb * lp.w * att * att * 0.14;
        }
    }

    // Side panels outside the arena with a crisp illuminated border rail
    float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
    if (outside > 0.0) {
        float3 panel = u.cave.rgb * (0.85 + 0.15 * fbm(w * 0.02));
        float2 g = fract(w / 36.0);
        panel += u.edge.rgb * 0.045 * (step(g.x, 0.03) + step(g.y, 0.03));
        col = mix(col * 0.25, panel, smoothstep(0.0, 5.0, outside));
    }
    float rail = exp(-abs(outside) / 1.1) * 0.78 + (mode == 0 ? exp(-abs(outside) / 6.0) * 0.04 : 0.0);
    col += u.edge.rgb * rail;
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;   // centre xy, size zw
    float4 uv;        // u0 vTop u1 vBottom
    float4 color;     // premultiplied; alpha 0 = additive
    float4 extra;     // x rotation
};

struct SpriteU {
    float4 xform;     // xy camera, zw scale to NDC
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;      // x mode, y bloom strength, z time, w fade (0 = black)
    float4 res;    // xy output pixels, zw unused
    float4 flash;  // rgb flash colour * amount
    float4 shake;  // xy uv offset
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;
    float t = u.a.z;

    if (mode == 1) {
        // Arcade CRT: gentle barrel curvature
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.028, 0.04);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    if (mode == 2) {
        // BBC Micro: crisp un-dithered 8-bit colors straight from pixel-exact sprites & jet-black space
        float3 c = scene.sample(s, uv).rgb + u.flash.rgb;
        return float4(clamp(c, 0.0, 1.0) * u.a.w, 1.0);
    }

    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0005 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, uv).rgb;
    }
    float3 bl = bloom.sample(s, uv).rgb;
    col += bl * u.a.y;
    col += u.flash.rgb;

    col = aces(col * 1.05);
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.85 : 0.45);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 3.0) * 0.5 + 0.5;
        col *= 0.74 + 0.26 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.84, 0.84) : (m == 1 ? float3(0.84, 1.0, 0.84) : float3(0.84, 0.84, 1.0));
        col *= mask * 1.15;
    } else {
        // Subtle fine film grain
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.012;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
