import XCTest

/// Plays the real app the way a finger does, and photographs every screen on the way.
@MainActor
final class PlayTests: XCTestCase {
  private var app: XCUIApplication!

  override func setUp() async throws {
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchEnvironment["GLIMMER_TEST"] = "1"
    // a Tuesday noon, so the Daily Glimmer is the same each time
    app.launchEnvironment["GLIMMER_NOW"] = "1797336000"
  }

  private func photo(_ name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  private func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }

  private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
    let it = button(id)
    XCTAssertTrue(it.waitForExistence(timeout: 10), "no \(id)", file: file, line: line)
    it.tap()
  }

  private func pause(_ seconds: Double = 0.7) { Thread.sleep(forTimeInterval: seconds) }

  /// A save with the first `n` chapters lit.
  private func save(lit: [String], extra: String = "") -> String {
    let levels = lit.map { "\"\($0)\":{\"moves\":9,\"stars\":2}" }.joined(separator: ",")
    return "{\"levels\":{\(levels)},\"seen\":[\"prologue\",\"ch1\",\"ch2\",\"ch3\"]\(extra)}"
  }

  func testAFirstVisit() {
    app.launch()
    XCTAssertTrue(button("play").waitForExistence(timeout: 20))
    pause(1)
    photo("01-title")
    tap("play")
    pause()
    photo("02-prologue")
    while button("next-page").exists { button("next-page").tap(); pause(0.4) }

    let board = app.otherElements["board"].firstMatch
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1.5)
    photo("03-first-cavern")
    board.swipeRight()
    pause()
    photo("04-first-step")
    tap("tool-undo")
    tap("tool-hint")
    pause()
    photo("05-hint")
  }

  func testTheMapAndItsSheets() {
    app.launchEnvironment["GLIMMER_SAVE"] = save(lit: (1...6).map { "1-\($0)" })
    app.launch()
    tap("play")
    pause(1)
    photo("10-map")
    tap("settings")
    pause()
    photo("11-settings")
    tap("comfort")
    pause()
    photo("12-comfort")
    tap("close-comfort")
    tap("settings")
    tap("store")
    pause()
    photo("13-store")
    tap("close-store")
    tap("journal")
    pause()
    photo("14-journal")
    tap("tab-critters")
    pause(0.4)
    photo("15-critters")
    tap("tab-story")
    pause(0.4)
    photo("16-story")
  }
}
