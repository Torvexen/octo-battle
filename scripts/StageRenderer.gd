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
var interactive_state: Dictionary = {}
var ink_veils: Array[Dictionary] = []


func set_wall_cracks(left_dmg: int, right_dmg: int) -> void:
	wall_cracks_left = left_dmg
	wall_cracks_right = right_dmg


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
	interactive_state = {}
	ink_veils = []
	var bg_paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
	]
	bg_tex = GameState.load_texture(bg_paths[clampi(stage_id, 0, bg_paths.size() - 1)])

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

	# 1d. Swaying Edge Seaweed Kelp (Foreground Parallax)
	var aa: bool = not _is_web
	for kp in kelp_strands:
		var kx: float = float(kp["x"]) - px * 0.40
		var kh: float = float(kp["h"])
		var sw: float = sin(time * 2.4 + float(kp["phase"])) * 16.0
		var k_col: Color = kp["col"]
		var base := Vector2(kx, Fighter.FLOOR_Y + 8.0)
		var mid := Vector2(kx + sw * 0.5, Fighter.FLOOR_Y - kh * 0.5)
		var top := Vector2(kx + sw, Fighter.FLOOR_Y - kh)
		draw_line(base, mid, Color(k_col.r, k_col.g, k_col.b, 0.42), 11.0, aa)
		draw_line(mid, top, Color(k_col.r, k_col.g, k_col.b, 0.36), 6.5, aa)

	# 1e. Signature Interactive Stage Elements & Wall Crack Indicators
	_draw_interactive_stage_elements(aa)
	_draw_wall_cracks(aa)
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


func _draw_wall_cracks(aa: bool) -> void:
	for side_idx in range(2):
		var dmg: int = wall_cracks_left if side_idx == 0 else wall_cracks_right
		if dmg <= 0:
			continue
		var wx: float = (Fighter.LEFT_WALL - 14.0) if side_idx == 0 else (Fighter.RIGHT_WALL + 14.0)
		var dir_in: float = 1.0 if side_idx == 0 else -1.0
		var pulse: float = 0.68 + 0.32 * sin(time * 8.0)
		var glow_col := Color(0.22, 0.92, 1.0, 0.48 * pulse)
		var crack_col := Color(1.0, 0.85, 0.35, 0.92 * pulse)
		var pts := PackedVector2Array([
			Vector2(wx, 210.0),
			Vector2(wx + dir_in * 24.0, 275.0),
			Vector2(wx + dir_in * 6.0, 345.0),
			Vector2(wx + dir_in * 28.0, 420.0),
			Vector2(wx + dir_in * 10.0, 495.0),
			Vector2(wx, 565.0),
		])
		draw_polyline(pts, glow_col, 9.0, aa)
		draw_polyline(pts, crack_col, 3.2, aa)
		for b_idx in [1, 3]:
			var bp: Vector2 = pts[b_idx]
			draw_line(bp, bp + Vector2(dir_in * 26.0, -28.0 if b_idx == 1 else 26.0), crack_col, 2.4, aa)


func _draw_interactive_stage_elements(aa: bool) -> void:
	if interactive_state.is_empty():
		return
	var st_type: String = str(interactive_state.get("type", ""))
	if st_type == "vents":
		for vent in interactive_state.get("items", []):
			var vx: float = float(vent.get("x", 0.0))
			var vst: String = str(vent.get("state", "idle"))
			var mound := PackedVector2Array([
				Vector2(vx - 34.0, Fighter.FLOOR_Y + 6.0),
				Vector2(vx - 18.0, Fighter.FLOOR_Y - 14.0),
				Vector2(vx + 18.0, Fighter.FLOOR_Y - 14.0),
				Vector2(vx + 34.0, Fighter.FLOOR_Y + 6.0),
			])
			draw_colored_polygon(mound, Color("#0f4c5c"))
			draw_polyline(mound, Color("#2dd4bf"), 2.2, aa)
			if vst == "telegraph":
				var tp: float = 0.55 + 0.45 * sin(time * 18.0)
				draw_line(Vector2(vx - 22.0, Fighter.FLOOR_Y - 16.0), Vector2(vx + 22.0, Fighter.FLOOR_Y - 16.0), Color(0.35, 0.96, 1.0, tp), 4.0, aa)
				for k in range(4):
					var by: float = Fighter.FLOOR_Y - 26.0 - fmod(time * 95.0 + float(k) * 28.0, 95.0)
					draw_circle(Vector2(vx + sin(time * 9.0 + float(k)) * 10.0, by), 5.0, Color(0.75, 0.98, 1.0, 0.72))
			elif vst == "active":
				var col_poly := PackedVector2Array([
					Vector2(vx - 26.0, Fighter.FLOOR_Y - 10.0),
					Vector2(vx - 36.0, Fighter.FLOOR_Y - 210.0),
					Vector2(vx + 36.0, Fighter.FLOOR_Y - 210.0),
					Vector2(vx + 26.0, Fighter.FLOOR_Y - 10.0),
				])
				draw_colored_polygon(col_poly, Color(0.22, 0.88, 1.0, 0.32))
				draw_line(Vector2(vx, Fighter.FLOOR_Y - 12.0), Vector2(vx, Fighter.FLOOR_Y - 208.0), Color(0.85, 0.99, 1.0, 0.65), 10.0, aa)
				for b_i in range(6):
					var ry: float = Fighter.FLOOR_Y - 20.0 - fmod(time * 260.0 + float(b_i) * 34.0, 190.0)
					var rx: float = vx + sin(float(b_i) * 2.1 + time * 12.0) * 18.0
					draw_circle(Vector2(rx, ry), 7.5, Color(0.92, 0.99, 1.0, 0.75))
	elif st_type == "pillars":
		for pil in interactive_state.get("items", []):
			var px_i: float = float(pil.get("x", 0.0))
			var php: int = int(pil.get("hp", 0))
			if php <= 0:
				var stump := PackedVector2Array([
					Vector2(px_i - 28.0, Fighter.FLOOR_Y + 4.0),
					Vector2(px_i - 24.0, Fighter.FLOOR_Y - 24.0),
					Vector2(px_i - 6.0, Fighter.FLOOR_Y - 32.0),
					Vector2(px_i + 12.0, Fighter.FLOOR_Y - 20.0),
					Vector2(px_i + 28.0, Fighter.FLOOR_Y + 4.0),
				])
				draw_colored_polygon(stump, Color("#1e3a4c"))
				draw_polyline(stump, Color("#0f172a"), 2.2, aa)
			else:
				var col_r := Rect2(px_i - 22.0, Fighter.FLOOR_Y - 184.0, 44.0, 188.0)
				draw_rect(col_r, Color("#244c63"))
				draw_rect(Rect2(px_i - 28.0, Fighter.FLOOR_Y - 190.0, 56.0, 14.0), Color("#346985"))
				draw_rect(Rect2(px_i - 28.0, Fighter.FLOOR_Y - 8.0, 56.0, 12.0), Color("#183647"))
				draw_rect(col_r, Color("#0d2230"), false, 2.4)
				draw_line(Vector2(px_i, Fighter.FLOOR_Y - 165.0), Vector2(px_i, Fighter.FLOOR_Y - 28.0), Color(0.20, 0.94, 0.86, 0.65), 3.0, aa)
				if php == 1:
					var crk := PackedVector2Array([
						Vector2(px_i - 20.0, Fighter.FLOOR_Y - 135.0),
						Vector2(px_i + 8.0, Fighter.FLOOR_Y - 102.0),
						Vector2(px_i - 12.0, Fighter.FLOOR_Y - 68.0),
						Vector2(px_i + 18.0, Fighter.FLOOR_Y - 38.0),
					])
					draw_polyline(crk, Color("#fbbf24"), 3.2, aa)
	elif st_type == "current":
		var cst: String = str(interactive_state.get("state", "idle"))
		var cdir: float = float(interactive_state.get("dir", 1))
		if cst == "telegraph" or cst == "active":
			var is_act: bool = (cst == "active")
			var a_c: float = (0.38 if is_act else (0.16 + 0.14 * sin(time * 10.0)))
			var rib_col := Color(0.28, 0.88, 1.0, a_c) if is_act else Color(0.45, 0.82, 1.0, a_c)
			var spd_c: float = 340.0 if is_act else 110.0
			for row_i in range(4):
				var ry: float = 250.0 + float(row_i) * 78.0
				var travel: float = fmod(time * spd_c * cdir + float(row_i) * 260.0 + 2400.0, 1440.0) - 80.0
				draw_line(Vector2(travel - cdir * 85.0, ry), Vector2(travel + cdir * 85.0, ry), rib_col, 4.5 if is_act else 2.5, aa)
				var chev := PackedVector2Array([
					Vector2(travel + cdir * 68.0, ry - 11.0),
					Vector2(travel + cdir * 88.0, ry),
					Vector2(travel + cdir * 68.0, ry + 11.0),
				])
				draw_polyline(chev, Color(0.85, 0.99, 1.0, a_c * 1.4), 3.0, aa)
	elif st_type == "crystals":
		for cry in interactive_state.get("items", []):
			var cx: float = float(cry.get("x", 0.0))
			var ready_c: bool = bool(cry.get("ready", true))
			var hover_y: float = Fighter.FLOOR_Y - 76.0 + sin(time * 3.6 + cx * 0.01) * 8.0
			var ped := PackedVector2Array([
				Vector2(cx - 24.0, Fighter.FLOOR_Y + 4.0),
				Vector2(cx - 14.0, Fighter.FLOOR_Y - 14.0),
				Vector2(cx + 14.0, Fighter.FLOOR_Y - 14.0),
				Vector2(cx + 24.0, Fighter.FLOOR_Y + 4.0),
			])
			draw_colored_polygon(ped, Color("#241242"))
			draw_polyline(ped, Color("#7e22ce"), 2.0, aa)
			if ready_c:
				var gp: float = 0.65 + 0.35 * sin(time * 7.0)
				draw_circle(Vector2(cx, hover_y), 32.0, Color(0.68, 0.32, 1.0, 0.22 * gp))
				draw_arc(Vector2(cx, hover_y), 28.0, time * 2.5, time * 2.5 + PI * 1.3, 12 if _is_web else 18, Color("#fbbf24"), 2.4, aa)
				GameState.draw_beveled_crystal(self, Vector2(cx, hover_y + 24.0), Vector2(cx, hover_y - 28.0), 15.0, Color("#c084fc"), Color("#581c87"), Color("#fde047"), 2.0, aa)
			else:
				var rec: float = clampf(float(cry.get("recharge", 0.0)) / 8.0, 0.0, 1.0)
				draw_arc(Vector2(cx, hover_y), 18.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - rec), 12, Color("#64748b"), 2.2, aa)


func _draw_ink_veil_backdrops(aa: bool) -> void:
	for v in ink_veils:
		var pos: Vector2 = Vector2(v.get("pos", Vector2.ZERO))
		var rad: float = float(v.get("radius", 138.0))
		var age: float = float(v.get("age", 0.0))
		var dur: float = maxf(0.1, float(v.get("duration", 2.6)))
		var fade: float = minf(1.0, age / 0.18) * (1.0 if age < dur - 0.35 else maxf(0.0, (dur - age) / 0.35))
		var base_c: Color = v.get("ink_col", Color("#1b1336"))
		var acc_c: Color = v.get("accent_col", Color("#2ec4b6"))
		draw_circle(pos, rad * 0.96, Color(base_c.r, base_c.g, base_c.b, 0.42 * fade))
		draw_circle(pos + Vector2(sin(time * 3.0) * 14.0, -14.0), rad * 0.64, Color(base_c.r, base_c.g, base_c.b, 0.52 * fade))
		draw_arc(pos, rad * 0.88, time * 2.2, time * 2.2 + PI * 1.25, 16 if _is_web else 22, Color(acc_c.r, acc_c.g, acc_c.b, 0.48 * fade), 3.0, aa)
