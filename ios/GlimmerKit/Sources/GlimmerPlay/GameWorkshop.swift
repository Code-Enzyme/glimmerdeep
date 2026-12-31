import Foundation
import GlimmerCore

/// The cavern in the Workshop's editor.
public struct Editing: Equatable, Sendable {
  public var index: Int
  public var tool = PaintTool.wall
  /// Earlier versions, for Undo.
  var earlier: [Cavern] = []
  /// Passing words for the status line.
  var note = ""
}

/// A finger painting. The whole stroke is one step for Undo.
struct Stroke {
  var before: Cavern
  var first, last: Tile?
  var hasLeft = false
  var hasPainted = false
}

/// The Workshop: the list, the editor and its sheets (SPEC section 26).
extension Game {
  private static let undosKept = 200

  public var workshopIsOpen: Bool { Workshop.isOpen(save, content: content) }

  public func openWorkshop() {
    guard workshopIsOpen else { return device.play(.blocked) }
    device.play(.ui)
    showWorkshop()
  }

  public var canAddCavern: Bool { save.workshop.count < Workshop.maxCaverns }

  public func addCavern() {
    guard canAddCavern else { return device.play(.blocked) }
    let seed = Workshop.nextSeed(save.workshop, r: Double.random(in: 0..<1))
    change { $0.workshop.append(Cavern(seed: seed)) }
    device.play(.ui)
    editing = Editing(index: save.workshop.count - 1)
    showEditor()
  }

  public func edit(_ index: Int) {
    device.play(.ui)
    editing = Editing(index: index)
    showEditor()
  }

  /// The cavern being edited.
  public var cavern: Cavern? {
    guard let editing, save.workshop.indices.contains(editing.index) else { return nil }
    return save.workshop[editing.index]
  }

  /// The tools and options met so far.
  public var met: Workshop.Met {
    // daily caverns are kept by their date, so the ones lit are looked up here
    var known = save
    for key in save.daily.keys {
      if let day = Day(key), let level = Daily.level(content.daily, on: day) { known.levels[level.id] = save.daily[key] }
    }
    return Workshop.met(known, content: content)
  }

  public var editorStatus: String {
    guard let editing else { return "" }
    if isChecking { return "Checking every way…" }
    return editing.note.isEmpty ? editing.tool.hint : editing.note
  }

  public func pick(_ tool: PaintTool) {
    device.play(.ui)
    editing?.tool = tool
    editing?.note = ""
  }

  // MARK: Painting

  public func strokeBegan(at tile: Tile?) {
    guard stroke == nil, sheet == nil, !isChecking, let cavern else { return }
    stroke = Stroke(before: cavern, first: tile, last: tile)
    // a thing of the tool's own kind turns on a tap, when the finger lifts
    if let tile { paint(tile, turning: false) }
  }

  public func strokeMoved(to tile: Tile?) {
    guard let tile, stroke != nil, stroke?.last != tile else { return }
    stroke?.last = tile
    stroke?.hasLeft = true
    paint(tile, turning: false)
  }

  public func strokeEnded(isCancelled: Bool = false) {
    guard let was = stroke else { return }
    if !isCancelled, !was.hasLeft, !was.hasPainted, let first = was.first { paint(first, turning: true) }
    let hasPainted = stroke?.hasPainted ?? false
    stroke = nil
    if hasPainted {
      remember(was.before)
      change { _ in }
    } else if !isCancelled, was.first != nil {
      device.play(.blocked)
    }
  }

  private func paint(_ tile: Tile, turning: Bool) {
    guard let editing, let next = cavern?.painting(editing.tool, at: tile, turning: turning) else { return }
    put(next)
    stroke?.hasPainted = true
    device.play(.step)
  }

  /// A new version of the cavern, not written yet: a stroke writes once, at its end.
  private func put(_ next: Cavern) {
    guard let editing else { return }
    save.workshop[editing.index] = next
    self.editing?.note = ""
  }

  private func remember(_ before: Cavern) {
    editing?.earlier.append(before)
    if let n = editing?.earlier.count, n > Self.undosKept { editing?.earlier.removeFirst(n - Self.undosKept) }
  }

  private func commit(_ next: Cavern) {
    guard let cavern else { return }
    remember(cavern)
    put(next)
    change { _ in }
  }

  public func undoPainting() {
    guard !isChecking, let before = editing?.earlier.popLast() else { return device.play(.blocked) }
    put(before)
    change { _ in }
    device.play(.undo)
  }

  // MARK: Check, play and share

  private func refuse(_ why: String) {
    editing?.note = why
    device.play(.blocked)
  }

  public func checkCavern() async {
    guard let cavern, let editing, !isChecking else { return }
    if let problem = cavern.problem { return refuse(problem) }
    isChecking = true
    device.play(.hint)
    let (checked, text) = await Task.detached(priority: .userInitiated) { cavern.checked() }.value
    isChecking = false
    // changed or left meanwhile: the answer is for another cavern
    guard self.editing?.index == editing.index, self.cavern == cavern else { return }
    put(checked)
    change { _ in }
    self.editing?.note = text
    device.play(checked.check == .lit ? .budOn : .blocked)
    device.announce(text)
  }

  public func playCavern() {
    guard let cavern, !isChecking else { return }
    if let problem = cavern.problem { return refuse(problem) }
    device.play(.ui)
    open(cavern.level, origin: .editor)
  }

  public func shareCavern() {
    guard let cavern, !isChecking else { return }
    guard cavern.canShare, let code = ShareCode.encode(cavern) else { return refuse("Check it first: a code carries its par.") }
    openSheet(.share(code))
  }

  public func copy(_ code: String) {
    device.copy(code)
    device.play(.ui)
  }

  // MARK: Size and options

  public func openSize() {
    guard cavern != nil, !isChecking else { return }
    deleteIsArmed = false
    sizeProblem = nil
    openSheet(.size)
  }

  public func resize(width: Int = 0, height: Int = 0) {
    guard let cavern else { return }
    deleteIsArmed = false
    if let next = cavern.resized(width: width, height: height) {
      sizeProblem = nil
      device.play(.ui)
      return commit(next)
    }
    let w = cavern.width + width
    let h = cavern.height + height
    sizeProblem = !Workshop.widths.contains(w) || !Workshop.heights.contains(h)
      ? "Caverns are \(Workshop.widths.lowerBound) to \(Workshop.widths.upperBound) tiles wide and \(Workshop.heights.lowerBound) to \(Workshop.heights.upperBound) tall."
      : "Wren, a Glowbud or the lantern is in the last \(width != 0 ? "column" : "row"). Move it first."
    device.play(.blocked)
  }

  public func setOption(gloam: Bool? = nil, shutter: Bool? = nil) {
    guard let cavern else { return }
    deleteIsArmed = false
    sizeProblem = nil
    device.play(.ui)
    if (gloam ?? cavern.gloam) != cavern.gloam || (shutter ?? cavern.shutter) != cavern.shutter {
      commit(cavern.setting(gloam: gloam, shutter: shutter))
    }
  }

  /// The first tap asks, the second deletes.
  public func deleteCavern() {
    guard let editing, cavern != nil else { return }
    if !deleteIsArmed {
      deleteIsArmed = true
      sizeProblem = nil
      return device.play(.ui)
    }
    deleteIsArmed = false
    self.editing = nil
    change { $0.workshop.remove(at: editing.index) }
    device.play(.restart)
    showWorkshop()
  }

  // MARK: Playing a code

  public func openCode() {
    codeProblem = nil
    openSheet(.code)
  }

  public func play(code: String) async {
    guard !isChecking else { return }
    if case .failure(let problem) = ShareCode.decode(code) {
      codeProblem = problem.why
      return device.play(.blocked)
    }
    codeProblem = nil
    isChecking = true
    let result = await Task.detached(priority: .userInitiated) { Workshop.play(code: code) }.value
    isChecking = false
    guard sheet == .code else { return }
    switch result {
    case .success(let level):
      closeSheet()
      device.play(.ui)
      open(level, origin: .workshop)
    case .failure(let problem):
      codeProblem = problem.why
      device.play(.blocked)
    }
  }
}

extension PaintTool {
  /// What to do with the tool, for the status line.
  var hint: String {
    switch self {
    case .wren: "Wren: tap where Wren starts."
    case .lantern: "Lantern: tap where it starts, planted."
    case .root, .gate: "\(name): tap one again for the next colour."
    case .stumpcap, .newt, .beetle: "\(name): tap one again to turn it."
    default: "\(name): tap or drag to paint."
    }
  }
}
