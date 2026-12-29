import Foundation
import Testing

@testable import GlimmerCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func lit(_ ids: [String], full: Bool = false, stars: Int = 1) -> Save {
  var save = Save()
  for id in ids { save.record(id, moves: 99, stars: stars) }
  save.shop.full = full
  return save
}

private func ids(chapter: Int, upTo n: Int = 19) -> [String] { (1...n).map { "\(chapter)-\($0)" } }

@Suite struct ShopTests {
  @Test func hintsAreFreeEveryTenMinutesThenCostGlimmer() {
    var shop = Shop()
    check(shop.hintLabel(now: now) == "free" && shop.payHint(now: now))
    #expect(shop.hintLabel(now: now) == "3 left")
    for _ in 0..<3 { check(shop.payHint(now: now)) }
    #expect(shop.hintLabel(now: now.addingTimeInterval(181)) == "in 7 min")
    check(!shop.payHint(now: now.addingTimeInterval(599)) && shop.glimmer == 0)
    check(shop.payHint(now: now.addingTimeInterval(600)))
    #expect(shop.hintCost(now: now.addingTimeInterval(-5000)) == .free, "a clock set back never locks hints away")
  }

  @Test func eachPurchasePaysOnce() {
    var shop = Shop()
    let jar = Purchase(product: "glimmer_10", token: "7")
    check(shop.settle([jar, jar]) == [.glimmerJar] && shop.glimmer == 13)
    check(shop.settle([jar]) == [] && shop.glimmer == 13)
    check(shop.settle([Purchase(product: "glimmer_10", token: "8")]) == [.glimmerJar] && shop.glimmer == 23)
    let full = Purchase(product: "full_expedition", token: "9")
    check(shop.settle([full]) == [.fullExpedition] && shop.full)
    check(shop.settle([full]) == [], "a restored purchase is not thanked for twice")
    check(shop.settle([Purchase(product: "other", token: "1"), Purchase(product: "glimmer_10", token: "")]) == [])
    shop.revokeFullExpedition()
    #expect(!shop.opens(chapter: 2) && shop.opens(chapter: 1))
  }

  @Test func chapterTwoIsOfferedAsTheNextPartOfTheStory() {
    #expect(StoryOffer(chapter: content.chapters[1], freeChapterLit: false, creatures: 6, caverns: 144) == nil)
    #expect(StoryOffer(chapter: nil, freeChapterLit: true, creatures: 6, caverns: 144) == nil)
    let offer = StoryOffer(chapter: content.chapters[1], freeChapterLit: true, creatures: 6, caverns: 144)
    #expect(offer?.text == "6 new creatures, 144 more caverns and the end of Wren's story. Pay once, keep it. No ads.")
    #expect(StoryOffer.button(price: "£4.99") == "Continue the expedition · £4.99")
    #expect(StoryOffer.thanks(chapter: content.chapters[1], freeChapterLit: true) == "Thank you! Whelk Grottos is open.")
  }
}

@Suite struct PathTests {
  private func isOpen(_ id: String, _ save: Save) -> Bool {
    content.level(id: id).map { Paths.isOpen($0, in: content.chapters, save: save) } ?? false
  }

  @Test func oneCavernAtATime() {
    #expect(isOpen("1-1", Save()) && !isOpen("1-2", Save()) && !isOpen("2-1", Save()))
    #expect(isOpen("1-2", lit(["1-1"])) && !isOpen("1-3", lit(["1-1"])))
    #expect(isOpen("2-1", lit(["1-19"])))
  }

  @Test func buyingOpensTheFirstCavernOfEveryChapter() {
    let owned = lit([], full: true)
    #expect((1...7).allSatisfy { isOpen("\($0)-1", owned) && !isOpen("\($0)-2", owned) })
  }

  @Test func theNightGardenWaitsForTheStoryAndTheMoss() throws {
    let first = content.night[0]
    #expect(Garden(save: lit(["7-19"])).note == "Opens when the story is done and you have 100 star moss. You have 1.")
    let done = lit((1...7).flatMap { ids(chapter: $0) }, full: true)
    #expect(Garden(save: done).isOpen && Garden(save: done).note.isEmpty)
    #expect(Garden.isOpen(first, save: done) && !Garden.isOpen(content.night[1], save: done))
    #expect(first.title == "Night Garden 1" && content.levels[0].title == "Level 1-1")
  }
}

@Suite struct SaveTests {
  @Test func aSaveComesBackAsItWas() throws {
    var save = lit(["1-1", "1-2"], full: true, stars: 2)
    save.seen = ["prologue"]
    save.findCritter(content.levels[0])
    _ = save.finishDaily(Day(number: 362), today: Day(number: 362), moves: 20, stars: 1)
    save.workshop = [Cavern(seed: 5).checked().cavern]
    save.settings.textSize = 1.5
    save.settings.hand = .left
    save.settings.talk = true
    save.note(.visits, level: "1-1")
    save.shop.paid = ["1"]
    save.revision = 12
    #expect(Save(json: try save.json()) == save)
  }

  @Test func damageCostsOnlyWhatIsDamaged() {
    let json = """
      {"levels":{"1-1":{"moves":5,"stars":9},"1-2":{"moves":"x","stars":1},"1-3":7,"1-4":{"moves":0,"stars":1}},
       "seen":["prologue",3,"prologue"],"critters":"no","shop":{"full":1,"glimmer":-4,"freeAt":"x","paid":["a","","a","b"]},
       "daily":{"2026-02-30":{"moves":5,"stars":1},"2026-02-28":{"moves":5,"stars":0}},
       "workshop":[{"seed":1,"map":["##","##"]},{"seed":2,"map":["###","#W#","#G#"],"check":"lit"}],
       "notes":{"1-1":{"visits":2.9,"undos":"many"}},
       "settings":{"sound":false,"textSize":3,"motion":"wild","hand":"left","lantern":"neon"},"rev":-3}
      """
    let save = Save(json: Data(json.utf8))
    #expect(save.levels == ["1-1": LevelRecord(moves: 5, stars: 3)])
    #expect(save.seen == ["prologue"] && save.critters.isEmpty)
    #expect(!save.shop.full && save.shop.glimmer == 0 && save.shop.freeAt == 0 && save.shop.paid == ["a", "b"])
    #expect(save.daily == ["2026-02-28": LevelRecord(moves: 5, stars: 1)])
    #expect(save.workshop.count == 1 && save.workshop.first?.check == nil)
    #expect(save.notes["1-1"]?.visits == 2 && save.notes["1-1"]?.undos == 0)
    #expect(!save.settings.sound && save.settings.textSize == 1 && save.settings.motion == .system && save.settings.hand == .left)
    #expect(save.settings.lantern == "tallow" && save.revision == 0)
    #expect(Save(json: Data("nonsense".utf8)) == Save() && Save(json: nil) == Save())
  }

  @Test func resetKeepsWhatWasBoughtAndMade() {
    var save = lit(["1-1"], full: true)
    save.workshop = [Cavern(seed: 1)]
    save.settings.sound = false
    save.clearProgress()
    #expect(save.levels.isEmpty && save.shop.full && save.workshop.count == 1 && !save.settings.sound)
  }

  @Test func theBestOfEveryAttemptIsKept() {
    var save = Save()
    save.record("1-1", moves: 9, stars: 3)
    check(save.record("1-1", moves: 7, stars: 1) == LevelRecord(moves: 7, stars: 3))
  }
}

@Suite struct CollectionTests {
  @Test func aFoundCritterEarnsItsMossAtOnce() {
    var save = Save()
    save.record("1-1", moves: 5, stars: 2)
    save.record("1-2", moves: 50, stars: 1)
    check(save.findCritter(content.levels[0]) && !save.findCritter(content.levels[0]))
    save.findCritter(content.levels[1])
    #expect(save.levels["1-1"]?.stars == 3 && save.levels["1-2"]?.stars == 2)
    let journal = CritterJournal(save: save)
    #expect(journal.found == 2 && journal.total == 163 && journal.entries.count == 8)
    #expect(journal.entries[0].note != nil && journal.entries[0].lore == nil && journal.entries[1].note == nil)
  }

  @Test func lanternsUnlockWithStarMoss() {
    var save = lit(ids(chapter: 1, upTo: 10), stars: 3)
    save.settings.lantern = "mossglow"
    #expect(save.starMoss == 30 && save.lanternInUse.id == "mossglow")
    save.settings.lantern = "emberrose"
    #expect(save.lanternInUse.id == "tallow")
  }

  @Test func storyPagesComeDueInOrder() {
    #expect(Story.due(save: Save(), at: .play).map(\.id) == ["prologue"])
    #expect(Story.due(save: Save(), at: .result).isEmpty)
    var save = lit(["1-19"])
    #expect(Story.due(save: save, at: .result).map(\.id) == ["ch1"])
    save.seen = ["prologue", "ch1"]
    #expect(Story.due(save: save, at: .play).isEmpty)
    let journal = FieldJournal(save: lit(["1-1"]))
    #expect(journal.creatures.map(\.species) == Species.allCases && journal.met == 1 && journal.hasMet(.moth))
    #expect(journal.pages.count == 8 && journal.pages.filter(\.unlocked).count == 1)
  }

  @Test func theDailyGlimmerPaysOnceAndOnlyOnItsDay() throws {
    let today = try #require(Day("2026-12-29"))
    var save = Save()
    check(save.finishDaily(today, today: today, moves: 20, stars: 1).glimmer == 1 && save.shop.glimmer == 4)
    check(save.finishDaily(today, today: today, moves: 18, stars: 1).glimmer == 0)
    check(save.finishDaily(today.adding(-1), today: today, moves: 18, stars: 1).glimmer == 0)
    #expect(Daily.isOpen(today, today: today, shop: save.shop) && !Daily.isOpen(today.adding(-1), today: today, shop: save.shop))
    save.shop.full = true
    #expect(Daily.isOpen(today.adding(-6), today: today, shop: save.shop))
    #expect(!Daily.isOpen(today.adding(-7), today: today, shop: save.shop) && !Daily.isOpen(today.adding(1), today: today, shop: save.shop))
    #expect(Daily.week(today: today).map(\.shortLabel).last == "29 Dec" && Daily.week(today: today).count == 7)
  }

  @Test func aNewPlayerSeesNoOldNews() {
    #expect(News.due(seen: Save().news).isEmpty)
    #expect(content.news.contains { $0.id == News.shippedWith }, "the note the app shipped with is gone from src/ui/news.js")
  }

  @Test func testerNotesReadLikeTheWebGames() {
    var save = Save()
    save.record("1-4", moves: 17, stars: 1)
    for _ in 0..<3 { save.note(.visits, level: "1-4") }
    save.note(.solves, 2, level: "1-4")
    save.note(.undos, 12, level: "1-4")
    save.note(.hints, level: "1-4")
    save.note(.seconds, 99_999, level: "1-4")
    let par = content.level(id: "1-4")?.par ?? 0
    let name = content.level(id: "1-4")?.name ?? ""
    #expect(save.testerReport(version: AppVersion(version: "1.0", build: "12"), day: Day(number: 0)) == """
      Glimmerdeep tester notes
      Version 1.0, build 12
      2026-01-01
      1-4 \(name): 3 visits, lit 2 times, best 17 (par \(par)), 12 undos, 0 restarts, 1 hint, 30 min
      """)
  }

  @Test func brambleComesAlongAfterTheFirstCavern() throws {
    var save = Save()
    #expect(!Bramble.isShown(save))
    save.record("1-1", moves: 5, stars: 1)
    #expect(Bramble.isShown(save))
    save.settings.bramble = false
    #expect(!Bramble.isShown(save))
    let start = try GameState(content.levels[0])
    #expect(Bramble.reaction(to: try start.playing("E")) == .happy)
    #expect(Bramble.reaction(to: try start.playing("EE")) == nil)
    #expect(Bramble.reaction(to: try start.playing("EEEEE")) == .cheer)
    for kind in [Bramble.Pose.cheer, .happy, .shiver] { #expect(Bramble.pose(kind, 1, still: false).scale == 1) }
  }
}

@Suite struct WorkshopTests {
  @Test func paintingTurnsMovesAndProtects() throws {
    let cavern = Cavern(seed: 0)
    #expect(cavern.name == "Mossy Hollow" && cavern.sizeLabel == "7 by 7" && cavern.checkLabel == "Not checked")
    let east = try #require(cavern.painting(.stumpcap, at: Tile(2, 2))?.painting(.stumpcap, at: Tile(2, 2)))
    #expect(Array(east.map[2])[2] == ">")
    #expect(east.painting(.stumpcap, at: Tile(2, 2), turning: false) == nil)
    let moved = try #require(cavern.painting(.wren, at: Tile(2, 2)))
    #expect(moved.map.joined().filter { $0 == "W" }.count == 1)
    #expect(moved.painting(.wall, at: Tile(2, 2)) == nil && cavern.painting(.wall, at: Tile(0, 0)) == nil)
    #expect(cavern.painting(.wall, at: Tile(9, 0)) == nil)
  }

  @Test func sizesKeepTheirLimitsAndWhatMatters() throws {
    let cavern = Cavern(seed: 0)
    #expect(cavern.resized(width: 3, height: 0) == nil)
    #expect(try #require(cavern.resized(width: 1, height: 1)).sizeLabel == "8 by 8")
    let narrow = try #require(cavern.resized(width: -1, height: 0))
    #expect(narrow.resized(width: -1, height: 0) == nil, "the Glowbud is in the last column")
  }

  @Test func checkingPlayingAndSharing() throws {
    let checked = Cavern(seed: 9).checked()
    #expect(checked.cavern.canShare && checked.cavern.checkLabel.hasPrefix("Lights in"))
    let code = try #require(ShareCode.encode(checked.cavern))
    let level = try Workshop.play(code: code).get()
    #expect(level.title == "Shared cavern" && level.par == checked.cavern.par)
    var cheat = checked.cavern
    cheat.par = 1
    #expect(Workshop.play(code: try #require(ShareCode.encode(cheat))) == .failure(.init(why: Workshop.notAtPar)))
    #expect(checked.cavern.painting(.puddle, at: Tile(1, 1))?.check == nil)
  }

  @Test func toolsAppearWithTheCreaturesYouHaveMet() {
    #expect(Workshop.met(Save()).tools == [.floor, .wall, .puddle, .bud, .wren, .lantern])
    #expect(Workshop.met(lit(["1-1"])).tools.contains(.moth))
    #expect(Workshop.isOpen(lit(["1-19"])) && !Workshop.isOpen(lit(["1-18"])))
    #expect(Workshop.nextSeed([Cavern(seed: 1023)], r: 1) == 0)
  }
}

@Suite struct NextTests {
  private func title(_ next: NextUp?) -> String? { next.map { "\($0.label)/\($0.detail)" } }
  private let free = ids(chapter: 1)

  @Test func theFirstOpenCavernNotLit() {
    #expect(title(NextUp(save: Save())) == "Start/Level 1-1, \(content.levels[0].name)")
    #expect(title(NextUp(save: lit(["1-1"]))) == "Continue/Level 1-2, \(content.levels[1].name)")
    #expect(title(NextUp(save: lit(free, full: true))) == "Continue/Level 2-1, \(content.chapters[1].levels[0].name)")
    #expect(title(NextUp(save: lit(["1-1"], full: true))) == "Continue/Level 1-2, \(content.levels[1].name)")
  }

  @Test func thenTheChapterToUnlock() {
    #expect(title(NextUp(save: lit(free))) == "Follow the story/Next: Whelk Grottos")
    #expect(NextUp(save: lit(free)) == .chapter(content.chapters[1]))
  }

  @Test func thenTheNightGardenAndThenNothing() {
    let story = content.levels.map(\.id)
    #expect(NextUp(save: lit(story, full: true)) == .level(content.night[0], isFirst: false), "133 star moss is enough")
    #expect(NextUp(save: lit(story + content.night.map(\.id), full: true)) == nil)
  }

  @Test func theFirstLaunchAndTheDailyCard() {
    #expect(Save().isFirstLaunch && !Save().showsDaily)
    #expect(!lit(["1-1"]).isFirstLaunch && !lit(["1-1", "1-2"]).showsDaily)
    #expect(lit(["1-1", "1-2", "1-3"]).showsDaily && lit([], full: true).showsDaily)
    var daily = Save()
    daily.daily["2026-12-29"] = LevelRecord(moves: 9, stars: 1)
    #expect(!daily.isFirstLaunch && daily.showsDaily)
  }
}
