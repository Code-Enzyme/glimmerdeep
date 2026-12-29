import GlimmerCore
import SwiftUI

/// One star moss. Earned ones are filled, the others a dashed outline: the difference is in the shape, not only in colour.
struct Moss: View {
  @Environment(\.look) private var look
  var isEarned: Bool
  var size = 14.0

  var body: some View {
    let unit = size / 24
    ZStack {
      if isEarned {
        Sprig().fill(Color.amber)
        Sprig().stroke(Color.ink, style: StrokeStyle(lineWidth: 2 * unit, lineJoin: .round))
        Circle().fill(Color.ink).frame(width: 3.8 * unit, height: 3.8 * unit).offset(y: 0.6 * unit)
      } else {
        Sprig().stroke(
          Color.ink.opacity(look.isContrast ? 1 : 0.5), style: StrokeStyle(lineWidth: 1.8 * unit, lineJoin: .round, dash: [2.4 * unit, 2.2 * unit]))
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }

  /// A soft five-pointed sprig.
  private struct Sprig: Shape {
    func path(in rect: CGRect) -> Path {
      let unit = rect.width / 24
      return Path { p in
        for i in 0..<10 {
          let r = (i % 2 == 0 ? 10 : 4.7) * unit
          let a = -Double.pi / 2 + Double(i) * .pi / 5
          let at = CGPoint(x: rect.minX + 12 * unit + r * cos(a), y: rect.minY + 12.6 * unit + r * sin(a))
          if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
        }
        p.closeSubpath()
      }
    }
  }
}

struct MossRow: View {
  var stars: Int
  var size = 14.0

  var body: some View {
    HStack(spacing: 1) { ForEach(0..<3, id: \.self) { Moss(isEarned: stars > $0, size: size) } }
  }
}

/// A Glowbud in the status line: filled and shining when in bloom.
struct BloomMark: View {
  var isOn: Bool

  var body: some View {
    Canvas { context, size in
      let u = size.width / 16
      func circle(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: (8 - r) * u, y: (8 - r) * u, width: 2 * r * u, height: 2 * r * u)) }
      if isOn {
        context.fill(circle(5.2), with: .color(.amber))
        context.stroke(circle(5.2), with: .color(.paper), lineWidth: 1.6 * u)
        var rays = Path()
        for (a, b) in [((8.0, 1.0), (8.0, 4.0)), ((8, 12), (8, 15)), ((1, 8), (4, 8)), ((12, 8), (15, 8))] {
          rays.move(to: CGPoint(x: a.0 * u, y: a.1 * u))
          rays.addLine(to: CGPoint(x: b.0 * u, y: b.1 * u))
        }
        context.stroke(rays, with: .color(.amber), style: StrokeStyle(lineWidth: 1.6 * u, lineCap: .round))
      } else {
        context.stroke(circle(4.4), with: .color(Color(hex: 0xBFAF93)), style: StrokeStyle(lineWidth: 1.6 * u, dash: [2 * u, 2 * u]))
      }
    }
    .frame(width: 14, height: 14)
    .accessibilityHidden(true)
  }
}

/// One move of a hint's way: an arrow, the lantern, or a pause for Wait. The one to make now is brighter and larger.
struct WayMark: View {
  @Environment(\.look) private var look
  var action: Action
  var isNext: Bool

  var body: some View {
    let color = isNext ? Color(hex: look.isContrast ? 0xFFD27A : 0xF2B04C) : look.light(Color(hex: 0xBFAF93))
    Canvas { context, size in
      let u = size.width / 16
      func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * u, y: y * u) }
      var p = Path()
      switch action {
      case .lantern:
        p.move(to: at(6.2, 3.2))
        p.addLine(to: at(9.8, 3.2))
        p.move(to: at(5.4, 5.2))
        p.addLine(to: at(10.6, 5.2))
        p.addLine(to: at(9.9, 12.6))
        p.addLine(to: at(6.1, 12.6))
        p.closeSubpath()
        context.fill(Path(ellipseIn: CGRect(x: 6.5 * u, y: 7.5 * u, width: 3 * u, height: 3 * u)), with: .color(color))
      case .wait:
        p.move(to: at(6, 4.5))
        p.addLine(to: at(6, 11.5))
        p.move(to: at(10, 4.5))
        p.addLine(to: at(10, 11.5))
      default:
        p.move(to: at(3, 8))
        p.addLine(to: at(12, 8))
        p.move(to: at(8.5, 4.2))
        p.addLine(to: at(12.3, 8))
        p.addLine(to: at(8.5, 11.8))
        let turn: Double = [.north: -90, .east: 0, .south: 90, .west: 180][action.direction ?? .east] ?? 0
        p = p.applying(
          CGAffineTransform(translationX: 8 * u, y: 8 * u).rotated(by: turn * .pi / 180).translatedBy(x: -8 * u, y: -8 * u))
      }
      context.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.7 * u, lineCap: .round, lineJoin: .round))
    }
    .frame(width: isNext ? 20 : 16, height: isNext ? 20 : 16)
    .accessibilityHidden(true)
  }
}
