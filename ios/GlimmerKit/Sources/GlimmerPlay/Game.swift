import Foundation
import GlimmerArt
import GlimmerCore

/// The whole game apart from its drawing: which screen shows, what each button does, and the save. The twin of
/// src/game.js. The app draws it and lends it a phone (`Device`) and a store (`Storefront`).
@MainActor
public final class Game: ObservableObject {
  public enum Screen: Equatable, Sendable { case title, map, story, journal, level, workshop, editor }

  /// What lies over the screen, one at a time.
  public enum Sheet: Equatable, Sendable {
    case card(Card)
    case result
    case shop, comfort, lanterns, news, about
    case size, share(String), code
    /// The board in words.
    case talk([String])
    /// "Rub out every star moss?"
    case reset
  }

  /// Where the map should scroll to when it opens.
  public enum MapSpot: Equatable, Sendable {
    case top
    case level(String)
    case chapter(Int)
  }

  public enum JournalTab: String, CaseIterable, Sendable { case creatures, critters, story }

  /// Story pages read as one little book.
  public struct Book: Equatable, Sendable {
    public var pages: [StoryPage]
    public var index = 0
    /// Opened again from the Journal.
    public var isReading = false
    public var page: StoryPage { pages[index] }
    public var isLast: Bool { index == pages.count - 1 }
  }

  public nonisolated static let dailyAccent = "#F2C46D"
  public nonisolated static let gardenAccent = "#7FA8FF"
  static let newsShown = 6

  public let content: GameContent
  public let version: AppVersion
  let device: any Device

  @Published public internal(set) var save: Save
  @Published public internal(set) var screen = Screen.title
  @Published public internal(set) var sheet: Sheet?
  @Published public private(set) var level: LevelPlay?
  @Published public private(set) var book: Book?
  @Published public var journalTab = JournalTab.creatures
  @Published public private(set) var mapSpot = MapSpot.top
  @Published public private(set) var news: [NewsNote] = []
  /// The phone's own Reduce Motion switch.
  @Published public private(set) var phoneIsStill = false

  // the store
  @Published public internal(set) var isBuying = false
  @Published public internal(set) var shopNote = ""
  @Published public internal(set) var shopReason = ShopReason.none
  public internal(set) weak var store: (any Storefront)?

  // the Workshop
  @Published public internal(set) var editing: Editing?
  @Published public internal(set) var isChecking = false
  @Published public internal(set) var codeProblem: String?
  @Published public internal(set) var sizeProblem: String?
  @Published public internal(set) var deleteIsArmed = false
  var stroke: Stroke?

  private var afterBook: (() -> Void)?
  private var isSpeaking = false
  private var visit: Visit?
  private var notesAreNew = false

  public init(save: Save = Save(), device: any Device, version: AppVersion = AppVersion(version: "", build: ""), content: GameContent = .shared) {
    self.save = save
    self.device = device
    self.version = version
    self.content = content
    device.isMuted = !save.settings.sound
  }

  // MARK: The save

  /// Changes the save and writes it down.
  func change(_ edit: (inout Save) -> Void) {
    edit(&save)
    save.revision += 1
    notesAreNew = false
    device.keep(save)
  }

  public var today: Day { Day(device.now) }

  public func set<Value>(_ setting: WritableKeyPath<Settings, Value>, to value: Value) {
    change { $0.settings[keyPath: setting] = value }
    settingsChanged()
    device.play(.ui)
  }

  public func toggle(_ setting: WritableKeyPath<Settings, Bool>) { set(setting, to: !save.settings[keyPath: setting]) }

  private func settingsChanged() {
    device.isMuted = !save.settings.sound
    level?.settingsChanged()
  }

  /// Motion holds still, by the player's choice or the phone's.
  public var isStill: Bool { save.settings.reducesMotion(system: phoneIsStill) }

  public func phoneChanged(isStill: Bool) {
    guard phoneIsStill != isStill else { return }
    phoneIsStill = isStill
    level?.settingsChanged()
  }

  // MARK: Screens

  private func show(_ next: Screen) {
    if next != .level {
      endVisit()
      if isSpeaking { hush() }
    }
    screen = next
  }

  private func leaveLevel() {
    closeSheet()
    level?.leave()
    level = nil
  }

  public func showTitle() {
    leaveLevel()
    show(.title)
  }

  public var titleProgress: String? {
    let lit = content.levels.filter(save.isLit).count
    return lit > 0 ? "\(lit) of \(content.levels.count) caverns lit" : nil
  }

  public func showMap() { showMap(at: .top) }

  private func showMap(at spot: MapSpot) {
    leaveLevel()
    editing = nil
    mapSpot = spot
    show(.map)
  }

  /// Back from a cavern: the map with the next one in view.
  private func showMapAtNext() {
    switch nextUp {
    case .level(let next, _): showMap(at: .level(next.id))
    case .chapter(let chapter): showMap(at: .chapter(chapter.id))
    case nil: showMap()
    }
  }

  public var nextUp: NextUp? { NextUp(save: save, content: content) }

  /// The map's Continue button.
  public func goOn() {
    switch nextUp {
    case .level(let next, _):
      device.play(.ui)
      open(next)
    case .chapter(let chapter):
      device.play(.ui)
      openShop(.chapter(chapter))
    case nil: break
    }
  }

  /// Play on the title: story pages that are due, then the map; the first time straight into the first cavern.
  public func startPlaying() {
    device.play(.ui)
    let due = Story.due(save: save, at: .play, content: content)
    let isPrologue = due.contains { $0.chapter == 0 }
    openBook(due) { [weak self] in
      guard let self else { return }
      if isPrologue, save.isFirstLaunch {
        open(content.levels[0])
      } else {
        showMap()
        openNews(News.due(seen: save.news))
      }
    }
  }

  // MARK: The map

  /// Open to play: bought when it must be, and its turn has come.
  public func isOpen(_ level: LevelDefinition) -> Bool {
    if content.night.contains(where: { $0.id == level.id }) { return save.shop.full && Garden.isOpen(level, save: save, content: content) }
    guard let chapter = content.chapter(of: level) else { return true }
    return save.shop.opens(chapter: chapter.id) && Paths.isOpen(level, in: content.chapters, save: save)
  }

  public func tapLevel(_ level: LevelDefinition) {
    let chapter = content.chapter(of: level)
    if isOpen(level) {
      device.play(.ui)
      open(level)
    } else if let chapter, !save.shop.opens(chapter: chapter.id) {
      openShop(from: .chapter(chapter))
    } else if chapter == nil, !save.shop.full {
      openShop(from: .garden)
    } else {
      device.play(.blocked)
    }
  }

  /// The Store button, or an Unlock button on the map.
  public func openShop(from reason: ShopReason = .none) {
    device.play(.ui)
    openShop(reason)
  }

  public func openDaily(_ day: Day) {
    guard Daily.isOpen(day, today: today, shop: save.shop) else { return openShop(from: .archive) }
    guard let level = Daily.level(content.daily, on: day) else { return }
    device.play(.ui)
    open(level, day: day)
  }

  public func askReset() {
    device.play(.ui)
    sheet = sheet == .reset ? nil : .reset
  }

  public func reset() {
    change { $0.clearProgress() }
    closeSheet()
    device.play(.restart)
    mapSpot = .top
  }

  // MARK: Playing

  @discardableResult
  func open(_ definition: LevelDefinition, day: Day? = nil, origin: LevelPlay.Origin = .map) -> Bool {
    guard let next = try? LevelPlay(definition, day: day, origin: origin, game: self) else { return false }
    leaveLevel()
    endVisit()
    device.startLevel()
    level = next
    show(.level)
    startVisit(definition, counts: origin == .map)
    say("\(next.kicker): \(definition.name). \(next.words.joined(separator: " "))")
    next.openTutorialCard()
    openDailyCard(next)
    return true
  }

  /// A daily cavern not lit yet opens the rule card of the first creature in it not met in the chapters.
  private func openDailyCard(_ play: LevelPlay) {
    guard let day = play.day, save.daily[day.key] == nil, sheet == nil else { return }
    let journal = FieldJournal(save: save, content: content)
    if let unmet = play.level.species.first(where: { !journal.hasMet($0) && content.cards[$0.rawValue] != nil }) {
      play.openCard(unmet.rawValue)
    }
  }

  func next(after level: LevelDefinition) -> LevelDefinition? {
    for list in [content.night, content.levels] {
      if let i = list.firstIndex(where: { $0.id == level.id }) { return i + 1 < list.count ? list[i + 1] : nil }
    }
    return nil
  }

  /// Whether the result offers a next cavern.
  public var hasNext: Bool { level.map { $0.isRecorded && $0.day == nil && next(after: $0.level) != nil } ?? false }

  public func playNext() {
    guard let level, let next = next(after: level.level) else { return }
    device.play(.ui)
    if let chapter = content.chapter(of: next), !save.shop.opens(chapter: chapter.id) {
      // the end of the free chapter: its story page, then the map with the store open
      return leaveResult { [weak self] in
        self?.showMapAtNext()
        self?.openShop(.chapter(chapter))
      }
    }
    leaveResult { [weak self] in self?.open(next) }
  }

  public func replay() {
    guard let level else { return }
    device.play(.ui)
    open(level.level, day: level.day, origin: level.origin)
  }

  public var backLabel: String {
    switch level?.origin {
    case .editor: "Back to the editor"
    case .workshop: "Back to the Workshop"
    default: "Back to map"
    }
  }

  public func leaveCavern() {
    device.play(.ui)
    if sheet == .result { leaveResult { [weak self] in self?.backFromLevel() } } else { backFromLevel() }
  }

  private func backFromLevel() {
    switch level?.origin {
    case .editor where cavern != nil: showEditor()
    case .editor, .workshop: showWorkshop()
    default: showMapAtNext()
    }
  }

  /// Leaves a result toward `then`, by way of any story pages that are due.
  private func leaveResult(_ then: @escaping () -> Void) {
    let due = Story.due(save: save, at: .result, content: content)
    if !due.isEmpty { leaveLevel() }
    openBook(due, then: then)
  }

  /// Describe: the whole board in a sheet, a sentence a line, and spoken.
  public func describe() {
    guard let level, !level.isCelebrating else { return }
    device.play(.ui)
    level.cancelWalk()
    closeSheet()
    let words = level.words
    sheet = .talk(words)
    speak(words.joined(separator: " "))
  }

  // MARK: Board talk

  /// A line for VoiceOver, and for the voice when Board talk is on.
  func say(_ line: String) {
    guard !line.isEmpty else { return }
    device.announce(line)
    if save.settings.talk { speak(line) }
  }

  private func speak(_ words: String) {
    isSpeaking = true
    device.speak(words)
  }

  private func hush() {
    isSpeaking = false
    device.hush()
  }

  public func setTalk(_ isOn: Bool) {
    set(\.talk, to: isOn)
    if isOn { speak("Board talk is on.") } else { hush() }
  }

  // MARK: The story and the Journal

  private func openBook(_ pages: [StoryPage], isReading: Bool = false, then: @escaping () -> Void) {
    guard !pages.isEmpty else { return then() }
    book = Book(pages: pages, isReading: isReading)
    afterBook = then
    show(.story)
    turnedPage()
  }

  private func turnedPage() {
    guard let book else { return }
    if !book.isReading, !save.seen.contains(book.page.id) { change { $0.seen.append(book.page.id) } }
    device.play(.page)
  }

  public func nextPage() {
    guard let now = book else { return }
    if now.isLast { return closeBook() }
    book?.index += 1
    turnedPage()
  }

  /// Pages it did not reach count as seen too; they stay in the Journal.
  func closeBook() {
    guard let done = book else { return }
    book = nil
    let unseen = done.pages.map(\.id).filter { !save.seen.contains($0) }
    if !done.isReading, !unseen.isEmpty { change { $0.seen += unseen } }
    let then = afterBook
    afterBook = nil
    then?()
  }

  public var pageButton: String {
    guard let book else { return "" }
    if book.isReading { return "Back to journal" }
    if !book.isLast { return "Next page" }
    return book.page.chapter == 0 && save.isFirstLaunch ? "Light the lantern" : "Continue"
  }

  public func openJournal(_ tab: JournalTab = .creatures) {
    device.play(.ui)
    showJournal(tab)
  }

  private func showJournal(_ tab: JournalTab) {
    leaveLevel()
    journalTab = tab
    show(.journal)
  }

  public func showTab(_ tab: JournalTab) {
    device.play(.ui)
    journalTab = tab
  }

  public func read(_ page: StoryPage) {
    device.play(.ui)
    openBook([page], isReading: true) { [weak self] in self?.showJournal(.story) }
  }

  // MARK: Sheets

  public func openSheet(_ next: Sheet) {
    device.play(.ui)
    closeSheet()
    sheet = next
  }

  /// The button on a sheet, or a tap beside it.
  public func dismissSheet() {
    guard sheet != .result else { return }
    device.play(.ui)
    closeSheet()
  }

  func closeSheet() {
    guard let was = sheet else { return }
    sheet = nil
    switch was {
    case .card: level?.cardClosed()
    case .talk: hush()
    case .news:
      let unseen = News.all.map(\.id).filter { !save.news.contains($0) }
      if !unseen.isEmpty { change { $0.news += unseen } }
    default: break
    }
  }

  public func openNews() { openNews(Array(News.all.prefix(Self.newsShown))) }

  private func openNews(_ notes: [NewsNote]) {
    guard !notes.isEmpty else { return }
    news = notes
    sheet = .news
  }

  public func choose(_ style: LanternStyle) {
    guard save.unlocks(style) else { return device.play(.blocked) }
    change { $0.settings.lantern = style.id }
    level?.settingsChanged()
    device.play(.plant)
  }

  // MARK: Tester notes

  private struct Visit {
    var level: String
    /// nil while the app is away.
    var since: Date?
    var counted = 0
  }

  private static let visitMost = 30 * 60

  func note(_ kind: PlayNote.Kind) {
    guard let visit else { return }
    save.note(kind, level: visit.level)
    notesAreNew = true
  }

  private func startVisit(_ level: LevelDefinition, counts: Bool) {
    guard counts else { return }
    visit = Visit(level: level.id, since: device.now)
    note(.visits)
  }

  private func stopClock() {
    guard var now = visit, let since = now.since else { return }
    let seconds = min(Int(device.now.timeIntervalSince(since)), Self.visitMost - now.counted)
    now.since = nil
    if seconds >= 1 {
      save.note(.seconds, seconds, level: now.level)
      now.counted += seconds
      notesAreNew = true
    }
    visit = now
  }

  private func endVisit() {
    stopClock()
    visit = nil
    writeNotes()
  }

  private func writeNotes() { if notesAreNew { change { _ in } } }

  public var cavernsPlayed: Int {
    (content.levels + content.night + content.daily).filter { save.notes[$0.id] != nil }.count
  }

  public var testerReport: String { save.testerReport(version: version, day: today, content: content) }

  public func copyTesterNotes() {
    device.copy(testerReport)
    device.play(.ui)
  }

  /// The app went away or came back.
  public func setActive(_ isActive: Bool) {
    if isActive {
      if visit != nil, visit?.since == nil { visit?.since = device.now }
    } else {
      stopClock()
      writeNotes()
      level?.endTouch()
    }
  }

  // MARK: A keyboard

  public enum Command: Equatable, Sendable { case act(Action), undo, restart, hint, sketch, back, enter }

  /// True when the key did something.
  @discardableResult
  public func handle(_ command: Command) -> Bool {
    if command == .back { return back() }
    if screen == .title, sheet == nil, command == .enter || command == .act(.lantern) {
      startPlaying()
      return true
    }
    if screen == .story, command == .enter || command == .act(.lantern) {
      nextPage()
      return true
    }
    guard screen == .level, let level else { return false }
    switch sheet {
    case .card:
      dismissSheet()
      return true
    case .result:
      switch command {
      case .restart: replay()
      case .undo: level.undo()
      case .enter: hasNext ? playNext() : replay()
      default: return false
      }
      return true
    case nil: break
    default: return false
    }
    switch command {
    case .act(let action): level.ask(action)
    case .undo: level.undo()
    case .restart: level.restart()
    case .hint: level.requestHint()
    case .sketch: level.sketchCritter()
    case .back, .enter: return false
    }
    return true
  }

  /// Escape: closes what is on top, else goes back a screen.
  @discardableResult
  private func back() -> Bool {
    switch (screen, sheet) {
    case (.story, _): closeBook()
    case (_, .result): leaveCavern()
    case (_, .some): dismissSheet()
    case (.level, _): leaveCavern()
    case (.editor, _):
      device.play(.ui)
      showWorkshop()
    case (.journal, _), (.workshop, _):
      device.play(.ui)
      showMap()
    case (.map, _):
      device.play(.ui)
      showTitle()
    case (.title, _): return false
    }
    return true
  }

  /// The round button at the top left of the Journal, the Workshop and the editor.
  public func goBack() { back() }
}

// MARK: - What the Workshop shares with the screens above

extension Game {
  func showWorkshop() {
    leaveLevel()
    editing = nil
    show(.workshop)
  }

  func showEditor() {
    leaveLevel()
    show(.editor)
  }
}
