import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// The player's own caverns.
struct WorkshopScreen: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room

  var body: some View {
    let caverns = game.save.workshop
    VStack(spacing: 6) {
      TopBar(back: "Back to map", kicker: "Wren's", title: "Workshop", goBack: game.goBack) {
        CounterTag(text: "\(caverns.count) of \(Workshop.maxCaverns)")
      }
      .padding(.top, 8)
      ScrollView {
        VStack(spacing: 12) {
          Text("Make your own caverns and share them with a code.").font(look.serif(16, italic: true, grows: true)).multilineTextAlignment(.center)
          LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: 560), spacing: 14), count: room.width >= 900 ? 2 : 1), spacing: 12) {
            ForEach(Array(caverns.enumerated()), id: \.offset) { i, cavern in row(cavern, i) }
          }
          if !game.canAddCavern {
            Text("Twelve caverns is the most. Delete one to make room.").font(look.serif(15, grows: true)).multilineTextAlignment(.center)
          }
        }
        .foregroundColor(look.light(Color(hex: 0xE4D5B6))).frame(maxWidth: .infinity)
        .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 18)
      }
      HStack(spacing: 10) {
        Button("New cavern") { game.addCavern() }
          .buttonStyle(PaperButton(kind: .primary, minHeight: 56, isOff: !game.canAddCavern, onDark: true)).accessibilityIdentifier("new-cavern")
        Button("Play a code") { game.openCode() }.buttonStyle(PaperButton(minHeight: 56)).accessibilityIdentifier("play-code")
      }
      .frame(maxWidth: 560).padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity)
      .background { Color.plumBar.overlay(alignment: .top) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.bottom, .horizontal]) }
    }
    .caveBackground()
  }

  private func row(_ cavern: Cavern, _ i: Int) -> some View {
    Button { game.edit(i) } label: {
      HStack(spacing: 12) {
        Thumbnail(cavern: cavern)
        VStack(alignment: .leading, spacing: 3) {
          Text(cavern.name).font(look.serif(19, bold: true))
          Text("\(cavern.sizeLabel)  ·  \(cavern.checkLabel)").font(look.sans(14)).foregroundColor(look.ink(cavern.check == .lit ? .leaf : .inkFaint))
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
    }
    .buttonStyle(PaperButton(minHeight: 76, shape: i.isMultiple(of: 2) ? .small : .smallToo))
    .accessibilityLabel("\(cavern.name), \(cavern.sizeLabel), \(cavern.checkLabel)")
  }

  private struct Thumbnail: View {
    var cavern: Cavern

    var body: some View {
      Canvas { context, size in
        let tile = min(size.width / Double(cavern.width), size.height / Double(cavern.height))
        let x = (size.width - tile * Double(cavern.width)) / 2
        let y = (size.height - tile * Double(cavern.height)) / 2
        for spot in CavernPicture.thumbnail(cavern) {
          let box = CGRect(x: x + Double(spot.tile.x) * tile, y: y + Double(spot.tile.y) * tile, width: tile + 0.3, height: tile + 0.3)
          context.fill(Path(box), with: .color(Color(cgColor: spot.ground.cgColor)))
          if let root = spot.root { context.fill(Path(box.insetBy(dx: tile * 0.3, dy: tile * 0.3)), with: .color(Color(cgColor: root.cgColor))) }
          if let thing = spot.thing { context.fill(Path(ellipseIn: box.insetBy(dx: tile * 0.2, dy: tile * 0.2)), with: .color(Color(cgColor: thing.cgColor))) }
        }
      }
      .frame(width: 52, height: 52).padding(4)
      .background(Color.plum).clipShape(RoundedRectangle(cornerRadius: 10))
      .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.ink, lineWidth: 2) }
      .accessibilityHidden(true)
    }
  }
}
