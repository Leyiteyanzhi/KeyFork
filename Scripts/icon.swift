import AppKit

let base = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let px = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let f = CGFloat(px) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: f, y: f)
    let bg = NSBezierPath(roundedRect: NSMakeRect(100, 100, 824, 824), xRadius: 193, yRadius: 193)
    NSGradient(colors: [
      NSColor(srgbRed: 0.32, green: 0.12, blue: 0.88, alpha: 1),
      NSColor(srgbRed: 0.11, green: 0.36, blue: 1, alpha: 1),
      NSColor(srgbRed: 0.21, green: 0.85, blue: 1, alpha: 1),
    ])!.draw(in: bg, angle: 70)
    NSColor.white.setStroke()
    let path = NSBezierPath()
    path.lineWidth = 83
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.move(to: NSMakePoint(512, 282))
    path.line(to: NSMakePoint(512, 398))
    path.curve(
      to: NSMakePoint(330, 628), controlPoint1: NSMakePoint(512, 530),
      controlPoint2: NSMakePoint(330, 485))
    path.move(to: NSMakePoint(512, 398))
    path.curve(
      to: NSMakePoint(694, 628), controlPoint1: NSMakePoint(512, 530),
      controlPoint2: NSMakePoint(694, 485))
    path.stroke()
    for x in [330, 694] {
      let ring = NSBezierPath(ovalIn: NSMakeRect(CGFloat(x) - 92, 592, 184, 184))
      NSColor.white.setFill()
      ring.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: base.appendingPathComponent(file))
  }
}
func block(_ name: String, _ payload: Data) -> Data {
  var len = UInt32(8 + payload.count).bigEndian
  return Data(name.utf8) + withUnsafeBytes(of: &len) { Data($0) } + payload
}
var icon = Data()
for (code, name) in [
  ("icp4", "16x16"), ("icp5", "32x32"), ("ic11", "16x16@2x"), ("ic12", "32x32@2x"),
  ("ic07", "128x128"), ("ic13", "128x128@2x"), ("ic08", "256x256"), ("ic14", "256x256@2x"),
  ("ic09", "512x512"), ("ic10", "512x512@2x"),
] {
  icon += block(code, try Data(contentsOf: base.appendingPathComponent("icon_\(name).png")))
}
try block("icns", icon).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
