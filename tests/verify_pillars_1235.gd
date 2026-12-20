extends SceneTree

func _init() -> void:
	call_deferred("_run")


func _fail(msg: String) -> void:
	printerr("FAIL: ", msg)
	quit(1)


func _run() -> void:
	await process_frame
	await process_frame

	var replay_sys = load("res://scripts/ReplaySystem.gd")
	var gs = get_root().get_node("GameState")
	var sfx = get_root().get_node("SfxPlayer")

	# 1. Verify Pillar 1: All 9 painted mantles (Titan..Abyssos) + Palette 0/1/2
	var f_script = load("res://scripts/Fighter.gd")
	var painted_names := ["titan", "spark", "mirage", "cloud", "zephyr", "terra", "blaze", "aqua", "kraken"]
	for cn in painted_names:
		var path := "res://assets/fighters/mantle_%s.png" % cn
		if not ResourceLoader.exists(path):
			_fail("Missing mantle texture: " + path)
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or int(tex.get_width()) != 256 or int(tex.get_height()) != 256:
			_fail("Invalid 256x256 texture for " + cn)

	var test_root := Node2D.new()
	get_root().add_child(test_root)

	for fid in range(8):
		for pal in range(3):
			var f = f_script.new()
			test_root.add_child(f)
			f.setup(0, fid, false, 360.0, 1, pal, false)
			f.step_cutscene_visual(0.016)
			if not f._has_painted_mantle:
				_fail("Expected painted mantle for fighter_id=%d" % fid)
			if f._mantle_mat != null:
				if int(f._mantle_mat.get_shader_parameter("palette_mode")) != pal:
					_fail("Palette shader uniform mismatch for pal=%d" % pal)
			f.queue_free()

	var boss_f = f_script.new()
	test_root.add_child(boss_f)
	boss_f.setup(1, 0, true, 920.0, -1, 0, true)
	boss_f.step_cutscene_visual(0.016)
	if not boss_f._has_painted_mantle:
		_fail("Expected painted mantle for Boss Abyssos")
	boss_f.queue_free()
	print("PILLAR_1_OK: All 9 painted mantles + Palettes 0/1/2 verified")

	# 2. Verify Pillar 2: All 8 announcer clips + intense tracks
	for k in sfx.ANNOUNCER_CLIPS.keys():
		var p: String = str(sfx.ANNOUNCER_CLIPS[k])
		if not ResourceLoader.exists(p):
			_fail("Missing announcer clip: " + p)
		var st = load(p)
		if st == null:
			_fail("Failed to load announcer stream: " + p)
	sfx.play_announcer("fight")
	for tk in ["stage_0", "stage_1", "stage_2", "boss", "arcade_rival"]:
		var ip: String = str(sfx.BGM_TRACKS[tk]["intense"])
		if not ResourceLoader.exists(ip):
			_fail("Missing intense track: " + ip)
	print("PILLAR_2_OK: 8 announcer WAVs + all intense BGM tracks verified")

	# 3. Verify Pillar 3: Adaptive AI scaling & multi-projectile volley rate limit
	var ai_script = load("res://scripts/AIController.gd")
	var proj_script = load("res://scripts/Projectile.gd")
	var ai_easy = ai_script.new(gs.AIDifficulty.EASY, false)
	var ai_hard = ai_script.new(gs.AIDifficulty.HARD, false)
	var me_f = f_script.new()
	var opp_f = f_script.new()
	test_root.add_child(me_f)
	test_root.add_child(opp_f)
	me_f.setup(1, 0, true, 760.0, -1, 0, false)
	opp_f.setup(0, 3, false, 480.0, 1, 0, false)

	# Simulate opponent jump + close attack + 5-projectile volley in 1 frame
	opp_f.grounded = false
	opp_f.velocity.y = -220.0
	opp_f.state = opp_f.State.ATTACK_STARTUP
	opp_f.position.x = 640.0
	var volley: Array = []
	for vi in range(5):
		var pr = proj_script.new()
		pr.setup(0, "bubble", Vector2(520.0 + float(vi) * 8.0, 480.0), Vector2(360.0, 0.0), 20.0, 16.0, Color.CYAN, Color.DARK_BLUE, 1, 1.5, false)
		test_root.add_child(pr)
		volley.append(pr)

	ai_easy.compute_input(1.0 / 60.0, me_f, opp_f, volley, {})
	ai_hard.compute_input(1.0 / 60.0, me_f, opp_f, volley, {})
	if ai_easy._opp_jump_pressure != 0.0 or ai_easy._opp_proj_pressure != 0.0 or ai_easy._opp_mash_pressure != 0.0:
		_fail("Easy AI should have 0 adaptive pressure")
	if ai_hard._opp_jump_pressure <= 0.1 or ai_hard._opp_mash_pressure <= 0.05:
		_fail("Hard AI did not track opponent jump/mash pressure")
	if absf(ai_hard._opp_proj_pressure - 0.20) > 0.01:
		_fail("Hard AI volley rate-limit expected 0.20, got %s" % str(ai_hard._opp_proj_pressure))
	for pr in volley:
		pr.queue_free()
	me_f.queue_free()
	opp_f.queue_free()
	print("PILLAR_3_OK: Adaptive AI easy/hard scaling & volley limiter verified")

	# 4. Verify Pillar 5: ReplaySystem pack/unpack, save/load, and full deterministic match playback!
	var sample_inp := {
		"move_x": -1.0, "down": true, "up_just": false, "up_held": true,
		"light_just": true, "heavy_just": false, "grapple_just": true, "special_just": false,
		"super_just": true, "block_held": true, "dash_just": false, "burst_just": true,
		"ink_act_just": false, "taunt_just": true, "tap_dir": -1,
	}
	var bits: int = replay_sys.pack_input(sample_inp)
	var unp: Dictionary = replay_sys.unpack_input(bits)
	for k in sample_inp.keys():
		if unp.get(k) != sample_inp.get(k):
			_fail("ReplaySystem pack/unpack mismatch for key=" + str(k))

	# Run BattleArena record vs replay determinism check over 240 FIGHTING frames
	gs.game_mode = gs.GameMode.VS_AI
	gs.ai_difficulty = gs.AIDifficulty.MEDIUM
	gs.p1_fighter_id = 6
	gs.p2_fighter_id = 7
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.replay_playback_active = false
	gs.pending_replay_data = {}

	var arena_script = load("res://scripts/BattleArena.gd")
	var a1 = arena_script.new()
	get_root().add_child(a1)
	await process_frame
	a1.p1.finish_round_intro()
	a1.p2.finish_round_intro()
	a1.phase = a1.Phase.FIGHTING
	var rep_ai = ai_script.new(gs.AIDifficulty.MEDIUM, false)

	var test_seed: int = 987654
	seed(test_seed)
	a1._replay_seed = test_seed
	a1._rec_p1.clear()
	a1._rec_p2.clear()
	for frame_i in range(420):
		if a1.phase != a1.Phase.FIGHTING:
			break
		var want_atk: bool = absf(a1.p1.position.x - a1.p2.position.x) < 160.0
		var r1 := {
			"move_x": 1.0 if a1.p1.position.x < a1.p2.position.x else -1.0,
			"down": false,
			"up_just": false,
			"up_held": false,
			"light_just": want_atk and (frame_i % 14 == 2),
			"heavy_just": want_atk and (frame_i % 34 == 10),
			"grapple_just": false,
			"special_just": (frame_i % 55 == 20),
			"super_just": false,
			"block_held": false,
			"dash_just": (frame_i == 4),
			"burst_just": false,
			"ink_act_just": false,
			"taunt_just": false,
			"tap_dir": 1 if frame_i == 4 else 0,
		}
		var r2: Dictionary = rep_ai.compute_input(1.0 / 60.0, a1.p2, a1.p1, a1.projectiles, a1.stage_props)
		a1._rec_p1.append(replay_sys.pack_input(r1))
		a1._rec_p2.append(replay_sys.pack_input(r2))
		a1._step_fighting_tick(1.0 / 60.0, r1, r2)

	var rec_p1_pos: Vector2 = a1.p1.position
	var rec_p2_pos: Vector2 = a1.p2.position
	var rec_p1_hp: float = a1.p1.hp
	var rec_p2_hp: float = a1.p2.hp
	var rec_p1_max: float = a1.p1.max_hp
	var rec_p2_max: float = a1.p2.max_hp
	var rep_payload: Dictionary = a1._rec_meta.duplicate()
	rep_payload["seed"] = test_seed
	rep_payload["winner_p1"] = rec_p1_hp >= rec_p2_hp
	rep_payload["frames_p1"] = a1._rec_p1
	rep_payload["frames_p2"] = a1._rec_p2
	var test_path := "user://octo_replay_test.dat"
	if not replay_sys.save_replay(rep_payload, test_path):
		_fail("Failed to save test replay")
	var loaded_rep: Dictionary = replay_sys.load_replay(test_path)
	if loaded_rep.is_empty() or not replay_sys.has_replay(test_path):
		_fail("Failed to load test replay")
	a1.queue_free()
	await process_frame

	# Now replay inside a brand new BattleArena instance
	gs.pending_replay_data = loaded_rep
	gs.replay_playback_active = true
	var a2 = arena_script.new()
	get_root().add_child(a2)
	await process_frame
	a2.p1.finish_round_intro()
	a2.p2.finish_round_intro()
	a2.phase = a2.Phase.FIGHTING
	for _j in range(a2._replay_f1.size()):
		if a2.phase != a2.Phase.FIGHTING:
			break
		var p1_u: Dictionary = replay_sys.unpack_input(a2._replay_f1[a2._replay_cursor])
		var p2_u: Dictionary = replay_sys.unpack_input(a2._replay_f2[a2._replay_cursor])
		a2._replay_cursor += 1
		a2._step_fighting_tick(1.0 / 60.0, p1_u, p2_u)

	var pos_err: float = rec_p1_pos.distance_to(a2.p1.position) + rec_p2_pos.distance_to(a2.p2.position)
	var hp_err: float = absf(rec_p1_hp - a2.p1.hp) + absf(rec_p2_hp - a2.p2.hp)
	print("REPLAY_DETERMINISM pos_err=%.4f hp_err=%.4f p1_hp=%.1f/%.1f p2_hp=%.1f/%.1f frames=%d" % [
		pos_err, hp_err, rec_p1_hp, a2.p1.hp, rec_p2_hp, a2.p2.hp, a2._replay_cursor
	])
	if rec_p1_hp >= rec_p1_max and rec_p2_hp >= rec_p2_max:
		_fail("Expected real combat damage during replay determinism test!")
	if pos_err > 0.01 or hp_err > 0.01:
		_fail("Replay playback diverged from recorded match!")
	gs.replay_playback_active = false
	gs.pending_replay_data = {}
	a2.queue_free()

	# Clean up test file
	var d_user := DirAccess.open("user://")
	if d_user != null and d_user.file_exists("octo_replay_test.dat"):
		d_user.remove("octo_replay_test.dat")

	# Verify MainMenu instantiates & records modal can open cleanly
	var mm_script = load("res://scripts/MainMenu.gd")
	var mm = mm_script.new()
	get_root().add_child(mm)
	await process_frame
	mm._open_modal("records")
	if not mm._records_overlay.visible:
		_fail("Records modal did not open")
	mm._close_modal()
	mm.queue_free()

	print("ALL PILLAR 1+2+3+5 VERIFICATION CHECKS PASSED!")
	quit(0)
