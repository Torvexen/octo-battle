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
	var dio_cls = load("res://scripts/StageDiorama.gd")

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

	# 2. Verify StageDiorama activates for CORAL_REEF with strict monotonic 5-layer parallax
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame

	_chk(ar.stage.diorama != null and ar.stage.diorama.active, "StageDiorama must activate on CORAL_REEF")
	var offs_r: Array[float] = ar.stage.diorama.get_parallax_offsets(770.0)
	_chk(offs_r.size() == 5, "Must expose 5 parallax layers")
	_chk(offs_r[0] < offs_r[1] and offs_r[1] < offs_r[2] and offs_r[2] < offs_r[3] and offs_r[3] < offs_r[4], "Parallax offsets must be strictly monotonic: " + str(offs_r))
	print("STAGE_25D_PARALLAX_OK offsets=" + str(offs_r))

	# 3. Verify camera stays strictly level (0 deg rotation) while tracking horizontal & vertical motion
	_chk(ar.cam.ignore_rotation and is_equal_approx(ar.cam.rotation, 0.0), "Camera must remain strictly level")
	ar.p1.position = Vector2(260.0, 420.0)
	ar.p2.position = Vector2(520.0, 582.0)
	for _i in range(25):
		ar._update_camera(1.0 / 60.0)
	_chk(ar.cam.position.x < 620.0, "Desktop camera must pan left smoothly for parallax depth")
	_chk(ar.cam.position.y < 360.0, "Desktop camera must subtly track airborne height")
	_chk(is_equal_approx(ar.cam.rotation, 0.0), "Camera rotation must stay 0.0 during movement")
	print("STAGE_25D_CAMERA_OK pos=" + str(ar.cam.position))

	# 4. Verify wildlife scatter & kelp shockwave bend reactivity + smooth decay
	ar.stage.scatter_wildlife(Vector2(220.0, 520.0), 1.2)
	var max_push: float = 0.0
	for kn in ar.stage.diorama._kelp_nodes:
		max_push = maxf(max_push, absf(float(kn["push"])))
	_chk(max_push > 0.25, "Kelp fronds must bend on nearby combat shockwave (got %.2f)" % max_push)
	for _i in range(40):
		ar.stage.diorama.step(1.0 / 60.0)
	var after_push: float = 0.0
	for kn in ar.stage.diorama._kelp_nodes:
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
