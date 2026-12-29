// A level's guided steps on a player's first visit (SPEC section 12).

public struct Tutorial: Sendable {
  /// Moves past par before the "Stuck?" nudge.
  public static let stuckAfter = 6

  public let steps: [TutorialStep]
  public private(set) var index = 0

  public init(_ steps: [TutorialStep]?) { self.steps = steps ?? [] }

  public var isDone: Bool { index >= steps.count }

  /// The step to show now; nil when the tutorial is over or the step waits for its `when`.
  public func current(_ state: GameState) -> TutorialStep? {
    if isDone { return nil }
    let step = steps[index]
    if step.when == "planted", state.lantern.carried { return nil }
    if step.when == "carried", !state.lantern.carried { return nil }
    return step
  }

  /// After every legal action. Finishes at most one step; true when it did. A hidden step can be finished too, by
  /// planting and picking up in one go.
  @discardableResult
  public mutating func advance(_ state: GameState) -> Bool {
    if isDone || steps[index].card != nil || !finishes(steps[index], state) { return false }
    index += 1
    return true
  }

  public mutating func cardClosed() { if !isDone, steps[index].card != nil { index += 1 } }

  /// Restart: back to the first step that is not a card. An ended tutorial stays ended.
  public mutating func restart() {
    if isDone { return }
    index = min(index, steps.firstIndex { $0.card == nil } ?? steps.count)
  }

  public mutating func end() { index = steps.count }

  private func finishes(_ step: TutorialStep, _ state: GameState) -> Bool {
    if step.until == "move" { return true }
    if step.until == "arrive" {
      guard case .tile(let x, let y) = step.point else { return false }
      return state.wren == Tile(x, y)
    }
    return state.events.contains { event in
      switch (step.until, event) {
      case ("step", .wrenMoved), ("plant", .planted), ("pickup", .pickedUp), ("wait", .waited), ("settle", .settled),
        ("hide", .hid), ("wake", .woke), ("sleep", .slept), ("turn", .turned), ("ignite", .ignited), ("aim", .aimed),
        ("glint", .glinted), ("gate", .gate(_, open: true)), ("bud", .bloomed), ("creep", .crept), ("solved", .solved):
        true
      default: false
      }
    }
  }

  // MARK: What a step points at

  public enum Target: Equatable, Sendable {
    case wren(Tile)
    case creature(String, Tile)
    case tile(Tile)
    case button(String)

    public var tile: Tile? {
      switch self {
      case .wren(let t), .creature(_, let t), .tile(let t): t
      case .button: nil
      }
    }
  }

  static let buttons = ["plant", "wait", "undo", "hint"]

  public static func target(_ point: TutorialStep.Point?, _ state: GameState) -> Target? {
    switch point {
    case nil: return nil
    case .tile(let x, let y): return .tile(Tile(x, y))
    case .named(let name):
      if buttons.contains(name) { return .button(name) }
      if let species = Species(rawValue: name) {
        let first = state.creatures.filter { $0.species == species }.min { ($0.tile.y, $0.tile.x) < ($1.tile.y, $1.tile.x) }
        return first.map { .creature($0.id, $0.tile) }
      }
      switch name {
      case "wren": return .wren(state.wren)
      case "lantern": return state.lantern.carried ? nil : .tile(state.lantern.tile)
      case "bud": return state.buds.first { !state.isInBloom($0) }.map(Target.tile)
      case "root": return firstTerrain(state, \.isRoot)
      case "gate": return firstTerrain(state, \.isGate)
      default: return nil
      }
    }
  }

  private static func firstTerrain(_ state: GameState, _ test: (Terrain) -> Bool) -> Target? {
    state.allTiles.first { test(state.terrain(at: $0)) }.map(Target.tile)
  }
}

extension GameState {
  /// Every tile, in reading order.
  public var allTiles: [Tile] { (0..<height).flatMap { y in (0..<width).map { Tile($0, y) } } }
}
