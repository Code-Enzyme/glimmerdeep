import Foundation
import GlimmerArt
import GlimmerCore

/// One visit to a cavern: what the player's moves, taps and buttons do, what the board shows, and what the lines and
/// buttons around it say. The twin of the level half of src/game.js.
@MainActor
public final class LevelPlay: ObservableObject {
  /// Where Back goes.
  public enum Origin: Equatable, Sendable { case map, editor, workshop }

  public enum Button: Hashable, Sendable { case undo, restart, wait, lantern, hint }

  public struct Result: Equatable, Sendable {
    public var marks: StarMarks
    public var moves: Int
    public var best: LevelRecord?
    public var isFirst = false
    public var isImproved = false
    public var glimmer = 0
  }

  static let queueMost = 2
  nonisolated static let hintBudget = 150_000
  static let nudgeLasts = 4
  static let caughtBack = 3
  static let caughtPause = 0.45
  /// Moves of a hint's way the status line shows at once.
  public nonisolated static let wayShown = 10

  public let level: LevelDefinition
  /// Set for a Daily Glimmer cavern.
  public let day: Day?
  public let origin: Origin
  public let accent: String
  public let critter: CritterKind
  public let stage = Stage()

  @Published public private(set) var session: Session
  @Published public private(set) var result: Result?
  @Published public private(set) var isThinking = false
  /// Buttons that ask for a tap: a hint's next move, or the nudge toward Hint.
  @Published public private(set) var pulsing: Set<Button> = []
  @Published private var message = ""
  @Published private var critterNote = ""
  @Published private(set) var ladder: HintLadder?
  @Published private(set) var tutorial: Tutorial?
  /// The stuck nudge: nil when it is off or used up, 0 while armed, else the move count it shows until.
  @Published private var stuck: Int?
  @Published private var hasMoved = false
  @Published private var catches = 0
  private var nudgesAfterCatch = false

  private(set) var isCelebrating = false
  private(set) var queue: [Action] = []
  private(set) var walk: Walk?
  /// The hint's search, which runs beside the game.
  private(set) var search: Task<Void, Never>?
  private var attempt = 0   // counts undos, restarts and moves, so a late answer or rewind can tell it is late
  var finger: Finger?
  var fingers = 0

  unowned let game: Game
  var device: any Device { game.device }

  struct Walk {
    var steps: [Direction]
    var tiles: [Tile]
    var done = 0
  }

  init(_ level: LevelDefinition, day: Day?, origin: Origin, game: Game) throws {
    let content = game.content
    let save = game.save
    self.level = level
    self.day = day
    self.origin = origin
    self.game = game
    let isOwn = day == nil && origin == .map
    // a critter found on an earlier visit stays found
    session = try Session(level, found: isOwn && save.hasFoundCritter(level))
    let isNight = content.night.contains { $0.id == level.id }
    let chapter = content.chapter(of: level) ?? content.chapters[0]
    accent = day != nil ? Game.dailyAccent : isNight ? Game.gardenAccent : chapter.accent
    critter = (day != nil ? content.dailyCritter(level) : isNight ? content.critter(chapter: nil) : content.critter(chapter: chapter.id))
      ?? content.critters[0]
    // tutorials and the stuck nudge are for a cavern's first visits
    let isGuided = save.settings.tutorials && (day.map { save.daily[$0.key] == nil } ?? (isOwn && !save.isLit(level)))
    tutorial = isGuided && level.tutorial?.isEmpty == false ? Tutorial(level.tutorial) : nil
    stuck = isGuided && level.par != nil ? 0 : nil

    stage.onCue = { [weak self] in self?.device.play($0) }
    stage.onSettled = { [weak self] in self?.settled() }
    stage.onCelebrated = { [weak self] in self?.celebrated() }
    settingsChanged()
    stage.setLevel(
      session.state, accent: accent, facing: session.facing,
      critter: session.critter.map { Stage.HiddenCritter(tile: $0, kind: critter.kind, found: session.found) })
    refreshCoach()
  }

  /// Follows the settings: contrast, motion, the lantern's style and Bramble.
  func settingsChanged() {
    stage.highContrast = game.save.settings.contrast
    stage.reduced = game.isStill
    stage.lantern = game.save.lanternInUse
    stage.brambleFlies = Bramble.isShown(game.save)
  }

  // MARK: What the screen says

  public var kicker: String { day.map { "Daily Glimmer, \($0.shortLabel)" } ?? level.title }
  public var moves: Int { session.state.turn }
  public var isOver: Bool { session.state.solved || session.state.caught }
  /// Whether its record goes in the save.
  var isRecorded: Bool { origin == .map }

  public var counterLabel: String { "Moves: \(moves)." + (level.par.map { " Par: \($0)." } ?? "") }

  public enum Status: Equatable, Sendable {
    case text(String)
    /// How many Glowbuds are in bloom, one mark each.
    case blooms([Bool], String)
    case way(HintLadder.Way)

    /// In words, for VoiceOver.
    public var spoken: String {
      switch self {
      case .text(let text), .blooms(_, let text): return text
      case .way(let way):
        let shown = way.rest.prefix(LevelPlay.wayShown).map(\.word).joined(separator: ", ")
        return "Move \(way.index + 1) of \(way.total): \(shown)\(way.rest.count > LevelPlay.wayShown ? ", and more" : "")."
      }
    }
  }

  static let peekText = "Something small peeks out of the dark. Tap it to sketch it."
  static let offWayText = "Off the way. Undo to get back on it."
  static let caughtText = "The Hush caught you. Three steps back."

  /// The line under the top bar: a hint, the stuck nudge, the tutorial, the cavern's tip until the first move, else the
  /// bloom count.
  public var status: Status {
    let state = session.state
    if !message.isEmpty { return .text(message) }
    if !state.solved, let way = ladder?.following(state) { return .way(way) }
    if let stuck, stuck > 0 { return .text(stuckText) }
    if let say = coachStep?.say, !say.isEmpty { return .text(say) }
    if !critterNote.isEmpty { return .text(critterNote) }
    if isPeeking { return .text(Self.peekText) }
    if !hasMoved, let tip = level.tip, !tip.isEmpty { return .text(tip) }
    let blooms = state.buds.map(state.isInBloom)
    return .blooms(blooms, "\(state.bloomCount) of \(blooms.count) Glowbud\(blooms.count == 1 ? "" : "s") in bloom")
  }

  /// Points at the other open caverns when there are some.
  private var stuckText: String {
    let others = isRecorded && day == nil
      ? game.content.levels.filter { $0.id != level.id && !game.save.isLit($0) && game.isOpen($0) }.count : 0
    guard others > 0 else { return "Stuck? Hint helps a step at a time, and Undo steps back." }
    let words = ["two", "three", "four", "five", "six", "seven"]
    let count = others == 1 ? "one other cavern is"
      : "\(others - 2 < words.count ? words[others - 2] : String(others)) other caverns are"
    return "Stuck? Hint helps a step at a time, and \(count) open on the map."
  }

  /// The first time ever a critter shows, the status line says how to sketch it.
  private var isPeeking: Bool {
    game.save.settings.tutorials && game.save.critters.isEmpty && !session.state.solved && !session.found && session.critterShows
  }

  public func isEnabled(_ button: Button) -> Bool {
    switch button {
    case .undo: session.canUndo
    case .restart: session.canUndo || session.state.turn > 0
    case .wait, .hint: !isOver
    case .lantern: !isOver && session.canUseLantern
    }
  }

  /// The lantern button's word, and what VoiceOver says for it.
  public var lanternLabel: (short: String, spoken: String) {
    switch session.lanternUse ?? .pickUp {
    case .plant: ("Plant", "Plant the lantern")
    case .pickUp: ("Pick up", "Pick up the lantern")
    case .aim: ("Aim", "Aim the lantern")
    case .open: ("Open", "Open the lantern")
    }
  }

  /// The Hint button's second line: what the next hint costs, or what the one already paid for does next.
  public var hintLabel: (short: String, spoken: String) {
    switch ladder?.label(session.state) {
    case .more: return ("more", "Hint, next step free")
    case .shown: return ("shown", "Hint, the way is shown")
    case nil: break
    }
    let shop = game.save.shop
    let spoken = switch shop.hintCost(now: device.now) {
    case .free: "Hint, free"
    case .glimmer(let n): "Hint, \(n) Glimmer left"
    case .wait(let wait): "Hint, next free hint in \(Shop.minutes(wait))"
    }
    return (shop.hintLabel(now: device.now), spoken)
  }

  /// The button a tutorial step points at.
  public var coached: Button? {
    guard case .button(let name) = coachTarget else { return nil }
    return ["plant": .lantern, "wait": .wait, "undo": .undo, "hint": .hint][name]
  }

  /// The whole board in words, a sentence a line.
  public var words: [String] { BoardTalk.describe(session.state, par: level.par) }

  // MARK: Tutorials

  var coachStep: TutorialStep? { session.state.solved ? nil : tutorial?.current(session.state) }

  private var coachTarget: Tutorial.Target? {
    guard let step = coachStep, step.card == nil else { return nil }
    return Tutorial.target(step.point, session.state)
  }

  private func refreshCoach() {
    let target = coachTarget
    stage.coach = target.flatMap { target in
      target.tile == nil ? nil : Stage.Coach(target: target, gesture: Stage.Gesture(coachStep?.gesture))
    }
    let nudges = (stuck ?? 0) > 0 || nudgesAfterCatch
    if nudges { pulsing.insert(.hint) } else { pulsing.remove(.hint) }
  }

  /// A step that meets a new creature opens its rule card as soon as it comes up.
  func openTutorialCard() {
    if let card = coachStep?.card, game.sheet == nil { openCard(card) }
  }

  /// After a rule card closed: a tutorial's meet card is done then.
  func cardClosed() {
    stage.ahead = nil
    if coachStep?.card != nil {
      tutorial?.cardClosed()
      refreshCoach()
    }
  }

  private func tutorialAfter(_ next: GameState) {
    if next.solved { tutorial?.end() } else { tutorial?.advance(next) }
    guard let par = level.par, let stuck else { return }
    if next.solved {
      self.stuck = nil
    } else if stuck == 0, moves >= par + Tutorial.stuckAfter {
      self.stuck = moves + Self.nudgeLasts
    } else if stuck > 0, moves >= stuck {
      self.stuck = nil
    }
  }

  /// An undo, a restart or a hint sends the nudges away for the rest of the visit.
  private func dismissNudges() {
    if (stuck ?? 0) > 0 { stuck = nil }
    nudgesAfterCatch = false
  }

  func openCard(_ kind: String, preview: Preview? = nil) {
    guard let card = game.content.cards[kind] else { return }
    cancelWalk()
    queue = []
    stage.ahead = preview.map { Stage.Ahead(from: $0.from, to: $0.to) }
    game.sheet = .card(Card(kind: kind, title: card.title, text: card.text, preview: preview?.text, accent: accent))
    device.play(.ui)
  }

  // MARK: Moves

  /// One turn, played out on the board. False when it is not allowed.
  @discardableResult
  private func act(_ action: Action) -> Bool {
    guard !isOver else { return false }
    let before = session.state
    guard let next = session.act(action) else {
      stage.facing = session.facing
      stage.nudge(action.direction)
      device.play(.blocked)
      game.say(BoardTalk.describeRefusal(before, action))
      return false
    }
    attempt += 1
    clearHint()
    game.say(BoardTalk.describeTurn(next))
    hasMoved = true
    critterNote = ""
    tutorialAfter(next)
    stage.play(from: before, to: next, facing: session.facing, speed: queue.isEmpty ? 1 : 1.5)
    if let ladder, ladder.tier == 3 {
      if ladder.following(next) != nil { showWay() } else if !next.solved, ladder.index(of: before) != nil { message = Self.offWayText }
    }
    device.feel(.tick)
    if next.caught { caught() }
    refreshCoach()
    openTutorialCard()
    return true
  }

  /// The Hush crept onto Wren. The board plays the catch; once it settles, three moves go back.
  private func caught() {
    queue = []
    cancelWalk()
    catches += 1
    if catches >= 2 { nudgesAfterCatch = true }
    message = Self.caughtText
    device.feel(.tap)
  }

  private func rewindAfterCatch() {
    let was = attempt
    device.after(Self.caughtPause) { [weak self] in
      guard let self, attempt == was, session.state.caught else { return }
      let before = session.state
      session.rewind(Self.caughtBack)
      attempt += 1
      stage.glide(from: before, to: session.state, facing: session.facing)
      showWay()
      refreshCoach()
    }
  }

  /// A move asked for by the player. It waits its turn while the board is still moving.
  public func ask(_ action: Action) {
    cancelWalk()
    guard game.sheet == nil, !isCelebrating, !isOver else { return }
    if stage.isBusy {
      if queue.count < Self.queueMost { queue.append(action) }
      return
    }
    act(action)
  }

  private func settled() {
    if session.state.solved {
      if !isCelebrating { celebrate() }
    } else if session.state.caught {
      rewindAfterCatch()
    } else {
      // whatever is waiting: moves asked for first, then the next step of a tapped walk
      while !queue.isEmpty { if act(queue.removeFirst()) { return } }
      if walk != nil { stepWalk() }
    }
  }

  @discardableResult
  public func undo() -> Bool {
    cancelWalk()
    queue = []
    let before = session.state
    guard session.undo() else {
      device.play(.blocked)
      return false
    }
    attempt += 1
    game.note(.undos)
    stepBack(from: before)
    showWay()
    // the Glowbuds' scale steps back once for each bloom lost; it stands in for the undo sound
    let lost = before.bloomCount - session.state.bloomCount
    if lost > 0 { for _ in 0..<lost { device.play(.budOff) } } else { device.play(.undo) }
    game.say(BoardTalk.describeBack(session.state, restarted: false))
    return true
  }

  @discardableResult
  public func restart() -> Bool {
    cancelWalk()
    queue = []
    let before = session.state
    guard session.restart() else {
      device.play(.blocked)
      return false
    }
    attempt += 1
    game.note(.restarts)
    ladder = nil   // a fresh attempt, with no hints used
    tutorial?.restart()
    stepBack(from: before)
    device.play(.restart)
    game.say(BoardTalk.describeBack(session.state, restarted: true))
    return true
  }

  private func stepBack(from before: GameState) {
    critterNote = ""
    stopSearch()
    dismissNudges()
    clearHint()
    if case .card = game.sheet { game.closeSheet() }
    if game.sheet == .result { game.closeSheet() }
    isCelebrating = false
    result = nil
    stage.endCelebration()
    stage.glide(from: before, to: session.state, facing: session.facing)
    refreshCoach()
  }

  // MARK: Tapping

  func tap(_ tile: Tile) {
    guard game.sheet == nil, !isCelebrating, !session.state.solved else { return }
    // the hidden critter, while it shows, comes before walking there or tapping Wren
    if session.critter == tile, sketchCritter() { return }
    let state = session.state
    if state.caught { return }
    if tile == state.wren { return ask(.lantern) }
    queue = []
    guard let steps = session.path(to: tile) else {
      if let direction = Direction.allCases.first(where: { state.wren.stepped($0) == tile }) {
        ask(Action(direction))   // bumps, with the usual shake
      } else {
        stage.cross(tile)
        device.play(.blocked)
        game.say("Wren can't get there.")
      }
      return
    }
    var at = state.wren
    let tiles = steps.map { step in
      at = at.stepped(step)
      return at
    }
    walk = Walk(steps: steps, tiles: tiles)
    stage.path = tiles
    if !stage.isBusy { stepWalk() }
  }

  /// One step of the walk. Each is a whole turn, so the way is checked again as the cave answers.
  private func stepWalk() {
    guard var now = walk, now.done < now.steps.count else { return cancelWalk() }
    let step = now.steps[now.done]
    now.done += 1
    walk = now
    stage.path = Array(now.tiles.dropFirst(now.done))
    if !act(Action(step)) || now.done >= now.steps.count { cancelWalk() }
  }

  func cancelWalk() {
    walk = nil
    stage.path = []
  }

  /// A tap on the critter while it shows. Not a move. True when it was sketched just now.
  @discardableResult
  public func sketchCritter() -> Bool {
    guard !session.state.solved, let tile = session.critter, session.sketch() else { return false }
    if isRecorded, day == nil { game.change { $0.findCritter(level) } }
    stage.critter?.found = true
    stage.sketch(tile)
    critterNote = "Wren sketched a \(critter.name) for the Journal."
    device.play(.spot)
    device.feel(.tap)
    device.announce(critterNote)
    return true
  }

  // MARK: Hints

  public func requestHint() {
    guard !isOver, !isCelebrating, !isThinking, game.sheet == nil else { return }
    let state = session.state
    // on the way of a hint already paid for, the next of its three steps is free
    if ladder?.index(of: state) != nil {
      cancelWalk()
      queue = []
      dismissNudges()
      device.play(.hint)
      game.note(.hints)
      show(ladder?.climb(state))
      refreshCoach()
      return
    }
    // paid for when asked, whatever it finds; with nothing to pay with, the store says when the next free one comes
    var paid = false
    let now = device.now
    game.change { paid = $0.shop.payHint(now: now) }
    guard paid else {
      device.play(.ui)
      return game.openShop(.hint)
    }
    cancelWalk()
    queue = []
    isThinking = true
    session.hints += 1
    game.note(.hints)
    dismissNudges()
    refreshCoach()
    device.play(.hint)
    let was = attempt
    search = Task { [weak self] in
      let found = await Task.detached(priority: .userInitiated) { Solver.solve(state, limit: Self.hintBudget) }.value
      guard let self, !Task.isCancelled else { return }
      stopSearch()
      guard attempt == was else { return }
      if found.solved, !found.moves.isEmpty {
        ladder = HintLadder(state, moves: found.moves, feature: level.feature)
        show(ladder?.climb(state))
      } else {
        showDeadEnd()
      }
    }
  }

  func stopSearch() {
    search?.cancel()
    search = nil
    isThinking = false
  }

  private func show(_ step: HintLadder.Step?) {
    switch step {
    case nil: break
    case .piece(let piece):
      clearHint()
      stage.hint = .tile(piece.tile)
      message = piece.text
    case .move(let action): show(action)
    case .way: showWay()
    }
    if step != nil { device.announce(status.spoken) }
  }

  private func show(_ action: Action) {
    clearHint()
    if let direction = action.direction {
      stage.hint = .step(direction)
      message = "Hint: step \(direction.word)."
      return
    }
    stage.hint = .wren
    if action == .wait {
      message = "Hint: wait a turn."
      pulsing.insert(.wait)
      return
    }
    message = switch session.lanternUse {
    case .plant: "Hint: set the lantern down here."
    case .aim: "Hint: aim the lantern from here."
    case .open: "Hint: open the lantern again."
    case .pickUp, nil: "Hint: pick the lantern up."
    }
    pulsing.insert(.lantern)
  }

  private func showDeadEnd() {
    clearHint()
    message = session.canUndo ? "No way forward from here. Step back a move or two." : "No way forward that I can find from here."
    if session.canUndo { pulsing.insert(.undo) }
    device.announce(message)
  }

  private func clearHint() {
    stage.hint = nil
    message = ""
    pulsing.subtract([.undo, .lantern, .wait])
  }

  /// The whole way, while Wren is on it: the board points at the next move, and the status line lists the rest.
  private func showWay() {
    guard !session.state.solved, let way = ladder?.following(session.state) else { return }
    show(way.move)
    message = ""
  }

  // MARK: Solved

  private func celebrate() {
    isCelebrating = true
    cancelWalk()
    queue = []
    var result = Result(marks: session.marks, moves: moves)
    let stars = result.marks.stars
    game.note(.solves)
    if let day {
      let today = game.today
      game.change { save in
        let old = save.daily[day.key]
        let done = save.finishDaily(day, today: today, moves: result.moves, stars: stars)
        result.isFirst = old == nil
        result.isImproved = old.map { result.moves < $0.moves } ?? false
        result.best = done.record
        result.glimmer = done.glimmer
      }
    } else if isRecorded {
      game.change { save in
        let old = save.levels[level.id]
        result.isFirst = old == nil
        result.isImproved = old.map { result.moves < $0.moves } ?? false
        result.best = save.record(level.id, moves: result.moves, stars: stars)
      }
    }
    self.result = result
    stage.celebrate()
    device.play(.solve)
    device.feel(.success)
  }

  private func celebrated() {
    guard session.state.solved, isCelebrating, result != nil else { return }
    game.sheet = .result
  }

  public var resultKicker: String {
    if day != nil { return kicker }
    return "\(level.title) lit"
  }

  public var resultMoves: String {
    let n = result?.moves ?? moves
    return "\(n) move\(n == 1 ? "" : "s")" + (level.par.map { "  ·  par \($0)" } ?? "")
  }

  public var resultMarks: [(isEarned: Bool, text: String)] {
    guard let marks = result?.marks else { return [] }
    let critterText = session.critter == nil ? "No critter in this cavern"
      : marks.critter ? "Found the \(critter.name)" : "A critter hides in the dark"
    return [(marks.solved, "Solved"), (marks.par, level.par == nil ? "Par" : "At or under par"), (marks.critter, critterText)]
  }

  /// How it compares with earlier visits, and the Glimmer it earned.
  public var resultNote: String? {
    guard let result else { return nil }
    var lines: [String] = []
    if let best = result.best, !result.isFirst {
      lines.append(result.isImproved ? "A new best: \(best.moves) moves."
        : "Your best: \(best.moves) move\(best.moves == 1 ? "" : "s"), \(best.stars) of 3 star moss.")
    }
    if result.glimmer > 0 { lines.append("+\(result.glimmer) Glimmer for lighting today's cavern.") }
    return lines.isEmpty ? nil : lines.joined(separator: " ")
  }

  /// Leaving for good: nothing late may answer into another screen.
  func leave() {
    stopSearch()
    cancelWalk()
    queue = []
    endTouch()
    attempt += 1
  }
}

extension Action {
  /// One word, as the status line reads a hint's way out.
  var word: String { direction?.word ?? (self == .lantern ? "lantern" : "wait") }
}

/// A rule card on show.
public struct Card: Equatable, Sendable {
  public var kind: String
  public var title: String
  public var text: String
  /// What a held creature does next turn.
  public var preview: String?
  public var accent: String
}
