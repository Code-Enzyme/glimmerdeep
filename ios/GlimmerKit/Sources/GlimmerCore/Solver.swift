// Breadth-first search over the rules (SPEC section 7): hints, the Workshop's check and the level check use it. The
// Swift twin of src/solver.js, with the same order, so the two find the same solution.

public struct Solution: Equatable, Sendable {
  public var solved: Bool
  public var moves: [Action]
  /// How many different positions were reached.
  public var explored: Int
  /// True when everything reachable was searched without a solution, which proves there is none.
  public var exhausted: Bool
}

public enum Solver {
  public static let defaultLimit = 300_000

  private struct Link {
    let parent: Int32
    let action: Action
  }

  /// The shortest solution from a position. Among equally short ones, the one that uses earlier actions first.
  public static func solve(_ start: GameState, limit: Int = defaultLimit, actions: [Action] = Action.allCases) -> Solution {
    if start.solved { return Solution(solved: true, moves: [], explored: 1, exhausted: false) }
    var explored = 1
    let found = search(start, limit: limit, actions: actions, explored: &explored) { $0.solved }
    switch found {
    case .found(let moves): return Solution(solved: true, moves: moves, explored: explored, exhausted: false)
    case .exhausted: return Solution(solved: false, moves: [], explored: explored, exhausted: true)
    case .stopped: return Solution(solved: false, moves: [], explored: explored, exhausted: false)
    }
  }

  /// The shortest actions after which a tile is lit, or nil when none were found (SPEC section 23).
  public static func lightRoute(_ start: GameState, to tile: Tile, limit: Int = defaultLimit) -> [Action]? {
    if start.isLit(tile) { return [] }
    var explored = 1
    if case .found(let moves) = search(start, limit: limit, actions: Action.allCases, explored: &explored, until: { $0.isLit(tile) }) {
      return moves
    }
    return nil
  }

  private enum Outcome {
    case found([Action]), exhausted, stopped
  }

  /// A position where the Hush caught Wren is a dead end and is not counted; a solved one is not expanded.
  private static func search(
    _ start: GameState, limit: Int, actions: [Action], explored: inout Int, until goal: (GameState) -> Bool
  ) -> Outcome {
    var seen: Set<GameState.Key> = [start.key]
    var layer = [(state: start, link: Int32(-1))]
    var links: [Link] = []
    while !layer.isEmpty {
      var next: [(state: GameState, link: Int32)] = []
      for (state, link) in layer {
        for action in actions {
          guard let after = state.advance(action, recording: false), !after.caught else { continue }
          if goal(after) {
            var moves = [action]
            var at = link
            while at >= 0 {
              moves.append(links[Int(at)].action)
              at = links[Int(at)].parent
            }
            explored = seen.count
            return .found(moves.reversed())
          }
          if after.solved { continue }
          let key = after.key
          if seen.contains(key) { continue }
          if seen.count >= limit {
            explored = seen.count
            return .stopped
          }
          seen.insert(key)
          links.append(Link(parent: link, action: action))
          next.append((after, Int32(links.count - 1)))
        }
      }
      layer = next
    }
    explored = seen.count
    return .exhausted
  }
}
