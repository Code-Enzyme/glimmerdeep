import GlimmerPlay
import SwiftUI

/// The store: the Full Expedition, a jar of Glimmer, and Restore.
struct ShopSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    let story = game.storyOffer
    PaperSheet(kicker: "Wren's satchel", title: story?.title ?? "Store") {
      // the wait for a free hint counts down
      TimelineView(.periodic(from: .now, by: 20)) { _ in
        VStack(alignment: .leading, spacing: 0) {
          if let why = game.shopWhy {
            Text(why).font(look.sans(16, grows: true)).foregroundColor(look.ink(story == nil ? .rust : .ink)).fixedSize(horizontal: false, vertical: true)
          }
          if story == nil {
            offer("Full Expedition", game.fullText) { full }
            offer("Glimmer jar", game.jarText) {
              Button(game.jarPrice) { Task { await game.buy(.glimmerJar) } }
                .buttonStyle(PaperButton(isOff: !game.canBuyJar, fills: false)).disabled(!game.canBuyJar)
                .accessibilityLabel("Buy a Glimmer jar, \(game.jarPrice)").accessibilityIdentifier("buy-jar")
            }
          } else {
            VStack(alignment: .leading, spacing: 12) {
              Rule(width: 2, opacity: 0.3)
              SheetText(game.fullText, color: Color(hex: 0x3B2A47))
              full
            }
            .padding(.top, 14)
          }
          if !game.shopNote.isEmpty {
            Text(game.shopNote).font(look.sans(15, grows: true)).foregroundColor(look.ink(.leaf)).fixedSize(horizontal: false, vertical: true)
              .padding(.top, 10).accessibilityIdentifier("shop-note")
          }
        }
      }
    } buttons: {
      Button("Restore") { Task { await game.restorePurchases() } }.buttonStyle(PaperButton(isOff: game.isBuying)).disabled(game.isBuying)
        .accessibilityLabel("Restore purchases").accessibilityIdentifier("restore")
      Button("Close") { game.dismissSheet() }.buttonStyle(PaperButton()).accessibilityLabel("Close the store").accessibilityIdentifier("close-store")
    }
    .onChange(of: game.shopNote) { note in
      if !note.isEmpty { UIAccessibility.post(notification: .announcement, argument: note) }
    }
  }

  private var full: some View {
    Button(game.fullButton) { Task { await game.tapFull() } }
      .buttonStyle(PaperButton(kind: .primary, isOff: !game.canTapFull, fills: game.storyOffer != nil)).disabled(!game.canTapFull)
      .accessibilityLabel(game.fullButtonSpoken).accessibilityIdentifier("buy-full")
  }

  private func offer<Buy: View>(_ name: String, _ text: String, @ViewBuilder button: () -> Buy) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Rule(width: 2, opacity: 0.3)
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Text(name).font(look.serif(19, bold: true)).accessibilityAddTraits(.isHeader)
          SheetText(text, color: Color(hex: 0x3B2A47))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        button().frame(minWidth: 96)
      }
    }
    .padding(.top, 14)
  }
}
