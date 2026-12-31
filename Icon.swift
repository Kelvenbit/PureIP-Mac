import AppKit

let folder = URL(fileURLWithPath: "build/PureIP.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let n = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let square = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 192, yRadius: 192)
    NSGradient(colors: [
      NSColor(calibratedRed: 0.37, green: 0.76, blue: 1, alpha: 1),
      NSColor(calibratedRed: 0.13, green: 0.36, blue: 0.86, alpha: 1),
      NSColor(calibratedRed: 0.05, green: 0.12, blue: 0.38, alpha: 1),
    ])!.draw(in: square, angle: -60)
    let curve = NSBezierPath()
    curve.move(to: NSPoint(x: 512, y: 512))
    for sign: CGFloat in [1, -1] {
      func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: 512 + x * sign, y: 512 + y * sign)
      }
      curve.curve(to: point(330, 0), controlPoint1: point(158, 225), controlPoint2: point(330, 193))
      curve.curve(to: point(0, 0), controlPoint1: point(330, -193), controlPoint2: point(158, -225))
    }
    curve.close()
    curve.lineWidth = 83
    NSColor.white.setStroke()
    curve.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(file))
  }
}
