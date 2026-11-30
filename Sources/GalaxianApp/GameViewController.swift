import AppKit
import GalaxianCore
import Metal
import MetalKit

@MainActor
public protocol GameMTKViewDelegate: AnyObject {
    func gameView(_ view: GameMTKView, keyDown event: NSEvent)
    func gameView(_ view: GameMTKView, keyUp event: NSEvent)
    func gameView(_ view: GameMTKView, flagsChanged event: NSEvent)
    func gameView(_ view: GameMTKView, mouseMovedTo point: NSPoint)
    func gameView(_ view: GameMTKView, mouseDownAt point: NSPoint)
    func gameViewMouseUp(_ view: GameMTKView)
    func gameViewDidLoseFocus(_ view: GameMTKView)
}

@MainActor
public final class GameMTKView: MTKView {
    public weak var inputDelegate: GameMTKViewDelegate?
    private var trackingArea: NSTrackingArea?
    private var isCursorHidden = false

    public override var acceptsFirstResponder: Bool { true }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    public func setSystemCursorVisible(_ visible: Bool) {
        if visible && isCursorHidden {
            NSCursor.unhide()
            isCursorHidden = false
        } else if !visible && !isCursorHidden {
            NSCursor.hide()
            isCursorHidden = true
        }
    }

    public override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            setSystemCursorVisible(true)
        }
    }

    public override func resignFirstResponder() -> Bool {
        setSystemCursorVisible(true)
        inputDelegate?.gameViewDidLoseFocus(self)
        return super.resignFirstResponder()
    }

    public override func mouseExited(with event: NSEvent) {
        setSystemCursorVisible(true)
        super.mouseExited(with: event)
    }

    public override func keyDown(with event: NSEvent) {
        inputDelegate?.gameView(self, keyDown: event)
    }

    public override func keyUp(with event: NSEvent) {
        inputDelegate?.gameView(self, keyUp: event)
    }

    public override func flagsChanged(with event: NSEvent) {
        inputDelegate?.gameView(self, flagsChanged: event)
    }

    public override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func rightMouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseDownAt: pt)
    }

    public override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseDownAt: pt)
    }

    public override func mouseUp(with event: NSEvent) {
        inputDelegate?.gameViewMouseUp(self)
    }

    public override func rightMouseUp(with event: NSEvent) {
        inputDelegate?.gameViewMouseUp(self)
    }
}

@MainActor
public final class GameViewController: NSViewController, MTKViewDelegate, GameMTKViewDelegate, InputManagerDelegate {
    private enum PrefKeys {
        static let displayMode = "Galaxian.displayMode"
        static let isMuted = "Galaxian.isMuted"
        static let volume = "Galaxian.volume"
    }

    public let engine = GameEngine()
    public let audioEngine = AudioEngine()
    public let inputManager = InputManager()

    private var metalView: GameMTKView!
    private var renderer: MetalRenderer?
    private var lastTimestamp: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var accumulator: Double = 0
    private let fixedDt: Double = 1.0 / 120.0

    public var displayMode: DisplayMode = .phosphorHD {
        didSet {
            renderer?.displayMode = displayMode
            UserDefaults.standard.set(displayMode.rawValue, forKey: PrefKeys.displayMode)
        }
    }

    public var isMuted: Bool = false {
        didSet {
            audioEngine.isMuted = isMuted
            renderer?.isMuted = isMuted
            UserDefaults.standard.set(isMuted, forKey: PrefKeys.isMuted)
        }
    }

    public var volume: Float = 0.8 {
        didSet {
            let clamped = min(1.0, max(0.0, volume))
            if clamped != volume {
                volume = clamped
                return
            }
            audioEngine.volume = volume
            UserDefaults.standard.set(volume, forKey: PrefKeys.volume)
        }
    }

    public override func loadView() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            self.view = NSView(frame: NSRect(x: 0, y: 0, width: 672, height: 768))
            return
        }

        let mtk = GameMTKView(frame: NSRect(x: 0, y: 0, width: 672, height: 768), device: device)
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.clearColor = MTLClearColor(red: 0.008, green: 0.012, blue: 0.022, alpha: 1.0)
        mtk.preferredFramesPerSecond = 120
        mtk.enableSetNeedsDisplay = false
        mtk.isPaused = false
        mtk.autoresizingMask = [.width, .height]
        mtk.delegate = self
        mtk.inputDelegate = self

        self.metalView = mtk
        self.view = mtk
        self.renderer = MetalRenderer(device: device, colorPixelFormat: mtk.colorPixelFormat)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        inputManager.delegate = self
        loadPreferences()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(metalView)
        audioEngine.ensureStarted()
    }

    public func cleanupBeforeTerminate() {
        metalView?.setSystemCursorVisible(true)
        audioEngine.silenceAmbient()
    }

    public func handleWindowResignKey() {
        metalView?.setSystemCursorVisible(true)
        inputManager.clearAllInputs()
        if case .playing = engine.phase, !engine.isPaused {
            engine.togglePause()
        }
    }

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if let rawMode = defaults.object(forKey: PrefKeys.displayMode) as? Int,
           let mode = DisplayMode(rawValue: rawMode) {
            displayMode = mode
        } else {
            displayMode = .phosphorHD
        }

        isMuted = defaults.bool(forKey: PrefKeys.isMuted)
        if let savedVol = defaults.object(forKey: PrefKeys.volume) as? Float {
            volume = savedVol
        } else {
            volume = 0.8
        }
    }

    public func startNewGame() {
        audioEngine.ensureStarted()
        engine.startNewGame()
    }

    public func togglePause() {
        engine.togglePause()
    }

    public func returnToTitle() {
        engine.returnToTitle()
    }

    public func cycleDisplayMode() {
        displayMode = displayMode.next()
    }

    public func toggleMute() {
        isMuted.toggle()
    }

    public func adjustVolume(delta: Float) {
        volume = min(1.0, max(0.0, volume + delta))
        if volume > 0 && isMuted {
            isMuted = false
        }
    }

    // MARK: - MTKViewDelegate

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        let now = CFAbsoluteTimeGetCurrent()
        var frameDt = now - lastTimestamp
        lastTimestamp = now
        if frameDt < 0 || frameDt > 0.05 {
            frameDt = fixedDt
        }

        accumulator += frameDt
        while accumulator >= fixedDt {
            let fireHeld = inputManager.pollContinuous(dt: fixedDt, engine: engine)
            engine.update(dt: fixedDt, fireHeld: fireHeld)
            accumulator -= fixedDt
        }

        let soundEvents = engine.drainSoundEvents()
        let hapticEvents = engine.drainHapticEvents()
        let isActivePlay: Bool
        switch engine.phase {
        case .playing, .stageIntro: isActivePlay = !engine.isPaused
        default: isActivePlay = false
        }

        if !isActivePlay {
            audioEngine.silenceAmbient()
            for ev in soundEvents {
                audioEngine.process(events: [ev], convoyActive: false, aliensRemaining: engine.aliens.count, divingActive: false, divingPan: 0)
            }
        } else {
            audioEngine.process(
                events: soundEvents,
                convoyActive: !engine.aliens.isEmpty,
                aliensRemaining: engine.aliens.count,
                divingActive: engine.hasDivingAlien,
                divingPan: engine.divingAlienPan
            )
        }
        inputManager.playHaptics(hapticEvents)

        let isHit: Bool
        if case .playerHit = engine.phase { isHit = true } else { isHit = false }
        inputManager.updateDualSenseLightBar(isPlayerHit: isHit, flagshipDiving: engine.hasDivingFlagship)

        let hideCursor: Bool
        switch engine.phase {
        case .playing, .stageIntro, .playerHit, .stageClear:
            hideCursor = !engine.isPaused && (view.window?.isKeyWindow ?? false)
        default:
            hideCursor = false
        }
        metalView.setSystemCursorVisible(!hideCursor)

        renderer?.activeGlyphStyle = inputManager.activeGlyphStyle
        renderer?.connectedControllerName = inputManager.connectedControllerName
        renderer?.render(engine: engine, in: view)
    }

    // MARK: - GameMTKViewDelegate

    public func gameView(_ view: GameMTKView, keyDown event: NSEvent) {
        audioEngine.ensureStarted()
        inputManager.handleKeyDown(event, engine: engine)
    }

    public func gameView(_ view: GameMTKView, keyUp event: NSEvent) {
        inputManager.handleKeyUp(event)
    }

    public func gameView(_ view: GameMTKView, flagsChanged event: NSEvent) {
        inputManager.handleFlagsChanged(event)
    }

    public func gameView(_ view: GameMTKView, mouseMovedTo point: NSPoint) {
        let pf = MetalRenderer.playfieldRect(in: view.bounds)
        inputManager.handleMouseMoved(viewPoint: point, playfieldRect: pf, engine: engine)
    }

    public func gameView(_ view: GameMTKView, mouseDownAt point: NSPoint) {
        audioEngine.ensureStarted()
        let pf = MetalRenderer.playfieldRect(in: view.bounds)
        inputManager.handleMouseDown(viewPoint: point, playfieldRect: pf, engine: engine)
    }

    public func gameViewMouseUp(_ view: GameMTKView) {
        inputManager.handleMouseUp()
    }

    public func gameViewDidLoseFocus(_ view: GameMTKView) {
        inputManager.clearAllInputs()
    }

    // MARK: - InputManagerDelegate

    public func inputManagerDidRequestCycleDisplayMode() {
        cycleDisplayMode()
    }

    public func inputManagerDidRequestToggleMute() {
        toggleMute()
    }

    public func inputManagerDidRequestToggleFullscreen() {
        view.window?.toggleFullScreen(nil)
    }
}
