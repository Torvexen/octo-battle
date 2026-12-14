class_name AIController
extends RefCounted
## Balanced species-aware fighting game AI with distinct Easy, Medium, and Hard presets.
## Includes natural human-like pauses after attacking so players always get fair turns to counter.

var difficulty: int = GameState.AIDifficulty.MEDIUM
var is_boss: bool = false
var think_timer: float = 0.0
var breather_timer: float = 0.0
var move_hold: float = 0.0
var block_timer: float = 0.0
var crouch_timer: float = 0.0
var _cancel_rolled: bool = false
var _post_hit_guard_timer: float = 0.0
var _prev_state: int = Fighter.State.IDLE
var _wall_cling_wait: float = 0.0


func _init(diff: int = GameState.AIDifficulty.MEDIUM, boss: bool = false) -> void:
	difficulty = diff
	is_boss = boss


func reset_for_round() -> void:
	think_timer = 0.0
	breather_timer = 0.0
	move_hold = 0.0
	block_timer = 0.0
	crouch_timer = 0.0
	_cancel_rolled = false
	_post_hit_guard_timer = 0.0
	_prev_state = Fighter.State.IDLE
	_wall_cling_wait = 0.0


func compute_input(dt: float, me: Fighter, opp: Fighter, incoming_projs: Array, stage_props: Dictionary = {}) -> Dictionary:
	var inp: Dictionary = {
		"move_x": 0.0,
		"down": false,
		"up_just": false,
		"up_held": false,
		"light_just": false,
		"heavy_just": false,
		"grapple_just": false,
		"special_just": false,
		"super_just": false,
		"block_held": false,
		"dash_just": false,
		"burst_just": false,
		"taunt_just": false,
		"tap_dir": 0,
	}

	if opp == null or me.state == Fighter.State.KO or opp.state == Fighter.State.KO:
		return inp

	# Medium/Hard AI or Boss can use Ink Burst once per round to escape long combos!
	var can_burst_diff: bool = (difficulty >= GameState.AIDifficulty.MEDIUM) or is_boss
	var burst_rate: float = 0.048 if (difficulty == GameState.AIDifficulty.HARD or is_boss) else 0.022
	var burst_chance: float = 1.0 - pow(1.0 - burst_rate, dt * 60.0)
	if can_burst_diff and me.burst_ready and me.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and opp.combo_hits >= 3 and me.hp < me.max_hp * 0.72 and randf() < burst_chance:
		_prev_state = me.state
		inp["burst_just"] = true
		return inp

	# Post-hitstun defensive reflex prevents zero-to-death mashed strings on Medium/Hard
	if _prev_state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
		if difficulty == GameState.AIDifficulty.HARD or is_boss:
			_post_hit_guard_timer = 0.60
		elif difficulty == GameState.AIDifficulty.MEDIUM:
			_post_hit_guard_timer = 0.42
	_prev_state = me.state

	# Wall-Cling escape reflex: pounce or dive back into center stage after clinging briefly
	if me.state == Fighter.State.WALL_CLING:
		if _wall_cling_wait <= 0.0:
			_wall_cling_wait = randf_range(0.18, 0.34)
		_wall_cling_wait -= dt
		if _wall_cling_wait <= 0.0:
			if randf() < 0.62:
				inp["up_just"] = true
			else:
				inp["heavy_just"] = true
		return inp
	_wall_cling_wait = 0.0

	think_timer -= dt
	if breather_timer > 0.0:
		breather_timer -= dt
	if _post_hit_guard_timer > 0.0:
		_post_hit_guard_timer -= dt
	if block_timer > 0.0:
		block_timer -= dt
		inp["block_held"] = true
	if crouch_timer > 0.0:
		crouch_timer -= dt
		inp["down"] = true

	var dx: float = opp.position.x - me.position.x
	var dist: float = absf(dx)
	var dir_to_opp: float = 1.0 if dx >= 0.0 else -1.0
	var codename: String = str(me.data.get("codename", "titan"))

	# Well-calibrated arcade difficulty presets:
	# EASY: Kid-friendly! Generous pauses, low blocking, rarely grapples/supers.
	# MEDIUM: Fair 50/50 arcade rival! Solid spacing with clear openings to punish.
	# HARD: Strong challenge! Crisp spacing, anti-airs, specials, and smart guard breaks.
	var react_min: float = 0.55
	var react_max: float = 0.90
	var block_prob: float = 0.10
	var aggro_prob: float = 0.28
	var special_prob: float = 0.20
	var grapple_prob: float = 0.10
	var super_prob: float = 0.15
	var anti_air_prob: float = 0.05
	var post_atk_breather: float = 0.78

	if difficulty == GameState.AIDifficulty.MEDIUM:
		react_min = 0.32
		react_max = 0.52
		block_prob = 0.38
		aggro_prob = 0.44
		special_prob = 0.38
		grapple_prob = 0.24
		super_prob = 0.38
		anti_air_prob = 0.22
		post_atk_breather = 0.42
	elif difficulty == GameState.AIDifficulty.HARD:
		react_min = 0.16
		react_max = 0.28
		block_prob = 0.54
		aggro_prob = 0.66
		special_prob = 0.58
		grapple_prob = 0.44
		super_prob = 0.64
		anti_air_prob = 0.48
		post_atk_breather = 0.20

	if is_boss:
		react_min *= 0.88
		react_max *= 0.88
		aggro_prob = minf(0.76, aggro_prob + 0.08)
		special_prob = minf(0.72, special_prob + 0.08)
		super_prob = minf(0.76, super_prob + 0.10)

	inp["move_x"] = move_hold

	# Immediate post-hitstun defense when opponent keeps rushing in
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or absf(opp.velocity.x) > 120.0):
		inp["block_held"] = true
		return inp

	# Mid-air follow-up when close to opponent (Spark Dive-Kick / Cloud Glide Spread / Zephyr Cyclone!)
	if not me.grounded:
		if codename == "cloud" and me.velocity.y > 0.0:
			inp["up_held"] = true
		if dist < 155.0 and think_timer <= 0.08 and breather_timer <= 0.0:
			if randf() < aggro_prob:
				if codename in ["spark", "cloud", "zephyr"] or me.position.y < opp.position.y - 45.0:
					inp["heavy_just"] = true
				else:
					inp["light_just"] = true
				think_timer = randf_range(react_min, react_max)
				breather_timer = post_atk_breather
				return inp

	# Archetype Hit-Cancel habits (Spark Overdrive Dash-Cancel / Zephyr Air-Chase Jump-Cancel)
	if not me.cancel_window:
		_cancel_rolled = false
	elif breather_timer <= 0.0 and not _cancel_rolled:
		_cancel_rolled = true
		if codename == "spark" and me.trait_active_flag and randf() < aggro_prob * 0.65:
			inp["dash_just"] = true
			return inp
		elif codename == "zephyr" and me.grounded and str(me.current_move.get("tag", "")) in ["light2", "light3", "light4", "air_cutter", "anti_air"] and randf() < aggro_prob * 0.65:
			inp["up_just"] = true
			return inp

	if think_timer > 0.0:
		return inp

	think_timer = randf_range(react_min, react_max)

	# Stage interactive element awareness (pillars, ink crystals, bubble vents, trench current)
	if not stage_props.is_empty():
		var st_type: String = str(stage_props.get("type", ""))
		if st_type == "pillars" or st_type == "crystals":
			for item in stage_props.get("items", []):
				var active_prop: bool = (int(item.get("hp", 0)) > 0) if st_type == "pillars" else bool(item.get("ready", false))
				if active_prop:
					var px: float = float(item.get("x", 640.0))
					if absf(opp.position.x - px) < 115.0 and dist < 210.0 and breather_timer <= 0.0 and randf() < aggro_prob:
						inp["heavy_just"] = true
						move_hold = 0.0
						breather_timer = post_atk_breather
						return inp
		elif st_type == "vents":
			for item in stage_props.get("items", []):
				if str(item.get("state", "idle")) == "telegraph" and absf(me.position.x - float(item.get("x", 0.0))) < 55.0 and me.grounded:
					move_hold = dir_to_opp
					inp["move_x"] = move_hold
					return inp
		elif st_type == "current" and str(stage_props.get("state", "idle")) == "active":
			var c_dir: float = float(stage_props.get("dir", 1))
			if (me.position.x < 210.0 and c_dir < 0.0) or (me.position.x > 1070.0 and c_dir > 0.0):
				crouch_timer = 0.25
				inp["down"] = true
				move_hold = -c_dir
				inp["move_x"] = move_hold
				return inp

	# 1. React to incoming projectiles & stationary floor hazards (Aqua slides under high/mid shots)
	for p in incoming_projs:
		if is_instance_valid(p) and p.alive and p.owner_idx != me.player_idx:
			var p_dist: float = absf(p.position.x - me.position.x)
			var is_stationary: bool = absf(p.velocity.x) < 1.0
			var is_ground_hazard: bool = p.kind in ["earth_spire", "geyser", "shockwave", "abyss_tentacle"]
			var threatening: bool = (p_dist < 115.0) if is_stationary else (signf(p.velocity.x) == signf(me.position.x - p.position.x) and p_dist < 230.0)
			if threatening:
				if codename == "aqua" and not is_ground_hazard and me.grounded and me.ink >= Fighter.SPECIAL_COST and randf() < special_prob:
					inp["special_just"] = true
					inp["down"] = true
					move_hold = 0.0
					return inp
				if randf() < block_prob:
					if is_stationary and me.grounded:
						inp["up_just"] = true
						move_hold = -dir_to_opp if p_dist < 70.0 else dir_to_opp
					elif randf() < 0.45 and me.grounded:
						inp["up_just"] = true
						move_hold = dir_to_opp
					else:
						block_timer = 0.32
						inp["block_held"] = true
						move_hold = 0.0
					return inp

	# 2. React to opponent attacking up close -> Block (Terra blocks slightly more for Crystal Reflect!)
	var opp_attacking: bool = opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]
	var eff_block_prob: float = minf(0.80, block_prob + 0.16) if codename == "terra" else block_prob
	if opp_attacking and dist < 185.0:
		if randf() < eff_block_prob:
			block_timer = randf_range(0.24, 0.38)
			inp["block_held"] = true
			move_hold = 0.0
			if codename == "titan" and difficulty != GameState.AIDifficulty.EASY and randf() < 0.35:
				crouch_timer = 0.22
				inp["down"] = true
			return inp

	# 3. Anti-Air if opponent jumps near us
	if not opp.grounded and dist < 150.0 and opp.position.y < Fighter.FLOOR_Y - 75.0 and me.grounded and breather_timer <= 0.0:
		if randf() < anti_air_prob:
			inp["up_held"] = true
			inp["heavy_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return inp

	# 4. Unleash 8-Arm Super when full & in range
	var super_range: float = 340.0 if codename in ["cloud", "aqua"] else (260.0 if codename in ["mirage", "blaze", "kraken"] else 195.0)
	if me.ink >= Fighter.INK_MAX and dist < super_range and breather_timer <= 0.0 and randf() < super_prob:
		inp["super_just"] = true
		move_hold = 0.0
		breather_timer = post_atk_breather * 1.4
		return inp

	# Abyssos Boss Specialized Phase-Aware AI (always respects difficulty breathers & telegraphs!)
	if codename == "kraken":
		var p2_boost: float = 0.14 if me.boss_phase >= 2 else 0.0
		if me.ink >= Fighter.SPECIAL_COST and dist > 165.0 and breather_timer <= 0.0 and randf() < minf(0.84, special_prob + p2_boost):
			inp["special_just"] = true
			inp["down"] = (randf() < (0.62 if me.boss_phase >= 2 else 0.48))
			move_hold = 0.0
			breather_timer = post_atk_breather * (0.95 if me.boss_phase >= 2 else 1.15)
			return inp

	# 4b. Blaze unleashes FREE EX Inferno when Magma Heat hits 100%!
	if codename == "blaze" and me.trait_value >= 100.0 and dist < 290.0 and breather_timer <= 0.0 and randf() < special_prob:
		inp["special_just"] = true
		inp["down"] = (dist < 145.0)
		move_hold = 0.0
		breather_timer = post_atk_breather
		return inp

	# 5. Preferred fighting distance per species
	var ideal_min: float = 92.0
	var ideal_max: float = 160.0
	if codename == "cloud":
		ideal_min = 210.0
		ideal_max = 350.0
	elif codename in ["mirage", "aqua"]:
		ideal_min = 125.0
		ideal_max = 225.0
	elif codename in ["spark", "zephyr"]:
		ideal_min = 72.0
		ideal_max = 138.0
	elif codename == "blaze":
		ideal_min = 105.0
		ideal_max = 195.0

	# During post-attack breather, only reposition gently — gives the player a fair opening!
	if breather_timer > 0.0:
		if dist > ideal_max + 40.0:
			move_hold = dir_to_opp
		elif dist < ideal_min - 20.0 and randf() < 0.55:
			move_hold = -dir_to_opp
		else:
			move_hold = 0.0
		inp["move_x"] = move_hold

	# Immediate post-hitstun defense when opponent keeps rushing in
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or absf(opp.velocity.x) > 120.0):
		inp["block_held"] = true
		return inp
		return inp

	# 6. Close-range combat choices
	var close_grab_dist: float = 148.0 if codename == "titan" else 118.0
	if dist < close_grab_dist:
		var opp_guarded: bool = opp.is_guarding() or opp.is_anchored()
		var titan_grab_bias: float = 0.32 if codename == "titan" else 0.0
		if opp_guarded and randf() < minf(0.85, grapple_prob + titan_grab_bias):
			inp["grapple_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return inp

		if randf() < aggro_prob:
			var roll: float = randf()
			if roll < 0.50:
				inp["light_just"] = true
				if randf() < 0.25:
					inp["down"] = true
			elif roll < 0.78:
				if codename == "titan" and difficulty != GameState.AIDifficulty.EASY and randf() < 0.35:
					crouch_timer = 0.14
					inp["down"] = true
				inp["heavy_just"] = true
			elif roll < 0.90 and randf() < minf(0.90, grapple_prob * 1.3 + titan_grab_bias):
				inp["grapple_just"] = true
			elif (me.ink >= Fighter.SPECIAL_COST or (codename == "blaze" and me.trait_value >= 100.0)) and randf() < special_prob:
				# Up close, ALWAYS use Down+Special tactical / close-range moves instead of point-blank projectiles!
				inp["special_just"] = true
				inp["down"] = true
			else:
				inp["light_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return inp

	# 7. Mid-range pokes & synchronized ranged Specials (Neutral = Projectile Shot, Down+Special = Tactical/Mobility)
	if dist >= 118.0 and dist <= 275.0:
		if randf() < aggro_prob * 0.58:
			if codename == "cloud":
				if me.ink >= Fighter.SPECIAL_COST and randf() < special_prob * 0.7:
					inp["special_just"] = true
					inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.35)
				else:
					inp["heavy_just"] = true
				move_hold = -dir_to_opp if dist < 190.0 else 0.0
				breather_timer = post_atk_breather
				return inp
			elif codename == "titan" and me.ink >= Fighter.SPECIAL_COST and dist < 230.0 and randf() < special_prob:
				inp["special_just"] = true
				# Close/mid pull uses Down+Special; ranged shockwave uses Neutral Special
				inp["down"] = (dist < 210.0 and difficulty != GameState.AIDifficulty.EASY and randf() < 0.45)
				move_hold = 0.0
				breather_timer = post_atk_breather
				return inp
			elif codename == "spark" and me.ink >= Fighter.SPECIAL_COST and randf() < special_prob:
				inp["special_just"] = true
				# Down+Special = Shock Dash gap-closer; Neutral Special = Volt Orb projectile
				inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.50)
				move_hold = dir_to_opp
				breather_timer = post_atk_breather
				return inp
			elif codename == "mirage" or codename in ["zephyr", "terra", "blaze", "aqua"]:
				if me.ink >= Fighter.SPECIAL_COST and randf() < special_prob * 0.8:
					inp["special_just"] = true
					var can_tactical: bool = (codename in ["mirage", "terra", "aqua"]) or (dist < 165.0)
					inp["down"] = (can_tactical and difficulty != GameState.AIDifficulty.EASY and randf() < 0.35)
				elif dist < 190.0:
					inp["heavy_just"] = true
				else:
					move_hold = dir_to_opp
				breather_timer = post_atk_breather
				return inp
			elif dist < 162.0:
				inp["heavy_just"] = true
				move_hold = 0.0
				breather_timer = post_atk_breather
				return inp

	# 8. Long-range zoning or closing distance
	if dist > ideal_max:
		if codename == "titan" and me.grounded and me.trait_value < 100.0 and dist < 340.0 and difficulty != GameState.AIDifficulty.EASY and randf() < 0.24:
			crouch_timer = 0.45
			inp["down"] = true
			move_hold = 0.0
			return inp
		if codename == "cloud" and randf() < aggro_prob * 0.55:
			if me.ink >= Fighter.SPECIAL_COST and randf() < special_prob * 0.6:
				inp["special_just"] = true
				inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.40)
			else:
				inp["heavy_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return inp
		elif dist > 260.0 and me.ink >= Fighter.SPECIAL_COST and randf() < special_prob * 0.35:
			# Every fighter can fire their synchronized Neutral Special projectile at long range!
			inp["special_just"] = true
			inp["down"] = false
			move_hold = 0.0
			breather_timer = post_atk_breather
			return inp
		move_hold = dir_to_opp
		if dist > 300.0 and difficulty == GameState.AIDifficulty.HARD and randf() < 0.30:
			inp["dash_just"] = true
		elif randf() < 0.12 and me.grounded:
			inp["up_just"] = true
	elif dist < ideal_min:
		move_hold = -dir_to_opp if randf() < 0.60 else 0.0
		if codename == "cloud" and me.grounded and randf() < 0.28:
			inp["up_just"] = true
	else:
		var r: float = randf()
		if r < 0.32:
			move_hold = dir_to_opp
		elif r < 0.58:
			move_hold = -dir_to_opp
		else:
			move_hold = 0.0

	inp["move_x"] = move_hold

	# Immediate post-hitstun defense when opponent keeps rushing in
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or absf(opp.velocity.x) > 120.0):
		inp["block_held"] = true
		return inp
	return inp
