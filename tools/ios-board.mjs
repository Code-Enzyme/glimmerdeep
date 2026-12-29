// Watches the web game's own board (src/ui/board.js) play a few caverns on a canvas that only takes notes, and writes
// down which picture went where at chosen moments. The iOS board must answer with the same list (StageTests.swift).
//
// Imported by tools/ios-export.mjs.

import { parseLevel, step } from '../src/engine.js';
import { solve } from '../src/solver.js';
import { stagePage, fakeBrowser, NoteCanvas } from './ios-art.mjs';

const TILE = 50;    // points; at 8 pixels to a point the painters hand out the pictures the art book has
const SCALE = 8;
const MOMENTS = [30, 100, 180, 260, 420];   // ms after each move
const round = (v) => Math.round(v * 100) / 100;

// The smallest view that gives this level 50-point tiles.
function viewSize(view, state) {
  for (let extra = 16; extra < 60; extra++) {
    view.cssW = state.w * TILE + extra;
    view.cssH = state.h * TILE + extra;
    view.computeLayout();
    if (view.layout.size === TILE) return [view.cssW, view.cssH];
  }
  throw new Error('no size fits');
}

// Caverns that between them hold every creature, tile, sound and mark. `marks` are set after that many moves.
const CAVERNS = [
  {
    id: '1-1', mask: true, marks: {
      0: { coach: { kind: 'wren', x: 1, y: 1, gesture: 'swipe-E' } },
      1: { coach: { kind: 'tile', x: 4, y: 1, gesture: 'tap' } },
      2: { coach: null, hint: { dir: 'S' } },
      3: { hint: { at: { x: 4, y: 1 } } },
      4: { hint: { ring: true } },
    },
  },
  { id: '1-2', marks: { 1: { hint: null, path: [{ x: 2, y: 2 }, { x: 2, y: 3 }, { x: 3, y: 3 }] }, 3: { path: null, nudge: 'N' }, 4: { nudge: null }, 5: { effect: { type: 'cross', x: 1, y: 1 } }, 6: { effect: { type: 'sketch', x: 2, y: 2 } } } },
  { id: '2-2', marks: { 0: { coach: { kind: 'creature', id: 'S0', x: 1, y: 1, gesture: 'hold' } }, 2: { coach: null, press: { x: 2, y: 2, dur: 450 } }, 3: { press: null, preview: { x: 1, y: 2, to: { x: 1, y: 3 } } }, 4: { preview: { x: 2, y: 4, to: { x: 3, y: 4 } } }, 5: { preview: { x: 2, y: 4, to: null } }, 6: { preview: null } } },
  { id: '3-2', mask: true, marks: { 3: { highContrast: true } } },
  { id: '4-2', moves: 10 },
  { id: '5-2', moves: 10 },
  { id: '5-19', moves: 12 },
  { id: '6-2' },
  { id: '6-19', moves: 12 },
  { id: '7-2' },
  { id: '7-6', moves: 12 },
  { id: '7-19', actions: 'SW' },      // the Hush catches Wren
  { id: '5-1', actions: 'EE' },       // an Emberwick goes cold
  { id: '6-1', actions: 'L' },        // a Gloamling's shadow puts the lantern out
  { id: '2-19', actions: 'W' },       // Wren walks into the Hush
  { id: 'N-1', moves: 6 },            // crystal
  { id: '2-1', moves: 6, reduced: true, marks: { 0: { coach: { kind: 'wren', x: 1, y: 1, gesture: 'swipe-W' } }, 1: { coach: { kind: 'wren', x: 1, y: 1, gesture: 'tap' } }, 2: { coach: { kind: 'wren', x: 1, y: 1, gesture: 'hold' }, nudge: 'N' }, 3: { coach: null, hint: { dir: 'E' } } } },
];

export async function boardCases(book, accentOf) {
  const restore = fakeBrowser();
  const clock = globalThis.performance;
  let now = 0;
  Object.defineProperty(globalThis, 'performance', { configurable: true, value: { now: () => now } });
  const { BoardView } = await import('../src/ui/board.js');
  const names = new Map();
  for (const [name, notes] of book) if (!names.has(notes)) names.set(notes, name);

  let mask = null;
  NoteCanvas.onPixels = (image) => {
    if (image.width === image.height) return;   // paper grain
    mask = { w: (image.width - 2) / 2, h: image.height, data: image.data.slice(), wide: image.width };
    image.data.fill(0);
  };
  const maskOut = () => {
    const shade = Buffer.alloc(mask.w * mask.h);
    const warmth = Buffer.alloc(mask.w * mask.h);
    let base = 0;
    for (let j = 0; j < mask.h; j++) {
      for (let i = 0; i < mask.w; i++) {
        const a = (j * mask.wide + i) * 4;
        const b = (j * mask.wide + mask.w + 2 + i) * 4;
        shade[j * mask.w + i] = mask.data[a] ? mask.data[a + 3] : 0;   // 0: outside the part the web game works out
        warmth[j * mask.w + i] = mask.data[b + 3];
      }
    }
    return { w: mask.w, h: mask.h, shade: shade.toString('base64'), warmth: warmth.toString('base64') };
  };

  // One entry per picture or line, in order. The darkness is one entry however many pieces it is painted in.
  const list = (stage, view, first) => {
    const out = [];
    for (const e of stage) {
      if (e.notes) {
        if (e.src && e.src.notes.pixels) throw new Error('pixels on the page');
        let name = names.get(e.notes);
        if (!name && !out.length) { out.push('backdrop'); continue; }
        if (!name && e.notes.grain && e.notes.grain.amount === 1) {
          if (out[out.length - 1] !== 'dark') out.push('dark');
          continue;
        }
        if (!name) {   // Bramble is smaller than a tile, so its pictures were painted apart
          if (!/^(light|bramble)/.test(out[out.length - 1])) throw new Error(`an unknown picture ${e.w}x${e.h} after ${out[out.length - 1]}`);
          name = 'bramble';
        }
        const m = e.notes.margin / e.src.width;
        const [x, y, w, h] = [e.x + e.w * m, e.y + e.h * m, e.w * (1 - 2 * m), e.h * (1 - 2 * m)].map((v) => round(v / SCALE));
        // the drifting motes are looked at once: they never stay where they were
        if (!name.startsWith('mote') || first) out.push([name, x, y, w, h, round(e.alpha), e.add ? 1 : 0].join(' '));
        continue;
      }
      const box = e.box.map((v) => round(v / SCALE));
      if (typeof e.color !== 'string') { out.push(['light', ...box, round(e.alpha), e.add ? 1 : 0].join(' ')); continue; }
      if (/^rgba\(33,23,47,/.test(e.color)) {   // the flat dark away from the light
        if (out[out.length - 1] !== 'dark') out.push('dark');
        continue;
      }
      const line = e.paint === 'stroke' ? [round(e.width / SCALE), e.dash.map((v) => round(v / SCALE)).join('/') || '-'] : [];
      out.push([e.paint, e.color.replace(/ /g, ''), ...box, round(e.alpha), e.add ? 1 : 0, ...line].join(' '));
    }
    return out;
  };

  const cases = [];
  for (const { id, marks = {}, actions: chosen, moves = 99, mask: wantsMask, reduced = false } of CAVERNS) {
    const { def, accent } = accentOf(id);
    let state = parseLevel(def);
    const page = stagePage(8, 8);
    page.getBoundingClientRect = () => ({ left: 0, top: 0, width: 8, height: 8 });
    const cues = [];
    const view = new BoardView(page, { onCue: (s) => cues.push(s), onSettled: () => cues.push('settled'), onCelebrated: () => cues.push('celebrated') });
    view.reduced = reduced;
    now = 100000;
    mask = null;
    view.dpr = SCALE;
    view.setLevel(state, { accent });
    const [width, height] = viewSize(view, state);
    view.setBramble(true);
    const actions = chosen ? [...chosen] : solve(state).moves.slice(0, moves);
    const frames = [];
    let before = [];
    const shoot = () => {
      page.stage = [];
      view.draw(now);
      const entries = list(page.stage, view, !frames.length);
      // what stayed as it was is only counted
      const short = [];
      entries.forEach((e, i) => {
        if (e !== before[i]) short.push(e);
        else if (typeof short[short.length - 1] === 'number') short[short.length - 1]++;
        else short.push(1);
      });
      before = entries;
      const frame = { at: now, entries: short, cues: cues.splice(0) };
      if (wantsMask && mask && frames.length % 12 === 5) frame.mask = maskOut();
      frames.push(frame);
    };
    const mark = (turn) => {
      const m = marks[turn];
      if (!m) return;
      if (m.hint !== undefined) view.hint = m.hint;
      if (m.path !== undefined) view.path = m.path;
      if (m.coach !== undefined) view.coach = m.coach;
      if (m.preview !== undefined) view.preview = m.preview;
      if (m.press !== undefined) view.press = m.press && { ...m.press, t0: now };
      if (m.nudge !== undefined) view.nudge(m.nudge);
      if (m.effect) view.addEffect(m.effect);
      if (m.highContrast !== undefined) view.highContrast = m.highContrast;
    };
    mark(0);
    shoot();
    for (const [i, action] of actions.entries()) {
      now += 137;
      const next = step(state, action);
      if (!next) throw new Error(`${id}: ${action} is not allowed on turn ${i + 1}`);
      view.playTurn(state, next, { now, facing: 'NESW'.includes(action) ? action : undefined });
      mark(i + 1);
      const start = now;
      for (const ms of MOMENTS) {
        now = start + ms;
        shoot();
      }
      if (next.solved) {
        view.startCelebration();
        const lit = now;
        for (const ms of [60, 500, 1100, 1400]) { now = lit + ms; shoot(); }
        view.endCelebration();
      }
      const undone = i === 1;   // one step back and forth again, once
      if (undone) {
        view.playTween(next, state, { now });
        for (const ms of [40, 90]) { now += ms; shoot(); }
        view.playTween(state, next, { now });
        now += 300;
        shoot();
      }
      state = next;
    }
    cases.push({ id, accent, width, height, reduced, actions: actions.join(''), marks, frames });
  }
  NoteCanvas.onPixels = null;
  Object.defineProperty(globalThis, 'performance', { configurable: true, value: clock });
  restore();
  return cases;
}
