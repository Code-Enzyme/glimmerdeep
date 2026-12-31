import GlimmerCore
import GlimmerPlay
import SwiftUI

/// Today's cavern, the streak, and the last seven days.
struct DailyCard: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look

  var body: some View {
    let today = game.today
    let records = game.save.daily
    if let level = Daily.level(game.content.daily, on: today) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .firstTextBaseline) {
          Kicker("Daily Glimmer")
          Spacer(minLength: 10)
          Text(today.label).font(look.sans(14)).foregroundColor(look.ink(.inkFaint)).fixedSize()
        }
        HStack(spacing: 12) {
          VStack(alignment: .leading, spacing: 4) {
            WavyTitle(text: level.name, accent: .amberDeep)
            Text(Daily.streakLine(Daily.streak(records, today: today))).font(look.serif(15, grows: true)).foregroundColor(look.ink(.inkFaint))
              .fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          Button { game.openDaily(today) } label: {
            VStack(spacing: 5) {
              Text("Play").font(look.sans(17, .bold))
              MossRow(stars: records[today.key]?.stars ?? 0)
            }
            .frame(minWidth: 68)
          }
          .buttonStyle(PaperButton(fills: false)).accessibilityLabel("Play today's Daily Glimmer, \(level.name)").accessibilityIdentifier("daily")
        }
        HStack(spacing: 6) {
          ForEach(Daily.week(today: today), id: \.number) { day in
            DayButton(day: day, isToday: day == today, stars: records[day.key]?.stars ?? 0, isOpen: Daily.isOpen(day, today: today, shop: game.save.shop)) {
              game.openDaily(day)
            }
          }
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain).accessibilityLabel("The last seven days")
      }
      .padding(.horizontal, 14).padding(.vertical, 13)
      .paper(wash: .amber).frame(maxWidth: 560).rotationEffect(.degrees(0.3))
    }
  }

  private struct DayButton: View {
    @Environment(\.look) private var look
    var day: Day
    var isToday: Bool
    var stars: Int
    var isOpen: Bool
    var action: () -> Void

    var body: some View {
      let shape = day.number.isMultiple(of: 2) ? Wobble.blob : .blobToo
      Button(action: action) {
        VStack(spacing: 2) {
          Text(String(day.label.prefix(1))).font(look.sans(15, .bold))
          Text(String(day.shortLabel.prefix { $0 != " " })).font(look.sans(14)).foregroundColor(stars > 0 ? .ink : look.ink(.inkFaint))
        }
        .foregroundColor(.ink).frame(maxWidth: .infinity, minHeight: 52)
        .background {
          if isToday { shape.stroke(Color.amberDeep, lineWidth: 3).padding(-4.5) }
          if isOpen || stars > 0 {
            shape.fill(Color.ink.opacity(0.4)).offset(x: 1, y: 2)
            shape.fill(stars > 0 ? Color.amber : .paper)
            shape.strokeBorder(Color.ink, lineWidth: look.isContrast ? 3 : 2)
          } else {
            Stripes(light: Color(hex: 0xE9DCC0), dark: Color(hex: 0xDCCDAE)).clipShape(shape)
            shape.strokeBorder(Color.ink, style: StrokeStyle(lineWidth: look.isContrast ? 3 : 2, dash: [5, 4]))
          }
        }
        .overlay(alignment: .topTrailing) { if !isOpen { LockBadge(size: 20).offset(x: 6, y: -6) } }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(words)
    }

    private var words: String {
      let state = stars > 0 ? "lit, \(stars) of 3 star moss" : isToday ? "not lit yet" : "not lit"
      return "\(day.label), \(isToday ? "today, " : "")\(state)\(isOpen ? "" : ". Part of the Full Expedition.")"
    }
  }
}

/// A chapter, or the Night Garden, with its trail.
struct ChapterCard: View {
  struct Page {
    /// nil for the Night Garden.
    var chapter: Chapter?
    var levels: [LevelDefinition]
    var name: String
    var kicker: String
    var accent: String

    init(_ chapter: Chapter) {
      self.chapter = chapter
      levels = chapter.levels
      name = chapter.name
      kicker = "Chapter \(chapter.id)"
      accent = chapter.accent
    }

    init(night: [LevelDefinition]) {
      levels = night
      name = "The Night Garden"
      kicker = "Deep puzzles"
      accent = Game.gardenAccent
    }
  }

  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room
  var page: Page
  var index: Int

  private var isNight: Bool { page.chapter == nil }
  private var isPaid: Bool { !(page.chapter.map { game.save.shop.opens(chapter: $0.id) } ?? game.save.shop.full) }
  /// What the Night Garden still waits for, once it is bought.
  private var waits: String? {
    guard isNight, !isPaid else { return nil }
    let garden = Garden(save: game.save, content: game.content)
    return garden.isOpen ? nil : garden.note
  }

  var body: some View {
    let accent = Color(accent: page.accent)
    let waits = waits
    let lit = page.levels.filter(game.save.isLit).count
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Wobble.blot.fill(accent).overlay { Wobble.blot.strokeBorder(Color.ink, lineWidth: 2) }.frame(width: 30, height: 30).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Kicker(page.kicker, color: isNight ? Color(hex: 0x2E3C78) : nil)
          WavyTitle(text: page.name, accent: accent, size: room.isRoomy ? 28 : 23)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if isPaid {
          Button("Unlock") { game.openShop(from: page.chapter.map(ShopReason.chapter) ?? .garden) }
            .buttonStyle(PaperButton(kind: .primary, minHeight: 44, fills: false))
            .accessibilityLabel("Unlock \(isNight ? page.name : page.kicker.lowercased()) with the Full Expedition")
        } else if waits == nil {
          Text("\(lit) of \(page.levels.count) lit").font(look.sans(14)).foregroundColor(look.ink(isNight ? Color(hex: 0x34406A) : .inkFaint)).fixedSize()
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background { Wobble(across: [12, 9, 13, 10], down: [12, 9, 13, 10]).strokeBorder(Color.ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            .frame(maxHeight: .infinity, alignment: .top)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      if let waits {
        Text(waits).font(look.serif(15, italic: true, grows: true)).foregroundColor(look.ink(isNight ? Color(hex: 0x34406A) : .inkFaint))
          .fixedSize(horizontal: false, vertical: true).padding(.leading, 40)
      }
      trail(accent)
    }
    .padding(.horizontal, room.isRoomy ? 20 : 14).padding(.top, 12).padding(.bottom, 8)
    .paper(index.isMultiple(of: 2) ? .sheet : .sheetToo, tint: isNight ? Color(hex: 0xDDE4F5) : .paper, wash: isNight ? Color(hex: 0x7FA8FF) : nil)
    .frame(maxWidth: 560).rotationEffect(.degrees(index.isMultiple(of: 2) ? -0.4 : 0.35))
    .accessibilityElement(children: .contain).accessibilityLabel("\(page.kicker): \(page.name)")
  }

  private func trail(_ accent: Color) -> some View {
    let trail = Trail(count: page.levels.count, index: index)
    let next: String? = if case .level(let level, _) = game.nextUp { level.id } else { nil }
    return trail {
      ForEach(Array(page.levels.enumerated()), id: \.element.id) { i, level in
        MapNode(
          level: level, number: level.id.split(separator: "-").last.map(String.init) ?? String(i + 1), accent: accent, record: game.save.levels[level.id],
          isOpen: game.isOpen(level), isNext: level.id == next, isPaid: isPaid,
          why: isPaid ? "Part of the Full Expedition." : (i == 0 ? waits : nil) ?? Paths.lockedWhy, shape: i.isMultiple(of: 2) ? .blobToo : .blob
        ) { game.tapLevel(level) }
        .id(level.id)
      }
    }
    .background { trail.path.accessibilityHidden(true) }
  }
}

/// Places a chapter's caverns on a trail that snakes back on every other row.
struct Trail: Layout {
  static let row = 98.0
  static let top = 34.0
  static let node = 56.0
  var count: Int
  var index: Int

  func points(_ width: Double) -> [CGPoint] {
    let columns = max(3, min(6, Int(width / 76)))
    return (0..<count).map { i in
      let row = i / columns
      let k = i % columns
      let column = row.isMultiple(of: 2) ? k : columns - 1 - k
      return CGPoint(
        x: (Double(column) + 0.5) * width / Double(columns), y: Self.top + Double(row) * Self.row + sin(Double(i) * 1.9 + Double(index) * 1.3) * 7)
    }
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
    let columns = max(3, min(6, Int(width / 76)))
    let rows = (count + columns - 1) / columns
    return CGSize(width: width, height: count == 0 ? 0 : Self.top + Double(rows - 1) * Self.row + Self.node / 2 + 30)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view, at) in zip(subviews, points(bounds.width)) {
      view.place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y - Self.node / 2), anchor: .top, proposal: .unspecified)
    }
  }

  /// The dotted ink line through them.
  var path: some View {
    Dots(trail: self).stroke(Color.ink.opacity(0.62), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.5, 9]))
  }

  private struct Dots: Shape {
    var trail: Trail

    func path(in rect: CGRect) -> Path {
      let points = trail.points(rect.width)
      guard let first = points.first else { return Path() }
      var path = Path()
      // a short lead-in from the page's edge, then a soft curve through every cavern
      path.move(to: CGPoint(x: first.x - 44, y: first.y + 9))
      path.addQuadCurve(to: first, control: CGPoint(x: first.x - 22, y: first.y - 8))
      for (i, (a, b)) in zip(points, points.dropFirst()).enumerated() {
        if abs(b.y - a.y) > Trail.row / 2 {
          let out = a.x > rect.width / 2 ? 34.0 : -34
          path.addCurve(to: b, control1: CGPoint(x: a.x + out, y: a.y + 14), control2: CGPoint(x: b.x + out, y: b.y - 14))
        } else {
          let middle = (a.x + b.x) / 2
          let sag = i.isMultiple(of: 2) ? 9.0 : -9
          path.addCurve(to: b, control1: CGPoint(x: middle, y: a.y + sag), control2: CGPoint(x: middle, y: b.y + sag))
        }
      }
      return path
    }
  }
}

/// One cavern on the trail.
struct MapNode: View {
  @Environment(\.look) private var look
  var level: LevelDefinition
  var number: String
  var accent: Color
  var record: LevelRecord?
  var isOpen: Bool
  var isNext: Bool
  var isPaid: Bool
  var why: String
  var shape: Wobble
  var action: () -> Void
  @State private var shakes = 0.0
  @State private var isUp = false

  var body: some View {
    Button {
      if !isOpen, !isPaid, !look.isStill { withAnimation(.linear(duration: 0.32)) { shakes += 1 } }
      action()
    } label: {
      VStack(spacing: 5) {
        dot.modifier(Shake(count: shakes))
        MossRow(stars: record?.stars ?? 0).frame(height: 15)
      }
      .frame(width: 68).contentShape(Rectangle())
    }
    .buttonStyle(NodeStyle())
    .accessibilityLabel(words).accessibilityIdentifier("level-\(level.id)")
  }

  private var dot: some View {
    Text(number).font(look.serif(23, bold: true)).foregroundColor(color).frame(width: Trail.node, height: Trail.node)
      .background {
        if level.isEncounter { shape.stroke(Color.ink, lineWidth: 4).padding(isNext ? -6 : -2).shadow(color: .ink.opacity(0.6), radius: 6) }
        if isNext { shape.stroke(Color.amber, lineWidth: 4).padding(-2) }
        if isOpen {
          if !level.isEncounter { shape.fill(Color.ink.opacity(0.4)).offset(x: 2, y: 3) }
          shape.fill(record != nil ? accent : isNext ? Color(hex: 0xFFF6E2) : level.isEncounter ? Color(hex: 0x3A2A48) : .paper)
          shape.strokeBorder(Color.ink, lineWidth: 2.5)
        } else {
          let isDark = level.isEncounter
          Stripes(light: Color(hex: isDark ? 0x4A3A58 : 0xE9DCC0), dark: Color(hex: isDark ? 0x3A2A48 : 0xDCCDAE)).clipShape(shape)
          shape.strokeBorder(Color.ink, style: StrokeStyle(lineWidth: 2.5, dash: [6, 4]))
        }
      }
      .overlay(alignment: .topTrailing) { if !isOpen { LockBadge().offset(x: 7, y: -7) } }
      // the next cavern beckons
      .offset(y: isUp ? -3 : 0)
      .animation(isNext && !look.isStill ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true) : nil, value: isUp)
      .onAppear { isUp = isNext && !look.isStill }
  }

  private var color: Color {
    let isDark = level.isEncounter && record == nil && !isNext
    if isOpen { return isDark ? .paper : .ink }
    return isDark ? Color(hex: 0xFFF6E2, opacity: 0.8) : .ink.opacity(look.isContrast ? 1 : 0.66)
  }

  private var words: String {
    let what = level.isEncounter ? ", Gloam encounter" : ""
    guard isOpen else { return "\(level.title)\(what), locked. \(why)" }
    let state = record.map { "\($0.stars) of 3 star moss, best \($0.moves) moves" } ?? "not solved yet"
    return "\(level.title), \(level.name)\(what), \(state)"
  }

  private struct NodeStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 2 : 0)
    }
  }
}

/// The way into the Workshop, after the last chapter.
struct WorkshopCard: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @State private var shakes = 0.0

  var body: some View {
    let isOpen = game.workshopIsOpen
    let count = game.save.workshop.count
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 10) {
        Picture("icon.brush", width: 32, tint: .ink)
        VStack(alignment: .leading, spacing: 2) {
          Kicker("Wren's")
          WavyTitle(text: "Workshop", accent: .amber)
        }
        Spacer(minLength: 8)
        if isOpen {
          Text(count == 0 ? "No caverns yet" : "\(count) cavern\(count == 1 ? "" : "s")").font(look.sans(14)).foregroundColor(look.ink(.inkFaint))
        }
      }
      HStack(spacing: 12) {
        Text(isOpen ? "Make your own caverns and share them with a code." : "Opens when Mossmouth is lit.")
          .font(look.serif(15, italic: true, grows: true)).foregroundColor(look.ink(.inkFaint)).fixedSize(horizontal: false, vertical: true)
          .padding(.leading, 42).frame(maxWidth: .infinity, alignment: .leading)
        Button {
          if !isOpen, !look.isStill { withAnimation(.linear(duration: 0.32)) { shakes += 1 } }
          game.openWorkshop()
        } label: {
          Group { if isOpen { Text("Open") } else { LockBadge() } }.frame(minWidth: 68)
        }
        .buttonStyle(PaperButton(kind: .primary, isOff: !isOpen, fills: false)).modifier(Shake(count: shakes))
        .accessibilityLabel(isOpen ? "Open the Workshop" : "Workshop, locked. Opens when Mossmouth is lit.").accessibilityIdentifier("workshop")
      }
    }
    .padding(.horizontal, 14).padding(.vertical, 12)
    .paper().frame(maxWidth: 560).rotationEffect(.degrees(0.3))
  }
}
