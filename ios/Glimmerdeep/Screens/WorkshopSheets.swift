import GlimmerCore
import GlimmerPlay
import SwiftUI

/// A cavern's size, its options, and Delete.
struct SizeSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    let met = game.met
    PaperSheet(kicker: "Workshop", title: "Size and options") {
      if let cavern = game.cavern {
        HStack(alignment: .top, spacing: 14) {
          stepper("Width", cavern.width, Workshop.widths, less: "Narrower", more: "Wider") { game.resize(width: $0) }
          stepper("Height", cavern.height, Workshop.heights, less: "Shorter", more: "Taller") { game.resize(height: $0) }
        }
        .padding(.top, 4)
        if let problem = game.sizeProblem {
          Text(problem).font(look.sans(16, grows: true)).foregroundColor(look.ink(.rust)).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
        if met.gloam || cavern.gloam {
          ChoiceRow(title: "Gloam encounter", note: "The Hush creeps a tile a turn.", choices: [(false, "Off"), (true, "On")], chosen: cavern.gloam) {
            game.setOption(gloam: $0)
          }
        }
        if met.shutter || cavern.shutter {
          ChoiceRow(title: "Lantern shutter", note: "The planted lantern can be aimed.", choices: [(false, "Off"), (true, "On")], chosen: cavern.shutter) {
            game.setOption(shutter: $0)
          }
        }
      }
    } buttons: {
      Button(game.deleteIsArmed ? "Really delete?" : "Delete") { game.deleteCavern() }
        .buttonStyle(PaperButton(kind: game.deleteIsArmed ? .warn : .plain)).accessibilityLabel(game.deleteIsArmed ? "Really delete this cavern?" : "Delete this cavern")
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Close size and options")
    }
  }

  private func stepper(_ name: String, _ value: Int, _ range: ClosedRange<Int>, less: String, more: String, change: @escaping (Int) -> Void) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(name).font(look.serif(19, bold: true))
      HStack(spacing: 6) {
        Button("−") { change(-1) }.buttonStyle(ChoiceButton(isOff: value <= range.lowerBound)).frame(width: 52).accessibilityLabel(less)
        Text("\(value)").font(look.serif(24, bold: true)).frame(maxWidth: .infinity).accessibilityLabel("\(name) \(value)")
        Button("+") { change(1) }.buttonStyle(ChoiceButton(isOff: value >= range.upperBound)).frame(width: 52).accessibilityLabel(more)
      }
    }
    .frame(maxWidth: .infinity)
  }
}

/// A finished cavern as a code to send.
struct ShareSheet: View {
  @ObservedObject var game: Game
  var code: String
  @Environment(\.look) private var look
  @State private var hasCopied = false

  var body: some View {
    PaperSheet(kicker: game.cavern?.name ?? "Workshop", title: "Share code") {
      Text(code).font(.system(size: 21, weight: .bold, design: .monospaced)).tracking(1).multilineTextAlignment(.center).textSelection(.enabled)
        .frame(maxWidth: .infinity).padding(12).fixedSize(horizontal: false, vertical: true)
        .background {
          RoundedRectangle(cornerRadius: 12).fill(Color.paperShade)
          RoundedRectangle(cornerRadius: 12).strokeBorder(Color.ink.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        }
        .padding(.vertical, 6).accessibilityLabel("Share code \(code)").accessibilityIdentifier("share-code")
      SheetText(hasCopied ? "Copied." : "Anyone with Glimmerdeep can play it from their Workshop.")
    } buttons: {
      ShareLink(item: code) { Text("Send") }.buttonStyle(PaperButton(kind: .primary)).accessibilityLabel("Send the code")
      Button("Copy") {
        game.copy(code)
        hasCopied = true
      }
      .buttonStyle(PaperButton()).accessibilityLabel("Copy the code")
      Button("Done") { game.dismissSheet() }.buttonStyle(PaperButton()).accessibilityLabel("Close the share code")
    }
  }
}

/// A cavern someone else made.
struct CodeSheet: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @State private var code = ""
  @FocusState private var isTyping: Bool

  var body: some View {
    PaperSheet(kicker: "Workshop", title: "Play a code", scrolls: false) {
      HStack(spacing: 10) {
        TextField("", text: $code, prompt: Text("Paste a code").foregroundColor(Color(hex: 0x6A5A70)))
          .font(.system(size: 19, weight: .bold, design: .monospaced)).foregroundColor(.ink)
          .textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.go).focused($isTyping).onSubmit(play)
          .padding(.horizontal, 12).frame(minHeight: 56)
          .background {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xFFFDF6))
            RoundedRectangle(cornerRadius: 12).strokeBorder(Color.ink, lineWidth: 2)
          }
          .accessibilityLabel("Share code").accessibilityIdentifier("code")
        // the system's own button, so pasting asks for no permission
        PasteButton(payloadType: String.self) { texts in
          Task { @MainActor in code = texts.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? code }
        }
        .labelStyle(.iconOnly).buttonBorderShape(.capsule).tint(.inkSoft)
      }
      if let problem = game.codeProblem {
        Text(problem).font(look.sans(16, grows: true)).foregroundColor(look.ink(.rust)).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
          .accessibilityIdentifier("code-problem")
      }
    } buttons: {
      Button(game.isChecking ? "Checking…" : "Play") { play() }.buttonStyle(PaperButton(kind: .primary, isOff: game.isChecking)).disabled(game.isChecking)
        .accessibilityLabel("Play this code").accessibilityIdentifier("code-play")
      Button("Cancel") { game.dismissSheet() }.buttonStyle(PaperButton()).accessibilityLabel("Close play a code")
    }
    .onAppear { isTyping = true }
  }

  private func play() { Task { await game.play(code: code) } }
}
