// The rules (SPEC sections 1 to 5, 17 and 19). Pure: no clock, no randomness, no drawing. This is the Swift twin of
// src/engine.js; Tests/GlimmerCoreTests/Fixtures/engine.json, written by that file, holds the two together turn by turn.

public struct Creature: Hashable, Sendable {
  /// Stable for the whole level: the species letter and a number in reading order, such as `M1`.
  public let species: Species
  public let number: Int
  public var tile: Tile
  /// Stumpcaps and Dozer newts only.
  public var facing: Direction?
  /// Mirrorbeetles only.
  public var shell: Shell?
  /// Emberwicks only; cold for everything else.
  public var heat: Heat = .cold

  public var id: String { "\(species.rawValue)\(number)" }
}

public struct Lantern: Hashable, Sendable {
  public var tile: Tile
  public var carried: Bool
  /// Which way an aimed lantern shines; nil while its light is round.
  public var beam: Direction?

  public init(tile: Tile, carried: Bool, beam: Direction? = nil) {
    self.tile = tile
    self.carried = carried
    self.beam = beam
  }
}

/// What happened in a turn, in order. The board animates these, plays their sounds and says them aloud.
public enum Event: Equatable, Sendable {
  case wrenMoved(from: Tile, to: Tile)
  case planted(Tile)
  case pickedUp(Tile)
  /// The planted lantern now shines a beam that way, or is open again (nil).
  case aimed(Tile, Direction?)
  case waited
  case moved(String, from: Tile, to: Tile)
  /// A moth became a bridge, after its move.
  case settled(String, Tile)
  case bumped(String)
  case turned(String, Direction)
  case warmed(String)
  case cooled(String)
  case ignited(String)
  case hid(String)
  case emerged(String)
  case woke(String)
  case slept(String)
  case glinted(String)
  case gate(Channel, open: Bool)
  case bloomed(Tile)
  case solved
  case crept([Tile])
  case caught(Tile)

  /// The creature the event is about, or nil for Wren's own events and the board's.
  public var creature: String? {
    switch self {
    case .moved(let id, _, _), .settled(let id, _), .bumped(let id), .turned(let id, _), .warmed(let id), .cooled(let id),
      .ignited(let id), .hid(let id), .emerged(let id), .woke(let id), .slept(let id), .glinted(let id):
      id
    default: nil
    }
  }
}

public struct LevelError: Error, Equatable, CustomStringConvertible {
  public let message: String
  public var description: String { message }
}

/// The terrain of a level, worked out once and shared by every position of it.
final class Cave: Sendable {
  static let maxWidth = 9
  static let maxHeight = 11

  let width: Int
  let height: Int
  let terrain: [Terrain]
  let shutter: Bool
  let creep: Bool

  let walls: TileSet
  let floors: TileSet
  let hush: TileSet
  let buds: [Tile]
  let budSet: TileSet
  /// The roots of each channel, by channel index.
  let roots: [[Int]]
  /// The channels that have a gate or a root.
  let channels: [Channel]

  init(width: Int, height: Int, terrain: [Terrain], shutter: Bool, creep: Bool) {
    self.width = width
    self.height = height
    self.terrain = terrain
    self.shutter = shutter
    self.creep = creep
    var walls = TileSet(), floors = TileSet(), hush = TileSet(), budSet = TileSet()
    var buds: [Tile] = []
    var roots: [[Int]] = [[], [], []]
    var present = [false, false, false]
    for (i, t) in terrain.enumerated() {
      switch t {
      case .wall: walls.insert(i)
      case .floor: floors.insert(i)
      case .hush: hush.insert(i)
      case .bud:
        budSet.insert(i)
        buds.append(Tile(i % width, i / width))
      case .root(let channel):
        roots[channel.index].append(i)
        present[channel.index] = true
      case .gate(let channel): present[channel.index] = true
      default: break
      }
    }
    self.walls = walls
    self.floors = floors
    self.hush = hush
    self.buds = buds
    self.budSet = budSet
    self.roots = roots
    channels = Channel.allCases.filter { present[$0.index] }
  }
}

/// One position in a level. A value: a turn makes a new one and never changes the old one.
public struct GameState: Sendable {
  let cave: Cave
  public internal(set) var wren: Tile
  public internal(set) var lantern: Lantern
  public internal(set) var creatures: [Creature]
  /// Puddles that became bridges.
  var bridges = TileSet()
  /// Floor tiles the Hush crept onto (Gloam encounters only).
  var crept = TileSet()
  /// The tiles lit at the end of the turn (Light B).
  var lit = TileSet()
  /// Glowbud tiles in bloom. Once a bud is here it stays.
  var bloom = TileSet()
  /// Bit per channel index: its gates are open.
  var openGates: UInt8 = 0
  public internal(set) var turn = 0
  public internal(set) var solved = false
  /// The Hush crept onto Wren.
  public internal(set) var caught = false
  /// What happened in the turn that made this position; empty at the start.
  public internal(set) var events: [Event] = []

  public var width: Int { cave.width }
  public var height: Int { cave.height }
  public var buds: [Tile] { cave.buds }
  public var hasShutter: Bool { cave.shutter }
  public var isEncounter: Bool { cave.creep }
  public var channels: [Channel] { cave.channels }
  public var bloomCount: Int { bloom.count }

  @inline(__always)
  func index(_ tile: Tile) -> Int { tile.y * cave.width + tile.x }

  @inline(__always)
  func inBounds(_ tile: Tile) -> Bool { tile.x >= 0 && tile.y >= 0 && tile.x < cave.width && tile.y < cave.height }

  // MARK: Queries

  public func isLit(_ tile: Tile) -> Bool { inBounds(tile) && lit.contains(index(tile)) }

  public func isInBloom(_ bud: Tile) -> Bool { inBounds(bud) && bloom.contains(index(bud)) }

  /// The terrain as it stands: crept Hush is `.hush`, a bridged puddle `.bridge`, and off the board is wall.
  public func terrain(at tile: Tile) -> Terrain {
    guard inBounds(tile) else { return .wall }
    let i = index(tile)
    if crept.contains(i) { return .hush }
    let t = cave.terrain[i]
    return t == .puddle && bridges.contains(i) ? .bridge : t
  }

  public func creature(at tile: Tile) -> Creature? { creatures.first { $0.tile == tile } }

  public func creature(id: String) -> Creature? { creatures.first { $0.id == id } }

  public func isGateOpen(_ channel: Channel) -> Bool { openGates >> channel.index & 1 == 1 }

  /// A Shellwhelk hides in its shell while it is lit.
  public func isHidden(_ creature: Creature) -> Bool { creature.species == .whelk && isLit(creature.tile) }

  /// A Stumpcap is awake in the light; a Dozer newt is awake (wandering) in the dark.
  public func isAwake(_ creature: Creature) -> Bool {
    switch creature.species {
    case .stumpcap: isLit(creature.tile)
    case .newt: !isLit(creature.tile)
    default: false
    }
  }

  /// Wren carries the lantern through the Hush, where it lights nothing.
  public var isSmothered: Bool { lantern.carried && terrain(at: lantern.tile) == .hush }

  public func canWrenEnter(_ tile: Tile) -> Bool { canEnter(nil, tile) }

  /// The one terrain-and-occupancy check behind every move (SPEC sections 1 to 3). nil asks for Wren.
  func canEnter(_ species: Species?, _ tile: Tile) -> Bool {
    guard inBounds(tile) else { return false }
    let i = index(tile)
    if crept.contains(i) {
      guard species == nil, lantern.carried else { return false }
    } else {
      switch cave.terrain[i] {
      case .floor, .root, .bridge: break
      case .wall, .bud, .crystal: return false
      case .puddle: if species != .moth, !bridges.contains(i) { return false }
      case .hush: guard species == nil, lantern.carried else { return false }
      case .gate(let channel): if !isGateOpen(channel) { return false }
      }
    }
    for c in creatures where c.tile == tile { return false }
    guard species != nil else { return true }
    return wren != tile && (lantern.carried || lantern.tile != tile)
  }

  // MARK: Light (SPEC section 4)

  private var allHush: TileSet { crept.isEmpty ? cave.hush : cave.hush | crept }

  /// The tiles the Gloamlings shadow: their own and the four neighbours.
  private func shadow(_ creatures: [Creature]) -> TileSet {
    var shade = TileSet()
    for c in creatures where c.species == .gloamling { shade = shade | cross(c.tile) }
    return shade
  }

  private func cross(_ tile: Tile) -> TileSet {
    let i = index(tile)
    var set = TileSet(i)
    if tile.y > 0 { set.insert(i - cave.width) }
    if tile.x + 1 < cave.width { set.insert(i + 1) }
    if tile.y + 1 < cave.height { set.insert(i + cave.width) }
    if tile.x > 0 { set.insert(i - 1) }
    return set
  }

  func light(_ creatures: [Creature]) -> TileSet {
    let hush = allHush
    let shade = shadow(creatures)
    var out = TileSet()
    if lantern.beam != nil {
      var corners: [Tile]? = nil
      out = beam(creatures, shade: shade, hush: hush, corners: &corners) ?? TileSet()
    } else {
      let p = index(lantern.tile)
      let smothered = lantern.carried && hush.contains(p)
      if !smothered && !shade.contains(p) {
        out = cross(lantern.tile) - hush
        out.insert(p)
        if !lantern.carried {
          var opaque = cave.walls | hush | shade
          for c in creatures { opaque.insert(index(c.tile)) }
          for dir in Direction.allCases {
            let next = lantern.tile.stepped(dir)
            if inBounds(next), !opaque.contains(index(next)) { out = out | (cross(next) - hush) }
          }
        }
      }
    }
    for c in creatures where c.heat == .glowing {
      let i = index(c.tile)
      if shade.contains(i) { continue }   // a shadowed source lights nothing
      var glow = cross(c.tile) - hush
      glow.insert(i)
      out = out | glow
    }
    return out - shade
  }

  static let beamLength = 4

  /// An aimed lantern's light: its own tile, then up to four tiles straight on, with a fresh run after every
  /// Mirrorbeetle. nil when the lantern's own tile is shadowed. `corners`, when given, gets the lantern's tile, each
  /// beetle the beam turns on, and the last tile it lights.
  private func beam(_ creatures: [Creature], shade: TileSet, hush: TileSet, corners: inout [Tile]?) -> TileSet? {
    guard var dir = lantern.beam else { return nil }
    var at = lantern.tile
    if shade.contains(index(at)) { return nil }
    var out = TileSet(index(at))
    corners?.append(at)
    var left = Self.beamLength
    var turned: Set<Int> = []   // every turn so far, to stop a beam that goes round in a loop
    while left > 0 {
      let next = at.stepped(dir)
      guard inBounds(next) else { break }
      let i = index(next)
      if hush.contains(i) || shade.contains(i) { break }
      out.insert(i)
      at = next
      left -= 1
      if cave.walls.contains(i) { break }
      guard let c = creatures.first(where: { $0.tile == next }) else { continue }
      guard let shell = c.shell else { break }   // any other creature is lit and stops it
      guard turned.insert(i * 4 + dir.index).inserted else { break }
      corners?.append(at)
      dir = shell.turn(dir)
      left = Self.beamLength
    }
    if let last = corners?.last, last != at { corners?.append(at) }
    return out
  }

  /// The corners of an aimed lantern's beam, for drawing it. nil when it is not aimed or lights nothing.
  public func beamPath() -> [Tile]? {
    var corners: [Tile]? = []
    return beam(creatures, shade: shadow(creatures), hush: allHush, corners: &corners) == nil ? nil : corners
  }

  // MARK: Roots and gates

  private func isOpen(_ channel: Channel, _ creatures: [Creature], _ lit: TileSet) -> Bool {
    let roots = cave.roots[channel.index]
    if roots.isEmpty { return false }
    return roots.allSatisfy { root in
      guard let c = creatures.first(where: { index($0.tile) == root }) else { return false }
      return c.species == .stumpcap || c.species == .newt || (c.species == .whelk && lit.contains(root))
    }
  }

  // MARK: A turn (SPEC section 2)

  /// Plays one turn. nil when the action is not allowed, and then no turn is spent.
  public func step(_ action: Action) -> GameState? { advance(action, recording: true) }

  /// The solver plays thousands of turns and reads no events, so it asks for none.
  func advance(_ action: Action, recording: Bool) -> GameState? {
    if solved || caught { return nil }
    var next = self
    next.events = []
    next.turn += 1
    func note(_ event: @autoclosure () -> Event) { if recording { next.events.append(event()) } }

    // Phase 1: the player.
    switch action {
    case .wait: note(.waited)
    case .lantern:
      if lantern.carried {
        switch terrain(at: wren) {
        case .floor, .root, .bridge: break
        default: return nil
        }
        next.lantern = Lantern(tile: wren, carried: false)
        note(.planted(wren))
      } else if lantern.tile == wren {
        next.lantern = Lantern(tile: wren, carried: true)
        note(.pickedUp(wren))
      } else {
        // Aiming: only in a shutter level, from a tile next to the lantern, away from Wren.
        guard cave.shutter, let dir = Direction.allCases.first(where: { wren.stepped($0) == lantern.tile }) else { return nil }
        let beam = lantern.beam == dir ? nil : dir
        next.lantern.beam = beam
        note(.aimed(lantern.tile, beam))
      }
    case .north, .east, .south, .west:
      guard let dir = action.direction else { return nil }
      let to = wren.stepped(dir)
      guard canEnter(nil, to) else { return nil }
      next.wren = to
      if lantern.carried { next.lantern.tile = to }
      note(.wrenMoved(from: wren, to: to))
    }

    // Phases 2 and 3: every creature acts once by Light A, in reading order of where it stood. Gates are still the
    // ones stored at the end of the turn before.
    var order: [Int] = []
    var settled: [Int] = []
    if !creatures.isEmpty {
      let lightA = next.light(creatures)
      let smothered = next.isSmothered
      order = creatures.indices.sorted { index(creatures[$0].tile) < index(creatures[$1].tile) }
      for i in order {
        let c = creatures[i]
        let isLit = lightA.contains(index(c.tile))
        var to: Tile?
        switch c.species {
        case .newt:
          if isLit { continue }   // dozing
          guard let facing = c.facing else { continue }
          let ahead = c.tile.stepped(facing)
          guard next.canEnter(.newt, ahead) else {
            next.creatures[i].facing = facing.clockwise
            note(.turned(c.id, facing.clockwise))
            continue
          }
          to = ahead
        case .stumpcap:
          guard isLit, let facing = c.facing else { continue }
          let ahead = c.tile.stepped(facing)
          guard next.canEnter(.stumpcap, ahead) else {
            note(.bumped(c.id))
            continue
          }
          to = ahead
        case .emberwick where c.heat != .glowing:
          let heat: Heat = isLit ? (c.heat == .cold ? .warm : .glowing) : .cold
          if heat == c.heat { continue }
          next.creatures[i].heat = heat
          note(heat == .glowing ? .ignited(c.id) : heat == .warm ? .warmed(c.id) : .cooled(c.id))
          continue
        case .emberwick: to = next.greedy(c, toward: next.wren)
        case .moth, .gloamling: to = smothered ? nil : next.greedy(c, toward: next.lantern.tile)
        case .beetle: to = smothered || isLit ? nil : next.greedy(c, toward: next.lantern.tile)
        case .whelk: to = smothered || isLit ? nil : next.greedy(c, toward: next.lantern.tile, away: true)
        }
        guard let to else { continue }
        note(.moved(c.id, from: c.tile, to: to))
        let at = index(to)
        if c.species == .moth, cave.terrain[at] == .puddle, !next.bridges.contains(at) {
          // Settled for good. Its place in the list goes after the phase; until then it stands nowhere.
          next.creatures[i].tile = Tile(-1, -1)
          next.bridges.insert(at)
          settled.append(i)
          note(.settled(c.id, to))
        } else {
          next.creatures[i].tile = to
        }
      }
    }

    // Phase 4: Light B, the light the position keeps.
    if !settled.isEmpty {
      let gone = Set(settled)
      let kept = next.creatures.indices.filter { !gone.contains($0) }.map { next.creatures[$0] }
      let all = next.creatures
      next.creatures = kept
      next.lit = next.light(kept)
      if recording { next.noteLight(order.filter { !gone.contains($0) }, before: self, after: all) }
    } else {
      next.lit = next.light(next.creatures)
      if recording { next.noteLight(order, before: self, after: next.creatures) }
    }

    // Phase 5: roots and gates.
    for channel in cave.channels {
      let open = isOpen(channel, next.creatures, next.lit)
      if open != isGateOpen(channel) {
        next.openGates ^= 1 << channel.index
        note(.gate(channel, open: open))
      }
    }

    // Phase 6: the goal. A bud lit in Light B blooms and stays so; only a new bloom can solve the level.
    let fresh = (cave.budSet & next.lit) - bloom
    if !fresh.isEmpty {
      next.bloom = bloom | fresh
      if recording { for i in fresh.indexes { next.events.append(.bloomed(tile(i))) } }
      if next.bloom == cave.budSet {
        next.solved = true
        note(.solved)
      }
    }

    // Phase 7: the creep.
    if cave.creep, !next.solved { next.creepOn(recording: recording) }
    return next
  }

  private func tile(_ index: Int) -> Tile { Tile(index % cave.width, index / cave.width) }

  /// The greedy step of the chasers: sideways first, else up or down, else stay (SPEC section 3).
  private func greedy(_ c: Creature, toward goal: Tile, away: Bool = false) -> Tile? {
    let sign = away ? -1 : 1
    let hx = (goal.x - c.tile.x).signum() * sign
    let vy = (goal.y - c.tile.y).signum() * sign
    if hx != 0 {
      let side = Tile(c.tile.x + hx, c.tile.y)
      if canEnter(c.species, side) { return side }
    }
    if vy != 0 {
      let up = Tile(c.tile.x, c.tile.y + vy)
      if canEnter(c.species, up) { return up }
    }
    return nil
  }

  /// The events of creatures whose light changed between the last position's light and this one's.
  private mutating func noteLight(_ order: [Int], before: GameState, after: [Creature]) {
    for i in order {
      let c0 = before.creatures[i]
      if c0.species == .moth || c0.species == .emberwick || c0.species == .gloamling { continue }
      let was = before.lit.contains(index(c0.tile))
      let now = lit.contains(index(after[i].tile))
      if was == now { continue }
      switch c0.species {
      case .beetle: if now { events.append(.glinted(c0.id)) }
      case .whelk: events.append(now ? .hid(c0.id) : .emerged(c0.id))
      case .newt: events.append(now ? .slept(c0.id) : .woke(c0.id))
      default: events.append(now ? .woke(c0.id) : .slept(c0.id))
      }
    }
  }

  /// In an encounter every dark floor tile beside the Hush, with no creature and no planted lantern on it, turns to
  /// Hush, all at once (SPEC section 17). If one of them is Wren's, Wren is caught.
  private mutating func creepOn(recording: Bool) {
    let hush = allHush
    var candidates = cave.floors - hush
    candidates = candidates - lit
    for c in creatures { candidates = candidates - TileSet(index(c.tile)) }
    if !lantern.carried { candidates = candidates - TileSet(index(lantern.tile)) }
    var fresh = TileSet()
    for i in candidates.indexes {
      let t = tile(i)
      if !((cross(t) - TileSet(i)) & hush).isEmpty { fresh.insert(i) }
    }
    if fresh.isEmpty { return }
    crept = crept | fresh
    if recording { events.append(.crept(fresh.indexes.map(tile))) }
    if fresh.contains(index(wren)) {
      caught = true
      if recording { events.append(.caught(wren)) }
    }
  }

  // MARK: The position's name

  /// What makes two positions the same one (SPEC section 7): not the turn, the events or the creature ids.
  public struct Key: Hashable, Sendable {
    let wren: Int
    let lantern: Int
    let bloom: TileSet
    let bridges: TileSet
    let crept: TileSet
    let caught: Bool
    let creatures: [UInt16]
  }

  public var key: Key {
    let mode = lantern.carried ? 1 : lantern.beam.map { 2 + $0.index } ?? 0
    var codes = creatures.map { c -> UInt16 in
      let kind: Int
      switch c.species {
      case .moth: kind = 0
      case .whelk: kind = 1
      case .stumpcap: kind = 2 + (c.facing?.index ?? 0)
      case .newt: kind = 6 + (c.facing?.index ?? 0)
      case .emberwick: kind = 10 + c.heat.rawValue
      case .gloamling: kind = 13
      case .beetle: kind = c.shell == .slash ? 14 : 15
      }
      return UInt16(index(c.tile) * 32 + kind)
    }
    if codes.count > 1 { codes.sort() }
    return Key(
      wren: index(wren), lantern: index(lantern.tile) * 6 + mode, bloom: bloom, bridges: bridges, crept: crept,
      caught: caught, creatures: codes)
  }
}

// MARK: - Reading a level (SPEC section 6)

extension GameState {
  /// The level's opening position. Throws when the map breaks the format.
  public init(_ level: LevelDefinition) throws {
    func fail(_ message: String) -> LevelError { LevelError(message: "Level \(level.id): \(message)") }

    let rows = level.map.map(Array.init)
    guard let first = rows.first else { throw fail("map must be a non-empty array of strings") }
    let h = rows.count
    let w = first.count
    if w == 0 { throw fail("map rows must not be empty") }
    for (y, row) in rows.enumerated() where row.count != w {
      throw fail("map row \(y) is \(row.count) wide, row 0 is \(w) wide")
    }
    if w > Cave.maxWidth { throw fail("map is \(w) columns wide, the most is \(Cave.maxWidth)") }
    if h > Cave.maxHeight { throw fail("map is \(h) rows tall, the most is \(Cave.maxHeight)") }

    var under: [Tile: Character] = [:]
    for (key, value) in level.under ?? [:] {
      let parts = key.split(separator: ",", omittingEmptySubsequences: false).compactMap { Int($0) }
      guard parts.count == 2, key == "\(parts[0]),\(parts[1])" else { throw fail("under key '\(key)' is not 'x,y'") }
      let at = Tile(parts[0], parts[1])
      guard at.x >= 0, at.y >= 0, at.x < w, at.y < h else { throw fail("under key '\(key)' is outside the map") }
      guard value.count == 1, let ch = value.first, Terrain(ch) != nil else {
        throw fail("under['\(key)'] is '\(value)', which is not a terrain character")
      }
      let shown = rows[at.y][at.x]
      if Terrain(shown) != nil {
        throw fail("under['\(key)'] has nothing standing on it: the map shows terrain '\(shown)' there")
      }
      under[at] = ch
    }

    var terrain: [Terrain] = []
    var creatures: [Creature] = []
    var counters: [Species: Int] = [:]
    var wrens: [Tile] = []
    var lanterns: [Tile] = []
    for y in 0..<h {
      for x in 0..<w {
        let ch = rows[y][x]
        if let t = Terrain(ch) {
          terrain.append(t)
          continue
        }
        let at = Tile(x, y)
        terrain.append(under[at].flatMap(Terrain.init) ?? .floor)
        if ch == "W" {
          wrens.append(at)
        } else if ch == "L" {
          lanterns.append(at)
        } else if let species = Species.allCases.first(where: { $0.mapCharacters.contains(ch) }) {
          counters[species, default: 0] += 1
          var c = Creature(species: species, number: counters[species] ?? 1, tile: at)
          switch species {
          case .stumpcap: c.facing = ["^": .north, ">": .east, "v": .south, "<": .west][ch]
          case .newt: c.facing = ["n": .north, "e": .east, "s": .south, "w": .west][ch]
          case .beetle: c.shell = ch == "/" ? .slash : .backslash
          default: break
          }
          creatures.append(c)
        } else {
          throw fail("unknown map character '\(ch)' at \(x),\(y)")
        }
      }
    }
    if wrens.count != 1 { throw fail("the map needs exactly one Wren ('W'), found \(wrens.count)") }
    if level.isEncounter, !terrain.contains(.hush) {
      throw fail("a Gloam encounter (gloam: true) needs at least one Hush tile (H)")
    }
    if lanterns.count > 1 { throw fail("the map may have at most one planted lantern ('L'), found \(lanterns.count)") }

    // Nothing may start where the terrain table and the planting rule say it can never be.
    func check(_ what: String, _ at: Tile, _ allowed: (Terrain) -> Bool) throws {
      let t = terrain[at.y * w + at.x]
      if t == .floor || t.isRoot || allowed(t) { return }
      let why = what == "Wren" && t == .hush ? " without the lantern in hand" : ""
      throw fail("\(what) cannot start on '\(under[at] ?? ".")' at \(at.x),\(at.y)\(why)")
    }
    let wren = wrens[0]
    try check("Wren", wren) { $0.isGate || ($0 == .hush && lanterns.isEmpty) }
    if let planted = lanterns.first { try check("the planted lantern", planted) { _ in false } }
    for c in creatures { try check(c.species.name, c.tile) { $0.isGate } }

    self.cave = Cave(width: w, height: h, terrain: terrain, shutter: level.hasShutter, creep: level.isEncounter)
    self.wren = wren
    self.lantern = lanterns.first.map { Lantern(tile: $0, carried: false) } ?? Lantern(tile: wren, carried: true)
    self.creatures = creatures
    // Phases 4 to 6 run once: a bud lit at the start is already in bloom.
    lit = light(creatures)
    for channel in cave.channels where isOpen(channel, creatures, lit) { openGates |= 1 << channel.index }
    bloom = cave.budSet & lit
    solved = !cave.buds.isEmpty && bloom == cave.budSet
  }
}
