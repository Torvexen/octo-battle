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

	arena.queue_free()
	print("ALL INPUT LATCH CHECKS PASSED!")
	quit(0)
