import GlimmerArt
import GlimmerCore
import XCTest

@testable import Glimmerdeep

@MainActor
final class PhoneTests: XCTestCase {
  func testASaveIsWrittenAndReadBack() {
    let name = "PhoneTests-\(UUID().uuidString)"
    var save = SaveFile(name).read()
    XCTAssertTrue(save.isFirstLaunch)
    save.record("1-1", moves: 5, stars: 3)
    save.settings.hand = .left
    SaveFile(name).write(save)
    XCTAssertEqual(SaveFile(name).read(), save)
  }

  func testAFileThatIsNoSaveStartsAfresh() throws {
    let name = "PhoneTests-\(UUID().uuidString)"
    let folder = URL.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let torn = Data("{\"levels\":".utf8)
    try torn.write(to: folder.appending(path: "save.json"))
    XCTAssertEqual(SaveFile(name).read(), Save())
    XCTAssertEqual(try Data(contentsOf: folder.appending(path: "save-unreadable.json")), torn)
  }

  /// Every picture in the book can be painted; the sheet of them all goes with the results, to look at.
  func testEveryPictureIsPainted() throws {
    let book = Gallery.shared.book
    var images: [(String, CGImage)] = []
    for name in book.allNames {
      let id = try XCTUnwrap(book[name])
      images.append((name, try XCTUnwrap(Gallery.shared.paint(id, pixels: 96)?.image, name)))
    }
    let columns = 16
    let cell = CGSize(width: 104, height: 116)
    let size = CGSize(width: cell.width * Double(columns), height: cell.height * Double((images.count + columns - 1) / columns))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor(white: 0.45, alpha: 1).setFill()
      context.fill(CGRect(origin: .zero, size: size))
      for (i, (name, image)) in images.enumerated() {
        let x = Double(i % columns) * cell.width
        let y = Double(i / columns) * cell.height
        let scale = min(96 / Double(image.width), 96 / Double(image.height), 1)
        UIImage(cgImage: image).draw(in: CGRect(x: x + 4, y: y + 4, width: Double(image.width) * scale, height: Double(image.height) * scale))
        (name as NSString).draw(at: CGPoint(x: x + 4, y: y + 102), withAttributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.white])
      }
    }
    let attachment = XCTAttachment(image: sheet)
    attachment.name = "every-picture"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// How long a cavern keeps the player waiting: its first frame paints everything on the board.
  func testTheFirstFrameOfABoardIsQuick() throws {
    let content = GameContent.shared
    for id in ["1-1", "4-10", "7-19"] {
      let level = try XCTUnwrap(content.level(id: id))
      let scene = DrawingScene(size: CGSize(width: 393, height: 560))
      scene.density = 3
      let stage = Stage()
      stage.setLevel(try Session(level).state, accent: "#5FBFA8")
      stage.resize(width: 393, height: 560)
      scene.draw = { _, now in stage.frame(at: now * 1000) }
      Gallery.shared.forgetAll()
      let start = ProcessInfo.processInfo.systemUptime
      scene.update(1)
      let first = ProcessInfo.processInfo.systemUptime - start
      for i in 0..<60 { scene.update(1 + Double(i) / 60) }
      let rest = (ProcessInfo.processInfo.systemUptime - start - first) / 60
      print("FIRST FRAME \(id): \(Int(first * 1000)) ms, then \(Int(rest * 1_000_000)) us a frame")
      XCTAssertLessThan(first, 1.5, id)
    }
  }

  func testTheFontsAreOnThePhone() {
    for name in ["Georgia", "Georgia-Bold", "Georgia-Italic", "Georgia-BoldItalic", "Verdana", "Verdana-Bold"] {
      XCTAssertNotNil(UIFont(name: name, size: 12), name)
    }
  }
}
