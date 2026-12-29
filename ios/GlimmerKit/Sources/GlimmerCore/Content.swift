// Everything the game says and every cavern it holds, read from Resources/game.json. `node tools/ios-export.mjs` writes
// that file from the web game's own sources, so the two versions share their levels and their words.
import Foundation

public struct StoryPage: Codable, Sendable, Identifiable, Equatable {
  public struct Scene: Codable, Sendable, Equatable {
    /// Who stands in the picture, left to right: `wren` or a species letter.
    public var cast: [String]
    /// `small` (a young Gloamling) or `near` (the Gloam, huge).
    public var gloam: String?
    /// The Heartroot behind them: `dim`, `bright` or `gentle`.
    public var root: String?
  }

  public var id: String
  public var chapter: Int
  public var title: String
  public var lines: [String]
  public var scene: Scene
}

public struct RuleCard: Codable, Sendable, Equatable {
  public var title: String
  public var text: String
}

public struct NewsNote: Codable, Sendable, Identifiable, Equatable {
  public var id: String
  public var title: String
  public var text: String
}

public struct CritterKind: Codable, Sendable, Equatable, Identifiable {
  public var kind: String
  public var name: String
  /// A chapter number, or nil for the Night Garden.
  public var chapter: Int?
  public var note: String
  public var lore: String
  public var id: String { kind }
}

public struct LanternStyle: Codable, Sendable, Equatable, Identifiable {
  public struct Halo: Codable, Sendable, Equatable {
    public var inner: [Int]
    public var mid: [Int]
    public var outer: [Int]
  }

  public var id: String
  public var name: String
  /// The star moss it needs.
  public var moss: Int
  public var note: String
  public var glass: [String]
  public var rim: String
  public var flame: String
  public var glow: String
  public var halo: Halo
  public var light: [Int]
}

public struct GameContent: Codable, Sendable {
  public var chapters: [Chapter]
  public var night: [LevelDefinition]
  public var daily: [LevelDefinition]
  public var story: [StoryPage]
  public var creatureNotes: [String: String]
  public var cards: [String: RuleCard]
  public var critters: [CritterKind]
  public var lanterns: [LanternStyle]
  public var news: [NewsNote]

  public static let shared: GameContent = {
    guard let url = Bundle.module.url(forResource: "game", withExtension: "json"), let data = try? Data(contentsOf: url) else {
      fatalError("game.json is missing from the app")
    }
    do {
      return try JSONDecoder().decode(GameContent.self, from: data)
    } catch {
      fatalError("game.json cannot be read: \(error)")
    }
  }()

  /// The chapters' levels, in map order.
  public var levels: [LevelDefinition] { chapters.flatMap(\.levels) }

  public func chapter(of level: LevelDefinition) -> Chapter? {
    chapters.first { $0.levels.contains { $0.id == level.id } }
  }

  /// Any chapter or Night Garden level by its id.
  public func level(id: String) -> LevelDefinition? {
    for chapter in chapters { if let found = chapter.levels.first(where: { $0.id == id }) { return found } }
    return night.first { $0.id == id }
  }

  public func page(id: String) -> StoryPage? { story.first { $0.id == id } }

  /// The last level of the last chapter: lighting it ends the story.
  public var storyEnd: String { chapters.last?.levels.last?.id ?? "" }
}
