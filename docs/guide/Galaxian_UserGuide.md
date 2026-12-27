---
title: Galaxian
subtitle: macOS Native Edition — Version 1.7
cover: ../03_squadron.png
cover_alt: Galaxian Flagship squadron diving in Hi-Res
palette: 0F2052 1E4FA8 E8F0FE
---
Pilot the **Galaxip** starfighter across deep space against a swaying alien swarm of 38 spacecraft that peel away individually — and in escorted Flagship squadrons — to dive straight at you.

Play in sharp **2027 Hi-Res** with cosmic nebulas, planetary horizons, and dynamic HDR lighting, or switch live (**F12**) to the authentic **BBC Micro** 8-bit pixel picture. Supports keyboard, mouse, and DualSense / Xbox game controllers.

# Background

In the tradition of Namco's 1979 arcade coin-op and classic early-1980s BBC Micro formation shooters, **Galaxian** pairs crisp one-shot discipline with tense diving formations. Timing your shots to destroy a Flagship's red escorts before taking out the flagship itself yields huge bonus points and briefly stuns the swarm.

This native macOS edition wraps fast, responsive deep-space combat inside the collection's standard BBC function-key frame, with four galactic sectors, warmer stereo audio, safe post-death respawns, and instant live mode switching.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![A Flagship squadron dives (Hi-Res)](../03_squadron.png) | ![The same moment on the BBC Micro](../11_micro.png) |
| ![Wave 1 — Orion Sector (Hi-Res)](../02_dive1.png) | ![Scoring page (F7)](../05_scoring.png) |

# How to Play

- **Goal:** Clear all **38 aliens** in each wave to advance across four deep-space sectors: *Orion Sector*, *Vega Nebula*, *Cygnus Drift*, and *Andromeda Rift*.
- **One Shot at a Time:** Only a single laser bolt can be in flight at once — make every shot count.
- **Escorted Flagships:** Shoot a Flagship's Red Escorts first and the Flagship is worth **250, 400, or 1,000 points**. Destroying a Flagship briefly stuns the swarm, halting enemy fire.
- **Safe Respawn & Extra Lives:** Earn an extra Galaxip at **8,000 points**. After losing a ship, incoming shots clear, low divers peel back into formation, and a short shield protects you as you re-enter.

## Aliens & Scoring

| Alien | Formation / Diving | Notes |
|---|---|---|
| **Blue Drones** | 25 / 50 | Winged frontline swarm drones |
| **Purple Raiders** | 35 / 75 | Antenna-crested mid-row raiders |
| **Red Escorts** | 50 / 110 | Winged escorts diving alongside the Flagships |
| **Flagships** | 70 / 180 | Golden command cruisers (up to 1,000 pts with escorts cleared) |

# The Screen & Function Keys

The game fills a fixed **4:3 picture (1024 × 768)** above a strip of twelve red BBC function keys, inside an aspect-locked window that letterboxes cleanly in full screen.

- **Top bar:** your **SCORE** (left), the **HIGH** score (centre), and the current **WAVE** (right).
- **Bottom bar:** spare Galaxips (left) and the current sector name in Hi-Res (right).
- **Function-key strip:** press a function key or click it directly. Blue keys are active; dimmed keys are unavailable right now. The arrow cursor always stays visible. Clicking the picture starts a game only when **MOUSE** is chosen with F8.

## Function Keys

| Key | What It Does |
|---|---|
| F1 | **PLAY** from the title screen; **RESUME** when paused |
| F2 | **PAUSE** and resume gameplay |
| F3 | **SOUND** effects on / off (also **M**) |
| F4 | **MUSIC** on / off |
| F5 | **HI-SCORES:** view the top 8 scores (title screen) |
| F6 | **CONTROLS:** view keyboard, mouse, and controller bindings (title screen) |
| F7 | **SCORING:** view alien values and rules (title screen) |
| F8 | **CONTROL:** switch between **KEYS**, **MOUSE**, and **JOYSTICK** (title screen or paused) |
| F9 | Not used |
| F10 | **FULLSCRN:** toggle full screen (also **⌃⌘F**) |
| F11 | **END GAME / TITLE:** end the current run and return to the title screen |
| F12 | **HI-RES:** switch live between **2027 Hi-Res** and **BBC Micro** modes (also **G**) |

# Controls & Game Controllers

The keyboard always works. When on the title screen or paused, press **F8** to choose **KEYS**, **MOUSE**, or **JOYSTICK** (DualSense / Xbox). Your choice is remembered between runs. If a controller disconnects or runs flat mid-game, **Galaxian pauses automatically** — reconnect to resume on controller, or keep playing on keyboard. A non-blocking low-battery banner appears when charge drops to **20% or below**. You can also pause or end a game from the **Game** menu in the macOS menu bar.

| Action | Keyboard | Mouse / Trackpad (F8 MOUSE) | DualSense / Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Start | Space, Return, or F1 | Click the picture | ✕ / A |
| Move | ← / → or A / D (Shift for fine moves) | Galaxip follows the pointer | Left stick or D-pad |
| Fire (hold to repeat) | Space, Z, J, ↑, or Return | Click (or Force Click) | ✕, □, R2, R1, or L2 / A, X, RT, RB, or LT |
| Pause / Resume | F2, Esc, or P | — | Options / Menu |
| Sound / Music | F3 or M · F4 | — | — |
| Display / Full Screen | F12 or G · F10 or ⌃⌘F | — | — |
| End Game | F11 | — | — |

# Display, Audio & Saves

- **Display Modes:** Press **F12** (or **⌘G**) at any time to switch between **Hi-Res** (cosmic nebula, planetary horizon, multi-layer starfield, HDR bloom, dynamic debris glow) and **BBC Micro** (authentic 16×16 8-bit sprites over jet-black space with the BBC font and MODE 2 block title). The first time you play, the game starts in the BBC Micro picture; after that it starts in whichever you used last.
- **Audio:** Real-time stereo synthesis with warm filtered triangle, sine, and LFSR-noise voices through hall reverb, featuring lower-pitched title and game-over themes and swooping dive hums.
- **High Scores:** Top 8 scores with initials are saved automatically to `~/Library/Application Support/Galaxian/highscores.json`.

# Credits

- **Original inspiration:** Classic 1979 arcade and early-1980s BBC Micro formation shooters.
- **macOS Edition:** Native Swift, AppKit, Metal, AVFoundation, GameController, and CoreHaptics build with zero external runtime dependencies.
