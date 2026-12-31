import GlimmerArt
import SwiftUI

/// Every painted picture the app shows, painted when it is first needed and kept.
@MainActor
final class Gallery {
  static let shared = Gallery()

  let book = ArtBook.shared
  private let painter = Painter()
  private var cleaner: (any NSObjectProtocol)?

  private init() {
    cleaner = NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
    ) { _ in MainActor.assumeIsolated { Gallery.shared.forgetAll() } }
  }

  func forgetAll() { painter.forgetAll() }

  /// A picture painted for `width` points across.
  func image(_ name: String, width: Double, scale: Double) -> CGImage? {
    guard let id = book[name] else {
      assertionFailure("no picture called \(name)")
      return nil
    }
    return painter.paint(id, pixels: Int((width * scale / book.pictures[id].width).rounded()))?.image
  }

  func paint(_ id: ArtBook.ID, pixels: Int) -> Painter.Painted? { painter.paint(id, pixels: pixels) }
}

/// One of the book's pictures, always as decoration: whatever it shows is also said in words beside it.
struct Picture: View {
  @Environment(\.displayScale) private var scale
  var name: String
  var width: Double
  var tint: Color?

  init(_ name: String, width: Double, tint: Color? = nil) {
    self.name = name
    self.width = width
    self.tint = tint
  }

  var body: some View {
    if let image = Gallery.shared.image(name, width: width, scale: scale) {
      let height = width * Double(image.height) / Double(image.width)
      Image(decorative: image, scale: scale).renderingMode(tint == nil ? .original : .template).resizable().interpolation(.high)
        .foregroundColor(tint).frame(width: width, height: height)
    } else {
      Color.clear.frame(width: width, height: width)
    }
  }
}

/// A creature, a critter or a tile in a hand-drawn round frame.
struct Portrait: View {
  /// nil for something not met yet.
  var name: String?
  var size: Double

  var body: some View {
    ZStack {
      if let name {
        Picture(name, width: size * 1.28)
      } else {
        RadialGradient(
          colors: [.plumSoft, Color(hex: 0x160F20)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.7)
      }
    }
    .frame(width: size, height: size)
    .clipShape(Wobble.blob)
    .overlay { Wobble.blob.strokeBorder(Color.ink, lineWidth: 2.5) }
    .background { Wobble.blob.fill(Color.ink.opacity(0.4)).offset(x: 2, y: 3) }
    .accessibilityHidden(true)
  }
}
