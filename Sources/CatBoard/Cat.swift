import SwiftUI

struct Cat: Shape {
  var asleep = false
  func path(in rect: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: 2, y: 9))
    p.addLine(to: CGPoint(x: 1.5, y: 2))
    p.addQuadCurve(to: CGPoint(x: 7, y: 5), control: CGPoint(x: 2, y: 1))
    p.addQuadCurve(to: CGPoint(x: 13, y: 5), control: CGPoint(x: 10, y: 4))
    p.addQuadCurve(to: CGPoint(x: 18.5, y: 2), control: CGPoint(x: 18, y: 1))
    p.addLine(to: CGPoint(x: 18, y: 9))
    p.addCurve(
      to: CGPoint(x: 2, y: 9), control1: CGPoint(x: 22, y: 21), control2: CGPoint(x: -2, y: 21))
    for x in [6.5, 13.5] {
      if asleep {
        p.move(to: CGPoint(x: x - 1.3, y: 10))
        p.addQuadCurve(to: CGPoint(x: x + 1.3, y: 10), control: CGPoint(x: x, y: 12))
      } else {
        p.move(to: CGPoint(x: x, y: 10))
        p.addLine(to: CGPoint(x: x, y: 11.3))
      }
    }
    p.move(to: CGPoint(x: 9, y: 13))
    p.addQuadCurve(to: CGPoint(x: 11, y: 13), control: CGPoint(x: 10, y: 15))
    return p.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 20))
  }
}

// Shared vector artwork for the app icon and the popover. Coordinates are
// in a 160 × 110 design space, with the origin at the upper left.
enum Tabby {
  static func draw(_ c: CGContext, asleep: Bool, time: Double = 0) {
    c.saveGState()
    defer { c.restoreGState() }
    func ink(_ rgb: Int) -> CGColor {
      CGColor(
        red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    let outline = 0x382c39
    let fur = 0xffae55
    let stripe = 0xe77534
    let cream = 0xfff3d6
    c.setLineJoin(.round)
    c.setLineCap(.round)
    func fill(_ shape: CGPath, _ color: Int, edge: CGFloat = 0) {
      c.addPath(shape)
      c.setFillColor(ink(color))
      c.setStrokeColor(ink(outline))
      c.setLineWidth(edge)
      c.drawPath(using: edge > 0 ? .fillStroke : .fill)
    }
    func round(
      _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Int,
      _ edge: CGFloat = 0
    ) {
      fill(
        CGPath(
          roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
          transform: nil), color, edge: edge)
    }
    func oval(
      _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Int, _ edge: CGFloat = 0
    ) {
      fill(
        CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil), color,
        edge: edge)
    }
    func line(_ path: CGPath, _ width: CGFloat, _ color: Int = 0x382c39) {
      c.addPath(path)
      c.setStrokeColor(ink(color))
      c.setLineWidth(width)
      c.strokePath()
    }
    func arc(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ width: CGFloat, _ color: Int = 0x382c39) {
      let p = CGMutablePath()
      p.move(to: CGPoint(x: x, y: y))
      p.addQuadCurve(to: CGPoint(x: x + 10, y: y), control: CGPoint(x: x + 5, y: y + h))
      line(p, width, color)
    }
    // Tail, haunches and a striped back.
    let wave = sin(time * 1.9)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 112, y: 76))
    tail.addCurve(
      to: CGPoint(x: 144, y: asleep ? 62 : 30 + wave * 4), control1: CGPoint(x: 163, y: 90),
      control2: CGPoint(x: 147 + wave * 6, y: 52))
    line(tail, 16)
    line(tail, 11, fur)
    if !asleep { oval(138.5, 24.5 + wave * 4, 11, 11, cream) }
    let rise: CGFloat = asleep ? 46 + wave * 2 : 39
    oval(56, rise, 81, 84 - rise, fur, 3)
    for i in 0..<3 {
      round(89 + CGFloat(i) * 10, rise + 2, 5, 10, 2.5, stripe)
    }
    // Keyboard
    round(9, 75, 134, 26, 7, 0x58718a, 2.8)
    round(9, 74, 134, 22, 6, 0xdde9f2, 2.5)
    for y in [79, 86] {
      for i in 0..<12 where y == 79 || !(3...8).contains(i) {
        round(17 + CGFloat(i) * 10, CGFloat(y), 8, 5, 1.5, 0x597088)
      }
    }
    round(47, 86, 58, 5, 1.5, 0x597088)
    c.saveGState()
    c.translateBy(x: 62, y: asleep ? 56 + wave : 46)
    if asleep { c.rotate(by: -0.09) }
    for side in [-1.0, 1.0] {
      c.saveGState()
      c.scaleBy(x: side, y: 1)
      let ear = CGMutablePath()
      ear.move(to: CGPoint(x: 10, y: -19))
      ear.addQuadCurve(to: CGPoint(x: 30, y: -35), control: CGPoint(x: 24, y: -36))
      ear.addQuadCurve(to: CGPoint(x: 34, y: -5), control: CGPoint(x: 35, y: -34))
      ear.closeSubpath()
      fill(ear, fur, edge: 3)
      let inner = CGMutablePath()
      inner.addLines(between: [
        CGPoint(x: 19, y: -18), CGPoint(x: 28, y: -29), CGPoint(x: 30, y: -10),
      ])
      fill(inner, 0xff927e)
      c.restoreGState()
    }
    oval(-37, -24, 74, 56, fur, 3)
    for x in [-9, 0, 9] { round(CGFloat(x) - 2.5, -21, 5, x == 0 ? 12 : 8, 2.5, stripe) }
    oval(-23, 8, 46, 22, cream)
    let blink = time.truncatingRemainder(dividingBy: 4.6) > 4.42
    for side in [-1.0, 1.0] {
      c.saveGState()
      c.scaleBy(x: side, y: 1)
      if asleep || blink {
        arc(10, 4, 5, 3)
      } else {
        oval(11, -2, 8, 11, outline)
        oval(12, 0, 3, 3, 0xffffff)
      }
      oval(20, 9, 9, 5, 0xf78b6e)
      arc(0, 12, 7, 2.2)
      arc(30, 5, -4, 1.9)
      arc(30, 10, 2, 1.9)
      c.restoreGState()
    }
    round(-3.5, 8, 7, 4.5, 2, outline)
    c.restoreGState()
    for x in [29, 73] {
      oval(CGFloat(x), 71, 22, 15, cream, 2.5)
      for delta in [8, 14] { round(CGFloat(x + delta), 81, 1.6, 4, 0.8, outline) }
    }
  }
}

struct Companion: View {
  let asleep: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.isEnabled) private var enabled
  @State private var visible = false
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 12, paused: reduced || !visible || !enabled)) {
      frame in
      Canvas { context, size in
        context.withCGContext { cg in
          cg.scaleBy(x: size.width / 160, y: size.height / 110)
          Tabby.draw(
            cg, asleep: asleep, time: reduced ? 0 : frame.date.timeIntervalSinceReferenceDate)
        }
      }
    }
    .aspectRatio(160.0 / 110, contentMode: .fit)
    .onAppear { visible = true }.onDisappear { visible = false }
    .accessibilityHidden(true)
  }
}
