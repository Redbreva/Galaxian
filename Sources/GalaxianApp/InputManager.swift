import AppKit
import CoreHaptics
import Foundation
import GalaxianCore
import GameController

@MainActor
public protocol InputManagerDelegate: AnyObject {
    func inputManagerDidRequestCycleDisplayMode()
    func inputManagerDidRequestToggleMute()
    func inputManagerDidRequestToggleFullscreen()
}

private struct ControllerPrevState {
    var btnA = false
    var btnB = false
    var menu = false
    var dpadUp = false
    var dpadDown = false
    var dpadLeft = false
    var dpadRight = false
}

@MainActor
public final class InputManager {
    public weak var delegate: InputManagerDelegate?

    public var controllerSensitivity: Double = 1.0
    public private(set) var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public private(set) var connectedControllerName: String?

    private var heldKeys: Set<UInt16> = []
    private var shiftHeld: Bool = false
    private var mouseFireHeld: Bool = false

    private weak var activeController: GCController?
    private var prevControllerState = ControllerPrevState()
    private var hapticEngine: CHHapticEngine?
    private var lastLightBarColor: (Float, Float, Float) = (-1, -1, -1)

    private var connectObserver: NSObjectProtocol?
    private var disconnectObserver: NSObjectProtocol?

    public init() {
        setupControllerObservers()
        refreshConnectedController()
    }

    deinit {
        if let connectObserver {
            NotificationCenter.default.removeObserver(connectObserver)
        }
        if let disconnectObserver {
            NotificationCenter.default.removeObserver(disconnectObserver)
        }
    }

    private func setupControllerObservers() {
        GCController.startWirelessControllerDiscovery {}

        connectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshConnectedController()
            }
        }

        disconnectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshConnectedController()
            }
        }
    }

    public func refreshConnectedController() {
        let extended = GCController.controllers().first(where: { $0.extendedGamepad != nil })
        if activeController === extended && extended != nil {
            return
        }

        activeController = extended
        prevControllerState = ControllerPrevState()
        hapticEngine?.stop(completionHandler: nil)
        hapticEngine = nil
        lastLightBarColor = (-1, -1, -1)

        guard let controller = extended else {
            connectedControllerName = nil
            activeGlyphStyle = .keyboardMouse
            return
        }

        let vendor = (controller.vendorName ?? "").lowercased()
        if controller.extendedGamepad is GCDualSenseGamepad || vendor.contains("dualsense") {
            connectedControllerName = "PS5 DualSense"
            activeGlyphStyle = .playStation
        } else if controller.extendedGamepad is GCDualShockGamepad || vendor.contains("dualshock") || vendor.contains("sony") || vendor.contains("playstation") {
            connectedControllerName = "DualShock 4"
            activeGlyphStyle = .playStation
        } else if vendor.contains("xbox") || vendor.contains("microsoft") {
            connectedControllerName = "Xbox Wireless"
            activeGlyphStyle = .xbox
        } else {
            connectedControllerName = controller.vendorName ?? "Gamepad"
            activeGlyphStyle = .xbox
        }

        setupHaptics(for: controller)
    }

    private func setupHaptics(for controller: GCController) {
        guard let haptics = controller.haptics,
              let engine = haptics.createEngine(withLocality: .default) else { return }
        engine.isAutoShutdownEnabled = true
        do {
            try engine.start()
            hapticEngine = engine
        } catch {
            hapticEngine = nil
        }
    }

    public func playHaptics(_ events: [HapticEvent]) {
        guard let engine = hapticEngine, !events.isEmpty else { return }
        for event in events {
            let intensity: Float
            let sharpness: Float
            let duration: TimeInterval

            switch event {
            case .shot:
                intensity = 0.25
                sharpness = 0.80
                duration = 0.05
            case let .kill(heavy):
                intensity = heavy ? 0.72 : 0.42
                sharpness = heavy ? 0.55 : 0.65
                duration = heavy ? 0.14 : 0.08
            case .flagshipBonus:
                intensity = 0.88
                sharpness = 0.82
                duration = 0.22
            case .playerDeath:
                intensity = 1.0
                sharpness = 0.30
                duration = 0.42
            case .extraLife:
                intensity = 0.85
                sharpness = 0.85
                duration = 0.22
            }

            do {
                try engine.start()
                let params = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ]
                let hapticEvent = CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: params,
                    relativeTime: 0,
                    duration: duration
                )
                let pattern = try CHHapticPattern(events: [hapticEvent], parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {
                // Ignore transient haptic errors
            }
        }
    }

    public func updateDualSenseLightBar(isPlayerHit: Bool, flagshipDiving: Bool) {
        guard let light = activeController?.light else { return }
        let target: (Float, Float, Float)
        if isPlayerHit {
            target = (1.0, 0.08, 0.08)
        } else if flagshipDiving {
            target = (1.0, 0.82, 0.12)
        } else {
            target = (0.14, 0.58, 1.0)
        }
        if abs(target.0 - lastLightBarColor.0) > 0.03 ||
            abs(target.1 - lastLightBarColor.1) > 0.03 ||
            abs(target.2 - lastLightBarColor.2) > 0.03 {
            lastLightBarColor = target
            light.color = GCColor(red: target.0, green: target.1, blue: target.2)
        }
    }

    // MARK: - Keyboard Events

    public func handleKeyDown(_ event: NSEvent, engine: GameEngine) {
        let code = event.keyCode
        let isRepeat = event.isARepeat
        heldKeys.insert(code)

        if !isRepeat {
            if code == 46 { // M
                if case .highScoreEntry = engine.phase {} else {
                    delegate?.inputManagerDidRequestToggleMute()
                    return
                }
            }
            if code == 5 { // G
                if case .highScoreEntry = engine.phase {} else {
                    delegate?.inputManagerDidRequestCycleDisplayMode()
                    return
                }
            }
            if code == 3 { // F
                if case .highScoreEntry = engine.phase {} else {
                    delegate?.inputManagerDidRequestToggleFullscreen()
                    return
                }
            }
        }

        switch engine.phase {
        case .title, .gameOver:
            if !isRepeat && (code == 49 || code == 36 || code == 76) {
                engine.startNewGame()
                activeGlyphStyle = connectedControllerName != nil ? activeGlyphStyle : .keyboardMouse
            }
            return

        case .highScoreEntry:
            handleHighScoreKeyDown(event, engine: engine)
            return

        default:
            break
        }

        guard !isRepeat else { return }

        if code == 35 || code == 53 { // P or Esc
            engine.togglePause()
            return
        }

        if !engine.isPaused && (code == 49 || code == 6 || code == 126 || code == 13 || code == 36 || code == 76) {
            engine.requestFire()
            activeGlyphStyle = .keyboardMouse
        }
    }

    public func handleKeyUp(_ event: NSEvent) {
        heldKeys.remove(event.keyCode)
    }

    public func handleFlagsChanged(_ event: NSEvent) {
        shiftHeld = event.modifierFlags.contains(.shift)
    }

    public func clearAllInputs() {
        heldKeys.removeAll()
        shiftHeld = false
        mouseFireHeld = false
    }

    private func handleHighScoreKeyDown(_ event: NSEvent, engine: GameEngine) {
        switch event.keyCode {
        case 126: engine.highScoreMoveChar(delta: 1)
        case 125: engine.highScoreMoveChar(delta: -1)
        case 124: engine.highScoreNextSlot()
        case 123: engine.highScorePrevSlot()
        case 51:  engine.highScoreBackspace()
        case 36, 76: engine.highScoreNextSlot()
        default:
            if let chars = event.charactersIgnoringModifiers, let first = chars.first {
                if first.isLetter || first.isNumber || first == " " {
                    engine.highScoreTypeChar(first)
                }
            }
        }
    }

    // MARK: - Mouse / Trackpad

    public func convertViewXToLogical(viewPoint: NSPoint, playfieldRect: CGRect) -> Double {
        guard playfieldRect.width > 1 else { return Playfield.width * 0.5 }
        let nx = (viewPoint.x - playfieldRect.minX) / playfieldRect.width
        return Double(nx) * Playfield.width
    }

    public func handleMouseMoved(viewPoint: NSPoint, playfieldRect: CGRect, engine: GameEngine) {
        guard case .playing = engine.phase, !engine.isPaused else { return }
        let lx = convertViewXToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        engine.setPlayerX(lx)
    }

    public func handleMouseDown(viewPoint: NSPoint, playfieldRect: CGRect, engine: GameEngine) {
        let lx = convertViewXToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        switch engine.phase {
        case .title, .gameOver:
            engine.startNewGame()
            activeGlyphStyle = .keyboardMouse
        case .playing:
            guard !engine.isPaused else { return }
            engine.setPlayerX(lx)
            engine.requestFire()
            mouseFireHeld = true
            activeGlyphStyle = .keyboardMouse
        default:
            break
        }
    }

    public func handleMouseUp() {
        mouseFireHeld = false
    }

    // MARK: - Per-Tick Continuous Poll

    public func pollContinuous(dt: Double, engine: GameEngine) -> Bool {
        var fireHeld = mouseFireHeld

        var dirX = 0.0
        if heldKeys.contains(123) || heldKeys.contains(0) { dirX -= 1 } // Left / A
        if heldKeys.contains(124) || heldKeys.contains(2) { dirX += 1 } // Right / D

        if dirX != 0, case .playing = engine.phase, !engine.isPaused {
            let speed = shiftHeld ? 175.0 : 390.0
            engine.movePlayer(deltaX: dirX * speed * dt)
            activeGlyphStyle = .keyboardMouse
        }

        if heldKeys.contains(49) || heldKeys.contains(6) || heldKeys.contains(126) || heldKeys.contains(13) {
            fireHeld = true
        }

        guard let gp = activeController?.extendedGamepad else {
            return fireHeld
        }

        let lx = Double(gp.leftThumbstick.xAxis.value)
        let rx = Double(gp.rightThumbstick.xAxis.value)
        let rawX = abs(rx) > abs(lx) ? rx : lx
        let deadzone = 0.14
        if abs(rawX) > deadzone, case .playing = engine.phase, !engine.isPaused {
            let sign = rawX >= 0 ? 1.0 : -1.0
            let norm = min(1.0, (abs(rawX) - deadzone) / (1.0 - deadzone))
            let curved = pow(norm, 1.5)
            engine.movePlayer(deltaX: sign * curved * 430.0 * controllerSensitivity * dt)
            updateGamepadGlyphStyle()
        }

        if case .playing = engine.phase, !engine.isPaused {
            var dpadX = 0.0
            if gp.dpad.left.isPressed { dpadX -= 1 }
            if gp.dpad.right.isPressed { dpadX += 1 }
            if dpadX != 0 {
                engine.movePlayer(deltaX: dpadX * 330.0 * dt)
                updateGamepadGlyphStyle()
            }
        }

        let btnA = gp.buttonA.isPressed
        let btnB = gp.buttonB.isPressed
        let btnX = gp.buttonX.isPressed
        let r1 = gp.rightShoulder.isPressed
        let r2 = gp.rightTrigger.value > 0.25
        let l2 = gp.leftTrigger.value > 0.25
        let menu = gp.buttonMenu.isPressed

        let dUp = gp.dpad.up.isPressed
        let dDown = gp.dpad.down.isPressed
        let dLeft = gp.dpad.left.isPressed
        let dRight = gp.dpad.right.isPressed

        if btnA || btnB || btnX || r1 || r2 || l2 || menu {
            updateGamepadGlyphStyle()
        }

        if menu && !prevControllerState.menu {
            engine.togglePause()
        }

        switch engine.phase {
        case .title, .gameOver:
            if (btnA && !prevControllerState.btnA) || (menu && !prevControllerState.menu) {
                engine.startNewGame()
            }

        case .highScoreEntry:
            if dUp && !prevControllerState.dpadUp { engine.highScoreMoveChar(delta: 1) }
            if dDown && !prevControllerState.dpadDown { engine.highScoreMoveChar(delta: -1) }
            if dRight && !prevControllerState.dpadRight { engine.highScoreNextSlot() }
            if dLeft && !prevControllerState.dpadLeft { engine.highScorePrevSlot() }
            if btnA && !prevControllerState.btnA { engine.highScoreNextSlot() }
            if btnB && !prevControllerState.btnB { engine.highScorePrevSlot() }

        case .playing:
            if !engine.isPaused && (btnA || btnX || r1 || r2 || l2) {
                fireHeld = true
            }

        default:
            break
        }

        prevControllerState = ControllerPrevState(
            btnA: btnA, btnB: btnB, menu: menu,
            dpadUp: dUp, dpadDown: dDown, dpadLeft: dLeft, dpadRight: dRight
        )

        return fireHeld
    }

    private func updateGamepadGlyphStyle() {
        guard let name = connectedControllerName else { return }
        activeGlyphStyle = name.contains("Xbox") ? .xbox : .playStation
    }
}
