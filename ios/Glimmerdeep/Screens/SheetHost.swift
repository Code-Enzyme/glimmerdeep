import GlimmerPlay
import SwiftUI

extension Game {
  /// Whether something lies over the screen. The question about a reset stands in the map itself.
  var hasSheet: Bool { sheet != nil && sheet != .reset }
}

/// Whatever lies over the screen: a slip of paper at the bottom, in reach of the thumb.
struct SheetHost: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    ZStack(alignment: .bottom) {
      if let sheet = game.sheet, game.hasSheet {
        scrim(sheet).transition(.opacity)
        paper(sheet)
          .frame(maxWidth: 440).padding(.horizontal, 12).padding(.vertical, 14)
          .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
          .accessibilityAction(.escape) { game.handle(.back) }
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .id(name(sheet))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    .allowsHitTesting(game.hasSheet)   // on its way out, a sheet no longer catches the taps meant for the screen
    .animation(look.isStill ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: game.sheet)
  }

  /// Softer after a win, so that the lit cavern still shows.
  private func scrim(_ sheet: Game.Sheet) -> some View {
    let dark = Color(hex: 0x0D0814)
    return Group {
      if sheet == .result {
        LinearGradient(stops: [.init(color: dark.opacity(0), location: 0), .init(color: dark.opacity(0.5), location: 0.55)], startPoint: .top, endPoint: .bottom)
      } else {
        dark.opacity(0.62)
      }
    }
    .ignoresSafeArea().contentShape(Rectangle()).onTapGesture { game.dismissSheet() }.accessibilityHidden(true)
  }

  private func name(_ sheet: Game.Sheet) -> String {
    switch sheet {
    case .card(let card): "card-\(card.kind)"
    case .share: "share"
    case .talk: "talk"
    default: "\(sheet)"
    }
  }

  @ViewBuilder private func paper(_ sheet: Game.Sheet) -> some View {
    switch sheet {
    case .card(let card): CardSheet(game: game, card: card)
    case .result: if let level = game.level { ResultSheet(game: game, play: level) }
    case .shop: ShopSheet(game: game)
    case .comfort: ComfortSheet(game: game)
    case .lanterns: LanternSheet(game: game)
    case .news: NewsSheet(game: game)
    case .about: AboutSheet(game: game)
    case .size: SizeSheet(game: game)
    case .share(let code): ShareSheet(game: game, code: code)
    case .code: CodeSheet(game: game)
    case .talk(let lines): TalkSheet(game: game, lines: lines)
    case .reset: EmptyView()   // the map shows it in a place of its own
    }
  }
}

/// A sheet's heading, its words and its buttons. Only the words scroll, and only when they must.
struct PaperSheet<Words: View, Buttons: View>: View {
  @Environment(\.look) private var look
  var kicker: String
  var title: String
  var scrolls = true
  @ViewBuilder var words: Words
  @ViewBuilder var buttons: Buttons

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Kicker(kicker)
      Text(title).font(look.serif(26, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
      Group {
        if scrolls {
          ViewThatFits(in: .vertical) {
            column
            ScrollView { column }
          }
        } else {
          column
        }
      }
      .padding(.top, 8)
      HStack(spacing: 10) { buttons }.fixedSize(horizontal: false, vertical: true).padding(.top, 16)
    }
    .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 16)
    .paper()
  }

  private var column: some View { VStack(alignment: .leading, spacing: 0) { words }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// Reading text on a sheet.
struct SheetText: View {
  @Environment(\.look) private var look
  var text: String
  var size = 15.0
  var isItalic = false
  var color = Color.inkSoft

  init(_ text: String, size: Double = 15, isItalic: Bool = false, color: Color = .inkSoft) {
    self.text = text
    self.size = size
    self.isItalic = isItalic
    self.color = color
  }

  var body: some View {
    Text(text).font(look.serif(size, italic: isItalic, grows: true)).lineSpacing(2).foregroundColor(look.ink(color))
      .fixedSize(horizontal: false, vertical: true)
  }
}
