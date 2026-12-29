/// Every sound the game makes (SOUND_NAMES in src/audio.js). There is no music.
public enum Sound: String, CaseIterable, Sendable {
  case step, blocked, plant, pickup, wait, moth, settle, whelkMove, whelkHide
  case whelkEmerge, stumpStep, stumpBump, stumpWake, newtStep, newtTurn, newtDoze, newtWake
  case emberWarm, emberCool, emberIgnite, emberStep, gloamDrift, gloamSnuff, aim, beetleCrawl, beetleGlint
  case gateOpen, gateClose, budOn, budOff
  case solve, undo, restart, ui, hint, page, creep, caught, spot
}

/// Where every clip lies in the app's one sound file (tools/ios-sounds.mjs).
public struct SoundSheet: Decodable, Sendable {
  public struct Clip: Equatable, Sendable, Decodable {
    /// In samples.
    public var start, length: Int

    public init(from decoder: Decoder) throws {
      var list = try decoder.unkeyedContainer()
      start = try list.decode(Int.self)
      length = try list.decode(Int.self)
    }
  }

  public var rate: Double
  private var clips: [String: [Clip]]

  /// The takes of a sound. The Glowbud notes and the solve phrase have one for each step of the scale, a footstep has
  /// left and right feet by turns.
  public func takes(of sound: Sound) -> [Clip] { clips[sound.rawValue] ?? [] }
}

/// Decides what is heard when several things happen at once: at most six sounds together, sounds of one moment spread
/// out a little, and the small noises dropped first. The twin of play() in src/audio.js, without the sound itself.
public struct SoundDesk: Sendable {
  public struct Order: Equatable, Sendable {
    public var sound: Sound
    /// Which clip of the sound.
    public var take: Int
    /// Seconds from now.
    public var delay: Double
    public var volume: Double
    /// Which of the players plays it.
    public var voice: Int
    /// A voice to hush first, to make room.
    public var hushes: Int?
  }

  /// Six voices, and two more for the ones still fading.
  public static let voices = 8
  private static let most = 6
  private static let mostAlike = 2
  private static let stagger = 0.04...0.07
  private static let backlog = 0.36
  private static let topStep = 10

  private struct Voice {
    var sound: Sound
    var start, end: Double
    var number: Int
  }

  private let sheet: SoundSheet
  private var playing: [Voice] = []
  private var step = 0
  private var isRightFoot = false
  private var lastStart = -1.0
  private var lastAsk = -Double.infinity

  public init(sheet: SoundSheet) { self.sheet = sheet }

  /// A new cavern: the Glowbud notes climb from the bottom again.
  public mutating func startLevel() { step = 0 }

  /// What to do about a sound asked for at `now`, in seconds. nil when it is dropped. `isMuted` keeps the scale's place.
  public mutating func ask(_ sound: Sound, now: Double, isMuted: Bool = false, random: () -> Double = { Double.random(in: 0..<1) }) -> Order? {
    let takes = sheet.takes(of: sound)
    var take = Int(random() * Double(takes.count))
    switch sound {
    case .budOn:
      take = step
      step = min(step + 1, Self.topStep)
    case .budOff:
      step = max(step - 1, 0)
      take = step
    case .solve:
      take = step
      step = 0
    case .restart: step = 0
    case .step:
      isRightFoot.toggle()
      take = (isRightFoot ? 1 : 0) + (random() < 0.5 ? 0 : 2)
    default: break
    }
    if isMuted || takes.isEmpty { return nil }
    take = min(take, takes.count - 1)

    playing.removeAll { $0.end <= now }
    // sounds asked for in the same frame are spread out in the order asked; what the player's own finger did answers at
    // once, even while the creatures of the last turn are still sounding off
    let isSameMoment = now - lastAsk < 0.012
    lastAsk = now
    var start = now
    if lastStart + Self.stagger.upperBound > now, isSameMoment || !sound.isPlayersOwn {
      start = max(start, lastStart + Self.stagger.lowerBound + random() * (Self.stagger.upperBound - Self.stagger.lowerBound))
    }
    if sound.isFoley && start - now > Self.backlog { return nil }
    let alive = playing.filter { $0.end > start }
    let alike = alive.filter { $0.sound == sound }.count
    if sound.isFoley && (alike >= Self.mostAlike || alive.count >= Self.most) { return nil }
    var hushes: Int?
    if alive.count >= Self.most, let victim = alive.first(where: \.sound.isFoley) ?? alive.first(where: { $0.sound != .solve }) {
      hushes = victim.number
      playing.removeAll { $0.number == victim.number }
    }
    let busy = Set(playing.map(\.number) + (hushes.map { [$0] } ?? []))
    guard let voice = (0..<Self.voices).first(where: { !busy.contains($0) }) else { return nil }
    playing.append(Voice(sound: sound, start: start, end: start + Double(takes[take].length) / sheet.rate, number: voice))
    lastStart = max(lastStart, start)
    // repeats inside one burst get a little quieter each time
    let volume = (0..<alike).reduce(1.0) { v, _ in v * 0.84 }
    return Order(sound: sound, take: take, delay: start - now, volume: volume, voice: voice, hushes: hushes)
  }
}

extension Sound {
  /// Only colour: dropped first when a turn gets busy.
  var isFoley: Bool {
    switch self {
    case .step, .wait, .moth, .whelkMove, .whelkHide, .whelkEmerge, .stumpStep, .stumpBump, .stumpWake, .newtStep, .newtTurn,
      .newtDoze, .newtWake, .emberWarm, .emberCool, .emberStep, .gloamDrift, .beetleCrawl, .beetleGlint:
      true
    default: false
    }
  }

  /// What the player's own finger did.
  var isPlayersOwn: Bool {
    switch self {
    case .step, .blocked, .plant, .pickup, .aim, .wait, .undo, .restart, .ui, .hint, .page, .spot: true
    default: false
    }
  }
}
