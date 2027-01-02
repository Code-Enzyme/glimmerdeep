import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The newest version of an app in the App Store.
public struct StoreRelease: Equatable, Sendable {
  public let version: String
  public let released: Date
  public let minimumSystem: String
  /// Without a country, so it opens the person's own App Store.
  public let page: URL

  /// Reads Apple's lookup reply. Nil when it doesn't say all of this, as before the app's first release.
  public init?(lookup reply: Data) {
    struct Reply: Decodable { let results: [Release] }
    struct Release: Decodable {
      let version: String
      let currentVersionReleaseDate: Date
      let minimumOsVersion: String
      let trackId: Int
    }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    guard let found = try? decoder.decode(Reply.self, from: reply).results.first,
      let page = URL(string: "https://apps.apple.com/app/id\(found.trackId)")
    else { return nil }
    version = found.version
    released = found.currentVersionReleaseDate
    minimumSystem = found.minimumOsVersion
    self.page = page
  }

  /// Asks the App Store. Nil without a clear answer, such as offline.
  public static func newest(of app: String) async -> StoreRelease? {
    guard let url = URL(string: "https://itunes.apple.com/lookup?bundleId=\(app)") else { return nil }
    let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
    guard let (reply, _) = try? await URLSession.shared.data(for: request) else { return nil }
    return StoreRelease(lookup: reply)
  }
}

/// Keeps old versions from being used: a day after the App Store gets a newer one that runs on this device, the app shows
/// only its update screen. Without a clear answer it lets people in, since they couldn't update.
@MainActor
public final class RequiredUpdate {
  /// A new version takes up to a day to reach every country's App Store.
  static let settles: TimeInterval = 24 * 60 * 60
  static let asksEvery: TimeInterval = 60 * 60

  private let installed: String
  private let system: String
  private let newest: @MainActor () async -> StoreRelease?
  private let now: () -> Date
  private var answered: Date?
  private var page: URL?

  public init(
    installed: String,
    system: String,
    newest: @escaping @MainActor () async -> StoreRelease?,
    now: @escaping () -> Date = Date.init
  ) {
    self.installed = installed
    self.system = system
    self.newest = newest
    self.now = now
  }

  /// For the running app. Nil in a debug build, which doesn't come from the App Store.
  public static func forThisApp() -> RequiredUpdate? {
    #if DEBUG
    return nil
    #else
    guard let app = Bundle.main.bundleIdentifier,
      let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    else { return nil }
    let system = ProcessInfo.processInfo.operatingSystemVersion
    return RequiredUpdate(
      installed: installed,
      system: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
      newest: { await StoreRelease.newest(of: app) }
    )
    #endif
  }

  /// Call each time the app comes to the front. Gives the App Store page to update from, or nil to let the person in.
  /// Asks at most once an hour; while an update is needed it asks every time.
  public func look() async -> URL? {
    if page == nil, let answered, (0..<Self.asksEvery).contains(now().timeIntervalSince(answered)) { return nil }
    let release = await newest()
    if Task.isCancelled { return page }
    answered = release == nil ? nil : now()
    page = release.flatMap { isNeeded($0) ? $0.page : nil }
    return page
  }

  private func isNeeded(_ release: StoreRelease) -> Bool {
    Self.isOlder(installed, than: release.version)
      && !Self.isOlder(system, than: release.minimumSystem)
      && now().timeIntervalSince(release.released) >= Self.settles
  }

  /// Compares versions part by part, so 1.10 comes after 1.9 and 1.0 equals 1.0.0.
  static func isOlder(_ version: String, than other: String) -> Bool {
    let parts = [version, other].map { $0.split(separator: ".").map { Int($0) ?? 0 } }
    for place in 0..<max(parts[0].count, parts[1].count) {
      let (mine, theirs) = (parts[0].dropFirst(place).first ?? 0, parts[1].dropFirst(place).first ?? 0)
      if mine != theirs { return mine < theirs }
    }
    return false
  }
}
