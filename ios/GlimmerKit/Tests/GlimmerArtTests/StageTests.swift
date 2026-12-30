import Foundation
import GlimmerCore
import Testing

@testable import GlimmerArt

/// The web game's own board, watched while it played a few caverns (tools/ios-board.mjs): which picture went where, at
/// chosen moments. The Swift board must answer with the same list.
struct BoardCase: Sendable {
  struct Frame: Sendable {
    var at: Double
    var entries: [String]
    var cues: [String]
    var mask: (width: Int, height: Int, shade: [UInt8], warmth: [UInt8])?
  }

  /// What is set after a number of moves. `nil` leaves it alone, `.some(nil)` takes it away.
  struct Marks: Sendable {
    var hint: Stage.Hint??
    var path: [Tile]?
    var coach: Stage.Coach??
    var ahead: Stage.Ahead??
    var press: (Tile, Double)??
    var nudge: Direction??
    var effect: (String, Tile)?
    var highContrast: Bool?
  }

  var id: String
  var accent: String
  var width, height: Double
  var reduced: Bool
  var actions: [Action]
  var marks: [Int: Marks]
  var frames: [Frame]

  static let all: [BoardCase] = {
    let url = Bundle.module.url(forResource: "board", withExtension: "json", subdirectory: "Fixtures")!
    let list = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
    return list.map(BoardCase.init)
  }()

  init(_ json: [String: Any]) {
    func number(_ v: Any?) -> Double { (v as! NSNumber).doubleValue }
    func tile(_ v: Any) -> Tile {
      let v = v as! [String: Any]
      return Tile(Int(number(v["x"])), Int(number(v["y"])))
    }
    id = json["id"] as! String
    accent = json["accent"] as! String
    width = number(json["width"])
    height = number(json["height"])
    reduced = (json["reduced"] as! NSNumber).boolValue
    actions = (json["actions"] as! String).map { Action(rawValue: String($0))! }
    marks = [:]
    for (turn, value) in json["marks"] as! [String: [String: Any]] {
      var m = Marks()
      if let hint = value["hint"] {
        let hint = hint as? [String: Any]
        if let at = hint?["at"] { m.hint = .tile(tile(at)) } else if let dir = hint?["dir"] as? String {
          m.hint = .step(Direction(rawValue: dir)!)
        } else { m.hint = .some(hint == nil ? nil : .wren) }
      }
      if let path = value["path"] { m.path = (path as? [Any])?.map(tile) ?? [] }
      if let coach = value["coach"] {
        m.coach = .some((coach as? [String: Any]).map { c in
          let at = tile(c)
          let target: Tutorial.Target = switch c["kind"] as! String {
          case "wren": .wren(at)
          case "creature": .creature(c["id"] as! String, at)
          default: .tile(at)
          }
          return Stage.Coach(target: target, gesture: Stage.Gesture(c["gesture"] as? String))
        })
      }
      if let ahead = value["preview"] {
        m.ahead = .some((ahead as? [String: Any]).map { a in
          Stage.Ahead(from: tile(a), to: a["to"].flatMap { $0 is NSNull ? nil : tile($0) })
        })
      }
      if let press = value["press"] { m.press = .some((press as? [String: Any]).map { (tile($0), number($0["dur"])) }) }
      if let nudge = value["nudge"] { m.nudge = .some((nudge as? String).flatMap(Direction.init)) }
      if let effect = value["effect"] as? [String: Any] { m.effect = (effect["type"] as! String, tile(effect)) }
      m.highContrast = (value["highContrast"] as? NSNumber)?.boolValue
      marks[Int(turn)!] = m
    }
    var before: [String] = []
    frames = (json["frames"] as! [[String: Any]]).map { f in
      var entries: [String] = []
      for e in f["entries"] as! [Any] {
        if let text = e as? String { entries.append(text) } else {
          for _ in 0..<Int(number(e)) { entries.append(before[entries.count]) }
        }
      }
      before = entries
      let mask = (f["mask"] as? [String: Any]).map { m in
        (width: Int(number(m["w"])), height: Int(number(m["h"])),
         shade: [UInt8](Data(base64Encoded: m["shade"] as! String)!), warmth: [UInt8](Data(base64Encoded: m["warmth"] as! String)!))
      }
      return Frame(at: number(f["at"]), entries: entries, cues: f["cues"] as! [String], mask: mask)
    }
  }
}

/// One thing on the board, in the export's words: what it is, then its numbers.
private struct Entry {
  var what: String
  var numbers: [Double]
  /// The words after the numbers that must match exactly.
  var tail = ""

  /// From the fixture, for instance "floor.3 58 58 50 50 1 0" or "stroke #24162E 5 5 9 9 1 0 2.4 8/7".
  init(_ text: String) {
    var words = text.split(separator: " ").map(String.init)
    what = words.removeFirst()
    if what == "fill" || what == "stroke" { what += " " + words.removeFirst().uppercased() }
    if what.hasPrefix("stroke") { tail = words.removeLast() }
    numbers = words.map { Double($0)! }
  }

  init(what: String, numbers: [Double], tail: String = "") {
    self.what = what
    self.numbers = numbers
    self.tail = tail
  }

  /// Painted, but too faint to see.
  var isUnseen: Bool { numbers.count > 5 && numbers[4] < 0.005 }

  func matches(_ other: Entry, _ book: ArtBook) -> Bool {
    let sameThing = what == other.what || (book[what] != nil && book[what] == book[other.what])
    return sameThing && numbers.count == other.numbers.count && zip(numbers, other.numbers).allSatisfy { abs($0 - $1) <= 0.35 }
      && dashes(tail, other.tail)
  }

  private func dashes(_ a: String, _ b: String) -> Bool {
    let a = a.split(separator: "/").map { Double($0) }
    let b = b.split(separator: "/").map { Double($0) }
    return a.count == b.count && zip(a, b).allSatisfy { p, q in p == q || (p != nil && q != nil && abs(p! - q!) < 0.02) }
  }
}

private func hex(_ c: ArtBook.RGBA) -> String {
  if c.alpha < 255 { return "RGBA(\(c.red),\(c.green),\(c.blue),\((Double(c.alpha) / 255 * 10).rounded() / 10))" }
  return "#" + [c.red, c.green, c.blue].map { String(format: "%02X", $0) }.joined()
}

/// The board's answer as entries, leaving out what the fixture leaves out.
private func entries(_ drawings: [Drawing], names: [ArtBook.ID: String], motes: Bool) -> [Entry] {
  var out: [Entry] = []
  var bramble = 0
  for drawing in drawings {
    switch drawing {
    case .dark: out.append(Entry(what: "dark", numbers: []))
    case .sprite(let s):
      let name = names[s.picture]!
      if name.hasPrefix("backdrop") { out.append(Entry(what: "backdrop", numbers: [])); continue }
      if name.hasPrefix("mote") && !motes { continue }
      if name.hasPrefix("light") {
        out.append(Entry(what: "light", numbers: [s.x, s.y, s.x + s.width, s.y + s.height, s.alpha, s.adds ? 1 : 0]))
        if name == "light.bramble" { bramble = 3 }
        continue
      }
      out.append(Entry(what: bramble > 0 ? "bramble" : name, numbers: [s.x, s.y, s.width, s.height, s.alpha, s.adds ? 1 : 0]))
      bramble -= 1
    case .shape(let s):
      let box = box(s.parts)
      var entry = Entry(what: "fill \(hex(s.color))", numbers: [box.0, box.1, box.2, box.3, s.alpha, s.adds ? 1 : 0])
      if case .stroke(let width, let dash) = s.paint {
        entry.what = "stroke \(hex(s.color))"
        entry.numbers.append(width)
        entry.tail = dash.isEmpty ? "-" : dash.map { String($0) }.joined(separator: "/")
      }
      out.append(entry)
    }
  }
  return out
}

private func box(_ parts: [Shape.Part]) -> (Double, Double, Double, Double) {
  var xs: [Double] = [], ys: [Double] = []
  func add(_ x: Double, _ y: Double) {
    xs.append(x)
    ys.append(y)
  }
  for part in parts {
    switch part {
    case .move(let x, let y), .line(let x, let y): add(x, y)
    case .arc(let x, let y, let rx, let ry, let from, let to):
      for i in 0...96 {
        let a = from + (to - from) * Double(i) / 96
        add(x + rx * cos(a), y + ry * sin(a))
      }
    case .roundedRect(let x, let y, let w, let h, _):
      add(x, y)
      add(x + w, y + h)
    case .close: break
    }
  }
  return (xs.min()!, ys.min()!, xs.max()!, ys.max()!)
}

@Suite struct StageTests {
  @Test(arguments: BoardCase.all.indices) func theBoardLooksTheSameAsTheWebGames(_ index: Int) throws {
    let test = BoardCase.all[index]
    let book = ArtBook.shared
    var names: [ArtBook.ID: String] = [:]
    for name in book.allNames where names[book[name]!] == nil { names[book[name]!] = name }

    var now = test.frames[0].at
    var cues: [String] = []
    let stage = Stage(clock: { now })
    stage.onCue = { cues.append($0.rawValue) }
    stage.onSettled = { cues.append("settled") }
    stage.onCelebrated = { cues.append("celebrated") }
    stage.reduced = test.reduced
    var state = try GameState(#require(GameContent.shared.level(id: test.id)))
    stage.setLevel(state, accent: test.accent)
    stage.resize(width: test.width, height: test.height)
    stage.brambleFlies = true
    #expect(stage.layout?.tile == 50)

    var frame = 0
    var wrong = 0
    func shoot() {
      let want = test.frames[frame]
      #expect(abs(now - want.at) < 0.001, "frame \(frame) of \(test.id)")
      now = want.at
      let drawings = stage.frame(at: now)
      let got = entries(drawings, names: names, motes: frame == 0).filter { !$0.isUnseen }
      let expected = want.entries.map(Entry.init).filter { !$0.isUnseen }
      if !test.reduced || frame > 0 {
        if got.count != expected.count { Issue.record("\(test.id) frame \(frame): \(got.count) things, not \(expected.count)"); wrong += 1 }
        for (g, e) in zip(got, expected) where !g.matches(e, book) && wrong < 4 {
          wrong += 1
          Issue.record("\(test.id) frame \(frame): \(g.what) \(g.numbers) \(g.tail), not \(e.what) \(e.numbers) \(e.tail)")
        }
      }
      #expect(cues == want.cues, "\(test.id) frame \(frame)")
      cues = []
      if let mask = want.mask {
        let dark = drawings.compactMap { if case .dark(let d, _, _, _, _, _) = $0 { d } else { nil } }.first!
        #expect(dark.width == mask.width && dark.height == mask.height)
        let base = dark.shade.max()!
        let off = dark.shade.indices.filter { i in
          let inside = mask.shade[i] != 0 || mask.warmth[i] != 0
          return inside
            ? abs(Int(dark.shade[i]) - Int(mask.shade[i])) > 1 || abs(Int(dark.warmth[i]) - Int(mask.warmth[i])) > 1
            : dark.warmth[i] != 0 || (dark.shade[i] != base && dark.shade[i] > 1)
        }
        #expect(off.isEmpty, "\(test.id) frame \(frame): \(off.count) dark pixels differ")
      }
      frame += 1
    }
    func mark(_ turn: Int) {
      guard let m = test.marks[turn] else { return }
      if let hint = m.hint { stage.hint = hint }
      if let path = m.path { stage.path = path }
      if let coach = m.coach { stage.coach = coach }
      if let ahead = m.ahead { stage.ahead = ahead }
      if let press = m.press { stage.press = press.map { Stage.Press(tile: $0.0, since: now, wait: $0.1) } }
      if let nudge = m.nudge { stage.nudge(nudge) }
      if let (kind, tile) = m.effect { kind == "cross" ? stage.cross(tile) : stage.sketch(tile) }
      if let high = m.highContrast { stage.highContrast = high }
    }

    mark(0)
    shoot()
    for (i, action) in test.actions.enumerated() {
      now += 137
      let next = try #require(state.step(action))
      stage.play(from: state, to: next, facing: action.direction)
      mark(i + 1)
      let start = now
      for ms in [30.0, 100, 180, 260, 420] {
        now = start + ms
        shoot()
      }
      if next.solved {
        stage.celebrate()
        let lit = now
        for ms in [60.0, 500, 1100, 1400] {
          now = lit + ms
          shoot()
        }
        stage.endCelebration()
      }
      if i == 1 {
        stage.glide(from: next, to: state)
        for ms in [40.0, 90] {
          now += ms
          shoot()
        }
        stage.glide(from: state, to: next)
        now += 300
        shoot()
      }
      state = next
    }
    #expect(frame == test.frames.count)
  }

  /// The outer screen of a folding iPhone keeps a strip on its right for the clock and the camera. The cave fills the strip;
  /// the grid, and every tile a finger can touch, stays out of it.
  @Test func theGridStaysClearOfTheEdgesThePhoneKeeps() throws {
    let stage = Stage(clock: { 0 })
    let level = try #require(GameContent.shared.level(id: "1-1"))
    try stage.setLevel(GameState(level), accent: BoardCase.all[0].accent)
    stage.resize(width: 382, height: 500)
    let plain = try #require(stage.layout)

    stage.resize(width: 466, height: 500, right: 84)
    #expect(stage.layout == plain, "the same grid in the same place as on a screen without the strip")
    stage.resize(width: 466, height: 500, left: 84)
    #expect(stage.layout?.tile == plain.tile)
    #expect(stage.layout?.x == plain.x + 84)

    // open and on its side, the bar at the bottom of the screen lies over the cave too
    stage.resize(width: 382, height: 534, bottom: 34)
    #expect(stage.layout == plain)

    stage.resize(width: 466, height: 500, right: 84)
    let cave = stage.frame(at: 0).compactMap { if case .sprite(let s) = $0 { s } else { nil } }
    #expect(cave.contains { $0.x <= 0 && $0.x + $0.width >= 466 }, "the cave reaches both edges of the screen")
  }
}
