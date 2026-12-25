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
	var fighter_cls = load("res://scripts/Fighter.gd")

	# 1. Verify all 3 GLSL shaders, 4 native backgrounds, and 8 crisp foreground/wildlife sprites load cleanly
	var shader_files: Array[String] = [
		"res://shaders/seafloor_25d.gdshader",
		"res://shaders/ocean_godrays.gdshader",
		"res://shaders/water_sway.gdshader",
	]
	for sp in shader_files:
		var sh: Shader = load(sp) as Shader
		_chk(sh != null, "Shader failed to load: " + sp)

	var stage_assets: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
		"res://assets/bg_sunken_galleon.jpg",
		"res://assets/stages/coral_reef/fg_coral.png",
		"res://assets/stages/coral_reef/manta.png",
		"res://assets/stages/coral_reef/fish.png",
		"res://assets/stages/coral_reef/kelp.png",
		"res://assets/stages/sunken_temple/fg_frame.png",
		"res://assets/stages/abyssal_trench/fg_frame.png",
		"res://assets/stages/abyssal_trench/jelly.png",
		"res://assets/stages/kraken_throne/fg_frame.png",
		"res://assets/stages/sunken_galleon/fg_frame.png",
	]
	for p in stage_assets:
		var t: Texture2D = gs.load_texture(p)
		_chk(t != null and t.get_width() > 0 and t.get_height() > 0, "Texture failed to load: " + p)
	print("STAGE_25D_ALL_ASSETS_AND_SHADERS_OK (%d textures)" % stage_assets.size())

	# 2. Verify all 4 arenas activate StageDiorama with exact optical parallax, horizon lock & 0-frame node sync
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame

	var all_stages: Array = [
		gs.StageId.CORAL_REEF,
		gs.StageId.SUNKEN_TEMPLE,
		gs.StageId.ABYSSAL_TRENCH,
		gs.StageId.KRAKEN_THRONE,
		gs.StageId.SUNKEN_GALLEON,
	]
	var cam_a: float = 540.0
	var cam_b: float = 740.0
	var fighter_anchor_x: float = ar.p1.position.x

	for sid in all_stages:
		ar.stage.setup(sid)
		var dio = ar.stage.diorama
		_chk(dio != null and dio.active, "StageDiorama must activate on stage %d" % sid)
		if dio == null:
			continue
		_chk(dio._kelp_nodes.size() == 4, "Stage %d expected 4 reef-tucked kelp accents (got %d)" % [sid, dio._kelp_nodes.size()])

		dio.set_camera_pos(Vector2(cam_a, 360.0))
		var rays_a: float = dio.get_layer_screen_x("rays", 640.0, cam_a)
		var back_a: float = dio.get_layer_screen_x("back", 640.0, cam_a)
		var mid_a: float = dio.get_layer_screen_x("mid", 640.0, cam_a)
		var flr_a: float = dio.get_layer_screen_x("floor", 640.0, cam_a)
		var fg_a: float = dio.get_layer_screen_x("fg", 640.0, cam_a)
		var fighter_a: float = fighter_anchor_x - cam_a + 640.0
		var rays_node_a: float = (dio._godrays_rect.position.x - cam_a + 640.0) if dio._godrays_rect != null else rays_a
		var kelp_spr: Sprite2D = dio._kelp_nodes[0]["node"]
		var kelp_a: float = kelp_spr.position.x - cam_a + 640.0

		dio.set_camera_pos(Vector2(cam_b, 360.0))
		var rays_d: float = dio.get_layer_screen_x("rays", 640.0, cam_b) - rays_a
		var back_d: float = dio.get_layer_screen_x("back", 640.0, cam_b) - back_a
		var mid_d: float = dio.get_layer_screen_x("mid", 640.0, cam_b) - mid_a
		var flr_d: float = dio.get_layer_screen_x("floor", 640.0, cam_b) - flr_a
		var fg_d: float = dio.get_layer_screen_x("fg", 640.0, cam_b) - fg_a
		var fighter_d: float = (fighter_anchor_x - cam_b + 640.0) - fighter_a
		var rays_node_d: float = ((dio._godrays_rect.position.x - cam_b + 640.0) - rays_node_a) if dio._godrays_rect != null else rays_d
		var kelp_d: float = (kelp_spr.position.x - cam_b + 640.0) - kelp_a

		_chk(0.0 > rays_d and rays_d > back_d and back_d > mid_d and mid_d > flr_d and flr_d > fg_d,
			"Stage %d optical hierarchy broken: rays=%.2f back=%.2f mid=%.2f flr=%.2f fg=%.2f" % [sid, rays_d, back_d, mid_d, flr_d, fg_d])
		_chk(absf(flr_d - fighter_d) < 0.01, "Stage %d floor delta (%.3f) != fighter delta (%.3f)" % [sid, flr_d, fighter_d])
		_chk(absf(rays_node_d - rays_d) < 0.1, "Stage %d god-rays lock error=%.3f" % [sid, absf(rays_node_d - rays_d)])
		_chk(absf(kelp_d - mid_d) < 0.1, "Stage %d kelp lock error=%.3f" % [sid, absf(kelp_d - mid_d)])

		# Floor shader perspective depth lock: 0.42x at horizon -> 1.00x at FLOOR_Y -> 1.26x at y=720
		var hy: float = float(dio._cfg["horizon_y"])
		var d_hor: float = dio.get_floor_depth_at_y(hy)
		var d_flr: float = dio.get_floor_depth_at_y(fighter_cls.FLOOR_Y)
		var d_bot: float = dio.get_floor_depth_at_y(720.0)
		_chk(absf(d_hor - 0.42) < 0.01, "Stage %d horizon depth=%.3f != 0.42" % [sid, d_hor])
		_chk(absf(d_flr - 1.00) < 0.01, "Stage %d floor depth=%.3f != 1.00" % [sid, d_flr])
		_chk(absf(d_bot - 1.26) < 0.01, "Stage %d bottom depth=%.3f != 1.26" % [sid, d_bot])

		# Zero vertical horizon shear under mobile touch cam_y shift
		dio.set_camera_pos(Vector2(640.0, 446.0))
		_chk(is_equal_approx(dio.get_layer_world_offset("back").y, 0.0), "Stage %d back layer must not shift vertically" % sid)
		_chk(is_equal_approx(dio.get_layer_world_offset("mid").y, 0.0), "Stage %d mid layer must not shift vertically" % sid)

		# Shockwave reactivity & decay
		ar.stage.scatter_wildlife(Vector2(180.0, 520.0), 1.2)
		var max_push: float = 0.0
		for kn in dio._kelp_nodes:
			max_push = maxf(max_push, absf(float(kn["push"])))
		_chk(max_push > 0.25, "Stage %d kelp must bend on shockwave (got %.2f)" % [sid, max_push])
		for _i in range(40):
			dio.step(1.0 / 60.0)
		var after_push: float = 0.0
		for kn in dio._kelp_nodes:
			after_push = maxf(after_push, absf(float(kn["push"])))
		_chk(after_push < max_push, "Stage %d kelp bend must decay smoothly" % sid)

		if sid == gs.StageId.KRAKEN_THRONE:
			ar.stage.boss_phase2_active = true
			dio.set_boss_phase2(true)
			for _j in range(25):
				dio.step(1.0 / 60.0)
			_chk(dio._phase2_blend > 0.2, "Kraken Throne Phase 2 blend must advance (got %.2f)" % dio._phase2_blend)
			ar.stage.boss_phase2_active = false

		print("STAGE_25D_STAGE_%d_OK deltas=[%.1f, %.1f, %.1f, %.1f, %.1f] depth=[%.2f, %.2f, %.2f]" % [sid, rays_d, back_d, mid_d, flr_d, fg_d, d_hor, d_flr, d_bot])

	# 3. Verify continuous smooth camera panning (no hard-clamp freeze plateau) and strict 0 deg rotation
	var intros_cls = load("res://scripts/BattleIntros.gd")
	intros_cls.finish_intro(ar, true)
	_chk(ar.cam.ignore_rotation and is_equal_approx(ar.cam.rotation, 0.0), "Camera must remain strictly level")
	var mids: Array[float] = [200.0, 310.0, 420.0, 530.0, 640.0, 750.0, 860.0, 970.0, 1080.0]
	var cam_xs: Array[float] = []
	for mx in mids:
		ar.p1.position = Vector2(mx - 60.0, fighter_cls.FLOOR_Y)
		ar.p2.position = Vector2(mx + 60.0, fighter_cls.FLOOR_Y)
		for _i in range(45):
			ar._update_camera(1.0 / 60.0)
		cam_xs.append(ar.cam.position.x)
		_chk(ar.cam.position.x >= 465.0 and ar.cam.position.x <= 815.0, "Camera x out of safe bounds: %.2f" % ar.cam.position.x)
		_chk(is_equal_approx(ar.cam.rotation, 0.0), "Camera rotation must stay 0.0 during sweep")
	var min_step_dx: float = 9999.0
	for si in range(1, cam_xs.size()):
		var step_dx: float = cam_xs[si] - cam_xs[si - 1]
		min_step_dx = minf(min_step_dx, step_dx)
		_chk(step_dx > 2.5, "Camera freeze plateau detected between mid=%.0f and mid=%.0f (step_dx=%.2f)" % [mids[si - 1], mids[si], step_dx])
	ar.p1.position = Vector2(560.0, 420.0)
	ar.p2.position = Vector2(720.0, fighter_cls.FLOOR_Y)
	for _i in range(30):
		ar._update_camera(1.0 / 60.0)
	_chk(ar.cam.position.y < 360.0, "Desktop camera must subtly track airborne height")
	print("STAGE_25D_CAMERA_CONTINUITY_OK min_step_dx=%.2f range=[%.1f..%.1f] air_y=%.2f" % [min_step_dx, cam_xs[0], cam_xs[cam_xs.size() - 1], ar.cam.position.y])

	ar.queue_free()
	await process_frame
	if _failed:
		quit(1)
	else:
		print("VERIFY_STAGE_25D_PASS")
		quit(0)
