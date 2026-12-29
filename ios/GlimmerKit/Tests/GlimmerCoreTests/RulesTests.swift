import Foundation
import Testing

@testable import GlimmerCore

/// The rules a player feels, one at a time, in small caverns (SPEC sections 2 to 4 and 17).
@Suite struct RulesTests {
  @Test func aMothBridgesAPuddleAndWrenWalksAcross() throws {
    let start = try GameState(content.levels[0])
    let bridged = try start.playing("E")
    #expect(bridged.events.contains(.settled("M1", Tile(4, 1))))
    #expect(bridged.terrain(at: Tile(4, 1)) == .bridge)
    #expect(bridged.creatures.isEmpty)
    let end = try bridged.playing("EEEE")
    #expect(end.solved && end.turn == 5)
    #expect(end.step(.wait) == nil, "a solved cavern takes no more turns")
  }

  @Test func aPlantedLanternShinesFurtherThanACarriedOne() throws {
    let carried = try level("#######", "#W...G#", "#######")
    #expect(carried.isLit(Tile(2, 1)) && !carried.isLit(Tile(3, 1)))
    let planted = try carried.playing("L")
    #expect(planted.isLit(Tile(3, 1)) && !planted.isLit(Tile(4, 1)))
  }

  @Test func theHushSmothersTheLantern() throws {
    let state = try level("######", "#WHSG#", "######").playing("E")
    #expect(state.isSmothered && !state.isLit(state.wren))
    #expect(state.events == [.wrenMoved(from: Tile(1, 1), to: Tile(2, 1))])
  }

  @Test func aGloamlingPutsOutTheLanternBesideIt() throws {
    let state = try level("######", "#W.O.#", "#...G#", "######").playing("Z")
    #expect(state.creature(id: "O1")?.tile == Tile(2, 1))
    #expect(!state.isLit(state.lantern.tile))
  }

  @Test func aBeamTurnsOnABeetle() throws {
    // the beetle crawls three tiles closer in the dark, then the beam finds it and it basks
    let state = try level("#########", "#W...../#", "#######G#", "#########", shutter: true).playing("ELWL")
    #expect(state.lantern.beam == .east)
    #expect(state.beamPath() == [Tile(2, 1), Tile(4, 1), Tile(4, 0)], "`/` sends an east-going beam north, into the wall")
    #expect(state.isLit(Tile(4, 1)) && !state.isLit(Tile(5, 1)))
  }

  @Test func onlyWrenInTheDarkIsCaught() throws {
    let start = try level("#########", "#W......H", "#######G#", gloam: true)
    let away = try start.playing("LEE")
    #expect(away.events.contains(.crept([Tile(5, 1)])) && !away.caught)
    let caught = try away.playing("E")
    #expect(caught.caught && caught.events.last == .caught(Tile(4, 1)) && caught.step(.wait) == nil)
    #expect(try !start.playing("EEEEEE").caught, "the lantern in hand holds the Hush back")
  }

  @Test func badMapsSayWhatIsWrong() {
    let bad: [([String], String)] = [
      ([], "non-empty"), (["###", "##"], "wide"), (["#.#"], "exactly one Wren"), (["WW"], "exactly one Wren"), (["WLL"], "at most one planted"),
      (["W?"], "unknown map character"), (["W.........."], "columns wide"), (Array(repeating: "W", count: 12), "rows tall"),
    ]
    for (map, why) in bad {
      #expect(performing: { _ = try GameState(LevelDefinition(id: "x", map: map)) }, throws: { "\($0)".contains(why) })
    }
  }

  @Test func everyLevelKeepsItsPromises() throws {
    for def in content.levels + content.night + content.daily {
      let start = try GameState(def)
      #expect(!start.solved, "\(def.id) starts solved")
      let nook = try #require(def.critterTile, "\(def.id) hides no critter")
      #expect(start.terrain(at: nook) == .floor && !start.isLit(nook) && start.creature(at: nook) == nil, "\(def.id)")
      for step in def.tutorial ?? [] where step.card != nil { #expect(content.cards[step.card ?? ""] != nil) }
    }
    #expect(content.chapters.map(\.levels.count) == Array(repeating: 19, count: 7))
    #expect(content.night.count == 30 && content.daily.count == 365)
  }
}

@Suite struct SessionTests {
  @Test func undoRestartAndRewind() throws {
    var session = try Session(content.levels[0])
    check(session.act(.north) == nil && session.facing == .north && !session.canUndo)
    _ = session.act(.east)
    _ = session.act(.east)
    session.hints = 1
    check(session.undo() && session.state.turn == 1 && session.hints == 1)
    check(session.restart() && session.state.turn == 0 && session.hints == 0 && session.facing == .south)
    check(session.rewind(3) == 0, "a rewind stops at the start")
    check(session.undo() && session.state.turn == 1 && session.hints == 1, "a restart can be undone")
    check(session.rewind(3) == 1)
    check(!session.restart() || session.canUndo)
  }

  @Test func walksRoundCornersAndOnlyWhereItCan() throws {
    let session = try Session(LevelDefinition(id: "t", map: ["#####", "#W..#", "###.#", "#G..#", "#####"]))
    #expect(session.path(to: Tile(2, 3)) == [.east, .east, .south, .south, .west])
    #expect(session.path(to: Tile(1, 1)) == [])
    #expect(session.path(to: Tile(1, 3)) == nil && session.path(to: Tile(9, 9)) == nil)
  }

  @Test func theCritterIsSketchedOnceAndOnlyWhileItIsLit() throws {
    var session = try Session(content.levels[0])
    check(!session.critterShows && !session.sketch())
    _ = session.act(.east)
    check(session.critterShows && session.sketch() && !session.sketch())
    for _ in 0..<4 { _ = session.act(.east) }
    #expect(session.marks == StarMarks(solved: true, par: true, critter: true) && session.marks.stars == 3)
  }

  @Test func theLanternButtonSaysWhatItWillDo() throws {
    var session = try Session(LevelDefinition(id: "t", map: ["######", "#W..G#", "######"], shutter: true))
    #expect(session.lanternUse == .plant)
    _ = session.act(.lantern)
    #expect(session.lanternUse == .pickUp)
    _ = session.act(.east)
    #expect(session.lanternUse == .aim)
    _ = session.act(.lantern)
    #expect(session.state.lantern.beam == .west && session.lanternUse == .open)
    _ = session.act(.east)
    #expect(session.lanternUse == nil && !session.canUseLantern)
  }

  @Test func tutorialsStepForwardAndRestart() throws {
    var tutorial = Tutorial(content.levels[0].tutorial)
    var state = try GameState(content.levels[0])
    #expect(tutorial.current(state)?.say == "Swipe to walk.")
    #expect(Tutorial.target(tutorial.current(state)?.point, state) == .wren(Tile(1, 1)))
    state = try state.playing("E")
    check(tutorial.advance(state))
    #expect(Tutorial.target(tutorial.current(state)?.point, state) == .tile(Tile(4, 1)))
    check(!tutorial.advance(try state.playing("E")))
    tutorial.restart()
    #expect(tutorial.index == 0)
    tutorial.end()
    tutorial.restart()
    #expect(tutorial.isDone)
  }
}
