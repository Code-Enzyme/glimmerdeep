// The board in words, for VoiceOver and Board talk (SPEC section 28), the line under a held creature (section 21), and
// which field note a tile opens (section 8). Places are counted from Wren; lists go nearest first, then in reading order.
import Foundation

public enum BoardTalk {
  private static let numbers = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

  private static func word(_ n: Int) -> String { numbers.indices.contains(n) ? numbers[n] : String(n) }
  private static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
  private static func withArticle(_ name: String) -> String { ("AEIOU".contains(name.prefix(1)) ? "an " : "a ") + name }

  /// "two tiles north", "three tiles south and one west", "here"
  public static func place(_ tile: Tile, from wren: Tile) -> String {
    let dx = tile.x - wren.x
    let dy = tile.y - wren.y
    var parts: [(Int, String)] = []
    if dy != 0 { parts.append((abs(dy), dy < 0 ? "north" : "south")) }
    if dx != 0 { parts.append((abs(dx), dx < 0 ? "west" : "east")) }
    guard let first = parts.first else { return "here" }
    var text = "\(word(first.0)) \(first.0 == 1 ? "tile" : "tiles") \(first.1)"
    if parts.count > 1 { text += " and \(word(parts[1].0)) \(parts[1].1)" }
    return text
  }

  private static func nearestFirst<T>(_ state: GameState, _ things: [T], _ tile: (T) -> Tile) -> [T] {
    things.sorted { a, b in
      let (l, r) = (tile(a), tile(b))
      return (l.distance(to: state.wren), l.y, l.x) < (r.distance(to: state.wren), r.y, r.x)
    }
  }

  private static func places(_ state: GameState, _ tiles: [Tile]) -> String {
    nearestFirst(state, tiles) { $0 }.map { place($0, from: state.wren) }.joined(separator: "; ")
  }

  private static func tiles(_ state: GameState, _ test: (Terrain) -> Bool) -> [Tile] {
    state.allTiles.filter { test(state.terrain(at: $0)) }
  }

  private static func side(_ state: GameState, _ tile: Tile) -> String {
    if let c = state.creature(at: tile) { return withArticle(c.species.name) }
    if !state.lantern.carried, state.lantern.tile == tile { return "the lantern" }
    switch state.terrain(at: tile) {
    case .floor, .bridge: return "open"
    case .puddle: return "a puddle"
    case .bud: return "a bud"
    case .hush: return "the Hush"
    case .crystal: return "crystal"
    case .root(let c): return "root \(c.rawValue)"
    case .gate(let c): return "gate \(c.rawValue), \(state.isGateOpen(c) ? "open" : "shut")"
    case .wall: return "wall"
    }
  }

  /// "Wall to the north and west, open to the east, a puddle to the south." or "Open all round."
  public static func sides(_ state: GameState) -> String {
    var groups: [(what: String, sides: [String])] = []
    for dir in Direction.allCases {
      let what = side(state, state.wren.stepped(dir))
      if let i = groups.firstIndex(where: { $0.what == what }) {
        groups[i].sides.append(dir.word)
      } else {
        groups.append((what, [dir.word]))
      }
    }
    if groups.count == 1 { return "\(capital(groups[0].what)) all round." }
    let said = groups.map { group -> String in
      let last = group.sides[group.sides.count - 1]
      let others = group.sides.dropLast().joined(separator: ", ")
      return "\(group.what) to the \(others.isEmpty ? last : "\(others) and \(last)")"
    }
    return capital(said.joined(separator: ", ")) + "."
  }

  private static func lantern(_ state: GameState) -> [String] {
    if state.isSmothered { return ["Wren carries the lantern in the Hush.", "It is smothered."] }
    var out: [String] = []
    if state.lantern.carried {
      out.append("Wren carries the lantern.")
    } else {
      out.append("The lantern stands \(place(state.lantern.tile, from: state.wren)).")
      if let beam = state.lantern.beam { out.append("It shines a beam \(beam.word).") }
    }
    if !state.isLit(state.lantern.tile) { out.append("Its light is out.") }
    return out
  }

  private static func buds(_ state: GameState) -> [String] {
    let left = state.buds.filter { !state.isInBloom($0) }
    if left.isEmpty { return ["Every bud is in bloom."] }
    var out = ["\(capital(word(left.count))) \(left.count == 1 ? "bud" : "buds") to light: \(places(state, left))."]
    let bloomed = state.buds.count - left.count
    if bloomed > 0 { out.append("\(capital(word(bloomed))) in bloom.") }
    return out
  }

  private static func condition(_ state: GameState, _ c: Creature) -> [String] {
    let lit = state.isLit(c.tile)
    let facing = "facing \(c.facing?.word ?? "south")"
    switch c.species {
    case .moth: return [lit ? "in the light" : "in the dark"]
    case .whelk: return [lit ? "hiding in its shell" : "in the dark"]
    case .stumpcap: return [facing, lit ? "awake" : "asleep"]
    case .newt: return [facing, lit ? "dozing" : "wandering"]
    case .emberwick: return [c.heat == .cold ? "cold" : c.heat == .warm ? "warm" : "glowing"]
    case .gloamling: return []
    case .beetle: return [c.shell == .slash ? "mirror leaning right" : "mirror leaning left", lit ? "in the light" : "in the dark"]
    }
  }

  /// The whole board, one sentence an entry.
  public static func describe(_ state: GameState, par: Int? = nil) -> [String] {
    var out = [par.map { "Move \(state.turn), par \($0)." } ?? "Move \(state.turn)."]
    out += lantern(state)
    out.append(sides(state))
    out += buds(state)
    for c in nearestFirst(state, state.creatures, \.tile) {
      out.append(([c.species.name, place(c.tile, from: state.wren)] + condition(state, c)).joined(separator: ", ") + ".")
    }
    let puddles = tiles(state) { $0 == .puddle }
    if !puddles.isEmpty { out.append("\(puddles.count == 1 ? "A puddle" : "Puddles"): \(places(state, puddles)).") }
    let bridges = tiles(state) { $0 == .bridge }
    if !bridges.isEmpty { out.append("\(bridges.count == 1 ? "A bridge" : "Bridges"): \(places(state, bridges)).") }
    for channel in state.channels {
      let name = channel.rawValue
      let gates = tiles(state) { $0 == .gate(channel) }
      let roots = tiles(state) { $0 == .root(channel) }
      if !gates.isEmpty { out.append("Gate \(name), \(state.isGateOpen(channel) ? "open" : "shut"): \(places(state, gates)).") }
      if !roots.isEmpty { out.append("Root \(name): \(places(state, roots)).") }
    }
    if state.isEncounter, let nearest = nearestFirst(state, tiles(state) { $0 == .hush }, { $0 }).first {
      out.append("The Hush is closest \(place(nearest, from: state.wren)).")
    }
    return out
  }

  private static let verbs: [Species: String] = [
    .moth: "flies", .whelk: "creeps", .stumpcap: "marches", .newt: "wanders", .emberwick: "follows", .gloamling: "drifts",
    .beetle: "crawls",
  ]

  // An id carries its species letter, so a moth that has just settled can still be named.
  private static func species(_ id: String) -> Species? { Species(rawValue: String(id.prefix(1))) }

  static func heading(from: Tile, to: Tile) -> Direction {
    to.x > from.x ? .east : to.x < from.x ? .west : to.y > from.y ? .south : .north
  }

  /// One move's line, from the events of the position it made.
  public static func describeTurn(_ next: GameState) -> String {
    var out: [String] = []
    var bloomed = false
    var skip = false
    for (i, event) in next.events.enumerated() {
      if skip {
        skip = false
        continue
      }
      let name = event.creature.flatMap(species)?.name ?? "Something"
      switch event {
      case .wrenMoved(let from, let to): out.append("Wren steps \(heading(from: from, to: to).word).")
      case .planted: out.append("Wren plants the lantern.")
      case .pickedUp: out.append("Wren picks up the lantern.")
      case .aimed(_, let dir): out.append(dir.map { "Wren aims the lantern \($0.word)." } ?? "Wren opens the lantern's shutter.")
      case .waited: out.append("Wren waits.")
      case .moved(let id, _, let to):
        if i + 1 < next.events.count, case .settled(id, let at) = next.events[i + 1] {
          out.append("\(name) lands in the puddle \(place(at, from: next.wren)) and makes a bridge.")
          skip = true
        } else {
          out.append("\(name) \(species(id).flatMap { verbs[$0] } ?? "moves"), now \(place(to, from: next.wren)).")
        }
      case .settled: break
      case .bumped: out.append("\(name) is blocked.")
      case .hid: out.append("\(name) hides in its shell.")
      case .emerged: out.append("\(name) comes out.")
      case .woke: out.append("\(name) wakes.")
      case .slept(let id): out.append(species(id) == .newt ? "\(name) dozes off." : "\(name) falls asleep.")
      case .turned(_, let dir): out.append("\(name) turns to face \(dir.word).")
      case .warmed: out.append("\(name) warms.")
      case .cooled: out.append("\(name) cools.")
      case .ignited: out.append("\(name) catches and glows.")
      case .glinted: out.append("\(name) catches the light.")
      case .gate(let channel, let open): out.append("Gate \(channel.rawValue) \(open ? "opens" : "shuts").")
      case .bloomed:
        bloomed = true
        out.append("A bud blooms.")
      case .solved: break
      case .crept: out.append("The Hush creeps closer.")
      case .caught: out.append("The Hush catches Wren.")
      }
    }
    if next.solved {
      out.append("Every bud is in bloom.")
    } else if !next.caught {
      let left = next.buds.count - next.bloomCount
      if bloomed { out.append("\(capital(word(left))) \(left == 1 ? "bud" : "buds") to go.") }
      out.append(sides(next))
    }
    return out.joined(separator: " ")
  }

  /// Why an action was refused, or "" when it would not be.
  public static func describeRefusal(_ state: GameState, _ action: Action) -> String {
    if state.solved || state.caught { return "" }
    if action == .lantern {
      let lantern = state.lantern
      if lantern.carried {
        switch state.terrain(at: state.wren) {
        case .floor, .bridge, .root: return ""
        default: return "Can't plant the lantern here."
        }
      }
      let steps = lantern.tile.distance(to: state.wren)
      if steps == 0 || (steps == 1 && state.hasShutter) { return "" }
      return "The lantern is \(place(lantern.tile, from: state.wren))."
    }
    guard let dir = action.direction else { return "" }
    let to = state.wren.stepped(dir)
    let go = "Can't go \(dir.word): "
    if let c = state.creature(at: to) { return "\(go)\(withArticle(c.species.name)) is there." }
    switch state.terrain(at: to) {
    case .floor, .bridge, .root: return ""
    case .hush: return state.lantern.carried ? "" : "\(go)the Hush without the lantern."
    case .gate(let channel): return state.isGateOpen(channel) ? "" : "\(go)gate \(channel.rawValue) is shut."
    case .puddle: return "\(go)a puddle."
    case .bud: return "\(go)a bud."
    case .crystal: return "\(go)crystal."
    case .wall: return "\(go)wall."
    }
  }

  /// After an undo or a restart: where Wren stands now.
  public static func describeBack(_ state: GameState, restarted: Bool) -> String {
    "\(restarted ? "Back to the start." : "Back one move.") \(sides(state))"
  }
}

// MARK: - Hold to preview a creature (section 21)

public struct Preview: Equatable, Sendable {
  public var id: String
  public var from: Tile
  /// The tile it will step onto; nil when it stays put.
  public var to: Tile?
  public var text: String

  /// What a creature does on the next turn if Wren waits.
  public init?(_ state: GameState, creature id: String) {
    guard !state.solved, !state.caught, let c = state.creature(id: id), let next = state.step(.wait) else { return nil }
    let mine = next.events.filter { $0.creature == id }
    let verb: [Species: String] = [
      .moth: "flies", .whelk: "creeps", .stumpcap: "marches", .newt: "wanders", .gloamling: "drifts", .beetle: "crawls",
    ]
    var to: Tile?
    var words = Self.staying(state, c)
    events: for event in mine {
      switch event {
      case .moved(_, let start, let end):
        to = end
        let dir = BoardTalk.heading(from: start, to: end).word
        if c.species == .emberwick {
          words = "it follows Wren \(dir)."
        } else if mine.contains(where: { if case .settled = $0 { true } else { false } }) {
          words = "it \(verb[c.species] ?? "moves") \(dir) and settles in the puddle as a bridge."
        } else {
          words = "it \(verb[c.species] ?? "moves") \(dir)."
        }
        break events
      case .turned(_, let dir): words = "it is blocked and turns to face \(dir.word)."
      case .bumped: words = "it wakes but cannot step forward."
      case .warmed: words = "it warms up. One more lit turn and it catches."
      case .ignited: words = "it catches and starts to glow."
      case .cooled: words = "it cools off."
      default: continue events
      }
      break events
    }
    self.id = id
    from = c.tile
    self.to = to
    text = "If Wren waits, \(words)"
  }

  private static func staying(_ state: GameState, _ c: Creature) -> String {
    let lit = state.isLit(c.tile)
    switch c.species {
    case .whelk where lit: return "it stays hidden in its shell."
    case .stumpcap: return "it sleeps."
    case .newt: return "it dozes."
    case .emberwick: return c.heat == .glowing ? "it stays beside Wren." : "it stays cold."
    case .beetle where lit: return "it basks in the light."
    default: return state.isSmothered ? "it waits while the lantern is smothered." : "it stays where it is."
    }
  }
}

// MARK: - Field notes (section 8)

extension GameState {
  /// The rule card a hold on this tile opens: a key of `GameContent.cards`; nil for plain floor and walls.
  public func cardKind(at tile: Tile) -> String? {
    guard tile.x >= 0, tile.y >= 0, tile.x < width, tile.y < height else { return nil }
    if tile == wren { return "wren" }
    if let c = creature(at: tile) { return c.species.rawValue }
    if !lantern.carried, lantern.tile == tile { return hasShutter ? "A" : "lantern" }
    switch terrain(at: tile) {
    case .bud: return "bud"
    case .puddle, .bridge: return "puddle"
    case .hush: return isEncounter ? "H" : "hush"
    case .root: return "root"
    case .gate: return "gate"
    case .crystal: return "*"
    case .floor, .wall: return nil
    }
  }
}
