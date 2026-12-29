@preconcurrency import AVFoundation
import GlimmerCore

/// Plays the clips of the one sound file on eight players, as the `SoundDesk` orders. Quiet when the phone's silent switch
/// is on, and never stops someone's music.
@MainActor
final class SoundPlayer: NSObject {
  /// Every clip, ready to play. Buffers are only read once they are filled.
  private struct Clips: @unchecked Sendable {
    var buffers: [Sound: [AVAudioPCMBuffer]] = [:]
    var format: AVAudioFormat?
  }

  var isMuted = false
  private let engine = AVAudioEngine()
  private let players = (0..<SoundDesk.voices).map { _ in AVAudioPlayerNode() }
  private var desk: SoundDesk?
  private var clips = Clips()
  private var isAwake = false

  override init() {
    super.init()
    guard let url = Bundle.main.url(forResource: "sounds", withExtension: "json"), let data = try? Data(contentsOf: url),
      let sheet = try? JSONDecoder().decode(SoundSheet.self, from: data)
    else {
      assertionFailure("the sound sheet is missing")
      return
    }
    desk = SoundDesk(sheet: sheet)
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(outputChanged), name: .AVAudioEngineConfigurationChange, object: engine)
    center.addObserver(self, selector: #selector(outputChanged), name: AVAudioSession.interruptionNotification, object: nil)
    Task {
      clips = await Self.load(sheet)
      connect()
    }
  }

  @concurrent
  private nonisolated static func load(_ sheet: SoundSheet) async -> Clips {
    var clips = Clips()
    guard let url = Bundle.main.url(forResource: "sounds", withExtension: "flac"), let file = try? AVAudioFile(forReading: url) else { return clips }
    clips.format = file.processingFormat
    for sound in Sound.allCases {
      clips.buffers[sound] = sheet.takes(of: sound).compactMap { clip in
        let length = AVAudioFrameCount(clip.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: length) else { return nil }
        file.framePosition = AVAudioFramePosition(clip.start)
        try? file.read(into: buffer, frameCount: length)
        return buffer
      }
    }
    return clips
  }

  private func connect() {
    guard let format = clips.format else { return }
    for player in players {
      engine.attach(player)
      engine.connect(player, to: engine.mainMixerNode, format: format)
    }
    if isAwake { start() }
  }

  func wake() {
    isAwake = true
    start()
  }

  func sleep() {
    isAwake = false
    players.forEach { $0.stop() }
    engine.pause()
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// Headphones came or went, or a call ended. Told on any thread.
  @objc private nonisolated func outputChanged(_ note: Notification) {
    Task { @MainActor [weak self] in
      guard let self, isAwake else { return }
      start()
    }
  }

  private func start() {
    guard clips.format != nil, !engine.isRunning else { return }
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, options: .mixWithOthers)
    try? session.setActive(true)
    engine.prepare()
    guard (try? engine.start()) != nil else { return }
    players.forEach { $0.play() }
  }

  func startLevel() { desk?.startLevel() }

  func play(_ sound: Sound) {
    let now = ProcessInfo.processInfo.systemUptime
    guard let order = desk?.ask(sound, now: now, isMuted: isMuted) else { return }
    if !engine.isRunning, isAwake { start() }
    guard engine.isRunning, let takes = clips.buffers[sound], takes.indices.contains(order.take) else { return }
    if let hushed = order.hushes { players[hushed].stop() }
    let player = players[order.voice]
    player.volume = Float(order.volume)
    let start = order.delay > 0.001 ? AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: order.delay)) : nil
    player.scheduleBuffer(takes[order.take], at: start, options: .interrupts)
    if !player.isPlaying { player.play() }
  }
}
