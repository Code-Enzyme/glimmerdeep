// What's new (SPEC section 30): short notes after an update. Pure: no DOM.
// NEWS is newest first. A new note goes at the top with a new id; an old note is never edited into a new one.

export const NEWS = [
  {
    id: 'continue',
    title: 'Continue from the map',
    text: 'Continue, at the foot of the map, opens your next cavern. Sound, text size and the rest are now behind Settings below it.',
  },
  {
    id: 'first-caverns',
    title: 'A way into every chapter',
    text: 'With the Full Expedition, the first cavern of every chapter is open from the start. The rest open one by one.',
  },
  {
    id: 'one-at-a-time',
    title: 'One cavern at a time',
    text: 'In every chapter, each cavern now opens once the one before it is lit. Everything you have lit stays lit.',
  },
  {
    id: 'about-notes',
    title: 'About and tester notes',
    text: 'About, under Play, shows the version and what each cavern took you. Copy your tester notes into your feedback; nothing is sent.',
  },
  {
    id: 'chapters-19',
    title: 'Longer chapters',
    text: 'Every chapter now has 19 caverns, with eight new ones before its Gloam encounter. Everything you have lit stays lit.',
  },
  {
    id: 'garden-thirty',
    title: 'A deeper Night Garden',
    text: 'The Night Garden now holds 30 deep puzzles. The twenty new ones each mix two creatures with crystal walls.',
  },
  {
    id: 'daily-year',
    title: 'A year of Daily Glimmers',
    text: 'The Daily Glimmer now has 365 caverns, so each one comes back only once a year.',
  },
  {
    id: 'bramble',
    title: 'Bramble flies along',
    text: "Once 1-1 is lit, Wren's moth flutters by the lantern, cheers you on and flies to each hint. Comfort can keep Bramble home.",
  },
  {
    id: 'board-talk',
    title: 'Board talk',
    text: 'The board can be had in words. Turn on Board talk in Comfort to hear each move and to describe a cavern.',
  },
  {
    id: 'controls',
    title: 'Arrows and a left hand',
    text: 'Comfort now holds arrow buttons under the board, a left-handed layout and a short, normal or long swipe.',
  },
  {
    id: 'workshop',
    title: 'The Workshop',
    text: 'Once Mossmouth is lit, paint caverns of your own, check them with the solver and share them as a code.',
  },
  {
    id: 'lanterns',
    title: 'Lantern colours',
    text: 'Star moss earns the lantern new colours. They change how the light looks, never where it reaches.',
  },
  {
    id: 'critters',
    title: 'Hidden critters',
    text: 'A small critter hides in a dark nook of every cavern. Light the nook, tap it, and Wren sketches it in the Journal.',
  },
];

export const NEWS_IDS = NEWS.map((n) => n.id);

const DUE_MAX = 3;

// The notes not in `seen`, newest first, at most three.
export function newsDue(seen) {
  const known = new Set(Array.isArray(seen) ? seen : []);
  return NEWS.filter((n) => !known.has(n.id)).slice(0, DUE_MAX);
}

// The saved list of seen ids: an array keeps its strings; anything else is none seen.
export function readNews(value) {
  if (!Array.isArray(value)) return [];
  return value.filter((id) => typeof id === 'string' && id);
}
