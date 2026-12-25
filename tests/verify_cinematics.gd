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
	var cine_cls = load("res://scripts/BattleCinematics.gd")
	var stage_mech_cls = load("res://scripts/StageMechanics.gd")
	var fighter_cls = load("res://scripts/Fighter.gd")

	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	gs.language = "en"

	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = arena_cls.Phase.FIGHTING

	# 1. Verify all 9 fighters' hit-confirmed Super cinematics complete cleanly without soft-lock
	for fid in range(9):
		var is_boss: bool = (fid == 8)
		ar.p1.setup(0, 0 if is_boss else fid, false, 500.0, 1, 0, is_boss)
		ar.p2.setup(1, 1 if fid != 1 else 0, false, 640.0, -1, 0, false)
		ar.p1.finish_round_intro()
		ar.p2.finish_round_intro()
		ar.p2.hp = ar.p2.max_hp
		ar.p2.position = Vector2(630.0, fighter_cls.FLOOR_Y)
		ar.phase = arena_cls.Phase.FIGHTING
		ar.round_clock = 80.0
		ar._reset_stage_mechanics()
		cine_cls.reset(ar)

		ar.p1.ink = fighter_cls.INK_MAX
		ar.p1._start_super(ar.p2)
		var m: Dictionary = ar.p1.current_move
		var rem_hits: int = maxi(1, int(m.get("multi_hits", 3)))
		var dmg_val: float = float(m.get("proj_dmg", m.get("damage", 60.0)))
		var pre_hp: float = ar.p2.hp
		cine_cls.begin_super_cinematic(ar, ar.p1, ar.p2, {"damage": dmg_val, "knockback": m.get("knockback", Vector2(380, -240)), "is_super": true}, rem_hits, str(m.get("spawn_proj", "")) == "super_wave")
		_chk(ar.super_cine_active, "Fighter %d must activate super_cine_active" % fid)

		var steps: int = 0
		while ar.super_cine_active and steps < 120:
			ar._step_fighting_tick(1.0 / 60.0, {}, {})
			steps += 1
		_chk(not ar.super_cine_active, "Fighter %d super cinematic must finish within 2s (no soft-lock)" % fid)
		_chk(is_equal_approx(ar.round_clock, 80.0), "Fighter %d super cinematic must pause round_clock" % fid)
		var dealt: float = pre_hp - ar.p2.hp
		_chk(dealt >= 110.0 and dealt <= 330.0, "Fighter %d super cinematic dealt out-of-band dmg %.1f" % [fid, dealt])
	print("CINE_ALL_9_SUPERS_OK")

	# 2. Verify blocked Super does NOT trigger super_cine_active
	ar.p1.setup(0, 0, false, 520.0, 1, 0, false)
	ar.p2.setup(1, 1, false, 600.0, -1, 0, false)
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.phase = arena_cls.Phase.FIGHTING
	cine_cls.reset(ar)
	ar.p2.state = fighter_cls.State.IDLE
	ar.p2.block_held = true
	ar.p2.guard_hp = 100.0
	ar.p1.state = fighter_cls.State.ATTACK_ACTIVE
	ar.p1.multi_hits_left = 3
	ar.p1.current_move = {"tag": "super_vortex", "damage": 88.0, "reach": 180.0, "y_offset": -60.0, "height": 140.0, "is_super": true, "heavy": true, "hitstun": 0.4, "blockstun": 0.2, "knockback": Vector2(360, -200)}
	ar._on_attack_hit_attempt(ar.p1, ar.p1.current_move, ar.p1.get_active_hitbox_world())
	_chk(not ar.super_cine_active, "Blocked Super must NOT trigger super_cine_active")
	print("CINE_BLOCKED_SUPER_GUARD_OK")

	# 3. Verify behind-fighter kinetic calls populate cine_state cleanly
	cine_cls.trigger_kinetic_call(ar, gs.t("cine_counter"), Color("#fde047"), 640.0)
	_chk(float(ar.cine_state.get("kinetic_timer", 0.0)) > 0.5, "Kinetic call must set kinetic_timer")
	_chk(str(ar.cine_state.get("kinetic_text", "")) == "COUNTER!", "Kinetic call text mismatch")
	cine_cls.step_visuals(ar, 0.10)
	_chk(ar.cinematic_bg_layer != null and ar.cinematic_bg_layer.visible, "cinematic_bg_layer must be visible during kinetic call")
	print("CINE_KINETIC_CALL_OK")

	# 4. Verify persistent battle_scars survive _start_round(false), cap at 14, and clear on stage.setup()
	ar.stage.setup(gs.StageId.CORAL_REEF)
	for i in range(18):
		ar.stage.add_battle_scar(300.0 + float(i) * 30.0, "crater" if i % 2 == 0 else "scorch", Color("#fb923c"), 1.0)
	_chk(ar.stage.battle_scars.size() == 14, "battle_scars must be capped at 14 (got %d)" % ar.stage.battle_scars.size())
	ar._start_round(false)
	_chk(ar.stage.battle_scars.size() == 14, "battle_scars must persist across rounds in the same stage")
	ar.stage.setup(gs.StageId.SUNKEN_TEMPLE)
	_chk(ar.stage.battle_scars.size() == 0, "battle_scars must clear on stage swap/setup")
	print("CINE_BATTLE_SCARS_OK")

	# 5. Verify camera stays level (rotation == 0.0), once-per-match plunge into SUNKEN_GALLEON, and KRAKEN_THRONE no-breach
	ar.p1.velocity.x = 600.0
	ar._update_camera(0.1)
	_chk(ar.cam.ignore_rotation and is_equal_approx(ar.cam.rotation, 0.0), "Camera must stay strictly level with ignore_rotation=true")
	ar.is_boss_fight = false
	ar.wall_break_used_match = false
	ar.active_stage_id = gs.StageId.CORAL_REEF
	ar.stage.setup(gs.StageId.CORAL_REEF)
	ar._reset_stage_mechanics()
	ar.phase = arena_cls.Phase.FIGHTING
	ar.p2.position = Vector2(fighter_cls.RIGHT_WALL - 4.0, fighter_cls.FLOOR_Y)
	stage_mech_cls.apply_wall_impact(ar, ar.p2, ar.p1, 1)
	_chk(ar.wall_integrity[1] == 1 and ar.phase == arena_cls.Phase.FIGHTING, "1st wall impact must crack wall to integrity=1")
	ar.wall_hit_cd[1] = 0.0
	stage_mech_cls.apply_wall_impact(ar, ar.p2, ar.p1, 1)
	_chk(ar.phase == arena_cls.Phase.STAGE_TRANSITION, "2nd wall impact must trigger STAGE_TRANSITION")
	_chk(ar.wall_break_used_match, "Wall Break must mark wall_break_used_match=true")
	_chk(ar.trans_target_stage == gs.StageId.SUNKEN_GALLEON, "Wall Break must target SUNKEN_GALLEON")
	var t_steps: int = 0
	while ar.phase == arena_cls.Phase.STAGE_TRANSITION and t_steps < 200:
		ar._step_stage_transition(1.0 / 60.0)
		t_steps += 1
	_chk(ar.phase == arena_cls.Phase.FIGHTING, "Wall Break must return cleanly to FIGHTING")
	_chk(ar.active_stage_id == gs.StageId.SUNKEN_GALLEON, "Wall Break from Coral Reef must plunge into SUNKEN_GALLEON")
	_chk(is_equal_approx(ar.hud.hud_root.modulate.a, 1.0), "HUD must restore cleanly after breach cutscene")
	# Subsequent round keeps SUNKEN_GALLEON; reinforced walls cannot crack or transition again
	ar._start_round(false)
	_chk(ar.active_stage_id == gs.StageId.SUNKEN_GALLEON, "Subsequent round must stay in SUNKEN_GALLEON")
	ar.phase = arena_cls.Phase.FIGHTING
	ar.wall_hit_cd[0] = 0.0
	stage_mech_cls.apply_wall_impact(ar, ar.p2, ar.p1, 0)
	_chk(ar.wall_integrity[0] == 2 and ar.phase == arena_cls.Phase.FIGHTING, "SUNKEN_GALLEON walls must remain unbreakable")
	# Boss arena KRAKEN_THRONE must never crack or transition
	ar.wall_break_used_match = false
	ar.active_stage_id = gs.StageId.KRAKEN_THRONE
	ar.stage.setup(gs.StageId.KRAKEN_THRONE)
	ar._reset_stage_mechanics()
	ar.wall_hit_cd[1] = 0.0
	stage_mech_cls.apply_wall_impact(ar, ar.p2, ar.p1, 1)
	_chk(ar.wall_integrity[1] == 2 and ar.phase == arena_cls.Phase.FIGHTING, "KRAKEN_THRONE must forbid wall cracking & breach")
	ar.active_stage_id = gs.StageId.CORAL_REEF
	ar.stage.setup(gs.StageId.CORAL_REEF)
	print("CINE_WALL_BREAK_AND_LEVEL_CAM_OK")

	# 6. Verify 3-Act Pre-Fight Cinematic Entrances for all 9 fighters + skip recovery + rival banter
	var intros_cls = load("res://scripts/BattleIntros.gd")
	for fid in range(9):
		var is_boss_i: bool = (fid == 8)
		ar.p1.setup(0, 0 if is_boss_i else fid, false, 360.0, 1, 0, is_boss_i)
		ar.p2.setup(1, 1 if fid != 1 else 0, false, 920.0, -1, 0, is_boss_i)
		intros_cls.begin_match_intro(ar)
		_chk(ar.intro_cine_active, "Fighter %d must activate intro_cine_active" % fid)
		var i_steps: int = 0
		var saw_act1: bool = false
		var saw_act2: bool = false
		while ar.intro_cine_active and i_steps < 260:
			intros_cls.step(ar, 1.0 / 60.0)
			ar._update_camera(1.0 / 60.0)
			_chk(is_equal_approx(ar.cam.rotation, 0.0), "Camera must stay strictly 0 deg during intro")
			if int(ar.intro_state.get("act", 0)) == 1:
				saw_act1 = true
			elif int(ar.intro_state.get("act", 0)) == 2:
				saw_act2 = true
			i_steps += 1
		_chk(not ar.intro_cine_active and ar.phase == arena_cls.Phase.FIGHTING, "Fighter %d intro must finish cleanly into FIGHTING" % fid)
		_chk(saw_act1 and saw_act2, "Fighter %d intro must traverse Act 1 and Act 2" % fid)
		_chk(ar.p1.visible and ar.p2.visible, "Both fighters must be visible after intro")

	# Verify early skip recovery & clean HUD restoration
	ar.p1.setup(0, 0, false, 360.0, 1, 0, false)
	ar.p2.setup(1, 5, false, 920.0, -1, 0, false)
	gs.language = "en"
	intros_cls.begin_match_intro(ar)
	for _s in range(20):
		intros_cls.step(ar, 1.0 / 60.0)
	_chk(intros_cls.can_skip(ar), "Intro must allow skip after grace window")
	intros_cls.finish_intro(ar, true)
	_chk(not ar.intro_cine_active and ar.phase == arena_cls.Phase.FIGHTING, "Skip must immediately enter FIGHTING")
	_chk(ar.p1.visible and ar.p2.visible and is_equal_approx(ar.p1._intro_alpha, 1.0) and is_equal_approx(ar.p2._intro_alpha, 1.0), "Skip must restore both fighters cleanly")
	_chk(is_equal_approx(ar.p1.position.x, 360.0) and is_equal_approx(ar.p2.position.x, 920.0), "Skip must place fighters at start positions")
	_chk(is_equal_approx(ar.hud.hud_root.modulate.a, 1.0), "Skip must restore HUD alpha to 1.0")
	_chk(str(ar.intro_state.get("p1_line", "")).length() > 4 and str(ar.intro_state.get("p2_line", "")).length() > 4, "Rival banter lines must be non-empty")
	print("CINE_PREFIGHT_INTROS_ALL_9_OK")

	ar.queue_free()
	await process_frame
	if _failed:
		quit(1)
	else:
		print("VERIFY_CINEMATICS_PASS")
		quit(0)
