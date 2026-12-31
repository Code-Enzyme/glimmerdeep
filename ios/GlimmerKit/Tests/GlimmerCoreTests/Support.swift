import Foundation
import Testing

@testable import GlimmerCore

/// What the web game answers, written by tools/ios-export.mjs.
func fixture<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
  let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
  return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
}

let content = GameContent.shared

func anyLevel(_ id: String) -> LevelDefinition? { content.level(id: id) ?? content.daily.first { $0.id == id } }

func level(_ map: String..., feature: String = "", under: [String: String]? = nil, shutter: Bool = false, gloam: Bool = false) throws -> GameState {
  try GameState(LevelDefinition(id: "test", feature: feature, map: map, under: under, shutter: shutter, gloam: gloam))
}

extension GameState {
  /// Plays a string of actions, all of which must be allowed.
  func playing(_ actions: String) throws -> GameState {
    var state = self
    for a in actions {
      let action = try #require(Action(rawValue: String(a)))
      state = try #require(state.step(action))
    }
    return state
  }
}

func actions(_ moves: String) -> [Action] { moves.compactMap { Action(rawValue: String($0)) } }

/// The same two FNV-1a hashes as the export.
struct Hash {
  private var a: UInt32 = 0x811c_9dc5
  private var b: UInt32 = 0x0100_0193

  mutating func add(_ text: String) {
    for byte in (text + "\n").utf8 {
      a = (a ^ UInt32(byte)) &* 0x0100_0193
      b = (b ^ UInt32(byte)) &* 0x0100_0197
    }
  }

  var hex: String { [a, b].map { v in String(repeating: "0", count: 8 - String(v, radix: 16).count) + String(v, radix: 16) }.joined() }
}

/// A position and what made it, in the export's own words.
func positionLine(_ s: GameState) -> String {
  func at(_ t: Tile) -> String { "\(t.x),\(t.y)" }
  func terrain(_ t: Terrain) -> String {
    switch t {
    case .wall: "#"
    case .floor: "."
    case .puddle: "~"
    case .bridge: "="
    case .bud: "G"
    case .hush: "H"
    case .crystal: "*"
    case .root(let c): c.rawValue.lowercased()
    case .gate(let c): c.rawValue
    }
  }
  func said(_ e: Event) -> String {
    switch e {
    case .wrenMoved(let from, let to): "move wren \(at(from))>\(at(to))"
    case .planted(let t): "plant \(at(t))"
    case .pickedUp(let t): "pickup \(at(t))"
    case .aimed(let t, let dir): "aim \(at(t)) \(dir?.rawValue ?? "-")"
    case .waited: "wait"
    case .moved(let id, let from, let to): "move \(id) \(at(from))>\(at(to))"
    case .settled(let id, let t): "settle \(id) \(at(t))"
    case .bumped(let id): "bump \(id)"
    case .turned(let id, let dir): "turn \(id) \(dir.rawValue)"
    case .warmed(let id): "warm \(id)"
    case .cooled(let id): "cool \(id)"
    case .ignited(let id): "ignite \(id)"
    case .hid(let id): "hide \(id)"
    case .emerged(let id): "emerge \(id)"
    case .woke(let id): "wake \(id)"
    case .slept(let id): "sleep \(id)"
    case .glinted(let id): "glint \(id)"
    case .gate(let c, let open): "gate \(c.rawValue) \(open ? 1 : 0)"
    case .bloomed(let t): "bud \(at(t))"
    case .solved: "solved"
    case .crept(let tiles): "creep \(tiles.map(at).joined(separator: " "))"
    case .caught(let t): "caught \(at(t))"
    }
  }
  let creatures = s.creatures.map { c in
    let dir = c.facing?.rawValue ?? c.shell?.rawValue ?? "-"
    return "\(c.id)@\(at(c.tile))\(dir)\(c.species == .emberwick ? String(c.heat.rawValue) : "-")"
  }
  let fields: [String] = [
    "t\(s.turn)", "W\(at(s.wren))",
    "L\(at(s.lantern.tile))\(s.lantern.carried ? "c" : s.lantern.beam?.rawValue ?? "p")",
    creatures.joined(separator: " "),
    s.allTiles.map { terrain(s.terrain(at: $0)) }.joined(),
    s.allTiles.map { s.isLit($0) ? "1" : "0" }.joined(),
    s.channels.map { "\($0.rawValue)\(s.isGateOpen($0) ? 1 : 0)" }.joined(),
    s.buds.map { s.isInBloom($0) ? "1" : "0" }.joined(),
    s.beamPath().map { $0.map(at).joined(separator: " ") } ?? "-",
    "\(s.solved ? 1 : 0)\(s.caught ? 1 : 0)",
    s.events.map(said).joined(separator: "; "),
  ]
  return fields.joined(separator: "|")
}

func wordLines(_ s: GameState, par: Int?) -> String {
  let previews = s.creatures.map { c in
    Preview(s, creature: c.id).map { "\($0.text)\($0.to.map { "\($0.x),\($0.y)" } ?? "-")" } ?? "-"
  }
  return [
    BoardTalk.describe(s, par: par).joined(separator: " "),
    s.turn > 0 ? BoardTalk.describeTurn(s) : BoardTalk.describeBack(s, restarted: true),
    BoardTalk.describeBack(s, restarted: false),
    Action.allCases.map { BoardTalk.describeRefusal(s, $0) }.joined(separator: "/"),
    previews.joined(separator: "/"),
    s.allTiles.map { s.cardKind(at: $0) ?? "-" }.joined(separator: " "),
  ].joined(separator: "|")
}

/// `#expect` for calls that change what they are called on, which the macro cannot take apart.
func check(_ ok: Bool, _ comment: Comment? = nil, at place: SourceLocation = #_sourceLocation) {
  #expect(ok, comment, sourceLocation: place)
}
