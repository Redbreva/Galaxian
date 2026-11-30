import AVFoundation
import Foundation
import GalaxianCore
import os

private enum VoiceKind: UInt8 {
    case inactive = 0
    case squareSweep
    case triangleSweep
    case noiseBurst
}

private struct SynthVoice {
    var kind: VoiceKind = .inactive
    var age: Float = 0
    var duration: Float = 0
    var freqStart: Float = 0
    var freqEnd: Float = 0
    var phase: Float = 0
    var filterState: Float = 0
    var filterCutoff: Float = 0.2
    var gain: Float = 0
    var pan: Float = 0
    var lfsr: UInt32 = 0x1FFFF
    var delay: Float = 0
}

private final class AudioSynthKernel: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var sampleRate: Float = 48_000.0
    private var voices: [SynthVoice]
    private var isMuted: Bool = false
    private var masterVolume: Float = 0.8

    // Continuous convoy march pulse & diving FM swoop siren
    private var convoyActive: Bool = false
    private var convoyPulseRate: Float = 2.4
    private var convoyPulsePhase: Float = 0
    private var convoyTonePhase: Float = 0

    private var divingActive: Bool = false
    private var divingPan: Float = 0
    private var divingPhase: Float = 0
    private var divingLfoPhase: Float = 0

    private var ambientLFSR: UInt32 = 0x19E73

    init(voiceCount: Int = 32) {
        self.voices = Array(repeating: SynthVoice(), count: voiceCount)
    }

    func setSampleRate(_ rate: Float) {
        os_unfair_lock_lock(&lock)
        sampleRate = max(8_000.0, rate)
        os_unfair_lock_unlock(&lock)
    }

    func setMuted(_ muted: Bool) {
        os_unfair_lock_lock(&lock)
        isMuted = muted
        os_unfair_lock_unlock(&lock)
    }

    func setMasterVolume(_ volume: Float) {
        os_unfair_lock_lock(&lock)
        masterVolume = min(1.0, max(0.0, volume))
        os_unfair_lock_unlock(&lock)
    }

    func updateAmbient(convoyActive: Bool, aliensRemaining: Int, divingActive: Bool, divingPan: Float) {
        os_unfair_lock_lock(&lock)
        self.convoyActive = convoyActive
        // Classic Galaxian background hum speeds up smoothly as fewer aliens remain
        let ratio = Float(max(0, 46 - min(46, aliensRemaining))) / 46.0
        self.convoyPulseRate = 2.2 + ratio * 3.4
        self.divingActive = divingActive
        self.divingPan = max(-1.0, min(1.0, divingPan))
        os_unfair_lock_unlock(&lock)
    }

    func trigger(_ event: GameSoundEvent) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        switch event {
        case let .laserFire(pan):
            spawnVoice(kind: .squareSweep, duration: 0.11, freqStart: 1380, freqEnd: 260, gain: 0.18, pan: pan)

        case let .alienDestroyed(isFlagship, pan):
            spawnVoice(
                kind: .noiseBurst,
                duration: isFlagship ? 0.34 : 0.22,
                freqStart: 220,
                freqEnd: 60,
                filterCutoff: isFlagship ? 0.28 : 0.22,
                gain: isFlagship ? 0.34 : 0.24,
                pan: pan
            )
            spawnVoice(
                kind: .squareSweep,
                duration: isFlagship ? 0.22 : 0.14,
                freqStart: isFlagship ? 760 : 580,
                freqEnd: 140,
                gain: 0.18,
                pan: pan
            )

        case let .flagshipBonus(points, pan):
            let base: Float = points >= 800 ? 660 : 523.25
            let notes: [Float] = [base, base * 1.25, base * 1.5, base * 2.0]
            for (idx, freq) in notes.enumerated() {
                spawnVoice(
                    kind: .squareSweep,
                    duration: 0.085,
                    freqStart: freq,
                    freqEnd: freq,
                    gain: 0.22,
                    pan: pan,
                    delay: Float(idx) * 0.075
                )
            }

        case let .playerDeath(pan):
            spawnVoice(kind: .noiseBurst, duration: 1.05, freqStart: 160, freqEnd: 28, filterCutoff: 0.17, gain: 0.52, pan: pan)
            spawnVoice(kind: .squareSweep, duration: 0.72, freqStart: 320, freqEnd: 38, gain: 0.28, pan: pan)

        case .stageStart:
            let fanfare: [(Float, Float)] = [
                (523.25, 0.08), (659.25, 0.08), (783.99, 0.08), (1046.50, 0.18),
                (783.99, 0.08), (1046.50, 0.26)
            ]
            var offset: Float = 0
            for (freq, dur) in fanfare {
                spawnVoice(kind: .squareSweep, duration: dur, freqStart: freq, freqEnd: freq, gain: 0.20, pan: 0, delay: offset)
                offset += dur + 0.015
            }

        case .extraLife:
            let notes: [Float] = [587.33, 739.99, 880.0, 1174.66, 880.0, 1174.66]
            for (idx, freq) in notes.enumerated() {
                spawnVoice(
                    kind: .squareSweep,
                    duration: idx == notes.count - 1 ? 0.24 : 0.085,
                    freqStart: freq,
                    freqEnd: freq,
                    gain: 0.22,
                    pan: 0,
                    delay: Float(idx) * 0.085
                )
            }

        case let .enemyShot(pan):
            spawnVoice(kind: .triangleSweep, duration: 0.07, freqStart: 920, freqEnd: 460, gain: 0.08, pan: pan)
        }
    }

    private func spawnVoice(
        kind: VoiceKind,
        duration: Float,
        freqStart: Float,
        freqEnd: Float,
        filterCutoff: Float = 0.2,
        gain: Float,
        pan: Float,
        delay: Float = 0
    ) {
        var slotIndex = voices.firstIndex(where: { $0.kind == .inactive })
        if slotIndex == nil {
            slotIndex = voices.indices.max(by: { voices[$0].age < voices[$1].age })
        }
        guard let idx = slotIndex else { return }

        ambientLFSR = stepLFSR(ambientLFSR)
        voices[idx] = SynthVoice(
            kind: kind,
            age: 0,
            duration: max(0.01, duration),
            freqStart: freqStart,
            freqEnd: freqEnd,
            phase: 0,
            filterState: 0,
            filterCutoff: filterCutoff,
            gain: gain,
            pan: max(-1.0, min(1.0, pan)),
            lfsr: max(1, ambientLFSR),
            delay: max(0, delay)
        )
    }

    @inline(__always)
    private func stepLFSR(_ state: UInt32) -> UInt32 {
        let bit = ((state ^ (state >> 5)) & 1)
        let next = (state >> 1) | (bit << 16)
        return next == 0 ? 0x1FFFF : next
    }

    func render(frameCount: Int, leftPtr: UnsafeMutablePointer<Float>, rightPtr: UnsafeMutablePointer<Float>) {
        os_unfair_lock_lock(&lock)

        let sr = sampleRate
        let invSR = 1.0 / sr
        let master = isMuted ? 0.0 : masterVolume

        for frame in 0..<frameCount {
            var sumL: Float = 0
            var sumR: Float = 0

            for idx in 0..<voices.count {
                if voices[idx].kind == .inactive { continue }

                if voices[idx].delay > 0 {
                    voices[idx].delay -= invSR
                    continue
                }

                voices[idx].age += invSR
                let t = voices[idx].age / voices[idx].duration
                if t >= 1.0 {
                    voices[idx].kind = .inactive
                    continue
                }

                let env = 1.0 - t
                let sample: Float

                switch voices[idx].kind {
                case .inactive:
                    sample = 0

                case .squareSweep:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let sq: Float = voices[idx].phase < 0.5 ? 1.0 : -1.0
                    let smooth = min(1.0, t * 18.0) * env
                    sample = sq * smooth * voices[idx].gain

                case .triangleSweep:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let tri = 1.0 - 4.0 * fabsf(voices[idx].phase - 0.5)
                    sample = tri * env * voices[idx].gain

                case .noiseBurst:
                    voices[idx].lfsr = stepLFSR(voices[idx].lfsr)
                    let noise = Float(Int32(voices[idx].lfsr & 1) * 2 - 1)
                    let cutoff = voices[idx].filterCutoff * (0.28 + 0.72 * env)
                    voices[idx].filterState += cutoff * (noise - voices[idx].filterState)
                    sample = voices[idx].filterState * powf(env, 0.78) * voices[idx].gain
                }

                let p = voices[idx].pan * 0.72
                sumL += sample * sqrtf(0.5 * (1.0 - p))
                sumR += sample * sqrtf(0.5 * (1.0 + p))
            }

            // Classic Galaxian background convoy pulse ("bum-bum-bum")
            if convoyActive {
                convoyPulsePhase += convoyPulseRate * invSR
                if convoyPulsePhase >= 1.0 { convoyPulsePhase -= 1.0 }
                let pulseEnv = max(0.0, 1.0 - convoyPulsePhase * 2.4)
                let baseFreq: Float = 86.0 - convoyPulsePhase * 18.0
                convoyTonePhase += baseFreq * invSR
                if convoyTonePhase >= 1.0 { convoyTonePhase -= 1.0 }
                let hum = sinf(convoyTonePhase * 2.0 * .pi) * pulseEnv * 0.085
                sumL += hum * 0.707
                sumR += hum * 0.707
            }

            // Live diving alien FM swoop siren
            if divingActive {
                divingLfoPhase += 2.6 * invSR
                if divingLfoPhase >= 1.0 { divingLfoPhase -= 1.0 }
                let swoopFreq: Float = 660.0 + 360.0 * sinf(divingLfoPhase * 2.0 * .pi)
                divingPhase += swoopFreq * invSR
                if divingPhase >= 1.0 { divingPhase -= 1.0 }
                let tri = 1.0 - 4.0 * fabsf(divingPhase - 0.5)
                let siren = tri * 0.065
                let p = divingPan * 0.72
                sumL += siren * sqrtf(0.5 * (1.0 - p))
                sumR += siren * sqrtf(0.5 * (1.0 + p))
            }

            leftPtr[frame] = tanhf(sumL * master * 1.35)
            rightPtr[frame] = tanhf(sumR * master * 1.35)
        }

        os_unfair_lock_unlock(&lock)
    }
}

public final class AudioEngine {
    private let avEngine = AVAudioEngine()
    private let kernel = AudioSynthKernel()
    private var sourceNode: AVAudioSourceNode?
    private var isStarted = false

    public var isMuted: Bool = false {
        didSet { kernel.setMuted(isMuted) }
    }

    public var volume: Float = 0.8 {
        didSet { kernel.setMasterVolume(volume) }
    }

    public init() {
        setupAudioGraph()
    }

    deinit {
        avEngine.stop()
    }

    private func setupAudioGraph() {
        let outputFormat = avEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48_000.0
        kernel.setSampleRate(Float(sampleRate))

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: false
        ) else {
            return
        }

        let synthKernel = kernel
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let leftData = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightData = abl[1].mData?.assumingMemoryBound(to: Float.self)
            else {
                return noErr
            }
            synthKernel.render(frameCount: Int(frameCount), leftPtr: leftData, rightPtr: rightData)
            return noErr
        }

        self.sourceNode = node
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: format)

        do {
            try avEngine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    public func ensureStarted() {
        guard !isStarted else { return }
        do {
            try avEngine.start()
            isStarted = true
        } catch {
            // Headless environment fallback
        }
    }

    public func process(events: [GameSoundEvent], convoyActive: Bool, aliensRemaining: Int, divingActive: Bool, divingPan: Float) {
        kernel.updateAmbient(
            convoyActive: convoyActive,
            aliensRemaining: aliensRemaining,
            divingActive: divingActive,
            divingPan: divingPan
        )
        for event in events {
            kernel.trigger(event)
        }
    }

    public func silenceAmbient() {
        kernel.updateAmbient(convoyActive: false, aliensRemaining: 46, divingActive: false, divingPan: 0)
    }
}
