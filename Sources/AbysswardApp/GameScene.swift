import AppKit
import simd
import AbysswardCore

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

extension ColorRGBA {
    var tint: RGBA { color(r, g, b) }
}

/// Colours for each depth band; the school changes hue as the diver descends.
struct DepthPalette {
    var name: String
    var glassfin: RGBA, siphon: RGBA, barbjaw: RGBA, matriarch: RGBA
    var waterTop: RGBA, waterDeep: RGBA, glow: RGBA, rail: RGBA

    static let all: [DepthPalette] = [
        DepthPalette(name: "Twilight Shelf", glassfin: color(0.55, 0.95, 1.0), siphon: color(0.78, 0.6, 1.0),
                     barbjaw: color(1.0, 0.55, 0.45), matriarch: color(1.0, 0.82, 0.4),
                     waterTop: color(0.04, 0.2, 0.32), waterDeep: color(0.0, 0.02, 0.05), glow: color(0.3, 0.9, 1.0),
                     rail: color(0.25, 0.75, 1.0)),
        DepthPalette(name: "Midnight Reef", glassfin: color(0.5, 1.0, 0.8), siphon: color(1.0, 0.5, 0.85),
                     barbjaw: color(1.0, 0.68, 0.3), matriarch: color(0.85, 1.0, 0.45),
                     waterTop: color(0.02, 0.14, 0.24), waterDeep: color(0.0, 0.015, 0.04), glow: color(0.4, 1.0, 0.75),
                     rail: color(0.3, 1.0, 0.7)),
        DepthPalette(name: "Abyssal Plain", glassfin: color(0.7, 0.8, 1.0), siphon: color(1.0, 0.55, 0.6),
                     barbjaw: color(1.0, 0.35, 0.3), matriarch: color(1.0, 0.7, 0.3),
                     waterTop: color(0.02, 0.08, 0.18), waterDeep: color(0.0, 0.01, 0.03), glow: color(0.55, 0.6, 1.0),
                     rail: color(0.5, 0.55, 1.0)),
        DepthPalette(name: "Hadal Trench", glassfin: color(0.9, 0.95, 1.0), siphon: color(0.6, 1.0, 0.6),
                     barbjaw: color(0.95, 0.4, 1.0), matriarch: color(1.0, 0.45, 0.35),
                     waterTop: color(0.03, 0.04, 0.12), waterDeep: color(0.0, 0.0, 0.02), glow: color(1.0, 0.45, 0.6),
                     rail: color(1.0, 0.4, 0.55))
    ]

    static func forStage(_ stage: Int) -> DepthPalette { all[(max(1, stage) - 1) % all.count] }

    func tint(_ rank: CreatureRank) -> RGBA {
        switch rank {
        case .glassfin: return glassfin
        case .siphon: return siphon
        case .barbjaw: return barbjaw
        case .matriarch: return matriarch
        }
    }
}

/// Drives the game engine, effects, audio and HUD, and builds each frame.
final class GameScene {
    enum Overlay { case none, paused }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: DisplayMode = .modern
    private var overlay: Overlay = .none
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    private let viewWorldHeight: Float = 812
    private let cam = SIMD2<Float>(Float(Playfield.width / 2), Float(Playfield.height / 2))
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var lastMouse: CGPoint?
    private var muted = false
    private var bubbleClock = 0.0

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        engine = GameEngine()
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(Playfield.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(Playfield.width) * s, height: CGFloat(Playfield.height) * s)
    }

    /// Engine space is y-down; the renderer is y-up.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> { SIMD2(Float(p.x), Float(Playfield.height - p.y)) }

    private var palette: DepthPalette { DepthPalette.forStage(engine.stage) }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }
    private var depthMetres: Int { 300 + (engine.stage - 1) * 450 }

    // MARK: Commands

    func startGame() {
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        audio.startSong(nil, loop: false)
        menuIndex = 0
    }

    private func returnToTitle() {
        engine.returnToTitle()
        overlay = .none
        effects.reset()
        audio.tractorOn = false
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            menuIndex = 0
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func cycleDisplayMode() {
        displayMode = DisplayMode(rawValue: (displayMode.rawValue + 1) % DisplayMode.allCases.count) ?? .modern
        banner = Banner(title: displayMode.title, subtitle: "Display mode", time: 0, duration: 1.6, tint: color(0.7, 0.9, 1))
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        if overlay == .paused {
            updatePaused()
        } else {
            switch engine.phase {
            case .title: updateTitle(dt)
            case .highScoreEntry: updateEntry()
            case .gameOver:
                stepEngine(dt, PlayerInput())
                gameOverTime += dt
                if gameOverTime > 3.5 { gameOverTime = 0; returnToTitle() }
            default: updatePlaying(dt)
            }
        }

        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        ambientBubbles(dt)
        effects.update(dt: Float(dt))
        input.updateFeedback(thrust: 0, fuelFraction: Float(min(1, Double(engine.lives) / 3)), alarm: false, time: time,
                             active: !isTitle && overlay == .none)
        input.endFrame()
    }

    /// A slow trickle of bubbles from the diver's thrusters and the seabed.
    private func ambientBubbles(_ dt: Double) {
        bubbleClock += dt
        guard bubbleClock > 0.08 else { return }
        bubbleClock = 0
        if !isTitle, case .playing = engine.phase {
            let p = w(Vec2(engine.playerX, Playfield.playerY))
            for s: Float in [-1, 1] where effects.r(0, 1) < 0.6 {
                addBubble(at: p + SIMD2(s * 10, -14), size: effects.r(3, 6))
            }
        }
        if effects.r(0, 1) < 0.5 {
            addBubble(at: SIMD2(effects.r(10, Float(Playfield.width) - 10), 4), size: effects.r(3, 8))
        }
    }

    private func addBubble(at p: SIMD2<Float>, size: Float) {
        let life = effects.r(2.5, 4.5)
        effects.add(Particle(p: p, v: SIMD2(effects.r(-6, 6), effects.r(50, 90)), life: life, maxLife: life, size0: size, size1: size * 1.4,
                             c0: RGBA(0.7, 0.85, 0.95, 0.7), c1: RGBA(0.7, 0.85, 0.95, 0), sprite: Effects.S.dot + 0, rot: 0, spin: 0,
                             drag: 0.2))
    }

    private func hoverMenu() {
        if let m = input.mousePoint, m != lastMouse {
            lastMouse = m
            if let i = menuRects.firstIndex(where: { $0.contains(m) }), i != menuIndex {
                menuIndex = i
                audio.menuMove()
            }
        }
    }

    private func titleItems() -> [String] {
        ["DIVE", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func pauseItems() -> [String] {
        ["RESUME", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "SURFACE (QUIT GAME)"]
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt, PlayerInput())
        hoverMenu()
        let m = input.menu()
        let items = titleItems()
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            if input.lastDevice == .mouse, let mp = input.mousePoint, !menuRects.isEmpty, !menuRects.contains(where: { $0.contains(mp) }) {
                audio.menuSelect()
                startGame()
                return
            }
            audio.menuSelect()
            switch menuIndex {
            case 0: startGame()
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default: host?.quitApp()
            }
        }
    }

    private func updatePaused() {
        audio.tractorOn = false
        hoverMenu()
        let m = input.menu()
        let items = pauseItems()
        if m.pause || m.back { engine.togglePause(); overlay = .none; return }
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            audio.menuSelect()
            switch menuIndex {
            case 0: engine.togglePause(); overlay = .none
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default:
                engine.togglePause()
                returnToTitle()
            }
        }
    }

    private func updateEntry() {
        for ch in input.typedCharacters where ch.isLetter || ch.isNumber {
            engine.highScoreTypeChar(ch)
            audio.menuMove()
        }
        if input.wasPressed(InputManager.K.delete) { engine.highScoreBackspace() }
        let m = input.menu()
        if m.up { engine.highScoreMoveChar(delta: 1); audio.menuMove() }
        if m.down { engine.highScoreMoveChar(delta: -1); audio.menuMove() }
        if m.left { engine.highScorePrevSlot() }
        if m.right { engine.highScoreNextSlot() }
        if input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter) {
            engine.highScoreCommit()
            audio.menuSelect()
            audio.startSong(Song.gameOver, loop: false)
        } else if m.confirm && !input.wasPressed(InputManager.K.space) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        }
    }

    private func updatePlaying(_ dt: Double) {
        if input.menu().pause {
            pauseIfPlaying()
            return
        }
        stepEngine(dt, input.gameplay())
        if engine.isPaused { return }
        audio.tractorOn = engine.hasDivingCreature
    }

    private func stepEngine(_ dt: Double, _ pi: PlayerInput) {
        accumulator += dt
        var steps = 0
        let wasEntry = isEntry
        while accumulator >= fixedStep && steps < 12 {
            if let p = pi.pointer {
                engine.setPlayerX(Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / Double(scale))
            } else if pi.dx != 0 {
                engine.movePlayer(deltaX: pi.dx * (pi.precise ? 140 : 360) * fixedStep)
            }
            engine.update(dt: fixedStep, fireHeld: pi.fire)
            harvestExplosions()
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }
        handleSounds(engine.drainSoundEvents())
        handleHaptics(engine.drainHapticEvents())
        if !wasEntry, isEntry || { if case .gameOver = engine.phase { return true }; return false }() {
            audio.tractorOn = false
            if case .gameOver = engine.phase { audio.startSong(Song.gameOver, loop: false) }
        }
    }

    /// Turn each fresh engine explosion into a full underwater burst.
    private func harvestExplosions() {
        for e in engine.explosions where e.age <= fixedStep + 1e-6 {
            let p = w(e.pos)
            let tint = e.colorPrimary.tint
            if e.isPlayer {
                effects.explosion(at: p, size: 1.3, tint: color(1, 0.85, 0.5), debris: 12, gravity: -60)
                effects.screenFlash = color(0.4, 0.7, 1) * 0.5
                for _ in 0..<26 { addBubble(at: p + SIMD2(effects.r(-20, 20), effects.r(-10, 20)), size: effects.r(4, 10)) }
            } else {
                effects.explosion(at: p, size: 0.6, tint: tint, debris: 5, gravity: -40)
                for _ in 0..<8 { addBubble(at: p + SIMD2(effects.r(-10, 10), effects.r(-6, 6)), size: effects.r(3, 7)) }
            }
        }
    }

    private func handleSounds(_ events: [GameSoundEvent]) {
        for e in events {
            switch e {
            case let .pulseFire(x): audio.pulse(pan: Double(x))
            case let .creatureDestroyed(isMatriarch, x): audio.burst(big: isMatriarch, pan: Double(x))
            case let .matriarchBonus(points, x):
                audio.burst(big: true, pan: Double(x))
                audio.bonus(points: points, pan: Double(x))
                banner = Banner(title: "MATRIARCH  \(points)", subtitle: "The school is stunned", time: 0, duration: 2,
                                tint: palette.matriarch)
            case let .playerDeath(x):
                audio.hullBreach(pan: Double(x))
                effects.shake = 12
            case .stageStart:
                audio.sonar()
                banner = Banner(title: "DEPTH \(depthMetres) M", subtitle: palette.name, time: 0, duration: 2.4, tint: palette.rail)
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "SPARE DIVER", subtitle: "", time: 0, duration: 2, tint: color(1, 0.9, 0.5))
            case let .enemyShot(x): audio.enemyShot(pan: Double(x))
            }
        }
    }

    private func handleHaptics(_ events: [HapticEvent]) {
        for e in events {
            switch e {
            case .shot: input.rumble(intensity: 0.12, sharpness: 0.9)
            case let .kill(heavy): input.rumble(intensity: heavy ? 0.5 : 0.28, sharpness: 0.4, duration: heavy ? 0.1 : 0)
            case .matriarchBonus: input.rumble(intensity: 0.8, sharpness: 0.5, duration: 0.25)
            case .playerDeath: input.rumble(intensity: 1, sharpness: 0.2, duration: 0.7)
            case .extraLife: input.rumble(intensity: 0.5, sharpness: 0.8, duration: 0.15)
            }
        }
    }

    // MARK: Frame building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.5)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.6 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        effects.draw(into: &world)
        for f in engine.floatingScores {
            let p = w(f.pos)
            let a = Float(max(0, 1 - f.age / f.lifetime))
            world.text(f.text, x: p.x, y: p.y + 12, size: 16, style: .display, align: .center, color: palette.matriarch * a)
        }

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawHUD(into: &hud, W: W, H: H)
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            if overlay == .paused { drawMenuPanel(title: "PAUSED", items: pauseItems(), into: &hud, W: W, H: H) }
        }
        if input.lastDevice == .mouse, let m = input.mousePoint, isTitle || overlay == .paused {
            hud.sprite("reticle", x: Float(m.x), y: Float(m.y), w: 20, h: 20, color: glow(color(0.7, 0.95, 1), 0.9))
        }
        frame.world = world.items
        frame.hud = hud.items
        frame.composite.a = SIMD4(Float(displayMode.rawValue), displayMode == .crt ? 0.8 : 0.5, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        let depth = Float(min(1, Double(engine.stage - 1) / 8))
        u.params = SIMD4(Float(time), isTitle ? 0.1 : depth, viewH / max(1, pixelHeight), 3.3)
        u.level = SIMD4(Float(Playfield.width), Float(Playfield.height), 0, 0)
        u.rockA = pal.waterTop
        u.rockB = pal.waterDeep
        u.rockC = pal.glow
        u.edge = pal.rail
        u.skyTop = color(0.6, 0.85, 1.0)
        u.cave = color(0.02, 0.03, 0.05)

        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        if !isTitle, case .playing = engine.phase {
            let p = w(Vec2(engine.playerX, Playfield.playerY))
            lights.append((SIMD4(p.x, p.y + 30, 220, 1.0), color(0.85, 0.95, 1)))
        }
        if let s = engine.playerShot { let p = w(s.pos); lights.append((SIMD4(p.x, p.y, 120, 1.0), pal.glow)) }
        for cr in engine.creatures where cr.rank == .matriarch {
            let p = w(cr.pos)
            lights.append((SIMD4(p.x + 10, p.y + 22, 120, 0.8), pal.matriarch))
        }
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: Field drawing

    private func spriteInfo(_ rank: CreatureRank) -> (String, String, Float) {
        switch rank {
        case .glassfin: return ("glassfin", "glassfinGlow", 34)
        case .siphon: return ("siphon", "siphonGlow", 38)
        case .barbjaw: return ("barbjaw", "barbjawGlow", 38)
        case .matriarch: return ("matriarch", "matriarchGlow", 50)
        }
    }

    private func drawField(into b: inout SpriteBatch) {
        let pal = palette
        let t = Float(time)
        for cr in engine.creatures {
            let p = w(cr.pos)
            let (name, glowName, size) = spriteInfo(cr.rank)
            let frame = abs(Int(cr.animPhase * 1.5)) % 2
            // Creatures face down-screen in the school; when diving they turn to face their direction of travel.
            var rot: Float = 0
            if cr.state != .inFormation {
                let v = SIMD2(Float(cr.vel.x), Float(-cr.vel.y))
                if simd_length(v) > 1 { rot = atan2f(v.y, v.x) + .pi / 2 }
            } else {
                rot = sinf(t * 1.6 + Float(cr.gridCol)) * 0.06
            }
            let tint = pal.tint(cr.rank)
            b.sprite(name + "\(frame)", x: p.x, y: p.y, w: size, h: size, rotation: rot, color: tint)
            b.sprite(glowName, x: p.x, y: p.y, w: size, h: size, rotation: rot, color: glow(tint, 1.6))
        }

        for s in engine.enemyShots {
            let p = w(s.pos)
            let flick = 0.75 + 0.25 * sinf(t * 30 + p.x)
            b.sprite("dot", x: p.x, y: p.y, w: 14, h: 14, color: glow(pal.siphon, 2.0 * flick))
            b.sprite("dot", x: p.x, y: p.y, w: 5, h: 5, color: glow(color(1, 1, 1), 1.8))
        }
        if let s = engine.playerShot {
            let p = w(s.pos)
            b.segment("bolt", from: p - SIMD2(0, 20), to: p + SIMD2(0, 6), thickness: 6, color: glow(pal.glow, 2.8))
            b.sprite("ring", x: p.x, y: p.y - 8, w: 14, h: 10, color: glow(pal.glow, 0.8))
        }

        if !isTitle {
            var showDiver = false
            switch engine.phase {
            case .playing, .stageIntro, .stageClear: showDiver = true
            default: break
            }
            if showDiver {
                let p = w(Vec2(engine.playerX, Playfield.playerY))
                let bob = sinf(t * 2.2) * 1.5
                b.segment("beam", from: p + SIMD2(-6, 16), to: p + SIMD2(-40, 140), thickness: 26, color: glow(color(0.8, 0.95, 1), 0.12))
                b.segment("beam", from: p + SIMD2(6, 16), to: p + SIMD2(40, 140), thickness: 26, color: glow(color(0.8, 0.95, 1), 0.12))
                b.sprite("diver", x: p.x, y: p.y + bob, w: 42, h: 42)
                b.sprite("diverGlow", x: p.x, y: p.y + bob, w: 42, h: 42, color: glow(color(0.85, 0.95, 1), 1.6))
            }
        }
    }

    // MARK: HUD

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let label = color(0.6, 0.72, 0.8)
        let bright = color(0.94, 0.97, 1)

        h.text("SCORE", x: leftX, y: H - 80 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText(String(format: "%07d", engine.score), x: leftX, y: H - 118 * s, size: 32 * s, style: .mono, color: bright, glowStrength: 0.3)
        h.text("HIGH SCORE", x: leftX, y: H - 178 * s, size: 15 * s, style: .body, align: .center, color: pal.rail, tracking: 3 * s)
        h.glowText(String(format: "%07d", engine.highScore), x: leftX, y: H - 214 * s, size: 28 * s, style: .mono, color: bright * 0.85,
                   glowStrength: 0.2)

        h.text("DEPTH", x: rightX, y: H - 80 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText("\(depthMetres) M", x: rightX, y: H - 124 * s, size: 36 * s, style: .display, color: pal.rail, glowStrength: 0.5)
        h.text("DIVE \(engine.stage)  ·  \(pal.name.uppercased())", x: rightX, y: H - 154 * s, size: 12 * s, style: .body, align: .center,
               color: pal.glow, tracking: 2 * s)
        h.text("DIVERS", x: rightX, y: H - 214 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        let n = min(max(0, engine.lives - 1), 6)
        for i in 0..<n {
            h.sprite("diver", x: rightX + (Float(i) - Float(n - 1) / 2) * 36 * s, y: H - 248 * s, w: 32 * s, h: 32 * s)
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: pal.barbjaw, glowStrength: 0.8, tracking: 8 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.48
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s, style: .display, color: bn.tint * a, glowStrength: 0.5, tracking: 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 38 * s, size: 18 * s, style: .body, align: .center, color: color(0.85, 0.92, 1) * a,
                   tracking: 2 * s)
        }
    }

    // MARK: Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.55))
        h.glowText(title, x: W / 2, y: H * 0.62, size: 56 * s, style: .display, color: color(0.85, 0.95, 1), glowStrength: 0.5,
                   tracking: 10 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.5, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: 23 * s, style: .display, tracking: 3 * s)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s), width: CGFloat(tw + 60 * s),
                                    height: CGFloat(38 * s)))
            if sel {
                let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                          thickness: 32 * s, color: glow(color(0.2, 0.6, 1), 0.35 * pulse))
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: 23 * s, style: .display, align: .center, color: color(0.5, 0.85, 1))
            }
            h.text(item, x: W / 2, y: y, size: 23 * s, style: .display, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.58, 0.66, 0.74), tracking: 3 * s)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, 0.3))
        let logoW = min(W * 0.62, 880 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.82
        h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.2, 0.6, 1), 0.18))
        h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        h.text("HOLD THE TRENCH", x: W / 2, y: ly - logoH * 0.62, size: 17 * s, style: .body, align: .center,
               color: color(0.75, 0.9, 1), tracking: 6 * s)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.36, s: s)

        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = DepthPalette.all[0]
        h.text("THE SCHOOL", x: leftX, y: H * 0.72, size: 17 * s, style: .display, align: .center, color: color(1, 0.85, 0.45), tracking: 4 * s)
        h.text("IN SCHOOL  /  DIVING", x: leftX, y: H * 0.72 - 22 * s, size: 12 * s, style: .body, align: .center,
               color: color(0.6, 0.7, 0.8), tracking: 1.5 * s)
        let rows: [(CreatureRank, String)] = [(.glassfin, "Glassfin"), (.siphon, "Siphon jelly"), (.barbjaw, "Barbjaw"), (.matriarch, "Matriarch")]
        for (i, r) in rows.enumerated() {
            let y = H * 0.72 - 70 * s - Float(i) * 58 * s
            let (name, glowName, size) = spriteInfo(r.0)
            h.sprite(name + "0", x: leftX - 100 * s, y: y + 6 * s, w: size * 1.1 * s, h: size * 1.1 * s, color: pal.tint(r.0))
            h.sprite(glowName, x: leftX - 100 * s, y: y + 6 * s, w: size * 1.1 * s, h: size * 1.1 * s, color: glow(pal.tint(r.0), 1.4))
            h.text(r.1, x: leftX - 64 * s, y: y + 10 * s, size: 15 * s, style: .body, color: color(0.88, 0.94, 1))
            h.text("\(r.0.formationPoints) / \(r.0.divingPoints)", x: leftX - 64 * s, y: y - 10 * s, size: 15 * s, style: .mono,
                   color: color(1, 0.85, 0.45))
        }
        h.text("A matriarch dives with barbjaw escorts.", x: leftX, y: H * 0.72 - 316 * s, size: 13 * s, style: .body, align: .center,
               color: color(0.7, 0.8, 0.88))
        h.text("Take the escorts first: up to 1000.", x: leftX, y: H * 0.72 - 336 * s, size: 13 * s, style: .body, align: .center,
               color: color(0.7, 0.8, 0.88))

        if Int(time / 8) % 2 == 1 {
            h.text("DEEPEST DIVES", x: rightX, y: H * 0.72, size: 17 * s, style: .display, align: .center, color: color(1, 0.85, 0.45),
                   tracking: 4 * s)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.72 - 34 * s - Float(i) * 26 * s
                h.text("\(i + 1). \(e.initials)", x: rightX - 100 * s, y: y, size: 16 * s, style: .mono, color: color(0.85, 0.92, 1))
                h.text("\(e.score)", x: rightX + 100 * s, y: y, size: 16 * s, style: .mono, align: .right, color: color(0.85, 0.92, 1))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.72, s: s)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 22 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.5, 0.56, 0.64), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation: heading = "DUALSENSE"; rows = [("Move", "Left stick / D-pad"), ("Fire", "✕  □  R2  R1  L2"), ("Pause", "Options")]
        case .xbox: heading = "XBOX"; rows = [("Move", "Left stick / D-pad"), ("Fire", "A  X  RT  RB  LT"), ("Pause", "Menu")]
        case .gamepad: heading = "CONTROLLER"; rows = [("Move", "Left stick"), ("Fire", "A or right trigger"), ("Pause", "Menu")]
        case .mouse: heading = "MOUSE / TRACKPAD"; rows = [("Move", "The diver follows the pointer"), ("Fire", "Click"), ("Pause", "Esc")]
        case .keyboard: heading = "KEYBOARD"; rows = [("Move", "← →  or  A D  (Shift: fine)"), ("Fire", "Space / Z / Return"), ("Pause", "Esc / P")]
        }
        h.text(heading, x: x, y: y, size: 17 * s, style: .display, align: .center, color: color(0.5, 0.85, 1), tracking: 4 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 46 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s, style: .body, align: .center, color: color(0.6, 0.7, 0.8), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 20 * s, size: 16 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.5))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 50 * s, style: .display, color: color(1, 0.85, 0.45),
                   glowStrength: 0.6, tracking: 8 * s)
        h.text("\(state.score)", x: W / 2, y: H * 0.6, size: 34 * s, style: .mono, align: .center, color: color(1, 1, 1))
        let letters = Array(state.initialsString)
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == state.activeSlot
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(0.3, 0.8, 1), 1.5 * pulse))
            h.glowText(String(letters[i]), x: x, y: H * 0.42, size: 64 * s, style: .display, color: sel ? color(1, 1, 1) : color(0.7, 0.8, 0.9),
                       glowStrength: sel ? 0.5 : 0.1)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to save.", x: W / 2, y: H * 0.3, size: 18 * s, style: .body,
               align: .center, color: color(0.75, 0.85, 0.95))
    }

    // MARK: Screenshot harness hooks

    func debugPump(input pi: PlayerInput, seconds: Double) {
        var t = 0.0
        while t < seconds {
            stepEngine(fixedStep, pi)
            ambientBubbles(fixedStep)
            effects.update(dt: Float(fixedStep))
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
    }

    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds { update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight)); t += 1.0 / 60 }
    }

    func debugPause() { pauseIfPlaying() }
}
