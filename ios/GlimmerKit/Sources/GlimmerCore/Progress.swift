// What is open, what the player has found and earned (SPEC sections 13, 20, 23, 24, 29, 30 and 33).
import Foundation

// MARK: - Which caverns are open (section 29)

public enum Paths {
  /// The order alone, without the purchase: a cavern opens when it is lit or the one before it in its chapter is. A
  /// chapter's first waits for the last of the chapter before, unless the Full Expedition is owned.
  public static func isOpen(_ level: LevelDefinition, in chapters: [Chapter], save: Save) -> Bool {
    if save.isLit(level) { return true }
    guard let c = chapters.firstIndex(where: { $0.levels.contains { $0.id == level.id } }),
      let i = chapters[c].levels.firstIndex(where: { $0.id == level.id })
    else { return false }
    if i > 0 { return save.isLit(chapters[c].levels[i - 1]) }
    if save.shop.full { return true }
    guard let before = chapters[..<c].last(where: { !$0.levels.isEmpty })?.levels.last else { return true }
    return save.isLit(before)
  }

  public static let lockedWhy = "Solve the level before it first."
}

// MARK: - The Night Garden (section 20)

public struct Garden: Equatable, Sendable {
  public static let need = 100   // [PLACEHOLDER - PLAYTEST] star moss the chapters must have earned

  public let storyDone: Bool
  /// The star moss the chapters have earned; not the garden's own, nor the daily caverns'.
  public let moss: Int

  public init(save: Save, content: GameContent = .shared) {
    storyDone = save.levels[content.storyEnd] != nil
    moss = content.levels.reduce(0) { $0 + (save.levels[$1.id]?.stars ?? 0) }
  }

  public var isOpen: Bool { storyDone && moss >= Self.need }

  /// What the garden waits for; empty once it is open.
  public var note: String {
    if isOpen { return "" }
    let have = moss >= Self.need ? "You have it." : "You have \(moss)."
    return "Opens when the story is done and you have \(Self.need) star moss. \(have)"
  }

  /// Whether a deep puzzle is open, the purchase aside.
  public static func isOpen(_ level: LevelDefinition, save: Save, content: GameContent = .shared) -> Bool {
    guard let i = content.night.firstIndex(where: { $0.id == level.id }) else { return false }
    if save.isLit(level) { return true }
    return i == 0 ? Garden(save: save, content: content).isOpen : save.isLit(content.night[i - 1])
  }
}

extension LevelDefinition {
  /// "Night Garden 3" for N-3, else "Level 1-2".
  public var title: String {
    if id == Workshop.ownID { return "Your cavern" }
    if id == Workshop.sharedID { return "Shared cavern" }
    if id.hasPrefix("N-"), let n = Int(id.dropFirst(2)) { return "Night Garden \(n)" }
    return "Level \(id)"
  }
}

// MARK: - Lantern styles (section 24)

public enum LanternShelf {
  public static let defaultStyle = "tallow"

  public static func style(_ id: String, content: GameContent = .shared) -> LanternStyle? { content.lanterns.first { $0.id == id } }
}

extension Save {
  /// Every star moss in the level records: the chapters and the Night Garden, not the Daily Glimmer.
  public var starMoss: Int { levels.values.reduce(0) { $0 + $1.stars } }

  public func unlocks(_ style: LanternStyle) -> Bool { starMoss >= style.moss }

  /// The chosen lantern while it is unlocked, else Tallow.
  public var lanternInUse: LanternStyle {
    if let chosen = LanternShelf.style(settings.lantern), unlocks(chosen) { return chosen }
    return GameContent.shared.lanterns[0]
  }
}

// MARK: - Hidden critters (section 23)

extension GameContent {
  /// The kind that hides in a chapter; nil asks for the Night Garden's.
  public func critter(chapter id: Int?) -> CritterKind? { critters.first { $0.chapter == id } }

  /// A daily cavern hides the kind of the chapter that brings in the first species of its feature.
  public func dailyCritter(_ level: LevelDefinition) -> CritterKind? {
    let first = level.feature.compactMap { Species(rawValue: String($0)) }.first
    let chapter = chapters.first { $0.species == first } ?? chapters.first
    return chapter.flatMap { critter(chapter: $0.id) }
  }

  public func critter(in level: LevelDefinition) -> CritterKind? {
    if let chapter = chapter(of: level) { return critter(chapter: chapter.id) }
    if night.contains(where: { $0.id == level.id }) { return critter(chapter: nil) }
    return daily.contains { $0.id == level.id } ? dailyCritter(level) : nil
  }
}

extension Save {
  public func hasFoundCritter(_ level: LevelDefinition) -> Bool { critters.contains(level.id) }

  /// Marks a level's critter found, for good. A level already lit gains its moss at once. False when it was found before.
  @discardableResult
  public mutating func findCritter(_ level: LevelDefinition) -> Bool {
    if critters.contains(level.id) { return false }
    critters.append(level.id)
    if var record = levels[level.id] {
      let atPar = level.par.map { record.moves <= $0 } ?? true
      record.stars = max(record.stars, atPar ? 3 : 2)
      levels[level.id] = record
    }
    return true
  }
}

public struct CritterJournal: Equatable, Sendable {
  public struct Entry: Equatable, Sendable, Identifiable {
    public var critter: CritterKind
    public var place: String
    public var found: Int
    public var total: Int
    public var id: String { critter.kind }
    /// Wren's sketch note, once one is found.
    public var note: String? { found > 0 ? critter.note : nil }
    /// A hint at the story, once all are.
    public var lore: String? { found > 0 && found == total ? critter.lore : nil }
  }

  public var entries: [Entry]
  public var found: Int { entries.reduce(0) { $0 + $1.found } }
  public var total: Int { entries.reduce(0) { $0 + $1.total } }

  public init(save: Save, content: GameContent = .shared) {
    let have = Set(save.critters)
    entries = content.critters.compactMap { critter in
      let levels: [LevelDefinition]
      let place: String
      if let id = critter.chapter {
        guard let chapter = content.chapters.first(where: { $0.id == id }) else { return nil }
        levels = chapter.levels
        place = chapter.name
      } else {
        levels = content.night
        place = "The Night Garden"
      }
      return Entry(critter: critter, place: place, found: levels.filter { have.contains($0.id) }.count, total: levels.count)
    }
  }
}

// MARK: - The story and the Field Journal (section 13)

public enum StoryMoment: Sendable { case play, result }

public enum Story {
  /// A page unlocks when its chapter's last level is lit, and stays unlocked once seen.
  static func isUnlocked(_ page: StoryPage, save: Save, content: GameContent) -> Bool {
    if page.chapter == 0 || save.seen.contains(page.id) { return true }
    guard let last = content.chapters.first(where: { $0.id == page.chapter })?.levels.last else { return false }
    return save.isLit(last)
  }

  /// The pages due now, unlocked and not yet seen. The prologue waits for Play.
  public static func due(save: Save, at moment: StoryMoment, content: GameContent = .shared) -> [StoryPage] {
    content.story.filter { page in
      !save.seen.contains(page.id) && isUnlocked(page, save: save, content: content) && (page.chapter != 0 || moment == .play)
    }
  }
}

public struct FieldJournal: Equatable, Sendable {
  public struct CreatureEntry: Equatable, Sendable, Identifiable {
    public var species: Species
    public var met: Bool
    public var place: String
    public var id: String { species.rawValue }
  }

  public struct PageEntry: Equatable, Sendable, Identifiable {
    public var page: StoryPage
    public var kicker: String
    /// The chapter whose last cavern opens it; nil for the prologue.
    public var place: String?
    public var unlocked: Bool
    public var id: String { page.id }
  }

  public var creatures: [CreatureEntry] = []
  public var pages: [PageEntry]
  public var met: Int { creatures.filter(\.met).count }

  public init(save: Save, content: GameContent = .shared) {
    for chapter in content.chapters {
      for level in chapter.levels {
        for species in level.species {
          let i = creatures.firstIndex { $0.species == species } ?? creatures.count
          if i == creatures.count { creatures.append(CreatureEntry(species: species, met: false, place: chapter.name)) }
          if save.isLit(level) { creatures[i].met = true }
        }
      }
    }
    pages = content.story.map { page in
      let chapter = content.chapters.first { $0.id == page.chapter }
      return PageEntry(
        page: page, kicker: chapter.map { "Chapter \($0.id): \($0.name)" } ?? "Prologue", place: chapter?.name,
        unlocked: Story.isUnlocked(page, save: save, content: content))
    }
  }

  public func hasMet(_ species: Species) -> Bool { creatures.contains { $0.species == species && $0.met } }
}

// MARK: - What's new (section 30)

public enum News {
  /// The newest note when the iOS app first shipped. That note and the older ones tell of changes no iOS player ever saw
  /// happen, so the app only knows the ones above it.
  static let shippedWith = "first-caverns"

  /// Newest first.
  public static let all: [NewsNote] = Array(GameContent.shared.news.prefix { $0.id != shippedWith })

  /// The notes not seen yet, at most three.
  public static func due(seen: [String]) -> [NewsNote] { Array(all.filter { !seen.contains($0.id) }.prefix(3)) }
}

// MARK: - Tester notes (section 33)

/// How a cavern went, counted on the phone and never sent.
public struct PlayNote: Codable, Equatable, Sendable {
  public enum Kind: Sendable { case visits, solves, undos, restarts, hints, seconds }
  /// A visit counts at most 30 minutes, so a phone left on the board does not skew it.
  static let visitMax = 30 * 60

  public var visits = 0
  public var solves = 0
  public var undos = 0
  public var restarts = 0
  public var hints = 0
  public var seconds = 0

  public init() {}

  public init(from decoder: Decoder) throws {
    let box = try decoder.container(keyedBy: CodingKeys.self)
    func count(_ key: CodingKeys) -> Int {
      let value = box.lossy(Double.self, key) ?? 0
      return value.isFinite && value > 0 && value < 1e9 ? Int(value) : 0
    }
    visits = count(.visits)
    solves = count(.solves)
    undos = count(.undos)
    restarts = count(.restarts)
    hints = count(.hints)
    seconds = count(.seconds)
  }

  mutating func add(_ kind: Kind, _ n: Int) {
    guard n > 0 else { return }
    switch kind {
    case .visits: visits += n
    case .solves: solves += n
    case .undos: undos += n
    case .restarts: restarts += n
    case .hints: hints += n
    case .seconds: seconds += min(n, Self.visitMax)
    }
  }
}

public struct AppVersion: Equatable, Sendable {
  public var version: String
  public var build: String

  public init(version: String, build: String) {
    self.version = version
    self.build = build
  }

  public var label: String { "Version \(version)\(build.isEmpty ? "" : ", build \(build)")" }
}

extension Save {
  public mutating func note(_ kind: PlayNote.Kind, _ n: Int = 1, level id: String) {
    guard n > 0, !id.isEmpty else { return }
    notes[id, default: PlayNote()].add(kind, n)
  }

  /// The report a tester copies: a header, then one line per cavern played, in map order.
  public func testerReport(version: AppVersion, day: Day, content: GameContent = .shared) -> String {
    func some(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }
    var lines = ["Glimmerdeep tester notes", version.label, day.key]
    for level in content.levels + content.night + content.daily {
      guard let n = notes[level.id] else { continue }
      var parts = [some(n.visits, "visit"), n.solves > 0 ? "lit \(some(n.solves, "time"))" : "not lit"]
      if let best = levels[level.id] { parts.append("best \(best.moves) (par \(level.par ?? 0))") }
      parts += [some(n.undos, "undo"), some(n.restarts, "restart"), some(n.hints, "hint")]
      parts.append(n.seconds < 60 ? "under 1 min" : "\((n.seconds + 30) / 60) min")
      lines.append("\(level.id) \(level.name): \(parts.joined(separator: ", "))")
    }
    return lines.joined(separator: "\n")
  }
}
