# Galaxian (macOS Native Edition)

A standalone, native macOS recreation of the 1979 Namco arcade classic **Galaxian**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Features

- **Authentic 1979 Namco Gameplay**:
  - **46-Alien Convoy Formation**: 2 Gold Flagships, 6 Red Escorts, 8 Purple Emissaries, and 30 Blue Drones swaying across a twinkling RGB starfield.
  - **Curved Dive-Bombing & Flagship Squadrons**: Solo outer-edge divers plus coordinated Flagship + 2 Red Escort V-formations.
  - **Authentic Scoring**: Formation `60/50/40/30` vs solo diving `150/100/80/60`; destroying both Red Escorts before the diving Flagship awards **`800 pts`** (1 escort = `300`, escorts alive = `200`) and briefly freezes alien firing!
  - **Single-Shot Precision & Final Swarm Frenzy**: Instant reload on impact/exit with loaded missile visible on the Galaxip nose; last ≤5 aliens wrap cleanly into relentless diving attacks.
  - **Bonus Galaxip & Namco Stage Flags**: Extra ship at `7,000 pts`, classic `10`-pennant & `1`-flag stage indicators, and persistent Top-8 3-initial high-score table (`~/Library/Application Support/Galaxian/highscores.json`).
- **Two-Pass Retina Metal Renderer**:
  - `1344×1536` `rgba16Float` HDR offscreen pipeline at up to 120 FPS with multi-ring phosphor bloom and three display modes (`G` or **View** menu): **Phosphor HD**, **Arcade CRT**, and **Pure Crisp**.
- **Native 48 kHz Stereo Namco-Inspired Audio**:
  - Real-time procedural synthesis with rhythmic convoy march hum (accelerating as aliens are cleared), stereo-panned FM dive swoop sirens, crisp laser zaps, LFSR explosions, and Stage Start / Extra Life fanfares.
- **Full Multi-Device Controls**:
  - **Mouse / Trackpad**: Direct 1:1 horizontal tracking of the Galaxip; Left or Right click (or hold) fires.
  - **Keyboard**: `Left`/`Right` or `A`/`D` move (`Shift` precision), `Space`/`Z`/`Up`/`W`/`Return` fire, `P`/`Esc` Pause, `G` Cycle Display Mode, `M` Mute, `F` Fullscreen.
  - **PS5 DualSense / DualShock 4 & Xbox Wireless (Bluetooth)**: Left/Right stick or D-pad to move; `Cross`/`A`, `R2`/`RT`, `R1`/`RB`, `Square`/`X`, or `L2`/`LT` to fire; `Options`/`Menu` to pause; plus `CoreHaptics` rumble and dynamic DualSense lightbar colors.

## Building & Running

```zsh
./bundle_app.sh
open "Galaxian.app"
```

### Run Unit Tests
```zsh
swift test
```
