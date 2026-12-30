import GlimmerCore
import GlimmerPlay
import SwiftUI

/// One journal page for each chapter, its caverns on a winding trail, and what to do next in thumb's reach.
struct MapScreen: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  @State private var showsSettings = false

  var body: some View {
    VStack(spacing: 0) {
      if room.isWide {
        HStack(spacing: 0) {
          pages
          VStack(spacing: 12) {
            Spacer(minLength: 0)
            GameTitle(size: 40)
            Spacer(minLength: 0)
            foot
          }
          .frame(width: min(380, room.width / 2))
        }
      } else {
        GameTitle(size: room.isRoomy ? 56 : room.isShort || room.isNarrow ? 34 : 40)
          .padding(.top, room.isShort ? 8 : 14).padding(.bottom, room.isShort ? 6 : 10)
        pages
        foot
      }
      settings
    }
    .caveBackground(glow: 0.22)
  }

  private var pages: some View {
    ScrollViewReader { scroll in
      ScrollView {
        VStack(spacing: 18) {
          if game.save.showsDaily { TimelineView(.everyMinute) { _ in DailyCard(game: game) }.id("top") }
          ForEach(Array(game.content.chapters.enumerated()), id: \.element.id) { i, chapter in
            ChapterCard(game: game, page: .init(chapter), index: i).id(chapter.id)
          }
          ChapterCard(game: game, page: .init(night: game.content.night), index: game.content.chapters.count)
          WorkshopCard(game: game)
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 18)
        .frame(maxWidth: .infinity)
      }
      .onAppear {
        // once the pages have their places
        Task { @MainActor in
          switch game.mapSpot {
          case .top: break
          case .level(let id): scroll.scrollTo(id, anchor: .center)
          case .chapter(let id): scroll.scrollTo(id, anchor: .top)
          }
        }
      }
    }
  }

  @ViewBuilder private var foot: some View {
    VStack(spacing: 10) {
      if game.sheet == .reset { resetQuestion }
      if let next = game.nextUp {
        Button { game.goOn() } label: {
          VStack(spacing: 3) {
            Text(next.label).font(look.serif(19, bold: true))
            Text(next.detail).font(look.sans(14)).lineLimit(1).minimumScaleFactor(0.7)
          }
        }
        .buttonStyle(PaperButton(kind: .primary, minHeight: 56)).frame(maxWidth: 560)
        .accessibilityElement(children: .combine).accessibilityIdentifier("next")
      }
      HStack(spacing: 8) {
        Button { game.openJournal() } label: {
          HStack(spacing: 10) {
            Picture("icon.book", width: 30, tint: .ink)
            VStack(alignment: .leading, spacing: 2) {
              Text("Field Journal").font(look.serif(room.isNarrow ? 16 : 18, bold: true))
              Text(journalNote).font(look.sans(14)).foregroundColor(look.ink(.inkSoft))
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
          }
        }
        .buttonStyle(PaperButton()).frame(maxWidth: 320).accessibilityElement(children: .combine).accessibilityIdentifier("journal")
        small("icon.lantern", "Store") { game.openShop() }.accessibilityIdentifier("store")
        small("icon.glow", "Lantern") { game.openSheet(.lanterns) }.accessibilityLabel("Lantern styles")
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 10)
  }

  private var journalNote: String {
    let journal = FieldJournal(save: game.save, content: game.content)
    return "\(journal.met) of \(journal.creatures.count) met"
  }

  private func small(_ icon: String, _ word: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(spacing: 3) {
        Picture(icon, width: 26, tint: .ink)
        Text(word).font(look.sans(14, .bold)).lineLimit(1).fixedSize()
      }
      .frame(minWidth: room.isNarrow ? 48 : 52)
    }
    .buttonStyle(PaperButton(fills: false))
  }

  /// It takes its place above the buttons, so it can never cover them.
  private var resetQuestion: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Rub out every star moss and best score in the journal?").font(look.serif(17, grows: true)).fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 10) {
        Button("Erase") { game.reset() }.buttonStyle(PaperButton(kind: .warn)).accessibilityLabel("Erase all progress")
        Button("Keep") { game.dismissSheet() }.buttonStyle(PaperButton()).accessibilityLabel("Keep my progress")
      }
    }
    .padding(16).paper().frame(maxWidth: 400)
  }

  // MARK: Settings

  private var settings: some View {
    VStack(spacing: 0) {
      Button { showsSettings.toggle() } label: {
        Text("Settings \(showsSettings ? "▾" : "▴")").font(look.sans(15)).foregroundColor(look.light(.paperText))
          .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain).accessibilityLabel("Settings").accessibilityValue(showsSettings ? "Open" : "Closed").accessibilityIdentifier("settings")
      if showsSettings { switches.padding(.horizontal, 8).padding(.bottom, 10) }
    }
    .background { Color.plumDeep.overlay(alignment: .top) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.bottom, .horizontal]) }
  }

  @ViewBuilder private var switches: some View {
    let settings = game.save.settings
    let columns = Array(repeating: GridItem(.flexible(maximum: 132), spacing: 6), count: room.width < 500 ? 3 : 5)
    LazyVGrid(columns: columns, spacing: 8) {
      switchButton("sound", "Sound", \.sound)
      switchButton("contrast", "Contrast", \.contrast).accessibilityLabel("High contrast")
      switchButton("book", "Tutorials", \.tutorials)
      Button { game.openSheet(.comfort) } label: {
        BarLabel(icon: "comfort", word: "Comfort", note: "\(Int((settings.textSize * 100).rounded()))%", isNoteBright: settings.hasComfortChoices)
      }
      .buttonStyle(BarButton(isOn: settings.hasComfortChoices, minHeight: 60))
      .accessibilityLabel("Comfort settings: text size, font, motion and controls").accessibilityIdentifier("comfort")
      Button { game.askReset() } label: { BarLabel(icon: "restart", word: "Reset", note: "progress") }
        .buttonStyle(BarButton(shape: .smallToo, minHeight: 60)).accessibilityLabel("Reset progress")
    }
  }

  private func switchButton(_ icon: String, _ word: String, _ setting: WritableKeyPath<Settings, Bool>) -> some View {
    let isOn = game.save.settings[keyPath: setting]
    return Button { game.toggle(setting) } label: { BarLabel(icon: icon, word: word, note: isOn ? "on" : "off", isNoteBright: isOn) }
      .buttonStyle(BarButton(isOn: isOn, minHeight: 60))
      .accessibilityElement(children: .ignore).accessibilityLabel(word).accessibilityValue(isOn ? "On" : "Off").accessibilityAddTraits(.isButton)
  }
}
