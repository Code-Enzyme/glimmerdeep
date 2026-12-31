// What a player does next (SPEC section 34): the map's Continue button, the first launch, and when the Daily Glimmer's
// card joins the map.

public enum NextUp: Equatable, Sendable {
  /// The first open cavern not lit, in map order, the Night Garden last.
  case level(LevelDefinition, isFirst: Bool)
  /// No open cavern is left, and this chapter is the next to unlock.
  case chapter(Chapter)

  /// nil when everything is lit, or what is left waits for star moss.
  public init?(save: Save, content: GameContent = .shared) {
    for chapter in content.chapters where save.shop.opens(chapter: chapter.id) {
      if let level = chapter.levels.first(where: { !save.isLit($0) && Paths.isOpen($0, in: content.chapters, save: save) }) {
        self = .level(level, isFirst: save.isFirstLaunch)
        return
      }
    }
    if save.shop.full, let level = content.night.first(where: { !save.isLit($0) && Garden.isOpen($0, save: save, content: content) }) {
      self = .level(level, isFirst: false)
      return
    }
    guard let locked = content.chapters.first(where: { !save.shop.opens(chapter: $0.id) }) else { return nil }
    self = .chapter(locked)
  }

  public var label: String {
    switch self {
    case .level(_, let isFirst): isFirst ? "Start" : "Continue"
    case .chapter: "Follow the story"
    }
  }

  public var detail: String {
    switch self {
    case .level(let level, _): "\(level.title), \(level.name)"
    case .chapter(let chapter): "Next: \(chapter.name)"
    }
  }
}

extension Save {
  /// Caverns lit before the Daily Glimmer shows.
  static let dailyAfter = 3   // [PLACEHOLDER - PLAYTEST]

  /// Nothing lit yet, so Play leads through the prologue straight into the first cavern.
  public var isFirstLaunch: Bool { levels.isEmpty && daily.isEmpty }

  /// Held back while a new player learns the first caverns, whose rules it needs. A record or the Full Expedition, which
  /// pays for its archive, always shows it.
  public var showsDaily: Bool { levels.count >= Self.dailyAfter || !daily.isEmpty || shop.full }
}
