// The App Store kit for the iPhone and iPad version (docs/IOS.md): listing text inside Apple's limits and true to the
// game, and a privacy policy that says what the app's About sheet says.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { CHAPTERS, LEVELS } from '../src/levels/index.js';
import { NIGHT } from '../src/levels/night.js';
import { DAILY } from '../src/levels/daily.js';
import * as engine from '../src/engine.js';
import { CAPTIONS, inFullExpedition } from '../tools/ios-store-captions.mjs';

const text = (p) => fs.readFileSync(new URL(`../${p}`, import.meta.url), 'utf8').trim();
const LISTING = 'ios/AppStore/en-US';
const ALL = ['name', 'subtitle', 'keywords', 'promotional_text', 'description'].map((f) => [f, text(`${LISTING}/${f}.txt`)]);

test('App Store kit: the text fits', () => {
  const most = { name: 30, subtitle: 30, keywords: 100, promotional_text: 170, description: 4000 };
  for (const [field, words] of ALL) assert.ok(words.length > 1 && words.length <= most[field], `${field} is ${words.length} characters`);
});

test('App Store kit: no other shop or phone is named', () => {
  const texts = [...ALL, ['privacy policy', text('ios/AppStore/privacy-policy.md')]];
  for (const [field, words] of texts) assert.doesNotMatch(words, /google|android|talkback|play store/i, field);
});

test('App Store kit: no trademark and no age group is named (guidelines 2.3.7 and 2.3.8)', () => {
  const texts = [...ALL, ...Object.entries(CAPTIONS), ['purchases', text(`${LISTING}/in_app_purchases.txt`)]];
  for (const [field, words] of texts) assert.doesNotMatch(words, /sokoban|zelda|tetris|monument valley|\bkids?\b|children|\$\d/i, field);
});

test('App Store kit: it says what costs extra (guideline 2.3.2)', () => {
  const words = text(`${LISTING}/description.txt`);
  for (const paid of ['chapters 2 to 7', 'the Night Garden', 'the last six Daily Glimmers', 'Glimmer jars']) assert.ok(words.split('What it costs')[1].includes(paid), paid);
  const free = CHAPTERS[0].levels.map((l) => l.id);
  const shots = fs.readFileSync(new URL('../ios/GlimmerdeepUITests/StoreShots.swift', import.meta.url), 'utf8');
  // what the screenshots' player has lit: six chapters, and five caverns of the seventh
  const lit = new Set([...CHAPTERS.slice(0, 6).flatMap((c) => c.levels), ...CHAPTERS[6].levels.slice(0, 5)].map((l) => l.id));
  const before = (id) => [...CHAPTERS.map((c) => c.levels), NIGHT].flatMap((path) => path.filter((_, i) => path[i + 1]?.id === id))[0]?.id;
  for (const name of Object.keys(CAPTIONS)) {
    const body = shots.split(`photo("${name}")`)[0].split('func test').at(-1);
    const [, level, after] = /launch\(level: "([^"]+)"(?:, after: "([^"]+)")?\)/.exec(body) ?? [];
    assert.equal(inFullExpedition.has(name), Boolean(level && !free.includes(level)), name);
    if (level && !lit.has(level)) assert.equal(after, before(level), `${name}: ${level} is open`);
  }
});

test('App Store kit: the screenshots show play, not the title (guideline 2.3.3)', () => {
  assert.ok(Object.keys(CAPTIONS).length >= 3 && Object.keys(CAPTIONS).length <= 10);
  for (const name of Object.keys(CAPTIONS)) assert.doesNotMatch(name, /title/);
  assert.ok(!inFullExpedition.has(Object.keys(CAPTIONS)[0]), 'the first one is free');
});

test('App Store kit: the purchases have a picture of the store for App Review', () => {
  const jpg = fs.readFileSync(new URL(`../${LISTING}/in_app_purchase.jpg`, import.meta.url));
  const at = jpg.indexOf(Buffer.from([0xff, 0xc0]));   // the frame header: length, depth, height, width
  assert.deepEqual([jpg.readUInt16BE(at + 7), jpg.readUInt16BE(at + 5)], [1320, 2868]);
});

test('App Store kit: the reviewer\'s way through chapter 1 lights every cavern', () => {
  const notes = text('ios/AppStore/review_notes.txt');
  assert.ok(notes.length <= 4000, `${notes.length} characters`);
  for (const def of CHAPTERS[0].levels) {
    const way = new RegExp(`^${def.id} ([NESWLZ]+)$`, 'm').exec(notes);
    assert.ok(way, def.id);
    let state = engine.parseLevel(def);
    for (const action of way[1]) state = engine.step(state, action);
    assert.ok(state?.solved, `${def.id} is lit`);
  }
});

test('App Store kit: the purchases\' texts fit and match the store', () => {
  const rows = text(`${LISTING}/in_app_purchases.txt`).split('\n').map((line) => line.split(' | '));
  assert.deepEqual(rows.map((r) => r[0]), ['full_expedition', 'glimmer_10']);
  for (const [id, name, about] of rows) assert.ok(name.length <= 30 && about.length <= 45, `${id}: ${about.length}`);
  const products = JSON.parse(text('ios/GlimmerdeepTests/Glimmerdeep.storekit')).products.map((p) => p.productID).sort();
  assert.deepEqual(rows.map((r) => r[0]).sort(), products);
});

test('App Store kit: keywords are single, and do not repeat the name or subtitle', () => {
  const words = text(`${LISTING}/keywords.txt`).split(',');
  assert.equal(new Set(words).size, words.length);
  const named = `${text(`${LISTING}/name.txt`)} ${text(`${LISTING}/subtitle.txt`)}`.toLowerCase().match(/[a-z]+/g);
  for (const word of words) {
    assert.equal(word, word.trim());
    assert.ok(!named.includes(word), word);
  }
});

test('App Store kit: the numbers are the game\'s', () => {
  const words = text(`${LISTING}/description.txt`);
  assert.ok(words.includes(`${LEVELS.length} caverns in seven chapters`));
  assert.ok(words.includes(`${NIGHT.length} deep puzzles`));
  assert.ok(words.includes(`${DAILY.length} in all`));
  assert.ok(text(`${LISTING}/promotional_text.txt`).includes(`${LEVELS.length} caverns`));
});

test('App Store kit: the privacy policy opens with the About sheet\'s line', () => {
  const about = text('ios/Glimmerdeep/Screens/SettingsSheets.swift');
  const line = /words\("(Glimmerdeep collects nothing[^"]+)"\)/.exec(about)[1];
  assert.ok(text('ios/AppStore/privacy-policy.md').includes(line));
});
