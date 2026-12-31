import GlimmerCore

/// One picture on the board: its own square set down at a place, in points from the top left.
public struct Sprite: Equatable, Sendable {
  public var picture: ArtBook.ID
  public var x, y, width, height: Double
  public var alpha: Double
  /// Light: added to what is under it instead of covering it.
  public var adds: Bool

  public init(picture: ArtBook.ID, x: Double, y: Double, width: Double, height: Double, alpha: Double = 1, adds: Bool = false) {
    self.picture = picture
    self.x = x
    self.y = y
    self.width = width
    self.height = height
    self.alpha = alpha
    self.adds = adds
  }
}

/// A line or a filled shape drawn straight onto the board: hints, the walk's dots, rings and sparkles.
public struct Shape: Equatable, Sendable {
  public enum Part: Equatable, Sendable {
    case move(Double, Double)
    case line(Double, Double)
    /// An ellipse or part of one, clockwise from `from` to `to` (radians, 0 is east).
    case arc(x: Double, y: Double, rx: Double, ry: Double, from: Double, to: Double)
    case roundedRect(x: Double, y: Double, width: Double, height: Double, radius: Double)
    case close
  }

  public enum Paint: Equatable, Sendable {
    case fill
    case stroke(width: Double, dash: [Double])
  }

  public var parts: [Part]
  public var paint: Paint
  public var color: ArtBook.RGBA
  public var alpha: Double
  /// Light: added to what is under it instead of covering it.
  public var adds: Bool

  public init(_ parts: [Part], _ paint: Paint, _ color: ArtBook.RGBA, alpha: Double = 1, adds: Bool = false) {
    self.parts = parts
    self.paint = paint
    self.color = color
    self.alpha = alpha
    self.adds = adds
  }

  static func circle(_ x: Double, _ y: Double, _ r: Double) -> [Part] {
    [.arc(x: x, y: y, rx: r, ry: r, from: 0, to: 2 * .pi)]
  }
}

public enum Drawing: Sendable {
  case sprite(Sprite)
  case shape(Shape)
  /// The dark over the board. `glow` is how strong the lantern's warm light is this frame.
  case dark(Darkness, x: Double, y: Double, width: Double, height: Double, glow: Double)
}

/// The colours the game names (PALETTE in src/sprites.js).
public enum Palette {
  public static let amber = ArtBook.RGBA(hex: 0xF2B04C)
  public static let teal = ArtBook.RGBA(hex: 0x5FBFA8)
  public static let rose = ArtBook.RGBA(hex: 0xC97A8A)
  public static let plum = ArtBook.RGBA(hex: 0x2B1E3A)
  public static let hush = ArtBook.RGBA(hex: 0x120C1C)
  public static let cream = ArtBook.RGBA(hex: 0xF4EAD5)
  public static let ink = ArtBook.RGBA(hex: 0x24162E)
  public static let night = ArtBook.RGBA(hex: 0x21172F)
  public static let floor = ArtBook.RGBA(hex: 0x7A5C58)
  public static let wall = ArtBook.RGBA(hex: 0x5A4563)
  public static let flame = ArtBook.RGBA(hex: 0xFFE08A)
  public static let hint = ArtBook.RGBA(hex: 0xFFC872)
  /// A tutorial's pointer: mint, so it never reads as a hint.
  public static let coach = ArtBook.RGBA(hex: 0x9CF5E3)

  public static func channel(_ c: Channel) -> ArtBook.RGBA {
    switch c {
    case .a: amber
    case .b: teal
    case .c: ArtBook.RGBA(hex: 0x9877D9)
    }
  }
}

extension ArtBook.RGBA {
  public init(hex: Int, alpha: Double = 1) {
    self.init(red: UInt8(hex >> 16 & 255), green: UInt8(hex >> 8 & 255), blue: UInt8(hex & 255), alpha: UInt8((alpha * 255).rounded()))
  }

  /// "#5FBFA8", as the levels write their accents.
  public init?(_ text: String) {
    guard text.count == 7, text.first == "#", let n = Int(text.dropFirst(), radix: 16) else { return nil }
    self.init(hex: n)
  }
}
