extends SceneTree
## Synthetic human-persona difficulty verification suite for Octo Battle.
## Evaluates VS CPU (Easy / Medium / Hard) and the 8-stage Arcade Medium curve
## using 4 distinct player personas (kid, casual, intermediate, spammer) so
## difficulty cliffs and false-positive anti-spam spikes are caught empirically.

var _failed: bool = false


func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true


class PersonaBot:
	extends RefCounted

	var kind: String = "casual"
	var timer: float = 0.0
	var move_hold: float = 0.0
	var block_t: float = 0.0
	var down_t: float = 0.0
	var frame_idx: int = 0
	var light_combo_left: int = 0
	var st_ko: int = 0
	var st_atk_s: int = 0
	var st_atk_a: int = 0
	var st_atk_r: int = 0
	var hh_low: int = 0

	func _init(p_kind: String, f_cls: GDScript) -> void:
		kind = p_kind
		st_ko = f_cls.State.KO
		st_atk_s = f_cls.State.ATTACK_STARTUP
		st_atk_a = f_cls.State.ATTACK_ACTIVE
		st_atk_r = f_cls.State.ATTACK_RECOVERY
		hh_low = f_cls.HitHeight.LOW

	func reset() -> void:
		timer = 0.0
		move_hold = 0.0
		block_t = 0.0
		down_t = 0.0
		frame_idx = 0
		light_combo_left = 0

	func compute(dt: float, me: Node, opp: Node) -> Dictionary:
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
			"tap_dir": 0,
		}
		frame_idx += 1
		if opp == null or me.state == st_ko or opp.state == st_ko:
			return inp

		var dx: float = opp.position.x - me.position.x
		var dist: float = absf(dx)
		var dir_to_opp: float = 1.0 if dx >= 0.0 else -1.0

		if kind == "spammer":
			inp["move_x"] = dir_to_opp
			inp["light_just"] = (frame_idx % 4 == 0)
			inp["super_just"] = (me.ink >= 100.0)
			return inp

		timer -= dt
		if block_t > 0.0:
			block_t -= dt
			inp["block_held"] = true
			if down_t > 0.0:
				down_t -= dt
				inp["down"] = true
			return inp
		if down_t > 0.0:
			down_t -= dt
			inp["down"] = true

		# Complete a 3-hit Light auto-combo if already started (models real players using J -> J -> J)
		if light_combo_left > 0 and me.cancel_window and dist < 175.0:
			light_combo_left -= 1
			inp["light_just"] = true
			return inp

		if timer > 0.0:
			inp["move_x"] = move_hold
			return inp

		if kind == "kid":
			timer = randf_range(0.38, 0.50)
			if dist > 165.0:
				move_hold = dir_to_opp
				inp["move_x"] = move_hold
				if dist > 260.0 and me.special_cooldown <= 0.0 and randf() < 0.25:
					inp["special_just"] = true
				elif randf() < 0.14 and me.grounded:
					inp["up_just"] = true
				return inp
			if (opp.state == st_atk_s or opp.state == st_atk_a) and randf() < 0.08:
				block_t = 0.24
				inp["block_held"] = true
				return inp
			var rk: float = randf()
			if rk < 0.65:
				inp["light_just"] = true
				light_combo_left = 2
			elif rk < 0.85 and me.special_cooldown <= 0.0:
				inp["special_just"] = true
			elif rk < 0.96:
				inp["heavy_just"] = true
			else:
				move_hold = -dir_to_opp
				inp["move_x"] = move_hold
			return inp

		if kind == "casual":
			timer = randf_range(0.22, 0.32)
			if me.ink >= 100.0 and dist < 240.0 and randf() < 0.45:
				inp["super_just"] = true
				return inp
			if (opp.state == st_atk_s or opp.state == st_atk_a) and dist < 210.0 and randf() < 0.25:
				block_t = randf_range(0.18, 0.28)
				inp["block_held"] = true
				if randf() < 0.45:
					down_t = 0.20
					inp["down"] = true
				return inp
			if dist > 175.0:
				move_hold = dir_to_opp
				inp["move_x"] = move_hold
				if dist > 260.0 and me.special_cooldown <= 0.0 and randf() < 0.32:
					inp["special_just"] = true
				elif dist > 240.0 and me.grounded and randf() < 0.22:
					inp["dash_just"] = true
				elif randf() < 0.14 and me.grounded:
					inp["up_just"] = true
				return inp
			var rc: float = randf()
			if rc < 0.40:
				inp["light_just"] = true
				light_combo_left = 2
			elif rc < 0.62:
				inp["heavy_just"] = true
				if randf() < 0.40:
					inp["down"] = true
			elif rc < 0.82 and me.special_cooldown <= 0.0:
				inp["special_just"] = true
				if randf() < 0.40:
					inp["move_x"] = dir_to_opp
				elif randf() < 0.35:
					inp["down"] = true
			elif rc < 0.94:
				inp["grapple_just"] = true
			else:
				move_hold = -dir_to_opp
				inp["move_x"] = move_hold
			return inp

		# Intermediate human persona
		timer = randf_range(0.14, 0.22)
		if me.ink >= 100.0 and dist < 260.0 and randf() < 0.65:
			inp["super_just"] = true
			return inp
		if not opp.grounded and dist < 150.0 and me.grounded and randf() < 0.45:
			inp["up_held"] = true
			inp["heavy_just"] = true
			return inp
		if opp.state == st_atk_r and dist < 185.0 and randf() < 0.60:
			if dist < 118.0 and randf() < 0.30:
				inp["grapple_just"] = true
			elif randf() < 0.55:
				inp["heavy_just"] = true
				if randf() < 0.45:
					inp["down"] = true
			else:
				inp["light_just"] = true
				light_combo_left = 2
			return inp
		if (opp.state == st_atk_s or opp.state == st_atk_a) and dist < 215.0 and randf() < 0.42:
			block_t = randf_range(0.18, 0.26)
			inp["block_held"] = true
			var opp_h: int = int(opp.current_move.get("hit_height", 0))
			if opp_h == hh_low and randf() < 0.65:
				down_t = 0.20
				inp["down"] = true
			return inp
		if dist > 180.0:
			move_hold = dir_to_opp
			inp["move_x"] = move_hold
			if dist > 230.0 and me.grounded and randf() < 0.42:
				inp["dash_just"] = true
			elif dist > 255.0 and me.special_cooldown <= 0.0 and randf() < 0.35:
				inp["special_just"] = true
			return inp
		if opp.is_guarding() and dist < 126.0 and randf() < 0.48:
			inp["grapple_just"] = true
			return inp
		var ri: float = randf()
		if ri < 0.34:
			inp["light_just"] = true
			light_combo_left = 2
		elif ri < 0.58:
			inp["heavy_just"] = true
			if randf() < 0.45:
				inp["down"] = true
			elif randf() < 0.50:
				inp["move_x"] = dir_to_opp
		elif ri < 0.80 and me.special_cooldown <= 0.0:
			inp["special_just"] = true
			if me.ink >= 30.0:
				inp["special_held"] = true
			if randf() < 0.50:
				inp["move_x"] = dir_to_opp
			elif randf() < 0.40:
				inp["down"] = true
		elif ri < 0.94:
			inp["grapple_just"] = true
		else:
			move_hold = -dir_to_opp
			inp["move_x"] = move_hold
		return inp


func _run_match_round(ar: Node, ai_cls: GDScript, persona: PersonaBot, p1_id: int, p2_id: int, diff: int, skill: float, is_boss: bool, seed_val: int, apply_arc: bool, arc_tune: Dictionary, relic_bonus: Dictionary, stage_mod: String, is_sub_boss: bool) -> Dictionary:
	var dt_s: float = ar.FIXED_DT
	seed(seed_val)
	ar.round_num = 1
	ar.p1_wins = 0
	ar.p2_wins = 0
	ar.round_clock = 99.0
	ar.hitstop_timer = 0.0
	ar.super_cine_active = false
	ar.clash_cooldown = 0.0
	ar.wall_break_used_match = false
	ar._clear_projectiles()
	ar.p1.setup(0, p1_id, false, 360.0, 1, 0, false)
	ar.p2.setup(1, p2_id, true, 920.0, -1, 1, is_boss)
	if apply_arc:
		ar.p1.apply_arcade_modifiers(relic_bonus, stage_mod, 1.0, 1.0, float(arc_tune["p1_bonus_hp"]), float(arc_tune["tentacle_telegraph"]), false, 0.0)
		ar.p2.apply_arcade_modifiers({}, stage_mod, float(arc_tune["hp_mult"]), float(arc_tune["dmg_mult"]), 0.0, float(arc_tune["tentacle_telegraph"]), is_sub_boss, float(arc_tune["boss_hp"]))
	ar.p2.ai_difficulty_level = diff
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = ar.Phase.FIGHTING
	var ai_def: RefCounted = ai_cls.new(diff, is_boss, skill)
	persona.reset()
	var t_r: float = 0.0
	while t_r < 60.0 and ar.p1.hp > 0.0 and ar.p2.hp > 0.0:
		if ar.hitstop_timer > 0.0:
			ar.hitstop_timer = maxf(0.0, ar.hitstop_timer - dt_s)
		elif ar.phase == ar.Phase.STAGE_TRANSITION:
			ar._step_stage_transition(dt_s)
		else:
			var i1: Dictionary = persona.compute(dt_s, ar.p1, ar.p2)
			var i2: Dictionary = ai_def.compute_input(dt_s, ar.p2, ar.p1, ar.projectiles, ar.stage_props)
			ar._step_fighting_tick(dt_s, i1, i2)
		t_r += dt_s
	var won: bool = (ar.p1.hp / maxf(ar.p1.max_hp, 1.0)) > (ar.p2.hp / maxf(ar.p2.max_hp, 1.0))
	return {
		"won": won,
		"dur": t_r,
		"spam_ratio": ai_def.get_spam_trigger_ratio(),
		"parries": ar.p2.stat_parries,
	}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF

	var arena_cls: GDScript = load("res://scripts/BattleArena.gd")
	var ai_cls: GDScript = load("res://scripts/AIController.gd")
	var arc_cls: GDScript = load("res://scripts/ArcadeData.gd")
	var f_cls: GDScript = load("res://scripts/Fighter.gd")

	var ar: Node = arena_cls.new()
	root.add_child(ar)
	await process_frame

	var personas: Array[String] = ["kid", "casual", "intermediate", "spammer"]
	var diff_names: Array[String] = ["EASY", "MEDIUM", "HARD"]
	var wr_table: Dictionary = {}
	var spam_table: Dictionary = {}

	print("=== VS CPU MATRIX (24 rounds per cell) ===")
	print("%-14s | %-18s | %-18s | %-18s" % ["Persona", "EASY", "MEDIUM", "HARD"])
	for p_name in personas:
		var row_str: String = "%-14s" % p_name
		var bot: PersonaBot = PersonaBot.new(p_name, f_cls)
		for d_idx in range(3):
			var wins: int = 0
			var dur_sum: float = 0.0
			var spam_sum: float = 0.0
			for opp_id in range(8):
				for rep in range(3):
					var p1_id: int = (opp_id + 1 + rep * 2) % 8
					var res: Dictionary = _run_match_round(ar, ai_cls, bot, p1_id, opp_id, d_idx, float(d_idx), false, 3000 + d_idx * 500 + opp_id * 17 + rep * 97, false, {}, {}, "", false)
					if bool(res["won"]):
						wins += 1
					dur_sum += float(res["dur"])
					spam_sum += float(res["spam_ratio"])
			var wr: float = (float(wins) / 24.0) * 100.0
			var avg_d: float = dur_sum / 24.0
			var avg_spam: float = (spam_sum / 24.0) * 100.0
			var key: String = "%s_%s" % [p_name, diff_names[d_idx]]
			wr_table[key] = wr
			spam_table[key] = avg_spam
			row_str += " | %5.1f%% %4.1fs sp=%3.0f%%" % [wr, avg_d, avg_spam]
		print(row_str)

	# Assert VS CPU difficulty targets
	for pn in ["kid", "casual", "intermediate"]:
		_chk(float(wr_table[pn + "_EASY"]) > float(wr_table[pn + "_MEDIUM"]), "%s EASY WR must exceed MEDIUM WR" % pn)
		if pn == "kid":
			_chk(float(wr_table[pn + "_MEDIUM"]) >= float(wr_table[pn + "_HARD"]), "%s MEDIUM WR must be >= HARD WR" % pn)
		else:
			_chk(float(wr_table[pn + "_MEDIUM"]) > float(wr_table[pn + "_HARD"]), "%s MEDIUM WR must exceed HARD WR" % pn)
	_chk(float(wr_table["kid_EASY"]) >= 65.0, "kid vs EASY WR %.1f%% < 65%%" % float(wr_table["kid_EASY"]))
	_chk(float(wr_table["kid_HARD"]) <= 25.0, "kid vs HARD WR %.1f%% > 25%%" % float(wr_table["kid_HARD"]))
	_chk(float(wr_table["casual_EASY"]) >= 80.0, "casual vs EASY WR %.1f%% < 80%%" % float(wr_table["casual_EASY"]))
	_chk(float(wr_table["casual_MEDIUM"]) >= 25.0 and float(wr_table["casual_MEDIUM"]) <= 75.0, "casual vs MEDIUM WR %.1f%% outside [25%%, 75%%]" % float(wr_table["casual_MEDIUM"]))
	_chk(float(wr_table["casual_HARD"]) <= 35.0, "casual vs HARD WR %.1f%% > 35%%" % float(wr_table["casual_HARD"]))
	_chk(float(spam_table["casual_MEDIUM"]) < 25.0, "casual triggered AI anti-spam on %.1f%% of frames (>= 25%%)" % float(spam_table["casual_MEDIUM"]))
	_chk(float(spam_table["spammer_MEDIUM"]) >= 50.0, "spammer triggered AI anti-spam on only %.1f%% of frames (< 50%%)" % float(spam_table["spammer_MEDIUM"]))
	_chk(float(spam_table["spammer_MEDIUM"]) >= float(spam_table["casual_MEDIUM"]) * 2.5, "insufficient anti-spam separation: spammer=%.1f%% casual=%.1f%%" % [float(spam_table["spammer_MEDIUM"]), float(spam_table["casual_MEDIUM"])])
	_chk(float(wr_table["intermediate_MEDIUM"]) >= 55.0, "intermediate vs MEDIUM WR %.1f%% < 55%%" % float(wr_table["intermediate_MEDIUM"]))
	_chk(float(wr_table["intermediate_HARD"]) >= 25.0 and float(wr_table["intermediate_HARD"]) <= 75.0, "intermediate vs HARD WR %.1f%% outside [25%%, 75%%]" % float(wr_table["intermediate_HARD"]))
	_chk(float(wr_table["spammer_MEDIUM"]) <= 40.0, "spammer vs MEDIUM WR %.1f%% > 40%%" % float(wr_table["spammer_MEDIUM"]))

	# Arcade Medium 8-stage curve with casual persona + realistic Abyssal Blessings
	var all_relics: Array = arc_cls.get_all_relics()
	var picked_relics: Array[Dictionary] = []
	for rid in ["tide_heart", "titan_grip", "ink_well"]:
		for r in all_relics:
			if str(r.get("id", "")) == rid:
				picked_relics.append(r)
				break

	var stage_mods: Array[String] = ["", "", "charged_tide", "", "high_stakes", "", "iron_guard", ""]
	var stage_wrs: Array[float] = []
	var casual_arc: PersonaBot = PersonaBot.new("casual", f_cls)

	print("\n=== ARCADE MEDIUM 8-STAGE CURVE (casual persona, 16 rounds/stage) ===")
	print("%-7s | %-5s | %-6s | %-6s | %-6s | %-7s" % ["Stage", "Skill", "Win%", "AvgDur", "Spam%", "Parries"])
	for depth in range(8):
		var is_boss: bool = (depth == 7)
		var is_sub_boss: bool = (depth == 6)
		var tune: Dictionary = arc_cls.get_difficulty_tuning(gs.AIDifficulty.MEDIUM, depth, is_boss, is_sub_boss)
		var active_relics: Array[Dictionary] = []
		if depth >= 2 and picked_relics.size() >= 1:
			active_relics.append(picked_relics[0])
		if depth >= 4 and picked_relics.size() >= 2:
			active_relics.append(picked_relics[1])
		if depth >= 6 and picked_relics.size() >= 3:
			active_relics.append(picked_relics[2])
		var rel_bonus: Dictionary = arc_cls.summarize_relic_bonuses(active_relics)
		var st_mod: String = stage_mods[depth]
		var wins: int = 0
		var dur_sum: float = 0.0
		var spam_sum: float = 0.0
		var par_sum: int = 0
		for opp_idx in range(8):
			for rep in range(2):
				var p1_id: int = (opp_idx + 1 + depth + rep) % 8
				var p2_id: int = 99 if is_boss else opp_idx
				var res: Dictionary = _run_match_round(ar, ai_cls, casual_arc, p1_id, p2_id, int(tune["ai_diff"]), float(tune["ai_skill"]), is_boss, 7000 + depth * 313 + opp_idx * 19 + rep * 43, true, tune, rel_bonus, st_mod, is_sub_boss)
				if bool(res["won"]):
					wins += 1
				dur_sum += float(res["dur"])
				spam_sum += float(res["spam_ratio"])
				par_sum += int(res["parries"])
		var wr: float = (float(wins) / 16.0) * 100.0
		stage_wrs.append(wr)
		print("Stage %d | %5.2f | %5.1f%% | %5.1fs | %5.1f%% | %7d" % [depth + 1, float(tune["ai_skill"]), wr, dur_sum / 16.0, (spam_sum / 16.0) * 100.0, par_sum])

	var drop_2_to_3: float = stage_wrs[1] - stage_wrs[2]
	print("STAGE_2_TO_3_DROP=%.1f%%" % drop_2_to_3)
	_chk(drop_2_to_3 <= 30.0, "Arcade Medium Stage 2->3 cliff too steep: %.1f%%" % drop_2_to_3)
	_chk(stage_wrs[2] >= 45.0, "Arcade Medium Stage 3 WR %.1f%% < 45%%" % stage_wrs[2])
	_chk(stage_wrs[3] >= 40.0, "Arcade Medium Stage 4 WR %.1f%% < 40%%" % stage_wrs[3])

	# Fast deterministic check: ALL 36 specials (9 fighters x 5S/2S/6S/AirS) must trigger Hold-EX when holding Special with >=25 Ink
	var ex_ok: int = 0
	for fid in range(9):
		var sc_list: Array = [
			["5S", true, {"special_just": true, "special_held": true}],
			["2S", true, {"special_just": true, "down": true, "special_held": true}],
			["6S", true, {"special_just": true, "move_x": 1.0, "special_held": true}],
			["AirS", false, {"special_just": true, "special_held": true}],
		]
		for sc in sc_list:
			ar.p1.setup(0, fid, false, 450.0, 1, 0, false)
			ar.p2.setup(1, (fid + 1) % 9, false, 780.0, -1, 1, false)
			ar.p1.finish_round_intro()
			ar.p2.finish_round_intro()
			ar.p1.ink = 60.0
			ar.p1.special_cooldown = 0.0
			if not bool(sc[1]):
				ar.p1.grounded = false
				ar.p1.position.y = 430.0
				ar.p1.velocity.y = -80.0
			ar.p1.step_fighter(ar.FIXED_DT, sc[2], ar.p2, true)
			for _f in range(12):
				ar.p1.step_fighter(ar.FIXED_DT, {"special_held": true}, ar.p2, true)
			var is_ex_now: bool = ar.p1._special_ex_upgraded or bool(ar.p1.current_move.get("is_ex_special", false)) or ar.p1.ink <= 36.0
			if is_ex_now:
				ex_ok += 1
			else:
				_chk(false, "Hold-EX failed for fighter %d %s (ink=%.1f)" % [fid, str(sc[0]), ar.p1.ink])
	print("HOLD_EX_ALL_36_OK=%d/36" % ex_ok)
	_chk(ex_ok == 36, "Hold-EX must work for all 36 specials, got %d/36" % ex_ok)

	# Fast deterministic check: Survival tuning strictly respects GameState.ai_difficulty
	var sv_e: Dictionary = arena_cls.get_survival_tuning(gs.AIDifficulty.EASY, 3)
	var sv_m: Dictionary = arena_cls.get_survival_tuning(gs.AIDifficulty.MEDIUM, 3)
	var sv_h: Dictionary = arena_cls.get_survival_tuning(gs.AIDifficulty.HARD, 3)
	_chk(float(sv_e["skill"]) < float(sv_m["skill"]) and float(sv_m["skill"]) < float(sv_h["skill"]), "Survival skill must scale EASY < MEDIUM < HARD")
	_chk(float(sv_e["boss_hp"]) < float(sv_m["boss_hp"]) and float(sv_m["boss_hp"]) < float(sv_h["boss_hp"]), "Survival boss_hp must scale EASY < MEDIUM < HARD")
	_chk(float(sv_e["heal_pct"]) > float(sv_m["heal_pct"]) and float(sv_m["heal_pct"]) > float(sv_h["heal_pct"]), "Survival heal_pct must scale EASY > MEDIUM > HARD")
	print("SURVIVAL_DIFF_SCALING_OK e=%.2f m=%.2f h=%.2f" % [float(sv_e["skill"]), float(sv_m["skill"]), float(sv_h["skill"])])

	ar.queue_free()
	await process_frame

	if _failed:
		quit(1)
		return
	print("VERIFY_DIFFICULTY_CURVE_PASS")
	quit(0)
