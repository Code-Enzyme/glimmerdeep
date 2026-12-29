import Foundation
import GlimmerArt
import GlimmerCore
import Testing

@testable import GlimmerPlay

private let content = GameContent.shared
private func level(_ id: String) -> LevelDefinition { content.level(id: id)! }
private func levels(_ chapter: Int, upTo n: Int = 19) -> [LevelDefinition] { Array(content.chapters[chapter - 1].levels.prefix(n)) }

@MainActor @Suite struct LevelTests {
  @Test func theFirstLaunchLeadsThroughThePrologueIntoTheFirstCavern() {
    let bench = Bench()
    let game = bench.game
    #expect(game.screen == .title && game.titleProgress == nil)
    game.startPlaying()
    #expect(game.screen == .story && game.pageButton == "Light the lantern")
    game.nextPage()
    #expect(game.screen == .level && bench.level.level.id == "1-1" && bench.level.kicker == "Level 1-1")
    #expect(bench.level.stage.coach != nil, "the tutorial points at something")
    #expect(bench.device.kept.last?.seen == ["prologue"])

    bench.solve()
    let play = bench.level
    #expect(game.sheet == .result && play.result?.isFirst == true && play.resultNote == nil)
    #expect(play.resultKicker == "Level 1-1 lit" && play.resultMoves == "\(play.level.par!) moves  ·  par \(play.level.par!)")
    #expect(bench.device.kept.last?.levels["1-1"]?.moves == play.level.par)
    #expect(bench.device.haptics.last == .success && bench.device.sounds.contains(.solve))
    #expect(game.hasNext)
    game.playNext()
    #expect(bench.level.level.id == "1-2" && game.sheet == nil)
    game.leaveCavern()
    #expect(game.screen == .map && game.mapSpot == .level("1-2") && game.titleProgress == "1 of 133 caverns lit")
  }

  @Test func everyFreeCavernPlaysToItsResult() {
    // the whole first chapter, as a player who follows the best way would see it
    let bench = Bench()
    for def in levels(1) {
      #expect(bench.game.open(def))
      if bench.game.sheet != nil { bench.game.dismissSheet() }
      for move in Solver.solve(bench.level.session.state).moves {
        bench.level.ask(move)
        bench.settle()
        if case .card = bench.game.sheet { bench.game.dismissSheet() }
      }
      bench.settle()
      #expect(bench.game.sheet == .result, "\(def.id)")
    }
    #expect(bench.game.save.levels.count == 19 && bench.game.workshopIsOpen)
  }

  @Test func movesWaitTheirTurnAndAtMostTwoAreRemembered() throws {
    let bench = Bench(Bench.lit(levels(1)))
    bench.game.open(level("1-3"))
    bench.settle()
    let play = bench.level
    let moves = Solver.solve(play.session.state).moves
    try #require(moves.count >= 4)
    for move in moves.prefix(4) { play.ask(move) }
    #expect(play.moves == 1 && play.queue == Array(moves[1...2]))
    bench.settle()
    #expect(play.moves == 2)
    bench.settle()
    bench.settle()
    #expect(play.moves == 3 && play.queue.isEmpty)
  }

  @Test func aBlockedStepShakesAndSaysWhy() {
    let bench = Bench()
    bench.game.open(level("1-1"))
    let blocked = Direction.allCases.first { !bench.level.session.state.canWrenEnter(bench.level.session.state.wren.stepped($0)) }!
    bench.level.ask(Action(blocked))
    #expect(bench.level.moves == 0 && bench.device.sounds.last == .blocked && bench.level.stage.facing == blocked)
    #expect(bench.device.announced.last?.isEmpty == false)
  }

  @Test func undoAndRestartTakeEverythingBack() {
    let bench = Bench()
    bench.game.open(level("1-1"))
    let play = bench.level
    #expect(!play.isEnabled(.undo) && !play.isEnabled(.restart))
    play.undo()
    #expect(bench.device.sounds.last == .blocked)
    let moves = Solver.solve(play.session.state).moves
    bench.play(Array(moves.prefix(2)))
    #expect(play.moves == 2 && play.isEnabled(.undo))
    play.undo()
    #expect(play.moves == 1 && bench.device.sounds.last == .undo)
    play.restart()
    #expect(play.moves == 0 && bench.device.sounds.last == .restart && play.isEnabled(.undo))
    bench.settle()
    // undo after the result takes the last move back and the result with it
    bench.solve()
    #expect(bench.game.sheet == .result)
    play.undo()
    #expect(bench.game.sheet == nil && play.result == nil && !play.session.state.solved && play.isEnabled(.hint))
    let note = bench.game.save.notes["1-1"]
    #expect(note?.undos == 2 && note?.restarts == 1 && note?.solves == 1 && note?.visits == 1)
  }

  // MARK: Fingers

  /// The middle of a tile, in the board's points.
  private func middle(_ tile: Tile, _ play: LevelPlay) -> (x: Double, y: Double) {
    let l = play.stage.layout!
    return (l.x + (Double(tile.x) + 0.5) * l.tile, l.y + (Double(tile.y) + 0.5) * l.tile)
  }

  @Test func aTapWalksThereAndAnyTouchStopsTheWalk() throws {
    let bench = Bench(Bench.lit(levels(1)))
    bench.game.open(level("1-8"))
    bench.settle()
    let play = bench.level
    let far = try #require(
      play.session.state.allTiles.compactMap { t in play.session.path(to: t).map { (t, $0.count) } }.max { $0.1 < $1.1 })
    try #require(far.1 >= 3)
    let at = middle(far.0, play)
    play.touchDown(x: at.x, y: at.y, at: 0)
    play.touchUp()
    #expect(play.walk?.steps.count == far.1 && play.moves == 1)
    bench.settle()
    #expect(play.moves == 2)
    play.touchDown(x: at.x, y: at.y, at: 0)
    play.touchUp()
    #expect(play.walk == nil && play.stage.path.isEmpty)
    bench.settle()
    #expect(play.moves == 2, "that touch only stopped the walk")
  }

  @Test func aSwipeStepsAndDraggingOnKeepsStepping() throws {
    let bench = Bench()
    bench.game.open(level("1-1"))
    bench.settle()
    let play = bench.level
    let way = Direction.allCases.first { play.session.state.canWrenEnter(play.session.state.wren.stepped($0)) }!
    play.touchDown(x: 100, y: 100, at: 0)
    play.touchMoved(x: 100 + Double(way.dx) * 20, y: 100 + Double(way.dy) * 20)
    #expect(play.moves == 0, "too short yet")
    play.touchMoved(x: 100 + Double(way.dx) * 26, y: 100 + Double(way.dy) * 26)
    #expect(play.moves == 1)
    play.touchMoved(x: 100 + Double(way.dx) * 60, y: 100 + Double(way.dy) * 60)
    #expect(play.queue.isEmpty, "the next step takes about a tile")
    play.touchMoved(x: 100 + Double(way.dx) * 140, y: 100 + Double(way.dy) * 140)
    #expect(play.queue == [Action(way)])
    play.touchUp()
  }

  @Test func aHoldOpensTheRuleCardAndShowsWhatTheCreatureDoesNext() throws {
    let bench = Bench(Bench.lit(levels(1)))
    let def = try #require(levels(1).first { !$0.species.isEmpty })
    bench.game.open(def)
    bench.settle()
    let play = bench.level
    let moth = play.session.state.creatures[0]
    let at = middle(moth.tile, play)
    play.touchDown(x: at.x, y: at.y, at: 0)
    #expect(play.stage.press?.tile == moth.tile)
    bench.device.pass(0.5)
    guard case .card(let card) = bench.game.sheet else {
      Issue.record("no card")
      return
    }
    #expect(card.kind == "M" && card.preview?.hasPrefix("If Wren waits,") == true && play.stage.ahead?.from == moth.tile)
    play.touchUp()
    #expect(play.moves == 0, "lifting the finger is not a tap")
    bench.game.dismissSheet()
    #expect(play.stage.ahead == nil)
    // a finger that wanders off is no hold
    play.touchDown(x: at.x, y: at.y, at: 0)
    play.touchMoved(x: at.x + 14, y: at.y)
    bench.device.pass(0.5)
    #expect(bench.game.sheet == nil)
    play.touchUp()
    #expect(play.moves == 0)
  }

  // MARK: Hints

  @Test func aHintHelpsAStepAtATimeAndIsPaidForOnce() async {
    let bench = Bench(Bench.lit(levels(1)))
    bench.game.open(level("1-8"))
    bench.settle()
    let play = bench.level
    #expect(play.hintLabel.short == "free")
    play.requestHint()
    #expect(play.isThinking)
    await play.search?.value
    #expect(!play.isThinking && play.hintLabel.short == "more" && play.status.spoken.hasPrefix("Hint: think about"))
    play.requestHint()
    #expect(play.status.spoken.hasPrefix("Hint: ") && play.stage.hint != nil)
    play.requestHint()
    #expect(play.hintLabel.short == "shown")
    guard case .way(let way) = play.status else {
      Issue.record("the whole way should show")
      return
    }
    #expect(way.index == 0 && way.total == play.level.par)
    // following it keeps it up; leaving it says so
    bench.play([way.move])
    guard case .way(let next) = play.status else {
      Issue.record("still on the way")
      return
    }
    #expect(next.index == 1)
    let off = Action.allCases.first { $0 != next.move && play.session.state.step($0) != nil && play.ladder?.following(play.session.state.step($0)!) == nil }
    if let off {
      bench.play([off])
      #expect(play.status == .text(LevelPlay.offWayText))
      play.undo()
      #expect(play.status == .way(next))
    }
    #expect(bench.game.save.shop.glimmer == 3 && bench.game.save.notes["1-8"]?.hints == 3)
    play.restart()
    play.requestHint()
    await play.search?.value
    #expect(bench.game.save.shop.glimmer == 2, "a fresh attempt pays again")
  }

  @Test func withNothingToPayWithTheStoreOpens() {
    var save = Bench.lit(levels(1))
    save.shop.glimmer = 0
    let bench = Bench(save)
    bench.game.change { _ = $0.shop.payHint(now: bench.device.now) }
    bench.game.open(level("1-8"))
    #expect(bench.level.hintLabel.short == "in 10 min")
    bench.level.requestHint()
    #expect(bench.game.sheet == .shop && bench.game.shopWhy == "No Glimmer left. The next free hint comes in 10 min.")
    #expect(!bench.level.isThinking)
  }

  @Test func theStuckNudgeComesAndGoes() {
    let bench = Bench(Bench.lit(levels(1, upTo: 4)))
    bench.game.open(level("1-5"))
    if bench.game.sheet != nil { bench.game.dismissSheet() }
    let play = bench.level
    var shownAt: [Int] = []
    for _ in 0..<(play.level.par! + 14) {
      bench.play([.wait])
      if play.session.state.caught || play.session.state.solved { break }
      if play.status.spoken.hasPrefix("Stuck?") { shownAt.append(play.moves) }
    }
    let from = play.level.par! + Tutorial.stuckAfter
    #expect(shownAt == Array(from..<(from + 4)))
    #expect(!play.pulsing.contains(.hint))
  }

  // MARK: The Hush

  /// The shortest way to be caught, found by trying everything.
  private func wayToACatch(_ def: LevelDefinition) -> [Action]? {
    guard let start = try? GameState(def) else { return nil }
    var seen: Set = [start.key]
    var ways: [(GameState, [Action])] = [(start, [])]
    var head = 0
    while head < ways.count, head < 20_000 {
      let (state, moves) = ways[head]
      head += 1
      for action in Action.allCases {
        guard let next = state.step(action), !next.solved else { continue }
        if next.caught { return moves + [action] }
        if seen.insert(next.key).inserted { ways.append((next, moves + [action])) }
      }
    }
    return nil
  }

  @Test func aCatchTakesThreeStepsBack() throws {
    let (def, careless) = try #require(content.levels.lazy.filter(\.isEncounter).compactMap { def in wayToACatch(def).map { (def, $0) } }.first)
    var save = Bench.lit(content.levels)
    save.shop.full = true
    let bench = Bench(save)
    bench.game.open(def)
    let play = bench.level
    bench.play(Array(careless.dropLast()))
    play.ask(careless.last!)
    #expect(play.session.state.caught && play.status == .text(LevelPlay.caughtText))
    let moves = play.moves
    play.ask(.wait)
    #expect(play.moves == moves, "nothing moves while the Hush closes in")
    bench.settle()
    bench.device.pass(0.5)
    #expect(!play.session.state.caught && play.moves == max(0, moves - 3))
  }

  // MARK: Critters

  @Test func aSketchedCritterEarnsItsMoss() throws {
    let def = levels(1)[0]
    let bench = Bench(Bench.lit([def], stars: 2))
    bench.game.open(def)
    let play = bench.level
    let tile = try #require(play.session.critter)
    for move in Solver.lightRoute(play.session.state, to: tile) ?? [] { bench.play([move]) }
    try #require(play.session.critterShows)
    #expect(play.sketchCritter() && !play.sketchCritter())
    #expect(play.status.spoken == "Wren sketched a \(play.critter.name) for the Journal.")
    #expect(bench.device.kept.last?.critters == ["1-1"] && play.stage.critter?.found == true)
    #expect(bench.game.save.levels["1-1"]?.stars == 3)
    bench.game.open(def)
    #expect(bench.level.session.found, "found once is found for good")
  }

  @Test func boardTalkSaysEachMove() {
    let bench = Bench()
    bench.game.setTalk(true)
    #expect(bench.device.spoken == ["Board talk is on."])
    bench.game.open(level("1-1"))
    let said = bench.device.spoken.count
    bench.play([Solver.solve(bench.level.session.state).moves[0]])
    #expect(bench.device.spoken.count == said + 1 && bench.device.announced.last == bench.device.spoken.last)
    bench.game.describe()
    #expect(bench.game.sheet == .talk(bench.level.words))
    let hushes = bench.device.hushes
    bench.game.leaveCavern()
    #expect(bench.device.hushes > hushes && bench.game.screen == .map)
  }
}
