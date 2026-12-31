import SwiftUI

/// Colours of the sketch journal: cream paper on deep plum, with amber where something asks to be tapped.
extension Color {
  init(hex: Int, opacity: Double = 1) {
    self.init(
      .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
  }

  /// "#5FBFA8", as the levels write their accents.
  init(accent: String) { self.init(hex: Int(accent.dropFirst(), radix: 16) ?? 0x5FBFA8) }

  static let plum = Color(hex: 0x2B1E3A)
  static let plumDeep = Color(hex: 0x1D1428)
  static let plumBar = Color(hex: 0x241832)
  static let plumSoft = Color(hex: 0x3B2B50)
  static let plumLine = Color(hex: 0x6A5683)
  static let ink = Color(hex: 0x24162E)
  static let inkSoft = Color(hex: 0x4B3856)
  static let inkFaint = Color(hex: 0x5A4660)
  static let paper = Color(hex: 0xF4EAD5)
  static let paperShade = Color(hex: 0xE7D9BA)
  static let paperText = Color(hex: 0xEFE3CB)
  static let amber = Color(hex: 0xF2B04C)
  static let amberDeep = Color(hex: 0xC9842A)
  static let coach = Color(hex: 0x9CF5E3)
  static let leaf = Color(hex: 0x2F5A3A)
  static let rust = Color(hex: 0x6B2A2A)
}

/// How the player likes to read, from Comfort and from the phone's own settings.
struct Look: Equatable, Sendable {
  /// Reading text grows by this: tips, field notes, the story and the journal. 1 to 2.
  var scale = 1.0
  var isReadable = false
  var isContrast = false
  var isStill = false

  /// Headings and the story, in Wren's hand: Georgia, or plain Verdana with the readable font.
  func serif(_ size: Double, bold: Bool = false, italic: Bool = false, grows: Bool = false) -> Font {
    let name = switch (isReadable, bold, italic) {
    case (true, true, _): "Verdana-Bold"
    case (true, false, _): "Verdana"
    case (false, true, true): "Georgia-BoldItalic"
    case (false, true, false): "Georgia-Bold"
    case (false, false, true): "Georgia-Italic"
    case (false, false, false): "Georgia"
    }
    return .custom(name, fixedSize: size * (isReadable ? 0.92 : 1) * (grows ? scale : 1))
  }

  /// Small labels and buttons.
  func sans(_ size: Double, _ weight: Font.Weight = .semibold, grows: Bool = false) -> Font {
    let size = size * (grows ? scale : 1)
    return isReadable ? .custom(weight == .regular ? "Verdana" : "Verdana-Bold", fixedSize: size * 0.88) : .system(size: size, weight: weight)
  }

  /// Letters a little further apart with the readable font.
  var tracking: Double { isReadable ? 0.4 : 0 }

  /// `soft` unless high contrast wants plain ink.
  func ink(_ soft: Color) -> Color { isContrast ? .ink : soft }
  func light(_ soft: Color) -> Color { isContrast ? .white : soft }
}

private struct LookKey: EnvironmentKey {
  static let defaultValue = Look()
}

extension EnvironmentValues {
  var look: Look {
    get { self[LookKey.self] }
    set { self[LookKey.self] = newValue }
  }
}

/// A rounded box whose corners are all a little different, as if drawn by hand. Each corner has its own reach along the
/// top or bottom (`across`) and along the side (`down`): top left, top right, bottom right, bottom left.
struct Wobble: InsettableShape {
  var across: [Double]
  var down: [Double]
  /// Reaches are parts of the size instead of points: a hand-drawn circle.
  var isBlob = false
  var inset = 0.0

  static let sheet = Wobble(across: [18, 22, 16, 24], down: [22, 16, 24, 18])
  static let sheetToo = Wobble(across: [22, 16, 24, 18], down: [16, 24, 18, 22])
  static let small = Wobble(across: [13, 16, 12, 17], down: [16, 12, 17, 13])
  static let smallToo = Wobble(across: [16, 12, 17, 13], down: [12, 17, 13, 16])
  static let tag = Wobble(across: [14, 17, 13, 18], down: [17, 13, 18, 14])
  static let frame = Wobble(across: [14, 18, 12, 20], down: [18, 12, 20, 14])
  static let blob = Wobble(across: [0.50, 0.46, 0.52, 0.48], down: [0.48, 0.52, 0.46, 0.50], isBlob: true)
  static let blobToo = Wobble(across: [0.47, 0.53, 0.46, 0.54], down: [0.53, 0.47, 0.54, 0.46], isBlob: true)
  static let blot = Wobble(across: [0.58, 0.42, 0.55, 0.45], down: [0.45, 0.58, 0.42, 0.55], isBlob: true)

  func inset(by amount: CGFloat) -> Wobble {
    var next = self
    next.inset += amount
    return next
  }

  func path(in rect: CGRect) -> Path {
    let r = rect.insetBy(dx: inset, dy: inset)
    func reach(_ list: [Double], _ i: Int, _ side: Double) -> Double {
      isBlob ? list[i] * side : min(max(list[i] - inset, 1), side / 2)
    }
    let a = (0..<4).map { reach(across, $0, r.width) }
    let d = (0..<4).map { reach(down, $0, r.height) }
    let k = 0.5523   // how far a curve's handles reach for a quarter of an ellipse
    var p = Path()
    p.move(to: CGPoint(x: r.minX + a[0], y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - a[1], y: r.minY))
    p.addCurve(
      to: CGPoint(x: r.maxX, y: r.minY + d[1]), control1: CGPoint(x: r.maxX - a[1] * (1 - k), y: r.minY),
      control2: CGPoint(x: r.maxX, y: r.minY + d[1] * (1 - k)))
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - d[2]))
    p.addCurve(
      to: CGPoint(x: r.maxX - a[2], y: r.maxY), control1: CGPoint(x: r.maxX, y: r.maxY - d[2] * (1 - k)),
      control2: CGPoint(x: r.maxX - a[2] * (1 - k), y: r.maxY))
    p.addLine(to: CGPoint(x: r.minX + a[3], y: r.maxY))
    p.addCurve(
      to: CGPoint(x: r.minX, y: r.maxY - d[3]), control1: CGPoint(x: r.minX + a[3] * (1 - k), y: r.maxY),
      control2: CGPoint(x: r.minX, y: r.maxY - d[3] * (1 - k)))
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + d[0]))
    p.addCurve(
      to: CGPoint(x: r.minX + a[0], y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + d[0] * (1 - k)),
      control2: CGPoint(x: r.minX + a[0] * (1 - k), y: r.minY))
    p.closeSubpath()
    return p
  }
}

/// A wavy underline.
struct Wave: Shape {
  func path(in rect: CGRect) -> Path {
    var p = Path()
    let step = 5.0
    let high = rect.height / 2
    p.move(to: CGPoint(x: rect.minX, y: rect.midY))
    var x = rect.minX
    var up = true
    while x < rect.maxX {
      p.addQuadCurve(
        to: CGPoint(x: min(x + step, rect.maxX), y: rect.midY), control: CGPoint(x: x + step / 2, y: rect.midY + (up ? -high : high) * 1.6))
      x += step
      up.toggle()
    }
    return p
  }
}

/// A row of ink dashes between two parts of a page.
struct Rule: View {
  var width = 1.5
  var opacity = 0.35

  var body: some View {
    Line().stroke(Color.ink.opacity(opacity), style: StrokeStyle(lineWidth: width, dash: [4, 3])).frame(height: width)
      .accessibilityHidden(true)
  }

  private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
      Path { p in
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      }
    }
  }
}
