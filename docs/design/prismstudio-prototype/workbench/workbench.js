/* ============================================================================
   PrismStudio workbench — interactive prototype.

   Everything here is real: parts move, waveguides route, undo works, the scene
   persists in localStorage, the timeline runs. The renderer is WebGL2 with its
   own shaders (one key light, PCF shadow map, ACES) so what you see is the same
   target Zagkit's renderer must hit.
   ========================================================================== */
(() => {
"use strict";

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const round = (v, p = 100) => Math.round(v * p) / p;
const uid = (p) => p + "_" + Math.random().toString(36).slice(2, 7);

/* ------------------------------------------------------------------ kinds -- */
const KIND = {
  substrate: { label: 'GeAsn plate',   group: 'Substrate', icon: 'plate',    mat: 'geasn-plate',   idx: '1.46', color: '#5b6169' },
  chamber:   { label: 'Execution chamber', group: 'Execution', icon: 'chamber', mat: 'sio2-glass', idx: '1.52', color: '#3d6b7a' },
  tile:      { label: 'SoM tile',      group: 'Memory',    icon: 'tile',     mat: 'som-crystal',   idx: '2.10', color: '#4a4460' },
  emitter:   { label: 'WDM emitter',   group: 'Emission',  icon: 'emitter',  mat: 'inp-ternary',   idx: '3.38', color: '#6a5535' },
  detector:  { label: 'MoS2 sensor',   group: 'Detection', icon: 'detector', mat: 'mos2-monolayer', idx: '2.85', color: '#58414c' }
};
const KINDS = Object.keys(KIND);

const DEFAULTS = {
  w: { substrate: 2.2, chamber: 2.6, tile: 2.8, emitter: 1.2, detector: 1.1 },
  h: { substrate: 0.16, chamber: 1.6, tile: 0.24, emitter: 1.35, detector: 0.36 },
  d: { substrate: 2.2, chamber: 2.8, tile: 2.8, emitter: 1.2, detector: 1.1 }
};

const LIBRARY = KINDS.map(k => ({
  kind: k,
  name: KIND[k].label,
  meta: k === 'emitter' ? 'C-band 1530–1560' : k === 'chamber' ? '4 ports' :
        k === 'detector' ? '1 port' : k === 'tile' ? 'memory plane' : 'structural'
}));

/* ------------------------------------------------------------- scene model -- */
function defaultScene() {
  const parts = [
    { id: 'base',  kind: 'substrate', name: 'GeAsn Base Plate',  x: 0,    y: 0.25, z: 0,    w: 10,  h: 0.5,  d: 7,    visible: true },
    { id: 'ch1',   kind: 'chamber',   name: 'Exec Chamber.1',    x: 0.3,  y: 1.30, z: 0,    w: 2.6, h: 1.6,  d: 2.8,  visible: true },
    { id: 'tile1', kind: 'tile',      name: 'SoM Tile.1',        x: 2.4,  y: 0.62, z: 2.0,  w: 2.8, h: 0.24, d: 2.8,  visible: true },
    { id: 'plate1',kind: 'substrate', name: 'GeAsn Plate.1',     x: -1.9, y: 0.58, z: 2.3,  w: 2.2, h: 0.16, d: 2.2,  visible: true },
    { id: 'plate2',kind: 'substrate', name: 'GeAsn Plate.2',     x: 1.3,  y: 0.58, z: -2.3, w: 2.2, h: 0.16, d: 2.2,  visible: true },
    { id: 'em1',   kind: 'emitter',   name: 'WDM Emitter.1',     x: -3.8, y: 1.18, z: -1.6, w: 1.2, h: 1.35, d: 1.2,  visible: true },
    { id: 'em2',   kind: 'emitter',   name: 'WDM Emitter.2',     x: -3.8, y: 1.18, z: 0.2,  w: 1.2, h: 1.35, d: 1.2,  visible: true },
    { id: 'em3',   kind: 'emitter',   name: 'WDM Emitter.3',     x: -3.8, y: 1.18, z: 2.0,  w: 1.2, h: 1.35, d: 1.2,  visible: true },
    { id: 'det1',  kind: 'detector',  name: 'MoS2 Sensor.1',     x: 4.3,  y: 0.68, z: -1.8, w: 1.1, h: 0.36, d: 1.1,  visible: true },
    { id: 'det2',  kind: 'detector',  name: 'MoS2 Sensor.2',     x: 4.3,  y: 0.68, z: 1.4,  w: 1.1, h: 0.36, d: 1.1,  visible: true }
  ];
  const links = [
    { id: 'w1', a: 'em1', b: 'ch1' },
    { id: 'w2', a: 'em2', b: 'ch1' },
    { id: 'w3', a: 'ch1', b: 'det1' },
    { id: 'w4', a: 'ch1', b: 'det2' }
  ];
  return { name: 'photo-pcu', parts, links };
}

const STORE_KEY = 'prismstudio.scene.v2';
function loadScene() {
  try {
    const raw = localStorage.getItem(STORE_KEY);
    if (!raw) return null;
    const data = JSON.parse(raw);
    if (!data || !Array.isArray(data.parts) || !data.parts.length) return null;
    return data;
  } catch (_) { return null; }
}

let db = loadScene() || defaultScene();

const S = {
  tool: 'select', sel: [], hover: null,
  shade: 'solid', grid: true, snap: true, snapStep: 0.25,
  placeKind: null, routeFrom: null, measure: null,
  expanded: new Set(['chamber']),
  collapsed: new Set(),
  playing: false, t: 0, pxPerPs: 14, span: 40,
  theme: localStorage.getItem('prismstudio.theme') || 'dark',
  stats: false, dirty: false,
  leftW: 196, rightW: 236
};
const part = (id) => db.parts.find(p => p.id === id);
const primary = () => (S.sel.length ? part(S.sel[S.sel.length - 1]) : null);
const visibleParts = () => db.parts.filter(p => p.visible);

/* ----------------------------------------------------------------- history -- */
const H = { stack: [], idx: -1, limit: 60 };
const snap = () => JSON.stringify({ name: db.name, parts: db.parts, links: db.links });
function pushHistory() {
  const s = snap();
  if (H.stack[H.idx] === s) return;
  H.stack = H.stack.slice(0, H.idx + 1);
  H.stack.push(s);
  if (H.stack.length > H.limit) H.stack.shift();
  H.idx = H.stack.length - 1;
  S.dirty = true;
  markDirty();
}
function undo() {
  if (H.idx <= 0) return toast('Nothing to undo', 'undo');
  H.idx--;
  db = JSON.parse(H.stack[H.idx]);
  S.sel = S.sel.filter(id => part(id));
  commit(); toast('Undo', 'undo');
}
function redo() {
  if (H.idx >= H.stack.length - 1) return toast('Nothing to redo', 'redo');
  H.idx++;
  db = JSON.parse(H.stack[H.idx]);
  S.sel = S.sel.filter(id => part(id));
  commit(); toast('Redo', 'redo');
}

/* -------------------------------------------------------------- validation -- */
function warningsFor(id) {
  const p = part(id); if (!p) return [];
  const out = [];
  if (p.kind === 'detector' && !db.links.some(l => l.a === p.id || l.b === p.id))
    out.push('Input port is unbound — no waveguide reaches this sensor.');
  if (p.kind === 'emitter' && !db.links.some(l => l.a === p.id || l.b === p.id))
    out.push('Output port is unbound — this emitter drives nothing.');
  if (p.kind === 'tile') {
    const base = db.parts.find(q => q.id === 'base');
    if (base && (Math.abs(p.x) + p.w / 2 > base.w / 2 || Math.abs(p.z) + p.d / 2 > base.d / 2))
      out.push('Exceeds substrate keep-out.');
  }
  return out;
}
function allWarnings() {
  const list = [];
  db.parts.forEach(p => warningsFor(p.id).forEach(text => list.push({ id: p.id, text })));
  return list;
}

/* ============================================================== renderer ==== */
const canvas = $('#gl');
const gl = canvas.getContext('webgl2', { antialias: true, alpha: true, premultipliedAlpha: false });

const VS = `#version 300 es
in vec3 aPos; in vec3 aNrm;
uniform mat4 uModel, uView, uProj, uLightVP;
out vec3 vW; out vec3 vN; out vec4 vLS;
void main(){
  vec4 w = uModel * vec4(aPos,1.0);
  vW = w.xyz; vN = mat3(uModel) * aNrm; vLS = uLightVP * w;
  gl_Position = uProj * uView * w;
}`;

const FS = `#version 300 es
precision highp float;
precision highp sampler2DShadow;
in vec3 vW; in vec3 vN; in vec4 vLS;
uniform vec3 uCam, uLightDir, uLightCol, uSky, uGround, uAlbedo, uSelCol;
uniform float uRough, uMetal, uAlpha, uGrid, uGridScale, uSelAmt, uXray;
uniform sampler2DShadow uShadow;
out vec4 frag;

float shadowAt(vec3 N){
  vec3 p = vLS.xyz / vLS.w * 0.5 + 0.5;
  if (p.z > 1.0 || p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) return 1.0;
  float bias = 0.0020 + 0.0035 * (1.0 - clamp(dot(N, normalize(uLightDir)), 0.0, 1.0));
  float s = 0.0;
  vec2 t = vec2(1.0/1024.0);
  for (int x = -1; x <= 1; x++)
    for (int y = -1; y <= 1; y++)
      s += texture(uShadow, vec3(p.xy + vec2(float(x), float(y)) * t * 1.2, p.z - bias));
  return s / 9.0;
}

void main(){
  vec3 N = normalize(vN);
  vec3 V = normalize(uCam - vW);
  if (uAlpha < 0.999 && dot(N, V) < 0.0) N = -N;
  vec3 L = normalize(uLightDir);
  float ndl = max(dot(N, L), 0.0);
  float sh = mix(1.0, shadowAt(N), 1.0 - uXray);
  vec3 amb = mix(uGround, uSky, N.y * 0.5 + 0.5);
  float rough = clamp(uRough, 0.05, 1.0);
  vec3 H = normalize(L + V);
  float spec = pow(max(dot(N, H), 0.0), mix(160.0, 12.0, rough)) * (1.0 - rough * 0.8);
  float fres = pow(1.0 - max(dot(N, V), 0.0), 4.0);

  vec3 col = uAlbedo * (amb + uLightCol * ndl * sh);
  col += uLightCol * spec * sh * mix(0.25, 1.8, uMetal);
  col += fres * uSky * mix(0.9, 0.22, rough) * (uAlpha < 0.999 ? 3.0 : 1.0);

  if (uGrid > 0.5) {
    vec2 q = vW.xz * uGridScale;
    vec2 g1 = abs(fract(q) - 0.5) / fwidth(q);
    float l1 = 1.0 - min(min(g1.x, g1.y), 1.0);
    vec2 g5 = abs(fract(q * 0.2) - 0.5) / fwidth(q * 0.2);
    float l5 = 1.0 - min(min(g5.x, g5.y), 1.0);
    float fade = 1.0 - smoothstep(15.0, 42.0, length(q));
    col *= mix(0.26, 1.0, fade);                       // recede into the background
    col += vec3(0.30, 0.38, 0.52) * (l1 * 0.085 + l5 * 0.20) * fade;
  }
  if (uSelAmt > 0.5) col = mix(col, uSelCol, 0.12) * 1.10;

  col = (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);
  col = pow(max(col, 0.0), vec3(1.0 / 2.2));
  float a = uAlpha + (1.0 - uAlpha) * fres * 0.85;
  frag = vec4(col, a);
}`;

const VSD = `#version 300 es
in vec3 aPos; uniform mat4 uModel, uLightVP;
void main(){ gl_Position = uLightVP * uModel * vec4(aPos, 1.0); }`;
const FSD = `#version 300 es
precision highp float; void main(){}`;

const VSL = `#version 300 es
in vec3 aPos; uniform mat4 uModel, uView, uProj;
void main(){ gl_Position = uProj * uView * uModel * vec4(aPos, 1.0); }`;
const FSL = `#version 300 es
precision highp float; uniform vec3 uColor; uniform float uAlpha; out vec4 frag;
void main(){ frag = vec4(uColor, uAlpha); }`;

function compile(type, src) {
  const s = gl.createShader(type);
  gl.shaderSource(s, src); gl.compileShader(s);
  if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s) + '\n' + src);
  return s;
}
function prog(vs, fs) {
  const p = gl.createProgram();
  gl.attachShader(p, compile(gl.VERTEX_SHADER, vs));
  gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fs));
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
  return p;
}
const pMain = prog(VS, FS);
const pDepth = prog(VSD, FSD);
const pLine = prog(VSL, FSL);

function cubeGeo() {
  const faces = [
    [[0,0,1],[[-1,-1,1],[1,-1,1],[1,1,1],[-1,1,1]]],
    [[0,0,-1],[[1,-1,-1],[-1,-1,-1],[-1,1,-1],[1,1,-1]]],
    [[1,0,0],[[1,-1,1],[1,-1,-1],[1,1,-1],[1,1,1]]],
    [[-1,0,0],[[-1,-1,-1],[-1,-1,1],[-1,1,1],[-1,1,-1]]],
    [[0,1,0],[[-1,1,1],[1,1,1],[1,1,-1],[-1,1,-1]]],
    [[0,-1,0],[[-1,-1,-1],[1,-1,-1],[1,-1,1],[-1,-1,1]]]
  ];
  const pos = [], nrm = [], idx = [];
  faces.forEach(([n, vs], i) => {
    vs.forEach(v => { pos.push(v[0]/2, v[1]/2, v[2]/2); nrm.push(n[0], n[1], n[2]); });
    const b = i * 4; idx.push(b, b+1, b+2, b, b+2, b+3);
  });
  return { pos: new Float32Array(pos), nrm: new Float32Array(nrm), idx: new Uint16Array(idx) };
}
function planeGeo() {
  return {
    pos: new Float32Array([-1,0,-1, 1,0,-1, 1,0,1, -1,0,1]),
    nrm: new Float32Array([0,1,0, 0,1,0, 0,1,0, 0,1,0]),
    idx: new Uint16Array([0,1,2, 0,2,3])
  };
}
function upload(g) {
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const pb = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, pb);
  gl.bufferData(gl.ARRAY_BUFFER, g.pos, gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);
  const nb = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, nb);
  gl.bufferData(gl.ARRAY_BUFFER, g.nrm, gl.STATIC_DRAW);
  gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 0, 0);
  const ib = gl.createBuffer();
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, g.idx, gl.STATIC_DRAW);
  gl.bindVertexArray(null);
  return { vao, count: g.idx.length };
}
const CUBE = upload(cubeGeo());
const PLANE = upload(planeGeo());

const EDGES = (() => {
  const c = [[-1,-1,-1],[1,-1,-1],[1,-1,1],[-1,-1,1],[-1,1,-1],[1,1,-1],[1,1,1],[-1,1,1]];
  const e = [[0,1],[1,2],[2,3],[3,0],[4,5],[5,6],[6,7],[7,4],[0,4],[1,5],[2,6],[3,7]];
  const pos = [], idx = [];
  e.forEach(([a, b]) => {
    idx.push(pos.length / 3, pos.length / 3 + 1);
    pos.push(c[a][0]/2, c[a][1]/2, c[a][2]/2, c[b][0]/2, c[b][1]/2, c[b][2]/2);
  });
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const vb = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, vb);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(pos), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);
  const ib = gl.createBuffer();
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);
  gl.bindVertexArray(null);
  return { vao, count: idx.length };
})();

/* shadow map */
const SHADOW = 1024;
const shadowTex = gl.createTexture();
gl.bindTexture(gl.TEXTURE_2D, shadowTex);
gl.texImage2D(gl.TEXTURE_2D, 0, gl.DEPTH_COMPONENT24, SHADOW, SHADOW, 0, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, null);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
const shadowFbo = gl.createFramebuffer();
gl.bindFramebuffer(gl.FRAMEBUFFER, shadowFbo);
gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, shadowTex, 0);
gl.drawBuffers([gl.NONE]);
gl.bindFramebuffer(gl.FRAMEBUFFER, null);

/* ---------------------------------------------------------------- matrices -- */
const mul = (a, b) => {
  const o = new Float32Array(16);
  for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) {
    let s = 0; for (let k = 0; k < 4; k++) s += a[k*4+j] * b[i*4+k];
    o[i*4+j] = s;
  }
  return o;
};
const persp = (fy, ar, n, f) => {
  const t = 1 / Math.tan(fy / 2), nf = 1 / (n - f);
  return new Float32Array([t/ar,0,0,0, 0,t,0,0, 0,0,(f+n)*nf,-1, 0,0,2*f*n*nf,0]);
};
const ortho = (l, r, b, t, n, f) => new Float32Array([
  2/(r-l),0,0,0, 0,2/(t-b),0,0, 0,0,-2/(f-n),0,
  -(r+l)/(r-l), -(t+b)/(t-b), -(f+n)/(f-n), 1]);
const lookAt = (eye, ctr, up) => {
  const z = norm(sub(eye, ctr)), x = norm(cross(up, z)), y = cross(z, x);
  return new Float32Array([
    x[0],y[0],z[0],0, x[1],y[1],z[1],0, x[2],y[2],z[2],0,
    -dot(x,eye), -dot(y,eye), -dot(z,eye), 1]);
};
const ts = (x, y, z, sx, sy, sz) => new Float32Array([sx,0,0,0, 0,sy,0,0, 0,0,sz,0, x,y,z,1]);
const sub = (a, b) => [a[0]-b[0], a[1]-b[1], a[2]-b[2]];
const cross = (a, b) => [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]];
const dot = (a, b) => a[0]*b[0] + a[1]*b[1] + a[2]*b[2];
const norm = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0]/l, v[1]/l, v[2]/l]; };
function invert(m) {
  const a = m, o = new Float32Array(16);
  const b00=a[0]*a[5]-a[1]*a[4], b01=a[0]*a[6]-a[2]*a[4], b02=a[0]*a[7]-a[3]*a[4];
  const b03=a[1]*a[6]-a[2]*a[5], b04=a[1]*a[7]-a[3]*a[5], b05=a[2]*a[7]-a[3]*a[6];
  const b06=a[8]*a[13]-a[9]*a[12], b07=a[8]*a[14]-a[10]*a[12], b08=a[8]*a[15]-a[11]*a[12];
  const b09=a[9]*a[14]-a[10]*a[13], b10=a[9]*a[15]-a[11]*a[13], b11=a[10]*a[15]-a[11]*a[14];
  let det = b00*b11-b01*b10+b02*b09+b03*b08-b04*b07+b05*b06;
  if (!det) return ts(0,0,0,1,1,1);
  det = 1/det;
  o[0]=(a[5]*b11-a[6]*b10+a[7]*b09)*det;   o[1]=(a[2]*b10-a[1]*b11-a[3]*b09)*det;
  o[2]=(a[13]*b05-a[14]*b04+a[15]*b03)*det;o[3]=(a[10]*b04-a[9]*b05-a[11]*b03)*det;
  o[4]=(a[6]*b08-a[4]*b11-a[7]*b07)*det;   o[5]=(a[0]*b11-a[2]*b08+a[3]*b07)*det;
  o[6]=(a[14]*b02-a[12]*b05-a[15]*b01)*det;o[7]=(a[8]*b05-a[10]*b02+a[11]*b01)*det;
  o[8]=(a[4]*b10-a[5]*b08+a[7]*b06)*det;   o[9]=(a[1]*b08-a[0]*b10-a[3]*b06)*det;
  o[10]=(a[12]*b04-a[13]*b02+a[15]*b00)*det;o[11]=(a[9]*b02-a[8]*b04-a[11]*b00)*det;
  o[12]=(a[5]*b07-a[4]*b09-a[6]*b06)*det;  o[13]=(a[0]*b09-a[1]*b07+a[2]*b06)*det;
  o[14]=(a[13]*b01-a[12]*b03-a[14]*b00)*det;o[15]=(a[8]*b03-a[9]*b01+a[10]*b00)*det;
  return o;
}

/* ------------------------------------------------------------------ camera -- */
const cam = { yaw: 0.78, pitch: 0.52, dist: 15, target: [0, 0.85, 0], userZoom: false };
const camEye = () => {
  const cp = Math.cos(cam.pitch);
  return [
    cam.target[0] + cam.dist * cp * Math.cos(cam.yaw),
    cam.target[1] + cam.dist * Math.sin(cam.pitch),
    cam.target[2] + cam.dist * cp * Math.sin(cam.yaw)
  ];
};
function viewProj() {
  const eye = camEye();
  const aspect = Math.max(0.2, canvas.clientWidth / Math.max(1, canvas.clientHeight));
  const view = lookAt(eye, cam.target, [0, 1, 0]);
  const proj = persp(42 * Math.PI / 180, aspect, 0.1, 200);
  return { eye, view, proj, m: mul(proj, view) };
}
function worldToScreen(x, y, z) {
  const { m } = viewProj();
  const cx = m[0]*x + m[4]*y + m[8]*z + m[12];
  const cy = m[1]*x + m[5]*y + m[9]*z + m[13];
  const cw = m[3]*x + m[7]*y + m[11]*z + m[15];
  if (cw <= 0.0001) return null;
  const r = canvas.getBoundingClientRect();
  return { x: (cx / cw * 0.5 + 0.5) * r.width, y: (0.5 - cy / cw * 0.5) * r.height };
}
function fitDistance() {
  const corners = [];
  visibleParts().forEach(p => {
    for (const dx of [-0.5, 0.5]) for (const dy of [-0.5, 0.5]) for (const dz of [-0.5, 0.5])
      corners.push([p.x + p.w*dx, p.y + p.h*dy, p.z + p.d*dz]);
  });
  if (!corners.length) return 15;
  const aspect = Math.max(0.2, canvas.clientWidth / Math.max(1, canvas.clientHeight));
  const fits = (d) => {
    const cp = Math.cos(cam.pitch);
    const eye = [cam.target[0] + d*cp*Math.cos(cam.yaw), cam.target[1] + d*Math.sin(cam.pitch), cam.target[2] + d*cp*Math.sin(cam.yaw)];
    const m = mul(persp(42*Math.PI/180, aspect, 0.1, 200), lookAt(eye, cam.target, [0,1,0]));
    for (const c of corners) {
      const x = m[0]*c[0] + m[4]*c[1] + m[8]*c[2] + m[12];
      const y = m[1]*c[0] + m[5]*c[1] + m[9]*c[2] + m[13];
      const w = m[3]*c[0] + m[7]*c[1] + m[11]*c[2] + m[15];
      if (w <= 0.001) return false;
      if (Math.abs(x/w) > 0.90 || Math.abs(y/w) > 0.86) return false;
    }
    return true;
  };
  let lo = 3, hi = 70;
  for (let i = 0; i < 20; i++) { const mid = (lo + hi) / 2; if (fits(mid)) hi = mid; else lo = mid; }
  return hi;
}

/* -------------------------------------------------------------- scene build -- */
const ALBEDO = {
  substrate: [0.046, 0.050, 0.060], chamber: [0.060, 0.150, 0.185], tile: [0.105, 0.088, 0.150],
  emitter: [0.175, 0.128, 0.062], detector: [0.112, 0.078, 0.096], waveguide: [0.08, 0.24, 0.32]
};
const ROUGH = { substrate: 0.74, chamber: 0.12, tile: 0.45, emitter: 0.38, detector: 0.40, waveguide: 0.30 };
const METAL = { substrate: 0.10, chamber: 0.0, tile: 0.05, emitter: 0.15, detector: 0.20, waveguide: 0.0 };
const ALPHA = { substrate: 1, chamber: 0.11, tile: 1, emitter: 1, detector: 1, waveguide: 1 };

function waveguideSegments() {
  const out = [];
  db.links.forEach(l => {
    const A = part(l.a), B = part(l.b);
    if (!A || !B || !A.visible || !B.visible) return;
    const x1 = A.x + A.w / 2, z1 = A.z;
    const x2 = B.x - B.w / 2, z2 = B.z;
    const t = Math.min(Math.abs(x2 - x1) * 0.36, 1.6);
    const pts = [[x1, z1], [x1 + t, z1], [x2 - t, z2], [x2, z2]];
    for (let i = 0; i < 3; i++) {
      const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
      const len = Math.hypot(bx - ax, bz - az);
      if (len < 0.02) continue;
      out.push({ mid: [(ax+bx)/2, 0.53, (az+bz)/2], len, ang: Math.atan2(bz - az, bx - ax) });
    }
  });
  return out;
}
function rotYM(angle, len, thick) {
  const c = Math.cos(angle), s = Math.sin(angle);
  return new Float32Array([c*len,0,s*len,0, 0,thick,0,0, -s*len,0,c*len,0, 0,0,0,1]);
}

/* ------------------------------------------------------------------- draw -- */
let frameMs = [], lastDraw = performance.now();

function draw() {
  if (!gl) return;
  const t0 = performance.now();
  const W = canvas.clientWidth, H = canvas.clientHeight;
  if (!W || !H) return;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  if (canvas.width !== Math.round(W*dpr) || canvas.height !== Math.round(H*dpr)) {
    canvas.width = Math.round(W*dpr); canvas.height = Math.round(H*dpr);
  }
  const w = canvas.width, h = canvas.height;
  if (!cam.userZoom) cam.dist = fitDistance();

  const { eye, view, proj } = viewProj();
  const L = norm([0.55, 0.62, 0.56]);
  const lightVP = mul(ortho(-14, 14, -14, 14, 0.1, 70),
    lookAt([L[0]*26 + cam.target[0], L[1]*26 + cam.target[1], L[2]*26 + cam.target[2]], cam.target, [0,1,0]));

  const solid = db.parts.filter(p => p.visible);
  const segs = waveguideSegments();

  /* depth pass */
  gl.bindFramebuffer(gl.FRAMEBUFFER, shadowFbo);
  gl.viewport(0, 0, SHADOW, SHADOW);
  gl.clear(gl.DEPTH_BUFFER_BIT);
  gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL);
  gl.disable(gl.BLEND); gl.enable(gl.CULL_FACE); gl.cullFace(gl.BACK);
  gl.useProgram(pDepth);
  gl.uniformMatrix4fv(gl.getUniformLocation(pDepth, 'uLightVP'), false, lightVP);
  const uDM = gl.getUniformLocation(pDepth, 'uModel');
  gl.bindVertexArray(CUBE.vao);
  solid.forEach(p => {
    if (p.id === 'base') return;
    gl.uniformMatrix4fv(uDM, false, ts(p.x, p.y, p.z, p.w, p.h, p.d));
    gl.drawElements(gl.TRIANGLES, CUBE.count, gl.UNSIGNED_SHORT, 0);
  });
  segs.forEach(s => {
    gl.uniformMatrix4fv(uDM, false, mul(ts(s.mid[0], s.mid[1], s.mid[2], 0,0,0), rotYM(s.ang, s.len, 0.06)));
    gl.drawElements(gl.TRIANGLES, CUBE.count, gl.UNSIGNED_SHORT, 0);
  });

  /* main pass */
  gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  gl.viewport(0, 0, w, h);
  gl.clearColor(0, 0, 0, 0);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.useProgram(pMain);
  const U = n => gl.getUniformLocation(pMain, n);
  gl.uniformMatrix4fv(U('uView'), false, view);
  gl.uniformMatrix4fv(U('uProj'), false, proj);
  gl.uniformMatrix4fv(U('uLightVP'), false, lightVP);
  gl.uniform3fv(U('uCam'), eye);
  gl.uniform3fv(U('uLightDir'), L);
  gl.uniform3fv(U('uLightCol'), [1.45, 1.40, 1.28]);
  gl.uniform3fv(U('uSky'), [0.058, 0.072, 0.100]);
  gl.uniform3fv(U('uGround'), [0.040, 0.034, 0.038]);
  gl.uniform3fv(U('uSelCol'), [0.30, 0.55, 1.0]);
  gl.uniform1f(U('uXray'), S.shade === 'xray' ? 1 : 0);
  gl.uniform1i(U('uShadow'), 0);
  gl.activeTexture(gl.TEXTURE0);
  gl.bindTexture(gl.TEXTURE_2D, shadowTex);

  gl.enable(gl.DEPTH_TEST); gl.depthMask(true); gl.disable(gl.BLEND);
  gl.enable(gl.CULL_FACE);

  /* work plane (two-sided: its winding faces down, so culling must be off) */
  gl.disable(gl.CULL_FACE);
  gl.bindVertexArray(PLANE.vao);
  gl.uniformMatrix4fv(U('uModel'), false, ts(0, 0, 0, 60, 1, 60));
  gl.uniform3fv(U('uAlbedo'), [0.040, 0.045, 0.054]);
  gl.uniform1f(U('uRough'), 0.9);
  gl.uniform1f(U('uMetal'), 0);
  gl.uniform1f(U('uAlpha'), 1);
  gl.uniform1f(U('uGrid'), S.grid ? 1 : 0);
  gl.uniform1f(U('uGridScale'), 1);
  gl.uniform1f(U('uSelAmt'), 0);
  gl.drawElements(gl.TRIANGLES, PLANE.count, gl.UNSIGNED_SHORT, 0);
  gl.enable(gl.CULL_FACE);

  const setMat = (p, kind, selAmt) => {
    gl.uniformMatrix4fv(U('uModel'), false, ts(p.x, p.y, p.z, p.w, p.h, p.d));
    gl.uniform3fv(U('uAlbedo'), ALBEDO[kind] || [0.1, 0.1, 0.1]);
    gl.uniform1f(U('uRough'), ROUGH[kind] ?? 0.5);
    gl.uniform1f(U('uMetal'), METAL[kind] ?? 0);
    gl.uniform1f(U('uAlpha'), S.shade === 'xray' ? 0.22 : (ALPHA[kind] ?? 1));
    gl.uniform1f(U('uGrid'), 0);
    gl.uniform1f(U('uSelAmt'), selAmt);
    gl.bindVertexArray(CUBE.vao);
    gl.drawElements(gl.TRIANGLES, CUBE.count, gl.UNSIGNED_SHORT, 0);
  };

  if (S.shade !== 'wire') {
    solid.forEach(p => { if ((ALPHA[p.kind] ?? 1) >= 1) setMat(p, p.kind, S.sel.includes(p.id) ? 1 : 0); });
    segs.forEach(s => {
      gl.uniformMatrix4fv(U('uModel'), false, mul(ts(s.mid[0], s.mid[1], s.mid[2], 0,0,0), rotYM(s.ang, s.len, 0.06)));
      gl.uniform3fv(U('uAlbedo'), ALBEDO.waveguide);
      gl.uniform1f(U('uRough'), ROUGH.waveguide);
      gl.uniform1f(U('uMetal'), 0);
      gl.uniform1f(U('uAlpha'), S.shade === 'xray' ? 0.3 : 1);
      gl.uniform1f(U('uGrid'), 0);
      gl.uniform1f(U('uSelAmt'), 0);
      gl.bindVertexArray(CUBE.vao);
      gl.drawElements(gl.TRIANGLES, CUBE.count, gl.UNSIGNED_SHORT, 0);
    });
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.depthMask(S.shade !== 'xray');
    gl.disable(gl.CULL_FACE);
    solid.forEach(p => { if ((ALPHA[p.kind] ?? 1) < 1) setMat(p, p.kind, S.sel.includes(p.id) ? 1 : 0); });
    if (S.shade === 'xray') solid.forEach(p => { if ((ALPHA[p.kind] ?? 1) >= 1) setMat(p, p.kind, S.sel.includes(p.id) ? 1 : 0); });
    gl.depthMask(true);
    gl.disable(gl.BLEND);
  }

  /* outlines: selection + hover */
  const drawBox = (p, color, alpha) => {
    gl.uniformMatrix4fv(gl.getUniformLocation(pLine, 'uModel'), false,
      ts(p.x, p.y, p.z, p.w * 1.02, p.h * 1.02, p.d * 1.02));
    gl.uniform3fv(gl.getUniformLocation(pLine, 'uColor'), color);
    gl.uniform1f(gl.getUniformLocation(pLine, 'uAlpha'), alpha);
    gl.bindVertexArray(EDGES.vao);
    gl.drawElements(gl.LINES, EDGES.count, gl.UNSIGNED_SHORT, 0);
  };
  gl.useProgram(pLine);
  gl.uniformMatrix4fv(gl.getUniformLocation(pLine, 'uView'), false, view);
  gl.uniformMatrix4fv(gl.getUniformLocation(pLine, 'uProj'), false, proj);
  gl.disable(gl.DEPTH_TEST);
  if (S.hover && !S.sel.includes(S.hover)) {
    const hp = part(S.hover);
    if (hp && hp.visible) drawBox(hp, [0.62, 0.68, 0.78], 0.55);
  }
  S.sel.forEach(id => {
    const p = part(id);
    if (p && p.visible) drawBox(p, [0.30, 0.58, 1.0], 0.95);
  });
  if (S.shade === 'wire') {
    gl.uniform1f(gl.getUniformLocation(pLine, 'uAlpha'), 0.7);
    gl.uniform3fv(gl.getUniformLocation(pLine, 'uColor'), [0.42, 0.48, 0.58]);
    solid.forEach(p => {
      gl.uniformMatrix4fv(gl.getUniformLocation(pLine, 'uModel'), false, ts(p.x, p.y, p.z, p.w, p.h, p.d));
      gl.bindVertexArray(EDGES.vao);
      gl.drawElements(gl.LINES, EDGES.count, gl.UNSIGNED_SHORT, 0);
    });
  }
  gl.enable(gl.DEPTH_TEST);

  /* gizmo + overlays */
  updateGizmo(view);
  updateOverlay();

  const dt = performance.now() - t0;
  frameMs.push(dt); if (frameMs.length > 30) frameMs.shift();
  if (S.stats && frameMs.length) {
    const avg = frameMs.reduce((a, b) => a + b, 0) / frameMs.length;
    $('#stPerf').textContent = avg.toFixed(1) + ' ms · ' + Math.round(1000 / Math.max(avg, 0.1)) + ' fps';
  }
  lastDraw = performance.now();
}

/* ----------------------------------------------------------------- gizmo -- */
const gizmo = $('#gizmo');
function updateGizmo(view) {
  const axes = [[1,0,0,'#d95c53','X'], [0,1,0,'#3fa36f','Y'], [0,0,1,'#4c8dff','Z']];
  let svg = '<circle cx="22" cy="22" r="19" fill="none" stroke="currentColor" stroke-opacity=".12"/>';
  axes.forEach(([ax, ay, az, col, label]) => {
    const sx = view[0]*ax + view[4]*ay + view[8]*az;
    const sy = view[1]*ax + view[5]*ay + view[9]*az;
    const len = Math.hypot(sx, sy) || 1;
    const x2 = 22 + (sx/len) * 13, y2 = 22 - (sy/len) * 13;
    svg += `<line x1="22" y1="22" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}" stroke="${col}" stroke-width="1.3" stroke-linecap="round"/>`;
    svg += `<text x="${(22 + (sx/len)*18 - 2).toFixed(1)}" y="${(22 - (sy/len)*18 + 3).toFixed(1)}"
      font-family="var(--mono)" font-size="7" fill="${col}">${label}</text>`;
  });
  gizmo.innerHTML = svg;
}

/* -------------------------------------------------------------- overlay ---- */
const overlay = $('#vpOverlay');
function updateOverlay() {
  let html = '';

  /* ports while routing or placing */
  if (S.tool === 'route') {
    visibleParts().forEach(p => {
      if (!['emitter', 'chamber', 'detector'].includes(p.kind)) return;
      const pts = [[p.x + p.w/2, p.y, p.z], [p.x - p.w/2, p.y, p.z]];
      pts.forEach(([x, y, z], i) => {
        const s = worldToScreen(x, y, z);
        if (!s) return;
        const hot = S.routeFrom &&
          ((S.routeFrom.id === p.id && S.routeFrom.side === i) ||
           (S.routeFrom.id !== p.id));
        html += `<div class="port ${S.routeFrom && S.routeFrom.id === p.id && S.routeFrom.side === i ? 'hot' : ''}"
          data-port="${p.id}:${i}" style="left:${s.x.toFixed(1)}px;top:${s.y.toFixed(1)}px"
          title="Port · ${p.name}"></div>`;
      });
    });
  }

  /* measure result */
  if (S.measure && S.measure.b) {
    const a = S.measure.a, b = S.measure.b;
    const sa = worldToScreen(a[0], a[1], a[2]);
    const sb = worldToScreen(b[0], b[1], b[2]);
    if (sa && sb) {
      html += `<svg style="position:absolute;inset:0;width:100%;height:100%" aria-hidden="true">
        <line x1="${sa.x}" y1="${sa.y}" x2="${sb.x}" y2="${sb.y}" stroke="#4c8dff" stroke-width="1" stroke-dasharray="3 3"/>
        <circle cx="${sa.x}" cy="${sa.y}" r="3" fill="#4c8dff"/>
        <circle cx="${sb.x}" cy="${sb.y}" r="3" fill="#4c8dff"/>
      </svg>`;
      const d = Math.hypot(b[0]-a[0], b[1]-a[1], b[2]-a[2]);
      html += `<div class="measure-tag" style="left:${(sa.x+sb.x)/2}px;top:${(sa.y+sb.y)/2}px">
        ${d.toFixed(2)} mm · Δx ${Math.abs(b[0]-a[0]).toFixed(2)} Δz ${Math.abs(b[2]-a[2]).toFixed(2)}</div>`;
    }
  }

  /* hover label */
  if (S.hover && !S.sel.includes(S.hover)) {
    const p = part(S.hover);
    const s = p && worldToScreen(p.x, p.y + p.h/2, p.z);
    if (s) html += `<div class="hover-tag" style="left:${s.x.toFixed(1)}px;top:${s.y.toFixed(1)}px">${p.name}</div>`;
  }
  overlay.innerHTML = html;
}

/* --------------------------------------------------------------- picking --- */
function rayFrom(clientX, clientY) {
  const r = canvas.getBoundingClientRect();
  const nx = ((clientX - r.left) / r.width) * 2 - 1;
  const ny = 1 - ((clientY - r.top) / r.height) * 2;
  const { eye, m } = viewProj();
  const inv = invert(m);
  const un = (x, y, z) => {
    const v = [x, y, z, 1], o = [0, 0, 0, 0];
    for (let i = 0; i < 4; i++) o[i] = inv[i]*v[0] + inv[4+i]*v[1] + inv[8+i]*v[2] + inv[12+i]*v[3];
    return [o[0]/o[3], o[1]/o[3], o[2]/o[3]];
  };
  const a = un(nx, ny, -1), b = un(nx, ny, 1);
  return { origin: a, dir: norm(sub(b, a)) };
}
function pickPart(clientX, clientY) {
  const { origin, dir } = rayFrom(clientX, clientY);
  let best = null, bestT = Infinity;
  db.parts.forEach(p => {
    if (!p.visible) return;
    const mn = [p.x - p.w/2, p.y - p.h/2, p.z - p.d/2];
    const mx = [p.x + p.w/2, p.y + p.h/2, p.z + p.d/2];
    let tmin = -Infinity, tmax = Infinity, hit = true;
    for (let i = 0; i < 3; i++) {
      if (Math.abs(dir[i]) < 1e-7) { if (origin[i] < mn[i] || origin[i] > mx[i]) { hit = false; break; } continue; }
      let t1 = (mn[i] - origin[i]) / dir[i], t2 = (mx[i] - origin[i]) / dir[i];
      if (t1 > t2) { const t = t1; t1 = t2; t2 = t; }
      tmin = Math.max(tmin, t1); tmax = Math.min(tmax, t2);
      if (tmin > tmax) { hit = false; break; }
    }
    if (hit && tmax > 0 && tmin < bestT) { bestT = tmin; best = p; }
  });
  return best;
}
function groundPoint(clientX, clientY, planeY) {
  const { origin, dir } = rayFrom(clientX, clientY);
  if (Math.abs(dir[1]) < 1e-6) return null;
  const t = (planeY - origin[1]) / dir[1];
  if (t <= 0) return null;
  return [origin[0] + dir[0]*t, origin[1] + dir[1]*t, origin[2] + dir[2]*t];
}
const snapVal = v => S.snap ? Math.round(v / S.snapStep) * S.snapStep : v;

/* ---------------------------------------------------------------- actions --- */
function select(ids, additive = false) {
  const list = Array.isArray(ids) ? ids : [ids];
  if (additive) {
    list.forEach(id => {
      const i = S.sel.indexOf(id);
      if (i >= 0) S.sel.splice(i, 1); else S.sel.push(id);
    });
  } else S.sel = list.filter(Boolean);
  commit();
}
function addPart(kind, x, z) {
  pushHistory();
  const n = db.parts.filter(p => p.kind === kind).length + 1;
  const p = {
    id: uid(kind), kind, name: `${KIND[kind].label}.${n}`,
    x: round(x ?? 0), y: 0.5 + DEFAULTS.h[kind] / 2, z: round(z ?? 0),
    w: DEFAULTS.w[kind], h: DEFAULTS.h[kind], d: DEFAULTS.d[kind], visible: true
  };
  db.parts.push(p);
  S.expanded.add(kind);
  S.sel = [p.id];
  commit();
  toast(`Placed ${p.name}`, 'place', 'ok');
  return p;
}
function deleteSelected() {
  if (!S.sel.length) return;
  pushHistory();
  const n = S.sel.length;
  db.parts = db.parts.filter(p => !S.sel.includes(p.id));
  db.links = db.links.filter(l => !S.sel.includes(l.a) && !S.sel.includes(l.b));
  S.sel = [];
  commit();
  toast(`Deleted ${n} object${n > 1 ? 's' : ''}`, 'trash');
}
function duplicateSelected() {
  if (!S.sel.length) return;
  pushHistory();
  const copies = [];
  S.sel.forEach(id => {
    const p = part(id); if (!p) return;
    const c = { ...p, id: uid(p.kind), x: p.x + 1, z: p.z + 1,
      name: p.name.replace(/(\.\d+)?$/, '') + '.' + (db.parts.filter(q => q.kind === p.kind).length + copies.length + 1) };
    db.parts.push(c); copies.push(c.id);
  });
  S.sel = copies;
  commit();
  toast(`Duplicated ${copies.length} object${copies.length > 1 ? 's' : ''}`, 'duplicate');
}
function toggleVisibility(id) {
  const p = part(id); if (!p) return;
  pushHistory();
  p.visible = !p.visible;
  commit();
}
function routePort(id, side) {
  if (!S.routeFrom) {
    S.routeFrom = { id, side };
    $('#vpBadge').hidden = false;
    $('#vpBadge').textContent = 'Route: click a second port · Esc cancels';
    draw();
    return;
  }
  if (S.routeFrom.id === id) { cancelRoute(); return; }
  pushHistory();
  const idA = S.routeFrom.id;
  db.links.push({ id: uid('w'), a: idA, b: id });
  S.routeFrom = null;
  $('#vpBadge').hidden = true;
  commit();
  toast(`Waveguide ${part(idA).name} → ${part(id).name}`, 'waveguide', 'ok');
}
function cancelRoute() {
  S.routeFrom = null;
  $('#vpBadge').hidden = true;
  draw();
}
function saveScene() {
  localStorage.setItem(STORE_KEY, JSON.stringify(db));
  S.dirty = false;
  markDirty();
  $('#stSaved').textContent = 'saved';
}
let saveTimer = 0;
function scheduleSave() {
  clearTimeout(saveTimer);
  $('#stSaved').textContent = 'saving…';
  saveTimer = setTimeout(saveScene, 450);
}
function markDirty() {
  $('#modDot').hidden = !S.dirty;
}

/* ------------------------------------------------------------------ toasts -- */
const toastWrap = $('#toastWrap');
function toast(text, iconName = 'info', kind = '') {
  const node = document.createElement('div');
  node.className = 'toast ' + kind;
  node.innerHTML = `<span class="ic">${icon(iconName, 13)}</span><span>${text}</span>`;
  toastWrap.appendChild(node);
  setTimeout(() => {
    node.style.transition = 'opacity 180ms, transform 180ms';
    node.style.opacity = '0';
    node.style.transform = 'translateY(4px)';
    setTimeout(() => node.remove(), 200);
  }, 2100);
}

/* =============================================================== UI render == */
function commit() {
  renderMenus();
  renderLibrary();
  renderOutliner();
  renderProps();
  renderTimeline();
  renderStatus();
  renderCrumb();
  draw();
  scheduleSave();
}

/* ------------------------------------------------------------------ menus --- */
const MENUS = [
  { id: 'file', label: 'File', items: () => [
    { label: 'New design', icon: 'plus', kbd: '⌘N', run: newDesign },
    { label: 'Save', icon: 'save', kbd: '⌘S', run: () => { saveScene(); toast('Design saved', 'save', 'ok'); } },
    { sep: true },
    { label: 'Reset to reference design', icon: 'reset', run: () => { pushHistory(); db = defaultScene(); S.sel = []; commit(); toast('Reference design restored', 'reset'); } },
    { label: 'Export scene JSON', icon: 'save', run: exportJson }
  ]},
  { id: 'edit', label: 'Edit', items: () => [
    { label: 'Undo', icon: 'undo', kbd: '⌘Z', run: undo, disabled: H.idx <= 0 },
    { label: 'Redo', icon: 'redo', kbd: '⇧⌘Z', run: redo, disabled: H.idx >= H.stack.length - 1 },
    { sep: true },
    { label: 'Duplicate', icon: 'duplicate', kbd: '⌘D', run: duplicateSelected, disabled: !S.sel.length },
    { label: 'Delete', icon: 'trash', kbd: '⌫', run: deleteSelected, disabled: !S.sel.length },
    { sep: true },
    { label: 'Select all', icon: 'check', kbd: '⌘A', run: () => select(db.parts.map(p => p.id)) },
    { label: 'Deselect', kbd: 'Esc', run: () => select([]) }
  ]},
  { id: 'select', label: 'Select', items: () => [
    ...KINDS.map(k => ({
      label: `All ${KIND[k].label.toLowerCase()}s`, icon: KIND[k].icon,
      run: () => select(db.parts.filter(p => p.kind === k).map(p => p.id))
    })),
    { sep: true },
    { label: 'Select unbound parts', icon: 'warning',
      run: () => select(db.parts.filter(p => warningsFor(p.id).length).map(p => p.id)) }
  ]},
  { id: 'design', label: 'Design', items: () => [
    { label: 'Place component', icon: 'place', kbd: 'P', run: () => setTool('place') },
    { label: 'Route waveguide', icon: 'route', kbd: 'R', run: () => setTool('route') },
    { label: 'Measure', icon: 'measure', kbd: 'M', run: () => setTool('measure') },
    { sep: true },
    { label: 'Toggle grid', icon: 'grid', kbd: 'G', checked: S.grid, run: toggleGrid },
    { label: 'Toggle snapping', icon: 'snap', kbd: 'S', checked: S.snap, run: toggleSnap },
    { label: 'Validation report', icon: 'warning', run: showWarnings }
  ]},
  { id: 'simulate', label: 'Simulate', items: () => [
    { label: S.playing ? 'Pause' : 'Run', icon: S.playing ? 'pause' : 'play', kbd: 'Space', run: togglePlay },
    { label: 'Step one symbol', icon: 'step', kbd: '→', run: stepSim },
    { label: 'Reset time', icon: 'reset', kbd: 'Home', run: resetSim }
  ]},
  { id: 'view', label: 'View', items: () => [
    ...['solid', 'wire', 'xray'].map(m => ({
      label: { solid: 'Solid', wire: 'Wireframe', xray: 'X-ray' }[m],
      icon: m === 'wire' ? 'cube' : m === 'xray' ? 'blur' : 'layers',
      checked: S.shade === m, run: () => setShade(m)
    })),
    { sep: true },
    { label: 'Zoom to fit', icon: 'fit', kbd: 'F', run: fitView },
    { label: 'Front view', icon: 'orbit', run: () => { cam.yaw = Math.PI/2; cam.pitch = 0.12; cam.userZoom = false; draw(); } },
    { label: 'Top view', icon: 'orbit', run: () => { cam.pitch = 1.35; cam.userZoom = false; draw(); } },
    { sep: true },
    { label: 'Scene statistics', icon: 'sliders', checked: S.stats, run: toggleStats }
  ]},
  { id: 'help', label: 'Help', items: () => [
    { label: 'Keyboard shortcuts', icon: 'keyboard', kbd: '?', run: showShortcuts },
    { label: 'About PrismStudio', icon: 'info', run: showAbout }
  ]}
];

function renderMenus() {
  const strip = $('#menuStrip');
  if (!strip.children.length) {
    MENUS.forEach(m => {
      const b = document.createElement('button');
      b.textContent = m.label; b.dataset.menu = m.id;
      b.onclick = (e) => { e.stopPropagation(); openMenu(m, b); };
      b.onmouseenter = () => { if ($('.menu')) openMenu(m, b); };
      strip.appendChild(b);
    });
  }
}

const menuLayer = $('#menuLayer');
function closeMenu() {
  menuLayer.innerHTML = '';
  $$('#menuStrip > button').forEach(b => b.setAttribute('aria-expanded', 'false'));
}
function openMenu(menu, anchor) {
  closeMenu();
  anchor.setAttribute('aria-expanded', 'true');
  const box = document.createElement('div');
  box.className = 'menu';
  const r = anchor.getBoundingClientRect();
  box.style.left = Math.min(r.left, window.innerWidth - 240) + 'px';
  box.style.top = (r.bottom + 3) + 'px';
  box.innerHTML = menu.items().map(it => {
    if (it.sep) return '<div class="menu-sep"></div>';
    return `<button class="menu-item" ${it.disabled ? 'disabled style="opacity:.42"' : ''}>
      ${it.icon ? `<span class="ic">${icon(it.icon, 13)}</span>` : '<span class="ic" style="width:13px"></span>'}
      <span>${it.label}</span>
      ${it.checked ? `<span class="tick">${icon('check', 12)}</span>` : it.kbd ? `<span class="kk">${it.kbd}</span>` : ''}
    </button>`;
  }).join('');
  const items = menu.items().filter(i => !i.sep);
  $$('.menu-item', box).forEach((btn, i) => {
    btn.onclick = () => { closeMenu(); items[i].run && items[i].run(); };
  });
  menuLayer.appendChild(box);
}
document.addEventListener('pointerdown', e => {
  if (!e.target.closest('.menu') && !e.target.closest('#menuStrip')) closeMenu();
}, true);

/* ---------------------------------------------------------------- library -- */
let libFilter = '';
function renderLibrary() {
  const host = $('#libList');
  const q = libFilter.toLowerCase();
  const items = LIBRARY.filter(i => !q || i.name.toLowerCase().includes(q));
  if (!items.length) {
    host.innerHTML = `<div class="l-empty">No components match “${libFilter}”.</div>`;
    return;
  }
  const groups = {};
  items.forEach(i => { (groups[KIND[i.kind].group] = groups[KIND[i.kind].group] || []).push(i); });
  host.innerHTML = Object.entries(groups).map(([g, list]) =>
    `<div class="lgroup">${g}</div>` +
    list.map(i => `<div class="lrow" data-lib="${i.kind}" role="option" tabindex="0"
        aria-selected="${S.placeKind === i.kind}"
        title="${i.name} · ${i.meta} — click to arm, then click the viewport">
        <span class="ic">${icon(KIND[i.kind].icon, 15, 1.4)}</span>
        <span class="nm">${i.name}</span><span class="meta">${i.meta}</span>
      </div>`).join('')
  ).join('');
}

/* --------------------------------------------------------------- outliner -- */
function renderOutliner() {
  const host = $('#outList');
  const groups = {};
  db.parts.forEach(p => { (groups[p.kind] = groups[p.kind] || []).push(p); });

  let html = '';
  KINDS.forEach(kind => {
    const list = groups[kind];
    if (!list || !list.length) return;
    const open = S.expanded.has(kind);
    html += `<div class="orow grp" data-group="${kind}" aria-expanded="${open}" tabindex="0"
        title="${open ? 'Collapse' : 'Expand'} ${KIND[kind].label}">
      <span class="tw">${icon('chevronD', 10, 1.7)}</span>
      <span class="ic">${icon(KIND[kind].icon, 13, 1.4)}</span>
      <span class="nm">${KIND[kind].label}</span>
      <span class="pv mono dim" style="font-size:9.5px">${list.length}</span>
    </div>`;
    if (!open) return;
    html += '<div class="kids">';
    list.forEach(p => {
      const w = warningsFor(p.id).length;
      html += `<div class="orow" data-id="${p.id}" role="option" tabindex="0"
          aria-selected="${S.sel.includes(p.id)}" title="${p.name}">
        <span class="tw"></span>
        <span class="nm">${p.name}</span>
        ${w ? `<span class="badge" title="${warningsFor(p.id)[0]}">${w}</span>` : ''}
        <button class="eye ${p.visible ? '' : 'off'}" data-eye="${p.id}"
          title="${p.visible ? 'Hide' : 'Show'}">${icon(p.visible ? 'eye' : 'eyeOff', 12, 1.4)}</button>
      </div>`;
    });
    html += '</div>';
  });
  if (!html) html = '<div class="l-empty">The design is empty. Place a component from the library.</div>';
  host.innerHTML = html;
  $('#outCount').textContent = db.parts.length;
  $('#stParts').textContent = db.parts.length + ' parts';
  $('#fParts').textContent = db.parts.length;
}
function revealSelection() {
  const row = $(`#outList .orow[data-id="${S.sel[S.sel.length - 1]}"]`);
  if (!row) return;
  const host = $('#outList');
  const r = row.getBoundingClientRect(), c = host.getBoundingClientRect();
  if (r.top < c.top) host.scrollTop += r.top - c.top - 4;
  else if (r.bottom > c.bottom) host.scrollTop += r.bottom - c.bottom + 4;
}

/* ------------------------------------------------------------- properties -- */
function numField(key, value, unit = 'mm', step = 0.1) {
  return `<div class="num" data-fld="${key}" data-step="${step}" tabindex="0" role="spinbutton"
      aria-label="${key} in ${unit}" aria-valuenow="${value}">
    <span class="v">${(+value).toFixed(2)}</span><span class="u">${unit}</span>
  </div>`;
}

function renderProps() {
  const host = $('#propBody');
  const p = primary();
  const selCount = S.sel.length;
  $('#propKind').textContent = selCount > 1 ? `${selCount} selected` : p ? KIND[p.kind].label : '—';
  const visBtn = $('#visBtn');
  visBtn.hidden = !p;
  visBtn.innerHTML = p ? icon(p.visible ? 'eye' : 'eyeOff', 12, 1.4) : '';

  if (!p) {
    host.innerHTML = `<div class="pempty">No active object.<br>Select a component in the viewport or outliner.</div>`;
    return;
  }

  const warn = warningsFor(p.id);
  const group = (id, title, body, open = true) => `
    <div class="pgroup" data-pg="${id}" data-open="${open}">
      <button class="gh"><span class="tw">${icon('chevronD', 9, 1.7)}</span><span>${title}</span></button>
      <div class="pbody">${body}</div>
    </div>`;

  const bound = db.links.filter(l => l.a === p.id || l.b === p.id).length;

  host.innerHTML =
    group('transform', 'Transform · mm', `
      <div class="prow"><span class="pl">Position X</span>${numField('x', p.x)}</div>
      <div class="prow"><span class="pl">Position Y</span>${numField('y', p.y)}</div>
      <div class="prow"><span class="pl">Position Z</span>${numField('z', p.z)}</div>
      <div class="prow" style="height:6px"></div>
      <div class="prow"><span class="pl">Width</span>${numField('w', p.w)}</div>
      <div class="prow"><span class="pl">Depth</span>${numField('d', p.d)}</div>
      <div class="prow"><span class="pl">Height</span>${numField('h', p.h)}</div>`)
    + group('material', 'Material', `
      <div class="prow"><span class="pl">Material</span>
        <span class="swatch" style="background:${KIND[p.kind].color}"></span>
        <span class="pv">${KIND[p.kind].mat}</span></div>
      <div class="prow"><span class="pl">Refractive index</span><span class="pv">${KIND[p.kind].idx}</span></div>
      <div class="prow"><span class="pl">Surface</span>
        <select class="select" data-mat>
          ${['solid', 'glass', 'metal', 'emissive'].map(m =>
            `<option ${m === (p.kind === 'chamber' ? 'glass' : p.kind === 'emitter' ? 'emissive' : 'solid') ? 'selected' : ''}>${m}</option>`).join('')}
        </select></div>`)
    + group('ports', 'Ports', `
      <div class="pnote">${{
        substrate: 'Structural only · no optical ports.',
        chamber: '4 ports · any WDM channel · bidirectional.',
        tile: 'Memory plane · no optical ports.',
        emitter: '1 output port · CWDM grid 1530–1560 nm.',
        detector: '1 input port · 1550 nm nominal.'
      }[p.kind]}</div>
      <div class="prow"><span class="pl">Waveguides bound</span><span class="pv">${bound}</span></div>
      ${warn.length ? warn.map(w => `<div class="pwarn"><span class="ic">${icon('warning', 12, 1.5)}</span><span>${w}</span></div>`).join('') : ''}`,
      !!warn.length);
}

/* --------------------------------------------------------------- timeline -- */
function renderTimeline() {
  const body = $('#tlBody');
  const lanesHost = $('#lanes');
  const master = db.parts.find(p => p.visible && p.kind === 'chamber') || db.parts.find(p => p.kind === 'chamber');
  const emitters = db.parts.filter(p => p.kind === 'emitter' && p.visible);
  const detectors = db.parts.filter(p => p.kind === 'detector' && p.visible);
  const lanes = [
    ...emitters.map(p => ({ name: p.name, seed: p.id.length + p.z, sel: S.sel.includes(p.id) })),
    ...(master ? [{ name: master.name + ' · phase', seed: 7, sel: S.sel.includes(master.id) }] : []),
    ...detectors.map(p => ({ name: p.name + ' · readout', seed: p.id.length * 3, sel: S.sel.includes(p.id) }))
  ];

  const trackW = Math.max(120, body.clientWidth - 148);
  const segs = Math.max(16, Math.round(trackW / 22));
  lanesHost.innerHTML = lanes.map((l, i) => {
    const step = trackW / segs;
    let d = '';
    const hi = 4.5, lo = 13.5;
    for (let k = 0; k < segs; k++) {
      const level = (((k * 37 + i * 53) % 11) < 5) ? hi : lo;
      d += `${k === 0 ? 'M' : 'L'}${(k * step).toFixed(1)} ${level} L${((k + 1) * step).toFixed(1)} ${level} `;
    }
    const col = l.sel ? 'var(--acc)' : 'var(--t2)';
    return `<div class="lane ${l.sel ? 'sel' : ''}">
      <span class="ln"><span class="dot"></span>${l.name}</span>
      <svg viewBox="0 0 ${trackW} 18" preserveAspectRatio="none" aria-hidden="true">
        <path d="${d}" fill="none" stroke="${col}" stroke-width="1" vector-effect="non-scaling-stroke"
          opacity="${l.sel ? 1 : 0.66}"/>
      </svg></div>`;
  }).join('') || '<div class="lane"><span class="ln dim">no signals</span></div>';

  /* ruler */
  const ruler = $('#ruler');
  const pxPerPs = S.pxPerPs;
  const count = Math.floor(trackW / (10 * pxPerPs)) + 1;
  let rh = '';
  for (let i = 0; i <= count; i++) {
    const x = 148 + i * 10 * pxPerPs;
    if (x > body.clientWidth - 4) break;
    rh += `<span style="left:${x}px">${i * 10} ps</span><i style="left:${x}px"></i>`;
  }
  ruler.innerHTML = rh;

  updatePlayhead();
  $('#tlMeta').textContent = `clock 50 GHz · ${lanes.length} signals`;
  $('#tlTime').textContent = 't ' + S.t.toFixed(2) + ' ps';
  $('#tlState').textContent = S.playing ? 'running' : 'paused';
  $('#playBtn').innerHTML = icon(S.playing ? 'pause' : 'play', 13, 1.6);
}
function updatePlayhead() {
  const ph = $('#playhead');
  const x = 148 + S.t * S.pxPerPs;
  ph.style.left = x + 'px';
  ph.classList.toggle('hidden', x < 148 || x > $('#tlBody').clientWidth);
  $('#tlTime').textContent = 't ' + S.t.toFixed(2) + ' ps';
}

/* ----------------------------------------------------------------- status -- */
function renderStatus() {
  const p = primary();
  $('#stSel').textContent = S.sel.length > 1 ? `${S.sel.length} selected` : p ? p.name : 'nothing selected';
  $('#stTool').textContent = { select: 'Select', route: 'Route', measure: 'Measure', place: 'Place' }[S.tool];
  const w = allWarnings();
  $('#warnCount').textContent = w.length + ' warning' + (w.length === 1 ? '' : 's');
  $('#warnBtn').style.color = w.length ? 'var(--warn)' : 'var(--t2)';
  $('#stSaved').textContent = S.dirty ? 'unsaved' : 'saved';
  $('#stPerf').hidden = !S.stats;
}
function renderCrumb() {
  const p = primary();
  $('#crumb').innerHTML = `<span class="ic">${icon('cube', 12, 1.4)}</span>
    <b>${db.name}</b><span class="sep">/</span><span>Design</span>
    ${p ? `<span class="sep">/</span><span class="sel">${p.name}</span>` : ''}`;
  $('#docTitle').textContent = db.name;
}
function updateFieldsLive(p) {
  ['x', 'y', 'z', 'w', 'd', 'h'].forEach(k => {
    const el = $(`#propBody .num[data-fld="${k}"] .v`);
    if (el) el.textContent = (+p[k]).toFixed(2);
  });
  $('#fX').textContent = p.x.toFixed(2);
  $('#fY').textContent = p.y.toFixed(2);
  $('#fZ').textContent = p.z.toFixed(2);
}

/* ------------------------------------------------------------------ tools -- */
const TOOLS = [
  { id: 'select', label: 'Select', icon: 'cursor', key: 'V' },
  { id: 'route', label: 'Route', icon: 'route', key: 'R' },
  { id: 'measure', label: 'Measure', icon: 'measure', key: 'M' },
  { id: 'place', label: 'Place', icon: 'place', key: 'P' }
];
function renderTools() {
  const host = $('#toolGroup');
  host.innerHTML = TOOLS.map(t => `<button class="tbtn" data-tool="${t.id}"
      aria-pressed="${S.tool === t.id}" title="${t.label} (${t.key})">${icon(t.icon, 16, 1.5)}</button>`).join('');
}
function setTool(id) {
  S.tool = id;
  S.routeFrom = null; S.measure = null; S.placeKind = id === 'place' ? (S.placeKind || 'chamber') : null;
  $('#vpBadge').hidden = true;
  $('.stage').className = 'stage tool-' + id;
  $$('[data-tool]').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.tool === id)));
  $('#vpHint').textContent = {
    select: 'Click to select · drag to move · MMB orbit · wheel zoom',
    route: 'Click a port, then a second port · Esc cancels',
    measure: 'Click two points to measure · Esc clears',
    place: `Click the viewport to place ${S.placeKind ? KIND[S.placeKind].label : 'a component'}`
  }[id];
  renderStatus(); draw();
}
function setShade(m) {
  S.shade = m;
  $$('#shadeSeg button').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.shade === m)));
  draw();
}
function toggleGrid() { S.grid = !S.grid; $('#gridBtn').setAttribute('aria-pressed', String(S.grid)); draw(); }
function toggleSnap() { S.snap = !S.snap; $('#snapBtn').setAttribute('aria-pressed', String(S.snap)); draw(); }
function toggleStats() {
  S.stats = !S.stats;
  $('#statBtn').setAttribute('aria-pressed', String(S.stats));
  renderStatus(); draw();
  if (S.stats) toast('Scene statistics on', 'sliders');
}
function fitView() { cam.userZoom = false; cam.yaw = 0.78; cam.pitch = 0.52; draw(); toast('Zoom to fit', 'fit'); }

/* ------------------------------------------------------------- simulation -- */
let rafId = 0, lastT = 0;
function togglePlay() {
  S.playing = !S.playing;
  renderTimeline();
  if (S.playing) { lastT = performance.now(); rafId = requestAnimationFrame(tick); }
  else cancelAnimationFrame(rafId);
}
function tick(now) {
  if (!S.playing) return;
  const dt = (now - lastT) / 1000;
  lastT = now;
  S.t += dt * 10;
  if (S.t > S.span) { S.t = 0; }
  updatePlayhead();
  rafId = requestAnimationFrame(tick);
}
function stepSim() { S.t = (S.t + 5) % S.span; updatePlayhead(); }
function resetSim() { S.t = 0; S.playing = false; cancelAnimationFrame(rafId); renderTimeline(); }

/* --------------------------------------------------------------- dialogs --- */
const scrim = $('#scrim');
function dialog(html) {
  $('#dialog').innerHTML = html;
  scrim.hidden = false;
  $$('[data-close]', scrim).forEach(b => b.onclick = closeDialog);
  const primaryBtn = $('.dialog .primary', scrim);
  if (primaryBtn) primaryBtn.focus();
  return scrim;
}
function closeDialog() { scrim.hidden = true; $('#dialog').innerHTML = ''; }
scrim.addEventListener('pointerdown', e => { if (e.target === scrim) closeDialog(); });

function showShortcuts() {
  dialog(`<header>Keyboard shortcuts</header>
    <div class="body">
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:4px 18px">
        ${[
          ['V / R / M / P', 'Select · Route · Measure · Place'],
          ['Space', 'Run / pause simulation'],
          ['→', 'Step one symbol'],
          ['Home', 'Reset time'],
          ['F', 'Zoom to fit'],
          ['G / S', 'Grid · snapping'],
          ['⌘K', 'Command palette'],
          ['⌘Z / ⇧⌘Z', 'Undo · redo'],
          ['⌘D', 'Duplicate'],
          ['⌫', 'Delete selection'],
          ['F2', 'Rename in outliner'],
          ['Esc', 'Cancel tool / clear selection']
        ].map(([k, d]) => `<div class="mono" style="color:var(--t2);font-size:11px">${k}</div>
          <div style="font-size:11.5px">${d}</div>`).join('')}
      </div>
    </div>
    <footer><button class="btn" data-close>Close</button></footer>`);
}
function showAbout() {
  dialog(`<header>PrismStudio</header>
    <div class="body">
      Native CAD and deterministic simulation for exploratory photonic computing.<br><br>
      <span class="dim" style="font-size:11px">Interactive UI prototype · interface rev 3 · Zagkit A2 tokens<br>
      Renderer: WebGL2, one key light, PCF shadow map, ACES tonemapping</span>
    </div>
    <footer><button class="btn primary" data-close>OK</button></footer>`);
}
function newDesign() {
  dialog(`<header>New design</header>
    <div class="body">Start a new empty design? The current scene is saved in this browser and can be restored from File → Reset.</div>
    <footer><button class="btn" data-close>Cancel</button>
      <button class="btn primary" id="newOk">Create</button></footer>`);
  $('#newOk').onclick = () => {
    pushHistory();
    db = { name: 'untitled', parts: [{
      id: 'base', kind: 'substrate', name: 'GeAsn Base Plate',
      x: 0, y: 0.25, z: 0, w: 10, h: 0.5, d: 7, visible: true }], links: [] };
    S.sel = []; closeDialog(); commit(); toast('New design', 'plus');
  };
}
function exportJson() {
  const blob = new Blob([JSON.stringify(db, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = db.name + '.zpa.json';
  a.click();
  toast('Scene exported', 'save', 'ok');
}
function showWarnings() {
  const list = allWarnings();
  if (!list.length) return toast('No validation issues', 'check', 'ok');
  const box = document.createElement('div');
  box.className = 'menu warn-menu';
  const r = $('#warnBtn').getBoundingClientRect();
  box.style.left = Math.min(r.left, window.innerWidth - 320) + 'px';
  box.style.top = (r.top - 8) + 'px';
  box.style.transform = 'translateY(-100%)';
  box.innerHTML = `<div class="menu-label">Validation</div>` + list.map(w => `
    <button class="menu-item" data-warn="${w.id}">
      <span class="ic" style="color:var(--warn)">${icon('warning', 13)}</span>
      <span><b style="font-weight:500;color:var(--t0)">${part(w.id).name}</b><br>
      <span style="color:var(--t2);font-size:11px">${w.text}</span></span>
    </button>`).join('');
  menuLayer.appendChild(box);
  $$('[data-warn]', box).forEach(b => b.onclick = () => {
    closeMenu();
    S.sel = [b.dataset.warn];
    S.expanded.add(part(b.dataset.warn).kind);
    commit(); revealSelection();
  });
}

/* ---------------------------------------------------------------- palette -- */
let palScrim = null, palIndex = 0, palItems = [];
function commands() {
  const cmds = [
    { label: 'Place execution chamber', icon: 'chamber', kbd: '', run: () => { setTool('place'); S.placeKind = 'chamber'; renderLibrary(); } },
    { label: 'Place WDM emitter', icon: 'emitter', run: () => { setTool('place'); S.placeKind = 'emitter'; renderLibrary(); } },
    { label: 'Place SoM tile', icon: 'tile', run: () => { setTool('place'); S.placeKind = 'tile'; renderLibrary(); } },
    { label: 'Route waveguide', icon: 'route', kbd: 'R', run: () => setTool('route') },
    { label: 'Measure distance', icon: 'measure', kbd: 'M', run: () => setTool('measure') },
    { label: 'Zoom to fit', icon: 'fit', kbd: 'F', run: fitView },
    { label: (S.playing ? 'Pause' : 'Run') + ' simulation', icon: S.playing ? 'pause' : 'play', kbd: 'Space', run: togglePlay },
    { label: 'Toggle grid', icon: 'grid', kbd: 'G', run: toggleGrid },
    { label: 'Toggle snapping', icon: 'snap', kbd: 'S', run: toggleSnap },
    { label: 'Undo', icon: 'undo', kbd: '⌘Z', run: undo },
    { label: 'Redo', icon: 'redo', kbd: '⇧⌘Z', run: redo },
    { label: 'Duplicate selection', icon: 'duplicate', kbd: '⌘D', run: duplicateSelected },
    { label: 'Delete selection', icon: 'trash', kbd: '⌫', run: deleteSelected },
    { label: 'Save design', icon: 'save', kbd: '⌘S', run: saveScene },
    { label: 'Validation report', icon: 'warning', run: showWarnings },
    { label: 'Keyboard shortcuts', icon: 'keyboard', kbd: '?', run: showShortcuts }
  ];
  db.parts.forEach(p => cmds.push({
    label: 'Select ' + p.name, icon: KIND[p.kind].icon, group: 'Objects',
    run: () => { S.sel = [p.id]; S.expanded.add(p.kind); commit(); revealSelection(); }
  }));
  return cmds;
}
function openPalette() {
  if (palScrim) return;
  palScrim = document.createElement('div');
  palScrim.className = 'pal-scrim';
  palScrim.innerHTML = `<div class="pal" role="dialog" aria-label="Command palette">
    <div class="pal-input"><span class="ic">${icon('search', 14)}</span>
      <input id="palInput" placeholder="Commands, components, objects…" aria-label="Command" spellcheck="false">
      <span class="kbd">esc</span></div>
    <div class="pal-res" id="palRes" role="listbox"></div>
    <div class="pal-foot"><span>↑↓ navigate</span><span>↵ run</span><span>esc dismiss</span></div>
  </div>`;
  document.body.appendChild(palScrim);
  const input = $('#palInput');
  input.oninput = () => { palIndex = 0; renderPalette(); };
  input.onkeydown = (e) => {
    if (e.key === 'ArrowDown') { palIndex = Math.min(palIndex + 1, palItems.length - 1); renderPalette(); e.preventDefault(); }
    else if (e.key === 'ArrowUp') { palIndex = Math.max(0, palIndex - 1); renderPalette(); e.preventDefault(); }
    else if (e.key === 'Enter') { const it = palItems[palIndex]; closePalette(); it && it.run(); }
    else if (e.key === 'Escape') closePalette();
  };
  palScrim.onpointerdown = (e) => {
    if (e.target === palScrim) return closePalette();
    const it = e.target.closest('.pal-item');
    if (it && it.dataset.i != null) { const c = palItems[+it.dataset.i]; closePalette(); c && c.run(); }
  };
  renderPalette();
  requestAnimationFrame(() => input.focus());
}
function closePalette() { if (palScrim) { palScrim.remove(); palScrim = null; palItems = []; } }
function renderPalette() {
  const q = $('#palInput').value.toLowerCase();
  palItems = commands().filter(c => c.label.toLowerCase().includes(q));
  palIndex = clamp(palIndex, 0, Math.max(0, palItems.length - 1));
  $('#palRes').innerHTML = palItems.length ? palItems.map((c, i) =>
    `<div class="pal-item" role="option" aria-selected="${i === palIndex}" data-i="${i}">
      <span class="ic">${icon(c.icon || 'cube', 13)}</span>${c.label}
      <span class="kk">${c.kbd || ''}</span></div>`).join('')
    : `<div class="pal-item"><span style="color:var(--t3)">No match</span></div>`;
}

/* ================================================================ pointer == */
const stage = $('#stage');
let drag = null;

stage.addEventListener('pointerdown', e => {
  if (e.button === 1 || (e.button === 0 && e.altKey)) {
    drag = { mode: 'orbit', x: e.clientX, y: e.clientY };
    stage.classList.add('dragging');
    stage.setPointerCapture(e.pointerId);
    return;
  }
  if (e.button !== 0) return;

  const portEl = e.target.closest('[data-port]');
  if (portEl && S.tool === 'route') {
    const [id, side] = portEl.dataset.port.split(':');
    routePort(id, +side);
    return;
  }

  const hit = pickPart(e.clientX, e.clientY);
  const world = groundPoint(e.clientX, e.clientY, 0);

  if (S.tool === 'place' && S.placeKind) {
    const g = groundPoint(e.clientX, e.clientY, 0.5);
    if (g) addPart(S.placeKind, snapVal(g[0]), snapVal(g[2]));
    return;
  }
  if (S.tool === 'measure') {
    if (!world) return;
    if (!S.measure) S.measure = { a: world, b: null };
    else if (!S.measure.b) S.measure.b = world;
    else S.measure = { a: world, b: null };
    draw();
    return;
  }
  if (S.tool === 'route') { if (hit) routePort(hit.id, 0); return; }

  /* select tool */
  if (hit) {
    if (e.shiftKey) select([hit.id], true);
    else if (!S.sel.includes(hit.id)) select([hit.id]);
    else commit();

    const p = part(hit.id);
    if (p && S.sel.includes(p.id)) {
      drag = {
        mode: 'move', x: e.clientX, y: e.clientY, planeY: p.y,
        ids: S.sel.map(id => ({ id, ox: part(id).x, oz: part(id).z })),
        moved: false, historyPushed: false
      };
      stage.setPointerCapture(e.pointerId);
    }
  } else {
    if (!e.shiftKey) select([]);
  }
});

stage.addEventListener('pointermove', e => {
  const coords = $('#vpCoords');
  const g = groundPoint(e.clientX, e.clientY, 0.5);
  if (g && S.tool !== 'select') {
    coords.hidden = false;
    coords.textContent = `${snapVal(g[0]).toFixed(2)} , ${snapVal(g[2]).toFixed(2)} mm`;
  } else coords.hidden = true;

  if (drag && drag.mode === 'orbit') {
    cam.yaw -= (e.clientX - drag.x) * 0.008;
    cam.pitch = clamp(cam.pitch + (e.clientY - drag.y) * 0.006, -0.08, 1.35);
    cam.userZoom = true;
    drag.x = e.clientX; drag.y = e.clientY;
    draw();
    return;
  }
  if (drag && drag.mode === 'move') {
    const gp = groundPoint(e.clientX, e.clientY, drag.planeY);
    if (!gp) return;
    const start = groundPoint(drag.x, drag.y, drag.planeY);
    if (!start) return;
    const dx = gp[0] - start[0], dz = gp[2] - start[2];
    if (Math.abs(dx) > 0.001 || Math.abs(dz) > 0.001) {
      if (!drag.historyPushed) { pushHistory(); drag.historyPushed = true; }
      drag.moved = true;
    }
    drag.ids.forEach(({ id, ox, oz }) => {
      const p = part(id); if (!p) return;
      let nx = ox + dx, nz = oz + dz;
      if (e.shiftKey) { if (Math.abs(dx) > Math.abs(dz)) nz = oz; else nx = ox; }
      p.x = round(snapVal(nx), 1000);
      p.z = round(snapVal(nz), 1000);
    });
    const p = primary();
    if (p) updateFieldsLive(p);
    draw();
    return;
  }

  /* hover */
  if (S.tool === 'select' || S.tool === 'route') {
    const hit = pickPart(e.clientX, e.clientY);
    const id = hit ? hit.id : null;
    if (id !== S.hover) { S.hover = id; draw(); }
  }
});

stage.addEventListener('pointerup', e => {
  if (drag && drag.mode === 'move' && drag.moved) {
    toast(`Moved ${drag.ids.length > 1 ? drag.ids.length + ' objects' : primary()?.name || 'object'}`, 'move');
    commit();
  }
  drag = null;
  stage.classList.remove('dragging');
  try { stage.releasePointerCapture(e.pointerId); } catch (_) {}
});
stage.addEventListener('pointerleave', () => {
  if (S.hover) { S.hover = null; draw(); }
  $('#vpCoords').hidden = true;
});
stage.addEventListener('wheel', e => {
  e.preventDefault();
  cam.userZoom = true;
  cam.dist = clamp(cam.dist + Math.sign(e.deltaY) * 0.7, 3, 40);
  draw();
}, { passive: false });
stage.addEventListener('dblclick', e => {
  const hit = pickPart(e.clientX, e.clientY);
  if (hit) { cam.target = [hit.x, hit.y, hit.z]; fitView(); }
});

/* ------------------------------------------------------------- outliner io -- */
$('#outList').addEventListener('click', e => {
  const eye = e.target.closest('[data-eye]');
  if (eye) { e.stopPropagation(); toggleVisibility(eye.dataset.eye); return; }
  const grp = e.target.closest('[data-group]');
  if (grp) {
    const k = grp.dataset.group;
    S.expanded.has(k) ? S.expanded.delete(k) : S.expanded.add(k);
    renderOutliner(); return;
  }
  const row = e.target.closest('[data-id]');
  if (row) select([row.dataset.id], e.shiftKey || e.metaKey || e.ctrlKey);
});
$('#outList').addEventListener('dblclick', e => {
  const row = e.target.closest('[data-id]');
  if (row) startRename(row.dataset.id);
});
function startRename(id) {
  const row = $(`#outList .orow[data-id="${id}"]`);
  if (!row) return;
  const p = part(id);
  row.innerHTML = `<span class="tw"></span><input class="rename-input" value="${p.name}">`;
  const input = $('.rename-input', row);
  input.focus(); input.select();
  const finish = (ok) => {
    if (ok && input.value.trim()) { pushHistory(); p.name = input.value.trim(); }
    commit(); revealSelection();
  };
  input.onkeydown = ev => {
    if (ev.key === 'Enter') finish(true);
    else if (ev.key === 'Escape') finish(false);
    ev.stopPropagation();
  };
  input.onblur = () => finish(true);
}

/* ---------------------------------------------------------- properties io -- */
$('#propBody').addEventListener('click', e => {
  const gh = e.target.closest('.gh');
  if (gh) {
    const g = gh.closest('.pgroup');
    g.dataset.open = g.dataset.open === 'false' ? 'true' : 'false';
  }
});

let scrub = null;
$('#propBody').addEventListener('pointerdown', e => {
  const f = e.target.closest('.num');
  if (!f) return;
  const p = primary(); if (!p) return;
  scrub = { key: f.dataset.fld, x0: e.clientX, v0: p[f.dataset.fld], step: +f.dataset.step, node: f, p, pushed: false };
  f.setPointerCapture(e.pointerId);
  e.preventDefault();
});
$('#propBody').addEventListener('pointermove', e => {
  if (!scrub) return;
  const mult = e.shiftKey ? 0.1 : 1;
  const next = scrub.v0 + (e.clientX - scrub.x0) * scrub.step * mult * 0.5;
  const val = Math.max(0.01, round(next, 1000));
  if (!scrub.pushed) { pushHistory(); scrub.pushed = true; }
  scrub.p[scrub.key] = val;
  scrub.node.querySelector('.v').textContent = val.toFixed(2);
  updateFieldsLive(scrub.p);
  draw();
});
$('#propBody').addEventListener('pointerup', () => {
  if (scrub) { scrub = null; renderProps(); commit(); }
});
$('#propBody').addEventListener('dblclick', e => {
  const f = e.target.closest('.num');
  if (!f) return;
  const p = primary(); if (!p) return;
  const key = f.dataset.fld;
  const cur = p[key].toFixed(2);
  f.innerHTML = `<input value="${cur}"><span class="u">mm</span>`;
  const input = $('input', f);
  input.focus(); input.select();
  const done = (ok) => {
    if (ok) {
      const v = parseFloat(input.value);
      if (!Number.isNaN(v)) { pushHistory(); p[key] = Math.max(0.01, round(v, 1000)); }
    }
    renderProps(); commit();
  };
  input.onkeydown = ev => {
    if (ev.key === 'Enter') done(true);
    else if (ev.key === 'Escape') done(false);
    ev.stopPropagation();
  };
  input.onblur = () => done(true);
});
$('#propBody').addEventListener('change', e => {
  const sel = e.target.closest('[data-mat]');
  if (sel) toast(`Surface set to ${sel.value}`, 'layers');
});

/* ------------------------------------------------------------- toolbar io -- */
$('#toolGroup').addEventListener('click', e => {
  const b = e.target.closest('[data-tool]');
  if (b) setTool(b.dataset.tool);
});
$('#shadeSeg').innerHTML = ['wire', 'solid', 'xray'].map(m =>
  `<button data-shade="${m}" aria-pressed="${m === 'solid'}">${
    { wire: 'Wire', solid: 'Solid', xray: 'X-ray' }[m]}</button>`).join('');
$('#shadeSeg').addEventListener('click', e => {
  const b = e.target.closest('[data-shade]');
  if (b) setShade(b.dataset.shade);
});
$('#snapBtn').onclick = toggleSnap;
$('#gridBtn').onclick = toggleGrid;
$('#fitBtn').onclick = fitView;
$('#orbitYaw').oninput = e => { cam.yaw = (+e.target.value) * Math.PI / 180; cam.userZoom = true; draw(); };

/* ------------------------------------------------------------- library io -- */
$('#libSearch').oninput = e => {
  libFilter = e.target.value;
  $('#libClear').hidden = !libFilter;
  renderLibrary();
};
$('#libClear').onclick = () => { libFilter = ''; $('#libSearch').value = ''; $('#libClear').hidden = true; renderLibrary(); };
$('#libList').addEventListener('click', e => {
  const row = e.target.closest('[data-lib]');
  if (!row) return;
  S.placeKind = row.dataset.lib;
  setTool('place');
  renderLibrary();
});
$('#libList').addEventListener('dblclick', e => {
  const row = e.target.closest('[data-lib]');
  if (row) { addPart(row.dataset.lib, 0, 0); }
});

/* --------------------------------------------------------------- misc io --- */
$('#playBtn').onclick = togglePlay;
$('#stepBtn').onclick = stepSim;
$('#resetBtn').onclick = resetSim;
$('#statBtn').onclick = toggleStats;
$('#warnBtn').onclick = showWarnings;
$('#palBtn').onclick = openPalette;
$('#palIc').innerHTML = icon('search', 12, 1.5);
$('#visBtn').onclick = () => { const p = primary(); if (p) toggleVisibility(p.id); };
$('#newCompBtn').onclick = () => { S.placeKind = 'chamber'; setTool('place'); renderLibrary(); };
$('#vpMenuBtn').onclick = (e) => { e.stopPropagation(); openMenu(MENUS.find(m => m.id === 'view'), $('#vpMenuBtn')); };
$('#outMenuBtn').onclick = (e) => { e.stopPropagation(); openMenu(MENUS.find(m => m.id === 'select'), $('#outMenuBtn')); };
$('#brandBtn').onclick = showAbout;
$('#docName').ondblclick = () => {
  const name = prompt('Design name', db.name);
  if (name && name.trim()) { pushHistory(); db.name = name.trim(); commit(); }
};
$('#tlZoom').oninput = e => { S.pxPerPs = +e.target.value; renderTimeline(); };
$('#tlBody').addEventListener('pointerdown', e => {
  if (e.target.closest('.lane')) {
    const r = $('#tlBody').getBoundingClientRect();
    S.t = clamp((e.clientX - r.left - 148) / S.pxPerPs, 0, S.span);
    updatePlayhead();
  }
});

/* theme */
function applyTheme() {
  document.documentElement.dataset.theme = S.theme;
  $('#themeBtn').innerHTML = icon(S.theme === 'dark' ? 'sun' : 'moon', 14, 1.5);
  localStorage.setItem('prismstudio.theme', S.theme);
  draw();
}
$('#themeBtn').onclick = () => { S.theme = S.theme === 'dark' ? 'light' : 'dark'; applyTheme(); };

/* splitters */
$$('.splitter').forEach(sp => {
  sp.addEventListener('pointerdown', e => {
    const side = sp.dataset.split;
    sp.classList.add('dragging');
    sp.setPointerCapture(e.pointerId);
    const move = ev => {
      if (side === 'left') {
        const w = clamp(ev.clientX - sp.getBoundingClientRect().left + S.leftW, 150, 340);
        S.leftW = w;
        $('#main').style.gridTemplateColumns = `${w}px 4px minmax(0,1fr) 4px ${S.rightW}px`;
      } else {
        const rect = $('#rightPanel').getBoundingClientRect();
        const w = clamp(rect.right - ev.clientX, 190, 400);
        S.rightW = w;
        $('#main').style.gridTemplateColumns = `${S.leftW}px 4px minmax(0,1fr) 4px ${w}px`;
      }
      draw();
    };
    const up = () => {
      sp.classList.remove('dragging');
      sp.removeEventListener('pointermove', move);
      sp.removeEventListener('pointerup', up);
      renderTimeline();
    };
    sp.addEventListener('pointermove', move);
    sp.addEventListener('pointerup', up);
  });
});

/* keyboard */
document.addEventListener('keydown', e => {
  const typing = /INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName);
  const mod = e.metaKey || e.ctrlKey;

  if (mod && e.key.toLowerCase() === 'k') { e.preventDefault(); openPalette(); return; }
  if (mod && e.key.toLowerCase() === 'j') { e.preventDefault(); S.theme = S.theme === 'dark' ? 'light' : 'dark'; applyTheme(); return; }
  if (mod && e.key.toLowerCase() === 's') { e.preventDefault(); saveScene(); toast('Design saved', 'save', 'ok'); return; }
  if (mod && e.key.toLowerCase() === 'z') { e.preventDefault(); e.shiftKey ? redo() : undo(); return; }
  if (mod && e.key.toLowerCase() === 'd') { e.preventDefault(); duplicateSelected(); return; }
  if (mod && e.key.toLowerCase() === 'a') { e.preventDefault(); select(db.parts.map(p => p.id)); return; }
  if (e.key === 'Escape') {
    if (palScrim) return closePalette();
    if (!scrim.hidden) return closeDialog();
    if ($('.menu')) return closeMenu();
    if (S.routeFrom) return cancelRoute();
    if (S.measure) { S.measure = null; return draw(); }
    if (S.sel.length) return select([]);
    return;
  }
  if (typing) return;

  if (e.key === 'v') setTool('select');
  else if (e.key === 'r') setTool('route');
  else if (e.key === 'm') setTool('measure');
  else if (e.key === 'p') setTool('place');
  else if (e.key === 'f') fitView();
  else if (e.key === 'g') toggleGrid();
  else if (e.key === 's') toggleSnap();
  else if (e.key === ' ') { e.preventDefault(); togglePlay(); }
  else if (e.key === 'ArrowRight') stepSim();
  else if (e.key === 'Home') resetSim();
  else if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); deleteSelected(); }
  else if (e.key === 'F2' && primary()) startRename(primary().id);
  else if (e.key === '?' || (e.key === '/' && e.shiftKey)) showShortcuts();
  else if (e.key === 'ArrowUp' || e.key === 'ArrowDown' || e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
    const p = primary(); if (!p) return;
    if (!e.shiftKey && !e.altKey) return;
    const step = e.altKey ? S.snapStep : 1;
    if (e.key === 'ArrowUp') p.z -= step;
    if (e.key === 'ArrowDown') p.z += step;
    if (e.key === 'ArrowLeft') p.x -= step;
    if (e.key === 'ArrowRight') p.x += step;
    pushHistory(); updateFieldsLive(p); draw(); e.preventDefault();
  }
});

/* ------------------------------------------------------------------- boot -- */
new ResizeObserver(() => { draw(); }).observe(stage);
window.addEventListener('resize', () => draw());

window.addEventListener('error', ev => {
  const msg = (ev.message || 'script error') + ' @ ' + (ev.filename || '').split('/').pop() + ':' + ev.lineno;
  const bar = document.createElement('div');
  bar.style.cssText = 'position:fixed;left:0;right:0;bottom:0;z-index:999;padding:6px 10px;' +
    'background:#4a1d1b;color:#ffd9d6;font:11px/1.4 monospace;white-space:pre-wrap';
  bar.textContent = 'Runtime error: ' + msg;
  document.body.appendChild(bar);
});

applyTheme();
renderTools();
S.sel = ['ch1'];
S.expanded.add('chamber');
setTool('select');
H.stack = [snap()]; H.idx = 0;
commit();
setTimeout(() => { revealSelection(); }, 400);

/* capture state: ?palette=1 opens the palette, ?sel=<id>, ?tool=route */
const QP = new URLSearchParams(location.search);
if (QP.get('sel')) { S.sel = [QP.get('sel')]; if (part(QP.get('sel'))) S.expanded.add(part(QP.get('sel')).kind); }
if (QP.get('tool')) setTool(QP.get('tool'));
if (QP.get('palette') === '1') setTimeout(openPalette, 300);

/* opt-in smoke test: ?selftest=1 runs a scripted pass and prints results */
if (new URLSearchParams(location.search).get('selftest') === '1') {
  const log = [];
  const check = (name, fn) => {
    try { fn(); log.push('PASS  ' + name); }
    catch (err) { log.push('FAIL  ' + name + ' — ' + err.message); }
  };
  const box = document.createElement('pre');
  box.style.cssText = 'position:fixed;left:8px;top:8px;z-index:9999;padding:10px;border-radius:6px;' +
    'background:#101216;color:#9fe0a8;font:11px/1.5 monospace;box-shadow:0 8px 24px rgba(0,0,0,.6)';
  setTimeout(() => {
    check('select by id', () => { select(['ch1']); if (!S.sel.includes('ch1')) throw new Error('not selected'); });
    check('place component', () => { const before = db.parts.length; addPart('detector', 1, 1);
      if (db.parts.length !== before + 1) throw new Error('not added'); });
    check('duplicate', () => { const before = db.parts.length; duplicateSelected();
      if (db.parts.length !== before + 1) throw new Error('not duplicated'); });
    check('move part', () => { const p = part('ch1'); p.x = 2.5; updateFieldsLive(p); draw();
      if (Math.abs(part('ch1').x - 2.5) > 1e-6) throw new Error('move failed'); });
    check('route waveguide', () => { const before = db.links.length; routePort('em3', 0); routePort('ch1', 1);
      if (db.links.length !== before + 1) throw new Error('link not created'); });
    check('undo route', () => { undo(); if (db.links.length !== 4) throw new Error('links=' + db.links.length); });
    check('delete selection', () => { select([part('em3').id]); const before = db.parts.length;
      deleteSelected(); if (db.parts.length !== before - 1) throw new Error('not deleted'); });
    check('visibility toggle', () => { toggleVisibility('det2');
      if (part('det2').visible !== false) throw new Error('still visible'); toggleVisibility('det2'); });
    check('shading modes', () => { setShade('wire'); if (S.shade !== 'wire') throw new Error('wire'); setShade('solid'); });
    check('timeline play', () => { togglePlay(); if (!S.playing) throw new Error('not playing'); togglePlay(); });
    check('snap + grid', () => { toggleSnap(); toggleGrid(); toggleSnap(); toggleGrid(); });
    check('validation report', () => { if (!Array.isArray(allWarnings())) throw new Error('no report'); });
    check('persistence', () => { saveScene(); if (!localStorage.getItem(STORE_KEY)) throw new Error('not saved'); });
    check('menus render', () => { MENUS.forEach(m => m.items()); });
    check('palette commands', () => { if (!commands().length) throw new Error('no commands'); });
    check('render props', () => { select([part('tile1').id]); renderProps(); });
    box.textContent = log.join('\n') + '\n\n' + log.filter(l => l.startsWith('PASS')).length + '/' + log.length + ' passed';
    document.body.appendChild(box);
  }, 600);
}
})();
