import GlimmerCore

/// Why the store opened, which it says at the top.
public enum ShopReason: Equatable, Sendable {
  case none, hint, archive, garden
  case chapter(Chapter)

  public var chapter: Chapter? { if case .chapter(let chapter) = self { chapter } else { nil } }
}

/// The store sheet (SPEC section 14).
extension Game {
  func openShop(_ reason: ShopReason) {
    closeSheet()
    level?.cancelWalk()
    shopNote = ""
    shopReason = reason
    sheet = .shop
  }

  /// Chapter 2 offered as the next part of the story, once chapter 1 is lit.
  public var storyOffer: StoryOffer? {
    StoryOffer(
      chapter: shopReason.chapter, freeChapterLit: isFreeChapterLit,
      creatures: content.chapters.filter { $0.id != Shop.freeChapter }.count, caverns: paidCaverns)
  }

  private var isFreeChapterLit: Bool {
    content.chapters.first { $0.id == Shop.freeChapter }?.levels.last.map(save.isLit) ?? false
  }

  private var paidCaverns: Int {
    content.chapters.filter { $0.id != Shop.freeChapter }.reduce(content.night.count) { $0 + $1.levels.count }
  }

  public var shopWhy: String? {
    if let storyOffer { return storyOffer.why }
    switch shopReason {
    case .none: return nil
    case .garden: return "The Night Garden is part of the Full Expedition."
    case .chapter(let chapter): return "Chapter \(chapter.id), \(chapter.name), is part of the Full Expedition."
    case .archive: return "The Daily Glimmer archive is part of the Full Expedition."
    case .hint:
      guard case .wait(let wait) = save.shop.hintCost(now: device.now) else { return nil }
      return "No Glimmer left. The next free hint comes in \(Shop.minutes(wait))."
    }
  }

  public var fullText: String {
    if let storyOffer { return storyOffer.text }
    let later = content.chapters.filter { $0.id != Shop.freeChapter }
    let span = "Chapters \(later.first?.id ?? 0) to \(later.last?.id ?? 0) and the Night Garden"
    return "\(span): \(paidCaverns) more caverns and the rest of Wren's story. One payment, no ads."
  }

  public var jarText: String {
    let next = switch save.shop.hintCost(now: device.now) {
    case .free: "a free hint is ready now."
    default: "the next free hint comes in \(Shop.minutes(save.shop.freeHintWait(now: device.now)))."
    }
    return "\(Shop.jarGlimmer) instant hints. You have \(save.shop.glimmer) Glimmer, and \(next)"
  }

  /// The chapter to walk into right after buying it.
  private var boughtChapter: Chapter? { save.shop.full ? shopReason.chapter : nil }

  public var fullButton: String {
    if let boughtChapter { return "Enter chapter \(boughtChapter.id)" }
    if save.shop.full { return "Owned" }
    let price = store?.prices[.fullExpedition]
    return storyOffer != nil ? StoryOffer.button(price: price) : price ?? "…"
  }

  public var fullButtonSpoken: String {
    if let boughtChapter { return "Enter chapter \(boughtChapter.id), \(boughtChapter.name)" }
    return save.shop.full ? "Full Expedition owned" : "Buy the Full Expedition, \(store?.prices[.fullExpedition] ?? "price loading")"
  }

  public var canTapFull: Bool { !isBuying && (boughtChapter != nil || (!save.shop.full && store?.prices[.fullExpedition] != nil)) }
  public var canBuyJar: Bool { !isBuying && store?.prices[.glimmerJar] != nil }
  public var jarPrice: String { store?.prices[.glimmerJar] ?? "…" }

  /// The big button: buys the Full Expedition, or walks into the chapter it was just bought for.
  public func tapFull() async {
    guard canTapFull else { return }
    guard let boughtChapter else { return await buy(.fullExpedition) }
    device.play(.ui)
    closeSheet()
    open(boughtChapter.levels[0])
  }

  public func buy(_ product: Product) async {
    guard let store, !isBuying else { return }
    device.play(.ui)
    isBuying = true
    shopNote = ""
    let outcome = await store.buy(product)
    isBuying = false
    switch outcome {
    case .bought(let purchases):
      let granted = receive(purchases)
      if !granted.isEmpty { shopNote = thanks(granted) }
    case .pending: shopNote = "Payment pending. You will get it as soon as it clears."
    case .unready: shopNote = "The store is not ready yet. Check your connection and try again."
    case .failed: shopNote = "The purchase did not go through."
    case .cancelled: break
    }
  }

  public func restorePurchases() async {
    guard let store, !isBuying else { return }
    device.play(.ui)
    isBuying = true
    shopNote = ""
    do {
      shopNote = receive(try await store.restore()).isEmpty ? "Nothing new to restore." : "Purchases restored."
    } catch {
      shopNote = "Could not reach the store. Try again later."
    }
    isBuying = false
  }

  private func thanks(_ granted: [Product]) -> String {
    if granted.contains(.fullExpedition) { return StoryOffer.thanks(chapter: shopReason.chapter, freeChapterLit: isFreeChapterLit) }
    return "Thank you! \(granted.count * Shop.jarGlimmer) Glimmer added."
  }

  // MARK: What the App Store tells

  public func connect(_ store: any Storefront) { self.store = store }

  /// The App Store has new prices; the sheet should show them.
  public func pricesChanged() { shopNote = shopNote }

  /// Grants what was bought, writes it down, and only then lets the App Store forget it.
  @discardableResult
  public func receive(_ purchases: [Purchase]) -> [Product] {
    var granted: [Product] = []
    var shop = save.shop
    granted = shop.settle(purchases)
    if shop != save.shop { change { $0.shop = shop } }
    store?.finish(purchases)
    if !granted.isEmpty { device.play(.solve) }
    return granted
  }

  /// Refunded, or no longer shared by the family.
  public func revokeFullExpedition() {
    if save.shop.full { change { $0.shop.revokeFullExpedition() } }
  }
}
