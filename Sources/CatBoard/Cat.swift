import SwiftUI

struct Cat: Shape {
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
      p.move(to: CGPoint(x: x, y: 10))
      p.addLine(to: CGPoint(x: x, y: 11.3))
    }
    p.move(to: CGPoint(x: 9, y: 13))
    p.addQuadCurve(to: CGPoint(x: 11, y: 13), control: CGPoint(x: 10, y: 15))
    return p.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 20))
  }
}
