import GlimmerCore
import GlimmerPlay
import StoreKit
import StoreKitTest
import XCTest

@testable import Glimmerdeep

/// Real purchases against Xcode's own App Store.
@MainActor
final class StoreTests: XCTestCase {
  private var session: SKTestSession!
  private var game: Game!
  private var shop: AppStoreFront!

  override func setUp() async throws {
    session = try SKTestSession(configurationFileNamed: "Glimmerdeep")
    session.resetToDefaultState()
    session.disableDialogs = true
    session.clearTransactions()
    game = Game(device: Phone(file: SaveFile("StoreTests")))
    shop = AppStoreFront(game: game)
    game.connect(shop)
    await shop.open()
  }

  override func tearDown() async throws {
    session.clearTransactions()
    // a shop that lives on would take the next test's purchases
    shop = nil
    game = nil
    session = nil
  }

  func testNoOtherShopIsOpen() { XCTAssertFalse(LaunchOptions().opensShop) }

  func testPricesComeFromTheAppStore() {
    XCTAssertEqual(shop.prices[.fullExpedition], "$4.99")
    XCTAssertEqual(shop.prices[.glimmerJar], "$0.99")
    XCTAssertTrue(game.canBuyJar)
    XCTAssertTrue(game.canTapFull)
  }

  func testTheFullExpeditionIsBoughtAndComesBackOnAnotherDevice() async throws {
    await game.buy(.fullExpedition)
    XCTAssertTrue(game.save.shop.full, game.shopNote)

    // another device, the same Apple account: found at the start, without tapping Restore
    let other = Game(device: Phone(file: SaveFile("StoreTests-other")))
    let otherShop = AppStoreFront(game: other)
    other.connect(otherShop)
    await otherShop.open()
    XCTAssertTrue(other.save.shop.full)
  }

  func testAJarIsGrantedOnce() async throws {
    let before = game.save.shop.glimmer
    await game.buy(.glimmerJar)
    XCTAssertEqual(game.save.shop.glimmer, before + Shop.jarGlimmer, game.shopNote)

    // the App Store has let go of it, and a second look grants nothing more
    try await Task.sleep(for: .seconds(1))
    await AppStoreFront(game: game).open()
    XCTAssertEqual(game.save.shop.glimmer, before + Shop.jarGlimmer)
  }

  func testAJarInterruptedBeforeItWasSavedComesBack() async throws {
    guard #available(iOS 17, *) else { throw XCTSkip("Xcode's App Store can't be asked to sell before iOS 17") }
    let before = game.save.shop.glimmer
    // bought, and the app dies before the game hears of it
    let transaction = try await session.buyProduct(identifier: "glimmer_10")
    XCTAssertEqual(transaction.productID, "glimmer_10")
    await AppStoreFront(game: game).open()
    for _ in 0..<100 where game.save.shop.glimmer == before { try await Task.sleep(for: .milliseconds(100)) }
    XCTAssertEqual(game.save.shop.glimmer, before + Shop.jarGlimmer)
  }

  func testARefundLocksTheFullExpeditionAgain() async throws {
    await game.buy(.fullExpedition)
    XCTAssertTrue(game.save.shop.full, game.shopNote)
    // a refund comes days after the purchase was finished, never in the same moment: finishing it late would hide the refund
    for _ in 0..<100 {
      if await unfinished().isEmpty { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    let bought = try XCTUnwrap(session.allTransactions().first)
    try session.refundTransaction(identifier: bought.identifier)
    // the App Store tells the running app by itself
    for _ in 0..<300 where game.save.shop.full { try await Task.sleep(for: .milliseconds(100)) }
    // iOS 16 may not say so while the app runs; the app looks again whenever the player comes back to it
    if #unavailable(iOS 17) { await shop.lookAgain() }
    if game.save.shop.full {
      var last = "nothing"
      if case .verified(let sale)? = await Transaction.latest(for: "full_expedition") { last = "\(sale.id), refunded \(String(describing: sale.revocationDate))" }
      let left = await unfinished()
      XCTFail("still open: the App Store's last word is \(last), and it waits for \(left)")
    }
  }

  private func unfinished() async -> [UInt64] {
    var ids: [UInt64] = []
    for await result in Transaction.unfinished { ids.append(result.unsafePayloadValue.id) }
    return ids
  }

  func testARefundWhileThePlayerWasAwayIsSeenOnComingBack() async throws {
    await game.buy(.fullExpedition)
    let bought = try XCTUnwrap(session.allTransactions().first)
    try session.refundTransaction(identifier: bought.identifier)
    try await Task.sleep(for: .seconds(1))
    await shop.lookAgain()
    XCTAssertFalse(game.save.shop.full)
  }

  func testAPurchaseThatFailsSaysSo() async throws {
    session.failTransactionsEnabled = true
    await game.buy(.glimmerJar)
    session.failTransactionsEnabled = false
    XCTAssertFalse(game.shopNote.isEmpty)
    XCTAssertEqual(game.save.shop.glimmer, Shop.startGlimmer)
  }
}
