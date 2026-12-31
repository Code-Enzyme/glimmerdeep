import Foundation

/// The web game's seeded numbers (`rng`, `hashInt` in src/sprites.js), so both pick the same tile variants and grain.
enum Seeded {
  static func hash(_ n: Int) -> UInt32 {
    var n = UInt32(truncatingIfNeeded: n) ^ 0x9e37_79b9
    n = (n ^ (n >> 16)) &* 0x85eb_ca6b
    n = (n ^ (n >> 13)) &* 0xc2b2_ae35
    return n ^ (n >> 16)
  }

  struct Random {
    private var state: UInt32

    init(seed: UInt32) {
      state = seed == 0 ? 1 : seed
    }

    /// 0 ..< 1
    mutating func next() -> Double {
      state = state &+ 0x6d2b_79f5
      var t = state
      t = (t ^ (t >> 15)) &* (t | 1)
      t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
      return Double(t ^ (t >> 14)) / 4_294_967_296
    }
  }
}

/// The paper grain stamped over tiles and icons: `grainSource` in src/sprites.js.
enum Grains {
  static let side = 96

  /// Red, green, blue and alpha bytes, the colours already multiplied by the alpha.
  static func premultiplied() -> [UInt8] {
    var random = Seeded.Random(seed: 4242)
    var out: [UInt8] = []
    out.reserveCapacity(side * side * 4)
    let turn = 2 * Double.pi / Double(side)
    for y in 0..<side {
      for x in 0..<side {
        let fine = random.next() - 0.5
        let u = Double(x) * turn
        let w = Double(y) * turn
        let low = 0.5 * sin(u * 2 + 1.3) * sin(w * 3 + 0.4) + 0.5 * sin(u * 5 + w * 2 + 2.1) * sin(w * 4 + 0.9)
        let value = fine + low * 0.26
        let ink: (Double, Double, Double) = value > 0 ? (252, 242, 222) : (26, 14, 36)
        let alpha = min(255, abs(value) * (value > 0 ? 150 : 175)).rounded()
        for part in [ink.0, ink.1, ink.2] { out.append(UInt8((part * alpha / 255).rounded())) }
        out.append(UInt8(alpha))
      }
    }
    return out
  }
}
