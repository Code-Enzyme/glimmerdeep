import GlimmerPlay
import SwiftUI

/// The screen the game is on, whatever lies over it, and how the player likes to read.
struct RootView: View {
  @ObservedObject var game: Game
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Grows with the phone's own text size.
  @ScaledMetric(relativeTo: .body) private var phoneScale = 1.0

  var body: some View {
    ZStack {
      Color.plumDeep.ignoresSafeArea()
      GeometryReader { space in
        // a container of its own: without it, iOS 16 can lose the place of every button when one screen follows another
        screen.accessibilityElement(children: .contain).accessibilityHidden(hasSheet).environment(\.room, Room(width: space.size.width, height: space.size.height))
      }
      .ignoresSafeArea(.keyboard)   // only a sheet makes way for the keyboard
      SheetHost(game: game)
    }
    .environment(\.look, look)
    .tracking(look.tracking)
    .background { KeyCatcher(isListening: game.sheet != .code) { game.handle($0) } }
    // the few system controls, such as the text field's cursor, follow the lantern
    .tint(.amber)
    .dynamicTypeSize(.large)   // sizes grow through `look.scale`, which knows what may grow
    .onAppear { game.phoneChanged(isStill: reduceMotion) }
    .onChange(of: reduceMotion) { game.phoneChanged(isStill: $0) }
  }

  private var hasSheet: Bool { game.sheet != nil && game.sheet != .reset }

  private var look: Look {
    let settings = game.save.settings
    return Look(
      scale: min(max(settings.textSize, phoneScale), 2), isReadable: settings.readable, isContrast: settings.contrast, isStill: game.isStill)
  }

  @ViewBuilder private var screen: some View {
    switch game.screen {
    case .title: TitleScreen(game: game)
    case .map: MapScreen(game: game)
    case .story: if let book = game.book { StoryScreen(game: game, book: book) }
    case .journal: JournalScreen(game: game)
    case .level: if let level = game.level { LevelScreen(game: game, play: level).id(ObjectIdentifier(level)) }
    case .workshop: WorkshopScreen(game: game)
    case .editor: EditorScreen(game: game)
    }
  }
}
