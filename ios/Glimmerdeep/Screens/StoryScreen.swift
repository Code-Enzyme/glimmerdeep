import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// Pages of Wren's journal between the chapters.
struct StoryScreen: View {
  @ObservedObject var game: Game
  var book: Game.Book
  @Environment(\.look) private var look

  var body: some View {
    let page = book.page
    GeometryReader { space in
      VStack(spacing: 0) {
        ScrollView {
          sheet(page).frame(maxWidth: space.size.width > 700 ? 560 : 460).padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
            .frame(maxWidth: .infinity, minHeight: space.size.height - 84)   // centred when it fits
        }
        .id(page.id)   // the next page starts at its top
        Button(game.pageButton) { game.nextPage() }
          .buttonStyle(PaperButton(kind: .primary, minHeight: 56)).frame(maxWidth: 360).accessibilityIdentifier("next-page")
          .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 14)
      }
    }
    .caveBackground(glow: 0.16)
  }

  private func sheet(_ page: StoryPage) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Color.plumDeep.aspectRatio(320 / 176, contentMode: .fit)
        .overlay { GeometryReader { box in Picture(PictureName.scene(page, lantern: game.save.lanternInUse), width: box.size.width) } }
        .clipShape(Wobble.frame).overlay { Wobble.frame.strokeBorder(Color.ink, lineWidth: 2.5) }
        .background { Wobble.frame.fill(Color.ink.opacity(0.4)).offset(x: 2, y: 3) }
        .padding(.bottom, 12).accessibilityHidden(true)
      let chapter = game.content.chapters.first { $0.id == page.chapter }
      Kicker(chapter.map { "Chapter \($0.id): \($0.name)" } ?? "Prologue")
      Text(page.title).font(look.serif(26, bold: true)).fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
      VStack(alignment: .leading, spacing: 10) {
        ForEach(Array(page.lines.enumerated()), id: \.offset) { _, line in
          Text(line).font(look.serif(18, italic: true, grows: true)).lineSpacing(4).foregroundColor(look.ink(Color(hex: 0x2E1E38)))
            .fixedSize(horizontal: false, vertical: true).margin(.amberDeep)
        }
      }
      if book.pages.count > 1 {
        Text("Page \(book.index + 1) of \(book.pages.count)").font(look.sans(14)).foregroundColor(look.ink(.inkFaint))
          .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 12)
      }
    }
    .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
    .paper().rotationEffect(.degrees(-0.3))
  }
}

extension View {
  /// A line in Wren's own hand: a stroke of colour down its left side.
  func margin(_ color: Color) -> some View {
    padding(.leading, 12).overlay(alignment: .leading) { color.opacity(0.55).frame(width: 3).accessibilityHidden(true) }
  }
}
