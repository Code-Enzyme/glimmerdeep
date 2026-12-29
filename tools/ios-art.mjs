// The web game's drawings, written down for the iOS app.
//
// Every picture in the game is painted by code in src/sprites.js and src/chars/ onto small canvases. This runs those
// painters on a canvas that only takes notes, and packs the notes (paths, fills, strokes, gradients, glows) into
// art.bin. The app plays them back with Core Graphics at the exact pixel size it needs, so its art is as sharp as
// the web game's on every screen and can never drift from it. No pixels are stored.
//
// Imported by tools/ios-export.mjs, which writes the file.

const P = 400;              // the pixel size of a tile while taking notes (the painters' caches stop at 400)
const UNIT = 4096;          // numbers are stored as 16-bit steps of 1/4096 tile
const TAU = Math.PI * 2;
export const OP = {
  save: 0, restore: 1, concat: 2, alpha: 3, blend: 4, begin: 5, move: 6, line: 7, quad: 8, curve: 9, close: 10, clip: 11,
  fill: 12, fillRadial: 13, fillLinear: 14, stroke: 15, cap: 16, dash: 17, shadow: 18, child: 19, image: 20,
};
const BLEND = { 'source-over': 0, lighter: 1, 'source-atop': 2, 'destination-out': 3 };

// ---------------------------------------------------------------- a canvas that takes notes

const mul = (m, n) => [
  m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
  m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
  m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5],
];
const inverse = (m) => {
  const d = m[0] * m[3] - m[1] * m[2];
  return [m[3] / d, -m[1] / d, -m[2] / d, m[0] / d, (m[2] * m[5] - m[3] * m[4]) / d, (m[1] * m[4] - m[0] * m[5]) / d];
};
const apply = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
const same = (a, b) => a.every((v, i) => Math.abs(v - b[i]) < 1e-9);

// Curves are kept as lines, quadratics and cubics in the space they were added in.
class Trail {
  segs = [];
  last = null;
  start = null;
  moveTo(x, y) { this.segs.push(['move', x, y]); this.last = this.start = [x, y]; }
  lineTo(x, y) { if (!this.last) { this.moveTo(x, y); return; } this.segs.push(['line', x, y]); this.last = [x, y]; }
  quadraticCurveTo(a, b, x, y) { if (!this.last) this.moveTo(a, b); this.segs.push(['quad', a, b, x, y]); this.last = [x, y]; }
  bezierCurveTo(a, b, c, d, x, y) { if (!this.last) this.moveTo(a, b); this.segs.push(['curve', a, b, c, d, x, y]); this.last = [x, y]; }
  closePath() { if (this.segs.length) { this.segs.push(['close']); this.last = this.start; } }
  rect(x, y, w, h) { this.moveTo(x, y); this.lineTo(x + w, y); this.lineTo(x + w, y + h); this.lineTo(x, y + h); this.closePath(); }
  arc(x, y, r, a0, a1, back) { this.ellipse(x, y, r, r, 0, a0, a1, back); }
  ellipse(cx, cy, rx, ry, rot, a0, a1, back) {
    let sweep = a1 - a0;
    if (!back) sweep = sweep >= TAU ? TAU : ((sweep % TAU) + TAU) % TAU;
    else sweep = -sweep >= TAU ? -TAU : -(((-sweep % TAU) + TAU) % TAU);
    if (Math.abs(a1 - a0) >= TAU - 1e-9 && Math.abs(sweep) < 1e-9) sweep = back ? -TAU : TAU;
    const c = Math.cos(rot);
    const s = Math.sin(rot);
    const at = (ux, uy) => [cx + ux * rx * c - uy * ry * s, cy + ux * rx * s + uy * ry * c];
    const n = Math.max(1, Math.ceil(Math.abs(sweep) / (Math.PI / 2) - 1e-9));
    const d = sweep / n;
    const k = (4 / 3) * Math.tan(d / 4);
    const [sx, sy] = at(Math.cos(a0), Math.sin(a0));
    if (this.last) this.lineTo(sx, sy);
    else this.moveTo(sx, sy);
    for (let i = 0; i < n; i++) {
      const p = a0 + d * i;
      const q = p + d;
      const [x1, y1] = at(Math.cos(p) - k * Math.sin(p), Math.sin(p) + k * Math.cos(p));
      const [x2, y2] = at(Math.cos(q) + k * Math.sin(q), Math.sin(q) - k * Math.cos(q));
      const [x, y] = at(Math.cos(q), Math.sin(q));
      this.bezierCurveTo(x1, y1, x2, y2, x, y);
    }
  }
  arcTo(x1, y1, x2, y2, r) {
    if (!this.last) this.moveTo(x1, y1);
    const [x0, y0] = this.last;
    const a = [x0 - x1, y0 - y1];
    const b = [x2 - x1, y2 - y1];
    const la = Math.hypot(...a);
    const lb = Math.hypot(...b);
    const cross = a[0] * b[1] - a[1] * b[0];
    if (la < 1e-9 || lb < 1e-9 || r < 1e-9 || Math.abs(cross) < 1e-9 * la * lb) { this.lineTo(x1, y1); return; }
    const angle = Math.acos(Math.max(-1, Math.min(1, (a[0] * b[0] + a[1] * b[1]) / (la * lb))));
    const t = r / Math.tan(angle / 2);
    const p = [x1 + (a[0] / la) * t, y1 + (a[1] / la) * t];
    const q = [x1 + (b[0] / lb) * t, y1 + (b[1] / lb) * t];
    this.lineTo(p[0], p[1]);
    const k = (4 / 3) * Math.tan((Math.PI - angle) / 4) * r;   // the handle length of an arc turning by pi - angle
    this.bezierCurveTo(p[0] - (a[0] / la) * k, p[1] - (a[1] / la) * k, q[0] - (b[0] / lb) * k, q[1] - (b[1] / lb) * k, q[0], q[1]);
  }
  mapped(m) {
    const out = new Trail();
    out.segs = this.segs.map(([kind, ...v]) => {
      const w = [];
      for (let i = 0; i < v.length; i += 2) w.push(...apply(m, v[i], v[i + 1]));
      return [kind, ...w];
    });
    out.last = this.last && apply(m, ...this.last);
    out.start = this.start && apply(m, ...this.start);
    return out;
  }
}

// Points along a path, close enough to find its box.
function points(trail) {
  const out = [];
  let at = null;
  for (const [kind, ...v] of trail.segs) {
    if (kind === 'close') continue;
    const all = [];
    for (let i = 0; i < v.length; i += 2) all.push([v[i], v[i + 1]]);
    if (kind === 'quad' || kind === 'curve') {
      const c = [at, ...all];
      for (let i = 1; i < 24; i++) {
        let row = c;
        while (row.length > 1) row = row.slice(1).map((p, j) => [row[j][0] + (p[0] - row[j][0]) * (i / 24), row[j][1] + (p[1] - row[j][1]) * (i / 24)]);
        out.push(row[0]);
      }
    }
    at = all[all.length - 1];
    out.push(at);
  }
  return out;
}

class Gradient {
  stops = [];
  constructor(kind, at) { this.kind = kind; this.at = at; }
  addColorStop(offset, color) { this.stops.push([offset, color]); }
}

class NoteCanvas {
  constructor(w, h) { this.w = w; this.h = h; this.ctx = null; this.reset(); }
  reset() { this.notes = { ops: [], unit: null, scale: 1, own: false, margin: 0, opaque: false, grain: null, pixels: false, copyOf: null, w: this.w, h: this.h }; }
  toDataURL() { return this.notes; }   // src/ui/art.js asks for a picture's address: here, the notes themselves
  get width() { return this.w; }
  set width(v) { this.w = v; this.reset(); if (this.ctx) this.ctx.init(); }
  get height() { return this.h; }
  set height(v) { this.h = v; this.reset(); if (this.ctx) this.ctx.init(); }
  getContext(_, opts) {
    if (!this.ctx) this.ctx = new NoteContext(this);
    if (opts && opts.alpha === false) this.notes.opaque = true;
    return this.ctx;
  }
}

const ALL_SOLID = new Uint8Array(4 * 1200 * 1200).fill(255);

class NoteContext {
  constructor(canvas) { this.canvas = canvas; this.init(); }
  init() {
    this.m = [1, 0, 0, 1, 0, 0];
    this.base = null;       // pixels to units: known at the first drawing
    this.sent = null;       // the transform the player of these notes has by now
    this.stack = [];
    this.trail = new Trail();   // the current path, in pixels
    this.shown = null;          // { trail, version, m } as the notes last gave it
    this.style = { fillStyle: '#000000', strokeStyle: '#000000', lineWidth: 1, lineCap: 'butt', lineJoin: 'miter', globalAlpha: 1, globalCompositeOperation: 'source-over', shadowBlur: 0, shadowColor: 'rgba(0,0,0,0)', dash: [] };
    this.told = { alpha: 1, blend: 0, cap: '00', dash: '', shadow: '' };
    this.imageSmoothingEnabled = true;
    for (const key of Object.keys(this.style)) {
      if (key !== 'dash') Object.defineProperty(this, key, { configurable: true, get: () => this.style[key], set: (v) => { this.style[key] = v; } });
    }
  }
  get notes() { return this.canvas.notes; }
  note(...op) { this.notes.ops.push(op); }

  // ---- transforms
  setTransform(a, b, c, d, e, f) {
    this.m = [a, b, c, d, e, f];
    if (this.canvas.dom && !this.base) {   // a picture for the app's pages: its unit is its width on the page
      const n = this.canvas.width;
      this.base = [n, 0, 0, n, 0, 0];
      this.notes.unit = n / a;
      this.notes.scale = a;
      this.notes.own = true;
      this.sent = [a / n, 0, 0, a / n, 0, 0];
    } else if (!this.base && a > 1) {
      this.base = [a, 0, 0, d, e, f];
      this.notes.unit = a;
      this.notes.margin = e;
      this.sent = [1, 0, 0, 1, 0, 0];
    }
  }
  getTransform() {
    const [a, b, c, d, e, f] = this.m;
    // on the app's pages, claim the scale that makes the painters reach for the pictures they already have
    return this.canvas.dom && NoteCanvas.tile ? { a: P / NoteCanvas.tile, b: 0, c: 0, d: P / NoteCanvas.tile, e, f } : { a, b, c, d, e, f };
  }
  translate(x, y) { this.m = mul(this.m, [1, 0, 0, 1, x, y]); }
  scale(x, y) { this.m = mul(this.m, [x, 0, 0, y, 0, 0]); }
  rotate(r) { this.m = mul(this.m, [Math.cos(r), Math.sin(r), -Math.sin(r), Math.cos(r), 0, 0]); }
  settle() {
    if (!this.base) {   // a picture painted in its own pixels: its unit is its width
      const n = this.canvas.width;
      this.base = [n, 0, 0, n, 0, 0];
      this.notes.unit = n;
      this.notes.own = true;   // its lengths are divided by the unit when they are packed, so no scaling is noted
      this.sent = [1 / n, 0, 0, 1 / n, 0, 0];
    }
    const want = mul(inverse(this.base), this.m);
    if (!same(want, this.sent)) {
      this.note('concat', ...mul(inverse(this.sent), want));
      this.sent = want;
    }
  }
  save() {
    this.settle();
    this.note('save');
    this.stack.push({ m: this.m, sent: this.sent, style: { ...this.style }, told: { ...this.told } });
  }
  restore() {
    const s = this.stack.pop();
    if (!s) return;
    this.note('restore');
    Object.assign(this, { m: s.m, sent: s.sent, style: s.style, told: s.told });
  }

  // ---- paths
  beginPath() { this.trail = new Trail(); this.shown = null; }
  add(name, args) {
    // the current path lives in pixels, so a later transform does not move it
    const local = this.trail.mapped(inverse(this.m));
    const before = local.segs.length;
    local[name](...args);
    const added = new Trail();
    added.segs = local.segs.slice(before);
    const px = added.mapped(this.m);
    this.trail.segs.push(...px.segs);
    this.trail.last = local.last && apply(this.m, ...local.last);
    this.trail.start = local.start && apply(this.m, ...local.start);
    this.shown = null;
  }
  moveTo(...a) { this.add('moveTo', a); }
  lineTo(...a) { this.add('lineTo', a); }
  quadraticCurveTo(...a) { this.add('quadraticCurveTo', a); }
  bezierCurveTo(...a) { this.add('bezierCurveTo', a); }
  closePath() { this.add('closePath', []); }
  rect(...a) { this.add('rect', a); }
  arc(...a) { this.add('arc', a); }
  arcTo(...a) { this.add('arcTo', a); }
  ellipse(...a) { this.add('ellipse', a); }

  // On a stage, a line or shape is noted whole, with what matters about it: its box, colour, width and strength.
  show(paint, trail) {
    let box = null;
    for (const [x, y] of points(trail || this.trail.mapped(inverse(this.m)))) {
      const [px, py] = apply(this.m, x, y);
      box = box ? [Math.min(box[0], px), Math.min(box[1], py), Math.max(box[2], px), Math.max(box[3], py)] : [px, py, px, py];
    }
    const s = this.style;
    this.canvas.stage.push({ paint, box, color: paint === 'fill' ? s.fillStyle : s.strokeStyle, width: s.lineWidth * this.m0(), dash: s.dash.map((v) => v * this.m0()), alpha: s.globalAlpha, add: s.globalCompositeOperation === 'lighter' });
  }
  m0() { return Math.hypot(this.m[0], this.m[1]); }

  tell(trail) {
    this.settle();
    const key = trail || this.trail;
    if (this.shown && this.shown.key === key && same(this.shown.m, this.m)) return;
    this.note('begin');
    for (const seg of (trail || this.trail.mapped(inverse(this.m))).segs) this.note(...seg);
    this.shown = { key, m: this.m };
  }

  // ---- painting
  tellStyle() {
    const s = this.style;
    if (s.globalAlpha !== this.told.alpha) { this.note('alpha', s.globalAlpha); this.told.alpha = s.globalAlpha; }
    const blend = BLEND[s.globalCompositeOperation];
    if (blend === undefined) throw new Error(`no blend ${s.globalCompositeOperation}`);
    if (blend !== this.told.blend) { this.note('blend', blend); this.told.blend = blend; }
    const shadow = s.shadowBlur > 0 ? `${s.shadowColor}|${s.shadowBlur}` : '';
    if (shadow !== this.told.shadow) { this.note('shadow', shadow ? s.shadowColor : 'rgba(0,0,0,0)', shadow ? s.shadowBlur / this.notes.unit : 0); this.told.shadow = shadow; }
  }
  ink(style) {
    if (typeof style === 'string') this.note('fill', style);
    else this.note(style.kind, ...style.at, style.stops);
  }
  fill(path) { if (this.canvas.stage) { this.show('fill', path); return; } this.tell(path); this.tellStyle(); this.ink(this.style.fillStyle); }
  stroke(path) {
    const s = this.style;
    if (this.canvas.stage) { this.show('stroke', path); return; }
    if (typeof s.strokeStyle !== 'string') throw new Error('a gradient stroke');
    this.tell(path);
    this.tellStyle();
    const cap = `${s.lineCap === 'round' ? 1 : 0}${s.lineJoin === 'round' ? 1 : 0}`;
    if (cap !== this.told.cap) { this.note('cap', Number(cap[0]), Number(cap[1])); this.told.cap = cap; }
    const dash = s.dash.join(' ');
    if (dash !== this.told.dash) { this.note('dash', ...s.dash); this.told.dash = dash; }
    this.note('stroke', s.strokeStyle, s.lineWidth);
  }
  clip(path) { this.tell(path); this.note('clip'); }
  fillRect(x, y, w, h) {
    const was = [this.trail, this.shown];
    const box = new Trail();
    box.rect(x, y, w, h);
    if (this.canvas.stage) { this.show('fill', box); return; }
    this.tell(box);
    this.tellStyle();
    this.ink(this.style.fillStyle);
    [this.trail, this.shown] = [was[0], null];
  }
  clearRect() {}
  setLineDash(d) { this.style.dash = d.slice(); }
  createRadialGradient(...at) { return new Gradient('fillRadial', at); }
  createLinearGradient(...at) { return new Gradient('fillLinear', at); }
  createImageData(w, h) { return { data: new Uint8ClampedArray(w * h * 4), width: w, height: h }; }
  putImageData(image) {
    this.notes.pixels = true;
    // the board's darkness is worked out pixel by pixel: keep a copy, and wipe the page it was written on
    if (NoteCanvas.onPixels) NoteCanvas.onPixels(image);
  }
  getImageData(x, y, w, h) { return { data: ALL_SOLID.subarray(0, w * h * 4), width: w, height: h }; }
  drawImage(src, ...at) {
    const from = src.notes;
    if (this.canvas.stage) {   // the notebook's own page: which picture went where
      const [x, y, w, h] = at.length > 4 ? at.slice(4) : at;
      const [px, py] = apply(this.m, x, y);
      this.canvas.stage.push({ notes: from, x: px, y: py, w: (w ?? src.width) * this.m0(), h: (h ?? src.height) * this.m0(), crop: at.length > 4 ? at.slice(0, 4) : null, src, alpha: this.style.globalAlpha, add: this.style.globalCompositeOperation === 'lighter' });
      return;
    }
    if (from.pixels) {   // paper grain, stamped over and over: the first stamp says where it starts
      if (!this.notes.grain) this.notes.grain = { amount: this.style.globalAlpha, x: at[0] / at[2], y: at[1] / at[2] };
      return;
    }
    if (this.canvas.dom) {   // a page: the picture's own square goes here, its margin outside it
      const [x, y, w = src.width, h = src.height] = at;
      const m = from.margin / src.width;
      this.settle();
      this.tellStyle();
      this.note('image', from, x + w * m, y + h * m, w * (1 - 2 * m), h * (1 - 2 * m));
      return;
    }
    if (at.length === 8 && !this.notes.ops.length) { this.canvas.notes = from; return; }   // a crop of the whole picture
    this.tellStyle();
    this.note('child', from);
  }
}

// ---------------------------------------------------------------- taking the notes

function fakeBrowser() {
  const was = { OffscreenCanvas: globalThis.OffscreenCanvas, Path2D: globalThis.Path2D, document: globalThis.document };
  globalThis.OffscreenCanvas = NoteCanvas;
  globalThis.Path2D = Trail;
  globalThis.document = { createElement: () => Object.assign(new NoteCanvas(300, 150), { dom: true }) };
  return () => Object.assign(globalThis, was);
}

export async function recordArt({ accents, lanterns, story, cards, tools }) {
  const restore = fakeBrowser();
  const sprites = await import('../src/sprites.js');
  const glow = await import('../src/chars/glowmark.js');
  const critters = await import('../src/chars/critters.js');
  const pages = await import('../src/ui/art.js');
  const editor = await import('../src/ui/editor.js');
  const chars = await import('../src/chars.js');
  const page = new NoteCanvas(P, P);
  page.stage = [];
  const g = page.getContext('2d');
  const look = (paint) => { page.stage = []; paint(); return page.stage; };
  const book = new Map();   // name -> notes
  const keep = (name, notes) => {
    if (!notes) throw new Error(`no picture for ${name}`);
    if (book.has(name) && book.get(name) !== notes) throw new Error(`two pictures called ${name}`);
    book.set(name, notes);
  };
  const DIRS = ['N', 'E', 'S', 'W'];
  const sides = (nb) => ({ n: !!(nb & 1), e: !!(nb & 2), s: !!(nb & 4), w: !!(nb & 8) });

  // ---- tiles: a seed for each of the eight variants
  const tile = (kind, o) => look(() => sprites.drawTile(g, kind, 0, 0, P, { t: 0, ...o }));
  const seedOf = [];
  for (let seed = 0; seedOf.filter((s) => s !== undefined).length < 8; seed++) {
    const v = variant(seed);
    if (seedOf[v] === undefined) seedOf[v] = seed;
  }
  for (let v = 0; v < 8; v++) {
    keep(`floor.${v}`, tile('floor', { seed: seedOf[v] })[0].notes);
    for (const [ch, channel] of ['A', 'B', 'C'].entries()) {
      for (const on of [0, 1]) {
        keep(`root.${v}.${ch}.${on}`, tile('root', { seed: seedOf[v], channel, pressed: !!on })[0].notes);
        keep(`gate.${v}.${ch}.${on}`, tile('gate', { seed: seedOf[v], channel, open: !!on })[0].notes);
      }
    }
    for (const accent of accents) {
      keep(`bud.${v}.0.${accent}`, tile('bud', { seed: seedOf[v], lit: false, accent })[0].notes);
      const lit = tile('bud', { seed: seedOf[v], lit: true, accent });
      keep(`bud.${v}.1.${accent}`, lit[0].notes);
      keep(`budglow.${accent}`, lit[1].notes);
    }
  }
  for (let nb = 0; nb < 16; nb++) {
    const neighbors = sides(nb);
    for (let v = 0; v < 4; v++) {
      keep(`wall.${v}.${nb}`, tile('wall', { seed: seedOf[v], neighbors })[0].notes);
      const crystal = tile('crystal', { seed: seedOf[v], neighbors, lit: true });
      keep(`crystal.${v}.${nb}`, crystal[0].notes);
      keep(`glint.${v}`, crystal[1].notes);
    }
    for (let v = 0; v < 2; v++) {
      keep(`puddle.${v}.${nb}`, tile('puddle', { seed: seedOf[v], neighbors })[0].notes);
      const hush = tile('hush', { seed: seedOf[v], neighbors });
      keep(`hush.${v}.${nb}`, hush[0].notes);
      keep(`shimmer.${v}.${nb}.0`, hush[1].notes);
      keep(`shimmer.${v}.${nb}.1`, hush[2].notes);
    }
  }
  for (const name of sprites.ICON_NAMES) keep(`icon.${name}`, look(() => sprites.drawIcon(g, name, 0, 0, P))[0].notes);

  // ---- characters: the body, its glow (added over it), and what shows in the dark
  const character = (name, shots, dark) => {
    const whole = shots.filter((s) => s.w > P);   // not the shadow on the floor or a sleepy z
    keep(name, whole.find((s) => !s.add).notes);
    const shine = whole.find((s) => s.add);
    if (shine) keep(`${name}+`, shine.notes);
    if (dark && dark[0]) keep(`${name}*`, dark[0].notes);
  };
  const being = (name, type, o) => character(
    name, look(() => glow.drawCreature(g, type, 0, 0, P, o)), look(() => glow.drawGlow(g, type, 0, 0, P, { ...o, lit: false })).slice(0, o.lit ? 0 : 1),
  );
  const mid = (f, rate) => (f + 0.5) / rate;
  for (let f = 0; f < 12; f++) being(`M1.${f}`, 'M', { t: mid(f, 26), lit: true });
  being('M0.0', 'M', { t: 0, lit: false });
  for (const lit of [0, 1]) {
    for (let f = 0; f < 6; f++) being(`S0${lit}.${f}`, 'S', { t: mid(f, 4), lit: !!lit, hidden: false });
    being(`S1${lit}.0`, 'S', { t: 0, lit: !!lit, hidden: true });
    for (const [d, dir] of DIRS.entries()) {
      for (const [type, rate] of [['T', 6], ['D', 5]]) {
        for (let f = 0; f < 4; f++) being(`${type}${d}1${lit}.${f}`, type, { t: mid(f, rate), dir, lit: !!lit, awake: true });
        being(`${type}${d}0${lit}.0`, type, { t: 0.001, dir, lit: !!lit, awake: false });
      }
    }
    for (const heat of [0, 1]) being(`K${heat}${lit}.0`, 'K', { t: 0, lit: !!lit, heat });
  }
  // a glowing Emberwick looks lit even in a Gloamling's shadow, where its markings show too
  for (let f = 0; f < 4; f++) being(`K21.${f}`, 'K', { t: mid(f, 10), lit: false, heat: 2 });
  for (const [shell, dir] of [[0, '/'], [1, '\\']]) {
    for (let f = 0; f < 8; f++) being(`R${shell}1.${f}`, 'R', { t: mid(f, 5), lit: true, dir });
    for (let f = 0; f < 2; f++) being(`R${shell}0.${f}`, 'R', { t: mid(f, 3), lit: false, dir });
  }
  for (let f = 0; f < 8; f++) being(`O.${f}`, 'O', { t: mid(f, 6), lit: false });
  keep('shadow', look(() => glow.drawCreature(g, 'M', 0, 0, P, { t: 0, lit: true }))[0].notes);
  const asleep = look(() => glow.drawCreature(g, 'T', 0, 0, P, { t: 1, dir: 'S', lit: false, awake: false }));
  keep('zed', asleep[asleep.length - 1].notes);
  const asleepDark = look(() => glow.drawGlow(g, 'T', 0, 0, P, { t: 1, dir: 'S', lit: false, awake: false }));
  keep('zed*', asleepDark[asleepDark.length - 1].notes);
  keep('bridge', look(() => glow.drawBridgeMoth(g, 0, 0, P, { t: 0 }))[0].notes);

  // ---- Wren and the lantern, in every lantern style
  for (const [d, dir] of DIRS.entries()) {
    character(`W${d}0`, look(() => glow.drawWren(g, 0, 0, P, { t: 0, dir })), look(() => glow.drawGlow(g, 'wren', 0, 0, P, { t: 0, dir })));
  }
  for (const style of lanterns) {
    glow.setLanternStyle(style);
    for (const [d, dir] of DIRS.entries()) {
      const o = { t: 0, dir, carrying: true };
      const shots = look(() => glow.drawWren(g, 0, 0, P, o));
      character(`W${d}1.${style.id}`, shots.slice(0, 1), look(() => glow.drawGlow(g, 'wren', 0, 0, P, o)));
      keep(`halo.${style.id}`, shots[1].notes);
      if (style === lanterns[0]) {
        const out = { ...o, smothered: true };
        character(`W${d}2`, look(() => glow.drawWren(g, 0, 0, P, out)), look(() => glow.drawGlow(g, 'wren', 0, 0, P, out)));
      }
    }
    for (const [b, beam] of [undefined, ...DIRS].entries()) {
      for (let f = 0; f < 4; f++) character(`L${b}${f}.${style.id}`, look(() => glow.drawLantern(g, 0, 0, P, { t: mid(f, 8), beam })));
      if (style === lanterns[0]) character(`L${b}x`, look(() => glow.drawLantern(g, 0, 0, P, { t: 0, beam, out: true })));
    }
  }
  glow.setLanternStyle(lanterns[0]);

  // ---- critters: painted straight onto the board, so each is noted at eight beats of its glow, one unit tall
  const straight = (paint, w = 1, h = 1) => {
    const c = new NoteCanvas(w * P, h * P);
    const ctx = c.getContext('2d');
    ctx.setTransform(P, 0, 0, P, 0, 0);
    paint(ctx);
    return c.notes;
  };
  const BEATS = 8;
  for (const kind of critters.CRITTER_KINDS) {
    for (let i = 0; i < BEATS; i++) {
      // the glow swells with sin(1.8 t); drawn large, a critter is 1.3 tiles tall about (0.5, 0.55)
      const t = ((i / BEATS) * TAU) / 1.8;
      const size = 1 / 1.3;
      keep(`critter.${kind}.${i}`, straight((ctx) => critters.drawCritter(ctx, kind, 0.5 - size * 0.5, 0.5 - size * 0.55, size, { t, found: true, large: true })));
    }
  }

  // ---- soft lights the board and the title screen paint as they go, one unit wide
  const light = (name, stops) => keep(`light.${name}`, straight((ctx) => {
    const gr = ctx.createRadialGradient(0.5, 0.5, 0, 0.5, 0.5, 0.5);
    for (const [offset, c] of stops) gr.addColorStop(offset, c);
    ctx.fillStyle = gr;
    ctx.fillRect(0, 0, 1, 1);
  }));
  light('bramble', [[0, 'rgba(255, 222, 160, 0.42)'], [1, 'rgba(255, 222, 160, 0)']]);   // src/ui/board.js drawBramble
  light('solved', [[0, 'rgba(255, 236, 170, 0.55)'], [0.45, 'rgba(255, 214, 130, 0.22)'], [1, 'rgba(255, 214, 130, 0)']]);
  light('pool', [[0, 'rgba(242,176,76,0.42)'], [0.5, 'rgba(242,176,76,0.12)'], [1, 'rgba(242,176,76,0)']]);   // src/ui/title.js
  light('lamp', [[0, 'rgba(242,176,76,0.3)'], [0.45, 'rgba(242,176,76,0.09)'], [1, 'rgba(242,176,76,0)']]);

  // ---- the backdrop: soft shapes, noted at three proportions (width : height) and stretched to fit
  for (const [name, w, h] of [['tall', 0.6, 1], ['square', 1, 1], ['wide', 1, 0.6]]) {
    const stage = look(() => sprites.drawBackdrop(g, 1200 * w, 1200 * h, { t: 0, accent: accents[0] }));
    const shown = stage[0].notes.ops.find(([op]) => op === 'child');
    keep(`backdrop.${name}`, shown[1]);
  }
  for (const accent of accents) keep(`mote.${accent}`, look(() => sprites.drawBackdrop(g, 1200, 1200, { t: 0, accent }))[1].notes);

  // ---- pictures put together from the ones above: rule-card portraits, story scenes, the Workshop's tools
  const page2 = (tile, paint) => { NoteCanvas.tile = tile; const notes = paint(); NoteCanvas.tile = 0; return notes; };
  const LANTERN_IN = ['wren', 'lantern', 'A'];
  for (const kind of [...cards, ...critters.CRITTER_KINDS]) {
    if (kind === 'bud') for (const accent of accents) keep(`portrait.bud.${accent}`, page2(72, () => pages.portraitUrl(kind, accent)));
    else if (!LANTERN_IN.includes(kind)) keep(`portrait.${kind}`, page2(72, () => pages.portraitUrl(kind)));
  }
  for (const style of lanterns) {
    chars.setLanternStyle(style);
    glow.setLanternStyle(style);
    for (const kind of LANTERN_IN) keep(`portrait.${kind}.${style.id}`, page2(72, () => pages.portraitUrl(kind)));
    for (const { id, scene } of story) keep(`scene.${id}.${style.id}`, page2(54, () => pages.sceneUrl(scene)));
    keep(`swatch.${style.id}`, page2(64, () => pages.lanternSwatchUrl(style)));
  }
  chars.setLanternStyle(lanterns[0]);
  glow.setLanternStyle(lanterns[0]);
  for (const { id } of tools) keep(`tool.${id}`, page2(40, () => editor.toolIconUrl(id)));

  restore();
  return book;
}

// A page that keeps a list of what is put on it, for watching the game's own board draw itself.
export function stagePage(width, height) {
  const page = new NoteCanvas(width, height);
  page.stage = [];
  return page;
}
export { fakeBrowser, NoteCanvas };

// The variant a tile's seed picks: hashInt() in src/sprites.js.
function variant(seed) {
  let n = (seed | 0) ^ 0x9e3779b9;
  n = Math.imul(n ^ (n >>> 16), 0x85ebca6b);
  n = Math.imul(n ^ (n >>> 13), 0xc2b2ae35);
  return ((n ^ (n >>> 16)) >>> 0) & 7;
}

// ---------------------------------------------------------------- packing

function colour(text) {
  let m = /^#([0-9a-f]{6})$/i.exec(text);
  if (m) return [0, 2, 4].map((i) => parseInt(m[1].slice(i, i + 2), 16)).concat(255);
  m = /^#([0-9a-f]{3})$/i.exec(text);
  if (m) return [...m[1]].map((c) => parseInt(c + c, 16)).concat(255);
  m = /^rgba?\(([^)]+)\)$/.exec(text);
  if (!m) throw new Error(`not a colour: ${text}`);
  const v = m[1].split(',').map(Number);
  return [Math.round(v[0]), Math.round(v[1]), Math.round(v[2]), Math.round((v[3] ?? 1) * 255)];
}

// art.bin, all little-endian:
//   'GART', u16 version, u16 colours, then r g b a bytes for each
//   u32 pictures, then for each: u32 words, u16 flags (1 opaque, 2 has a margin), i16 margin, i16 width, i16 height,
//     i16 grain amount, x, y, then the words
//   u32 names, then for each: u16 picture, u8 length, the name in ASCII
export function packArt(book) {
  const colours = new Map();
  const colourId = (text) => {
    const c = colour(text);
    const k = c.join(',');
    if (!colours.has(k)) colours.set(k, { id: colours.size, c });
    return colours.get(k).id;
  };
  const step = (v) => {
    const n = Math.round(v * UNIT);
    if (!(n >= -32768 && n <= 32767)) throw new Error(`${v} does not fit`);
    return n;
  };
  const pictures = [];
  const byNotes = new Map();
  const byBytes = new Map();
  const pack = (notes) => {
    if (byNotes.has(notes)) return byNotes.get(notes);
    const u = notes.unit;
    const words = [];
    const len = (v) => step(notes.own ? v / u : v);
    for (const [op, ...v] of notes.ops) {
      words.push(OP[op]);
      switch (op) {
        case 'save': case 'restore': case 'begin': case 'close': case 'clip': break;
        case 'concat': words.push(...v.slice(0, 4).map(step), len(v[4]), len(v[5])); break;
        case 'alpha': words.push(step(v[0])); break;
        case 'blend': case 'cap': words.push(...v); break;
        case 'move': case 'line': case 'quad': case 'curve': words.push(...v.map(len)); break;
        case 'fill': words.push(colourId(v[0])); break;
        case 'stroke': words.push(colourId(v[0]), len(v[1])); break;
        case 'dash': words.push(v.length, ...v.map(len)); break;
        case 'shadow': words.push(colourId(v[0]), step(v[1])); break;
        case 'child': words.push(pack(v[0])); break;
        case 'image': words.push(pack(v[0]), ...v.slice(1).map(len)); break;
        case 'fillRadial': case 'fillLinear': {
          const stops = v[v.length - 1].slice().sort((a, b) => a[0] - b[0]);
          words.push(...v.slice(0, -1).map(len), stops.length);
          for (const [offset, c] of stops) words.push(step(offset), colourId(c));
          break;
        }
        default: throw new Error(op);
      }
    }
    const margin = notes.margin > 1 ? notes.margin / u : 0;
    const wide = margin ? 1 : (notes.w - 2 * notes.margin) / (u * notes.scale);
    const tall = margin ? 1 : (notes.h - 2 * notes.margin) / (u * notes.scale);
    const gr = notes.grain || { amount: 0, x: 0, y: 0 };
    const head = [notes.opaque ? 1 : 0, step(margin), step(wide), step(tall), step(gr.amount), step(gr.x), step(gr.y)];
    const k = [...head, ...words].join(' ');
    let id = byBytes.get(k);
    if (id === undefined) {
      id = pictures.length;
      pictures.push({ head, words });
      byBytes.set(k, id);
    }
    byNotes.set(notes, id);
    return id;
  };
  const names = [...book].map(([name, notes]) => [name, pack(notes)]).sort((a, b) => (a[0] < b[0] ? -1 : 1));

  const parts = [];
  const u16 = (v) => { const b = Buffer.alloc(2); b.writeUInt16LE(v & 0xffff); parts.push(b); };
  const u32 = (v) => { const b = Buffer.alloc(4); b.writeUInt32LE(v); parts.push(b); };
  parts.push(Buffer.from('GART'));
  u16(1);
  u16(colours.size);
  for (const { c } of colours.values()) parts.push(Buffer.from(c));
  u32(pictures.length);
  for (const { head, words } of pictures) {
    u32(words.length);
    for (const v of head) u16(v);
    const b = Buffer.alloc(words.length * 2);
    words.forEach((v, i) => b.writeUInt16LE(v & 0xffff, i * 2));
    parts.push(b);
  }
  u32(names.length);
  for (const [name, id] of names) {
    u16(id);
    parts.push(Buffer.from([name.length]), Buffer.from(name, 'ascii'));
  }
  return { bytes: Buffer.concat(parts), pictures: pictures.length, names: names.map(([n]) => n), colours: colours.size };
}
