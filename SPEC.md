# Glimmerdeep prototype: rules and module contracts

This file is the single source of truth for the prototype. If code and this file disagree, this file wins.
Design background lives in `docs/glimmerdeep-design.md` (read section 3 and 5 for flavour; where the two
differ on rules, THIS file wins, because the prototype simplifies a few things).

Goal of the prototype: a single self-contained HTML file, playable with one thumb on a phone browser,
that proves the core idea: **you never push anything; you decide where the light is, and the cave's
creatures move themselves.** Three species, about 15 levels, unlimited undo.

## 0. Ground rules

Working rules (test first, which checks to run, how the app is built) live in `CLAUDE.md`. The rules
that shape the code:

- Source files are ES modules, plain JavaScript, no frameworks, no network requests, no external fonts
  or images. Everything is drawn and synthesised in code. Only the apps around them ask anything of the
  network: purchases (section 14) and required updates (section 35).
- `src/engine.js` and `src/solver.js` are pure: no DOM, no `window`, no timers, no randomness.
- The only runtime dependencies are the Capacitor app shell and its App and Haptics plugins, and only
  `src/ui/native.js` imports them. In a browser every call there falls back or does nothing, so the
  single-file web build keeps working.
- Originality: every name, shape, sound and layout must be our own. Do not imitate any existing game's
  characters, art, music or levels.

## 1. The board

A level is a grid, at most 9 columns wide and 11 rows tall, origin top-left, `x` to the right, `y` down.

Terrain (static, one per tile):

| Char | Terrain | Wren may enter | Creatures may enter | Light passes through |
| --- | --- | --- | --- | --- |
| `#` | Wall | no | no | no |
| `.` | Floor | yes | yes | yes |
| `~` | Puddle | no | Fluffmoth only (it settles, see 3) | yes |
| (bridge) | Puddle with a settled moth | yes | yes | yes |
| `G` | Glowbud (the goal) | no | no | yes |
| `H` | Hush (living darkness) | only while carrying the lantern | no | no, and it is never lit |
| `a` `b` `c` | Pressure root, channel A, B, C | yes | yes | yes |
| `A` `B` `C` | Gate, channel A, B, C | only if open | only if open | yes (it is a lattice) |
| `*` | Crystal wall (section 19) | no | no | yes |

Things on the board: Wren (the player), the lantern (carried by Wren, or planted on a tile), creatures.
At most one creature per tile. A creature can never share a tile with Wren or with a planted lantern.
Wren may stand on the planted lantern's tile (that is how it is picked up).

## 2. A turn

`step(state, action)` runs one turn. Actions:

| Action | Meaning | Legal when |
| --- | --- | --- |
| `N` `E` `S` `W` | Wren steps one tile (N is y-1, E is x+1) | target is in bounds, terrain allows Wren, no creature there |
| `L` | Plant the lantern on Wren's tile, pick it up, or aim it | plant: carrying, and Wren's terrain is floor, bridge or root. Pick up: lantern is planted on Wren's tile. Aim: the level has a shutter and the lantern is planted on a tile next to Wren (below) |
| `Z` | Wait | always |

**Aiming (levels with `shutter: true`, chapter 7, decided 17 Nov 2026).** `L` while Wren stands on a tile
orthogonally next to the planted lantern closes its shutter, so it shines a beam (section 4) pointing away
from Wren: from the lantern's west side it aims east, and so on. If it already aims that way, `L` opens it
back to round light; from another side it turns the beam to the new direction. Picking the lantern up opens
it again: a carried lantern is always round. In a level without a shutter, `L` next to the lantern is illegal.

An illegal action returns `null` and spends no turn. A legal action runs these phases in order:

1. **Player.** Apply the action. A carried lantern moves with Wren.
2. **Light A.** Compute the light map (section 4) with the new Wren and lantern positions.
3. **Creatures.** Every creature acts once, in reading order of its position at the start of this phase
   (top row first, left to right). Each uses Light A, but sees the up-to-date positions of creatures that
   already moved this turn. Rules in section 3.
4. **Light B.** Recompute the light map with the new creature positions. This is the light stored in the state.
5. **Roots and gates.** A root is pressed if a Stumpcap or a Dozer newt stands on it, or a Shellwhelk that
   is lit in Light B stands on it. Wren, moths, Emberwicks, Gloamlings, Mirrorbeetles and the lantern never press roots. A channel's gates are open iff the
   channel has at least one root and all of its roots are pressed. Gate state is stored and used for
   movement during the NEXT turn. Closing a gate never hurts anything: whoever stands in a gate tile stays
   and may step out later.
6. **Goal.** Every Glowbud whose tile is lit in Light B comes into bloom, and it stays in bloom for the
   rest of the level even after the light leaves. The level is solved iff there is at least one Glowbud and
   every Glowbud is in bloom. (Changed from the design doc's "all lit at once": with one lantern that rule
   forces all buds into one cluster.)
7. **Creep** (Gloam encounters only, section 17): if the level is not solved, the Hush creeps, and may
   catch Wren.
8. `turn` increases by 1.

The initial state (from `parseLevel`) runs phases 4 to 6 once, with `turn = 0` (so a bud lit at the start
is already in bloom). A level must not start solved.
After a level is solved, or Wren is caught (section 17), `step` returns `null` for every action.

## 3. Creatures

"The lantern position" `P` below means the lantern's tile (Wren's tile when carried). Aiming the lantern
does not change `P`.
The lantern is **smothered** when Wren carries it on a Hush tile: then the lantern lights nothing (a glowing
Emberwick still does), and no creature reacts to the lantern (moths, whelks, Gloamlings and Mirrorbeetles stay put). Creatures that go by light alone act as in any darkness:
Stumpcaps sleep and Dozer newts wander.

Two creatures use the same greedy step, taken from classic chase puzzles. Given a wanted horizontal
direction `hx` (-1, 0 or 1) and vertical direction `vy`:
**try the horizontal step first if `hx != 0`; if that is impossible (or `hx == 0`), try the vertical step if
`vy != 0`; otherwise stay.** A step is possible if the destination is in bounds, its terrain allows that
creature, no other creature is there, Wren is not there, and a planted lantern is not there.

### Fluffmoth `M` (chapter 1)
- Always flies toward the lantern: `hx = sign(P.x - x)`, `vy = sign(P.y - y)`, greedy step.
- Stays put if the lantern is smothered.
- If its step lands on a Puddle that has no bridge, it settles there for good: it leaves the creature list
  and that tile becomes a bridge.

### Shellwhelk `S` (chapter 2)
- If its tile is lit in Light A: it hides in its shell and does not move. A lit whelk is heavy (presses roots).
- If its tile is not lit: it creeps away from the lantern: `hx = sign(x - P.x)`, `vy = sign(y - P.y)`, greedy step.
  (When it is exactly in line with the lantern, `hx` or `vy` is 0 and it only backs straight away.)
- Stays put if the lantern is smothered. Cannot enter puddles.

### Stumpcap `T` (chapter 3)
- Has a fixed facing (N, E, S or W) that never changes.
- If its tile is lit in Light A: it wakes and walks one tile forward if possible; if blocked it stays (a "bump").
- If not lit: it sleeps and does not move.
- Always heavy (presses roots whether asleep or awake). Cannot enter puddles.

### Dozer newt (chapter 4)
- Has a facing (N, E, S or W) that it changes itself.
- If its tile is lit in Light A: it dozes and does not move or turn.
- If not lit (including when the lantern is smothered): it wanders. It walks one tile forward if possible;
  if blocked, it stays and turns a quarter turn clockwise (N to E to S to W to N). It tries the new facing
  on its next turn, so at a corner it pauses for one turn. Anything that blocks a Stumpcap blocks a newt,
  Wren included, so Wren can turn a newt by standing in its way.
- Always heavy (presses roots whether dozing or wandering). Cannot enter puddles, walks over bridges.

### Emberwick `K` (chapter 5, decided 17 Nov 2026)
- Has a heat of 0 (cold), 1 (warm) or 2 (glowing). It starts cold.
- Not yet glowing: if its tile is lit in Light A it warms by one, else it goes back to cold. So it takes two
  lit turns in a row to catch. It does not move while it is not glowing, and on the turn it catches.
- Glowing: it stays glowing for the rest of the level, it is a light (section 4), and it follows Wren:
  `hx = sign(Wren.x - x)`, `vy = sign(Wren.y - y)`, greedy step. Next to Wren it stays put. It follows Wren,
  not the lantern, even when the lantern is planted or smothered.
- Never heavy (it does not press roots). Cannot enter puddles, walks over bridges.

### Gloamling `O` (chapter 6, decided 17 Nov 2026)
- Drifts toward the lantern: `hx = sign(P.x - x)`, `vy = sign(P.y - y)`, greedy step, like a moth. It stays
  put while the lantern is smothered. It never settles: it cannot enter puddles and walks over bridges.
- It eats light: its own tile and its four neighbours are **shadowed** (section 4), so nothing there is lit,
  whatever the source. Next to Wren it shadows the carried lantern itself, so Wren's light goes out until
  Wren gets away from it. The board plays `'gloamSnuff'` when the lantern's own tile goes dark that way.
- Never heavy.

### Mirrorbeetle `R` (chapter 7, decided 17 Nov 2026)
- Its shell is a mirror, slanted `/` or `\` (its map character). The slant never changes.
- If its tile is lit in Light A, it basks and does not move. If not, it crawls toward the lantern:
  `hx = sign(P.x - x)`, `vy = sign(P.y - y)`, greedy step. It stays put while the lantern is smothered.
- A beam that reaches it turns a quarter turn on its shell (section 4). Round light does not turn: a beetle
  at the edge of round light is lit and casts a shadow like any creature.
- Never heavy. Cannot enter puddles, walks over bridges.

No creature can be pushed, pulled or hurt.

## 4. Light

Light sources: the lantern at `P`, radius `r` **1 while carried, 2 while planted**, or a beam while it is
aimed (below), and every glowing Emberwick, radius 1 from its own tile. A smothered lantern lights nothing. The light map is the union of
what every source lights; each source floods as below, with itself as `P`.

Every Gloamling shadows its own tile and its four neighbours. A shadowed tile is never lit and never passes
light on, and a source whose own tile is shadowed lights nothing.

Light floods outward from `P`, one tile per step, up to `r` steps (4-neighbour steps):

- `P` itself is lit.
- A lit tile at distance `d < r` passes light on to its four neighbours **only if it is `P` or it is
  transparent**. A tile is transparent if its terrain lets light through (table in section 1) and no
  creature stands on it. Wren never blocks light.
- A neighbour that receives light is lit even if it is not transparent itself (walls and creatures at the
  edge of the light are lit; they just do not pass it on). Exception: Hush tiles are never lit.

So with radius 2, light bends around a corner if either of the two in-between tiles is transparent, and a
creature next to a planted lantern casts a one-tile shadow behind itself.

**Beam (chapter 7).** An aimed lantern lights its own tile `P` and a beam, and nothing round about it. The
beam leaves `P` in the aimed direction and travels straight, one tile at a time, **up to 4 tiles**:

- Each tile the beam reaches is lit, and the beam goes on only from a transparent tile.
- A Hush tile or a shadowed tile stops the beam, and is not lit.
- A Mirrorbeetle's tile is lit and the beam turns there: a `/` shell turns east-going light north, north to
  east, west to south and south to west; a `\` shell turns east to south, south to east, west to north and
  north to west. From the beetle the beam travels up to 4 more tiles, by the same rules.
- If the beam reaches a beetle from a direction it already came from on this beam, it stops there (it would
  only go round in a loop).

## 5. Worked example (level 1-1, par 5)

```
#########
#W..~..G#
####M####
#########
```

Wren starts at (1,1) carrying the lantern. Action `E`: Wren is at (2,1). The moth at (4,2) wants
`hx = -1, vy = -1`; (3,2) is a wall, so it tries the vertical step to (4,1), a puddle: it settles and the
puddle becomes a bridge. Then `E`, `E` (onto the bridge), `E`, `E`: Wren stands at (6,1), the Glowbud at
(7,1) is within radius 1 and lit. Solved in 5 turns. Without the moth the level is unsolvable.

Level size limit: keep the reachable space small. An exhaustive search of any level (and of each of its
feature-removed variants) must stay under 150,000 positions, so that hints are instant on a phone and
`npm test` stays fast. Use walls to tighten open rooms.

## 6. Level format

`src/levels/chN.js` default-exports an array of level definitions:

```js
{
  id: '1-1',            // 'chapter-number'
  name: 'First Light',  // short, original
  feature: 'M',         // which elements this level is about; each listed one must be NECESSARY (see below)
  par: 5,               // the exact length of the shortest solution, found by the solver
  map: [ '#########', '#W..~..G#', '####M####', '#########' ],   // all rows the same length
  under: { '3,4': 'a' },  // optional: the terrain under whatever the map shows at x,y (default is floor)
  note: 'One sentence: what the player learns or the trick.',   // for designers; never shown to players
  tip: 'Swipe to walk.',  // optional: one short player-facing line shown when the level opens (no spoilers)
  tutorial: [ ... ],      // optional: guided steps for a player's first visit (section 12)
  shutter: true,          // optional: the lantern can be aimed (section 2)
  gloam: true,            // optional: a Gloam encounter, where the Hush creeps (section 17)
  critter: [6, 1],        // the hidden Journal critter's tile, x and y (section 23); every chapter, Night Garden
                          // and Daily Glimmer level has one
}
```

Map characters: the terrain chars from section 1, plus things that stand on floor (or on `under` terrain):
`W` Wren carrying the lantern (exactly one), `M` Fluffmoth, `S` Shellwhelk, Stumpcaps by facing
`^` north, `>` east, `v` south, `<` west, Dozer newts by starting facing `n` north, `e` east, `s` south,
`w` west (lower case), `K` an Emberwick (cold), `O` a Gloamling, Mirrorbeetles by shell `/` and `\` (written `'\\'`
in a JavaScript string), and optionally `L` a lantern that starts planted (then Wren starts without it; at most one
`L`). A planted lantern always starts round.

`feature` is a string of one or more of: `M`, `S`, `T`, `D`, `K`, `O`, `R` (the species), `L` (planting the
lantern), `A` (aiming it), `H` (the creeping Hush), `*` (crystal walls). Necessity check, run for each listed character: for a species, the level with every
creature of that species removed must be unsolvable; for `L`, the level must be unsolvable without the `L`
action; for `A`, the level with `shutter: false` must be unsolvable; for `H`, the level with `gloam: false`
(the Hush stays put) must have no solution of exactly `par` moves (its shortest is shorter, or there is none);
for `*`, the level with every crystal wall turned into a plain wall (`#`) must be unsolvable.

Optional `shutter: true` lets the lantern be aimed (section 2). Only levels that teach or use aiming have it.

## 7. Module contracts

### `src/engine.js` (pure)

```js
export const ACTIONS = ['N', 'E', 'S', 'W', 'L', 'Z'];
export const DIRS = { N: [0, -1], E: [1, 0], S: [0, 1], W: [-1, 0] };

export function parseLevel(levelDef)        // -> state (turn 0, light, gates and solved computed). Throws on a malformed map.
export function step(state, action)         // -> NEW state, or null if illegal. Never mutates its input.
export function key(state)                  // -> string that identifies the position (for the solver's visited set)
export function isLit(state, x, y)          // -> boolean, from the stored light map
export function terrainAt(state, x, y)      // -> one of '#', '.', '~', 'bridge', 'G', 'H', 'a'..'c', 'A'..'C', '*'; '#' when out of bounds
                                            //    (crept Hush is 'H')
export function creatureAt(state, x, y)     // -> creature object or null
export function canEnter(state, who, x, y)  // who: 'wren' | 'M' | 'S' | 'T' | 'D' | 'K' | 'O' | 'R'. Terrain and occupancy check used by the rules.
export function isGateOpen(state, channel)  // channel: 'A' | 'B' | 'C'
export function isHidden(state, creature)   // true for a Shellwhelk whose tile is lit
export function isAwake(state, creature)    // true for a Stumpcap whose tile is lit, and for a Dozer newt whose tile is dark
export function beamPath(state)             // -> null, or the beam's corners for drawing: [{x, y}, ...] from P, through each
                                            //    beetle it turns on, to the last tile it lights (P alone if nothing beyond is lit)
```

State (plain JSON-safe data; treat as immutable):

```js
{
  w, h,
  tiles: ['#########', ...],   // terrain only: creatures, Wren and L replaced by floor or the `under` terrain; changes only
                               // in a Gloam encounter, where crept Hush shows as 'H'
  wren: { x, y },
  lantern: { x, y, carried },  // when carried, x and y equal Wren's; an aimed lantern also has beam: 'N'|'E'|'S'|'W'
  creatures: [ { id, type: 'M' | 'S' | 'T' | 'D' | 'K' | 'O' | 'R', x, y, dir } ],   // id is stable for the whole level; dir is 'N'|'E'|'S'|'W' for T and D,
                               // '/' or '\\' (the shell) for R, null otherwise
                               // an Emberwick also has `heat`: 0 cold, 1 warm, 2 glowing
  bridges: [ 'x,y', ... ],     // puddles that became bridges, sorted
  lit: [0, 1, ...],            // length w*h, index y*w+x, Light B
  gates: { A: false, ... },    // only channels present in the level
  buds: [ { x, y } ],          // Glowbud positions (static, reading order)
  bloom: [0, 1, ...],          // parallel to buds: 1 once that bud has been lit; never goes back to 0
  shutter: false,              // from the level: whether the lantern can be aimed
  creep: false,                // from the level (`gloam`): whether the Hush creeps (section 17)
  hush: [ 'x,y', ... ],        // floor tiles the Hush crept onto, sorted (always empty outside an encounter)
  turn: 0,
  solved: false,
  caught: false,               // the Hush crept onto Wren (section 17)
  events: [ ... ],             // what happened in the step that produced this state, in order (empty at turn 0)
}
```

Events (the UI animates and plays sounds from these; emit them in the order things happen):

```js
{ type: 'move', who: 'wren' | <creature id>, from: {x, y}, to: {x, y} }
{ type: 'plant', x, y }            { type: 'pickup', x, y }      { type: 'wait' }
{ type: 'aim', x, y, dir }         // the planted lantern at x,y now beams toward dir, or is open again (dir null)
{ type: 'settle', id, x, y }       // moth became a bridge (after its 'move')
{ type: 'bump', id }               // lit Stumpcap could not walk
{ type: 'hide', id }  { type: 'emerge', id }    // Shellwhelk lit state changed between the previous stored light and Light B
{ type: 'wake', id }  { type: 'sleep', id }     // Stumpcap or newt changed state, same comparison: a Stumpcap wakes when it
                                                //   becomes lit; a newt dozes off ('sleep') when it becomes lit and wakes when dark
{ type: 'turn', id, dir }          // a newt was blocked and turned clockwise; dir is its new facing
{ type: 'warm', id }  { type: 'cool', id }  { type: 'ignite', id }   // an Emberwick's heat went 0 to 1, 1 to 0, 1 to 2
{ type: 'glint', id }              // a Mirrorbeetle became lit, same comparison as hide
{ type: 'gate', channel, open }    // a channel's gates changed
{ type: 'bud', x, y, lit: true }   // a Glowbud came into bloom (emitted once per bud)
{ type: 'solved' }
{ type: 'creep', tiles: [{x, y}, ...] }   // the Hush crept onto these floor tiles (reading order)
{ type: 'caught', x, y }           // ... and one of them was Wren's (after 'creep')
```

`key(state)` must include Wren, the lantern (position, carried and beam), every creature (type, position, facing or shell, heat;
order-independent), the bridges, the crept Hush, `caught` and the bloom flags. It must not depend on `turn`, `events` or creature ids.

### `src/solver.js` (pure)

```js
// Breadth-first search over engine.step. Returns the shortest solution.
export function solve(state, { maxStates = 300000, actions = ACTIONS } = {})
// -> { solved: boolean, moves: string[], explored: number, exhausted: boolean }
//    exhausted is true when the whole reachable space was searched (so solved:false means truly unsolvable).
//    A caught state (section 17) is a dead end: it is never expanded.

export function nextMove(state, opts)   // -> the first action of a shortest solution from this state, or null

export function lightRoute(state, x, y, { maxStates = 300000 } = {})
// -> the shortest list of actions after which tile (x, y) is lit ([] when it is lit already), or null when no
//    such position was found within maxStates. Same order and dead ends as solve; a solved position is not
//    expanded. Used for the hidden critters (section 23).

export function checkLevel(levelDef, opts)
// -> { id, ok, par: declared, shortest: number | null, explored, featureOk: { M: true, ... }, problems: string[] }
//    ok means: solvable, shortest === par, the search was exhaustive where it must be, and every feature is necessary.
```

`tools/verify-levels.js` prints one line per level from `src/levels/index.js` and exits non-zero if any
level is not ok. `test/levels.test.js` asserts the same for every level.

### `src/sprites.js` (canvas art, no game logic)

All draw functions paint a tile-sized picture with its top-left at `(px, py)` and side `size` (CSS pixels),
fully lit. They must look right from `size` 36 to 96. `t` is seconds (for idle animation).

```js
export const PALETTE
export function drawTile(ctx, kind, px, py, size, opts)
//   kind: 'floor' | 'wall' | 'puddle' | 'bridge' | 'bud' | 'hush' | 'root' | 'gate'
//   opts: { t, seed, lit, open, pressed, channel, accent, neighbors: {n, e, s, w} (true where the same kind adjoins) }
export function drawWren(ctx, px, py, size, { t, dir, carrying })
export function drawLantern(ctx, px, py, size, { t, out, beam })      // planted lantern; out: in a Gloamling's shadow;
                                                                      //   beam: 'N'|'E'|'S'|'W' when aimed (hooded, open on that side)
export function drawCreature(ctx, type, px, py, size, { t, dir, lit, hidden, awake, heat })   // type 'M' | 'S' | 'T' | 'D' | 'K' | 'O' | 'R'
export function drawDarkness(ctx, { ox, oy, size, w, h, lit, source, t, highContrast })
//   Paints the darkness over an already-drawn board whose top-left is (ox, oy). `lit` is the engine's array.
//   `source` is { x, y, radius } in tile units (fractional allowed while animating) or null when the lantern lights nothing (smothered, or in a Gloamling's shadow).
//   Unlit tiles must stay readable (shapes visible, colour drained); lit tiles get a warm glow with soft edges.
export function drawBackdrop(ctx, width, height, { t, accent })       // behind the board
export function drawIcon(ctx, name, px, py, size)                     // 'undo' | 'restart' | 'wait' | 'hint' | 'lantern' | 'map' | 'sound' | 'mute' | 'star' | 'lock' | 'contrast'
```

### `src/audio.js` (WebAudio, everything synthesised)

```js
export function initAudio()              // call from the first user gesture; idempotent; must never throw
export function setMuted(muted)          export function isMuted()
export function play(name)               // one-shot sound; unknown names are ignored
//   names: 'step' 'blocked' 'plant' 'pickup' 'wait' 'moth' 'settle' 'whelkMove' 'whelkHide' 'whelkEmerge'
//          'stumpStep' 'stumpBump' 'stumpWake' 'newtStep' 'newtTurn' 'newtDoze' 'newtWake'
//          'emberWarm' 'emberCool' 'emberIgnite' 'emberStep' 'gloamDrift' 'gloamSnuff' 'aim' 'beetleCrawl' 'beetleGlint'
//          'gateOpen' 'gateClose' 'budOn' 'budOff' 'solve' 'undo' 'restart' 'ui' 'hint' 'page' 'creep' 'caught'
//          'spot'
export function setMusic({ playing, intensity, chapter })   // adaptive bed: intensity 0..1 = share of Glowbuds lit; chapter 1..3
```

### `src/game.js`, `src/index.html`, `src/style.css` (the app)

Imports engine, solver, levels, sprites and audio. Owns the DOM, input, animation, saving. The build
inlines `src/style.css` at `/*__CSS__*/` and the bundle at `/*__JS__*/` inside `src/index.html`.

## 8. Rule cards (player-facing text, use as written)

- **Wren:** "Swipe to walk. Tap Wren to set the lantern down or pick it up. A planted lantern shines further."
- **Fluffmoth:** "Flies toward your lantern, sideways first. Loves puddles: it lands in one and becomes a bridge."
- **Shellwhelk:** "Creeps away from your lantern. Catch it in the light and it hides in its shell; a hiding whelk is heavy. A planted lantern reaches further."
- **Stumpcap:** "Sleeps in the dark. In the light it marches straight ahead until something stands in its way. Always heavy."
- **Dozer newt:** "Wanders in the dark and turns right whenever something blocks it. Light makes it doze off where it stands. Always heavy."
- **Emberwick:** "Keep it in the light for two turns in a row and it catches. Then it glows like a little lantern and follows Wren everywhere. Never heavy."
- **Gloamling:** "Drifts toward your lantern and eats light: the tiles around it stay dark, your lantern's too. It waits while the lantern is smothered. Never heavy."
- **Mirrorbeetle:** "Crawls toward your lantern in the dark and stops in the light. Its mirror shell turns a beam around a corner. Never heavy."
- **Shutter:** "Stand beside the planted lantern and tap Wren to aim its light, away from you, as a beam four tiles long. Tap again from the same side to open it."
- **Glowbud:** "Light every Glowbud. Once lit, it stays in bloom."
- **Pressure root and gate:** "A gate opens while something heavy rests on its root."
- **Puddle:** "Too deep for Wren. A Fluffmoth can bridge it."
- **Hush:** "Darkness that eats light. Wren can only cross it with the lantern in hand, and the lantern goes dark inside."
- **Crystal:** "Light shines straight through crystal, but nothing can walk through it. A carried lantern only lights the near side; plant it to shine through."
- **The Gloam's Hush** (in a Gloam encounter, section 17): "The Gloam's Hush creeps onto every dark floor tile beside it, one step each turn. Light holds it back. If it reaches Wren, you step back three turns."

## 9. Details settled during implementation

- Creature ids are strings numbered per species in reading order: `M1`, `S1`, `T1`.
- `state.lit` arrays are frozen and shared between states. Never write to them.
- `state.gates` lists every channel that has a gate or a root. A channel with no root never opens.
- A moth that settles makes the bridge at once: creatures acting later in the same turn may step onto it.
- Event order within a step: the player's event; then for each creature in acting order `move`, `settle`,
  `bump`, `turn`, `warm`, `cool`, `ignite`; then `hide` / `emerge` / `wake` / `sleep` / `glint`; then `gate`, `bud`, `solved`. A Stumpcap can `move`
  without a `wake` (lit in Light A, walked out of the light). `bump` repeats on every lit, blocked turn.
- `parseLevel` throws on maps over 9 by 11, on `under` entries where nothing stands, and on start positions
  the terrain table forbids.
- `solve().explored` counts distinct positions reached, including the start. `checkLevel` also returns
  `searched` (positions over all its searches).
- Light passes through gates, so a gate protects access, not light: keep buds more than 2 flood steps from
  anywhere the lantern can stand without opening the gate. A gate only needs to be open on the turn Wren
  steps into it.
- Moths chase the lantern from anywhere and cannot be walked through. Planting the lantern parks them.

## 10. Characters and sound (decided 16 Nov 2026)

- No character has a face: no eyes, mouths or face-like marks anywhere, at any size.
- Character art lives in `src/chars.js`, which dispatches to the game's style, `src/chars/glowmark.js`.
  A style exports `drawWren`, `drawLantern`, `drawCreature` (section 7 signatures), and optionally
  `drawBridgeMoth(ctx, px, py, size, { t })` and `drawGlow(ctx, who, px, py, size, opts)`. The board calls
  drawGlow after drawDarkness, so glowing markings show on unlit tiles. Tiles still come from sprites.js.
- `src/chars/felt.js` and `src/chars/glyph.js` are the two faceless styles not chosen. They are kept for
  `dev/style-preview.js` only and are not in the game bundle.
- No music. `audio.js` still contains the music bed, but the game never starts it; only sound effects play.

## 11. Screens (decided 17 Nov 2026)

- The app opens on the **title screen**: Wren holding the lit lantern (animated, still under reduced
  motion), the name, and one big **Play** button in thumb reach. Once any cavern is lit, a line under
  Play counts them ("3 of 16 caverns lit").
- **Play** opens the **map** (choose a cavern, settings; on the first launch it goes straight into 1-1,
  section 34), after any story pages that are due (section 13).
  A cavern opens the **level** screen. The map's **Journal** button opens the **Field Journal**, and its
  **Store** button the store panel (section 14).
- Back (Android back button, or Escape): result panel or any open panel first, then level → map →
  title → leave the app; the Journal goes back to the map, a story page closes its book (section 13), and
  the store panel closes.
  Enter or Space on the title plays.
- `?level=<id>` skips straight to that level; anything else in the URL still opens on the title.

## 12. Tutorials (decided 17 Nov 2026)

Teaching levels carry a `tutorial`: a short list of guided steps that run on a player's first visit.
They teach the controls and each new creature by pointing at things, never by playing for the player,
and never ask for a move the solution does not need.

- **When:** a level's tutorial runs when the level has never been solved (it is not in the save) and the
  **Tutorials** setting is on (the default). Solving a level, or switching the setting off, ends it.
- **Steps** run in order and only move forward. A step:
  ```js
  { say: 'Swipe to walk.',     // the line shown in the status row while the step is up (instead of the tip)
    point: 'wren',             // optional: what it points at, see below
    gesture: 'swipe-E',        // optional: 'swipe-N' | 'swipe-E' | 'swipe-S' | 'swipe-W' | 'tap' | 'hold', drawn at the point
    when: 'planted',           // optional: the step only shows while this holds: 'planted' | 'carried'
    card: 'S',                 // optional: opens that creature's rule card when the step comes up ("meet" card);
                               //   'A' opens the Shutter card, in a level with a shutter; 'H' the Gloam's Hush
                               //   card, in a Gloam encounter (section 17); '*' the Crystal card, in a level with
                               //   crystal walls (section 19)
    until: 'step' }            // what finishes the step, see below
  ```
- **point:** `'wren'`; `'lantern'` (the planted lantern); a species letter `M` `S` `T` `D` `K` `O` `R` (the first such
  creature in reading order, followed as it moves); `'bud'` (the first Glowbud not in bloom); `'root'`;
  `'gate'`; `[x, y]` (a tile); or a thumb-bar button `'plant'` (the lantern button), `'wait'`, `'undo'`,
  `'hint'`. A board point is a soft ring with the gesture drawn on it; a button point makes it pulse.
- **until:** `'move'` (any legal action), `'step'` (Wren walks), `'arrive'` (Wren stands on the `[x, y]`
  point), `'plant'`, `'pickup'`, `'wait'`, `'settle'` (a moth became a bridge), `'hide'`, `'wake'`,
  `'sleep'`, `'turn'`, `'ignite'` (an Emberwick catches), `'aim'` (the lantern is aimed or opened), `'glint'` (a Mirrorbeetle
  becomes lit), `'gate'` (a gate opens), `'bud'` (a Glowbud comes into bloom), `'creep'` (the Hush crept), `'card'` (the
  step's card was closed), `'solved'`. The events are the engine's (section 7).
- **Undo** never takes a step back. **Restart** goes back to the first step that is not a card step.
- **Stuck nudge:** on a level that has never been solved, with Tutorials on, once per visit: when the move
  count reaches par + 6 and the level is not solved, the Hint button pulses and the status row says
  "Stuck? Hint helps a step at a time, and Undo steps back." It goes away after a hint, an undo, a restart
  or four more moves. When other caverns are open and not yet lit (section 29), it says so instead of Undo:
  "Stuck? Hint helps a step at a time, and two other caverns are open on the map." ("one other cavern is").
- The **Tutorials** setting sits with the other settings on the map. Resetting progress brings every
  tutorial back, because the levels are no longer solved.
- `src/ui/tutorial.js` holds the step logic (no DOM), so it can be tested in Node. `checkTutorial(def)`
  lists what is wrong with a level's tutorial (unknown point, gesture or event; a species point or card the
  level does not have, or the Shutter card in a level without a shutter; `'arrive'` without an `[x, y]` point; a card step not finished by `'card'`).

## 13. Story and Field Journal (decided 17 Nov 2026)

The story is told in Wren's journal: short margin notes, first person, never full dialogue. Story pages
come between chapters, and the Field Journal keeps every page and a sketch of every creature met.

- **Story pages** live in `src/ui/story.js` (no DOM, tested in Node): a prologue, then one page for each
  chapter in `CHAPTERS`, in chapter order. A page is
  ```js
  { id: 'ch1',            // 'prologue', or 'ch' + the chapter id
    chapter: 1,           // 0 for the prologue
    title: 'The shadow at Mossmouth',   // at most 40 characters
    lines: ['...'],       // 1 to 4 margin notes, each at most 160 characters
    scene: { cast: ['wren', 'M'], gloam: 'near', root: null } }
  ```
  `scene.cast` lists who stands in the picture, left to right: `'wren'` (carrying the lit lantern) and
  species letters. `scene.gloam` is `null`, `'small'` (a young Gloamling, in a memory) or `'near'` (the
  Gloam, huge, at the right edge). `scene.root` is `null`, `'dim'`, `'bright'` (painfully flaring) or
  `'gentle'`: the Heartroot glowing behind them. Pictures are painted once into an image, like portraits,
  and have no faces either.
- **When a page unlocks:** the prologue at once; a chapter's page when the last level of that chapter is
  solved (in the save).
- **When pages show:** a page is **due** when it is unlocked and not yet seen. Due pages show, in order,
  as one little book, at two moments only: when Play is tapped on the title (before the map), and when a
  result panel is left by Next level, Map or Back (before going on). The prologue waits for Play, so a
  level opened straight from a link never starts with it. Replay never shows them. A page
  counts as seen as soon as it shows. The book's button reads "Next page" while more pages follow, then
  "Continue", which goes where the player was heading. Back or Escape closes the book at once: its
  remaining pages count as seen too, and stay readable in the Journal. A book of more than one page says
  "Page 2 of 3".
- **Field Journal** (from the map's Journal button): two tabs, **Creatures** and **Story**.
  - Creatures: one entry per species, in the order the chapters bring them in. A species is **met** once
    any level containing it is solved. A met entry shows its portrait, its name, "Met in <chapter name>",
    its rule card text (section 8) and Wren's own note about it from `src/ui/story.js`. An entry not met
    yet shows a dark blot and "Not met yet", with "Somewhere in <chapter name>." The heading counts
    "4 of 7 met".
  - Story: one entry per story page. An unlocked page shows its title and kicker ("Prologue", or
    "Chapter 1: Mossmouth") and opens the page to read again (its button reads "Back to journal").
    A locked page reads "Still dark" with "Light the last cavern of <chapter name> to read it."
- **Save:** the save gains `seen`, the ids of the story pages already shown. Reset progress clears it
  along with the levels, so the story starts over; settings are kept.
- **Text rules** (`checkStory(chapters)` lists what is wrong): every chapter has exactly one page and
  every species found in the levels has a note; ids are unique; titles and lines keep to their lengths;
  cast members are known; no story text or note uses he, she, him, her, his, hers, himself or herself.
- Turning to a story page plays `'page'`, a soft paper sound.

## 14. Store (decided 18 Nov 2026)

Free to download, chapter 1 free, one payment for the rest (design doc section 8). No ads, no energy, no
lives. Prices and amounts marked [PLACEHOLDER - PLAYTEST] are starting points, not market data.

- **Products** (ids as set up in the Play Console):

  | id | Type | Price | What it gives |
  | --- | --- | --- | --- |
  | `full_expedition` | one-time | $4.99 [PLACEHOLDER - PLAYTEST] | Chapters 2 to 7 |
  | `glimmer_10` | consumable | $0.99 [PLACEHOLDER - PLAYTEST] | 10 Glimmer (instant hints) |

  Prices on screen come from the store in the player's own currency; the table's prices only show in the
  test store and while real prices load ("…" until then).
- **Chapters:** chapter 1 is free. A level in any later chapter opens only with the Full Expedition, and
  then by the usual order (section 29): buying opens the first cavern of every chapter at once (decided 28
  Dec 2026, so a player who buys early has something new to play), and the rest of a chapter's caverns
  still open one by one as the player lights the ones before. No setting skips the order (decided 7 Dec
  2026: the Unlock all switch is gone, and a save that still holds `settings.unlockAll` drops it). Only
  the reviewer code below skips it, for Google's review. Developer links skip both: `?unlock=1` opens
  everything, and `?level=<id>` (and the `loadLevel` check hook) opens any level.
- **Hints:** a hint is **free** when no free hint was taken in the last 10 minutes [PLACEHOLDER - PLAYTEST]
  (so the first hint ever is free). Otherwise it spends one **Glimmer**. A new save starts with 3 Glimmer
  [PLACEHOLDER - PLAYTEST]. A hint is paid for when it is asked for, whatever it finds, and pays for all three of its steps
  (section 18). With no free hint
  and no Glimmer, Hint opens the store instead, which says when the next free hint comes. The Hint button's
  second line shows what the next hint costs: "free", "3 left" (Glimmer), or "in 7 min" when there is
  neither.
- **Purchases** (the rules of Squirm's `PurchaseBook`, in `src/ui/shop.js`, no DOM, tested in Node): the app
  shell reports purchases as `{ products: [id], token, state: 'purchased' | 'pending' | 'other',
  acknowledged }`. `settle(save, purchases)` grants each purchase exactly once, even when the store reports
  it again (on restore, at startup, or because confirming it failed): the Full Expedition sets
  `shop.full`; a Glimmer jar adds its Glimmer once per purchase token. Pending payments grant nothing until
  they clear. It returns what to confirm with the store: a one-time purchase is acknowledged (the store
  refunds it after three days otherwise); a jar is consumed, so it can be bought again.
- **Save:** the save gains `shop: { full, glimmer, freeAt, paid, review }`: the Full Expedition, the
  Glimmer left, when the last free hint was taken (ms since 1970, 0 for never), the tokens of jars already
  paid out (the last 50), and whether the reviewer code was used (true only then). Reset progress keeps
  `shop`: purchases are not progress.
- **Store panel:** opens from the map's Store button, from a locked chapter (its Unlock button or any of
  its levels), from Hint when nothing is left, and from Next level on the last level of chapter 1 while
  chapter 2 is locked (after the chapter's story page, the first time). It offers the Full Expedition
  ("Chapters 2 to 7 and the Night Garden: 144 more caverns and the rest of Wren's story. One payment, no
  ads."; the Night Garden's part only while it has puzzles, section 20), the Glimmer jar
  (with the Glimmer left and when the next free hint comes), and Restore purchases. Owned products say
  "Owned". Back, Escape or Close shuts it. A finished purchase plays `'solve'`, and the panel says "Thank
  you! The first cavern of every chapter is open now." for the Full Expedition or "Thank you! 10 Glimmer
  added." for a jar.
- **Opened for a chapter** (its Unlock button, one of its levels, or Next after chapter 1): once the Full
  Expedition is bought there, the note names the chapter ("Thank you! Stumpwood is open, and so is the first
  cavern of every chapter.") and the Owned button becomes "Enter chapter 3", which opens its first cavern.
- **The offer after chapter 1** (decided 28 Dec 2026): opened for chapter 2 with chapter 1's last cavern lit,
  the store carries the story on. Its title is "Follow the Gloam deeper"; its reason line, "You lit all of
  Mossmouth. Next: the Shellwhelk, which creeps away from your light."; the offer, "6 new creatures, 144 more
  caverns and the end of Wren's story. Pay once, keep it. No ads." (counted from the game); its button,
  "Continue the expedition · $4.99"; and Close reads "Not now". The Glimmer jar is left out. Bought, the note
  is "Thank you! Whelk Grottos is open." and the button "Enter chapter 2". Every other way in shows the plain
  store. The words come from `storyOffer`, `offerButton` and `fullThanks` in `src/ui/shop.js`.
- **The app shell:** release builds sell through Google Play Billing (`BillingPlugin` in the Android
  project, glue only: prices, buy, owned purchases, confirm, and late purchases as `purchases` events).
  Debug builds, browsers and every check use the **test store**: every purchase succeeds at once, free, and
  the panel says "Test build: purchases are free." `src/ui/native.js` picks the store; the rest of the
  game never knows which one it has.
- **Reviewer code** (decided 25 Nov 2026): Google Play's reviewers must be able to reach the paid chapters,
  so one code opens the Full Expedition without a payment. It is given only to Google, in the Play
  Console's sign-in details; anyone who learns it plays the Full Expedition free.
  - While the Full Expedition is not owned, the Store shows **Have a code?** under its buttons. It opens a
    small sheet: "Enter a code", one box, **Use** and **Cancel**. Enter in the box is Use.
  - `redeemCode(shop, text)` in `src/ui/shop.js` decides, with no DOM. Case, spaces and dashes in what is
    typed do not matter. The right code sets `shop.full`, as a purchase would, so Reset progress keeps it
    and Restore never takes it away.
  - The right code also sets `shop.review`, so a reviewer reaches every paid cavern without playing up to
    it: it skips the level order wherever the order applies, the chapters (section 29), the Night
    Garden's order and star moss (section 20), and the Workshop's opening and its editor's tools (section
    26). It never unlocks a lantern style (section 24). A purchase never sets it, and a right code typed
    when the Full Expedition is already owned sets it too ("owned").
  - The right code closes the sheet. The Store then says "Code accepted. Every chapter is open now." and
    plays `'solve'`. Nothing typed says "Type the code first."; any other code says "That code does not
    open anything." and plays `'blocked'`. Neither changes the save.
  - Cancel, Back, Escape or a tap outside goes back to the Store. Over a level, keys typed in the box
    never reach the board.
  - The code itself is never in the repository. `shop.js` keeps only the SHA-256 hash of
    `glimmerdeep review code:` followed by the code (capitals and digits only), so a new code needs a new
    build. Checks put a code of their own in its place with the `__gd.reviewHash(hash)` hook.

## 15. Daily Glimmer (decided 18 Nov 2026)

One cavern a day, the same for every player on the same date (design doc section 6, Replayability).
Numbers marked [PLACEHOLDER - PLAYTEST] are starting points.

- **The pool:** `src/levels/daily.js` exports `DAILY`, levels in the section 6 format with ids `D-01`,
  `D-02`, … Like the chapters' levels, each solves at exactly its par and needs its featured elements
  (`npm run verify` checks both lists). The pool mixes the species of chapters 1 to 6 but never the shutter
  or the Mirrorbeetle, so every daily cavern can be played without learning to aim. No daily cavern has a
  tutorial; instead, when a cavern not lit yet opens with a creature the player has not met in the chapters
  (no level of theirs with it is lit), that creature's rule card opens first. Consecutive days never feature
  the same set of creatures. The pool holds **365 caverns** (D-01 to D-365), so a cavern
  comes back once a year (decided 20 Nov 2026; the first 34 kept their places). They are found by
  `dev/levels-gen.js`, sifted by `dev/daily-pick.mjs` and chosen and ordered by `dev/daily-grow.mjs`: every
  par is 12 to 26, no cavern is a near copy of another or of a chapter level (at least 6 tiles differ), and
  each of the six creatures (Fluffmoth, Shellwhelk, Stumpcap, Dozer newt, Emberwick, Gloamling) is needed in
  at least 20 caverns. Growing the pool moves which cavern falls on a date; records are kept by date, so
  nothing earned is lost.
- **Which cavern:** the date is the player's local calendar date, written `YYYY-MM-DD`. Its day number
  counts days from `2026-01-01` (day 0), and the day's cavern is `DAILY[dayNumber mod DAILY.length]`
  (always a non-negative index, so dates before 2026 work too).
- **Who can play:** today's cavern is free for everyone. The **archive**, the 6 days before today, is part
  of the Full Expedition (section 14); a locked day opens the store. Days further back are not offered.
- **Records:** the save gains `daily: { [date]: { moves, stars } }`, a best per date kept like a level's
  best (fewest moves, most star moss). Only the last 400 dates are kept. Reset progress clears it.
- **Streak:** the dates in a row, ending today, or yesterday when today's cavern is not lit yet, that have a
  record. Missing a day costs nothing earned: star moss and Glimmer stay, and the streak simply starts
  again. The best streak is the longest such run among the kept records. Archive solves count, so the Full
  Expedition can mend a missed day.
- **Reward:** the first time today's cavern is lit, on its own date, it gives 1 Glimmer
  [PLACEHOLDER - PLAYTEST]; the result panel says so ("+1 Glimmer"). Archive days and replays give none.
- **The map card:** the map's first card, above chapter 1, once three caverns are lit (section 34). It shows "Daily Glimmer", today's date
  ("Wed 18 Nov"), the cavern's name, the streak ("3-day streak, best 7", or "Light today's cavern to start a
  streak." followed by " Best 7." once there has been one), a row of the last 7 days (the 6 archive days, then today) and a **Play** button with today's
  star moss. A day in the row is a button: lit once that date has a record, ringed for today, with a lock
  on archive days without the Full Expedition. Each button's label names the date and its state.
- **Playing:** the level screen shows "Daily Glimmer" and the date in place of the level id ("Daily
  Glimmer, 18 Nov": no weekday, so it fits a small phone's top bar). The result
  panel has no Next level; Map, Replay and Back work as for any level. Hints cost as usual (section 14).
- **Not counted elsewhere:** daily caverns do not count toward the title screen's "caverns lit", a
  chapter's tally, the story (section 13) or which chapter a creature was met in.
- **Code:** the date rules live in `src/ui/daily.js` (no DOM, no clock: callers pass the date), tested in
  Node. The `__gd.setToday(date)` check hook stands in for the clock.

## 16. A save that survives a quick kill (decided 18 Nov 2026)

The WebView writes `localStorage` to disk a few seconds after a change, so an app killed right after a
save (swiped away, or stopped by the system) can come back without it. A Glimmer jar is consumed on Google
Play as soon as it is granted, so a lost save would lose the Glimmer for good.

- **Revision:** the save gains `rev`, a count of its writes. Every write adds 1; Reset progress keeps
  counting (it never goes back), so a reset is never mistaken for an older save.
- **Second copy:** in the Android app every write also goes to a file in the app's own storage
  (`SaveFilePlugin`, glue only), written atomically and on disk before the plugin answers. In a browser
  there is no second copy.
- **Starting:** the game loads `localStorage` at once, then reads the file. If the file's `rev` is higher
  and nothing has been saved since the start, the file's save replaces it (and is written back to
  `localStorage`). The store opens after that read.
- **Purchases:** a purchase is confirmed with the store (acknowledged or consumed, section 14) only after the
  write that granted it is on disk (the file write has answered, or failed).
- **Code:** `src/ui/store.js` keeps the revision, the choice between two saves (`newerSave`) and the promise
  of the last copy (`savedDurably`), with no Capacitor, tested in Node; `src/ui/native.js` provides the
  copy. The device check kills the app as soon as the game says the purchase is saved, and the purchase
  must be there after the restart.

## 17. Gloam encounters (decided 18 Nov 2026)

There is no combat. Each chapter ends with a Gloam encounter, the design doc's set piece: the Gloam's Hush
creeps toward Wren one tile a turn, and only light holds it back. Plant the lantern to hold a choke point,
run ahead in the dark, and get back to the light before the Hush gets there.

- **Level:** an encounter is the last level of its chapter (`'1-19'` to `'7-19'`, section 32) and has `gloam: true`.
  It must have at least one Hush tile (`parseLevel` throws otherwise). In an encounter every Hush tile creeps.
  Its `feature` lists `H`, and it uses the chapter's creature too.
- **Creep** (phase 7 of a turn, section 2): when the level is not solved, every **floor** tile (`.` terrain:
  not a root, gate, puddle, bridge or Glowbud) that is orthogonally next to a Hush tile, is **not lit in
  Light B**, and has **no creature and no planted lantern** on it becomes Hush, all at the same moment (a
  tile that became Hush this turn creeps on next turn). From then on it is Hush in every way (section 1):
  light never enters it, creatures cannot enter it, and Wren may cross it only with the lantern in hand.
- **Caught:** if Wren stands on a tile the Hush creeps onto, Wren is caught: the state has `caught: true`,
  and `step` returns `null` for every action, as after a solve. A carried lantern lights Wren's own tile,
  so it is Wren without the lantern, or Wren in a Gloamling's shadow, who can be caught. Standing on a root,
  a gate or a bridge, or on Hush with the lantern in hand, Wren cannot be caught.
- **State and key** (section 7): `creep`, `hush` and `caught`; crept Hush shows in `tiles`. The solver
  never expands a caught state.
- **Playing:** crept tiles darken in with `'creep'`, a low breath. A catch plays `'caught'`, the board
  dims for a moment, the status row says "The Hush caught you. Three steps back." and three moves are
  undone (all of them if fewer were made). A catch costs nothing else. After the second catch in a visit
  the Hint button pulses, as for the stuck nudge (section 12), until the next hint, undo or restart.
- **Rule card** (Gloam), shown instead of the Hush card in an encounter: by holding a Hush tile, and as a
  meet card on a player's first visit (tutorial `card: 'H'`):
  "The Gloam's Hush creeps onto every dark floor tile beside it, one step each turn. Light holds it back.
  If it reaches Wren, you step back three turns."
- **Map and story:** an encounter's node on the map is drawn darker, with a ring of Hush, and its label adds
  "Gloam encounter". The next chapter's first level opens once the encounter is solved, in the usual
  order. A chapter's story page unlocks when its last level, now the encounter, is solved, and **a page
  that has been seen stays unlocked**, so saves from before the encounters keep their pages.
- **Size:** every encounter keeps to the size limit (section 5), and its par is from 14 to 34.

## 18. Hints in three steps (decided 18 Nov 2026)

The design doc's three-tier hint: first the key piece, then the first move, then the whole way. A
player who only needs a nudge gets a nudge, and nobody is ever left stuck.

- **Asking:** Hint searches for a shortest solution from the position on the board (as before, within the
  size limit) and pays for it as section 14 says. That solution is the hint's **way**: the moves, and the
  positions it passes through (by `key`, section 7). However many of its steps are shown, it is one hint. A search that finds no way pays as before and says so as before.
- **Steps:** each press of Hint while Wren stands **on the way** (the position is one of the way's
  positions, not yet solved) is free and shows the next step, from that position:
  1. **The key piece**, ringed on the board, and the status row names it:
     - the level's featured creature: the first species in `feature` order that has a creature which
       does something (any engine event with its id) along the rest of the way; of that species, the
       creature that does something first. "Hint: think about the Fluffmoth." (the species' card name)
     - else, for `L` in `feature`: the tile where the lantern is next planted on the way. "Hint: think
       about where the lantern stands."
     - else, for `A`: the lantern's tile when it is next aimed. "Hint: think about which way the lantern
       shines."
     - else the first creature that does something on the way, as above; else the tile of the next
       planting; else the first Glowbud not in bloom: "Hint: think about the way to the Glowbud."
     `H` is passed over: the Hush is never the key piece.
  2. **The first move**, as hints have always shown it: an arrow from Wren, or the lantern or Wait
     button pulsing, and "Hint: step east." and so on.
  3. **The whole way**: the status row shows the moves still to make, the next one first (at most 10
     shown, then "…"), and how far along the way Wren is: "Move 3 of 16". The board shows the next
     move as in step 2. It follows the player: every move along the way moves it on, a move off the way
     hides it and says "Off the way. Undo to get back on it.", and an undo back onto the way brings it
     back. Hint again only shows it again.
  Steps 1 and 2 clear with the next move, as before; the next press goes on from the step reached.
- **Off the way**, Hint asks for a new hint (a new search, paid for), which starts again at step 1.
  A restart, or leaving the level, ends the hint: a restart is a fresh attempt with no hints used, so it
  must not keep a hint from before.
- **The Hint button's second line** reads "more" while the next press shows a further step for free
  ("Hint, next step free"), and "shown" once the whole way is up ("Hint, the way is shown"); otherwise
  the price, as section 14 says.
- `src/ui/hints.js` holds these rules (no DOM): `keyPiece(state, moves, feature)` and the `HintLadder`
  class, so they can be tested in Node.

## 19. Crystal walls (decided 18 Nov 2026)

The last puzzle element in the design doc: crystal walls let light through but block bodies. Wren can see
and light what lies beyond, and has to find another way round to get there.

- **Terrain** `*` (section 1): neither Wren nor any creature may enter it; light passes through it.
- **Light** (section 4): a crystal tile is transparent, like floor. Light that reaches it lights it and goes
  on: round light floods through it, a beam goes straight through it, and a glowing Emberwick lights it. A
  Gloamling's shadow still stops light there. A carried lantern reaches one step, so it lights the crystal
  next to Wren but nothing behind it; a planted lantern (two steps) or a beam shines through. Creatures
  beyond react to that light as to any other: a whelk behind crystal hides, a Stumpcap wakes and marches.
- **Not floor:** nothing can be planted on crystal, nothing stands on it at the start (`parseLevel` throws),
  and the Hush never creeps onto it.
- **Feature** `*` (section 6): necessary when the level with every crystal wall turned into a plain wall
  is unsolvable.
- **Rule card** (Crystal), by holding a crystal tile, and as a meet card (tutorial `card: '*'`, in a level
  with crystal walls): section 8.
- **Drawing:** pale blue glass blocks that join their neighbours like walls, with a glint that brightens
  while the tile is lit. The floor behind a crystal wall stays readable through the darkness like any tile.
- Crystal walls appear in the Night Garden (section 20).

## 20. The Night Garden (decided 18 Nov 2026)

Deep puzzles for after the story (design doc sections 3 and 6): longer caverns that mix the creatures of
every chapter, all of them built round crystal walls. Numbers marked [PLACEHOLDER - PLAYTEST] are starting
points. There are **30 deep puzzles** (decided 20 Nov 2026).

- **Levels:** `src/levels/night.js` exports `NIGHT`, levels in the section 6 format with ids `N-1`, `N-2`, …
  Like every level, each solves at exactly its par, needs its featured elements and keeps to the size limit
  (`npm run verify`). Every deep puzzle has `*` in its feature, its par is from 16 to 40, and `N-1` opens
  with the Crystal card (tutorial `card: '*'`). `N-1` to `N-10` bring crystal in with one creature at a time
  (and the Hush). From `N-11` to `N-30` they mix: each needs the crystal and at least two kinds of
  creature, its par is from 22 to 40, and they go from the shortest par to the longest. Each has a
  designer's `note` and a short `tip` that gives nothing away, and none is a near copy of another level (at
  least 6 tiles differ). They are found by `dev/levels-gen.js` and chosen by `dev/night-grow.mjs`.
- **Opening:** the Night Garden is part of the Full Expedition. Its first puzzle opens once level `7-19`, the
  end of the story, is lit and the chapters have earned at least 100 star moss [PLACEHOLDER - PLAYTEST]
  between them; after that the usual order holds (a puzzle opens when it or the one before it is lit). The
  reviewer code (section 14) skips the order and the star moss; the developer links work as for the
  chapters (section 14).
- **Map:** the last section, after chapter 7: "Deep puzzles" over "The Night Garden", in the garden's own
  night blue, its puzzles as nodes on a trail like a chapter's. Before it opens, the section says what it
  waits for: "Opens when the story is done and you have 100 star moss. You have 64." (or "…star moss. You
  have it." once there is enough). Once open, its tally reads "3 of 30 lit".
- **Playing:** the level screen and the result panel say "Night Garden 3" in place of "Level N-3". Results
  are saved and earn star moss like any level's; Next level goes on through the garden, and the last
  puzzle has none.
- **Not counted elsewhere:** deep puzzles do not count toward the title screen's caverns lit, the 100 star
  moss, the story (section 13) or which chapter a creature was met in.

## 21. Hold to preview a creature (decided 18 Nov 2026)

The design doc's answer to "creature behaviour feels random": holding a creature shows its rule card and
what it will do on the next turn.

- **Holding a creature** (the long press of section 8) opens its rule card with one more line: what that
  creature does on the next turn if Wren waits, worked out by the engine (`step(state, 'Z')`), in words, such
  as "If Wren waits, it flies west." Waiting is the one move that leaves Wren and the lantern where they are,
  so the line describes the creature, not a plan.
- **On the board**, while that card is open, a dotted arrow runs from the creature to the tile it will step
  onto. A creature that stays put gets no arrow.
- **The words** (always "If Wren waits, " and then):
  - a step: "it flies / creeps / marches / wanders / drifts / crawls north" (east, south, west) for the
    Fluffmoth, Shellwhelk, Stumpcap, Dozer newt, Gloamling and Mirrorbeetle; a glowing Emberwick "follows Wren
    north"
  - a moth that lands in a puddle: "it flies west and settles in the puddle as a bridge."
  - a blocked newt: "it is blocked and turns to face south."
  - a lit Stumpcap with something in its way: "it wakes but cannot step forward."
  - an Emberwick: "it warms up. One more lit turn and it catches." / "it catches and starts to glow." /
    "it cools off."
  - staying put: a lit whelk "it stays hidden in its shell."; a sleeping Stumpcap "it sleeps."; a dozing newt
    "it dozes."; a cold Emberwick in the dark "it stays cold."; a glowing Emberwick beside Wren "it stays
    beside Wren."; a basking beetle "it basks in the light."; a moth, whelk, Gloamling or beetle while the
    lantern is smothered "it waits while the lantern is smothered."; anything else "it stays where it is."
- Meet cards (tutorial `card` steps, a daily cavern's first creature) and cards for anything but a creature
  have no preview line, and neither does a card opened when the level is solved or Wren is caught.
- `src/ui/preview.js` holds this (no DOM): `previewOf(state, id)` -> null, or
  `{ id, type, x, y, to: { x, y } | null, text }`.

## 22. Comfort settings (decided 18 Nov 2026)

The design doc's accessibility list, beyond what the game already does (no timers, encounters rewind, every
state shown by shape, High contrast): bigger text, a plainer font, and motion the player chooses.

- **Where:** a sixth button in the map's settings bar, **Comfort** (icon: a large and a small A), opens the
  Comfort sheet. On a phone the six settings sit in two rows of three. The sheet closes with Done, Back
  (Escape) or a tap outside it, like the other sheets.
- **Text size:** 100%, 150% or 200% (three buttons; the chosen one is pressed). It scales the reading text:
  the status row (tips, tutorial lines, hints), rule cards and their preview line, story pages, the Field
  Journal, the result panel's lines, the store's offers, the Daily Glimmer streak and the map's notes.
  Button labels, titles and the board keep their size so every control stays where the thumb expects it.
  Nothing may scroll sideways at any size; a sheet that grows taller than the screen scrolls.
- **Readable font:** on or off. On, every serif and italic text turns into a plain sans-serif (Verdana,
  Tahoma, Segoe UI, Roboto, Arial), upright, with a little extra space between letters and words.
- **Motion:** As phone, Reduced or Full. As phone (the default) follows the phone's reduce-motion setting.
  Reduced is what that setting does today: no screen shake, no hops or pulses, the Hush and the title stand
  still, moves play quickly. Full plays every animation even when the phone asks for less.
- **Saved** with the other settings (section 7): `textSize` 1, 1.5 or 2 (default 1), `readable` (default
  false), `motion` 'system', 'reduced' or 'full' (default 'system'). Anything else in a save falls back to the
  default. Reset progress keeps them.
- `src/ui/comfort.js` holds the rules (no DOM): `TEXT_SIZES`, `MOTIONS`, `readComfort(settings)` (the
  three, validated) and `reducedMotion(motion, phoneReduces)`.

## 23. Hidden Journal critters (decided 19 Nov 2026)

The design doc's third star moss: every cavern hides one small critter in a dark nook. It peeks out while
its nook is lit; tap it and Wren sketches it into the Field Journal. It is a second layer of discovery (the
puzzles are tight, so lighting a nook alone would find most critters without looking) and never changes a
rule: the engine, the solver's solutions and every par stay as they are, and sketching is not a move.

- **Star moss** for a level is now: one for lighting the cavern, one for doing it at or under par, and one
  for **finding its critter**. Using a hint no longer costs star moss (hints already cost Glimmer or a
  wait, section 14). Moss already earned is kept: a record's star moss never goes down.
- **Placement:** a level's `critter: [x, y]` is a tile written `.` in its map (plain floor, nothing on it at
  the start) that is dark at the start and that some play can light (`lightRoute` finds a way). Every level
  in `CHAPTERS`, `NIGHT` and `DAILY` has one. `tools/place-critters.mjs` chooses it, the same way every time:
  first the tiles lit in some position along the solver's shortest solution before the last, so everyone who
  solves the level passes it; among those the tile with the most walls round it (a nook, counting `#` and the
  map's edge among its four neighbours), then the one lit in the most of those positions (more chances to
  spot it), then reading order. When no tile is lit along the way, the tile with the most walls, then the one
  lit soonest by any play (fewest actions in `lightRoute`), then reading order. Test caverns may have none;
  their third moss cannot be earned.
- **Finding:** while the critter shows (its tile is lit in the position on the board, by any light), a tap on
  its tile sketches it, ahead of walking there or tapping Wren; on a keyboard, `C` does the same. A tap while
  it is dark does what a tap always does. Sketching is not an action: no turn passes and nothing is undone.
  Undo and restart never take it back.
  - Chapter and Night Garden levels: found is saved at once, for good, in the save's `critters` (level
    ids). If the level is already lit, its record gains the moss at once (one for lighting, one if its best
    is at or under par, one for the critter). Finding it in an attempt that is not finished still counts.
  - Daily Glimmer caverns: found counts for the visit, and the moss when the cavern is lit on that visit.
    Daily critters are not kept in the Journal.
  - With tutorials on and no critter found yet in the save, the status row says "Something small peeks
    out of the dark. Tap it to sketch it." while a critter shows (not over a tutorial step's words).
  - The status row says "Wren sketched a Dewmite for the Journal." until the next move (not over a
    tutorial step's words), the board gives a small sparkle on the tile and `'spot'` plays: a soft
    two-note chirp.
- **On the board** a critter shows on its tile while the tile is lit, drawn small in a corner of the tile
  and under anything standing there, with a slow soft twinkle until it is sketched; in the dark it is not
  drawn at all. No faces (section 10).
- **Kinds:** one kind per chapter, in `src/ui/critters.js` (no DOM, tested in Node):

  | Where | Kind | Name |
  | --- | --- | --- |
  | Chapter 1, Mossmouth | `dewmite` | Dewmite |
  | Chapter 2, Whelk Grottos | `pebblecrab` | Pebble crab |
  | Chapter 3, Stumpwood | `sporeling` | Sporeling |
  | Chapter 4, Newt Flats | `skimmer` | Lake skimmer |
  | Chapter 5, Ember Hollow | `cinderfly` | Cinderfly |
  | Chapter 6, The Heartroot | `rootworm` | Rootworm |
  | Chapter 7, Beetle Vaults | `cogmite` | Cogmite |
  | The Night Garden | `glasswing` | Glasswing |

  A Daily Glimmer critter is the kind of the chapter that brings in the first species of its `feature`.
  Each kind has a `note` (Wren's sketch note, shown once one is found) and a `lore` line (shown once every
  critter of its chapter is found) that hints at the story. Both follow the story's text rules (section
  13): at most 160 characters, no gendered pronouns. `checkCritters()` lists what is wrong.
- **Result panel:** the third mark reads "Found the Dewmite" when earned, else "A critter hides in the
  dark" (or "No critter in this cavern" for a test cavern without one).
- **Field Journal:** a third tab, **Critters**: one entry per kind in the table's order. A kind with one or
  more found shows its picture, its name, "Found 5 of 12 in Mossmouth", its note, and its lore once all are
  found. A kind with none found shows a dark blot, "Not found yet" and "Hiding in the dark corners of
  Mossmouth." The heading counts "23 of 121 found".
- **Save:** the save gains `critters`, the ids of the levels whose critter is found (strings, no repeats).
  Reset progress clears it with the levels.

## 24. Lantern styles (decided 19 Nov 2026)

Wren's lantern can wear other colours, earned with star moss (design doc: "star moss unlocks lantern
skins"). Nothing is sold: no store product, no Play Console setup. Purely cosmetic: the light reaches exactly
the same tiles in every style.

- **Styles** live in `src/ui/lanterns.js` (no DOM, tested in Node), in this order:

  | id | Name | Star moss | Light |
  | --- | --- | --- | --- |
  | `tallow` | Tallow | 0 | lantern amber, as before |
  | `mossglow` | Mossglow | 30 | moss green |
  | `emberrose` | Ember rose | 60 | warm rose |
  | `moonglass` | Moonglass | 100 | pale moon blue |
  | `heartroot` | Heartroot | 150 | deep gold |
  | `gloamlight` | Gloamlight | 200 | soft violet |

  The counts are [PLACEHOLDER - PLAYTEST]. Each style also has its colours (glass, flame, halo and the light
  on lit tiles) and a short note of at most 100 characters that follows the story's text rules (section 13);
  `checkLanterns()` lists what is wrong.
- **Star moss** here is every star moss in the save's level records: the chapters and the Night Garden, not
  the Daily Glimmer. A style is **unlocked** while that count is at least its number. The reviewer code
  (section 14) never unlocks a style.
- **The choice** is saved as `settings.lantern`, a style id (anything else reads as `tallow`). The style
  **in use** is the chosen one while it is unlocked, else Tallow. Reset progress keeps the choice (it is a
  setting), but the star moss starts again, so Tallow is back until the moss is earned again.
- **What changes:** the lantern's glass, flame and halo, carried and planted, wherever it is drawn (the board,
  the title, story pictures, rule card pictures), and the colour of the lantern's warm light over lit tiles.
  **What never changes:** which tiles are lit, the darkness, Glowbuds, the beam's reach, an Emberwick's own
  glow, and the High contrast darkness.
- **The map:** a third button in the row with Field Journal and Store, **Lantern** (aria-label "Lantern
  styles", icon: a small lantern with rays). The Store and Lantern buttons are small, an icon over a short
  label, so the row fits a 360 px wide phone. It opens the **Lantern styles** sheet: "Wren's lantern" over "Lantern styles", the line "You
  have 64 star moss.", then one button per style with its picture, its name, its note and its state: "In
  use", "Use it", or, while locked, "Needs 100 star moss" (aria-disabled, with a lock). Tapping an unlocked
  style uses it at once (it plays `'plant'`) and the sheet stays open; a locked one plays `'blocked'` and
  nothing changes.
  Done, Escape, Back or a tap outside closes it.

## 25. Colour vision (decided 19 Nov 2026)

The design doc asks for a game that is colourblind-safe by design. Every state already shows by shape,
brightness or animation (section 10, the rule cards); colour only ever adds to that. Lit and dark tiles keep
about a 3 to 1 brightness contrast for every type of colour vision. Where colour does tell two things apart,
it must keep doing so for players with protanopia, deuteranopia or tritanopia:

- **The pairs:** the three gate channels, each against the others (A amber, B teal, C lilac), and the hint's
  way against a tutorial's pointer (amber against mint). Their colours live in `PALETTE` (`src/sprites.js`:
  `channels`, `hint`, `coach`), and `COLOUR_PAIRS` (`src/ui/vision.js`) names them.
- **The measure** (`src/ui/vision.js`, no DOM): each colour goes through the Machado, Oliveira and Fernandes
  (2009) simulation at full severity, in linear RGB, and two colours are compared by their distance in CIE
  Lab (delta E 1976). Every pair stays **at least 30 apart** for normal vision and for each of the three
  types. `checkColourPairs()` lists any pair that does not; a test runs it.
- Channel C was mushroom rose, which looked like teal with red-green colourblindness (11 apart) and like
  amber with blue-yellow (17 apart). It is now lilac, `#9877D9`. The marks on roots and gates (circle,
  triangle, square) still tell the channels apart without any colour.
- There are no colour presets: one palette that works for everyone needs no setting to find.

## 26. The Workshop: make caverns, share them by code (decided 19 Nov 2026)

The design doc's "level editor with share codes". Everything stays on the phone: a code holds the whole
cavern, so there is no server, no gallery and no typed text that anyone else ever sees (a cavern's name is
made from two fixed word lists), which keeps it clear of moderation.

- **Where:** a **Workshop** card on the map, after the Night Garden. It opens once Mossmouth's last cavern
  (1-19) is lit, or after the reviewer code (section 14); until then it says "Opens when Mossmouth is lit." It opens the Workshop
  screen: "Make your own caverns and share them with a code.", your caverns (at most 12, "3 of 12"), **New
  cavern** and **Play a code**. Each cavern row shows its picture (a square per tile, a dot per thing), its
  name, its size and its check: "Not checked", "Lights in 14 moves", "Can't be lit" or "Too big to check".
  With twelve, New cavern is refused: "Twelve caverns is the most. Delete one to make room." A tap on a row
  opens it in the editor.
- **The editor:** the cavern's size ("7 by 7") and name at the top with Back (to the list), then a status
  line, the cavern drawn in full light with a faint grid, the tools in a row that scrolls sideways, and the
  bar: **Undo**, **Size**, **Check**, **Play**, **Share**. Size opens a sheet with width and height steppers,
  the options met so far, and **Delete**, which asks "Delete for good?" before it deletes.
- **A cavern** (`src/ui/workshop.js`, no DOM): `{ seed, map, gloam, shutter, par, check }`. `seed` (0 to
  1023) is fixed when it is made and names it: `cavernName(seed)` is one of 32 first words and one of 32
  second words ("Mossy Hollow"). A new cavern is 7 wide and 7 tall: walls round the edge, floor inside,
  Wren at the left and a Glowbud at the right. Sizes go from 3 to 9 wide and 3 to 11 tall; growing adds a
  column on the right or a row at the bottom, made of wall, and shrinking takes the last one away (the
  change is refused when that line holds Wren, a Glowbud or the planted lantern: "Wren, a Glowbud or the
  lantern is in the last row. Move it first.", or "column").
- **Painting:** pick a tool ("Wall: tap or drag to paint."), then tap or drag over tiles. Terrain tools: Floor, Wall, Puddle, Glowbud,
  Hush, roots and gates (A, B, C), Crystal. Things: Wren (exactly one: placing it moves it), a planted
  lantern (at most one), and one tool per species. Things stand on floor only: painting a thing turns the
  tile under it into floor. Painting a Stumpcap, Dozer newt, Mirrorbeetle, root or gate onto one of its kind
  turns it instead (Stumpcap and newt: north, east, south, west; beetle: `/` then `\`; root and gate: A, B,
  C), on a tap; a drag passes over
  them. Wren and the lantern can't be painted over; Floor clears a creature. **Undo** takes back the last tap
  or drag, as far back as the editor was opened.
- **What you have met:** a tool shows once a lit chapter, Night Garden or daily level's map holds its
  character (Hush also counts `gloam` levels); the Gloam encounter option needs a lit `gloam` level and the
  shutter option a lit `shutter` level. Floor, Wall, Puddle, Glowbud, Wren and the planted lantern are
  always there. After the
  reviewer code (section 14) everything shows.
- **Check:** first the map's own problems, in plain words ("Put Wren in the cavern.", "Add a Glowbud.", "It
  starts lit already."); then the solver, up to 150,000 positions: "Lights in 14 moves. That is its par.",
  "Can't be lit: every way was tried." or "Too big to check: try fewer creatures or a smaller cavern." Any
  change clears the check (`par: null`, `check: null`).
- **Play** plays the cavern as it stands, like any cavern but recording nothing, earning no star moss or
  Glimmer and hiding no critter. Its kicker is "Your cavern" ("Your cavern lit" on the result). A cavern
  with a problem is refused with that problem in the status line. Back, or the result's button (which reads
  **Back** in place of Map), returns to the editor.
- **Share** needs a check that lit it ("Check it first: a code carries its par."). It shows the cavern's
  name and its code, with **Copy** ("Copied.", or "Press and hold the code to copy it." when the phone
  will not let the game copy), and the code's text can be selected.
- **Codes** (`src/ui/codes.js`, no DOM): `encodeCavern(cavern)` and `decodeCavern(code)`. Crockford base 32
  (digits and capitals without I, L, O, U), in groups of four joined by `-`; decoding ignores case, spaces
  and dashes, and reads `I` and `L` as `1`, `O` as `0`. The bits: a 10-bit checksum (CRC-10, polynomial
  `0x233`) of everything after it, the number of characters in the code (8), version (3, now 1), width minus
  3 (3), height minus 3 (4), gloam and shutter (1 each), seed (10), par (8), then the map row by row as runs:
  a 5-bit symbol (an index into `# . ~ G H a b c A B C * W M S ^ > v < n e s w K O / \ L`) and its length
  (`0` for one tile, else `1` and 4 bits for 2 to 17), then zero bits up to a whole character. A small
  cavern's code is about 30 characters. `decodeCavern` -> `{ ok: true, cavern }` or `{ ok: false, why }`:
  "That code is not complete." (fewer characters than it says), "That code has a typo in it." (a wrong
  checksum, a stray letter or extra characters) or "That code is from a newer Glimmerdeep."
- **Play a code:** a sheet with a text field and **Play**. A code that decodes is checked again with the
  solver; it plays only when its shortest way is exactly its par, else "That cavern can't be lit at its
  par." It plays as a "Shared cavern"; Back returns to the Workshop. Playing a code changes nothing in your
  caverns.
- **The save** keeps your caverns as `save.workshop` (a list; anything malformed is dropped). Reset progress
  keeps them.

## 27. Controls: arrows, a left hand, swipe length (decided 19 Nov 2026)

The design doc's control and accessibility lists ask for an optional on-screen pad, a left-handed mirror
and adjustable swipe sensitivity. They join the Comfort sheet (section 22), under Motion, as **Controls**.

- **Arrows:** Off or On. On, every level shows a row of four arrow buttons between the board and the thumb
  bar: west, north, south, east, in that order whichever hand. Each one is a move, exactly as a swipe that
  way (queued like a swipe while the board is still moving, refused the same way). Their labels say "Step
  west" and so on. Swipes, taps and keys still work. Off by default, so the board keeps its room.
- **Hand:** Right or Left. Left mirrors a level's top bar (Back on the right, the move counter on the left)
  and its thumb bar (Hint at the far left, Undo at the far right), so the buttons used most sit under the
  left thumb. The arrows keep their order. Right is the default and changes nothing.
- **Swipe:** Short, Normal or Long: how far a finger travels on the board before it counts as a step: 16, 24
  or 40 px (Normal is the old 24). A shorter swipe suits a light touch; a longer one keeps a shaky finger
  from stepping by accident. A tap may still wander 12 px. Once a drag has made its first step, the steps
  after it go as before (about a tile each).
- **The Comfort setting** on the map shows its text size as before; it shows as pressed whenever any
  comfort or control choice is not its default.
- **The sheet** has six choices now: the heading and Done stay put and the choices scroll between them on a
  short screen.
- **Saved** with the settings: `arrows` (default false), `hand` 'right' or 'left' (default 'right'),
  `swipe` 'short', 'normal' or 'long' (default 'normal'). Anything else falls back to the default. Reset
  progress keeps them.
- `src/ui/comfort.js` (no DOM) adds `HANDS`, `SWIPES`, `SWIPE_PX`, `CONTROL_DEFAULTS`, `readControls(settings)`
  and `swipeNeed(swipe)` (the pixels for a choice, 24 for anything unknown).

## 28. Board talk: the board in words (decided 19 Nov 2026)

The design doc asks for TalkBack support and "an optional spoken board description in levels ('Fluffmoth
two tiles north')". The board is a picture, so a player who cannot see it well needs it in words.

- **For screen readers, always:** the board's label is the whole board in words (below), kept up to date
  after every move, undo and restart, and a hidden live region gets each move's line, so TalkBack reads it as
  it happens. Nothing changes on screen.
- **Board talk** (Comfort sheet, after Swipe): Off or On, Off by default. On:
  - Each move's line is spoken aloud in the phone's text-to-speech voice. A new line cuts off the one before.
    Opening a level speaks its name and the whole board.
  - A **Describe** button (icon: a speech bubble) sits in the level's top bar, before the move counter. It
    opens a sheet, "The board", with the whole board in words, one sentence a line, and speaks it. Done,
    Back or a tap outside closes it and stops the voice.
  - Leave it off with TalkBack: TalkBack already reads the lines.
  - A phone with no text-to-speech voice still shows the sheet; the lines still go to the live region.
- **Words** (`src/ui/talk.js`, no DOM). Places are counted from Wren in tiles, the north/south part first:
  "two tiles north", "one tile east", "three tiles south and one west", "here" (Wren's own tile). Numbers
  one to ten are words. Lists go nearest first (fewest steps), then in reading order. Sides are listed
  north, east, south, west, joined when alike: "Wall to the north and west, open to the east, a puddle to
  the south.", or "Open all round." A side says what is there: a creature ("a Fluffmoth", "an Emberwick"), "the lantern", "wall",
  "open" (floor or a bridge), "a puddle", "a bud" (any Glowbud), "the Hush", "crystal", "root A", "gate A,
  open" or "gate A, shut" (out of bounds is wall).
- **The whole board** (`describeBoard(state, { par })` -> a list of sentences):
  1. "Move 3, par 5." ("Move 3." without a par.)
  2. The lantern: "Wren carries the lantern.", "Wren carries the lantern in the Hush." and "It is smothered.",
     "The lantern stands here." or "The lantern stands two tiles west."; then "It shines a beam north." when
     aimed, and "Its light is out." when its own tile is dark for any other reason (a Gloamling).
  3. The sides of Wren's tile.
  4. The buds: "One bud to light: three tiles east." or "Two buds to light: one tile north; two tiles
     south and four east.", then "One in bloom." when some are; "Every bud is in bloom." when all are.
  5. Each creature, nearest first: name, place, then its state: Fluffmoth "in the light" or "in the dark";
     Shellwhelk "hiding in its shell" (lit) or "in the dark"; Stumpcap "facing east, awake" (lit) or
     "facing east, asleep"; Dozer newt "facing south, dozing" (lit) or "facing south, wandering"; Emberwick
     "cold", "warm" or "glowing"; Gloamling nothing more; Mirrorbeetle "mirror leaning right" (`/`) or
     "mirror leaning left" (`\`), then "in the light" or "in the dark". "Stumpcap, one tile east, facing
     south, asleep."
  6. Each puddle (not yet a bridge): "A puddle: two tiles east." or "Puddles: ...; ...". Then each bridge a
     moth made: "A bridge: two tiles east." or "Bridges: ...; ...".
  7. Each channel A, B, C that has gates: "Gate A, shut: four tiles east." ("open"), then its roots: "Root
     A: two tiles south." (several places joined by "; ").
  8. In a Gloam encounter (section 17): "The Hush is closest three tiles south."
- **A move's line** (`describeTurn(next)`, from its events, places from Wren's new tile): what Wren did
  ("Wren steps east.", "Wren plants the lantern.", "Wren picks up the lantern.", "Wren aims the lantern
  east.", "Wren opens the lantern's shutter.", "Wren waits."), then what the creatures did, in event order
  (a creature's moves: "Fluffmoth flies, now one tile north." with the verbs flies, creeps, marches,
  wanders, follows, drifts, crawls; a moth that settles: "Fluffmoth lands in the puddle two tiles east and
  makes a bridge."; "Stumpcap is blocked."; "Shellwhelk hides in its shell." and "Shellwhelk comes out.";
  "Stumpcap wakes." and "Stumpcap falls asleep."; "Dozer newt dozes off." and "Dozer newt wakes."; "Dozer
  newt turns to face south."; "Emberwick warms.", "Emberwick cools." and "Emberwick catches and glows.";
  "Mirrorbeetle catches the light."), then "Gate A opens." or "Gate A shuts.", "A bud blooms." (once per
  bud), "The Hush creeps closer." and "The Hush catches Wren."; then, unless solved or caught, the buds
  left ("Two buds to go.", when a bud bloomed this move) and the sides of Wren's new tile. When solved:
  "Every bud is in bloom."
- **A refused move** (`describeRefusal(state, action)`) says why and spends nothing: "Can't go north:
  wall." (a puddle, a bud, crystal, "the Hush without the lantern", "gate A is shut", "a Fluffmoth is
  there"); a refused lantern: "Can't plant the lantern here." when Wren carries it, else "The lantern is two
  tiles west."
- A tapped tile Wren can't walk to says "Wren can't get there." Turning Board talk on says "Board talk is on."
  (so the voice can be heard at once); turning it off, closing the sheet or leaving the level stops the voice.
- **Undo** says "Back one move." and **Restart** "Back to the start.", each with the sides of Wren's tile
  (`describeBack(state, 'undo' | 'restart')`).
- **Saved** with the settings: `talk` (default false); anything else falls back to false. Reset progress
  keeps it. `src/ui/comfort.js` adds `readTalk(settings)`.
- **The voice** is the one call in `src/ui/native.js`, `speak(text)` (an empty text stops it): the app's
  `Speech` plugin (Android TextToSpeech, the phone's language, else English) and the browser's
  speechSynthesis elsewhere; with neither it does nothing.

## 29. One cavern at a time (decided 19 Nov 2026, changed 7 and 28 Dec 2026)

The design doc asked for a branching map: "from chapter 2 the map branches, so a stuck player always has two
or three other caverns open." From 19 Nov 2026 each chapter from 2 opened the three caverns after a lit one.
On 7 Dec 2026 that changed: **every cavern waits for the one right before it**, so a chapter is played in
order. From 28 Dec 2026 the Full Expedition opens **the first cavern of every chapter**. The map keeps its one trail per chapter.

- **Every chapter** keeps one order: a cavern opens when it is lit or when the cavern before it in its
  chapter is lit.
- **A chapter's first cavern** opens when it is lit or the last cavern of the chapter before (its Gloam
  encounter) is lit (an empty chapter is skipped), so the story page and the new creature's tutorial always
  come first. The very first cavern is always open. With the Full Expedition every chapter's first cavern is
  open at once; its tutorial introduces the chapter's creature. The Night Garden keeps its own order.
- **A save from before** keeps everything it lit: a cavern it skipped while caverns opened three ahead is
  open because the one before it is lit, and the marker waits there.
- **The map** shows the open caverns without a lock; its marker stays on the first open cavern not yet lit.
  A locked cavern's label says "Solve the level before it first.".
- **The stuck nudge** (section 12) still counts the other caverns that are open and not lit. That happens
  with the Full Expedition (the other chapters' first caverns), when a lit cavern is played again, or when an
  old save skipped one; otherwise it is the plain nudge.
- The Night Garden's own order (section 20), the reviewer code and `?unlock=1` are
  unchanged.
- `src/ui/paths.js` (no DOM): `levelOpen(def, chapters, records, owned)` (the order; `owned` is the Full Expedition),
  `lockedWhy(def, chapters)` (the label's sentence) and `othersOpen(def, levels, isOpen, records)` (how many
  caverns other than `def` are open and not lit, for the stuck nudge).
- **What's new** (section 30) gains "One cavern at a time" and loses "More ways forward", which told of
  the three ahead.

## 30. What's new: short notes after an update (decided 20 Nov 2026)

The design doc's community list: "short patch notes in game". A player who comes back after an update learns
what changed without leaving the game, and a new player is not shown notes about things they never had.

- **The notes** (`src/ui/news.js`, no DOM): `NEWS`, newest first, each `{ id, title, text }`: a title of a few
  words and one or two short sentences, in the game's voice, with no gendered pronouns. A new note goes at the
  top with a new id; old notes are never edited into new ones. A note whose rule has since changed is taken
  out (7 Dec 2026: `open-ahead`, section 29).
- **Seen notes** are saved as `save.news`, a list of ids. A **new save starts with every note seen**, so a
  new player sees none. A save from before this section has none seen. Anything that is not a list of
  strings reads as none seen. Reset progress keeps it.
- **When:** Play, after any story pages that are due (section 13), shows the map and then, when some notes
  are not seen, the **What's new** sheet with the newest of them, at most three. Done, Back or a tap
  outside closes it and marks **every** note seen. Coming back to the map from a level never shows it.
- **Any time:** a quiet **What's new** button on the title screen, under Play, opens the same sheet with the
  newest six notes, seen or not (closing it also marks every note seen).
- **The sheet:** kicker "Glimmerdeep", heading "What's new", each note's title in bold and its text under
  it; the heading and Done stay put and the notes scroll between them on a short screen.
- `newsDue(seen)` -> the notes not in `seen`, newest first, at most three. `readNews(value)` -> the saved
  list, or `[]`. `NEWS_IDS` -> every note's id (what a new save starts with).

## 31. Bramble, Wren's moth (decided 20 Nov 2026)

The design doc's companion: "Bramble, a Fluffmoth who imprints on Wren's lantern in level 1. Bramble flutters
around the lantern, reacts to good and bad moves, and acts as the in-game hint giver." The prologue already
names Bramble; now Bramble is on the board.

- **Not a piece.** Bramble is drawn by the board and nothing else: not in the engine's state, never blocks,
  lights or weighs anything, is never named by Board talk (section 28) or a hold (section 21), and a tap or a
  hold on Bramble acts on the tile underneath. Bramble has no face, like every character (section 10).
- **When:** in every cavern (chapters, Daily Glimmer, Night Garden, the Workshop) once 1-1 is lit. 1-1 itself
  has no Bramble, so the first lesson has only one moth in it. **Comfort** has a **Bramble** choice after
  Board talk: **Flies along** (the default) or **Stays home**, saved as `bramble` (true or false; anything else
  is true). Reset progress keeps it.
- **Looks:** a Fluffmoth drawn at 0.7 of a tile, drawn over the darkness with a soft glow of its own, so it is
  always seen and always smaller than any moth on the board.
- **Where it flies:** beside the light: above and to the right of the lantern, whether Wren carries it or it
  is planted. It drifts in a small figure of eight round that spot and follows when the spot moves, without
  overshooting. Its flight stays within half a tile of the spot. While the lantern is smothered (the Hush, a
  Gloamling's shadow) Bramble hides in Wren's hood and is not drawn, and comes out when the light does.
- **Reactions**, from a played turn (`reactionTo(prev, next)`):
  - **Cheer** when the cavern is lit: a loop round the lantern while the light spreads.
  - **Hide** when the Hush reaches Wren (section 17): into the hood until the moves go back.
  - **Happy** when the turn made a bridge, opened a gate, bloomed a bud or caught an Emberwick: a quick hop.
  - Otherwise nothing. A refused move (bumping a wall) makes Bramble **shiver** side to side.
- **The hint giver:** while a hint shows (section 18), Bramble flies to it: to the key creature or tile (step
  one), to the tile Wren should step to (step two, and each step of the whole way), or stays by Wren for "wait"
  and the lantern. It flies back when the hint goes.
- **Motion:** with motion reduced (section 22) Bramble perches beside the lantern without drifting, moves to a
  new spot at once, and does no loop, hop or shiver; it still hides.
- `src/ui/bramble.js` holds the rules (no DOM): `BRAMBLE_SIZE`, `brambleShown(levels, settings)`,
  `readBramble(settings)`, `reactionTo(prev, next)` -> 'cheer' | 'hide' | 'happy' | null,
  `spotOf(lantern, hint, wren)` -> where Bramble goes, in tiles, `hover(t, still)` -> the drift round it,
  `follow(pos, target, dt, still)` -> one frame's flight, and `pose(kind, p, still)` -> a reaction's offset and
  size at p (0 to 1), back to none at the end.

## 32. Longer chapters (decided 21 Nov 2026)

The design doc plans 20 to 24 caverns a chapter, about 130 in all; the chapters had 11 each. Each chapter now
has **19 caverns**, 133 in all: its first ten as before, **eight new caverns** (`x-11` to `x-18`), then its Gloam
encounter, which moves from `x-11` to `x-19`.

- **The new caverns** are the design doc's twist and master stretch, before the encounter's set piece. Each
  one, like every level, solves at exactly its par, needs its featured elements and keeps to the size limit.
  Its `feature` holds the chapter's creature, and it uses only what the player has met by then: creatures of
  this chapter or an earlier one, never crystal (section 19) or a creeping Hush, Hush pools only from chapter
  5, roots and gates only from chapter 2, and the shutter only in chapter 7. Its par is from 16 to 36, it has a
  name of its own, a designer's `note` and a hidden critter, no tutorial, and it is no near copy of another
  level (at least 6 tiles differ). They rise in difficulty with a breather after each harder cavern: four
  have a par under 19 + the chapter's number and four at or over it, and the eight are sorted by par and
  taken shortest, fifth, second, sixth, third, seventh, fourth, eighth.
- **Found and chosen** by `dev/levels-gen.js` (the chapter specs in `dev/gen-specs/ch*.json`) and
  `dev/chapter-grow.mjs`, which writes them into `src/levels/chN.js` and renumbers the encounter.
- **Old saves:** the save gains `layout`, 2 for the chapters of 19. A save without it is from the chapters
  of 11: on loading, each chapter's `x-11` record and found critter move to `x-19`, so a lit encounter stays
  lit, the next chapter and the story pages stay open, and the new caverns wait, open, after `x-10`. A new
  save starts at 2. Reset progress keeps 2.
- **Opening** follows section 29 unchanged: in chapter 1 one at a time, from chapter 2 any of the three
  before. The Workshop opens with Mossmouth's last cavern, now 1-19, and the Night Garden with 7-19.

## 33. Ready for a closed test: About and tester notes (decided 23 Nov 2026)

The design doc wants each level's solve rate, hint use and undo count from the first closed test. The game
has no server and collects nothing, so the numbers stay on the phone until a tester copies them into their
feedback.

- **About:** under Play, beside What's new, an **About** button (aria-label "About Glimmerdeep") opens the
  About sheet: the kicker "Glimmerdeep", the title "About", the version, the privacy line, the tester
  notes and **Done**. The version reads "Version 1.0, build 12" in the app (from the app shell) and "Web
  build" in a browser. The privacy line: "Glimmerdeep collects nothing. Your progress
  stays on this phone, and purchases and updates go through Google Play."
- **Tester notes:** for each chapter, Night Garden and Daily Glimmer cavern played (not the Workshop's or a
  shared one), the game counts on the phone: **visits** (times it was opened), **solves** (times it was
  lit), **undos**, **restarts**, **hints** (each press of Hint that shows a hint) and **seconds** on its
  screen (while it shows and the app is in front, at most 30 minutes a visit).
- **Saved** as `save.notes: { [level id]: { visits, solves, undos, restarts, hints, seconds } }`, whole
  numbers from 0; anything else is dropped, and an old save has none. They are written with the save when
  a cavern is lit, and when the player leaves a cavern or the app goes to the background with new counts.
  Reset progress clears them.
- **The sheet**, under the heading "Tester notes", says "3 caverns played." (or "None yet. Play a cavern
  first.") and "Copy them into your feedback. Nothing is sent." Its **Copy tester notes** button (a row of
  its own, above Done) copies the report
  and says "Copied." or, when copying fails, "Press and hold the notes to copy them." and shows the report
  in a box. With no notes the button is disabled.
- **The report** is plain text: `Glimmerdeep tester notes`, `Version 1.0, build 12` (or `Web build`), the
  date (`2026-11-23`), then one line per cavern played, in map order (the chapters, the Night Garden, the
  Daily Glimmer), such as
  `1-4 Two Pools: 3 visits, lit 2 times, best 17 (par 15), 12 undos, 2 restarts, 1 hint, 6 min`.
  "best" appears when the save has a best for that id; minutes are rounded, and under a minute reads
  "under 1 min".
- `src/ui/notes.js` (no DOM): `NOTE_KINDS`, `readNotes(value)`, `noteAdd(notes, id, kind, n)` and
  `notesReport(notes, records, levels, { version, date })`; `src/ui/native.js` adds `appVersion()`, a
  Promise of `{ version, build }`, or null in a browser.
- **The store kit** (`store/`), for the Play listing: `listing/en-US/title.txt` (at most 30 characters),
  `short_description.txt` (at most 80) and `full_description.txt` (at most 4000). The full description's
  numbers match the game (caverns, chapters, Night Garden puzzles, Daily Glimmer caverns), it says plainly
  what is free and what is paid, and it carries the privacy line word for word. `privacy-policy.md` opens
  with the privacy line, and names Google Play as where purchases go. The images: the 512 by 512 icon
  (`icon-512.png`, from `tools/make-icons.cjs`), a 1024 by 500 feature graphic and four to eight phone
  screenshots of 1080 by 1920 in `listing/en-US/images/`, all JPEG (Play takes no transparency in them),
  drawn from the game itself by `node tools/store-art.cjs`. `docs/RELEASE.md` walks through the release.

## 34. What to do next: the first launch, Continue and the settings (decided 29 Dec 2026)

A player should never have to look for the next thing to do.

- **The first launch** (nothing lit, no daily record): the prologue's button says **Light the lantern** and
  opens 1-1, not the map. Back from 1-1 goes to the map. Once anything is lit, or the prologue has been read,
  Play opens the map as before.
- **Continue:** a wide button at the foot of the map, above Field Journal. It opens the first open cavern not
  lit, in map order, the Night Garden last. Its first line is "Continue" ("Start" with nothing lit), its second
  the cavern: "Level 1-4, Two Pools". With no open cavern left and a chapter still to unlock, it says "Follow
  the story", "Next: Whelk Grottos", and opens the store for that chapter (section 14). With neither, it is
  not there.
- **The map's place:** from the title the map opens at the top. Back from a cavern it opens with the next
  cavern in the middle (or the next chapter's Unlock button). A purchase redraws it where it is.
- **The Daily Glimmer's card** joins the map once **3 caverns** are lit [PLACEHOLDER - PLAYTEST], since it needs
  the rules they teach. A daily record or the Full Expedition always shows it. Its Play button is plain, so
  Continue is the one amber button at the map's foot.
- **Settings:** Sound, Contrast, Tutorials, Comfort and Reset are folded behind a **Settings** button at the
  very foot of the map (`aria-expanded`). They stay as they were left until the app closes.
- `src/ui/next.js` (no DOM): `nextUp({ chapters, records, isOpen, isPaid })`, `firstLaunch(save)`,
  `dailyShown(save)` and `DAILY_AFTER`.
- **What's new** gains "Continue from the map".
- **The Play listing** (section 33): each screenshot carries one short caption above the game, under 20 percent
  of the image as Google asks, with none of the words Play refuses.

## 35. Required updates (decided 2 Jan 2027)

A player on an old version has to update before playing on. No version that left the stores before this section
can be made to; every later one can.

- **When:** each time the app comes to the front, it asks its store for a newer version, at most once an hour,
  so nobody loses their place by coming back from a purchase. While an update is needed it asks every time, and
  the game opens again if the newer version is withdrawn.
- **Who is let in:** anyone the store gives no clear answer about, such as a player who is offline, since they
  could not update. The game still plays without a connection. A debug build never asks.
- **Android:** once Google Play has a newer version for the phone, Google Play's own full-screen update opens by
  itself, and again when one was left half-way. Behind it is the **update screen**, in the phone's own views
  over the game: "Update to keep playing", "There is a newer Glimmerdeep, and this version has stopped working.
  The update is free, and your progress and purchases stay as they are." and **Update now**, which opens Google
  Play's update, or the game's page there when that can't open. Back leaves the app.
- **iPhone and iPad:** the app asks the App Store for the newest version by the app's id. It needs the update
  when that version is newer, has been out for 24 hours (a release takes up to a day to reach every country) and
  runs on the device's iOS. The same screen then takes the game's place, and **Update now** opens the game's
  page in the App Store.
- **What leaves the phone:** on Android, Google's update library gives Google Play the device's details and the
  app's version. On iPhone, Apple gets the app's id and, as from any request, the IP address. Code Enzyme gets
  nothing. So the privacy line (section 33) says "collects nothing" and that updates go through the store, and
  no longer "sends nothing"; the privacy policies say the rest.
- The rules are in `RequiredUpdate.java` (`android/app`) and `RequiredUpdate.swift` (`ios/GlimmerKit`), with a
  stand-in for the store in their tests. The web game has none of this.
