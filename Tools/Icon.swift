import SwiftUI

@main struct Icon {
  static func main() throws {
    for n in [16, 32, 128, 256, 512] {
      for scale in [1, 2] {
        let width = n * scale
        let context = CGContext(
          data: nil, width: width, height: width, bitsPerComponent: 8,
          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: CGFloat(width) / 1024, y: CGFloat(width) / 1024)
        let bg = CGPath(
          roundedRect: CGRect(x: 96, y: 96, width: 832, height: 832), cornerWidth: 192,
          cornerHeight: 192, transform: nil)
        context.saveGState()
        context.setShadow(
          offset: CGSize(width: 0, height: -15), blur: 24,
          color: NSColor.black.withAlphaComponent(0.32).cgColor)
        context.addPath(bg)
        context.fillPath()
        context.restoreGState()
        context.addPath(bg)
        context.clip()
        let colors = [
          CGColor(red: 0.08, green: 0.74, blue: 0.68, alpha: 1),
          CGColor(red: 0, green: 0.29, blue: 0.39, alpha: 1),
        ]
        context.drawLinearGradient(
          CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!,
          start: CGPoint(x: 300, y: 920), end: CGPoint(x: 650, y: 100),
          options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        context.translateBy(x: 192, y: 832)
        context.scaleBy(x: 1, y: -1)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(48)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(Cat().path(in: CGRect(x: 0, y: 0, width: 640, height: 640)).cgPath)
        context.strokePath()
        let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(
          using: .png, properties: [:])!
        let suffix = scale == 1 ? "" : "@2x"
        try data.write(
          to: URL(fileURLWithPath: ".build/CatBoard.iconset/icon_\(n)x\(n)\(suffix).png"))
      }
    }
  }
}
