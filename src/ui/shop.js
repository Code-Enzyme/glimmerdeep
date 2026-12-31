// The store's rules (SPEC section 14). No DOM and no clock of its own (callers pass `now`), so it all runs
// in Node tests. Which store sells (Google Play or the free test store) is src/ui/native.js's business;
// this file only decides what a purchase is worth and what a hint costs.

import { sha256Hex } from './sha256.js';

export const PRODUCTS = { full: 'full_expedition', jar: 'glimmer_10' };

// The prices here only show in the test store and until the real store's prices arrive.
export const CATALOG = [
  { id: PRODUCTS.full, kind: 'once', price: '$4.99' },                     // [PLACEHOLDER - PLAYTEST]
  { id: PRODUCTS.jar, kind: 'consumable', price: '$0.99', glimmer: 10 },   // [PLACEHOLDER - PLAYTEST]
];

export const FREE_CHAPTER = 1;
export const FREE_HINT_MS = 10 * 60 * 1000;   // [PLACEHOLDER - PLAYTEST] one free hint per this long
export const START_GLIMMER = 3;                // [PLACEHOLDER - PLAYTEST]
const PAID_KEEP = 50;                          // jar tokens remembered, so a re-reported jar never pays twice

// review: the reviewer code was used (SPEC section 14), which skips the level order. A purchase never sets it.
export function freshShop() {
  return { full: false, glimmer: START_GLIMMER, freeAt: 0, paid: [], review: false };
}

// The shop part of a stored save, with anything unsound dropped. Junk Glimmer counts as none.
export function readShop(raw) {
  const shop = freshShop();
  if (!raw || typeof raw !== 'object') return shop;
  shop.full = raw.full === true;
  shop.review = raw.review === true;
  if (raw.glimmer !== undefined) {
    shop.glimmer = typeof raw.glimmer === 'number' && Number.isFinite(raw.glimmer) ? Math.max(0, Math.floor(raw.glimmer)) : 0;
  }
  if (typeof raw.freeAt === 'number' && Number.isFinite(raw.freeAt) && raw.freeAt > 0) shop.freeAt = raw.freeAt;
  if (Array.isArray(raw.paid)) {
    for (const t of raw.paid) if (typeof t === 'string' && t && !shop.paid.includes(t)) shop.paid.push(t);
    shop.paid = shop.paid.slice(-PAID_KEEP);
  }
  return shop;
}

export function chapterOpen(shop, chapterId) {
  return chapterId === FREE_CHAPTER || !!(shop && shop.full);
}

// Whether the level order is skipped (SPEC section 14): only after the reviewer code. Buying opens the first cavern
// of every chapter (src/ui/paths.js), and the rest still open one by one as the ones before are lit.
export function skipsOrder(shop) {
  return !!(shop && shop.review === true);
}

// What the next hint costs. -> { kind: 'free' | 'glimmer' | 'wait', glimmer, waitMs }
// waitMs: how long until the next free hint (0 when one is free now).
export function hintCost(shop, now) {
  const since = now - (shop.freeAt || 0);
  const free = !shop.freeAt || since >= FREE_HINT_MS || since < 0;   // a clock set back never locks it away
  const waitMs = free ? 0 : FREE_HINT_MS - since;
  if (free) return { kind: 'free', glimmer: shop.glimmer, waitMs };
  if (shop.glimmer > 0) return { kind: 'glimmer', glimmer: shop.glimmer, waitMs };
  return { kind: 'wait', glimmer: 0, waitMs };
}

// Pays for one hint. -> 'free' | 'glimmer', or null when there is nothing to pay with (nothing changes)
export function payHint(shop, now) {
  const cost = hintCost(shop, now);
  if (cost.kind === 'free') {
    shop.freeAt = now;
    return 'free';
  }
  if (cost.kind === 'glimmer') {
    shop.glimmer -= 1;
    return 'glimmer';
  }
  return null;
}

export function minutesWord(ms) {
  return `${Math.max(1, Math.ceil(ms / 60000))} min`;
}

// The Hint button's second line: 'free', '3 left' or 'in 7 min'.
export function hintLabel(shop, now) {
  const cost = hintCost(shop, now);
  if (cost.kind === 'free') return 'free';
  if (cost.kind === 'glimmer') return `${cost.glimmer} left`;
  return `in ${minutesWord(cost.waitMs)}`;
}

// Grants what the store reports (Squirm's PurchaseBook rules). Mutates `shop`.
// -> { granted: [product id], confirm: [{ token, consume }] }
//    granted: what this call newly gave (for the thank-you); confirm: what to tell the store, in order.
export function settle(shop, purchases) {
  const granted = [];
  const confirm = [];
  for (const p of Array.isArray(purchases) ? purchases : []) {
    if (!p || p.state !== 'purchased' || !Array.isArray(p.products) || typeof p.token !== 'string' || !p.token) continue;
    for (const id of p.products) {
      if (id === PRODUCTS.full) {
        if (!shop.full) {
          shop.full = true;
          granted.push(id);
        }
        if (!p.acknowledged && !confirm.some((c) => c.token === p.token)) confirm.push({ token: p.token, consume: false });
        continue;
      }
      const jar = CATALOG.find((c) => c.id === id && c.kind === 'consumable');
      if (!jar) continue;
      if (!shop.paid.includes(p.token)) {
        shop.glimmer += jar.glimmer;
        shop.paid.push(p.token);
        if (shop.paid.length > PAID_KEEP) shop.paid.splice(0, shop.paid.length - PAID_KEEP);
        granted.push(id);
      }
      if (!confirm.some((c) => c.token === p.token)) confirm.push({ token: p.token, consume: true });
    }
  }
  return { granted, confirm };
}

// ---------------------------------------------------------------- the offer after chapter 1 (SPEC section 14)

// Chapter 2 offered as the next part of the story, once the free chapter is lit. chapter: the one asked for, or null.
// -> { title, why, text }, or null when the plain store shows
export function storyOffer({ chapter, freeLit, creatures, caverns }) {
  if (!chapter || chapter.id !== FREE_CHAPTER + 1 || !freeLit) return null;
  return {
    title: 'Follow the Gloam deeper',
    why: 'You lit all of Mossmouth. Next: the Shellwhelk, which creeps away from your light.',
    text: `${creatures} new creatures, ${caverns} more caverns and the end of Wren's story. Pay once, keep it. No ads.`,
  };
}

export function offerButton(price) {
  return price ? `Continue the expedition · ${price}` : 'Continue the expedition';
}

// After buying the Full Expedition. chapter: the one the store was opened for, or null.
export function fullThanks(chapter, freeLit) {
  if (!chapter) return 'Thank you! The first cavern of every chapter is open now.';
  return `Thank you! ${chapter.name} is open${freeLit ? '' : ', and so is the first cavern of every chapter'}.`;
}

// ---------------------------------------------------------------- the reviewer code

// Google Play's reviewers get one code that opens the Full Expedition (SPEC section 14). Only its hash is here: the
// SHA-256 of REVIEW_SALT followed by the code in capitals and digits. A new code needs a new build.
export const REVIEW_SALT = 'glimmerdeep review code:';
export const REVIEW_HASH = '6b98f0176eaac1aa53cc5c4657b5833160e95b62ba71da4157b13d1782dab31d';

// What was typed, with case, spaces and dashes (and anything else but letters and digits) left out.
export function normalCode(text) {
  return String(text == null ? '' : text).toUpperCase().replace(/[^A-Z0-9]/g, '');
}

// Tries a typed code. Mutates `shop` only when the code is right: it opens the Full Expedition and skips the
// level order (shop.review), so a reviewer reaches every paid cavern.
// -> 'opened' | 'owned' (right code, already open) | 'wrong' | 'empty'
export function redeemCode(shop, text, hash = REVIEW_HASH) {
  const code = normalCode(text);
  if (!code) return 'empty';
  if (sha256Hex(REVIEW_SALT + code) !== hash) return 'wrong';
  shop.review = true;
  if (shop.full) return 'owned';
  shop.full = true;
  return 'opened';
}
