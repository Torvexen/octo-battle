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
	_chk(gs.tex_ink_blot != null, "GameState.tex_ink_blot must be baked")
	_chk(gs.tex_slash_arc != null, "GameState.tex_slash_arc must be baked")

	var sh = load("res://shaders/impact_post.gdshader")
	_chk(sh != null, "impact_post.gdshader must load cleanly")

	# Verify all 8 playable fighters + Boss complete unique round intros cleanly
	var fighter_cls = load("res://scripts/Fighter.gd")
	for i in range(9):
		var f = fighter_cls.new()
		root.add_child(f)
		var is_b: bool = (i == 8)
		f.setup(0, 0 if is_b else i, false, 360.0, 1, 0, is_b)
		f.start_round_intro(360.0, -230.0, 0.72)
		for _step in range(30):
			f.step_intro_visual(0.03)
		f.finish_round_intro()
		_chk(is_equal_approx(f.position.x, 360.0) and is_equal_approx(f.position.y, 582.0), "Fighter %d intro did not land at (360, 582): %s" % [i, str(f.position)])
		_chk(is_equal_approx(f._intro_alpha, 1.0), "Fighter %d _intro_alpha must be 1.0 after finish" % i)
		_chk(is_equal_approx(f.hitstop_shake_x, 0.0), "Fighter %d hitstop_shake_x must be 0.0 after finish" % i)
		f.queue_free()
	await process_frame

	# Verify BattleArena Post-FX idle hidden -> active -> auto-hidden lifecycle
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = 0
	gs.touch_mode = gs.TouchMode.OFF
	var arena_cls = load("res://scripts/BattleArena.gd")
	var arena = arena_cls.new()
	root.add_child(arena)
	await process_frame
	await process_frame
	_chk(arena.hud.layer == 10, "BattleHUD.layer must be 10 (above Post-FX layer 2)")
	_chk(arena.post_fx_layer.layer == 2, "post_fx_layer.layer must be 2")
	_chk(arena.post_fx_rect.visible == false, "post_fx_rect must be hidden (zero idle GPU cost) at start")
	_chk(arena.lens_fx_node.visible == false, "lens_fx_node must be hidden at start")

	# Trigger shockwave + impact frame + lens ink
	arena._trigger_shockwave(Vector2(640.0, 420.0), 0.028, 0.65, 0.25)
	arena._trigger_impact_frame(0.06, Color("#fde047"), true, 0.012)
	arena._trigger_lens_ink(Color("#1b1336"), 5)
	arena._step_post_fx(0.016)
	_chk(arena.post_fx_rect.visible == true, "post_fx_rect must be visible while effects are active")
	_chk(arena.lens_fx_node.visible == true, "lens_fx_node must be visible while lens ink splats exist")

	# Decay past max lifetime
	for _d in range(150):
		arena._step_post_fx(0.02)
	_chk(arena.post_fx_rect.visible == false, "post_fx_rect must auto-hide once all effects decay")
	_chk(arena.lens_fx_node.visible == false, "lens_fx_node must auto-hide once lens ink fades")

	# Verify wildlife scatter does not crash or leave invalid state
	arena.stage.scatter_wildlife(Vector2(640.0, 360.0), 1.2)
	arena.stage.set_climax_heat(0.85)
	arena.vfx.spawn("counter_flash", Vector2(640.0, 400.0), Color("#fde047"))
	arena.vfx.spawn("guard_crush_burst", Vector2(640.0, 400.0), Color("#fb7185"))
	_chk(arena.vfx.slashes.size() >= 2, "VfxManager should spawn calligraphy ink slashes")
	_chk(arena.vfx.light_pulses.size() >= 2, "VfxManager should spawn underwater light pulses")

	arena.queue_free()
	await process_frame

	if _failed:
		quit(1)
		return
	print("VERIFY_PHASE1_FX_PASS")
	quit(0)
