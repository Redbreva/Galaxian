import AppKit
import CoreGraphics
import CoreText

/// Procedural 8-bit / BBC Micro and PS5-ready Modern HD space sprite art for Galaxian.
/// Every design is drawn in its own design space (y up) and scaled into the texture atlas.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: Drawing Helpers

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

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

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

    /// Draws an authentic crisp 8-bit pixel grid (`rows[0]` = top row in CGContext Y-up).
    static func drawPixelGrid(_ ctx: CGContext, rows: [String], palette: [Character: CGColor]) {
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        let h = rows.count
        for (rowIdx, row) in rows.enumerated() {
            let y = CGFloat(h - 1 - rowIdx)
            for (colIdx, ch) in row.enumerated() {
                guard let col = palette[ch] else { continue }
                ctx.setFillColor(col)
                ctx.fill(CGRect(x: CGFloat(colIdx), y: y, width: 1.0, height: 1.0))
            }
        }
        ctx.restoreGState()
    }

    static let ink = rgb(0.05, 0.05, 0.08)
    static let steelLight = rgb(0.82, 0.86, 0.92)
    static let steelMid = rgb(0.46, 0.50, 0.58)
    static let steelDark = rgb(0.16, 0.18, 0.24)
    static let amber = rgb(1.0, 0.68, 0.12)
    static let hazardDark = rgb(0.1, 0.1, 0.1)

    // MARK: Atlas Registration

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }

        // PS5-Ready Modern HD Space Sprites
        add("drone0", 192, 192, CGSize(width: 40, height: 40)) { drawDrone($0, frame: 0) }
        add("drone1", 192, 192, CGSize(width: 40, height: 40)) { drawDrone($0, frame: 1) }
        add("droneGlow", 192, 192, CGSize(width: 40, height: 40), drawDroneGlow)

        add("raider0", 208, 208, CGSize(width: 44, height: 44)) { drawRaider($0, frame: 0) }
        add("raider1", 208, 208, CGSize(width: 44, height: 44)) { drawRaider($0, frame: 1) }
        add("raiderGlow", 208, 208, CGSize(width: 44, height: 44), drawRaiderGlow)

        add("escort0", 208, 208, CGSize(width: 44, height: 44)) { drawEscort($0, frame: 0) }
        add("escort1", 208, 208, CGSize(width: 44, height: 44)) { drawEscort($0, frame: 1) }
        add("escortGlow", 208, 208, CGSize(width: 44, height: 44), drawEscortGlow)

        add("flagship0", 256, 256, CGSize(width: 56, height: 56)) { drawFlagship($0, frame: 0) }
        add("flagship1", 256, 256, CGSize(width: 56, height: 56)) { drawFlagship($0, frame: 1) }
        add("flagshipGlow", 256, 256, CGSize(width: 56, height: 56), drawFlagshipGlow)

        add("ship", 224, 224, CGSize(width: 44, height: 44)) { drawShip($0, armed: true) }
        add("shipEmpty", 224, 224, CGSize(width: 44, height: 44)) { drawShip($0, armed: false) }
        add("shipGlow", 224, 224, CGSize(width: 44, height: 44), drawShipGlow)
        add("shield", 224, 224, CGSize(width: 44, height: 44), drawShield)

        // Shared Particles & Marquee
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        add("beam", 64, 64, CGSize(width: 1, height: 1), drawBeam)
        add("bolt", 128, 48, CGSize(width: 8, height: 3), drawBolt)
        add("reticle", 160, 160, CGSize(width: 100, height: 100), drawReticle)
        for i in 0..<4 {
            add("debris\(i)", 96, 96, CGSize(width: 20, height: 20)) { drawDebris($0, seed: i) }
        }
        add("logo", 2400, 520, CGSize(width: 1200, height: 260), drawLogo)
        add("vignetteBar", 256, 64, CGSize(width: 1, height: 1), drawBar)

        // Authentic 8-Bit / BBC Micro & Arcade CRT Sprites (crisp 16x16 grids scaled 8x)
        let bbcDesign = CGSize(width: 16, height: 16)
        add("bbc_ship", 128, 128, bbcDesign) { drawBBCShip($0, armed: true) }
        add("bbc_shipEmpty", 128, 128, bbcDesign) { drawBBCShip($0, armed: false) }
        add("bbc_flagship0", 128, 128, bbcDesign) { drawBBCFlagship($0, frame: 0) }
        add("bbc_flagship1", 128, 128, bbcDesign) { drawBBCFlagship($0, frame: 1) }
        add("bbc_escort0", 128, 128, bbcDesign) { drawBBCEscort($0, frame: 0) }
        add("bbc_escort1", 128, 128, bbcDesign) { drawBBCEscort($0, frame: 1) }
        add("bbc_raider0", 128, 128, bbcDesign) { drawBBCRaider($0, frame: 0) }
        add("bbc_raider1", 128, 128, bbcDesign) { drawBBCRaider($0, frame: 1) }
        add("bbc_drone0", 128, 128, bbcDesign) { drawBBCDrone($0, frame: 0) }
        add("bbc_drone1", 128, 128, bbcDesign) { drawBBCDrone($0, frame: 1) }
        add("bbc_playerShot", 64, 128, CGSize(width: 8, height: 16)) { drawBBCPlayerShot($0) }
        add("bbc_enemyShot0", 64, 128, CGSize(width: 8, height: 16)) { drawBBCEnemyShot($0, frame: 0) }
        add("bbc_enemyShot1", 64, 128, CGSize(width: 8, height: 16)) { drawBBCEnemyShot($0, frame: 1) }
        add("bbc_explosion0", 128, 128, bbcDesign) { drawBBCExplosion($0, frame: 0) }
        add("bbc_explosion1", 128, 128, bbcDesign) { drawBBCExplosion($0, frame: 1) }
        add("bbc_explosion2", 128, 128, bbcDesign) { drawBBCExplosion($0, frame: 2) }
        add("bbc_shield", 128, 128, bbcDesign) { drawBBCShield($0) }
        add("bbc_logo", 1200, 260, CGSize(width: 600, height: 130), drawBBCLogo)
    }

    // MARK: Base FX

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

    // MARK: - 8-Bit / BBC Micro Space Sprites
    // Aliens face downward (-y / bottom row) towards the Galaxip!
    // Galaxip faces upward (+y / top row).

    private static let palBBC: [Character: CGColor] = [
        "W": rgb(1.0, 1.0, 1.0),
        "R": rgb(1.0, 0.14, 0.18),
        "Y": rgb(1.0, 0.90, 0.10),
        "O": rgb(1.0, 0.52, 0.08),
        "B": rgb(0.18, 0.48, 1.0),
        "C": rgb(0.12, 0.94, 1.0),
        "M": rgb(0.95, 0.22, 0.92),
        "P": rgb(0.65, 0.16, 0.95),
        "G": rgb(0.20, 1.0, 0.36),
    ]

    static func drawBBCShip(_ ctx: CGContext, armed: Bool) {
        let m: Character = armed ? "Y" : "."
        let t: Character = armed ? "R" : "."
        let grid = [
            ".......\(t)\(t).......",
            ".......\(m)\(m).......",
            ".......WW.......",
            "......WWWW......",
            "......WWWW......",
            "...R..WCCW..R...",
            "...R.WWWWWW.R...",
            "...W.WBBBBW.W...",
            "..WW.WWWWWW.WW..",
            "..WBWWWWWWWWBW..",
            ".WWBWWBBBBWWBWW.",
            ".WWWWWBBBBWWWWW.",
            "WW.WW......WW.WW",
            "W..WW......WW..W",
            ".......YY.......",
            "................",
        ]
        drawPixelGrid(ctx, rows: grid, palette: palBBC)
    }

    static func drawBBCFlagship(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "......YYYY......",
            ".....YYYYYY.....",
            "..RR..YYYY..RR..",
            ".RRRR.YYYY.RRRR.",
            "RRRRRYYYYYYRRRRR",
            "RRRRYYYYYYYYRRRR",
            "RRRYYBBYYBBYYRRR",
            ".RRYYYYYYYYYYRR.",
            "..RYYYYYYYYYYR..",
            "....YYYYYYYY....",
            "....YY.YY.YY....",
            "....YY.YY.YY....",
            ".....Y....Y.....",
            "................",
            "................",
            "................",
        ]
        let grid1 = [
            "......YYYY......",
            ".....YYYYYY.....",
            "...R..YYYY..R...",
            "..RRR.YYYY.RRR..",
            ".RRRRYYYYYYRRRR.",
            "RRRRRYYYYYYRRRRR",
            "RRRYYBBYYBBYYRRR",
            ".RRYYYYYYYYYYRR.",
            "..RYYYYYYYYYYR..",
            "....YYYYYYYY....",
            "....YY.YY.YY....",
            ".....Y.YY.Y.....",
            "......Y..Y......",
            "................",
            "................",
            "................",
        ]
        drawPixelGrid(ctx, rows: frame == 0 ? grid0 : grid1, palette: palBBC)
    }

    static func drawBBCEscort(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "....YY....YY....",
            ".....Y....Y.....",
            "...RRRRRRRRRR...",
            "..RRRRRRRRRRRR..",
            ".RRRRYYYYYYRRRR.",
            "RRRRRYYYYYYRRRRR",
            "RR.RRRYYYYRRR.RR",
            "R..R.RRRRRR.R..R",
            "R....RR..RR....R",
            "....RRR..RRR....",
            "...RR......RR...",
            "...R........R...",
            "................",
            "................",
            "................",
            "................",
        ]
        let grid1 = [
            "....YY....YY....",
            ".....Y....Y.....",
            "...RRRRRRRRRR...",
            "..RRRRRRRRRRRR..",
            ".RRRRYYYYYYRRRR.",
            "RRRRRYYYYYYRRRRR",
            ".RRRRRYYYYRRRRR.",
            "..RR.RRRRRR.RR..",
            "..R..RR..RR..R..",
            "....RRR..RRR....",
            "....RR....RR....",
            "....R......R....",
            "................",
            "................",
            "................",
            "................",
        ]
        drawPixelGrid(ctx, rows: frame == 0 ? grid0 : grid1, palette: palBBC)
    }

    static func drawBBCRaider(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "...CC......CC...",
            "....CC....CC....",
            "...MMMMMMMMMM...",
            "..MMMPPPPPPMMM..",
            ".MMMYYPPPPYYMMM.",
            "MMMMPPPPPPPPMMMM",
            "MM.MMPPPPPPMM.MM",
            "M..MMMPPPPMMM..M",
            "....MM....MM....",
            "...MMM....MMM...",
            "..MM........MM..",
            "................",
            "................",
            "................",
            "................",
            "................",
        ]
        let grid1 = [
            "...CC......CC...",
            "....CC....CC....",
            "...MMMMMMMMMM...",
            "..MMMPPPPPPMMM..",
            ".MMMYYPPPPYYMMM.",
            "MMMMPPPPPPPPMMMM",
            ".MMMMPPPPPPMMMM.",
            "..MM.MPPPPM.MM..",
            "..M..MM..MM..M..",
            "....MM....MM....",
            "...MM......MM...",
            "................",
            "................",
            "................",
            "................",
            "................",
        ]
        drawPixelGrid(ctx, rows: frame == 0 ? grid0 : grid1, palette: palBBC)
    }

    static func drawBBCDrone(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "....CC....CC....",
            ".....CCCCCC.....",
            "...BBBBBBBBBB...",
            "..BBBBCCCCBBBB..",
            ".BBBYYBBBBYYBBB.",
            "BBBBBBBBBBBBBBBB",
            "BB.BBBBBBBBBB.BB",
            "B...BB....BB...B",
            "....BB....BB....",
            "...BB......BB...",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
        ]
        let grid1 = [
            "....CC....CC....",
            ".....CCCCCC.....",
            "...BBBBBBBBBB...",
            "..BBBBCCCCBBBB..",
            ".BBBYYBBBBYYBBB.",
            "BBBBBBBBBBBBBBBB",
            ".BBBBBBBBBBBBBB.",
            "..B.BB....BB.B..",
            "....BB....BB....",
            "....BB....BB....",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
        ]
        drawPixelGrid(ctx, rows: frame == 0 ? grid0 : grid1, palette: palBBC)
    }

    static func drawBBCPlayerShot(_ ctx: CGContext) {
        let grid = [
            "...RR...",
            "...WW...",
            "...YY...",
            "...YY...",
            "...YY...",
            "...YY...",
            "...YY...",
            "...YY...",
            "...OO...",
            "...OO...",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
        ]
        drawPixelGrid(ctx, rows: grid, palette: palBBC)
    }

    static func drawBBCEnemyShot(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "...RR...",
            "..RRRR..",
            "...WW...",
            "...YY...",
            "...YY...",
            "...WW...",
            "..RRRR..",
            "...RR...",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
        ]
        let grid1 = [
            "...YY...",
            "...WW...",
            "..RRRR..",
            "...YY...",
            "..RRRR..",
            "...WW...",
            "...YY...",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
            "........",
        ]
        drawPixelGrid(ctx, rows: frame == 0 ? grid0 : grid1, palette: palBBC)
    }

    static func drawBBCExplosion(_ ctx: CGContext, frame: Int) {
        let grid0 = [
            "................",
            "................",
            "................",
            "....R......R....",
            ".....Y....Y.....",
            "......WWWW......",
            "....YYWWWWYY....",
            "...RWWWWWWWWR...",
            "....YYWWWWYY....",
            "......WWWW......",
            ".....Y....Y.....",
            "....R......R....",
            "................",
            "................",
            "................",
            "................",
        ]
        let grid1 = [
            "..R..........R..",
            "...Y........Y...",
            "......R..R......",
            "..Y..YWWWWY..Y..",
            "....YYWWWWYY....",
            ".R..WWWWWWWW..R.",
            "....WWYYYYWW....",
            ".Y..WWYYYYWW..Y.",
            "....WWWWWWWW....",
            ".R..YYWWWWYY..R.",
            "....Y.WWWW.Y....",
            "..Y..R....R..Y..",
            "...R........R...",
            "..R..........R..",
            "................",
            "................",
        ]
        let grid2 = [
            "R..............R",
            "..O..........O..",
            "....R......R....",
            "......O..O......",
            "..O..........O..",
            "....R......R....",
            ".......YY.......",
            "R..O........O..R",
            ".......YY.......",
            "....R......R....",
            "..O..........O..",
            "......O..O......",
            "....R......R....",
            "..O..........O..",
            "R..............R",
            "................",
        ]
        let grid = frame == 0 ? grid0 : (frame == 1 ? grid1 : grid2)
        drawPixelGrid(ctx, rows: grid, palette: palBBC)
    }

    static func drawBBCShield(_ ctx: CGContext) {
        let grid = [
            "....CCCCCCCC....",
            "..CC........CC..",
            ".C............C.",
            ".C............C.",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            "C..............C",
            ".C............C.",
            ".C............C.",
            "..CC........CC..",
            "....CCCCCCCC....",
        ]
        drawPixelGrid(ctx, rows: grid, palette: palBBC)
    }

    static func drawBBCLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("Courier-Bold" as CFString, 104, nil)
        let text = "GALAXIAN"
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 8
        ])
        let ctLine = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
        let origin = CGPoint(x: (600 - CGFloat(w)) / 2 + 4, y: 26)

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.textMatrix = .identity
        ctx.setLineJoin(.miter)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(10)
        ctx.setStrokeColor(rgb(0.95, 0.14, 0.18))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)

        ctx.setTextDrawingMode(.fill)
        ctx.setFillColor(rgb(1.0, 0.90, 0.12))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }

    // MARK: - PS5-Ready Modern HD Space Sprites
    // Aliens point downward (-y) in design space; Player Galaxip points upward (+y).

    /// Drone (100/50 pts): Cobalt & cyan crescent-wing interceptor
    static func drawDrone(_ ctx: CGContext, frame: Int) {
        let flap: CGFloat = frame == 0 ? 3.2 : -2.4
        // Wing struts & swept outer wings
        for s: CGFloat in [-1, 1] {
            let wing = path([
                (20 + s * 6, 22),
                (20 + s * 17.5, 29 + flap),
                (20 + s * 16.0, 17 + flap * 0.4),
                (20 + s * 9, 13)
            ])
            linear(ctx, wing, [rgb(0.32, 0.85, 1.0), rgb(0.10, 0.34, 0.82), rgb(0.05, 0.14, 0.42)],
                   CGPoint(x: 20, y: 30), CGPoint(x: 20 + s * 18, y: 14), locations: [0, 0.55, 1])
            stroke(ctx, wing, ink, 1.0)
            // Wing leading edge highlight
            line(ctx, (20 + s * 7, 21), (20 + s * 16.5, 27 + flap), rgb(0.65, 0.96, 1.0, 0.85), 0.9)
            // Tail pincer
            let leg = path([(20 + s * 4, 13), (20 + s * 7.5, 6), (20 + s * 3.5, 8), (20 + s * 1.8, 12)])
            fill(ctx, leg, rgb(0.18, 0.65, 0.98))
            stroke(ctx, leg, ink, 0.8)
        }
        // Armored central carapace
        let hull = path([(20, 34), (27, 26), (28, 15), (23, 8), (17, 8), (12, 15), (13, 26)])
        linear(ctx, hull, [rgb(0.68, 0.95, 1.0), rgb(0.18, 0.48, 0.92), rgb(0.06, 0.16, 0.45)],
               CGPoint(x: 15, y: 33), CGPoint(x: 25, y: 9), locations: [0, 0.48, 1])
        stroke(ctx, hull, ink, 1.2)
        // Crown sensor bar
        fill(ctx, rect(15, 28, 10, 3.2, r: 1.5), rgb(0.20, 0.95, 1.0))
        // Glowing yellow sensor eyes
        for s: CGFloat in [-1, 1] {
            fill(ctx, ellipse(20 + s * 4.2, 17, 2.2, 1.8), rgb(1.0, 0.92, 0.18))
        }
        // Panel seam
        line(ctx, (20, 32), (20, 12), rgb(0.04, 0.10, 0.28, 0.45), 0.8)
    }

    static func drawDroneGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(0.2, 0.92, 1.0, 0.85), rgb(0.2, 0.92, 1.0, 0)], center: CGPoint(x: 20, y: 29.5), radius: 7)
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1.0, 0.94, 0.3, 1.0), rgb(1.0, 0.94, 0.3, 0)], center: CGPoint(x: 20 + s * 4.2, y: 17), radius: 3.6)
        }
    }

    /// Raider (75/35 pts): Amethyst-violet & electric cyan cosmic invader
    static func drawRaider(_ ctx: CGContext, frame: Int) {
        let flap: CGFloat = frame == 0 ? 3.5 : -2.2
        // Top cybernetic antennae
        for s: CGFloat in [-1, 1] {
            line(ctx, (22 + s * 5, 34), (22 + s * 10, 41), rgb(0.25, 0.96, 1.0), 1.6)
            fill(ctx, circle(22 + s * 10, 41, 1.6), rgb(0.85, 1.0, 1.0))
        }
        // Serrated battle wings
        for s: CGFloat in [-1, 1] {
            let wing = path([
                (22 + s * 7, 27),
                (22 + s * 19.5, 33 + flap),
                (22 + s * 20.5, 22 + flap * 0.4),
                (22 + s * 14.5, 14),
                (22 + s * 8, 17)
            ])
            linear(ctx, wing, [rgb(0.95, 0.42, 0.98), rgb(0.55, 0.16, 0.78), rgb(0.22, 0.06, 0.40)],
                   CGPoint(x: 22, y: 33), CGPoint(x: 22 + s * 20, y: 14), locations: [0, 0.55, 1])
            stroke(ctx, wing, ink, 1.1)
            // Mandible
            let tusk = path([(22 + s * 4.5, 13), (22 + s * 8.5, 5), (22 + s * 4.0, 7.5), (22 + s * 2.0, 12)])
            fill(ctx, tusk, rgb(0.88, 0.32, 0.95))
            stroke(ctx, tusk, ink, 0.9)
        }
        // Central metallic carapace
        let body = path([(22, 36), (31, 29), (32, 17), (26, 9), (18, 9), (12, 17), (13, 29)])
        linear(ctx, body, [rgb(0.96, 0.65, 1.0), rgb(0.62, 0.18, 0.85), rgb(0.24, 0.06, 0.42)],
               CGPoint(x: 16, y: 35), CGPoint(x: 28, y: 10), locations: [0, 0.5, 1])
        stroke(ctx, body, ink, 1.3)
        // Cyan plasma core
        let core = path([(22, 29), (26, 23), (22, 18), (18, 23)])
        fill(ctx, core, rgb(0.22, 0.98, 1.0))
        stroke(ctx, core, ink, 0.8)
        // Amber eyes
        for s: CGFloat in [-1, 1] {
            fill(ctx, circle(22 + s * 5.2, 18, 2.2), rgb(1.0, 0.88, 0.20))
        }
    }

    static func drawRaiderGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(0.25, 0.96, 1.0, 0.95), rgb(0.25, 0.96, 1.0, 0)], center: CGPoint(x: 22, y: 23), radius: 7)
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1.0, 0.85, 0.25, 0.95), rgb(1.0, 0.85, 0.25, 0)], center: CGPoint(x: 22 + s * 5.2, y: 18), radius: 3.5)
        }
    }

    /// Escort Commander (110/50 pts): Crimson armored Galaxian wing commander
    static func drawEscort(_ ctx: CGContext, frame: Int) {
        let flap: CGFloat = frame == 0 ? 3.5 : -2.8
        // Twin gold radar horns
        for s: CGFloat in [-1, 1] {
            fill(ctx, path([(22 + s * 4, 34), (22 + s * 8.5, 42), (22 + s * 5.8, 33)]), rgb(1.0, 0.84, 0.18))
            stroke(ctx, path([(22 + s * 4, 34), (22 + s * 8.5, 42), (22 + s * 5.8, 33)]), ink, 0.8)
        }
        // Heavy crimson interceptor wings
        for s: CGFloat in [-1, 1] {
            let wing = path([
                (22 + s * 7, 29),
                (22 + s * 20.5, 34 + flap),
                (22 + s * 21.0, 20 + flap * 0.4),
                (22 + s * 14, 12),
                (22 + s * 8, 17)
            ])
            linear(ctx, wing, [rgb(1.0, 0.42, 0.36), rgb(0.84, 0.12, 0.16), rgb(0.38, 0.04, 0.08)],
                   CGPoint(x: 22, y: 34), CGPoint(x: 22 + s * 21, y: 12), locations: [0, 0.55, 1])
            stroke(ctx, wing, ink, 1.1)
            // Gold wing stripe
            line(ctx, (22 + s * 9, 25), (22 + s * 17.5, 28 + flap * 0.7), rgb(1.0, 0.84, 0.24), 1.6)
            // Wingtip cannon / pincer
            let claw = path([(22 + s * 5, 14), (22 + s * 9, 5), (22 + s * 4.5, 8), (22 + s * 2.5, 12)])
            fill(ctx, claw, rgb(1.0, 0.28, 0.26))
            stroke(ctx, claw, ink, 0.9)
        }
        // Armored fuselage
        let hull = path([(22, 37), (31, 30), (32, 16), (26, 9), (18, 9), (12, 16), (13, 30)])
        linear(ctx, hull, [rgb(1.0, 0.56, 0.48), rgb(0.88, 0.14, 0.18), rgb(0.36, 0.04, 0.08)],
               CGPoint(x: 16, y: 36), CGPoint(x: 28, y: 10), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.3)
        // Gold breastplate crest
        let crest = path([(22, 31), (27, 24), (22, 17), (17, 24)])
        linear(ctx, crest, [rgb(1.0, 0.95, 0.55), rgb(0.95, 0.65, 0.10)], CGPoint(x: 18, y: 30), CGPoint(x: 26, y: 18))
        stroke(ctx, crest, ink, 0.9)
        // Glowing white-yellow eyes
        for s: CGFloat in [-1, 1] {
            fill(ctx, circle(22 + s * 5.2, 16, 2.3), rgb(1.0, 0.96, 0.65))
        }
    }

    static func drawEscortGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1.0, 0.82, 0.25, 0.9), rgb(1.0, 0.82, 0.25, 0)], center: CGPoint(x: 22, y: 24), radius: 7)
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1.0, 0.95, 0.5, 0.95), rgb(1.0, 0.95, 0.5, 0)], center: CGPoint(x: 22 + s * 5.2, y: 16), radius: 4)
        }
    }

    /// Flagship (180..1000 pts): Iconic Gold & Crimson Galaxian Command Cruiser
    static func drawFlagship(_ ctx: CGContext, frame: Int) {
        let pulse: CGFloat = frame == 0 ? 2.0 : -1.5
        // Crimson swept-up outer battle wings
        for s: CGFloat in [-1, 1] {
            let outerWing = path([
                (28 + s * 10, 34),
                (28 + s * 25, 45 + pulse),
                (28 + s * 26.5, 27 + pulse * 0.4),
                (28 + s * 18, 17),
                (28 + s * 11, 22)
            ])
            linear(ctx, outerWing, [rgb(1.0, 0.36, 0.28), rgb(0.86, 0.10, 0.14), rgb(0.36, 0.03, 0.06)],
                   CGPoint(x: 28, y: 44), CGPoint(x: 28 + s * 26, y: 18), locations: [0, 0.55, 1])
            stroke(ctx, outerWing, ink, 1.3)
            // Gold wingtip thruster emitter
            fill(ctx, circle(28 + s * 23, 39 + pulse * 0.8, 2.4), rgb(1.0, 0.90, 0.25))
            // Forward attack prongs
            let prong = path([(28 + s * 6, 17), (28 + s * 9.5, 6), (28 + s * 4.2, 9), (28 + s * 2.5, 16)])
            linear(ctx, prong, [rgb(1.0, 0.92, 0.42), rgb(0.82, 0.50, 0.06)], CGPoint(x: 28, y: 16), CGPoint(x: 28 + s * 9, y: 6))
            stroke(ctx, prong, ink, 1.0)
        }

        // Golden central command hull (stepped royal hull)
        let hull = path([(28, 49), (38, 42), (42, 27), (35, 14), (21, 14), (14, 27), (18, 42)])
        linear(ctx, hull, [rgb(1.0, 0.96, 0.58), rgb(0.98, 0.72, 0.12), rgb(0.55, 0.32, 0.04)],
               CGPoint(x: 18, y: 48), CGPoint(x: 38, y: 15), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.5)

        // Inner armor bevel plates
        line(ctx, (18, 35), (38, 35), rgb(0.45, 0.25, 0.04, 0.45), 1.0)
        line(ctx, (28, 47), (28, 16), rgb(0.45, 0.25, 0.04, 0.35), 1.0)
        rivets(ctx, [(22, 41), (34, 41), (19, 28), (37, 28)], r: 1.0)

        // Sapphire command bridge canopy + twin cyan viewports
        let bridge = path([(28, 39), (33, 33), (32, 23), (28, 20), (24, 23), (23, 33)])
        linear(ctx, bridge, [rgb(0.48, 0.92, 1.0), rgb(0.10, 0.36, 0.92), rgb(0.03, 0.12, 0.42)],
               CGPoint(x: 24, y: 38), CGPoint(x: 32, y: 22), locations: [0, 0.5, 1])
        stroke(ctx, bridge, ink, 1.1)
        // Specular glass gleam
        fill(ctx, path([(24.8, 33), (27.5, 37), (27.5, 30)]), rgb(1, 1, 1, 0.75))

        // Cyan plasma emitters on lower hull
        for s: CGFloat in [-1, 1] {
            fill(ctx, circle(28 + s * 6.5, 22, 2.2), rgb(0.32, 0.96, 1.0))
        }
    }

    static func drawFlagshipGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(0.35, 0.92, 1.0, 0.9), rgb(0.35, 0.92, 1.0, 0)], center: CGPoint(x: 28, y: 30), radius: 10)
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(1.0, 0.88, 0.25, 0.95), rgb(1.0, 0.88, 0.25, 0)], center: CGPoint(x: 28 + s * 23, y: 39), radius: 5.5)
        }
    }

    /// Player Galaxip Starfighter: Titanium-white hull, royal blue intakes, crimson wingtip blasters, glowing ion nozzles
    static func drawShip(_ ctx: CGContext, armed: Bool) {
        // Twin ion engine nacelles at aft
        for s: CGFloat in [-1, 1] {
            let pod = rect(22 + s * 9.5 - 3.2, 3, 6.4, 12, r: 2.5)
            linear(ctx, pod, [rgb(0.75, 0.80, 0.88), rgb(0.28, 0.32, 0.40)],
                   CGPoint(x: 22 + s * 9.5 - 3.2, y: 0), CGPoint(x: 22 + s * 9.5 + 3.2, y: 0))
            stroke(ctx, pod, ink, 0.9)
            fill(ctx, rect(22 + s * 9.5 - 2.2, 1.5, 4.4, 2.5, r: 1), rgb(0.20, 0.92, 1.0))
        }

        // Crimson wingtip cannons
        for s: CGFloat in [-1, 1] {
            let gun = rect(22 + s * 17.5 - 1.6, 11, 3.2, 14, r: 1.2)
            linear(ctx, gun, [rgb(1.0, 0.42, 0.36), rgb(0.75, 0.08, 0.12)],
                   CGPoint(x: 22 + s * 17.5 - 1.6, y: 18), CGPoint(x: 22 + s * 17.5 + 1.6, y: 18))
            stroke(ctx, gun, ink, 0.8)
        }

        // Delta wings (titanium white outer, royal blue intake stripe)
        for s: CGFloat in [-1, 1] {
            let wing = path([(22 + s * 4, 28), (22 + s * 18.5, 15), (22 + s * 18.5, 8), (22 + s * 5, 11)])
            linear(ctx, wing, [rgb(0.96, 0.98, 1.0), rgb(0.68, 0.74, 0.84), rgb(0.36, 0.42, 0.54)],
                   CGPoint(x: 22, y: 26), CGPoint(x: 22 + s * 18, y: 8), locations: [0, 0.6, 1])
            stroke(ctx, wing, ink, 1.0)
            // Royal-blue chevron inlay
            let inlay = path([(22 + s * 5.5, 21), (22 + s * 15, 14.5), (22 + s * 15, 11), (22 + s * 6, 14)])
            linear(ctx, inlay, [rgb(0.28, 0.66, 1.0), rgb(0.08, 0.24, 0.72)],
                   CGPoint(x: 22, y: 20), CGPoint(x: 22 + s * 15, y: 11))
        }

        // Main center fuselage pointing straight up
        let hull = path([(22, 41), (27.5, 31), (29, 17), (26.5, 6), (17.5, 6), (15, 17), (16.5, 31)])
        linear(ctx, hull, [rgb(1.0, 1.0, 1.0), rgb(0.84, 0.88, 0.94), rgb(0.46, 0.52, 0.62)],
               CGPoint(x: 15, y: 36), CGPoint(x: 29, y: 10), locations: [0, 0.55, 1])
        stroke(ctx, hull, ink, 1.2)
        // Wing/hull seam lines
        line(ctx, (17, 19), (27, 19), rgb(0, 0, 0, 0.25), 0.7)
        line(ctx, (18, 11), (26, 11), rgb(0, 0, 0, 0.25), 0.7)

        // Glowing cyan glass canopy
        let canopy = path([(22, 32), (25.5, 26), (25, 18), (22, 16), (19, 18), (18.5, 26)])
        linear(ctx, canopy, [rgb(0.55, 0.96, 1.0), rgb(0.08, 0.34, 0.68)],
               CGPoint(x: 19, y: 31), CGPoint(x: 25, y: 18))
        stroke(ctx, canopy, ink, 0.9)
        fill(ctx, path([(19.6, 26), (21.6, 30.5), (21.6, 22)]), rgb(1, 1, 1, 0.8))

        // Armed nose laser missile tip (classic Galaxian visual cue when ready to fire!)
        if armed {
            let tip = path([(22, 44.5), (24.2, 38.5), (19.8, 38.5)])
            fill(ctx, tip, rgb(1.0, 0.88, 0.18))
            stroke(ctx, tip, rgb(1.0, 0.25, 0.18), 0.8)
        }
    }

    static func drawShipGlow(_ ctx: CGContext) {
        for s: CGFloat in [-1, 1] {
            radial(ctx, [rgb(0.32, 0.94, 1.0, 1.0), rgb(0.32, 0.94, 1.0, 0)], center: CGPoint(x: 22 + s * 9.5, y: 2), radius: 5.5)
        }
        radial(ctx, [rgb(0.45, 0.96, 1.0, 0.85), rgb(0.45, 0.96, 1.0, 0)], center: CGPoint(x: 22, y: 24), radius: 6)
    }

    static func drawShield(_ ctx: CGContext) {
        radial(ctx, [rgb(0.35, 0.95, 1.0, 0.0), rgb(0.35, 0.95, 1.0, 0.14), rgb(0.45, 0.98, 1.0, 0.85), rgb(0.35, 0.95, 1.0, 0.0)],
               center: CGPoint(x: 22, y: 22), radius: 21.5, locations: [0, 0.72, 0.90, 1.0])
    }

    // MARK: PS5-Ready Space Logo

    static func drawLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 210, nil)
        let attr = NSAttributedString(string: "GALAXIAN", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 18
        ])
        let ctLine = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 9, y: 66)

        // Subtle star glints behind the chrome arcade title
        var r = SplitMix(seed: 1979)
        let spanLeft = max(40, origin.x - 30)
        let spanW = min(1140 - spanLeft, CGFloat(w) + 60)
        for _ in 0..<24 {
            let x = spanLeft + CGFloat(r.unit()) * spanW
            let y = 30 + CGFloat(r.unit()) * 200
            let rad = 2.0 + CGFloat(r.unit()) * 3.5
            fill(ctx, circle(x, y, rad * 0.4), rgb(1.0, 0.95, 0.75, 0.85))
            line(ctx, (x - rad * 1.4, y), (x + rad * 1.4, y), rgb(0.75, 0.92, 1.0, 0.45), 1.0)
            line(ctx, (x, y - rad * 1.4), (x, y + rad * 1.4), rgb(0.75, 0.92, 1.0, 0.45), 1.0)
        }

        // Cosmic crimson-gold arcade drop outline
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(0.95, 0.22, 0.16, 0.35))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(rgb(0.04, 0.02, 0.10, 1.0))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()

        // Chrome-to-solar-gold arcade gradient fill
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1.0, 0.98, 0.88), rgb(1.0, 0.84, 0.24), rgb(0.95, 0.42, 0.12), rgb(0.18, 0.45, 0.98), rgb(0.65, 0.96, 1.0)] as CFArray,
                           locations: [0, 0.38, 0.54, 0.78, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 222), end: CGPoint(x: 0, y: 66), options: [])
        ctx.restoreGState()

        // Specular bevel rim
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.8)
        ctx.setStrokeColor(rgb(1, 1, 1, 0.78))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }
}

/// Tiny deterministic PRNG for procedural art.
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
