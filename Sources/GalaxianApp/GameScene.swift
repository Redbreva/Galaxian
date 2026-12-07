import AppKit
import simd
import GalaxianCore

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

/// Colour theme for each cosmic sector across waves.
struct SectorPalette {
    var name: String
    var drone: RGBA, raider: RGBA, escort: RGBA, flagship: RGBA
    var nebulaTop: RGBA, nebulaVoid: RGBA, glow: RGBA, rail: RGBA

    static let all: [SectorPalette] = [
        SectorPalette(name: "Orion Sector", drone: color(0.28, 0.84, 1.0), raider: color(0.92, 0.42, 1.0),
                      escort: color(1.0, 0.34, 0.32), flagship: color(1.0, 0.86, 0.24),
                      nebulaTop: color(0.05, 0.08, 0.22), nebulaVoid: color(0.008, 0.012, 0.032),
                      glow: color(0.32, 0.88, 1.0), rail: color(0.26, 0.72, 1.0)),
        SectorPalette(name: "Vega Nebula", drone: color(0.35, 0.92, 1.0), raider: color(1.0, 0.48, 0.88),
                      escort: color(1.0, 0.44, 0.28), flagship: color(1.0, 0.90, 0.32),
                      nebulaTop: color(0.08, 0.05, 0.20), nebulaVoid: color(0.010, 0.008, 0.028),
                      glow: color(0.55, 0.65, 1.0), rail: color(0.58, 0.52, 1.0)),
        SectorPalette(name: "Cygnus Drift", drone: color(0.36, 0.88, 1.0), raider: color(0.84, 0.50, 1.0),
                      escort: color(1.0, 0.30, 0.36), flagship: color(1.0, 0.82, 0.26),
                      nebulaTop: color(0.04, 0.11, 0.20), nebulaVoid: color(0.006, 0.012, 0.026),
                      glow: color(0.35, 0.96, 0.82), rail: color(0.28, 0.88, 0.76)),
        SectorPalette(name: "Andromeda Rift", drone: color(0.42, 0.86, 1.0), raider: color(0.96, 0.38, 0.96),
                      escort: color(1.0, 0.36, 0.30), flagship: color(1.0, 0.78, 0.22),
                      nebulaTop: color(0.12, 0.04, 0.16), nebulaVoid: color(0.012, 0.006, 0.024),
                      glow: color(1.0, 0.46, 0.58), rail: color(0.96, 0.42, 0.56))
    ]

    static func forStage(_ stage: Int) -> SectorPalette { all[(max(1, stage) - 1) % all.count] }

    func tint(_ rank: CreatureRank) -> RGBA {
        switch rank {
        case .glassfin: return drone
        case .siphon: return raider
        case .barbjaw: return escort
        case .matriarch: return flagship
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

    private var palette: SectorPalette { SectorPalette.forStage(engine.stage) }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }
    private var isRetro: Bool { displayMode != .modern }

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
        effects.update(dt: Float(dt))
        input.updateFeedback(thrust: 0, fuelFraction: Float(min(1, Double(engine.lives) / 3)), alarm: false, time: time,
                             active: !isTitle && overlay == .none)
        input.endFrame()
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
        ["PLAY", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func pauseItems() -> [String] {
        ["RESUME", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT GAME"]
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

    /// Turn each fresh engine explosion into a cosmic plasma/debris burst (in Modern HD) or clean flash.
    private func harvestExplosions() {
        guard !isRetro else { return }
        for e in engine.explosions where e.age <= fixedStep + 1e-6 {
            let p = w(e.pos)
            let tint = e.colorPrimary.tint
            if e.isPlayer {
                effects.explosion(at: p, size: 1.3, tint: color(1, 0.82, 0.42), debris: 14, gravity: 0)
                effects.screenFlash = color(0.45, 0.8, 1.0) * 0.45
            } else {
                effects.explosion(at: p, size: 0.65, tint: tint, debris: 6, gravity: 0)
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
                banner = Banner(title: "FLAGSHIP  \(points)", subtitle: "Fleet fire halted!", time: 0, duration: 2,
                                tint: palette.flagship)
            case let .playerDeath(x):
                audio.hullBreach(pan: Double(x))
                effects.shake = 12
            case .stageStart:
                audio.waveStart()
                banner = Banner(title: "WAVE \(engine.stage)", subtitle: palette.name, time: 0, duration: 2.2, tint: palette.rail)
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "EXTRA SHIP", subtitle: "", time: 0, duration: 2, tint: color(1, 0.9, 0.5))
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

    // MARK: Frame Building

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
        if !isRetro {
            effects.draw(into: &world)
        }
        for f in engine.floatingScores {
            let p = w(f.pos)
            let a = Float(max(0, 1 - f.age / f.lifetime))
            world.text(f.text, x: p.x, y: p.y + 12, size: 16, style: .display, align: .center, color: palette.flagship * a)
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
        let bloomAmt: Float = displayMode == .micro ? 0.0 : (displayMode == .crt ? 0.36 : 0.48)
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = displayMode == .micro ? .zero : effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        let sectorBlend = Float(min(1, Double(engine.stage - 1) / 8))
        u.params = SIMD4(Float(time), isTitle ? 0.2 : sectorBlend, viewH / max(1, pixelHeight), Float(engine.stage))
        u.level = SIMD4(Float(Playfield.width), Float(Playfield.height), Float(displayMode.rawValue), 0)
        u.rockA = pal.nebulaTop
        u.rockB = pal.nebulaVoid
        u.rockC = pal.glow
        u.edge = pal.rail
        u.skyTop = color(0.42, 0.72, 1.0)
        u.cave = color(0.015, 0.020, 0.036)

        if !isRetro {
            var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
            if !isTitle, case .playing = engine.phase {
                let p = w(Vec2(engine.playerX, Playfield.playerY))
                lights.append((SIMD4(p.x, p.y - 12, 170, 0.9), color(0.38, 0.85, 1.0)))
            }
            if let s = engine.playerShot {
                let p = w(s.pos)
                lights.append((SIMD4(p.x, p.y, 110, 0.95), pal.glow))
            }
            for cr in engine.creatures where cr.rank == .matriarch {
                let p = w(cr.pos)
                lights.append((SIMD4(p.x, p.y, 110, 0.65), pal.flagship))
            }
            for l in effects.lights {
                let k = l.life / l.maxLife
                lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
            }
            for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        }
        return u
    }

    // MARK: Field Drawing

    private func spriteInfo(_ rank: CreatureRank, retro: Bool) -> (String, String, Float) {
        let pfx = retro ? "bbc_" : ""
        switch rank {
        case .glassfin:  return (pfx + "drone", "droneGlow", 34)
        case .siphon:    return (pfx + "raider", "raiderGlow", 38)
        case .barbjaw:   return (pfx + "escort", "escortGlow", 38)
        case .matriarch: return (pfx + "flagship", "flagshipGlow", 48)
        }
    }

    private func drawField(into b: inout SpriteBatch) {
        let pal = palette
        let t = Float(time)
        let retro = isRetro

        // Classic twinkling multi-colour scrolling space starfield
        for st in engine.stars {
            let twinkle = 0.5 + 0.5 * sin(st.blinkPhase)
            guard twinkle > 0.22 else { continue }
            let p = w(Vec2(st.x, st.y))
            let c = st.color.tint * Float(retro ? (twinkle > 0.45 ? 1.0 : 0.45) : (0.35 + 0.65 * twinkle))
            if retro {
                let sz = Float(max(2.2, st.size))
                b.sprite("white", x: p.x, y: p.y, w: sz, h: sz, color: c)
            } else {
                let sz = Float(st.size * 2.2)
                b.sprite("dot", x: p.x, y: p.y, w: sz, h: sz, color: glow(c, 1.4))
            }
        }

        // Alien Formation & Diving Attackers
        for cr in engine.creatures {
            let p = w(cr.pos)
            let (name, glowName, size) = spriteInfo(cr.rank, retro: retro)
            let frame = abs(Int(cr.animPhase * 1.5)) % 2
            var rot: Float = 0
            if cr.state != .inFormation {
                let v = SIMD2(Float(cr.vel.x), Float(-cr.vel.y))
                if simd_length(v) > 1 { rot = atan2f(v.y, v.x) + .pi / 2 }
            }
            if retro {
                b.sprite(name + "\(frame)", x: p.x, y: p.y, w: size, h: size, rotation: rot)
            } else {
                b.sprite(name + "\(frame)", x: p.x, y: p.y, w: size, h: size, rotation: rot)
                b.sprite(glowName, x: p.x, y: p.y, w: size, h: size, rotation: rot, color: glow(color(1, 1, 1), 1.35))
            }
        }

        // Enemy Laser / Plasma Shots
        for s in engine.enemyShots {
            let p = w(s.pos)
            if retro {
                let f = Int(t * 14) % 2
                b.sprite("bbc_enemyShot\(f)", x: p.x, y: p.y, w: 12, h: 24)
            } else {
                let flick = 0.78 + 0.22 * sinf(t * 30 + p.x)
                b.sprite("dot", x: p.x, y: p.y, w: 15, h: 15, color: glow(pal.raider, 2.0 * flick))
                b.sprite("dot", x: p.x, y: p.y, w: 6, h: 6, color: glow(color(1, 0.95, 0.6), 2.0))
            }
        }

        // Player Galaxip Laser Shot
        if let s = engine.playerShot {
            let p = w(s.pos)
            if retro {
                b.sprite("bbc_playerShot", x: p.x, y: p.y - 6, w: 12, h: 24)
            } else {
                b.segment("bolt", from: p - SIMD2(0, 20), to: p + SIMD2(0, 8), thickness: 6, color: glow(color(0.45, 0.96, 1.0), 2.8))
                b.sprite("ring", x: p.x, y: p.y - 8, w: 14, h: 10, color: glow(color(1.0, 0.88, 0.35), 0.9))
            }
        }

        // Crisp 8-Bit Arcade Explosions in BBC Micro / Arcade CRT modes
        if retro {
            for e in engine.explosions {
                let p = w(e.pos)
                let k = e.age / max(0.01, e.duration)
                let f = min(2, Int(k * 3.0))
                let sz = Float(e.isPlayer ? 56 : 38)
                b.sprite("bbc_explosion\(f)", x: p.x, y: p.y, w: sz, h: sz)
            }
        }

        // Player Galaxip Starfighter
        if !isTitle {
            var showShip = false
            switch engine.phase {
            case .playing, .stageIntro, .stageClear: showShip = true
            default: break
            }
            if showShip {
                let p = w(Vec2(engine.playerX, Playfield.playerY))
                let armed = engine.playerShot == nil
                let shipSprite = (retro ? "bbc_" : "") + (armed ? "ship" : "shipEmpty")
                if !retro {
                    let thrustFlicker = 0.85 + 0.15 * sinf(t * 42)
                    b.sprite("dot", x: p.x - 9, y: p.y - 20, w: 14, h: 20, color: glow(color(0.28, 0.88, 1.0), 1.4 * thrustFlicker))
                    b.sprite("dot", x: p.x + 9, y: p.y - 20, w: 14, h: 20, color: glow(color(0.28, 0.88, 1.0), 1.4 * thrustFlicker))
                    b.sprite(shipSprite, x: p.x, y: p.y, w: 42, h: 42)
                    b.sprite("shipGlow", x: p.x, y: p.y, w: 42, h: 42, color: glow(color(0.85, 0.96, 1.0), 1.4))
                } else {
                    let blinkOff = engine.respawnInvulnerabilityTimer > 0 && Int(t * 16) % 3 == 0
                    if !blinkOff {
                        b.sprite(shipSprite, x: p.x, y: p.y, w: 42, h: 42)
                    }
                }
                if engine.respawnInvulnerabilityTimer > 0 {
                    let pulse = 0.65 + 0.35 * sinf(t * 20)
                    let shieldSprite = retro ? "bbc_shield" : "shield"
                    b.sprite(shieldSprite, x: p.x, y: p.y, w: 54, h: 54, color: color(0.35, 0.96, 1.0, pulse))
                }
            }
        }
    }

    // MARK: HUD

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let sideW = Float(a.minX)
        let sideS = max(0.55, min(s, sideW / 192.0))
        let leftX = sideW / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let label = color(0.65, 0.74, 0.84)
        let bright = color(0.95, 0.98, 1.0)

        h.text("SCORE", x: leftX, y: H - 80 * s, size: 15 * sideS, style: .body, align: .center, color: label, tracking: 3 * sideS)
        h.glowText(String(format: "%07d", engine.score), x: leftX, y: H - 118 * s, size: 30 * sideS, style: .mono, color: bright, glowStrength: 0.3)
        h.text("HIGH SCORE", x: leftX, y: H - 178 * s, size: 15 * sideS, style: .body, align: .center, color: pal.rail, tracking: 3 * sideS)
        h.glowText(String(format: "%07d", engine.highScore), x: leftX, y: H - 214 * s, size: 26 * sideS, style: .mono, color: bright * 0.88,
                   glowStrength: 0.2)

        h.text("WAVE", x: rightX, y: H - 80 * s, size: 15 * sideS, style: .body, align: .center, color: label, tracking: 3 * sideS)
        h.glowText("\(engine.stage)", x: rightX, y: H - 124 * s, size: 38 * sideS, style: .display, color: pal.rail, glowStrength: 0.5)
        h.text(pal.name.uppercased(), x: rightX, y: H - 154 * s, size: 12 * sideS, style: .body, align: .center,
               color: pal.glow, tracking: 2 * sideS)
        h.text("SHIPS", x: rightX, y: H - 214 * s, size: 15 * sideS, style: .body, align: .center, color: label, tracking: 3 * sideS)
        let n = min(max(0, engine.lives - 1), 6)
        let lifeSprite = isRetro ? "bbc_ship" : "ship"
        let shipStep = min(36 * sideS, max(18, (sideW - 20) / max(1, Float(n))))
        let shipSz = min(32 * sideS, shipStep * 0.9)
        for i in 0..<n {
            h.sprite(lifeSprite, x: rightX + (Float(i) - Float(n - 1) / 2) * shipStep, y: H - 248 * s, w: shipSz, h: shipSz)
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: pal.escort, glowStrength: 0.8, tracking: 8 * s)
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
                          thickness: 32 * s, color: glow(color(0.25, 0.68, 1.0), 0.35 * pulse))
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: 23 * s, style: .display, align: .center, color: color(0.5, 0.88, 1))
            }
            h.text(item, x: W / 2, y: y, size: 23 * s, style: .display, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.60, 0.68, 0.78), tracking: 3 * s)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let sideW = Float(a.minX)
        let sideS = max(0.55, min(s, sideW / 192.0))
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, 0.32))
        let logoW = min(Float(a.width) * 0.86, 760 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.50
        h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.3, h: logoH * 1.5, color: glow(color(0.25, 0.6, 1), 0.2))
        h.sprite(isRetro ? "bbc_logo" : "logo", x: W / 2, y: ly, w: logoW, h: logoH)
        h.text("DEFEND THE GALAXY", x: W / 2, y: ly - logoH * 0.58, size: 17 * s, style: .body, align: .center,
               color: color(1.0, 0.88, 0.42), tracking: 6 * s)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.30, s: s)

        let leftX = sideW / 2, rightX = (Float(a.maxX) + W) / 2
        h.text("ALIEN SWARM", x: leftX, y: H * 0.72, size: 16.5 * sideS, style: .display, align: .center, color: color(1, 0.85, 0.45), tracking: 3.5 * sideS)
        h.text("FORMATION  /  DIVING", x: leftX, y: H * 0.72 - 22 * s, size: 12 * sideS, style: .body, align: .center,
               color: color(0.62, 0.72, 0.82), tracking: 1.5 * sideS)
        let rows: [(CreatureRank, String)] = [(.glassfin, "Blue Drone"), (.siphon, "Purple Raider"), (.barbjaw, "Red Escort"), (.matriarch, "Flagship")]
        for (i, r) in rows.enumerated() {
            let y = H * 0.72 - 70 * s - Float(i) * 58 * s
            let (name, glowName, size) = spriteInfo(r.0, retro: isRetro)
            h.sprite(name + "0", x: leftX - 96 * sideS, y: y + 6 * s, w: size * 1.05 * sideS, h: size * 1.05 * sideS)
            if !isRetro {
                h.sprite(glowName, x: leftX - 96 * sideS, y: y + 6 * s, w: size * 1.05 * sideS, h: size * 1.05 * sideS,
                         color: glow(color(1, 1, 1), 1.3))
            }
            h.text(r.1, x: leftX - 60 * sideS, y: y + 10 * s, size: 14.5 * sideS, style: .body, color: color(0.90, 0.95, 1))
            h.text("\(r.0.formationPoints) / \(r.0.divingPoints)", x: leftX - 60 * sideS, y: y - 10 * s, size: 14.5 * sideS, style: .mono,
                   color: color(1, 0.85, 0.45))
        }
        h.text("Flagships dive with red escorts.", x: leftX, y: H * 0.72 - 316 * s, size: 12.5 * sideS, style: .body, align: .center,
               color: color(0.72, 0.82, 0.90))
        h.text("Destroy escorts first: up to 1000.", x: leftX, y: H * 0.72 - 336 * s, size: 12.5 * sideS, style: .body, align: .center,
               color: color(0.72, 0.82, 0.90))

        if Int(time / 8) % 2 == 1 {
            h.text("HIGH SCORES", x: rightX, y: H * 0.72, size: 16.5 * sideS, style: .display, align: .center, color: color(1, 0.85, 0.45),
                   tracking: 3.5 * sideS)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.72 - 34 * s - Float(i) * 26 * s
                h.text("\(i + 1). \(e.initials)", x: rightX - 96 * sideS, y: y, size: 15.5 * sideS, style: .mono, color: color(0.88, 0.94, 1))
                h.text("\(e.score)", x: rightX + 96 * sideS, y: y, size: 15.5 * sideS, style: .mono, align: .right, color: color(0.88, 0.94, 1))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.72, s: sideS)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 22 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.55, 0.62, 0.72), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation: heading = "DUALSENSE"; rows = [("Move", "Left stick / D-pad"), ("Fire", "✕  □  R2  R1  L2"), ("Pause", "Options")]
        case .xbox: heading = "XBOX"; rows = [("Move", "Left stick / D-pad"), ("Fire", "A  X  RT  RB  LT"), ("Pause", "Menu")]
        case .gamepad: heading = "CONTROLLER"; rows = [("Move", "Left stick"), ("Fire", "A or right trigger"), ("Pause", "Menu")]
        case .mouse: heading = "MOUSE / TRACKPAD"; rows = [("Move", "Ship follows pointer"), ("Fire", "Click"), ("Pause", "Esc")]
        case .keyboard: heading = "KEYBOARD"; rows = [("Move", "← →  or  A D  (Shift: fine)"), ("Fire", "Space / Z / Return"), ("Pause", "Esc / P")]
        }
        h.text(heading, x: x, y: y, size: 16.5 * s, style: .display, align: .center, color: color(0.5, 0.85, 1), tracking: 3.5 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 46 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s, style: .body, align: .center, color: color(0.62, 0.72, 0.82), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 20 * s, size: 15.5 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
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
