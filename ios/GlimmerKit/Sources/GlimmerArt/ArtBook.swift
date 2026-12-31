import Foundation

/// Every picture in the game, as the steps that paint it. `tools/ios-art.mjs` writes `art.bin` from the web game's own
/// painters and documents the format; `Painter` plays the steps back at whatever pixel size is asked for.
public struct ArtBook: Sendable {
  public static let shared: ArtBook = {
    guard let url = Bundle.module.url(forResource: "art", withExtension: "bin"),
          let data = try? Data(contentsOf: url), let book = try? ArtBook(data) else {
      fatalError("art.bin is missing or damaged: run node tools/ios-export.mjs")
    }
    return book
  }()

  public struct Damaged: Error {}

  /// A picture's number in the book.
  public typealias ID = Int

  public struct RGBA: Hashable, Sendable {
    public var red, green, blue, alpha: UInt8
  }

  public struct Stop: Hashable, Sendable {
    public var offset: Double
    public var color: RGBA
  }

  public enum Blend: Int, Sendable {
    case normal, lighter, atop, erase
  }

  public enum Step: Hashable, Sendable {
    case save, restore
    case concat(a: Double, b: Double, c: Double, d: Double, x: Double, y: Double)
    case alpha(Double)
    case blend(Blend)
    case begin
    case move(x: Double, y: Double)
    case line(x: Double, y: Double)
    case quad(cx: Double, cy: Double, x: Double, y: Double)
    case curve(ax: Double, ay: Double, bx: Double, by: Double, x: Double, y: Double)
    case close
    case clip
    case fill(RGBA)
    case radial(x0: Double, y0: Double, r0: Double, x1: Double, y1: Double, r1: Double, stops: [Stop])
    case linear(x0: Double, y0: Double, x1: Double, y1: Double, stops: [Stop])
    case stroke(RGBA, width: Double)
    case ends(roundCap: Bool, roundJoin: Bool)
    case dash([Double])
    case shadow(RGBA, blur: Double)
    /// Another picture over the whole of this one.
    case child(ID)
    /// Another picture, its own square placed here.
    case image(ID, x: Double, y: Double, width: Double, height: Double)
  }

  public struct Grain: Hashable, Sendable {
    public var amount, x, y: Double
  }

  /// One picture. Lengths are in tiles: the picture's own square is `width` by `height` and may be painted up to
  /// `margin` outside it.
  public struct Picture: Sendable {
    public var isOpaque: Bool
    public var margin, width, height: Double
    public var grain: Grain
    fileprivate var start, count: Int
  }

  public let pictures: [Picture]
  private let names: [String: ID]
  private let colors: [RGBA]
  private let words: [Int16]
  /// The pictures that are not a tile but a whole screen wide.
  private let screens: Set<ID>

  public init(_ data: Data) throws {
    var reader = Reader(bytes: [UInt8](data))
    guard try reader.text(4) == "GART", try reader.u16() == 1 else { throw Damaged() }
    colors = try (0..<Int(reader.u16())).map { _ in
      try RGBA(red: reader.byte(), green: reader.byte(), blue: reader.byte(), alpha: reader.byte())
    }
    var pictures: [Picture] = []
    var words: [Int16] = []
    for _ in 0..<(try reader.u32()) {
      let count = try reader.u32()
      let flags = try reader.u16()
      let head = try (0..<6).map { _ in Double(try reader.i16()) / Self.unit }
      pictures.append(Picture(
        isOpaque: flags & 1 == 1, margin: head[0], width: head[1], height: head[2],
        grain: Grain(amount: head[3], x: head[4], y: head[5]), start: words.count, count: count))
      words.append(contentsOf: try reader.words(count))
    }
    var names: [String: ID] = [:]
    for _ in 0..<(try reader.u32()) {
      let id = Int(try reader.u16())
      guard id < pictures.count else { throw Damaged() }
      names[try reader.text(Int(reader.byte()))] = id
    }
    self.pictures = pictures
    self.names = names
    self.words = words
    screens = Set(names.filter { $0.key.hasPrefix("backdrop.") }.values)
  }

  /// How many pixels a speck of paper grain covers in a picture painted `pixels` wide.
  func grainScale(of id: ID, pixels: Int) -> Double { screens.contains(id) ? 2 : max(1, Double(pixels) / 64) }

  public subscript(name: String) -> ID? { names[name] }

  /// Every name, for checks.
  public var allNames: [String] { names.keys.sorted() }

  private static let unit = 4096.0

  /// The steps of one picture, read from the packed words. Throws only when the file is damaged.
  public func steps(of id: ID) throws -> [Step] {
    guard pictures.indices.contains(id) else { throw Damaged() }
    let picture = pictures[id]
    var at = picture.start
    let end = picture.start + picture.count
    func word() throws -> Int {
      guard at < end else { throw Damaged() }
      defer { at += 1 }
      return Int(words[at])
    }
    func number() throws -> Double { Double(try word()) / Self.unit }
    func color() throws -> RGBA {
      let i = try word()
      guard colors.indices.contains(i) else { throw Damaged() }
      return colors[i]
    }
    func stops() throws -> [Stop] {
      let n = try word()
      guard n >= 0 else { throw Damaged() }
      return try (0..<n).map { _ in Stop(offset: try number(), color: try color()) }
    }
    var out: [Step] = []
    while at < end {
      switch try word() {
      case 0: out.append(.save)
      case 1: out.append(.restore)
      case 2: out.append(try .concat(a: number(), b: number(), c: number(), d: number(), x: number(), y: number()))
      case 3: out.append(try .alpha(number()))
      case 4:
        guard let blend = Blend(rawValue: try word()) else { throw Damaged() }
        out.append(.blend(blend))
      case 5: out.append(.begin)
      case 6: out.append(try .move(x: number(), y: number()))
      case 7: out.append(try .line(x: number(), y: number()))
      case 8: out.append(try .quad(cx: number(), cy: number(), x: number(), y: number()))
      case 9: out.append(try .curve(ax: number(), ay: number(), bx: number(), by: number(), x: number(), y: number()))
      case 10: out.append(.close)
      case 11: out.append(.clip)
      case 12: out.append(try .fill(color()))
      case 13:
        out.append(try .radial(x0: number(), y0: number(), r0: number(), x1: number(), y1: number(), r1: number(), stops: stops()))
      case 14: out.append(try .linear(x0: number(), y0: number(), x1: number(), y1: number(), stops: stops()))
      case 15: out.append(try .stroke(color(), width: number()))
      case 16: out.append(try .ends(roundCap: word() == 1, roundJoin: word() == 1))
      case 17:
        let n = try word()
        guard n >= 0 else { throw Damaged() }
        out.append(.dash(try (0..<n).map { _ in try number() }))
      case 18: out.append(try .shadow(color(), blur: number()))
      case 19: out.append(.child(try known(word())))
      case 20: out.append(try .image(known(word()), x: number(), y: number(), width: number(), height: number()))
      default: throw Damaged()
      }
    }
    return out
  }

  private func known(_ id: Int) throws -> ID {
    guard pictures.indices.contains(id) else { throw Damaged() }
    return id
  }
}

/// Reads little-endian numbers off the front of some bytes.
private struct Reader {
  let bytes: [UInt8]
  var at = 0

  mutating func byte() throws -> UInt8 {
    guard at < bytes.count else { throw ArtBook.Damaged() }
    defer { at += 1 }
    return bytes[at]
  }
  mutating func u16() throws -> UInt16 { UInt16(try byte()) | UInt16(try byte()) << 8 }
  mutating func i16() throws -> Int16 { Int16(bitPattern: try u16()) }
  mutating func u32() throws -> Int { Int(try u16()) | Int(try u16()) << 16 }
  mutating func text(_ n: Int) throws -> String {
    guard at + n <= bytes.count else { throw ArtBook.Damaged() }
    defer { at += n }
    return String(decoding: bytes[at..<(at + n)], as: UTF8.self)
  }
  mutating func words(_ n: Int) throws -> [Int16] {
    guard at + n * 2 <= bytes.count else { throw ArtBook.Damaged() }
    defer { at += n * 2 }
    return (0..<n).map { Int16(bitPattern: UInt16(bytes[at + $0 * 2]) | UInt16(bytes[at + $0 * 2 + 1]) << 8) }
  }
}
