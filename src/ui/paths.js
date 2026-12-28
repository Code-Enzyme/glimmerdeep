// One cavern at a time (SPEC section 29, changed 28 Dec 2026): which caverns the map opens. Pure: no DOM. The
// purchase (section 14) is checked by the caller; this is the order alone.
// chapters: [{ id, levels: [def, ...] }, ...] in map order; records: { [id]: record } for the lit caverns.

function place(def, chapters) {
  for (let c = 0; c < chapters.length; c++) {
    const i = (chapters[c].levels || []).indexOf(def);
    if (i >= 0) return { c, i };
  }
  return null;
}

// A cavern opens when it is lit or the one before it in its chapter is lit; a chapter's first cavern waits for
// the last cavern of the chapter before (empty chapters are skipped), unless the Full Expedition is owned.
export function levelOpen(def, chapters, records, owned = false) {
  if (records[def.id]) return true;
  const at = place(def, chapters);
  if (!at) return false;
  const { c, i } = at;
  if (i > 0) return !!records[chapters[c].levels[i - 1].id];
  if (owned) return true;
  for (let p = c - 1; p >= 0; p--) {
    const prev = chapters[p].levels || [];
    if (prev.length) return !!records[prev[prev.length - 1].id];
  }
  return true;
}

// What a locked cavern's label says opens it.
export function lockedWhy() {
  return 'Solve the level before it first.';
}

// How many caverns other than def are open and not yet lit (isOpen includes the purchase).
export function othersOpen(def, levels, isOpen, records) {
  return levels.filter((d) => d !== def && !records[d.id] && isOpen(d)).length;
}
