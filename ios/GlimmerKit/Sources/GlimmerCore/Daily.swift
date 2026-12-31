// The Daily Glimmer (SPEC section 15): which cavern a date gets, the records, the streak and who may play which day. No
// clock of its own: callers pass the day.
import Foundation

/// A calendar date with no time and no time zone, written `YYYY-MM-DD`.
public struct Day: Hashable, Sendable, Comparable {
  /// Days since 2026-01-01, the Daily Glimmer's day 0.
  public let number: Int

  public init(number: Int) { self.number = number }

  /// nil for anything that is not a real date.
  public init?(_ key: String) {
    let parts = key.split(separator: "-", omittingEmptySubsequences: false)
    guard key.utf8.count == 10, parts.map(\.utf8.count) == [4, 2, 2], parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
      let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), (1...12).contains(m), d >= 1
    else { return nil }
    let n = Self.civil(y, m, d) - Self.epoch
    self.number = n
    guard self.key == key else { return nil }   // the 30th of February comes back as another day
  }

  /// The player's local calendar date.
  public init(_ date: Date, timeZone: TimeZone = .current) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    number = Self.civil(c.year ?? 2026, c.month ?? 1, c.day ?? 1) - Self.epoch
  }

  public static func < (l: Day, r: Day) -> Bool { l.number < r.number }
  public func adding(_ days: Int) -> Day { Day(number: number + days) }

  private static let epoch = civil(2026, 1, 1)
  private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  /// Days since 1970-01-01 of a Gregorian date (Howard Hinnant's algorithm).
  private static func civil(_ year: Int, _ m: Int, _ d: Int) -> Int {
    let y = m <= 2 ? year - 1 : year
    let era = (y >= 0 ? y : y - 399) / 400
    let yoe = y - era * 400
    let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
  }

  private var parts: (year: Int, month: Int, day: Int) {
    let z = number + Self.epoch + 719468
    let era = (z >= 0 ? z : z - 146096) / 146097
    let doe = z - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let month = mp < 10 ? mp + 3 : mp - 9
    return (yoe + era * 400 + (month <= 2 ? 1 : 0), month, doy - (153 * mp + 2) / 5 + 1)
  }

  public var key: String {
    let p = parts
    func pad(_ n: Int, _ width: Int) -> String { String(repeating: "0", count: max(0, width - String(n).count)) + String(n) }
    return "\(pad(p.year, 4))-\(pad(p.month, 2))-\(pad(p.day, 2))"
  }

  /// "18 Nov"
  public var shortLabel: String {
    let p = parts
    return "\(p.day) \(Self.months[p.month - 1])"
  }

  /// "Wed 18 Nov"
  public var label: String {
    let days = number + Self.epoch
    return "\(Self.weekdays[((days + 4) % 7 + 7) % 7]) \(shortLabel)"
  }
}

public enum Daily {
  /// Days before today that the Full Expedition opens.
  public static let archiveDays = 6
  /// For the first light of today's cavern. [PLACEHOLDER - PLAYTEST]
  public static let glimmer = 1
  static let datesKept = 400

  public static func level(_ pool: [LevelDefinition], on day: Day) -> LevelDefinition? {
    guard !pool.isEmpty else { return nil }
    return pool[((day.number % pool.count) + pool.count) % pool.count]
  }

  /// Real dates only, and only the newest 400.
  static func kept(_ records: [String: LevelRecord]) -> [String: LevelRecord] {
    let days = records.keys.compactMap(Day.init).sorted().suffix(datesKept)
    return Dictionary(uniqueKeysWithValues: days.compactMap { day in records[day.key].map { (day.key, $0) } })
  }

  public struct Streak: Equatable, Sendable {
    public var current: Int
    public var best: Int
  }

  /// `current` runs back from today, or from yesterday while today's cavern is not lit yet.
  public static func streak(_ records: [String: LevelRecord], today: Day) -> Streak {
    let days = Set(records.keys.compactMap(Day.init))
    var current = 0
    var day = days.contains(today) ? today : today.adding(-1)
    while days.contains(day) {
      current += 1
      day = day.adding(-1)
    }
    var best = 0
    var run = 0
    var last: Day?
    for day in days.sorted() {
      run = last.map { $0.adding(1) == day } == true ? run + 1 : 1
      best = max(best, run)
      last = day
    }
    return Streak(current: current, best: best)
  }

  /// The map card's line about the streak.
  public static func streakLine(_ streak: Streak) -> String {
    let best = streak.best > 0 ? " Best \(streak.best)." : ""
    if streak.current > 0 { return "\(streak.current)-day streak, best \(streak.best)" }
    return "Light today's cavern to start a streak.\(best)"
  }

  /// The archive days, then today.
  public static func week(today: Day) -> [Day] { (0...archiveDays).map { today.adding($0 - archiveDays) } }

  /// Today is free; the archive needs the Full Expedition; nothing else is offered.
  public static func isOpen(_ day: Day, today: Day, shop: Shop) -> Bool {
    day == today || (day < today && today.number - day.number <= archiveDays && shop.full)
  }
}

extension Save {
  /// Records a lit daily cavern. Returns the Glimmer it earned: one for the first light of today's, on its own date.
  public mutating func finishDaily(_ day: Day, today: Day, moves: Int, stars: Int) -> (record: LevelRecord, glimmer: Int) {
    let new = LevelRecord(moves: moves, stars: stars)
    let old = daily[day.key]
    let record = old?.best(with: new) ?? new
    daily[day.key] = record
    let glimmer = old == nil && day == today ? Daily.glimmer : 0
    shop.glimmer += glimmer
    return (record, glimmer)
  }
}
