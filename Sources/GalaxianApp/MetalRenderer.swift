import AppKit
import Foundation
import GalaxianCore
import Metal
import MetalKit
import simd

@MainActor
public final class MetalRenderer: NSObject {
    public let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let sceneTexture: MTLTexture
    private let scenePipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState

    private var sceneVertices: [SceneVertex] = []
    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    public var displayMode: DisplayMode = .phosphorHD
    public var isMuted: Bool = false
    public var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public var connectedControllerName: String?

    public init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue

        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: MetalShaderSource.source, options: nil)
        } catch {
            NSLog("Galaxian Metal shader compile error: \(error)")
            return nil
        }

        // Offscreen 1344x1536 (exact 2x Retina of 672x768 7:8 vertical space)
        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: 1344,
            height: 1536,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget, .shaderRead]
        texDesc.storageMode = .private
        guard let offscreenTex = device.makeTexture(descriptor: texDesc) else { return nil }
        self.sceneTexture = offscreenTex

        let sceneDesc = MTLRenderPipelineDescriptor()
        sceneDesc.vertexFunction = library.makeFunction(name: "sceneVertex")
        sceneDesc.fragmentFunction = library.makeFunction(name: "sceneFragment")
        sceneDesc.colorAttachments[0].pixelFormat = .rgba16Float
        sceneDesc.colorAttachments[0].isBlendingEnabled = true
        sceneDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        sceneDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        sceneDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        sceneDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.vertexFunction = library.makeFunction(name: "postVertex")
        postDesc.fragmentFunction = library.makeFunction(name: "postFragment")
        postDesc.colorAttachments[0].pixelFormat = colorPixelFormat

        do {
            self.scenePipeline = try device.makeRenderPipelineState(descriptor: sceneDesc)
            self.postPipeline = try device.makeRenderPipelineState(descriptor: postDesc)
        } catch {
            NSLog("Galaxian pipeline creation error: \(error)")
            return nil
        }

        super.init()
        sceneVertices.reserveCapacity(16_000)
    }

    public static func playfieldRect(in bounds: CGRect) -> CGRect {
        guard bounds.width > 0 && bounds.height > 0 else { return .zero }
        let targetAspect: CGFloat = 7.0 / 8.0
        let viewAspect = bounds.width / bounds.height
        if viewAspect > targetAspect {
            let h = bounds.height
            let w = h * targetAspect
            return CGRect(x: bounds.midX - w * 0.5, y: bounds.minY, width: w, height: h)
        } else {
            let w = bounds.width
            let h = w / targetAspect
            return CGRect(x: bounds.minX, y: bounds.midY - h * 0.5, width: w, height: h)
        }
    }

    public func render(engine: GameEngine, in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let renderPassDesc = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer()
        else { return }

        let now = Float(CFAbsoluteTimeGetCurrent() - startTime)
        buildFrameGeometry(engine: engine, time: now)

        let pass1Desc = MTLRenderPassDescriptor()
        pass1Desc.colorAttachments[0].texture = sceneTexture
        pass1Desc.colorAttachments[0].loadAction = .clear
        pass1Desc.colorAttachments[0].clearColor = MTLClearColor(red: 0.008, green: 0.010, blue: 0.022, alpha: 1.0)
        pass1Desc.colorAttachments[0].storeAction = .store

        if let enc1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1Desc) {
            if !sceneVertices.isEmpty {
                enc1.setRenderPipelineState(scenePipeline)
                let byteLen = sceneVertices.count * MemoryLayout<SceneVertex>.stride
                if let vb = device.makeBuffer(bytes: sceneVertices, length: byteLen, options: .storageModeShared) {
                    enc1.setVertexBuffer(vb, offset: 0, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: sceneVertices.count)
                }
            }
            enc1.endEncoding()
        }

        if let enc2 = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDesc) {
            let drawableSize = view.drawableSize
            let pf = Self.playfieldRect(in: CGRect(origin: .zero, size: drawableSize))
            let destRect = SIMD4<Float>(
                Float(pf.minX / max(1, drawableSize.width)),
                Float(pf.minY / max(1, drawableSize.height)),
                Float(pf.width / max(1, drawableSize.width)),
                Float(pf.height / max(1, drawableSize.height))
            )
            let hitFlash: Float
            if case .playerHit = engine.phase {
                hitFlash = 0.72
            } else {
                hitFlash = 0.0
            }
            var uniforms = PostUniforms(
                destRect: destRect,
                displayMode: Int32(displayMode.rawValue),
                time: now,
                flash: hitFlash
            )
            enc2.setRenderPipelineState(postPipeline)
            enc2.setFragmentTexture(sceneTexture, index: 0)
            enc2.setFragmentBytes(&uniforms, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc2.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc2.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Scene Construction

    private func buildFrameGeometry(engine: GameEngine, time: Float) {
        sceneVertices.removeAll(keepingCapacity: true)

        let shakeMag = Float(engine.screenShake)
        let shakeX = shakeMag > 0.05 ? sinf(time * 95.0) * shakeMag : 0
        let shakeY = shakeMag > 0.05 ? cosf(time * 112.0) * shakeMag * 0.7 : 0
        let shake = SIMD2<Float>(shakeX, shakeY)

        // 1. Twinkling Scrolling Starfield
        for star in engine.stars {
            let blink = 0.45 + 0.55 * sinf(Float(star.blinkPhase))
            if blink > 0.18 {
                let sz = Float(star.size)
                addRect(
                    x: Float(star.x) - sz * 0.5,
                    y: Float(star.y) - sz * 0.5,
                    w: sz,
                    h: sz,
                    color: star.color.withAlpha(blink)
                )
            }
        }

        // 2. Aliens
        for alien in engine.aliens {
            let pos = SIMD2<Float>(Float(alien.pos.x), Float(alien.pos.y)) + shake
            let flap = sinf(Float(alien.animPhase))
            drawAlien(rank: alien.rank, center: pos, angle: Float(alien.angle), flap: flap, scale: 1.0)
        }

        // 3. Player Shot & Enemy Plasma Bolts
        if let shot = engine.playerShot {
            let sx = Float(shot.pos.x) + shake.x
            let sy = Float(shot.pos.y) + shake.y
            addRect(x: sx - 1.8, y: sy - 9, w: 3.6, h: 16, color: ColorRGBA(hex: 0xFFE63B).scaled(1.35))
            addRect(x: sx - 1.0, y: sy - 11, w: 2.0, h: 6, color: ColorRGBA.white.scaled(1.4))
        }

        for es in engine.enemyShots {
            let ex = Float(es.pos.x) + shake.x
            let ey = Float(es.pos.y) + shake.y
            let glow = (Int(time * 18.0) + es.id) % 2 == 0 ? ColorRGBA(hex: 0xFFFFFF).scaled(1.35) : ColorRGBA(hex: 0xFF4747).scaled(1.35)
            addRect(x: ex - 2.0, y: ey - 5.5, w: 4.0, h: 11.0, color: glow)
        }

        // 4. Galaxip Starfighter
        switch engine.phase {
        case .playing, .stageIntro, .stageClear:
            let shipPos = SIMD2<Float>(Float(engine.playerX), Float(Playfield.playerY)) + shake
            drawGalaxip(center: shipPos, scale: 1.0, hasLoadedMissile: engine.playerShot == nil)
        default:
            break
        }

        // 5. Starburst Explosions, Sparks, Floating Scores
        drawExplosions(engine: engine, shake: shake)
        drawSparks(engine: engine, shake: shake)
        drawFloatingScores(engine: engine, shake: shake)

        // 6. Top & Bottom HUD
        drawHUD(engine: engine, time: time)

        // 7. Overlays
        switch engine.phase {
        case .title:
            drawTitleOverlay(engine: engine, time: time)
        case .stageIntro:
            ArcadeFont.emit("PLAYER 1", x: 336, y: 392, pixelSize: 3.4, align: .center, color: ColorRGBA(hex: 0x33D6FF).scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("STAGE \(engine.stage)", x: 336, y: 444, pixelSize: 3.0, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        case .stageClear:
            ArcadeFont.emit("STAGE \(engine.stage) CLEAR", x: 336, y: 392, pixelSize: 3.2, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.25)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        case let .highScoreEntry(state):
            drawHighScoreEntryOverlay(state: state, time: time)
        case .gameOver:
            drawGameOverOverlay(engine: engine, time: time)
        default:
            break
        }

        if engine.isPaused {
            drawPauseOverlay(engine: engine)
        }
    }

    // MARK: - Namco Sprite Geometry

    private func drawAlien(rank: AlienRank, center: SIMD2<Float>, angle: Float, flap: Float, scale: Float) {
        let ca = cosf(angle)
        let sa = sinf(angle)
        func xform(_ lx: Float, _ ly: Float) -> SIMD2<Float> {
            let sx = lx * scale
            let sy = ly * scale
            return center + SIMD2<Float>(sx * ca - sy * sa, sx * sa + sy * ca)
        }
        func emitLocalRect(_ lx: Float, _ ly: Float, _ w: Float, _ h: Float, color: ColorRGBA) {
            let a = xform(lx, ly)
            let b = xform(lx + w, ly)
            let c = xform(lx + w, ly + h)
            let d = xform(lx, ly + h)
            addQuad(a, b, c, d, color: color)
        }
        func emitLocalTri(_ p0: (Float, Float), _ p1: (Float, Float), _ p2: (Float, Float), color: ColorRGBA) {
            addTriangle(xform(p0.0, p0.1), xform(p1.0, p1.1), xform(p2.0, p2.1), color: color)
        }

        let wingLift = flap * 2.8

        switch rank {
        case .flagship:
            let gold = ColorRGBA(hex: 0xFFE63B).scaled(1.25)
            let crimson = ColorRGBA(hex: 0xFF2838).scaled(1.2)
            let blue = ColorRGBA(hex: 0x2478FF).scaled(1.2)
            // Swept golden delta wings
            emitLocalTri((0, -13), (-16, 4 + wingLift * 0.4), (-5, 8), color: gold)
            emitLocalTri((0, -13), (16, 4 + wingLift * 0.4), (5, 8), color: gold)
            // Blue inner body
            emitLocalRect(-6, -8, 12, 16, color: blue)
            // Crimson crest & wingtips
            emitLocalTri((0, -16), (-5, -7), (5, -7), color: crimson)
            emitLocalRect(-15, 2 + wingLift * 0.4, 4, 6, color: crimson)
            emitLocalRect(11, 2 + wingLift * 0.4, 4, 6, color: crimson)
            // Eyes
            emitLocalRect(-4, -3, 2.6, 3.0, color: ColorRGBA.white.scaled(1.3))
            emitLocalRect(1.4, -3, 2.6, 3.0, color: ColorRGBA.white.scaled(1.3))

        case .redEscort:
            let red = ColorRGBA(hex: 0xFF2B44).scaled(1.22)
            let yellow = ColorRGBA(hex: 0xFFE63B).scaled(1.2)
            let cyan = ColorRGBA(hex: 0x38F2FF).scaled(1.2)
            emitLocalTri((0, -12), (-15, 2 + wingLift), (-4, 9), color: red)
            emitLocalTri((0, -12), (15, 2 + wingLift), (4, 9), color: red)
            emitLocalRect(-5.5, -7, 11, 14, color: yellow)
            emitLocalRect(-3.5, -4, 2.5, 3, color: cyan)
            emitLocalRect(1.0, -4, 2.5, 3, color: cyan)

        case .purpleEmissary:
            let purple = ColorRGBA(hex: 0xD93DFF).scaled(1.22)
            let yellow = ColorRGBA(hex: 0xFFE63B).scaled(1.15)
            let cyan = ColorRGBA(hex: 0x38F2FF).scaled(1.2)
            emitLocalTri((-14, -4 - wingLift * 0.5), (-4, -9), (-3, 10), color: purple)
            emitLocalTri((14, -4 - wingLift * 0.5), (4, -9), (3, 10), color: purple)
            emitLocalRect(-5, -8, 10, 15, color: purple)
            emitLocalRect(-3.5, 1, 7, 5, color: yellow)
            emitLocalRect(-3.8, -5, 2.5, 3, color: cyan)
            emitLocalRect(1.3, -5, 2.5, 3, color: cyan)

        case .blueDrone:
            let cyan = ColorRGBA(hex: 0x249BFF).scaled(1.2)
            let brightBlue = ColorRGBA(hex: 0x45EEFF).scaled(1.2)
            let red = ColorRGBA(hex: 0xFF3344).scaled(1.2)
            emitLocalTri((-13, -2 + wingLift), (-3, -8), (-4, 9), color: cyan)
            emitLocalTri((13, -2 + wingLift), (3, -8), (4, 9), color: cyan)
            emitLocalRect(-4.5, -7, 9, 14, color: brightBlue)
            emitLocalRect(-3.5, -9, 7, 3.5, color: red)
            emitLocalRect(-3.5, -4, 2.2, 2.8, color: ColorRGBA(hex: 0xFFE63B))
            emitLocalRect(1.3, -4, 2.2, 2.8, color: ColorRGBA(hex: 0xFFE63B))
        }
    }

    private func drawGalaxip(center: SIMD2<Float>, scale: Float, hasLoadedMissile: Bool) {
        let white = ColorRGBA.white.scaled(1.22)
        let red = ColorRGBA(hex: 0xFF2838).scaled(1.25)
        let blue = ColorRGBA(hex: 0x2978FF).scaled(1.22)
        let gold = ColorRGBA(hex: 0xFFE63B).scaled(1.3)

        // Main fuselage & swept wings
        addTriangle(
            center + SIMD2<Float>(0, -15 * scale),
            center + SIMD2<Float>(-16 * scale, 10 * scale),
            center + SIMD2<Float>(0, 6 * scale),
            color: white
        )
        addTriangle(
            center + SIMD2<Float>(0, -15 * scale),
            center + SIMD2<Float>(0, 6 * scale),
            center + SIMD2<Float>(16 * scale, 10 * scale),
            color: white
        )
        // Blue inner cockpit wing inlays
        addRect(x: center.x - 9 * scale, y: center.y + 1 * scale, w: 5 * scale, h: 7 * scale, color: blue)
        addRect(x: center.x + 4 * scale, y: center.y + 1 * scale, w: 5 * scale, h: 7 * scale, color: blue)
        // Red wing cannon tips & central thruster trim
        addRect(x: center.x - 16 * scale, y: center.y + 4 * scale, w: 3.5 * scale, h: 7 * scale, color: red)
        addRect(x: center.x + 12.5 * scale, y: center.y + 4 * scale, w: 3.5 * scale, h: 7 * scale, color: red)
        addRect(x: center.x - 3 * scale, y: center.y - 4 * scale, w: 6 * scale, h: 9 * scale, color: red)

        // Loaded missile on the nose when ready to fire
        if hasLoadedMissile {
            addRect(x: center.x - 1.5 * scale, y: center.y - 19 * scale, w: 3.0 * scale, h: 7 * scale, color: gold)
        }
    }

    private func drawExplosions(engine: GameEngine, shake: SIMD2<Float>) {
        for exp in engine.explosions {
            let t = Float(exp.age / exp.duration)
            let radius = Float(exp.maxRadius) * (0.25 + 0.85 * t)
            let alpha = max(0.0, 1.0 - t)
            let c = SIMD2<Float>(Float(exp.pos.x), Float(exp.pos.y)) + shake
            let rayCount = exp.isPlayer ? 14 : 10
            for i in 0..<rayCount {
                let a = (Float(i) / Float(rayCount)) * 2.0 * .pi + t * 2.2
                let inner = c + SIMD2<Float>(cosf(a), sinf(a)) * (radius * 0.25)
                let outer = c + SIMD2<Float>(cosf(a), sinf(a)) * radius
                let col = (i % 2 == 0) ? exp.colorPrimary : exp.colorSecondary
                addLine(a: inner, b: outer, thickness: exp.isPlayer ? 3.2 : 2.4, color: col.scaled(1.3, alpha: alpha))
            }
        }
    }

    private func drawSparks(engine: GameEngine, shake: SIMD2<Float>) {
        for sp in engine.sparks {
            let alpha = Float(max(0.0, 1.0 - sp.age / sp.lifetime))
            let sz = Float(sp.size)
            addRect(
                x: Float(sp.pos.x) + shake.x - sz * 0.5,
                y: Float(sp.pos.y) + shake.y - sz * 0.5,
                w: sz,
                h: sz,
                color: sp.color.scaled(1.25, alpha: alpha)
            )
        }
    }

    private func drawFloatingScores(engine: GameEngine, shake: SIMD2<Float>) {
        for fs in engine.floatingScores {
            let alpha = Float(max(0.0, 1.0 - fs.age / fs.lifetime))
            ArcadeFont.emit(
                fs.text,
                x: Float(fs.pos.x) + shake.x,
                y: Float(fs.pos.y) + shake.y,
                pixelSize: 2.3,
                align: .center,
                color: fs.color.scaled(1.25, alpha: alpha)
            ) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawHUD(engine: GameEngine, time: Float) {
        let red = ColorRGBA(hex: 0xFF3344).scaled(1.15)
        let cyan = ColorRGBA(hex: 0x33EEFF).scaled(1.15)
        let white = ColorRGBA.white.scaled(1.15)

        // Top HUD
        ArcadeFont.emit("1UP", x: 30, y: 12, pixelSize: 2.2, align: .left, color: red) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("\(engine.score)", x: 30, y: 34, pixelSize: 2.5, align: .left, color: white) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORE", x: 336, y: 12, pixelSize: 2.2, align: .center, color: red) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("\(engine.highScore)", x: 336, y: 34, pixelSize: 2.5, align: .center, color: cyan) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("STAGE", x: 642, y: 12, pixelSize: 2.2, align: .right, color: red) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("\(engine.stage)", x: 642, y: 34, pixelSize: 2.5, align: .right, color: white) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Bottom Reserve Galaxips (left)
        let reserve = max(0, engine.lives - 1)
        for i in 0..<min(5, reserve) {
            drawGalaxip(center: SIMD2<Float>(34 + Float(i) * 28, 722), scale: 0.65, hasLoadedMissile: false)
        }

        // Bottom Namco Stage Flags (right): 10-pennants + 1-flags
        let tens = engine.stage / 10
        let ones = engine.stage % 10
        var flagX: Float = 642
        for _ in 0..<min(8, ones) {
            flagX -= 14
            drawStageFlag(x: flagX, y: 714, isTenFlag: false)
        }
        for _ in 0..<min(5, tens) {
            flagX -= 22
            drawStageFlag(x: flagX, y: 710, isTenFlag: true)
        }

        if engine.extraLifeFlashTimer > 0 && Int(time * 8.0) % 2 == 0 {
            ArcadeFont.emit("BONUS GALAXIP!", x: 336, y: 74, pixelSize: 2.6, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.3)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        // Bottom Status Strip
        let padLabel = connectedControllerName.map { "PAD: \($0.uppercased())" } ?? "KB + MOUSE"
        ArcadeFont.emit(padLabel, x: 16, y: 750, pixelSize: 1.5, align: .left, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        let rightBadge = (isMuted ? "MUTED | " : "") + displayMode.title.uppercased()
        ArcadeFont.emit(rightBadge, x: 656, y: 750, pixelSize: 1.5, align: .right, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawStageFlag(x: Float, y: Float, isTenFlag: Bool) {
        let poleColor = ColorRGBA.white.scaled(1.1)
        let red = ColorRGBA(hex: 0xFF2838).scaled(1.2)
        let yellow = ColorRGBA(hex: 0xFFE63B).scaled(1.2)
        if isTenFlag {
            addRect(x: x, y: y, w: 2.2, h: 22, color: poleColor)
            addTriangle(SIMD2<Float>(x + 2, y), SIMD2<Float>(x + 17, y + 6), SIMD2<Float>(x + 2, y + 12), color: red)
            addRect(x: x + 3, y: y + 4, w: 6, h: 4, color: yellow)
        } else {
            addRect(x: x, y: y, w: 2.0, h: 18, color: poleColor)
            addTriangle(SIMD2<Float>(x + 2, y), SIMD2<Float>(x + 11, y + 4), SIMD2<Float>(x + 2, y + 8), color: yellow)
            addRect(x: x + 2, y: y + 2, w: 4, h: 3, color: red)
        }
    }

    private func drawTitleOverlay(engine: GameEngine, time: Float) {
        addRect(x: 56, y: 92, w: 560, h: 552, color: ColorRGBA(r: 0.01, g: 0.015, b: 0.04, a: 0.80))
        drawBoxBorder(x: 56, y: 92, w: 560, h: 552, thickness: 2.0, color: ColorRGBA(hex: 0x33D6FF).withAlpha(0.75))

        ArcadeFont.emit("GALAXIAN", x: 336, y: 118, pixelSize: 6.8, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.25)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("WE ARE THE GALAXIANS", x: 336, y: 180, pixelSize: 2.0, align: .center, color: ColorRGBA(hex: 0xFF3B4D).scaled(1.15)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Score Advance Table with live sprites
        ArcadeFont.emit("SCORE ADVANCE TABLE", x: 336, y: 212, pixelSize: 1.9, align: .center, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        let legendRows: [(AlienRank, String)] = [
            (.flagship, "CONVOY  60   DIVING 150-800"),
            (.redEscort, "CONVOY  50   DIVING 100"),
            (.purpleEmissary, "CONVOY  40   DIVING  80"),
            (.blueDrone, "CONVOY  30   DIVING  60")
        ]
        for (idx, row) in legendRows.enumerated() {
            let ry = 248 + Float(idx) * 28
            drawAlien(rank: row.0, center: SIMD2<Float>(144, ry + 5), angle: 0, flap: sinf(time * 5.0 + Float(idx)), scale: 0.72)
            ArcadeFont.emit(row.1, x: 184, y: ry, pixelSize: 1.65, align: .left, color: ColorRGBA(hex: 0xE2ECFF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("HIGH SCORES", x: 336, y: 368, pixelSize: 2.2, align: .center, color: ColorRGBA(hex: 0xFFE63B)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        for (idx, entry) in engine.highScoreStore.entries.prefix(6).enumerated() {
            let rowY = 398 + Float(idx) * 24
            let col = idx == 0 ? ColorRGBA(hex: 0xFFE63B).scaled(1.15) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 158, y: rowY, pixelSize: 1.9, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 212, y: rowY, pixelSize: 1.9, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 446, y: rowY, pixelSize: 1.9, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("S\(entry.stage)", x: 514, y: rowY, pixelSize: 1.7, align: .right, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let prompt: String
            switch activeGlyphStyle {
            case .playStation: prompt = "PRESS CROSS (X) TO START"
            case .xbox:        prompt = "PRESS A TO START"
            case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO START"
            }
            ArcadeFont.emit(prompt, x: 336, y: 562, pixelSize: 2.3, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("BONUS GALAXIP AT 7000 PTS", x: 336, y: 596, pixelSize: 1.6, align: .center, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("P PAUSE   G DISPLAY MODE   M MUTE   F FULLSCREEN", x: 336, y: 618, pixelSize: 1.4, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawHighScoreEntryOverlay(state: HighScoreEntryState, time: Float) {
        addRect(x: 76, y: 185, w: 520, h: 330, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.90))
        drawBoxBorder(x: 76, y: 185, w: 520, h: 330, thickness: 2.2, color: ColorRGBA(hex: 0xFFE63B))

        ArcadeFont.emit("NEW HIGH SCORE!", x: 336, y: 215, pixelSize: 3.3, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("SCORE \(state.score)   STAGE \(state.stage)", x: 336, y: 262, pixelSize: 2.1, align: .center, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("ENTER YOUR INITIALS", x: 336, y: 304, pixelSize: 2.0, align: .center, color: ColorRGBA.white) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let blink = Int(time * 5.0) % 2 == 0
        for slot in 0..<3 {
            let cx = 256 + Float(slot) * 80
            let ch = String(HighScoreEntryState.alphabet[state.letters[slot]])
            let isActive = slot == state.activeSlot
            let col = isActive ? ColorRGBA(hex: 0xFFE63B).scaled(1.3) : ColorRGBA.white
            if isActive {
                drawBoxBorder(x: cx - 28, y: 344, w: 56, h: 60, thickness: 2.2, color: blink ? ColorRGBA(hex: 0x33D6FF) : ColorRGBA(hex: 0xFFE63B))
            }
            ArcadeFont.emit(ch, x: cx, y: 356, pixelSize: 5.0, align: .center, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        let hint: String
        switch activeGlyphStyle {
        case .playStation:   hint = "D-PAD LETTER/SLOT   CROSS NEXT   CIRCLE BACK"
        case .xbox:          hint = "D-PAD LETTER/SLOT   A NEXT   B BACK"
        case .keyboardMouse: hint = "TYPE INITIALS OR ARROWS + RETURN TO SAVE"
        }
        ArcadeFont.emit(hint, x: 336, y: 462, pixelSize: 1.4, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawGameOverOverlay(engine: GameEngine, time: Float) {
        addRect(x: 66, y: 120, w: 540, h: 460, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.88))
        drawBoxBorder(x: 66, y: 120, w: 540, h: 460, thickness: 2.2, color: ColorRGBA(hex: 0xFF3344))

        ArcadeFont.emit("GAME OVER", x: 336, y: 150, pixelSize: 4.6, align: .center, color: ColorRGBA(hex: 0xFF3344).scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("FINAL SCORE \(engine.score)   STAGE \(engine.stage)", x: 336, y: 206, pixelSize: 2.0, align: .center, color: ColorRGBA(hex: 0xFFE63B)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORES", x: 336, y: 248, pixelSize: 2.1, align: .center, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 280 + Float(idx) * 25
            let col = entry.score == engine.score ? ColorRGBA(hex: 0xFFE63B).scaled(1.2) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 156, y: rowY, pixelSize: 1.85, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 208, y: rowY, pixelSize: 1.85, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 444, y: rowY, pixelSize: 1.85, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("S\(entry.stage)", x: 516, y: rowY, pixelSize: 1.75, align: .right, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let prompt: String
            switch activeGlyphStyle {
            case .playStation:   prompt = "PRESS CROSS (X) TO PLAY AGAIN"
            case .xbox:          prompt = "PRESS A TO PLAY AGAIN"
            case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO PLAY AGAIN"
            }
            ArcadeFont.emit(prompt, x: 336, y: 522, pixelSize: 2.2, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawPauseOverlay(engine: GameEngine) {
        addRect(x: 0, y: 0, w: Float(Playfield.width), h: Float(Playfield.height), color: ColorRGBA(r: 0, g: 0, b: 0, a: 0.56))
        addRect(x: 66, y: 195, w: 540, h: 350, color: ColorRGBA(r: 0.02, g: 0.03, b: 0.08, a: 0.94))
        drawBoxBorder(x: 66, y: 195, w: 540, h: 350, thickness: 2.2, color: ColorRGBA(hex: 0x33D6FF))

        ArcadeFont.emit("PAUSED", x: 336, y: 224, pixelSize: 4.4, align: .center, color: ColorRGBA(hex: 0xFFE63B).scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let lines: [String]
        switch activeGlyphStyle {
        case .playStation:
            lines = [
                "STICKS / D-PAD : MOVE GALAXIP",
                "CROSS / R2 / R1 / SQUARE : FIRE",
                "OPTIONS : RESUME",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "M : MUTE   F : FULLSCREEN"
            ]
        case .xbox:
            lines = [
                "STICKS / D-PAD : MOVE GALAXIP",
                "A / RT / RB / X : FIRE",
                "MENU : RESUME",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "M : MUTE   F : FULLSCREEN"
            ]
        case .keyboardMouse:
            lines = [
                "MOUSE / LEFT-RIGHT / A-D : MOVE",
                "CLICK / SPACE / Z / UP : FIRE",
                "SHIFT : PRECISION MOVE",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "P / ESC : RESUME   M : MUTE"
            ]
        }

        for (idx, line) in lines.enumerated() {
            ArcadeFont.emit(line, x: 336, y: 294 + Float(idx) * 34, pixelSize: 1.75, align: .center, color: ColorRGBA(hex: 0xD8E4FF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("STAGE \(engine.stage)   SCORE \(engine.score)", x: 336, y: 496, pixelSize: 2.0, align: .center, color: ColorRGBA(hex: 0x33D6FF)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    // MARK: - Low-Level Geometry

    private func addRect(x: Float, y: Float, w: Float, h: Float, color: ColorRGBA) {
        let c = SIMD4<Float>(color.r, color.g, color.b, color.a)
        let p0 = SIMD2<Float>(x, y)
        let p1 = SIMD2<Float>(x + w, y)
        let p2 = SIMD2<Float>(x + w, y + h)
        let p3 = SIMD2<Float>(x, y + h)
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p1, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p3, color: c))
    }

    private func addQuad(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: d, color: col))
    }

    private func addTriangle(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
    }

    private func addLine(a: SIMD2<Float>, b: SIMD2<Float>, thickness: Float, color: ColorRGBA) {
        let delta = b - a
        let len = simd_length(delta)
        guard len > 0.001 else { return }
        let dir = delta / len
        let normal = SIMD2<Float>(-dir.y, dir.x) * (thickness * 0.5)
        addQuad(a + normal, b + normal, b - normal, a - normal, color: color)
    }

    private func drawBoxBorder(x: Float, y: Float, w: Float, h: Float, thickness: Float, color: ColorRGBA) {
        addLine(a: SIMD2<Float>(x, y), b: SIMD2<Float>(x + w, y), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y), b: SIMD2<Float>(x + w, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y + h), b: SIMD2<Float>(x, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x, y + h), b: SIMD2<Float>(x, y), thickness: thickness, color: color)
    }
}
