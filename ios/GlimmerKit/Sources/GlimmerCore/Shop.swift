// The store's rules (SPEC section 14): what a purchase is worth and what a hint costs. No clock of its own: callers pass
// the time. Which store sells is the app's business.
//
// The web game's reviewer code is not here on purpose: App Review Guideline 3.1.1 does not allow an app to open paid
// content with a code, and Apple's reviewers buy for free in the sandbox.
import Foundation

public enum Product: String, CaseIterable, Sendable {
  case fullExpedition = "full_expedition"
  case glimmerJar = "glimmer_10"

  /// Shown only by the test store and while real prices load.
  public var placeholderPrice: String { self == .fullExpedition ? "$4.99" : "$0.99" }
  public var isConsumable: Bool { self == .glimmerJar }
}

/// A purchase as the store reports it.
public struct Purchase: Equatable, Sendable {
  public var product: String
  /// The transaction's own id, so a purchase reported twice pays once.
  public var token: String

  public init(product: String, token: String) {
    self.product = product
    self.token = token
  }
}

public struct Shop: Equatable, Sendable, Codable {
  public static let freeChapter = 1
  public static let freeHintEvery: TimeInterval = 10 * 60   // [PLACEHOLDER - PLAYTEST]
  public static let startGlimmer = 3                        // [PLACEHOLDER - PLAYTEST]
  public static let jarGlimmer = 10                         // [PLACEHOLDER - PLAYTEST]
  static let tokensKept = 50

  /// The Full Expedition is owned.
  public var full = false
  /// Instant hints left.
  public var glimmer = Shop.startGlimmer
  /// When the last free hint was taken, in seconds since 1970; 0 for never.
  public var freeAt: TimeInterval = 0
  /// The tokens of jars already paid out.
  public var paid: [String] = []

  public init() {}

  public init(from decoder: Decoder) throws {
    self.init()
    let box = try decoder.container(keyedBy: CodingKeys.self)
    full = box.lossy(Bool.self, .full) ?? false
    if box.contains(.glimmer) {
      let raw = box.lossy(Double.self, .glimmer) ?? 0
      glimmer = raw.isFinite ? Int(max(0, min(raw, 1e9)).rounded(.down)) : 0
    }
    if let at = box.lossy(Double.self, .freeAt), at.isFinite, at > 0 { freeAt = at }
    paid = Array(box.lossyList(String.self, .paid).filter { !$0.isEmpty }.uniqued().suffix(Self.tokensKept))
  }

  public func opens(chapter id: Int) -> Bool { id == Self.freeChapter || full }

  // MARK: Hints

  public enum HintCost: Equatable, Sendable {
    case free
    case glimmer(Int)
    /// Nothing to pay with; the next free hint comes after this long.
    case wait(TimeInterval)
  }

  /// How long until the next free hint; 0 when one is free now. A clock set back never locks it away.
  public func freeHintWait(now: Date) -> TimeInterval {
    let since = now.timeIntervalSince1970 - freeAt
    return freeAt == 0 || since >= Self.freeHintEvery || since < 0 ? 0 : Self.freeHintEvery - since
  }

  public func hintCost(now: Date) -> HintCost {
    let wait = freeHintWait(now: now)
    if wait == 0 { return .free }
    return glimmer > 0 ? .glimmer(glimmer) : .wait(wait)
  }

  /// Pays for one hint. False, and nothing changes, when there is nothing to pay with.
  public mutating func payHint(now: Date) -> Bool {
    switch hintCost(now: now) {
    case .free: freeAt = now.timeIntervalSince1970
    case .glimmer: glimmer -= 1
    case .wait: return false
    }
    return true
  }

  public static func minutes(_ seconds: TimeInterval) -> String { "\(max(1, Int((seconds / 60).rounded(.up)))) min" }

  /// The Hint button's second line: "free", "3 left" or "in 7 min".
  public func hintLabel(now: Date) -> String {
    switch hintCost(now: now) {
    case .free: "free"
    case .glimmer(let n): "\(n) left"
    case .wait(let wait): "in \(Self.minutes(wait))"
    }
  }

  // MARK: Purchases

  /// Grants what the store reports, each purchase exactly once, however often it is reported.
  /// Returns what this call newly gave, for the thank-you.
  public mutating func settle(_ purchases: [Purchase]) -> [Product] {
    var granted: [Product] = []
    for purchase in purchases where !purchase.token.isEmpty {
      switch Product(rawValue: purchase.product) {
      case .fullExpedition:
        if !full {
          full = true
          granted.append(.fullExpedition)
        }
      case .glimmerJar:
        if !paid.contains(purchase.token) {
          glimmer += Self.jarGlimmer
          paid.append(purchase.token)
          if paid.count > Self.tokensKept { paid.removeFirst(paid.count - Self.tokensKept) }
          granted.append(.glimmerJar)
        }
      case nil: break
      }
    }
    return granted
  }

  /// Apple refunded the Full Expedition, or Family Sharing ended.
  public mutating func revokeFullExpedition() { full = false }
}

// MARK: - The offer after chapter 1

public struct StoryOffer: Equatable, Sendable {
  public var title: String
  public var why: String
  public var text: String

  /// Chapter 2 offered as the next part of the story, once the free chapter is lit. nil when the plain store shows.
  public init?(chapter: Chapter?, freeChapterLit: Bool, creatures: Int, caverns: Int) {
    guard let chapter, chapter.id == Shop.freeChapter + 1, freeChapterLit else { return nil }
    title = "Follow the Gloam deeper"
    why = "You lit all of Mossmouth. Next: the Shellwhelk, which creeps away from your light."
    text = "\(creatures) new creatures, \(caverns) more caverns and the end of Wren's story. Pay once, keep it. No ads."
  }

  public static func button(price: String?) -> String {
    price.map { "Continue the expedition · \($0)" } ?? "Continue the expedition"
  }

  /// What the store says after the Full Expedition is bought. `chapter` is the one it was opened for.
  public static func thanks(chapter: Chapter?, freeChapterLit: Bool) -> String {
    guard let chapter else { return "Thank you! The first cavern of every chapter is open now." }
    return "Thank you! \(chapter.name) is open\(freeChapterLit ? "" : ", and so is the first cavern of every chapter")."
  }
}
