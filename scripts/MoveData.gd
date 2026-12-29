class_name MoveData
extends RefCounted
## Centralized move definitions for streamlined directional attacks:
## unique per-octopus 6H (Overhead), 2H (Low Sweep), 8H (Anti-Air),
## Air Throws, Blaze Rekka follow-up, and character-unique 6S / Air S specials (Free + EX).
##
## Move dictionary fields consumed by Fighter.gd, FighterCombat.gd, and ArmSystem.gd:
##   tag (String)          - Logical move identifier driving ArmSystem pose & animation
##   arms_used (int)       - Number of active arms borrowed from the 8-arm pool
##   startup/active/recovery (float) - Frame phase durations in seconds (scaled by speed_mult)
##   damage (float)        - Base hit damage before combo/trait scaling
##   reach/y_offset/height (float) - Local hitbox geometry relative to fighter origin & facing
##   hitstun/blockstun (float) - Stun durations in seconds
##   knockback (Vector2)   - Impulse applied to defender on hit (x in attacker facing dir)
##   hit_height (int)      - HIT_MID / HIT_HIGH / HIT_LOW / HIT_OVERHEAD guard rule
##   starter_scale (float) - Initial combo damage scaling multiplier when starting a chain
##   is_grapple / burn / venom / ink_debuff / knockdown / ground_bounce (bool)
##   backstep_vel / startup_hop_y / startup_invuln / counter_stance / counter_hits (tactical fields)
##   jump_cancel / low_slide_evade / trait_gain / trait_set (cancel & archetype reward fields)
##   is_free_special / is_ex_special (bool) - Ink-cost classification for specials

const HIT_MID: int = 0
const HIT_HIGH: int = 1
const HIT_LOW: int = 2
const HIT_OVERHEAD: int = 3


## Builds a character-unique Forward+Heavy (6H) reactable Overhead strike that beats crouching guard.
static func build_6h(codename: String, spd: float, pwr: float) -> Dictionary:
	match codename:
		"titan":
			return {
				"tag": "cmd_6h_hammer", "arms_used": 4, "startup": 0.37 / spd, "active": 0.13, "recovery": 0.30 / spd,
				"damage": 86.0 * pwr, "reach": 154.0, "y_offset": -68.0, "height": 84.0,
				"hitstun": 0.44, "blockstun": 0.16, "knockback": Vector2(180.0, -330.0), "lunge": 135.0, "ground_bounce": true,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 11.0, "sfx": "wall_bounce", "heavy": true,
			}
		"spark":
			return {
				"tag": "cmd_6h_flip", "arms_used": 4, "startup": 0.31 / spd, "active": 0.12, "recovery": 0.27 / spd,
				"damage": 70.0 * pwr, "reach": 144.0, "y_offset": -64.0, "height": 74.0,
				"hitstun": 0.39, "blockstun": 0.16, "knockback": Vector2(195.0, -135.0), "lunge": 200.0, "startup_hop_y": -175.0, "venom": true,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "clash", "heavy": true,
			}
		"mirage":
			return {
				"tag": "cmd_6h_whip_over", "arms_used": 3, "startup": 0.34 / spd, "active": 0.13, "recovery": 0.29 / spd,
				"damage": 68.0 * pwr, "reach": 184.0, "y_offset": -70.0, "height": 76.0,
				"hitstun": 0.39, "blockstun": 0.15, "knockback": Vector2(195.0, -120.0), "lunge": 115.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "heavy_hit", "heavy": true,
			}
		"cloud":
			return {
				"tag": "cmd_6h_hammer", "arms_used": 4, "startup": 0.34 / spd, "active": 0.13, "recovery": 0.28 / spd,
				"damage": 72.0 * pwr, "reach": 148.0, "y_offset": -74.0, "height": 84.0,
				"hitstun": 0.40, "blockstun": 0.16, "knockback": Vector2(215.0, -155.0), "lunge": 120.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "bubble", "heavy": true,
			}
		"zephyr":
			return {
				"tag": "cmd_6h_flip", "arms_used": 4, "startup": 0.30 / spd, "active": 0.12, "recovery": 0.26 / spd,
				"damage": 66.0 * pwr, "reach": 148.0, "y_offset": -68.0, "height": 76.0,
				"hitstun": 0.40, "blockstun": 0.15, "knockback": Vector2(170.0, -210.0), "lunge": 185.0, "startup_hop_y": -190.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "whiff", "heavy": true,
			}
		"terra":
			return {
				"tag": "cmd_6h_hammer", "arms_used": 5, "startup": 0.38 / spd, "active": 0.14, "recovery": 0.32 / spd,
				"damage": 90.0 * pwr, "reach": 152.0, "y_offset": -68.0, "height": 86.0, "grant_armor": 1, "floor_crack": true,
				"hitstun": 0.42, "blockstun": 0.18, "knockback": Vector2(265.0, -165.0), "lunge": 115.0, "knockdown": true,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 11.0, "sfx": "wall_bounce", "heavy": true,
			}
		"blaze":
			return {
				"tag": "cmd_6h_flip", "arms_used": 4, "startup": 0.34 / spd, "active": 0.13, "recovery": 0.29 / spd,
				"damage": 76.0 * pwr, "reach": 154.0, "y_offset": -70.0, "height": 78.0,
				"hitstun": 0.40, "blockstun": 0.16, "knockback": Vector2(220.0, -140.0), "lunge": 160.0, "burn": true, "trait_gain": 12.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "heavy_hit", "heavy": true,
			}
		"aqua":
			return {
				"tag": "cmd_6h_whip_over", "arms_used": 4, "startup": 0.33 / spd, "active": 0.13, "recovery": 0.24 / spd,
				"damage": 70.0 * pwr, "reach": 170.0, "y_offset": -68.0, "height": 76.0,
				"hitstun": 0.39, "blockstun": 0.18, "knockback": Vector2(215.0, -145.0), "lunge": 140.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 10.0, "sfx": "bubble", "heavy": true,
			}
		_: # kraken
			return {
				"tag": "cmd_6h_hammer", "arms_used": 5, "startup": 0.36 / spd, "active": 0.14, "recovery": 0.30 / spd,
				"damage": 88.0 * pwr, "reach": 168.0, "y_offset": -76.0, "height": 90.0, "ground_bounce": true,
				"hitstun": 0.43, "blockstun": 0.18, "knockback": Vector2(220.0, -320.0), "lunge": 140.0,
				"hit_height": HIT_OVERHEAD, "starter_scale": 0.84, "ink_gain": 11.0, "sfx": "heavy_hit", "heavy": true,
			}


## Builds a character-unique Down+Heavy (2H) low sweep that defeats standing guard and is punishable on block.
static func build_2h(codename: String, spd: float, pwr: float, f_trait: float = 0.0) -> Dictionary:
	match codename:
		"titan":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 4, "startup": 0.22 / spd, "active": 0.13, "recovery": 0.32 / spd,
				"damage": 82.0 * pwr, "reach": 162.0, "y_offset": -22.0, "height": 48.0,
				"hitstun": 0.42, "blockstun": 0.15, "knockback": Vector2(240.0, -230.0), "lunge": 110.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "wall_bounce", "heavy": true,
			}
		"spark":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 3, "startup": 0.17 / spd, "active": 0.12, "recovery": 0.30 / spd,
				"damage": 68.0 * pwr, "reach": 154.0, "y_offset": -20.0, "height": 44.0,
				"hitstun": 0.38, "blockstun": 0.14, "knockback": Vector2(205.0, -195.0), "lunge": 190.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 9.0, "sfx": "heavy_hit", "heavy": true,
			}
		"mirage":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 3, "startup": 0.20 / spd, "active": 0.12, "recovery": 0.31 / spd,
				"damage": 70.0 * pwr, "reach": 182.0, "y_offset": -20.0, "height": 44.0,
				"hitstun": 0.40, "blockstun": 0.15, "knockback": Vector2(215.0, -190.0), "lunge": 95.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "heavy_hit", "heavy": true,
			}
		"cloud":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 3, "startup": 0.20 / spd, "active": 0.12, "recovery": 0.29 / spd,
				"damage": 68.0 * pwr, "reach": 152.0, "y_offset": -22.0, "height": 46.0,
				"hitstun": 0.38, "blockstun": 0.15, "knockback": Vector2(280.0, -180.0), "lunge": 90.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 9.0, "sfx": "bubble", "heavy": true,
			}
		"zephyr":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 4, "startup": 0.19 / spd, "active": 0.12, "recovery": 0.29 / spd,
				"damage": 70.0 * pwr, "reach": 156.0, "y_offset": -22.0, "height": 48.0,
				"hitstun": 0.42, "blockstun": 0.15, "knockback": Vector2(145.0, -290.0), "lunge": 115.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": false, "ink_gain": 10.0, "sfx": "whiff", "heavy": true,
			}
		"terra":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 4, "startup": 0.22 / spd, "active": 0.13, "recovery": 0.33 / spd,
				"damage": 80.0 * pwr, "reach": 162.0, "y_offset": -22.0, "height": 48.0, "floor_crack": true,
				"hitstun": 0.42, "blockstun": 0.16, "knockback": Vector2(260.0, -235.0), "lunge": 100.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "wall_bounce", "heavy": true,
			}
		"blaze":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 3, "startup": 0.19 / spd, "active": 0.12, "recovery": 0.30 / spd,
				"damage": 74.0 * pwr, "reach": 158.0, "y_offset": -22.0, "height": 46.0, "burn": f_trait >= 60.0,
				"hitstun": 0.40, "blockstun": 0.15, "knockback": Vector2(225.0, -205.0), "lunge": 125.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "heavy_hit", "heavy": true,
			}
		"aqua":
			return {
				"tag": "cmd_2h_sweep", "arms_used": 3, "startup": 0.20 / spd, "active": 0.13, "recovery": 0.31 / spd,
				"damage": 72.0 * pwr, "reach": 192.0, "y_offset": -22.0, "height": 46.0,
				"hitstun": 0.40, "blockstun": 0.15, "knockback": Vector2(230.0, -210.0), "lunge": 115.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "bubble", "heavy": true,
			}
		_: # kraken
			return {
				"tag": "cmd_2h_sweep", "arms_used": 5, "startup": 0.22 / spd, "active": 0.13, "recovery": 0.32 / spd,
				"damage": 84.0 * pwr, "reach": 176.0, "y_offset": -24.0, "height": 50.0, "floor_crack": true,
				"hitstun": 0.42, "blockstun": 0.16, "knockback": Vector2(260.0, -230.0), "lunge": 110.0,
				"hit_height": HIT_LOW, "starter_scale": 0.84, "knockdown": true, "ink_gain": 10.0, "sfx": "heavy_hit", "heavy": true,
			}


## Builds a character-unique Up+Heavy (8H) anti-air attack with jump-cancel follow-up potential.
static func build_8h(codename: String, spd: float, pwr: float) -> Dictionary:
	match codename:
		"titan":
			return {
				"tag": "cmd_8h_clamp", "arms_used": 4, "startup": 0.13 / spd, "active": 0.14, "recovery": 0.27 / spd,
				"damage": 94.0 * pwr, "reach": 124.0, "y_offset": -116.0, "height": 118.0,
				"hitstun": 0.43, "blockstun": 0.21, "knockback": Vector2(150.0, -455.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "heavy_hit", "heavy": true,
			}
		"spark":
			return {
				"tag": "cmd_8h_spin_up", "arms_used": 4, "startup": 0.10 / spd, "active": 0.14, "recovery": 0.23 / spd,
				"damage": 82.0 * pwr, "reach": 116.0, "y_offset": -118.0, "height": 116.0, "startup_hop_y": -145.0,
				"hitstun": 0.42, "blockstun": 0.19, "knockback": Vector2(145.0, -500.0), "jump_cancel": true,
				"ink_gain": 10.0, "sfx": "clash", "heavy": true,
			}
		"mirage":
			return {
				"tag": "mimic_manta", "arms_used": 6, "startup": 0.12 / spd, "active": 0.14, "recovery": 0.26 / spd,
				"damage": 90.0 * pwr, "reach": 150.0, "y_offset": -112.0, "height": 122.0,
				"hitstun": 0.42, "blockstun": 0.21, "knockback": Vector2(160.0, -490.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "heavy_hit", "heavy": true,
			}
		"cloud":
			return {
				"tag": "cmd_8h_halo", "arms_used": 5, "startup": 0.12 / spd, "active": 0.15, "recovery": 0.24 / spd,
				"damage": 82.0 * pwr, "reach": 122.0, "y_offset": -126.0, "height": 126.0, "centered": true,
				"hitstun": 0.42, "blockstun": 0.20, "knockback": Vector2(180.0, -495.0), "jump_cancel": true,
				"ink_gain": 10.0, "sfx": "bubble", "heavy": true,
			}
		"zephyr":
			return {
				"tag": "cmd_8h_spin_up", "arms_used": 5, "startup": 0.11 / spd, "active": 0.15, "recovery": 0.23 / spd,
				"damage": 86.0 * pwr, "reach": 126.0, "y_offset": -122.0, "height": 124.0, "trait_gain": 1.0,
				"hitstun": 0.44, "blockstun": 0.20, "knockback": Vector2(135.0, -520.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "whiff", "heavy": true,
			}
		"terra":
			return {
				"tag": "cmd_8h_clamp", "arms_used": 4, "startup": 0.13 / spd, "active": 0.14, "recovery": 0.27 / spd,
				"damage": 94.0 * pwr, "reach": 122.0, "y_offset": -118.0, "height": 120.0, "grant_armor": 1,
				"hitstun": 0.43, "blockstun": 0.22, "knockback": Vector2(170.0, -470.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "wall_bounce", "heavy": true,
			}
		"blaze":
			return {
				"tag": "cmd_8h_spin_up", "arms_used": 4, "startup": 0.11 / spd, "active": 0.14, "recovery": 0.23 / spd,
				"damage": 88.0 * pwr, "reach": 122.0, "y_offset": -118.0, "height": 118.0, "burn": true,
				"hitstun": 0.42, "blockstun": 0.20, "knockback": Vector2(165.0, -485.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "heavy_hit", "heavy": true,
			}
		"aqua":
			return {
				"tag": "cmd_8h_halo", "arms_used": 4, "startup": 0.12 / spd, "active": 0.14, "recovery": 0.24 / spd,
				"damage": 86.0 * pwr, "reach": 134.0, "y_offset": -120.0, "height": 122.0,
				"hitstun": 0.43, "blockstun": 0.20, "knockback": Vector2(215.0, -485.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "bubble", "heavy": true,
			}
		_: # kraken
			return {
				"tag": "cmd_8h_clamp", "arms_used": 6, "startup": 0.13 / spd, "active": 0.15, "recovery": 0.26 / spd,
				"damage": 98.0 * pwr, "reach": 144.0, "y_offset": -128.0, "height": 130.0,
				"hitstun": 0.44, "blockstun": 0.22, "knockback": Vector2(180.0, -510.0), "jump_cancel": true,
				"ink_gain": 11.0, "sfx": "heavy_hit", "heavy": true,
			}


## Builds the airborne grapple/throw attack usable while both fighters are in the air.
static func build_air_throw(spd: float, pwr: float) -> Dictionary:
	return {
		"tag": "air_throw", "arms_used": 4, "startup": 0.08 / spd, "active": 0.11, "recovery": 0.24 / spd,
		"damage": 98.0 * pwr, "reach": 108.0, "y_offset": -48.0, "height": 84.0,
		"is_grapple": true, "starter_scale": 0.84, "ink_gain": 9.0, "sfx": "grapple", "heavy": true,
	}


## Builds a character-unique Forward+Special (6S) signature move in Free or EX (ink-enhanced) form.
static func build_6s(codename: String, spd: float, pwr: float, is_ex: bool, f_trait: float) -> Dictionary:
	var dm: float = 1.18 if is_ex else 0.82
	var ig: float = 0.0 if is_ex else 4.0
	var cd: float = 0.25 if is_ex else 0.90
	var m: Dictionary = {}
	match codename:
		"titan":
			m = {
				"tag": "grapple", "arms_used": 4, "startup": (0.13 if is_ex else 0.16) / spd, "active": 0.12, "recovery": 0.36 / spd,
				"damage": 110.0 * pwr * dm, "reach": 124.0 if is_ex else 112.0, "y_offset": -54.0, "height": 76.0,
				"is_grapple": true, "lunge": 240.0 if is_ex else 190.0, "grant_armor": 1 if is_ex else 0,
				"starter_scale": 0.84, "sfx": "grapple",
			}
			cd = 0.25 if is_ex else 1.15
		"spark":
			m = {
				"tag": "spec_6s_rush", "arms_used": 5, "startup": (0.09 if is_ex else 0.11) / spd, "active": 0.20, "recovery": 0.22 / spd,
				"damage": 68.0 * pwr * dm, "reach": 108.0, "y_offset": -52.0, "height": 76.0,
				"hitstun": 0.38, "blockstun": 0.18, "knockback": Vector2(230.0, -140.0),
				"dash_speed": 720.0 if is_ex else 610.0, "venom": is_ex, "cross_through": is_ex, "sfx": "clash",
			}
		"mirage":
			m = {
				"tag": "spec_6s_whip", "arms_used": 4, "startup": 0.14 / spd, "active": 0.14, "recovery": 0.26 / spd,
				"damage": 82.0 * pwr * dm, "reach": 225.0 if is_ex else 200.0, "y_offset": -52.0, "height": 68.0,
				"hitstun": 0.44, "blockstun": 0.19, "knockback": Vector2(-280.0, -90.0),
				"pull_in": true, "spawn_clone": is_ex, "ink_debuff": is_ex, "sfx": "grapple",
			}
		"cloud":
			m = {
				"tag": "spec_6s_shield", "arms_used": 4, "startup": 0.12 / spd, "active": 0.14, "recovery": 0.22 / spd,
				"damage": 76.0 * pwr * dm, "reach": 124.0, "y_offset": -56.0, "height": 96.0, "centered": true,
				"spawn_proj": "bubble" if is_ex else "", "cloud_overpressure": is_ex, "proj_dmg": 54.0 * pwr * dm,
				"clear_projs": true, "hitstun": 0.36, "blockstun": 0.18, "knockback": Vector2(260.0, -180.0), "sfx": "bubble",
			}
		"zephyr":
			m = {
				"tag": "spec_6s_rush", "arms_used": 5, "startup": 0.11 / spd, "active": 0.22, "recovery": 0.21 / spd,
				"damage": 90.0 * pwr * dm, "reach": 122.0, "y_offset": -54.0, "height": 84.0,
				"hitstun": 0.44, "blockstun": 0.18, "knockback": Vector2(160.0, -390.0 if is_ex else -240.0),
				"dash_speed": 560.0 if is_ex else 470.0, "sfx": "whiff",
			}
		"terra":
			m = {
				"tag": "spec_6s_rush", "arms_used": 5, "startup": 0.17 / spd, "active": 0.20, "recovery": 0.28 / spd,
				"damage": 84.0 * pwr * dm, "reach": 128.0, "y_offset": -48.0, "height": 80.0,
				"hitstun": 0.42, "blockstun": 0.22, "knockback": Vector2(360.0, -170.0),
				"dash_speed": 480.0, "grant_armor": 1, "guard_crush": is_ex or (f_trait >= 3.0), "knockdown": true, "sfx": "wall_bounce",
			}
		"blaze":
			m = {
				"tag": "spec_rekka_1", "arms_used": 4, "startup": 0.12 / spd, "active": 0.14, "recovery": 0.24 / spd,
				"damage": 56.0 * pwr * dm, "reach": 140.0, "y_offset": -52.0, "height": 76.0,
				"hitstun": 0.36, "blockstun": 0.18, "knockback": Vector2(180.0, 0.0),
				"lunge": 220.0, "burn": is_ex or (f_trait >= 60.0), "sfx": "heavy_hit",
			}
		"aqua":
			m = {
				"tag": "water_slide", "arms_used": 4, "startup": 0.11 / spd, "active": 0.24, "recovery": 0.24 / spd,
				"damage": 80.0 * pwr * dm, "reach": 122.0, "y_offset": -24.0, "height": 50.0,
				"dash_speed": 690.0 if is_ex else 610.0, "hit_height": HIT_LOW, "starter_scale": 0.84,
				"hitstun": 0.38, "blockstun": 0.17, "knockback": Vector2(210.0, -280.0 if is_ex else -190.0),
				"knockdown": not is_ex, "low_slide_evade": true, "sfx": "jet_dash",
			}
		_:
			m = {
				"tag": "spec_6s_rush", "arms_used": 6, "startup": 0.16 / spd, "active": 0.20, "recovery": 0.28 / spd,
				"damage": 84.0 * pwr * dm, "reach": 146.0, "y_offset": -58.0, "height": 90.0,
				"hitstun": 0.42, "blockstun": 0.22, "knockback": Vector2(320.0, -190.0), "dash_speed": 460.0, "sfx": "heavy_hit",
			}
	m["is_special"] = true
	m["heavy"] = true
	m["ink_gain"] = ig
	m["spec_cd"] = cd
	m["is_free_special"] = not is_ex
	m["is_ex_special"] = is_ex
	return m


## Builds Blaze's second Rekka follow-up strike (low sweep or overhead slam based on is_low).
static func build_rekka_2(is_low: bool, spd: float, pwr: float, hot: bool) -> Dictionary:
	return {
		"tag": "spec_rekka_2_low" if is_low else "spec_rekka_2_over", "arms_used": 4,
		"startup": (0.14 if is_low else 0.26) / spd, "active": 0.13, "recovery": 0.28 / spd,
		"damage": (66.0 if hot else 58.0) * pwr, "reach": 152.0 if is_low else 146.0,
		"y_offset": -24.0 if is_low else -64.0, "height": 48.0 if is_low else 76.0,
		"hit_height": HIT_LOW if is_low else HIT_OVERHEAD, "hitstun": 0.38, "blockstun": 0.17,
		"knockback": Vector2(250.0, -180.0), "lunge": 140.0, "burn": true, "knockdown": true,
		"is_special": true, "heavy": true, "ink_gain": 3.0, "spec_cd": 0.85, "sfx": "heavy_hit",
	}


## Builds a character-unique airborne Special (Air+S) dive, blitz, hover shot, or surge in Free or EX form.
static func build_air_s(codename: String, spd: float, pwr: float, is_ex: bool) -> Dictionary:
	var dm: float = 1.18 if is_ex else 0.82
	var ig: float = 0.0 if is_ex else 4.0
	var cd: float = 0.25 if is_ex else 0.90
	var m: Dictionary = {}
	match codename:
		"titan":
			m = {
				"tag": "spec_air_dive", "arms_used": 6, "startup": 0.14 / spd, "active": 0.24, "recovery": 0.24 / spd,
				"damage": 84.0 * pwr * dm, "reach": 162.0, "y_offset": -16.0, "height": 84.0, "centered": true,
				"hit_height": HIT_OVERHEAD, "rise_vel": 520.0, "dash_speed": 140.0, "grant_armor": 1 if is_ex else 0,
				"hitstun": 0.40, "blockstun": 0.20, "knockback": Vector2(260.0, -190.0), "knockdown": true, "sfx": "wall_bounce",
			}
		"spark":
			m = {
				"tag": "spec_air_dive", "arms_used": 5, "startup": 0.09 / spd, "active": 0.22, "recovery": 0.18 / spd,
				"damage": 70.0 * pwr * dm, "reach": 128.0, "y_offset": -22.0, "height": 82.0,
				"hit_height": HIT_OVERHEAD, "rise_vel": 460.0, "dash_speed": 470.0 if is_ex else 410.0,
				"venom": is_ex, "hitstun": 0.38, "blockstun": 0.18, "knockback": Vector2(240.0, -160.0), "sfx": "clash",
			}
		"mirage":
			m = {
				"tag": "spec_air_dive", "arms_used": 4, "startup": 0.11 / spd, "active": 0.16, "recovery": 0.20 / spd,
				"damage": 68.0 * pwr * dm, "reach": 168.0, "y_offset": -38.0, "height": 84.0, "centered": true,
				"hit_height": HIT_OVERHEAD, "dash_speed": 260.0, "rise_vel": 320.0, "ink_debuff": is_ex,
				"hitstun": 0.38, "blockstun": 0.18, "knockback": Vector2(210.0, -160.0), "sfx": "ink_splat",
			}
		"cloud":
			m = {
				"tag": "spec_air_cast", "arms_used": 5, "startup": 0.13 / spd, "active": 0.12, "recovery": 0.26 / spd,
				"damage": 0.0, "spawn_proj": "bubble_spread", "is_free_special": not is_ex, "cloud_overpressure": is_ex, "proj_dmg": 44.0 * pwr * dm,
				"rise_vel": -240.0, "dash_speed": -210.0, "sfx": "bubble",
			}
			cd = 0.30 if is_ex else 1.25
		"zephyr":
			m = {
				"tag": "spec_6s_rush", "arms_used": 5, "startup": 0.09 / spd, "active": 0.20, "recovery": 0.16 / spd,
				"damage": 78.0 * pwr * dm, "reach": 146.0, "y_offset": -46.0, "height": 86.0,
				"hit_height": HIT_OVERHEAD, "dash_speed": 580.0 if is_ex else 480.0, "rise_vel": -60.0,
				"hitstun": 0.42, "blockstun": 0.18, "knockback": Vector2(180.0, -290.0 if is_ex else -180.0), "sfx": "whiff",
			}
		"terra":
			m = {
				"tag": "spec_air_cast", "arms_used": 4, "startup": 0.15 / spd, "active": 0.12, "recovery": 0.22 / spd,
				"damage": 0.0, "spawn_proj": "boulder", "terra_shatter": is_ex, "proj_dmg": 78.0 * pwr * dm,
				"rise_vel": -160.0, "sfx": "wall_bounce",
			}
			cd = 0.25 if is_ex else 1.30
		"blaze":
			m = {
				"tag": "spec_air_dive", "arms_used": 5, "startup": 0.11 / spd, "active": 0.22, "recovery": 0.20 / spd,
				"damage": 76.0 * pwr * dm, "reach": 134.0, "y_offset": -24.0, "height": 84.0,
				"hit_height": HIT_OVERHEAD, "rise_vel": 440.0, "dash_speed": 480.0 if is_ex else 400.0,
				"burn": true, "hitstun": 0.38, "blockstun": 0.19, "knockback": Vector2(260.0, -160.0), "sfx": "heavy_hit",
			}
		"aqua":
			m = {
				"tag": "spec_6s_whip", "arms_used": 4, "startup": 0.12 / spd, "active": 0.14, "recovery": 0.18 / spd,
				"damage": 82.0 * pwr * dm, "reach": 178.0 if is_ex else 160.0, "y_offset": -18.0, "height": 78.0,
				"hit_height": HIT_OVERHEAD, "hitstun": 0.40, "blockstun": 0.18, "knockback": Vector2(250.0, -210.0), "sfx": "bubble",
			}
		_:
			m = {
				"tag": "spec_air_dive", "arms_used": 6, "startup": 0.15 / spd, "active": 0.22, "recovery": 0.24 / spd,
				"damage": 86.0 * pwr * dm, "reach": 180.0, "y_offset": -24.0, "height": 90.0, "centered": true,
				"hit_height": HIT_OVERHEAD, "rise_vel": 440.0, "hitstun": 0.42, "blockstun": 0.22,
				"knockback": Vector2(280.0, -210.0), "sfx": "heavy_hit",
			}
	m["is_special"] = true
	m["heavy"] = true
	m["ink_gain"] = ig
	m["spec_cd"] = cd
	m["is_free_special"] = not is_ex
	m["is_ex_special"] = is_ex
	return m
