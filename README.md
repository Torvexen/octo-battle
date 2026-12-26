# Octo Battle

A 2D underwater arcade fighting game built with Godot 4 (`GL Compatibility`), featuring 8 playable octopus fighters, a 2-phase final boss, and a real-time 8-arm allocation system where limbs dynamically split between locomotion, attacks, defense, and grapples.

## Play Online

Play directly in desktop and mobile browsers (touch controls activate automatically on touchscreens):

https://torvexen.github.io/octo-battle/

## Features

- **Real-time 8-arm combat & locomotion:** Each fighter dynamically allocates 8 UV-skinned hand-painted tentacles across metachronal 4-leg diagonal walking, idle martial-arts guards, asymmetrical converging strikes, shield guard, and Suction-Lock grapples (live 0.16s Throw Tech window, live directional throw choice, and damage-neutral Suction Pummel), with equal-reset Tentacle Clashes on simultaneous strikes.
- **Interactive Ink Battlefield, Command Tentacles & OCTO-FLOW:** Full character-unique directional kits across the same compact buttons for all 8 playable octopuses and Boss Abyssos: `6L/4L` advancing poke and backstep check, `6H` reactable overhead (with gold flash telegraph), `4H` tactical signature (armor stomp, sway upper, launcher, bubble arc, or reversal parry), `2H` punishable low sweep, `8H` anti-air with pre-jump forgiveness and jump-cancel, Air Throws, and character-unique `6S`, `4S` (defensive counter/retreat/trait-charge), and `Air S` signature specials (Free + EX primed via Ink Action). Includes Ink Surge combo cancels, Wall Cling mobility, and persistent Ink Pools that trigger a balanced character-unique elemental synergy (Ink Quake, Volt Puddle, Phantom Blink, Ink Updraft, Gale Swirl, Obsidian Spike, Scalding Steam, Hydro Surge, Abyssal Miasma) when consumed by a Special or Heavy attack.
- **3-Act pre-fight cinematic entrances (`BattleIntros.gd`):** Injustice 2-inspired Round 1 introductions featuring cinema letterbox bars, smooth level-horizon solo camera spotlights (`0.0 deg`), behind-fighter Sumi-e brush nameplates, 9 bespoke multi-beat signature entrances (Titan crater drop, Spark 3-blink lightning strike, Mirage ink decoys, Cloud giant bubble, Zephyr tornado sweep, Terra granite spire shatter, Blaze meteor dive, Aqua cresting tidal wave, and Abyssos crimson void descent), bilingual English/Hebrew matchup-aware banter subtitles (including bespoke rival exchanges and boss openers), and instant 1-tap/1-button skip with zero extra image assets.
- **8 playable fighters + 2-phase boss:** Distinct species traits, alternate palettes (Original, Neon, Champion Gold), unified `CanvasGroup` compositing, live animated UV-skinned Fighter showcases on menus and character select, a 2-tab Dossier (Profile/Stats + Move List), and athletic animated hand-painted fighter mantles + tentacles.
- **2.5D parallax dioramas (all 5 arenas):** `StageDiorama.gd` renders each arena's intact painted artwork in a razor-sharp horizon-split 2.5D pipeline: volumetric god-rays (`0.18x`), crisp upper backdrop (`0.42x`), living mid-water wildlife (manta, flocking fish, bioluminescent jellyfish) & GPU-swaying shockwave-reactive kelp (`0.68x`), a native-resolution 1:1 perspective floor shader sealed at `0.42x` along the horizon, locked `1.00x` at `Fighter.FLOOR_Y`, and accelerating to `1.26x` at screen bottom, plus soft out-of-focus foreground corner framing (`1.28x`) — all tracked by a smooth continuous `tanh` camera whose horizon stays strictly level (`0.0 deg`).
- **Interactive stages & once-per-match Breach Arena:** Four primary arenas with active hazards and props (Coral Reef thermal vents, Sunken Temple destructible pillars, Abyssal Trench directional currents, Kraken's Throne volatile crystals) plus the exclusive **Sunken Galleon Hold** breach arena (`StageId.SUNKEN_GALLEON`), illustrated as the Ghost Captain's Shattered Stern. Breaking a cracked wall triggers a once-per-match extended 4-beat cinematic plunge (`2.45s` with cinema letterbox, tumbling oak planks, spectral sea-green streaks, and ceiling deck crash) into the haunted hold, which persists across remaining rounds of the match with reinforced iron-strapped bulkhead walls, blinking eyes peering from dark gunports (scared shut on heavy hits), creeping spectral floor mist, a swaying wrought-iron ghost lantern, glittering golden coin sparks on heavy hits, and the inward `Hull Surge` swell mechanic. Wall Breaks are disabled in Kraken's Throne so boss fights stay inside the throne room.
- **Abyssal Arcade campaign & adaptive AI:** 8-stage depth-descent campaign (`-40m` to `-4,000m`) presented as a cinematic live VS hub with animated fighters, biome-shifted backdrops, a compact top progression timeline with progressive mystery reveal and live pace rank (`S/A/B/C`), post-fight dive transitions, context-adaptive matchup/trial/rival intel cards with active arena hazard indicators, dynamic blessing pills (hidden until drafted), typewriter pre-fight dialogues (with persistent skip-dialogue toggle), Abyssal Blessings at milestone stages, celebratory S/A/B/C epilogue endings, and per-fighter mastery records.
- **Polished menus & onboarding:** Smooth ocean-ink screen transitions, quick-mute toggle, 3-tab illustrated Combat Guide (`Controls`, `Ink & 8-Arms`, `Defense & Arenas`), in-battle Pause with mid-match audio toggles and visual move cards, and Training Mode quick-tips + combo trials.
- **Game modes & deterministic replays:** 1P vs CPU, **Online 1v1** (cross-device WebSocket room relay with 4-character invite codes, shareable `?room=XXXX` links, synchronized character/stage selection, Adaptive Input-Delay Lockstep over deterministic 60Hz ticks, 3-frame redundancy, periodic state checksums, live ping pill, and rematch negotiation), 2P Local (shared keyboard or gamepads), **Endless Abyss Survival** (escalating waves with +28% HP recovery between waves, Boss Abyssos every 5th wave, and persistent best-wave record), upgraded **Training Mode** (`Stand / Guard / Auto-Guard / Jump` dummy, color-coded Hitbox/Hurtbox overlay & floor spacing ticks via `F4`, live `+ / -` Frame Advantage indicator, live input history, and combo trials), Arcade Campaign, and deterministic 60Hz input replays (`user://octo_replay.dat`) with live **Replay Takeover** (`F5`).
- **Structured command lists & clean UI typography:** Color-coded keycap badges, hairline-separated hint strips and multi-column stat rows, paired intro name/epithet bars, and fighting-game-grade structured `command_list` move cards across both English (LTR) and Hebrew (RTL) in the Pause Menu, Training Panel, and Character Dossier.
- **Punish Counter, advanced combat feedback & silhouette rim-lighting:** Hitting an opponent during `ATTACK_RECOVERY` triggers a dramatic **Punish Counter** (`+18%` damage, `+6f` bonus hitstun, crimson kinetic calligraphy, impact freeze, and audio ducking). Side-edge combat feed badges call out `First Attack! (+12 Ink)`, `Counter!`, `Punish Counter!`, `Anti-Air!`, `Reversal!`, `Guard Crush!`, `Perfect Parry!`, and `Throw Tech!`, while live cyan/coral block-advantage glints (`adv_plus` / `adv_minus`) signal turn ownership directly on the fighters. Single-pass shader rim-lighting (`mantle_tint.gdshader` and `tentacle_tint.gdshader`) keeps every fighter readable on both bright coral reefs and dark abyssal stages.
- **Standalone mobile PWA & branded loading screen:** Optimized Web audio/texture bundle, `"display": "standalone"` web manifest for full-screen Home Screen launches on iOS & Android, native Android `beforeinstallprompt` install button, and an animated Octo Battle emblem loading screen with live percentage progress and bilingual rotating combat tips.
- **Bilingual UI & arcade audio:** Full English (LTR) and Hebrew (RTL) support, pre-baked QOA-compressed layered Foley SFX with multi-variant rotation, Desktop 2D spatial stereo panning, seamless underwater stage ambience loops, archetype-mapped fighter vocalizations, a milestone-focused baritone voice announcer (Round/Fight, Wall Break, KO/Perfect/Dramatic Finish, Victory — zero mid-fight spam), musical stingers (Super, Wall Break, Dramatic KO), 15 standalone stereo soundtrack compositions (every battle stage and rival/boss arena has both a 24-bar Base theme and a completely separate higher-energy Climax composition with smooth crossfading on Desktop and Web), a balanced master mix, and persistent independent Music/SFX volume sliders (`0%..100%`) in both Settings and Pause menus.

## Fighters

| Fighter | Role & Trait | Max HP |
| :--- | :--- | :---: |
| Titan (Giant Pacific) | Juggernaut / Tidal Might armor & extended grab reach | 1400 |
| Spark (Blue-Ringed) | Speedster / 5-hit chains, Air Dash & 3-stack Venom Burst | 1140 |
| Mirage (Mimic Octopus) | Trickster / Shadow Ambush stealth, long whips & Ink Decoy | 1240 |
| Cloud (Dumbo Octopus) | Aerial Mage / Hover, Glide, Triple Air-Flap & Overpressure Orbs | 1215 |
| Zephyr (Air) | Air Element / Tailwind air-speed stacks & jump-cancels | 1255 |
| Terra (Earth) | Earth Element / Crystal reflect block, armor & spires | 1380 |
| Blaze (Fire) | Fire Element / Magma Heat gauge, Burn DoT & free EX specials | 1190 |
| Aqua (Water) | Water Element / Low shot-evading slide & Tidal Flow heal | 1285 |
| Abyssos (Boss) | 2-phase Primordial Kraken / Void orbs & rising floor tentacles | 1780 |

## Controls

### Single Player Keyboard (1P vs CPU / Arcade / Training)

| Action | Key |
| :--- | :--- |
| Move / Crouch / Jump | `W A S D` + `Space` (or Arrow Keys) |
| Jet Dash | `Shift` (or double-tap Left/Right) |
| Light / Directional Light | `J` / `Forward + J` |
| Heavy / Overhead / Low Sweep | `K` / `Forward + K` / `S + K` |
| Special / Signature / Down / Air | `L` / `Forward + L` / `S + L` / `Air + L` |
| Grapple / Air Throw | `I` / `Air + I` |
| Block | Hold Back (or `U`) |
| 8-Arm Super (100% Ink) | `J + K` or `O` (or `H` at 100% Ink) |
| Ink Act (EX Prime / Ink Surge) | `H` |
| Ink Burst / Taunt | `B` / `V` |
| Training Shortcuts | `F1` Dummy Mode, `F2` Reset Positions, `F3` Next Trial |

### Local 2 Players (Same Keyboard)

| Action | Player 1 (Left) | Player 2 (Right) |
| :--- | :--- | :--- |
| Move / Jump | `W A S D` + `Space` | `Arrow Keys` |
| Jet Dash | `Left Shift` | `Right Shift` / `Right Ctrl` / `Numpad 0` |
| Light / Heavy | `F` / `G` | `J` (`Numpad 1`) / `K` (`Numpad 2`) |
| Special / Grapple | `R` / `T` | `U` (`Numpad 4`) / `I` (`Numpad 5`) |
| Block | Hold Back (or `C`) | Hold Back (or `M` / `Numpad 6`) |
| 8-Arm Super | `F + G` or `Y` | `J + K` or `O` (`Numpad 3`) |
| Ink Act (EX Prime / Super at 100%) | `Q` | `P` (`Numpad 9`) |
| Ink Burst / Taunt | `B` / `V` | `N` (`Numpad .`) / `/` (`Numpad -`) |

### Gamepad (Xbox / PlayStation) & Mobile Touch

- **Gamepad:** Left Stick / D-Pad to move, `X`/`Square` Light, `Y`/`Triangle` Heavy, `B`/`Circle` Special, `A`/`Cross` or `LB`/`L1` Grapple, `LT`/`L2` Block, `RB`/`R1` Jet Dash, `RT`/`R2` Super / Ink Act, `L3` Ink Burst, `Back`/`Select` Taunt, `R3` Training Reset, `Start` Pause.
- **Touchscreens:** An on-screen floating virtual joystick and thumb-arc action buttons appear automatically on touch devices, with proximity auto-fade when fighters approach the screen edges.

## Running Locally

1. Install **Godot 4.7+** (Standard).
2. Import `project.godot`.
3. Press `F5` to run.

### Updating & Deploying the Web Export

`docs/` is git-ignored on `main` so historical Web binaries never bloat the repository. Export locally to `docs/` and deploy the latest build as a single-commit orphan branch to `gh-pages`:

```powershell
# Export locally only
powershell -ExecutionPolicy Bypass -File .\tools\export_web.ps1

# Export and deploy to GitHub Pages (gh-pages branch)
powershell -ExecutionPolicy Bypass -File .\tools\export_web.ps1 -Deploy

# Or deploy an existing local docs/ export
powershell -ExecutionPolicy Bypass -File .\tools\deploy_pages.ps1
```

### Running Tests

Run the headless regression suite (10 suites via `tools/run_tests.ps1`, plus the live WebSocket lockstep suite `tests/verify_online_netcode.gd` against `server/server.mjs`):

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run_tests.ps1
```

### Online 1v1 Relay Server (`server/`)

The lightweight Node.js WebSocket relay server lives in `server/` (`server.mjs` + `package.json`) and is excluded from Web exports (`export_presets.cfg`). It performs zero game simulation and enforces `maxPayload: 4096`, `MAX_RELAY_BYTES: 1024`, `MAX_ROOMS: 500`, per-socket rate limiting, Origin allow-listing (`ALLOWED_ORIGINS`), room code regex validation, prototype-key rejection, and 30-second ping/pong heartbeats.

- **Local testing:** run `npm install && npm start` inside `server/` (listens on port `8765`, `/health` returns `{"ok":true,"rooms":0}`).
- **Production deployment (Render):** connect the repo with `Root Directory: server`, `Build Command: npm install`, `Start Command: node server.mjs`. Default endpoint in `NetManager.gd` is `wss://octo-battle-relay.onrender.com`.

## Project Structure

- `scenes/` - Main entry scene (`Main.tscn`).
- `scripts/` - Modular game architecture:
  - Core & shared services: `GameState.gd` (facade/save/state), `Localization.gd` (EN/HE strings), `UITheme.gd`, `VfxTextures.gd`, `InputConfig.gd`, `ReplaySystem.gd`, `SfxPlayer.gd`, `NetManager.gd` (WebSocket relay client & lockstep coordinator).
  - Fighters & 8-arm combat: `Fighter.gd`, `FighterMoves.gd`, `FighterCombat.gd`, `FighterShowcase.gd`, `FighterTraits.gd`, `FighterRenderer.gd`, `FighterRoster.gd`, `MoveData.gd`, `ArmSystem.gd`, `ArmRenderer.gd`, `Projectile.gd`, `ProjectileRenderer.gd`, `AIController.gd`.
  - Battle & presentation: `BattleArena.gd`, `OnlineBattleSync.gd`, `BattleCinematics.gd`, `BattleIntros.gd`, `TrainingManager.gd`, `StageMechanics.gd`, `BattlePostFX.gd`, `StageRenderer.gd`, `StageDiorama.gd`, `VfxManager.gd`, `BattleHUD.gd`, `TouchControls.gd`.
  - Menus & campaign: `MainMenu.gd`, `OnlineLobby.gd`, `CharacterSelect.gd`, `ArcadeMapScreen.gd`, `ArcadeData.gd`, `Main.gd`.
- `server/` - Hardened Node.js WebSocket room relay server for 1v1 online multiplayer.
- `tests/` - Automated headless regression test scripts (excluded from Web exports).
- `shaders/` - GLSL shaders for fighter silhouettes (`fighter_unified.gdshader`), painted mantle palette tinting (`mantle_tint.gdshader`), UV-skinned tentacle palette tinting (`tentacle_tint.gdshader`), liquid ink meters (`ink_meter.gdshader`), and underwater caustics (`underwater_caustics.gdshader`).
- `assets/` - Painted stage backgrounds, fighter portraits, fighter mantle and tentacle sprites (`assets/fighters/`), stage props and cracked walls (`assets/props/`), painterly VFX textures (`assets/vfx/`), layered Foley SFX, ambience loops, vocalizations, stingers, and announcer voice cues (`assets/sfx/`), UI fonts (`assets/fonts/`), and soundtrack WAV tracks (`assets/music/`).
- `tools/` - Test runner (`run_tests.ps1`), soundtrack synthesis script (`generate_soundtrack.mjs`), Foley SFX/ambience/vocal pack generator (`generate_sfx_pack.mjs`), painterly VFX texture generator (`generate_vfx_textures.mjs`), Web export helper (`export_web.ps1`), and single-commit GitHub Pages deployer (`deploy_pages.ps1`).
- `docs/` - Local compiled HTML5 / WebAssembly build output (git-ignored on `main`; deployed to `gh-pages`).
