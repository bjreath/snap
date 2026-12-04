import AppKit

let iconset = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(name: String, pixels: Int)] = [
  ("icon_16x16", 16), ("icon_16x16@2x", 32),
  ("icon_32x32", 32), ("icon_32x32@2x", 64),
  ("icon_128x128", 128), ("icon_128x128@2x", 256),
  ("icon_256x256", 256), ("icon_256x256@2x", 512),
  ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func roundedRect(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
  NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func drawIcon() {
  let body = NSRect(x: 100, y: 100, width: 824, height: 824)
  let bodyPath = roundedRect(body, 185)

  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
  shadow.shadowOffset = NSSize(width: 0, height: -10)
  shadow.shadowBlurRadius = 22
  shadow.set()
  NSColor.black.setFill()
  bodyPath.fill()
  NSGraphicsContext.restoreGraphicsState()

  NSGradient(
    starting: NSColor(srgbRed: 0.40, green: 0.30, blue: 0.96, alpha: 1),
    ending: NSColor(srgbRed: 0.08, green: 0.74, blue: 0.84, alpha: 1)
  )!.draw(in: bodyPath, angle: -55)

  NSGradient(
    starting: NSColor.white.withAlphaComponent(0.18),
    ending: NSColor.white.withAlphaComponent(0)
  )!.draw(in: bodyPath, angle: -90)

  let white = NSColor.white
  white.withAlphaComponent(0.55).setFill()
  roundedRect(NSRect(x: 482, y: 244, width: 60, height: 60), 6).fill()
  roundedRect(NSRect(x: 392, y: 222, width: 240, height: 30), 15).fill()

  let screen = NSRect(x: 200, y: 296, width: 624, height: 488)
  let screenPath = roundedRect(screen, 52)
  white.withAlphaComponent(0.16).setFill()
  screenPath.fill()
  white.withAlphaComponent(0.7).setStroke()
  screenPath.lineWidth = 16
  screenPath.stroke()

  let inner = screen.insetBy(dx: 44, dy: 44)
  let gap: CGFloat = 26
  let leftWidth = ((inner.width - gap) * 0.5).rounded()
  let left = NSRect(x: inner.minX, y: inner.minY, width: leftWidth, height: inner.height)
  let rightX = left.maxX + gap
  let rightWidth = inner.maxX - rightX
  let halfHeight = ((inner.height - gap) / 2).rounded()

  white.withAlphaComponent(0.95).setFill()
  roundedRect(left, 22).fill()
  white.withAlphaComponent(0.4).setFill()
  roundedRect(NSRect(x: rightX, y: inner.maxY - halfHeight, width: rightWidth, height: halfHeight), 22).fill()
  roundedRect(NSRect(x: rightX, y: inner.minY, width: rightWidth, height: halfHeight), 22).fill()
}

for size in sizes {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size.pixels, pixelsHigh: size.pixels,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  let context = NSGraphicsContext(bitmapImageRep: rep)!
  NSGraphicsContext.current = context
  context.cgContext.scaleBy(x: CGFloat(size.pixels) / 1024, y: CGFloat(size.pixels) / 1024)
  drawIcon()
  NSGraphicsContext.restoreGraphicsState()
  try rep.representation(using: .png, properties: [:])!
    .write(to: iconset.appendingPathComponent("\(size.name).png"))
}
