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
	var gs = root.get_node_or_null("GameState")
	_chk(gs != null, "GameState autoload must exist")
	if _failed:
		quit(1)
		return

	var arena_cls = load("res://scripts/BattleArena.gd")
	var fighter_cls = load("res://scripts/Fighter.gd")
	var proj_cls = load("res://scripts/Projectile.gd")
	var arm_cls = load("res://scripts/ArmSystem.gd")
	var roster_cls = load("res://scripts/FighterRoster.gd")

	# 1. GameState MatchLength & RoundsToWin + Persistence
	gs.match_length = gs.MatchLength.QUICK
	_chk(is_equal_approx(gs.get_match_hp_mult(), 0.80), "QUICK match_hp_mult == 0.80")
	gs.match_length = gs.MatchLength.LONG
	_chk(is_equal_approx(gs.get_match_hp_mult(), 1.25), "LONG match_hp_mult == 1.25")
	gs.match_length = gs.MatchLength.STANDARD
	_chk(is_equal_approx(gs.get_match_hp_mult(), 1.00), "STANDARD match_hp_mult == 1.00")

	gs.game_mode = gs.GameMode.VS_AI
	gs.rounds_to_win = 3
	_chk(gs.get_effective_rounds_to_win() == 3, "VS mode respects rounds_to_win=3")
	gs.game_mode = gs.GameMode.ARCADE
	_chk(gs.get_effective_rounds_to_win() == 2, "Arcade keeps 2 rounds_to_win")
	gs.rounds_to_win = 2
	gs.match_length = gs.MatchLength.LONG
	gs.save_progress()
	gs.match_length = gs.MatchLength.QUICK
	gs.load_save()
	_chk(gs.match_length == gs.MatchLength.LONG, "save/load persists match_length")
	gs.match_length = gs.MatchLength.STANDARD
	gs.rounds_to_win = 2
	gs.save_progress()

	# 2. Base HP +25% Check
	var titan_data: Dictionary = roster_cls.get_by_id(0)
	var spark_data: Dictionary = roster_cls.get_by_id(1)
	var boss_data: Dictionary = roster_cls.get_boss_kraken()
	_chk(int(titan_data["max_hp"]) == 1400, "Titan base HP calibrated to 1400")
	_chk(int(spark_data["max_hp"]) == 1140, "Spark base HP calibrated to 1140")
	_chk(int(boss_data["max_hp"]) == 1780, "Boss Abyssos base HP calibrated to 1780")

	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	var arena = arena_cls.new()
	root.add_child(arena)
	await process_frame
	await process_frame

	# 3. Guts Damage Reduction & Combo Scaling Floor & Momentum Bonus
	arena.phase = arena_cls.Phase.FIGHTING
	arena.p1.setup(0, 0, false, 400.0, 1, 0, false)
	arena.p2.setup(1, 1, false, 520.0, -1, 0, false)
	arena.p2.invuln_timer = 0.0
	arena.p2.parry_window = 0.0
	# Full HP hit (100 base)
	var r_full: Dictionary = arena.p2.receive_hit(100.0, 1.0, Vector2(50, 0), 0.2, 0.1, false, false, false, false, false, false, arena.p1)
	_chk(int(r_full["damage"]) == 100, "Full HP hit deals 100 (got %d)" % int(r_full["damage"]))
	# Under 40% HP -> 0.85x Guts (neutral state)
	arena.p2.state = fighter_cls.State.IDLE
	arena.p2.hp = arena.p2.max_hp * 0.35
	var r_guts40: Dictionary = arena.p2.receive_hit(100.0, 1.0, Vector2(50, 0), 0.2, 0.1, false, false, false, false, false, false, arena.p1)
	_chk(int(r_guts40["damage"]) == 85, "Sub-40%% Guts should deal 85 (got %d)" % int(r_guts40["damage"]))
	# Under 20% HP -> 0.75x Guts (neutral state)
	arena.p2.state = fighter_cls.State.IDLE
	arena.p2.hp = arena.p2.max_hp * 0.15
	var r_guts20: Dictionary = arena.p2.receive_hit(100.0, 1.0, Vector2(50, 0), 0.2, 0.1, false, false, false, false, false, false, arena.p1)
	_chk(int(r_guts20["damage"]) == 75, "Sub-20%% Guts should deal 75 (got %d)" % int(r_guts20["damage"]))
	# High combo hitstun scaling floor == 0.25x
	arena.p2.hp = arena.p2.max_hp
	arena.p2.state = fighter_cls.State.HITSTUN
	arena.p1.combo_hits = 12
	var r_combo_floor: Dictionary = arena.p2.receive_hit(100.0, 1.0, Vector2(50, 0), 0.2, 0.1, false, false, false, false, false, false, arena.p1)
	_chk(int(r_combo_floor["damage"]) == 25, "High combo scaling floor must be 25%% (got %d)" % int(r_combo_floor["damage"]))

	# 4. Suction Wall-Cling + Wall-Leap + Single-Use per Jump + Reset on Ground
	arena.p1.reset_for_round(92.0, -1, true)
	arena.p1.position = Vector2(fighter_cls.LEFT_WALL + 4.0, fighter_cls.FLOOR_Y - 120.0)
	arena.p1.grounded = false
	arena.p1.state = fighter_cls.State.AIRBORNE
	arena.p1.step_fighter(0.016, {"move_x": -1.0}, arena.p2, true)
	_chk(arena.p1.state == fighter_cls.State.WALL_CLING, "Airborne holding toward LEFT_WALL enters WALL_CLING")
	_chk(arena.p1.arm_system.count_wall == 4, "WALL_CLING must allocate 4 arms to WALL_CLING role (got %d)" % arena.p1.arm_system.count_wall)
	arena.p1.step_fighter(0.016, {"up_just": true}, arena.p2, true)
	_chk(arena.p1.state == fighter_cls.State.AIRBORNE and arena.p1.velocity.x > 400.0 and arena.p1.velocity.y < -350.0, "Jump from WALL_CLING launches Wall-Leap Ambush")
	# Must NOT re-cling in same jump
	arena.p1.position = Vector2(fighter_cls.LEFT_WALL + 4.0, fighter_cls.FLOOR_Y - 120.0)
	arena.p1.step_fighter(0.016, {"move_x": -1.0}, arena.p2, true)
	_chk(arena.p1.state != fighter_cls.State.WALL_CLING, "Cannot re-cling in the same airborne sequence")
	# Landing resets wall_cling_used
	arena.p1.position = Vector2(200.0, fighter_cls.FLOOR_Y)
	arena.p1.velocity = Vector2.ZERO
	arena.p1.step_fighter(0.016, {}, arena.p2, true)
	_chk(arena.p1.grounded and not arena.p1.wall_cling_used, "Landing resets wall_cling_used")

	# 5. Tentacle Entangle on Perfect Parry & Reach Penalty
	arena.p1.reset_for_round(400.0, 1, true)
	arena.p2.reset_for_round(500.0, -1, true)
	arena.p1.state = fighter_cls.State.ATTACK_ACTIVE
	arena.p1.current_move = {"tag": "heavy", "reach": 150.0, "y_offset": -50.0, "height": 80.0, "damage": 90.0, "heavy": true, "hitstun": 0.3, "blockstun": 0.15, "knockback": Vector2(180, 0)}
	var base_reach_w: float = arena.p1.get_active_hitbox_world().size.x
	arena.p2.state = fighter_cls.State.IDLE
	arena.p2.block_held = true
	arena.p2.parry_window = 0.2
	arena._on_attack_hit_attempt(arena.p1, arena.p1.current_move, arena.p1.get_active_hitbox_world())
	_chk(arena.p1.entangled_arms == 2 and arena.p1.entangle_timer >= 2.8, "Perfect Parry must entangle attacker's 2 arms")
	arena.p1.step_fighter(0.016, {}, arena.p2, false)
	_chk(arena.p1.arm_system.count_entangled == 2, "ArmSystem must reflect 2 entangled arms (got %d)" % arena.p1.arm_system.count_entangled)
	arena.p1.state = fighter_cls.State.ATTACK_ACTIVE
	arena.p1.current_move = {"tag": "heavy", "reach": 150.0, "y_offset": -50.0, "height": 80.0, "damage": 90.0}
	var ent_reach_w: float = arena.p1.get_active_hitbox_world().size.x
	_chk(ent_reach_w < base_reach_w * 0.90, "Entangled 2 arms must shrink attack reach by ~12%")

	# 6. Active Ink Veil (Up + Special)
	arena.p1.setup(0, 2, false, 640.0, 1, 0, false) # Mirage
	arena.p1.ink = 50.0
	arena.ink_veils.clear()
	arena.p1.step_fighter(0.016, {"special_just": true, "up_held": true}, arena.p2, true)
	_chk(absf(arena.p1.ink - 25.0) < 0.1, "Up+Special Ink Veil deducts 25 Ink (got %s)" % str(arena.p1.ink))
	_chk(arena.ink_veils.size() == 1, "BattleArena must register spawned Ink Veil")
	arena._step_stage_mechanics(0.05)
	arena.p1.step_fighter(0.05, {}, arena.p2, true)
	_chk(arena.p1.in_ink_veil, "Caster standing in Ink Veil has in_ink_veil=true")
	_chk(arena.p1.camo_alpha < 0.70 and arena.p1.trait_value > 0.0, "Ink Veil cloaks Mirage and charges Ambush trait")

	# 7. Interactive Stage Elements (Coral Reef, Sunken Temple, Abyssal Trench, Kraken Throne)
	# Coral Reef Vent
	arena.active_stage_id = gs.StageId.CORAL_REEF
	arena._reset_stage_mechanics()
	arena.stage_props["items"][0]["state"] = "active"
	arena.stage_props["items"][0]["timer"] = 0.8
	arena.p1.reset_for_round(float(arena.stage_props["items"][0]["x"]), 1, true)
	arena._step_stage_mechanics(0.016)
	_chk(arena.p1.velocity.y < -500.0 and not arena.p1.grounded, "Coral Reef active bubble vent launches fighter upward")

	# Sunken Temple Pillar Shatter
	arena.active_stage_id = gs.StageId.SUNKEN_TEMPLE
	arena._reset_stage_mechanics()
	var px0: float = float(arena.stage_props["items"][0]["x"])
	arena.p2.reset_for_round(px0 + 40.0, -1, true)
	var pre_p2_hp: float = arena.p2.hp
	var hit_box := Rect2(px0 - 20.0, fighter_cls.FLOOR_Y - 120.0, 40.0, 60.0)
	arena._check_stage_props_hit_by_rect(hit_box, arena.p1, arena.p2, true)
	_chk(int(arena.stage_props["items"][0]["hp"]) == 1, "1st heavy hit cracks Temple Pillar to HP 1")
	arena.stage_props["items"][0]["hit_cd"] = 0.0
	arena._check_stage_props_hit_by_rect(hit_box, arena.p1, arena.p2, true)
	_chk(int(arena.stage_props["items"][0]["hp"]) == 0 and arena.p2.hp < pre_p2_hp, "2nd hit shatters Temple Pillar and damages nearby foe")

	# Abyssal Trench Current
	arena.active_stage_id = gs.StageId.ABYSSAL_TRENCH
	arena._reset_stage_mechanics()
	arena.stage_props["state"] = "active"
	arena.stage_props["timer"] = 2.0
	arena.stage_props["dir"] = 1
	arena.p1.reset_for_round(500.0, 1, true)
	var p_curr = proj_cls.new()
	p_curr.setup(0, "bubble", Vector2(520.0, 480.0), Vector2(400.0, 0.0), 40.0, 20.0, Color.CYAN, Color.BLUE, 1, 2.0, false)
	arena._on_spawn_projectile(p_curr)
	arena._step_stage_mechanics(0.20)
	_chk(arena.p1.position.x > 500.0 and p_curr.velocity.x > 400.0, "Abyssal Trench current pushes fighter & projectile")

	# Kraken's Throne Ink Crystal
	arena.active_stage_id = gs.StageId.KRAKEN_THRONE
	arena._reset_stage_mechanics()
	var cx0: float = float(arena.stage_props["items"][0]["x"])
	arena.p2.reset_for_round(cx0 + 50.0, -1, true)
	var cry_pre_hp: float = arena.p2.hp
	var cry_box := Rect2(cx0 - 20.0, fighter_cls.FLOOR_Y - 110.0, 40.0, 60.0)
	arena._check_stage_props_hit_by_rect(cry_box, arena.p1, arena.p2, true)
	_chk(not bool(arena.stage_props["items"][0]["ready"]) and float(arena.stage_props["items"][0]["recharge"]) > 0.0, "Kraken Throne Crystal detonates and starts recharge")
	_chk(arena.p2.hp < cry_pre_hp and arena.p2.ink_slow_timer > 0.0, "Crystal detonation damages & ink-slows nearby foe")

	# 8. Painted Stage Wall & Prop Textures + 3-Beat Wall-Break Transition & Momentum Buff
	var prop_paths: Array[String] = [
		"res://assets/props/wall_coral_reef.png",
		"res://assets/props/wall_sunken_temple.png",
		"res://assets/props/wall_abyssal_trench.png",
		"res://assets/props/wall_kraken_throne.png",
		"res://assets/props/prop_coral_vent.png",
		"res://assets/props/prop_temple_pillar.png",
		"res://assets/props/prop_temple_stump.png",
		"res://assets/props/prop_throne_crystal.png",
	]
	for pp in prop_paths:
		var p_tex: Texture2D = gs.load_texture(pp)
		_chk(p_tex != null and p_tex.get_width() > 0 and p_tex.get_height() > 0, "Painted asset loads cleanly: %s" % pp)

	arena.active_stage_id = gs.StageId.CORAL_REEF
	arena.is_boss_fight = false
	arena._reset_stage_mechanics()
	arena.stage_transition_used_round = false
	arena.phase = arena_cls.Phase.FIGHTING
	arena.p1.reset_for_round(140.0, -1, true)
	arena.p1.ink = 20.0
	arena.p2.reset_for_round(fighter_cls.LEFT_WALL + 4.0, 1, true)
	arena._apply_wall_impact(arena.p2, arena.p1, 0)
	_chk(arena.wall_integrity[0] == 1 and arena.active_stage_id == gs.StageId.CORAL_REEF, "1st wall impact cracks wall cleanly")
	arena.wall_hit_cd[0] = 0.0
	arena._apply_wall_impact(arena.p2, arena.p1, 0)
	_chk(arena.phase == arena_cls.Phase.STAGE_TRANSITION, "2nd wall impact enters 3-beat Phase.STAGE_TRANSITION")
	for _tf in range(120):
		if arena.phase != arena_cls.Phase.STAGE_TRANSITION:
			break
		arena._process(1.0 / 60.0)
	_chk(arena.phase == arena_cls.Phase.FIGHTING, "3-beat Wall-Break transition completes back to Phase.FIGHTING")
	_chk(arena.active_stage_id == gs.StageId.SUNKEN_TEMPLE, "Wall-Break transitions CORAL_REEF -> SUNKEN_TEMPLE")
	_chk(arena.p1.momentum_timer >= 6.0 and arena.p1.ink >= 50.0, "Wall-Break grants Momentum buff and +30 Ink")
	_chk(arena.wall_integrity[0] == 2 and arena.wall_integrity[1] == 2, "Stage transition resets wall_integrity to [2, 2]")
	_chk(arena.p1.position.x > 400.0 and arena.p1.position.x < 900.0, "Fighters recenter after Wall-Break")

	# Boss fight Wall-Break keeps KRAKEN_THRONE
	arena.active_stage_id = gs.StageId.KRAKEN_THRONE
	arena.is_boss_fight = true
	arena._reset_stage_mechanics()
	arena.stage_transition_used_round = false
	arena.wall_integrity[1] = 1
	arena.wall_hit_cd[1] = 0.0
	arena.p2.reset_for_round(fighter_cls.RIGHT_WALL - 4.0, -1, true)
	arena._apply_wall_impact(arena.p2, arena.p1, 1)
	_chk(arena.phase == arena_cls.Phase.STAGE_TRANSITION, "Boss Wall-Break enters Phase.STAGE_TRANSITION")
	for _bf in range(120):
		if arena.phase != arena_cls.Phase.STAGE_TRANSITION:
			break
		arena._process(1.0 / 60.0)
	_chk(arena.phase == arena_cls.Phase.FIGHTING and arena.active_stage_id == gs.StageId.KRAKEN_THRONE, "Boss fight completes transition and stays on KRAKEN_THRONE")

	# 9. Simulated AI-vs-AI Pacing Benchmark (Medium vs Medium, Standard pace)
	arena.queue_free()
	await process_frame
	gs.game_mode = gs.GameMode.VS_AI
	gs.match_length = gs.MatchLength.STANDARD
	gs.ai_difficulty = gs.AIDifficulty.MEDIUM
	gs.p1_fighter_id = 0 # Titan
	gs.p2_fighter_id = 6 # Blaze
	var sim_arena = arena_cls.new()
	root.add_child(sim_arena)
	await process_frame
	await process_frame
	var ai1 = load("res://scripts/AIController.gd").new(gs.AIDifficulty.MEDIUM, false)
	sim_arena.phase = arena_cls.Phase.FIGHTING
	var sim_time: float = 0.0
	var round_durations: Array[float] = []
	var prev_wins_sum: int = 0
	for _step in range(7200): # up to 120s simulated
		var dt_s: float = 1.0 / 60.0
		if sim_arena.phase == arena_cls.Phase.FIGHTING:
			sim_time += dt_s
			if sim_arena.super_cine_active:
				sim_arena._step_fighting_tick(dt_s, {}, {})
				continue
			var i1: Dictionary = ai1.compute_input(dt_s, sim_arena.p1, sim_arena.p2, sim_arena.projectiles, sim_arena.stage_props)
			i1["proj_threat"] = sim_arena._has_incoming_projectile(sim_arena.p1)
			var i2: Dictionary = sim_arena.ai_ctrl.compute_input(dt_s, sim_arena.p2, sim_arena.p1, sim_arena.projectiles, sim_arena.stage_props)
			i2["proj_threat"] = sim_arena._has_incoming_projectile(sim_arena.p2)
			sim_arena._step_stage_mechanics(dt_s)
			sim_arena.p1.step_fighter(dt_s, i1, sim_arena.p2, true)
			sim_arena.p2.step_fighter(dt_s, i2, sim_arena.p1, true)
			sim_arena._check_tentacle_clash()
			sim_arena.p1.emit_active_hit_if_ready(dt_s)
			sim_arena.p2.emit_active_hit_if_ready(dt_s)
			sim_arena._resolve_pushboxes()
			sim_arena._step_projectiles(dt_s)
			sim_arena._check_round_end()
		elif sim_arena.phase == arena_cls.Phase.STAGE_TRANSITION:
			sim_arena._step_stage_transition(dt_s)
		if sim_arena.phase == arena_cls.Phase.ROUND_OVER:
			round_durations.append(sim_time)
			prev_wins_sum = sim_arena.p1_wins + sim_arena.p2_wins
			break
	print("SIM_ROUND_DURATIONS=" + str(round_durations) + " p1_hp=" + str(int(sim_arena.p1.hp)) + " p2_hp=" + str(int(sim_arena.p2.hp)))
	_chk(round_durations.size() >= 1, "Simulated AI-vs-AI round must finish within 120s")
	if not round_durations.is_empty():
		_chk(round_durations[0] >= 14.0, "Simulated AI-vs-AI round duration must be >= 14s (got %.2fs)" % round_durations[0])

	sim_arena.queue_free()
	if _failed:
		quit(1)
	else:
		print("ALL GAMEPLAY UPGRADE CHECKS PASSED!")
		quit(0)
