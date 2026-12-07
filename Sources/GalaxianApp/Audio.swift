import AVFoundation
import Foundation
import os

/// Real-time chip synthesiser: square and LFSR-noise voices in the style of an 8-bit
/// home micro's sound chip, cleaned up with band-limited edges, filtering and reverb.
final class AudioEngine {
    enum Wave: UInt8 { case square, triangle, sine, noise, periodic }

    struct Voice {
        var active = false
        var wave: Wave = .square
        var delay: Double = 0
        var t: Double = 0
        var dur: Double = 0.1
        var f0: Double = 440
        var f1: Double = 440
        var vol: Double = 0.2
        var attack: Double = 0.002
        var curve: Double = 1
        var duty: Double = 0.5
        var phase: Double = 0
        var lfsr: UInt16 = 0x4000
        var noiseOut: Double = 1
        var pan: Double = 0
        var vib: Double = 0
        var vibRate: Double = 0
        var lp: Double = 0
        var lpCoef: Double = 0.6
    }

    struct Note {
        var midi: Int     // 0 = rest, -1 = hold
    }

    // Continuous controls written by the game thread (benign races on doubles).
    var thrustLevel: Double = 0
    var shieldOn = false
    var tractorOn = false
    var alarmOn = false
    var fuelFlowOn = false
    var masterMuted = false
    var musicVolume: Double = 0.55

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let reverb = AVAudioUnitReverb()
    private let lock = OSAllocatedUnfairLock()
    private var pending: [Voice] = []
    private var voices = [Voice](repeating: Voice(), count: 32)
    private let sampleRate: Double = 48_000

    // Continuous oscillator state (audio thread only)
    private var thrustSmooth = 0.0
    private var thrustLfsr: UInt16 = 0x2B1
    private var thrustAcc = 0.0
    private var thrustBit = 1.0
    private var thrustLp = 0.0
    private var thrustLp2 = 0.0
    private var humPhase = 0.0
    private var humLevel = 0.0
    private var beamPhase = 0.0
    private var beamLevel = 0.0
    private var alarmPhase = 0.0
    private var alarmT = 0.0
    private var alarmLevel = 0.0
    private var flowPhase = 0.0
    private var flowLevel = 0.0

    // Music sequencer (audio thread only)
    private var song: Song?
    private var songStep = 0
    private var stepClock = 0.0
    private var songLoop = true
    private var pendingSong: (Song?, Bool)?
    private var musicVoices = [MusicVoice](repeating: MusicVoice(), count: 4)

    private(set) var running = false

    init() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        source = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frames: Int(frameCount), abl: abl)
            return noErr
        }
        engine.attach(source)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 16
        engine.connect(source, to: reverb, format: fmt)
        engine.connect(reverb, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
    }

    func start() {
        guard !running else { return }
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Galaxian: audio unavailable: \(error)")
        }
    }

    // MARK: Triggering

    func play(_ v: Voice) {
        guard !masterMuted else { return }
        lock.withLock {
            if pending.count < 64 { pending.append(v) }
        }
    }

    func playSong(_ s: Song?, loop: Bool) {
        lock.withLock { pendingSong = (s, loop) }
    }

    // Space Sound Designs ------------------------------------------------------

    /// Classic crisp descending space laser shot.
    func pulse(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.13, f0: 920, f1: 240, vol: 0.13, attack: 0.003, curve: 1.4, pan: pan, lpCoef: 0.24))
        play(Voice(active: true, wave: .sine, dur: 0.09, f0: 640, f1: 280, vol: 0.07, attack: 0.002, curve: 1.3, pan: pan, lpCoef: 0.45))
    }

    /// Punchy cosmic explosion with warm low-end sub-thump (zero bubbles).
    func burst(big: Bool, pan: Double) {
        play(Voice(active: true, wave: .noise, dur: big ? 0.80 : 0.34, f0: big ? 1350 : 1900, f1: 110, vol: big ? 0.28 : 0.18,
                   curve: 1.5, pan: pan, lpCoef: 0.16))
        play(Voice(active: true, wave: .triangle, dur: big ? 0.48 : 0.22, f0: big ? 140 : 190, f1: 42, vol: big ? 0.20 : 0.11,
                   curve: 1.4, pan: pan, lpCoef: 0.22))
        if big {
            play(Voice(active: true, wave: .periodic, dur: 0.50, f0: 96, f1: 38, vol: 0.12, curve: 1.3, pan: pan, lpCoef: 0.15))
        }
    }

    func bonus(points: Int, pan: Double) {
        let notes: [Double] = points >= 1000 ? [392.00, 493.88, 587.33, 783.99, 987.77]
            : (points >= 400 ? [392.00, 493.88, 659.25] : [440.0, 587.33])
        for (i, f) in notes.enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.06, dur: 0.14, f0: f, f1: f, vol: 0.12,
                       attack: 0.005, pan: pan, lpCoef: 0.22))
        }
    }

    func enemyShot(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.13, f0: 420, f1: 220, vol: 0.08, curve: 1.2, pan: pan, lpCoef: 0.22))
    }

    /// Dramatic starship explosion when the Galaxip is destroyed.
    func hullBreach(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 1.35, f0: 1100, f1: 65, vol: 0.40, curve: 1.4, pan: pan, lpCoef: 0.18))
        play(Voice(active: true, wave: .triangle, dur: 0.95, f0: 185, f1: 36, vol: 0.20, curve: 1.1, pan: pan, lpCoef: 0.18))
        play(Voice(active: true, wave: .periodic, dur: 0.80, f0: 110, f1: 32, vol: 0.12, curve: 1.2, pan: pan, lpCoef: 0.14))
    }

    /// Warm cosmic fanfare chime when a new attack wave warps in.
    func waveStart() {
        for (i, f) in [261.63, 329.63, 392.00, 523.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.08, dur: 0.22, f0: f, f1: f, vol: 0.10,
                       attack: 0.008, curve: 1.4, lpCoef: 0.22))
            play(Voice(active: true, wave: .sine, delay: Double(i) * 0.08, dur: 0.24, f0: f * 0.5, f1: f * 0.5, vol: 0.06,
                       attack: 0.010, curve: 1.4, lpCoef: 0.5))
        }
    }

    func extraLife() {
        for (i, f) in [392.00, 493.88, 587.33, 783.99, 587.33, 783.99].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.07, dur: 0.12, f0: f, f1: f, vol: 0.13,
                       attack: 0.006, lpCoef: 0.24))
        }
    }

    func menuMove() {
        play(Voice(active: true, wave: .sine, dur: 0.045, f0: 520, f1: 580, vol: 0.08, attack: 0.004, lpCoef: 0.5))
    }

    func menuSelect() {
        play(Voice(active: true, wave: .triangle, dur: 0.055, f0: 440, f1: 440, vol: 0.10, attack: 0.004, lpCoef: 0.24))
        play(Voice(active: true, wave: .triangle, delay: 0.05, dur: 0.095, f0: 660, f1: 660, vol: 0.10, attack: 0.004, lpCoef: 0.24))
    }

    // MARK: Render (audio thread)

    private func render(frames: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 2,
              let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }

        lock.withLock {
            for v in pending {
                if let i = voices.firstIndex(where: { !$0.active }) { voices[i] = v }
            }
            pending.removeAll(keepingCapacity: true)
            if let ps = pendingSong {
                song = ps.0
                songLoop = ps.1
                songStep = 0
                stepClock = 0
                for i in musicVoices.indices { musicVoices[i].gate = false }
                pendingSong = nil
            }
        }

        let dt = 1.0 / sampleRate
        let muted = masterMuted
        let thrustTarget = muted ? 0 : thrustLevel
        let humTarget = (!muted && shieldOn) ? 1.0 : 0.0
        let beamTarget = (!muted && tractorOn) ? 1.0 : 0.0
        let alarmTarget = (!muted && alarmOn) ? 1.0 : 0.0
        let flowTarget = (!muted && fuelFlowOn) ? 1.0 : 0.0
        let musicVol = muted ? 0 : musicVolume

        for n in 0..<frames {
            var outL = 0.0, outR = 0.0

            // One-shot voices
            for i in voices.indices where voices[i].active {
                var v = voices[i]
                if v.delay > 0 {
                    v.delay -= dt
                    voices[i] = v
                    continue
                }
                let x = v.t / v.dur
                if x >= 1 {
                    v.active = false
                    voices[i] = v
                    continue
                }
                var f = v.f0 * pow(v.f1 / v.f0, x)
                if v.vib > 0 { f *= 1 + v.vib * sin(v.t * v.vibRate * 2 * .pi) }
                var s: Double
                switch v.wave {
                case .square:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = polyBlepSquare(phase: v.phase, inc: f * dt, duty: v.duty)
                case .triangle:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= floor(v.phase) }
                    s = 4.0 * abs(v.phase - 0.5) - 1.0
                case .sine:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= floor(v.phase) }
                    s = sin(v.phase * 2.0 * .pi)
                case .noise, .periodic:
                    v.phase += f * dt
                    while v.phase >= 1 {
                        v.phase -= 1
                        let fb: UInt16
                        if v.wave == .noise {
                            fb = (v.lfsr ^ (v.lfsr >> 1)) & 1
                        } else {
                            fb = v.lfsr & 1
                        }
                        v.lfsr = (v.lfsr >> 1) | (fb << 14)
                        if v.wave == .periodic && v.lfsr == 0 { v.lfsr = 0x4000 }
                        v.noiseOut = (v.lfsr & 1) == 1 ? 1 : -1
                    }
                    s = v.noiseOut
                }
                v.lp += (s - v.lp) * v.lpCoef
                let env = min(1, v.t / v.attack) * pow(1 - x, v.curve)
                let amp = v.lp * env * v.vol
                outL += amp * (1 - max(0, v.pan))
                outR += amp * (1 + min(0, v.pan))
                v.t += dt
                voices[i] = v
            }

            // Engine roar: filtered LFSR noise whose clock follows the throttle
            thrustSmooth += (thrustTarget - thrustSmooth) * 0.0008
            if thrustSmooth > 0.002 {
                thrustAcc += (1800 + 5200 * thrustSmooth) * dt
                while thrustAcc >= 1 {
                    thrustAcc -= 1
                    let fb = (thrustLfsr ^ (thrustLfsr >> 1)) & 1
                    thrustLfsr = (thrustLfsr >> 1) | (fb << 14)
                    thrustBit = (thrustLfsr & 1) == 1 ? 1 : -1
                }
                thrustLp += (thrustBit - thrustLp) * 0.12
                thrustLp2 += (thrustLp - thrustLp2) * 0.2
                let s = thrustLp2 * 0.38 * thrustSmooth
                outL += s
                outR += s
            }

            // Shield hum: low square with fast vibrato
            humLevel += (humTarget - humLevel) * 0.002
            if humLevel > 0.001 {
                let f = 98 * (1 + 0.04 * sin(humPhase * 0.09))
                humPhase += f * dt
                let ph = humPhase - floor(humPhase)
                let s = polyBlepSquare(phase: ph, inc: f * dt, duty: 0.5) * 0.07 * humLevel
                outL += s
                outR += s
            }

            // Diving alien swoop hum: warm filtered triangle warble
            beamLevel += (beamTarget - beamLevel) * 0.003
            if beamLevel > 0.001 {
                let f = 250 + 55 * sin(beamPhase * 0.0035)
                beamPhase += f * dt
                let ph = beamPhase - floor(beamPhase)
                let s = (4.0 * abs(ph - 0.5) - 1.0) * 0.032 * beamLevel
                outL += s
                outR += s
            }

            // Fuel flow: bubbling arpeggio
            flowLevel += (flowTarget - flowLevel) * 0.003
            if flowLevel > 0.001 {
                let step = Int(alarmT * 24) % 4
                let f = [660.0, 880.0, 990.0, 1320.0][step]
                flowPhase += f * dt
                let ph = flowPhase - floor(flowPhase)
                let s = polyBlepSquare(phase: ph, inc: f * dt, duty: 0.125) * 0.035 * flowLevel
                outL += s
                outR += s
            }

            // Meltdown siren: two-tone
            alarmT += dt
            alarmLevel += (alarmTarget - alarmLevel) * 0.002
            if alarmLevel > 0.001 {
                let f = Int(alarmT * 3.2) % 2 == 0 ? 740.0 : 554.0
                alarmPhase += f * dt
                let ph = alarmPhase - floor(alarmPhase)
                let s = polyBlepSquare(phase: ph, inc: f * dt, duty: 0.5) * 0.06 * alarmLevel
                outL += s
                outR += s
            }

            // Music
            if let song {
                stepClock += dt
                if stepClock >= song.stepDuration {
                    stepClock -= song.stepDuration
                    advanceSong(song)
                }
                for i in musicVoices.indices {
                    let s = musicVoices[i].sample(dt: dt) * musicVol
                    outL += s * (1 - max(0, musicVoices[i].pan))
                    outR += s * (1 + min(0, musicVoices[i].pan))
                }
            }

            l[n] = Float(tanh(outL * 1.1))
            r[n] = Float(tanh(outR * 1.1))
        }
    }

    private func advanceSong(_ s: Song) {
        songStep += 1
        if songStep >= s.length {
            if songLoop {
                songStep = 0
            } else {
                song = nil
                for i in musicVoices.indices { musicVoices[i].gate = false }
                return
            }
        }
        for (ch, track) in s.tracks.enumerated() where ch < musicVoices.count {
            let note = track[songStep % track.count]
            if note > 0 {
                musicVoices[ch].trigger(midi: note, config: s.voices[ch])
            } else if note == 0 {
                musicVoices[ch].gate = false
            }
        }
    }

    func startSong(_ s: Song?, loop: Bool) { playSong(s, loop: loop) }

    @inline(__always)
    private func polyBlepSquare(phase: Double, inc: Double, duty: Double) -> Double {
        var v = phase < duty ? 1.0 : -1.0
        v += polyBlep(phase, inc)
        var p2 = phase - duty
        if p2 < 0 { p2 += 1 }
        v -= polyBlep(p2, inc)
        return v
    }

    @inline(__always)
    private func polyBlep(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }
}

// MARK: - Music

struct VoiceConfig {
    var wave: AudioEngine.Wave
    var duty: Double
    var volume: Double
    var decay: Double     // seconds to fall to the sustain level
    var sustain: Double
    var release: Double
    var pan: Double
    var vibrato: Double = 0
    var lpCoef: Double = 0.25
}

struct MusicVoice {
    var gate = false
    var freq = 440.0
    var phase = 0.0
    var level = 0.0
    var t = 0.0
    var cfg = VoiceConfig(wave: .square, duty: 0.5, volume: 0, decay: 0.1, sustain: 0.5, release: 0.1, pan: 0)
    var lfsr: UInt16 = 0x4000
    var out = 1.0
    var lp = 0.0
    var pan: Double { cfg.pan }

    mutating func trigger(midi: Int, config: VoiceConfig) {
        cfg = config
        freq = 440 * pow(2, Double(midi - 69) / 12)
        gate = true
        t = 0
    }

    mutating func sample(dt: Double) -> Double {
        if gate {
            let target = t < cfg.decay ? 1 - (1 - cfg.sustain) * (t / cfg.decay) : cfg.sustain
            level += (target - level) * 0.02
        } else {
            level -= level * min(1, dt / max(0.005, cfg.release) * 4)
        }
        t += dt
        if level < 0.0005 { return 0 }
        var f = freq
        if cfg.vibrato > 0 && t > 0.15 { f *= 1 + cfg.vibrato * sin(t * 2 * .pi * 5.5) }
        phase += f * dt
        var s: Double
        switch cfg.wave {
        case .square:
            if phase >= 1 { phase -= floor(phase) }
            var v = phase < cfg.duty ? 1.0 : -1.0
            let inc = f * dt
            func blep(_ t: Double) -> Double {
                if t < inc { let x = t / inc; return x + x - x * x - 1 }
                if t > 1 - inc { let x = (t - 1) / inc; return x * x + x + x + 1 }
                return 0
            }
            v += blep(phase)
            var p2 = phase - cfg.duty
            if p2 < 0 { p2 += 1 }
            v -= blep(p2)
            s = v
        case .triangle:
            if phase >= 1 { phase -= floor(phase) }
            s = 4.0 * abs(phase - 0.5) - 1.0
        case .sine:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2.0 * .pi)
        case .noise, .periodic:
            while phase >= 1 {
                phase -= 1
                let fb = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (fb << 14)
                out = (lfsr & 1) == 1 ? 1 : -1
            }
            s = out
        }
        lp += (s - lp) * cfg.lpCoef
        return lp * level * cfg.volume
    }
}

struct Song {
    var stepDuration: Double
    var tracks: [[Int]]
    var voices: [VoiceConfig]
    var length: Int { tracks.map(\.count).max() ?? 0 }

    /// Parses a space-separated note list: "D5", "F#4", "Bb3", "-" holds, "." rests.
    static func parse(_ text: String) -> [Int] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "|" }).map { tok -> Int in
            if tok == "-" { return -1 }
            if tok == "." { return 0 }
            if tok == "x" { return 100 }   // percussion hit
            return midi(String(tok))
        }
    }

    static func midi(_ s: String) -> Int {
        let names: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var chars = Array(s)
        guard let base = names[chars.removeFirst()] else { return 0 }
        var semis = base
        if let c = chars.first, c == "#" { semis += 1; chars.removeFirst() } else if let c = chars.first, c == "b" { semis -= 1; chars.removeFirst() }
        let octave = Int(String(chars)) ?? 4
        return (octave + 1) * 12 + semis
    }

    // Warm, lower-pitched F-minor cosmic Galaxian theme with filtered triangle/sine voices.
    static let title: Song = {
        let lead = """
        F4 - - - Ab4 - G4 - F4 - - - C4 - - - | Db4 - - - F4 - Eb4 - Db4 - - - C4 - - - |
        Bb3 - - - Db4 - C4 - Bb3 - Ab3 - G3 - - - | Ab3 - - - C4 - Bb3 - Ab3 - G3 - F3 - - - |
        C5 - - - Bb4 - Ab4 - G4 - - - F4 - - - | Db5 - - - C5 - Bb4 - Ab4 - - - G4 - - - |
        F4 - G4 - Ab4 - Bb4 - C5 - - - E4 - - - | F4 - - - - - - - . . . . . . . . .
        """
        let bass = """
        F2 . C3 . F3 . C3 . F2 . C3 . F3 . C3 . | Db2 . Ab2 . Db3 . Ab2 . Db2 . Ab2 . Db3 . Ab2 . |
        Bb1 . F2 . Bb2 . F2 . Eb2 . Bb2 . Eb3 . Bb2 . | Ab1 . Eb2 . Ab2 . Eb2 . C2 . G2 . C3 . G2 . |
        F2 . C3 . F3 . C3 . Ab2 . Eb3 . Ab3 . Eb3 . | Db2 . Ab2 . Db3 . Ab2 . Eb2 . Bb2 . Eb3 . Bb2 . |
        Bb1 . F2 . Bb2 . F2 . C2 . G2 . C3 . G2 . | F2 . C3 . F2 . . . . . . . . . . . . .
        """
        let arp = """
        F3 Ab3 C4 Ab3 F3 Ab3 C4 Ab3 F3 Ab3 C4 Ab3 F3 Ab3 C4 Ab3 | Db3 F3 Ab3 F3 Db3 F3 Ab3 F3 Db3 F3 Ab3 F3 Db3 F3 Ab3 F3 |
        Bb2 Db3 F3 Db3 Bb2 Db3 F3 Db3 Eb3 G3 Bb3 G3 Eb3 G3 Bb3 G3 | Ab2 C3 Eb3 C3 Ab2 C3 Eb3 C3 C3 E3 G3 E3 C3 E3 G3 E3 |
        F3 Ab3 C4 Ab3 F3 Ab3 C4 Ab3 Ab3 C4 Eb4 C4 Ab3 C4 Eb4 C4 | Db3 F3 Ab3 F3 Db3 F3 Ab3 F3 Eb3 G3 Bb3 G3 Eb3 G3 Bb3 G3 |
        Bb2 Db3 F3 Db3 Bb2 Db3 F3 Db3 C3 E3 G3 E3 C3 E3 G3 E3 | F3 Ab3 C4 Ab3 F3 . . . . . . . . . . .
        """
        let drumBar = "x . . . . . x . . . x . . . . . |"
        let drums = String(repeating: drumBar + " ", count: 8)
        return Song(
            stepDuration: 60.0 / 96.0 / 4.0,
            tracks: [parse(lead), parse(bass), parse(arp), parse(drums).map { $0 == 100 ? 96 : $0 }],
            voices: [
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.14, decay: 0.45, sustain: 0.65, release: 0.22, pan: -0.14, vibrato: 0.006, lpCoef: 0.16),
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.12, decay: 0.15, sustain: 0.45, release: 0.08, pan: 0.1, lpCoef: 0.14),
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.06, decay: 0.10, sustain: 0.35, release: 0.07, pan: 0.3, lpCoef: 0.24),
                VoiceConfig(wave: .noise, duty: 0.5, volume: 0.04, decay: 0.07, sustain: 0.0, release: 0.04, pan: 0, lpCoef: 0.14)
            ])
    }()

    static let gameOver: Song = {
        let lead = "C4 - - Bb3 - - Ab3 - - G3 - - F3 - - - - - - - E3 - - - F3 - - - - - - - . . . ."
        let bass = "F2 - - - - - Db2 - - - - - C2 - - - - - - - C2 - - - F1 - - - - - - - . . . ."
        return Song(stepDuration: 60.0 / 92.0 / 4.0, tracks: [parse(lead), parse(bass)],
                    voices: [VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.15, decay: 0.3, sustain: 0.5, release: 0.25, pan: 0, lpCoef: 0.18),
                             VoiceConfig(wave: .sine, duty: 0.5, volume: 0.14, decay: 0.25, sustain: 0.5, release: 0.25, pan: 0, lpCoef: 0.35)])
    }()
}
