import Foundation
import GlimmerCore

/// Which pictures stand for a tile, a creature, Wren or the lantern at a moment, and where they go. The painters' twins
/// of `drawTile`, `drawCreature`, `drawWren`, `drawLantern`, `drawGlow` and `drawCritter` in src/sprites.js and src/chars/.
struct Cast: Sendable {
  let book: ArtBook
  /// The lantern style in use (SPEC section 24).
  var lantern = LanternShelf.defaultStyle

  /// How a creature looks right now.
  struct Look {
    var facing: Direction?
    var shell: Shell?
    var lit = false
    var hidden = false
    var awake = false
    var heat = Heat.cold
  }

  struct Box {
    var x, y, size: Double
  }

  static func flicker(_ t: Double) -> Double { 0.5 + 0.28 * sin(t * 9.1) + 0.22 * sin(t * 14.3 + 1.7) }

  // MARK: Tiles

  enum TileKind: Equatable {
    case floor, wall, puddle, bridge, bud, hush, crystal
    case root(Channel)
    case gate(Channel)

    init(_ terrain: Terrain) {
      switch terrain {
      case .floor: self = .floor
      case .wall: self = .wall
      case .puddle, .bridge: self = .puddle
      case .bud: self = .bud
      case .hush: self = .hush
      case .crystal: self = .crystal
      case .root(let c): self = .root(c)
      case .gate(let c): self = .gate(c)
      }
    }

    /// Kinds that merge with their neighbours of the same kind.
    var joins: Bool { self == .wall || self == .puddle || self == .hush || self == .crystal }
  }

  struct TileLook {
    var variant = 0
    /// Bits for the sides that meet the same kind: 1 north, 2 east, 4 south, 8 west.
    var sides = 0
    /// In bloom, lit, pressed or open.
    var on = false
    var accent = "#5FBFA8"
  }

  static func variant(at tile: Tile) -> Int { Int(Seeded.hash(tile.x * 7 + tile.y * 13 + 1) & 7) }

  func tile(_ kind: TileKind, _ look: TileLook, _ box: Box, t: Double, alpha: Double = 1, into out: inout [Drawing]) {
    let v = look.variant
    let on = look.on ? 1 : 0
    func add(_ name: String, _ a: Double = 1, light: Bool = false) {
      put(name, x: box.x, y: box.y, width: box.size, height: box.size, alpha: alpha * a, adds: light, into: &out)
    }
    switch kind {
    case .floor: add("floor.\(v)")
    case .wall: add("wall.\(v & 3).\(look.sides)")
    case .puddle: add("puddle.\(v & 1).\(look.sides)")
    case .bridge:
      add("puddle.\(v & 1).\(look.sides)")
      add("bridge")
    case .hush:
      add("hush.\(v & 1).\(look.sides)")
      let w = 0.5 + 0.5 * sin(t * 0.9 + Double(v) * 0.8)
      add("shimmer.\(v & 1).\(look.sides).0", 0.25 + 0.6 * w)
      add("shimmer.\(v & 1).\(look.sides).1", 0.25 + 0.6 * (1 - w))
    case .bud:
      add("bud.\(v).\(on).\(look.accent)")
      if look.on { add("budglow.\(look.accent)", 0.3 + 0.22 * sin(t * 2.6 + Double(v)), light: true) }
    case .crystal:
      add("crystal.\(v & 3).\(look.sides)")
      if look.on { add("glint.\(v & 3)", 0.35 + 0.25 * sin(t * 2.1 + Double(v)), light: true) }
    case .root(let channel): add("root.\(v).\(channel.index).\(on)")
    case .gate(let channel): add("gate.\(v).\(channel.index).\(on)")
    }
  }

  // MARK: Wren and the lantern

  private struct Pose {
    var name: String
    var dy = 0.0
    var sx = 1.0
    var sy = 1.0
    var ax = 0.5
    var ay = 0.9
    var glow = 0.0
    var hover: Double?
    var sleeps = false
    var dark = 0.6
    var flame = 0.0
  }

  /// Where the lantern hangs for each way Wren faces, in tiles.
  private static let lanternAt = [(0.795, 0.5), (0.845, 0.77), (0.785, 0.79), (0.155, 0.77)]

  private func wrenPose(_ facing: Direction, carrying: Bool, smothered: Bool, t: Double) -> Pose {
    let d = Direction.allCases.firstIndex(of: facing)!
    let breath = sin(t * (carrying && smothered ? 1.4 : 2.3))
    let name = !carrying ? "W\(d)0" : smothered ? "W\(d)2" : "W\(d)1.\(lantern)"
    return Pose(name: name, sx: 1 - 0.012 * breath, sy: (carrying && smothered ? 0.95 : 1) * (1 + 0.022 * breath), ay: 0.89)
  }

  func wren(_ facing: Direction, carrying: Bool, smothered: Bool, _ box: Box, t: Double, into out: inout [Drawing]) {
    let pose = wrenPose(facing, carrying: carrying, smothered: smothered, t: t)
    stand(pose, box, into: &out)
    if carrying && !smothered {
      let (x, y) = Self.lanternAt[Direction.allCases.firstIndex(of: facing)!]
      halo(
        lantern, x: box.x + x * box.size, y: box.y + (0.89 - (0.89 - y) * pose.sy) * box.size, across: box.size * 0.95,
        alpha: 0.32 + 0.16 * Self.flicker(t), into: &out)
    }
  }

  /// Wren's markings, over the dark. Nothing when Wren's tile is lit.
  func wrenGlow(_ facing: Direction, carrying: Bool, smothered: Bool, _ box: Box, t: Double, into out: inout [Drawing]) {
    var pose = wrenPose(facing, carrying: carrying, smothered: smothered, t: t)
    pose.name += "*"
    stand(pose, box, alpha: 0.4 + 0.06 * sin(t * 2.3), glows: false, into: &out)
  }

  func plantedLantern(out isOut: Bool, beam: Direction?, _ box: Box, t: Double, into out: inout [Drawing]) {
    let b = beam.map { Direction.allCases.firstIndex(of: $0)! + 1 } ?? 0
    var pose = Pose(name: isOut ? "L\(b)x" : "L\(b)\(Int((t * 8).rounded(.down)) & 3).\(lantern)")
    pose.glow = isOut ? 0 : 0.85 + 0.15 * Self.flicker(t)
    stand(pose, box, into: &out)
    guard !isOut else { return }
    halo(
      lantern, x: box.x + 0.5 * box.size, y: box.y + 0.64 * box.size, across: box.size * (b == 0 ? 1.35 : 0.8),
      alpha: (b == 0 ? 0.32 : 0.2) + 0.14 * Self.flicker(t), into: &out)
  }

  // MARK: Creatures

  private func pose(_ species: Species, _ look: Look, t: Double) -> Pose {
    let lit = look.lit ? 1 : 0
    let d = Direction.allCases.firstIndex(of: look.facing ?? .south)!
    func frame(_ rate: Double, _ n: Int) -> Int { Int((t * rate).rounded(.down)) % n }
    switch species {
    case .moth:
      if look.lit {
        let bob = sin(t * 4.2)
        return Pose(name: "M1.\(frame(26, 12))", dy: -(0.07 + 0.03 * bob), glow: 0.85 + 0.15 * sin(t * 5.3), hover: bob)
      }
      let breath = sin(t * 1.5)
      return Pose(name: "M0.0", sx: 1 + 0.015 * breath, sy: 1 - 0.02 * breath, ay: 0.83, dark: 0.5 + 0.08 * breath)
    case .whelk:
      return Pose(
        name: look.hidden ? "S1\(lit).0" : "S0\(lit).\(frame(4, 6))",
        glow: !look.lit ? 0 : look.hidden ? 0.8 + 0.06 * sin(t * 1.2) : 0.9 + 0.1 * sin(t * 3), dark: 0.48 + 0.07 * sin(t * 1.6))
    case .stumpcap:
      if look.awake {
        return Pose(
          name: "T\(d)1\(lit).\(frame(6, 4))", dy: -abs(sin(t * .pi * 3)) * 0.018, glow: look.lit ? 0.88 + 0.12 * sin(t * 4) : 0)
      }
      let breath = sin(t * 1.4)
      return Pose(
        name: "T\(d)0\(lit).0", sx: 1 + 0.012 * breath, sy: 1 + 0.025 * breath, ay: 0.86, glow: look.lit ? 0.7 : 0,
        sleeps: true, dark: 0.48 + 0.06 * breath)
    case .newt:
      if look.awake {
        return Pose(
          name: "D\(d)1\(lit).\(frame(5, 4))", glow: look.lit ? 0.85 + 0.15 * sin(t * 3.4) : 0, dark: 0.55 + 0.08 * sin(t * 2.2))
      }
      let breath = sin(t * 1.2)
      return Pose(
        name: "D\(d)0\(lit).0", sx: 1 + 0.014 * breath, sy: 1 + 0.018 * breath, ay: 0.7, glow: look.lit ? 0.7 : 0,
        sleeps: true, dark: 0.48 + 0.06 * breath)
    case .emberwick:
      if look.heat == .glowing {
        return Pose(
          name: "K21.\(frame(10, 4))", dy: -abs(sin(t * 2.2)) * 0.012, glow: 0.8 + 0.2 * Self.flicker(t),
          flame: 0.45 + 0.15 * Self.flicker(t + 1.3))
      }
      let breath = sin(t * 1.3)
      let coal = 0.75 + 0.2 * sin(t * 7)
      return Pose(
        name: "K\(look.heat.rawValue)\(lit).0", sx: 1 + 0.012 * breath, sy: 1 - 0.015 * breath, ay: 0.86,
        glow: !look.lit ? 0 : look.heat == .warm ? coal : 0.55, dark: look.heat == .warm ? coal : 0.5 + 0.08 * breath)
    case .beetle:
      let shell = look.shell == .backslash ? 1 : 0
      if look.lit { return Pose(name: "R\(shell)1.\(frame(5, 8))", glow: 0.85 + 0.15 * sin(t * 3)) }
      let breath = sin(t * 1.6)
      return Pose(
        name: "R\(shell)0.\(frame(3, 2))", sx: 1 + 0.012 * breath, sy: 1 - 0.015 * breath, ay: 0.86, dark: 0.62 + 0.08 * breath)
    case .gloamling:
      let bob = sin(t * 2.1)
      return Pose(name: "O.\(frame(6, 8))", dy: -(0.05 + 0.025 * bob), hover: bob, dark: 0.8 + 0.12 * sin(t * 2.6))
    }
  }

  func creature(_ species: Species, _ look: Look, _ box: Box, t: Double, alpha: Double = 1, into out: inout [Drawing]) {
    let pose = pose(species, look, t: t)
    let s = box.size
    if let hover = pose.hover {
      let w = (0.5 - 0.04 * hover) * s
      put("shadow", x: box.x + 0.5 * s - w / 2, y: box.y + 0.88 * s - 0.06 * s, width: w, height: 0.12 * s, alpha: alpha * 0.38, into: &out)
    }
    stand(pose, box, alpha: alpha, into: &out)
    if pose.sleeps { sleepyZ(box, t: t, alpha: alpha, dark: false, into: &out) }
    if pose.flame > 0 {
      halo(
        LanternShelf.defaultStyle, x: box.x + 0.505 * s, y: box.y + (0.22 + pose.dy) * s, across: s * 0.9, alpha: alpha * pose.flame,
        into: &out)
    }
  }

  /// A creature's markings, over the dark. Nothing on a lit tile.
  func creatureGlow(_ species: Species, _ look: Look, _ box: Box, t: Double, alpha: Double = 1, into out: inout [Drawing]) {
    guard !look.lit else { return }
    var pose = pose(species, look, t: t)
    pose.name += "*"
    stand(pose, box, alpha: alpha * min(1, pose.dark), glows: false, into: &out)
    if pose.sleeps { sleepyZ(box, t: t, alpha: alpha, dark: true, into: &out) }
  }

  private func sleepyZ(_ box: Box, t: Double, alpha: Double, dark: Bool, into out: inout [Drawing]) {
    let u = (t * 0.4).truncatingRemainder(dividingBy: 1)
    let size = box.size * (0.22 + 0.06 * u)
    put(
      dark ? "zed*" : "zed", x: box.x + box.size * (0.72 + 0.06 * u), y: box.y + box.size * (0.08 - 0.16 * u), width: size, height: size,
      alpha: alpha * sin(.pi * u) * 0.9 * (dark ? 0.55 : 1), into: &out)
  }

  // MARK: Critters

  /// A hidden Journal critter in the corner of its tile. Until it is found it twinkles.
  func critter(_ kind: String, found: Bool, _ box: Box, t: Double, into out: inout [Drawing]) {
    let u = box.size * 0.46
    let x = box.x + box.size * 0.75
    let y = box.y + box.size * 0.74
    let beat = (t * 1.8 / (2 * .pi) * 8).rounded()
    put("critter.\(kind).\(Int(beat) % 8)", x: x - u / 2, y: y - u / 2, width: u, height: u, into: &out)
    if found { return }
    let a = 0.35 + 0.65 * max(0, sin(t * 2.4))
    let gx = x + u * 0.24
    let gy = y - u * 0.34
    let r = u * (0.1 + 0.06 * a)
    out.append(.shape(Shape(
      [.move(gx - r, gy), .line(gx + r, gy), .move(gx, gy - r), .line(gx, gy + r)], .stroke(width: u * 0.04, dash: []), Palette.cream,
      alpha: a, adds: true)))
  }

  // MARK: Under the board

  func backdrop(width: Double, height: Double, into out: inout [Drawing]) {
    let shape = width / height
    put("backdrop.\(shape < 0.78 ? "tall" : shape > 1.28 ? "wide" : "square")", x: 0, y: 0, width: width, height: height, into: &out)
  }

  /// A soft dark mat, so the grid does not end in a hard rectangle.
  func mat(x: Double, y: Double, columns: Int, rows: Int, tile: Double, into out: inout [Drawing]) {
    let w = tile * Double(columns)
    let h = tile * Double(rows)
    let r = max(6, tile * 0.2)
    for i in stride(from: 4.0, through: 1, by: -1) {
      let g = i * max(2, tile * 0.07)
      out.append(.shape(Shape(
        [.roundedRect(x: x - g, y: y - g + 2, width: w + g * 2, height: h + g * 2, radius: r + g)], .fill,
        ArtBook.RGBA(hex: 0x0E0916, alpha: 0.2))))
    }
    out.append(.shape(Shape([.roundedRect(x: x - 3, y: y - 3, width: w + 6, height: h + 6, radius: r * 0.6)], .fill, Palette.ink)))
  }

  // MARK: Setting pictures down

  func put(
    _ name: String, x: Double, y: Double, width: Double, height: Double, alpha: Double = 1, adds: Bool = false, into out: inout [Drawing]
  ) {
    guard let id = book[name] else { return assertionFailure("no picture called \(name)") }
    guard alpha > 0 else { return }
    out.append(.sprite(Sprite(picture: id, x: x, y: y, width: width, height: height, alpha: alpha, adds: adds)))
  }

  /// A character, squashed a little about its feet as it breathes, then its glow.
  private func stand(_ pose: Pose, _ box: Box, alpha: Double = 1, glows: Bool = true, into out: inout [Drawing]) {
    let s = box.size
    let y = box.y + pose.dy * s
    let ax = box.x + pose.ax * s
    let ay = y + pose.ay * s
    let left = ax + (box.x - ax) * pose.sx
    let top = ay + (y - ay) * pose.sy
    put(pose.name, x: left, y: top, width: s * pose.sx, height: s * pose.sy, alpha: alpha, into: &out)
    if glows && pose.glow > 0.01 {
      put("\(pose.name)+", x: left, y: top, width: s * pose.sx, height: s * pose.sy, alpha: alpha * min(1, pose.glow), adds: true, into: &out)
    }
  }

  private func halo(_ style: String, x: Double, y: Double, across d: Double, alpha: Double, into out: inout [Drawing]) {
    put("halo.\(style)", x: x - d / 2, y: y - d / 2, width: d, height: d, alpha: alpha, adds: true, into: &out)
  }
}
