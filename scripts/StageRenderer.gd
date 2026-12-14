class_name StageRenderer
extends Node2D
## Renders high-res painted anime underwater arenas layered with a live GLSL
## Underwater Caustics shader, rising volumetric bubbles, floor light shimmer, and Super speed-lines.

var stage_id: int = GameState.StageId.CORAL_REEF
var bg_tex: Texture2D = null
var caustics_rect: ColorRect = null
var time: float = 0.0
var cam_x: float = 640.0
var bubbles: Array[Dictionary] = []
var critters: Array[Dictionary] = []
var kelp_strands: Array[Dictionary] = []
var decals: Array[Dictionary] = []
var super_flash_alpha: float = 0.0
var super_flash_color: Color = Color("#00e5ff")
var boss_phase2_active: bool = false
var _embers: Array[Dictionary] = []
var _is_web: bool = false
var paused: bool = false
var wall_cracks_left: int = 0
var wall_cracks_right: int = 0
var wall_shake: Array[float] = [0.0, 0.0]
var wall_hidden: Array[bool] = [false, false]
var wall_near_warn: Array[float] = [0.0, 0.0]
var wall_crumbs: Array[Dictionary] = []
var _crumb_accum: float = 0.0
var transition_state: Dictionary = {}
var interactive_state: Dictionary = {}
var ink_veils: Array[Dictionary] = []

var wall_tex: Texture2D = null
var prop_vent_tex: Texture2D = null
var prop_pillar_tex: Texture2D = null
var prop_stump_tex: Texture2D = null
var prop_crystal_tex: Texture2D = null


func set_wall_cracks(left_dmg: int, right_dmg: int) -> void:
	wall_cracks_left = left_dmg
	wall_cracks_right = right_dmg


func trigger_wall_hit_fx(side_idx: int, shattered: bool) -> void:
	var si: int = clampi(side_idx, 0, 1)
	wall_shake[si] = 14.0 if shattered else 9.0
	if shattered:
		wall_hidden[si] = true
	var wx: float = (Fighter.LEFT_WALL - 24.0) if si == 0 else (Fighter.RIGHT_WALL + 24.0)
	var dir_in: float = 1.0 if si == 0 else -1.0
	var cnt: int = 18 if shattered else 7
	var c_col: Color = _get_stage_crumb_color()
	for _i in range(cnt):
		wall_crumbs.append({
			"pos": Vector2(wx + randf_range(-24.0, 24.0), randf_range(220.0, 520.0)),
			"vel": Vector2(dir_in * randf_range(60.0, 320.0 if shattered else 160.0), randf_range(-240.0 if shattered else -80.0, 60.0)),
			"r": randf_range(4.0, 11.0 if shattered else 7.0),
			"col": c_col,
			"life": randf_range(0.55, 1.05),
			"age": 0.0,
		})


func set_wall_proximity_warn(left_w: float, right_w: float) -> void:
	wall_near_warn[0] = clampf(left_w, 0.0, 1.0)
	wall_near_warn[1] = clampf(right_w, 0.0, 1.0)


func set_transition_visual(st: Dictionary) -> void:
	transition_state = st
	queue_redraw()


func _get_stage_crumb_color() -> Color:
	match stage_id:
		GameState.StageId.CORAL_REEF: return Color("#e2be8a")
		GameState.StageId.SUNKEN_TEMPLE: return Color("#bae6fd")
		GameState.StageId.KRAKEN_THRONE: return Color("#6d28d9")
		_: return Color("#3b4f73")


func set_interactive_state(st: Dictionary, veils: Array[Dictionary]) -> void:
	interactive_state = st
	ink_veils = veils


func set_boss_phase2(active: bool) -> void:
	boss_phase2_active = active
	if caustics_rect != null and caustics_rect.material is ShaderMaterial:
		var mat := caustics_rect.material as ShaderMaterial
		if active:
			mat.set_shader_parameter("tint_color", Color(0.95, 0.34, 0.42, 1.0))
			mat.set_shader_parameter("intensity", 0.24)
			mat.set_shader_parameter("ray_intensity", 0.14)
		else:
			mat.set_shader_parameter("tint_color", Color(0.62, 0.48, 1.0, 1.0))
			mat.set_shader_parameter("intensity", 0.19)
			mat.set_shader_parameter("ray_intensity", 0.10)


func set_camera_x(x: float) -> void:
	cam_x = x


func add_floor_decal(x_pos: float, kind: String, col: Color) -> void:
	decals.append({"x": clampf(x_pos, 95.0, 1185.0), "kind": kind, "col": col, "life": 6.0, "age": 0.0, "seed": randf() * 10.0})
	if decals.size() > 10:
		decals.remove_at(0)


func setup(p_stage_id: int) -> void:
	_is_web = OS.has_feature("web")
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	stage_id = p_stage_id
	boss_phase2_active = false
	_embers.clear()
	wall_cracks_left = 0
	wall_cracks_right = 0
	wall_shake = [0.0, 0.0]
	wall_hidden = [false, false]
	wall_near_warn = [0.0, 0.0]
	wall_crumbs.clear()
	interactive_state = {}
	ink_veils = []
	var bg_paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
	]
	bg_tex = GameState.load_texture(bg_paths[clampi(stage_id, 0, bg_paths.size() - 1)])
	var wall_paths: Array[String] = [
		"res://assets/props/wall_coral_reef.png",
		"res://assets/props/wall_sunken_temple.png",
		"res://assets/props/wall_abyssal_trench.png",
		"res://assets/props/wall_kraken_throne.png",
	]
	wall_tex = GameState.load_texture(wall_paths[clampi(stage_id, 0, wall_paths.size() - 1)])
	prop_vent_tex = GameState.load_texture("res://assets/props/prop_coral_vent.png")
	prop_pillar_tex = GameState.load_texture("res://assets/props/prop_temple_pillar.png")
	prop_stump_tex = GameState.load_texture("res://assets/props/prop_temple_stump.png")
	prop_crystal_tex = GameState.load_texture("res://assets/props/prop_throne_crystal.png")

	bubbles.clear()
	critters.clear()
	kelp_strands.clear()
	decals.clear()
	for i in range(38):
		bubbles.append({
			"x": randf_range(-160.0, 1440.0),
			"y": randf_range(40.0, 620.0),
			"r": randf_range(2.5, 9.0),
			"spd": randf_range(24.0, 70.0),
			"phase": randf_range(0.0, TAU),
		})
	for k in range(6):
		var side_x: float = randf_range(18.0, 125.0) if k < 3 else randf_range(1155.0, 1262.0)
		kelp_strands.append({
			"x": side_x,
			"h": randf_range(85.0, 155.0),
			"phase": randf_range(0.0, TAU),
			"col": Color("#0f766e") if stage_id == 0 else (Color("#134e4a") if stage_id == 1 else Color("#312e81")),
		})
	if stage_id == GameState.StageId.CORAL_REEF:
		for f_i in range(8):
			var dir_f: float = 1.0 if f_i % 2 == 0 else -1.0
			critters.append({
				"kind": "fish",
				"x": randf_range(40.0, 1240.0),
				"y": randf_range(110.0, 460.0),
				"vx": dir_f * randf_range(42.0, 88.0),
				"sz": randf_range(8.0, 14.0),
				"col": Color("#fbbf24") if f_i % 2 == 0 else Color("#fb7185"),
				"p": randf_range(0.0, TAU),
			})
	elif stage_id == GameState.StageId.SUNKEN_TEMPLE:
		for j_i in range(5):
			critters.append({
				"kind": "jelly",
				"x": randf_range(90.0, 1190.0),
				"y": randf_range(130.0, 440.0),
				"vx": randf_range(-18.0, 18.0),
				"sz": randf_range(12.0, 18.0),
				"col": Color("#2dd4bf") if j_i % 2 == 0 else Color("#a78bfa"),
				"p": randf_range(0.0, TAU),
			})
	else:
		for m_i in range(3):
			var dir_m: float = 1.0 if m_i % 2 == 0 else -1.0
			critters.append({
				"kind": "manta",
				"x": randf_range(60.0, 1220.0),
				"y": randf_range(110.0, 340.0),
				"vx": dir_m * randf_range(35.0, 60.0),
				"sz": randf_range(26.0, 38.0),
				"col": Color("#6366f1") if stage_id == GameState.StageId.ABYSSAL_TRENCH else Color("#a855f7"),
				"p": randf_range(0.0, TAU),
			})
		if stage_id == GameState.StageId.KRAKEN_THRONE:
			for e_i in range(22):
				_embers.append({
					"x": randf_range(60.0, 1220.0),
					"y": randf_range(220.0, 650.0),
					"spd": randf_range(28.0, 68.0),
					"r": randf_range(2.2, 5.2),
					"p": randf_range(0.0, TAU),
				})
	_setup_caustics_shader()


func _setup_caustics_shader() -> void:
	if caustics_rect != null and is_instance_valid(caustics_rect):
		caustics_rect.queue_free()
		caustics_rect = null
	# Single-threaded WebGL skips the full-viewport per-pixel trig shader; vector god-rays & bubbles keep 60 FPS.
	if OS.has_feature("web"):
		return
	var sh_res = load("res://shaders/underwater_caustics.gdshader")
	if sh_res == null:
		return
	caustics_rect = ColorRect.new()
	caustics_rect.position = Vector2(-360.0, -120.0)
	caustics_rect.size = Vector2(2000.0, 980.0)
	caustics_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = sh_res
	match stage_id:
		GameState.StageId.CORAL_REEF:
			mat.set_shader_parameter("tint_color", Color(0.55, 0.96, 1.0, 1.0))
			mat.set_shader_parameter("intensity", 0.24)
			mat.set_shader_parameter("ray_intensity", 0.16)
		GameState.StageId.SUNKEN_TEMPLE:
			mat.set_shader_parameter("tint_color", Color(0.32, 0.98, 0.88, 1.0))
			mat.set_shader_parameter("intensity", 0.20)
			mat.set_shader_parameter("ray_intensity", 0.14)
		GameState.StageId.KRAKEN_THRONE:
			mat.set_shader_parameter("tint_color", Color(0.62, 0.48, 1.0, 1.0))
			mat.set_shader_parameter("intensity", 0.19)
			mat.set_shader_parameter("ray_intensity", 0.10)
		_:
			mat.set_shader_parameter("tint_color", Color(0.45, 0.72, 1.0, 1.0))
			mat.set_shader_parameter("intensity", 0.18)
			mat.set_shader_parameter("ray_intensity", 0.08)
	caustics_rect.material = mat
	add_child(caustics_rect)


func trigger_super_flash(col: Color) -> void:
	super_flash_alpha = 0.78
	super_flash_color = col


func _process(dt: float) -> void:
	if paused:
		return
	time += dt
	if super_flash_alpha > 0.0:
		super_flash_alpha = maxf(0.0, super_flash_alpha - dt * 1.45)
	for b in bubbles:
		b["y"] = float(b["y"]) - float(b["spd"]) * dt
		if float(b["y"]) < -20.0:
			b["y"] = Fighter.FLOOR_Y + 25.0
			b["x"] = randf_range(-160.0, 1440.0)
	for c in critters:
		c["x"] = float(c["x"]) + float(c["vx"]) * dt
		if float(c["x"]) < -220.0:
			c["x"] = 1500.0
		elif float(c["x"]) > 1500.0:
			c["x"] = -220.0
	for em in _embers:
		em["y"] = float(em["y"]) - float(em["spd"]) * (1.45 if boss_phase2_active else 1.0) * dt
		if float(em["y"]) < -20.0:
			em["y"] = 660.0
			em["x"] = randf_range(60.0, 1220.0)
	var d_i: int = decals.size() - 1
	while d_i >= 0:
		decals[d_i]["age"] = float(decals[d_i]["age"]) + dt
		if float(decals[d_i]["age"]) >= float(decals[d_i]["life"]):
			decals.remove_at(d_i)
		d_i -= 1
	for wi in range(2):
		if wall_shake[wi] > 0.0:
			wall_shake[wi] = maxf(0.0, wall_shake[wi] - dt * 28.0)
	if wall_cracks_left > 0 or wall_cracks_right > 0:
		_crumb_accum += dt
		if _crumb_accum >= 0.34:
			_crumb_accum = 0.0
			var c_col: Color = _get_stage_crumb_color()
			for wi in range(2):
				var dmg_w: int = wall_cracks_left if wi == 0 else wall_cracks_right
				if dmg_w > 0 and not wall_hidden[wi]:
					var wx_c: float = (Fighter.LEFT_WALL - 14.0) if wi == 0 else (Fighter.RIGHT_WALL + 14.0)
					wall_crumbs.append({
						"pos": Vector2(wx_c + randf_range(-16.0, 16.0), randf_range(240.0, 480.0)),
						"vel": Vector2((1.0 if wi == 0 else -1.0) * randf_range(12.0, 44.0), randf_range(-20.0, 20.0)),
						"r": randf_range(3.0, 5.8),
						"col": c_col,
						"life": 0.72,
						"age": 0.0,
					})
	var wc_i: int = wall_crumbs.size() - 1
	while wc_i >= 0:
		var wc: Dictionary = wall_crumbs[wc_i]
		wc["age"] = float(wc["age"]) + dt
		if float(wc["age"]) >= float(wc["life"]):
			wall_crumbs.remove_at(wc_i)
		else:
			wc["vel"] = Vector2(wc["vel"]) + Vector2(0.0, 620.0 * dt)
			wc["pos"] = Vector2(wc["pos"]) + Vector2(wc["vel"]) * dt
		wc_i -= 1
	queue_redraw()


func _draw() -> void:
	var px: float = cam_x - 640.0
	# 1. Painted high-res anime underwater background with subtle Parallax depth!
	if bg_tex != null:
		var is_throne: bool = (stage_id == GameState.StageId.KRAKEN_THRONE)
		var bg_y: float = -188.0 if is_throne else -132.0
		var bg_h: float = 940.0 if is_throne else 900.0
		var top_fill: Color = Color("#130a2a") if is_throne else (Color("#041226") if stage_id == GameState.StageId.ABYSSAL_TRENCH else Color("#063352"))
		var bot_fill: Color = Color("#1a0c2e") if is_throne else (Color("#0a192e") if stage_id == GameState.StageId.ABYSSAL_TRENCH else Color("#1e3645"))
		draw_rect(Rect2(-480.0, bg_y - 240.0, 2240.0, 246.0), top_fill)
		draw_rect(Rect2(-480.0, bg_y + bg_h - 4.0, 2240.0, 320.0), bot_fill)
		draw_texture_rect(bg_tex, Rect2(-360.0 - px * 0.08, bg_y, 2000.0, bg_h), false)
		# Soft diagonal volumetric underwater sunlit god-rays!
		var ray_col := Color(0.55, 0.98, 1.0, 0.065) if stage_id == GameState.StageId.CORAL_REEF else (Color(0.28, 0.95, 0.85, 0.055) if stage_id == GameState.StageId.SUNKEN_TEMPLE else Color(0.45, 0.68, 1.0, 0.045))
		if stage_id == GameState.StageId.KRAKEN_THRONE:
			ray_col = Color(0.96, 0.36, 0.42, 0.075) if boss_phase2_active else Color(0.68, 0.48, 1.0, 0.055)
		if stage_id == GameState.StageId.KRAKEN_THRONE and boss_phase2_active:
			draw_rect(Rect2(-360.0, -120.0, 2000.0, 980.0), Color(0.32, 0.04, 0.10, 0.24))
		# On Web, tile the pre-baked seamless caustic texture across the stage (fast 1-quad underwater shimmer!)
		if _is_web and GameState.tex_caustics != null:
			var c_tint := Color(ray_col.r, ray_col.g, ray_col.b, 0.65)
			var c_off := Vector2(time * 24.0 - px * 0.12, -time * 16.0)
			draw_texture_rect_region(GameState.tex_caustics, Rect2(-360.0, -120.0, 2000.0, 980.0), Rect2(c_off, Vector2(1260.0, 620.0)), c_tint)
		for r_i in range(4):
			var base_rx: float = 160.0 + float(r_i) * 310.0 - px * 0.14 + sin(time * 0.6 + float(r_i) * 1.4) * 35.0
			var rw: float = 88.0 + float(r_i % 2) * 36.0
			var skew_x: float = 135.0
			var ray_poly := PackedVector2Array([
				Vector2(base_rx - rw * 0.45, -60.0),
				Vector2(base_rx + rw * 0.45, -60.0),
				Vector2(base_rx + skew_x + rw * 0.95, Fighter.FLOOR_Y + 20.0),
				Vector2(base_rx + skew_x - rw * 0.25, Fighter.FLOOR_Y + 20.0),
			])
			draw_colored_polygon(ray_poly, ray_col)

		# Soft, seamless bottom contrast fade near the lower HUD edge without any hard horizon seam
		draw_rect(Rect2(-360.0, 638.0, 2000.0, 240.0), Color(0.02, 0.06, 0.14, 0.06))
		draw_rect(Rect2(-360.0, 668.0, 2000.0, 210.0), Color(0.02, 0.06, 0.14, 0.08))
		draw_rect(Rect2(-360.0, 696.0, 2000.0, 182.0), Color(0.02, 0.06, 0.14, 0.10))
		# Animated caustic light-shimmer patches across the seafloor (desktop only)
		if not _is_web:
			for sh_i in range(5):
				var sh_x: float = 140.0 + float(sh_i) * 250.0 + sin(time * 1.3 + float(sh_i) * 1.9) * 38.0 - px * 0.25
				var sh_w: float = 64.0 + sin(time * 2.1 + float(sh_i)) * 18.0
				draw_set_transform(Vector2(sh_x, Fighter.FLOOR_Y + 18.0), 0.0, Vector2(sh_w / 32.0, 0.22))
				draw_circle(Vector2.ZERO, 32.0, Color(ray_col.r, ray_col.g, ray_col.b, ray_col.a * 1.6))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		# Graceful fallback gradient if texture is unavailable
		draw_rect(Rect2(-360.0, -120.0, 2000.0, 980.0), Color("#083344"))
		draw_rect(Rect2(-360.0, Fighter.FLOOR_Y, 2000.0, 260.0), Color("#264653"))

	# 1b. Mid-ground Ambient Underwater Wildlife (Fish / Jellyfish / Mantas)
	for c in critters:
		var cx: float = float(c["x"]) - px * 0.22
		var cy: float = float(c["y"]) + sin(time * 2.2 + float(c["p"])) * 10.0
		var sz: float = float(c["sz"])
		var col: Color = c["col"]
		var kind: String = str(c["kind"])
		var dir_x: float = 1.0 if float(c["vx"]) >= 0.0 else -1.0
		if kind == "fish":
			var f_poly := PackedVector2Array([
				Vector2(cx + dir_x * sz, cy),
				Vector2(cx - dir_x * sz * 0.5, cy - sz * 0.45),
				Vector2(cx - dir_x * sz * 1.15, cy - sz * 0.35),
				Vector2(cx - dir_x * sz * 0.9, cy),
				Vector2(cx - dir_x * sz * 1.15, cy + sz * 0.35),
				Vector2(cx - dir_x * sz * 0.5, cy + sz * 0.45),
			])
			draw_colored_polygon(f_poly, Color(col.r, col.g, col.b, 0.42))
		elif kind == "jelly":
			draw_arc(Vector2(cx, cy), sz, PI, TAU, 12, Color(col.r, col.g, col.b, 0.45), sz * 0.5, true)
			for t_i in range(-1, 2):
				var sw: float = sin(time * 4.5 + float(t_i)) * 4.0
				draw_line(Vector2(cx + float(t_i) * 5.0, cy), Vector2(cx + float(t_i) * 6.0 + sw, cy + sz * 1.4), Color(col.r, col.g, col.b, 0.35), 2.0, true)
		else:
			var wing: float = sin(time * 3.0 + float(c["p"])) * sz * 0.32
			var m_poly := PackedVector2Array([
				Vector2(cx + dir_x * sz * 0.8, cy),
				Vector2(cx - dir_x * sz * 0.2, cy - sz * 0.75 + wing),
				Vector2(cx - dir_x * sz * 1.1, cy),
				Vector2(cx - dir_x * sz * 0.2, cy + sz * 0.75 - wing),
			])
			draw_colored_polygon(m_poly, Color(col.r, col.g, col.b, 0.30))

	# 1c. Persistent Floor Impact Decals (Cracks & Ink Splatters)
	for dec in decals:
		var d_a: float = 1.0 - (float(dec["age"]) / float(dec["life"]))
		var dx: float = float(dec["x"])
		var d_col: Color = dec["col"]
		if str(dec["kind"]) == "crack":
			var c_col := Color(0.05, 0.08, 0.14, 0.72 * d_a)
			draw_line(Vector2(dx - 38.0, Fighter.FLOOR_Y + 4.0), Vector2(dx, Fighter.FLOOR_Y - 2.0), c_col, 3.5, true)
			draw_line(Vector2(dx, Fighter.FLOOR_Y - 2.0), Vector2(dx + 42.0, Fighter.FLOOR_Y + 5.0), c_col, 3.5, true)
			draw_line(Vector2(dx - 16.0, Fighter.FLOOR_Y + 2.0), Vector2(dx - 28.0, Fighter.FLOOR_Y + 14.0), c_col, 2.2, true)
			draw_line(Vector2(dx + 14.0, Fighter.FLOOR_Y + 2.0), Vector2(dx + 26.0, Fighter.FLOOR_Y + 15.0), c_col, 2.2, true)
		else:
			draw_set_transform(Vector2(dx, Fighter.FLOOR_Y + 3.0), 0.0, Vector2(1.4, 0.35))
			draw_circle(Vector2.ZERO, 32.0, Color(d_col.r, d_col.g, d_col.b, 0.65 * d_a))
			draw_circle(Vector2(22.0, 6.0), 12.0, Color(d_col.r, d_col.g, d_col.b, 0.50 * d_a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 1d. Swaying Edge Seaweed Kelp (bends strongly during Abyssal Trench currents)
	var aa: bool = not _is_web
	var kelp_surge: float = 0.0
	if str(interactive_state.get("type", "")) == "current":
		var cst_k: String = str(interactive_state.get("state", "idle"))
		if cst_k == "telegraph":
			kelp_surge = float(interactive_state.get("dir", 1)) * 14.0
		elif cst_k == "active":
			kelp_surge = float(interactive_state.get("dir", 1)) * 34.0
	for kp in kelp_strands:
		var kx: float = float(kp["x"]) - px * 0.40
		var kh: float = float(kp["h"])
		var sw: float = sin(time * 2.4 + float(kp["phase"])) * 16.0 + kelp_surge
		var k_col: Color = kp["col"]
		var base := Vector2(kx, Fighter.FLOOR_Y + 8.0)
		var mid := Vector2(kx + sw * 0.5, Fighter.FLOOR_Y - kh * 0.5)
		var top := Vector2(kx + sw, Fighter.FLOOR_Y - kh)
		draw_line(base, mid, Color(k_col.r, k_col.g, k_col.b, 0.42), 11.0, aa)
		draw_line(mid, top, Color(k_col.r, k_col.g, k_col.b, 0.36), 6.5, aa)

	# 1e. Physical Painted Arena Walls, Signature Interactive Stage Props & Ink Veils
	_draw_transition_visual(aa)
	_draw_arena_walls(aa)
	_draw_interactive_stage_elements(aa)
	_draw_wall_crumbs(aa)
	_draw_ink_veil_backdrops(aa)

	# 2. Ambient underwater volumetric bubbles rising across the stage (1 textured quad each!)
	for em in _embers:
		var ex: float = float(em["x"]) - px * 0.18 + sin(time * 2.5 + float(em["p"])) * 14.0
		var ey: float = float(em["y"])
		var er: float = float(em["r"])
		var ecol: Color = Color("#fb7185") if boss_phase2_active else Color("#fbbf24")
		if GameState.tex_glow != null:
			var gr: float = er * 2.6
			draw_texture_rect(GameState.tex_glow, Rect2(ex - gr, ey - gr, gr * 2.0, gr * 2.0), false, Color(ecol.r, ecol.g, ecol.b, 0.72 if boss_phase2_active else 0.55))
		else:
			draw_circle(Vector2(ex, ey), er * 2.1, Color(ecol.r, ecol.g, ecol.b, 0.20))
			draw_circle(Vector2(ex, ey), er, Color(1.0, 0.88, 0.55, 0.72 if boss_phase2_active else 0.45))
	for b in bubbles:
		var bx: float = float(b["x"]) + sin(time * 2.2 + float(b["phase"])) * 10.0
		var by: float = float(b["y"])
		var br: float = float(b["r"])
		if GameState.tex_bubble != null:
			draw_texture_rect(GameState.tex_bubble, Rect2(bx - br, by - br, br * 2.0, br * 2.0), false, Color(0.92, 0.99, 1.0, 0.78))
		else:
			draw_circle(Vector2(bx, by), br, Color(0.75, 0.96, 1.0, 0.18))
			draw_arc(Vector2(bx, by), br, 0.0, TAU, 14, Color(0.88, 0.99, 1.0, 0.44), 1.5, true)
			draw_circle(Vector2(bx - br * 0.3, by - br * 0.3), br * 0.26, Color(1.0, 1.0, 1.0, 0.65))

	# 3. Dramatic anime radial speed-lines backdrop during 8-Arm Super!
	if super_flash_alpha > 0.01:
		draw_rect(Rect2(-360.0, -120.0, 2000.0, 980.0), Color(0.01, 0.02, 0.08, super_flash_alpha * 0.85))
		var center := Vector2(640.0, 360.0)
		for i in range(24):
			var a: float = float(i) * (TAU / 24.0) + time * 3.0
			var p1 := center + Vector2(cos(a), sin(a)) * 160.0
			var p2 := center + Vector2(cos(a), sin(a)) * 820.0
			var w: float = 7.0 if i % 2 == 0 else 3.5
			draw_line(p1, p2, Color(super_flash_color.r, super_flash_color.g, super_flash_color.b, super_flash_alpha * 0.65), w, true)


func _draw_arena_walls(aa: bool) -> void:
	if transition_state.get("active", false) and float(transition_state.get("prog", 0.0)) > 0.22 and float(transition_state.get("prog", 0.0)) < 0.78:
		return
	var wall_fill := Color("#162833")
	match stage_id:
		GameState.StageId.CORAL_REEF: wall_fill = Color("#243b45")
		GameState.StageId.SUNKEN_TEMPLE: wall_fill = Color("#13313d")
		GameState.StageId.ABYSSAL_TRENCH: wall_fill = Color("#0c1428")
		GameState.StageId.KRAKEN_THRONE: wall_fill = Color("#130d24")

	var draw_h: float = 612.0
	var y_top: float = Fighter.FLOOR_Y + 18.0 - draw_h
	var draw_w: float = 212.0
	if wall_tex != null and wall_tex.get_height() > 0:
		draw_w = draw_h * (float(wall_tex.get_width()) / float(wall_tex.get_height()))

	for side_idx in range(2):
		if wall_hidden[side_idx]:
			continue
		var dmg: int = wall_cracks_left if side_idx == 0 else wall_cracks_right
		var warn: float = wall_near_warn[side_idx]
		var shk_x: float = sin(time * 58.0) * wall_shake[side_idx] if wall_shake[side_idx] > 0.1 else 0.0
		if dmg > 0 and warn > 0.1:
			shk_x += sin(time * 34.0) * 1.8 * warn

		var inner_x: float = (Fighter.LEFT_WALL - 4.0) if side_idx == 0 else (Fighter.RIGHT_WALL + 4.0)
		var x_sh: float = inner_x + shk_x
		var dir_in: float = 1.0 if side_idx == 0 else -1.0

		# Grounded contact shadow under wall base
		draw_set_transform(Vector2(x_sh - dir_in * 78.0, Fighter.FLOOR_Y + 12.0), 0.0, Vector2(2.6, 0.34))
		draw_circle(Vector2.ZERO, 48.0, Color(0.0, 0.02, 0.06, 0.44))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if side_idx == 0:
			var left_ext_w: float = maxf(0.0, (x_sh - draw_w) + 520.0)
			if left_ext_w > 1.0:
				draw_rect(Rect2(-520.0, y_top - 40.0, left_ext_w + 18.0, draw_h + 180.0), wall_fill)
			if wall_tex != null:
				draw_texture_rect(wall_tex, Rect2(x_sh - draw_w, y_top, draw_w, draw_h), false)
		else:
			var right_start: float = x_sh + draw_w - 14.0
			draw_rect(Rect2(right_start, y_top - 40.0, 620.0, draw_h + 180.0), wall_fill)
			if wall_tex != null:
				draw_set_transform(Vector2(x_sh, 0.0), 0.0, Vector2(-1.0, 1.0))
				draw_texture_rect(wall_tex, Rect2(-draw_w, y_top, draw_w, draw_h), false)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Wall crack fracture fissures etched onto the physical wall surface!
		if dmg > 0:
			var pulse: float = 0.65 + 0.35 * sin(time * (12.0 if warn > 0.15 else 7.0))
			var crack_a: float = clampf(0.75 + warn * 0.25, 0.0, 1.0) * pulse
			var f_x: float = x_sh - dir_in * 14.0
			if GameState.tex_glow != null and warn > 0.05:
				draw_texture_rect(GameState.tex_glow, Rect2(f_x - 75.0, 250.0, 150.0, 260.0), false, Color(1.0, 0.72, 0.22, 0.28 * warn * pulse))
			var pts := PackedVector2Array([
				Vector2(f_x - dir_in * 8.0, 195.0),
				Vector2(f_x - dir_in * 38.0, 268.0),
				Vector2(f_x - dir_in * 10.0, 342.0),
				Vector2(f_x - dir_in * 44.0, 418.0),
				Vector2(f_x - dir_in * 14.0, 495.0),
				Vector2(f_x - dir_in * 30.0, 565.0),
			])
			draw_polyline(pts, Color(0.04, 0.02, 0.06, 0.85), 7.5, aa)
			draw_polyline(pts, Color(1.0, 0.78, 0.22, crack_a), 3.4, aa)
			for b_i in [1, 2, 3, 4]:
				var bp: Vector2 = pts[b_i]
				var spur_end: Vector2 = bp + Vector2(-dir_in * (24.0 if b_i % 2 == 0 else 36.0), -22.0 if b_i % 2 == 1 else 26.0)
				draw_line(bp, spur_end, Color(0.04, 0.02, 0.06, 0.80), 5.2, aa)
				draw_line(bp, spur_end, Color(0.45, 0.96, 1.0, crack_a * 0.95), 2.2, aa)


func _draw_wall_crumbs(aa: bool) -> void:
	for wc in wall_crumbs:
		var t: float = clampf(float(wc["age"]) / float(wc["life"]), 0.0, 1.0)
		var a: float = 1.0 - t
		var pos := Vector2(wc["pos"])
		var r: float = float(wc["r"])
		var c: Color = wc["col"]
		var poly := PackedVector2Array([
			pos + Vector2(-r, -r * 0.5),
			pos + Vector2(r * 0.8, -r * 0.8),
			pos + Vector2(r, r * 0.6),
			pos + Vector2(-r * 0.6, r),
		])
		draw_colored_polygon(poly, Color(c.r, c.g, c.b, a))
		draw_polyline(poly, Color(0.05, 0.06, 0.10, a * 0.85), 1.6, aa)


func _draw_transition_visual(aa: bool) -> void:
	if not bool(transition_state.get("active", false)):
		return
	var prog: float = clampf(float(transition_state.get("prog", 0.0)), 0.0, 1.0)
	if prog < 0.14 or prog > 0.90:
		return
	var dir_x: float = float(transition_state.get("dir", 1.0))
	var tun_a: float = sin(clampf((prog - 0.14) / 0.76, 0.0, 1.0) * PI)
	draw_rect(Rect2(-480.0, -140.0, 2240.0, 1020.0), Color(0.03, 0.16, 0.28, 0.72 * tun_a))
	var acc: Color = transition_state.get("col", Color("#38bdf8"))
	for i in range(18):
		var sy: float = 40.0 + float(i) * 36.0
		var spd: float = 1800.0 + float(i % 4) * 420.0
		var sx: float = fmod(time * spd * (-dir_x) + float(i) * 290.0 + 4800.0, 1960.0) - 340.0
		var len_s: float = 190.0 + float(i % 3) * 95.0
		var col_s := Color(0.88, 0.98, 1.0, 0.42 * tun_a) if i % 2 == 0 else Color(acc.r, acc.g, acc.b, 0.48 * tun_a)
		draw_line(Vector2(sx - len_s * 0.5, sy), Vector2(sx + len_s * 0.5, sy), col_s, 4.0 + float(i % 3) * 2.0, aa)


func _draw_interactive_stage_elements(aa: bool) -> void:
	if interactive_state.is_empty():
		return
	var st_type: String = str(interactive_state.get("type", ""))
	if st_type == "vents":
		for vent in interactive_state.get("items", []):
			var vx: float = float(vent.get("x", 0.0))
			var vst: String = str(vent.get("state", "idle"))
			var jit_x: float = sin(time * 42.0) * 2.4 if vst == "telegraph" else 0.0
			# Soft warm ground shadow beneath vent mound
			draw_set_transform(Vector2(vx, Fighter.FLOOR_Y + 8.0), 0.0, Vector2(2.3, 0.35))
			draw_circle(Vector2.ZERO, 40.0, Color(0.02, 0.08, 0.14, 0.38))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if prop_vent_tex != null:
				draw_texture_rect(prop_vent_tex, Rect2(vx - 88.0 + jit_x, Fighter.FLOOR_Y - 38.0, 176.0, 50.0), false)
			else:
				draw_circle(Vector2(vx, Fighter.FLOOR_Y - 6.0), 28.0, Color("#0f4c5c"))
			if vst == "telegraph":
				var tp: float = 0.55 + 0.45 * sin(time * 18.0)
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(vx - 54.0, Fighter.FLOOR_Y - 58.0, 108.0, 52.0), false, Color(0.22, 0.96, 1.0, 0.58 * tp))
				for k in range(5):
					var by: float = Fighter.FLOOR_Y - 24.0 - fmod(time * 105.0 + float(k) * 22.0, 98.0)
					var br: float = 5.5 + float(k % 2) * 2.5
					var bx: float = vx + sin(time * 9.0 + float(k) * 1.4) * 12.0
					if GameState.tex_bubble != null:
						draw_texture_rect(GameState.tex_bubble, Rect2(bx - br, by - br, br * 2.0, br * 2.0), false, Color(0.85, 0.99, 1.0, 0.85))
					else:
						draw_circle(Vector2(bx, by), br, Color(0.75, 0.98, 1.0, 0.72))
			elif vst == "active":
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(vx - 82.0, Fighter.FLOOR_Y - 224.0, 164.0, 224.0), false, Color(0.18, 0.90, 1.0, 0.48))
				# Dual layered wavy pressurized hydro-plume!
				var outer_pts := PackedVector2Array()
				var core_pts := PackedVector2Array()
				var segs: int = 8
				outer_pts.resize(segs * 2)
				core_pts.resize(segs * 2)
				for s_i in range(segs):
					var t_y: float = float(s_i) / float(segs - 1)
					var py: float = Fighter.FLOOR_Y - 24.0 - t_y * 195.0
					var wob: float = sin(time * 22.0 - t_y * 6.0) * (5.0 + t_y * 8.0)
					var half_w: float = lerpf(24.0, 38.0, t_y) + sin(time * 18.0 + t_y * 4.0) * 4.0
					outer_pts[s_i] = Vector2(vx + wob - half_w, py)
					outer_pts[segs * 2 - 1 - s_i] = Vector2(vx + wob + half_w, py)
					core_pts[s_i] = Vector2(vx + wob - half_w * 0.42, py)
					core_pts[segs * 2 - 1 - s_i] = Vector2(vx + wob + half_w * 0.42, py)
				draw_colored_polygon(outer_pts, Color(0.26, 0.92, 1.0, 0.44))
				draw_colored_polygon(core_pts, Color(0.88, 0.99, 1.0, 0.65))
				for b_i in range(8):
					var bt: float = fmod(time * 2.2 + float(b_i) * 0.14, 1.0)
					var ry: float = Fighter.FLOOR_Y - 22.0 - bt * 205.0
					var rx: float = vx + sin(float(b_i) * 2.3 + time * 14.0) * lerpf(18.0, 34.0, bt)
					var brad: float = lerpf(9.0, 13.0, bt) * (1.0 - bt * 0.3)
					if GameState.tex_bubble != null:
						draw_texture_rect(GameState.tex_bubble, Rect2(rx - brad, ry - brad, brad * 2.0, brad * 2.0), false, Color(0.95, 1.0, 1.0, 0.88 * (1.0 - bt * 0.5)))
					else:
						draw_circle(Vector2(rx, ry), brad, Color(0.92, 0.99, 1.0, 0.78))
	elif st_type == "pillars":
		for pil in interactive_state.get("items", []):
			var px_i: float = float(pil.get("x", 0.0))
			var php: int = int(pil.get("hp", 0))
			var hit_cd_v: float = float(pil.get("hit_cd", 0.0))
			var p_shk: float = sin(time * 62.0) * 4.5 if hit_cd_v > 0.12 else 0.0
			draw_set_transform(Vector2(px_i, Fighter.FLOOR_Y + 9.0), 0.0, Vector2(1.75, 0.32))
			draw_circle(Vector2.ZERO, 34.0, Color(0.01, 0.04, 0.09, 0.46))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if php <= 0:
				if prop_stump_tex != null:
					draw_texture_rect(prop_stump_tex, Rect2(px_i - 44.0 + p_shk, Fighter.FLOOR_Y - 122.0, 88.0, 131.0), false)
			else:
				var pw: float = 82.0
				var ph: float = 252.0
				if prop_pillar_tex != null:
					draw_texture_rect(prop_pillar_tex, Rect2(px_i - pw * 0.5 + p_shk, Fighter.FLOOR_Y - ph + 9.0, pw, ph), false)
				if php == 1:
					var crk := PackedVector2Array([
						Vector2(px_i - 22.0 + p_shk, Fighter.FLOOR_Y - 175.0),
						Vector2(px_i + 10.0 + p_shk, Fighter.FLOOR_Y - 132.0),
						Vector2(px_i - 14.0 + p_shk, Fighter.FLOOR_Y - 88.0),
						Vector2(px_i + 20.0 + p_shk, Fighter.FLOOR_Y - 46.0),
					])
					draw_polyline(crk, Color(0.05, 0.04, 0.08, 0.90), 6.5, aa)
					draw_polyline(crk, Color("#fbbf24"), 2.8, aa)
	elif st_type == "current":
		var cst: String = str(interactive_state.get("state", "idle"))
		var cdir: float = float(interactive_state.get("dir", 1))
		if cst == "telegraph" or cst == "active":
			var is_act: bool = (cst == "active")
			var a_c: float = 0.42 if is_act else (0.18 + 0.14 * sin(time * 9.0))
			var spd_c: float = 420.0 if is_act else 140.0
			# Undulating sinusoidal organic underwater current ribbons + drifting plankton streaks
			for row_i in range(5):
				var base_y: float = 225.0 + float(row_i) * 72.0
				var travel: float = fmod(time * spd_c * cdir + float(row_i) * 290.0 + 3600.0, 1680.0) - 200.0
				var rib_pts := PackedVector2Array()
				rib_pts.resize(12)
				for k in range(12):
					var tk: float = float(k) / 11.0
					var rx: float = travel + (tk - 0.5) * 230.0 * cdir
					var ry: float = base_y + sin(time * 6.0 + float(row_i) * 1.3 + tk * 5.0) * 14.0
					rib_pts[k] = Vector2(rx, ry)
				draw_polyline(rib_pts, Color(0.24, 0.86, 1.0, a_c * 0.72), 8.0 if is_act else 4.0, aa)
				draw_polyline(rib_pts, Color(0.88, 0.99, 1.0, a_c * 0.95), 2.8 if is_act else 1.5, aa)
			var streak_n: int = 16 if is_act else 8
			for s_i in range(streak_n):
				var sy: float = 195.0 + fmod(float(s_i) * 63.0, 360.0)
				var sx: float = fmod(time * (spd_c * 1.25) * cdir + float(s_i) * 195.0 + 4200.0, 1620.0) - 180.0
				var slen: float = 34.0 if is_act else 18.0
				draw_line(Vector2(sx, sy), Vector2(sx + cdir * slen, sy), Color(0.75, 0.98, 1.0, a_c * 0.85), 2.4, aa)
				if GameState.tex_bubble != null and s_i % 2 == 0:
					draw_texture_rect(GameState.tex_bubble, Rect2(sx + cdir * slen - 4.0, sy - 4.0, 8.0, 8.0), false, Color(0.9, 1.0, 1.0, a_c * 0.9))
	elif st_type == "crystals":
		for cry in interactive_state.get("items", []):
			var cx: float = float(cry.get("x", 0.0))
			var ready_c: bool = bool(cry.get("ready", true))
			var hover_bob: float = sin(time * 3.6 + cx * 0.01) * 5.0
			draw_set_transform(Vector2(cx, Fighter.FLOOR_Y + 9.0), 0.0, Vector2(1.9, 0.34))
			draw_circle(Vector2.ZERO, 34.0, Color(0.02, 0.01, 0.08, 0.48))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var cw: float = 104.0
			var ch: float = 196.0
			var draw_rect_c := Rect2(cx - cw * 0.5, Fighter.FLOOR_Y - ch + 12.0 + (hover_bob if ready_c else 0.0), cw, ch)
			if ready_c:
				var gp: float = 0.68 + 0.32 * sin(time * 6.5)
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(cx - 72.0, Fighter.FLOOR_Y - 196.0 + hover_bob, 144.0, 144.0), false, Color(0.76, 0.38, 1.0, 0.54 * gp))
				if prop_crystal_tex != null:
					draw_texture_rect(prop_crystal_tex, draw_rect_c, false)
				var spark_p: float = sin(time * 16.0 + cx)
				if spark_p > 0.25:
					draw_arc(Vector2(cx, Fighter.FLOOR_Y - 134.0 + hover_bob), 34.0, time * 4.0, time * 4.0 + 1.4, 8 if _is_web else 12, Color("#fde047"), 2.2, aa)
			else:
				if prop_crystal_tex != null:
					draw_texture_rect(prop_crystal_tex, Rect2(cx - cw * 0.5, Fighter.FLOOR_Y - ch + 12.0, cw, ch), false, Color(0.45, 0.45, 0.55, 0.40))
				var rec: float = clampf(float(cry.get("recharge", 0.0)) / 8.0, 0.0, 1.0)
				draw_arc(Vector2(cx, Fighter.FLOOR_Y - 42.0), 22.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - rec), 14, Color("#c084fc"), 3.0, aa)


func _draw_ink_veil_backdrops(aa: bool) -> void:
	for v in ink_veils:
		var pos: Vector2 = Vector2(v.get("pos", Vector2.ZERO))
		var rad: float = float(v.get("radius", 138.0))
		var age: float = float(v.get("age", 0.0))
		var dur: float = maxf(0.1, float(v.get("duration", 2.6)))
		var fade: float = minf(1.0, age / 0.18) * (1.0 if age < dur - 0.35 else maxf(0.0, (dur - age) / 0.35))
		var own_idx: int = int(v.get("owner_idx", 0))
		var rim_c: Color = Color("#38bdf8") if own_idx == 0 else Color("#e879f9")
		var base_c: Color = v.get("ink_col", Color("#1b1336"))
		var acc_c: Color = v.get("accent_col", rim_c).lerp(rim_c, 0.45)
		for p_i in range(6):
			var ang: float = float(p_i) * (TAU / 6.0) + time * 0.85
			var dist_p: float = rad * (0.28 + 0.14 * sin(time * 2.1 + float(p_i)))
			var puff_pos: Vector2 = pos + Vector2(cos(ang) * dist_p, sin(ang) * dist_p * 0.65)
			var puff_r: float = rad * (0.58 if p_i % 2 == 0 else 0.46)
			if GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(puff_pos.x - puff_r, puff_pos.y - puff_r, puff_r * 2.0, puff_r * 2.0), false, Color(base_c.r, base_c.g, base_c.b, 0.68 * fade))
			else:
				draw_circle(puff_pos, puff_r * 0.72, Color(base_c.r, base_c.g, base_c.b, 0.44 * fade))
		draw_arc(pos, rad * 0.92, time * 1.9, time * 1.9 + PI * 1.15, 16 if _is_web else 22, Color(acc_c.r, acc_c.g, acc_c.b, 0.44 * fade), 3.0, aa)
		draw_arc(pos, rad * 0.74, -time * 2.4, -time * 2.4 + PI * 0.85, 14 if _is_web else 20, Color(acc_c.r, acc_c.g, acc_c.b, 0.32 * fade), 2.2, aa)
