// Draw the Finder background at both resolutions without opening Finder.
import AppKit

let assets = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let hills = NSImage(contentsOf: assets.appendingPathComponent("foothills.webp"))!
let mark = NSImage(contentsOf: assets.appendingPathComponent("mark.svg"))!
let width = 680, height = 450
let ink = NSColor(srgbRed: 0.06, green: 0.11, blue: 0.20, alpha: 1)
let slate = NSColor(srgbRed: 0.23, green: 0.30, blue: 0.43, alpha: 1)
let blue = NSColor(srgbRed: 0.12, green: 0.29, blue: 0.88, alpha: 1)
func label(_ text: String, top: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let string = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color
    ])
    let bounds = string.size()
    precondition(bounds.width < CGFloat(width - 72), "Text exceeds window")
    string.draw(at: NSPoint(x: (CGFloat(width) - bounds.width) / 2, y: CGFloat(height) - top - bounds.height))
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale,
        pixelsHigh: height * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    let bounds = NSRect(origin: .zero, size: bitmap.size)
    NSColor.white.setFill()
    bounds.fill()
    hills.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 0.58)
    NSGradient(starting: NSColor.white.withAlphaComponent(0),
               ending: NSColor(srgbRed: 0.92, green: 0.96, blue: 1, alpha: 1))!
        .draw(in: bounds, angle: 90)
    mark.draw(in: NSRect(x: 321, y: 395, width: 38, height: 33))
    label("Drag SkyDrive into Applications", top: 60, size: 29, weight: .bold, color: ink)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 285, y: 272))
    arrow.line(to: NSPoint(x: 395, y: 272))
    arrow.move(to: NSPoint(x: 375, y: 292))
    arrow.line(to: NSPoint(x: 395, y: 272))
    arrow.line(to: NSPoint(x: 375, y: 252))
    arrow.lineJoinStyle = .round
    arrow.lineCapStyle = .round
    arrow.lineWidth = 6
    blue.setStroke()
    arrow.stroke()
    NSColor.white.withAlphaComponent(0.92).setFill()
    NSBezierPath(roundedRect: NSRect(x: 32, y: 25, width: 616, height: 124),
                 xRadius: 20, yRadius: 20).fill()
    label("Open SkyDrive from Applications", top: 318, size: 19, weight: .bold, color: ink)
    label("If Apple can’t verify this preview, click Done.", top: 348, size: 15, weight: .medium, color: slate)
    label("Go to System Settings → Privacy & Security.", top: 370, size: 15, weight: .medium, color: slate)
    label("Choose Open Anyway for SkyDrive only if you trust the app.", top: 392, size: 15, weight: .semibold, color: slate)
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .tiff, properties: [:])!
        .write(to: output.appendingPathComponent("background-\(scale).tiff"))
}
