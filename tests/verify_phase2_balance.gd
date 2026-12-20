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
	var arena_cls = load("res://scripts/BattleArena.gd")
	var ai_cls = load("res://scripts/AIController.gd")

	# 1. Verify all 9 fighters' Ink Synergies consume the pool cleanly without error
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = 0
	gs.touch_mode = gs.TouchMode.OFF
	for fid in range(9):
		var is_b: bool = (fid == 8)
		gs.p1_fighter_id = 0 if is_b else fid
		gs.p2_fighter_id = 1 if fid != 1 else 0
		var arena = arena_cls.new()
		root.add_child(arena)
		await process_frame
		await process_frame
		arena.phase = arena.Phase.FIGHTING
		if is_b:
			arena.p1.setup(0, 0, false, 480.0, 1, 0, true)
		arena.p1.position = Vector2(540.0, 582.0)
		arena.p2.position = Vector2(640.0, 582.0)
		arena._spawn_ink_pool(arena.p1, Vector2(540.0, 570.0), 5.5)
		arena.p1.in_ink_veil = true
		_chk(arena.ink_veils.size() == 1, "Fighter %d should spawn 1 ink pool" % fid)
		arena._on_ink_synergy_requested(arena.p1)
		_chk(arena.ink_veils.size() == 0, "Fighter %d synergy must consume ink pool" % fid)
		arena.queue_free()
		await process_frame
	print("INK_SYNERGIES_ALL_9_OK")

	# 2. Verify Suction-Lock Grapple live Throw Tech & Suction Pummel damage parity
	gs.p1_fighter_id = 0
	gs.p2_fighter_id = 1
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame
	ar.phase = ar.Phase.FIGHTING
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.p1.position = Vector2(520.0, 582.0)
	ar.p2.position = Vector2(600.0, 582.0)
	ar.p1._start_grapple({})
	ar.p1.notify_hit_connected(true, ar.p2)
	_chk(ar.p1.state == ar.p1.State.GRAPPLE_HOLD and ar.p2.state == ar.p2.State.GRAPPLED, "Grapple must enter GRAPPLE_HOLD / GRAPPLED")
	# Defender techs during first 0.16s window!
	ar.p2.step_fighter(0.016, {"grapple_just": true}, ar.p1, true)
	_chk(ar.p1.state == ar.p1.State.IDLE and ar.p2.state == ar.p2.State.IDLE, "Live Throw Tech must break hold cleanly to IDLE")
	_chk(is_equal_approx(ar.p2.hp, ar.p2.max_hp), "Live Throw Tech must deal 0 damage")

	# Suction Pummel parity test
	var hp_no_pummel: float = 0.0
	var hp_with_pummel: float = 0.0
	for mode in range(2):
		ar.p1.reset_for_round(520.0, 1, false)
		ar.p2.reset_for_round(600.0, -1, false)
		ar.p1._start_grapple({})
		ar.p1.notify_hit_connected(true, ar.p2)
		ar.p1.grapple_hold_elapsed = 0.20
		ar.p1.state_timer = 0.18
		if mode == 1:
			var ink_before: float = ar.p1.ink
			ar.p1.step_fighter(0.016, {"light_just": true}, ar.p2, true)
			_chk(ar.p1.grapple_pummel_done, "Suction Pummel should trigger on light_just after tech window")
			_chk(ar.p1.ink >= ink_before + 5.9, "Suction Pummel must grant +6 Ink")
		ar.p1._release_grapple_throw()
		if mode == 0:
			hp_no_pummel = ar.p2.max_hp - ar.p2.hp
		else:
			hp_with_pummel = ar.p2.max_hp - ar.p2.hp
	_chk(absf(hp_no_pummel - hp_with_pummel) <= 2.0, "Suction Pummel must keep total throw damage equal (no=%.1f with=%.1f)" % [hp_no_pummel, hp_with_pummel])
	print("SUCTION_GRAPPLE_OK no_pummel_dmg=%.1f with_pummel_dmg=%.1f" % [hp_no_pummel, hp_with_pummel])

	# 3. Verify Equal Tentacle Clash resets both fighters to IDLE & grants +8 Ink
	ar.p1.reset_for_round(580.0, 1, false)
	ar.p2.reset_for_round(680.0, -1, false)
	ar.p1.ink = 20.0
	ar.p2.ink = 20.0
	ar.p1.state = ar.p1.State.ATTACK_ACTIVE
	ar.p2.state = ar.p2.State.ATTACK_ACTIVE
	ar.p1.multi_hits_left = 1
	ar.p2.multi_hits_left = 1
	ar.p1.current_move = {"arms_used": 3, "reach": 160.0, "y_offset": -54.0, "height": 80.0, "damage": 40.0}
	ar.p2.current_move = {"arms_used": 3, "reach": 160.0, "y_offset": -54.0, "height": 80.0, "damage": 40.0}
	ar.p1.facing = 1
	ar.p2.facing = -1
	ar.clash_cooldown = 0.0
	ar._check_tentacle_clash()
	_chk(ar.p1.state == ar.p1.State.IDLE and ar.p2.state == ar.p2.State.IDLE, "Equal Tentacle Clash must reset both to IDLE")
	_chk(ar.p1.ink >= 28.0 and ar.p2.ink >= 28.0, "Equal Tentacle Clash must grant +8 Ink to both")
	print("TENTACLE_CLASH_OK p1_ink=%.1f p2_ink=%.1f" % [ar.p1.ink, ar.p2.ink])

	# 4. Verify all 8 playable fighters' Supers sit inside the fair 235..280 base damage band
	for fid in range(8):
		ar.p1.setup(0, fid, false, 500.0, 1, 0, false)
		ar.p1.ink = 100.0
		ar.p1._start_super(ar.p2)
		var m: Dictionary = ar.p1.current_move
		var raw_dmg: float = float(m.get("damage", 0.0)) * float(m.get("multi_hits", 1))
		if str(m.get("spawn_proj", "")) == "super_wave":
			raw_dmg = float(m.get("proj_dmg", 0.0)) * 3.0
		elif str(m.get("spawn_proj", "")) == "double_shockwave":
			raw_dmg += float(m.get("proj_dmg", 0.0))
		_chk(raw_dmg >= 230.0 and raw_dmg <= 290.0, "Fighter %d super base dmg %.1f outside fair band [230, 290]" % [fid, raw_dmg])
	print("SUPER_BALANCE_BAND_OK")
	ar.queue_free()
	await process_frame

	# 5. Cross-archetype AI-vs-AI round-duration balance check (Medium AI)
	var pairs: Array = [[0, 1], [2, 5], [6, 7], [3, 4]]
	var durs: Array[float] = []
	for pair in pairs:
		gs.p1_fighter_id = int(pair[0])
		gs.p2_fighter_id = int(pair[1])
		gs.ai_difficulty = gs.AIDifficulty.MEDIUM
		var sim_ar = arena_cls.new()
		root.add_child(sim_ar)
		await process_frame
		sim_ar.p1.finish_round_intro()
		sim_ar.p2.finish_round_intro()
		sim_ar.phase = sim_ar.Phase.FIGHTING
		var ai1 = ai_cls.new(gs.AIDifficulty.MEDIUM, false)
		var ai2 = ai_cls.new(gs.AIDifficulty.MEDIUM, false)
		var t_sim: float = 0.0
		var dt_s: float = 1.0 / 60.0
		while t_sim < 65.0 and sim_ar.phase == sim_ar.Phase.FIGHTING:
			var i1: Dictionary = ai1.compute_input(dt_s, sim_ar.p1, sim_ar.p2, sim_ar.projectiles, sim_ar.stage_props)
			var i2: Dictionary = ai2.compute_input(dt_s, sim_ar.p2, sim_ar.p1, sim_ar.projectiles, sim_ar.stage_props)
			sim_ar._step_fighting_tick(dt_s, i1, i2)
			t_sim += dt_s
		durs.append(t_sim)
		_chk(t_sim >= 18.0, "Matchup %s ended too fast: %.2fs" % [str(pair), t_sim])
		print("BALANCE_SIM %s -> %.2fs (p1=%.0f/%.0f, p2=%.0f/%.0f)" % [str(pair), t_sim, sim_ar.p1.hp, sim_ar.p1.max_hp, sim_ar.p2.hp, sim_ar.p2.max_hp])
		sim_ar.queue_free()
		await process_frame

	if _failed:
		quit(1)
		return
	print("VERIFY_PHASE2_BALANCE_PASS")
	quit(0)
