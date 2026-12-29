import AVFoundation
import GlimmerCore
import GlimmerPlay
import UIKit

/// The iPhone or iPad the game runs on: its speaker, taps, voice, VoiceOver and disk.
@MainActor
final class Phone: Device {
  private let file: SaveFile
  private let sounds = SoundPlayer()
  private let voice = AVSpeechSynthesizer()
  private let light = UIImpactFeedbackGenerator(style: .light)
  private let notice = UINotificationFeedbackGenerator()
  /// Tests can set the clock to a day.
  var today: Date?

  init(file: SaveFile) {
    self.file = file
    voice.usesApplicationAudioSession = true
  }

  var now: Date { today ?? Date() }

  var isMuted: Bool {
    get { sounds.isMuted }
    set { sounds.isMuted = newValue }
  }

  func wake() {
    sounds.wake()
    light.prepare()
  }

  func sleep() {
    hush()
    sounds.sleep()
  }

  func play(_ sound: Sound) { sounds.play(sound) }
  func startLevel() { sounds.startLevel() }

  func feel(_ haptic: Haptic) {
    switch haptic {
    case .tick: light.impactOccurred(intensity: 0.45)
    case .tap: light.impactOccurred(intensity: 0.9)
    case .success: notice.notificationOccurred(.success)
    }
  }

  func speak(_ words: String) {
    voice.stopSpeaking(at: .immediate)
    // VoiceOver reads the same lines, and two voices at once help nobody
    guard !words.isEmpty, !UIAccessibility.isVoiceOverRunning else { return }
    let utterance = AVSpeechUtterance(string: words)
    utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
    voice.speak(utterance)
  }

  func hush() { voice.stopSpeaking(at: .immediate) }

  func announce(_ line: String) {
    guard UIAccessibility.isVoiceOverRunning else { return }
    UIAccessibility.post(notification: .announcement, argument: line)
  }

  func keep(_ save: Save) { file.write(save) }
  func copy(_ text: String) { UIPasteboard.general.string = text }

  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(seconds))
      work()
    }
  }
}
