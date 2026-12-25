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

	# 1. Verify all 8 Coral Reef 2.5D assets and 3 GLSL shaders load cleanly
	var tex_files: Array[String] = [
		"res://assets/stages/coral_reef/sky.jpg",
		"res://assets/stages/coral_reef/far_reef.png",
		"res://assets/stages/coral_reef/mid_reef.png",
		"res://assets/stages/coral_reef/sand_tile.jpg",
		"res://assets/stages/coral_reef/fg_coral.png",
		"res://assets/stages/coral_reef/manta.png",
		"res://assets/stages/coral_reef/fish.png",
		"res://assets/stages/coral_reef/kelp.png",
	]
	for p in tex_files:
		var t: Texture2D = gs.load_texture(p)
		_chk(t != null and t.get_width() > 0 and t.get_height() > 0, "Texture failed to load: " + p)

	var shader_files: Array[String] = [
		"res://shaders/seafloor_25d.gdshader",
		"res://shaders/ocean_godrays.gdshader",
		"res://shaders/water_sway.gdshader",
	]
	for sp in shader_files:
		var sh: Shader = load(sp) as Shader
		_chk(sh != null, "Shader failed to load: " + sp)
	print("STAGE_25D_ASSETS_AND_SHADERS_OK")

	# 2. Verify true screen-space optical parallax & 0-frame co-planar lock (NOT a dummy array!)
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame

	var dio = ar.stage.diorama
	_chk(dio != null and dio.active, "StageDiorama must activate on CORAL_REEF")
	if dio == null:
		ar.queue_free()
		await process_frame
		quit(1)
		return
	_chk(dio._kelp_nodes.size() == 4, "Expected 4 reef-tucked kelp accents (got %d)" % dio._kelp_nodes.size())

	var cam_a: float = 540.0
	var cam_b: float = 740.0
	var fighter_anchor_x: float = ar.p1.position.x

	dio.set_camera_pos(Vector2(cam_a, 360.0))
	var sky_a: float = dio.get_layer_screen_x("sky", 640.0, cam_a)
	var far_a: float = dio.get_layer_screen_x("far", 640.0, cam_a)
	var mid_a: float = dio.get_layer_screen_x("mid", 640.0, cam_a)
	var flr_a: float = dio.get_layer_screen_x("floor", 640.0, cam_a)
	var fg_a: float = dio.get_layer_screen_x("fg", 640.0, cam_a)
	var fighter_a: float = fighter_anchor_x - cam_a + 640.0
	var rays_a: float = (dio._godrays_rect.position.x - cam_a + 640.0) if dio._godrays_rect != null else sky_a
	var kelp_spr: Sprite2D = dio._kelp_nodes[0]["node"]
	var kelp_a: float = kelp_spr.position.x - cam_a + 640.0

	# Move camera right WITHOUT calling step() to verify 0-frame co-planar sync
	dio.set_camera_pos(Vector2(cam_b, 360.0))
	var sky_d: float = dio.get_layer_screen_x("sky", 640.0, cam_b) - sky_a
	var far_d: float = dio.get_layer_screen_x("far", 640.0, cam_b) - far_a
	var mid_d: float = dio.get_layer_screen_x("mid", 640.0, cam_b) - mid_a
	var flr_d: float = dio.get_layer_screen_x("floor", 640.0, cam_b) - flr_a
	var fg_d: float = dio.get_layer_screen_x("fg", 640.0, cam_b) - fg_a
	var fighter_d: float = (fighter_anchor_x - cam_b + 640.0) - fighter_a
	var rays_d: float = ((dio._godrays_rect.position.x - cam_b + 640.0) - rays_a) if dio._godrays_rect != null else sky_d
	var kelp_d: float = (kelp_spr.position.x - cam_b + 640.0) - kelp_a

	# Every layer must shift LEFT (negative) when camera pans RIGHT
	_chk(sky_d < 0.0 and far_d < 0.0 and mid_d < 0.0 and flr_d < 0.0 and fg_d < 0.0,
		"All layers must shift negative when camera pans right: sky=%.2f far=%.2f mid=%.2f flr=%.2f fg=%.2f" % [sky_d, far_d, mid_d, flr_d, fg_d])
	# Strict optical depth hierarchy: 0 > sky > far > mid > floor == fighter > fg
	_chk(0.0 > sky_d and sky_d > far_d and far_d > mid_d and mid_d > flr_d and flr_d > fg_d,
		"Optical screen-space hierarchy broken: sky=%.2f far=%.2f mid=%.2f flr=%.2f fg=%.2f" % [sky_d, far_d, mid_d, flr_d, fg_d])
	# Floor anchor must stay locked 1:1 with fighters
	_chk(absf(flr_d - fighter_d) < 0.01, "Floor delta (%.3f) must match fighter delta (%.3f)" % [flr_d, fighter_d])
	# Live node co-planar locks (0-frame lag!)
	_chk(absf(rays_d - sky_d) < 0.1, "God-rays node delta (%.3f) must lock to sky delta (%.3f)" % [rays_d, sky_d])
	_chk(absf(kelp_d - mid_d) < 0.1, "Kelp node delta (%.3f) must lock to mid-reef delta (%.3f)" % [kelp_d, mid_d])
	print("STAGE_25D_OPTICAL_PARALLAX_OK deltas=[sky=%.1f, far=%.1f, mid=%.1f, flr=%.1f, fg=%.1f] locks=[rays=%.2f, kelp=%.2f]" % [sky_d, far_d, mid_d, flr_d, fg_d, absf(rays_d - sky_d), absf(kelp_d - mid_d)])

	# 3. Verify continuous smooth camera panning (no hard-clamp freeze plateau) and strict 0 deg rotation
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
	# Also verify gentle continuous vertical tracking on desktop
	ar.p1.position = Vector2(560.0, 420.0)
	ar.p2.position = Vector2(720.0, fighter_cls.FLOOR_Y)
	for _i in range(30):
		ar._update_camera(1.0 / 60.0)
	_chk(ar.cam.position.y < 360.0, "Desktop camera must subtly track airborne height")
	print("STAGE_25D_CAMERA_CONTINUITY_OK min_step_dx=%.2f range=[%.1f..%.1f] air_y=%.2f" % [min_step_dx, cam_xs[0], cam_xs[cam_xs.size() - 1], ar.cam.position.y])

	# 4. Verify wildlife scatter & kelp shockwave bend reactivity + smooth decay
	ar.stage.scatter_wildlife(Vector2(180.0, 520.0), 1.2)
	var max_push: float = 0.0
	for kn in dio._kelp_nodes:
		max_push = maxf(max_push, absf(float(kn["push"])))
	_chk(max_push > 0.25, "Kelp fronds must bend on nearby combat shockwave (got %.2f)" % max_push)
	for _i in range(40):
		dio.step(1.0 / 60.0)
	var after_push: float = 0.0
	for kn in dio._kelp_nodes:
		after_push = maxf(after_push, absf(float(kn["push"])))
	_chk(after_push < max_push, "Kelp shockwave bend must decay smoothly over time")
	print("STAGE_25D_REACTIVITY_OK peak=%.2f after=%.2f" % [max_push, after_push])

	# 5. Verify clean teardown when switching to non-pilot stages
	for sid in [gs.StageId.SUNKEN_TEMPLE, gs.StageId.ABYSSAL_TRENCH, gs.StageId.KRAKEN_THRONE]:
		ar.stage.setup(sid)
		_chk(ar.stage.diorama == null, "Stage %d must not keep Coral Reef diorama active" % sid)
	ar.stage.setup(gs.StageId.CORAL_REEF)
	_chk(ar.stage.diorama != null and ar.stage.diorama.active, "Switching back to CORAL_REEF must restore diorama")
	print("STAGE_25D_TEARDOWN_OK")

	ar.queue_free()
	await process_frame
	if _failed:
		quit(1)
	else:
		print("VERIFY_STAGE_25D_PASS")
		quit(0)
