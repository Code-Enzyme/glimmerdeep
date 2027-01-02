import Foundation
import Testing

@testable import GlimmerPlay

/// Apple's lookup reply, cut down to what the app reads and a little more.
private func reply(version: String = "1.1", released: String = "2027-01-10T08:00:00Z", system: String = "16.0") -> Data {
  Data(
    """
    {"resultCount": 1, "results": [{"trackId": 1, "version": "\(version)", "minimumOsVersion": "\(system)",
    "currentVersionReleaseDate": "\(released)", "trackViewUrl": "https://apps.apple.com/us/app/an-app/id1?uo=4"}]}
    """.utf8)
}

/// Without the reply's "us", so the button opens the person's own App Store.
private let page = URL(string: "https://apps.apple.com/app/id1")
private let release = ISO8601DateFormatter().date(from: "2027-01-10T08:00:00Z")!
private let hour: TimeInterval = 60 * 60

/// A phone, its clock and the App Store.
@MainActor private final class Desk {
  var store: Data? = reply()
  var now = release.addingTimeInterval(24 * hour)
  var asks = 0
  private var update: RequiredUpdate!

  init(installed: String = "1.0", system: String = "17.5.1") {
    update = RequiredUpdate(
      installed: installed,
      system: system,
      newest: { [unowned self] in
        asks += 1
        return store.flatMap(StoreRelease.init(lookup:))
      },
      now: { [unowned self] in now }
    )
  }

  /// The app comes to the front.
  func look() async -> URL? { await update.look() }
}

@MainActor @Suite("The required update") struct RequiredUpdateTests {
  @Test func anOldVersionIsSentToTheAppStore() async {
    #expect(await Desk().look() == page)
  }

  @Test func theNewestVersionOpensAsUsual() async {
    #expect(await Desk(installed: "1.1").look() == nil)
    #expect(await Desk(installed: "1.2").look() == nil)
  }

  @Test func aNewVersionHasADayToReachEveryone() async {
    let desk = Desk()
    desk.now = release.addingTimeInterval(24 * hour - 1)
    #expect(await desk.look() == nil)
    desk.now += hour
    #expect(await desk.look() == page)
  }

  @Test func aDeviceTheNewVersionDoesNotRunOnKeepsTheOldOne() async {
    let desk = Desk(system: "17.5.1")
    desk.store = reply(system: "18.0")
    #expect(await desk.look() == nil)
    desk.store = reply(system: "17.5")
    desk.now += hour
    #expect(await desk.look() == page)
  }

  @Test func asksAtMostOnceAnHour() async {
    let desk = Desk()
    desk.store = reply(version: "1.0")
    #expect(await desk.look() == nil)
    desk.store = reply()
    desk.now += hour - 1
    #expect(await desk.look() == nil)
    #expect(desk.asks == 1)
    desk.now += 1
    #expect(await desk.look() == page)
  }

  @Test func noAnswerLetsPeopleInAndIsAskedAgainNextTime() async {
    let desk = Desk()
    desk.store = nil
    #expect(await desk.look() == nil)
    desk.store = reply()
    #expect(await desk.look() == page)
  }

  @Test func aWithdrawnVersionOrALostConnectionOpensTheAppAgain() async {
    for answer in [reply(version: "1.0"), nil] {
      let desk = Desk()
      #expect(await desk.look() == page)
      desk.store = answer
      #expect(await desk.look() == nil)
    }
  }

  @Test func anUnclearReplyIsNoAnswer() {
    for text in [#"{"resultCount": 0, "results": []}"#, #"{"results": [{"version": "1.1"}]}"#, "<html>", ""] {
      #expect(StoreRelease(lookup: Data(text.utf8)) == nil, "\(text)")
    }
  }

  @Test func versionsCompareByNumber() {
    for (old, new) in [("1.9", "1.10"), ("1.0", "1.0.1"), ("1.9.9", "2")] {
      #expect(RequiredUpdate.isOlder(old, than: new) && !RequiredUpdate.isOlder(new, than: old), "\(old) \(new)")
    }
    #expect(!RequiredUpdate.isOlder("1.0", than: "1.0.0") && !RequiredUpdate.isOlder("1.0.0", than: "1.0"))
  }
}
