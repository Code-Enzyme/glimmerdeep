import Foundation
import GlimmerArt
import GlimmerCore

/// A finger on the board: a swipe steps, dragging on keeps stepping, a tap walks there or uses the lantern, and a hold
/// opens a rule card. Places are in the board's own points.
extension LevelPlay {
  struct Finger {
    var number: Int
    var x, y: Double
    var tile: Tile?
    var swipes = 0
    var isHeld = false
    var hasWandered = false
    /// It stopped a walk, and does nothing else.
    var onlyStops: Bool
  }

  /// How far a finger may drift and still be a tap or a hold.
  static let slop = 12.0
  static let holdFor = 0.45

  public func touchDown(x: Double, y: Double, at milliseconds: Double) {
    guard finger == nil, game.sheet == nil else { return }   // a second finger changes nothing
    let stops = walk != nil
    cancelWalk()
    fingers += 1
    let tile = stage.tile(atX: x, y: y)
    finger = Finger(number: fingers, x: x, y: y, tile: tile, onlyStops: stops)
    guard !stops, let tile, let kind = session.state.cardKind(at: tile) else { return }
    stage.press = Stage.Press(tile: tile, since: milliseconds, wait: Self.holdFor * 1000)
    let number = fingers
    device.after(Self.holdFor) { [weak self] in
      guard let self, finger?.number == number, finger?.hasWandered == false, finger?.swipes == 0 else { return }
      finger?.isHeld = true
      stage.press = nil
      device.feel(.tap)
      // holding a creature also shows what it does next turn
      let creature = session.state.creature(at: tile)
      openCard(kind, preview: creature.flatMap { Preview(session.state, creature: $0.id) })
    }
  }

  public func touchMoved(x: Double, y: Double) {
    guard var now = finger else { return }
    let dx = x - now.x
    let dy = y - now.y
    let far = hypot(dx, dy)
    if !now.hasWandered, far > Self.slop {
      now.hasWandered = true
      stage.press = nil
    }
    defer { finger = now }
    if now.isHeld || now.onlyStops { return }
    // the first step needs a short swipe; keep dragging and Wren keeps walking, about a tile a step
    let need = now.swipes == 0 ? game.save.settings.swipe.points : max(44, (stage.layout?.tile ?? 0) * 0.9)
    guard far >= need else { return }
    now.swipes += 1
    now.x = x
    now.y = y
    ask(abs(dx) > abs(dy) ? (dx > 0 ? .east : .west) : (dy > 0 ? .south : .north))
  }

  public func touchUp() {
    guard let was = finger else { return }
    endTouch()
    guard was.swipes == 0, !was.isHeld, !was.onlyStops, !was.hasWandered, let tile = was.tile else { return }
    tap(tile)
  }

  public func endTouch() {
    finger = nil
    stage.press = nil
  }
}
