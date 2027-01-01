class_name AIController
extends RefCounted
## Balanced species-aware fighting game AI with Easy, Medium, and Hard/Boss presets.
## Adapts in real time to opponent habits (jump spam, projectile zoning, button mashing) scaled by
## difficulty, while preserving fair human counterplay windows via post-attack breathers.

var difficulty: int = GameState.AIDifficulty.MEDIUM
var is_boss: bool = false
var skill_level: float = 1.0
var _spam_active_frames: int = 0
var _total_frames: int = 0
var think_timer: float = 0.0
var breather_timer: float = 0.0
var move_hold: float = 0.0
var block_timer: float = 0.0
var crouch_timer: float = 0.0
var _cancel_rolled: bool = false
var _post_hit_guard_timer: float = 0.0
var _prev_state: int = Fighter.State.IDLE
var _wall_cling_wait: float = 0.0
var _guard_react_cd: float = 0.0
var _opp_jump_pressure: float = 0.0
var _opp_proj_pressure: float = 0.0
var _opp_mash_pressure: float = 0.0
var _opp_grab_pressure: float = 0.0
var _prev_opp_grounded: bool = true
var _prev_opp_state: int = Fighter.State.IDLE
var _seen_proj_ids: Dictionary = {}
var _proj_sense_cd: float = 0.0
var _grapple_tech_rolled: bool = false
var _stance_cd: float = 0.0
var _last_opp_move_fam: String = ""
var _opp_repeat_streak: int = 0
var _ex_hold_timer: float = 0.0


## Creates an AI controller tuned for the given AIDifficulty, boss flag, and optional continuous skill_override in [0.0, 2.2].
func _init(diff: int = GameState.AIDifficulty.MEDIUM, boss: bool = false, skill_override: float = -1.0) -> void:
	difficulty = diff
	is_boss = boss
	skill_level = clampf(skill_override, 0.0, 2.2) if skill_override >= 0.0 else float(diff)


func _lerp_skill(easy_v: float, med_v: float, hard_v: float) -> float:
	if skill_level <= 1.0:
		return lerpf(easy_v, med_v, clampf(skill_level, 0.0, 1.0))
	return lerpf(med_v, hard_v, clampf(skill_level - 1.0, 0.0, 1.0))


## Returns the fraction of evaluated frames in the current round where anti-spam mode was active.
func get_spam_trigger_ratio() -> float:
	if _total_frames <= 0:
		return 0.0
	return float(_spam_active_frames) / float(_total_frames)


## Clears per-round decision timers while decaying adaptive habit reads partially across rounds.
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
	_guard_react_cd = 0.0
	_opp_jump_pressure *= 0.55
	_opp_proj_pressure *= 0.55
	_opp_mash_pressure *= 0.55
	_opp_grab_pressure *= 0.55
	_prev_opp_grounded = true
	_prev_opp_state = Fighter.State.IDLE
	_seen_proj_ids.clear()
	_proj_sense_cd = 0.0
	_grapple_tech_rolled = false
	_stance_cd = 0.0
	_last_opp_move_fam = ""
	_opp_repeat_streak = 0
	_spam_active_frames = 0
	_total_frames = 0
	_ex_hold_timer = 0.0


func _classify_opp_move_family(m: Dictionary) -> String:
	if m.is_empty():
		return ""
	if bool(m.get("is_grapple", false)):
		return "grapple"
	if bool(m.get("is_special", false)):
		return "special"
	if bool(m.get("is_heavy", false)):
		return "heavy"
	return "light"


## Evaluates spacing, projectile/stage hazards, habit reads, and species doctrine to produce one tick of AI input.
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
		"special_held": false,
		"super_just": false,
		"block_held": false,
		"dash_just": false,
		"burst_just": false,
		"ink_act_just": false,
		"taunt_just": false,
		"stance_just": false,
		"tap_dir": 0,
		"ai_allow_parry": false,
	}

	if _ex_hold_timer > 0.0:
		_ex_hold_timer = maxf(0.0, _ex_hold_timer - dt)
		inp["special_held"] = true

	if opp == null or me.state == Fighter.State.KO or opp.state == Fighter.State.KO:
		return _with_parry_intent(inp, me)

	_total_frames += 1

	# Fair difficulty-scaled single-roll live Throw Tech while held in GRAPPLED (adapts to Grab spam)
	if me.state == Fighter.State.GRAPPLED:
		if not _grapple_tech_rolled:
			_grapple_tech_rolled = true
			_opp_grab_pressure = minf(1.0, _opp_grab_pressure + 0.34)
			var base_tech: float = _lerp_skill(0.05, 0.18, 0.36)
			var grab_adapt: float = clampf((skill_level - 0.50) / 0.50, 0.0, 1.0) * 0.44
			var tech_ch: float = minf(0.84, base_tech + _opp_grab_pressure * grab_adapt)
			if randf() < tech_ch:
				inp["grapple_just"] = true
		_prev_state = me.state
		return _with_parry_intent(inp, me)
	else:
		_grapple_tech_rolled = false

	# Skill-scaled Ink Burst to escape long combos (disabled below skill_level 0.65)
	var burst_rate: float = 0.0
	if skill_level >= 0.65 or is_boss:
		burst_rate = _lerp_skill(0.0, 0.008, 0.028)
		if is_boss:
			burst_rate = maxf(burst_rate, 0.016)
	var burst_chance: float = 1.0 - pow(1.0 - burst_rate, dt * 60.0)
	if burst_rate > 0.0 and me.burst_ready and me.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and opp.combo_hits >= 3 and me.hp < me.max_hp * 0.72 and randf() < burst_chance:
		_prev_state = me.state
		inp["burst_just"] = true
		return _with_parry_intent(inp, me)

	# Post-hitstun defensive reflex prevents zero-to-death mashed strings at higher skill levels
	if _prev_state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
		if skill_level >= 0.50 or is_boss:
			_post_hit_guard_timer = _lerp_skill(0.0, 0.14, 0.24)
			if is_boss:
				_post_hit_guard_timer = maxf(_post_hit_guard_timer, 0.16)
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
		return _with_parry_intent(inp, me)
	_wall_cling_wait = 0.0

	think_timer -= dt
	if breather_timer > 0.0:
		breather_timer -= dt
	if _guard_react_cd > 0.0:
		_guard_react_cd -= dt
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
	var adapt_w: float = 0.0
	if skill_level > 0.35 or is_boss:
		adapt_w = clampf((skill_level - 0.35) / 0.65 * 0.50, 0.0, 0.50) if skill_level <= 1.0 else clampf(0.50 + (skill_level - 1.0) * 0.50, 0.50, 1.0)
		if is_boss:
			adapt_w = maxf(adapt_w, 0.55)

	if adapt_w > 0.0:
		_proj_sense_cd = maxf(0.0, _proj_sense_cd - dt)
		_opp_jump_pressure = maxf(0.0, _opp_jump_pressure - 0.16 * dt)
		_opp_proj_pressure = maxf(0.0, _opp_proj_pressure - 0.14 * dt)
		var mash_decay: float = 0.05 if (_last_opp_move_fam == "special" and opp.is_crouch_guarding()) else 0.30
		_opp_mash_pressure = maxf(0.0, _opp_mash_pressure - mash_decay * dt)
		_opp_grab_pressure = maxf(0.0, _opp_grab_pressure - 0.12 * dt)
		if _prev_opp_grounded and not opp.grounded and opp.velocity.y < -80.0:
			_opp_jump_pressure = minf(1.0, _opp_jump_pressure + 0.28)
		if opp.state == Fighter.State.ATTACK_STARTUP and _prev_opp_state != Fighter.State.ATTACK_STARTUP:
			var opp_is_spec_atk: bool = bool(opp.current_move.get("is_special", false))
			if dist < 235.0 or (opp_is_spec_atk and dist < 320.0):
				var opp_fam: String = _classify_opp_move_family(opp.current_move)
				var opp_tag: String = str(opp.current_move.get("tag", ""))
				# Skip auto-combo follow-ups (light2..light5) and attacks while the AI is in hitstun
				# so landing a legitimate 3-hit combo never triggers anti-spam defense.
				var is_light_followup: bool = (opp_tag in ["light2", "light3", "light4", "light5"])
				if me.state != Fighter.State.HITSTUN and not is_light_followup:
					if opp_fam != "" and opp_fam == _last_opp_move_fam:
						_opp_repeat_streak = mini(8, _opp_repeat_streak + 1)
						_opp_mash_pressure = minf(1.0, _opp_mash_pressure + (0.36 if _opp_repeat_streak >= 2 else 0.22))
					elif opp_fam == "":
						_opp_mash_pressure = minf(1.0, _opp_mash_pressure + 0.10)
					else:
						_last_opp_move_fam = opp_fam
						_opp_repeat_streak = 0
						_opp_mash_pressure = maxf(0.0, _opp_mash_pressure - 0.24)
				if bool(opp.current_move.get("is_grapple", false)):
					_opp_grab_pressure = minf(1.0, _opp_grab_pressure + 0.36)
		for pr in incoming_projs:
			if is_instance_valid(pr) and pr.alive and pr.owner_idx != me.player_idx:
				var pid: int = pr.get_instance_id()
				if not _seen_proj_ids.has(pid):
					_seen_proj_ids[pid] = true
					if _proj_sense_cd <= 0.0:
						_opp_proj_pressure = minf(1.0, _opp_proj_pressure + 0.20)
						_proj_sense_cd = 0.55
		if _seen_proj_ids.size() > 36:
			_seen_proj_ids.clear()
	_prev_opp_grounded = opp.grounded
	_prev_opp_state = opp.state

	# Smoothly interpolated arcade difficulty presets over skill_level [0.0=EASY, 1.0=MEDIUM, 2.0=HARD]:
	# EASY: Kid-friendly (ages 8-10). Generous pauses, low blocking, rarely grapples/supers.
	# MEDIUM: Accessible yet challenging arcade rival. Clear openings to punish varied human play.
	# HARD: Strong challenge for experienced players - tough but cleanly beatable.
	var react_min: float = _lerp_skill(0.44, 0.27, 0.14)
	var react_max: float = _lerp_skill(0.68, 0.40, 0.23)
	var block_prob: float = _lerp_skill(0.12, 0.20, 0.40)
	var aggro_prob: float = _lerp_skill(0.38, 0.54, 0.73)
	var special_prob: float = _lerp_skill(0.20, 0.36, 0.54)
	var grapple_prob: float = _lerp_skill(0.08, 0.18, 0.34)
	var super_prob: float = _lerp_skill(0.22, 0.44, 0.68)
	var anti_air_prob: float = _lerp_skill(0.08, 0.22, 0.46)
	var post_atk_breather: float = _lerp_skill(0.48, 0.20, 0.12)

	if is_boss:
		react_min *= 0.92
		react_max *= 0.92
		post_atk_breather *= 0.90
		aggro_prob = minf(0.84, aggro_prob + 0.05)
		special_prob = minf(0.74, special_prob + 0.05)
		super_prob = minf(0.82, super_prob + 0.05)

	if me.arm_stance == Fighter.ArmStance.BARRAGE and skill_level >= 0.70:
		aggro_prob = minf(0.88, aggro_prob + 0.05)
		post_atk_breather *= 0.90
	elif me.arm_stance == Fighter.ArmStance.ANCHOR and skill_level >= 0.70:
		block_prob = minf(0.60, block_prob + 0.05)
		aggro_prob = maxf(0.42, aggro_prob - 0.04)

	var is_spamming: bool = (_opp_mash_pressure > 0.56) or (_opp_repeat_streak >= 3)
	if is_spamming:
		_spam_active_frames += 1
	var height_acc: float = _lerp_skill(0.18, 0.44, 0.68)

	if adapt_w > 0.0:
		anti_air_prob = minf(0.78, anti_air_prob + _opp_jump_pressure * 0.18 * adapt_w)
		block_prob = minf(0.58, block_prob + _opp_mash_pressure * 0.14 * adapt_w)
		if adapt_w >= 0.9:
			grapple_prob = minf(0.72, grapple_prob + _opp_mash_pressure * 0.16)
		if _opp_proj_pressure > 0.45 and dist > 180.0:
			special_prob = minf(0.82, special_prob + 0.14 * adapt_w)

	inp["move_x"] = move_hold

	# Reactive anti-grab defense: never sit blocking against telegraphed or repeated Grapple attempts!
	var opp_is_grab: bool = (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]) and bool(opp.current_move.get("is_grapple", false))
	if skill_level >= 0.70 and me.grounded and dist < 175.0 and (opp_is_grab or (_opp_grab_pressure > 0.45 and dist < 135.0 and opp.state in [Fighter.State.IDLE, Fighter.State.WALK])):
		if opp_is_grab:
			block_timer = 0.0
			inp["block_held"] = false
			var base_ag: float = _lerp_skill(0.10, 0.24, 0.48) if _opp_grab_pressure <= 0.40 else _lerp_skill(0.20, 0.48, 0.54)
			var anti_grab_ch: float = minf(0.88 if skill_level >= 1.5 else 0.80, base_ag + _opp_grab_pressure * 0.36)
			if randf() < anti_grab_ch:
				var ag_roll: float = randf()
				if ag_roll < 0.42:
					inp["up_just"] = true
					inp["move_x"] = dir_to_opp
				elif ag_roll < 0.78:
					inp["light_just"] = true
				else:
					inp["grapple_just"] = true
				move_hold = 0.0
				return _with_parry_intent(inp, me)
		elif _opp_grab_pressure > 0.55 and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR] and breather_timer <= 0.0:
			block_timer = 0.0
			inp["block_held"] = false
			if randf() < 0.55:
				inp["light_just"] = true
			else:
				inp["up_just"] = true
				inp["move_x"] = dir_to_opp
			breather_timer = post_atk_breather * 0.5
			return _with_parry_intent(inp, me)

	# Immediate post-hitstun defense when opponent keeps rushing in (never blocks past opp recovery!)
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and not opp_is_grab and opp.state != Fighter.State.ATTACK_RECOVERY and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or (absf(opp.velocity.x) > 120.0 and _opp_mash_pressure < 0.40)):
		inp["block_held"] = true
		return _with_parry_intent(inp, me)

	# Mid-air follow-up when close to opponent (Spark Dive-Kick / Cloud Glide Spread / Zephyr Cyclone / Air S / Air Throw!)
	if not me.grounded:
		if codename == "cloud" and me.velocity.y > 0.0:
			inp["up_held"] = true
		if dist < 165.0 and think_timer <= 0.08 and breather_timer <= 0.0:
			if randf() < aggro_prob:
				if not opp.grounded and dist < 105.0 and absf(me.position.y - opp.position.y) < 60.0 and randf() < grapple_prob * 0.85:
					inp["grapple_just"] = true
				elif me.special_cooldown <= 0.0 and randf() < special_prob * 0.55:
					inp["special_just"] = true
				elif codename in ["spark", "cloud", "zephyr"] or me.position.y < opp.position.y - 45.0:
					inp["heavy_just"] = true
				else:
					inp["light_just"] = true
				think_timer = randf_range(react_min, react_max)
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)

	# Archetype Hit-Cancel habits + OCTO-FLOW Ink Surge / Rekka / Branching Mix-ups!
	if not me.cancel_window:
		_cancel_rolled = false
	elif not _cancel_rolled:
		_cancel_rolled = true
		var cur_m_tag: String = str(me.current_move.get("tag", ""))
		if cur_m_tag == "spec_rekka_1":
			inp["special_just"] = true
			inp["down"] = (randf() < 0.52)
			return _with_parry_intent(inp, me)
		if codename == "spark" and me.trait_active_flag and randf() < aggro_prob * 0.65:
			inp["dash_just"] = true
			return _with_parry_intent(inp, me)
		elif codename == "zephyr" and me.grounded and cur_m_tag in ["light2", "light3", "light4", "air_cutter", "anti_air"] and randf() < aggro_prob * 0.65:
			inp["up_just"] = true
			return _with_parry_intent(inp, me)
		elif cur_m_tag in ["light", "light2", "poke"] and randf() < aggro_prob * 0.74:
			inp["heavy_just"] = true
			if randf() < 0.35:
				inp["down"] = true
			elif randf() < 0.55:
				inp["move_x"] = dir_to_opp
			return _with_parry_intent(inp, me)

	# Raise anti-spam block ceiling slightly for genuine 1-button mashers while keeping normal play fair.
	var blk_cap_sp: float = 0.94
	# At Medium-range skill levels, only activate against genuine repetition spam (is_spamming).
	var spam_height_acc: float = minf(0.95, height_acc + 0.35)
	if me.grounded and skill_level >= 0.75 and (skill_level >= 1.65 or is_boss or is_spamming):
		var skill_t: float = clampf((skill_level - 0.75) / 1.25, 0.0, 1.0)
		# Decisive anti-spam counter against repeated crouched specials (e.g. 2S spam): super, grab, 6H overhead, or jump-in!
		if is_spamming and (_last_opp_move_fam == "special" or opp.is_crouch_guarding()) and dist < 245.0 and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR] and opp.state in [Fighter.State.ATTACK_RECOVERY, Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
			block_timer = 0.0
			inp["block_held"] = false
			breather_timer = 0.0
			think_timer = 0.0
			move_hold = dir_to_opp
			if me.ink >= Fighter.INK_MAX and dist < 200.0:
				inp["super_just"] = true
			elif dist < 135.0:
				inp["grapple_just"] = true
			elif dist < 200.0:
				inp["move_x"] = dir_to_opp
				inp["heavy_just"] = true
			else:
				inp["move_x"] = dir_to_opp
				inp["up_just"] = true
			return _with_ex_and_parry(inp, me)
		if me.state == Fighter.State.BLOCKSTUN and opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] and dist < 235.0:
			var hold_ch: float = 0.96 if is_spamming else 0.60
			if randf() < hold_ch:
				block_timer = maxf(block_timer, 0.26)
				inp["block_held"] = true
				move_hold = 0.0
				var bs_opp_h: int = int(opp.current_move.get("hit_height", Fighter.HitHeight.MID))
				if bs_opp_h == Fighter.HitHeight.LOW and randf() < (spam_height_acc if is_spamming else height_acc):
					crouch_timer = 0.22
					inp["down"] = true
				elif (bs_opp_h == Fighter.HitHeight.OVERHEAD or not opp.grounded) and randf() < (spam_height_acc if is_spamming else height_acc):
					crouch_timer = 0.0
					inp["down"] = false
				return _with_parry_intent(inp, me)
		if opp.state == Fighter.State.ATTACK_RECOVERY and dist < 185.0 and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
			var pun_ch: float = 0.92 if is_spamming else 0.56
			if randf() < pun_ch:
				_guard_react_cd = 0.06
				block_timer = 0.0
				inp["block_held"] = false
				var picked_light: bool = false
				if is_spamming and me.ink >= Fighter.INK_MAX and dist < 185.0:
					inp["super_just"] = true
				elif is_spamming and dist < 148.0:
					var grab_reach_eff: float = 96.0 * float(me.data.get("grapple_reach", 1.0))
					var grab_p: float = 0.68 if _opp_mash_pressure > 0.68 else 0.48
					if dist < grab_reach_eff and randf() < grab_p:
						inp["grapple_just"] = true
					else:
						inp["light_just"] = true
						picked_light = true
				elif dist < 126.0 and is_spamming and randf() < 0.50:
					inp["grapple_just"] = true
				elif dist < 138.0 and is_spamming:
					inp["light_just"] = true
					picked_light = true
				elif randf() < 0.45:
					inp["down"] = true
					inp["heavy_just"] = true
				else:
					inp["heavy_just"] = true
				move_hold = 0.0
				if is_spamming:
					think_timer = 0.0
				breather_timer = 0.0 if (is_spamming and (picked_light or bool(inp.get("grapple_just", false)))) else (post_atk_breather * 0.65)
				return _with_parry_intent(inp, me)
		if _opp_mash_pressure > 0.68 and dist < 155.0 and not opp_is_grab and opp.state != Fighter.State.ATTACK_RECOVERY and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
			block_timer = maxf(block_timer, 0.22)
			inp["block_held"] = true
			move_hold = 0.0
			inp["move_x"] = 0.0
			return _with_parry_intent(inp, me)
		if block_timer > 0.0 and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or me.state == Fighter.State.BLOCKSTUN):
			inp["block_held"] = true
			move_hold = 0.0
			inp["move_x"] = 0.0
			var gh_opp_h: int = int(opp.current_move.get("hit_height", Fighter.HitHeight.MID))
			if gh_opp_h == Fighter.HitHeight.LOW and randf() < (spam_height_acc if is_spamming else height_acc):
				crouch_timer = 0.22
				inp["down"] = true
			elif (gh_opp_h == Fighter.HitHeight.OVERHEAD or not opp.grounded) and randf() < (spam_height_acc if is_spamming else height_acc):
				crouch_timer = 0.0
				inp["down"] = false
			return _with_parry_intent(inp, me)
		elif _guard_react_cd <= 0.0 and opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] and not opp_is_grab and dist < 235.0:
			_guard_react_cd = 0.04 if is_spamming else 0.07
			var blk_cap: float = blk_cap_sp
			var react_blk: float = minf(blk_cap, block_prob + _opp_mash_pressure * 0.62) if is_spamming else minf(0.54, block_prob + 0.14)
			if randf() < react_blk:
				block_timer = randf_range(0.16, 0.22) if is_spamming else randf_range(0.18, 0.26)
				inp["block_held"] = true
				move_hold = 0.0
				var r_opp_h: int = int(opp.current_move.get("hit_height", Fighter.HitHeight.MID))
				if r_opp_h == Fighter.HitHeight.LOW and randf() < (spam_height_acc if is_spamming else height_acc):
					crouch_timer = 0.22
					inp["down"] = true
				elif (r_opp_h == Fighter.HitHeight.OVERHEAD or not opp.grounded) and randf() < (spam_height_acc if is_spamming else height_acc):
					crouch_timer = 0.0
					inp["down"] = false
				return _with_parry_intent(inp, me)

	# Quick post-block counter against mashers so spam bots cannot endlessly trap us
	if skill_level >= 0.75 and me.grounded and block_timer <= 0.0 and is_spamming and dist < 155.0 and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR] and opp.state in [Fighter.State.ATTACK_RECOVERY, Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
		block_timer = 0.0
		inp["block_held"] = false
		think_timer = 0.0
		breather_timer = 0.0
		if dist < 124.0 and randf() < 0.52:
			inp["grapple_just"] = true
		elif dist < 142.0:
			inp["light_just"] = true
		else:
			inp["down"] = true
			inp["heavy_just"] = true
		move_hold = 0.0
		return _with_parry_intent(inp, me)

	if think_timer > 0.0:
		return _with_parry_intent(inp, me)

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
						return _with_parry_intent(inp, me)
		elif st_type == "vents":
			for item in stage_props.get("items", []):
				if str(item.get("state", "idle")) == "telegraph" and absf(me.position.x - float(item.get("x", 0.0))) < 55.0 and me.grounded:
					move_hold = dir_to_opp
					inp["move_x"] = move_hold
					return _with_parry_intent(inp, me)
		elif st_type == "current" and str(stage_props.get("state", "idle")) == "active":
			var c_dir: float = float(stage_props.get("dir", 1))
			if (me.position.x < 210.0 and c_dir < 0.0) or (me.position.x > 1070.0 and c_dir > 0.0):
				crouch_timer = 0.25
				inp["down"] = true
				move_hold = -c_dir
				inp["move_x"] = move_hold
				return _with_parry_intent(inp, me)

	# 1. React to incoming projectiles & stationary floor hazards (Aqua slides under high/mid shots)
	for p in incoming_projs:
		if is_instance_valid(p) and p.alive and p.owner_idx != me.player_idx:
			var p_dist: float = absf(p.position.x - me.position.x)
			var is_stationary: bool = absf(p.velocity.x) < 1.0
			var is_ground_hazard: bool = p.kind in ["earth_spire", "geyser", "shockwave", "abyss_tentacle"]
			var threatening: bool = (p_dist < 115.0) if is_stationary else (signf(p.velocity.x) == signf(me.position.x - p.position.x) and p_dist < 230.0)
			if threatening:
				if codename == "aqua" and not is_ground_hazard and me.grounded and me.special_cooldown <= 0.0 and randf() < minf(0.90, special_prob + _opp_proj_pressure * 0.22 * adapt_w):
					inp["special_just"] = true
					inp["down"] = true
					move_hold = 0.0
					return _with_parry_intent(inp, me)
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
					return _with_parry_intent(inp, me)

	# 1b. Whiff / Recovery Punish awareness - actively chase Punish Counters!
	if opp.state == Fighter.State.ATTACK_RECOVERY and me.grounded and breather_timer <= 0.0 and skill_level >= 0.70:
		if dist < 185.0 and randf() < _lerp_skill(0.10, 0.34, 0.68):
			if dist < 125.0 and randf() < 0.45:
				inp["light_just"] = true
			else:
				inp["heavy_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return _with_parry_intent(inp, me)

	# 1c. Anti-zoning aggression vs hovering Cloud or ranged bubble spam
	if str(opp.data.get("codename", "")) == "cloud" and dist > 190.0 and me.grounded and breather_timer <= 0.0:
		if randf() < _lerp_skill(0.18, 0.36, 0.48):
			move_hold = dir_to_opp
			inp["move_x"] = move_hold
			if dist > 250.0 and randf() < 0.55:
				inp["dash_just"] = true
			elif randf() < 0.35:
				inp["up_just"] = true
			return _with_parry_intent(inp, me)

	# 2. Height-aware guard reaction -> Block High/Mid/Low accurately by difficulty!
	var opp_attacking: bool = opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]
	var eff_block_prob: float = minf(0.64, block_prob + 0.08) if codename == "terra" else block_prob
	if opp_attacking and dist < 195.0:
		if randf() < eff_block_prob:
			block_timer = randf_range(0.20, 0.30)
			inp["block_held"] = true
			move_hold = 0.0
			var opp_h: int = int(opp.current_move.get("hit_height", Fighter.HitHeight.MID))
			if opp_h == Fighter.HitHeight.LOW and randf() < height_acc:
				crouch_timer = 0.24
				inp["down"] = true
			elif opp_h == Fighter.HitHeight.OVERHEAD or not opp.grounded:
				if randf() < height_acc:
					crouch_timer = 0.0
					inp["down"] = false
			elif codename == "titan" and difficulty != GameState.AIDifficulty.EASY and randf() < 0.30:
				crouch_timer = 0.22
				inp["down"] = true
			return _with_parry_intent(inp, me)

	# 3. Anti-Air if opponent jumps near us
	if not opp.grounded and dist < 150.0 and opp.position.y < Fighter.FLOOR_Y - 75.0 and me.grounded and breather_timer <= 0.0:
		if randf() < anti_air_prob:
			inp["up_held"] = true
			inp["heavy_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return _with_parry_intent(inp, me)

	# 4. Unleash 8-Arm Super when full & in range
	var super_range: float = 340.0 if codename in ["cloud", "aqua"] else (260.0 if codename in ["mirage", "blaze", "kraken"] else 195.0)
	if me.ink >= Fighter.INK_MAX and dist < super_range and breather_timer <= 0.0 and randf() < super_prob:
		inp["super_just"] = true
		move_hold = 0.0
		breather_timer = post_atk_breather * 1.4
		return _with_parry_intent(inp, me)

	# Abyssos Specialized Phase-Aware AI (boss uses phase 2 boosts; playable Abyssos uses Free/EX specials too!)
	if codename == "kraken":
		var p2_boost: float = 0.14 if (me.boss_phase >= 2 or me.trait_active_flag) else 0.0
		var kr_can_spec: bool = (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) if not me.is_boss else (me.ink >= Fighter.SPECIAL_COST)
		if kr_can_spec and dist > 165.0 and breather_timer <= 0.0 and randf() < minf(0.84, special_prob + p2_boost):
			inp["special_just"] = true
			inp["down"] = (randf() < (0.62 if (me.boss_phase >= 2 or me.trait_active_flag) else 0.48))
			move_hold = 0.0
			breather_timer = post_atk_breather * (0.95 if me.boss_phase >= 2 else 1.10)
			return _with_parry_intent(inp, me)

	# 4b. Blaze unleashes FREE EX Inferno when Magma Heat hits 100%!
	if codename == "blaze" and me.trait_value >= 100.0 and dist < 290.0 and breather_timer <= 0.0 and randf() < special_prob:
		inp["special_just"] = true
		inp["down"] = (dist < 145.0)
		move_hold = 0.0
		breather_timer = post_atk_breather
		return _with_parry_intent(inp, me)

	# 5. Preferred fighting distance per species (tightened to reduce passive timeouts)
	var ideal_min: float = 68.0
	var ideal_max: float = 126.0
	if codename == "cloud":
		ideal_min = 160.0
		ideal_max = 255.0
	elif codename in ["mirage", "aqua"]:
		ideal_min = 102.0
		ideal_max = 172.0
		if codename == "mirage" and _opp_mash_pressure > 0.50 and adapt_w >= 0.9 and dist < 140.0 and me.special_cooldown <= 0.0 and randf() < 0.30:
			inp["special_just"] = true
			inp["down"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return _with_parry_intent(inp, me)
	elif codename in ["spark", "zephyr", "blaze"]:
		ideal_min = 66.0
		ideal_max = 124.0
		if codename == "zephyr" and me.trait_value >= 1.0 and dist < 200.0 and me.grounded and breather_timer <= 0.0 and randf() < 0.16:
			inp["up_just"] = true

	# Immediate post-hitstun defense when opponent keeps rushing in (never blocks past opp recovery!)
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and not opp_is_grab and opp.state != Fighter.State.ATTACK_RECOVERY and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or (absf(opp.velocity.x) > 120.0 and _opp_mash_pressure < 0.40)):
		inp["block_held"] = true
		return _with_parry_intent(inp, me)

	# During post-attack breather, only reposition gently - gives the player a fair opening!
	if breather_timer > 0.0:
		if dist > ideal_max + 25.0:
			move_hold = dir_to_opp
		elif dist < ideal_min - 20.0 and randf() < 0.55:
			move_hold = -dir_to_opp
		else:
			move_hold = 0.0
		inp["move_x"] = move_hold
		return _with_parry_intent(inp, me)

	# 6. Close-range combat choices + High/Low Mix-ups (6H Overhead, 2H Low) & 6S
	var close_grab_dist: float = 148.0 if codename == "titan" else 118.0
	if dist < close_grab_dist:
		if codename == "cloud" and breather_timer <= 0.0 and me.grounded:
			if (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and randf() < 0.24:
				inp["special_just"] = true
				inp["move_x"] = dir_to_opp
				move_hold = -dir_to_opp
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)
			elif randf() < 0.22:
				inp["up_just"] = true
				move_hold = -dir_to_opp
				inp["move_x"] = move_hold
				breather_timer = post_atk_breather * 0.8
				return _with_parry_intent(inp, me)
		var opp_guarded: bool = opp.is_guarding() or opp.is_anchored()
		var titan_grab_bias: float = 0.14 if codename == "titan" else 0.0
		if opp_guarded:
			var mix_roll: float = randf()
			var spark_mix_bias: float = 0.14 if codename == "spark" else 0.0
			if mix_roll < minf(0.55, grapple_prob + titan_grab_bias + spark_mix_bias * 0.5):
				inp["grapple_just"] = true
				inp["move_x"] = -dir_to_opp if (me.position.x < 260.0 or me.position.x > 1020.0) else 0.0
				move_hold = 0.0
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)
			elif difficulty >= GameState.AIDifficulty.MEDIUM and mix_roll < 0.82:
				inp["heavy_just"] = true
				if opp.is_crouch_guarding():
					inp["move_x"] = dir_to_opp # 6H Overhead!
				else:
					inp["down"] = true # 2H Low Sweep!
				move_hold = 0.0
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)

		if randf() < aggro_prob:
			var roll: float = randf()
			if roll < 0.44:
				inp["light_just"] = true
				var low_or_fwd: float = randf()
				if low_or_fwd < 0.28:
					inp["down"] = true
				elif low_or_fwd < 0.50:
					inp["move_x"] = dir_to_opp
			elif roll < 0.72:
				if difficulty >= GameState.AIDifficulty.MEDIUM and randf() < 0.56:
					var h_roll: float = randf()
					if opp.is_crouch_guarding():
						inp["move_x"] = dir_to_opp # 6H Overhead!
					elif h_roll < 0.68:
						inp["down"] = true # 2H Low Sweep!
				elif codename == "titan" and difficulty != GameState.AIDifficulty.EASY and randf() < 0.35:
					crouch_timer = 0.14
					inp["down"] = true
				inp["heavy_just"] = true
			elif roll < 0.85 and randf() < minf(0.90, grapple_prob * 1.3 + titan_grab_bias):
				inp["grapple_just"] = true
			elif (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0 or (codename == "blaze" and me.trait_value >= 100.0)) and randf() < special_prob:
				inp["special_just"] = true
				var s_roll: float = randf()
				if s_roll < 0.52:
					inp["down"] = true # 2S tactical
				else:
					inp["move_x"] = dir_to_opp # 6S advancing special!
			else:
				inp["light_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather
			return _with_parry_intent(inp, me)

	# 7. Mid-range pokes & Free/EX Specials (5S Shot, 6S Approach, 2S Tactical)
	if skill_level >= 0.75 and opp.is_crouch_guarding() and dist >= 118.0 and dist < 195.0 and me.grounded and randf() < 0.45:
		move_hold = dir_to_opp
		inp["move_x"] = dir_to_opp
		if randf() < 0.65:
			inp["heavy_just"] = true
		else:
			inp["dash_just"] = true
		breather_timer = post_atk_breather * 0.6
		return _with_ex_and_parry(inp, me)
	if dist >= 118.0 and dist <= 275.0:
		if randf() < aggro_prob * 0.78:
			if codename == "cloud":
				if (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and randf() < special_prob * 0.7:
					inp["special_just"] = true
					inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.35)
				else:
					inp["heavy_just"] = true
				move_hold = -dir_to_opp if dist < 190.0 else 0.0
				breather_timer = post_atk_breather * 1.45
				return _with_parry_intent(inp, me)
			elif codename == "titan" and (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and dist < 230.0 and randf() < special_prob:
				inp["special_just"] = true
				if dist < 185.0 and randf() < 0.45:
					inp["move_x"] = dir_to_opp # 6S Crushing Grasp
				else:
					inp["down"] = (dist < 210.0 and difficulty != GameState.AIDifficulty.EASY and randf() < 0.45)
				move_hold = 0.0
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)
			elif codename == "spark" and (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and randf() < special_prob:
				inp["special_just"] = true
				if randf() < 0.45:
					inp["move_x"] = dir_to_opp # 6S Zig-Zag Blitz
				else:
					inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.50)
				move_hold = dir_to_opp
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)
			elif codename == "mirage" or codename in ["zephyr", "terra", "blaze", "aqua", "kraken"]:
				if (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and randf() < special_prob * 0.8:
					inp["special_just"] = true
					if dist < 185.0 and randf() < 0.48:
						inp["move_x"] = dir_to_opp # 6S unique advance!
					else:
						var can_tactical: bool = (codename in ["mirage", "terra", "aqua", "kraken"]) or (dist < 165.0)
						inp["down"] = (can_tactical and difficulty != GameState.AIDifficulty.EASY and randf() < 0.35)
				elif dist < 190.0:
					inp["heavy_just"] = true
				else:
					move_hold = dir_to_opp
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)
			elif dist < 162.0:
				inp["heavy_just"] = true
				move_hold = 0.0
				breather_timer = post_atk_breather
				return _with_parry_intent(inp, me)

	# 8. Long-range zoning or closing distance
	if dist > ideal_max:
		if codename == "titan" and me.grounded and dist > 220.0 and randf() < 0.36:
			move_hold = dir_to_opp
			inp["move_x"] = move_hold
			inp["dash_just"] = true
			return _with_parry_intent(inp, me)
		if codename == "titan" and me.grounded and me.trait_value < 100.0 and dist > 290.0 and difficulty != GameState.AIDifficulty.EASY and randf() < 0.06:
			crouch_timer = 0.35
			inp["down"] = true
			move_hold = 0.0
			return _with_parry_intent(inp, me)
		if codename == "cloud" and randf() < aggro_prob * 0.55:
			if (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and randf() < special_prob * 0.6:
				inp["special_just"] = true
				inp["down"] = (difficulty != GameState.AIDifficulty.EASY and randf() < 0.40)
			else:
				inp["heavy_just"] = true
			move_hold = 0.0
			breather_timer = post_atk_breather * 1.45
			return _with_parry_intent(inp, me)
		elif dist > 260.0 and (me.special_cooldown <= 0.0 or me.ex_prime_timer > 0.0) and not me.free_proj_active and randf() < special_prob * 0.35:
			# Every fighter can fire their Free Special projectile at long range (without spamming if already on screen)!
			inp["special_just"] = true
			inp["down"] = false
			move_hold = 0.0
			breather_timer = post_atk_breather
			return _with_parry_intent(inp, me)
		move_hold = dir_to_opp
		if dist > 220.0 and difficulty >= GameState.AIDifficulty.MEDIUM and me.grounded and randf() < (0.55 if difficulty == GameState.AIDifficulty.HARD else 0.36):
			inp["dash_just"] = true
		elif randf() < 0.14 and me.grounded:
			inp["up_just"] = true
	elif dist < ideal_min:
		move_hold = -dir_to_opp if randf() < 0.38 else 0.0
		if codename == "cloud" and me.grounded and randf() < 0.28:
			inp["up_just"] = true
	else:
		var r: float = randf()
		if r < 0.56:
			move_hold = dir_to_opp
		elif r < 0.80:
			move_hold = 0.0
		else:
			move_hold = -dir_to_opp

	inp["move_x"] = move_hold

	# Immediate post-hitstun defense when opponent keeps rushing in (never blocks past opp recovery!)
	if _post_hit_guard_timer > 0.0 and dist < 210.0 and not opp_is_grab and opp.state != Fighter.State.ATTACK_RECOVERY and (opp.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] or (absf(opp.velocity.x) > 120.0 and _opp_mash_pressure < 0.40)):
		inp["block_held"] = true
		return _with_parry_intent(inp, me)
	return _with_ex_and_parry(inp, me)


func _with_ex_and_parry(inp: Dictionary, me: Fighter) -> Dictionary:
	if bool(inp.get("special_just", false)) and skill_level >= 1.1 and me.ink >= 45.0:
		if randf() < _lerp_skill(0.0, 0.10, 0.35):
			_ex_hold_timer = 0.16
			inp["special_held"] = true
	return _with_parry_intent(inp, me)


func _with_parry_intent(inp: Dictionary, me: Fighter) -> Dictionary:
	if bool(inp.get("special_just", false)) and skill_level >= 1.1 and me.ink >= 45.0 and _ex_hold_timer <= 0.0:
		if randf() < _lerp_skill(0.0, 0.10, 0.35):
			_ex_hold_timer = 0.16
			inp["special_held"] = true
	if bool(inp.get("block_held", false)) and not me.prev_block_held and me.parry_cooldown <= 0.0 and me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
		if skill_level >= 0.70 or is_boss:
			var pt: float = clampf((skill_level - 0.70) / 1.30, 0.0, 1.0)
			if is_boss:
				pt = maxf(pt, 0.55)
			var is_true_spam: bool = (_opp_mash_pressure > 0.56) or (_opp_repeat_streak >= 3)
			var parry_ch: float = lerpf(0.65, 0.80, pt) if is_true_spam else lerpf(0.04, 0.14, pt)
			inp["ai_allow_parry"] = (randf() < parry_ch)
	return inp
