// Draws the BabyTyper bear and saves Icon/AppIcon.icns.
// Run from the project folder: swift Icon/draw-icon.swift
import AppKit

func color(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

let fur = color(0.71, 0.51, 0.36)
let innerEar = color(0.89, 0.70, 0.60)
let muzzle = color(0.95, 0.86, 0.74)
let dark = color(0.24, 0.17, 0.15)

func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ fill: NSColor) {
    fill.setFill()
    NSBezierPath(ovalIn: NSRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)).fill()
}

/// Draws on a 1024-point canvas with the standard macOS icon margins.
func drawBear() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: color(0.36, 0.47, 0.58), ending: color(0.60, 0.74, 0.80))!.draw(in: tile, angle: 90)

    for x in [302.0, 722.0] {
        oval(x, 690, 112, 112, fur)
        oval(x, 690, 62, 62, innerEar)
    }
    oval(512, 496, 290, 268, fur)
    for x in [330.0, 694.0] { oval(x, 430, 44, 32, innerEar.withAlphaComponent(0.7)) }
    oval(512, 404, 138, 110, muzzle)

    for x in [402.0, 622.0] {
        oval(x, 548, 36, 42, dark)
        oval(x + 12, 564, 12, 12, .white)
    }
    oval(512, 450, 50, 36, dark)

    let smile = NSBezierPath()
    smile.move(to: NSPoint(x: 452, y: 378))
    smile.curve(to: NSPoint(x: 512, y: 384), controlPoint1: NSPoint(x: 460, y: 338), controlPoint2: NSPoint(x: 506, y: 338))
    smile.curve(to: NSPoint(x: 572, y: 378), controlPoint1: NSPoint(x: 518, y: 338), controlPoint2: NSPoint(x: 564, y: 338))
    smile.move(to: NSPoint(x: 512, y: 384))
    smile.line(to: NSPoint(x: 512, y: 430))
    smile.lineWidth = 15
    smile.lineCapStyle = .round
    smile.lineJoinStyle = .round
    dark.setStroke()
    smile.stroke()
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: Double(pixels) / 1024, y: Double(pixels) / 1024)
    drawBear()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("BabyTyper-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(pixels: size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(pixels: size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Icon/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Saved Icon/AppIcon.icns" : "iconutil failed")
exit(iconutil.terminationStatus)
