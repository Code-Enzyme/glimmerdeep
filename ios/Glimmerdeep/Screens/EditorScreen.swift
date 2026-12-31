import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// Painting a cavern tile by tile.
struct EditorScreen: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room

  var body: some View {
    if let cavern = game.cavern {
      VStack(spacing: 0) {
        VStack(spacing: 0) {
          TopBar(back: "Back to the Workshop", kicker: cavern.sizeLabel, title: cavern.name, goBack: game.goBack) { Color.clear.frame(width: 52, height: 1) }
            .padding(.top, 6)
          StatusLine(status: .text(game.editorStatus))
        }
        .background {
          LinearGradient(colors: [.plumDeep, .plumBar], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .bottom) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.top, .horizontal])
        }
        if room.isWide {
          HStack(spacing: 0) {
            canvas(cavern)
            ScrollView { LazyVGrid(columns: [GridItem(.fixed(76)), GridItem(.fixed(76))], spacing: 8) { ForEach(game.met.tools, content: tool) }.padding(10) }
              .frame(width: 184).background { Color.plumBar.ignoresSafeArea(edges: .horizontal) }
          }
        } else {
          canvas(cavern)
          tray
        }
        bar(cavern)
      }
      .background { Color.plumDeep.ignoresSafeArea() }
    }
  }

  private func canvas(_ cavern: Cavern) -> some View {
    let picture = CavernPicture(lantern: game.save.lanternInUse)
    // drawn once for each change, not once a frame
    var last: (size: CGSize, left: Double, drawings: [Drawing])?
    func draw(_ size: CGSize, left: Double, right: Double) -> [Drawing] {
      if let last, last.size == size, last.left == left { return last.drawings }
      let drawings = picture.drawings(cavern, width: size.width, height: size.height, left: left, right: right)
      last = (size, left, drawings)
      return drawings
    }
    return GeometryReader { space in
      let size = space.size
      let kept = space.safeAreaInsets   // only the cave runs into it
      ZStack {
        DrawingView(isStill: true) { size, _ in draw(size, left: kept.leading, right: kept.trailing) }
          .padding(.leading, -kept.leading).padding(.trailing, -kept.trailing)
        PaintArea(game: game, cavern: cavern, layout: CavernPicture.layout(cavern, width: size.width, height: size.height))
      }
    }
    .background(Color.plum)
  }

  private var tray: some View {
    ScrollViewReader { scroll in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) { ForEach(game.met.tools) { tool($0).id($0) } }.padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 9)
          .frame(minWidth: room.width)
      }
      .onAppear { if let tool = game.editing?.tool { scroll.scrollTo(tool) } }
    }
    .fixedSize(horizontal: false, vertical: true)
    .background { Color.plumBar.overlay(alignment: .top) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: .horizontal) }
    .accessibilityElement(children: .contain).accessibilityLabel("Tools")
  }

  private func tool(_ tool: PaintTool) -> some View {
    let isOn = game.editing?.tool == tool
    return Button { game.pick(tool) } label: {
      VStack(spacing: 3) {
        Picture(PictureName.tool(tool), width: room.isShort ? 30 : 36).clipShape(RoundedRectangle(cornerRadius: 6))
        Text(tool.shortName).font(look.sans(14)).lineLimit(1).minimumScaleFactor(0.6).foregroundColor(isOn ? .amber : look.light(.paperText))
      }
    }
    .buttonStyle(BarButton(isOn: isOn, minHeight: room.isShort ? 62 : 70)).frame(width: 72)
    .accessibilityElement(children: .ignore).accessibilityLabel(tool.name).accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    .accessibilityIdentifier("paint-\(tool.rawValue)")
  }

  private func bar(_ cavern: Cavern) -> some View {
    HStack(spacing: room.isRoomy ? 12 : 6) {
      item("undo", "Undo", "Undo") { game.undoPainting() }
      item("grid", "Size", "Cavern size and options") { game.openSize() }
      item("hint", "Check", "Check the cavern") { Task { await game.checkCavern() } }
      item("lantern", "Play", "Play the cavern") { game.playCavern() }
      item("share", "Share", "Share the cavern", isOff: !cavern.canShare) { game.shareCavern() }
    }
    .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity)
    .background { Color.plumBar.ignoresSafeArea(edges: [.bottom, .horizontal]) }
  }

  private func item(_ icon: String, _ word: String, _ spoken: String, isOff: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) { BarLabel(icon: icon, word: word) }
      .buttonStyle(BarButton(isOff: isOff || game.isChecking, minHeight: room.isShort ? 58 : 64)).frame(maxWidth: 132)
      .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(.isButton).accessibilityIdentifier("editor-\(word.lowercased())")
  }
}

/// Fingers on the editor's cavern. To VoiceOver each tile is a button that paints.
private struct PaintArea: UIViewRepresentable {
  var game: Game
  var cavern: Cavern
  var layout: CavernPicture.Layout

  func makeUIView(context: Context) -> Area { Area(frame: .zero) }

  func updateUIView(_ view: Area, context: Context) {
    view.game = game
    view.layout = layout
    view.cavern = cavern
  }

  final class Area: UIView {
    var game: Game?
    var layout: CavernPicture.Layout?
    var cavern: Cavern? { didSet { if cavern != oldValue || tiles.isEmpty { describe() } } }
    private var tiles: [Spot] = []

    override init(frame: CGRect) {
      super.init(frame: frame)
      isMultipleTouchEnabled = false
      accessibilityIdentifier = "painting"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code only") }

    private func tile(_ touches: Set<UITouch>) -> Tile? {
      guard let at = touches.first?.location(in: self) else { return nil }
      return layout?.tile(atX: at.x, y: at.y)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { game?.strokeBegan(at: tile(touches)) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { game?.strokeMoved(to: tile(touches)) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { game?.strokeEnded() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { game?.strokeEnded(isCancelled: true) }

    // MARK: VoiceOver

    private final class Spot: UIAccessibilityElement {
      var tile = Tile(0, 0)
      override func accessibilityActivate() -> Bool {
        guard let area = accessibilityContainer as? Area, let game = area.game else { return false }
        game.strokeBegan(at: tile)
        game.strokeEnded()
        return true
      }
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      describe()
    }

    private func describe() {
      guard let cavern, let layout else { return }
      if tiles.count != cavern.width * cavern.height {
        tiles = (0..<cavern.width * cavern.height).map { _ in Spot(accessibilityContainer: self) }
      }
      for (y, row) in cavern.map.enumerated() {
        for (x, character) in row.enumerated() {
          let spot = tiles[y * cavern.width + x]
          spot.tile = Tile(x, y)
          spot.accessibilityLabel = "\(PaintTool.allCases.first { $0.characters.contains(character) }?.name ?? "Floor"), row \(y + 1), column \(x + 1)"
          spot.accessibilityTraits = .button
          spot.accessibilityFrameInContainerSpace = CGRect(
            x: layout.x + Double(x) * layout.tile, y: layout.y + Double(y) * layout.tile, width: layout.tile, height: layout.tile)
        }
      }
      accessibilityElements = tiles
    }
  }
}
