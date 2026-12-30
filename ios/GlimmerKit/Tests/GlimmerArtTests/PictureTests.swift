import Foundation
import GlimmerCore
import Testing

@testable import GlimmerArt

@Suite struct PictureTests {
  let content = GameContent.shared
  let book = ArtBook.shared

  @Test func theTitleShowsWrenInTheMiddleOfTheEmptyPart() throws {
    for style in content.lanterns {
      let picture = TitlePicture(lantern: style)
      let box = TitlePicture.Box(x: 0, y: 60, width: 390, height: 400)
      for t in [0.0, 0.6, 7.5, 900] {
        let out = picture.frame(at: t, in: box)
        #expect(out.count >= 18)
        let wren = try #require(out.compactMap { if case .sprite(let s) = $0, s.picture == book["W21.\(style.id)"] { s } else { nil } }.first)
        #expect(wren.x > 0 && wren.x + wren.width < 390 && wren.y > 60 && wren.y + wren.height < 460)
      }
    }
    #expect(TitlePicture(lantern: content.lanterns[0]).frame(at: 0, in: .init(x: 0, y: 0, width: 10, height: 10)).isEmpty)
  }

  @Test func theEditorDrawsEverythingThatCanBePainted() throws {
    var cavern = Cavern(seed: 3)
    while let wider = cavern.resized(width: 1, height: 0) { cavern = wider }
    var spots = cavern.map.enumerated().flatMap { y, row in row.enumerated().filter { $0.1 == "#" }.map { Tile($0.0, y) } }
    for tool in PaintTool.allCases where tool != .wren {
      for _ in tool.characters.indices {
        let spot = spots.removeLast()
        for _ in 0..<tool.characters.count { cavern = cavern.painting(tool, at: spot) ?? cavern }
      }
    }
    let picture = CavernPicture(lantern: content.lanterns[0])
    for (w, h) in [(390.0, 500.0), (900, 500), (700, 700)] {
      let l = CavernPicture.layout(cavern, width: w, height: h)
      #expect(l.x >= 10 && l.y >= 10 && l.x + l.tile * Double(l.columns) <= w - 10 && l.y + l.tile * Double(l.rows) <= h - 10)
      #expect(l.tile(atX: l.x + l.tile * 2.5, y: l.y + l.tile * 1.5) == Tile(2, 1) && l.tile(atX: 1, y: 1) == nil)
      #expect(picture.drawings(cavern, width: w, height: h).count > cavern.width * cavern.height)
    }
    let small = CavernPicture.thumbnail(cavern)
    #expect(small.count == cavern.width * cavern.height && small.filter { $0.thing != nil }.count >= 8)
  }

  @Test func paperGrainIsAsFineOnTheCaveBehindTheBoardAsOnATile() throws {
    // a tile 64 pixels wide shows a speck of grain on each pixel; the cave is a whole screen wide, and its specks are no larger
    #expect(book.grainScale(of: try #require(book["W21.\(content.lanterns[0].id)"]), pixels: 64) == 1)
    for shape in ["tall", "square", "wide"] {
      let cave = try #require(book["backdrop.\(shape)"])
      for pixels in [640, 1170, 1400] { #expect(book.grainScale(of: cave, pixels: pixels) == 2) }
    }
  }

  @Test func everyScreenPictureHasAName() {
    let accents = content.chapters.map(\.accent) + ["#7FA8FF", "#F2C46D"]
    for style in content.lanterns {
      for kind in Array(content.cards.keys) + content.critters.map(\.kind) {
        for accent in accents { #expect(book[PictureName.portrait(kind, accent: accent, lantern: style)] != nil, "\(kind) \(accent)") }
      }
      for page in content.story { #expect(book[PictureName.scene(page, lantern: style)] != nil) }
      #expect(book[PictureName.swatch(style)] != nil)
    }
    for tool in PaintTool.allCases { #expect(book[PictureName.tool(tool)] != nil) }
  }

  /// The editor's cave runs under the side strip of a folding iPhone, and its grid stays where fingers paint it.
  @Test func theEditorsGridStaysClearOfTheEdgesThePhoneKeeps() throws {
    let cavern = Cavern(seed: 3)
    let picture = CavernPicture(lantern: content.lanterns[0])
    func sprites(_ drawings: [Drawing]) -> [Sprite] { drawings.compactMap { if case .sprite(let s) = $0 { s } else { nil } } }
    let plain = sprites(picture.drawings(cavern, width: 382, height: 500))
    let wide = sprites(picture.drawings(cavern, width: 486, height: 500, left: 20, right: 84))
    #expect(wide.count == plain.count)
    #expect(wide[0].x == 0 && wide[0].width == 486, "the cave reaches both edges")
    for (a, b) in zip(plain, wide).dropFirst() { #expect(b.x == a.x + 20 && b.y == a.y && b.width == a.width) }
  }
}
