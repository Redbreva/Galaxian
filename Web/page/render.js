// Draws the game's frames with WebGL 2. The shaders are the Mac game's Metal shaders, translated.
const FULL = `#version 300 es
out vec2 uv;                          // from the top left, as in Metal
void main() {
  vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
  uv = vec2(p.x, 1.0 - p.y);
}`;
const HEAD = `#version 300 es
precision highp float;
precision highp int;
in vec2 uv;
out vec4 colour;
// A picture drawn earlier: WebGL keeps those bottom row first.
vec4 drawn(sampler2D t, vec2 p) { return texture(t, vec2(p.x, 1.0 - p.y)); }
float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
`;
const BACKDROP = HEAD + `
uniform vec4 u[23];
#define cam u[0]
#define params u[1]
#define level u[2]
#define rockA u[3]
#define rockB u[4]
#define rockC u[5]
#define skyTop u[7]
float vnoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  float a = hash21(i), b = hash21(i + vec2(1, 0)), c = hash21(i + vec2(0, 1)), d = hash21(i + vec2(1, 1));
  vec2 w = f * f * (3.0 - 2.0 * f);
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
  return v;
}
void main() {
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
        // Metal's smoothstep(0.09, 0.0, d), written out: WebGL leaves reversed edges undefined.
        float e = clamp((0.09 - d) / 0.09, 0.0, 1.0);
        col += mix(vec3(0.85, 0.92, 1.0), rockC.rgb, 0.35) * e * e * (3.0 - 2.0 * e) * tw * (L == 0 ? 0.32 : 0.55);
      }
    }

    for (int i = 0; i < 6; i++) {
      vec4 lp = u[11 + i];
      if (lp.w <= 0.0) continue;
      float dist = length(lp.xy - w);
      if (dist > lp.z) continue;
      float att = 1.0 - dist / lp.z;
      col += u[17 + i].rgb * lp.w * att * att * 0.14;
    }
  }
  if (max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) col = vec3(0.0);
  colour = vec4(col, 1.0);
}`;
const SPRITE_V = `#version 300 es
layout(location = 0) in vec4 posSize;
layout(location = 1) in vec4 box;
layout(location = 2) in vec4 tint;
layout(location = 3) in vec4 extra;
uniform vec4 xform;
out vec2 uv;
out vec4 col;
void main() {
  vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1);
  vec2 local = (corner - 0.5) * posSize.zw;
  float c = cos(extra.x), s = sin(extra.x);
  vec2 p = vec2(local.x * c - local.y * s, local.x * s + local.y * c) + posSize.xy;
  gl_Position = vec4((p - xform.xy) * xform.zw, 0.0, 1.0);
  uv = vec2(mix(box.x, box.z, corner.x), mix(box.w, box.y, corner.y));
  col = tint;
}`;
const SPRITE_F = `#version 300 es
precision highp float;
in vec2 uv;
in vec4 col;
uniform sampler2D art;
out vec4 colour;
void main() { colour = texture(art, uv) * col; }`;
const PREFILTER = HEAD + `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec2 t = p.zw;
  vec3 c = drawn(src, uv + t * vec2(-0.5, -0.5)).rgb + drawn(src, uv + t * vec2(0.5, -0.5)).rgb
         + drawn(src, uv + t * vec2(-0.5, 0.5)).rgb + drawn(src, uv + t * vec2(0.5, 0.5)).rgb;
  c *= 0.25;
  float br = max(c.r, max(c.g, c.b)), knee = p.y;
  float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
  soft = soft * soft / (4.0 * knee + 1e-4);
  colour = vec4(min(c * max(soft, br - p.x) / max(br, 1e-4), vec3(60.0)), 1.0);
}`;
const DOWN = HEAD + `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec2 t = p.zw;
  vec3 c = drawn(src, uv + t * vec2(-1, -1)).rgb + drawn(src, uv + t * vec2(1, -1)).rgb
         + drawn(src, uv + t * vec2(-1, 1)).rgb + drawn(src, uv + t * vec2(1, 1)).rgb;
  colour = vec4(c * 0.125 + drawn(src, uv).rgb * 0.5, 1.0);
}`;
const UP = HEAD + `
uniform sampler2D src;
uniform vec4 p;
void main() {
  vec2 t = p.zw * p.x;
  vec3 c = drawn(src, uv).rgb * 4.0;
  c += (drawn(src, uv + t * vec2(-1, 0)).rgb + drawn(src, uv + t * vec2(1, 0)).rgb
      + drawn(src, uv + t * vec2(0, -1)).rgb + drawn(src, uv + t * vec2(0, 1)).rgb) * 2.0;
  c += drawn(src, uv + t * vec2(-1, -1)).rgb + drawn(src, uv + t * vec2(1, -1)).rgb
     + drawn(src, uv + t * vec2(-1, 1)).rgb + drawn(src, uv + t * vec2(1, 1)).rgb;
  colour = vec4(c / 16.0 * p.y, 1.0);
}`;
const COMPOSITE = HEAD + `
uniform sampler2D scene;
uniform sampler2D bloom;
uniform vec4 a;                       // mode, bloom strength, time, fade
uniform vec4 flash;
vec3 aces(vec3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
void main() {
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
// The Mac's screen texture turns light values into sRGB by itself; here it is done in a last step.
const PRESENT = HEAD + `
uniform sampler2D done;
void main() {
  vec3 c = texelFetch(done, ivec2(gl_FragCoord.xy), 0).rgb;
  colour = vec4(mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)), 1.0);
}`;

export function makeRenderer(canvas, art) {
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, powerPreference: 'high-performance' });
  if (!gl) throw new Error('This browser has no WebGL 2.');
  if (!gl.getExtension('EXT_color_buffer_float') && !gl.getExtension('EXT_color_buffer_half_float'))
    throw new Error('This graphics card cannot draw the game (no half-float pictures).');
  const aniso = gl.getExtension('EXT_texture_filter_anisotropic');

  function program(vs, fs) {
    const p = gl.createProgram();
    for (const [type, text] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, text);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s) || 'shader failed');
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p) || 'link failed');
    const at = {};
    return { use: () => gl.useProgram(p), at: n => at[n] ??= gl.getUniformLocation(p, n) };
  }
  const backdrop = program(FULL, BACKDROP), sprite = program(SPRITE_V, SPRITE_F), prefilter = program(FULL, PREFILTER),
    down = program(FULL, DOWN), up = program(FULL, UP), composite = program(FULL, COMPOSITE), present = program(FULL, PRESENT);

  function sampler(min, mag, sharp) {
    const s = gl.createSampler();
    gl.samplerParameteri(s, gl.TEXTURE_MIN_FILTER, min);
    gl.samplerParameteri(s, gl.TEXTURE_MAG_FILTER, mag);
    gl.samplerParameteri(s, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.samplerParameteri(s, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    if (sharp && aniso) gl.samplerParameterf(s, aniso.TEXTURE_MAX_ANISOTROPY_EXT, 4);
    return s;
  }
  const linear = sampler(gl.LINEAR, gl.LINEAR), nearest = sampler(gl.NEAREST, gl.NEAREST),
    mip = sampler(gl.LINEAR_MIPMAP_LINEAR, gl.LINEAR, true);

  const artTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, artTex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, art.width, art.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, art.pixels);
  gl.generateMipmap(gl.TEXTURE_2D);

  const empty = gl.createVertexArray(), quads = gl.createVertexArray(), buffer = gl.createBuffer();
  const STRIDE = 64, MAX = 24000;
  gl.bindVertexArray(quads);
  gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
  gl.bufferData(gl.ARRAY_BUFFER, STRIDE * MAX, gl.DYNAMIC_DRAW);
  for (let i = 0; i < 4; i++) { gl.enableVertexAttribArray(i); gl.vertexAttribDivisor(i, 1); }

  let targets = null, final = null;
  function target(w, h, format) {
    const tex = gl.createTexture(), fbo = gl.createFramebuffer();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texStorage2D(gl.TEXTURE_2D, 1, format, w, h);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('picture buffer refused');
    return { tex, fbo, w, h };
  }
  const drop = t => { gl.deleteTexture(t.tex); gl.deleteFramebuffer(t.fbo); };
  function ensure(w, h, W, H) {
    if (!targets || targets.scene.w !== w || targets.scene.h !== h) {
      if (targets) [targets.scene, ...targets.bloom].forEach(drop);
      const bloom = [];
      let bw = w >> 1, bh = h >> 1;
      for (let i = 0; i < 6; i++) {
        bloom.push(target(Math.max(1, bw), Math.max(1, bh), gl.RGBA16F));
        bw = Math.max(1, bw >> 1);
        bh = Math.max(1, bh >> 1);
      }
      targets = { scene: target(w, h, gl.RGBA16F), bloom };
    }
    if (!final || final.w !== W || final.h !== H) {
      if (final) drop(final);
      final = target(W, H, gl.SRGB8_ALPHA8);
    }
  }
  function picture(unit, tex, s) {
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.bindSampler(unit, s);
  }
  function whole() { gl.bindVertexArray(empty); gl.drawArrays(gl.TRIANGLES, 0, 3); }
  function sprites(first, count, xform, s) {
    if (!count) return;
    sprite.use();
    gl.uniform4fv(sprite.at('xform'), xform);
    picture(0, artTex, s);
    gl.bindVertexArray(quads);
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    for (let i = 0; i < 4; i++) gl.vertexAttribPointer(i, 4, gl.FLOAT, false, STRIDE, first * STRIDE + i * 16);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, count);
    gl.disable(gl.BLEND);
  }

  /// memory: the game's memory; each list is [address, count]; at: where the uniforms are.
  function draw(memory, lists, at) {
    const u = new Float32Array(memory, at, 36 + 92);
    const W = canvas.width, H = canvas.height;
    let [px, py, pw, ph] = u.subarray(12, 16);
    if (!(pw > 0)) { px = py = 0; pw = W; ph = H; }
    ensure(pw, ph, W, H);
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    let n = 0;
    const first = lists.map(([address, count]) => {
      const start = n;
      if (count) gl.bufferSubData(gl.ARRAY_BUFFER, n * STRIDE, new Uint8Array(memory, address, count * STRIDE));
      n += count;
      return start;
    });

    const { scene, bloom } = targets, mode = Math.round(u[16]);
    gl.bindFramebuffer(gl.FRAMEBUFFER, scene.fbo);
    gl.viewport(0, 0, pw, ph);
    gl.clearColor(0, 0, 0, 1);
    gl.clear(gl.COLOR_BUFFER_BIT);
    if (u[32]) {
      backdrop.use();
      gl.uniform4fv(backdrop.at('u'), u.subarray(36, 128));
      whole();
    }
    sprites(first[0], lists[0][1], u.subarray(0, 4), mode === 0 ? mip : nearest);
    sprites(first[1], lists[1][1], u.subarray(4, 8), mip);

    function pass(to, from, p, a, b) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, to.fbo);
      gl.viewport(0, 0, to.w, to.h);
      p.use();
      picture(0, from.tex, linear);
      gl.uniform4f(p.at('p'), a, b, 1 / from.w, 1 / from.h);
      whole();
    }
    if (u[17] > 0) {                  // the BBC picture has no glow, so skip the work
      pass(bloom[0], scene, prefilter, 1.25, 0.35);
      for (let i = 1; i < bloom.length; i++) pass(bloom[i], bloom[i - 1], down, 0, 0);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE);
      for (let i = bloom.length - 2; i >= 0; i--) pass(bloom[i], bloom[i + 1], up, 1, 0.7);
      gl.disable(gl.BLEND);
    }

    gl.bindFramebuffer(gl.FRAMEBUFFER, final.fbo);
    gl.viewport(0, 0, W, H);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.viewport(px, H - py - ph, pw, ph);
    composite.use();
    picture(0, scene.tex, linear);
    picture(1, bloom[0].tex, linear);
    gl.uniform1i(composite.at('scene'), 0);
    gl.uniform1i(composite.at('bloom'), 1);
    gl.uniform4fv(composite.at('a'), u.subarray(16, 20));
    gl.uniform4fv(composite.at('flash'), u.subarray(20, 24));
    whole();
    gl.viewport(0, 0, W, H);
    sprites(first[2], lists[2][1], u.subarray(8, 12), mip);

    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    present.use();
    picture(0, final.tex, nearest);
    whole();
  }
  return { gl, draw };
}
