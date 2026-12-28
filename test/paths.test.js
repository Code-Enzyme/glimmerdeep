// One cavern at a time (SPEC section 29, changed 7 Dec 2026): every cavern waits for the one right before it.
import test from 'node:test';
import assert from 'node:assert/strict';
import * as paths from '../src/ui/paths.js';
import { levelOpen, lockedWhy, othersOpen } from '../src/ui/paths.js';
import { CHAPTERS, LEVELS } from '../src/levels/index.js';

const lv = (id) => ({ id, name: id });
const one = { id: 1, levels: ['1-1', '1-2', '1-3', '1-4'].map(lv) };
const two = { id: 2, levels: ['2-1', '2-2', '2-3', '2-4', '2-5', '2-6', '2-7'].map(lv) };
const empty = { id: 3, levels: [] };
const three = { id: 4, levels: ['4-1', '4-2'].map(lv) };
const chapters = [one, two, empty, three];
const levels = chapters.flatMap((c) => c.levels);
const byId = (id) => levels.find((d) => d.id === id);
const lit = (...ids) => Object.fromEntries(ids.map((id) => [id, { moves: 5, stars: 1 }]));
const opened = (records) => levels.filter((d) => levelOpen(d, chapters, records)).map((d) => d.id);

test('one at a time: nothing opens ahead any more', () => {
  assert.equal('AHEAD' in paths, false);
});

test('one at a time: chapter 1 keeps its order', () => {
  assert.deepEqual(opened({}), ['1-1']);
  assert.deepEqual(opened(lit('1-1')), ['1-1', '1-2']);
  assert.deepEqual(opened(lit('1-1', '1-2')), ['1-1', '1-2', '1-3']);
});

test('one at a time: a chapter opens with the last cavern of the one before, and its first cavern comes first', () => {
  assert.deepEqual(opened(lit('1-1', '1-2', '1-3')), ['1-1', '1-2', '1-3', '1-4']);
  assert.deepEqual(opened(lit('1-1', '1-2', '1-3', '1-4')), ['1-1', '1-2', '1-3', '1-4', '2-1']);
});

test('one at a time: from chapter 2 too, a lit cavern opens only the one after it', () => {
  const ch1 = ['1-1', '1-2', '1-3', '1-4'];
  assert.deepEqual(opened(lit(...ch1, '2-1')), [...ch1, '2-1', '2-2']);
  assert.deepEqual(opened(lit(...ch1, '2-1', '2-2')), [...ch1, '2-1', '2-2', '2-3']);
});

test('one at a time: a save from the open-ahead days keeps what it lit, and a cavern it skipped is open', () => {
  const ch1 = ['1-1', '1-2', '1-3', '1-4'];
  // 2-3 was skipped while caverns opened three ahead: 2-2 is lit, so 2-3 is open; 2-5 lit opens 2-6, and no further
  assert.deepEqual(opened(lit(...ch1, '2-1', '2-2', '2-4', '2-5')), [...ch1, '2-1', '2-2', '2-3', '2-4', '2-5', '2-6']);
});

test('one at a time: the next chapter waits for the last cavern, and an empty chapter is skipped', () => {
  const ch1 = ['1-1', '1-2', '1-3', '1-4'];
  assert.ok(!levelOpen(byId('4-1'), chapters, lit(...ch1, '2-1', '2-4', '2-5', '2-6')), 'the next chapter waits for the last cavern');
  assert.ok(levelOpen(byId('4-1'), chapters, lit(...ch1, '2-7')), 'the last cavern of chapter 2 opens chapter 4 past the empty one');
  assert.ok(!levelOpen(byId('4-2'), chapters, lit(...ch1, '2-7')), 'nothing reaches across chapters');
});

test('one at a time: a lit cavern is always open', () => {
  assert.ok(levelOpen(byId('2-6'), chapters, lit('2-6')));
});

test('one at a time: every locked cavern says the same thing', () => {
  for (const id of ['1-3', '2-1', '2-2', '2-3', '2-4', '2-7', '4-2']) {
    assert.equal(lockedWhy(byId(id), chapters), 'Solve the level before it first.', id);
  }
});

test('one at a time: with the Full Expedition, the first cavern of every chapter is open, and only the first', () => {
  const owned = (records) => levels.filter((d) => levelOpen(d, chapters, records, true)).map((d) => d.id);
  assert.deepEqual(owned({}), ['1-1', '2-1', '4-1']);
  assert.deepEqual(owned(lit('2-1')), ['1-1', '2-1', '2-2', '4-1'], 'inside a chapter the order holds');
});

test('one at a time: how many other caverns are open and not lit, for the stuck nudge', () => {
  const ch1 = ['1-1', '1-2', '1-3', '1-4'];
  const records = lit(...ch1, '2-1', '2-2');
  const isOpen = (d) => levelOpen(d, chapters, records);
  assert.equal(othersOpen(byId('2-3'), levels, isOpen, records), 0, 'stuck on the next one: nothing else is open');
  assert.equal(othersOpen(byId('2-1'), levels, isOpen, records), 1, 'replaying a lit one: 2-3 waits');
  const old = lit(...ch1, '2-1', '2-2', '2-4');
  assert.equal(othersOpen(byId('2-3'), levels, (d) => levelOpen(d, chapters, old), old), 1, 'an old save: 2-5 waits');
  assert.equal(othersOpen(byId('1-2'), levels, (d) => levelOpen(d, chapters, lit('1-1')), lit('1-1')), 0);
});

test('one at a time: the real chapters, with chapter 1 lit, open only 2-1; with 2-1 lit, only 2-2 more', () => {
  const ch1 = CHAPTERS[0].levels.map((d) => d.id);
  const ch2 = CHAPTERS[1].levels;
  const open = (records) => LEVELS.filter((d) => levelOpen(d, CHAPTERS, records)).map((d) => d.id);
  assert.deepEqual(open(lit(...ch1)), [...ch1, ch2[0].id]);
  assert.deepEqual(open(lit(...ch1, ch2[0].id)), [...ch1, ch2[0].id, ch2[1].id]);
});
