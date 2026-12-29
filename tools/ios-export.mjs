// Writes what the iOS app shares with the web game, from the web game's own sources:
//
//   ios/GlimmerKit/Sources/GlimmerCore/Resources/game.json   every cavern and every word the app shows
//   ios/GlimmerKit/Sources/GlimmerArt/Resources/art.bin       every picture, as the steps that paint it (tools/ios-art.mjs)
//   ios/GlimmerKit/Tests/GlimmerArtTests/Fixtures/board.json  where the web game's board puts them (tools/ios-board.mjs)
//   ios/GlimmerKit/Tests/GlimmerCoreTests/Fixtures/*.json     what src/ answers, for the Swift twin to match
//
// Run it after changing anything under src/: `node tools/ios-export.mjs`. `--check` writes nothing and fails when a
// file is out of date (CI runs that). `--trace <level id>` prints one level's walk, line by line, to compare with
// the Swift tests when they disagree.

import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ACTIONS, parseLevel, step, terrainAt, beamPath } from '../src/engine.js';
import { solve, lightRoute } from '../src/solver.js';
import { CHAPTERS, LEVELS } from '../src/levels/index.js';
import { NIGHT, GARDEN } from '../src/levels/night.js';
import { DAILY } from '../src/levels/daily.js';
import { STORY, NOTES } from '../src/ui/story.js';
import { RULE_CARDS, cardKindAt } from '../src/ui/cards.js';
import { CRITTERS } from '../src/ui/critters.js';
import { LANTERNS } from '../src/ui/lanterns.js';
import { NEWS } from '../src/ui/news.js';
import { describeBoard, describeTurn, describeRefusal, describeBack } from '../src/ui/talk.js';
import { previewOf } from '../src/ui/preview.js';
import { HintLadder, keyPiece, pieceText } from '../src/ui/hints.js';
import { encodeCavern, decodeCavern } from '../src/ui/codes.js';
import { cavernName, checkCavern, TOOLS } from '../src/ui/workshop.js';
import { PALETTE } from '../src/sprites.js';
import { recordArt, packArt } from './ios-art.mjs';
import { boardCases } from './ios-board.mjs';
import { dayNumber, addDays, dayLabel, dateLabel, streakOf, dailyLevel } from '../src/ui/daily.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const kit = join(root, 'ios/GlimmerKit');
const RESOURCE = join(kit, 'Sources/GlimmerCore/Resources/game.json');
const ART = join(kit, 'Sources/GlimmerArt/Resources/art.bin');
const FIXTURES = join(kit, 'Tests/GlimmerCoreTests/Fixtures');
const BOARD = join(kit, 'Tests/GlimmerArtTests/Fixtures/board.json');
const DAILY_ACCENT = '#F2C46D';   // DAILY_CHAPTER in src/game.js

// ---------------------------------------------------------------- game.json

const LEVEL_KEYS = ['id', 'name', 'feature', 'par', 'map', 'under', 'tip', 'tutorial', 'shutter', 'gloam', 'critter'];
const levelOut = (def) => Object.fromEntries(LEVEL_KEYS.filter((k) => def[k] !== undefined).map((k) => [k, def[k]]));

function gameJson() {
  return {
    chapters: CHAPTERS.map((c) => ({ id: c.id, name: c.name, species: c.species, accent: c.accent, levels: c.levels.map(levelOut) })),
    night: NIGHT.map(levelOut),
    daily: DAILY.map(levelOut),
    story: STORY.map(({ id, chapter, title, lines, scene }) => ({ id, chapter, title, lines, scene })),
    creatureNotes: NOTES,
    cards: RULE_CARDS,
    critters: CRITTERS.map((c) => ({ ...c, chapter: c.chapter === 'night' ? null : c.chapter })),
    lanterns: LANTERNS,
    news: NEWS,
  };
}

// ---------------------------------------------------------------- the engine, as strings the Swift tests write too

const at = (p) => `${p.x},${p.y}`;
const SHAPE = {
  move: (e) => `move ${e.who} ${at(e.from)}>${at(e.to)}`,
  plant: (e) => `plant ${at(e)}`,
  pickup: (e) => `pickup ${at(e)}`,
  aim: (e) => `aim ${at(e)} ${e.dir || '-'}`,
  wait: () => 'wait',
  settle: (e) => `settle ${e.id} ${at(e)}`,
  turn: (e) => `turn ${e.id} ${e.dir}`,
  gate: (e) => `gate ${e.channel} ${e.open ? 1 : 0}`,
  bud: (e) => `bud ${at(e)}`,
  solved: () => 'solved',
  creep: (e) => `creep ${e.tiles.map(at).join(' ')}`,
  caught: (e) => `caught ${at(e)}`,
};
const eventLine = (e) => (SHAPE[e.type] ? SHAPE[e.type](e) : `${e.type} ${e.id}`);

function positionLine(s) {
  const tiles = [];
  for (let y = 0; y < s.h; y++) for (let x = 0; x < s.w; x++) tiles.push(terrainAt(s, x, y));
  const L = s.lantern;
  const beam = beamPath(s);
  return [
    `t${s.turn}`, `W${at(s.wren)}`, `L${at(L)}${L.carried ? 'c' : L.beam || 'p'}`,
    s.creatures.map((c) => `${c.id}@${at(c)}${c.dir || '-'}${c.heat === undefined ? '-' : c.heat}`).join(' '),
    tiles.map((t) => (t === 'bridge' ? '=' : t)).join(''),
    s.lit.join(''),
    Object.keys(s.gates).map((g) => `${g}${s.gates[g] ? 1 : 0}`).join(''),
    s.bloom.join(''),
    beam ? beam.map(at).join(' ') : '-',
    `${s.solved ? 1 : 0}${s.caught ? 1 : 0}`,
    s.events.map(eventLine).join('; '),
  ].join('|');
}

function wordLines(s, par) {
  const cards = [];
  for (let y = 0; y < s.h; y++) for (let x = 0; x < s.w; x++) cards.push(cardKindAt(s, x, y) || '-');
  return [
    describeBoard(s, { par }).join(' '),
    s.turn > 0 ? describeTurn(s) : describeBack(s, 'restart'),
    describeBack(s, 'undo'),
    ACTIONS.map((a) => describeRefusal(s, a)).join('/'),
    s.creatures.map((c) => { const p = previewOf(s, c.id); return p ? `${p.text}${p.to ? at(p.to) : '-'}` : '-'; }).join('/'),
    cards.join(' '),
  ].join('|');
}

// Two 32-bit FNV-1a hashes over UTF-8, one after the other, as 16 hex digits.
const encoder = new TextEncoder();
class Hash {
  a = 0x811c9dc5;
  b = 0x01000193;
  add(text) {
    for (const byte of encoder.encode(`${text}\n`)) {
      this.a = Math.imul(this.a ^ byte, 0x01000193);
      this.b = Math.imul(this.b ^ byte, 0x01000197);
    }
  }
  get hex() {
    return [this.a, this.b].map((v) => (v >>> 0).toString(16).padStart(8, '0')).join('');
  }
}

function mulberry(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Plays `actions` from the start, again from the start after a solve or a catch; a refused one is noted and skipped.
function walk(def, actions, see) {
  const start = parseLevel(def);
  let s = start;
  see(s, 'start');
  for (const a of actions) {
    if (s.solved || s.caught) s = start;
    const next = step(s, a);
    if (next === null) {
      see(null, a);
      continue;
    }
    s = next;
    see(s, a);
  }
}

function randomActions(n, seed) {
  const r = mulberry(seed);
  let out = '';
  let last = 0;
  for (let i = 0; i < n; i++) {
    // mostly walking, and often on in the same direction, so a walk gets somewhere
    const k = r();
    last = k < 0.35 ? last : k < 0.8 ? Math.floor(r() * 4) : k < 0.93 ? 4 : 5;
    out += ACTIONS[last];
    if (last > 3) last = Math.floor(r() * 4);
  }
  return out;
}

function engineCase(def, i) {
  const start = parseLevel(def);
  const way = solve(start);
  const actions = way.moves.join('') + randomActions(def.id.startsWith('D-') ? 60 : 160, 7919 * (i + 1));
  const rules = new Hash();
  const words = new Hash();
  walk(def, actions, (s) => {
    rules.add(s ? positionLine(s) : 'refused');
    if (s) words.add(wordLines(s, def.par));
  });
  return { id: def.id, moves: way.moves.join(''), explored: way.explored, actions, rules: rules.hex, words: words.hex };
}

// ---------------------------------------------------------------- hints, codes, days

function hintCase(def) {
  const start = parseLevel(def);
  const moves = solve(start).moves;
  const out = [];
  let s = start;
  for (let i = 0; i < moves.length; i++) {
    const rest = moves.slice(i);
    const piece = keyPiece(s, rest, def.feature);
    const h = new HintLadder(s, rest, def.feature);
    const label0 = h.label(s);
    h.climb(s); h.climb(s); h.climb(s);
    out.push([pieceText(piece), piece.x, piece.y, label0, h.label(s), h.following(s).rest.join('')]);
    s = step(s, moves[i]);
  }
  return { id: def.id, steps: out };
}

function codeCases() {
  const caverns = [
    { seed: 0, map: ['#####', '#W.G#', '#####'], gloam: false, shutter: false, par: 1 },
    { seed: 1023, map: ['###', '#W#', '#G#'], gloam: false, shutter: false, par: 0 },
    { seed: 517, map: ['#########', '#W..H..G#', '#abcABC*#', '#MS^>v<K#', '#nesw/\\O#', '#...L.~~#', '#########'], gloam: true, shutter: true, par: 255 },
    { seed: 77, map: Array.from({ length: 11 }, (_, y) => (y === 5 ? '#W.....G#' : '.........')), gloam: false, shutter: true, par: 5 },
    ...LEVELS.filter((d) => !d.under).filter((_, i) => i % 9 === 0).map((d, i) => ({ seed: (i * 97) % 1024, map: d.map, gloam: !!d.gloam, shutter: !!d.shutter, par: d.par })),
  ];
  const good = caverns.map((c) => ({ ...c, name: cavernName(c.seed), code: encodeCavern(c) }));
  const code = good[2].code;
  const newer = encodeCavern(caverns[0], { version: 2 });
  const typed = [
    '', '   ', 'ABC', code.toLowerCase(), code.replace(/-/g, ' '), code.replace(/0/g, 'O').replace(/1/g, 'l'), code.slice(0, -1), code.slice(0, 9),
    `${code}0`, `${code[0] === '7' ? '8' : '7'}${code.slice(1)}`, code.replace(/.$/, (c) => (c === 'Z' ? 'Y' : 'Z')), 'UUUU-UUUU', newer, '0000-0000-0000',
  ];
  return {
    caverns: good,
    typed: typed.map((text) => {
      const r = decodeCavern(text);
      return r.ok ? { text, ok: true, map: r.cavern.map, seed: r.cavern.seed, par: r.cavern.par } : { text, ok: false, why: r.why };
    }),
    checks: [
      ['#####', '#W.G#', '#####'], ['#####', '#..G#', '#####'], ['#####', '#W..#', '#####'], ['####', '#WG#', '####'], ['######', '#W.#G#', '######'],
      ['#######', '#.....#', '#.....#', '#W...G#', '#.....#', '#.....#', '#######'],
    ].map((map) => {
      const r = checkCavern({ seed: 1, map, gloam: false, shutter: false });
      return { map, text: r.text, par: r.par };
    }),
  };
}

function dayCases() {
  const keys = ['2026-01-01', '2025-12-31', '2026-02-28', '2028-02-29', '2026-12-29', '2027-03-01', '1999-12-31', '2100-02-28', '2024-12-30'];
  const bad = ['2026-02-29', '2026-13-01', '2026-00-10', '2026-1-1', 'today', '', '2026-04-31', '20260101'];
  const run = (dates, today) => ({ dates, today, ...streakOf(Object.fromEntries(dates.map((d) => [d, { moves: 9, stars: 1 }])), today) });
  return {
    days: keys.map((key) => ({
      key, number: dayNumber(key), next: addDays(key, 1), back: addDays(key, -400), label: dayLabel(key), short: dateLabel(key), level: dailyLevel(DAILY, key).id,
    })),
    bad: bad.map((key) => { if (dayNumber(key) !== null) throw new Error(`${key} is a day`); return key; }),
    streaks: [
      run([], '2026-12-29'), run(['2026-12-29'], '2026-12-29'), run(['2026-12-28'], '2026-12-29'), run(['2026-12-27'], '2026-12-29'),
      run(['2026-12-26', '2026-12-27', '2026-12-28', '2026-11-01', '2026-11-02', '2026-11-03', '2026-11-04'], '2026-12-29'),
      run(['2026-12-31', '2027-01-01', '2027-01-02'], '2027-01-02'), run(['2028-02-28', '2028-02-29', '2028-03-01'], '2028-03-02'),
    ],
  };
}

// ---------------------------------------------------------------- writing

const text = (value) => `${JSON.stringify(value)}\n`;
// One case a line, so a change to one level shows as one line.
const lines = (cases) => `[\n${cases.map((c) => JSON.stringify(c)).join(',\n')}\n]\n`;

const trace = process.argv.indexOf('--trace');
if (trace > 0) {
  const all = [...LEVELS, ...NIGHT, ...DAILY];
  const i = all.findIndex((d) => d.id === process.argv[trace + 1]);
  walk(all[i], engineCase(all[i], i).actions, (s, a) => console.log(`${a}: ${s ? `${positionLine(s)}\n   ${wordLines(s, all[i].par)}` : 'refused'}`));
} else {
  const all = [...LEVELS, ...NIGHT, ...DAILY];
  const accents = [...new Set([...CHAPTERS.map((c) => c.accent), GARDEN.accent, DAILY_ACCENT, PALETTE.amber])];
  const book = await recordArt({ accents, lanterns: LANTERNS, story: STORY, cards: Object.keys(RULE_CARDS), tools: TOOLS });
  const art = packArt(book);
  const board = await boardCases(book, (id) => {
    const chapter = CHAPTERS.find((c) => c.levels.some((d) => d.id === id));
    return { def: all.find((d) => d.id === id), accent: chapter ? chapter.accent : GARDEN.accent };
  });
  const files = {
    [RESOURCE]: text(gameJson()),
    [ART]: art.bytes,
    [BOARD]: lines(board),
    [join(FIXTURES, 'engine.json')]: lines(all.map(engineCase)),
    [join(FIXTURES, 'hints.json')]: lines([...LEVELS, ...NIGHT].filter((_, i) => i % 4 === 0).map(hintCase)),
    [join(FIXTURES, 'routes.json')]: lines(LEVELS.filter((_, i) => i % 7 === 0).map((d) => ({ id: d.id, route: lightRoute(parseLevel(d), ...d.critter).join('') }))),
    [join(FIXTURES, 'codes.json')]: text(codeCases()),
    [join(FIXTURES, 'days.json')]: text(dayCases()),
  };
  const check = process.argv.includes('--check');
  let stale = 0;
  for (const [path, want] of Object.entries(files)) {
    if (existsSync(path) && readFileSync(path).equals(Buffer.from(want))) continue;
    stale++;
    if (check) console.error(`out of date: ${path.slice(root.length + 1)}`);
    else {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, want);
      console.log(`wrote ${path.slice(root.length + 1)}`);
    }
  }
  if (check && stale) {
    console.error('Run: node tools/ios-export.mjs');
    process.exit(1);
  }
  if (!stale) console.log('The iOS app is up to date with the web game.');
}
