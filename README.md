# Galaxian — v1.7

Inspired by the arcade classic and BBC Model B *Galaxians*, restored as a deep-space formation shooter for macOS in the spirit of the 8-bit home-micro and coin-op shooters of the early 1980s and built to modern standards: Retina Metal rendering with HDR bloom, a deep-space cosmic nebula and planetary horizon, particle effects, haptics and full controller support.

Pilot the Galaxip starfighter across deep space while an alien swarm of 38 spacecraft sways above you. Aliens peel away one by one, and in escorted Flagship packs, to dive at you. Every wave you clear advances deeper through the galaxy.

The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in sharp
**Hi-Res** or as a **BBC Micro** picture.

## Gallery

| Title page | Wave 1 — Orion Sector (Hi-Res) |
|---|---|
| ![Title page](docs/00_title.png) | ![Wave 1 — Orion Sector (Hi-Res)](docs/02_dive1.png) |
| **BBC Micro title page** | **Scoring (F7)** |
| ![BBC Micro title page](docs/10_title_micro.png) | ![Scoring (F7)](docs/05_scoring.png) |
| **A Flagship squadron dives (Hi-Res)** | **The same moment on the BBC Micro** |
| ![A Flagship squadron dives (Hi-Res)](docs/03_squadron.png) | ![The same moment on the BBC Micro](docs/11_micro.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.7** | Click to start with the mouse (this code) | `Galaxian-v1.7-macOS-arm64.dmg`, `Galaxian-v1.7-macOS-arm64.zip` |
| **v1.6** | A clean start | `Galaxian-v1.6-macOS-arm64.dmg`, `Galaxian-v1.6-macOS-arm64.zip` |
| **v1.5** | Remembered display | `Galaxian-v1.5-macOS-arm64.dmg`, `Galaxian-v1.5-macOS-arm64.zip` |
| **v1.4** | Controller pause and low-battery warning | `Galaxian-v1.4-macOS-arm64.dmg`, `Galaxian-v1.4-macOS-arm64.zip` |
| **v1.3** | The BBC frame and function-key strip | `Galaxian-v1.3-macOS-arm64.dmg`, `Galaxian-v1.3-macOS-arm64.zip` |
| **v1.2** | Deep-space restoration | `Galaxian-v1.2-macOS-arm64.dmg`, `Galaxian-v1.2-macOS-arm64.zip` |
| **v1.1** | Deep-sea edition | `Galaxian-v1.1-macOS-arm64.dmg`, `Galaxian-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Galaxian-v1.0-macOS-arm64.dmg`, `Galaxian-v1.0-macOS-arm64.zip` |

1. Download `Galaxian-v1.7-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Galaxian/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Galaxian** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Galaxian.app` in Terminal.

## What's New in v1.7

- **Click to start**: with MOUSE chosen on `F8`, a click on the picture now starts the game, and closes the High scores, Controls and Scoring pages. The title page says so. With KEYS or JOYSTICK, a click still does nothing.

## What Was New in v1.6

- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.5

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.4

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.

## What Was New in v1.3

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys. The window is
  1024 × 832 and keeps its shape when resized, with black bars round it. The side panels, the grid and the in-game
  menus have gone.
- **Score line and lives**: SCORE, HIGH and WAVE along the top of the picture, spare Galaxips along the bottom left
  (and the sector's name bottom right in Hi-Res).
- **Function keys**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** High scores, **F6** Controls,
  **F7** Scoring, **F8** Control, **F10** Full screen, **F11** Title, **F12** Hi-Res on/off. Keys that can't be used are
  dimmed; a key that is on is blue. Click them on the strip or press them on the keyboard.
- **F8 chooses the control: KEYS, MOUSE or JOYSTICK**. Keyboard only to start with; the choice is remembered. Change it on
  the title page or when paused. The mouse and a controller only play when chosen.
- **The pointer always stays visible**, and a click never starts a game: Space, Return or F1 do.
- **A new title page** (logo, PRESS SPACE OR F1 TO PLAY, the top three scores), **High scores**, **Controls** and **Scoring**
  pages on F5, F6 and F7, and a plain **PAUSED** screen.
- **A period BBC Micro title**: in the BBC Micro picture the title page has a blocky yellow-and-red GALAXIAN built from
  8 × 8 character cells in MODE 2 colours, with its text in the BBC font.
- **Two pictures, not three**: the Arcade CRT mode has gone; F12 switches between Hi-Res and the BBC Micro picture.
- **Fixed**: page backgrounds are solid (rectangles no longer fade at their edges), and the streaks behind the title logo
  have gone.
- **Smaller screenshots** in this README and the user guide.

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
- **Renderer** (Metal, everything drawn in code, in a fixed **4:3 picture** over the function-key strip):
  - Deep-space cosmic nebula, distant planetary horizon and multi-layer scrolling starfield in **Hi-Res**.
  - Thruster exhaust, laser bolts, alien glows and metallic debris bursts all light the scene.
  - HDR bloom with ACES tone mapping.
  - Two pictures (`F12`): **Hi-Res**, and **BBC Micro** (authentic crisp 8-bit pixel sprites on jet-black space, the BBC
    font and a blocky MODE 2 title).
- **Art**: authentic 16×16 8-bit space sprites for **BBC Micro**, alongside multi-layered Hi-Res space artwork, each with a
  two-frame animation cycle and directional banking during dives.
- **Sound**: a real-time synthesiser (warm filtered triangle, sine, square waves and LFSR noise) with reverb. It plays
  lower-pitched, warmer title and game-over themes, low diving swoop hums, crisp laser fire and space explosions.
- **High scores**: top 8 with initials, on the title page (top three) and the F5 page, saved to `~/Library/Application Support/Galaxian/highscores.json`.

## Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or
**JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` (`Shift` for fine moves) | The Galaxip follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J`, `↑` or `Return` | Click (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `F2`, `Esc` or `P` | | Options | Menu |

One laser bolt can be in flight at a time. Space, Return or F1 start a game. With MOUSE chosen, so does a click on the picture; with KEYS or JOYSTICK, a click never does.

The function keys (press them, or click them on the strip):

| Key | What | Key | What |
|---|---|---|---|
| `F1` | Play (Resume when paused) | `F7` | Scoring page (title page) |
| `F2` | Pause | `F8` | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| `F3` | Sound on/off | `F9` | Not used |
| `F4` | Music on/off | `F10` | Full screen (also `⌃⌘F`) |
| `F5` | High scores page (title page) | `F11` | Back to the title page |
| `F6` | Controls page (title page) | `F12` | Hi-Res on/off (off is the BBC Micro picture) |

Keys that can't be used are dimmed; a key that is on is blue.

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
./package_release.sh 1.7
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Sources/GalaxianCore/GameEngine.swift` | Alien swarm, sway, dives and squadrons, shots, respawn safety, scoring, waves |
| `Sources/GalaxianApp/Renderer.swift`, `Shaders.swift` | Metal pipeline (picture and strip), deep-space backdrop and retro shaders |
| `Sources/GalaxianApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | 8-bit & HD procedural sprite art, glyphs, app icon |
| `Sources/GalaxianApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, F5-F7 pages, score line, HUD, particles, sector palettes |
| `Sources/GalaxianApp/BBCFrame.swift`, `BBCTitle.swift` | The 4:3 picture and function-key strip; the BBC Micro block title |
| `Sources/GalaxianApp/Audio.swift` | Synthesiser, warm music and space SFX |
| `Sources/GalaxianApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was the initial edition. v1.1 explored a deep-sea variant. v1.2 restores the classic deep-space Galaxian
theme with an authentic 8-bit sprite set for **BBC Micro** and **Arcade CRT**, **Modern HD** space visuals, a matching space
App Icon, lower-pitched warmer music and space SFX, and safe post-death regeneration. v1.3 puts the game in the BBC frame: a
fixed 4:3 picture over a strip of red function keys, two pictures (Hi-Res and BBC Micro; the Arcade CRT mode has gone), a
choice of keys, mouse or joystick on F8, and a new title page with a period BBC Micro title.
