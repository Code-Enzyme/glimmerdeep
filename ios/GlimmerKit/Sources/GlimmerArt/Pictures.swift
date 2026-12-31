import Foundation
import GlimmerCore

/// The names of the pictures the screens show, apart from the board.
public enum PictureName {
  /// A rule card's or a Journal entry's portrait: a card kind, or a critter's.
  public static func portrait(_ kind: String, accent: String, lantern: LanternStyle) -> String {
    switch kind {
    case "bud": "portrait.bud.\(accent)"
    case "wren", "lantern", "A": "portrait.\(kind).\(lantern.id)"
    default: "portrait.\(kind)"
    }
  }

  public static func scene(_ page: StoryPage, lantern: LanternStyle) -> String { "scene.\(page.id).\(lantern.id)" }
  public static func swatch(_ style: LanternStyle) -> String { "swatch.\(style.id)" }
  public static func tool(_ tool: PaintTool) -> String { "tool.\(tool.rawValue)" }
}

/// The title screen's picture: Wren with the lit lantern in a pool of light, and motes drifting up through the glow
/// (src/ui/title.js). Wren stands in `box`, the empty part of the screen; the light may spill past it.
public struct TitlePicture {
  public struct Box: Equatable, Sendable {
    public var x, y, width, height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
      self.x = x
      self.y = y
      self.width = width
      self.height = height
    }
  }

  private struct Mote {
    var speed, start, drift, alpha, radius: Double
  }

  private let cast: Cast
  private let motes: [Mote]

  public init(lantern: LanternStyle, book: ArtBook = .shared) {
    cast = Cast(book: book, lantern: lantern.id)
    motes = (0..<14).map { i in
      // the same motes on every launch
      func random(_ k: Double) -> Double {
        let x = sin(Double(i) * 127.1 + k * 311.7) * 43758.5453
        return x - x.rounded(.down)
      }
      return Mote(speed: 0.04 + 0.05 * random(1), start: random(2), drift: random(3), alpha: 0.35 + 0.5 * random(4), radius: 0.006 + 0.008 * random(5))
    }
  }

  /// `t` in seconds.
  public func frame(at t: Double, in b: Box) -> [Drawing] {
    var out: [Drawing] = []
    let size = min(b.width * 0.86, b.height * 0.86, 460)
    guard size > 20 else { return [] }
    let x = b.x + b.width / 2 - size * 0.06   // the lantern hangs to the right, so Wren stands a touch left
    let top = b.y + b.height * 0.52 - size * 0.55
    let flicker = 0.85 + 0.1 * sin(t * 7.3) + 0.05 * sin(t * 13.1)
    let lampX = x + size * 0.3
    let lampY = top + size * 0.78

    let pool = size * 0.85
    cast.put(
      "light.pool", x: lampX - pool, y: top + size * 0.9 - pool * 0.32, width: pool * 2, height: pool * 0.64, alpha: flicker, into: &out)
    let glow = size * 0.75
    cast.put("light.lamp", x: lampX - glow, y: lampY - glow, width: glow * 2, height: glow * 2, alpha: flicker, into: &out)

    for (i, m) in motes.enumerated() {
      let p = (m.start + t * m.speed).truncatingRemainder(dividingBy: 1)   // 0 at the floor, 1 at the top
      let mx = lampX + (m.drift - 0.5) * size * 1.3 + sin(t * 0.9 + Double(i)) * size * 0.04
      let my = lampY + size * 0.15 - p * size * 1.1
      out.append(.shape(Shape(
        Shape.circle(mx, my, size * m.radius), .fill, i % 4 == 0 ? Palette.teal : Palette.flame, alpha: sin(p * .pi) * m.alpha)))
    }
    cast.wren(.south, carrying: true, smothered: false, Cast.Box(x: x - size / 2, y: top, size: size), t: t, into: &out)
    return out
  }
}

/// A cavern as the Workshop's editor shows it: in full light, with a faint grid (src/ui/editor.js).
public struct CavernPicture {
  public struct Layout: Equatable, Sendable {
    public var tile, x, y: Double
    public var columns, rows: Int

    public func tile(atX px: Double, y py: Double) -> Tile? {
      let at = Tile(Int(((px - x) / tile).rounded(.down)), Int(((py - y) / tile).rounded(.down)))
      return at.x >= 0 && at.y >= 0 && at.x < columns && at.y < rows ? at : nil
    }
  }

  private static let accent = "#F2B04C"
  private let cast: Cast

  public init(lantern: LanternStyle, book: ArtBook = .shared) { cast = Cast(book: book, lantern: lantern.id) }

  /// The largest whole-point tile that fits with a margin, centred.
  public static func layout(_ cavern: Cavern, width: Double, height: Double) -> Layout {
    let margin = min(max((min(width, height) * 0.03).jsRounded, 10), 20)
    let fits = min((width - margin * 2) / Double(cavern.width), (height - margin * 2) / Double(cavern.height)).rounded(.down)
    let tile = min(max(fits, 12), max(88, (min(width, height) / 7).rounded(.down)))
    return Layout(
      tile: tile, x: ((width - tile * Double(cavern.width)) / 2).jsRounded, y: ((height - tile * Double(cavern.height)) / 2).jsRounded,
      columns: cavern.width, rows: cavern.height)
  }

  /// The cave fills the whole size, and the grid stays clear of `left` and `right`, which a folding iPhone keeps for itself.
  public func drawings(_ cavern: Cavern, width: Double, height: Double, left: Double = 0, right: Double = 0) -> [Drawing] {
    var l = Self.layout(cavern, width: width - left - right, height: height)
    l.x += left
    let size = l.tile
    let rows = cavern.map.map(Array.init)
    var out: [Drawing] = []
    cast.backdrop(width: width, height: height, into: &out)
    cast.mat(x: l.x, y: l.y, columns: l.columns, rows: l.rows, tile: size, into: &out)

    func kind(_ t: Tile) -> Cast.TileKind {
      guard rows.indices.contains(t.y), rows[t.y].indices.contains(t.x) else { return .wall }
      return Terrain(rows[t.y][t.x]).map(Cast.TileKind.init) ?? .floor
    }
    func box(_ t: Tile) -> Cast.Box { Cast.Box(x: l.x + Double(t.x) * size, y: l.y + Double(t.y) * size, size: size) }
    let tiles = rows.indices.flatMap { y in rows[y].indices.map { Tile($0, y) } }
    for t in tiles {
      let own = kind(t)
      var look = Cast.TileLook(variant: Cast.variant(at: t), accent: Self.accent)
      look.on = own == .bud || own == .crystal
      if own.joins {
        for (bit, direction) in Direction.allCases.enumerated() where kind(t.stepped(direction)) == own { look.sides |= 1 << bit }
      }
      cast.tile(own, look, box(t), t: 0, into: &out)
    }
    let isPlanted = cavern.map.contains { $0.contains("L") }
    for t in tiles {
      let ch = rows[t.y][t.x]
      if ch == "W" {
        cast.wren(.south, carrying: !isPlanted, smothered: false, box(t), t: 0, into: &out)
      } else if ch == "L" {
        cast.plantedLantern(out: false, beam: nil, box(t), t: 0, into: &out)
      } else if let species = Species.allCases.first(where: { $0.mapCharacters.contains(ch) }) {
        // each at its most telling, as the rule cards show it
        var look = Cast.Look(lit: species != .whelk && species != .gloamling, awake: true, heat: species == .emberwick ? .glowing : .cold)
        look.facing = ["^": .north, ">": .east, "v": .south, "<": .west, "n": .north, "e": .east, "s": .south, "w": .west][ch]
        look.shell = species == .beetle ? (ch == "/" ? .slash : .backslash) : nil
        cast.creature(species, look, box(t), t: 0, into: &out)
        if species == .gloamling { cast.creatureGlow(species, look, box(t), t: 0, into: &out) }
      }
    }

    var grid: [Shape.Part] = []
    for c in 1..<l.columns {
      let x = l.x + Double(c) * size + 0.5
      grid += [.move(x, l.y), .line(x, l.y + Double(l.rows) * size)]
    }
    for r in 1..<l.rows {
      let y = l.y + Double(r) * size + 0.5
      grid += [.move(l.x, y), .line(l.x + Double(l.columns) * size, y)]
    }
    out.append(.shape(Shape(grid, .stroke(width: 1, dash: []), Palette.cream, alpha: 0.16)))
    return out
  }

  /// A colour for each tile and one for the thing on it, for the little picture in the Workshop's list.
  public static func thumbnail(_ cavern: Cavern) -> [(tile: Tile, ground: ArtBook.RGBA, root: ArtBook.RGBA?, thing: ArtBook.RGBA?)] {
    cavern.map.enumerated().flatMap { y, row in
      row.enumerated().map { x, ch in
        let thing: ArtBook.RGBA? = ch == "W" ? Palette.cream : ch == "L" ? Palette.amber
          : Species.allCases.contains { $0.mapCharacters.contains(ch) } ? Palette.rose : nil
        var root: ArtBook.RGBA?
        let ground: ArtBook.RGBA
        switch Terrain(ch) ?? .floor {
        case .wall: ground = Palette.wall
        case .puddle, .bridge: ground = ArtBook.RGBA(hex: 0x3D5C8C)
        case .bud: ground = Palette.teal
        case .hush: ground = Palette.hush
        case .crystal: ground = ArtBook.RGBA(hex: 0xBCE6EE)
        case .gate(let c): ground = Palette.channel(c)
        case .root(let c):
          ground = Palette.floor
          root = Palette.channel(c)
        case .floor: ground = Palette.floor
        }
        return (Tile(x, y), ground, root, thing)
      }
    }
  }
}
