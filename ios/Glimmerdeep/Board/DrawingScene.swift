import GlimmerArt
import SpriteKit

/// Shows a list of drawings, frame after frame. Nodes are kept and only touched when their drawing changed, so a board at
/// rest costs next to nothing.
@MainActor
final class DrawingScene: SKScene {
  /// What to show. The size is in points, the time in seconds.
  var draw: ((CGSize, TimeInterval) -> [Drawing])?
  /// Pixels to a point.
  var density = 2.0
  /// Pictures larger than this many pixels are painted smaller and stretched.
  var finest = 1400

  private struct Key: Hashable {
    var picture: ArtBook.ID
    var pixels: Int
  }

  private struct Cloth {
    var texture: SKTexture
    /// The painted image in units of the picture's own width, and how far it reaches out on the top and the left.
    var width, height, margin: Double
  }

  @MainActor private final class SpriteSlot {
    let node = SKSpriteNode()
    var shown: Sprite?
    var height = 0.0
  }

  @MainActor private final class ShapeSlot {
    let node = SKShapeNode()
    var shown: Shape?
    var height = 0.0
  }

  private var cloths: [Key: Cloth] = [:]
  private var sprites: [SpriteSlot] = []
  private var shapes: [ShapeSlot] = []
  private let shade = SKSpriteNode()
  private let warmth = SKSpriteNode()
  private let edge = SKShapeNode()
  private let edgeLight = SKShapeNode()
  private var darkness: Int?
  private var darkHeight = 0.0

  override init(size: CGSize) {
    super.init(size: size)
    scaleMode = .resizeFill
    backgroundColor = .clear
    for node in [shade, warmth] {
      node.anchorPoint = CGPoint(x: 0, y: 1)
      node.isHidden = true
      addChild(node)
    }
    warmth.blendMode = .add
    for node in [edge, edgeLight] {
      node.lineCap = .round
      node.isHidden = true
      addChild(node)
    }
    edge.strokeColor = UIColor(cgColor: Palette.ink.cgColor)
    edgeLight.strokeColor = UIColor(cgColor: ArtBook.RGBA(hex: 0xFFF3D6).cgColor)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("made in code only") }

  /// Another level or another size: the old textures will not be asked for again.
  func forgetTextures() { cloths.removeAll() }

  override func update(_ now: TimeInterval) {
    guard let draw, size.width > 1, size.height > 1 else { return }
    var spritesUsed = 0
    var shapesUsed = 0
    var hasDark = false
    for (i, drawing) in draw(size, now).enumerated() {
      let z = CGFloat(i * 4)
      switch drawing {
      case .sprite(let sprite):
        if spritesUsed == sprites.count {
          sprites.append(SpriteSlot())
          addChild(sprites[spritesUsed].node)
        }
        show(sprite, in: sprites[spritesUsed], z: z)
        spritesUsed += 1
      case .shape(let shape):
        if shapesUsed == shapes.count {
          shapes.append(ShapeSlot())
          addChild(shapes[shapesUsed].node)
        }
        show(shape, in: shapes[shapesUsed], z: z)
        shapesUsed += 1
      case let .dark(dark, x, y, width, height, glow):
        hasDark = true
        show(dark, CGRect(x: x, y: size.height - y, width: width, height: height), glow: glow, z: z)
      }
    }
    for slot in sprites[spritesUsed...] where !slot.node.isHidden { slot.node.isHidden = true }
    for slot in shapes[shapesUsed...] where !slot.node.isHidden { slot.node.isHidden = true }
    if !hasDark { for node in [shade, warmth, edge, edgeLight] { node.isHidden = true } }
  }

  // MARK: Pictures

  private func show(_ sprite: Sprite, in slot: SpriteSlot, z: CGFloat) {
    let node = slot.node
    if node.zPosition != z { node.zPosition = z }
    if node.isHidden { node.isHidden = false }
    if slot.shown == sprite, slot.height == size.height { return }
    let picture = Gallery.shared.book.pictures[sprite.picture]
    let unit = sprite.width / picture.width
    guard let cloth = cloth(sprite.picture, pixels: pixels(unit)) else {
      node.isHidden = true
      return
    }
    if node.texture !== cloth.texture { node.texture = cloth.texture }
    let high = sprite.height / picture.height
    let width = cloth.width * unit
    let height = cloth.height * high
    node.size = CGSize(width: width, height: height)
    node.position = CGPoint(
      x: sprite.x - cloth.margin * unit + width / 2, y: size.height - (sprite.y - cloth.margin * high + height / 2))
    node.alpha = sprite.alpha
    let blend: SKBlendMode = sprite.adds ? .add : .alpha
    if node.blendMode != blend { node.blendMode = blend }
    slot.shown = sprite
    slot.height = size.height
  }

  /// How finely to paint a picture. Things that swell and shrink a little keep one painting instead of a new one a frame.
  private func pixels(_ unit: Double) -> Int {
    let exact = unit * density
    if unit == unit.rounded(), unit >= 12 { return min(Int(exact.rounded()), finest) }
    let step = 1.19   // a quarter of an octave
    return min(Int(pow(step, (log(max(exact, 8)) / log(step)).rounded(.up)).rounded()), finest)
  }

  private func cloth(_ id: ArtBook.ID, pixels: Int) -> Cloth? {
    let key = Key(picture: id, pixels: pixels)
    if let known = cloths[key] { return known }
    guard let painted = Gallery.shared.paint(id, pixels: pixels) else { return nil }
    let n = Double(pixels)
    let made = Cloth(
      texture: SKTexture(cgImage: painted.image), width: Double(painted.image.width) / n, height: Double(painted.image.height) / n,
      margin: painted.margin)
    cloths[key] = made
    return made
  }

  // MARK: Lines and shapes

  private func show(_ shape: Shape, in slot: ShapeSlot, z: CGFloat) {
    let node = slot.node
    if node.zPosition != z { node.zPosition = z }
    if node.isHidden { node.isHidden = false }
    if slot.shown == shape, slot.height == size.height { return }
    if slot.shown?.parts != shape.parts || slot.shown?.paint != shape.paint || slot.height != size.height {
      var path = path(shape.parts)
      switch shape.paint {
      case .fill: node.lineWidth = 0
      case let .stroke(width, dash):
        if !dash.isEmpty { path = path.copy(dashingWithPhase: 0, lengths: dash.map { CGFloat($0) }) }
        node.lineWidth = width
        node.lineCap = .round
        node.lineJoin = .round
      }
      node.path = path
    }
    if slot.shown?.color != shape.color || slot.shown?.paint != shape.paint {
      let color = UIColor(cgColor: shape.color.cgColor)
      let isFilled = shape.paint == .fill
      node.fillColor = isFilled ? color : .clear
      node.strokeColor = isFilled ? .clear : color
    }
    node.alpha = shape.alpha
    let blend: SKBlendMode = shape.adds ? .add : .alpha
    if node.blendMode != blend { node.blendMode = blend }
    slot.shown = shape
    slot.height = size.height
  }

  /// The game counts y down from the top, SpriteKit up from the bottom.
  private func path(_ parts: [Shape.Part]) -> CGPath {
    let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
    let path = CGMutablePath()
    for part in parts {
      switch part {
      case let .move(x, y): path.move(to: CGPoint(x: x, y: y), transform: flip)
      case let .line(x, y): path.addLine(to: CGPoint(x: x, y: y), transform: flip)
      case let .arc(x, y, rx, ry, from, to):
        let oval = CGAffineTransform(translationX: x, y: y).scaledBy(x: rx, y: ry).concatenating(flip)
        path.move(to: CGPoint(x: cos(from), y: sin(from)), transform: oval)
        path.addArc(center: .zero, radius: 1, startAngle: from, endAngle: to, clockwise: false, transform: oval)
        if to - from >= 2 * .pi - 0.0001 { path.closeSubpath() }
      case let .roundedRect(x, y, width, height, radius):
        let r = min(radius, width / 2, height / 2)
        path.addRoundedRect(in: CGRect(x: x, y: y, width: width, height: height), cornerWidth: r, cornerHeight: r, transform: flip)
      case .close: path.closeSubpath()
      }
    }
    return path
  }

  // MARK: The dark

  private func show(_ dark: Darkness, _ box: CGRect, glow: Double, z: CGFloat) {
    for (i, node) in [shade, warmth].enumerated() {
      node.isHidden = false
      node.position = box.origin
      node.size = box.size
      node.zPosition = z + CGFloat(i)
    }
    warmth.alpha = glow
    if darkness != dark.version {
      let night = Darkness.night
      shade.texture = texture(dark.shade, dark, red: night.red, green: night.green, blue: night.blue)
      warmth.texture = texture(
        dark.warmth, dark, red: UInt8(clamping: dark.tint[0]), green: UInt8(clamping: dark.tint[1]), blue: UInt8(clamping: dark.tint[2]))
    }
    if darkness != dark.version || darkHeight != size.height {
      let tile = box.width / Double(dark.width / Darkness.perTile)
      let path = CGMutablePath()
      for (a, b) in dark.edges {
        path.move(to: CGPoint(x: box.minX + Double(a.x) * tile, y: box.minY - Double(a.y) * tile))
        path.addLine(to: CGPoint(x: box.minX + Double(b.x) * tile, y: box.minY - Double(b.y) * tile))
      }
      for node in [edge, edgeLight] {
        node.path = path
        node.isHidden = dark.edges.isEmpty
      }
      edge.lineWidth = max(3, tile * 0.1)
      edgeLight.lineWidth = max(1.5, tile * 0.045)
    }
    edge.isHidden = dark.edges.isEmpty
    edgeLight.isHidden = dark.edges.isEmpty
    edge.zPosition = z + 2
    edgeLight.zPosition = z + 3
    darkness = dark.version
    darkHeight = size.height
  }

  /// One colour, as strong as `alpha` says at each pixel.
  private func texture(_ alpha: [UInt8], _ dark: Darkness, red: UInt8, green: UInt8, blue: UInt8) -> SKTexture? {
    var bytes = [UInt8](repeating: 0, count: alpha.count * 4)
    for (i, a) in alpha.enumerated() where a > 0 {
      let k = Int(a)
      bytes[i * 4] = UInt8((Int(red) * k + 127) / 255)
      bytes[i * 4 + 1] = UInt8((Int(green) * k + 127) / 255)
      bytes[i * 4 + 2] = UInt8((Int(blue) * k + 127) / 255)
      bytes[i * 4 + 3] = a
    }
    guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
      let image = CGImage(
        width: dark.width, height: dark.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: dark.width * 4, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
        shouldInterpolate: true, intent: .defaultIntent)
    else { return nil }
    return SKTexture(cgImage: image)
  }
}
