// What a player does next (SPEC section 34): the map's Continue button, the first launch, and when the Daily
// Glimmer's card joins the map. Pure: no DOM.

export const DAILY_AFTER = 3;   // [PLACEHOLDER - PLAYTEST] caverns lit before the Daily Glimmer shows

// chapters: in map order, the Night Garden included; isOpen(def) and isPaid(chapter) as the map sees them.
// -> { kind: 'level', def } the first open cavern not lit, else { kind: 'chapter', chapter } the first chapter to
//    unlock, else null (all lit, or the rest waits for star moss)
export function nextUp({ chapters, records, isOpen, isPaid }) {
  for (const chapter of chapters) {
    const def = (chapter.levels || []).find((d) => !records[d.id] && isOpen(d));
    if (def) return { kind: 'level', def };
  }
  const chapter = chapters.find((c) => (c.levels || []).length && isPaid(c));
  return chapter ? { kind: 'chapter', chapter } : null;
}

// Nothing lit yet, so Play leads through the prologue straight into the first cavern.
export function firstLaunch(save) {
  return !Object.keys(save.levels).length && !Object.keys(save.daily).length;
}

// Held back while a new player learns the first caverns, whose rules it needs. A record or the Full Expedition
// (which pays for its archive) always shows it.
export function dailyShown(save) {
  return Object.keys(save.levels).length >= DAILY_AFTER || Object.keys(save.daily).length > 0 || !!save.shop.full;
}
