import SwiftUI

// MARK: - Paper

/// A sheet of cream paper with an ink edge and a hard shadow.
struct PaperBack: View {
  @Environment(\.look) private var look
  var shape = Wobble.sheet
  var tint = Color.paper
  /// A wash of colour in the top right corner.
  var wash: Color?

  var body: some View {
    let edge = look.isContrast ? 3.0 : 2
    ZStack {
      shape.fill(Color(hex: 0x0D0814, opacity: 0.6)).offset(x: 3, y: 5)
      shape.fill(look.isContrast ? Color(hex: 0xFFFAEC) : tint)
      if !look.isContrast {
        shape.fill(EllipticalGradient(colors: [.white.opacity(0.5), .white.opacity(0)], center: UnitPoint(x: 0.12, y: 0), endRadiusFraction: 0.6))
        if let wash {
          shape.fill(EllipticalGradient(colors: [wash.opacity(0.38), wash.opacity(0)], center: .topTrailing, endRadiusFraction: 0.6))
        } else {
          shape.fill(EllipticalGradient(colors: [.amberDeep.opacity(0.14), .amberDeep.opacity(0)], center: .bottomTrailing, endRadiusFraction: 0.5))
        }
      }
      shape.strokeBorder(Color.ink, lineWidth: edge)
    }
    .accessibilityHidden(true)
  }
}

extension View {
  func paper(_ shape: Wobble = .sheet, tint: Color = .paper, wash: Color? = nil) -> some View {
    background { PaperBack(shape: shape, tint: tint, wash: wash) }.foregroundColor(.ink)
  }

  /// The cave behind the Journal, the story and the Workshop.
  func caveBackground(glow: Double = 0) -> some View {
    background {
      ZStack {
        EllipticalGradient(
          stops: [.init(color: Color(hex: 0x3E2C57), location: 0), .init(color: .plum, location: 0.52), .init(color: Color(hex: 0x1A1124), location: 1)],
          center: .top, endRadiusFraction: 1)
        if glow > 0 {
          EllipticalGradient(colors: [.amber.opacity(glow), .amber.opacity(0)], center: .top, endRadiusFraction: 0.45)
        }
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
    }
  }
}

/// The small capitals over a heading.
struct Kicker: View {
  @Environment(\.look) private var look
  var text: String
  var isInk = true
  var color: Color?

  init(_ text: String, isInk: Bool = true, color: Color? = nil) {
    self.text = text
    self.isInk = isInk
    self.color = color
  }

  var body: some View {
    Text(text.uppercased()).font(look.sans(14, .bold)).tracking(1.2)
      .foregroundColor(color.map(look.ink) ?? (isInk ? Color(hex: look.isContrast ? 0x3D2410 : 0x6B4B2A) : Color(hex: look.isContrast ? 0xFFD27A : 0xF2B04C)))
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityLabel(text)
  }
}

/// A page's heading with a wavy line under it.
struct WavyTitle: View {
  @Environment(\.look) private var look
  var text: String
  var accent: Color
  var size = 23.0

  var body: some View {
    Text(text).font(look.serif(size, bold: true)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 7)
      .background(alignment: .bottom) { Wave().stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round)).frame(height: 4) }
      .accessibilityAddTraits(.isHeader)
  }
}

// MARK: - Buttons

/// A paper button. It sinks onto its shadow while pressed.
struct PaperButton: ButtonStyle {
  enum Kind { case plain, primary, warn }

  @Environment(\.look) private var look
  var kind = Kind.plain
  var minHeight = 52.0
  /// Greyed out: a dashed outline. The button may still answer with a sound.
  var isOff = false
  var fills = true
  var shape = Wobble.small
  var onDark = false

  func makeBody(configuration: Configuration) -> some View {
    let isDown = configuration.isPressed
    configuration.label
      .font(look.sans(16, .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.7)
      .padding(.horizontal, 10).padding(.vertical, 8)
      .frame(maxWidth: fills ? .infinity : nil, minHeight: minHeight)
      .foregroundColor(isOff ? (onDark ? .paperText : .ink.opacity(0.62)) : .ink)
      .background {
        if isOff {
          shape.strokeBorder(onDark ? Color.plumLine : .ink, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        } else {
          shape.fill(Color.ink).offset(x: 2, y: 3)
          shape.fill(fill).offset(x: isDown ? 1 : 0, y: isDown ? 2 : 0)
          shape.strokeBorder(Color.ink, lineWidth: 2).offset(x: isDown ? 1 : 0, y: isDown ? 2 : 0)
        }
      }
      .contentShape(Rectangle())
  }

  private var fill: Color {
    switch kind {
    case .plain: look.isContrast ? .white : .paper
    case .primary: .amber
    case .warn: Color(hex: 0xE9A08B)
    }
  }
}

/// One of a few choices, side by side.
struct ChoiceButton: ButtonStyle {
  @Environment(\.look) private var look
  var isChosen = false
  var isOff = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(look.sans(16, .bold)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
      .padding(.horizontal, 6).padding(.vertical, 6)
      .frame(maxWidth: .infinity, minHeight: 48)
      .foregroundColor(isOff ? .ink.opacity(0.45) : .ink)
      .background {
        if isOff {
          Wobble.small.strokeBorder(Color.ink.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        } else {
          Wobble.small.fill(isChosen ? (look.isContrast ? Color(hex: 0xFFD27A) : .amber) : look.isContrast ? .white : .paperShade)
          Wobble.small.strokeBorder(Color.ink, lineWidth: isChosen ? 3 : 2)
        }
      }
      .opacity(configuration.isPressed ? 0.75 : 1)
      .contentShape(Rectangle())
  }
}

/// The look of the plum buttons in the bars.
struct BarButton: ButtonStyle {
  @Environment(\.look) private var look
  var isOn = false
  var isOff = false
  var ring: Color?
  var shape = Wobble.small
  var minHeight = 64.0
  /// As tall as the row it stands in.
  var fillsRow = false

  func makeBody(configuration: Configuration) -> some View {
    let isDown = configuration.isPressed && !isOff
    configuration.label
      .foregroundColor(look.light(.paperText))
      .opacity(isOff ? (look.isContrast ? 0.6 : 0.42) : 1)
      .padding(.horizontal, 2).padding(.vertical, 6)
      .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: fillsRow ? .infinity : nil)
      .background {
        if isOff {
          shape.strokeBorder(look.light(.plumLine), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        } else {
          shape.fill(Color(hex: 0x120C1C)).offset(y: 3)
          shape.fill(isOn ? Color(hex: 0x4A3763) : look.isContrast ? Color(hex: 0x171021) : .plumSoft).offset(y: isDown ? 2 : 0)
          shape.strokeBorder(ring ?? (isOn ? .amber : look.light(.plumLine)), lineWidth: 2).offset(y: isDown ? 2 : 0)
        }
      }
      .offset(y: isDown ? 1 : 0)
      .contentShape(Rectangle())
  }
}

/// A picture over a word, and sometimes a second, quieter word.
struct BarLabel: View {
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  var icon: String
  var word: String
  var note: String?
  var isNoteBright = false
  var turns = 0.0

  var body: some View {
    VStack(spacing: 3) {
      Picture("icon.\(icon)", width: room.isRoomy ? 34 : 28).rotationEffect(.degrees(turns))
      Text(word).font(look.sans(room.isRoomy ? 16 : 14)).lineLimit(1).minimumScaleFactor(0.6)
      if let note {
        Text(note).font(look.sans(room.isRoomy ? 15 : 14, isNoteBright ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.6)
          .foregroundColor(isNoteBright ? .amber : look.light(Color(hex: 0xCDBFA6)))
      }
    }
  }
}

/// The round button at the top left.
struct RoundButton: View {
  var icon: String
  var label: String
  var action: () -> Void

  var body: some View {
    Button(action: action) { Picture("icon.\(icon)", width: 28) }
      .buttonStyle(RoundStyle())
      .accessibilityLabel(label)
  }

  private struct RoundStyle: ButtonStyle {
    @Environment(\.look) private var look
    func makeBody(configuration: Configuration) -> some View {
      let down = configuration.isPressed ? 2.0 : 0
      configuration.label.frame(width: 52, height: 52)
        .background {
          Wobble.blob.fill(Color(hex: 0x120C1C)).offset(y: 3)
          Wobble.blob.fill(look.isContrast ? Color(hex: 0x171021) : .plumSoft).offset(y: down)
          Wobble.blob.strokeBorder(look.light(.plumLine), lineWidth: 2).offset(y: down)
        }
        .contentShape(Rectangle())
    }
  }
}

/// The paper tag at the top right: moves, or a count.
struct CounterTag: View {
  @Environment(\.look) private var look
  var number: String?
  var text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 1) {
      if let number { Text(number).font(look.serif(20, bold: true)).monospacedDigit() }
      Text(text).font(look.sans(14))
    }
    .lineLimit(1).fixedSize()
    .foregroundColor(.ink)
    .padding(.horizontal, 11).padding(.vertical, 7)
    .frame(minWidth: 52)
    .background {
      Wobble.tag.fill(Color(hex: 0x120C1C)).offset(x: 2, y: 3)
      Wobble.tag.fill(Color.paper)
      Wobble.tag.strokeBorder(Color.ink, lineWidth: 2)
    }
    .rotationEffect(.degrees(1.2))
  }
}

/// The top of the Journal, the Workshop and a cavern: a round button, a heading, a tag.
struct TopBar<Trailing: View>: View {
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  var icon = "map"
  var back: String
  var kicker: String
  var title: String
  var isMirrored = false
  var goBack: () -> Void
  @ViewBuilder var trailing: Trailing

  var body: some View {
    HStack(spacing: 10) {
      if isMirrored { trailing } else { round }
      VStack(spacing: 1) {
        Kicker(kicker, isInk: false).lineLimit(1)
        Text(title).font(look.serif(room.isRoomy ? 26 : 21, bold: true)).foregroundColor(.paper).lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
      }
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .combine)
      if isMirrored { round } else { trailing }
    }
    // clear of the wide round corners of an open folding iPhone, which has nothing above this bar
    .padding(.horizontal, room.width >= 600 ? 22 : 10).padding(.top, room.width >= 600 ? 8 : 0)
  }

  private var round: some View { RoundButton(icon: icon, label: back, action: goBack) }
}

/// A shake for something still locked. Raise `count` by one to shake once.
struct Shake: GeometryEffect {
  var count: Double
  var animatableData: Double {
    get { count }
    set { count = newValue }
  }

  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(CGAffineTransform(translationX: 4 * sin(count * 2 * .pi), y: 0))
  }
}

/// The slanted stripes of something locked.
struct Stripes: View {
  var light: Color
  var dark: Color

  var body: some View {
    Canvas { context, size in
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))
      var lines = Path()
      for x in stride(from: -size.height, to: size.width + size.height, by: 14) {
        lines.move(to: CGPoint(x: x, y: size.height + 2))
        lines.addLine(to: CGPoint(x: x + size.height + 4, y: -2))
      }
      context.stroke(lines, with: .color(dark), lineWidth: 5)
    }
    .accessibilityHidden(true)
  }
}

/// The lock on the corner of something locked.
struct LockBadge: View {
  var size = 24.0

  var body: some View {
    Picture("icon.lock", width: size * 0.7, tint: .paper).frame(width: size, height: size).background(Circle().fill(Color.ink))
  }
}

/// Small things that beat: a button that asks for a tap.
struct Pulse: ViewModifier {
  @Environment(\.look) private var look
  var color: Color
  var isOn: Bool
  @State private var isOut = false

  func body(content: Content) -> some View {
    content.background {
      if isOn, !look.isStill {
        Wobble.small.stroke(color.opacity(isOut ? 0 : 0.8), lineWidth: 4).padding(isOut ? -7 : 0)
          .animation(.easeOut(duration: 1.1).repeatForever(autoreverses: false), value: isOut)
          .onAppear { isOut = true }
          .onDisappear { isOut = false }
      }
    }
  }
}

/// How much space there is: an iPhone SE, a large iPhone, an iPad on its side, or a slice of one.
struct Room: Equatable {
  var width = 390.0
  var height = 844.0
  /// At least as wide as a small iPad.
  var isRoomy: Bool { width >= 700 }
  var isShort: Bool { height < 690 }
  var isNarrow: Bool { width < 370 }
  /// On its side: buttons go beside the board, not under it.
  var isWide: Bool { width > height * 1.05 }
}

private struct RoomKey: EnvironmentKey {
  static let defaultValue = Room()
}

extension EnvironmentValues {
  var room: Room {
    get { self[RoomKey.self] }
    set { self[RoomKey.self] = newValue }
  }
}

extension View {
  /// Off to VoiceOver as well as to the eye. A finger may still try, and hears that it is refused.
  func off(_ isOff: Bool) -> some View { disabled(isOff && UIAccessibility.isVoiceOverRunning) }
}
