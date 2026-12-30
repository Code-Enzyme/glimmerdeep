import XCTest

/// The App Store's screenshots, played with a keyboard: tools/ios-store-art.cjs puts a caption over each.
@MainActor
final class StoreShots: XCTestCase {
  private var app: XCUIApplication!

  override func setUp() async throws {
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchEnvironment["GLIMMER_TEST"] = "1"
    app.launchEnvironment["GLIMMER_NOW"] = "1797336000"
    app.launchEnvironment["GLIMMER_FRAMES"] = "10"
  }

  /// Someone near the end: six chapters lit, the seventh begun, everything bought. No tutorial covers the board.
  /// A cavern further on opens only once the one before it is lit.
  private func launch(level: String? = nil, after before: String? = nil) {
    var lit: [String] = []
    for chapter in 1...6 { for n in 1...19 { lit.append("\(chapter)-\(n)") } }
    for n in 1...5 { lit.append("7-\(n)") }
    if let before { lit.append(before) }
    let levels = lit.enumerated().map { i, id in "\"\(id)\":{\"moves\":12,\"stars\":\(i % 5 == 3 ? 1 : i % 3 == 1 ? 2 : 3)}" }
    let found = lit.enumerated().filter { $0.offset % 3 == 0 }.map { "\"\($0.element)\"" }
    app.launchEnvironment["GLIMMER_SAVE"] = """
      {"levels":{\(levels.joined(separator: ","))},"critters":[\(found.joined(separator: ","))],
      "seen":["prologue","ch1","ch2","ch3","ch4","ch5","ch6","ch7"],"shop":{"full":true,"glimmer":7},"settings":{"tutorials":false}}
      """
    app.launchEnvironment["GLIMMER_LEVEL"] = level
    app.launch()
    // on a busy Mac an app can come up without its accessibility, and stays invisible to the test: start it once more
    if !app.descendants(matching: .any)[level == nil ? "play" : "board"].firstMatch.waitForExistence(timeout: 30) { app.launch() }
  }

  private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

  private func photo(_ name: String) {
    pause(1)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "store-\(name)"
    shot.lifetime = .keepAlways
    add(shot)
  }

  /// N, E, S and W step, L is the lantern, Z waits.
  private func play(_ moves: String) {
    XCTAssertTrue(app.descendants(matching: .any)["board"].firstMatch.waitForExistence(timeout: 30))
    pause(1)
    let keys: [Character: String] = ["N": "w", "E": "d", "S": "s", "W": "a", "L": "l", "Z": "."]
    for move in moves {
      app.typeKey(keys[move] ?? "", modifierFlags: [])
      pause(0.35)
    }
    let counter = app.descendants(matching: .any)["counter"].firstMatch
    XCTAssertTrue(counter.label.hasPrefix("Moves: \(moves.count)."), "a key for each move: \(counter.label)")
  }

  func testCavern() {
    launch(level: "1-18")
    play("SSWSSWWWNESEENNESW")
    photo("1-cavern")
  }

  func testJournal() {
    launch()
    app.buttons["play"].firstMatch.tap()
    app.buttons["journal"].firstMatch.tap()
    photo("2-field-journal")
  }

  func testHint() {
    launch(level: "4-3")
    play("EEE")
    for _ in 0..<3 {
      app.buttons["tool-hint"].firstMatch.tap()
      pause(1)
    }
    photo("3-hint")
  }

  func testMirrorBeam() {
    launch(level: "7-14", after: "7-13")
    play("NEEEESSESLNLSLNWNNWWWLWLE")
    photo("4-mirror-beam")
  }

  func testGloam() {
    launch(level: "4-19")
    play("WSSSEEEENNENLESSZNNWLE")
    photo("5-gloam")
  }

  func testNightGarden() {
    launch(level: "N-3", after: "N-2")
    play("LWELWNNENZEELLSESNNW")
    photo("6-night-garden")
  }
}
