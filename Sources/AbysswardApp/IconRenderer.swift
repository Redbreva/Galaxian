import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px app icon from the game's own art (`AbysswardApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.5))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.05, 0.02, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        // Deep water with light shafts and marine snow
        Art.linear(ctx, shape, [Art.rgb(0.05, 0.28, 0.42), Art.rgb(0.01, 0.08, 0.16), Art.rgb(0.0, 0.02, 0.05)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.5, 1])
        for k in 0..<3 {
            let x0 = 250 + CGFloat(k) * 220
            let shaft = Art.path([(x0, S - inset), (x0 + 90, S - inset), (x0 - 60, inset + 200), (x0 - 140, inset + 200)])
            Art.linear(ctx, shaft, [Art.rgb(0.7, 0.9, 1, 0.14), Art.rgb(0.7, 0.9, 1, 0)], CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: 300))
        }
        var r = SplitMix(seed: 14)
        for _ in 0..<50 {
            let x = inset + CGFloat(r.unit()) * tile.width, y = inset + CGFloat(r.unit()) * tile.height
            ctx.setFillColor(Art.rgb(0.8, 0.95, 1, 0.3 + CGFloat(r.unit()) * 0.5))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: 3, height: 3))
        }
        func tinted(_ draw: (CGContext) -> Void, at p: CGPoint, scale sc: CGFloat, design: CGFloat, tint: CGColor) {
            ctx.saveGState()
            ctx.translateBy(x: p.x - design * sc / 2, y: p.y - design * sc / 2)
            ctx.scaleBy(x: sc, y: sc)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(ctx)
            ctx.setBlendMode(.sourceAtop)
            ctx.setFillColor(tint.copy(alpha: 0.5) ?? tint)
            ctx.fill(CGRect(x: -10, y: -10, width: design + 20, height: design + 20))
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        // The matriarch's lure glowing above, siphon jellies either side
        Art.radial(ctx, [Art.rgb(1, 0.9, 0.5, 0.8), Art.rgb(1, 0.9, 0.5, 0)], center: CGPoint(x: 560, y: 820), radius: 110)
        tinted({ Art.drawMatriarch($0, frame: 0) }, at: CGPoint(x: 512, y: 680), scale: 8, design: 56, tint: Art.rgb(1, 0.82, 0.4))
        tinted({ Art.drawSiphon($0, frame: 0) }, at: CGPoint(x: 260, y: 560), scale: 4.4, design: 44, tint: Art.rgb(0.78, 0.6, 1))
        tinted({ Art.drawSiphon($0, frame: 1) }, at: CGPoint(x: 770, y: 540), scale: 4.4, design: 44, tint: Art.rgb(0.78, 0.6, 1))
        // The diver below with floodlights
        Art.radial(ctx, [Art.rgb(0.8, 0.95, 1, 0.7), Art.rgb(0.8, 0.95, 1, 0)], center: CGPoint(x: 512, y: 300), radius: 150)
        ctx.saveGState()
        ctx.translateBy(x: 512 - 110, y: 220 - 110)
        ctx.scaleBy(x: 5, y: 5)
        Art.drawDiver(ctx)
        ctx.restoreGState()
        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 1, 1, 0.12), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
