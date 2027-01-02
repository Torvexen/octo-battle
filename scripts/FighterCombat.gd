class_name FighterCombat
extends RefCounted
## Move lifecycle, hitbox emission, grapple throws, combo registration, hit reception, and KO logic for Fighter.

## Initializes fighter state, timers, and arm pool allocation for a new move dictionary.
static func begin_move(f: Fighter, move_dict: Dictionary) -> void:
	var m: Dictionary = move_dict.duplicate()
	var spec_mode: int = f._pending_spec_mode
	f._pending_spec_mode = 0
	f._special_ex_upgraded = false
	f._move_elapsed = 0.0
	if spec_mode == 1:
		m["is_free_special"] = true
		m["is_ex_special"] = false
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * 0.82
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * 0.82
		m["ink_gain"] = 4.0
		if not m.has("spec_cd"):
			m["spec_cd"] = 1.35 if str(m.get("spawn_proj", "")) != "" else 0.90
	elif spec_mode == 2:
		m["is_free_special"] = false
		m["is_ex_special"] = true
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * 1.18
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * 1.18
		m["ink_gain"] = 0.0
		m["ex_shot"] = true
		m["spec_cd"] = 0.25

	if int(m.get("grant_armor", 0)) > 0:
		f.super_armor_hits = maxi(f.super_armor_hits, int(m["grant_armor"]))
	if int(m.get("counter_hits", 0)) > 0:
		f.counter_hits_left = int(m["counter_hits"])
	else:
		f.counter_hits_left = 0
	var s_inv: float = float(m.get("startup_invuln", 0.0))
	if s_inv > 0.0:
		f.invuln_timer = maxf(f.invuln_timer, s_inv)

	# 8-Arm Biomechanical Reserve Bonus: in BALANCED stance, 3+ free reserve arms (and zero entangled) sharpen startup & boost power (+6%).
	if f.arm_system != null and f.arm_stance == Fighter.ArmStance.BALANCED and not bool(m.get("is_super", false)):
		if f.arm_system.count_free >= 3 and f.entangled_arms == 0:
			m["startup"] = maxf(0.06, float(m.get("startup", 0.12)) - 0.015)
			if float(m.get("damage", 0.0)) > 0.0:
				m["damage"] = float(m["damage"]) * 1.06
			if float(m.get("proj_dmg", 0.0)) > 0.0:
				m["proj_dmg"] = float(m["proj_dmg"]) * 1.06

	# Active 8-Arm Stance Tradeoffs (Barrage: high-risk offense; Anchor: defensive stability; Balanced: reserve speed/power)
	if not bool(m.get("is_super", false)):
		if f.arm_stance == Fighter.ArmStance.BARRAGE:
			if float(m.get("damage", 0.0)) > 0.0:
				m["damage"] = float(m["damage"]) * 1.16
			if float(m.get("proj_dmg", 0.0)) > 0.0:
				m["proj_dmg"] = float(m["proj_dmg"]) * 1.16
			m["recovery"] = float(m.get("recovery", 0.20)) * 0.99
			m["ink_gain"] = float(m.get("ink_gain", 0.0)) * 1.10
		elif f.arm_stance == Fighter.ArmStance.ANCHOR:
			if float(m.get("damage", 0.0)) > 0.0:
				m["damage"] = float(m["damage"]) * 0.94
			if float(m.get("proj_dmg", 0.0)) > 0.0:
				m["proj_dmg"] = float(m["proj_dmg"]) * 0.94

	# Entangle Friction: each tied arm adds +0.03s startup penalty to committed 3+ arm attacks.
	if f.entangled_arms >= 1 and int(m.get("arms_used", 1)) >= 3:
		m["startup"] = float(m.get("startup", 0.12)) + 0.03 * float(f.entangled_arms)

	# 8-Arm Overwhelm: attacking straight from Jet Dash / Wall-Leap / Ink Surge boosts reach (+10%) & wall knockback (+15%)!
	if f.overwhelm_timer > 0.0 and float(m.get("damage", 0.0)) > 0.0:
		f.overwhelm_timer = 0.0
		m["overwhelm_boost"] = true
		if float(m.get("reach", 0.0)) > 0.0:
			m["reach"] = float(m["reach"]) * 1.10
		if m.has("knockback"):
			var okb: Vector2 = m["knockback"]
			m["knockback"] = Vector2(okb.x * 1.15, okb.y)
		f.spawn_vfx.emit("bubble_pop", f.position + Vector2(float(f.facing) * 24.0, -56.0), Color("#38bdf8"), "")
		f.spawn_vfx.emit("overwhelm_surge", f.position + Vector2(float(f.facing) * 28.0, -56.0), Color("#38bdf8"), "")

	if bool(m.get("is_special", false)):
		f.special_cooldown = float(m.get("spec_cd", 0.90))
		f.special_cooldown_max = maxf(0.1, f.special_cooldown)

	# Trigger elemental Ink Pool synergy when executing a Special or Heavy inside own Ink Pool!
	if f.in_ink_veil and f.ink_synergy_cd <= 0.0 and str(m.get("tag", "")) != "ink_veil":
		var can_syn: bool = bool(m.get("is_special", false)) or (bool(m.get("heavy", false)) and not bool(m.get("is_grapple", false)) and not bool(m.get("is_super", false)))
		if can_syn:
			f.ink_synergy_cd = 1.1
			f.ink_synergy_requested.emit(f)

	var h_type: int = int(m.get("hit_height", Fighter.HitHeight.MID))
	if bool(m.get("is_grapple", false)):
		f.spawn_vfx.emit("grab_telegraph", f.position + Vector2(float(f.facing) * 34.0, -54.0), Color("#f43f5e"), "")
	elif h_type == Fighter.HitHeight.OVERHEAD:
		f.spawn_vfx.emit("overhead_flash", f.position + Vector2(float(f.facing) * 18.0, -96.0), Color("#fbbf24"), "")
		SfxPlayer.play("ui_move", 0.05, -6.0, 1.45)
	elif h_type == Fighter.HitHeight.LOW:
		f.spawn_vfx.emit("low_flash", f.position + Vector2(float(f.facing) * 28.0, -14.0), Color("#38bdf8"), "")
	elif bool(m.get("heavy", false)) and not bool(m.get("is_grapple", false)) and not bool(m.get("is_super", false)):
		f.spawn_vfx.emit("heavy_charge", f.position + Vector2(float(f.facing) * 16.0, -56.0), f.data["colors"]["accent"], "")

	var codename: String = str(f.data.get("codename", ""))
	if bool(m.get("is_super", false)) and f.super_heal_pct > 0.0:
		var heal_amt: float = f.max_hp * f.super_heal_pct
		f.hp = minf(f.max_hp, f.hp + heal_amt)
		f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -56.0), Color("#4ade80"), "")
	var dmg_mult: float = f.dmg_deal_mult * (1.18 if f.rage_active else 1.0)
	if f.is_boss and f.boss_phase >= 2:
		dmg_mult *= 1.08
	if f.combo_bonus_mult > 0.0 and f.combo_hits > 0:
		dmg_mult *= (1.0 + minf(0.30, float(f.combo_hits) * f.combo_bonus_mult))
	if not f.grounded and str(m.get("tag", "")) in ["air_light", "meteor", "air_cutter"]:
		dmg_mult *= 1.15
		if codename == "zephyr" and f.trait_value > 0.0:
			dmg_mult *= (1.0 + f.trait_value * 0.10)
	if codename == "mirage" and f.trait_value >= 75.0 and float(m.get("damage", 0.0)) > 0.0:
		dmg_mult *= 1.28
		m["ink_debuff"] = true
		m["mirage_ambush"] = true
	if dmg_mult != 1.0:
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * dmg_mult
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * dmg_mult
	f.current_move = m
	f.cancel_window = false
	f.multi_hits_left = int(m.get("multi_hits", 1))
	f.multi_hit_timer = 0.0
	f.state = Fighter.State.ATTACK_STARTUP
	f.state_timer = float(m["startup"])
	f.squash = Vector2(0.91, 1.11)
	if f.grounded:
		f.velocity.x *= 0.25
	var bstep: float = float(m.get("backstep_vel", 0.0))
	if bstep > 0.0:
		f.velocity.x = -float(f.facing) * bstep
	var shop_y: float = float(m.get("startup_hop_y", 0.0))
	if shop_y < 0.0:
		f.velocity.y = shop_y
		f.grounded = false
	SfxPlayer.play("whiff", 0.12, -11.0, -1.0, f.position.x)
	if bool(m.get("heavy", false)) and not bool(m.get("is_super", false)):
		SfxPlayer.play_vocal(str(f.data.get("codename", "")), "attack", f.position.x)


## Transitions a move into ATTACK_ACTIVE, firing projectiles, traps, and hitbox VFX as configured.
static func enter_attack_active(f: Fighter, opponent: Fighter) -> void:
	f.state = Fighter.State.ATTACK_ACTIVE
	f.state_timer = float(f.current_move["active"])
	f.squash = Vector2(1.18, 0.86)

	var rise_v: float = float(f.current_move.get("rise_vel", 0.0))
	if rise_v != 0.0:
		f.velocity.y = rise_v
		f.grounded = false

	# Forward lunge for heavy strikes
	var lunge: float = float(f.current_move.get("lunge", 0.0))
	if lunge > 0.0 and f.grounded:
		f.velocity.x = float(f.facing) * lunge

	# Unmistakable per-strike VFX silhouette (separate visual feel for Light, Heavy, Sweep, Launch, Overhead, Grab, Special)
	var m_tag_vfx: String = str(f.current_move.get("tag", ""))
	var is_sup_vfx: bool = bool(f.current_move.get("is_super", false))
	var acc_col: Color = f.data["colors"]["accent"]
	var reach_vfx: float = float(f.current_move.get("reach", 120.0)) * float(f.data.get("body_scale", 1.0))
	var y_off_vfx: float = float(f.current_move.get("y_offset", -56.0)) * float(f.data.get("body_scale", 1.0))
	var strike_pt := f.position + Vector2(float(f.facing) * maxf(54.0, reach_vfx * 0.55), y_off_vfx)
	if not is_sup_vfx:
		if bool(f.current_move.get("is_grapple", false)):
			f.spawn_vfx.emit("grab_vortex", f.position + Vector2(float(f.facing) * 64.0, -52.0), Color("#f43f5e"), "")
		elif int(f.current_move.get("hit_height", Fighter.HitHeight.MID)) == Fighter.HitHeight.OVERHEAD and bool(f.current_move.get("heavy", false)):
			f.spawn_vfx.emit("overhead_smash", strike_pt, Color("#fbbf24"), "")
		elif m_tag_vfx.begins_with("cmd_8h") or m_tag_vfx == "anti_air":
			f.spawn_vfx.emit("launch_pillar", f.position + Vector2(float(f.facing) * 48.0, -78.0), acc_col, "")
		elif m_tag_vfx.begins_with("cmd_2h") or m_tag_vfx == "low_heavy":
			f.spawn_vfx.emit("sweep_wave", Vector2(f.position.x + float(f.facing) * 72.0, Fighter.FLOOR_Y - 14.0), acc_col, "")
		elif bool(f.current_move.get("is_special", false)) and str(f.current_move.get("spawn_proj", "")) == "":
			var sp_code: String = str(f.data.get("codename", ""))
			var cast_v: String = "cast_fire" if sp_code == "blaze" else ("cast_water" if sp_code == "aqua" else ("cast_volt" if sp_code == "spark" else ("cast_earth" if sp_code == "terra" else ("cast_air" if sp_code == "zephyr" else "cast_ink"))))
			f.spawn_vfx.emit(cast_v, strike_pt, acc_col, "")
			f.spawn_vfx.emit("swing_heavy", strike_pt, acc_col, "")
		elif bool(f.current_move.get("heavy", false)) and str(f.current_move.get("spawn_proj", "")) == "":
			f.spawn_vfx.emit("swing_heavy", strike_pt, acc_col, "")
		elif float(f.current_move.get("damage", 0.0)) > 0.0:
			if m_tag_vfx in ["light3", "light4", "light5"]:
				f.spawn_vfx.emit("swing_heavy", strike_pt, acc_col.lightened(0.15), "")
			else:
				f.spawn_vfx.emit("swing_light", strike_pt, acc_col, "")

	if str(f.current_move.get("tag", "")) in ["titan_slam", "earth_boulder"] or bool(f.current_move.get("floor_crack", false)):
		f.floor_decal_requested.emit(f.position.x + float(f.facing) * 65.0, "crack", f.data["colors"]["accent"])
	elif str(f.current_move.get("tag", "")) in ["fire_upper", "super_inferno", "fire_whip"]:
		f.spawn_vfx.emit("rage_flame", f.position + Vector2(float(f.facing) * 42.0, -64.0), Color("#fb923c"), "")

	# Archetype trait gain / full-charge rewards (e.g. Titan 4S Anchor Brace, Blaze 6L/4S, Cloud 4S Meditate, Zephyr 8H)
	var t_set: float = float(f.current_move.get("trait_set", -1.0))
	var t_gain: float = float(f.current_move.get("trait_gain", 0.0))
	if t_set >= 0.0 or t_gain > 0.0:
		var t_code: String = str(f.data.get("codename", ""))
		if t_set >= 0.0:
			f.trait_value = minf(f.trait_max, t_set)
		else:
			f.trait_value = minf(f.trait_max, f.trait_value + t_gain)
		if t_code == "zephyr":
			f.trait_timer = 3.6
			f.trait_active_flag = (f.trait_value >= 1.0)
			f.air_dashes_left = 1
		elif t_code == "cloud":
			f.trait_active_flag = (f.trait_value >= 1.0)
		elif t_code == "blaze":
			f.trait_timer = 2.6
			f.trait_active_flag = (f.trait_value >= 100.0)
		elif t_code == "titan":
			f.trait_active_flag = (f.trait_value >= 100.0)
		elif t_code == "mirage":
			f.trait_active_flag = (f.trait_value >= 75.0)
		elif t_code == "spark":
			if f.trait_value >= 100.0 and not f.trait_active_flag:
				f.trait_active_flag = true
				f.trait_timer = 5.0
		if str(f.current_move.get("tag", "")) == "cmd_4s_stance" and t_code == "titan":
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), f.data["colors"]["accent"], GameState.t("call_brace"))
		elif t_code == "cloud" and str(f.current_move.get("tag", "")) == "cmd_4s_stance":
			f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")

	FighterTraits.on_active_move_triggers(f, opponent)

	if bool(f.current_move.get("clear_projs", false)):
		f.projectile_shield_triggered.emit(f, 165.0)
	if bool(f.current_move.get("cross_through", false)):
		f.position.x = clampf(f.position.x + float(f.facing) * 72.0, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
	if bool(f.current_move.get("spawn_clone", false)):
		var cl_trap := Projectile.new()
		cl_trap.setup(f.player_idx, "ink_clone", f.position + Vector2(0.0, -48.0), Vector2.ZERO, 60.0 * float(f.data["power_mult"]), 44.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 3.4, true)
		cl_trap.is_free_shot = bool(f.current_move.get("is_free_special", false))
		f.spawn_projectile.emit(cl_trap)

	# Mirage Ink Blink teleport + spawn exploding Ink Clone decoy trap at departure spot!
	if f.current_move.has("blink_x"):
		var clone := Projectile.new()
		clone.setup(f.player_idx, "ink_clone", f.position + Vector2(0.0, -48.0), Vector2.ZERO, 62.0 * float(f.data["power_mult"]), 44.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 3.6, true)
		f.spawn_projectile.emit(clone)
		f.floor_decal_requested.emit(f.position.x, "ink", f.data["colors"]["ink"])
		f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -56.0), f.data["colors"]["ink"], "")
		f.position.x = float(f.current_move["blink_x"])
		if opponent != null:
			f.facing = 1 if opponent.position.x > f.position.x else -1
		f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
		SfxPlayer.play("ink_splat", 0.08, -7.0)

	# Projectile spawns (Cloud Heavy / Bubble Spread / Shockwave / Down+Special / Elementals / Super)
	var proj_kind: String = str(f.current_move.get("spawn_proj", ""))
	if proj_kind != "":
		var dmg: float = float(f.current_move.get("proj_dmg", 80.0))
		var free_shot: bool = bool(f.current_move.get("is_free_special", false))
		if proj_kind == "bubble_spread":
			var spread_origin := f.position + Vector2(float(f.facing) * 44.0, -36.0)
			f.spawn_vfx.emit("cast_bubble", spread_origin, f.data["colors"]["accent"], "")
			var overp_spread: bool = bool(f.current_move.get("cloud_overpressure", false))
			var vels: Array[Vector2] = [Vector2(float(f.facing) * 320.0, 340.0), Vector2(float(f.facing) * 420.0, 260.0), Vector2(float(f.facing) * 510.0, 175.0)]
			if overp_spread:
				f.velocity.y = minf(f.velocity.y, -230.0)
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -130.0), f.data["colors"]["accent"], GameState.t("call_overpressure"))
				vels = [Vector2(float(f.facing) * 260.0, 380.0), Vector2(float(f.facing) * 350.0, 310.0), Vector2(float(f.facing) * 440.0, 240.0), Vector2(float(f.facing) * 520.0, 170.0), Vector2(float(f.facing) * 600.0, 100.0)]
			for b_vel in vels:
				var bp := Projectile.new()
				bp.setup(f.player_idx, "bubble", spread_origin, b_vel, dmg, 20.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.4, false)
				bp.is_free_shot = free_shot
				f.spawn_projectile.emit(bp)
			SfxPlayer.play("bubble", 0.08, -6.0)
			return
		elif proj_kind == "double_shockwave":
			f.spawn_vfx.emit("cast_earth", Vector2(f.position.x, Fighter.FLOOR_Y - 12.0), f.data["colors"]["accent"], "")
			for dir_s in [-1.0, 1.0]:
				var sw := Projectile.new()
				sw.setup(f.player_idx, "shockwave", Vector2(f.position.x + dir_s * 56.0, Fighter.FLOOR_Y - 18.0), Vector2(dir_s * 570.0, 0.0), dmg, 34.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.95, false)
				sw.is_free_shot = free_shot
				f.spawn_projectile.emit(sw)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
			return
		elif proj_kind == "void_orb":
			var start_vo := f.position + Vector2(float(f.facing) * 68.0, -64.0)
			f.spawn_vfx.emit("cast_ink", start_vo, Color("#a855f7"), "")
			var orb_n: int = clampi(int(f.current_move.get("orb_count", 2)), 1, 3)
			for o_i in range(orb_n):
				var vo := Projectile.new()
				var spd_o: float = 420.0 + float(o_i) * 95.0
				var yo: float = -float(o_i) * 28.0
				vo.setup(f.player_idx, "void_orb", start_vo + Vector2(float(f.facing) * float(o_i) * 16.0, yo), Vector2(float(f.facing) * spd_o, 0.0), dmg, 26.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.1, true)
				vo.is_free_shot = free_shot
				f.spawn_projectile.emit(vo)
			SfxPlayer.play("ink_splat", 0.06, -5.0)
			return
		elif proj_kind == "abyss_tentacle":
			var tx0: float = float(f.current_move.get("tentacle_x", f.position.x + float(f.facing) * 220.0))
			var tc: int = clampi(int(f.current_move.get("tentacle_count", 2)), 1, 3)
			var offsets: Array[float] = []
			if tc == 1:
				offsets = [0.0]
			elif tc == 2:
				offsets = [-78.0, 78.0]
			else:
				offsets = [-110.0, 0.0, 110.0]
			var tele_t: float = f.boss_tentacle_telegraph
			for t_i in range(offsets.size()):
				var rx: float = clampf(tx0 + offsets[t_i], Fighter.LEFT_WALL + 40.0, Fighter.RIGHT_WALL - 40.0)
				var st_d: float = tele_t + float(t_i) * (0.14 if f.boss_phase >= 2 else 0.18)
				var tent := Projectile.new()
				tent.telegraph_duration = st_d
				tent.setup(f.player_idx, "abyss_tentacle", Vector2(rx, Fighter.FLOOR_Y - 48.0), Vector2.ZERO, dmg, 34.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, st_d + 0.44, false)
				tent.knockback = Vector2(260.0, -410.0)
				f.spawn_projectile.emit(tent)
			SfxPlayer.play("grapple", 0.06, -4.0, 0.78)
			return
		var start_p := f.position + Vector2(float(f.facing) * 68.0, -64.0)
		# Multi-projectile / custom-spawn specials return early without allocating a base Projectile node.
		if proj_kind == "bubble_arc":
			f.spawn_vfx.emit("cast_bubble", start_p, f.data["colors"]["accent"], "")
			var ba := Projectile.new()
			ba.setup(f.player_idx, "bubble", start_p, Vector2(float(f.facing) * 500.0, -290.0), dmg, 26.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.0, false)
			ba.is_free_shot = free_shot
			f.spawn_projectile.emit(ba)
			if bool(f.current_move.get("cloud_overpressure", false)):
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -130.0), f.data["colors"]["accent"], GameState.t("call_overpressure"))
				var ba2 := Projectile.new()
				ba2.setup(f.player_idx, "bubble", start_p + Vector2(-float(f.facing) * 14.0, -18.0), Vector2(float(f.facing) * 320.0, -370.0), dmg * 0.9, 24.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.1, false)
				ba2.is_free_shot = free_shot
				f.spawn_projectile.emit(ba2)
			SfxPlayer.play("bubble", 0.08, -6.0)
			return
		elif proj_kind == "volt_spark_trap":
			var tr_n: int = clampi(int(f.current_move.get("trap_count", 1)), 1, 2)
			f.spawn_vfx.emit("cast_electric", f.position + Vector2(float(f.facing) * 52.0, -48.0), f.data["colors"]["accent"], "")
			for ti in range(tr_n):
				var tx_off: float = float(f.facing) * (34.0 + float(ti) * 46.0)
				var vp := Projectile.new()
				vp.setup(f.player_idx, "volt_mine", f.position + Vector2(tx_off, -48.0 - float(ti) * 28.0), Vector2.ZERO, dmg, 28.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.8, false, true)
				vp.is_free_shot = free_shot
				f.spawn_projectile.emit(vp)
			SfxPlayer.play("clash", 0.08, -7.0, 1.32)
			return
		elif proj_kind == "wind_gust":
			f.spawn_vfx.emit("cast_air", f.position + Vector2(float(f.facing) * 30.0, -52.0), f.data["colors"]["accent"], "")
			var wg := Projectile.new()
			wg.setup(f.player_idx, "tornado", f.position + Vector2(float(f.facing) * 36.0, -52.0), Vector2(float(f.facing) * 210.0, 0.0), dmg, 34.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.25, false)
			wg.is_free_shot = free_shot
			f.spawn_projectile.emit(wg)
			SfxPlayer.play("jet_dash", 0.08, -6.0, 1.15)
			return
		elif proj_kind == "aqua_wave_small":
			var aw_pos := Vector2(f.position.x + float(f.facing) * 42.0, Fighter.FLOOR_Y - 40.0)
			f.spawn_vfx.emit("cast_water", aw_pos, f.data["colors"]["accent"], "")
			var aw := Projectile.new()
			aw.setup(f.player_idx, "tidal_wave", aw_pos, Vector2(float(f.facing) * 410.0, 0.0), dmg, 36.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.3, false)
			aw.is_free_shot = free_shot
			f.spawn_projectile.emit(aw)
			SfxPlayer.play("bubble", 0.08, -5.0, 1.12)
			return
		var proj := Projectile.new()
		if proj_kind == "bubble":
			f.spawn_vfx.emit("cast_bubble", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "bubble", start_p, Vector2(float(f.facing) * 680.0, 0.0), dmg, 26.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.8, false)
			if bool(f.current_move.get("cloud_overpressure", false)):
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -130.0), f.data["colors"]["accent"], GameState.t("call_overpressure"))
				var b2 := Projectile.new()
				b2.setup(f.player_idx, "bubble", start_p + Vector2(-float(f.facing) * 18.0, -24.0), Vector2(float(f.facing) * 520.0, 45.0), dmg, 23.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.8, false)
				b2.is_free_shot = free_shot
				f.spawn_projectile.emit(b2)
			SfxPlayer.play("bubble", 0.08, -6.0)
		elif proj_kind == "shockwave":
			f.floor_decal_requested.emit(f.position.x + float(f.facing) * 60.0, "crack", Color("#f59e0b"))
			var sw_pos := Vector2(f.position.x + float(f.facing) * 72.0, Fighter.FLOOR_Y - 18.0)
			f.spawn_vfx.emit("cast_earth", sw_pos, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "shockwave", sw_pos, Vector2(float(f.facing) * 570.0, 0.0), dmg, 34.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.95, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "ink_cloud":
			f.spawn_vfx.emit("cast_ink", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "ink_cloud", start_p, Vector2(float(f.facing) * 440.0, -15.0), dmg, 54.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.8, true)
			SfxPlayer.play("ink_splat", 0.08, -6.0)
		elif proj_kind == "volt_mine":
			f.spawn_vfx.emit("cast_electric", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "volt_mine", start_p, Vector2(float(f.facing) * 470.0, -6.0), dmg, 28.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 3.0, false, true)
			SfxPlayer.play("clash", 0.08, -7.0, 1.25)
		elif proj_kind == "ink_blade":
			f.spawn_vfx.emit("cast_ink", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "ink_blade", start_p, Vector2(float(f.facing) * 760.0, 0.0), dmg, 24.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.5, true)
			SfxPlayer.play("whiff", 0.08, -6.0, 1.2)
		elif proj_kind == "geyser":
			var gx_pos: float = float(f.current_move.get("geyser_x", f.position.x + float(f.facing) * 180.0))
			f.spawn_vfx.emit("cast_water", Vector2(gx_pos, Fighter.FLOOR_Y - 12.0), f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "geyser", Vector2(gx_pos, Fighter.FLOOR_Y - 48.0), Vector2.ZERO, dmg, 44.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.72, false)
			if bool(f.current_move.get("cloud_overpressure", false)):
				var gx2: float = clampf(gx_pos + float(f.facing) * 86.0, Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0)
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -130.0), f.data["colors"]["accent"], GameState.t("call_overpressure"))
				var gp2 := Projectile.new()
				gp2.setup(f.player_idx, "geyser", Vector2(gx2, Fighter.FLOOR_Y - 48.0), Vector2.ZERO, dmg * 0.85, 42.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.72, false)
				f.spawn_projectile.emit(gp2)
			SfxPlayer.play("bubble", 0.06, -5.0, 0.85)
		elif proj_kind == "tornado":
			f.spawn_vfx.emit("cast_air", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "tornado", start_p, Vector2(float(f.facing) * 380.0, 0.0), dmg, 38.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 1.8, false)
			SfxPlayer.play("jet_dash", 0.08, -6.0)
		elif proj_kind == "boulder":
			f.spawn_vfx.emit("cast_earth", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "boulder", start_p, Vector2(float(f.facing) * 430.0, -160.0), dmg, 32.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 2.2, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "earth_spire":
			var sp_x: float = float(f.current_move.get("spire_x", f.position.x + float(f.facing) * 180.0))
			f.spawn_vfx.emit("cast_earth", Vector2(sp_x, Fighter.FLOOR_Y - 12.0), f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "earth_spire", Vector2(sp_x, Fighter.FLOOR_Y - 48.0), Vector2.ZERO, dmg, 42.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.65, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "fireball":
			f.spawn_vfx.emit("cast_fire", start_p, f.data["colors"]["accent"], "")
			var is_ex_fb: bool = bool(f.current_move.get("ex_shot", false))
			proj.setup(f.player_idx, "fireball", start_p, Vector2(float(f.facing) * (720.0 if is_ex_fb else 630.0), 0.0), dmg, 34.0 if is_ex_fb else 26.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 2 if is_ex_fb else 1, 1.9, false, false, true)
			if is_ex_fb:
				var fb2 := Projectile.new()
				fb2.setup(f.player_idx, "fireball", start_p + Vector2(-float(f.facing) * 12.0, -24.0), Vector2(float(f.facing) * 650.0, -90.0), dmg * 0.6, 24.0, Color("#fde047"), f.data["colors"]["ink"], 1, 1.6, false, false, true)
				f.spawn_projectile.emit(fb2)
			SfxPlayer.play("heavy_hit", 0.08, -7.0, 1.35)
		elif proj_kind == "tidal_wave":
			var tw_pos := Vector2(f.position.x + float(f.facing) * 76.0, Fighter.FLOOR_Y - 44.0)
			f.spawn_vfx.emit("cast_water", tw_pos, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "tidal_wave", tw_pos, Vector2(float(f.facing) * 460.0, 0.0), dmg, 46.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 2, 1.8, false)
			SfxPlayer.play("bubble", 0.08, -5.0)
		elif proj_kind == "super_wave":
			f.spawn_vfx.emit("cast_water", start_p, f.data["colors"]["accent"], "")
			proj.setup(f.player_idx, "super_wave", start_p, Vector2(float(f.facing) * 660.0, 20.0), dmg, 62.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 3, 2.2, true)
			SfxPlayer.play("super_burst", 0.05, -5.0)
		proj.is_free_shot = free_shot
		f.spawn_projectile.emit(proj)


## Applies lunge, dash, hop, and drag velocity rules while a fighter is attacking.
static func update_attack_movement(f: Fighter, dt: float) -> void:
	var d_spd: float = float(f.current_move.get("dash_speed", 0.0))
	if f.state == Fighter.State.ATTACK_ACTIVE and d_spd > 0.0:
		f.velocity.x = float(f.facing) * d_spd
		if str(f.current_move.get("tag", "")) == "special_dash":
			f._vfx_accum_trait += dt
			if f._vfx_accum_trait >= 0.028:
				f._vfx_accum_trait = fmod(f._vfx_accum_trait, 0.028)
				f.spawn_vfx.emit("spark", f.position + Vector2(-float(f.facing) * 30.0, -52.0), f.data["colors"]["accent"], "")
	elif str(f.current_move.get("tag", "")) == "super_nova":
		f.velocity.y = lerpf(f.velocity.y, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		f.velocity.x = lerpf(f.velocity.x, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		f._apply_physics(dt, false)
		return
	else:
		f.velocity.x = lerpf(f.velocity.x, 0.0, clampf(dt * (9.0 if f.grounded else 2.2), 0.0, 1.0))
	f._apply_physics(dt)


## Emits attack_hit_attempt during active strike frames when multi_hits_left > 0.
static func emit_active_hit_if_ready(f: Fighter, dt: float) -> void:
	if f.state != Fighter.State.ATTACK_ACTIVE or f.current_move.is_empty():
		return
	if float(f.current_move.get("damage", 0.0)) <= 0.0:
		return
	if f.multi_hit_timer > 0.0:
		f.multi_hit_timer -= dt
		return
	if f.multi_hits_left <= 0:
		return
	var hb: Rect2 = f.get_active_hitbox_world()
	if hb.size.x > 0.0:
		f.attack_hit_attempt.emit(f, f.current_move, hb)


## Updates attacker combo state, cancel eligibility, and grapple hold transition when a strike connects.
static func notify_hit_connected(f: Fighter, was_grapple: bool, target: Fighter) -> void:
	f.multi_hits_left -= 1
	f.multi_hit_timer = float(f.current_move.get("hit_interval", 0.14))
	f.cancel_window = true
	f.light_buf_timer = 0.0
	f.heavy_buf_timer = 0.0
	var codename: String = str(f.data.get("codename", ""))
	var base_ink_gain: float = float(f.current_move.get("ink_gain", 6.0))
	if codename == "aqua" and f.trait_value > 0.0:
		base_ink_gain *= (1.0 + f.trait_value * 0.20)
	var mom_ink_mult: float = 1.35 if f.momentum_timer > 0.0 else 1.0
	if f.ink_gain_lock_timer <= 0.0:
		f.ink = minf(Fighter.INK_MAX, f.ink + base_ink_gain * f.ink_gain_mult * mom_ink_mult)
	FighterTraits.on_melee_hit_connected(f, codename)
	if was_grapple and is_instance_valid(target):
		f.stat_grapples += 1
		f.grapple_target = target
		f.state = Fighter.State.GRAPPLE_HOLD
		f.state_timer = 0.38
		f.grapple_hold_elapsed = 0.0
		f.grapple_pummel_done = false
		target.grappled_by = f
		target.enter_grappled(codename == "cloud")


## Places the defender into GRAPPLED state when caught by a throw or bubble trap.
static func enter_grappled(f: Fighter, bubble_trap: bool = false) -> void:
	f.state = Fighter.State.GRAPPLED
	f.is_bubble_trapped = bubble_trap
	f.velocity = Vector2.ZERO
	f.current_move = {}
	f.super_armor_hits = 0
	f.round_armor_hits = 0


## Releases a Suction-Lock grapple hold into a directional throw or slam.
static func release_grapple_throw(f: Fighter) -> void:
	if is_instance_valid(f.grapple_target):
		f.grapple_target.is_bubble_trapped = false
		f.grapple_target.grappled_by = null
		var codename: String = str(f.data.get("codename", ""))
		var dmg: float = float(f.current_move.get("damage", 112.0))
		if f.grapple_pummel_done:
			dmg = maxf(24.0, dmg - 28.0)
			f.grapple_pummel_done = false
		var throw_kb := Vector2(float(f.facing) * 420.0, -320.0)
		if str(f.current_move.get("tag", "")) == "air_throw":
			throw_kb = Vector2(float(f.facing) * 240.0, 280.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
			f.spawn_vfx.emit("callout", f.grapple_target.position + Vector2(0.0, -110.0), f.data["colors"]["accent"], GameState.t("air_throw_call"))
		elif f.throw_dir_choice == -1:
			# Directional Back Throw swaps sides to throw foe into the corner!
			f.position.x = clampf(f.grapple_target.position.x + float(f.facing) * 76.0, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
			f.facing = -f.facing
			throw_kb = Vector2(float(f.facing) * 440.0, -290.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif f.throw_dir_choice == 1:
			# Directional Forward Power Toss drives foe harder toward the wall for Wall-Bounce setups!
			throw_kb = Vector2(float(f.facing) * 490.0, -240.0)
			SfxPlayer.play("heavy_hit", 0.05, -3.5)
		elif f.throw_dir_choice == 2:
			# Directional Down Slam keeps foe close for tight Okizeme mix-ups!
			throw_kb = Vector2(float(f.facing) * 155.0, -220.0)
			f.floor_decal_requested.emit(f.grapple_target.position.x, "crack", f.data["colors"]["accent"])
			SfxPlayer.play("wall_bounce", 0.05, -4.0)
		elif codename == "titan":
			# Kraken Overhead Slam -> huge ground bounce!
			throw_kb = Vector2(float(f.facing) * 210.0, -455.0)
			SfxPlayer.play("wall_bounce", 0.05, -3.0)
			f.spawn_vfx.emit("super_ring", f.grapple_target.position + Vector2(0.0, -12.0), Color("#ffb347"), "")
		elif codename == "spark":
			# Vault Flip -> Spark leaps over foe & kicks them backward!
			f.position.x = clampf(f.grapple_target.position.x + float(f.facing) * 84.0, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
			f.facing = -f.facing
			throw_kb = Vector2(float(f.facing) * 430.0, -280.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "mirage":
			# Whip Snap -> pulls foe across Mirage to the opposite side!
			throw_kb = Vector2(-float(f.facing) * 420.0, -300.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "cloud":
			# Giant Bubble Pop!
			throw_kb = Vector2(float(f.facing) * 340.0, -410.0)
			SfxPlayer.play("bubble", 0.05, -4.0)
			f.spawn_vfx.emit("super_ring", f.grapple_target.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
		elif codename == "zephyr":
			# Tornado Toss -> high vertical launch for aerial juggle!
			throw_kb = Vector2(float(f.facing) * 180.0, -490.0)
			SfxPlayer.play("jet_dash", 0.05, -4.0)
			f.spawn_vfx.emit("super_ring", f.grapple_target.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
		elif codename == "terra":
			# Stone Pillar Crush -> crack floor & ground bounce!
			throw_kb = Vector2(float(f.facing) * 240.0, -430.0)
			f.floor_decal_requested.emit(f.grapple_target.position.x, "crack", f.data["colors"]["accent"])
			SfxPlayer.play("wall_bounce", 0.05, -3.0)
		elif codename == "blaze":
			# Volcano Detonation -> applies Burn!
			f.grapple_target.burn_timer = 2.6
			throw_kb = Vector2(float(f.facing) * 380.0, -340.0)
			f.spawn_vfx.emit("rage_flame", f.grapple_target.position + Vector2(0.0, -56.0), Color("#fb923c"), "")
			f.spawn_vfx.emit("callout", f.grapple_target.position + Vector2(0.0, -125.0), Color("#fb923c"), GameState.t("burn"))
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "aqua":
			# Whirlpool Slam (+1 Flow Ring & heal!)
			FighterTraits.on_aqua_throw(f)
			throw_kb = Vector2(float(f.facing) * 410.0, -300.0)
			f.spawn_vfx.emit("super_ring", f.grapple_target.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
			SfxPlayer.play("bubble", 0.05, -4.0)
		else:
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		f.grapple_target.apply_direct_throw_damage(dmg, throw_kb, f)
		f.spawn_vfx.emit("hit_heavy", f.grapple_target.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
	f.grapple_target = null
	f.current_move = {}
	f.state = Fighter.State.IDLE if f.grounded else Fighter.State.AIRBORNE


## Increments combo hit counter and tracks scaled combo damage totals.
static func register_combo_hit(f: Fighter, dmg_dealt: int) -> void:
	f.combo_hits += 1
	f.combo_damage += dmg_dealt
	f.combo_display_timer = 1.65
	f.stat_total_dmg += dmg_dealt
	f.stat_max_combo = maxi(f.stat_max_combo, f.combo_hits)


## Applies unblocked throw damage and knockback after a grapple hold or pummel finishes.
static func apply_direct_throw_damage(f: Fighter, raw_damage: float, kb: Vector2, attacker: Fighter) -> void:
	var dmg: int = int(roundf(raw_damage))
	f.hp = maxf(0.0, f.hp - float(dmg))
	f.ink = minf(Fighter.INK_MAX, f.ink + 8.0)
	attacker.register_combo_hit(dmg)
	f.flash_timer = 0.14
	f.flash_color = Color.WHITE
	f._vis_wobble = maxf(f._vis_wobble, 1.0)
	f.velocity = kb / float(f.data["weight"])
	f.grounded = false
	if f.hp <= 0.0:
		enter_ko(f, kb)
	else:
		f.state = Fighter.State.KNOCKDOWN
		f.state_timer = 0.45


## Resolves incoming strike/projectile damage, guard/parry checks, super armor, debuffs, knockback, and KO.
static func receive_hit(f: Fighter, raw_damage: float, 	kb_dir_x: float, 	kb_vec: Vector2, 	hitstun_dur: float, 	blockstun_dur: float, 	is_heavy: bool, 	is_super: bool, 	is_grapple: bool, 	applies_venom: bool, 	applies_ink: bool, 	causes_knockdown: bool, 	attacker: Fighter, 	applies_burn: bool = false, 	guard_crush: bool = false, 	hit_height: int = Fighter.HitHeight.MID, 	starter_scale: float = 1.0) -> Dictionary:
	# Returns { "result": "miss"|"blocked"|"armor"|"hit"|"grappled"|"ko", "damage": int }
	if f.state == Fighter.State.KO or f.invuln_timer > 0.0:
		return {"result": "miss", "damage": 0}
	var codename: String = str(f.data.get("codename", ""))

	# Grapple breaks Guard & Anchor - supports both Ground Throws and Air Throws!
	if is_grapple:
		var atk_air: bool = (attacker != null and not attacker.grounded)
		if atk_air and f.grounded:
			return {"result": "miss", "damage": 0}
		if not atk_air and not f.grounded:
			return {"result": "miss", "damage": 0}
		var trying_grapple: bool = f.grapple_tech_timer > 0.0 or (f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] and str(f.current_move.get("tag", "")) == "grapple")
		if trying_grapple and attacker != null:
			f.grapple_tech_timer = 0.0
			f.current_move = {}
			f.state = Fighter.State.IDLE
			f.velocity.x = kb_dir_x * 280.0
			attacker.current_move = {}
			attacker.state = Fighter.State.IDLE
			attacker.velocity.x = -kb_dir_x * 280.0
			SfxPlayer.play("grapple", 0.05, -4.0, 1.35)
			var mid_p: Vector2 = f.position.lerp(attacker.position, 0.5) + Vector2(0.0, -56.0)
			f.spawn_vfx.emit("ring", mid_p, Color("#38bdf8"), "")
			f.spawn_vfx.emit("bubble_pop", mid_p, Color("#38bdf8"), "")
			f.spawn_vfx.emit("callout", mid_p + Vector2(0.0, -76.0), Color("#38bdf8"), GameState.t("tech_break"))
			return {"result": "teched", "damage": 0}
		if f.is_guarding() or f.is_anchored():
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -132.0), Color("#ff55ff"), GameState.t("guard_break"))
		SfxPlayer.play("grapple", 0.06, -4.0)
		f.spawn_vfx.emit("ring", f.position + Vector2(0.0, -56.0), Color("#ff66ff"), "")
		return {"result": "grappled", "damage": 0}

	# Check active Command Counter / Bastion / Reversal stances (strictly beaten by Grapple above!)
	if not is_super and f.counter_hits_left > 0 and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]:
		var c_kind: String = str(f.current_move.get("counter_stance", ""))
		if c_kind == "mimic_counter":
			f.counter_hits_left = 0
			var is_ex_mc: bool = bool(f.current_move.get("is_ex_special", false))
			var old_pos: Vector2 = f.position
			f.invuln_timer = 0.24
			f.current_move = {}
			f.state = Fighter.State.IDLE if f.grounded else Fighter.State.AIRBORNE
			if is_ex_mc:
				var cl_mc := Projectile.new()
				cl_mc.setup(f.player_idx, "ink_clone", old_pos + Vector2(0.0, -48.0), Vector2.ZERO, 60.0 * float(f.data["power_mult"]), 44.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 3.2, true)
				f.spawn_projectile.emit(cl_mc)
				f.trait_value = 100.0
				f.trait_active_flag = true
			if attacker != null:
				var behind_x: float = attacker.position.x - float(attacker.facing) * 96.0
				f.position.x = clampf(behind_x, Fighter.LEFT_WALL + 12.0, Fighter.RIGHT_WALL - 12.0)
				f.facing = 1 if attacker.position.x >= f.position.x else -1
				attacker.ink_slow_timer = maxf(attacker.ink_slow_timer, 2.0)
			SfxPlayer.play("ink_splat", 0.05, -4.0, 1.15, f.position.x)
			f.spawn_vfx.emit("ink_burst", old_pos + Vector2(0.0, -56.0), f.data["colors"]["ink"], "")
			f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), f.data["colors"]["accent"], GameState.t("call_counter"))
			return {"result": "parried", "damage": 0}
		elif c_kind == "crystal_bastion":
			f.counter_hits_left -= 1
			var is_ex_cb: bool = bool(f.current_move.get("is_ex_special", false))
			if is_ex_cb:
				f.trait_value = 3.0
			else:
				f.trait_value = minf(3.0, f.trait_value + 1.0)
			f.trait_active_flag = (f.trait_value >= 3.0)
			if attacker != null and attacker.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]:
				attacker.hp = maxf(1.0, attacker.hp - 22.0)
				attacker.flash_timer = 0.10
				attacker.flash_color = Color("#10b981")
			f.flash_timer = 0.14
			f.flash_color = Color("#10b981")
			SfxPlayer.play("wall_bounce", 0.05, -5.0, 1.25, f.position.x)
			f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#10b981"), "")
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), Color("#10b981"), GameState.t("call_bastion"))
			return {"result": "armor", "damage": 0}
		elif c_kind == "aqua_reversal" and f.state == Fighter.State.ATTACK_STARTUP:
			f.counter_hits_left = 0
			f.trait_value = minf(3.0, f.trait_value + 1.0)
			f.trait_active_flag = (f.trait_value >= 3.0)
			f.hp = minf(f.max_hp, f.hp + 12.0)
			f.invuln_timer = 0.14
			SfxPlayer.play("parry", 0.04, -5.0, 1.18, f.position.x)
			f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#38bdf8"), "")
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), Color("#38bdf8"), GameState.t("call_ebb"))
			enter_attack_active(f, attacker)
			return {"result": "parried", "damage": 0}

	# Check Block / Guard - with Perfect Parry, High/Low/Overhead Mix-Up, and Diegetic Guard Integrity!
	if f.is_guarding() and f.state != Fighter.State.HITSTUN and f.state != Fighter.State.KNOCKDOWN:
		var height_defeated: bool = false
		if f.parry_window <= 0.0 and f.guard_switch_grace <= 0.0 and not is_super:
			if hit_height == Fighter.HitHeight.LOW and not f.is_crouch_guarding():
				height_defeated = true
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -124.0), Color("#38bdf8"), GameState.t("low_call"))
			elif hit_height == Fighter.HitHeight.OVERHEAD and f.is_crouch_guarding():
				height_defeated = true
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), Color("#fbbf24"), GameState.t("overhead_call"))
		if not height_defeated:
			if f.parry_window > 0.0:
				f.parry_window = 0.0
				f.stat_parries += 1
				f.ink = minf(Fighter.INK_MAX, f.ink + 15.0)
				FighterTraits.on_parry(f, codename)
				f.invuln_timer = 0.14
				f.state = Fighter.State.IDLE
				f.velocity.x = kb_dir_x * 90.0
				f.flash_timer = 0.16
				f.flash_color = Color("#00f5d4")
				f.squash = Vector2(1.18, 0.90)
				SfxPlayer.play("parry", 0.03, -4.0, -1.0, f.position.x)
				f.spawn_vfx.emit("super_ring", f.position + Vector2(float(f.facing) * 30.0, -56.0), Color("#00f5d4"), "")
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), Color("#00f5d4"), GameState.t("parry"))
				return {"result": "parried", "damage": 0}
			if guard_crush:
				var crush_dmg: int = int(roundf(raw_damage * 0.35))
				f.hp = maxf(1.0, f.hp - float(crush_dmg))
				if attacker != null:
					attacker.register_combo_hit(crush_dmg)
				f.state = Fighter.State.HITSTUN
				f.state_timer = 0.44
				f.velocity.x = kb_dir_x * 260.0
				f.flash_timer = 0.16
				f.flash_color = Color("#fbbf24")
				f._vis_wobble = maxf(f._vis_wobble, 0.90)
				SfxPlayer.play("guard_crush", 0.04, -2.5, 1.0, f.position.x)
				f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -140.0), Color("#fbbf24"), GameState.t("call_crush"))
				return {"result": "hit", "damage": crush_dmg}
			FighterTraits.on_terra_heavy_block(f, attacker, is_heavy, is_super)
			var guard_drain: float = (24.0 if is_super else (16.0 if is_heavy else 7.5)) + (4.0 if f.entangled_arms > 0 else 0.0)
			if f.arm_system != null and (f.arm_system.count_grd + f.arm_system.count_free) < 3:
				guard_drain *= 1.25
			if f.arm_stance == Fighter.ArmStance.BARRAGE:
				guard_drain *= 1.18
			elif f.arm_stance == Fighter.ArmStance.ANCHOR:
				guard_drain *= 0.70
			f.guard_hp = maxf(0.0, f.guard_hp - guard_drain)
			f.guard_regen_delay = 0.55
			var chip_ratio: float = (0.20 if is_super else (0.14 if is_heavy else 0.0)) + (0.05 * float(f.entangled_arms) if f.entangled_arms > 0 else 0.0)
			if f.arm_stance == Fighter.ArmStance.BARRAGE:
				chip_ratio *= 1.25
			elif f.arm_stance == Fighter.ArmStance.ANCHOR:
				chip_ratio *= 0.65
			var chip: int = int(roundf(raw_damage * f.chip_dmg_mult * chip_ratio))
			f.hp = maxf(1.0 if not is_super else 0.0, f.hp - float(chip))
			f.ink = minf(Fighter.INK_MAX, f.ink + 8.0)
			if f.guard_hp <= 0.0 and not is_super and f.hp > 0.0:
				f.guard_hp = 100.0
				f.state = Fighter.State.HITSTUN
				f.state_timer = 0.65
				f.velocity.x = kb_dir_x * 290.0
				f.flash_timer = 0.16
				f.flash_color = Color("#fbbf24")
				f._vis_wobble = maxf(f._vis_wobble, 0.90)
				SfxPlayer.play("guard_crush", 0.04, -2.5, 1.0, f.position.x)
				f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), Color("#fbbf24"), GameState.t("guard_break"))
				return {"result": "hit", "damage": chip}
			f.state = Fighter.State.BLOCKSTUN
			f.state_timer = blockstun_dur
			var blk_kb_mult: float = 0.55 if f.arm_stance == Fighter.ArmStance.ANCHOR else (1.12 if f.arm_stance == Fighter.ArmStance.BARRAGE else 1.0)
			f.velocity.x = kb_dir_x * kb_vec.x * (0.28 if f.is_anchored() else 0.45) * blk_kb_mult / float(f.data["weight"])
			f.squash = Vector2(0.88, 1.12)
			f._vis_wobble = maxf(f._vis_wobble, 0.45)
			f.flash_timer = 0.08
			f.flash_color = Color("#7ef7ff")
			SfxPlayer.play("block", 0.08, -6.0, -1.0, f.position.x)
			f.spawn_vfx.emit("block", f.position + Vector2(float(f.facing) * 36.0, -56.0), Color("#7ef7ff"), "")
			if f.hp <= 0.0:
				enter_ko(f, Vector2(kb_dir_x * 260.0, -240.0))
				return {"result": "ko", "damage": chip}
			return {"result": "blocked", "damage": chip}

	# Check Titan's Anchor Super Armor & Golden Shell round-start Armor!
	if (f.super_armor_hits > 0 or f.round_armor_hits > 0) and not is_super:
		if f.super_armor_hits > 0:
			f.super_armor_hits -= 1
		else:
			f.round_armor_hits -= 1
		FighterTraits.on_armor_absorb(f, codename)
		var armor_dmg: int = int(roundf(raw_damage * 0.5))
		f.hp = maxf(1.0, f.hp - float(armor_dmg))
		f.flash_timer = 0.14
		f.flash_color = Color("#ffd700")
		f._vis_wobble = maxf(f._vis_wobble, 0.80)
		SfxPlayer.play("block", 0.05, -5.0, -1.0, f.position.x)
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -135.0), Color("#ffd700"), GameState.t("armor"))
		return {"result": "armor", "damage": armor_dmg}

	# Counter-hit / Punish Counter bonus, Combo Scaling (0.25 floor), Wall-Break Momentum & Guts low-HP survival!
	f.wall_cling_timer = 0.0
	var is_counter: bool = (f.state == Fighter.State.ATTACK_STARTUP)
	var is_punish: bool = (not is_counter) and (f.state == Fighter.State.ATTACK_RECOVERY)
	var combo_scale: float = 1.0
	var s_proration: float = 1.0
	var surge_proration: float = 1.0
	if attacker != null:
		if attacker.combo_hits == 0:
			attacker.combo_starter_scale = 1.10 if is_punish else (1.08 if is_counter else starter_scale)
		s_proration = attacker.combo_starter_scale
		surge_proration = attacker.post_surge_scale
		if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]:
			combo_scale = maxf(0.25, pow(0.82, float(attacker.combo_hits)))
	var mom_dmg_mult: float = 1.12 if (attacker != null and attacker.momentum_timer > 0.0) else 1.0
	var hp_pct: float = f.hp / maxf(f.max_hp, 1.0)
	var guts_mult: float = 0.75 if hp_pct <= 0.20 else (0.85 if hp_pct <= 0.40 else 1.0)
	if guts_mult < 1.0:
		f.spawn_vfx.emit("guts_glint", f.position + Vector2(0.0, -56.0), Color("#fde047"), "")
	var ch_mult: float = 1.18 if is_punish else (1.15 if is_counter else 1.0)
	var stance_def_mult: float = 1.00 if f.arm_stance == Fighter.ArmStance.BARRAGE else (0.91 if f.arm_stance == Fighter.ArmStance.ANCHOR else 1.0)
	var final_dmg: int = int(roundf(raw_damage * combo_scale * s_proration * surge_proration * mom_dmg_mult * guts_mult * ch_mult * stance_def_mult))
	if is_punish:
		hitstun_dur += 0.10

	f.hp = maxf(0.0, f.hp - float(final_dmg))
	f.ink = minf(Fighter.INK_MAX, f.ink + 6.5 * f.ink_gain_mult)
	if f.is_boss and f.boss_phase == 1 and f.hp > 0.0 and f.hp <= f.max_hp * 0.52:
		f.boss_phase = 2
		f.ink = minf(Fighter.INK_MAX, f.ink + 30.0)
		f.boss_phase2_triggered.emit(f)
	if attacker != null:
		attacker.register_combo_hit(final_dmg)

	var triggered_venom_burst: bool = false
	if applies_venom:
		f.venom_timer = 3.0
		f.venom_stacks += 1
		f.venom_stack_timer = 4.5
		if f.venom_stacks >= 3 and f.hp > 0.0:
			f.venom_stacks = 0
			triggered_venom_burst = true
			final_dmg += 48
			f.hp = maxf(0.0, f.hp - 48.0)
			if attacker != null:
				attacker.register_combo_hit(48)
			SfxPlayer.play("clash", 0.04, -3.0, 1.3)
			f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#00e5ff"), "")
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -134.0), Color("#00e5ff"), GameState.t("venom_burst"))
		elif f.hp > 0.0:
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -122.0), Color("#00e5ff"), GameState.t("venom"))
	if applies_ink:
		f.ink_slow_timer = 2.4
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -122.0), Color("#c77dff"), GameState.t("inked"))
	if applies_burn:
		f.burn_timer = 2.6
		f.spawn_vfx.emit("rage_flame", f.position + Vector2(0.0, -56.0), Color("#fb923c"), "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -126.0), Color("#fb923c"), GameState.t("burn"))
	if is_counter:
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), Color("#ff9f1c"), GameState.t("counter"))

	# Compute knockback
	var w_scale: float = float(f.data["weight"])
	var kb_applied := Vector2(kb_dir_x * kb_vec.x / w_scale, kb_vec.y / w_scale)
	if f.arm_stance == Fighter.ArmStance.ANCHOR and not is_super:
		kb_applied.x *= 0.75
	elif f.arm_stance == Fighter.ArmStance.BARRAGE and not is_super:
		kb_applied.x *= 1.10
	# Extra combo pushback prevents infinite loops
	if attacker != null and attacker.combo_hits >= 3:
		kb_applied.x *= 1.28
	if triggered_venom_burst:
		kb_applied.y = minf(kb_applied.y, -260.0)
	if attacker != null and bool(attacker.current_move.get("ground_bounce", false)) and f.grounded:
		kb_applied = Vector2(kb_dir_x * 165.0 / w_scale, -355.0 / w_scale)
		hitstun_dur = maxf(hitstun_dur, 0.48)
		causes_knockdown = false
		f.spawn_vfx.emit("ring", Vector2(f.position.x, Fighter.FLOOR_Y - 10.0), Color("#fbbf24"), "")
		f.spawn_vfx.emit("bounce_lift", Vector2(f.position.x, Fighter.FLOOR_Y - 12.0), Color("#fbbf24"), "")

	f.velocity = kb_applied
	if kb_applied.y < -60.0:
		f.grounded = false

	f.flash_timer = 0.14
	f.flash_color = Color.WHITE
	f.squash = Vector2(0.78, 1.24)
	f._vis_wobble = maxf(f._vis_wobble, 1.0)
	f.current_move = {}
	f.super_armor_hits = 0
	f.round_armor_hits = 0

	if f.hp <= 0.0:
		f.squash = Vector2(1.28, 0.76)
		enter_ko(f, kb_applied)
		return {"result": "ko", "damage": final_dmg, "counter": is_counter, "punish": is_punish}

	if causes_knockdown:
		f.state = Fighter.State.KNOCKDOWN
		f.state_timer = 0.44
	else:
		f.state = Fighter.State.HITSTUN
		f.state_timer = hitstun_dur
	return {"result": "hit", "damage": final_dmg, "counter": is_counter, "punish": is_punish}


## Transitions a defeated fighter into the KO tumble state and emits the knockout signal.
static func enter_ko(f: Fighter, kb: Vector2) -> void:
	if f.training_dummy_immortal:
		f.hp = 1.0
		f.state = Fighter.State.KNOCKDOWN
		f.state_timer = 0.44
		return
	f.state = Fighter.State.KO
	f.velocity = Vector2(kb.x * 1.15, minf(kb.y, -280.0))
	f.grounded = false
	f.current_move = {}
	f.super_armor_hits = 0
	f.round_armor_hits = 0
	f.grapple_target = null
	SfxPlayer.play("ko", 0.04, -3.0)


