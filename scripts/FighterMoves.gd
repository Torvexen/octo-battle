class_name FighterMoves
extends RefCounted
## Character-specific Light, Heavy, Grapple, Special, and 8-Arm Super move definitions for Fighter.

static func start_light(f: Fighter, inp: Dictionary) -> void:
	var spd: float = float(f.data["speed_mult"])
	var pwr: float = float(f.data["power_mult"])
	var codename: String = str(f.data["codename"])
	var arms: int = 2 if codename in ["spark", "cloud"] else 1
	# Pre-jump 8H forgiveness: if pressing Up+Heavy during the first 3 jump frames on touch/keyboard, snap cleanly into grounded 8H Anti-Air.
	var prejump_up_heavy: bool = (not f.grounded and f.position.y > Fighter.FLOOR_Y - 28.0 and f.velocity.y < -150.0 and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))))
	if prejump_up_heavy:
		f.position.y = Fighter.FLOOR_Y
		f.velocity.y = 0.0
		f.grounded = true

	if not f.grounded:
		f._begin_move({
			"tag": "air_light",
			"arms_used": 4,
			"startup": 0.075 / spd,
			"active": 0.13,
			"recovery": 0.13 / spd,
			"damage": 50.0 * pwr,
			"reach": 128.0,
			"y_offset": -38.0,
			"height": 78.0,
			"hit_height": Fighter.HitHeight.OVERHEAD,
			"hitstun": 0.30,
			"blockstun": 0.16,
			"knockback": Vector2(180.0, -110.0),
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif bool(inp.get("down", false)) and f.light_chain_step == 0:
		var low_reach: float = 168.0 if codename == "aqua" else (160.0 if codename == "terra" else 134.0)
		var low_lunge: float = 210.0 if codename == "spark" else (120.0 if codename == "aqua" else 0.0)
		var low_kb: Vector2 = Vector2(120.0, -330.0) if codename == "zephyr" else Vector2(175.0, 0.0)
		var low_dmg: float = (58.0 if codename == "terra" else 50.0) * pwr
		if codename == "terra":
			f.floor_decal_requested.emit(f.position.x + float(f.facing) * 58.0, "crack", f.data["colors"]["accent"])
		f._begin_move({
			"tag": "low",
			"arms_used": 2,
			"startup": (0.068 if codename == "spark" else 0.09) / spd,
			"active": 0.10,
			"recovery": 0.16 / spd,
			"damage": low_dmg,
			"reach": low_reach,
			"y_offset": -24.0,
			"height": 46.0,
			"hit_height": Fighter.HitHeight.LOW,
			"starter_scale": 0.84,
			"hitstun": 0.34 if codename == "zephyr" else 0.28,
			"blockstun": 0.16,
			"knockback": low_kb,
			"lunge": low_lunge,
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif float(inp.get("move_x", 0.0)) * float(f.facing) > 0.35 and f.light_chain_step == 0:
		f.light_chain_step = 1
		f._begin_move(MoveData.build_6l(codename, spd, pwr))
	elif float(inp.get("move_x", 0.0)) * float(f.facing) < -0.35 and f.light_chain_step == 0:
		f.light_chain_step = 1
		f._begin_move(MoveData.build_4l(codename, spd, pwr))
	elif f.light_chain_step == 1:
		f.light_chain_step = 2
		f._begin_move({
			"tag": "light2",
			"arms_used": mini(arms + 1, 3),
			"startup": 0.075 / spd,
			"active": 0.09,
			"recovery": 0.15 / spd,
			"damage": 46.0 * pwr,
			"reach": 168.0 if codename == "mirage" else 134.0,
			"y_offset": -56.0,
			"height": 62.0,
			"hitstun": 0.30,
			"blockstun": 0.16,
			"knockback": Vector2(150.0, 0.0),
			"lunge": 115.0,
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif f.light_chain_step == 2:
		f.light_chain_step = 3
		var max_chain: int = int(f.data.get("max_light_chain", 3))
		var is_finisher: bool = (max_chain <= 3)
		var blaze_hot_finisher: bool = (codename == "blaze" and f.trait_value >= 60.0)
		f._begin_move({
			"tag": "light3",
			"arms_used": 4 if is_finisher else 3,
			"startup": (0.095 if is_finisher else 0.075) / spd,
			"active": 0.11 if is_finisher else 0.10,
			"recovery": (0.28 if is_finisher else 0.15) / spd,
			"damage": ((62.0 if is_finisher else 36.0) * (1.18 if blaze_hot_finisher else 1.0)) * pwr,
			"reach": (178.0 if codename == "mirage" else 144.0) if is_finisher else 138.0,
			"y_offset": -56.0,
			"height": 68.0,
			"hitstun": 0.34,
			"blockstun": 0.13 if is_finisher else 0.16,
			"knockback": Vector2(290.0, -145.0) if is_finisher else Vector2(115.0, 0.0),
			"lunge": 140.0 if is_finisher else 110.0,
			"venom": (codename == "spark" and f.trait_active_flag),
			"burn": blaze_hot_finisher,
			"ink_gain": 9.0 if is_finisher else 7.0,
			"sfx": "heavy_hit" if is_finisher else "light_hit",
			"heavy": false,
		})
	elif f.light_chain_step == 3:
		f.light_chain_step = 4
		var is_finisher4: bool = (int(f.data.get("max_light_chain", 3)) <= 4)
		var zephyr_launch: bool = (codename == "zephyr")
		f._begin_move({
			"tag": "light4",
			"arms_used": 4 if is_finisher4 else 3,
			"startup": (0.085 if is_finisher4 else 0.07) / spd,
			"active": 0.12 if is_finisher4 else 0.10,
			"recovery": (0.29 if is_finisher4 else 0.14) / spd,
			"damage": (58.0 if is_finisher4 else 36.0) * pwr,
			"reach": 150.0 if is_finisher4 else 140.0,
			"y_offset": -56.0,
			"height": 74.0 if is_finisher4 else 68.0,
			"hitstun": 0.42 if zephyr_launch else (0.38 if is_finisher4 else 0.34),
			"blockstun": 0.13 if is_finisher4 else 0.17,
			"knockback": Vector2(180.0, -340.0) if zephyr_launch else (Vector2(300.0, -165.0) if is_finisher4 else Vector2(110.0, 0.0)),
			"lunge": 145.0 if is_finisher4 else 115.0,
			"venom": (codename == "spark" and f.trait_active_flag),
			"ink_gain": 10.0 if is_finisher4 else 7.0,
			"sfx": "heavy_hit" if is_finisher4 else "light_hit",
			"heavy": false,
		})
	elif f.light_chain_step == 4:
		f.light_chain_step = 5
		f._begin_move({
			"tag": "light5",
			"arms_used": 4,
			"startup": 0.085 / spd,
			"active": 0.12,
			"recovery": 0.30 / spd,
			"damage": 56.0 * pwr,
			"reach": 152.0,
			"y_offset": -56.0,
			"height": 76.0,
			"hitstun": 0.38,
			"blockstun": 0.13,
			"knockback": Vector2(310.0, -165.0),
			"lunge": 150.0,
			"venom": (codename == "spark" and f.trait_active_flag),
			"ink_gain": 10.0,
			"sfx": "heavy_hit",
			"heavy": false,
		})
	else:
		f.light_chain_step = 1
		var is_spark_start: bool = (int(f.data.get("max_light_chain", 3)) >= 5)
		f._begin_move({
			"tag": "light",
			"arms_used": arms,
			"startup": 0.08 / spd,
			"active": 0.09,
			"recovery": 0.14 / spd,
			"damage": (30.0 if is_spark_start else 42.0) * pwr,
			"reach": 128.0,
			"y_offset": -56.0,
			"height": 58.0,
			"hitstun": 0.27,
			"blockstun": 0.15,
			"knockback": Vector2(105.0, 0.0) if is_spark_start else Vector2(145.0, 0.0),
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})


static func start_heavy(f: Fighter, inp: Dictionary) -> void:
	var spd: float = float(f.data["speed_mult"])
	var pwr: float = float(f.data["power_mult"])
	var codename: String = str(f.data["codename"])

	# Pre-jump 8H forgiveness: if pressing Up+Heavy during the first 3 jump frames on touch/keyboard, snap cleanly into grounded 8H Anti-Air.
	var prejump_up_heavy: bool = (not f.grounded and f.position.y > Fighter.FLOOR_Y - 28.0 and f.velocity.y < -150.0 and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))))
	if prejump_up_heavy:
		f.position.y = Fighter.FLOOR_Y
		f.velocity.y = 0.0
		f.grounded = true

	if not f.grounded:
		if codename == "cloud":
			# Cloud fires a 3-Bubble (or Overpressurized 5-Bubble!) Diagonal Aerial Spread!
			var overp_air: bool = (f.trait_value >= 1.0)
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 5,
				"startup": 0.12 / spd,
				"active": 0.12,
				"recovery": 0.21 / spd,
				"damage": 0.0,
				"spawn_proj": "bubble_spread",
				"cloud_overpressure": overp_air,
				"proj_dmg": (38.0 if overp_air else 44.0) * pwr,
				"ink_gain": 7.0,
				"sfx": "bubble",
				"heavy": true,
			})
			return
		elif codename == "spark":
			# Lightning Diagonal Dive-Kick!
			f.velocity = Vector2(float(f.facing) * 430.0, 440.0)
			f._begin_move({
				"tag": "meteor",
				"arms_used": 6,
				"startup": 0.10 / spd,
				"active": 0.18,
				"recovery": 0.16 / spd,
				"damage": 86.0 * pwr,
				"reach": 134.0,
				"y_offset": -24.0,
				"height": 84.0,
				"hit_height": Fighter.HitHeight.OVERHEAD,
				"hitstun": 0.38,
				"blockstun": 0.19,
				"knockback": Vector2(240.0, 260.0),
				"dash_speed": 430.0,
				"venom": true,
				"ink_gain": 11.0,
				"sfx": "clash",
				"heavy": true,
			})
			return
		elif codename == "zephyr":
			# 2-Hit Cyclone Air Slash that pops target UP to keep air combos going!
			f._begin_move({
				"tag": "air_cutter",
				"arms_used": 5,
				"startup": 0.10 / spd,
				"active": 0.20,
				"recovery": 0.16 / spd,
				"damage": 56.0 * pwr,
				"multi_hits": 2,
				"hit_interval": 0.09,
				"reach": 152.0,
				"y_offset": -46.0,
				"height": 96.0,
				"hit_height": Fighter.HitHeight.OVERHEAD,
				"hitstun": 0.40,
				"blockstun": 0.18,
				"knockback": Vector2(140.0, -290.0),
				"ink_gain": 10.0,
				"sfx": "whiff",
				"heavy": true,
			})
			return
		f._begin_move({
			"tag": "meteor",
			"arms_used": 6,
			"startup": 0.15 / spd,
			"active": 0.16,
			"recovery": 0.18 / spd,
			"damage": 98.0 * pwr,
			"reach": 132.0,
			"y_offset": -18.0,
			"height": 86.0,
			"hit_height": Fighter.HitHeight.OVERHEAD,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(220.0, 320.0),
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"knockdown": true,
		})
		return

	if bool(inp.get("down", false)):
		f._begin_move(MoveData.build_2h(codename, spd, pwr, f.trait_value))
		return

	if bool(inp.get("up_held", false)) or bool(inp.get("up_just", false)):
		f.invuln_timer = 0.14
		f._begin_move(MoveData.build_8h(codename, spd, pwr))
		return

	var mx_dir: float = float(inp.get("move_x", 0.0)) * float(f.facing)
	if mx_dir > 0.35:
		f._begin_move(MoveData.build_6h(codename, spd, pwr))
		return

	if mx_dir < -0.35:
		f._begin_move(MoveData.build_4h(codename, spd, pwr, f.trait_value))
		return

	# Cloud (Dumbo) Ground Heavy shoots a pressurized Hydro Bubble Cannon
	if codename == "cloud":
		var overp_g: bool = (f.trait_value >= 1.0)
		f._begin_move({
			"tag": "special_cast",
			"arms_used": 4,
			"startup": 0.16 / spd,
			"active": 0.10,
			"recovery": 0.25 / spd,
			"damage": 0.0,
			"spawn_proj": "bubble",
			"cloud_overpressure": overp_g,
			"proj_dmg": (76.0 if overp_g else 90.0) * pwr,
			"ink_gain": 7.0,
			"sfx": "bubble",
			"heavy": true,
		})
		return

	# Titan Ground Heavy: Pure armored high-power melee ground slam (100% Tidal Might = Guard Crush!)
	if codename == "titan":
		var tidal_crush: bool = (f.trait_value >= 100.0)
		f.super_armor_hits = 1
		f._begin_move({
			"tag": "titan_slam",
			"arms_used": 4,
			"startup": 0.18 / spd,
			"active": 0.14,
			"recovery": 0.24 / spd,
			"damage": (146.0 if tidal_crush else 112.0) * pwr,
			"reach": 172.0 if tidal_crush else 160.0,
			"y_offset": -44.0,
			"height": 84.0,
			"hitstun": 0.44,
			"blockstun": 0.22,
			"knockback": Vector2(360.0 if tidal_crush else 325.0, -210.0 if tidal_crush else -185.0),
			"guard_crush": tidal_crush,
			"consume_trait": "titan_crush" if tidal_crush else "",
			"ink_gain": 12.0,
			"sfx": "wall_bounce",
			"heavy": true,
			"knockdown": true,
			"lunge": 145.0,
		})
		return

	# Mirage Ground Heavy: Sea-Snake Whip with huge floor reach & trip!
	if codename == "mirage":
		f._begin_move({
			"tag": "mimic_snake",
			"arms_used": 3,
			"startup": 0.18 / spd,
			"active": 0.14,
			"recovery": 0.26 / spd,
			"damage": 100.0 * pwr,
			"reach": 184.0,
			"y_offset": -24.0,
			"height": 58.0,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(280.0, -135.0),
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"knockdown": true,
			"lunge": 140.0,
		})
		return

	# Zephyr (Air) Heavy: Wide sweeping Gale Cutter wind slash
	if codename == "zephyr":
		f._begin_move({
			"tag": "air_cutter",
			"arms_used": 4,
			"startup": 0.14 / spd,
			"active": 0.13,
			"recovery": 0.22 / spd,
			"damage": 94.0 * pwr,
			"reach": 168.0,
			"y_offset": -56.0,
			"height": 84.0,
			"hitstun": 0.36,
			"blockstun": 0.19,
			"knockback": Vector2(290.0, -170.0),
			"ink_gain": 11.0,
			"sfx": "whiff",
			"heavy": true,
			"lunge": 160.0,
		})
		return

	# Terra (Earth) Heavy: Armored Boulder Smash + seafloor crack (3 Shards = Emerald Shatter bonus spire!)
	if codename == "terra":
		f.super_armor_hits = 1
		var do_shatter: bool = (f.trait_value >= 3.0)
		f._begin_move({
			"tag": "earth_boulder",
			"arms_used": 4,
			"startup": 0.21 / spd,
			"active": 0.14,
			"recovery": 0.28 / spd,
			"damage": (126.0 if do_shatter else 106.0) * pwr,
			"reach": 156.0 if do_shatter else 150.0,
			"y_offset": -46.0,
			"height": 80.0,
			"terra_shatter": do_shatter,
			"hitstun": 0.42,
			"blockstun": 0.22,
			"knockback": Vector2(330.0, -210.0 if do_shatter else -190.0),
			"ink_gain": 12.0,
			"sfx": "wall_bounce",
			"heavy": true,
			"knockdown": true,
			"lunge": 125.0,
		})
		return

	# Blaze (Fire) Heavy: Flame Whip that inflicts Burn DoT! (Hot 60%+ Heat = +18% dmg!)
	if codename == "blaze":
		var hot_whip: bool = (f.trait_value >= 60.0)
		f._begin_move({
			"tag": "fire_whip",
			"arms_used": 4,
			"startup": 0.17 / spd,
			"active": 0.14,
			"recovery": 0.24 / spd,
			"damage": (104.0 if hot_whip else 92.0) * pwr,
			"reach": 164.0,
			"y_offset": -52.0,
			"height": 76.0,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(300.0, -155.0),
			"burn": true,
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"lunge": 155.0,
		})
		return

	# Aqua (Water) Heavy: Long-reach fluid Hydro Lash sweep (3 Flow = Tsunami Surge + Heal!)
	if codename == "aqua":
		var ts_surge: bool = (f.trait_value >= 3.0)
		f._begin_move({
			"tag": "water_lash",
			"arms_used": 4,
			"startup": 0.17 / spd,
			"active": 0.15,
			"recovery": 0.24 / spd,
			"damage": (122.0 if ts_surge else 100.0) * pwr,
			"reach": 192.0 if ts_surge else 178.0,
			"y_offset": -38.0,
			"height": 72.0,
			"aqua_tsunami": ts_surge,
			"hitstun": 0.40,
			"blockstun": 0.20,
			"knockback": Vector2(310.0, -160.0),
			"ink_gain": 12.0,
			"sfx": "bubble",
			"heavy": true,
			"knockdown": true,
			"lunge": 145.0,
		})
		return

	# Spark Ground Heavy: Venom Whip
	f._begin_move({
		"tag": "heavy",
		"arms_used": 3,
		"startup": 0.19 / spd,
		"active": 0.12,
		"recovery": 0.26 / spd,
		"damage": 98.0 * pwr,
		"reach": 150.0,
		"y_offset": -48.0,
		"height": 74.0,
		"hitstun": 0.38,
		"blockstun": 0.22,
		"knockback": Vector2(330.0, -150.0),
		"ink_gain": 12.0,
		"sfx": "heavy_hit",
		"heavy": true,
		"venom": true,
		"knockdown": false,
		"lunge": 185.0,
	})


static func start_grapple(f: Fighter, inp: Dictionary = {}) -> void:
	var spd: float = float(f.data["speed_mult"])
	var pwr: float = float(f.data["power_mult"])
	var codename: String = str(f.data.get("codename", ""))
	var mx: float = float(inp.get("move_x", 0.0))
	if mx * float(f.facing) < -0.45:
		f.throw_dir_choice = -1
	elif bool(inp.get("down", false)):
		f.throw_dir_choice = 2
	else:
		f.throw_dir_choice = 0
	# Pre-jump 8H forgiveness: if pressing Up+Heavy during the first 3 jump frames on touch/keyboard, snap cleanly into grounded 8H Anti-Air.
	var prejump_up_heavy: bool = (not f.grounded and f.position.y > Fighter.FLOOR_Y - 28.0 and f.velocity.y < -150.0 and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))))
	if prejump_up_heavy:
		f.position.y = Fighter.FLOOR_Y
		f.velocity.y = 0.0
		f.grounded = true

	if not f.grounded:
		f._begin_move(MoveData.build_air_throw(spd, pwr))
		return
	var g_reach: float = 106.0 * float(f.data.get("grapple_reach", 1.0))
	var g_dmg: float = 112.0 * pwr
	var g_titan_crush: bool = false
	if codename == "titan":
		f.super_armor_hits = 1
		g_dmg = 134.0 * pwr
		if f.trait_value >= 100.0:
			g_titan_crush = true
			g_dmg *= 1.24
	f._begin_move({
		"tag": "grapple",
		"arms_used": 3,
		"startup": (0.10 if codename == "titan" else 0.11) / spd,
		"active": 0.10,
		"recovery": 0.30 / spd,
		"damage": g_dmg,
		"reach": g_reach,
		"y_offset": -54.0,
		"height": 76.0,
		"is_grapple": true,
		"starter_scale": 0.84,
		"consume_trait": "titan_crush" if g_titan_crush else "",
		"ink_gain": 10.0,
		"sfx": "grapple",
		"heavy": true,
	})


var _pending_spec_mode: int = 0 # 0=normal, 1=free special, 2=EX special


static func start_special(f: Fighter, inp: Dictionary, opponent: Fighter) -> void:
	var spd: float = float(f.data["speed_mult"])
	var pwr: float = float(f.data["power_mult"])
	var codename: String = str(f.data["codename"])
	var is_down_spec: bool = bool(inp.get("down", false))
	var is_up_spec: bool = (not is_down_spec) and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false)))
	if is_up_spec and f.ink >= Fighter.SPECIAL_COST:
		f.ink = maxf(0.0, f.ink - Fighter.SPECIAL_COST)
		f._pending_spec_mode = 0
		f.ink_veil_requested.emit(f)
		SfxPlayer.play("ink_splat", 0.05, -4.0, 1.05)
		f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -56.0), f.data["colors"]["ink"], "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), f.data["colors"]["accent"], GameState.t("ink_veil_call"))
		f._begin_move({
			"tag": "ink_veil",
			"arms_used": 4,
			"startup": 0.08,
			"active": 0.04,
			"recovery": 0.12,
			"damage": 0.0,
			"reach": 0.0,
			"spec_cd": 0.45,
			"is_special": true,
			"no_hitbox": true,
		})
		return
	var blaze_ex: bool = (codename == "blaze" and f.trait_value >= 100.0)
	var is_ex: bool = (f.ex_prime_timer > 0.0 and f.ink >= Fighter.SPECIAL_COST) or blaze_ex
	if f.ex_prime_timer > 0.0 and f.ink >= Fighter.SPECIAL_COST:
		f.ex_prime_timer = 0.0
		if not blaze_ex:
			f.ink = maxf(0.0, f.ink - Fighter.SPECIAL_COST)
		f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -54.0), Color("#ffd166"), "")
		SfxPlayer.play("rage", 0.05, -7.0, 1.25)

	# Airborne Special (Air S) for all fighters!
	# Pre-jump 8H forgiveness: if pressing Up+Heavy during the first 3 jump frames on touch/keyboard, snap cleanly into grounded 8H Anti-Air.
	var prejump_up_heavy: bool = (not f.grounded and f.position.y > Fighter.FLOOR_Y - 28.0 and f.velocity.y < -150.0 and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))))
	if prejump_up_heavy:
		f.position.y = Fighter.FLOOR_Y
		f.velocity.y = 0.0
		f.grounded = true

	if not f.grounded:
		f._pending_spec_mode = 0
		f._begin_move(MoveData.build_air_s(codename, spd, pwr, is_ex))
		return

	# Forward + Special (6S) & Back + Special (4S) for all fighters!
	var spec_mx: float = float(inp.get("move_x", 0.0)) * float(f.facing)
	if not is_down_spec and spec_mx > 0.35:
		f._pending_spec_mode = 0
		f._begin_move(MoveData.build_6s(codename, spd, pwr, is_ex, f.trait_value))
		return
	if not is_down_spec and spec_mx < -0.35:
		f._pending_spec_mode = 0
		f._begin_move(MoveData.build_4s(codename, spd, pwr, is_ex, f.trait_value))
		return

	f._pending_spec_mode = 2 if is_ex else 1

	if is_down_spec:
		# Synchronized Down+Special: Tactical / Mobility / Close-Range Signature Move for ALL 8 fighters!
		match codename:
			"titan":
				# Armored Tidal Pull: long 4-arm yank toward Titan! (100% Tidal Might = extra shock dmg + stun)
				var t_full: bool = (f.trait_value >= 100.0)
				f.super_armor_hits = 1
				f._begin_move({
					"tag": "special_pull",
					"arms_used": 4,
					"startup": 0.16 / spd,
					"active": 0.16,
					"recovery": 0.28 / spd,
					"damage": (108.0 if t_full else 82.0) * pwr,
					"reach": 245.0 if t_full else 225.0,
					"y_offset": -54.0,
					"height": 76.0,
					"hitstun": 0.56 if t_full else 0.48,
					"blockstun": 0.24,
					"knockback": Vector2(-360.0, -100.0),
					"guard_crush": t_full,
					"consume_trait": "titan_crush" if t_full else "",
					"pull_in": true,
					"ink_gain": 0.0,
					"sfx": "grapple",
					"heavy": true,
					"is_special": true,
				})
				return
			"spark":
				# Shock Dash: high-speed electrified rush with 6 trailing arms!
				f._begin_move({
					"tag": "special_dash",
					"arms_used": 6,
					"startup": 0.10 / spd,
					"active": 0.24,
					"recovery": 0.22 / spd,
					"damage": 84.0 * pwr,
					"reach": 96.0,
					"y_offset": -52.0,
					"height": 78.0,
					"hitstun": 0.36,
					"blockstun": 0.20,
					"knockback": Vector2(280.0, -160.0),
					"dash_speed": 760.0,
					"venom": true,
					"ink_gain": 0.0,
					"blaze_ex_consume": blaze_ex,
					"sfx": "heavy_hit",
					"heavy": true,
					"is_special": true,
				})
				return
			"mirage":
				# Ink Mirage: puff decoy and blink behind opponent (or retreat if holding Back)
				var hold_back: bool = float(inp.get("move_x", 0.0)) * float(f.facing) < -0.5
				var target_x: float = f.position.x - float(f.facing) * 210.0
				if not hold_back and opponent != null:
					target_x = opponent.position.x + float(f.facing) * 115.0
				f.invuln_timer = 0.20
				f._begin_move({
					"tag": "special_blink",
					"arms_used": 4,
					"startup": 0.12 / spd,
					"active": 0.13,
					"recovery": 0.20 / spd,
					"damage": 68.0 * pwr,
					"reach": 124.0,
					"y_offset": -54.0,
					"height": 84.0,
					"centered": true,
					"hitstun": 0.36,
					"blockstun": 0.18,
					"knockback": Vector2(210.0, -120.0),
					"blink_x": clampf(target_x, Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0),
					"ink_gain": 0.0,
					"sfx": "ink_splat",
					"heavy": true,
					"is_special": true,
				})
				return
			"cloud":
				# Hydro Geyser: erupts under opponent's area (Overpressure Orb = Twin Geysers!)
				var gx: float = clampf(opponent.position.x if opponent != null else (f.position.x + float(f.facing) * 200.0), f.position.x - 360.0, f.position.x + 360.0)
				gx = clampf(gx, Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0)
				var overp_gy: bool = (f.trait_value >= 1.0)
				f._begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.14 / spd,
					"active": 0.14,
					"recovery": 0.22 / spd,
					"damage": 0.0,
					"spawn_proj": "geyser",
					"geyser_x": gx,
					"cloud_overpressure": overp_gy,
					"proj_dmg": (68.0 if overp_gy else 86.0) * pwr,
					"ink_gain": 0.0,
					"sfx": "bubble",
					"heavy": true,
					"is_special": true,
				})
				return
			"zephyr":
				# Rising Updraft: invincible sky-high cyclone leap!
				f.invuln_timer = 0.22
				f.air_dashes_left = 1
				f._begin_move({
					"tag": "special_updraft",
					"arms_used": 6,
					"startup": 0.09 / spd,
					"active": 0.24,
					"recovery": 0.22 / spd,
					"damage": 94.0 * pwr,
					"reach": 134.0,
					"y_offset": -64.0,
					"height": 124.0,
					"centered": true,
					"rise_vel": -610.0,
					"dash_speed": 220.0,
					"hitstun": 0.44,
					"blockstun": 0.18,
					"knockback": Vector2(180.0, -470.0),
					"ink_gain": 0.0,
					"sfx": "jet_dash",
					"heavy": true,
					"is_special": true,
				})
				return
			"terra":
				# Erupting Crystal Spire under opponent area (armor only on EX!)
				var shat_sp: bool = (f.trait_value >= 3.0)
				var sx: float = clampf(opponent.position.x if opponent != null else (f.position.x + float(f.facing) * 190.0), f.position.x - 320.0, f.position.x + 320.0)
				sx = clampf(sx, Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0)
				f.floor_decal_requested.emit(sx, "crack", Color("#10b981"))
				f._begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.15 / spd,
					"active": 0.14,
					"recovery": 0.24 / spd,
					"damage": 0.0,
					"spawn_proj": "earth_spire",
					"spire_x": sx,
					"terra_shatter": shat_sp,
					"grant_armor": 1 if is_ex else 0,
					"proj_dmg": (104.0 if shat_sp else 88.0) * pwr,
					"ink_gain": 0.0,
					"sfx": "wall_bounce",
					"heavy": true,
					"is_special": true,
				})
				return
			"blaze":
				# Invincible Dragon Flame Uppercut! (100% Heat = 3-Hit EX Dragon Inferno!)
				f.invuln_timer = 0.24 if blaze_ex else 0.22
				var hot_up: bool = (f.trait_value >= 60.0) or blaze_ex
				f._begin_move({
					"tag": "fire_upper",
					"arms_used": 6 if blaze_ex else 5,
					"startup": (0.075 if blaze_ex else 0.09) / spd,
					"active": 0.30 if blaze_ex else 0.26,
					"recovery": 0.26 / spd,
					"damage": (52.0 if blaze_ex else (56.0 if hot_up else 48.0)) * pwr,
					"multi_hits": 3 if blaze_ex else 2,
					"hit_interval": 0.085,
					"reach": 136.0 if blaze_ex else 124.0,
					"y_offset": -84.0,
					"height": 130.0 if blaze_ex else 124.0,
					"rise_vel": -590.0 if blaze_ex else -530.0,
					"dash_speed": 240.0 if blaze_ex else 210.0,
					"hitstun": 0.48 if blaze_ex else 0.44,
					"blockstun": 0.22 if blaze_ex else 0.20,
					"knockback": Vector2(240.0, -510.0) if blaze_ex else Vector2(210.0, -450.0),
					"burn": true,
					"ink_gain": 0.0,
					"blaze_ex_consume": blaze_ex,
					"sfx": "heavy_hit",
					"heavy": true,
					"is_special": true,
				})
				return
			"aqua":
				# Low Hydro-Jet Slide (ducks projectiles, sweeps feet!)
				f._begin_move({
					"tag": "water_slide",
					"arms_used": 4,
					"startup": 0.10 / spd,
					"active": 0.26,
					"recovery": 0.22 / spd,
					"damage": 84.0 * pwr,
					"reach": 116.0,
					"y_offset": -24.0,
					"height": 54.0,
					"dash_speed": 690.0,
					"hitstun": 0.36,
					"blockstun": 0.18,
					"knockback": Vector2(260.0, -210.0),
					"knockdown": true,
					"ink_gain": 0.0,
					"sfx": "jet_dash",
					"heavy": true,
					"is_special": true,
				})
				return
			"kraken":
				# Telegraphed Rising Abyssal Floor Tentacles (scaled down cleanly for playable Abyssos!)
				var tx: float = opponent.position.x if opponent != null else (f.position.x + float(f.facing) * 240.0)
				var kr_cnt: int = (3 if f.boss_phase >= 2 else (1 if f.ai_difficulty_level == GameState.AIDifficulty.EASY else 2)) if f.is_boss else (2 if f.trait_active_flag else 1)
				var kr_dmg: float = (78.0 if f.is_boss else 72.0) * pwr
				f._begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.18 / spd,
					"active": 0.14,
					"recovery": 0.32 / spd,
					"damage": 0.0,
					"spawn_proj": "abyss_tentacle",
					"tentacle_x": clampf(tx, Fighter.LEFT_WALL + 40.0, Fighter.RIGHT_WALL - 40.0),
					"tentacle_count": kr_cnt,
					"proj_dmg": kr_dmg,
					"ink_gain": 0.0,
					"sfx": "grapple",
					"heavy": true,
					"is_special": true,
				})
				return

	# Synchronized Neutral Special: ALWAYS Ranged / Projectile Shot across ALL 8 octopuses!
	if not is_ex and f.free_proj_active:
		f._pending_spec_mode = 0
		f._begin_move(MoveData.build_6s(codename, spd, pwr, false, f.trait_value))
		return
	match codename:
		"titan":
			# Seismic Shockwave projectile along seafloor (Armor on EX!)
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.17 / spd,
				"active": 0.12,
				"recovery": 0.24 / spd,
				"damage": 0.0,
				"spawn_proj": "shockwave",
				"grant_armor": 1 if is_ex else 0,
				"proj_dmg": 84.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "wall_bounce",
				"heavy": true,
				"is_special": true,
			})
		"spark":
			# Volt Orb: electrified cyan projectile that shocks & adds Venom!
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.12 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "volt_mine",
				"proj_dmg": 78.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "clash",
				"heavy": true,
				"is_special": true,
			})
		"mirage":
			# Shadow Ink Blade: fast spinning shuriken projectile across arena!
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.11 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "ink_blade",
				"proj_dmg": 76.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "whiff",
				"heavy": true,
				"is_special": true,
			})
		"cloud":
			# Ink Cloud Barrage: spawns drifting slowing dark ink cloud
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 3,
				"startup": 0.14 / spd,
				"active": 0.12,
				"recovery": 0.22 / spd,
				"damage": 0.0,
				"spawn_proj": "ink_cloud",
				"proj_dmg": 70.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "ink_splat",
				"heavy": true,
				"is_special": true,
			})
		"zephyr":
			# Tornado Spiral: launches lifting vertical cyclone!
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.13 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "tornado",
				"proj_dmg": 88.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "jet_dash",
				"heavy": true,
				"is_special": true,
			})
		"terra":
			# Rolling Boulder throw (Armor on EX! 3 Shards = Emerald Shatter bonus spire!)
			var shat_bd: bool = (f.trait_value >= 3.0)
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.18 / spd,
				"active": 0.12,
				"recovery": 0.24 / spd,
				"damage": 0.0,
				"spawn_proj": "boulder",
				"terra_shatter": shat_bd,
				"grant_armor": 1 if is_ex else 0,
				"proj_dmg": (100.0 if shat_bd else 84.0) * pwr,
				"ink_gain": 0.0,
				"sfx": "wall_bounce",
				"heavy": true,
				"is_special": true,
			})
		"blaze":
			# Magma Fireball that inflicts Burn (100% Heat = Twin Piercing EX Magma Blast!)
			var hot_fb: bool = (f.trait_value >= 60.0) or blaze_ex
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 5 if blaze_ex else 4,
				"startup": (0.12 if blaze_ex else 0.14) / spd,
				"active": 0.12,
				"recovery": 0.21 / spd,
				"damage": 0.0,
				"spawn_proj": "fireball",
				"ex_shot": blaze_ex,
				"blaze_ex_consume": blaze_ex,
				"proj_dmg": (90.0 if blaze_ex else (84.0 if hot_fb else 74.0)) * pwr,
				"ink_gain": 0.0,
				"sfx": "heavy_hit",
				"heavy": true,
				"is_special": true,
			})
		"aqua":
			# 2-Hit Cresting Tidal Wave (3 Flow = Tsunami Surge + Heal!)
			var ts_sp: bool = (f.trait_value >= 3.0)
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.15 / spd,
				"active": 0.12,
				"recovery": 0.22 / spd,
				"damage": 0.0,
				"spawn_proj": "tidal_wave",
				"aqua_tsunami": ts_sp,
				"proj_dmg": (58.0 if ts_sp else 48.0) * pwr,
				"ink_gain": 0.0,
				"sfx": "bubble",
				"heavy": true,
				"is_special": true,
			})
		"kraken":
			# Undulating Void Orbs (boss: 2 / 3 in P2; playable: 1 / 2 in Abyssal Surge)
			var orb_n: int = (3 if f.boss_phase >= 2 else 2) if f.is_boss else (3 if f.trait_active_flag else 2)
			var orb_d: float = (56.0 if f.is_boss else 52.0) * pwr
			f._begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.18 / spd,
				"active": 0.14,
				"recovery": 0.28 / spd,
				"damage": 0.0,
				"spawn_proj": "void_orb",
				"orb_count": orb_n,
				"proj_dmg": orb_d,
				"ink_gain": 0.0,
				"sfx": "ink_splat",
				"heavy": true,
				"is_special": true,
			})


static func start_super(f: Fighter, _opponent: Fighter) -> void:
	f.ink = 0.0
	f.invuln_timer = 0.34
	f.stat_supers += 1
	f.super_triggered.emit(f)
	SfxPlayer.play("super_burst", 0.03, -4.0)
	f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")

	var pwr: float = float(f.data["power_mult"])
	var codename: String = str(f.data["codename"])
	match codename:
		"titan":
			f._begin_move({
				"tag": "super_vortex",
				"arms_used": 8,
				"startup": 0.22,
				"active": 0.44,
				"recovery": 0.32,
				"damage": 88.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 175.0,
				"y_offset": -64.0,
				"height": 140.0,
				"centered": true,
				"hitstun": 0.46,
				"blockstun": 0.24,
				"knockback": Vector2(400.0, -260.0),
				"dash_speed": 260.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"spark":
			f._begin_move({
				"tag": "super_blitz",
				"arms_used": 8,
				"startup": 0.16,
				"active": 0.46,
				"recovery": 0.28,
				"damage": 53.0 * pwr,
				"multi_hits": 5,
				"hit_interval": 0.085,
				"reach": 178.0,
				"y_offset": -56.0,
				"height": 100.0,
				"hitstun": 0.42,
				"blockstun": 0.20,
				"knockback": Vector2(360.0, -210.0),
				"dash_speed": 420.0,
				"venom": true,
				"knockdown": true,
				"is_super": true,
				"sfx": "light_hit",
				"heavy": true,
			})
		"mirage":
			f._begin_move({
				"tag": "super_sweep",
				"arms_used": 8,
				"startup": 0.20,
				"active": 0.42,
				"recovery": 0.30,
				"damage": 82.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 250.0,
				"y_offset": -58.0,
				"height": 124.0,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(390.0, -230.0),
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"cloud":
			f.velocity.y = -320.0
			f.grounded = false
			f._begin_move({
				"tag": "super_nova",
				"arms_used": 8,
				"startup": 0.24,
				"active": 0.30,
				"recovery": 0.30,
				"damage": 0.0,
				"spawn_proj": "super_wave",
				"proj_dmg": 84.0 * pwr,
				"is_super": true,
				"sfx": "super_burst",
				"heavy": true,
			})
		"zephyr":
			f._begin_move({
				"tag": "super_hurricane",
				"arms_used": 8,
				"startup": 0.17,
				"active": 0.48,
				"recovery": 0.28,
				"damage": 54.0 * pwr,
				"multi_hits": 5,
				"hit_interval": 0.085,
				"reach": 195.0,
				"y_offset": -70.0,
				"height": 144.0,
				"centered": true,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(360.0, -320.0),
				"dash_speed": 340.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "jet_dash",
				"heavy": true,
			})
		"terra":
			f.super_armor_hits = 2
			f.floor_decal_requested.emit(f.position.x, "crack", Color("#10b981"))
			f._begin_move({
				"tag": "super_tectonic",
				"arms_used": 8,
				"startup": 0.22,
				"active": 0.44,
				"recovery": 0.30,
				"damage": 64.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 182.0,
				"y_offset": -58.0,
				"height": 130.0,
				"centered": true,
				"spawn_proj": "double_shockwave",
				"proj_dmg": 52.0 * pwr,
				"hitstun": 0.46,
				"blockstun": 0.24,
				"knockback": Vector2(390.0, -280.0),
				"knockdown": true,
				"is_super": true,
				"sfx": "wall_bounce",
				"heavy": true,
			})
		"blaze":
			f._begin_move({
				"tag": "super_inferno",
				"arms_used": 8,
				"startup": 0.18,
				"active": 0.46,
				"recovery": 0.28,
				"damage": 64.0 * pwr,
				"multi_hits": 4,
				"hit_interval": 0.10,
				"reach": 190.0,
				"y_offset": -60.0,
				"height": 124.0,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(380.0, -250.0),
				"dash_speed": 380.0,
				"burn": true,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"aqua":
			f._begin_move({
				"tag": "super_tsunami",
				"arms_used": 8,
				"startup": 0.20,
				"active": 0.30,
				"recovery": 0.28,
				"damage": 0.0,
				"spawn_proj": "super_wave",
				"proj_dmg": 84.0 * pwr,
				"is_super": true,
				"sfx": "super_burst",
				"heavy": true,
			})
		"kraken":
			var tgt_x: float = _opponent.position.x if _opponent != null else (f.position.x + float(f.facing) * 260.0)
			var sup_dmg: float = (66.0 if f.is_boss else 62.0) * pwr
			var sup_t_cnt: int = (3 if f.boss_phase >= 2 else 2) if f.is_boss else 2
			var sup_t_dmg: float = (62.0 if f.is_boss else 50.0) * pwr
			f._begin_move({
				"tag": "super_abyss",
				"arms_used": 8,
				"startup": 0.26,
				"active": 0.46,
				"recovery": 0.36,
				"damage": sup_dmg,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 192.0,
				"y_offset": -64.0,
				"height": 144.0,
				"centered": true,
				"spawn_proj": "abyss_tentacle",
				"tentacle_x": clampf(tgt_x, Fighter.LEFT_WALL + 40.0, Fighter.RIGHT_WALL - 40.0),
				"tentacle_count": sup_t_cnt,
				"proj_dmg": sup_t_dmg,
				"hitstun": 0.48,
				"blockstun": 0.26,
				"knockback": Vector2(410.0, -280.0),
				"dash_speed": 260.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})

	# Snap attacker immediately into coiled 8-arm Super windup pose so the brief activation freeze looks dramatic
	if not f.current_move.is_empty():
		f.step_cutscene_visual(0.016, {
			"arms_used": 8,
			"phase": "startup",
			"progress": 0.72,
			"tag": str(f.current_move.get("tag", "")),
			"spawn_proj": str(f.current_move.get("spawn_proj", "")),
		}, Vector2.ZERO, f.grounded)


