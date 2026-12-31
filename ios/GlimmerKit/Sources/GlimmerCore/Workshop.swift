// The Workshop (SPEC section 26): your own caverns, painted tile by tile, checked with the solver and shared by code.
import Foundation

public struct Cavern: Equatable, Sendable, Codable {
  public enum Check: String, Codable, Sendable { case lit, unlit, big }

  /// 0 to 1023: fixed when it is made, and names it.
  public var seed: Int
  public var map: [String]
  public var gloam = false
  public var shutter = false
  public var par: Int?
  public var check: Check?

  public init(seed: Int) {
    self.seed = seed
    map = ["#######", "#.....#", "#.....#", "#W...G#", "#.....#", "#.....#", "#######"]
  }

  init(seed: Int, map: [String], gloam: Bool, shutter: Bool, par: Int?) {
    self.seed = seed
    self.map = map
    self.gloam = gloam
    self.shutter = shutter
    self.par = par
  }

  public init(from decoder: Decoder) throws {
    let box = try decoder.container(keyedBy: CodingKeys.self)
    seed = try box.decode(Int.self, forKey: .seed)
    map = try box.decode([String].self, forKey: .map)
    let width = map.first?.count ?? 0
    guard (0...1023).contains(seed), Workshop.heights.contains(map.count), Workshop.widths.contains(width),
      map.allSatisfy({ $0.count == width && $0.allSatisfy(ShareCode.symbols.contains) })
    else { throw DecodingError.dataCorruptedError(forKey: .map, in: box, debugDescription: "not a cavern") }
    gloam = box.lossy(Bool.self, .gloam) ?? false
    shutter = box.lossy(Bool.self, .shutter) ?? false
    check = box.lossy(Check.self, .check)
    let par = box.lossy(Int.self, .par)
    if check == .lit {
      if let par, (0...255).contains(par) { self.par = par } else { check = nil }
    }
  }

  public var width: Int { map.first?.count ?? 0 }
  public var height: Int { map.count }

  /// "Mossy Hollow"
  public var name: String { Workshop.name(seed: seed) }
  public var sizeLabel: String { "\(width) by \(height)" }

  public var checkLabel: String {
    switch check {
    case .lit: "Lights in \(par ?? 0) move\(par == 1 ? "" : "s")"
    case .unlit: "Can't be lit"
    case .big: "Too big to check"
    case nil: "Not checked"
    }
  }

  /// A code carries its par, so sharing needs a check that lit it.
  public var canShare: Bool { check == .lit && par != nil }

  public var level: LevelDefinition {
    LevelDefinition(id: Workshop.ownID, name: name, par: par, map: map, shutter: shutter, gloam: gloam)
  }

  func changed(_ map: [String]) -> Cavern {
    var next = self
    next.map = map
    next.par = nil
    next.check = nil
    return next
  }

  /// The Gloam encounter and shutter options. A change clears the check.
  public func setting(gloam: Bool? = nil, shutter: Bool? = nil) -> Cavern {
    var next = changed(map)
    next.gloam = gloam ?? self.gloam
    next.shutter = shutter ?? self.shutter
    return next
  }

  // MARK: Painting

  /// Paints one tile. nil when nothing changes: outside, the same tile, or over Wren or the planted lantern. A drag
  /// (`turning` false) leaves a creature of the tool's own kind as it is; a tap turns it.
  public func painting(_ tool: PaintTool, at tile: Tile, turning: Bool = true) -> Cavern? {
    guard tile.y >= 0, tile.y < height, tile.x >= 0, tile.x < width else { return nil }
    var rows = map.map(Array.init)
    let here = rows[tile.y][tile.x]
    if here == "W" || here == "L" { return nil }
    let characters = Array(tool.characters)
    var ch = characters[0]
    if let turn = characters.firstIndex(of: here) {
      if characters.count == 1 || !turning { return nil }
      ch = characters[(turn + 1) % characters.count]
    }
    if tool == .wren || tool == .lantern {
      for y in rows.indices { for x in rows[y].indices where rows[y][x] == ch { rows[y][x] = "." } }
    }
    rows[tile.y][tile.x] = ch
    return changed(rows.map { String($0) })
  }

  /// Grows or shrinks by a column on the right or a row at the bottom. nil when the size would leave its limits, or the
  /// line taken away holds Wren, a Glowbud or the planted lantern.
  public func resized(width dw: Int, height dh: Int) -> Cavern? {
    let w = width + dw
    let h = height + dh
    guard Workshop.widths.contains(w), Workshop.heights.contains(h) else { return nil }
    func keeps<S: StringProtocol>(_ line: S) -> Bool { !line.contains { "WGL".contains($0) } }
    var rows = map
    if dw > 0 { rows = rows.map { $0 + String(repeating: "#", count: dw) } }
    if dw < 0 {
      guard rows.allSatisfy({ keeps($0.dropFirst(w)) }) else { return nil }
      rows = rows.map { String($0.prefix(w)) }
    }
    if dh > 0 { rows += Array(repeating: String(repeating: "#", count: w), count: dh) }
    if dh < 0 {
      guard rows[h...].allSatisfy({ keeps($0) }) else { return nil }
      rows = Array(rows.prefix(h))
    }
    return changed(rows)
  }

  // MARK: Checking

  /// What stops the cavern from being played, in plain words; nil when it can be.
  public var problem: String? {
    let tiles = map.joined()
    if !tiles.contains("W") { return "Put Wren in the cavern." }
    if !tiles.contains("G") { return "Add a Glowbud." }
    if gloam, !tiles.contains("H") { return "A Gloam encounter needs some Hush." }
    guard let start = try? GameState(level) else { return "Something in this cavern cannot be read." }
    return start.solved ? "It starts lit already." : nil
  }

  /// The cavern with its check filled in, and the words for the status line.
  public func checked(limit: Int = Workshop.checkLimit) -> (cavern: Cavern, text: String) {
    var next = changed(map)
    if let problem { return (next, problem) }
    guard let start = try? GameState(level) else { return (next, "Something in this cavern cannot be read.") }
    let result = Solver.solve(start, limit: limit)
    if result.solved {
      let n = result.moves.count
      next.check = .lit
      next.par = n
      return (next, "Lights in \(n) move\(n == 1 ? "" : "s"). That is its par.")
    }
    next.check = result.exhausted ? .unlit : .big
    return (next, result.exhausted ? "Can't be lit: every way was tried." : "Too big to check: try fewer creatures or a smaller cavern.")
  }
}

public enum PaintTool: String, CaseIterable, Sendable, Identifiable {
  case floor, wall, puddle, bud, wren, lantern, hush, root, gate, crystal, moth, whelk, stumpcap, newt, ember, gloamling, beetle

  public var id: String { rawValue }

  /// What the tool paints. Painting on its own kind turns it to the next one.
  public var characters: String {
    switch self {
    case .floor: "."
    case .wall: "#"
    case .puddle: "~"
    case .bud: "G"
    case .wren: "W"
    case .lantern: "L"
    case .hush: "H"
    case .root: "abc"
    case .gate: "ABC"
    case .crystal: "*"
    case .moth: "M"
    case .whelk: "S"
    case .stumpcap: "^>v<"
    case .newt: "nesw"
    case .ember: "K"
    case .gloamling: "O"
    case .beetle: "/\\"
    }
  }

  public var name: String {
    switch self {
    case .bud: "Glowbud"
    case .moth: "Fluffmoth"
    case .whelk: "Shellwhelk"
    case .newt: "Dozer newt"
    case .ember: "Emberwick"
    case .beetle: "Mirrorbeetle"
    default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
  }

  /// The label under its picture.
  public var shortName: String {
    switch self {
    case .moth: "Moth"
    case .whelk: "Whelk"
    case .newt: "Newt"
    case .ember: "Ember"
    case .beetle: "Beetle"
    default: name
    }
  }

  static let always: Set<PaintTool> = [.floor, .wall, .puddle, .bud, .wren, .lantern]
}

public enum Workshop {
  public static let maxCaverns = 12
  public static let checkLimit = 150_000
  public static let widths = 3...9
  public static let heights = 3...11
  static let ownID = "workshop"
  static let sharedID = "shared"

  private static let first = [
    "Mossy", "Quiet", "Dim", "Glowing", "Hidden", "Drowsy", "Damp", "Little", "Winding", "Silver", "Amber", "Velvet", "Gentle",
    "Deep", "Crooked", "Sleepy", "Misty", "Rooty", "Pebbly", "Starlit", "Hushed", "Mellow", "Tangled", "Dripping", "Echoing",
    "Shady", "Cosy", "Lost", "Narrow", "Wide", "Golden", "Twinkling",
  ]
  private static let second = [
    "Hollow", "Nook", "Grotto", "Burrow", "Cellar", "Passage", "Chamber", "Den", "Tunnel", "Pool", "Steps", "Hall", "Corner",
    "Crossing", "Gallery", "Vault", "Hideaway", "Landing", "Alcove", "Warren", "Cleft", "Glade", "Garden", "Well", "Bend",
    "Ledge", "Rest", "Loop", "Maze", "Pocket", "Cove", "Archway",
  ]

  public static func name(seed: Int) -> String { "\(first[(seed & 1023) >> 5]) \(second[seed & 31])" }

  /// The seed for a new cavern: the one `r` (0 to 1) picks, or the next one up that no cavern has.
  public static func nextSeed(_ caverns: [Cavern], r: Double) -> Int {
    let used = Set(caverns.map(\.seed))
    var seed = min(1023, max(0, Int(r * 1024)))
    for _ in 0..<1024 where used.contains(seed) { seed = (seed + 1) % 1024 }
    return seed
  }

  /// Opens once Mossmouth's last cavern is lit.
  public static func isOpen(_ save: Save, content: GameContent = .shared) -> Bool {
    content.chapters.first?.levels.last.map(save.isLit) ?? false
  }

  public struct Met: Equatable, Sendable {
    public var tools: [PaintTool]
    public var gloam: Bool
    public var shutter: Bool
  }

  /// The tools and options whose things appear in a level you have lit.
  public static func met(_ save: Save, content: GameContent = .shared) -> Met {
    let lit = (content.levels + content.night + content.daily).filter(save.isLit)
    let characters = Set(lit.flatMap { $0.map.joined() + ($0.under ?? [:]).values.joined() })
    let gloam = lit.contains(where: \.isEncounter)
    let tools = PaintTool.allCases.filter { tool in
      PaintTool.always.contains(tool) || (tool == .hush && gloam) || tool.characters.contains(where: characters.contains)
    }
    return Met(tools: tools, gloam: gloam, shutter: lit.contains(where: \.hasShutter))
  }

  static let notAtPar = "That cavern can't be lit at its par."

  /// A typed code as a level to play. It plays only when the solver lights it in exactly its par, so a code made by hand
  /// or tampered with is turned away.
  public static func play(code: String, limit: Int = checkLimit) -> Result<LevelDefinition, ShareCode.Problem> {
    switch ShareCode.decode(code) {
    case .failure(let problem): return .failure(problem)
    case .success(let cavern):
      guard cavern.problem == nil, let start = try? GameState(cavern.level) else { return .failure(.init(why: notAtPar)) }
      let result = Solver.solve(start, limit: limit)
      guard result.solved, result.moves.count == cavern.par else { return .failure(.init(why: notAtPar)) }
      var level = cavern.level
      level.id = sharedID
      return .success(level)
    }
  }
}

// MARK: - Share codes

/// A whole cavern packed into a short code and back, bit for bit the same as the web game's (src/ui/codes.js), so a code
/// made on one version plays on the other.
public enum ShareCode {
  public struct Problem: Error, Equatable, Sendable {
    public var why: String
    static let short = Problem(why: "That code is not complete.")
    static let typo = Problem(why: "That code has a typo in it.")
    static let newer = Problem(why: "That code is from a newer Glimmerdeep.")
  }

  static let version = 1
  static let symbols = Array("#.~GHabcABC*WMS^>v<neswKO/\\L")
  private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

  /// CRC-10, polynomial 0x233.
  private static func checksum<Bits: Sequence>(_ bits: Bits) -> Int where Bits.Element == Bool {
    var r = 0
    for bit in bits {
      let top = ((r >> 9) & 1 == 1) != bit
      r = (r << 1) & 0x3ff
      if top { r ^= 0x233 }
    }
    return r
  }

  private static func push(_ bits: inout [Bool], _ value: Int, _ n: Int) {
    for i in stride(from: n - 1, through: 0, by: -1) { bits.append((value >> i) & 1 == 1) }
  }

  /// nil when the cavern cannot be written: no par, or a size, seed or character out of range.
  public static func encode(_ cavern: Cavern) -> String? { encode(cavern, version: version) }

  static func encode(_ cavern: Cavern, version: Int) -> String? {
    guard let par = cavern.par, (0...255).contains(par), (0...1023).contains(cavern.seed),
      Workshop.widths.contains(cavern.width), Workshop.heights.contains(cavern.height),
      cavern.map.allSatisfy({ $0.count == cavern.width })
    else { return nil }
    var body: [Bool] = []
    push(&body, version, 3)
    push(&body, cavern.width - 3, 3)
    push(&body, cavern.height - 3, 4)
    push(&body, cavern.gloam ? 1 : 0, 1)
    push(&body, cavern.shutter ? 1 : 0, 1)
    push(&body, cavern.seed, 10)
    push(&body, par, 8)
    let tiles = Array(cavern.map.joined())
    var i = 0
    while i < tiles.count {
      guard let symbol = symbols.firstIndex(of: tiles[i]) else { return nil }
      var n = 1
      while i + n < tiles.count, tiles[i + n] == tiles[i], n < 17 { n += 1 }
      push(&body, symbol, 5)
      push(&body, n == 1 ? 0 : 1, 1)
      if n > 1 { push(&body, n - 2, 4) }
      i += n
    }
    let characters = (18 + body.count + 4) / 5
    var rest: [Bool] = []
    push(&rest, characters, 8)
    rest += body
    while 10 + rest.count < characters * 5 { rest.append(false) }
    var bits: [Bool] = []
    push(&bits, checksum(rest), 10)
    bits += rest
    var out = ""
    for (n, start) in stride(from: 0, to: bits.count, by: 5).enumerated() {
      if n > 0, n % 4 == 0 { out.append("-") }
      out.append(alphabet[bits[start..<start + 5].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }])
    }
    return out
  }

  public static func decode(_ code: String) -> Result<Cavern, Problem> {
    var bits: [Bool] = []
    var count = 0
    for raw in code.uppercased().unicodeScalars {
      guard ("0"..."9").contains(raw) || ("A"..."Z").contains(raw) else { continue }   // spaces, dashes and the like
      let ch: Character = raw == "I" || raw == "L" ? "1" : raw == "O" ? "0" : Character(raw)
      guard let value = alphabet.firstIndex(of: ch) else { return .failure(.typo) }
      push(&bits, value, 5)
      count += 1
    }
    if count < 4 { return .failure(.short) }
    var at = 0
    func read(_ n: Int) -> Int? {
      guard at + n <= bits.count else { return nil }
      defer { at += n }
      return bits[at..<at + n].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }
    }
    guard let sum = read(10), let expected = read(8) else { return .failure(.short) }
    if count < expected { return .failure(.short) }
    if count > expected || checksum(bits[10...]) != sum { return .failure(.typo) }
    guard let version = read(3), version != 0 else { return .failure(.typo) }
    if version > Self.version { return .failure(.newer) }
    guard let w = read(3), let h = read(4), let gloam = read(1), let shutter = read(1), let seed = read(10), let par = read(8) else {
      return .failure(.short)
    }
    let width = w + 3
    let height = h + 3
    guard Workshop.widths.contains(width), Workshop.heights.contains(height) else { return .failure(.typo) }
    var tiles: [Character] = []
    while tiles.count < width * height {
      guard let symbol = read(5), let more = read(1) else { return .failure(.short) }
      guard symbols.indices.contains(symbol) else { return .failure(.typo) }
      var n = 1
      if more == 1 {
        guard let length = read(4) else { return .failure(.short) }
        n = length + 2
      }
      tiles += Array(repeating: symbols[symbol], count: n)
    }
    if tiles.count != width * height || bits.count - at >= 5 || bits[at...].contains(true) { return .failure(.typo) }
    let map = stride(from: 0, to: tiles.count, by: width).map { String(tiles[$0..<$0 + width]) }
    return .success(Cavern(seed: seed, map: map, gloam: gloam == 1, shutter: shutter == 1, par: par))
  }
}
