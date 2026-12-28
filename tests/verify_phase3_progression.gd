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
	var roster_cls = load("res://scripts/FighterRoster.gd")
	var ach_cls = load("res://scripts/AchievementsData.gd")
	var arc_cls = load("res://scripts/ArcadeData.gd")
	var arena_cls = load("res://scripts/BattleArena.gd")
	var ai_cls = load("res://scripts/AIController.gd")

	# 1. Roster & Playable Abyssos verification
	var all_f: Array = roster_cls.get_all()
	_chk(all_f.size() == 9, "Roster must contain 9 playable fighters (got %d)" % all_f.size())
	var ab: Dictionary = roster_cls.get_by_id(8)
	_chk(str(ab.get("codename", "")) == "kraken" and not bool(ab.get("is_boss", true)), "Fighter id=8 must be playable Abyssos")
	_chk(int(ab.get("max_hp", 0)) >= 1400 and int(ab.get("max_hp", 0)) <= 1550, "Playable Abyssos max_hp must be in balanced range [1400, 1550]")
	_chk(roster_cls.get_trials("kraken").size() == 3, "Playable Abyssos must define 3 combo trials")
	for pi in range(5):
		var pc: Dictionary = roster_cls.get_palette_colors(8, pi)
		_chk(pc.has("body") and pc.has("accent"), "Palette %d must define body and accent" % pi)

	var ab_tree: Array = arc_cls.generate_run_tree(8)
	_chk(ab_tree.size() == 8 and int(ab_tree[7]["fighter_id"]) == 99, "Arcade run for Abyssos must have 8 stages ending at Boss 99")
	print("ROSTER_AND_ABYSSOS_OK")

	# 2. Achievements Catalog & Milestone Unlocks (in-memory without polluting user save)
	var all_a: Array = ach_cls.get_all()
	_chk(all_a.size() == 16, "Achievements catalog must contain 16 entries (got %d)" % all_a.size())
	for a in all_a:
		_chk(str(a.get("title_en", "")) != "" and str(a.get("title_he", "")) != "", "Achievement %s missing title" % str(a.get("id", "")))
		_chk(str(a.get("desc_en", "")) != "" and str(a.get("desc_he", "")) != "", "Achievement %s missing desc" % str(a.get("id", "")))

	var backup_save: Dictionary = {
		"ach": gs.unlocked_achievements.duplicate(),
		"gold": gs.golden_unlocked,
		"neon": gs.neon_abyss_unlocked,
		"ghost": gs.coral_ghost_unlocked,
		"aby": gs.abyssos_unlocked,
		"wins": gs.arcade_wins,
		"combo": gs.best_combo,
		"cleared": gs.arcade_cleared_ids.duplicate(),
		"diffs": gs.arcade_cleared_diffs.duplicate(),
	}
	var save_existed: bool = FileAccess.file_exists(gs.SAVE_PATH)
	var save_bytes: PackedByteArray = FileAccess.get_file_as_bytes(gs.SAVE_PATH) if save_existed else PackedByteArray()

	gs.unlocked_achievements.clear()
	gs.golden_unlocked = false
	gs.neon_abyss_unlocked = false
	gs.coral_ghost_unlocked = false
	gs.abyssos_unlocked = false
	gs.arcade_wins = 0
	gs.best_combo = 0
	gs.arcade_cleared_ids.clear()
	gs.arcade_cleared_diffs.clear()

	_chk(not gs.is_fighter_unlocked(8), "Abyssos must start locked")
	_chk(gs.get_unlocked_palettes() == [0, 1], "Initial palettes must be [0, 1]")

	var toast_hits: Array[int] = [0]
	var cb := func(_d: Dictionary): toast_hits[0] += 1
	gs.achievement_unlocked.connect(cb)

	_chk(gs.unlock_achievement("combo_8"), "First unlock of combo_8 must return true")
	_chk(not gs.unlock_achievement("combo_8"), "Duplicate unlock of combo_8 must return false")
	_chk(gs.golden_unlocked and gs.is_palette_unlocked(2), "combo_8 must unlock Champion Gold")
	gs.unlock_achievement("first_blood")
	gs.unlock_achievement("wall_breaker")
	gs.unlock_achievement("perfect_round")
	_chk(gs.neon_abyss_unlocked and gs.is_palette_unlocked(3), "4 achievements must unlock Neon Abyss")
	gs.unlock_achievement("no_block_win")
	gs.unlock_achievement("super_finisher")
	gs.unlock_achievement("stance_master")
	gs.unlock_achievement("online_warrior")
	_chk(gs.coral_ghost_unlocked and gs.is_palette_unlocked(4), "8 achievements must unlock Coral Ghost")
	gs.unlock_achievement("arcade_hard_clear")
	_chk(gs.abyssos_unlocked and gs.is_fighter_unlocked(8), "arcade_hard_clear must unlock Playable Abyssos")
	_chk(toast_hits[0] == 9, "Expected 9 unique toast emissions (got %d)" % toast_hits[0])
	gs.achievement_unlocked.disconnect(cb)

	# Restore user's original save state cleanly
	gs.unlocked_achievements = backup_save["ach"]
	gs.golden_unlocked = backup_save["gold"]
	gs.neon_abyss_unlocked = backup_save["neon"]
	gs.coral_ghost_unlocked = backup_save["ghost"]
	gs.abyssos_unlocked = backup_save["aby"]
	gs.arcade_wins = backup_save["wins"]
	gs.best_combo = backup_save["combo"]
	gs.arcade_cleared_ids = backup_save["cleared"]
	gs.arcade_cleared_diffs = backup_save["diffs"]
	if save_existed:
		var wf: FileAccess = FileAccess.open(gs.SAVE_PATH, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer(save_bytes)
			wf.close()
	elif FileAccess.file_exists(gs.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.SAVE_PATH))
	print("ACHIEVEMENTS_AND_UNLOCKS_OK")

	# 3. Playable Abyssos Balance Check (16 rounds vs all 8 core fighters on MEDIUM + HARD)
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	var ab_wins: int = 0
	var total_dur: float = 0.0
	var dt_sim: float = arena_cls.FIXED_DT
	for diff_i in range(2):
		var diff_val: int = gs.AIDifficulty.MEDIUM if diff_i == 0 else gs.AIDifficulty.HARD
		for opp_id in range(8):
			seed(9100 + diff_i * 100 + opp_id)
			ar.p1.setup(0, 8, true, 360.0, 1, 0, false)
			ar.p2.setup(1, opp_id, true, 920.0, -1, 0, false)
			ar.p1.finish_round_intro()
			ar.p2.finish_round_intro()
			ar.phase = arena_cls.Phase.FIGHTING
			ar.hitstop_timer = 0.0
			ar.super_cine_active = false
			ar.wall_break_used_match = false
			ar._clear_projectiles()
			ar.round_clock = 99.0
			var ai1 = ai_cls.new(diff_val, false)
			var ai2 = ai_cls.new(diff_val, false)
			var t_r: float = 0.0
			while t_r < 55.0 and ar.p1.hp > 0.0 and ar.p2.hp > 0.0:
				if ar.hitstop_timer > 0.0:
					ar.hitstop_timer = maxf(0.0, ar.hitstop_timer - dt_sim)
				elif ar.phase == arena_cls.Phase.STAGE_TRANSITION:
					ar._step_stage_transition(dt_sim)
				else:
					var i1: Dictionary = ai1.compute_input(dt_sim, ar.p1, ar.p2, ar.projectiles, ar.stage_props)
					var i2: Dictionary = ai2.compute_input(dt_sim, ar.p2, ar.p1, ar.projectiles, ar.stage_props)
					ar._step_fighting_tick(dt_sim, i1, i2)
				t_r += dt_sim
			print("  d=%d opp=%d t=%.1fs p1=%.0f p2=%.0f ph=%d" % [diff_i, opp_id, t_r, ar.p1.hp, ar.p2.hp, ar.phase])
			total_dur += t_r
			if (ar.p1.hp / ar.p1.max_hp) > (ar.p2.hp / ar.p2.max_hp):
				ab_wins += 1
	ar.queue_free()
	await process_frame
	var avg_dur: float = total_dur / 16.0
	var wr_pct: float = (float(ab_wins) / 16.0) * 100.0
	print("ABYSSOS_BALANCE wins=%d/16 wr=%.1f%% avg_dur=%.1fs" % [ab_wins, wr_pct, avg_dur])
	_chk(wr_pct >= 20.0 and wr_pct <= 80.0, "Abyssos WR out of balanced band: %.1f%%" % wr_pct)
	_chk(avg_dur >= 10.0 and avg_dur <= 45.0, "Abyssos avg round duration out of band: %.1fs" % avg_dur)

	if _failed:
		quit(1)
		return
	print("VERIFY_PHASE3_PROGRESSION_PASS")
	quit(0)
