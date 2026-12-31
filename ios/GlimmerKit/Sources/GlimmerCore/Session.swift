// One attempt at one level: the position, the undo stack, Wren's facing and the hint count (SPEC sections 17 and 23).

public struct StarMarks: Equatable, Sendable {
  public var solved: Bool
  public var par: Bool
  public var critter: Bool
  public var stars: Int { (solved ? 1 : 0) + (par ? 1 : 0) + (critter ? 1 : 0) }
}

public struct Session: Sendable {
  private struct Entry: Sendable {
    let state: GameState
    let facing: Direction
    let hints: Int
  }

  public enum LanternUse: Equatable, Sendable { case plant, pickUp, aim, open }

  public let level: LevelDefinition
  public let start: GameState
  public private(set) var state: GameState
  public private(set) var facing = Direction.south
  public var hints = 0
  public let critter: Tile?
  /// The hidden critter was found, on this visit or before. Undo never takes it back.
  public private(set) var found: Bool
  private var history: [Entry] = []

  public init(_ level: LevelDefinition, found: Bool = false) throws {
    self.level = level
    start = try GameState(level)
    state = start
    critter = level.critterTile
    self.found = found && critter != nil
  }

  public var canUndo: Bool { !history.isEmpty }
  private var isAtStart: Bool { state.turn == 0 }

  /// Plays a turn. nil when it is not allowed: then nothing changes, except that Wren turns to face that way.
  public mutating func act(_ action: Action) -> GameState? {
    let before = facing
    if let dir = action.direction { facing = dir }
    guard let next = state.step(action) else { return nil }
    history.append(Entry(state: state, facing: before, hints: hints))
    state = next
    return next
  }

  @discardableResult
  public mutating func undo() -> Bool {
    guard let entry = history.popLast() else { return false }
    state = entry.state
    facing = entry.facing
    // Stepping back never hands a hint back; undoing a restart brings the earlier attempt's count along.
    hints = max(hints, entry.hints)
    return true
  }

  /// After a catch: steps back up to n moves, never past the start of this attempt.
  @discardableResult
  public mutating func rewind(_ n: Int) -> Int {
    var back = 0
    while back < n, !isAtStart, undo() { back += 1 }
    return back
  }

  /// Back to the opening position. The restart itself can be undone. A fresh attempt starts with no hints used.
  @discardableResult
  public mutating func restart() -> Bool {
    if isAtStart && history.isEmpty { return false }
    history.append(Entry(state: state, facing: facing, hints: hints))
    state = start
    facing = .south
    hints = 0
    return true
  }

  /// What the lantern button, and tapping Wren, does now; nil when it does nothing.
  public var lanternUse: LanternUse? {
    guard let next = state.step(.lantern), let event = next.events.first else { return state.lantern.carried ? .plant : nil }
    switch event {
    case .planted: return .plant
    case .pickedUp: return .pickUp
    case .aimed(_, let dir): return dir == nil ? .open : .aim
    default: return nil
    }
  }

  public var canUseLantern: Bool { state.step(.lantern) != nil }

  /// The shortest walk for Wren over tiles that are open right now: empty when already there, nil when there is no way.
  public func path(to goal: Tile) -> [Direction]? {
    if goal == state.wren { return [] }
    guard state.canWrenEnter(goal) else { return nil }
    var via: [Tile: (from: Tile, dir: Direction)] = [:]
    var queue = [state.wren]
    var head = 0
    while head < queue.count {
      let at = queue[head]
      head += 1
      if at == goal { break }
      for dir in Direction.allCases {
        let next = at.stepped(dir)
        if next == state.wren || via[next] != nil || !state.canWrenEnter(next) { continue }
        via[next] = (at, dir)
        queue.append(next)
      }
    }
    guard via[goal] != nil else { return nil }
    var path: [Direction] = []
    var at = goal
    while let step = via[at] {
      path.append(step.dir)
      at = step.from
    }
    return path.reversed()
  }

  /// The hidden critter peeks out while its tile is lit.
  public var critterShows: Bool { critter.map(state.isLit) ?? false }

  /// A tap on the critter while it shows sketches it. Not a move. True when it was found just now.
  public mutating func sketch() -> Bool {
    if found || !critterShows { return false }
    found = true
    return true
  }

  public var marks: StarMarks {
    StarMarks(
      solved: state.solved, par: state.solved && (level.par.map { state.turn <= $0 } ?? true), critter: state.solved && found)
  }
}
