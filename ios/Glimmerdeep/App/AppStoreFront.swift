import GlimmerCore
import GlimmerPlay
import StoreKit

/// The App Store, through StoreKit 2. Every purchase is checked by StoreKit, handed to the game, and only finished once
/// the game has written it down, so one that was interrupted comes back at the next start.
@MainActor
final class AppStoreFront: GlimmerPlay.Storefront {
  typealias Goods = GlimmerCore.Product

  private unowned let game: Game
  private var products: [Goods: StoreKit.Product] = [:]
  private var unfinished: [String: Transaction] = [:]
  private var updates: Task<Void, Never>?

  init(game: Game) { self.game = game }
  deinit { updates?.cancel() }

  var prices: [Goods: String] { products.mapValues(\.displayPrice) }

  /// Called once, when the app starts.
  func open() async {
    guard updates == nil else { return }
    // bought on another device, approved by a parent, or refunded, while the app runs
    updates = Task { [weak self] in
      for await result in Transaction.updates { self?.take([result]) }
    }
    await loadProducts()
    await takeOwned()
    var left: [VerificationResult<Transaction>] = []
    for await result in Transaction.unfinished { left.append(result) }
    take(left)
  }

  /// Called when the player comes back to the app: a refund, or a purchase elsewhere, may have been missed meanwhile.
  func lookAgain() async {
    guard updates != nil else { return }
    await loadProducts()
    await takeOwned()
  }

  private func loadProducts() async {
    guard products.count < Goods.allCases.count else { return }
    for product in (try? await StoreKit.Product.products(for: Goods.allCases.map(\.rawValue))) ?? [] {
      if let goods = Goods(rawValue: product.id) { products[goods] = product }
    }
    game.pricesChanged()
  }

  private func takeOwned() async {
    var owned: [VerificationResult<Transaction>] = []
    for await result in Transaction.currentEntitlements { owned.append(result) }
    take(owned)
    if let last = await Transaction.latest(for: Goods.fullExpedition.rawValue) { take([last]) }
  }

  /// Hands the game what StoreKit vouches for.
  @discardableResult
  private func take(_ results: [VerificationResult<Transaction>]) -> [Purchase] {
    var good: [Purchase] = []
    for case .verified(let transaction) in results {
      if transaction.revocationDate != nil {
        if transaction.productID == Goods.fullExpedition.rawValue { game.revokeFullExpedition() }
        Task { await transaction.finish() }
        continue
      }
      let purchase = Purchase(product: transaction.productID, token: String(transaction.id))
      unfinished[purchase.token] = transaction
      good.append(purchase)
    }
    if !good.isEmpty { game.receive(good) }
    return good
  }

  func buy(_ goods: Goods) async -> BuyOutcome {
    await loadProducts()
    guard let product = products[goods] else { return .unready }
    do {
      switch try await product.purchase() {
      case .success(.verified(let transaction)):
        let purchase = Purchase(product: transaction.productID, token: String(transaction.id))
        unfinished[purchase.token] = transaction
        return .bought([purchase])
      case .success(.unverified): return .failed
      case .pending: return .pending
      case .userCancelled: return .cancelled
      @unknown default: return .cancelled
      }
    } catch StoreKitError.userCancelled {
      return .cancelled
    } catch StoreKitError.networkError {
      return .unready
    } catch {
      return .failed
    }
  }

  func restore() async throws -> [Purchase] {
    do { try await AppStore.sync() } catch StoreKitError.userCancelled { return [] }
    await loadProducts()
    var owned: [Purchase] = []
    for await case .verified(let transaction) in Transaction.currentEntitlements where transaction.revocationDate == nil {
      let purchase = Purchase(product: transaction.productID, token: String(transaction.id))
      unfinished[purchase.token] = transaction
      owned.append(purchase)
    }
    return owned
  }

  func finish(_ purchases: [Purchase]) {
    for purchase in purchases {
      if let transaction = unfinished.removeValue(forKey: purchase.token) { Task { await transaction.finish() } }
    }
  }
}
