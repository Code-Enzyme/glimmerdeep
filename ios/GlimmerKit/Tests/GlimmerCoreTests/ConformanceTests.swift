import Foundation
import Testing

@testable import GlimmerCore

/// The Swift rules answer exactly what the web game's do. When one of these fails, compare
/// `node tools/ios-export.mjs --trace <level id>` with GLIMMER_TRACE=<level id> swift test --filter Conformance.
@Suite struct ConformanceTests {
  struct EngineCase: Decodable {
    var id: String
    var moves: String
    var explored: Int
    var actions: String
    var rules: String
    var words: String
  }

  /// The caverns in eight parts, which run side by side.
  private static let parts = 8

  private func cases(part: Int) throws -> [EngineCase] {
    let all = try fixture("engine", as: [EngineCase].self)
    #expect(all.count == content.levels.count + content.night.count + content.daily.count)
    return all.indices.filter { $0 % Self.parts == part }.map { all[$0] }
  }

  @Test(arguments: 0..<parts) func everyCavernPlaysAndSpeaksTheSame(part: Int) throws {
    let cases = try cases(part: part)
    let trace = ProcessInfo.processInfo.environment["GLIMMER_TRACE"]
    for c in cases {
      let level = try #require(anyLevel(c.id))
      let start = try GameState(level)
      var rules = Hash()
      var words = Hash()
      func see(_ s: GameState) {
        rules.add(positionLine(s))
        words.add(wordLines(s, par: level.par))
      }
      var state = start
      see(state)
      if trace == c.id { print("start: \(positionLine(state))\n   \(wordLines(state, par: level.par))") }
      for action in actions(c.actions) {
        if state.solved || state.caught { state = start }
        guard let next = state.step(action) else {
          rules.add("refused")
          if trace == c.id { print("\(action.rawValue): refused") }
          continue
        }
        state = next
        see(state)
        if trace == c.id { print("\(action.rawValue): \(positionLine(state))\n   \(wordLines(state, par: level.par))") }
      }
      #expect(rules.hex == c.rules, "the rules differ in \(c.id)")
      #expect(words.hex == c.words, "the words differ in \(c.id)")
    }
  }

  @Test(arguments: 0..<parts) func everyCavernSolvesAtItsParTheSameWay(part: Int) throws {
    for c in try cases(part: part) {
      let level = try #require(anyLevel(c.id))
      let result = Solver.solve(try GameState(level))
      #expect(result.solved && result.moves.count == level.par, "\(c.id) does not solve at par")
      #expect(result.moves.map(\.rawValue).joined() == c.moves, "\(c.id) solves another way")
      #expect(result.explored == c.explored, "\(c.id) explores another number of positions")
    }
  }

  struct HintCase: Decodable {
    var id: String
    var steps: [Step]

    struct Step: Decodable {
      var piece: String, x: Int, y: Int, before: String, after: String, rest: String
      init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer()
        piece = try list.decode(String.self)
        x = try list.decode(Int.self)
        y = try list.decode(Int.self)
        before = try list.decode(String.self)
        after = try list.decode(String.self)
        rest = try list.decode(String.self)
      }
    }
  }

  @Test func hintsPointAtTheSameThings() throws {
    for c in try fixture("hints", as: [HintCase].self) {
      let level = try #require(anyLevel(c.id))
      var state = try GameState(level)
      for want in c.steps {
        let rest = actions(want.rest)
        var ladder = HintLadder(state, moves: rest, feature: level.feature)
        #expect(ladder.label(state) == .more && want.before == "more")
        guard case .piece(let piece) = ladder.climb(state) else {
          Issue.record("\(c.id) has no key piece")
          continue
        }
        #expect(piece.text == want.piece && piece.tile == Tile(want.x, want.y), "\(c.id) at move \(state.turn)")
        check(ladder.climb(state) == .move(rest[0]))
        check(ladder.climb(state) == .way(.init(index: 0, total: rest.count, rest: rest)))
        #expect(ladder.label(state) == .shown && want.after == "shown")
        #expect(ladder.following(state)?.rest == rest)
        state = try #require(state.step(rest[0]))
      }
    }
  }

  @Test func crittersAreLitByTheSameRoute() throws {
    struct Case: Decodable { var id: String, route: String }
    for c in try fixture("routes", as: [Case].self) {
      let level = try #require(anyLevel(c.id))
      let nook = try #require(level.critterTile)
      let route = Solver.lightRoute(try GameState(level), to: nook)
      #expect(route?.map(\.rawValue).joined() == c.route, "\(c.id)")
    }
  }

  @Test func shareCodesMatch() throws {
    struct Made: Decodable { var seed: Int, map: [String], gloam: Bool, shutter: Bool, par: Int, name: String, code: String }
    struct Typed: Decodable { var text: String, ok: Bool, why: String?, map: [String]?, seed: Int?, par: Int? }
    struct Check: Decodable { var map: [String], text: String, par: Int? }
    struct Cases: Decodable { var caverns: [Made], typed: [Typed], checks: [Check] }
    let cases = try fixture("codes", as: Cases.self)
    for c in cases.caverns {
      let cavern = Cavern(seed: c.seed, map: c.map, gloam: c.gloam, shutter: c.shutter, par: c.par)
      #expect(cavern.name == c.name)
      #expect(ShareCode.encode(cavern) == c.code)
      #expect(try ShareCode.decode(c.code).get() == cavern)
    }
    for c in cases.typed {
      switch ShareCode.decode(c.text) {
      case .success(let cavern): #expect(c.ok && cavern.map == c.map && cavern.seed == c.seed && cavern.par == c.par, "\(c.text)")
      case .failure(let problem): #expect(!c.ok && problem.why == c.why, "\(c.text)")
      }
    }
    for c in cases.checks {
      let checked = Cavern(seed: 1, map: c.map, gloam: false, shutter: false, par: nil).checked()
      #expect(checked.text == c.text && checked.cavern.par == c.par)
    }
  }

  @Test func daysMatch() throws {
    struct DayCase: Decodable { var key: String, number: Int, next: String, back: String, label: String, short: String, level: String }
    struct StreakCase: Decodable { var dates: [String], today: String, current: Int, best: Int }
    struct Cases: Decodable { var days: [DayCase], bad: [String], streaks: [StreakCase] }
    let cases = try fixture("days", as: Cases.self)
    for c in cases.days {
      let day = try #require(Day(c.key))
      #expect(day.number == c.number && day.key == c.key)
      #expect(day.adding(1).key == c.next && day.adding(-400).key == c.back)
      #expect(day.label == c.label && day.shortLabel == c.short)
      #expect(Daily.level(content.daily, on: day)?.id == c.level)
    }
    for key in cases.bad { #expect(Day(key) == nil, "\(key)") }
    for c in cases.streaks {
      let records = Dictionary(uniqueKeysWithValues: c.dates.map { ($0, LevelRecord(moves: 9, stars: 1)) })
      let today = try #require(Day(c.today))
      #expect(Daily.streak(records, today: today) == .init(current: c.current, best: c.best), "\(c.dates)")
    }
  }
}
