import AppKit
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1,2] {
    let n = size * scale
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(n)/100, y: CGFloat(n)/100)
    let tile = NSBezierPath(roundedRect: NSRect(x: 6,y: 6,width: 88,height: 88), xRadius: 21,yRadius: 21)
    NSGradient(starting: .systemIndigo, ending: .systemTeal)!.draw(in: tile, angle: 60)
    NSColor.white.setStroke()
    for (y, x, h): (CGFloat, CGFloat, CGFloat) in [(63,54,9),(49,70,10),(35,53,-9)] {
      let p = NSBezierPath()
      p.lineWidth = 5
      p.lineCapStyle = .round
      p.move(to: CGPoint(x: 22, y: y))
      p.line(to: CGPoint(x: x, y: y))
      p.curve(to: CGPoint(x: x-3, y: y+h), controlPoint1: CGPoint(x: x+10, y: y), controlPoint2: CGPoint(x: x+5,y: y+h*1.7))
      p.stroke()
    }
    let file = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try image.representation(using: .png, properties: [:])!.write(to: folder.appending(component: file))
  }
}
