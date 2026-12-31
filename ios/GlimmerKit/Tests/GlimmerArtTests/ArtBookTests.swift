import Foundation
import GlimmerCore
import Testing

@testable import GlimmerArt

@Suite struct ArtBookTests {
  let book = ArtBook.shared

  @Test func everyPictureCanBeRead() throws {
    #expect(book.pictures.count > 1000)
    for id in book.pictures.indices {
      let steps = try book.steps(of: id)
      #expect(!steps.isEmpty)
      var depth = 0
      for step in steps {
        if step == .save { depth += 1 }
        if step == .restore { depth -= 1 }
        #expect(depth >= 0, "picture \(id) restores more than it saves")
      }
    }
  }

  @Test func damagedFilesAreRefused() throws {
    let url = try #require(Bundle.module.url(forResource: "board", withExtension: "json", subdirectory: "Fixtures"))
    #expect(throws: ArtBook.Damaged.self) { try ArtBook(Data(contentsOf: url)) }
    #expect(throws: ArtBook.Damaged.self) { try ArtBook(Data()) }
    #expect(throws: ArtBook.Damaged.self) { try ArtBook(Data("GART".utf8)) }
  }

  /// A missing picture stops a debug build, so asking for everything is the check.
  @Test func thereIsAPictureForEveryLook() {
    let box = Cast.Box(x: 0, y: 0, size: 50)
    let accents = GameContent.shared.chapters.map(\.accent)
    for style in GameContent.shared.lanterns {
      let cast = Cast(book: book, lantern: style.id)
      for t in stride(from: 0.0, to: 6, by: 0.05) {
        var out: [Drawing] = []
        for facing in Direction.allCases {
          for (carrying, smothered) in [(true, false), (true, true), (false, false)] {
            cast.wren(facing, carrying: carrying, smothered: smothered, box, t: t, into: &out)
            cast.wrenGlow(facing, carrying: carrying, smothered: smothered, box, t: t, into: &out)
          }
          for isOut in [true, false] { cast.plantedLantern(out: isOut, beam: facing, box, t: t, into: &out) }
        }
        for isOut in [true, false] { cast.plantedLantern(out: isOut, beam: nil, box, t: t, into: &out) }
        guard style.id == LanternShelf.defaultStyle else { continue }
        for species in Species.allCases {
          for facing in Direction.allCases {
            for bits in 0..<8 {
              for heat in [Heat.cold, .warm, .glowing] {
                let look = Cast.Look(
                  facing: facing, shell: bits & 1 == 0 ? .slash : .backslash, lit: bits & 2 != 0, hidden: bits & 4 != 0, awake: bits & 4 != 0,
                  heat: heat)
                cast.creature(species, look, box, t: t, into: &out)
                cast.creatureGlow(species, look, box, t: t, into: &out)
              }
            }
          }
        }
        for kind in GameContent.shared.critters { cast.critter(kind.kind, found: false, box, t: t, into: &out) }
      }
      for variant in 0..<8 {
        for sides in 0..<16 {
          for on in [true, false] {
            for accent in accents {
              let look = Cast.TileLook(variant: variant, sides: sides, on: on, accent: accent)
              var out: [Drawing] = []
              for kind in [Cast.TileKind.floor, .wall, .puddle, .bridge, .bud, .hush, .crystal, .root(.a), .root(.b), .root(.c), .gate(.a), .gate(.b), .gate(.c)] {
                cast.tile(kind, look, box, t: 0, into: &out)
              }
            }
          }
        }
      }
    }
  }

  @Test func theScreensFindTheirPictures() {
    let content = GameContent.shared
    for card in content.cards.keys where !["wren", "lantern", "A", "bud"].contains(card) { #expect(book["portrait.\(card)"] != nil, "\(card)") }
    for style in content.lanterns {
      #expect(book["swatch.\(style.id)"] != nil)
      for page in content.story { #expect(book["scene.\(page.id).\(style.id)"] != nil, "\(page.id)") }
      for card in ["wren", "lantern", "A"] { #expect(book["portrait.\(card).\(style.id)"] != nil) }
    }
    for kind in content.critters { #expect(book["portrait.\(kind.kind)"] != nil) }
  }
}
