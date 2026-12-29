import GlimmerArt
import GlimmerPlay
import SwiftUI

/// A creature's rule, and what this one does next turn.
struct CardSheet: View {
  @ObservedObject var game: Game
  var card: Card
  @Environment(\.look) private var look

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 14) {
        Portrait(name: PictureName.portrait(card.kind, accent: card.accent, lantern: game.save.lanternInUse), size: 84)
        VStack(alignment: .leading, spacing: 0) {
          Kicker("Field note")
          Text(card.title).font(look.serif(26, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        }
      }
      .padding(.bottom, 12)
      ViewThatFits(in: .vertical) {
        words
        ScrollView { words }
      }
      Button("Got it") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Got it, close the field note")
        .accessibilityIdentifier("card-close").padding(.top, 16)
    }
    .padding(18).paper()
  }

  private var words: some View {
    VStack(alignment: .leading, spacing: 12) {
      SheetText(card.text, size: 18, color: .ink)
      if let preview = card.preview {
        SheetText(preview, size: 17, isItalic: true, color: Color(hex: 0x3E2A48)).padding(.horizontal, 12).padding(.vertical, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color.ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A cavern lit.
struct ResultSheet: View {
  @ObservedObject var game: Game
  @ObservedObject var play: LevelPlay
  @Environment(\.look) private var look

  var body: some View {
    VStack(spacing: 0) {
      Kicker(play.resultKicker)
      Text(play.level.name).font(look.serif(26, bold: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
      Text(play.resultMoves).font(look.sans(16, grows: true)).foregroundColor(look.ink(.inkSoft)).padding(.top, 4)
      HStack(alignment: .top, spacing: 6) {
        ForEach(Array(play.resultMarks.enumerated()), id: \.offset) { i, mark in MarkView(mark: mark, delay: Double(i) * 0.14) }
      }
      .padding(.top, 14).padding(.bottom, 4)
      if let note = play.resultNote { SheetText(note, isItalic: true).padding(.top, 8) }
      HStack(spacing: 10) {
        if game.hasNext {
          Button("Next level") { game.playNext() }.buttonStyle(PaperButton(kind: .primary)).layoutPriority(1).accessibilityIdentifier("result-next")
        }
        Button("Replay") { game.replay() }.buttonStyle(PaperButton(kind: game.hasNext ? .plain : .primary)).accessibilityLabel("Replay this level")
        Button(play.origin == .map ? "Map" : "Back") { game.leaveCavern() }.buttonStyle(PaperButton())
          .accessibilityLabel(game.backLabel).accessibilityIdentifier("result-map")
      }
      .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
    }
    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    .padding(18).paper()
  }

  private struct MarkView: View {
    @Environment(\.look) private var look
    var mark: (isEarned: Bool, text: String)
    var delay: Double
    @State private var hasLanded = false

    var body: some View {
      let shows = hasLanded || !mark.isEarned || look.isStill
      VStack(spacing: 4) {
        Moss(isEarned: mark.isEarned, size: 44).scaleEffect(shows ? 1 : 0.3).rotationEffect(.degrees(shows ? 0 : -30)).opacity(shows ? 1 : 0)
          .animation(look.isStill ? nil : .spring(response: 0.4, dampingFraction: 0.5).delay(delay + 0.15), value: hasLanded)
        Text(mark.text).font(look.sans(14)).foregroundColor(mark.isEarned || look.isContrast ? .ink : .ink.opacity(0.66))
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)
      .onAppear { hasLanded = true }
      .accessibilityElement(children: .ignore).accessibilityLabel("\(mark.text): \(mark.isEarned ? "star moss earned" : "not earned")")
    }
  }
}

/// The board in words.
struct TalkSheet: View {
  @ObservedObject var game: Game
  var lines: [String]

  var body: some View {
    PaperSheet(kicker: "Board talk", title: "The board") {
      ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
        if i > 0 { Rule(opacity: 0.25) }
        SheetText(line, size: 16, color: .ink).padding(.vertical, 7)
      }
    } buttons: {
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close the board description")
    }
  }
}
