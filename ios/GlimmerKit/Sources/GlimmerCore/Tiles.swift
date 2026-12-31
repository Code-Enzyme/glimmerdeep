// The small types the rules are made of: tiles, directions, terrain, species and actions (SPEC sections 1 to 3).

/// A tile on the board: `x` to the right, `y` down, origin top-left.
public struct Tile: Hashable, Sendable, Codable {
  public var x: Int
  public var y: Int

  public init(_ x: Int, _ y: Int) {
    self.x = x
    self.y = y
  }

  public func stepped(_ dir: Direction) -> Tile { Tile(x + dir.dx, y + dir.dy) }

  /// Steps between two tiles, with no diagonals.
  public func distance(to other: Tile) -> Int { abs(x - other.x) + abs(y - other.y) }
}

public enum Direction: String, CaseIterable, Sendable, Codable {
  case north = "N", east = "E", south = "S", west = "W"

  public var dx: Int { self == .east ? 1 : self == .west ? -1 : 0 }
  public var dy: Int { self == .south ? 1 : self == .north ? -1 : 0 }

  public var clockwise: Direction {
    switch self {
    case .north: .east
    case .east: .south
    case .south: .west
    case .west: .north
    }
  }

  /// "north", for the words the game says.
  public var word: String {
    switch self {
    case .north: "north"
    case .east: "east"
    case .south: "south"
    case .west: "west"
    }
  }

  var index: Int {
    switch self {
    case .north: 0
    case .east: 1
    case .south: 2
    case .west: 3
    }
  }
}

/// What Wren can do in a turn (SPEC section 2). The order matters: the solver tries actions in it.
public enum Action: String, CaseIterable, Sendable, Codable {
  case north = "N", east = "E", south = "S", west = "W", lantern = "L", wait = "Z"

  public init(_ dir: Direction) {
    switch dir {
    case .north: self = .north
    case .east: self = .east
    case .south: self = .south
    case .west: self = .west
    }
  }

  public var direction: Direction? { Direction(rawValue: rawValue) }
}

public enum Channel: String, CaseIterable, Sendable, Codable, Comparable {
  case a = "A", b = "B", c = "C"

  public var index: Int { self == .a ? 0 : self == .b ? 1 : 2 }
  public static func < (l: Channel, r: Channel) -> Bool { l.index < r.index }
}

public enum Species: String, CaseIterable, Sendable, Codable {
  case moth = "M", whelk = "S", stumpcap = "T", newt = "D", emberwick = "K", gloamling = "O", beetle = "R"

  public var name: String {
    switch self {
    case .moth: "Fluffmoth"
    case .whelk: "Shellwhelk"
    case .stumpcap: "Stumpcap"
    case .newt: "Dozer newt"
    case .emberwick: "Emberwick"
    case .gloamling: "Gloamling"
    case .beetle: "Mirrorbeetle"
    }
  }

  /// The map characters that stand for this species.
  public var mapCharacters: String {
    switch self {
    case .moth: "M"
    case .whelk: "S"
    case .stumpcap: "^>v<"
    case .newt: "nesw"
    case .emberwick: "K"
    case .gloamling: "O"
    case .beetle: "/\\"
    }
  }
}

/// A Mirrorbeetle's shell, as it leans on the map.
public enum Shell: String, Sendable, Codable {
  case slash = "/", backslash = "\\"

  /// Which way a beam goes on after it meets the shell (SPEC section 4).
  public func turn(_ dir: Direction) -> Direction {
    switch (self, dir) {
    case (.slash, .north): .east
    case (.slash, .east): .north
    case (.slash, .south): .west
    case (.slash, .west): .south
    case (.backslash, .north): .west
    case (.backslash, .west): .north
    case (.backslash, .south): .east
    case (.backslash, .east): .south
    }
  }
}

public enum Heat: Int, Sendable, Codable {
  case cold = 0, warm = 1, glowing = 2
}

/// The terrain of one tile. `bridge` never appears in a map: it is a puddle with a settled moth.
public enum Terrain: Equatable, Hashable, Sendable {
  case wall, floor, puddle, bridge, bud, hush, crystal
  case root(Channel)
  case gate(Channel)

  public init?(_ character: Character) {
    switch character {
    case "#": self = .wall
    case ".": self = .floor
    case "~": self = .puddle
    case "G": self = .bud
    case "H": self = .hush
    case "*": self = .crystal
    case "a": self = .root(.a)
    case "b": self = .root(.b)
    case "c": self = .root(.c)
    case "A": self = .gate(.a)
    case "B": self = .gate(.b)
    case "C": self = .gate(.c)
    default: return nil
    }
  }

  public var isRoot: Bool { if case .root = self { true } else { false } }
  public var isGate: Bool { if case .gate = self { true } else { false } }
}

/// A set of tile indexes on one board. A board has at most 99 tiles, so 128 bits hold any set.
public struct TileSet: Hashable, Sendable {
  var low: UInt64 = 0
  var high: UInt64 = 0

  public init() {}

  init(_ index: Int) { insert(index) }

  public var isEmpty: Bool { low | high == 0 }
  public var count: Int { low.nonzeroBitCount + high.nonzeroBitCount }

  @inline(__always)
  public func contains(_ index: Int) -> Bool {
    index < 64 ? (low >> UInt64(index)) & 1 == 1 : (high >> UInt64(index - 64)) & 1 == 1
  }

  @inline(__always)
  public mutating func insert(_ index: Int) {
    if index < 64 { low |= 1 << UInt64(index) } else { high |= 1 << UInt64(index - 64) }
  }

  public func isSuperset(of other: TileSet) -> Bool { low & other.low == other.low && high & other.high == other.high }

  static func | (l: TileSet, r: TileSet) -> TileSet { var s = l; s.low |= r.low; s.high |= r.high; return s }
  static func & (l: TileSet, r: TileSet) -> TileSet { var s = l; s.low &= r.low; s.high &= r.high; return s }
  static func - (l: TileSet, r: TileSet) -> TileSet { var s = l; s.low &= ~r.low; s.high &= ~r.high; return s }

  /// The tile indexes in the set, lowest (reading order) first.
  public var indexes: [Int] {
    var out: [Int] = []
    out.reserveCapacity(count)
    var bits = low
    while bits != 0 { out.append(bits.trailingZeroBitCount); bits &= bits - 1 }
    bits = high
    while bits != 0 { out.append(64 + bits.trailingZeroBitCount); bits &= bits - 1 }
    return out
  }
}
