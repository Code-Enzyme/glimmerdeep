#if canImport(CoreGraphics)
import CoreGraphics
import Foundation

/// Paints the book's pictures with Core Graphics and keeps what it painted. A picture is painted once for each pixel
/// size, then only copied, so a frame costs a few hundred copies and nothing else.
public final class Painter {
  public struct Painted {
    public let image: CGImage
    /// How far the image reaches outside the picture's own square, in tiles.
    public let margin: Double
  }

  private struct Key: Hashable {
    let id: ArtBook.ID
    let pixels: Int
  }

  private let book: ArtBook
  private var cache: [Key: Painted] = [:]
  private var grain: CGImage?
  private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

  public init(book: ArtBook = .shared) {
    self.book = book
  }

  /// Forgets every picture except the ones painted at these sizes (a rotation or another board leaves old ones behind).
  public func keepOnly(pixels: Set<Int>) {
    cache = cache.filter { pixels.contains($0.key.pixels) }
  }

  public func forgetAll() {
    cache.removeAll()
  }

  /// The picture with its tile `pixels` wide.
  public func paint(_ id: ArtBook.ID, pixels: Int) -> Painted? {
    let pixels = min(max(pixels, 8), 2048)
    let key = Key(id: id, pixels: pixels)
    if let done = cache[key] { return done }
    guard let made = make(id, pixels: pixels) else { return nil }
    cache[key] = made
    return made
  }

  public func paint(_ name: String, pixels: Int) -> Painted? {
    book[name].flatMap { paint($0, pixels: pixels) }
  }

  // MARK: Playing the steps

  private func make(_ id: ArtBook.ID, pixels: Int) -> Painted? {
    let picture = book.pictures[id]
    guard let steps = try? book.steps(of: id) else { return nil }
    let size = CGFloat(pixels)
    let margin = (size * picture.margin).rounded()
    let width = Int((size * picture.width).rounded(.up) + 2 * margin)
    let height = Int((size * picture.height).rounded(.up) + 2 * margin)
    let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Self.space, bitmapInfo: info)
    else { return nil }
    // y runs down, one unit is one tile, and the origin is the top left of the picture's own square
    let base = CGAffineTransform(a: size, b: 0, c: 0, d: -size, tx: margin, ty: CGFloat(height) - margin)
    context.saveGState()
    context.concatenate(base)
    context.interpolationQuality = .high
    // creatures and their fine lines never get thinner than about a pixel
    let thinnest = picture.margin > 0 ? 1.15 / size : 0
    var path = CGMutablePath()
    var glowing = false
    var glowingBefore: [Bool] = []

    for step in steps {
      switch step {
      case .save:
        context.saveGState()
        glowingBefore.append(glowing)
      case .restore:
        // a stray restore must not undo the size this picture is painted at
        guard let before = glowingBefore.popLast() else { continue }
        context.restoreGState()
        glowing = before
      case let .concat(a, b, c, d, x, y): context.concatenate(CGAffineTransform(a: a, b: b, c: c, d: d, tx: x, ty: y))
      case let .alpha(value): context.setAlpha(value)
      case let .blend(blend): context.setBlendMode(blend.mode)
      case .begin: path = CGMutablePath()
      case let .move(x, y): path.move(to: CGPoint(x: x, y: y))
      case let .line(x, y): path.addLine(to: CGPoint(x: x, y: y))
      case let .quad(cx, cy, x, y): path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
      case let .curve(ax, ay, bx, by, x, y):
        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
      case .close: path.closeSubpath()
      case .clip:
        context.addPath(path)
        context.clip()
      case let .fill(color):
        context.setFillColor(color.cgColor)
        context.addPath(path)
        context.fillPath()
      case let .radial(x0, y0, r0, x1, y1, r1, stops):
        paintGradient(in: context, path: path, stops: stops, glowing: glowing) { gradient in
          context.drawRadialGradient(
            gradient, startCenter: CGPoint(x: x0, y: y0), startRadius: r0, endCenter: CGPoint(x: x1, y: y1), endRadius: r1,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
      case let .linear(x0, y0, x1, y1, stops):
        paintGradient(in: context, path: path, stops: stops, glowing: glowing) { gradient in
          context.drawLinearGradient(
            gradient, start: CGPoint(x: x0, y: y0), end: CGPoint(x: x1, y: y1),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
      case let .stroke(color, width):
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(max(width, thinnest))
        context.addPath(path)
        context.strokePath()
      case let .ends(roundCap, roundJoin):
        context.setLineCap(roundCap ? .round : .butt)
        context.setLineJoin(roundJoin ? .round : .miter)
      case let .dash(lengths): context.setLineDash(phase: 0, lengths: lengths.map { CGFloat($0) })
      case let .shadow(color, blur):
        glowing = blur > 0
        context.setShadow(offset: .zero, blur: blur * size, color: glowing ? color.cgColor : nil)
      case let .child(id):
        guard let child = paint(id, pixels: pixels) else { continue }
        context.saveGState()
        context.concatenate(context.ctm.inverted())
        context.draw(child.image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.restoreGState()
      case let .image(id, x, y, wide, tall):
        place(id, in: context, rect: CGRect(x: x, y: y, width: wide, height: tall))
      }
    }
    for _ in glowingBefore { context.restoreGState() }
    context.restoreGState()
    stamp(picture.grain, on: context, scale: book.grainScale(of: id, pixels: pixels), width: width, height: height)
    guard let image = context.makeImage() else { return nil }
    return Painted(image: image, margin: Double(margin / size))
  }

  private func paintGradient(
    in context: CGContext, path: CGPath, stops: [ArtBook.Stop], glowing: Bool, draw: (CGGradient) -> Void
  ) {
    let colors = stops.map(\.color.cgColor) as CFArray
    guard let gradient = CGGradient(colorsSpace: Self.space, colors: colors, locations: stops.map { CGFloat($0.offset) }) else { return }
    context.saveGState()
    // a glow (the lit lantern's) is cast by the shape as one thing, so it is painted in a layer of its own first
    if glowing { context.beginTransparencyLayer(auxiliaryInfo: nil) }
    context.saveGState()
    context.addPath(path)
    context.clip()
    draw(gradient)
    context.restoreGState()
    if glowing { context.endTransparencyLayer() }
    context.restoreGState()
  }

  /// Another picture, painted at the size it will be seen and set down with its own square on `rect`.
  private func place(_ id: ArtBook.ID, in context: CGContext, rect: CGRect) {
    let picture = book.pictures[id]
    let seen = abs(rect.width * hypot(context.ctm.a, context.ctm.b)) / picture.width
    let pixels = min(max(Int(seen.rounded()), 8), 2048)
    guard let painted = paint(id, pixels: pixels) else { return }
    let kx = rect.width / (picture.width * CGFloat(pixels))
    let ky = rect.height / (picture.height * CGFloat(pixels))
    let margin = CGFloat(painted.margin) * CGFloat(pixels)
    let box = CGRect(
      x: rect.minX - margin * kx, y: rect.minY - margin * ky,
      width: CGFloat(painted.image.width) * kx, height: CGFloat(painted.image.height) * ky)
    context.saveGState()
    context.translateBy(x: box.minX, y: box.maxY)   // images draw y up
    context.scaleBy(x: 1, y: -1)
    context.draw(painted.image, in: CGRect(origin: .zero, size: box.size))
    context.restoreGState()
  }

  // MARK: Paper grain

  private func stamp(_ grain: ArtBook.Grain, on context: CGContext, scale: Double, width: Int, height: Int) {
    guard grain.amount > 0, let tile = grainTile() else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.setBlendMode(.sourceAtop)
    context.setAlpha(grain.amount)
    context.interpolationQuality = .low
    let step = CGFloat(Double(Grains.side) * scale)
    var y = CGFloat(height) - step - grain.y * step
    while y > -step {
      var x = grain.x * step
      while x < CGFloat(width) {
        context.draw(tile, in: CGRect(x: x, y: y, width: step, height: step))
        x += step
      }
      y -= step
    }
  }

  private func grainTile() -> CGImage? {
    if let grain { return grain }
    let bytes = Data(Grains.premultiplied())
    guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
    grain = CGImage(
      width: Grains.side, height: Grains.side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Grains.side * 4,
      space: Self.space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    return grain
  }
}

extension ArtBook.RGBA {
  public var cgColor: CGColor {
    CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: CGFloat(alpha) / 255)
  }
}

extension ArtBook.Blend {
  var mode: CGBlendMode {
    switch self {
    case .normal: .normal
    case .lighter: .plusLighter
    case .atop: .sourceAtop
    case .erase: .destinationOut
    }
  }
}
#endif
