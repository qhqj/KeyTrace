import AppKit

// A single raised key with a rising trace and two neighboring caps.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for logical in [16, 32, 128, 256, 512] {
  for factor in [1, 2] {
    let size = logical * factor
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: Double(size) / 1024, y: Double(size) / 1024)
    func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath
    {
      NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    let bg = shape(91, 91, 842, 842, 191)
    NSGradient(
      starting: NSColor(srgbRed: 0.22, green: 0.48, blue: 0.83, alpha: 1),
      ending: NSColor(srgbRed: 0.09, green: 0.23, blue: 0.50, alpha: 1))!.draw(in: bg, angle: -75)
    NSColor(white: 1, alpha: 0.28).setFill()
    for x in [237, 432, 627] { shape(CGFloat(x), 675, 160, 100, 31).fill() }
    NSColor(srgbRed: 0.58, green: 0.75, blue: 0.94, alpha: 1).setFill()
    shape(237, 248, 550, 388, 84).fill()
    NSColor(white: 0.99, alpha: 1).setFill()
    shape(237, 295, 550, 341, 84).fill()
    for (i, h) in [86, 145, 111, 205].enumerated() {
      NSColor(srgbRed: 0.16, green: 0.39, blue: 0.72, alpha: 0.52 + Double(i) * 0.16).setFill()
      shape(CGFloat(351 + i * 88), 369, 56, CGFloat(h), 19).fill()
    }
    context.flushGraphics()
    let name = "icon_\(logical)x\(logical)" + (factor == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(name))
  }
}
