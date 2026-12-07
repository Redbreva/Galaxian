# Galaxian — v1.2

Inspired by the arcade classic and BBC Model B *Galaxians*, restored as a deep-space formation shooter for macOS in the spirit of the 8-bit home-micro and coin-op shooters of the early 1980s and built to modern standards: Retina Metal rendering with HDR bloom, a deep-space cosmic nebula and planetary horizon, particle effects, haptics and full controller support.

Pilot the Galaxip starfighter across deep space while an alien swarm of 38 spacecraft sways above you. Aliens peel away one by one, and in escorted Flagship packs, to dive at you. Every wave you clear advances deeper through the galaxy.

## Gallery

| Title screen (Modern HD) | Wave 1 — Orion Sector (Modern HD) |
|---|---|
| ![Title screen (Modern HD)](docs/00_title.png) | ![Wave 1 — Orion Sector (Modern HD)](docs/02_dive1.png) |
| Arcade CRT mode (8-bit sprites) | BBC Micro mode (8-bit sprites) |
| ![Arcade CRT mode (8-bit sprites)](docs/10_crt.png) | ![BBC Micro mode (8-bit sprites)](docs/11_micro.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.2** | Current version (deep-space restoration) | `Galaxian-v1.2-macOS-arm64.dmg`, `Galaxian-v1.2-macOS-arm64.zip` |
| **v1.1** | Deep-sea edition | `Galaxian-v1.1-macOS-arm64.dmg`, `Galaxian-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Galaxian-v1.0-macOS-arm64.dmg`, `Galaxian-v1.0-macOS-arm64.zip` |

1. Download `Galaxian-v1.2-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Galaxian/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Galaxian** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Galaxian.app` in Terminal.

## Key Features

- **An alien swarm of 38 spacecraft**:

  | Alien | In formation / diving | Notes |
  |---|---|---|
  | **Blue Drones** | 25 / 50 | Winged frontline swarm drones |
  | **Purple Raiders** | 35 / 75 | Antenna-crested mid-row raiders |
  | **Red Escorts** | 50 / 110 | Winged escorts that dive alongside the Flagships |
  | **Flagships** | 70 / 180 | Golden command cruisers that dive with up to two Red Escorts |

  Shoot a Flagship's Red Escorts first and she is worth 250, 400 or 1,000 points. Destroying a Flagship briefly stuns the
  swarm, pausing enemy fire.
- **Waves & Sectors**: clearing all 38 aliens advances to the next wave across four deep-space sectors: **Orion Sector**,
  **Vega Nebula**, **Cygnus Drift** and **Andromeda Rift**. An extra Galaxip arrives at 8,000 points.
- **Safe Respawn**: losing a life clears active enemy projectiles, waits for any low diving aliens to clear or peel back into
  formation, and grants a temporary respawn shield so you are never regenerated directly under an unavoidable hit.
- **Renderer** (Metal, everything drawn in code):
  - Deep-space cosmic nebula, distant planetary horizon and multi-layer scrolling starfield in **Modern HD**.
  - Thruster exhaust, laser bolts, alien glows and metallic debris bursts all light the scene.
  - HDR bloom with ACES tone mapping.
  - Three display modes (`G`): **Modern HD**, **Arcade CRT** (authentic 8-bit pixel sprites with CRT scanlines, phosphor grille
    and screen curvature) and **BBC Micro** (authentic crisp 8-bit pixel sprites on jet-black space).
- **Art**: authentic 16×16 8-bit space sprites for **BBC Micro** and **Arcade CRT**, alongside multi-layered Hi-Res space artwork
  for **Modern HD**, each with a two-frame animation cycle and directional banking during dives.
- **Sound**: a real-time synthesiser (warm filtered triangle, sine, square waves and LFSR noise) with reverb. It plays
  lower-pitched, warmer title and game-over themes, low diving swoop hums, crisp laser fire and space explosions.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Galaxian/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` (`Shift` for fine moves) | The Galaxip follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J`, `↑` or `Return` | Click (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `Esc` or `P` | | Options | Menu |

One laser bolt can be in flight at a time. Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

## User Guide

The illustrated user guide, `Galaxian_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Galaxian_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Galaxian` (`GALAXIAN_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Galaxian/Galaxian.app
```

Run the tests (swarm make-up, formation vs diving scores, Flagship squadron bonuses and stunned swarm, single-shot rule,
dives returning to formation, extra Galaxip, hits on the Galaxip and safe post-death respawn, clearing a wave, high scores):

```zsh
./run_tests.sh
```

Render the screenshot set without opening a window:

```zsh
~/Developer/Builds/Galaxian/.build/release/GalaxianApp --snapshot ~/Developer/Builds/Galaxian/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Galaxian/dist/`):

```zsh
./package_release.sh 1.2
```

## Project Structure

| Path | What |
|---|---|
| `Sources/GalaxianCore/GameEngine.swift` | Alien swarm, sway, dives and squadrons, shots, respawn safety, scoring, waves |
| `Sources/GalaxianApp/Renderer.swift`, `Shaders.swift` | Metal pipeline, deep-space backdrop and CRT/retro shaders |
| `Sources/GalaxianApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | 8-bit & HD procedural sprite art, glyphs, app icon |
| `Sources/GalaxianApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles, sector palettes |
| `Sources/GalaxianApp/Audio.swift` | Synthesiser, warm music and space SFX |
| `Sources/GalaxianApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was the initial edition. v1.1 explored a deep-sea variant. v1.2 restores the classic deep-space Galaxian
theme with an authentic 8-bit sprite set for **BBC Micro** and **Arcade CRT**, **Modern HD** space visuals, a matching space
App Icon, lower-pitched warmer music and space SFX, and safe post-death regeneration.
