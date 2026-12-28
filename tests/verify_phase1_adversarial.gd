extends SceneTree

var _failed: bool = false

func _init() -> void:
	call_deferred("_run")

func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true

func _run() -> void:
	await process_frame
	var gs = root.get_node("/root/GameState")
	var nm = root.get_node("/root/NetManager")
	var arena_cls = load("res://scripts/BattleArena.gd")
	var ai_cls = load("res://scripts/AIController.gd")
	var rb_cls = load("res://scripts/OnlineBattleSync.gd")
	var rep_cls = load("res://scripts/ReplaySystem.gd")

	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame

	# === TEST 1: All 54 specials (9 fighters x 6) must set special_cooldown > 0.0 ===
	var ok_cd: int = 0
	var total_cd: int = 0
	for fid in range(9):
		ar.p1.setup(0, fid, false, 450.0, 1, 0, false)
		ar.p2.setup(1, (fid + 1) % 9, false, 780.0, -1, 1, false)
		var spec_cases: Array = [
			["5S", true, {"special_just": true}],
			["2S", true, {"special_just": true, "down": true}],
			["6S", true, {"special_just": true, "move_x": 1.0}],
			["4S", true, {"special_just": true, "move_x": -1.0}],
			["AirS", false, {"special_just": true}],
			["8S", true, {"special_just": true, "up_held": true}],
		]
		for sc in spec_cases:
			total_cd += 1
			ar.p1.reset_for_round(450.0, 1, false)
			ar.p1.facing = 1
			ar.p1.ink = 50.0
			ar.p1.special_cooldown = 0.0
			if not bool(sc[1]):
				ar.p1.grounded = false
				ar.p1.position.y = 440.0
				ar.p1.velocity.y = -100.0
			ar.p1._start_special(sc[2], ar.p2)
			if ar.p1.special_cooldown > 0.0:
				ok_cd += 1
			else:
				_chk(false, "Fighter %d %s left special_cooldown=%.3f" % [fid, str(sc[0]), ar.p1.special_cooldown])
	_chk(ok_cd == 54, "Special cooldown check: %d/54" % ok_cd)
	print("TEST1_SPECIAL_COOLDOWN_OK %d/%d" % [ok_cd, total_cd])

	# === TEST 2: prejump_up_heavy ONLY snaps in start_heavy, never in light/grapple/special ===
	ar.p1.setup(0, 1, false, 500.0, 1, 0, false)
	for kind in ["light", "grapple", "special", "heavy"]:
		ar.p1.reset_for_round(500.0, 1, false)
		ar.p1.position.y = 582.0 - 12.0
		ar.p1.velocity.y = -320.0
		ar.p1.grounded = false
		ar.p1.ink = 0.0
		if kind == "light":
			ar.p1._start_light({"light_just": true, "up_held": true})
			_chk(not ar.p1.grounded, "start_light must NOT snap airborne fighter to ground")
		elif kind == "grapple":
			ar.p1._start_grapple({"grapple_just": true, "up_held": true})
			_chk(not ar.p1.grounded, "start_grapple must NOT snap airborne fighter to ground")
		elif kind == "special":
			ar.p1._start_special({"special_just": true, "up_held": true}, ar.p2)
			_chk(not ar.p1.grounded, "start_special must NOT snap airborne fighter to ground")
		elif kind == "heavy":
			ar.p1._start_heavy({"heavy_just": true, "up_held": true})
			_chk(str(ar.p1.current_move.get("tag", "")) == "cmd_8h_spin_up", "start_heavy MUST snap pre-jump Up+Heavy into grounded 8H")
	print("TEST2_PREJUMP_SNAP_OK")

	# === TEST 3: Rollback KO & Time-Over (p1_wins == 1), Checksum expansion, Replay overwrite, Deferred achievements ===
	ar.is_online = true
	nm.local_slot = 0
	# 3a. Time-Over rollback over 6 frames must yield p1_wins == 1 (never 3!)
	ar.p1.setup(0, 0, false, 400.0, 1, 0, false)
	ar.p2.setup(1, 1, false, 800.0, -1, 1, false)
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = arena_cls.Phase.FIGHTING
	ar.p1_wins = 0
	ar.p2_wins = 0
	ar.p1.hp = ar.p1.max_hp
	ar.p2.hp = ar.p2.max_hp * 0.5
	ar.round_clock = 0.03 # expires after 2 ticks!
	ar._rec_p1.clear()
	ar._rec_p2.clear()
	ar._rb_snapshots.clear()
	nm.begin_round_rollback(1, 0)
	for t in range(6):
		ar._rb_snapshots[t] = rb_cls.save_arena_state(ar)
		nm.submit_local_input(0)
		var pair: Dictionary = nm.pop_tick_inputs()
		if ar.phase == arena_cls.Phase.FIGHTING:
			rb_cls._execute_combat_tick(ar, pair)
	# Force a rollback from tick 0 -> 6!
	nm.pending_rollback_tick = 0
	rb_cls.perform_rollback_if_needed(ar)
	_chk(ar.p1_wins == 1, "Time-Over rollback must award exactly p1_wins=1, got %d" % ar.p1_wins)
	_chk(ar.phase == arena_cls.Phase.ROUND_OVER, "Phase after Time-Over rollback must be ROUND_OVER")

	# 3b. KO rollback over 6 frames must yield p1_wins == 1 and defer online achievements until confirmed
	var prev_ach: Array[String] = gs.unlocked_achievements.duplicate()
	gs.unlocked_achievements.erase("perfect_round")
	gs.unlocked_achievements.erase("no_block_win")
	ar.p1.setup(0, 0, false, 520.0, 1, 0, false)
	ar.p2.setup(1, 1, false, 600.0, -1, 1, false)
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = arena_cls.Phase.FIGHTING
	ar.p1_wins = 0
	ar.p2_wins = 0
	ar.round_clock = 90.0
	ar._local_blocked_this_round = false
	ar._pending_online_achievements.clear()
	ar._rec_p1.clear()
	ar._rec_p2.clear()
	ar._rb_snapshots.clear()
	ar.p2.hp = 1.0 # dies on first tick when p1 hits
	nm.begin_round_rollback(1, 0)
	var b_light: int = rep_cls.pack_input({"light_just": true})
	var b_block: int = rep_cls.pack_input({"block_held": true})
	for t in range(10):
		ar._rb_snapshots[t] = rb_cls.save_arena_state(ar)
		nm.submit_local_input(b_light if t == 0 else 0)
		var pair_ko: Dictionary = nm.pop_tick_inputs()
		if ar.phase == arena_cls.Phase.FIGHTING:
			rb_cls._execute_combat_tick(ar, pair_ko)
	_chk(ar.p1_wins == 1, "Predicted KO must set p1_wins=1, got %d" % ar.p1_wins)
	_chk(not gs.is_achievement_unlocked("perfect_round"), "Online perfect_round must NOT unlock before rollback window confirms!")
	# Now simulate remote actually held BLOCK -> rollback cancels the KO!
	for t in range(10):
		nm._remote_buf[t] = b_block
	nm.pending_rollback_tick = 0
	rb_cls.perform_rollback_if_needed(ar)
	_chk(ar.p1_wins == 0 and ar.phase == arena_cls.Phase.FIGHTING, "Cancelled KO rollback must restore p1_wins=0 and FIGHTING (wins=%d phase=%d)" % [ar.p1_wins, ar.phase])
	_chk(ar._pending_online_achievements.is_empty(), "Cancelled KO must clear pending online achievements")
	_chk(ar._rec_p2.size() > 0 and ar._rec_p2[0] == b_block, "Rollback must overwrite online replay _rec_p2 with corrected remote input!")
	gs.unlocked_achievements = prev_ach

	# 3d. Rollback-triggered KO inside step_fighting_tick() (predicted block -> real unblocked KO) must yield p1_wins == 1 (never 2!) and show KO banner
	ar.p1.setup(0, 0, false, 520.0, 1, 0, false)
	ar.p2.setup(1, 1, false, 600.0, -1, 1, false)
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = arena_cls.Phase.FIGHTING
	ar.p1_wins = 0
	ar.p2_wins = 0
	ar.round_clock = 90.0
	ar.hitstop_timer = 0.0
	ar.clash_cooldown = 0.0
	ar.hud.banner_timer = 0.0
	ar.p2.hp = 1.0
	ar._rec_p1.clear()
	ar._rec_p2.clear()
	ar._rb_snapshots.clear()
	nm.begin_round_rollback(1, 1)
	# Predict remote holds BLOCK from confirmed tick 0 so P2 survives ticks 1..11 in FIGHTING phase
	nm._remote_buf[0] = b_block
	nm.last_confirmed_remote_tick = 0
	for t in range(12):
		ar._rb_snapshots[t] = rb_cls.save_arena_state(ar)
		nm.submit_local_input(b_light if t == 0 else 0)
		var pair_surv: Dictionary = nm.pop_tick_inputs()
		rb_cls._execute_combat_tick(ar, pair_surv)
	_chk(ar.phase == arena_cls.Phase.FIGHTING and ar.p1_wins == 0, "Predicted block must keep P2 alive before rollback")
	# Late packet reveals remote did NOT block on ticks 1..11 -> step_fighting_tick() triggers rollback KO and MUST stop without double-awarding wins!
	for t in range(1, 12):
		nm._remote_buf[t] = 0
	nm.pending_rollback_tick = 1
	var stepped_after_ko: bool = rb_cls.step_fighting_tick(ar)
	_chk(not stepped_after_ko, "step_fighting_tick must return false immediately when rollback enters ROUND_OVER")
	_chk(ar.phase == arena_cls.Phase.ROUND_OVER, "Rollback-triggered KO must leave phase == ROUND_OVER")
	_chk(ar.p1_wins == 1, "Rollback-triggered KO via step_fighting_tick must award p1_wins=1 (never 2!), got %d" % ar.p1_wins)
	_chk(ar.hud.banner_timer > 0.0, "Rollback-triggered KO must re-display HUD KO banner after resimulation unmutes")
	ar.p1_wins = 0
	ar.p2_wins = 0
	ar.phase = arena_cls.Phase.FIGHTING
	ar.round_clock = 90.0

	# 3c. Expanded checksum must match snapshot checksum and detect arm_stance, guard_hp, wins, clock, projectiles
	var snap_cs: Dictionary = rb_cls.save_arena_state(ar)
	var cs_live: int = rb_cls.compute_sync_checksum(ar.p1, ar.p2, ar)
	var cs_snap: int = rb_cls.compute_sync_checksum_from_snapshot(snap_cs)
	_chk(cs_live == cs_snap, "Live checksum (%d) must equal snapshot checksum (%d)" % [cs_live, cs_snap])
	ar.p1.arm_stance = ar.p1.ArmStance.BARRAGE
	_chk(rb_cls.compute_sync_checksum(ar.p1, ar.p2, ar) != cs_live, "Checksum must change when arm_stance changes")
	ar.p1.arm_stance = ar.p1.ArmStance.BALANCED
	ar.p1.guard_hp = 50.0
	_chk(rb_cls.compute_sync_checksum(ar.p1, ar.p2, ar) != cs_live, "Checksum must change when guard_hp changes")
	ar.p1.guard_hp = 100.0
	ar.p1_wins = 1
	_chk(rb_cls.compute_sync_checksum(ar.p1, ar.p2, ar) != cs_live, "Checksum must change when p1_wins changes")
	ar.p1_wins = 0
	ar.round_clock = 55.0
	_chk(rb_cls.compute_sync_checksum(ar.p1, ar.p2, ar) != cs_live, "Checksum must change when round_clock changes")
	ar.is_online = false
	print("TEST3_ROLLBACK_CHECKSUM_REPLAY_OK")

	var dt_s: float = 1.0 / 60.0

	# === TEST 4: 324 Stance Mirror Rounds (9 fighters x 6 seeds x 6 pairs, HARD) ===
	var stance_pairs: Array = [
		["BARRAGE", "ANCHOR", 1, 2],
		["BARRAGE", "BALANCED", 1, 0],
		["ANCHOR", "BALANCED", 2, 0],
		["DYNAMIC", "BARRAGE", -1, 1],
		["DYNAMIC", "ANCHOR", -1, 2],
		["DYNAMIC", "BALANCED", -1, 0],
	]
	print("=== TEST4 STANCE MIRRORS (324 rounds, HARD) ===")
	var dyn_total_w: int = 0
	var dyn_total_g: int = 0
	for sp in stance_pairs:
		var n_a: String = str(sp[0])
		var n_b: String = str(sp[1])
		var st_a: int = int(sp[2])
		var st_b: int = int(sp[3])
		var wins_a: int = 0
		var games_ab: int = 0
		for fid in range(9):
			for sd in range(6):
				seed(91000 + fid * 100 + sd * 13 + (st_a + 2) * 7 + (st_b + 2) * 3)
				ar.round_num = 1
				ar.p1_wins = 0
				ar.p2_wins = 0
				ar.round_clock = 99.0
				ar.hitstop_timer = 0.0
				ar.super_cine_active = false
				ar.clash_cooldown = 0.0
				ar.active_stage_id = gs.StageId.CORAL_REEF
				ar._reset_stage_mechanics()
				ar._clear_projectiles()
				ar.p1.setup(0, fid, true, 360.0, 1, 0, false)
				ar.p2.setup(1, fid, true, 920.0, -1, 1, false)
				ar.p1.finish_round_intro()
				ar.p2.finish_round_intro()
				if st_a >= 0:
					ar.p1.arm_stance = st_a
				if st_b >= 0:
					ar.p2.arm_stance = st_b
				ar.phase = arena_cls.Phase.FIGHTING
				var ai1 = ai_cls.new(gs.AIDifficulty.HARD, false)
				var ai2 = ai_cls.new(gs.AIDifficulty.HARD, false)
				var t_sim: float = 0.0
				while t_sim < 99.0 and (ar.phase == arena_cls.Phase.FIGHTING or ar.phase == arena_cls.Phase.STAGE_TRANSITION):
					if ar.phase == arena_cls.Phase.STAGE_TRANSITION:
						ar._step_stage_transition(dt_s)
						t_sim += dt_s
						continue
					if ar.hitstop_timer > 0.0:
						ar.hitstop_timer = maxf(0.0, ar.hitstop_timer - dt_s)
						t_sim += dt_s
						continue
					var i1: Dictionary = ai1.compute_input(dt_s, ar.p1, ar.p2, ar.projectiles, ar.stage_props)
					var i2: Dictionary = ai2.compute_input(dt_s, ar.p2, ar.p1, ar.projectiles, ar.stage_props)
					if st_a >= 0:
						i1["stance_just"] = false
						ar.p1.arm_stance = st_a
					if st_b >= 0:
						i2["stance_just"] = false
						ar.p2.arm_stance = st_b
					ar._step_fighting_tick(dt_s, i1, i2)
					t_sim += dt_s
				games_ab += 1
				if (ar.p1.hp / maxf(ar.p1.max_hp, 1.0)) >= (ar.p2.hp / maxf(ar.p2.max_hp, 1.0)):
					wins_a += 1
		var wr: float = float(wins_a) / float(games_ab)
		print("  %-8s vs %-8s: %5.1f%% (%d/%d)" % [n_a, n_b, wr * 100.0, wins_a, games_ab])
		if st_a >= 0:
			_chk(wr >= 0.42 and wr <= 0.58, "Stance %s vs %s WR %.1f%% outside [42%%, 58%%]" % [n_a, n_b, wr * 100.0])
		else:
			dyn_total_w += wins_a
			dyn_total_g += games_ab
	var dyn_wr: float = float(dyn_total_w) / maxf(1.0, float(dyn_total_g))
	print("  DYNAMIC overall: %5.1f%% (%d/%d)" % [dyn_wr * 100.0, dyn_total_w, dyn_total_g])
	_chk(dyn_wr >= 0.50, "Dynamic AI stance WR %.1f%% below 50%%" % (dyn_wr * 100.0))

	# === TEST 5: All 6 Spam Bots vs MEDIUM and HARD (18 rounds each = 216 rounds) ===
	var spam_kinds: Array[String] = ["Light", "Heavy", "Grab", "6S", "2S", "5S"]
	print("=== TEST5 SPAM BOTS (18 rounds each) ===")
	for diff_idx in [gs.AIDifficulty.MEDIUM, gs.AIDifficulty.HARD]:
		var d_lbl: String = "MED" if diff_idx == gs.AIDifficulty.MEDIUM else "HARD"
		var max_allow: float = 0.35 if diff_idx == gs.AIDifficulty.MEDIUM else 0.34
		for sk in spam_kinds:
			var sw: int = 0
			seed(55500 + diff_idx * 100 + spam_kinds.find(sk) * 17)
			for opp_id in range(9):
				for rep in range(2):
					ar.round_num = 1
					ar.p1_wins = 0
					ar.p2_wins = 0
					ar.round_clock = 99.0
					ar.hitstop_timer = 0.0
					ar.super_cine_active = false
					ar.clash_cooldown = 0.0
					ar.active_stage_id = gs.StageId.CORAL_REEF
					ar._reset_stage_mechanics()
					ar._clear_projectiles()
					ar.p1.setup(0, (opp_id + 1 + rep) % 9, false, 360.0, 1, 0, false)
					ar.p2.setup(1, opp_id, true, 920.0, -1, 1, false)
					ar.p1.finish_round_intro()
					ar.p2.finish_round_intro()
					ar.phase = arena_cls.Phase.FIGHTING
					var ai_d = ai_cls.new(diff_idx, false)
					var f_i: int = 0
					var t_s: float = 0.0
					while t_s < 99.0 and (ar.phase == arena_cls.Phase.FIGHTING or ar.phase == arena_cls.Phase.STAGE_TRANSITION):
						if ar.phase == arena_cls.Phase.STAGE_TRANSITION:
							ar._step_stage_transition(dt_s)
							t_s += dt_s
							continue
						if ar.hitstop_timer > 0.0:
							ar.hitstop_timer = maxf(0.0, ar.hitstop_timer - dt_s)
							t_s += dt_s
							continue
						var dx_d: float = 1.0 if ar.p2.position.x >= ar.p1.position.x else -1.0
						var sinp: Dictionary = {"move_x": dx_d, "super_just": (ar.p1.ink >= 100.0)}
						var pulse: bool = (f_i % 4 == 0)
						match sk:
							"Light": sinp["light_just"] = pulse
							"Heavy": sinp["heavy_just"] = pulse
							"Grab": sinp["grapple_just"] = pulse
							"6S": sinp["special_just"] = pulse
							"2S":
								sinp["down"] = true
								sinp["special_just"] = pulse
							"5S":
								sinp["move_x"] = 0.0 if pulse else dx_d
								sinp["special_just"] = pulse
						var id2: Dictionary = ai_d.compute_input(dt_s, ar.p2, ar.p1, ar.projectiles, ar.stage_props)
						ar._step_fighting_tick(dt_s, sinp, id2)
						f_i += 1
						t_s += dt_s
					if (ar.p1.hp / maxf(ar.p1.max_hp, 1.0)) > (ar.p2.hp / maxf(ar.p2.max_hp, 1.0)):
						sw += 1
			var swr: float = float(sw) / 18.0
			print("  %-4s vs %-5s spam: %5.1f%% (%d/18)" % [d_lbl, sk, swr * 100.0, sw])
			_chk(swr <= max_allow + 0.001, "%s vs %s spam %.1f%% > %.0f%%" % [d_lbl, sk, swr * 100.0, max_allow * 100.0])

	# === TEST 6: 432-round 9x9 Roster Balance (3 seeds x 2 diffs x 72 pairs) ===
	var fnames: Array[String] = ["titan", "spark", "mirage", "cloud", "zephyr", "terra", "blaze", "aqua", "kraken"]
	var seeds9: Array[int] = [202612, 202613, 202614]
	var comb_w: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var comb_g: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var med_w9: Array[float] = []
	var hrd_w9: Array[float] = []
	med_w9.resize(9)
	hrd_w9.resize(9)
	print("=== TEST6 9x9 ROSTER BALANCE (432 rounds) ===")
	for diff_idx in [gs.AIDifficulty.MEDIUM, gs.AIDifficulty.HARD]:
		var d_name: String = "MEDIUM" if diff_idx == gs.AIDifficulty.MEDIUM else "HARD"
		var w9: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
		var g9: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
		var ko9: int = 0
		var tot9: int = 0
		for sd in seeds9:
			for i in range(9):
				for j in range(9):
					if i == j:
						continue
					seed(sd * 100 + i * 11 + j + diff_idx * 1000)
					tot9 += 1
					ar.round_num = 1
					ar.p1_wins = 0
					ar.p2_wins = 0
					ar.round_clock = 99.0
					ar.hitstop_timer = 0.0
					ar.super_cine_active = false
					ar.clash_cooldown = 0.0
					ar.active_stage_id = gs.StageId.CORAL_REEF
					ar._reset_stage_mechanics()
					ar._clear_projectiles()
					ar.p1.setup(0, i, true, 360.0, 1, 0, false)
					ar.p2.setup(1, j, true, 920.0, -1, 1, false)
					ar.p1.finish_round_intro()
					ar.p2.finish_round_intro()
					ar.phase = arena_cls.Phase.FIGHTING
					var ai1 = ai_cls.new(diff_idx, false)
					var ai2 = ai_cls.new(diff_idx, false)
					var t_s: float = 0.0
					while t_s < 99.0 and (ar.phase == arena_cls.Phase.FIGHTING or ar.phase == arena_cls.Phase.STAGE_TRANSITION):
						if ar.phase == arena_cls.Phase.STAGE_TRANSITION:
							ar._step_stage_transition(dt_s)
							t_s += dt_s
							continue
						if ar.hitstop_timer > 0.0:
							ar.hitstop_timer = maxf(0.0, ar.hitstop_timer - dt_s)
							t_s += dt_s
							continue
						var i1: Dictionary = ai1.compute_input(dt_s, ar.p1, ar.p2, ar.projectiles, ar.stage_props)
						var i2: Dictionary = ai2.compute_input(dt_s, ar.p2, ar.p1, ar.projectiles, ar.stage_props)
						ar._step_fighting_tick(dt_s, i1, i2)
						t_s += dt_s
					if ar.p1.hp <= 0.0 or ar.p2.hp <= 0.0:
						ko9 += 1
					g9[i] += 1
					g9[j] += 1
					comb_g[i] += 1
					comb_g[j] += 1
					if (ar.p1.hp / maxf(ar.p1.max_hp, 1.0)) >= (ar.p2.hp / maxf(ar.p2.max_hp, 1.0)):
						w9[i] += 1
						comb_w[i] += 1
					else:
						w9[j] += 1
						comb_w[j] += 1
		print("  -- %s (ko=%d/%d) --" % [d_name, ko9, tot9])
		for k in range(9):
			var wr: float = float(w9[k]) / float(g9[k])
			if diff_idx == gs.AIDifficulty.MEDIUM:
				med_w9[k] = wr * 100.0
			else:
				hrd_w9[k] = wr * 100.0
			print("    %-8s: %5.1f%% (%d-%d)" % [fnames[k], wr * 100.0, w9[k], g9[k] - w9[k]])
	print("  -- COMBINED 9x9 (432 rounds) --")
	for k in range(9):
		var cwr: float = float(comb_w[k]) / float(comb_g[k])
		print("    %-8s: %5.1f%% (M=%.1f%% H=%.1f%%)" % [fnames[k], cwr * 100.0, med_w9[k], hrd_w9[k]])
		_chk(cwr >= 0.38 and cwr <= 0.62, "Combined 9x9 %s WR %.1f%% outside [38%%, 62%%]" % [fnames[k], cwr * 100.0])

	ar.queue_free()
	await process_frame
	if _failed:
		print("VERIFY_PHASE1_ADVERSARIAL_FAIL")
		quit(1)
		return
	print("VERIFY_PHASE1_ADVERSARIAL_PASS")
	quit(0)
