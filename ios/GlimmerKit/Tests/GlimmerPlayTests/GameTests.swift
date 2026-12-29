import Foundation
import GlimmerArt
import GlimmerCore
import Testing

@testable import GlimmerPlay

private let content = GameContent.shared

@MainActor @Suite struct GameTests {
  // MARK: The store

  @Test func theEndOfTheFreeChapterTellsTheStoryThenOffersChapterTwo() async {
    var save = Bench.lit(Array(content.chapters[0].levels.dropLast()))
    save.seen = ["prologue"]
    let bench = Bench(save)
    let game = bench.game
    game.open(content.chapters[0].levels[18])
    if game.sheet != nil { game.dismissSheet() }
    bench.solve()
    #expect(game.sheet == .result)
    game.playNext()
    #expect(game.screen == .story && game.book?.page.chapter == 1)
    game.nextPage()
    #expect(game.screen == .map && game.mapSpot == .chapter(2) && game.sheet == .shop)
    #expect(game.storyOffer?.title == "Follow the Gloam deeper" && game.fullButton == "Continue the expedition · £4.99")
    #expect(game.fullText.hasPrefix("6 new creatures, 144 more caverns"))

    bench.store.outcome = .cancelled
    await game.tapFull()
    #expect(!game.save.shop.full && game.shopNote.isEmpty)
    bench.store.outcome = .pending
    await game.tapFull()
    #expect(game.shopNote == "Payment pending. You will get it as soon as it clears.")
    let full = Purchase(product: "full_expedition", token: "42")
    bench.store.outcome = .bought([full])
    await game.tapFull()
    #expect(game.save.shop.full && bench.store.finished == [full] && bench.device.kept.last?.shop.full == true)
    #expect(game.shopNote == "Thank you! Whelk Grottos is open." && game.fullButton == "Enter chapter 2")
    await game.tapFull()
    #expect(game.screen == .level && bench.level.level.id == "2-1")
  }

  @Test func aJarAddsGlimmerAndRestoreFindsOldPurchases() async {
    let bench = Bench()
    let game = bench.game
    game.showMap()
    game.openShop()
    #expect(game.shopWhy == nil && game.storyOffer == nil && game.fullButton == "£4.99")
    #expect(game.fullText == "Chapters 2 to 7 and the Night Garden: 144 more caverns and the rest of Wren's story. One payment, no ads.")
    #expect(game.jarText == "10 instant hints. You have 3 Glimmer, and a free hint is ready now.")
    bench.store.outcome = .bought([Purchase(product: "glimmer_10", token: "1")])
    await game.buy(.glimmerJar)
    #expect(game.save.shop.glimmer == 13 && game.shopNote == "Thank you! 10 Glimmer added.")
    await game.restorePurchases()
    #expect(game.shopNote == "Nothing new to restore.")
    bench.store.bought = [Purchase(product: "full_expedition", token: "2")]
    await game.restorePurchases()
    #expect(game.shopNote == "Purchases restored." && game.fullButton == "Owned" && !game.canTapFull)
    bench.store.isOffline = true
    await game.restorePurchases()
    #expect(game.shopNote == "Could not reach the store. Try again later.")
    game.revokeFullExpedition()
    #expect(!game.isOpen(content.level(id: "2-1")!))
  }

  @Test func lockedCavernsSayWhatOpensThem() {
    let bench = Bench()
    let game = bench.game
    game.showMap()
    game.tapLevel(content.level(id: "1-2")!)
    #expect(game.screen == .map && game.sheet == nil && bench.device.sounds.last == .blocked)
    game.tapLevel(content.level(id: "3-1")!)
    #expect(game.sheet == .shop && game.shopWhy == "Chapter 3, \(content.chapters[2].name), is part of the Full Expedition.")
    game.tapLevel(content.night[0])
    #expect(game.shopWhy == "The Night Garden is part of the Full Expedition.")
    game.openDaily(game.today.adding(-2))
    #expect(game.shopWhy == "The Daily Glimmer archive is part of the Full Expedition.")
    game.tapLevel(content.level(id: "1-1")!)
    #expect(game.screen == .level && game.sheet == nil)
  }

  // MARK: The Daily Glimmer

  @Test func todaysCavernPaysOnce() {
    var save = Bench.lit(content.levels)
    save.shop.full = true
    let bench = Bench(save)
    let game = bench.game
    game.openDaily(game.today)
    #expect(bench.level.kicker == "Daily Glimmer, \(game.today.shortLabel)" && game.sheet == nil)
    bench.solve()
    #expect(bench.level.resultNote == "+1 Glimmer for lighting today's cavern." && !game.hasNext)
    #expect(game.save.shop.glimmer == 4 && game.save.daily[game.today.key] != nil)
    game.replay()
    bench.solve()
    #expect(game.save.shop.glimmer == 4 && bench.level.resultNote?.hasPrefix("Your best:") == true)
    game.openDaily(game.today.adding(-3))
    #expect(bench.level.day == game.today.adding(-3))
  }

  @Test func aDailyCavernIntroducesACreatureNotMetYet() throws {
    let bench = Bench()
    let day = try #require((0..<60).lazy.map { bench.game.today.adding($0) }.first { Daily.level(content.daily, on: $0)?.species.isEmpty == false })
    bench.game.open(Daily.level(content.daily, on: day)!, day: day)
    guard case .card(let card) = bench.game.sheet else {
      Issue.record("no card")
      return
    }
    #expect(content.cards[card.kind]?.title == card.title)
  }

  // MARK: The Journal, the map and settings

  @Test func theJournalReadsPagesAgain() {
    let bench = Bench(Bench.lit(content.chapters[0].levels))
    let game = bench.game
    game.openJournal()
    #expect(game.screen == .journal && game.journalTab == .creatures)
    game.read(content.story[0])
    #expect(game.screen == .story && game.pageButton == "Back to journal")
    game.nextPage()
    #expect(game.screen == .journal && game.journalTab == .story)
    game.goBack()
    #expect(game.screen == .map)
    game.goBack()
    #expect(game.screen == .title && game.titleProgress == "19 of 133 caverns lit")
  }

  @Test func resetKeepsWhatWasBought() {
    var save = Bench.lit(content.levels)
    save.shop.full = true
    save.shop.glimmer = 7
    let bench = Bench(save)
    bench.game.showMap()
    bench.game.askReset()
    #expect(bench.game.sheet == .reset)
    bench.game.reset()
    #expect(bench.game.sheet == nil && bench.game.save.levels.isEmpty && bench.game.save.shop.full && bench.game.save.shop.glimmer == 7)
    #expect(bench.game.nextUp?.label == "Start")
  }

  @Test func settingsReachTheBoardAtOnceAndAreKept() {
    let bench = Bench(Bench.lit([content.levels[0]]))
    let game = bench.game
    game.open(content.levels[1])
    #expect(bench.level.stage.brambleFlies)
    game.toggle(\.contrast)
    game.toggle(\.bramble)
    game.set(\.motion, to: .reduced)
    #expect(bench.level.stage.highContrast && bench.level.stage.reduced && !bench.level.stage.brambleFlies)
    game.set(\.motion, to: .system)
    #expect(!bench.level.stage.reduced)
    game.phoneChanged(isStill: true)
    #expect(bench.level.stage.reduced)
    game.toggle(\.sound)
    #expect(bench.device.isMuted && bench.device.kept.last?.settings.sound == false)
    #expect(bench.device.kept.last!.revision == bench.device.kept.count)
  }

  @Test func aLanternStyleIsEarned() {
    let bench = Bench(Bench.lit(Array(content.levels.prefix(12))))
    let open = content.lanterns.last { bench.game.save.unlocks($0) }!
    let shut = content.lanterns.first { !bench.game.save.unlocks($0) }!
    bench.game.choose(shut)
    #expect(bench.device.sounds.last == .blocked && bench.game.save.settings.lantern == "tallow")
    bench.game.choose(open)
    #expect(bench.game.save.lanternInUse == open)
  }

  @Test func testerNotesCountTimeOnlyWhileTheAppIsOpen() {
    let bench = Bench()
    bench.game.open(content.levels[0])
    bench.device.pass(40)
    bench.game.setActive(false)
    bench.device.pass(1000)
    bench.game.setActive(true)
    bench.device.pass(50)
    bench.game.leaveCavern()
    #expect(bench.device.kept.last?.notes["1-1"]?.seconds == 90 && bench.game.cavernsPlayed == 1)
    bench.game.copyTesterNotes()
    #expect(bench.device.copied?.contains("1-1 \(content.levels[0].name): 1 visit, not lit") == true)
  }

  @Test func aKeyboardPlaysTheWholeGame() {
    let bench = Bench()
    let game = bench.game
    game.handle(.enter)
    game.handle(.enter)
    #expect(game.screen == .level)
    for move in Solver.solve(bench.level.session.state).moves {
      game.handle(.act(move))
      bench.settle()
    }
    bench.settle()
    #expect(game.sheet == .result)
    game.handle(.enter)
    #expect(bench.level.level.id == "1-2")
    game.handle(.back)
    #expect(game.screen == .map)
    game.handle(.back)
    #expect(game.screen == .title && !game.handle(.back))
  }

  // MARK: The Workshop

  @Test func aCavernIsPaintedCheckedPlayedAndShared() async throws {
    let bench = Bench(Bench.lit(content.chapters[0].levels))
    let game = bench.game
    game.openWorkshop()
    #expect(game.screen == .workshop)
    game.addCavern()
    #expect(game.screen == .editor && game.save.workshop.count == 1 && game.editorStatus == "Wall: tap or drag to paint.")
    let new = try #require(game.cavern)

    // one stroke is one step for Undo, and is written once
    let writes = bench.device.kept.count
    let floor = new.level.map.enumerated().flatMap { y, row in row.enumerated().filter { $0.1 == "." }.map { Tile($0.0, y) } }
    game.strokeBegan(at: floor[0])
    game.strokeMoved(to: floor[1])
    game.strokeEnded()
    #expect(game.cavern != new && bench.device.kept.count == writes + 1)
    game.undoPainting()
    #expect(game.cavern?.map == new.map)

    // a tap on a gate turns it
    game.pick(.gate)
    #expect(game.editorStatus == "Gate: tap one again for the next colour.")
    game.strokeBegan(at: floor[0])
    game.strokeEnded()
    game.strokeBegan(at: floor[0])
    game.strokeEnded()
    #expect(game.cavern.map { Array(Array($0.map)[floor[0].y])[floor[0].x] } == "B")
    game.undoPainting()
    game.undoPainting()

    game.shareCavern()
    #expect(game.sheet == nil && game.editorStatus == "Check it first: a code carries its par.")
    await game.checkCavern()
    #expect(game.cavern?.check == .lit && game.editorStatus.hasPrefix("Lights in"))
    game.playCavern()
    #expect(game.screen == .level && bench.level.origin == .editor && game.backLabel == "Back to the editor")
    bench.solve()
    #expect(game.sheet == .result && !game.hasNext && game.save.levels["workshop"] == nil)
    game.leaveCavern()
    #expect(game.screen == .editor)
    game.shareCavern()
    guard case .share(let code) = game.sheet else {
      Issue.record("no code")
      return
    }
    game.dismissSheet()
    game.goBack()
    game.openCode()
    await game.play(code: "nonsense")
    #expect(game.codeProblem != nil && game.sheet == .code)
    await game.play(code: code)
    #expect(game.screen == .level && bench.level.origin == .workshop && bench.level.kicker == "Shared cavern")
    game.leaveCavern()
    #expect(game.screen == .workshop)
  }

  @Test func sizesStayInTheirLimitsAndDeleteAsksTwice() {
    let bench = Bench(Bench.lit(content.chapters[0].levels))
    let game = bench.game
    game.openWorkshop()
    game.addCavern()
    game.openSize()
    for _ in 0..<20 { game.resize(width: 1) }
    #expect(game.cavern?.width == 9 && game.sizeProblem == "Caverns are 3 to 9 tiles wide and 3 to 11 tall.")
    for _ in 0..<20 { game.resize(height: -1) }
    #expect(game.sizeProblem != nil)
    game.setOption(gloam: true)
    #expect(game.cavern?.gloam == true && game.sizeProblem == nil)
    game.deleteCavern()
    #expect(game.deleteIsArmed && game.save.workshop.count == 1)
    game.deleteCavern()
    #expect(game.save.workshop.isEmpty && game.screen == .workshop && game.sheet == nil)
  }

  @Test func theWorkshopIsShutUntilMossmouthIsLit() {
    let bench = Bench()
    bench.game.showMap()
    bench.game.openWorkshop()
    #expect(bench.game.screen == .map && bench.device.sounds.last == .blocked)
  }
}
