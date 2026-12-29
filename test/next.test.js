// The map's Continue button and the first launch (SPEC section 34).
import test from 'node:test';
import assert from 'node:assert/strict';
import { nextUp, firstLaunch, DAILY_AFTER, dailyShown } from '../src/ui/next.js';

const lv = (id) => ({ id, name: id });
const one = { id: 1, name: 'Mossmouth', levels: ['1-1', '1-2'].map(lv) };
const two = { id: 2, name: 'Whelk Grottos', levels: ['2-1', '2-2'].map(lv) };
const chapters = [one, two];
const lit = (...ids) => Object.fromEntries(ids.map((id) => [id, { moves: 5, stars: 1 }]));
const ask = (records, open, paid = []) => nextUp({ chapters, records, isOpen: (d) => open.includes(d.id), isPaid: (c) => paid.includes(c.id) });

test('next: the first open cavern not lit', () => {
  assert.deepEqual(ask({}, ['1-1'], [2]), { kind: 'level', def: one.levels[0] });
  assert.deepEqual(ask(lit('1-1'), ['1-1', '1-2'], [2]), { kind: 'level', def: one.levels[1] });
});

test('next: with every free cavern lit, the chapter to unlock', () => {
  assert.deepEqual(ask(lit('1-1', '1-2'), ['1-1', '1-2'], [2]), { kind: 'chapter', chapter: two });
});

test('next: nothing when all is lit, or what is left waits for something else', () => {
  assert.equal(ask(lit('1-1', '1-2', '2-1', '2-2'), ['1-1', '1-2', '2-1', '2-2']), null);
  assert.equal(ask(lit('1-1', '1-2'), ['1-1', '1-2']), null);
});

test('first launch: nothing lit yet, no daily cavern either', () => {
  assert.equal(firstLaunch({ levels: {}, daily: {} }), true);
  assert.equal(firstLaunch({ levels: lit('1-1'), daily: {} }), false);
  assert.equal(firstLaunch({ levels: {}, daily: { '2026-12-29': { moves: 9, stars: 1 } } }), false);
});

test('daily card: held back until three caverns are lit, unless it was played or bought', () => {
  assert.equal(DAILY_AFTER, 3);
  const save = (levels, more = {}) => ({ levels, daily: {}, shop: { full: false }, ...more });
  assert.equal(dailyShown(save(lit('1-1', '1-2'))), false);
  assert.equal(dailyShown(save(lit('1-1', '1-2', '1-3'))), true);
  assert.equal(dailyShown(save({}, { daily: { '2026-12-29': { moves: 9, stars: 1 } } })), true, 'a streak is never taken away');
  assert.equal(dailyShown(save({}, { shop: { full: true } })), true, 'its archive was paid for');
});
