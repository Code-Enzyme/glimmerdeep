import Foundation
import GlimmerCore

/// The board: what is where, frame by frame, worked out from the game's state plus whatever is animating. There are no
/// game rules in here and no drawing either: the game hands over states, `frame` answers with a list of pictures and
/// lines in the order they go down, and a view shows them. The twin of BoardView in src/ui/board.js.
///
/// Times are in milliseconds on `clock`. Places are in points from the view's top left.
public final class Stage {
  // MARK: What the game sets

  /// A sound that belongs to something the player is seeing.
  public var onCue: ((Sound) -> Void)?
  /// The turn has come to rest; the next one may begin.
  public var onSettled: (() -> Void)?
  /// The light of a solved cavern has filled it.
  public var onCelebrated: (() -> Void)?

  public private(set) var state: GameState?
  public var accent = "#5FBFA8"
  public var facing = Direction.south
  public var highContrast = false
  /// Motion reduced: things still move from tile to tile, but nothing bobs, shakes or drifts.
  public var reduced = false
  public var lantern: LanternStyle = GameContent.shared.lanterns[0] {
    didSet { cast.lantern = lantern.id }
  }

  public enum Hint: Equatable, Sendable {
    /// An arrow from Wren.
    case step(Direction)
    /// A ring round Wren.
    case wren
    /// A ring round a tile.
    case tile(Tile)
  }
  public var hint: Hint?
  /// Tiles still ahead on a tap-to-walk. The last one is the target.
  public var path: [Tile] = []

  /// A finger resting on something that has a rule card.
  public struct Press: Equatable, Sendable {
    public var tile: Tile
    public var since: Double
    /// How long until the card opens.
    public var wait: Double
    public init(tile: Tile, since: Double, wait: Double) {
      self.tile = tile
      self.since = since
      self.wait = wait
    }
  }
  public var press: Press?

  /// A held creature and the tile it goes to next, while its card is open.
  public struct Ahead: Equatable, Sendable {
    public var from: Tile
    public var to: Tile?
    public init(from: Tile, to: Tile?) {
      self.from = from
      self.to = to
    }
  }
  public var ahead: Ahead?

  public enum Gesture: Equatable, Sendable {
    case swipe(Direction), tap, hold

    /// As the tutorials write them: "swipe-N", "tap", "hold".
    public init?(_ text: String?) {
      switch text {
      case "tap": self = .tap
      case "hold": self = .hold
      case let text? where text.hasPrefix("swipe-"):
        guard let direction = Direction(rawValue: String(text.dropFirst(6))) else { return nil }
        self = .swipe(direction)
      default: return nil
      }
    }
  }
  /// A tutorial's pointer.
  public struct Coach: Equatable, Sendable {
    public var target: Tutorial.Target
    public var gesture: Gesture?
    public init(target: Tutorial.Target, gesture: Gesture?) {
      self.target = target
      self.gesture = gesture
    }
  }
  public var coach: Coach?

  /// The cavern's hidden Journal critter.
  public struct HiddenCritter: Equatable, Sendable {
    public var tile: Tile
    public var kind: String
    public var found: Bool
    public init(tile: Tile, kind: String, found: Bool) {
      self.tile = tile
      self.kind = kind
      self.found = found
    }
  }
  public var critter: HiddenCritter?

  public struct Layout: Equatable, Sendable {
    public var tile: Double
    public var x, y: Double
    public var columns, rows: Int
  }
  public private(set) var layout: Layout?

  // MARK: What it keeps

  private var cast: Cast
  private let clock: () -> Double
  private var width = 0.0
  private var height = 0.0
  private var ground: [Ground] = []
  private var anim: Animation?
  private var celebration: Celebration?
  private var effects: [Effect] = []
  private var shake: (direction: Direction?, since: Double)?
  private var flier = Flier()
  private var things: [Thing] = []
  private var darkness: Darkness?
  private var shownLight: Darkness.Light?
  private var lastBeam: [Tile]?
  private var beam: (turn: GameState.Key, path: [Tile]?)?

  /// A tile, and everything about it that never changes during a level (unless the Hush creeps).
  private struct Ground {
    var tile: Tile
    var kind: Cast.TileKind
    var look: Cast.TileLook
  }

  private struct Glide {
    var from, to: Tile
    func at(_ p: Double) -> Point2 {
      Point2(x: lerp(Double(from.x), Double(to.x), p), y: lerp(Double(from.y), Double(to.y), p))
    }
  }

  private struct Cue {
    var at: Double
    var sound: Sound?
    var effect: Effect?
  }

  private struct Animation {
    var start: Double
    var speed: Double
    var before: GameState
    /// Undo and restart: everything glides to where it was. Quiet, quick, and no creature lag.
    var isTween: Bool
    var slide, lag: Double
    var wren: Glide?
    var moves: [String: Glide] = [:]
    var bumps: [String: Direction] = [:]
    /// A newt's facing before it turned.
    var turns: [String: Direction] = [:]
    /// Moths that settle this turn.
    var settling: [Glide] = []
    var bridgeAt = Double.infinity
    /// The light's reach while the lantern is being planted, picked up or aimed.
    var reach: (from: Double, to: Double)?
    var beam: (from: Double, to: Double)?
    var budAt: [Tile: Double] = [:]
    /// Tiles the Hush crept onto: they darken in from `creepAt`.
    var crept: Set<Tile> = []
    var creepAt = 0.0
    var cues: [Cue] = []
    var nextCue = 0
    var litAt = 0.0
    var settleAt = 0.0
    var endAt = 0.0
    var doneAt = 0.0
    var isSettled = false
  }

  private struct Celebration {
    var start, length: Double
    var lit: [Bool]
    var hush: [Bool]
    var center: Tile
    var reach: Double
    var shown = -1
    var told = false
  }

  private struct Effect {
    enum Kind { case ring, wait, ripple, bloom, caught, sketch, cross }
    var kind: Kind
    var tile: Tile
    var grows = false
    var start = 0.0

    var length: Double {
      switch kind {
      case .bloom: 620
      case .cross: 420
      case .caught: 900
      case .sketch: 700
      default: 380
      }
    }
  }

  /// Something standing on the board this frame.
  private struct Thing {
    enum Who { case lantern, creature(Species, id: String?), wren }
    var who: Who
    /// Within a row: a lantern goes under creatures, creatures under Wren, a shared lantern over them all.
    var layer: Int
    var at: Point2
    var look = Cast.Look()
    var alpha = 1.0
    var drop = 0.0
    var tile: Tile { Tile(Int(at.x.jsRounded), Int(at.y.jsRounded)) }
  }

  /// Bramble, Wren's moth (SPEC section 31): drawn here and nowhere else, never a piece.
  private struct Flier {
    var isOn = false
    var at: Point2?
    var last = 0.0
    var reaction: (kind: Bramble.Pose, start: Double)?
    var isHidden = false
  }

  private static let creepFade = 320.0
  /// How far the darkness lets an aimed lantern's glow reach, in tiles.
  private static let beamReach = 4.6

  public init(book: ArtBook = .shared, clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime * 1000 }) {
    cast = Cast(book: book)
    self.clock = clock
  }

  // MARK: Level and size

  public func setLevel(_ state: GameState, accent: String, facing: Direction = .south, critter: HiddenCritter? = nil) {
    self.state = state
    self.accent = accent
    self.facing = facing
    self.critter = critter
    anim = nil
    celebration = nil
    effects = []
    shake = nil
    clearMarks()
    lastBeam = nil
    beam = nil
    restBramble()
    layGround(state)
    arrange()
  }

  /// Takes away the hint, the walk's dots, the press ring, the held creature's next step and the tutorial's pointer.
  public func clearMarks() {
    hint = nil
    path = []
    press = nil
    ahead = nil
    coach = nil
  }

  private func layGround(_ state: GameState) {
    let kinds = state.allTiles.map { Cast.TileKind(state.terrain(at: $0)) }
    func kind(_ t: Tile) -> Cast.TileKind {
      t.x < 0 || t.y < 0 || t.x >= state.width || t.y >= state.height ? .wall : kinds[t.y * state.width + t.x]
    }
    ground = zip(state.allTiles, kinds).map { tile, own in
      var look = Cast.TileLook(variant: Cast.variant(at: tile), accent: accent)
      if own.joins {
        for (bit, direction) in Direction.allCases.enumerated() where kind(tile.stepped(direction)) == own { look.sides |= 1 << bit }
      }
      return Ground(tile: tile, kind: own, look: look)
    }
  }

  public func resize(width: Double, height: Double) {
    self.width = width
    self.height = height
    arrange()
  }

  /// The largest whole-point tile that fits the grid with a margin, centred. Tiles stop growing at 96 points, or on a big
  /// screen when six of them would fill its shorter side.
  private func arrange() {
    guard let state, width > 1, height > 1 else {
      layout = nil
      return
    }
    let short = min(width, height)
    let margin = min(max((short * 0.025).jsRounded, 8), 20)
    let fits = min((width - margin * 2) / Double(state.width), (height - margin * 2) / Double(state.height)).rounded(.down)
    let tile = min(max(fits, 12), max(96, (short / 6).rounded(.down)))
    layout = Layout(
      tile: tile, x: ((width - tile * Double(state.width)) / 2).jsRounded, y: ((height - tile * Double(state.height)) / 2).jsRounded,
      columns: state.width, rows: state.height)
  }

  /// The tile under a point, or nil outside the grid.
  public func tile(atX x: Double, y: Double) -> Tile? {
    guard let layout else { return nil }
    let tile = Tile(Int(((x - layout.x) / layout.tile).rounded(.down)), Int(((y - layout.y) / layout.tile).rounded(.down)))
    return tile.x >= 0 && tile.y >= 0 && tile.x < layout.columns && tile.y < layout.rows ? tile : nil
  }

  // MARK: Turns

  /// A turn is still playing out.
  public var isBusy: Bool { anim.map { !$0.isSettled } ?? false }

  /// Something is moving, so the board needs its full frame rate.
  public var isLively: Bool { anim != nil || celebration != nil || !effects.isEmpty || shake != nil || press != nil }

  /// Shows `next` by playing its events from `before`.
  public func play(from before: GameState, to next: GameState, facing: Direction? = nil, speed: Double = 1) {
    begin(before, next, next.events, facing: facing, speed: speed, tween: false)
  }

  /// Undo and restart: glides to `next`.
  public func glide(from before: GameState, to next: GameState, facing: Direction? = nil, speed: Double = 1) {
    var events: [Event] = []
    if before.wren != next.wren { events.append(.wrenMoved(from: before.wren, to: next.wren)) }
    for creature in next.creatures {
      if let was = before.creature(id: creature.id), was.tile != creature.tile {
        events.append(.moved(creature.id, from: was.tile, to: creature.tile))
      }
    }
    begin(before, next, events, facing: facing, speed: speed, tween: true)
  }

  private func begin(_ before: GameState, _ next: GameState, _ events: [Event], facing: Direction?, speed: Double, tween: Bool) {
    let now = clock()
    dropAnimation(now)
    shake = nil
    state = next
    if zip(ground, next.allTiles).contains(where: { ground, tile in
      ground.kind != .puddle && ground.kind != Cast.TileKind(next.terrain(at: tile))
    }) { layGround(next) }
    if let facing { self.facing = facing }

    let slide = tween ? min(slideTime, 100) : slideTime
    let lag = tween || reduced ? 0 : 40.0
    var a = Animation(start: now, speed: speed, before: before, isTween: tween, slide: slide, lag: lag)
    if tween {
      flier.isHidden = false
      flier.reaction = nil
    }
    var heard: Set<Sound> = []
    func once(_ at: Double, _ sound: Sound?) {
      if let sound, heard.insert(sound).inserted { a.cues.append(Cue(at: at, sound: sound)) }
    }
    func cue(_ at: Double, _ sound: Sound?, _ kind: Effect.Kind, _ tile: Tile, grows: Bool = false) {
      a.cues.append(Cue(at: at, sound: sound, effect: Effect(kind: kind, tile: tile, grows: grows)))
    }

    for event in events {
      switch event {
      case .wrenMoved(let from, let to):
        a.wren = Glide(from: from, to: to)
        if !tween { a.cues.append(Cue(at: 0, sound: .step)) }
      case .moved(let id, let from, let to):
        a.moves[id] = Glide(from: from, to: to)
        if !tween, let species = before.creature(id: id)?.species { once(lag, species.moveSound) }
      case .bumped(let id):
        if let facing = before.creature(id: id)?.facing { a.bumps[id] = facing }
        once(lag, .stumpBump)
      case .turned(let id, _):
        a.turns[id] = before.creature(id: id)?.facing
        if !tween { once(lag, .newtTurn) }
      default: break
      }
    }
    let creaturesRest = a.moves.isEmpty ? 0 : lag + slide
    a.settleAt = max(a.wren == nil ? 0 : slide, creaturesRest, a.bumps.isEmpty && a.turns.isEmpty ? 0 : lag + slide)
    a.litAt = a.wren == nil ? 0 : slide * 0.5
    // a Gloamling's shadow fell on the lantern itself (the Hush putting it out is not this)
    if !tween, before.isLit(before.lantern.tile), !next.isLit(next.lantern.tile), !next.isSmothered {
      let drifted = next.creatures.contains { $0.species == .gloamling && a.moves[$0.id] != nil }
      once(drifted ? a.settleAt : a.litAt, .gloamSnuff)
    }
    let reachBefore = before.lantern.beam == nil ? 2 : Self.beamReach
    for event in events {
      switch event {
      case .planted(let tile):
        a.reach = (1, 2)
        cue(0, .plant, .ring, tile, grows: true)
      case .pickedUp(let tile):
        a.reach = (reachBefore, 1)
        cue(0, .pickup, .ring, tile)
      case .aimed(let tile, let direction):
        a.beam = (before.lantern.beam == nil ? 0 : 1, direction == nil ? 0 : 1)
        a.reach = (reachBefore, direction == nil ? 2 : Self.beamReach)
        cue(0, .aim, .ring, tile, grows: direction == nil)
      case .glinted: once(a.settleAt, .beetleGlint)
      case .waited: cue(0, .wait, .wait, next.wren)
      case .settled(let id, let tile):
        a.settling.append(Glide(from: a.moves[id]?.from ?? tile, to: tile))
        a.bridgeAt = creaturesRest + dropTime * 0.55
        cue(creaturesRest, .settle, .ripple, tile)
      case .hid: once(a.settleAt, .whelkHide)
      case .emerged: once(a.settleAt, .whelkEmerge)
      case .woke(let id):
        let species = next.creature(id: id)?.species
        once(a.settleAt, species == .stumpcap ? .stumpWake : species == .newt ? .newtWake : nil)
      case .slept(let id): once(a.settleAt, next.creature(id: id)?.species == .newt ? .newtDoze : nil)
      case .warmed: once(a.settleAt, .emberWarm)
      case .cooled: once(a.settleAt, .emberCool)
      case .ignited(let id):
        once(a.settleAt, .emberIgnite)
        if let tile = next.creature(id: id)?.tile { cue(a.settleAt, nil, .ring, tile, grows: true) }
      case .gate(_, let open): once(a.settleAt, open ? .gateOpen : .gateClose)
      case .crept(let tiles):
        a.crept = Set(tiles)
        a.creepAt = a.settleAt
        once(a.settleAt, .creep)
      case .caught(let tile): cue(a.settleAt + Self.creepFade * 0.5, .caught, .caught, tile)
      case .bloomed(let tile):
        let at = a.settleAt + Double(a.budAt.count) * 110
        a.budAt[tile] = at
        cue(at, .budOn, .bloom, tile)
      case .wrenMoved, .moved, .bumped, .turned, .solved: break
      }
    }
    a.cues = a.cues.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
    if !tween {
      switch Bramble.reaction(to: next) {
      case .hide: flier.isHidden = true
      case .happy: brambleReacts(.happy, at: a.start + a.settleAt / speed)
      case .cheer, nil: break
      }
    }
    a.endAt = max(a.settleAt + (a.settling.isEmpty ? 0 : dropTime), tween ? 0 : reduced ? 60 : 90)
    a.doneAt = max(a.endAt, a.reach == nil ? 0 : 240, a.cues.last?.at ?? 0, a.crept.isEmpty ? 0 : a.creepAt + Self.creepFade)
    anim = a
  }

  private var slideTime: Double { reduced ? 60 : 150 }
  private var dropTime: Double { reduced ? 90 : 210 }

  /// Jumps to the end of what is playing. Sounds and sparkles it still owed are given at once, so a bloom is never silent
  /// just because the player was quick.
  public func finish() { dropAnimation(clock()) }

  private func dropAnimation(_ now: Double) {
    guard var a = anim else { return }
    anim = nil
    runCues(&a, until: .infinity, now)
  }

  private func runCues(_ a: inout Animation, until tau: Double, _ now: Double) {
    while a.nextCue < a.cues.count, a.cues[a.nextCue].at <= tau {
      let cue = a.cues[a.nextCue]
      a.nextCue += 1
      if let sound = cue.sound { onCue?(sound) }
      if let effect = cue.effect { add(effect, now) }
    }
  }

  private func add(_ effect: Effect, _ now: Double) {
    if reduced && ![.bloom, .cross, .caught].contains(effect.kind) { return }
    if effects.count > 24 { effects.removeFirst() }
    var effect = effect
    effect.start = now
    effects.append(effect)
  }

  /// A tile a tap can't walk to.
  public func cross(_ tile: Tile) { add(Effect(kind: .cross, tile: tile), clock()) }

  /// A critter sketched into the Journal.
  public func sketch(_ tile: Tile) { add(Effect(kind: .sketch, tile: tile), clock()) }

  /// A tiny shake of Wren for a move that is not allowed.
  public func nudge(_ direction: Direction?) {
    let now = clock()
    brambleReacts(.shiver, at: now)
    if !reduced { shake = (direction, now) }
  }

  /// The light swells out from the lantern until the whole cavern is lit.
  public func celebrate() {
    guard let state else { return }
    celebration = Celebration(
      start: clock(), length: reduced ? 450 : 1500, lit: state.allTiles.map(state.isLit), hush: ground.map { $0.kind == .hush },
      center: state.lantern.tile, reach: state.lantern.carried ? 1 : 2)
    brambleReacts(.cheer, at: clock())
  }

  public func endCelebration() { celebration = nil }

  // MARK: Bramble

  public var brambleFlies: Bool {
    get { flier.isOn }
    set {
      flier.isOn = newValue
      restBramble()
    }
  }

  private func restBramble() { flier = Flier(isOn: flier.isOn) }

  private func brambleReacts(_ kind: Bramble.Pose, at start: Double) {
    if flier.isOn { flier.reaction = (kind, start) }
  }

  // MARK: A frame

  /// Everything on the board at this moment, in the order it goes down.
  public func frame(at now: Double) -> [Drawing] {
    guard let s = state, let layout else { return [] }
    let t = now / 1000
    let size = layout.tile
    var out: [Drawing] = []

    var tau = 0.0
    var hasSettled = false
    if var a = anim {
      tau = max(0, (now - a.start) * a.speed)
      runCues(&a, until: tau, now)
      if !a.isSettled && tau >= a.endAt {
        a.isSettled = true
        hasSettled = true
      }
      anim = tau >= a.doneAt ? nil : a
    }
    let a = anim

    // Wren
    var wren = Point2(s.wren)
    var hop = 0.0
    if let a, let walk = a.wren {
      let raw = clamp01(tau / a.slide)
      wren = walk.at(easeOut(raw))
      if !reduced && !a.isTween { hop = sin(raw * .pi) * 0.06 }
    }
    let shaken = shakeOffset(now)

    // Light: the game's own map, switched half-way through Wren's step; or the swelling light of a solved cavern
    let shown = a.map { tau < $0.litAt ? $0.before : s } ?? s
    var lit = s.allTiles.map(shown.isLit)
    let isOut = !shown.isLit(shown.lantern.tile)
    var reach = shown.lantern.carried ? 1 : shown.lantern.beam == nil ? 2 : Self.beamReach
    if let change = a?.reach { reach = lerp(change.from, change.to, easeOut(clamp01(tau / 220))) }
    let lamp = shown.lantern.carried ? wren : Point2(shown.lantern.tile)
    var source = isOut ? nil : Darkness.Light.Source(x: lamp.x, y: lamp.y, radius: reach)
    var solvedFor: Double?
    if var c = celebration {
      let age = now - c.start
      solvedFor = age
      let reach = c.reach + age / c.length * Double(s.width + s.height) * 1.15
      let ring = Int((reach * 2).rounded(.down))
      if ring != c.shown {
        c.shown = ring
        for (i, tile) in s.allTiles.enumerated() where !c.lit[i] && !c.hush[i] {
          let dx = Double(tile.x - c.center.x)
          let dy = Double(tile.y - c.center.y)
          if dx * dx + dy * dy <= reach * reach { c.lit[i] = true }
        }
        celebration = c
      }
      lit = c.lit
      source = .init(x: Double(c.center.x), y: Double(c.center.y), radius: min(reach, Double(s.width + s.height)))
    }
    func isLit(_ tile: Tile) -> Bool {
      tile.x >= 0 && tile.y >= 0 && tile.x < s.width && tile.y < s.height && lit[tile.y * s.width + tile.x]
    }

    // A planted lantern under Wren's feet would be hidden: the two step apart a little, lantern in front
    var share = 0.0
    things = creatures(s, a, tau, isLit)
    if !s.lantern.carried {
      share = clamp01(1 - hypot(wren.x - Double(s.lantern.tile.x), wren.y - Double(s.lantern.tile.y)) * 1.6)
      things.append(Thing(who: .lantern, layer: share > 0 ? 3 : 0, at: Point2(s.lantern.tile)))
    }
    if let age = solvedFor, !reduced, age < 900 { hop += abs(sin(age * 0.0105)) * 0.14 * (1 - age / 900) }
    things.append(Thing(who: .wren, layer: 2, at: wren))
    things = things.enumerated().sorted { p, q in
      (p.element.at.y, p.element.layer, p.offset) < (q.element.at.y, q.element.layer, q.offset)
    }.map(\.element)

    backdrop(t, into: &out)
    mat(layout, into: &out)
    drawGround(s, a, tau, t, layout, into: &out)

    // the hidden critter peeks out of its nook while its tile is lit, under anything standing there
    if let critter, isLit(critter.tile) {
      cast.critter(critter.kind, found: critter.found, box(layout, Point2(critter.tile)), t: reduced ? 0.6 : t, into: &out)
    }
    let smothered = s.lantern.carried && isOut
    let wrenBox = box(layout, Point2(x: wren.x + shaken.x - share * 0.15, y: wren.y + shaken.y - hop))
    for thing in things {
      switch thing.who {
      case .lantern:
        let at = Point2(x: thing.at.x + share * 0.27, y: thing.at.y + share * 0.07)
        cast.plantedLantern(out: isOut, beam: s.lantern.beam, box(layout, at), t: t, into: &out)
      case .creature(let species, _):
        let at = Point2(x: thing.at.x, y: thing.at.y + thing.drop)
        cast.creature(species, thing.look, box(layout, at), t: t, alpha: thing.alpha, into: &out)
      case .wren: cast.wren(facing, carrying: s.lantern.carried, smothered: smothered, wrenBox, t: t, into: &out)
      }
    }

    out.append(.dark(
      dark(.init(width: s.width, height: s.height, lit: lit, source: source, highContrast: highContrast, tint: lantern.light)),
      x: layout.x, y: layout.y, width: size * Double(s.width), height: size * Double(s.height), glow: 0.84 + 0.16 * Cast.flicker(t * 0.8)))
    if solvedFor == nil { drawBeam(shown, a, tau, t, layout, into: &out) }

    // glowing markings shine through the dark, so creatures and Wren can be found in unlit tiles
    for thing in things {
      switch thing.who {
      case .lantern: break
      case .creature(let species, _):
        let at = Point2(x: thing.at.x, y: thing.at.y + thing.drop)
        cast.creatureGlow(species, thing.look, box(layout, at), t: t, alpha: thing.alpha, into: &out)
      case .wren:
        if !isLit(thing.tile) { cast.wrenGlow(facing, carrying: s.lantern.carried, smothered: smothered, wrenBox, t: t, into: &out) }
      }
    }

    let light = isOut && solvedFor == nil ? nil
      : s.lantern.carried ? wren : Point2(x: Double(s.lantern.tile.x) + share * 0.27, y: Double(s.lantern.tile.y) + share * 0.07)
    drawBramble(now, t, light: light, wren: wren, layout, into: &out)
    drawOverlays(now, t, wren: wren, solvedFor: solvedFor, layout, into: &out)

    // tell the game last, so whatever it starts in answer begins on a finished frame
    if hasSettled { onSettled?() }
    if let age = solvedFor, let c = celebration, !c.told, age >= c.length * 0.72 {
      celebration?.told = true
      onCelebrated?()
    }
    return out
  }

  private func box(_ layout: Layout, _ at: Point2) -> Cast.Box {
    Cast.Box(x: layout.x + at.x * layout.tile, y: layout.y + at.y * layout.tile, size: layout.tile)
  }

  private func shakeOffset(_ now: Double) -> Point2 {
    guard let shake else { return Point2(x: 0, y: 0) }
    let p = (now - shake.since) / 170
    if p >= 1 {
      self.shake = nil
      return Point2(x: 0, y: 0)
    }
    if let d = shake.direction {
      let k = sin(p * .pi) * 0.13
      return Point2(x: Double(d.dx) * k, y: Double(d.dy) * k)
    }
    return Point2(x: sin(p * 4 * .pi) * 0.06 * (1 - p), y: 0)
  }

  /// The creatures, and moths on their way into a puddle.
  private func creatures(_ s: GameState, _ a: Animation?, _ tau: Double, _ isLit: (Tile) -> Bool) -> [Thing] {
    let raw = a.map { clamp01((tau - $0.lag) / $0.slide) } ?? 1
    var out = s.creatures.map { creature in
      var at = Point2(creature.tile)
      var moving = false
      var facing = creature.facing
      if let a {
        if let glide = a.moves[creature.id] {
          at = glide.at(easeOut(raw))
          moving = raw < 1
        }
        if let bump = a.bumps[creature.id], !reduced {
          let k = sin(raw * .pi) * 0.16
          at.x += Double(bump.dx) * k
          at.y += Double(bump.dy) * k
        }
        // a newt that was blocked swings round to its new facing halfway through the turn
        if let was = a.turns[creature.id], tau < a.lag + a.slide * 0.5 { facing = was }
      }
      var thing = Thing(who: .creature(creature.species, id: creature.id), layer: 1, at: at)
      let lit = isLit(thing.tile)
      thing.look = Cast.Look(facing: facing, shell: creature.shell, lit: lit, heat: creature.heat)
      switch creature.species {
      case .whelk: thing.look.hidden = lit && !moving
      case .stumpcap: thing.look.awake = lit || moving
      case .newt: thing.look.awake = !lit || moving
      default: break
      }
      return thing
    }
    if let a {
      let sunk = clamp01((tau - a.lag - a.slide) / max(a.endAt - a.lag - a.slide, 1))
      if sunk < 1 {
        for glide in a.settling {
          var moth = Thing(who: .creature(.moth, id: nil), layer: 1, at: glide.at(easeOut(raw)))
          moth.look.lit = true
          moth.alpha = 1 - sunk * sunk
          moth.drop = sunk * 0.22
          out.append(moth)
        }
      }
    }
    return out
  }

  private func dark(_ light: Darkness.Light) -> Darkness {
    if let darkness, light == shownLight { return darkness }
    let made = Darkness(light, version: (darkness?.version ?? 0) + 1)
    darkness = made
    shownLight = light
    return made
  }

  // MARK: Under the board

  private struct Mote {
    var x, y, speed, sway, phase, swing, radius, twinkle: Double
  }

  private static let motes: [Mote] = {
    var r = Seeded.Random(seed: 905)
    return (0..<16).map { _ in
      let x = r.next(), y = r.next()
      let speed = 0.006 + r.next() * 0.012
      let sway = 0.2 + r.next() * 0.5
      let phase = r.next() * 2 * .pi
      let swing = 0.01 + r.next() * 0.025
      let radius = 2.5 + r.next() * 4.5
      return Mote(x: x, y: y, speed: speed, sway: sway, phase: phase, swing: swing, radius: radius, twinkle: 0.5 + r.next() * 1.2)
    }
  }()

  private func backdrop(_ t: Double, into out: inout [Drawing]) {
    let shape = width / height
    let name = shape < 0.78 ? "tall" : shape > 1.28 ? "wide" : "square"
    cast.put("backdrop.\(name)", x: 0, y: 0, width: width, height: height, into: &out)
    let t = reduced ? 0 : t
    for m in Self.motes {
      let y = m.y - t * m.speed
      let up = y - y.rounded(.down)
      let edge = min(1, up * 6, (1 - up) * 6)
      cast.put(
        "mote.\(accent)", x: (m.x + sin(t * m.sway + m.phase) * m.swing) * width - m.radius, y: up * (height + 40) - 20 - m.radius,
        width: m.radius * 2, height: m.radius * 2, alpha: edge * (0.3 + 0.22 * sin(t * m.twinkle + m.phase * 3)), into: &out)
    }
  }

  /// A soft dark mat, so the grid does not end in a hard rectangle.
  private func mat(_ layout: Layout, into out: inout [Drawing]) {
    let w = layout.tile * Double(layout.columns)
    let h = layout.tile * Double(layout.rows)
    let r = max(6, layout.tile * 0.2)
    for i in stride(from: 4.0, through: 1, by: -1) {
      let g = i * max(2, layout.tile * 0.07)
      out.append(.shape(Shape(
        [.roundedRect(x: layout.x - g, y: layout.y - g + 2, width: w + g * 2, height: h + g * 2, radius: r + g)], .fill,
        ArtBook.RGBA(hex: 0x0E0916, alpha: 0.2))))
    }
    out.append(.shape(Shape(
      [.roundedRect(x: layout.x - 3, y: layout.y - 3, width: w + 6, height: h + 6, radius: r * 0.6)], .fill, Palette.ink)))
  }

  private func drawGround(_ s: GameState, _ a: Animation?, _ tau: Double, _ t: Double, _ layout: Layout, into out: inout [Drawing]) {
    let gates = a.map { !$0.isTween && tau < $0.settleAt ? $0.before : s } ?? s
    for g in ground {
      var kind = g.kind
      var look = g.look
      switch kind {
      case .puddle:
        let settling = a.map { a in tau < a.bridgeAt && a.settling.contains { $0.to == g.tile } } ?? false
        if s.terrain(at: g.tile) == .bridge && !settling { kind = .bridge }
      case .bud:
        look.on = s.isInBloom(g.tile)
        if look.on, let a, !a.isTween, !a.before.isInBloom(g.tile), let at = a.budAt[g.tile] { look.on = tau >= at }
      case .gate(let channel): look.on = gates.isGateOpen(channel)
      case .crystal: look.on = s.isLit(g.tile)
      case .root:
        for thing in things where thing.tile == g.tile {
          guard case .creature(let species, .some) = thing.who else { continue }
          look.on = species == .stumpcap || species == .newt || (species == .whelk && thing.look.lit)
          break
        }
      default: break
      }
      let box = box(layout, Point2(g.tile))
      var alpha = 1.0
      if let a, a.crept.contains(g.tile) {
        // the Hush darkens in over the floor it crept onto
        alpha = clamp01((tau - a.creepAt) / Self.creepFade)
        if alpha < 1 { cast.tile(.floor, look, box, t: t, into: &out) }
      }
      cast.tile(kind, look, box, t: t, alpha: alpha, into: &out)
    }
  }

  // MARK: Over the dark

  /// An aimed lantern's beam: a soft shaft of light along its path, so the direction reads at a glance.
  private func drawBeam(_ s: GameState, _ a: Animation?, _ tau: Double, _ t: Double, _ layout: Layout, into out: inout [Drawing]) {
    if beam?.turn != s.key { beam = (s.key, s.beamPath()) }
    var corners = beam?.path
    var strength = 1.0
    if let change = a?.beam {
      strength = lerp(change.from, change.to, easeOut(clamp01(tau / 200)))
      if corners == nil && change.from == 1 { corners = lastBeam }
    }
    if corners != nil { lastBeam = corners }
    guard let corners, corners.count > 1, strength > 0 else { return }
    let size = layout.tile
    func center(_ p: Point2) -> (Double, Double) { (layout.x + (p.x + 0.5) * size, layout.y + (p.y + 0.5) * size) }
    // the end of the beam stops at the near face of whatever it lit last when that is a wall
    let last = corners[corners.count - 1]
    let previous = corners[corners.count - 2]
    var end = Point2(last)
    if s.terrain(at: last) == .wall {
      end.x -= Double((last.x - previous.x).signum()) * 0.45
      end.y -= Double((last.y - previous.y).signum()) * 0.45
    }
    let points = corners.dropLast().map(Point2.init) + [end]
    let parts: [Shape.Part] = points.enumerated().map { i, p in
      let (x, y) = center(p)
      return i == 0 ? .move(x, y) : .line(x, y)
    }
    let shimmer = reduced ? 1 : 0.92 + 0.08 * sin(t * 3.1)
    func shaft(_ width: Double, _ alpha: Double, _ color: ArtBook.RGBA) {
      out.append(.shape(Shape(parts, .stroke(width: width, dash: []), color, alpha: alpha * strength, adds: true)))
    }
    shaft(size * 0.5, 0.16 * shimmer, Palette.hint)
    shaft(size * 0.2, 0.22 * shimmer, Palette.hint)
    shaft(max(1, size * 0.05), 0.3, ArtBook.RGBA(hex: 0xFFF2CF))
  }

  /// Flies one frame toward its spot and draws it. `light` is where the lantern is drawn, or nil while it is out: Bramble
  /// hides in Wren's hood then.
  private func drawBramble(_ now: Double, _ t: Double, light: Point2?, wren: Point2, _ layout: Layout, into out: inout [Drawing]) {
    guard flier.isOn else { return }
    let tile = Tile(Int(wren.x.jsRounded), Int(wren.y.jsRounded))
    var spot = light ?? wren
    if celebration == nil {
      switch hint {
      case .step(let direction): spot = Point2(tile.stepped(direction))
      case .wren: spot = Point2(tile)
      case .tile(let tile): spot = Point2(tile)
      case nil: break
      }
    }
    let at = flier.at.map { Bramble.follow($0, to: spot, dt: (now - flier.last) / 1000, still: reduced) } ?? spot
    flier.at = at
    flier.last = now
    guard !flier.isHidden, light != nil else { return }
    var offset = Point2(x: 0, y: 0)
    var scale = 1.0
    if let reaction = flier.reaction {
      let p = (now - reaction.start) / (reaction.kind.duration * 1000)
      if p >= 1 { flier.reaction = nil } else { (offset, scale) = Bramble.pose(reaction.kind, p, still: reduced) }
    }
    let hover = Bramble.hover(t, still: reduced)
    let x = layout.x + (at.x + 0.5 + Bramble.perch.x + hover.x + offset.x) * layout.tile
    let y = layout.y + (at.y + 0.5 + Bramble.perch.y + hover.y + offset.y) * layout.tile
    let size = Bramble.size * layout.tile * scale
    // a soft glow of its own, so it shows over the dark
    let glow = size * 0.95
    cast.put("light.bramble", x: x - glow, y: y - glow, width: glow * 2, height: glow * 2, into: &out)
    cast.creature(.moth, Cast.Look(lit: true), Cast.Box(x: x - size / 2, y: y - size / 2, size: size), t: t, into: &out)
  }

  /// Draws lines and shapes in one place: points round (0, 0), turned a quarter turn at a time.
  private struct Pen {
    var x, y: Double
    var facing = Direction.east
    var alpha = 1.0

    func place(_ u: Double, _ v: Double) -> (Double, Double) {
      switch facing {
      case .east: (x + u, y + v)
      case .south: (x - v, y + u)
      case .west: (x - u, y - v)
      case .north: (x + v, y - u)
      }
    }
    func lines(_ points: [(Double, Double)], closed: Bool = false) -> [Shape.Part] {
      let parts: [Shape.Part] = points.enumerated().map { i, p in
        let (px, py) = place(p.0, p.1)
        return i == 0 ? .move(px, py) : .line(px, py)
      }
      return closed ? parts + [.close] : parts
    }
    func ring(_ r: Double) -> [Shape.Part] { Shape.circle(x, y, r) }
    func stroke(_ parts: [Shape.Part], _ width: Double, _ color: ArtBook.RGBA, dash: [Double] = [], into out: inout [Drawing]) {
      out.append(.shape(Shape(parts, .stroke(width: width, dash: dash), color, alpha: alpha)))
    }
    func fill(_ parts: [Shape.Part], _ color: ArtBook.RGBA, adds: Bool = false, into out: inout [Drawing]) {
      out.append(.shape(Shape(parts, .fill, color, alpha: alpha, adds: adds)))
    }
  }

  private func drawOverlays(_ now: Double, _ t: Double, wren: Point2, solvedFor: Double?, _ layout: Layout, into out: inout [Drawing]) {
    let size = layout.tile
    let line = max(1.5, size * 0.045)
    func pen(_ p: Point2) -> Pen { Pen(x: layout.x + (p.x + 0.5) * size, y: layout.y + (p.y + 0.5) * size) }
    func pen(_ tile: Tile) -> Pen { pen(Point2(tile)) }

    // walk path: dots to the target, a ring on it
    for (i, tile) in path.enumerated() {
      let pen = pen(tile)
      if i == path.count - 1 {
        let ring = pen.ring(size * (0.24 + 0.02 * (reduced ? 0 : sin(t * 6))))
        pen.stroke(ring, line * 2.2, Palette.ink, into: &out)
        pen.stroke(ring, line * 1.1, Palette.amber, into: &out)
      } else {
        let dot = pen.ring(size * 0.075)
        pen.fill(dot, Palette.amber, into: &out)
        pen.stroke(dot, line * 0.8, Palette.ink, into: &out)
      }
    }

    if let coach, hint == nil, solvedFor == nil {
      switch coach.target {
      case .wren: drawCoach(pen(wren), size, line, t, coach.gesture, into: &out)
      case .creature(let id, let tile):
        let moving = things.first { if case .creature(_, id) = $0.who { true } else { false } }
        drawCoach(pen(moving?.at ?? Point2(tile)), size, line, t, coach.gesture, into: &out)
      case .tile(let tile): drawCoach(pen(tile), size, line, t, coach.gesture, into: &out)
      case .button: break
      }
    }

    let beat = reduced ? 0.5 : 0.5 + 0.5 * sin(t * 5.2)
    switch hint {
    case .step(let direction):
      var pen = pen(wren)
      let reach = (0.66 + 0.07 * beat) * size
      pen.x += Double(direction.dx) * reach
      pen.y += Double(direction.dy) * reach
      pen.facing = direction
      let arrow = pen.lines(
        [(-0.3, -0.085), (0.02, -0.085), (0.02, -0.23), (0.31, 0), (0.02, 0.23), (0.02, 0.085), (-0.3, 0.085)].map { ($0.0 * size, $0.1 * size) },
        closed: true)
      pen.stroke(arrow, line * 2.6, Palette.ink, into: &out)
      pen.fill(arrow, Palette.amber, into: &out)
      pen.stroke(arrow, line * 0.7, Palette.cream, into: &out)
    case .wren, .tile:
      var pen = pen(wren)
      if case .tile(let tile) = hint { pen = Pen(x: layout.x + (Double(tile.x) + 0.5) * size, y: layout.y + (Double(tile.y) + 0.5) * size) }
      let ring = pen.ring(size * (0.5 + 0.08 * beat))
      pen.stroke(ring, line * 2.4, Palette.ink, into: &out)
      pen.stroke(ring, line * 1.2, Palette.amber, dash: [size * 0.16, size * 0.14], into: &out)
    case nil: break
    }

    // a finger resting on something with a rule card: a ring fills while the card is on its way
    if let press {
      let p = clamp01((now - press.since - 120) / (press.wait - 120))
      if p > 0 {
        let pen = pen(press.tile)
        let arc: [Shape.Part] = [.arc(x: pen.x, y: pen.y, rx: size * 0.56, ry: size * 0.56, from: -.pi / 2, to: -.pi / 2 + 2 * .pi * p)]
        pen.stroke(arc, line * 2.4, Palette.ink, into: &out)
        pen.stroke(arc, line * 1.2, Palette.cream, into: &out)
      }
    }

    if let ahead { drawAhead(pen(ahead.from), ahead.to.map { pen($0) }, size, line, into: &out) }

    effects.removeAll { now - $0.start >= $0.length }
    for effect in effects.reversed() where now >= effect.start {
      draw(effect, pen(effect.tile), (now - effect.start) / effect.length, size, line, layout, into: &out)
    }

    // solved: every bloom breathes
    if let age = solvedFor, let s = state {
      let swell = reduced ? 0.6 : 0.55 + 0.45 * sin(age * 0.007)
      let r = size * (0.75 + 0.45 * swell)
      for bud in s.buds {
        let pen = pen(bud)
        cast.put(
          "light.solved", x: pen.x - r, y: pen.y - r, width: r * 2, height: r * 2, alpha: clamp01(age / 250) * (0.45 + 0.4 * swell),
          adds: true, into: &out)
      }
    }
  }

  /// A tutorial's pointer: a soft ring that follows what it points at, with the gesture drawn on it.
  private func drawCoach(_ pen: Pen, _ size: Double, _ line: Double, _ t: Double, _ gesture: Gesture?, into out: inout [Drawing]) {
    func inked(_ pen: Pen, _ parts: [Shape.Part], _ width: Double) {
      pen.stroke(parts, width * 2, Palette.ink, into: &out)
      pen.stroke(parts, width, Palette.coach, into: &out)
    }
    func fingertip(_ r: Double, _ ring: Double) {
      let dot = Shape.circle(pen.x + ring * 0.62, pen.y + ring * 0.62, r)
      pen.stroke(dot, line * 2, Palette.ink, into: &out)
      pen.fill(dot, Palette.coach, into: &out)
    }
    let r = size * (0.56 + 0.05 * (reduced ? 0.5 : 0.5 + 0.5 * sin(t * 3.4)))
    inked(pen, pen.ring(r), line * 1.3)
    switch gesture {
    case .swipe(let direction):
      // three chevrons travelling out of the ring the way to swipe
      var pen = pen
      pen.facing = direction
      let phase = reduced ? 0 : (t * 0.8).truncatingRemainder(dividingBy: 1)
      for i in 0..<3 {
        let k = (Double(i) / 3 + phase).truncatingRemainder(dividingBy: 1)
        pen.alpha = reduced ? 1 - Double(i) * 0.25 : sin(k * .pi)
        let at = r + size * (0.12 + 0.42 * k)
        let u = size * 0.12
        inked(pen, pen.lines([(at - u * 0.6, -u), (at + u * 0.4, 0), (at - u * 0.6, u)]), line * 1.2)
      }
    case .tap:
      // a fingertip that presses, and a ripple
      let k = reduced ? 0.5 : (t * 0.9).truncatingRemainder(dividingBy: 1)
      var ripple = pen
      ripple.alpha = 1 - k
      inked(ripple, pen.ring(size * (0.14 + 0.3 * k)), line)
      fingertip(size * (0.1 - (reduced ? 0 : max(0, sin(k * 4 * .pi)) * 0.02)), r)
    case .hold:
      // the long-press ring filling up, again and again
      let k = reduced ? 0.75 : clamp01((t * 0.7).truncatingRemainder(dividingBy: 1) * 1.3)
      inked(pen, [.arc(x: pen.x, y: pen.y, rx: size * 0.44, ry: size * 0.44, from: -.pi / 2, to: -.pi / 2 + 2 * .pi * k)], line * 1.4)
      fingertip(size * 0.1, r)
    case nil: break
    }
  }

  /// A held creature's next step (SPEC section 21): a dotted ring round it, and a dotted arrow to its next tile.
  private func drawAhead(_ from: Pen, _ to: Pen?, _ size: Double, _ line: Double, into out: inout [Drawing]) {
    let dash = [size * 0.09, size * 0.11]
    func inked(_ parts: [Shape.Part], _ width: Double) {
      from.stroke(parts, width * 2.2, Palette.ink, dash: dash, into: &out)
      from.stroke(parts, width, Palette.cream, dash: dash, into: &out)
    }
    inked(from.ring(size * 0.52), line * 1.1)
    guard var to else { return }
    to.facing = to.x > from.x ? .east : to.x < from.x ? .west : to.y > from.y ? .south : .north
    var start = from
    start.facing = to.facing
    inked(to.ring(size * 0.34), line * 0.9)
    let a = start.place(size * 0.56, 0)
    let b = to.place(-size * 0.2, 0)
    inked([.move(a.0, a.1), .line(b.0, b.1)], line * 1.1)
    let head = to.lines([(size * 0.02, 0), (-size * 0.2, -size * 0.13), (-size * 0.2, size * 0.13)], closed: true)
    to.stroke(head, line * 2, Palette.ink, into: &out)
    to.fill(head, Palette.cream, into: &out)
  }

  private func draw(
    _ effect: Effect, _ pen: Pen, _ p: Double, _ size: Double, _ line: Double, _ layout: Layout, into out: inout [Drawing]
  ) {
    var pen = pen
    let e = easeOut(p)
    switch effect.kind {
    case .bloom:
      pen.alpha = (1 - p) * 0.9
      out.append(.shape(Shape(
        pen.ring(size * (0.25 + 0.75 * e)), .stroke(width: line * 2.2 * (1 - p) + 0.5, dash: []),
        ArtBook.RGBA(accent) ?? Palette.teal, alpha: pen.alpha, adds: true)))
      for k in 0..<7 {
        let angle = Double(k) * (2 * .pi / 7) + Double(effect.tile.x) * 1.3 + Double(effect.tile.y) * 0.7
        let far = size * (0.3 + 0.7 * e)
        pen.fill(
          Shape.circle(pen.x + cos(angle) * far, pen.y + sin(angle) * far - e * size * 0.1, size * 0.045 * (1 - p) + 0.4), Palette.flame,
          adds: true, into: &out)
      }
    case .ripple:
      pen.alpha = (1 - p) * 0.8
      for k in 0..<2 {
        let q = clamp01(e - Double(k) * 0.25)
        if q <= 0 { continue }
        pen.stroke(
          [.arc(x: pen.x, y: pen.y + size * 0.08, rx: size * 0.42 * q, ry: size * 0.26 * q, from: 0, to: 2 * .pi)], line, Palette.cream,
          into: &out)
      }
    case .ring:
      pen.alpha = (1 - p) * 0.7
      pen.stroke(pen.ring(size * (0.4 + 1.1 * (effect.grows ? e : 1 - e))), line * 1.4, Palette.flame, into: &out)
    case .wait:
      pen.alpha = (1 - p) * 0.75
      for k in 0..<3 where clamp01(p * 2.2 - Double(k) * 0.25) > 0 {
        pen.fill(
          Shape.circle(pen.x + Double(k - 1) * size * 0.17, pen.y - size * (0.62 + 0.1 * e), size * 0.05), Palette.cream, into: &out)
      }
    case .caught:
      // the Hush closes over Wren: the board dims, and a dark ring shrinks onto the tile
      pen.alpha = 0.45 * sin(.pi * p)
      let x = layout.x, y = layout.y
      let w = size * Double(layout.columns), h = size * Double(layout.rows)
      pen.fill([.move(x, y), .line(x + w, y), .line(x + w, y + h), .line(x, y + h), .close], Palette.ink, into: &out)
      pen.alpha = 0.85 * (1 - p)
      pen.stroke(pen.ring(size * (1.6 - 1.1 * e)), line * 3 * (1 - p) + 0.5, Palette.ink, into: &out)
    case .sketch:
      // a critter sketched: pencil-bright specks fly out of the corner where it sits
      pen.alpha = 1 - p
      for k in 0..<7 {
        let angle = Double(k) / 7 * 2 * .pi + 0.4
        let d = size * (0.12 + 0.42 * e)
        pen.fill(
          Shape.circle(pen.x + size * 0.25 + cos(angle) * d, pen.y + size * 0.24 + sin(angle) * d, size * 0.035 * (1 - p * 0.6)),
          Palette.flame, into: &out)
      }
    case .cross:
      pen.alpha = 1 - p
      let k = size * 0.16
      let mark: [Shape.Part] = [
        .move(pen.x - k, pen.y - k), .line(pen.x + k, pen.y + k), .move(pen.x + k, pen.y - k), .line(pen.x - k, pen.y + k),
      ]
      pen.stroke(mark, line * 2.6, Palette.ink, into: &out)
      pen.stroke(mark, line * 1.2, Palette.cream, into: &out)
    }
  }
}

private func clamp01(_ v: Double) -> Double { v < 0 ? 0 : v > 1 ? 1 : v }
private func easeOut(_ p: Double) -> Double { 1 - (1 - p) * (1 - p) * (1 - p) }
private func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }

extension Species {
  /// The sound of one step.
  var moveSound: Sound {
    switch self {
    case .moth: .moth
    case .whelk: .whelkMove
    case .stumpcap: .stumpStep
    case .newt: .newtStep
    case .emberwick: .emberStep
    case .gloamling: .gloamDrift
    case .beetle: .beetleCrawl
    }
  }
}
