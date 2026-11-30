import AppKit
import CoreGraphics
import CoreText

/// Original sprite art for GALAXIAN, drawn procedurally so it stays crisp at any resolution.
/// Every design is drawn in its own design space (y up) and scaled into the atlas cell.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func mirrored(_ pts: [(CGFloat, CGFloat)], about cx: CGFloat) -> [(CGFloat, CGFloat)] {
        pts.map { (2 * cx - $0.0, $0.1) }
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    /// Diagonal hazard stripes clipped to a path.
    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.85, 0.87, 0.9), rgb(0.3, 0.32, 0.36)], center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.2,
                   clip: circle(p.0, p.1, r))
        }
    }

    static func text(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: CGColor, font: String = "AvenirNextCondensed-Heavy",
                     kern: CGFloat = 0) {
        let f = CTFontCreateWithName(font as CFString, size, nil)
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - CGFloat(w) / 2, y: p.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Palette
    static let steelLight = rgb(0.80, 0.83, 0.88)
    static let steelMid = rgb(0.46, 0.49, 0.56)
    static let steelDark = rgb(0.17, 0.18, 0.22)
    static let ink = rgb(0.05, 0.05, 0.07)
    static let amber = rgb(1.0, 0.68, 0.12)
    static let hazardDark = rgb(0.1, 0.1, 0.1)

    // MARK: registry

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        add("glassfin0", 180, 180, CGSize(width: 40, height: 40)) { ctx in drawGlassfin(ctx, frame: 0) }
        add("glassfin1", 180, 180, CGSize(width: 40, height: 40)) { ctx in drawGlassfin(ctx, frame: 1) }
        add("glassfinGlow", 180, 180, CGSize(width: 40, height: 40), drawGlassfinGlow)
        add("siphon0", 200, 200, CGSize(width: 44, height: 44)) { ctx in drawSiphon(ctx, frame: 0) }
        add("siphon1", 200, 200, CGSize(width: 44, height: 44)) { ctx in drawSiphon(ctx, frame: 1) }
        add("siphonGlow", 200, 200, CGSize(width: 44, height: 44), drawSiphonGlow)
        add("barbjaw0", 200, 200, CGSize(width: 44, height: 44)) { ctx in drawBarbjaw(ctx, frame: 0) }
        add("barbjaw1", 200, 200, CGSize(width: 44, height: 44)) { ctx in drawBarbjaw(ctx, frame: 1) }
        add("barbjawGlow", 200, 200, CGSize(width: 44, height: 44), drawBarbjawGlow)
        add("matriarch0", 260, 260, CGSize(width: 56, height: 56)) { ctx in drawMatriarch(ctx, frame: 0) }
        add("matriarch1", 260, 260, CGSize(width: 56, height: 56)) { ctx in drawMatriarch(ctx, frame: 1) }
        add("matriarchGlow", 260, 260, CGSize(width: 56, height: 56), drawMatriarchGlow)
        add("diver", 220, 220, CGSize(width: 44, height: 44), drawDiver)
        add("diverGlow", 220, 220, CGSize(width: 44, height: 44), drawDiverGlow)
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        add("beam", 64, 64, CGSize(width: 1, height: 1), drawBeam)
        add("bolt", 128, 48, CGSize(width: 8, height: 3), drawBolt)
        add("bubble", 96, 96, CGSize(width: 20, height: 20), drawBubble)
        add("reticle", 160, 160, CGSize(width: 100, height: 100), drawReticle)
        for i in 0..<4 {
            add("debris\(i)", 96, 96, CGSize(width: 20, height: 20)) { ctx in drawScale(ctx, seed: i) }
        }
        add("logo", 2400, 520, CGSize(width: 1200, height: 260), drawLogo)
        add("vignetteBar", 256, 64, CGSize(width: 1, height: 1), drawBar)
    }

    // MARK: Effects

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0.12), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5),
               radius: 0.5, locations: [0, 0.2, 0.55, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 0.25)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 2), radius: 2, locations: [0, 0.3, 1])
        ctx.restoreGState()
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 7)
        for _ in 0..<26 {
            let x = 0.5 + (r.unit() - 0.5) * 0.4, y = 0.5 + (r.unit() - 0.5) * 0.4
            let rad = 0.12 + r.unit() * 0.22
            radial(ctx, [rgb(1, 1, 1, 0.22), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.3), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.6, 0.82, 0.9, 1])
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.18)
        for a in [0.0, CGFloat.pi / 2] {
            ctx.saveGState()
            ctx.translateBy(x: 0.5, y: 0.5)
            ctx.rotate(by: a)
            ctx.scaleBy(x: 1, y: 0.04)
            radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: .zero, radius: 0.5)
            ctx.restoreGState()
        }
    }

    static func drawBeam(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.3, 0.5, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1), options: [])
    }

    static func drawBolt(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 3.0 / 8.0)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.6), rgb(1, 1, 1, 0)], center: CGPoint(x: 4, y: 4), radius: 4, locations: [0, 0.35, 1])
        ctx.restoreGState()
    }

    static func drawReticle(_ ctx: CGContext) {
        stroke(ctx, circle(50, 50, 30), rgb(1, 1, 1, 0.9), 3)
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 2
            line(ctx, (50 + cos(a) * 36, 50 + sin(a) * 36), (50 + cos(a) * 46, 50 + sin(a) * 46), rgb(1, 1, 1, 0.9), 4)
        }
        fill(ctx, circle(50, 50, 3), rgb(1, 1, 1))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 11))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 5 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 4 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad))
        }
        let p = path(pts)
        linear(ctx, p, [steelLight, steelMid, steelDark], CGPoint(x: 3, y: 17), CGPoint(x: 17, y: 3))
        stroke(ctx, p, ink, 0.8)
        if seed % 2 == 0 {
            hazard(ctx, p, from: 2, to: 18, y0: 9, y1: 12, width: 1.5, a: amber, b: hazardDark)
        }
    }

    static func drawBar(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.18, 0.82, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1, y: 0), options: [])
    }

    // Creatures face down the screen (towards the diver): forward is -y in design space.

    // MARK: Glassfin — small translucent schooling fish

    static func drawGlassfin(_ ctx: CGContext, frame: Int) {
        let sway: CGFloat = frame == 0 ? 2.5 : -2.5
        // Tail fin at the top
        let tail = path([(20, 27), (20 + 7 + sway, 37), (20 + sway * 0.4, 33), (20 - 7 + sway, 37)])
        fill(ctx, tail, rgb(0.85, 0.95, 1, 0.45))
        stroke(ctx, tail, rgb(0.6, 0.8, 0.9, 0.8), 0.7)
        // Pectoral fins
        for s: CGFloat in [-1, 1] {
            let fin = path([(20 + s * 4, 17), (20 + s * 13, 20 + sway * 0.3 * s), (20 + s * 5, 22)])
            fill(ctx, fin, rgb(0.85, 0.95, 1, 0.4))
            stroke(ctx, fin, rgb(0.6, 0.8, 0.9, 0.7), 0.6)
        }
        // Glassy body, head at the bottom
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 20, y: 4))
        body.addQuadCurve(to: CGPoint(x: 20, y: 29), control: CGPoint(x: 30, y: 14))
        body.addQuadCurve(to: CGPoint(x: 20, y: 4), control: CGPoint(x: 10, y: 14))
        linear(ctx, body, [rgb(0.95, 1, 1, 0.85), rgb(0.6, 0.75, 0.85, 0.55)], CGPoint(x: 16, y: 6), CGPoint(x: 24, y: 28))
        stroke(ctx, body, rgb(0.15, 0.25, 0.3), 1)
        // Visible spine and ribs
        line(ctx, (20, 7), (20, 27), rgb(0.2, 0.3, 0.35, 0.7), 0.9)
        for y in stride(from: CGFloat(11), to: 26, by: 3) { line(ctx, (17, y + 1), (23, y + 1), rgb(0.2, 0.3, 0.35, 0.4), 0.6) }
        // Eyes near the snout
        for s: CGFloat in [-1, 1] { fill(ctx, circle(20 + s * 3, 8, 1.4), rgb(0.05, 0.05, 0.08)) }
    }

    static func drawGlassfinGlow(_ ctx: CGContext) {
        for y: CGFloat in [12, 17, 22] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 20, y: y), radius: 2.2) }
    }

    // MARK: Siphon jelly — ribbed bell with trailing tentacles

    static func drawSiphon(_ ctx: CGContext, frame: Int) {
        // Tentacles hang below the bell
        for k in 0..<7 {
            let x0 = 10 + CGFloat(k) * 4
            let wv: CGFloat = (k + frame) % 2 == 0 ? 3 : -3
            let tp = CGMutablePath()
            tp.move(to: CGPoint(x: x0, y: 22))
            tp.addCurve(to: CGPoint(x: x0 - wv * 0.5, y: 2), control1: CGPoint(x: x0 + wv, y: 15), control2: CGPoint(x: x0 - wv, y: 8))
            stroke(ctx, tp, rgb(0.85, 0.8, 0.95, 0.6), k % 3 == 0 ? 1.2 : 0.7)
        }
        // Oral arms: frilled ribbons in the middle
        for s: CGFloat in [-1, 1] {
            let arm = CGMutablePath()
            arm.move(to: CGPoint(x: 22 + s * 2, y: 23))
            arm.addCurve(to: CGPoint(x: 22 + s * 4, y: 6), control1: CGPoint(x: 22 + s * 8, y: 17), control2: CGPoint(x: 22 - s * 2, y: 11))
            stroke(ctx, arm, rgb(0.95, 0.85, 1, 0.8), 2.2)
        }
        // Scalloped bell
        let bell = CGMutablePath()
        bell.move(to: CGPoint(x: 6, y: 23))
        bell.addCurve(to: CGPoint(x: 38, y: 23), control1: CGPoint(x: 6, y: 44), control2: CGPoint(x: 38, y: 44))
        for k in 0..<6 {
            let x1 = 38 - CGFloat(k + 1) * (32.0 / 6.0)
            bell.addQuadCurve(to: CGPoint(x: x1, y: 23), control: CGPoint(x: x1 + 32.0 / 12.0, y: 19.5))
        }
        bell.closeSubpath()
        radial(ctx, [rgb(1, 0.98, 1, 0.95), rgb(0.75, 0.7, 0.85, 0.8), rgb(0.45, 0.4, 0.55, 0.75)], center: CGPoint(x: 18, y: 34), radius: 20,
               locations: [0, 0.55, 1], clip: bell)
        stroke(ctx, bell, rgb(0.2, 0.15, 0.25), 1.1)
        // Radial canals and the gonad ring
        for k in 0..<5 {
            let x = 10 + CGFloat(k) * 6
            line(ctx, (22, 37), (x, 24), rgb(0.35, 0.25, 0.45, 0.4), 0.7)
        }
        let ring = CGPath(ellipseIn: CGRect(x: 15, y: 27, width: 14, height: 7), transform: nil)
        stroke(ctx, ring, rgb(0.6, 0.4, 0.7, 0.7), 1.4)
    }

    static func drawSiphonGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: 22, y: 30), radius: 9)
        for k in 0..<6 { fill(ctx, circle(8.6 + CGFloat(k) * 5.4, 23, 1.1), rgb(1, 1, 1)) }
    }

    // MARK: Barbjaw — fanged hunter, seen head-on

    static func drawBarbjaw(_ ctx: CGContext, frame: Int) {
        let gape: CGFloat = frame == 0 ? 0 : 2.5
        // Dorsal spines
        for k in 0..<5 {
            let x = 12 + CGFloat(k) * 5
            fill(ctx, path([(x - 2, 33), (x + CGFloat(k - 2) * 1.5, 42), (x + 2, 33)]), rgb(0.55, 0.5, 0.48))
        }
        // Side fins
        for s: CGFloat in [-1, 1] {
            let fin = path([(22 + s * 13, 24), (22 + s * 21, 30), (22 + s * 20, 18), (22 + s * 14, 16)])
            linear(ctx, fin, [rgb(0.8, 0.75, 0.72), rgb(0.35, 0.3, 0.3)], CGPoint(x: 22 + s * 14, y: 24), CGPoint(x: 22 + s * 21, y: 18))
            stroke(ctx, fin, ink, 0.9)
            for k in 0..<3 { line(ctx, (22 + s * 14, 18 + CGFloat(k) * 3), (22 + s * 20, 19 + CGFloat(k) * 4), rgb(0, 0, 0, 0.3), 0.6) }
        }
        // Head
        let head = path([(8, 22), (11, 34), (22, 37), (33, 34), (36, 22), (32, 12), (22, 9), (12, 12)])
        radial(ctx, [rgb(0.96, 0.94, 0.9), rgb(0.62, 0.58, 0.55), rgb(0.28, 0.24, 0.22)], center: CGPoint(x: 18, y: 30), radius: 22,
               locations: [0, 0.5, 1], clip: head)
        stroke(ctx, head, ink, 1.3)
        // Gaping jaw full of needle teeth
        let jaw = path([(13, 14 + gape), (22, 6 - gape), (31, 14 + gape), (22, 16)])
        fill(ctx, jaw, rgb(0.08, 0.02, 0.03))
        stroke(ctx, jaw, ink, 1)
        for k in 0..<7 {
            let x = 14 + CGFloat(k) * 2.7
            let up: CGFloat = (k % 2 == 0) ? 1 : -1
            fill(ctx, path([(x - 0.8, 14 + gape - CGFloat(abs(k - 3)) * 1.2), (x, 9 - gape * 0.5 + up), (x + 0.8, 14 + gape - CGFloat(abs(k - 3)) * 1.2)]),
                 rgb(0.95, 0.95, 0.9))
        }
        // Eyes
        for s: CGFloat in [-1, 1] {
            fill(ctx, circle(22 + s * 7, 24, 3.4), rgb(0.95, 0.9, 0.6))
            fill(ctx, circle(22 + s * 7, 24, 1.6), rgb(0.05, 0.02, 0.02))
        }
        line(ctx, (14, 30), (30, 30), rgb(0, 0, 0, 0.25), 0.7)
    }

    static func drawBarbjawGlow(_ ctx: CGContext) {
        for s: CGFloat in [-1, 1] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 22 + s * 7, y: 24), radius: 5) }
    }

    // MARK: Matriarch — great lure-bearing queen of the school

    static func drawMatriarch(_ ctx: CGContext, frame: Int) {
        let sway: CGFloat = frame == 0 ? 1.5 : -1.5
        // Lure stalk arching over the head
        let stalk = CGMutablePath()
        stalk.move(to: CGPoint(x: 28, y: 40))
        stalk.addQuadCurve(to: CGPoint(x: 28 + 12 + sway, y: 52), control: CGPoint(x: 26, y: 55))
        stroke(ctx, stalk, rgb(0.5, 0.45, 0.42), 1.6)
        fill(ctx, circle(40 + sway, 51, 3.4), rgb(0.9, 0.95, 0.8))
        // Crown of spines
        for k in 0..<7 {
            let a = CGFloat.pi * (0.2 + 0.6 * CGFloat(k) / 6)
            let base = CGPoint(x: 28 + cos(a) * 15, y: 30 + sin(a) * 10)
            let tip = CGPoint(x: 28 + cos(a) * 24, y: 30 + sin(a) * 18)
            fill(ctx, path([(base.x - 2, base.y), (tip.x, tip.y), (base.x + 2, base.y)]), rgb(0.6, 0.55, 0.5))
        }
        // Long trailing fins
        for s: CGFloat in [-1, 1] {
            let fin = CGMutablePath()
            fin.move(to: CGPoint(x: 28 + s * 15, y: 26))
            fin.addCurve(to: CGPoint(x: 28 + s * 26, y: 6 + sway * s), control1: CGPoint(x: 28 + s * 28, y: 26),
                         control2: CGPoint(x: 28 + s * 30, y: 14))
            fin.addCurve(to: CGPoint(x: 28 + s * 13, y: 16), control1: CGPoint(x: 28 + s * 22, y: 10), control2: CGPoint(x: 28 + s * 16, y: 12))
            fin.closeSubpath()
            linear(ctx, fin, [rgb(0.85, 0.8, 0.9, 0.9), rgb(0.4, 0.35, 0.45, 0.6)], CGPoint(x: 28 + s * 15, y: 24), CGPoint(x: 28 + s * 26, y: 6))
            stroke(ctx, fin, ink, 0.9)
            for k in 0..<4 { line(ctx, (28 + s * 15, 22 - CGFloat(k) * 2), (28 + s * (20 + CGFloat(k) * 2), 10 + CGFloat(k)), rgb(0, 0, 0, 0.3), 0.6) }
        }
        // Body
        let body = path([(12, 24), (15, 37), (28, 42), (41, 37), (44, 24), (40, 13), (28, 8), (16, 13)])
        radial(ctx, [rgb(0.98, 0.96, 0.92), rgb(0.66, 0.6, 0.6), rgb(0.3, 0.26, 0.28)], center: CGPoint(x: 23, y: 34), radius: 28,
               locations: [0, 0.5, 1], clip: body)
        stroke(ctx, body, ink, 1.4)
        // Scale pattern
        for row in 0..<3 {
            for k in 0..<4 {
                let cx = 19 + CGFloat(k) * 6 + CGFloat(row % 2) * 3, cy = 33 - CGFloat(row) * 5
                let arc = CGMutablePath()
                arc.addArc(center: CGPoint(x: cx, y: cy), radius: 2.6, startAngle: .pi, endAngle: 0, clockwise: true)
                stroke(ctx, arc, rgb(0, 0, 0, 0.22), 0.6)
            }
        }
        // Cavernous mouth
        let mouth = path([(17, 15), (28, 7), (39, 15), (28, 18)])
        fill(ctx, mouth, rgb(0.06, 0.02, 0.05))
        stroke(ctx, mouth, ink, 1)
        for k in 0..<9 {
            let x = 18.5 + CGFloat(k) * 2.4
            fill(ctx, path([(x - 0.7, 15.5 - CGFloat(abs(k - 4)) * 0.9), (x, 11.5), (x + 0.7, 15.5 - CGFloat(abs(k - 4)) * 0.9)]), rgb(0.95, 0.95, 0.9))
        }
        // Eyes
        for s: CGFloat in [-1, 1] {
            fill(ctx, circle(28 + s * 8, 25, 3.8), rgb(0.95, 0.85, 0.5))
            fill(ctx, circle(28 + s * 8, 25, 1.8), rgb(0.05, 0.02, 0.02))
        }
    }

    static func drawMatriarchGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0)], center: CGPoint(x: 40, y: 51), radius: 9, locations: [0, 0.4, 1])
        for s: CGFloat in [-1, 1] { radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: 28 + s * 8, y: 25), radius: 5) }
    }

    // MARK: The diver — armoured submersible, bow pointing up

    static func drawDiver(_ ctx: CGContext) {
        // Stern thrusters
        for s: CGFloat in [-1, 1] {
            let pod = rect(22 + s * 11 - 4, 4, 8, 14, r: 3.5)
            linear(ctx, pod, [rgb(0.75, 0.72, 0.62), rgb(0.3, 0.28, 0.24)], CGPoint(x: 22 + s * 11 - 4, y: 0), CGPoint(x: 22 + s * 11 + 4, y: 0))
            stroke(ctx, pod, ink, 1)
            fill(ctx, rect(22 + s * 11 - 3, 2, 6, 3, r: 1), rgb(0.15, 0.15, 0.15))
            for k in 0..<3 { line(ctx, (22 + s * 11 - 3.5, 8 + CGFloat(k) * 3), (22 + s * 11 + 3.5, 8 + CGFloat(k) * 3), rgb(0, 0, 0, 0.3), 0.6) }
        }
        // Stabiliser fins
        for s: CGFloat in [-1, 1] {
            let fin = path([(22 + s * 7, 20), (22 + s * 19, 14), (22 + s * 19, 10), (22 + s * 7, 13)])
            fill(ctx, fin, rgb(0.85, 0.45, 0.12))
            stroke(ctx, fin, ink, 0.9)
        }
        // Hull: armoured, faceted, bow up
        let hull = path([(22, 40), (29, 33), (31, 20), (28, 8), (16, 8), (13, 20), (15, 33)])
        linear(ctx, hull, [rgb(0.96, 0.9, 0.62), rgb(0.85, 0.66, 0.22), rgb(0.42, 0.3, 0.1)],
               CGPoint(x: 14, y: 34), CGPoint(x: 30, y: 10), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.3)
        // Hull plating and rivets
        line(ctx, (14, 22), (30, 22), rgb(0, 0, 0, 0.3), 0.8)
        line(ctx, (15, 14), (29, 14), rgb(0, 0, 0, 0.3), 0.8)
        rivets(ctx, [(16, 18), (28, 18), (17, 26), (27, 26)], r: 0.9)
        // Faceted viewport
        let port = path([(22, 33), (26, 29), (26, 24), (22, 22), (18, 24), (18, 29)])
        linear(ctx, port, [rgb(0.55, 0.95, 1), rgb(0.05, 0.3, 0.45)], CGPoint(x: 19, y: 32), CGPoint(x: 25, y: 23))
        stroke(ctx, port, ink, 1)
        line(ctx, (22, 33), (22, 22), rgb(0, 0, 0, 0.35), 0.6)
        fill(ctx, path([(19.5, 29), (21.5, 31.5), (21.5, 27)]), rgb(1, 1, 1, 0.7))
        // Harpoon launcher at the bow
        fill(ctx, rect(20.5, 38, 3, 6, r: 1), steelDark)
        // Floodlights
        for s: CGFloat in [-1, 1] { fill(ctx, circle(22 + s * 6, 35, 1.6), rgb(0.95, 0.95, 0.8)) }
    }

    static func drawDiverGlow(_ ctx: CGContext) {
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 22 + s * 6, y: 35), radius: 3.5)
            radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 22 + s * 11, y: 3), radius: 4)
        }
        radial(ctx, [rgb(1, 1, 1, 0.8), rgb(1, 1, 1, 0)], center: CGPoint(x: 22, y: 28), radius: 4)
    }

    // MARK: Bubbles and scales

    static func drawBubble(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0.05), rgb(1, 1, 1, 0.15), rgb(1, 1, 1, 0.7)], center: CGPoint(x: 10, y: 10), radius: 8,
               locations: [0, 0.7, 1], clip: circle(10, 10, 8))
        stroke(ctx, circle(10, 10, 8), rgb(1, 1, 1, 0.8), 0.8)
        fill(ctx, CGPath(ellipseIn: CGRect(x: 5.5, y: 11, width: 4, height: 2.5), transform: nil), rgb(1, 1, 1, 0.9))
    }

    static func drawScale(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 31))
        let w = 6 + CGFloat(r.unit()) * 6
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 10 - w, y: 8))
        p.addQuadCurve(to: CGPoint(x: 10 + w, y: 8), control: CGPoint(x: 10, y: 18))
        p.addQuadCurve(to: CGPoint(x: 10 - w, y: 8), control: CGPoint(x: 10, y: 4))
        linear(ctx, p, [rgb(0.95, 0.95, 0.95), rgb(0.5, 0.5, 0.55)], CGPoint(x: 10, y: 16), CGPoint(x: 10, y: 4))
        stroke(ctx, p, ink, 0.7)
    }

    // MARK: Logo

    static func drawLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 210, nil)
        let attr = NSAttributedString(string: "GALAXIAN", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 18
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 9, y: 66)
        // Rising bubbles behind the letters
        var r = SplitMix(seed: 4)
        let bubbleLeft = max(40, origin.x - 20)
        let bubbleSpan = min(1120 - bubbleLeft, CGFloat(w) + 40)
        for _ in 0..<26 {
            let x = bubbleLeft + CGFloat(r.unit()) * bubbleSpan, y = 20 + CGFloat(r.unit()) * 220, rad = 3 + CGFloat(r.unit()) * 9
            stroke(ctx, circle(x, y, rad), rgb(0.6, 0.9, 1, 0.35), 1.5)
        }
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(0.2, 0.7, 1, 0.3))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(rgb(0.01, 0.04, 0.08, 1))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(0.95, 1, 1), rgb(0.5, 0.9, 1), rgb(0.1, 0.4, 0.75), rgb(0.02, 0.12, 0.3), rgb(0.3, 0.95, 0.85)] as CFArray,
                           locations: [0, 0.35, 0.55, 0.78, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 220), end: CGPoint(x: 0, y: 66), options: [])
        // Ripples across the letters
        ctx.setFillColor(rgb(1, 1, 1, 0.12))
        for k in 0..<6 {
            let p = CGMutablePath()
            let y = 110 + CGFloat(k) * 16
            p.move(to: CGPoint(x: 0, y: y))
            var x: CGFloat = 0
            while x < 1200 {
                p.addQuadCurve(to: CGPoint(x: x + 60, y: y), control: CGPoint(x: x + 30, y: y + 5))
                x += 60
            }
            ctx.addPath(p)
            ctx.setStrokeColor(rgb(1, 1, 1, 0.14))
            ctx.setLineWidth(2)
            ctx.strokePath()
        }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.6)
        ctx.setStrokeColor(rgb(1, 1, 1, 0.7))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

/// Tiny deterministic generator for art.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
