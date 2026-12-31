import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// The board of a cavern: draws it, and hands fingers and VoiceOver's actions to the game.
struct BoardView: UIViewRepresentable {
  @ObservedObject var play: LevelPlay
  var isStill: Bool

  func makeUIView(context: Context) -> BoardUIView { BoardUIView(frame: .zero) }

  func updateUIView(_ view: BoardUIView, context: Context) {
    view.isCalm = isStill
    view.show(play)
  }
}

final class BoardUIView: DrawingSKView {
  private var play: LevelPlay?

  func show(_ next: LevelPlay) {
    if play !== next {
      play = next
      drawing.forgetTextures()
      drawing.draw = { [weak self, weak next] size, now in
        guard let next else { return [] }
        let kept = self?.safeAreaInsets ?? .zero
        next.stage.resize(width: size.width, height: size.height, left: kept.left, right: kept.right, bottom: kept.bottom)
        return next.stage.frame(at: now * 1000)
      }
      isAccessibilityElement = true
      accessibilityLabel = "The cave board"
      accessibilityIdentifier = "board"
      accessibilityTraits = .updatesFrequently
      accessibilityHint = "Use the actions rotor, or the arrows below, to step."
    }
    accessibilityValue = next.words.joined(separator: " ")
    accessibilityCustomActions = actions(next)
  }

  private func actions(_ play: LevelPlay) -> [UIAccessibilityCustomAction] {
    func action(_ name: String, _ work: @escaping @MainActor () -> Void) -> UIAccessibilityCustomAction {
      UIAccessibilityCustomAction(name: name) { _ in
        work()
        return true
      }
    }
    var list = Direction.allCases.map { way in action("Step \(way.word)") { [weak play] in play?.ask(Action(way)) } }
    if play.isEnabled(.lantern) { list.append(action(play.lanternLabel.spoken) { [weak play] in play?.ask(.lantern) }) }
    list.append(action("Wait one turn") { [weak play] in play?.ask(.wait) })
    if play.session.critterShows, !play.session.found { list.append(action("Sketch the critter") { [weak play] in play?.sketchCritter() }) }
    return list
  }

  // MARK: Fingers

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let touch = touches.first else { return }
    let at = touch.location(in: self)
    play?.touchDown(x: at.x, y: at.y, at: touch.timestamp * 1000)
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let touch = touches.first else { return }
    // every point the finger passed since the last frame, so a quick zigzag is not flattened into one swipe
    for touch in event?.coalescedTouches(for: touch) ?? [touch] {
      let at = touch.location(in: self)
      play?.touchMoved(x: at.x, y: at.y)
    }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { play?.touchUp() }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { play?.endTouch() }
}
