---
title: Galaxian
subtitle: A deep-space arcade formation shooter for macOS, version 1.3
cover: ../00_title.png
cover_alt: Galaxian title page in Hi-Res
palette: 0F2052 1E4FA8 E8F0FE
---
A classic arcade and BBC Micro space shooter for macOS, in the spirit of the 8-bit home-micro and coin-op shooters of the early 1980s, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You pilot the Galaxip starfighter across deep space while an alien swarm of 38 spacecraft sways overhead, peeling away one by one, and in escorted Flagship squadrons, to dive at you. Every wave you clear advances through new sectors of the galaxy. The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in sharp **Hi-Res** or as a **BBC Micro** picture with authentic 8-bit pixel sprites.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![A Flagship squadron dives (Hi-Res)](../03_squadron.png) | ![The same moment on the BBC Micro](../11_micro.png) |
| ![Wave 1 — Orion Sector (Hi-Res)](../02_dive1.png) | ![Scoring page (F7)](../05_scoring.png) |

# The screen

The game fills a fixed 4:3 picture (1024 × 768) with a strip of twelve red BBC function keys under it. The window is 1024 × 832 and keeps its shape when you resize it or go full screen, with black bars round it.

- **The score line** runs along the top of the picture: **SCORE**, **HIGH** and **WAVE**.
- **Spare Galaxips** sit along the bottom left; in Hi-Res the sector's name is on the bottom right.
- **The function-key strip** shows what each key does now. Press the key on the keyboard or click it on the strip. A key that can't be used is dimmed; a key that is on (the page you are looking at, PLAYING, PAUSE, HI-RES) is blue.
- **The mouse pointer** always stays visible, and a click never starts a game.

# The title page

The title page shows the swarm, the GALAXIAN logo, **PRESS SPACE OR F1 TO PLAY** and the top three scores. Press **Space**, **Return** or **F1** to play. **F5** shows the whole high-score table, **F6** the controls and **F7** what each alien is worth; press the key again or **Esc** to close the page.

In the BBC Micro picture the title is a period one: a blocky yellow-and-red GALAXIAN built from 8 × 8 character cells in MODE 2 colours, with the page's text in the BBC font.

# Pausing

**F2**, **Esc** or **P** pauses the game and shows a plain **PAUSED** screen. **F2**, **Esc** or **F1** (RESUME) carries on; **F11** goes back to the title page. You can change the control with **F8** while paused.

# Features
- **An alien swarm of 38 spacecraft**:

| Alien | In formation / diving | Notes |
|---|---|---|
| **Blue Drones** | 25 / 50 | Winged frontline swarm drones |
| **Purple Raiders** | 35 / 75 | Antenna-crested mid-row raiders |
| **Red Escorts** | 50 / 110 | Winged escorts that dive alongside the Flagships |
| **Flagships** | 70 / 180 | Golden command cruisers that dive with up to two Red Escorts |
- Shoot a Flagship's Red Escorts first and she is worth 250, 400 or 1,000 points. Destroying a Flagship briefly stuns the swarm, pausing enemy fire.
- **Waves & Sectors**: clearing all 38 aliens advances to the next wave across four deep-space sectors — **Orion Sector**, **Vega Nebula**, **Cygnus Drift** and **Andromeda Rift**. An extra Galaxip is awarded at 8,000 points.
- **Safe Respawn**: losing a life clears active enemy projectiles, waits for any low diving aliens to clear or peel back into formation, and grants a temporary respawn shield so you are never regenerated directly under an unavoidable hit.
- **Renderer** (Metal, everything drawn in code):
  - Deep-space cosmic nebula, distant planetary horizon and multi-layer scrolling starfield in **Hi-Res**.
  - Thruster exhaust, laser bolts, alien glows and metallic debris bursts all light the scene.
  - HDR bloom with ACES tone mapping.
  - Two pictures (F12): **Hi-Res**, and **BBC Micro** (authentic crisp 8-bit pixel sprites over jet-black space, the BBC font and a blocky MODE 2 title).
- **Art**: authentic 16×16 8-bit space sprites for **BBC Micro**, alongside multi-layered Hi-Res space artwork, each with a two-frame animation cycle and directional banking during dives.
- **Sound**: a real-time synthesiser (warm filtered triangle, sine, square waves and LFSR noise) with reverb. It plays lower-pitched, warmer title and game-over themes, low diving swoop hums, crisp laser fire and space explosions.
- **High scores**: top 8 with initials, on the title page (top three) and the F5 page, saved to `~/Library/Application Support/Galaxian/highscores.json`.

# Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or **JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen. The keyboard always works.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Move | ← / → or A / D (Shift for fine moves) | The Galaxip follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | Space, Z, J, ↑ or Return | Click (or Force Click) | ✕, □, R2, R1 or L2 | A, X, RT, RB or LT |
| Pause | F2, Esc or P |  | Options | Menu |

One laser bolt can be in flight at a time. Space, Return or F1 start a game; a click never does.

# Function keys

| Key | What | Key | What |
|---|---|---|---|
| F1 | Play (Resume when paused) | F7 | Scoring page (title page) |
| F2 | Pause | F8 | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| F3 | Sound on/off | F9 | Not used |
| F4 | Music on/off | F10 | Full screen (also ⌃⌘F) |
| F5 | High scores page (title page) | F11 | Back to the title page |
| F6 | Controls page (title page) | F12 | Hi-Res on/off (off is the BBC Micro picture) |

Keys that can't be used are dimmed; a key that is on is blue.

# Installing a release
1. Download `Galaxian-v1.3-macOS-arm64.dmg` (or the `.zip`) from the [Releases](https://github.com/Redbreva/Galaxian/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Galaxian** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Galaxian.app` in Terminal.

# Building and running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Galaxian` (`GALAXIAN_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```
./bundle_app.sh
open ~/Developer/Builds/Galaxian/Galaxian.app
```

Run the unit tests (swarm make-up, formation vs diving scores, Flagship squadron bonuses and stunned swarm, single-shot rule, dives returning to formation, extra Galaxip, hits on the Galaxip and safe post-death respawn, clearing a wave, high scores):

```
./run_tests.sh
```

Render the screenshot set without opening a window:

```
~/Developer/Builds/Galaxian/.build/release/GalaxianApp --snapshot ~/Developer/Builds/Galaxian/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Galaxian/dist/`):

```
./package_release.sh 1.3
```

\pagebreak

# Layout

| Path | What |
|---|---|
| `Sources/GalaxianCore/GameEngine.swift` | Alien swarm, sway, dives and squadrons, shots, respawn safety, scoring, waves |
| `Sources/GalaxianApp/Renderer.swift`, `Shaders.swift` | Metal pipeline (picture and strip), deep-space backdrop and retro shaders |
| `Sources/GalaxianApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | 8-bit & HD procedural sprite art, glyphs, app icon |
| `Sources/GalaxianApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, F5-F7 pages, score line, HUD, particles, sector palettes |
| `Sources/GalaxianApp/BBCFrame.swift`, `BBCTitle.swift` | The 4:3 picture and function-key strip; the BBC Micro block title |
| `Sources/GalaxianApp/Audio.swift` | Synthesiser, warm music and space SFX |
| `Sources/GalaxianApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

# History

v1.0 of this repository was the initial edition. v1.1 explored a deep-sea variant. v1.2 restores the classic deep-space Galaxian theme with an authentic 8-bit sprite set for **BBC Micro** and **Arcade CRT**, **Modern HD** space visuals, a matching space App Icon, lower-pitched warmer music and space SFX, and safe post-death regeneration. v1.3 puts the game in the BBC frame: a fixed 4:3 picture over a strip of red function keys, two pictures (Hi-Res and BBC Micro; the Arcade CRT mode has gone), a choice of keys, mouse or joystick on F8, and a new title page with a period BBC Micro title.
