import GlimmerCore
import GlimmerPlay
import SwiftUI

/// A cavern: its name and what to know about it, the board, and the buttons under the thumb. On a wide screen the buttons
/// stand beside the board.
struct LevelScreen: View {
  @ObservedObject var game: Game
  @ObservedObject var play: LevelPlay
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

  private var isLeft: Bool { game.save.settings.hand == .left }
  /// VoiceOver can't swipe on the board, so it always gets the arrows.
  private var showsArrows: Bool { game.save.settings.arrows || voiceOver }

  var body: some View {
    Group {
      if room.isWide {
        HStack(spacing: 0) {
          if isLeft { rail }
          VStack(spacing: 0) {
            head
            board
          }
          if !isLeft { rail }
        }
      } else {
        VStack(spacing: 0) {
          head
          board
          VStack(spacing: 8) {
            if showsArrows { HStack(spacing: 6) { ForEach([Direction.west, .north, .south, .east], id: \.self, content: arrow) } }
            // the wait for a free hint counts down in the Hint button
            TimelineView(.periodic(from: .now, by: 20)) { _ in
              HStack(spacing: room.isNarrow ? 4 : room.isRoomy ? 12 : 6) {
                ForEach(isLeft ? tools.reversed() : tools, id: \.self) { tool($0, fillsRow: true).frame(maxWidth: 132) }
              }
              .fixedSize(horizontal: false, vertical: true)   // all as tall as the tallest
            }
          }
          .padding(.horizontal, room.isNarrow ? 5 : 8).padding(.vertical, room.isRoomy ? 12 : 8)
          .frame(maxWidth: .infinity)
          .background { Color.plumBar.overlay(alignment: .top) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.bottom, .horizontal]) }
        }
      }
    }
    .background { Color.plumDeep.ignoresSafeArea() }
    .accessibilityElement(children: .contain)
    .accessibilityAction(.magicTap) { play.ask(.lantern) }
    .accessibilityAction(.escape) { game.leaveCavern() }
  }

  private let tools: [LevelPlay.Button] = [.undo, .restart, .wait, .lantern, .hint]

  private var board: some View {
    BoardView(play: play, isStill: look.isStill)
      .background(Color.plum)
      .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
      .ignoresSafeArea(edges: [.horizontal, .bottom])   // the cave runs to the edges of the screen; the grid stays clear of them
  }

  // MARK: The top

  private var head: some View {
    VStack(spacing: 0) {
      TopBar(back: game.backLabel, kicker: play.kicker, title: play.level.name, isMirrored: isLeft, goBack: game.leaveCavern) {
        HStack(spacing: 8) {
          if isLeft { counter }
          if game.save.settings.talk { RoundButton(icon: "speech", label: "Describe the board", action: game.describe) }
          if !isLeft { counter }
        }
      }
      .padding(.top, 6)
      StatusLine(status: play.status)
    }
    .background {
      LinearGradient(colors: [.plumDeep, .plumBar], startPoint: .top, endPoint: .bottom)
        .overlay(alignment: .bottom) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.top, .horizontal])
    }
  }

  private var counter: some View {
    CounterTag(number: "\(play.moves)", text: play.level.par.map { " / par \($0)" } ?? " moves")
      .accessibilityElement(children: .ignore).accessibilityLabel(play.counterLabel).accessibilityIdentifier("counter")
  }

  // MARK: The buttons

  private var rail: some View {
    VStack(spacing: 10) {
      Spacer(minLength: 0)
      TimelineView(.periodic(from: .now, by: 20)) { _ in VStack(spacing: 10) { ForEach(tools, id: \.self) { tool($0) } } }
      if showsArrows {
        VStack(spacing: 6) {
          arrow(.north).frame(width: 60)
          HStack(spacing: 6) {
            arrow(.west)
            arrow(.east)
          }
          arrow(.south).frame(width: 60)
        }
        .padding(.top, 8)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 10).padding(.vertical, 12).frame(width: 148)
    .background {
      Color.plumBar.overlay(alignment: isLeft ? .trailing : .leading) { Color.ink.frame(width: 2) }.ignoresSafeArea(edges: [.vertical, isLeft ? .leading : .trailing])
    }
  }

  private func arrow(_ direction: Direction) -> some View {
    let turns: Double = [.north: -90, .east: 0, .south: 90, .west: 180][direction] ?? 0
    return Button { play.ask(Action(direction)) } label: { Picture("icon.arrow", width: 30).rotationEffect(.degrees(turns)) }
      .buttonStyle(BarButton(isOff: play.isOver, shape: direction == .north || direction == .east ? .smallToo : .small, minHeight: room.isShort ? 52 : 56))
      .accessibilityLabel("Step \(direction.word)").accessibilityIdentifier("arrow-\(direction.word)")
  }

  @ViewBuilder private func tool(_ button: LevelPlay.Button, fillsRow: Bool = false) -> some View {
    let isOff = !play.isEnabled(button)
    let pulses = play.pulsing.contains(button)
    let isCoached = play.coached == button && !pulses
    let ring: Color? = pulses ? .amber : isCoached ? .coach : button == .lantern && !isOff ? .amber : nil
    let words = words(button)
    Button { press(button) } label: {
      BarLabel(icon: words.icon, word: words.short, note: button == .hint ? play.hintLabel.short : nil)
        .modifier(Thinking(isOn: button == .hint && play.isThinking))
    }
    .buttonStyle(BarButton(isOff: isOff, ring: ring, shape: button == .restart || button == .lantern ? .smallToo : .small, minHeight: room.isShort ? 58 : room.isRoomy && room.height > 700 ? 76 : 64, fillsRow: fillsRow))
    .modifier(Pulse(color: isCoached ? .coach : .amber, isOn: pulses || isCoached))
    .off(isOff)
    .accessibilityElement(children: .ignore).accessibilityLabel(words.spoken).accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("tool-\(words.icon)")
    .accessibilityShowsLargeContentViewer {
      Picture("icon.\(words.icon)", width: 60)
      Text(words.spoken)
    }
  }

  private func words(_ button: LevelPlay.Button) -> (icon: String, short: String, spoken: String) {
    switch button {
    case .undo: ("undo", "Undo", "Undo")
    case .restart: ("restart", "Restart", "Restart level")
    case .wait: ("wait", "Wait", "Wait one turn")
    case .lantern: ("lantern", play.lanternLabel.short, play.lanternLabel.spoken)
    case .hint: ("hint", "Hint", play.hintLabel.spoken)
    }
  }

  private func press(_ button: LevelPlay.Button) {
    switch button {
    case .undo: play.undo()
    case .restart: play.restart()
    case .wait: play.ask(.wait)
    case .lantern: play.ask(.lantern)
    case .hint: play.requestHint()
    }
  }
}

/// The line under the top bar.
struct StatusLine: View {
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  var status: LevelPlay.Status

  var body: some View {
    let font = look.serif(room.isRoomy ? 18 : 15, italic: true, grows: true)
    Group {
      switch status {
      case .text(let text): Text(text)
      case let .blooms(blooms, text):
        HStack(spacing: 8) {
          HStack(spacing: 3) { ForEach(blooms.indices, id: \.self) { BloomMark(isOn: blooms[$0]) } }
          Text(text)
        }
      case .way(let way):
        HStack(spacing: 8) {
          Text("Move \(way.index + 1) of \(way.total)").fixedSize()
          HStack(spacing: 2) {
            ForEach(Array(way.rest.prefix(LevelPlay.wayShown).enumerated()), id: \.offset) { i, action in WayMark(action: action, isNext: i == 0) }
            if way.rest.count > LevelPlay.wayShown { Text("…") }
          }
        }
      }
    }
    .font(font).foregroundColor(look.light(Color(hex: 0xE4D5B6))).multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    // room for two lines, so the board stays put when a short line follows a long one
    .frame(maxWidth: .infinity, minHeight: (room.isRoomy ? 46 : 38) * look.scale)
    .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 6)
    .accessibilityElement(children: .ignore).accessibilityLabel(status.spoken).accessibilityAddTraits([.isStaticText, .updatesFrequently])
    .accessibilityIdentifier("status")
  }
}

/// The Hint button while it looks for a way.
private struct Thinking: ViewModifier {
  @Environment(\.look) private var look
  var isOn: Bool
  @State private var isTilted = false

  func body(content: Content) -> some View {
    content.opacity(isOn ? 0.7 : 1).rotationEffect(.degrees(isOn && isTilted ? 6 : 0))
      .animation(isOn && !look.isStill ? .easeInOut(duration: 0.4).repeatForever(autoreverses: true) : .default, value: isTilted)
      .onChange(of: isOn) { isTilted = $0 }
  }
}
