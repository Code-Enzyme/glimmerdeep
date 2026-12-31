// Hints in three steps (SPEC section 18): the key piece, the first move, the whole way.

public enum KeyPiece: Equatable, Sendable {
  case creature(String, Species, Tile)
  /// Where the lantern is next planted.
  case plant(Tile)
  /// The lantern's tile when it is next aimed.
  case aim(Tile)
  /// The first Glowbud not in bloom.
  case bud(Tile)

  public var tile: Tile {
    switch self {
    case .creature(_, _, let t), .plant(let t), .aim(let t), .bud(let t): t
    }
  }

  /// The status row's words.
  public var text: String {
    switch self {
    case .creature(_, let species, _): "Hint: think about the \(species.name)."
    case .plant: "Hint: think about where the lantern stands."
    case .aim: "Hint: think about which way the lantern shines."
    case .bud: "Hint: think about the way to the Glowbud."
    }
  }

  /// What to think about next, from what happens along `moves`. nil when there are no moves.
  public init?(_ state: GameState, moves: [Action], feature: String) {
    if moves.isEmpty { return nil }
    var firstBy: [Species: Creature] = [:]
    var first: Creature?
    var plant: Tile?
    var aim: Tile?
    var at = state
    for move in moves {
      guard let next = at.step(move) else { break }
      at = next
      for event in at.events {
        if let id = event.creature {
          guard let c = state.creature(id: id) else { continue }
          if firstBy[c.species] == nil { firstBy[c.species] = c }
          if first == nil { first = c }
        } else if case .planted(let tile) = event {
          plant = plant ?? tile
        } else if case .aimed(let tile, _) = event {
          aim = aim ?? tile
        }
      }
    }
    for f in feature {
      if let species = Species(rawValue: String(f)), let c = firstBy[species] {
        self = .creature(c.id, c.species, c.tile)
        return
      }
      if f == "L", let plant {
        self = .plant(plant)
        return
      }
      if f == "A", let aim {
        self = .aim(aim)
        return
      }
    }
    if let c = first {
      self = .creature(c.id, c.species, c.tile)
    } else if let plant {
      self = .plant(plant)
    } else {
      guard let bud = state.buds.first(where: { !state.isInBloom($0) }) ?? state.buds.first else { return nil }
      self = .bud(bud)
    }
  }
}

/// One paid hint: the way from where it was asked, and how far up its three steps the player has climbed.
public struct HintLadder: Sendable {
  public enum Step: Equatable, Sendable {
    case piece(KeyPiece)
    case move(Action)
    case way(Way)
  }

  public struct Way: Equatable, Sendable {
    /// How many moves of the way lie behind.
    public var index: Int
    public var total: Int
    public var rest: [Action]
    public var move: Action { rest[0] }
  }

  public enum Label: Equatable, Sendable { case more, shown }

  public let moves: [Action]
  public private(set) var tier = 0
  private let feature: String
  private let states: [GameState]
  private let keys: [GameState.Key]

  public init(_ start: GameState, moves: [Action], feature: String) {
    self.moves = moves
    self.feature = feature
    var states: [GameState] = []
    var at: GameState? = start
    for move in moves {
      guard let state = at else { break }
      states.append(state)
      at = state.step(move)
    }
    self.states = states
    keys = states.map(\.key)
  }

  /// How many moves of the way lie behind this position; nil when it is off the way, or solved.
  public func index(of state: GameState) -> Int? { state.solved ? nil : keys.firstIndex(of: state.key) }

  /// A press of Hint at this position: the next step to show, or nil off the way.
  public mutating func climb(_ state: GameState) -> Step? {
    guard let index = index(of: state) else { return nil }
    tier = min(tier + 1, 3)
    let rest = Array(moves[index...])
    switch tier {
    case 1: return KeyPiece(states[index], moves: rest, feature: feature).map(Step.piece)
    case 2: return .move(moves[index])
    default: return .way(Way(index: index, total: moves.count, rest: rest))
    }
  }

  /// The whole way as it stands from this position, once it is up.
  public func following(_ state: GameState) -> Way? {
    guard tier >= 3, let index = index(of: state) else { return nil }
    return Way(index: index, total: moves.count, rest: Array(moves[index...]))
  }

  /// The Hint button's second line here; nil off the way, where the next hint is a new one.
  public func label(_ state: GameState) -> Label? { index(of: state) == nil ? nil : tier < 3 ? .more : .shown }
}
