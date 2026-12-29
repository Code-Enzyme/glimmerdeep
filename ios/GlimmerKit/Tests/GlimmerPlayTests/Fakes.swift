import Foundation
import GlimmerArt
import GlimmerCore

@testable import GlimmerPlay

/// A phone that only writes down what the game asks of it, with a clock the test turns.
@MainActor
final class FakeDevice: Device {
  var now = Date(timeIntervalSince1970: 1_798_545_600)   // 29 December 2026, noon UTC
  var isMuted = false
  var sounds: [Sound] = []
  var haptics: [Haptic] = []
  var spoken: [String] = []
  var hushes = 0
  var announced: [String] = []
  var kept: [Save] = []
  var copied: String?
  private var waiting: [(at: Date, work: @MainActor () -> Void)] = []

  func play(_ sound: Sound) { sounds.append(sound) }
  func startLevel() {}
  func feel(_ haptic: Haptic) { haptics.append(haptic) }
  func speak(_ words: String) { spoken.append(words) }
  func hush() { hushes += 1 }
  func announce(_ line: String) { announced.append(line) }
  func keep(_ save: Save) { kept.append(save) }
  func copy(_ text: String) { copied = text }
  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) { waiting.append((now + seconds, work)) }

  func pass(_ seconds: Double) {
    now += seconds
    let due = waiting.filter { $0.at <= now }
    waiting.removeAll { $0.at <= now }
    for item in due { item.work() }
  }
}

@MainActor
final class FakeStore: Storefront {
  var prices: [Product: String] = [.fullExpedition: "£4.99", .glimmerJar: "£0.99"]
  var outcome = BuyOutcome.cancelled
  var bought: [Purchase] = []
  var isOffline = false
  var finished: [Purchase] = []

  func buy(_ product: Product) async -> BuyOutcome { outcome }
  func restore() async throws -> [Purchase] {
    if isOffline { throw CancellationError() }
    return bought
  }
  func finish(_ purchases: [Purchase]) { finished += purchases }
}

/// A game on a fake phone. The board's own clock is real, so `settle` draws frames far enough ahead that a turn is over.
@MainActor
struct Bench {
  let device = FakeDevice()
  let store = FakeStore()
  let game: Game

  init(_ save: Save = Save()) {
    game = Game(save: save, device: device, version: AppVersion(version: "1.0", build: "7"))
    game.connect(store)
  }

  var level: LevelPlay { game.level! }

  /// Draws until the turn on the board has played out.
  func settle(_ play: LevelPlay? = nil) {
    guard let play = play ?? game.level else { return }
    if play.stage.layout == nil { play.stage.resize(width: 390, height: 600) }
    _ = play.stage.frame(at: ProcessInfo.processInfo.systemUptime * 1000 + 60_000)
  }

  /// Plays moves one at a time, each to its end.
  func play(_ moves: [Action]) {
    for move in moves {
      level.ask(move)
      settle()
    }
  }

  /// Lights the cavern on the board and waits for its result.
  func solve() {
    play(Solver.solve(level.session.state).moves)
    settle()
  }

  static func lit(_ levels: [LevelDefinition], stars: Int = 3) -> Save {
    var save = Save()
    for level in levels { _ = save.record(level.id, moves: level.par ?? 9, stars: stars) }
    save.seen = GameContent.shared.story.map(\.id)
    return save
  }
}
