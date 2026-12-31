import GlimmerCore
import GlimmerPlay
import SwiftUI

/// The keys of a keyboard joined to an iPad or iPhone. Holding Command lists them.
struct KeyCatcher: UIViewRepresentable {
  /// Off while someone types a code.
  var isListening: Bool
  var handle: (Game.Command) -> Void

  func makeUIView(context: Context) -> Catcher { Catcher(frame: .zero) }

  func updateUIView(_ view: Catcher, context: Context) {
    view.handle = handle
    view.isListening = isListening
  }

  final class Catcher: UIView {
    var handle: ((Game.Command) -> Void)?
    var isListening = false { didSet { listen() } }

    override var canBecomeFirstResponder: Bool { isListening }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      listen()
    }

    private func listen() {
      guard isListening, window != nil, !isFirstResponder else { return }
      // after the text field has given up the keyboard
      DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() }
    }

    private static let keys: [(command: Game.Command, title: String, inputs: [String])] = [
      (.act(.north), "Step north", [UIKeyCommand.inputUpArrow, "w"]),
      (.act(.east), "Step east", [UIKeyCommand.inputRightArrow, "d"]),
      (.act(.south), "Step south", [UIKeyCommand.inputDownArrow, "s"]),
      (.act(.west), "Step west", [UIKeyCommand.inputLeftArrow, "a"]),
      (.act(.lantern), "Use the lantern", [" ", "l"]),
      (.act(.wait), "Wait a turn", ["."]),
      (.undo, "Undo", ["z", "u", "\u{8}"]),
      (.restart, "Restart", ["r"]),
      (.hint, "Hint", ["h"]),
      (.sketch, "Sketch the critter", ["c"]),
      (.enter, "Go on", ["\r"]),
      (.back, "Back", [UIKeyCommand.inputEscape]),
    ]

    override var keyCommands: [UIKeyCommand]? {
      Self.keys.flatMap { key in
        key.inputs.enumerated().map { i, input in
          let command = UIKeyCommand(input: input, modifierFlags: [], action: #selector(pressed(_:)))
          command.wantsPriorityOverSystemBehavior = true
          if i == 0 { command.discoverabilityTitle = key.title }
          return command
        }
      }
    }

    @objc private func pressed(_ sender: UIKeyCommand) {
      guard let input = sender.input, let key = Self.keys.first(where: { $0.inputs.contains(input) }) else { return }
      handle?(key.command)
    }
  }
}
