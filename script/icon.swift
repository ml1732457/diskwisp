// Run from project root with swift script/icon.swift on macOS.
import AppKit

func color(_ value: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
    blue: CGFloat(value & 255) / 255, alpha: 1)
}
func fill(_ path: NSBezierPath, _ colors: [Int], _ angle: CGFloat = -55) {
  NSGradient(colors: colors.map(color))!.draw(in: path, angle: angle)
}
func shade(_ path: NSBezierPath, _ hex: Int, _ alpha: CGFloat, _ blur: CGFloat, _ offset: CGFloat) {
  NSGraphicsContext.saveGraphicsState()
  let ctx = NSGraphicsContext.current!.cgContext
  let scale = abs(ctx.ctm.a)
  ctx.setShadow(
    offset: CGSize(width: 0, height: offset * scale), blur: blur * scale,
    color: color(hex).withAlphaComponent(alpha).cgColor)
  color(hex).setFill()
  path.fill()
  NSGraphicsContext.restoreGraphicsState()
}
func draw(_ small: Bool) {
  let base = NSBezierPath(
    roundedRect: CGRect(x: 98, y: 98, width: 828, height: 828), xRadius: 188, yRadius: 188)
  shade(base, 0x1E2230, 0.25, 20, -12)
  fill(base, [0xFFFFFF, 0xF6F7FB, 0xE2E4EB], 90)
  let face = NSBezierPath(
    roundedRect: CGRect(x: 104, y: 103, width: 816, height: 813), xRadius: 183, yRadius: 183)
  fill(face, [0xFFFFFF, 0xF8F9FB, 0xF2F2F6], 90)
  NSGraphicsContext.saveGraphicsState()
  let factor: CGFloat = small ? 1.115 : 1.035
  let ctx = NSGraphicsContext.current!.cgContext
  ctx.translateBy(x: 512, y: 512)
  ctx.scaleBy(x: factor, y: factor)
  ctx.translateBy(x: -512, y: -512)
  let d = NSBezierPath()
  d.move(to: CGPoint(x: 316, y: 340))
  d.curve(
    to: CGPoint(x: 453, y: 233), controlPoint1: CGPoint(x: 330, y: 268),
    controlPoint2: CGPoint(x: 375, y: 233))
  d.line(to: CGPoint(x: 558, y: 233))
  d.curve(
    to: CGPoint(x: 801, y: 506), controlPoint1: CGPoint(x: 730, y: 233),
    controlPoint2: CGPoint(x: 832, y: 348))
  d.curve(
    to: CGPoint(x: 462, y: 792), controlPoint1: CGPoint(x: 768, y: 680),
    controlPoint2: CGPoint(x: 638, y: 792))
  d.line(to: CGPoint(x: 330, y: 792))
  d.curve(
    to: CGPoint(x: 225, y: 657), controlPoint1: CGPoint(x: 250, y: 792),
    controlPoint2: CGPoint(x: 206, y: 742))
  d.close()
  shade(d, 0x3440B6, 0.33, 24, -13)
  fill(d, [0x707DFF, 0x2441F9, 0x6C91FF], 65)
  NSGraphicsContext.saveGraphicsState()
  d.addClip()
  let grad = NSGradient(
    colors: [0xCCC2FF, 0xA59EFF, 0x526CFF, 0x6C9FFF, 0x3246FF, 0x3621EB].map(color),
    atLocations: [0, 0.20, 0.39, 0.57, 0.83, 1], colorSpace: .sRGB)!
  grad.draw(
    from: CGPoint(x: 574, y: 225), to: CGPoint(x: 454, y: 794),
    options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
  let border = d.copy() as! NSBezierPath
  border.lineWidth = small ? 0 : 10
  NSColor.white.withAlphaComponent(0.36).setStroke()
  if !small { border.stroke() }
  var move = AffineTransform()
  move.translate(x: 0, y: 7)
  border.transform(using: move)
  border.lineWidth = 3
  NSColor.white.withAlphaComponent(0.65).setStroke()
  if !small { border.stroke() }
  NSGraphicsContext.restoreGraphicsState()
  // 两条风线合成一个向右卷起的涡旋。
  let w = NSBezierPath()
  w.move(to: CGPoint(x: 200, y: 528))
  w.curve(
    to: CGPoint(x: 525, y: 459), controlPoint1: CGPoint(x: 313, y: 399),
    controlPoint2: CGPoint(x: 427, y: 508))
  w.curve(
    to: CGPoint(x: 538, y: 386), controlPoint1: CGPoint(x: 564, y: 438),
    controlPoint2: CGPoint(x: 565, y: 404))
  w.curve(
    to: CGPoint(x: 498, y: 378), controlPoint1: CGPoint(x: 527, y: 378),
    controlPoint2: CGPoint(x: 512, y: 375))
  w.curve(
    to: CGPoint(x: 484, y: 349), controlPoint1: CGPoint(x: 476, y: 381),
    controlPoint2: CGPoint(x: 467, y: 363))
  w.curve(
    to: CGPoint(x: 642, y: 419), controlPoint1: CGPoint(x: 539, y: 301),
    controlPoint2: CGPoint(x: 646, y: 331))
  w.curve(
    to: CGPoint(x: 465, y: 556), controlPoint1: CGPoint(x: 638, y: 503),
    controlPoint2: CGPoint(x: 565, y: 566))
  w.curve(
    to: CGPoint(x: 200, y: 528), controlPoint1: CGPoint(x: 350, y: 545),
    controlPoint2: CGPoint(x: 329, y: 490))
  w.close()
  let tail = NSBezierPath()
  tail.move(to: CGPoint(x: 188, y: 635))
  tail.curve(
    to: CGPoint(x: 624, y: 566), controlPoint1: CGPoint(x: 308, y: 503),
    controlPoint2: CGPoint(x: 446, y: 675))
  tail.curve(
    to: CGPoint(x: 188, y: 635), controlPoint1: CGPoint(x: 490, y: 780),
    controlPoint2: CGPoint(x: 305, y: 575))
  tail.close()
  NSGraphicsContext.saveGraphicsState()
  d.addClip()
  for path in [w, tail] {
    shade(path, 0x1931CD, 0.22, 9, -6)
    fill(path, [0xFFFFFF, 0xFAFFFF, 0xC5EDFF], 72)
    path.lineWidth = small ? 10 : 3
    NSColor.white.setStroke()
    path.stroke()
  }
  NSGraphicsContext.restoreGraphicsState()
  NSGraphicsContext.restoreGraphicsState()
}
func render(_ size: Int) -> Data {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
    bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
  let ctx = NSGraphicsContext.current!.cgContext
  ctx.translateBy(x: 0, y: CGFloat(size))
  ctx.scaleBy(x: CGFloat(size) / 1024, y: -CGFloat(size) / 1024)
  draw(size <= 32)
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}
let sizes = [16, 32, 64, 128, 256, 512, 1024]
var header = Data([0, 0, 1, 0, 5, 0])
var images = Data()
for size in sizes {
  let png = render(size)
  try png.write(
    to: URL(fileURLWithPath: "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_\(size).png")
  )
  if size == 256 { try png.write(to: URL(fileURLWithPath: "assets/diskwisp.png")) }
  if size <= 256 {
    let dim = UInt8(truncatingIfNeeded: size)
    header.append(contentsOf: [dim, dim, 0, 0, 1, 0, 32, 0])
    for value in [png.count, 86 + images.count] {
      withUnsafeBytes(of: UInt32(value).littleEndian) { header.append(contentsOf: $0) }
    }
    images.append(png)
  }
}
try (header + images).write(to: URL(fileURLWithPath: "windows/runner/resources/app_icon.ico"))
