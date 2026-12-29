// A level as it is written down (SPEC section 6), and what a tutorial step looks like (section 12).

public struct TutorialStep: Codable, Equatable, Sendable {
  /// What a step points at: a tile, a named thing on the board, a species or a thumb-bar button.
  public enum Point: Codable, Equatable, Sendable {
    case tile(Int, Int)
    case named(String)

    public init(from decoder: Decoder) throws {
      let value = try decoder.singleValueContainer()
      if let pair = try? value.decode([Int].self), pair.count == 2 {
        self = .tile(pair[0], pair[1])
      } else {
        self = .named(try value.decode(String.self))
      }
    }

    public func encode(to encoder: Encoder) throws {
      var value = encoder.singleValueContainer()
      switch self {
      case .tile(let x, let y): try value.encode([x, y])
      case .named(let name): try value.encode(name)
      }
    }
  }

  public var say: String?
  public var point: Point?
  public var gesture: String?
  public var when: String?
  public var card: String?
  public var until: String

  public init(say: String? = nil, point: Point? = nil, gesture: String? = nil, when: String? = nil, card: String? = nil, until: String) {
    self.say = say
    self.point = point
    self.gesture = gesture
    self.when = when
    self.card = card
    self.until = until
  }
}

public struct LevelDefinition: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var feature: String
  public var par: Int?
  public var map: [String]
  public var under: [String: String]?
  public var tip: String?
  public var tutorial: [TutorialStep]?
  public var shutter: Bool?
  public var gloam: Bool?
  /// The hidden Journal critter's tile, x and y (SPEC section 23).
  public var critter: [Int]?

  public init(
    id: String, name: String = "", feature: String = "", par: Int? = nil, map: [String], under: [String: String]? = nil,
    tip: String? = nil, tutorial: [TutorialStep]? = nil, shutter: Bool = false, gloam: Bool = false, critter: [Int]? = nil
  ) {
    self.id = id
    self.name = name
    self.feature = feature
    self.par = par
    self.map = map
    self.under = under
    self.tip = tip
    self.tutorial = tutorial
    self.shutter = shutter ? true : nil
    self.gloam = gloam ? true : nil
    self.critter = critter
  }

  public var hasShutter: Bool { shutter == true }
  public var isEncounter: Bool { gloam == true }

  public var critterTile: Tile? {
    guard let critter, critter.count == 2 else { return nil }
    return Tile(critter[0], critter[1])
  }

  /// The species standing in the level, in the order the chapters bring them in.
  public var species: [Species] {
    Species.allCases.filter { kind in map.contains { row in row.contains { kind.mapCharacters.contains($0) } } }
  }

  func contains(_ character: Character) -> Bool { map.contains { $0.contains(character) } }
}

public struct Chapter: Codable, Sendable, Identifiable, Equatable {
  public var id: Int
  public var name: String
  public var species: Species
  public var accent: String
  public var levels: [LevelDefinition]
}
