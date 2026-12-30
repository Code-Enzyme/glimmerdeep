import GlimmerCore
import GlimmerPlay
import StoreKitTest
import SwiftUI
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

  override func tearDown() async throws { session.clearTransactions() }

  func testPricesComeFromTheAppStore() {
    XCTAssertEqual(shop.prices[.fullExpedition], "$4.99")
    XCTAssertEqual(shop.prices[.glimmerJar], "$0.99")
    XCTAssertTrue(game.canBuyJar)
    XCTAssertTrue(game.canTapFull)
  }

  /// The store as a player sees it, with prices: App Review asks for this picture beside each purchase (docs/IOS.md).
  func testTheStoreShowsWhatItSells() async throws {
    game.showMap()
    game.openShop()
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: RootView(game: game))
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    try await Task.sleep(for: .seconds(4))
    let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
    }
    let attachment = XCTAttachment(image: picture)
    attachment.name = "store-sheet"
    attachment.lifetime = .keepAlways
    add(attachment)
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
    XCTAssertEqual(game.save.shop.glimmer, before + Shop.jarGlimmer)
  }

  func testARefundLocksTheFullExpeditionAgain() async throws {
    await game.buy(.fullExpedition)
    XCTAssertTrue(game.save.shop.full, game.shopNote)
    let bought = try XCTUnwrap(session.allTransactions().first)
    try session.refundTransaction(identifier: bought.identifier)
    // the App Store tells the running app by itself; on a busy Mac that has taken more than five seconds
    for _ in 0..<300 where game.save.shop.full { try await Task.sleep(for: .milliseconds(100)) }
    // iOS 16 may not say so while the app runs; the app looks again whenever the player comes back to it
    if #unavailable(iOS 17) { await shop.lookAgain() }
    XCTAssertFalse(game.save.shop.full)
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
