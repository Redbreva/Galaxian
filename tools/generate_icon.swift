import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: colorSpace, components: [r, g, b, alpha])!
}

let iconRect = CGRect(x: 24, y: 24, width: 976, height: 976)
let clipPath = CGPath(roundedRect: iconRect, cornerWidth: 220, cornerHeight: 220, transform: nil)
ctx.addPath(clipPath)
ctx.clip()

// Deep space backdrop
let bgColors = [rgba(0x020410), rgba(0x060D28)] as CFArray
if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])
}

// Multi-color RGB twinkling stars
let stars: [(CGFloat, CGFloat, UInt32, CGFloat)] = [
    (160, 840, 0xFF3B4D, 10), (310, 900, 0x33C9FF, 8), (680, 880, 0xFFE63B, 10), (850, 770, 0x2BFF7A, 9),
    (190, 520, 0xFF47EB, 8), (830, 490, 0xFFFFFF, 9), (240, 260, 0x33C9FF, 8), (790, 240, 0xFFE63B, 10),
    (420, 420, 0x2BFF7A, 7), (610, 380, 0xFF3B4D, 8)
]
for s in stars {
    ctx.setFillColor(rgba(s.2))
    ctx.fill(CGRect(x: s.0, y: s.1, width: s.3, height: s.3))
}

func drawFlagship(cx: CGFloat, cy: CGFloat, scale: CGFloat) {
    // Swept golden wings
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - 110 * scale))
    ctx.addLine(to: CGPoint(x: cx - 140 * scale, y: cy + 35 * scale))
    ctx.addLine(to: CGPoint(x: cx - 45 * scale, y: cy + 68 * scale))
    ctx.closePath()
    ctx.setFillColor(rgba(0xFFE63B))
    ctx.fillPath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - 110 * scale))
    ctx.addLine(to: CGPoint(x: cx + 140 * scale, y: cy + 35 * scale))
    ctx.addLine(to: CGPoint(x: cx + 45 * scale, y: cy + 68 * scale))
    ctx.closePath()
    ctx.fillPath()

    // Blue fuselage
    ctx.setFillColor(rgba(0x2478FF))
    ctx.fill(CGRect(x: cx - 50 * scale, y: cy - 68 * scale, width: 100 * scale, height: 136 * scale))

    // Crimson crest & wingtips
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - 135 * scale))
    ctx.addLine(to: CGPoint(x: cx - 42 * scale, y: cy - 60 * scale))
    ctx.addLine(to: CGPoint(x: cx + 42 * scale, y: cy - 60 * scale))
    ctx.closePath()
    ctx.setFillColor(rgba(0xFF2838))
    ctx.fillPath()

    ctx.fill(CGRect(x: cx - 132 * scale, y: cy + 16 * scale, width: 32 * scale, height: 52 * scale))
    ctx.fill(CGRect(x: cx + 100 * scale, y: cy + 16 * scale, width: 32 * scale, height: 52 * scale))

    // Eyes
    ctx.setFillColor(rgba(0xFFFFFF))
    ctx.fill(CGRect(x: cx - 34 * scale, y: cy - 28 * scale, width: 22 * scale, height: 24 * scale))
    ctx.fill(CGRect(x: cx + 12 * scale, y: cy - 28 * scale, width: 22 * scale, height: 24 * scale))
}

func drawRedEscort(cx: CGFloat, cy: CGFloat, scale: CGFloat) {
    ctx.setFillColor(rgba(0xFF2B44))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - 95 * scale))
    ctx.addLine(to: CGPoint(x: cx - 125 * scale, y: cy + 25 * scale))
    ctx.addLine(to: CGPoint(x: cx - 35 * scale, y: cy + 72 * scale))
    ctx.closePath()
    ctx.fillPath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - 95 * scale))
    ctx.addLine(to: CGPoint(x: cx + 125 * scale, y: cy + 25 * scale))
    ctx.addLine(to: CGPoint(x: cx + 35 * scale, y: cy + 72 * scale))
    ctx.closePath()
    ctx.fillPath()

    ctx.setFillColor(rgba(0xFFE63B))
    ctx.fill(CGRect(x: cx - 44 * scale, y: cy - 56 * scale, width: 88 * scale, height: 112 * scale))
    ctx.setFillColor(rgba(0x38F2FF))
    ctx.fill(CGRect(x: cx - 28 * scale, y: cy - 32 * scale, width: 20 * scale, height: 24 * scale))
    ctx.fill(CGRect(x: cx + 8 * scale, y: cy - 32 * scale, width: 20 * scale, height: 24 * scale))
}

// Diving Flagship + two Red Escorts in V-formation
drawRedEscort(cx: 270, cy: 615, scale: 0.92)
drawRedEscort(cx: 754, cy: 615, scale: 0.92)
drawFlagship(cx: 512, cy: 735, scale: 1.18)

// Galaxip laser bolt
ctx.setFillColor(rgba(0xFFE63B))
ctx.fill(CGRect(x: 498, y: 315, width: 28, height: 150))
ctx.setFillColor(rgba(0xFFFFFF))
ctx.fill(CGRect(x: 505, y: 335, width: 14, height: 120))

// Galaxip Starfighter at bottom
let gx: CGFloat = 512
let gy: CGFloat = 195
ctx.setFillColor(rgba(0xFFFFFF))
ctx.beginPath()
ctx.move(to: CGPoint(x: gx, y: gy + 110))
ctx.addLine(to: CGPoint(x: gx - 120, y: gy - 75))
ctx.addLine(to: CGPoint(x: gx, y: gy - 42))
ctx.addLine(to: CGPoint(x: gx + 120, y: gy - 75))
ctx.closePath()
ctx.fillPath()

ctx.setFillColor(rgba(0x2978FF))
ctx.fill(CGRect(x: gx - 68, y: gy - 58, width: 38, height: 50))
ctx.fill(CGRect(x: gx + 30, y: gy - 58, width: 38, height: 50))

ctx.setFillColor(rgba(0xFF2838))
ctx.fill(CGRect(x: gx - 120, y: gy - 75, width: 26, height: 54))
ctx.fill(CGRect(x: gx + 94, y: gy - 75, width: 26, height: 54))
ctx.fill(CGRect(x: gx - 20, y: gy - 26, width: 40, height: 68))

// Rim accent
ctx.resetClip()
ctx.addPath(clipPath)
ctx.setStrokeColor(rgba(0xFFE63B, 0.50))
ctx.setLineWidth(8)
ctx.strokePath()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Generated icon at \(outputPath)")
