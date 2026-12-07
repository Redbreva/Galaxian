import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px space-themed Galaxian app icon (`GalaxianApp --icon <file.png>`).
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
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.55))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.02, 0.02, 0.06))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()

        // Deep cosmic space gradient with subtle violet-blue nebula haze
        Art.linear(ctx, shape, [Art.rgb(0.05, 0.06, 0.20), Art.rgb(0.02, 0.03, 0.11), Art.rgb(0.005, 0.008, 0.025)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.52, 1])
        Art.radial(ctx, [Art.rgb(0.28, 0.18, 0.65, 0.28), Art.rgb(0.10, 0.32, 0.68, 0.12), Art.rgb(0, 0, 0, 0)],
                   center: CGPoint(x: 512, y: 620), radius: 390, locations: [0, 0.55, 1])

        // Crisp multi-colour Galaxian stars
        let starColors = [
            Art.rgb(1.0, 0.28, 0.35, 0.9),
            Art.rgb(0.25, 0.95, 1.0, 0.9),
            Art.rgb(1.0, 0.90, 0.25, 0.9),
            Art.rgb(0.95, 0.96, 1.0, 0.95),
        ]
        var r = SplitMix(seed: 1979)
        for i in 0..<72 {
            let x = inset + CGFloat(r.unit()) * tile.width
            let y = inset + CGFloat(r.unit()) * tile.height
            let rad = 1.6 + CGFloat(r.unit()) * 2.6
            ctx.setFillColor(starColors[i % starColors.count])
            ctx.fillEllipse(in: CGRect(x: x - rad * 0.5, y: y - rad * 0.5, width: rad, height: rad))
        }

        func drawSprite(_ draw: (CGContext) -> Void, at p: CGPoint, scale sc: CGFloat, design: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x: p.x - design * sc * 0.5, y: p.y - design * sc * 0.5)
            ctx.scaleBy(x: sc, y: sc)
            draw(ctx)
            ctx.restoreGState()
        }

        // Alien command formation: Golden Flagship flanked by Red Escorts & Blue Drones
        Art.radial(ctx, [Art.rgb(1.0, 0.85, 0.25, 0.38), Art.rgb(1.0, 0.85, 0.25, 0)], center: CGPoint(x: 512, y: 710), radius: 170)
        drawSprite({ Art.drawFlagship($0, frame: 0) }, at: CGPoint(x: 512, y: 710), scale: 5.2, design: 56)
        drawSprite({ Art.drawEscort($0, frame: 0) }, at: CGPoint(x: 310, y: 590), scale: 4.3, design: 44)
        drawSprite({ Art.drawEscort($0, frame: 1) }, at: CGPoint(x: 714, y: 590), scale: 4.3, design: 44)
        drawSprite({ Art.drawDrone($0, frame: 0) }, at: CGPoint(x: 215, y: 745), scale: 3.6, design: 40)
        drawSprite({ Art.drawDrone($0, frame: 1) }, at: CGPoint(x: 809, y: 745), scale: 3.6, design: 40)

        // Glowing cyan-gold laser bolt streaking up from the Galaxip toward the Flagship
        Art.radial(ctx, [Art.rgb(0.30, 0.96, 1.0, 0.85), Art.rgb(0.30, 0.96, 1.0, 0)], center: CGPoint(x: 512, y: 470), radius: 55)
        let bolt = Art.rect(504, 375, 16, 175, r: 8)
        Art.linear(ctx, bolt, [Art.rgb(1.0, 0.95, 0.55), Art.rgb(0.35, 0.96, 1.0), Art.rgb(0.25, 0.72, 1.0)],
                   CGPoint(x: 512, y: 550), CGPoint(x: 512, y: 375))

        // Player Galaxip with twin cyan ion thruster glow
        Art.radial(ctx, [Art.rgb(0.25, 0.88, 1.0, 0.65), Art.rgb(0.25, 0.88, 1.0, 0)], center: CGPoint(x: 465, y: 175), radius: 68)
        Art.radial(ctx, [Art.rgb(0.25, 0.88, 1.0, 0.65), Art.rgb(0.25, 0.88, 1.0, 0)], center: CGPoint(x: 559, y: 175), radius: 68)
        drawSprite({ Art.drawShip($0, armed: false) }, at: CGPoint(x: 512, y: 265), scale: 5.0, design: 44)

        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(0.45, 0.82, 1.0, 0.22), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
