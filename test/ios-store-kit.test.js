// The App Store kit for the iPhone and iPad version (docs/IOS.md): listing text inside Apple's limits and true to the
// game, and a privacy policy that says what the app's About sheet says.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { LEVELS } from '../src/levels/index.js';
import { NIGHT } from '../src/levels/night.js';
import { DAILY } from '../src/levels/daily.js';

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
