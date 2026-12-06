# Galaxian — v1.1

Based on the BBC Model B space blaster game called Galaxians, but re-imagined as a deep-sea formation shooter for macOS, in the spirit of the 8-bit home-micro and arcade shooters
of the early 1980s but built to current standards: Retina Metal rendering with HDR bloom, a procedural abyss
with light shafts, marine snow and rising bubbles, particle effects, haptics and full controller support.

Pilot an armoured diving craft along a trench floor while a school of bioluminescent creatures sways above you.
They peel away one by one, and in escorted packs, to dive at you. Every school you clear takes you deeper.

## Gallery

| Title screen | A school of the deep |
|---|---|
| ![Title screen](docs/00_title.png) | ![A school of the deep](docs/02_dive1.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.1** | Current version (this code) | `Galaxian-v1.1-macOS-arm64.dmg`, `Galaxian-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Galaxian-v1.0-macOS-arm64.dmg`, `Galaxian-v1.0-macOS-arm64.zip` |

1. Download `Galaxian-v1.1-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Galaxian/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Galaxian** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Galaxian.app` in Terminal.

## Key Features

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
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Galaxian/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` (`Shift` for fine moves) | The diver follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J`, `↑` or `Return` | Click (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `Esc` or `P` | | Options | Menu |

One harpoon pulse can be in the water at a time. Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

## User Guide

The illustrated user guide, `Galaxian_UserGuide.pdf`, is packed beside the app in the release downloads (from the next release on).

It is built from `docs/guide/Galaxian_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Galaxian` (`GALAXIAN_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Galaxian/Galaxian.app
```

Run the tests (school make-up, school vs diving scores, matriarch squadron bonuses and the stunned school,
the single-pulse rule, dives returning to the school, spare diver, hits on the diver, clearing a school,
high scores):

```zsh
./run_tests.sh
```

Render the screenshot set without opening a window:

```zsh
~/Developer/Builds/Galaxian/.build/release/GalaxianApp --snapshot ~/Developer/Builds/Galaxian/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Galaxian/dist/`):

```zsh
./package_release.sh 1.1
```

## Project Structure

| Path | What |
|---|---|
| `Sources/GalaxianCore/GameEngine.swift` | The school, sway, dives and squadrons, shots, scoring, stages |
| `Sources/GalaxianApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the abyss shader |
| `Sources/GalaxianApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/GalaxianApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles, depth palettes |
| `Sources/GalaxianApp/Audio.swift` | Chip synthesiser and music |
| `Sources/GalaxianApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was the initial edition. v1.1 reworks the deep-sea art, Metal lighting,
creatures, scoring, sound and music while keeping the formation engine.
