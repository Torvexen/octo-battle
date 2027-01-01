# Octo Battle

A 2D underwater arcade fighting game built with Godot 4.7 (`GL Compatibility`), featuring 9 playable octopus fighters (including unlockable Abyssos), a 2-phase final boss, and a real-time 8-arm allocation system where limbs dynamically split between locomotion, attacks, defense, and grapples.

## Play Online

Play directly in desktop and mobile browsers (touch controls activate automatically on touchscreens):

https://torvexen.github.io/octo-battle/

## Features

- **Real-time 8-arm combat & automatic stances:** Each fighter dynamically allocates 8 UV-skinned hand-painted tentacles across locomotion, strikes, shield guards, and Suction-Lock grapples (with a 0.16s Throw Tech window, directional throws, and Tentacle Clashes). Living 8-Arms shift automatically with your play: `ANCHOR` on Down/Guard (frame-1 Parry ready), `BARRAGE`/`OVERDRIVE` during 2+ hit combos or Momentum/Rage, and `BALANCED` in neutral.
- **Streamlined 4+1 combat controls:** Accessible and responsive inputs with a forgiving 0.20s input buffer: 3-hit Light auto-combo (`J`), Heavy attacks with directional variants (`K`, `Fwd+K` Overhead, `Down+K` Low Sweep, `Up+K` Anti-Air), 3 Smash-style Specials (`L`, `Fwd+L`, `Down+L`, `Air+L`) with **Hold-Special EX** upgrade (hold Special with >=25 Ink to automatically empower it), Grapple/Air Throw (`I`), and Super/Burst (`H`).
- **Stationary Down-Guard & visual clarity:** Hold `Down` (`S`) to guard in place without backing away, or hold `Back` to auto-guard, protected by a curved Energy Guard Shield. Every strike type triggers distinct VFX (`swing_light`, `heavy_charge`, `swing_heavy`, `sweep_wave`, `launch_pillar`, `overhead_smash`, `grab_vortex`).
- **9 playable fighters + 2-phase boss & progression:** Eight elemental/species fighters plus unlockable **Abyssos** (playable) and the 2-phase Boss Abyssos. Track 16 achievements and unlock 5 color palettes (`AchievementsData.gd`), with unified `CanvasGroup` compositing, animated showcases, and a 2-tab Fighter Dossier (Profile/Stats + Move List).
- **3-Act pre-fight cinematic entrances (`BattleIntros.gd`):** Injustice 2-inspired Round 1 introductions with letterbox bars, level-horizon spotlight cameras (`0.0 deg`), Sumi-e brush nameplates, 9 signature entrances, bilingual English/Hebrew banter subtitles, and instant skip.
- **2.5D parallax dioramas & Breach Arena:** `StageDiorama.gd` renders all 5 stages in a horizon-split 2.5D pipeline with volumetric god-rays, living mid-water wildlife, GPU-swaying shockwave-reactive kelp, a native-resolution perspective floor shader, and foreground corner framing. Corner Wall Breaks trigger a once-per-match cinematic plunge (`2.45s`) into the **Sunken Galleon Hold** breach arena (`StageId.SUNKEN_GALLEON`), disabled in Kraken's Throne so boss fights remain inside the throne room.
- **Game modes:** 1P vs CPU (calibrated Easy for kids 8-10, Medium accessible yet challenging, Hard tough but beatable), **Arcade Campaign** (8 depth stages from `-40m` to `-4,000m` with blessings and S/A/B/C endings), **Endless Abyss Survival**, **Training Mode** (`Stand / Guard / Auto-Guard / Jump` dummy, Hitbox/Hurtbox overlay `F4`, Frame Advantage, input history, combo trials), **Local 2P**, **Deterministic 60Hz Replays** (`user://octo_replay.dat`) with live Replay Takeover (`F5`), and **Online 1v1**.
- **Online 1v1 netcode:** Cross-device matchmaking with **Quickmatch**, 4-character invite rooms, shareable `?room=XXXX` links, 7-frame **Rollback netcode**, **WebRTC P2P** data channels with automatic WebSocket relay fallback, and optional **TURN** server support (`ice_config`).
- **Living Fighters & Combat Juice (`FighterAccessories.gd`, `ArmRenderer.gd`, `mantle_tint.gdshader`, `tentacle_tint.gdshader`):** Underwater directional caustic shimmer on mantles and tentacles, seamless muscular collar webbing, secondary-physics species accessories (scarves, wind ribbons, electric arcs, orbiting crystals/pearls/void-runes, rising magma embers), continuous 3-layer swept crescent smear ribbons, universal painted-mantle silhouette afterimages, and opponent-tracking eye catchlights.
- **Lean Web & PWA build (iOS Safari hardened):** `~4.3 MB` `index.pck` with 15 lazy-loaded OGG stereo music tracks (`docs/music/`), 16 Microsoft Neural TTS announcer WAVs, studio-mastered QOA-compressed layered Foley SFX, `sub_impact.wav` bass sweeteners, Sunken Galleon ambience (`amb_stage_4.wav`), Web `PLAYBACK_TYPE_STREAM` music/ambience streaming, capped Retina DPR (`1.75x` iOS / `2.0x` desktop & Android), inter-battle texture cache purging, slow-mo pitch sweep, standalone PWA manifest, and animated loading screen with bilingual tips.
- **Bilingual UI:** Full English (LTR) and Hebrew (RTL) localization across menus, HUD, move lists, 3-tab Combat Guide, pause controls, and screen-reader ARIA announcements.

## Fighters

| Fighter | Role & Trait | Max HP |
| :--- | :--- | :---: |
| Titan (Giant Pacific) | Juggernaut / Tidal Might armor & extended grab reach | 1435 |
| Spark (Blue-Ringed) | Speedster / Fast chains, Air Dash & 3-stack Venom Burst | 1140 |
| Mirage (Mimic Octopus) | Trickster / Shadow Ambush stealth, long whips & Ink Decoy | 1350 |
| Cloud (Dumbo Octopus) | Aerial Mage / Hover, Glide, Triple Air-Flap & Pressure Orbs | 1320 |
| Zephyr (Air) | Air Element / Tailwind air-speed stacks & jump-cancels | 1190 |
| Terra (Earth) | Earth Element / Crystal reflect block, armor & spires | 1410 |
| Blaze (Fire) | Fire Element / Magma Heat gauge, Burn DoT & free EX specials | 1215 |
| Aqua (Water) | Water Element / Low shot-evading slide & Tidal Flow heal | 1245 |
| Abyssos (Playable) | Unlockable Kraken / Abyssal Surge empower & Void Orbs | 1500 |
| Abyssos (Boss) | 2-phase Primordial Kraken / Void orbs & rising floor tentacles | 1780 |

## Controls

### Single Player Keyboard (1P vs CPU / Arcade / Training)

| Action | Key |
| :--- | :--- |
| Move / Crouch / Jump | `W A S D` + `Space` (or Arrow Keys) |
| Guard / Perfect Parry | Hold `S` (Down in place) or Hold Back (or `U`) |
| Jet Dash | `Shift` (or double-tap Left/Right) |
| Light (3-Hit Auto-Combo) | `J` |
| Heavy / Overhead / Low Sweep / Anti-Air | `K` / `Fwd + K` / `S + K` / `W + K` |
| Special (Hold for EX at 25+ Ink) | `L` / `Fwd + L` / `S + L` / `Air + L` |
| Grapple / Air Throw | `I` / `Air + I` |
| 8-Arm Super (100% Ink) | `J + K`, `O`, or `H` (at 100% Ink) |
| Ink Burst / Taunt | `B` / `V` |
| Training Shortcuts | `F1` Dummy Mode, `F2` Reset, `F3` Next Trial, `F4` Hitboxes |

### Local 2 Players (Same Keyboard)

| Action | Player 1 (Left) | Player 2 (Right) |
| :--- | :--- | :--- |
| Move / Jump | `W A S D` + `Space` | `Arrow Keys` |
| Guard | Hold `S` or Back (or `C`) | Hold `Down` or Back (or `M` / `Numpad 6`) |
| Jet Dash | `Left Shift` | `Right Shift` / `Right Ctrl` / `Numpad 0` |
| Light / Heavy | `F` / `G` | `J` (`Numpad 1`) / `K` (`Numpad 2`) |
| Special / Grapple | `R` / `T` | `U` (`Numpad 4`) / `I` (`Numpad 5`) |
| 8-Arm Super | `F + G` or `Y` | `J + K` or `O` (`Numpad 3`) |
| Super / Ink Act | `Q` | `P` (`Numpad 9`) |
| Ink Burst / Taunt | `B` / `V` | `N` (`Numpad .`) / `/` (`Numpad -`) |

### Gamepad (Xbox / PlayStation) & Mobile Touch

- **Gamepad:** Left Stick / D-Pad to move, `X`/`Square` Light, `Y`/`Triangle` Heavy, `B`/`Circle` Special (hold for EX), `A`/`Cross` or `LB`/`L1` Grapple, `LT`/`L2` Guard, `RB`/`R1` Jet Dash, `RT`/`R2` Super / Ink Act, `L3` Ink Burst, `Back`/`Select` Taunt, `R3` Training Reset, `Start` Pause.
- **Mobile Touch (5+1 Layout):** Streamlined floating virtual joystick plus 5 core thumb-arc action buttons (`LIGHT`, `HEAVY`, `SPEC` with hold-EX halo, `GRAB`, `GUARD`) and a contextual `SUPER`/`BURST` button that appears only when ready. No Dash or Stance clutter.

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

Run the headless regression suite:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run_tests.ps1
```

### Online 1v1 Relay Server (`server/`)

The lightweight Node.js WebSocket signaling/relay server lives in `server/` (`server.mjs` + `package.json`) and is excluded from Web exports (`export_presets.cfg`). It performs zero game simulation and enforces:

- `MAX_PAYLOAD_BYTES: 12288` per WebSocket frame
- `MAX_RELAY_BYTES: 8192` per relayed message payload
- `MAX_ROOMS: 500` concurrent rooms
- `MAX_CONNECTIONS: 1000` concurrent WebSocket connections
- `MAX_QUICKMATCH_QUEUE: 200` waiting Quickmatch sockets
- Per-socket sliding-window rate limiting (`240` messages/second by default)
- Strict URL-parsed Origin allow-list (`ALLOWED_ORIGINS`)
- 4-char room code regex validation, prototype-key rejection, and 30-second ping/pong heartbeats

- **Local testing:** run `npm install && npm start` inside `server/` (listens on port `8765`, `/health` returns `{"ok":true,"rooms":0,"queue":0}`).
- **Production deployment (Render):** connect the repo with `Root Directory: server`, `Build Command: npm install`, `Start Command: node server.mjs`. Default endpoint in `NetManager.gd` is `wss://octo-battle-relay.onrender.com`.

## Project Structure

- `scenes/` - Main entry scene (`Main.tscn`).
- `scripts/` - Modular game architecture:
  - Core & shared services: `GameState.gd` (facade/save/state), `Localization.gd` (EN/HE strings), `UITheme.gd`, `VfxTextures.gd`, `InputConfig.gd`, `ReplaySystem.gd`, `SfxPlayer.gd`, `AchievementsData.gd`, `NetManager.gd`.
  - Fighters & 8-arm combat: `Fighter.gd`, `FighterMoves.gd`, `FighterCombat.gd`, `FighterShowcase.gd`, `FighterTraits.gd`, `FighterAccessories.gd`, `FighterRenderer.gd`, `FighterRoster.gd`, `MoveData.gd`, `ArmSystem.gd`, `ArmRenderer.gd`, `Projectile.gd`, `ProjectileRenderer.gd`, `AIController.gd`.
  - Battle & presentation: `BattleArena.gd`, `OnlineBattleSync.gd`, `BattleCinematics.gd`, `BattleIntros.gd`, `TrainingManager.gd`, `StageMechanics.gd`, `BattlePostFX.gd`, `StageRenderer.gd`, `StageDiorama.gd`, `VfxManager.gd`, `BattleHUD.gd`, `TouchControls.gd`.
  - Menus & campaign: `MainMenu.gd`, `OnlineLobby.gd`, `CharacterSelect.gd`, `ArcadeMapScreen.gd`, `ArcadeData.gd`, `Main.gd`.
- `server/` - Hardened Node.js WebSocket signaling/relay server for Online 1v1 and Quickmatch.
- `tests/` - Headless Godot verification and balance regression suites.
- `tools/` - Export, deployment, neural announcer (`generate_announcer_neural.py`), Foley mastering (`master_sfx_studio.py`), and test runner scripts.
