import GlimmerArt
import SpriteKit
import SwiftUI

/// A SpriteKit view that shows whatever its scene is given. The board adds fingers and VoiceOver to it.
class DrawingSKView: SKView {
  let drawing = DrawingScene(size: CGSize(width: 1, height: 1))

  override init(frame: CGRect) {
    super.init(frame: frame)
    allowsTransparency = true
    backgroundColor = .clear
    ignoresSiblingOrder = true
    isMultipleTouchEnabled = false
    isAccessibilityElement = false
    NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("made in code only") }

  /// Fewer frames when there is little to see, or the battery asks for it.
  var isCalm = false { didSet { if isCalm != oldValue { pace() } } }

  /// Told on any thread.
  @objc private nonisolated func powerChanged() { Task { @MainActor [weak self] in self?.pace() } }

  /// At most so many frames a second, when a test asks for it.
  static var mostFrames = 60

  private func pace() { preferredFramesPerSecond = min(Self.mostFrames, isCalm || ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60) }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil else {
      presentScene(nil)
      return
    }
    drawing.density = traitCollection.displayScale
    pace()
    if scene == nil { presentScene(drawing) }
  }
}

/// Drawings on a clear ground, for the title and the Workshop's editor.
struct DrawingView: UIViewRepresentable {
  /// Changes when a still picture has to be drawn again.
  var isStill = false
  var finest = 1400
  var draw: (CGSize, TimeInterval) -> [Drawing]

  func makeUIView(context: Context) -> DrawingSKView {
    let view = DrawingSKView(frame: .zero)
    view.isUserInteractionEnabled = false
    return view
  }

  func updateUIView(_ view: DrawingSKView, context: Context) {
    view.isCalm = isStill
    view.drawing.finest = finest
    view.drawing.draw = draw
  }
}
