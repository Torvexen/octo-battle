# Octo Battle

A 2D underwater arcade fighting game built with Godot 4 (`GL Compatibility`), featuring 8 playable octopus fighters and a real-time 8-arm allocation system where limbs dynamically split between locomotion, attacks, defense, and grapples.

## Play Online

Play directly in desktop and mobile browsers (touch controls activate automatically on touchscreens):

https://torvexen.github.io/octo-battle/

## Features

- **Real-time 8-arm combat:** Each fighter dynamically allocates 8 procedural arms across movement/anchor, idle reserve, attacks, guard, and guard-breaking grapples.
- **8 playable fighters + 2-phase boss:** Distinct species traits, signatures, alternate palettes, and the final boss Abyssos at Kraken's Throne.
- **8-stage Arcade campaign:** Randomized gauntlet facing all 7 remaining fighters and Boss Abyssos across 3 calibrated difficulty levels (Easy, Medium, Hard), with Abyssal Blessings (relics), pre-fight dialogue, character epilogues, and S/A/B/C ranking.
- **Multiple game modes:** 1P vs CPU, 2P Local (same PC or controllers), Training Mode (dummy AI, input history, combo trials), and Arcade Campaign.
- **Bilingual UI & audio:** Full English (LTR) and Hebrew (RTL) support with an adaptive soundtrack and procedural SFX.

## Fighters

| Fighter | Role & Trait | Max HP |
| :--- | :--- | :---: |
| Titan (Giant Pacific) | Juggernaut / Tidal Might armor & extended grab reach | 1220 |
| Spark (Blue-Ringed) | Speedster / 5-hit chains, Air Dash & 3-stack Venom Burst | 880 |
| Mirage (Mimic Octopus) | Trickster / Shadow Ambush stealth, long whips & Ink Decoy | 980 |
| Cloud (Dumbo Octopus) | Aerial Mage / Hover, Glide, Triple Air-Flap & Overpressure Orbs | 920 |
| Zephyr (Air) | Air Element / Tailwind air-speed stacks & jump-cancels | 910 |
| Terra (Earth) | Earth Element / Crystal reflect block, armor & spires | 1180 |
| Blaze (Fire) | Fire Element / Magma Heat gauge, Burn DoT & free EX specials | 1000 |
| Aqua (Water) | Water Element / Low shot-evading slide & Tidal Flow heal | 1020 |
| Abyssos (Boss) | 2-phase Primordial Kraken / Void orbs & rising floor tentacles | 1420 |

## Controls

### Single Player Keyboard (1P vs CPU / Arcade / Training)

| Action | Key |
| :--- | :--- |
| Move / Crouch / Jump | `W A S D` + `Space` (or Arrow Keys) |
| Jet Dash | `Shift` (or double-tap Left/Right) |
| Light Attack | `J` |
| Heavy Attack | `K` |
| Special / Down+Special | `L` / `S + L` |
| Grapple (Guard Break) | `I` |
| Block | Hold Back (or `U`) |
| 8-Arm Super (100% Ink) | `J + K` or `O` |
| Ink Burst / Taunt | `B` / `V` |

### Local 2 Players (Same Keyboard)

| Action | Player 1 (Left) | Player 2 (Right) |
| :--- | :--- | :--- |
| Move / Jump | `W A S D` + `Space` | `Arrow Keys` |
| Jet Dash | `Left Shift` | `Right Shift` / `Right Ctrl` / `Numpad 0` |
| Light / Heavy | `F` / `G` | `J` (`Numpad 1`) / `K` (`Numpad 2`) |
| Special / Grapple | `R` / `T` | `U` (`Numpad 4`) / `I` (`Numpad 5`) |
| Block | Hold Back (or `C`) | Hold Back (or `M` / `Numpad 6`) |
| 8-Arm Super | `F + G` or `Y` | `J + K` or `O` (`Numpad 3`) |
| Ink Burst | `B` | `N` |

### Gamepad (Xbox / PlayStation) & Mobile Touch

- **Gamepad:** Left Stick / D-Pad to move, `X`/`Square` Light, `Y`/`Triangle` Heavy, `B`/`Circle` Special, `A`/`Cross` or `LB`/`L1` Grapple, `LT`/`L2` Block, `RB`/`R1` Jet Dash, `RT`/`R2` Super, `L3` Burst, `Start` Pause.
- **Touchscreens:** On-screen virtual joystick and action buttons appear automatically on touch devices.

## Running Locally

1. Install **Godot 4.7+** (Standard).
2. Import `project.godot`.
3. Press `F5` to run.

### Updating the Web Export

Export a Release build for `Web` targeting `docs/index.html` (or run the helper script from PowerShell):

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\export_web.ps1
```

## Project Structure

- `scenes/` - Main entry scene (`Main.tscn`).
- `scripts/` - Game state, fighter physics, procedural arm kinematics, AI, HUD, audio, and Arcade campaign logic.
- `shaders/` - GLSL shaders for fighter silhouettes, liquid ink meters, and underwater caustics.
- `assets/` - Fighter portraits, stage backgrounds, UI fonts, and soundtrack WAV tracks.
- `tools/` - Soundtrack synthesis script and Web export helper.
- `docs/` - Compiled HTML5 / WebAssembly build served via GitHub Pages.
