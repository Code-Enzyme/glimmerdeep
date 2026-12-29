import Foundation
import Testing

@testable import GlimmerCore

@Suite struct SoundTests {
  /// Every clip a second long.
  private let sheet: SoundSheet

  init() throws {
    let clips = Sound.allCases.map { sound in
      let count = [.budOn, .budOff, .solve].contains(sound) ? 11 : sound == .step ? 4 : 1
      return "\"\(sound.rawValue)\":[\(Array(repeating: "[0,32000]", count: count).joined(separator: ","))]"
    }
    sheet = try JSONDecoder().decode(SoundSheet.self, from: Data("{\"rate\":32000,\"clips\":{\(clips.joined(separator: ","))}}".utf8))
  }

  @Test func theAppsSheetHasEverySound() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Glimmerdeep/Resources/sounds.json")
    let real = try JSONDecoder().decode(SoundSheet.self, from: Data(contentsOf: file))
    for sound in Sound.allCases { #expect(!real.takes(of: sound).isEmpty, "\(sound)") }
    #expect(real.takes(of: .budOn).count == 11 && real.takes(of: .solve).count == 11 && real.takes(of: .step).count == 4)
  }

  @Test func glowbudNotesClimbTheScale() {
    var desk = SoundDesk(sheet: sheet)
    var takes: [Int?] = []
    for (i, sound) in [Sound.budOn, .budOn, .budOn, .budOff, .budOn, .solve, .budOn].enumerated() {
      takes.append(desk.ask(sound, now: Double(i) * 2)?.take)
    }
    #expect(takes == [0, 1, 2, 2, 2, 3, 0])
    let muted = desk.ask(.budOn, now: 20, isMuted: true)
    #expect(muted == nil)
    let next = desk.ask(.budOn, now: 22)?.take
    #expect(next == 2, "muted notes still climb")
    desk.startLevel()
    let first = desk.ask(.budOn, now: 30)?.take
    #expect(first == 0)
  }

  @Test func soundsOfOneMomentAreSpreadOut() {
    var desk = SoundDesk(sheet: sheet)
    let orders = [Sound.step, .moth, .whelkMove].map { desk.ask($0, now: 1, random: { 0 }) }
    #expect(orders.map { $0?.delay ?? -1 }.map { ($0 * 100).rounded() } == [0, 4, 8])
    let finger = desk.ask(.step, now: 1.05)
    #expect(finger?.delay == 0, "a finger is answered at once")
    #expect(Set(orders.map { $0?.voice } + [finger?.voice]).count == 4)
  }

  @Test func aBusyTurnDropsTheSmallNoisesFirst() {
    var desk = SoundDesk(sheet: sheet)
    for i in 0..<2 {
      let same = desk.ask(.moth, now: 1 + Double(i) * 0.1)
      #expect(same != nil)
    }
    let third = desk.ask(.moth, now: 1.25)
    #expect(third == nil, "two of a kind at most")
    for (i, sound) in [Sound.whelkMove, .stumpStep, .newtStep, .emberStep].enumerated() {
      let order = desk.ask(sound, now: 1.3 + Double(i) * 0.1)
      #expect(order != nil)
    }
    let seventh = desk.ask(.beetleCrawl, now: 1.75)
    #expect(seventh == nil)
    let bloom = desk.ask(.budOn, now: 1.76)
    #expect(bloom?.hushes == 0, "a bloom takes the oldest small noise's place")
    #expect(bloom?.voice != 0)
  }
}
