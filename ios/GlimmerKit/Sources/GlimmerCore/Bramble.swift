// Bramble, Wren's moth (SPEC section 31): when it shows, where it flies and how it reacts. Never a piece: only the board
// draws it. Positions are in tiles.
import Foundation

public struct Point2: Equatable, Sendable {
  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }

  public init(_ tile: Tile) { self.init(x: Double(tile.x), y: Double(tile.y)) }
}

public enum Bramble {
  public enum Reaction: Equatable, Sendable { case cheer, hide, happy }
  public enum Pose: Equatable, Sendable {
    case cheer, happy, shiver

    /// Seconds.
    public var duration: Double {
      switch self {
      case .cheer: 1.1
      case .happy: 0.52
      case .shiver: 0.32
      }
    }
  }

  /// Of a tile: smaller than any moth on the board.
  public static let size = 0.7
  /// Above and to the right of its spot, from the tile's centre.
  public static let perch = Point2(x: 0.32, y: -0.26)
  static let firstCavern = "1-1"
  private static let followTime = 0.12

  /// On the board once the first cavern is lit, unless it stays home.
  public static func isShown(_ save: Save) -> Bool { save.levels[firstCavern] != nil && save.settings.bramble }

  public static func reaction(to next: GameState) -> Reaction? {
    if next.caught { return .hide }
    if next.solved { return .cheer }
    let happy = next.events.contains { event in
      switch event {
      case .settled, .bloomed, .ignited, .gate(_, open: true): true
      default: false
      }
    }
    return happy ? .happy : nil
  }

  /// The drift round its spot at time t (seconds): a small figure of eight.
  public static func hover(_ t: Double, still: Bool) -> Point2 {
    still ? Point2(x: 0, y: 0) : Point2(x: 0.14 * sin(t * 1.3), y: 0.07 * sin(t * 2.6))
  }

  /// One frame's flight toward a target, dt seconds long: part of the way, never past it.
  public static func follow(_ at: Point2, to target: Point2, dt: Double, still: Bool) -> Point2 {
    if still { return target }
    let k = 1 - exp(-min(max(dt, 0), 0.25) / followTime)
    return Point2(x: at.x + (target.x - at.x) * k, y: at.y + (target.y - at.y) * k)
  }

  /// A reaction at p (0 to 1): an offset in tiles and a size, at rest at both ends.
  public static func pose(_ kind: Pose, _ p: Double, still: Bool) -> (offset: Point2, scale: Double) {
    if still || !(p > 0) || p >= 1 { return (Point2(x: 0, y: 0), 1) }
    switch kind {
    case .cheer:
      let a = p * 2 * .pi
      return (Point2(x: 0.32 * sin(a), y: -0.32 * (1 - cos(a))), 1 + 0.15 * sin(p * .pi))
    case .happy: return (Point2(x: 0, y: -0.24 * sin(p * .pi)), 1)
    case .shiver: return (Point2(x: 0.08 * sin(p * 6 * .pi) * (1 - p), y: 0), 1)
    }
  }
}
