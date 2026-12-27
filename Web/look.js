// What Galaxian looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 1.25, knee: 0.35, gain: 0.7 };

export const backdrop = `void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w);
  float t = params.x, sectorScale = params.y;
  vec2 arena = level.xy;
  float sy = clamp(w.y / arena.y, 0.0, 1.0);
  vec3 col = vec3(0.0);
  if (int(level.z + 0.5) < 1) {
    col = mix(rockB.rgb, rockA.rgb, pow(sy, 1.35) * 0.55);
    float neb1 = fbm(vec2(w.x * 0.0028 + t * 0.004, w.y * 0.0028 + t * 0.012));
    float neb2 = fbm(vec2(w.x * 0.0052 - t * 0.003 + 7.1, w.y * 0.0048 + t * 0.020));
    float nebula = smoothstep(0.42, 0.85, neb1 * 0.65 + neb2 * 0.35);
    col += rockC.rgb * nebula * (0.14 + 0.08 * sectorScale);
    col += skyTop.rgb * smoothstep(0.55, 0.92, neb2) * 0.08;

    vec2 centre = vec2(arena.x * 0.68, -320.0);
    float radius = 460.0, pd = length(w - centre);
    if (pd < radius) {
      float rim = smoothstep(radius - 26.0, radius, pd);
      float shade = smoothstep(arena.x * 0.2, arena.x * 0.95, w.x);
      col = mix(col, mix(rockB.rgb * 0.6, skyTop.rgb * 0.22, rim) * (0.25 + 0.75 * shade), 0.75);
    } else {
      col += rockC.rgb * exp(-(pd - radius) * 0.045) * smoothstep(arena.x * 0.15, arena.x * 0.95, w.x) * 0.18;
    }

    for (int L = 0; L < 2; L++) {
      vec2 p = vec2(w.x, w.y + t * (L == 0 ? 12.0 : 28.0)) / (L == 0 ? 22.0 : 13.0);
      vec2 cell = floor(p);
      float h = hash21(cell + float(L) * 19.0);
      if (h < (L == 0 ? 0.045 : 0.025)) {
        vec2 o = vec2(hash21(cell + 4.0), hash21(cell + 9.0)) * 0.8 + 0.1;
        float d = length(fract(p) - o);
        float tw = 0.55 + 0.45 * sin(t * (1.2 + h * 8.0) + h * 30.0);
        col += mix(vec3(0.85, 0.92, 1.0), rockC.rgb, 0.35) * mstep(0.09, 0.0, d) * tw * (L == 0 ? 0.32 : 0.55);
      }
    }

    for (int i = 0; i < 6; i++) {
      vec4 lp = lightPos(i);
      if (lp.w <= 0.0) continue;
      float dist = length(lp.xy - w);
      if (dist > lp.z) continue;
      float att = 1.0 - dist / lp.z;
      col += lightCol(i).rgb * lp.w * att * att * 0.14;
    }
  }
  if (max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) col = vec3(0.0);
  colour = vec4(col, 1.0);
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) {          // BBC Micro: straight from the sprites
    colour = vec4(clamp(drawn(scene, uv).rgb + flash.rgb, 0.0, 1.0) * a.w, 1.0);
    return;
  }
  vec2 dir = uv - 0.5;
  float ca = 0.0005 * dot(dir, dir) * 4.0;
  vec3 col = vec3(drawn(scene, uv - dir * ca).r, drawn(scene, uv).g, drawn(scene, uv + dir * ca).b);
  col += drawn(bloom, uv).rgb * a.y + flash.rgb;
  col = aces(col * 1.05);
  col *= 1.0 - dot(dir, dir) * 0.45;
  col += (hash21(gl_FragCoord.xy + fract(a.z) * 91.0) - 0.5) * 0.012;
  colour = vec4(col * a.w, 1.0);
}`;
