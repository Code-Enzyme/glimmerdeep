// What the game remembers (SPEC section 7), read back with care: anything unsound in a file falls back to its default,
// so a damaged save never stops the game from opening.
import Foundation

public struct LevelRecord: Codable, Equatable, Sendable {
  public var moves: Int
  public var stars: Int

  public init(moves: Int, stars: Int) {
    self.moves = moves
    self.stars = stars
  }

  private enum CodingKeys: String, CodingKey { case moves, stars }

  public init(from decoder: Decoder) throws {
    let box = try decoder.container(keyedBy: CodingKeys.self)
    let moves = try box.decode(Double.self, forKey: .moves)
    let stars = try box.decode(Double.self, forKey: .stars)
    guard moves.isFinite, stars.isFinite, moves >= 1, moves < 1e9, abs(stars) < 1e9 else {
      throw DecodingError.dataCorruptedError(forKey: .moves, in: box, debugDescription: "not a record")
    }
    self.moves = Int(moves)
    self.stars = max(1, min(3, Int(stars.rounded(.down))))
  }

  /// The fewest moves and the most star moss of two attempts.
  public func best(with other: LevelRecord) -> LevelRecord {
    LevelRecord(moves: min(moves, other.moves), stars: max(stars, other.stars))
  }
}

/// Decodes to nil instead of failing, so one bad entry never costs the rest.
struct Lossy<Value: Decodable>: Decodable {
  let value: Value?
  init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

extension KeyedDecodingContainer {
  func lossy<T: Decodable>(_ type: T.Type, _ key: Key) -> T? { (try? decodeIfPresent(T.self, forKey: key)) ?? nil }

  func lossyList<T: Decodable>(_ type: T.Type, _ key: Key) -> [T] {
    (lossy([Lossy<T>].self, key) ?? []).compactMap(\.value)
  }

  func lossyMap<T: Decodable>(_ type: T.Type, _ key: Key) -> [String: T] {
    (lossy([String: Lossy<T>].self, key) ?? [:]).compactMapValues(\.value)
  }
}

public struct Save: Equatable, Sendable {
  public var levels: [String: LevelRecord] = [:]
  /// The story pages already shown.
  public var seen: [String] = []
  /// The levels whose hidden critter is found.
  public var critters: [String] = []
  public var shop = Shop()
  /// The Daily Glimmer's records, by date.
  public var daily: [String: LevelRecord] = [:]
  public var workshop: [Cavern] = []
  /// The What's new notes already shown.
  public var news: [String] = News.all.map(\.id)
  public var notes: [String: PlayNote] = [:]
  public var settings = Settings()
  /// How many times this save was written.
  public var revision = 0

  public init() {}

  public init(json: Data?) {
    self = json.flatMap { try? JSONDecoder().decode(Save.self, from: $0) } ?? Save()
  }

  public func json() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(self)
  }

  /// Records a finished attempt: the fewest moves and the most star moss are kept.
  @discardableResult
  public mutating func record(_ id: String, moves: Int, stars: Int) -> LevelRecord {
    let new = LevelRecord(moves: moves, stars: stars)
    let best = levels[id]?.best(with: new) ?? new
    levels[id] = best
    return best
  }

  /// Reset progress: levels, story, critters, daily records and tester notes start over. Settings, purchases, the
  /// Workshop's caverns and the seen notes stay.
  public mutating func clearProgress() {
    levels = [:]
    seen = []
    critters = []
    daily = [:]
    notes = [:]
  }

  public func isLit(_ level: LevelDefinition) -> Bool { levels[level.id] != nil }
}

extension Save: Codable {
  private enum CodingKeys: String, CodingKey {
    case levels, seen, critters, shop, daily, workshop, news, notes, settings
    case revision = "rev"
  }

  public init(from decoder: Decoder) throws {
    self.init()
    let box = try decoder.container(keyedBy: CodingKeys.self)
    levels = box.lossyMap(LevelRecord.self, .levels)
    seen = box.lossyList(String.self, .seen).uniqued()
    critters = box.lossyList(String.self, .critters).uniqued()
    shop = box.lossy(Shop.self, .shop) ?? Shop()
    daily = Daily.kept(box.lossyMap(LevelRecord.self, .daily))
    workshop = Array(box.lossyList(Cavern.self, .workshop).prefix(Workshop.maxCaverns))
    news = box.lossyList(String.self, .news).filter { !$0.isEmpty }
    notes = box.lossyMap(PlayNote.self, .notes).filter { !$0.key.isEmpty }
    settings = box.lossy(Settings.self, .settings) ?? Settings()
    revision = max(0, box.lossy(Int.self, .revision) ?? 0)
  }
}

extension Array where Element: Hashable {
  /// The same list with empty-handed repeats left out, first ones kept.
  func uniqued() -> [Element] {
    var seen: Set<Element> = []
    return filter { seen.insert($0).inserted }
  }
}

// MARK: - Settings (SPEC sections 11, 22, 24, 27, 28 and 31)

public enum MotionChoice: String, Codable, CaseIterable, Sendable { case system, reduced, full }
public enum Hand: String, Codable, CaseIterable, Sendable { case right, left }

public enum SwipeLength: String, Codable, CaseIterable, Sendable {
  case short, normal, long

  /// How far, in points, a finger travels on the board before it counts as a step.
  public var points: Double {
    switch self {
    case .short: 16
    case .normal: 24
    case .long: 40
    }
  }
}

public struct Settings: Equatable, Sendable, Codable {
  public static let textSizes: [Double] = [1, 1.5, 2]

  public var sound = true
  public var contrast = false
  public var tutorials = true
  public var textSize = 1.0
  public var readable = false
  public var motion = MotionChoice.system
  public var lantern = LanternShelf.defaultStyle
  public var arrows = false
  public var hand = Hand.right
  public var swipe = SwipeLength.normal
  public var talk = false
  public var bramble = true

  public init() {}

  public init(from decoder: Decoder) throws {
    self.init()
    let box = try decoder.container(keyedBy: CodingKeys.self)
    sound = box.lossy(Bool.self, .sound) ?? sound
    contrast = box.lossy(Bool.self, .contrast) ?? contrast
    tutorials = box.lossy(Bool.self, .tutorials) ?? tutorials
    if let size = box.lossy(Double.self, .textSize), Self.textSizes.contains(size) { textSize = size }
    readable = box.lossy(Bool.self, .readable) ?? readable
    motion = box.lossy(MotionChoice.self, .motion) ?? motion
    if let id = box.lossy(String.self, .lantern), LanternShelf.style(id) != nil { lantern = id }
    arrows = box.lossy(Bool.self, .arrows) ?? arrows
    hand = box.lossy(Hand.self, .hand) ?? hand
    swipe = box.lossy(SwipeLength.self, .swipe) ?? swipe
    talk = box.lossy(Bool.self, .talk) ?? talk
    bramble = box.lossy(Bool.self, .bramble) ?? bramble
  }

  /// Whether animations hold still: the player's choice, else the phone's reduce-motion setting.
  public func reducesMotion(system: Bool) -> Bool {
    switch motion {
    case .reduced: true
    case .full: false
    case .system: system
    }
  }

  /// Whether any comfort or control choice differs from its default.
  public var hasComfortChoices: Bool {
    let d = Settings()
    return textSize != d.textSize || readable != d.readable || motion != d.motion || arrows != d.arrows || hand != d.hand
      || swipe != d.swipe || talk != d.talk || bramble != d.bramble
  }
}
