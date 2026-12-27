import AppKit
import BBCController
import BBCFrame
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
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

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

    // The play field (672 x 768) fills the 4:3 picture's height between the score line along the top
    // (44 of the picture's 768 points) and a 24-point band along the bottom for the spare ships.
    private let viewWorldHeight: Float = 842.5
    private let cam = SIMD2<Float>(Float(Playfield.width / 2), 395)
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var lastMouse: CGPoint?
    private var muted = false
    /// F8: keyboard only (the default), or the mouse or a joystick as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private var page: Page = .none
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .mouse, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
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
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        audio.startSong(nil, loop: false)
        menuIndex = 0
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        engine.returnToTitle()
        overlay = .none
        page = .none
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

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? 0.55 : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(DisplayMode.init(rawValue:)) ?? .micro
    }

    private func resume() {
        controllerSession.clearPauseBanner()
        if engine.isPaused { engine.togglePause() }
        overlay = .none
    }

    // MARK: Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let paused = overlay == .paused
        let playing = !isTitle && !isEntry
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: isTitle || paused ? .normal : (isEntry ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "", state: playing ? (paused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title,
                     state: isTitle || paused ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim),
            .unused(9),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: playing, state: playing ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { page = .none; audio.menuSelect(); startGame() } else if overlay == .paused { resume() }
        case 2: if overlay == .paused { resume() } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11:
            resume()
            returnToTitle()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        let isPausedState = (overlay == .paused)
        let isActivePlaying = (!isTitle && !isEntry && !isPausedState && engine.phase != .gameOver)
        let ctrlTick = controllerSession.tick(dt: dt, isPlaying: isActivePlaying, isPaused: isPausedState, allowBatteryPopup: isActivePlaying || isTitle)
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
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
        let m = input.menu()
        // A click counts only with MOUSE chosen on F8.
        if page != .none, m.back || input.mouseClicked { page = .none; audio.menuMove(); return }
        if m.confirm || input.mouseClicked {
            page = .none
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused() {
        audio.tractorOn = false
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || (controllerSession.pauseBanner == .disconnected && m.confirm) { resume() }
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
            if overlay == .paused { drawPaused(into: &hud, W: W, H: H) }
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(percent: controllerSession.lowBatteryToastPercent, time: time, viewWidth: W, viewHeight: H, into: &hud)
        }
        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = displayMode == .micro ? 0.0 : 0.48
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

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and WAVE.
    private func drawScoreLine(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let style: FontStyle = isRetro ? .mono : .display
        let size = (isRetro ? 19 : 24) * s, track = (isRetro ? 1 : 3) * s
        let y = H - 32 * s
        let value = color(0.97, 0.98, 1.0)
        // The line's own black band, so aliens above the play field never cross the score.
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: RGBA(0, 0, 0, 1))
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: value, tracking: track)
        }
        pair("SCORE", String(format: "%07d", engine.score), 32 * s, .left, color(0.37, 0.82, 1.0))
        pair("HIGH", String(format: "%07d", engine.highScore), W / 2, .center, color(1.0, 0.85, 0.43))
        pair("WAVE", "\(engine.stage)", W - 32 * s, .right, color(0.37, 0.82, 1.0))
    }

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let pal = palette
        drawScoreLine(into: &h, W: W, H: H)
        // Spare ships along the bottom left; the sector's name bottom right (Hi-Res), on their own black band.
        h.rect(x: 0, y: 0, w: W, h: 24 * s, color: RGBA(0, 0, 0, 1))
        let n = min(max(0, engine.lives - 1), 8)
        for i in 0..<n {
            h.sprite(isRetro ? "bbc_ship" : "ship", x: (45 + Float(i) * 32) * s, y: 12 * s, w: 22 * s, h: 22 * s)
        }
        if !isRetro {
            h.text(pal.name.uppercased(), x: W - 32 * s, y: 6 * s, size: 14 * s, style: .body, align: .right,
                   color: color(0.56, 0.64, 0.75), tracking: 2 * s)
        }
        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if case .gameOver = engine.phase {
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: pal.escort, glowStrength: 0.8, tracking: 8 * s)
        }
    }

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let a = arenaRect
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, 0.6))
        h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: 56 * s, style: .display, color: color(0.85, 0.95, 1), glowStrength: 0.5,
                   tracking: 10 * s)
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: .body, align: .center, color: color(0.92, 0.96, 1))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: .body, align: .center, color: color(0.75, 0.84, 0.95), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: color(1, 0.85, 0.45))
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: color(0.37, 0.82, 1.0))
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
        let s = H / 768
        let a = arenaRect
        let gold = color(1, 0.85, 0.45), grey = color(0.56, 0.64, 0.75)
        drawScoreLine(into: &h, W: W, H: H)
        if page == .none {
            h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, 0.32))
        } else {
            // The F5-F7 pages have a solid background of their own, so the formation doesn't show through.
            h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: color(0.012, 0.02, 0.045))
        }
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }
        let logoW = min(Float(a.width) * 0.86, 560 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.52
        if !isRetro { h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.3, h: logoH * 1.5, color: glow(color(0.25, 0.6, 1), 0.2)) }
        if isRetro {
            let y = BBCTitle.yellow, r = BBCTitle.red
            BBCTitle.draw("GALAXIAN", into: &h, cx: W / 2, cy: ly, width: logoW, maxPixel: 13 * s, rows: [y, y, y, y, r, r, r, r])
        } else {
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        h.text("DEFEND THE GALAXY", x: W / 2, y: ly - logoH * 0.62, size: 17 * s, style: isRetro ? .mono : .body, align: .center,
               color: color(1.0, 0.88, 0.42), tracking: 6 * s)
        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = controllerSession.isMouseActive ? "PRESS SPACE, F1 OR CLICK TO PLAY" : "PRESS SPACE OR F1 TO PLAY"
        h.glowText(press, x: W / 2, y: H * 0.33, size: 25 * s, style: isRetro ? .mono : .display, color: gold * blink,
                   glowStrength: isRetro ? 0 : 0.3, tracking: 3 * s)
        for (i, e) in engine.highScoreStore.entries.prefix(3).enumerated() {
            let y = H * 0.25 - Float(i) * 26 * s
            h.text("\(i + 1).", x: W / 2 - 110 * s, y: y, size: 18 * s, style: .mono, color: color(0.37, 0.82, 1.0))
            h.text(e.initials, x: W / 2 - 70 * s, y: y, size: 18 * s, style: .mono, color: color(0.88, 0.94, 1))
            h.text("\(e.score)", x: W / 2 + 110 * s, y: y, size: 18 * s, style: .mono, align: .right, color: color(0.88, 0.94, 1))
        }
        h.text("F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING", x: W / 2, y: H * 0.07, size: 14 * s, style: isRetro ? .mono : .body, align: .center,
               color: grey, tracking: 1 * s)
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: .body, align: .center,
               color: color(0.56, 0.64, 0.75), tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let grey = color(0.56, 0.64, 0.75), ink = color(0.88, 0.94, 1)
        h.glowText("HIGH SCORES", x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: color(1, 0.85, 0.45),
                   glowStrength: isRetro ? 0 : 0.4, tracking: 6 * s)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: .body, color: grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("WAVE", x: W / 2 + 170 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: color(0.37, 0.82, 1.0))
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: ink)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: ink)
            h.text("\(e.stage)", x: W / 2 + 170 * s, y: y, size: 22 * s, style: .mono, align: .right, color: grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard, mouse and controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText("CONTROLS", x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: color(1, 0.85, 0.45),
                   glowStrength: isRetro ? 0 : 0.4, tracking: 6 * s)
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Move", "← →  or  A D  (Shift: fine)"), ("Fire", "Space  Z  Return"), ("Pause", "F2  Esc  P")]),
            ("MOUSE", [("Move", "The ship follows the pointer"), ("Fire", "Click")]),
            ("CONTROLLER", [("Move", "Left stick or D-pad"), ("Fire", "A / ✕, or a trigger"), ("Pause", "Menu / Options")]),
        ]
        var y = H * 0.70
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: .display, align: .center, color: color(0.37, 0.82, 1.0), tracking: 3 * s)
            y -= 28 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 20 * s, y: y, size: 14 * s, style: .body, align: .right, color: color(0.62, 0.72, 0.82),
                       tracking: 2 * s)
                h.text(r.1, x: W / 2 + 0 * s, y: y, size: 16 * s, style: .body, color: color(0.92, 0.96, 1))
                y -= 24 * s
            }
            y -= 18 * s
        }
        h.text("F8 CHOOSES KEYS, MOUSE OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: color(1, 0.85, 0.45), tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: what each alien is worth.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText("SCORING", x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: color(1, 0.85, 0.45),
                   glowStrength: isRetro ? 0 : 0.4, tracking: 6 * s)
        h.text("IN FORMATION  /  DIVING", x: W / 2, y: H * 0.72, size: 14 * s, style: .body, align: .center,
               color: color(0.62, 0.72, 0.82), tracking: 2 * s)
        let rows: [(CreatureRank, String)] = [(.glassfin, "Blue Drone"), (.siphon, "Purple Raider"), (.barbjaw, "Red Escort"), (.matriarch, "Flagship")]
        for (i, r) in rows.enumerated() {
            let y = H * 0.62 - Float(i) * 64 * s
            let (name, glowName, size) = spriteInfo(r.0, retro: isRetro)
            h.sprite(name + "0", x: W / 2 - 150 * s, y: y + 8 * s, w: size * 1.2 * s, h: size * 1.2 * s)
            if !isRetro {
                h.sprite(glowName, x: W / 2 - 150 * s, y: y + 8 * s, w: size * 1.2 * s, h: size * 1.2 * s, color: glow(color(1, 1, 1), 1.3))
            }
            h.text(r.1, x: W / 2 - 100 * s, y: y, size: 20 * s, style: .body, color: color(0.90, 0.95, 1))
            h.text("\(r.0.formationPoints) / \(r.0.divingPoints)", x: W / 2 + 170 * s, y: y, size: 20 * s, style: .mono, align: .right,
                   color: color(1, 0.85, 0.45))
        }
        h.text("Flagships dive with red escorts.", x: W / 2, y: H * 0.30, size: 16 * s, style: .body, align: .center, color: color(0.72, 0.82, 0.90))
        h.text("Shoot the escorts first, then the flagship: up to 1000.", x: W / 2, y: H * 0.26, size: 16 * s, style: .body, align: .center,
               color: color(0.72, 0.82, 0.90))
        pageFooter(into: &h, W: W, H: H)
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
