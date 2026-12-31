import Foundation
import GlimmerCore

/// The dark over the board, and the lantern's warm light on the lit tiles: two small pictures, `perTile` pixels to a tile,
/// that are scaled up smoothly over the board (`rebuildDark` in src/sprites.js).
public struct Darkness: Equatable, Sendable {
  public static let perTile = 12

  public let width: Int
  public let height: Int
  /// Alpha of the night colour, one byte a pixel.
  public let shade: [UInt8]
  /// Alpha of the lantern's colour, one byte a pixel.
  public let warmth: [UInt8]
  public let tint: [Int]
  /// High contrast: the edges of the lit tiles, as pairs of corners in tiles.
  public let edges: [(Tile, Tile)]
  /// Goes up with every rebuild, so a view knows when to make new textures.
  public let version: Int

  public static let night = ArtBook.RGBA(hex: 0x21172F)

  public static func == (l: Darkness, r: Darkness) -> Bool { l.version == r.version && l.shade == r.shade && l.warmth == r.warmth }

  struct Light: Equatable {
    var width: Int
    var height: Int
    var lit: [Bool]
    /// Where the light comes from, in tiles, to a tenth; nil when the lantern lights nothing.
    var source: Source?
    var highContrast: Bool
    var tint: [Int]

    struct Source: Equatable {
      var x, y, radius: Double

      init(x: Double, y: Double, radius: Double) {
        self.x = (x * 10).jsRounded / 10
        self.y = (y * 10).jsRounded / 10
        self.radius = (radius * 10).jsRounded / 10
      }
    }
  }

  init(_ light: Light, version: Int) {
    self.version = version
    tint = light.tint
    let w = light.width
    let h = light.height
    let n = Self.perTile
    width = w * n
    height = h * n
    let lit = light.source == nil ? [Bool](repeating: false, count: w * h) : light.lit
    let base = ((light.highContrast ? 0.3 : 0.6) * 255).jsRounded
    var shade = [UInt8](repeating: UInt8(base), count: w * n * h * n)
    var warmth = [UInt8](repeating: 0, count: w * n * h * n)
    let on = lit.indices.filter { lit[$0] }
    guard let source = light.source, !on.isEmpty else {
      self.shade = shade
      self.warmth = warmth
      edges = []
      return
    }
    // which neighbours of each tile are of the other kind: those tiles have an edge of light somewhere in them
    let others = lit.indices.map { i in Self.around(i % w, i / w, w, h).filter { lit[$0.y * w + $0.x] != lit[i] } }
    let cx = source.x + 0.5
    let cy = source.y + 0.5
    let reach = source.radius + 0.9
    for j in 0..<(h * n) {
      let v0 = (Double(j) + 0.5) / Double(n)
      let sway = 0.028 * sin(v0 * 5.3 + 0.7)
      for i in 0..<(w * n) {
        let u0 = (Double(i) + 0.5) / Double(n)
        // a slightly wandering sample point gives the light a hand-painted edge
        let u = u0 + sway
        let v = v0 + 0.028 * sin(u0 * 4.7 + 1.9)
        let tx = min(max(Int(u.rounded(.down)), 0), w - 1)
        let ty = min(max(Int(v.rounded(.down)), 0), h - 1)
        let own = lit[ty * w + tx]
        var s = own ? 1.0 : 0
        let near = others[ty * w + tx]
        if !near.isEmpty {
          // how far to the nearest tile of the other kind: the light keeps the shape of its tiles
          let fx = u - Double(tx)
          let fy = v - Double(ty)
          var best = 9.0
          for t in near {
            let dx = t.x < tx ? fx : t.x > tx ? 1 - fx : 0
            let dy = t.y < ty ? fy : t.y > ty ? 1 - fy : 0
            best = min(best, dx * dx + dy * dy)
          }
          let distance = own ? best.squareRoot() : -best.squareRoot()
          s = min(max((distance + 0.15) / 0.2, 0), 1)
          s = s * s * (3 - 2 * s)
        }
        guard s > 0 else { continue }
        let dx = u0 - cx
        let dy = v0 - cy
        let far = min(1, (dx * dx + dy * dy).squareRoot() / reach)
        let close = 1 - far
        let at = j * w * n + i
        shade[at] = UInt8((base * (1 - s) + s * 30 * far * far).rounded(.toNearestOrEven))
        warmth[at] = UInt8((s * (20 + 76 * close * close.squareRoot())).rounded(.toNearestOrEven))
      }
    }
    self.shade = shade
    self.warmth = warmth
    edges = light.highContrast ? Self.edges(of: lit, w, h) : []
  }

  private static func around(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> [Tile] {
    var out: [Tile] = []
    for yy in max(0, y - 1)...min(h - 1, y + 1) {
      for xx in max(0, x - 1)...min(w - 1, x + 1) where xx != x || yy != y { out.append(Tile(xx, yy)) }
    }
    return out
  }

  private static func edges(of lit: [Bool], _ w: Int, _ h: Int) -> [(Tile, Tile)] {
    func on(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h && lit[y * w + x] }
    var out: [(Tile, Tile)] = []
    for y in 0..<h {
      for x in 0..<w where on(x, y) {
        if !on(x, y - 1) { out.append((Tile(x, y), Tile(x + 1, y))) }
        if !on(x, y + 1) { out.append((Tile(x, y + 1), Tile(x + 1, y + 1))) }
        if !on(x - 1, y) { out.append((Tile(x, y), Tile(x, y + 1))) }
        if !on(x + 1, y) { out.append((Tile(x + 1, y), Tile(x + 1, y + 1))) }
      }
    }
    return out
  }
}

extension Double {
  /// JavaScript's Math.round: halves go up.
  var jsRounded: Double { (self + 0.5).rounded(.down) }
}
