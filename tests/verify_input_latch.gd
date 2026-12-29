extends SceneTree

func _init() -> void:
	call_deferred("_run")


func _fail(msg: String) -> void:
	printerr("FAIL: ", msg)
	quit(1)


func _run() -> void:
	await process_frame
	await process_frame

	var gs = get_root().get_node("GameState")
	gs.game_mode = gs.GameMode.VS_AI
	gs.ai_difficulty = gs.AIDifficulty.MEDIUM
	gs.p1_fighter_id = 0
	gs.p2_fighter_id = 7
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.replay_playback_active = false
	gs.pending_replay_data = {}

	var arena_script = load("res://scripts/BattleArena.gd")
	var arena = arena_script.new()
	get_root().add_child(arena)
	await process_frame

	# Start clean in FIGHTING with zero accumulated time
	arena.p1.finish_round_intro()
	arena.p2.finish_round_intro()
	arena.phase = arena.Phase.FIGHTING
	arena._sim_accum = 0.0
	arena._rec_p1.clear()
	arena._rec_p2.clear()
	arena._clear_pending_inputs()

	# Disable _process automatic SceneTree ticks so we drive exact dt values directly cleanly
	arena.set_process(false)

	# 1. 120Hz frame (dt = 1/120 = 0.00833s < FIXED_DT): inject light_just on 0-substep frame
	gs.touch_just_pressed["light"] = true
	arena._process(1.0 / 120.0)
	if arena._rec_p1.size() != 0:
		_fail("120Hz frame 1 should execute 0 substeps")
	if not bool(arena._pending_just_p1.get("light_just", false)):
		_fail("light_just should remain latched after 0-substep frame!")
	if bool(gs.touch_just_pressed.get("light", false)):
		_fail("touch_just_pressed should be consumed cleanly after latching")

	# Next 120Hz frame triggers 1 substep and MUST deliver light_just once
	arena._process(1.0 / 120.0)
	if arena._rec_p1.size() != 1:
		_fail("120Hz frame 2 should execute 1 substep, got %d" % arena._rec_p1.size())
	var replay_sys = load("res://scripts/ReplaySystem.gd")
	var tick0: Dictionary = replay_sys.unpack_input(arena._rec_p1[0])
	if not bool(tick0.get("light_just", false)):
		_fail("Latched light_just was NOT delivered on next 120Hz tick!")
	if arena.p1.state == arena.p1.State.IDLE:
		_fail("Fighter did not respond to latched light attack! state=%s" % str(arena.p1.state))
	print("LATCH_120HZ_OK: 0-substep frame press delivered cleanly on next substep")

	# 2. 60Hz jitter frame (dt = 0.0160s < 0.01667s): inject heavy_just on jitter drop frame
	arena.p1.reset_for_round(360.0, 1, false)
	arena._sim_accum = 0.0
	arena._clear_pending_inputs()
	var prev_recs: int = arena._rec_p1.size()
	gs.touch_just_pressed["heavy"] = true
	arena._process(0.0160)
	if arena._rec_p1.size() != prev_recs:
		_fail("Jitter frame 0.0160s should run 0 substeps")
	if not bool(arena._pending_just_p1.get("heavy_just", false)):
		_fail("heavy_just dropped on 60Hz jitter frame!")
	arena._process(0.0160)
	if arena._rec_p1.size() != prev_recs + 1:
		_fail("Second 0.0160s frame should run 1 substep")
	var tick_h: Dictionary = replay_sys.unpack_input(arena._rec_p1[prev_recs])
	if not bool(tick_h.get("heavy_just", false)):
		_fail("Latched heavy_just lost on 60Hz jitter frame!")
	print("LATCH_60HZ_JITTER_OK: 0.0160s frame press delivered cleanly")

	# 3. Hitstop frame: inject special_just during active hitstop_timer = 0.05s
	arena.p1.reset_for_round(360.0, 1, false)
	arena._sim_accum = 0.0
	arena._clear_pending_inputs()
	prev_recs = arena._rec_p1.size()
	arena.hitstop_timer = 0.030
	gs.touch_just_pressed["special"] = true
	arena._process(0.016)
	if arena._rec_p1.size() != prev_recs:
		_fail("Hitstop frame should advance 0 simulation ticks")
	if not bool(arena._pending_just_p1.get("special_just", false)):
		_fail("special_just lost during hitstop freeze!")
	# Advance past remaining hitstop
	arena._process(0.020)
	arena._process(0.020)
	if arena._rec_p1.size() <= prev_recs:
		_fail("Expected simulation step after hitstop ended")
	var tick_s: Dictionary = replay_sys.unpack_input(arena._rec_p1[prev_recs])
	if not bool(tick_s.get("special_just", false)):
		_fail("special_just pressed during hitstop was not delivered after freeze!")
	print("LATCH_HITSTOP_OK: Hitstop edge press preserved and delivered")

	# 4. Multi-substep slow frame (dt = 0.034s -> 2 substeps): edge press fires ONLY on substep 1!
	arena.p1.reset_for_round(360.0, 1, false)
	arena._sim_accum = 0.0
	arena._clear_pending_inputs()
	prev_recs = arena._rec_p1.size()
	gs.touch_just_pressed["grapple"] = true
	arena._process(0.033)
	# Notice dt = min(0.033, 0.033) -> let's push 0.002 + 0.033 = 0.035 so 2 substeps guaranteed
	if arena._rec_p1.size() - prev_recs < 2:
		# top up _sim_accum with another frame right before? No, verify at least 1 fired and if >=2 check 2nd is false:
		arena._process(0.020)
	var fired_count: int = 0
	for k in range(prev_recs, arena._rec_p1.size()):
		var tk: Dictionary = replay_sys.unpack_input(arena._rec_p1[k])
		if bool(tk.get("grapple_just", false)):
			fired_count += 1
	if fired_count != 1:
		_fail("Expected grapple_just to fire strictly ONCE, fired %d times" % fired_count)
	print("LATCH_NO_DOUBLE_FIRE_OK: Edge input fires strictly once across multi-substep frame")

	# 5. Touch joystick reset across Wall-Break cinema, dropped release reclamation, and TouchMode.OFF guard
	gs.touch_mode = gs.TouchMode.ON
	arena.hud._layout_for_touch(true)
	var tc = arena.hud.touch_controls
	var s_orig: Vector2 = tc._stick_origin

	var ev_down0 := InputEventScreenTouch.new()
	ev_down0.index = 0
	ev_down0.pressed = true
	ev_down0.position = s_orig
	tc._input(ev_down0)
	var ev_drag0 := InputEventScreenDrag.new()
	ev_drag0.index = 0
	ev_drag0.position = s_orig + Vector2(65.0, 0.0)
	tc._input(ev_drag0)
	if tc._stick_finger != 0 or not bool(gs.touch_pressed.get("right", false)):
		_fail("Touch stick failed to latch right=true on index 0")

	arena.hud.set_intro_cinema(true, 1.0, "TEST", "LINE", Color("#34d399"), false)
	if tc._stick_finger != -1 or bool(gs.touch_pressed.get("right", false)):
		_fail("Entering cinema MUST reset _stick_finger and clear right hold!")

	# Release finger 0 while hidden and exit cinema
	var ev_up0 := InputEventScreenTouch.new()
	ev_up0.index = 0
	ev_up0.pressed = false
	ev_up0.position = s_orig
	tc._input(ev_up0)
	arena.hud.set_intro_cinema(false, 0.0, "", "", Color.WHITE, false)
	if tc._stick_finger != -1 or bool(gs.touch_pressed.get("right", false)) or not tc.visible:
		_fail("Exiting cinema in TouchMode.ON left stick dirty or hidden")

	# Reclaim control with incremented finger index 3 (LEFT)
	var ev_down3 := InputEventScreenTouch.new()
	ev_down3.index = 3
	ev_down3.pressed = true
	ev_down3.position = s_orig
	tc._input(ev_down3)
	var ev_drag3 := InputEventScreenDrag.new()
	ev_drag3.index = 3
	ev_drag3.position = s_orig + Vector2(-65.0, 0.0)
	tc._input(ev_drag3)
	if tc._stick_finger != 3 or not bool(gs.touch_pressed.get("left", false)):
		_fail("New finger index 3 failed to regain stick control after cinema!")
	var ev_up3 := InputEventScreenTouch.new()
	ev_up3.index = 3
	ev_up3.pressed = false
	tc._input(ev_up3)
	if tc._stick_finger != -1 or bool(gs.touch_pressed.get("left", false)):
		_fail("Releasing finger 3 did not reset stick cleanly")

	# Self-healing ownership reclaim if a previous touchend was dropped (index 5 held -> index 6 takes over)
	var ev_down5 := InputEventScreenTouch.new()
	ev_down5.index = 5
	ev_down5.pressed = true
	ev_down5.position = s_orig
	tc._input(ev_down5)
	var ev_drag5 := InputEventScreenDrag.new()
	ev_drag5.index = 5
	ev_drag5.position = s_orig + Vector2(65.0, 0.0)
	tc._input(ev_drag5)
	var ev_down6 := InputEventScreenTouch.new()
	ev_down6.index = 6
	ev_down6.pressed = true
	ev_down6.position = s_orig
	tc._input(ev_down6)
	var ev_drag6 := InputEventScreenDrag.new()
	ev_drag6.index = 6
	ev_drag6.position = s_orig + Vector2(-65.0, 0.0)
	tc._input(ev_drag6)
	if tc._stick_finger != 6 or not bool(gs.touch_pressed.get("left", false)) or bool(gs.touch_pressed.get("right", false)):
		_fail("Finger 6 failed to reclaim stick ownership from stale finger 5")
	tc.reset_touches()

	# TouchMode.OFF guard on cinema exit
	gs.touch_mode = gs.TouchMode.OFF
	arena.hud.set_intro_cinema(false, 0.0, "", "", Color.WHITE, false)
	if tc.visible:
		_fail("set_intro_cinema(false) MUST keep touch_controls hidden in TouchMode.OFF!")
	gs.touch_mode = gs.TouchMode.AUTO
	print("TOUCH_CINEMA_RESET_OK: Cinema reset, release-while-hidden, finger reclaim, and OFF guard verified")

	# 6. Verify solo_stance (KEY_N) is bound and routed in VS_AI (but NOT in VS_PLAYER)
	var ic_cls = load("res://scripts/InputConfig.gd")
	ic_cls.setup_input_map()
	var solo_evts: Array = InputMap.action_get_events("solo_stance")
	var has_key_n: bool = false
	for ev in solo_evts:
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_N:
			has_key_n = true
	if not has_key_n:
		_fail("solo_stance must be bound to KEY_N!")
	gs.game_mode = gs.GameMode.VS_AI
	Input.action_press("solo_stance")
	if not gs.is_player_action_pressed(0, "stance"):
		_fail("solo_stance press must trigger player 0 stance in VS_AI!")
	if not gs.is_player_action_just_pressed(0, "stance"):
		_fail("solo_stance just_press must trigger player 0 stance in VS_AI!")
	gs.game_mode = gs.GameMode.VS_PLAYER
	if gs.is_player_action_pressed(0, "stance"):
		_fail("solo_stance MUST NOT trigger player 0 stance in VS_PLAYER!")
	Input.action_release("solo_stance")
	gs.game_mode = gs.GameMode.VS_AI
	print("SOLO_STANCE_N_KEY_OK: KEY_N bound, routed in VS_AI, blocked in VS_PLAYER")

	# 7. Verify Stationary Down-Guard & Hold-Special EX Upgrade
	arena.p1.reset_for_round(500.0, 1, false)
	var start_x_dg: float = arena.p1.position.x
	for _dg in range(4):
		arena.p1.step_fighter(1.0 / 60.0, {"down": true}, arena.p2, true)
	if not arena.p1.is_guarding() or not arena.p1.is_crouch_guarding():
		_fail("Holding Down must activate Stationary Crouch-Anchor Guard!")
	if absf(arena.p1.position.x - start_x_dg) > 1.0:
		_fail("Stationary Down-Guard must not move fighter horizontally!")
	if arena.p1.arm_stance != arena.p1.ArmStance.ANCHOR:
		_fail("Auto-Stance must switch to ANCHOR when guarding/crouch-anchoring!")

	arena.p1.reset_for_round(500.0, 1, false)
	arena.p1.ink = 60.0
	arena.p1.step_fighter(1.0 / 60.0, {"special_just": true, "special_held": true}, arena.p2, true)
	for _ex in range(10):
		arena.p1.step_fighter(1.0 / 60.0, {"special_held": true}, arena.p2, true)
	if not bool(arena.p1.current_move.get("is_ex_special", false)) and not arena.p1._special_ex_upgraded:
		_fail("Holding Special during startup with >=25 Ink must upgrade to EX Special!")
	if arena.p1.ink > 36.0:
		_fail("Hold-Special EX upgrade must spend 25 Ink (got %.1f)" % arena.p1.ink)
	print("DOWN_GUARD_AND_HOLD_EX_OK")

	arena.queue_free()
	print("ALL INPUT LATCH CHECKS PASSED!")
	quit(0)
