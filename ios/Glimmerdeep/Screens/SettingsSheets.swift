import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// Text size, a plainer font, motion, and how to play with fewer or other fingers.
struct ComfortSheet: View {
  @ObservedObject var game: Game

  var body: some View {
    PaperSheet(kicker: "Settings", title: "Comfort") {
      ChoiceRow(
        title: "Text size", note: "For tips, field notes, the story and the journal. It also follows this device's own text size.",
        choices: Settings.textSizes.map { ($0, "\(Int($0 * 100))%") }, chosen: game.save.settings.textSize, isFirst: true
      ) { game.set(\.textSize, to: $0) }
      onOff("Readable font", "A plain, upright font with more room between letters.", \.readable)
      ChoiceRow(
        title: "Motion", note: "As device follows its Reduce Motion setting.",
        choices: [(MotionChoice.system, "As device"), (.reduced, "Reduced"), (.full, "Full")], chosen: game.save.settings.motion
      ) { game.set(\.motion, to: $0) }
      onOff("Arrows", "Four arrow buttons by the board, as well as swiping.", \.arrows)
      ChoiceRow(
        title: "Hand", note: "Left mirrors a level's buttons for your left thumb.", choices: [(Hand.right, "Right"), (.left, "Left")],
        chosen: game.save.settings.hand
      ) { game.set(\.hand, to: $0) }
      ChoiceRow(
        title: "Swipe", note: "How far a finger moves before Wren steps.", choices: [(SwipeLength.short, "Short"), (.normal, "Normal"), (.long, "Long")],
        chosen: game.save.settings.swipe
      ) { game.set(\.swipe, to: $0) }
      ChoiceRow(
        title: "Board talk", note: "Says each move aloud, and adds Describe to every cavern.", choices: [(false, "Off"), (true, "On")],
        chosen: game.save.settings.talk
      ) { game.setTalk($0) }
      ChoiceRow(
        title: "Bramble", note: "Wren's moth flutters by the lantern, cheers you on and flies to each hint.",
        choices: [(true, "Flies along"), (false, "Stays home")], chosen: game.save.settings.bramble
      ) { game.set(\.bramble, to: $0) }
    } buttons: {
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close comfort settings")
        .accessibilityIdentifier("close-comfort")
    }
  }

  private func onOff(_ title: String, _ note: String, _ setting: WritableKeyPath<Settings, Bool>) -> some View {
    ChoiceRow(title: title, note: note, choices: [(false, "Off"), (true, "On")], chosen: game.save.settings[keyPath: setting]) { game.set(setting, to: $0) }
  }
}

/// A heading, a line about it, and its choices side by side.
struct ChoiceRow<Value: Hashable>: View {
  @Environment(\.look) private var look
  var title: String
  var note: String
  var choices: [(value: Value, name: String)]
  var chosen: Value
  var isFirst = false
  var choose: (Value) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Rule().padding(.bottom, 12)
      Text(title).font(look.serif(19, bold: true)).accessibilityAddTraits(.isHeader)
      SheetText(note).padding(.top, 2)
      HStack(spacing: 8) {
        ForEach(choices, id: \.value) { choice in
          let isChosen = choice.value == chosen
          Button(choice.name) { choose(choice.value) }.buttonStyle(ChoiceButton(isChosen: isChosen))
            .accessibilityLabel("\(title): \(choice.name)").accessibilityAddTraits(isChosen ? .isSelected : [])
        }
      }
      .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }
    .padding(.top, isFirst ? 4 : 14)
  }
}

/// Lantern styles, earned with star moss.
struct LanternSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    let inUse = game.save.lanternInUse
    PaperSheet(kicker: "Wren's lantern", title: "Lantern styles") {
      SheetText("You have \(game.save.starMoss) star moss.").padding(.bottom, 10)
      VStack(spacing: 8) {
        ForEach(game.content.lanterns) { style in
          let isOpen = game.save.unlocks(style)
          let isUsed = style.id == inUse.id
          let state = isUsed ? "In use" : isOpen ? "Use it" : "Needs \(style.moss) star moss"
          Button { game.choose(style) } label: {
            HStack(spacing: 12) {
              Picture(PictureName.swatch(style), width: 56).clipShape(Circle()).overlay { Circle().strokeBorder(Color.ink, lineWidth: 2) }
                .grayscale(isOpen ? 0 : 0.85).brightness(isOpen ? 0 : -0.1)
              VStack(alignment: .leading, spacing: 2) {
                Text(style.name).font(look.serif(18, bold: true))
                SheetText(style.note, size: 14, isItalic: true)
                HStack(spacing: 4) {
                  if !isOpen { Picture("icon.lock", width: 16, tint: .ink) }
                  Text(state).font(look.sans(14, .bold))
                }
              }
              .multilineTextAlignment(.leading)
              Spacer(minLength: 0)
            }
            .padding(4)
          }
          .buttonStyle(ChoiceButton(isChosen: isUsed)).opacity(isOpen ? 1 : 0.85)
          .accessibilityElement(children: .ignore).accessibilityLabel("\(style.name). \(state).")
          .accessibilityAddTraits(isUsed ? [.isButton, .isSelected] : .isButton)
        }
      }
      .padding(1)
    } buttons: {
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close lantern styles")
    }
  }
}

struct NewsSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    PaperSheet(kicker: "Glimmerdeep", title: "What's new") {
      ForEach(Array(game.news.enumerated()), id: \.element.id) { i, note in
        if i > 0 { Rule(opacity: 0.25) }
        VStack(alignment: .leading, spacing: 3) {
          Text(note.title).font(look.serif(17, bold: true, grows: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
          Text(note.text).font(look.sans(15, .regular, grows: true)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 9)
      }
    } buttons: {
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close what's new")
    }
  }
}

/// The version, privacy, and play notes to copy into feedback. (The web game calls them tester notes; the App Store takes
/// no test versions, so here they are not.)
struct AboutSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @State private var hasCopied = false

  private static let privacy = URL(string: "https://github.com/Code-Enzyme/glimmerdeep/blob/main/ios/AppStore/privacy-policy.md")

  var body: some View {
    let played = game.cavernsPlayed
    PaperSheet(kicker: "Glimmerdeep", title: "About") {
      VStack(alignment: .leading, spacing: 8) {
        words(game.version.label, .bold)
        words("Glimmerdeep collects nothing and sends nothing. Your progress stays on this device, and purchases go through the App Store.")
        if let privacy = Self.privacy {
          Link(destination: privacy) { Text("Privacy policy").font(look.sans(15, grows: true)).underline().frame(minHeight: 44) }.foregroundColor(.ink)
        }
        Text("Play notes").font(look.serif(17, bold: true, grows: true)).accessibilityAddTraits(.isHeader)
        words(played > 0 ? "\(played) \(played == 1 ? "cavern" : "caverns") played." : "None yet. Play a cavern first.")
        words(hasCopied ? "Copied." : "Copy them into your feedback. Nothing is sent.")
      }
    } buttons: {
      Button("Copy notes") {
        game.copyTesterNotes()
        hasCopied = true
      }
      .buttonStyle(PaperButton(isOff: played == 0)).disabled(played == 0).accessibilityLabel("Copy play notes")
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close about")
    }
  }

  private func words(_ text: String, _ weight: Font.Weight = .regular) -> some View {
    Text(text).font(look.sans(15, weight, grows: true)).fixedSize(horizontal: false, vertical: true)
  }
}
