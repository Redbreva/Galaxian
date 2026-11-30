# ABYSSWARD

Based on the BBC Model B space blaster game called Galaxians, but re-imagined as a deep-sea formation shooter for macOS, in the spirit of the 8-bit home-micro and arcade shooters
of the early 1980s but built to current standards: Retina Metal rendering with HDR bloom, a procedural abyss
with light shafts, marine snow and rising bubbles, particle effects, haptics and full controller support.

Pilot an armoured diving craft along a trench floor while a school of bioluminescent creatures sways above you.
They peel away one by one, and in escorted packs, to dive at you. Every school you clear takes you deeper.

![Title](docs/00_title.png)
![A school of the deep](docs/02_dive1.png)

## Features

- **An original school of 38 creatures**:

  | Creature | In school / diving | Notes |
  |---|---|---|
  | **Glassfins** | 25 / 50 | Translucent shoaling fish |
  | **Siphon jellies** | 35 / 75 | Ribbed bells trailing tentacles |
  | **Barbjaws** | 50 / 110 | Needle-toothed hunters that escort the matriarchs |
  | **Matriarchs** | 70 / 180 | Lure-bearing queens that dive with up to two barbjaws |

  Shoot a matriarch's escorts first and she's worth 250, 400 or 1,000. Losing her stuns the school, so it
  stops firing for a moment.
- **Depth**: each cleared school takes you 450 m deeper. The water darkens and the light shafts fade.
  The school's colours shift through four depth bands: Twilight Shelf, Midnight Reef, Abyssal Plain and
  Hadal Trench. A spare diver comes at 8,000.
- **Renderer** (Metal, everything drawn in code):
  - Water lit from far above, slanting light shafts and caustics.
  - Rock spires and kelp on the trench floor, marine snow and bubble columns.
  - The diver's floodlights, harpoon pulses, lures and bursts all light the water.
  - HDR bloom with ACES tone mapping.
  - Three display modes (`G`): **Modern HD**, **Arcade CRT** and **8-Colour Micro**.
- **Art**: the diver, glassfins, siphon jellies, barbjaws and matriarchs are original designs drawn with Core
  Graphics, each with a glow mask and a two-frame swim cycle. When diving, creatures turn to face their
  direction of travel.
- **Sound**: a real-time chip synthesiser (square waves and LFSR noise) with filtering and reverb. It plays
  sonar pulses, muffled bubbling bursts, hull-breach implosions, sonar pings at each new depth, an original
  title theme and jingles.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Abyssward/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` (`Shift` for fine moves) | The diver follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J`, `↑` or `Return` | Click (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `Esc` or `P` | | Options | Menu |

One harpoon pulse can be in the water at a time. Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

## Building and running

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open Abyssward.app
```

Run the tests (school make-up, school vs diving scores, matriarch squadron bonuses and the stunned school,
the single-pulse rule, dives returning to the school, spare diver, hits on the diver, clearing a school,
high scores):

```zsh
swift test
```

Render the screenshot set without opening a window:

```zsh
.build/release/AbysswardApp --snapshot snapshots
```

Make release packages (DMG, zip, checksums in `dist/`):

```zsh
./package_release.sh 2.0
```

## Layout

| Path | What |
|---|---|
| `Sources/AbysswardCore/GameEngine.swift` | The school, sway, dives and squadrons, shots, scoring, stages |
| `Sources/AbysswardApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the abyss shader |
| `Sources/AbysswardApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/AbysswardApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles, depth palettes |
| `Sources/AbysswardApp/Audio.swift` | Chip synthesiser and music |
| `Sources/AbysswardApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was a recreation of an arcade game. v2.0 reworks it into ABYSSWARD. The formation
engine is kept, but the name, setting, creatures, art, school make-up, scoring, sound and music are all new.
