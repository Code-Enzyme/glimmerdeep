import Foundation
import GlimmerCore

#if canImport(Combine)
@_exported import Combine
#else
/// Linux, where the tests also run, has no Combine: there nothing watches the game, so nothing has to be told.
public protocol ObservableObject: AnyObject {}

@propertyWrapper
public struct Published<Value> {
  public var wrappedValue: Value
  public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
#endif

/// A touch the player feels.
public enum Haptic: Sendable { case tick, tap, success }

/// What the phone does for the game. The app has the real one, the tests a stand-in that writes everything down.
@MainActor
public protocol Device: AnyObject {
  var now: Date { get }
  var isMuted: Bool { get set }
  func play(_ sound: Sound)
  /// A new cavern: the Glowbud notes climb from the bottom again.
  func startLevel()
  func feel(_ haptic: Haptic)
  /// Board talk's voice. Speaking again cuts off the words before.
  func speak(_ words: String)
  func hush()
  /// A line for VoiceOver.
  func announce(_ line: String)
  func keep(_ save: Save)
  func copy(_ text: String)
  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void)
}

/// How a purchase went.
public enum BuyOutcome: Equatable, Sendable {
  case bought([Purchase])
  /// Waiting for a parent or the bank.
  case pending
  case cancelled
  case unready
  case failed
}

@MainActor
public protocol Storefront: AnyObject {
  /// What the App Store charges here, as it writes it. Empty until it answered.
  var prices: [Product: String] { get }
  func buy(_ product: Product) async -> BuyOutcome
  /// Asks the App Store for everything bought before.
  func restore() async throws -> [Purchase]
  /// The save holds these now, so the App Store can stop reporting them.
  func finish(_ purchases: [Purchase])
}
