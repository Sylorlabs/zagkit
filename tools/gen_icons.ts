#!/usr/bin/env bun
// tools/gen_icons.ts — generate kit/icons_gen.zag from the real Lucide
// icon node arrays in koryphaios-mobile/node_modules/lucide-react-native.
// Each icon is flattened to polylines on the 24-unit Lucide viewBox and
// emitted as ip()/istroke() calls (stroke width comes from kit's istroke,
// which is 2pt with round caps/joins via raster stroke_polyline).
import { readFileSync, writeFileSync } from "fs";

const ICONS: Record<string, string> = {
  IC_HOUSE: "house", IC_CHATS: "messages-square", IC_BOT: "bot",
  IC_ACTIVITY: "activity", IC_SETTINGS: "settings", IC_CHEV_R: "chevron-right",
  IC_CHEV_L: "chevron-left", IC_CHEV_D: "chevron-down", IC_PLUS: "plus",
  IC_SEND: "send", IC_BELL: "bell", IC_MORE: "ellipsis", IC_CHECK: "check",
  IC_X: "x", IC_MONITOR: "monitor", IC_SEARCH: "search", IC_CPU: "cpu",
  IC_WAND: "wand-sparkles", IC_PLUG: "plug", IC_BRAIN: "brain", IC_MIC: "mic",
  IC_IMAGE: "image", IC_FILM: "film", IC_PALETTE: "palette",
  IC_CHART: "chart-column", IC_USERS: "users", IC_NOTE: "file-text",
  IC_ARCHIVE: "archive", IC_FLASK: "flask-conical", IC_FILE: "file",
  IC_REFRESH: "refresh-cw", IC_PAUSE: "pause", IC_STOP: "square",
  // kit v0.2 additions (constants 34+ in kit/kit.zag)
  IC_PANEL: "panel-left", IC_FOLDER: "folder", IC_FOLDER_OPEN: "folder-open",
  IC_FOLDER_PLUS: "folder-plus", IC_HISTORY: "clock", IC_BRANCH: "git-branch",
  IC_SPARKLES: "sparkles", IC_TRASH: "trash", IC_COPY: "copy", IC_PENCIL: "pencil",
  IC_SHIELD: "shield-check", IC_QUESTION: "circle-question-mark", IC_UNDO: "rotate-ccw",
  IC_LOGOUT: "log-out", IC_LAYERS: "layers", IC_TERMINAL: "square-terminal",
  IC_ARROW_UP: "arrow-up", IC_MINUS: "minus", IC_PANEL_OPEN: "menu",
  // kit v0.4: activity glyphs (kit/fx.zag k_activity) and richer rows
  IC_BULB: "lightbulb", IC_WRENCH: "wrench", IC_BOOK: "book-open", IC_EYE: "eye",
  IC_ZAP: "zap", IC_CIRCLE_CHECK: "circle-check", IC_CIRCLE_X: "circle-x",
  IC_GLOBE: "globe", IC_LIST_CHECKS: "list-checks", IC_HAMMER: "hammer",
  IC_SCAN: "scan-search", IC_SHRINK: "minimize-2", IC_HOURGLASS: "hourglass",
  IC_ASK: "message-circle-question-mark", IC_GAUGE: "gauge", IC_ROCKET: "rocket",
  IC_PEN: "pen-line", IC_DOT: "circle-dot", IC_MERGE: "git-merge", IC_LOADER: "loader-circle",
};
const SRC = "/Users/Shared/micah/Documents/koryphaios-mobile/node_modules/lucide-react-native/dist/esm/icons";
const OUT = new URL("../kit/icons_gen.zag", import.meta.url).pathname;

// ---------- SVG path parsing ----------
type Pt = [number, number];
const K = 0.5522847498307936; // circle->cubic kappa

function arcToCubics(x1: number, y1: number, rx0: number, ry0: number, rot: number,
  large: number, sweep: number, x2: number, y2: number): number[][] {
  // SVG endpoint -> center parametrization, then cubic segments
  let rx = Math.abs(rx0), ry = Math.abs(ry0);
  const phi = rot * Math.PI / 180;
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
  const x1p = Math.cos(phi) * dx + Math.sin(phi) * dy;
  const y1p = -Math.sin(phi) * dx + Math.cos(phi) * dy;
  let lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
  if (lam > 1) { const s = Math.sqrt(lam); rx *= s; ry *= s; }
  const num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
  const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
  let co = den === 0 ? 0 : Math.sqrt(Math.max(0, num / den));
  if (large === sweep) co = -co;
  const cxp = co * rx * y1p / ry, cyp = -co * ry * x1p / rx;
  const cx = Math.cos(phi) * cxp - Math.sin(phi) * cyp + (x1 + x2) / 2;
  const cy = Math.sin(phi) * cxp + Math.cos(phi) * cyp + (y1 + y2) / 2;
  const ang = (ux: number, uy: number, vx: number, vy: number) => {
    const d = Math.hypot(ux, uy) * Math.hypot(vx, vy);
    let a = Math.acos(Math.max(-1, Math.min(1, (ux * vx + uy * vy) / d)));
    if (ux * vy - uy * vx < 0) a = -a;
    return a;
  };
  const t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
  let dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
  if (sweep === 0 && dt > 0) dt -= 2 * Math.PI;
  if (sweep === 1 && dt < 0) dt += 2 * Math.PI;
  const n = Math.max(1, Math.ceil(Math.abs(dt) / (Math.PI / 2)));
  const out: number[][] = [];
  const seg = dt / n;
  const pt = (t: number): Pt => [
    cx + rx * Math.cos(t) * Math.cos(phi) - ry * Math.sin(t) * Math.sin(phi),
    cy + rx * Math.cos(t) * Math.sin(phi) + ry * Math.sin(t) * Math.cos(phi)];
  const dpt = (t: number): Pt => [
    -rx * Math.sin(t) * Math.cos(phi) - ry * Math.cos(t) * Math.sin(phi),
    -rx * Math.sin(t) * Math.sin(phi) + ry * Math.cos(t) * Math.cos(phi)];
  for (let i = 0; i < n; i++) {
    const a0 = t1 + i * seg, a1 = a0 + seg;
    const h = 4 / 3 * Math.tan(seg / 4);
    const p0 = pt(a0), p1 = pt(a1), d0 = dpt(a0), d1 = dpt(a1);
    out.push([p0[0] + h * d0[0], p0[1] + h * d0[1],
              p1[0] - h * d1[0], p1[1] - h * d1[1], p1[0], p1[1]]);
  }
  return out;
}

// path tokenizer: numbers, commands, and arc flags as single digits
// (minified paths pack them: "a1.5 1.5 0 00-2.4-1.5" = flags 0,0 then -2.4)
function tokenize(d: string): string[] {
  const out: string[] = [];
  const numRe = /^-?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?/;
  let i = 0, cmd = "", argi = 0;
  while (i < d.length) {
    const ch = d[i];
    if (/[MmLlHhVvCcSsQqTtAaZz]/.test(ch)) { out.push(ch); cmd = ch; argi = 0; i++; continue; }
    if (/[\s,]/.test(ch)) { i++; continue; }
    if ((cmd === "A" || cmd === "a") && (argi % 7 === 3 || argi % 7 === 4) && (ch === "0" || ch === "1")) {
      out.push(ch); argi++; i++; continue;
    }
    const m = d.slice(i).match(numRe);
    if (!m) { i++; continue; }
    out.push(m[0]); argi++; i += m[0].length;
  }
  return out;
}

// flatten a path `d` into subpaths of points (each a stroked polyline)
function parsePath(d: string): { pts: Pt[]; closed: boolean }[] {
  const toks = tokenize(d);
  const subs: { pts: Pt[]; closed: boolean }[] = [];
  let i = 0, x = 0, y = 0, sx = 0, sy = 0, px = 0, py = 0, pcx = 0, pcy = 0;
  let cur: Pt[] = [];
  const num = () => parseFloat(toks[i++]);
  const push = (a: number, b: number) => { cur.push([a, b]); px = a; py = b; };
  const flush = (closed: boolean) => { if (cur.length > 1) subs.push({ pts: cur, closed }); cur = []; };
  while (i < toks.length) {
    const c = toks[i++];
    const rel = c >= 'a' && c <= 'z';
    const C = c.toUpperCase();
    if (C === 'Z') { push(sx, sy); flush(true); x = sx; y = sy; continue; }
    const take = (n: number) => { const v: number[] = []; for (let k = 0; k < n; k++) v.push(num()); return v; };
    let mcount = 0;
    do {
      mcount++;
      if (C === 'M' && mcount === 1) { const [a, b] = take(2); x = rel ? x + a : a; y = rel ? y + b : b;
        if (cur.length > 1) flush(false);
        cur = [[x, y]]; sx = x; sy = y; px = x; py = y; }
      else if (C === 'M') { const [a, b] = take(2); x = rel ? x + a : a; y = rel ? y + b : b; push(x, y); }
      else if (C === 'L') { const [a, b] = take(2); x = rel ? x + a : a; y = rel ? y + b : b; push(x, y); }
      else if (C === 'H') { const [a] = take(1); x = rel ? x + a : a; push(x, y); }
      else if (C === 'V') { const [a] = take(1); y = rel ? y + a : a; push(x, y); }
      else if (C === 'C') { const [a, b, c2, d2, e, f] = take(6);
        const p1 = rel ? [x + a, y + b] : [a, b], p2 = rel ? [x + c2, y + d2] : [c2, d2], pe = rel ? [x + e, y + f] : [e, f];
        flattenCubic(px, py, p1[0], p1[1], p2[0], p2[1], pe[0], pe[1], cur);
        x = pe[0]; y = pe[1]; px = x; py = y; pcx = p2[0]; pcy = p2[1]; }
      else if (C === 'S') { const [c2, d2, e, f] = take(4);
        const p1 = [2 * px - pcx, 2 * py - pcy], p2 = rel ? [x + c2, y + d2] : [c2, d2], pe = rel ? [x + e, y + f] : [e, f];
        flattenCubic(px, py, p1[0], p1[1], p2[0], p2[1], pe[0], pe[1], cur);
        x = pe[0]; y = pe[1]; px = x; py = y; pcx = p2[0]; pcy = p2[1]; }
      else if (C === 'Q') { const [a, b, e, f] = take(4);
        const q = rel ? [x + a, y + b] : [a, b], pe = rel ? [x + e, y + f] : [e, f];
        flattenQuad(px, py, q[0], q[1], pe[0], pe[1], cur);
        x = pe[0]; y = pe[1]; px = x; py = y; }
      else if (C === 'A') { const [r0, r1, rot, l, s, e, f] = take(7);
        const pe = rel ? [x + e, y + f] : [e, f];
        // each cubic segment starts where the previous one ended
        let ax = x, ay = y;
        for (const cb of arcToCubics(x, y, r0, r1, rot, l, s, pe[0], pe[1])) {
          flattenCubic(ax, ay, cb[0], cb[1], cb[2], cb[3], cb[4], cb[5], cur);
          ax = cb[4]; ay = cb[5];
        }
        x = pe[0]; y = pe[1]; px = x; py = y; }
      else break;
    } while (i < toks.length && !/[A-Za-z]/.test(toks[i]));
  }
  flush(false);
  return subs;
}

function flattenCubic(x0: number, y0: number, x1: number, y1: number,
  x2: number, y2: number, x3: number, y3: number, out: Pt[]) {
  const n = 8;
  for (let k = 1; k <= n; k++) {
    const t = k / n, u = 1 - t;
    out.push([u*u*u*x0 + 3*u*u*t*x1 + 3*u*t*t*x2 + t*t*t*x3,
              u*u*u*y0 + 3*u*u*t*y1 + 3*u*t*t*y2 + t*t*t*y3]);
  }
}
function flattenQuad(x0: number, y0: number, x1: number, y1: number, x2: number, y2: number, out: Pt[]) {
  const n = 6;
  for (let k = 1; k <= n; k++) {
    const t = k / n, u = 1 - t;
    out.push([u*u*x0 + 2*u*t*x1 + t*t*x2, u*u*y0 + 2*u*t*y1 + t*t*y2]);
  }
}

// node arrays -> subpath polylines
function nodeToSubs(tag: string, a: any): { pts: Pt[]; closed: boolean }[] {
  if (tag === "path") return parsePath(a.d);
  if (tag === "circle" || tag === "ellipse") {
    const cx = +a.cx, cy = +a.cy, rx = tag === "circle" ? +a.r : +a.rx, ry = tag === "circle" ? +a.r : +a.ry;
    const pts: Pt[] = [[cx + rx, cy]];
    flattenCubic(cx + rx, cy, cx + rx, cy + K * ry, cx + K * rx, cy + ry, cx, cy + ry, pts);
    flattenCubic(cx, cy + ry, cx - K * rx, cy + ry, cx - rx, cy + K * ry, cx - rx, cy, pts);
    flattenCubic(cx - rx, cy, cx - rx, cy - K * ry, cx - K * rx, cy - ry, cx, cy - ry, pts);
    flattenCubic(cx, cy - ry, cx + K * rx, cy - ry, cx + rx, cy - K * ry, cx + rx, cy, pts);
    return [{ pts, closed: true }];
  }
  if (tag === "rect") {
    const x = +a.x, y = +a.y, w = +a.width, h = +a.height;
    let rx = Math.min(+(a.rx ?? a.ry ?? 0), w / 2), ry = Math.min(+(a.ry ?? a.rx ?? 0), h / 2);
    if (!rx) rx = ry; if (!ry) ry = rx;
    if (rx <= 0) return [{ pts: [[x, y], [x + w, y], [x + w, y + h], [x, y + h], [x, y]], closed: true }];
    const pts: Pt[] = [[x + rx, y], [x + w - rx, y]];
    flattenCubic(x + w - rx, y, x + w - rx + K * rx, y, x + w, y + ry - K * ry, x + w, y + ry, pts);
    pts.push([x + w, y + h - ry]);
    flattenCubic(x + w, y + h - ry, x + w, y + h - ry + K * ry, x + w - rx + K * rx, y + h, x + w - rx, y + h, pts);
    pts.push([x + rx, y + h]);
    flattenCubic(x + rx, y + h, x + rx - K * rx, y + h, x, y + h - ry + K * ry, x, y + h - ry, pts);
    pts.push([x, y + ry]);
    flattenCubic(x, y + ry, x, y + ry - K * ry, x + rx - K * rx, y, x + rx, y, pts);
    return [{ pts, closed: true }];
  }
  if (tag === "line") return [{ pts: [[+a.x1, +a.y1], [+a.x2, +a.y2]], closed: false }];
  if (tag === "polyline" || tag === "polygon") {
    const nums = (a.points as string).trim().split(/[\s,]+/).map(Number);
    const pts: Pt[] = [];
    for (let k = 0; k + 1 < nums.length; k += 2) pts.push([nums[k], nums[k + 1]]);
    if (tag === "polygon") pts.push(pts[0]);
    return [{ pts, closed: tag === "polygon" }];
  }
  return [];
}

const f2 = (v: number) => {
  const s = v.toFixed(2);
  return s.includes(".") ? s : s + ".0";
};

let out = `//  icons_gen.zag — GENERATED by tools/gen_icons.ts from the Lucide icon
//  node arrays in koryphaios-mobile/node_modules/lucide-react-native.
//  Do not edit by hand; re-run: bun tools/gen_icons.ts
//  Each icon is polylines on the 24-unit viewBox, stroked 2pt with round
//  caps/joins by kit's istroke -> raster stroke_polyline.

fn k_icon_gen(ui: *Ui, kind: i32, rgb: i32) void {
`;
let first = true;
for (const [ic, name] of Object.entries(ICONS)) {
  const src = readFileSync(`${SRC}/${name}.mjs`, "utf8");
  const ni = src.indexOf("node:");
  if (ni < 0) throw new Error(`no node array in ${name}`);
  let bi = src.indexOf("[", ni), depth = 0, be = bi;
  for (; be < src.length; be++) {
    if (src[be] === "[") depth++;
    else if (src[be] === "]") { depth--; if (depth === 0) break; }
  }
  const node: [string, any][] = eval(src.slice(bi, be + 1));
  out += `${first ? "    if" : "    else if"} (kind == ${ic}) {\n`;
  first = false;
  for (const [tag, attrs] of node) {
    for (const sub of nodeToSubs(tag, attrs)) {
      // keep each stroke run under the 250-point kit buffer
      const pts = sub.pts;
      for (let k = 0; k < pts.length; k += 200) {
        const chunk = pts.slice(k, k + 201);
        for (const [px, py] of chunk) out += `        ip(ui, ${f2(px)}, ${f2(py)});\n`;
        out += `        istroke(ui, rgb);\n`;
      }
    }
  }
  out += `    }\n`;
}
out += `}\n`;
writeFileSync(OUT, out);
console.log(`wrote ${OUT}: ${Object.keys(ICONS).length} icons, ${out.split("\n").length} lines`);
