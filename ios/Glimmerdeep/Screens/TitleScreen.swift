import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// The first screen: Wren with the lit lantern, and Play.
struct TitleScreen: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  @State private var stage = CGRect(x: 0, y: 0, width: 1, height: 1)

  var body: some View {
    ZStack {
      EllipticalGradient(
        stops: [.init(color: Color(hex: 0x3E2C57), location: 0), .init(color: .plum, location: 0.5), .init(color: Color(hex: 0x170F22), location: 1)],
        center: UnitPoint(x: 0.5, y: 0.3), endRadiusFraction: 0.9)
        .ignoresSafeArea()
      // one picture behind the whole screen, so that its glow never meets an edge
      picture.ignoresSafeArea().accessibilityHidden(true)
      VStack(spacing: 0) {
        Color.clear
          .background { GeometryReader { box in Color.clear.preference(key: StageKey.self, value: box.frame(in: .global)) } }
          .accessibilityHidden(true)
        GameTitle(size: room.isRoomy ? 64 : room.isShort ? 40 : 48).padding(.horizontal, 16)
        foot
      }
    }
    .onPreferenceChange(StageKey.self) { box in Task { @MainActor in stage = box } }
  }

  private var picture: some View {
    let art = TitlePicture(lantern: game.save.lanternInUse)
    let isStill = look.isStill
    return GeometryReader { space in
      let corner = space.frame(in: .global).origin
      let box = TitlePicture.Box(x: stage.minX - corner.x, y: stage.minY - corner.y, width: stage.width, height: stage.height)
      DrawingView(isStill: isStill) { _, now in art.frame(at: isStill ? 0.6 : TitleClock.shared.seconds(now), in: box) }
    }
  }

  private var foot: some View {
    VStack(spacing: 12) {
      Button("Play") { game.startPlaying() }
        .buttonStyle(PlayStyle()).frame(maxWidth: 260).accessibilityIdentifier("play")
      if let progress = game.titleProgress {
        Text(progress).font(look.serif(15, italic: true)).foregroundColor(look.light(Color(hex: 0xD9C7A6)))
      }
      HStack(spacing: 10) {
        if !News.all.isEmpty { Button("What's new") { game.openNews() }.buttonStyle(QuietStyle()) }
        Button("About") { game.openSheet(.about) }.buttonStyle(QuietStyle())
          .accessibilityLabel("About Glimmerdeep").accessibilityIdentifier("about")
      }
    }
    .padding(.horizontal, 24).padding(.top, room.isShort ? 18 : 28).padding(.bottom, room.isShort ? 22 : 36)
  }

  private struct PlayStyle: ButtonStyle {
    @Environment(\.look) private var look
    func makeBody(configuration: Configuration) -> some View {
      let isDown = configuration.isPressed
      configuration.label.font(look.serif(24, bold: true)).tracking(1).foregroundColor(.ink)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background {
          Wobble.sheet.fill(Color.ink).offset(x: 3, y: 4).shadow(color: .amber.opacity(isDown ? 0.35 : 0.45), radius: isDown ? 10 : 17)
          Wobble.sheet.fill(Color.amber).offset(x: isDown ? 2 : 0, y: isDown ? 3 : 0)
          Wobble.sheet.strokeBorder(Color.ink, lineWidth: 2).offset(x: isDown ? 2 : 0, y: isDown ? 3 : 0)
        }
        .contentShape(Rectangle())
    }
  }

  private struct QuietStyle: ButtonStyle {
    @Environment(\.look) private var look
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.font(look.sans(16)).foregroundColor(look.light(Color(hex: 0xF3E6CC)))
        .padding(.horizontal, 20).frame(minHeight: 44)
        .background {
          Capsule().fill(look.isContrast ? .black : Color(hex: 0x170F22, opacity: 0.55))
          Capsule().strokeBorder(look.isContrast ? .white : Color(hex: 0xF3E6CC, opacity: 0.5), lineWidth: 2)
        }
        .opacity(configuration.isPressed ? 0.7 : 1).contentShape(Capsule())
    }
  }
}

/// Keeps the title's flame going from where it was when the screen comes back.
@MainActor
final class TitleClock {
  static let shared = TitleClock()
  private var start: TimeInterval?

  func seconds(_ now: TimeInterval) -> Double {
    let from = start ?? now
    start = from
    return now - from
  }
}

private struct StageKey: PreferenceKey {
  static let defaultValue = CGRect(x: 0, y: 0, width: 1, height: 1)
  static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
    let next = nextValue()
    if next != defaultValue { value = next }   // the views beside it have nothing to say
  }
}

/// "Glimmerdeep, a lamplighter's field journal", on the title and the map.
struct GameTitle: View {
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  var size: Double

  var body: some View {
    VStack(spacing: 4) {
      Text("Glimmerdeep").font(look.serif(size, bold: true)).foregroundColor(.paper).lineLimit(1).minimumScaleFactor(0.5)
        .shadow(color: .ink, radius: 0, y: 2).shadow(color: .amber.opacity(0.5), radius: 13)
        .accessibilityAddTraits(.isHeader)
      Text("A lamplighter's field journal").font(look.serif(room.isRoomy ? 18 : 15, italic: true)).foregroundColor(look.light(Color(hex: 0xD9C7A6)))
    }
    .multilineTextAlignment(.center)
  }
}
