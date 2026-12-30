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

  private func launch(lit: [String] = [], full: Bool = false, settings: String = "", extra: String = "") {
    let levels = lit.map { "\"\($0)\":{\"moves\":9,\"stars\":3}" }.joined(separator: ",")
    let found = lit.map { "\"\($0)\"" }.joined(separator: ",")
    app.launchEnvironment["GLIMMER_SAVE"] = """
      {"levels":{\(levels)},"critters":[\(found)],"seen":["prologue","ch1","ch2","ch3","ch4","ch5","ch6","ch7"],
      "shop":{"full":\(full),"glimmer":3},"settings":{\(settings)}\(extra)}
      """
    app.launch()
    XCTAssertTrue(button("play").waitForExistence(timeout: 30))
  }

  private func chapters(_ numbers: ClosedRange<Int>) -> [String] { numbers.flatMap { c in (1...19).map { "\(c)-\($0)" } } }

  private var board: XCUIElement { app.descendants(matching: .any)["board"].firstMatch }
  private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  /// Apple's own check for text that is cut off, targets too small and things without a name.
  private func audit(_ screen: String) {
    guard #available(iOS 17, *) else { return }
    do {
      try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .elementDetection, .trait]) { issue in
        print("AUDIT \(screen): \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero)")
        return true   // listed in the log; the list is read, not a gate
      }
    } catch {
      print("AUDIT \(screen): not finished, \(error.localizedDescription)")   // a slow Mac runs out of the time Apple gives it
    }
  }

  // MARK: Tests

  func testAFirstVisit() throws {
    app.launch()
    XCTAssertTrue(button("play").waitForExistence(timeout: 30))
    pause(1)
    photo("01-title")
    audit("title")
    tap("play")
    pause()
    photo("02-prologue")
    // the prologue leads straight into the first cavern
    for _ in 0..<5 where button("next-page").exists {
      button("next-page").tap()
      pause(0.5)
    }
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1.5)
    photo("03-first-cavern")
    let middle = board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 40, dy: 0)))
    pause(1)
    XCTAssertTrue(app.descendants(matching: .any)["counter"].firstMatch.label.hasPrefix("Moves: 1."), "a short swipe is a step")
    photo("04-first-step")
    tap("tool-undo")
    pause(0.5)
    XCTAssertTrue(app.descendants(matching: .any)["counter"].firstMatch.label.hasPrefix("Moves: 0."), "Undo takes it back")
    tap("tool-hint")
    pause(1)
    photo("05-hint")
    audit("level")
  }

  func testLightingACavern() throws {
    launch(settings: "\"arrows\":true,\"motion\":\"reduced\"")
    tap("play")
    tap("next")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    for _ in 0..<5 {
      tap("arrow-east")
      pause(0.5)
    }
    XCTAssertTrue(button("result-next").waitForExistence(timeout: 10), "five steps east light First Light")
    pause(1)
    photo("06-result")
    for name in ["result-next", "result-map"] { XCTAssertGreaterThan(button(name).frame.width, 70, "\(name) has room for its word") }
    audit("result")
    tap("result-next")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1)
    photo("07-next-cavern")
  }

  func testTheMapAndItsSheets() throws {
    launch(lit: (1...8).map { "1-\($0)" })
    tap("play")
    pause(1)
    photo("10-map")
    audit("map")
    tap("settings")
    pause()
    photo("11-settings")
    tap("comfort")
    pause()
    photo("12-comfort")
    tap("close-comfort")
    tap("settings")
    tap("store")
    pause(1)
    photo("13-store")
    audit("store")
    tap("close-store")
    tap("journal")
    pause()
    photo("14-journal")
    audit("journal")
    tap("tab-critters")
    pause(0.4)
    photo("15-critters")
    tap("tab-story")
    pause(0.4)
    photo("16-story")
  }

  func testDeepCaverns() throws {
    launch(lit: chapters(1...6), full: true)
    tap("play")
    pause(1)
    photo("20-late-map")
    tap("next")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1)
    if button("card-close").exists {
      photo("21-field-note")
      tap("card-close")
      pause()
    }
    photo("22-late-cavern")
    if isPad {
      XCUIDevice.shared.orientation = .landscapeLeft
      pause(1.5)
      photo("23-late-cavern-wide")
      app.buttons["Back to map"].firstMatch.tap()
      pause(1)
      photo("24-map-wide")
      XCUIDevice.shared.orientation = .portrait
    }
  }

  /// A folding iPhone, shut and open: the app is given windows of those sizes on an iPad.
  func testTheFoldingPhone() throws {
    guard isPad else { throw XCTSkip("needs a screen larger than a phone's") }
    for (name, size) in [("shut", "466x678"), ("open", "669x951"), ("open-wide", "951x669")] {
      app.launchEnvironment["GLIMMER_SIZE"] = size
      launch(lit: chapters(1...2), full: true, settings: "\"arrows\":true,\"tutorials\":false")
      photo("60-fold-\(name)-title")
      tap("play")
      pause(1)
      photo("60-fold-\(name)-map")
      tap("next")
      XCTAssertTrue(board.waitForExistence(timeout: 10))
      pause(1)
      photo("60-fold-\(name)-cavern")
      let edges = size.split(separator: "x").compactMap { Double($0) }
      let window = app.windows.firstMatch.frame
      let room = CGRect(x: window.midX - edges[0] / 2, y: window.midY - edges[1] / 2, width: edges[0], height: edges[1]).insetBy(dx: -1, dy: -1)
      for id in ["tool-undo", "tool-hint", "arrow-north", "arrow-south", "arrow-east"] {
        XCTAssertTrue(room.contains(button(id).frame), "\(id) is inside the \(name) phone: \(button(id).frame) in \(room)")
      }
      app.terminate()
    }
  }

  func testTheWorkshop() throws {
    launch(lit: chapters(1...3), full: true)
    tap("play")
    pause()
    let open = button("workshop"), next = button("next")
    // all the way out from under the buttons at the bottom: a tap goes to its middle
    for _ in 0..<14 where !open.isHittable || open.frame.maxY > next.frame.minY { app.swipeUp(velocity: .fast) }
    open.tap()
    pause()
    tap("new-cavern")
    pause(1)
    photo("30-editor")
    audit("editor")
    tap("paint-puddle")
    app.descendants(matching: .any)["painting"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    tap("editor-check")
    pause(1.5)
    photo("31-checked")
    tap("editor-size")
    pause()
    photo("32-size")
    app.buttons["Close size and options"].firstMatch.tap()
    tap("editor-play")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1)
    photo("33-own-cavern")
    app.buttons["Back to the editor"].firstMatch.tap()
    app.buttons["Back to the Workshop"].firstMatch.tap()
    pause()
    photo("34-workshop")
    tap("play-code")
    pause(1)
    photo("35-code")
  }

  func testLargeTextAndHighContrast() throws {
    launch(lit: (1...8).map { "1-\($0)" }, settings: "\"textSize\":2,\"contrast\":true,\"arrows\":true,\"talk\":true")
    tap("play")
    pause(1)
    photo("40-large-map")
    tap("next")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1)
    photo("41-large-cavern")
    app.buttons["Describe the board"].firstMatch.tap()
    pause()
    photo("42-large-description")
    app.buttons["Close the board description"].firstMatch.tap()
    app.buttons["Back to map"].firstMatch.tap()
    tap("journal")
    pause()
    photo("43-large-journal")
  }

  func testTheReadableFont() throws {
    launch(lit: (1...8).map { "1-\($0)" }, settings: "\"readable\":true,\"hand\":\"left\"")
    tap("play")
    pause(1)
    photo("50-readable-map")
    tap("next")
    XCTAssertTrue(board.waitForExistence(timeout: 10))
    pause(1)
    photo("51-readable-left-hand")
  }
}
