class_name StageRenderer
extends Node2D
## Renders high-res painted underwater arenas layered with a live GLSL Underwater Caustics shader,
## cracked/destructible boundary walls, interactive stage props, rising bubbles, floor decals, and Wall-Break tunnels.

var stage_id: int = GameState.StageId.CORAL_REEF
var bg_tex: Texture2D = null
var caustics_rect: ColorRect = null
var time: float = 0.0
var cam_x: float = 640.0
var cam_y: float = 360.0
var diorama: StageDiorama = null
var bubbles: Array[Dictionary] = []
var critters: Array[Dictionary] = []
var kelp_strands: Array[Dictionary] = []
var decals: Array[Dictionary] = []
var super_flash_alpha: float = 0.0
var super_flash_color: Color = Color("#00e5ff")
var boss_phase2_active: bool = false
var _embers: Array[Dictionary] = []
var _is_web: bool = false
var _gfx_tier: int = 2
var paused: bool = false
var wall_cracks_left: int = 0
var wall_cracks_right: int = 0
var battle_scars: Array[Dictionary] = []
var wall_shake: Array[float] = [0.0, 0.0]
var wall_hidden: Array[bool] = [false, false]
var wall_near_warn: Array[float] = [0.0, 0.0]
var wall_crumbs: Array[Dictionary] = []
var _crumb_accum: float = 0.0
var transition_state: Dictionary = {}
var interactive_state: Dictionary = {}
var ink_veils: Array[Dictionary] = []

var wall_tex: Texture2D = null
var wall_cracked_tex: Texture2D = null
var wall_crack_blend: Array[float] = [0.0, 0.0]
var wall_impact_flash: Array[float] = [0.0, 0.0]
var wall_impact_y: Array[float] = [380.0, 380.0]
var wall_chunks: Array[Dictionary] = []
var wall_silt: Array[Dictionary] = []
var wall_shock_rings: Array[Dictionary] = []
var prop_vent_tex: Texture2D = null
var prop_pillar_tex: Texture2D = null
var prop_pillar_cracked_tex: Texture2D = null
var prop_stump_tex: Texture2D = null
var prop_crystal_tex: Texture2D = null
var ko_flash_timer: float = 0.0
var ko_flash_dur: float = 0.46
var ko_flash_pos: Vector2 = Vector2(640.0, 360.0)
var ko_flash_color: Color = Color("#ffd166")
var climax_heat: float = 0.0
var _giant_sil: Dictionary = {}
var _fg_motes: Array[Dictionary] = []


## Records a persistent floor scar that stays across all rounds of the current match (cleared only on stage swap/setup).
func add_battle_scar(x_pos: float, kind: String, col: Color, scale_mult: float = 1.0) -> void:
	var clamped_x: float = clampf(x_pos, Fighter.LEFT_WALL + 28.0, Fighter.RIGHT_WALL - 28.0)
	var pebbles: Array = []
	for _pi in range(3):
		pebbles.append({
			"ox": GameState.vrandf_range(-52.0, 52.0) * scale_mult,
			"oy": GameState.vrandf_range(-6.0, 14.0),
			"r": GameState.vrandf_range(8.0, 14.0) * scale_mult,
			"rot": GameState.vrandf_range(0.0, TAU),
		})
	battle_scars.append({
		"x": clamped_x,
		"kind": kind,
		"col": col,
		"scale": clampf(scale_mult, 0.75, 1.55),
		"rot": GameState.vrandf_range(-0.18, 0.18),
		"pebbles": pebbles,
	})
	if battle_scars.size() > 14:
		battle_scars.remove_at(0)


## Sets the current crack stage (0=intact, 1=cracked, 2=broken) for left and right arena walls.
func set_wall_cracks(left_dmg: int, right_dmg: int) -> void:
	wall_cracks_left = left_dmg
	wall_cracks_right = right_dmg
	if left_dmg == 0:
		wall_crack_blend[0] = 0.0
		wall_impact_flash[0] = 0.0
		wall_hidden[0] = false
	if right_dmg == 0:
		wall_crack_blend[1] = 0.0
		wall_impact_flash[1] = 0.0
		wall_hidden[1] = false
	if left_dmg == 0 and right_dmg == 0:
		wall_chunks.clear()
		wall_silt.clear()
		wall_shock_rings.clear()


## Triggers wall impact shake, flash, shock rings, silt, and flying masonry chunks on crack or shatter.
func trigger_wall_hit_fx(side_idx: int, shattered: bool, impact_y: float = 380.0) -> void:
	var si: int = clampi(side_idx, 0, 1)
	var imp_y: float = clampf(impact_y, 175.0, Fighter.FLOOR_Y - 35.0)
	wall_impact_y[si] = imp_y
	wall_shake[si] = 15.0 if shattered else 10.5
	wall_impact_flash[si] = 1.0
	if shattered:
		wall_hidden[si] = true

	var inner_x: float = (Fighter.LEFT_WALL - 4.0) if si == 0 else (Fighter.RIGHT_WALL + 4.0)
	var dir_in: float = 1.0 if si == 0 else -1.0
	var acc_col: Color = _get_stage_wall_accent()
	var c_col: Color = _get_stage_crumb_color()
	var s_col: Color = _get_stage_silt_color()

	wall_shock_rings.append({
		"pos": Vector2(inner_x - dir_in * 10.0, imp_y),
		"r0": 16.0 if shattered else 12.0,
		"r1": 135.0 if shattered else 88.0,
		"col": acc_col,
		"life": 0.42 if shattered else 0.30,
		"age": 0.0,
	})

	var silt_cnt: int = 10 if shattered else 5
	for _s in range(silt_cnt):
		var sy: float = GameState.vrandf_range(160.0, Fighter.FLOOR_Y - 25.0) if shattered else clampf(imp_y + GameState.vrandf_range(-65.0, 65.0), 155.0, Fighter.FLOOR_Y - 25.0)
		wall_silt.append({
			"kind": "bubble" if GameState.vrandf() < 0.30 else "silt",
			"pos": Vector2(inner_x - dir_in * GameState.vrandf_range(10.0, 48.0), sy),
			"vel": Vector2(dir_in * GameState.vrandf_range(40.0, 190.0 if shattered else 120.0), GameState.vrandf_range(-65.0, 25.0)),
			"r": GameState.vrandf_range(8.0, 16.0),
			"r_end": GameState.vrandf_range(28.0, 56.0 if shattered else 38.0),
			"col": s_col,
			"life": GameState.vrandf_range(0.55, 1.05),
			"age": 0.0,
		})

	var cnt: int = 16 if shattered else 9
	for _i in range(cnt):
		var cy_c: float = GameState.vrandf_range(175.0, 540.0) if shattered else clampf(imp_y + GameState.vrandf_range(-60.0, 60.0), 160.0, Fighter.FLOOR_Y - 20.0)
		wall_crumbs.append({
			"pos": Vector2(inner_x - dir_in * GameState.vrandf_range(12.0, 46.0), cy_c),
			"vel": Vector2((dir_in if not shattered else -dir_in) * GameState.vrandf_range(70.0, 310.0 if shattered else 170.0), GameState.vrandf_range(-210.0 if shattered else -95.0, 60.0)),
			"r": GameState.vrandf_range(4.0, 10.5 if shattered else 6.8),
			"col": c_col,
			"rot": GameState.vrandf_range(0.0, TAU),
			"rot_vel": GameState.vrandf_range(-8.0, 8.0),
			"life": GameState.vrandf_range(0.55, 1.05),
			"age": 0.0,
		})

	if shattered:
		var src_tex: Texture2D = wall_cracked_tex if wall_cracked_tex != null else wall_tex
		if src_tex != null and src_tex.get_width() > 0 and src_tex.get_height() > 0:
			var tex_w: float = float(src_tex.get_width())
			var tex_h: float = float(src_tex.get_height())
			var draw_h: float = 612.0
			var y_top: float = Fighter.FLOOR_Y + 18.0 - draw_h
			var draw_w: float = draw_h * (tex_w / tex_h)
			var cols: int = 2
			var rows: int = 4
			for ry_i in range(rows):
				var v0: float = float(ry_i) / float(rows)
				var v1: float = float(ry_i + 1) / float(rows)
				for cx_i in range(cols):
					var u0: float = float(cx_i) / float(cols)
					var u1: float = float(cx_i + 1) / float(cols)
					var src_r := Rect2(u0 * tex_w, v0 * tex_h, (u1 - u0) * tex_w, (v1 - v0) * tex_h)
					var cw: float = (u1 - u0) * draw_w
					var ch: float = (v1 - v0) * draw_h
					var center_u: float = (u0 + u1) * 0.5
					var world_cx: float = (inner_x - draw_w + center_u * draw_w) if si == 0 else (inner_x + draw_w - center_u * draw_w)
					var world_cy: float = y_top + ((v0 + v1) * 0.5) * draw_h
					var dist_y: float = absf(world_cy - imp_y)
					var dist_boost: float = lerpf(1.35, 0.72, clampf(dist_y / 320.0, 0.0, 1.0))
					var vx: float = (-dir_in) * GameState.vrandf_range(240.0, 560.0) * dist_boost
					if cx_i == 1 and (ry_i == 0 or ry_i == 3):
						vx = dir_in * GameState.vrandf_range(90.0, 210.0)
					var vy: float = clampf((world_cy - imp_y) * 1.15, -240.0, 180.0) + GameState.vrandf_range(-90.0, 40.0)
					wall_chunks.append({
						"tex": src_tex,
						"src": src_r,
						"size": Vector2(cw, ch),
						"flip_x": (si == 1),
						"pos": Vector2(world_cx, world_cy),
						"vel": Vector2(vx, vy),
						"rot": 0.0,
						"rot_vel": (-dir_in) * GameState.vrandf_range(1.8, 5.2) * (1.0 if ry_i % 2 == 0 else -1.0),
						"life": GameState.vrandf_range(0.65, 0.95),
						"age": 0.0,
					})


## Triggers KO slow-mo radial impact ring and flash accent around the finishing strike point.
func trigger_ko_finish(world_pos: Vector2, accent: Color) -> void:
	ko_flash_timer = ko_flash_dur
	ko_flash_pos = world_pos
	ko_flash_color = accent


## Spawns crumbling stone chunks and shockwave rings when a Sunken Temple pillar breaks.
func trigger_pillar_shatter_fx(px_i: float) -> void:
	var c_col := Color("#bae6fd")
	var s_col := Color("#94c5cc")
	var mid_y: float = Fighter.FLOOR_Y - 115.0
	wall_shock_rings.append({
		"pos": Vector2(px_i, mid_y),
		"r0": 16.0,
		"r1": 115.0,
		"col": Color("#22d3ee"),
		"life": 0.36,
		"age": 0.0,
	})
	for _s in range(8):
		wall_silt.append({
			"kind": "bubble" if GameState.vrandf() < 0.35 else "silt",
			"pos": Vector2(px_i + GameState.vrandf_range(-28.0, 28.0), GameState.vrandf_range(Fighter.FLOOR_Y - 220.0, Fighter.FLOOR_Y - 25.0)),
			"vel": Vector2(GameState.vrandf_range(-130.0, 130.0), GameState.vrandf_range(-90.0, 20.0)),
			"r": GameState.vrandf_range(8.0, 15.0),
			"r_end": GameState.vrandf_range(26.0, 48.0),
			"col": s_col,
			"life": GameState.vrandf_range(0.55, 0.95),
			"age": 0.0,
		})
	for _c in range(10):
		wall_crumbs.append({
			"pos": Vector2(px_i + GameState.vrandf_range(-26.0, 26.0), GameState.vrandf_range(Fighter.FLOOR_Y - 210.0, Fighter.FLOOR_Y - 30.0)),
			"vel": Vector2(GameState.vrandf_range(-220.0, 220.0), GameState.vrandf_range(-240.0, -40.0)),
			"r": GameState.vrandf_range(4.0, 8.5),
			"col": c_col,
			"rot": GameState.vrandf_range(0.0, TAU),
			"rot_vel": GameState.vrandf_range(-9.0, 9.0),
			"life": GameState.vrandf_range(0.55, 0.95),
			"age": 0.0,
		})
	var src_tex: Texture2D = prop_pillar_cracked_tex if prop_pillar_cracked_tex != null else prop_pillar_tex
	if src_tex != null and src_tex.get_width() > 0 and src_tex.get_height() > 0:
		var tex_w: float = float(src_tex.get_width())
		var tex_h: float = float(src_tex.get_height())
		var pw: float = 82.0
		var ph: float = 252.0
		var x0: float = px_i - pw * 0.5
		var y0: float = Fighter.FLOOR_Y - ph + 9.0
		var cols: int = 2
		var rows: int = 3
		for ry_i in range(rows):
			var v0: float = float(ry_i) / float(rows)
			var v1: float = float(ry_i + 1) / float(rows)
			for cx_i in range(cols):
				var u0: float = float(cx_i) / float(cols)
				var u1: float = float(cx_i + 1) / float(cols)
				var cw: float = (u1 - u0) * pw
				var ch: float = (v1 - v0) * ph
				var world_cx: float = x0 + ((u0 + u1) * 0.5) * pw
				var world_cy: float = y0 + ((v0 + v1) * 0.5) * ph
				var dir_x: float = -1.0 if cx_i == 0 else 1.0
				wall_chunks.append({
					"tex": src_tex,
					"src": Rect2(u0 * tex_w, v0 * tex_h, (u1 - u0) * tex_w, (v1 - v0) * tex_h),
					"size": Vector2(cw, ch),
					"flip_x": false,
					"pos": Vector2(world_cx, world_cy),
					"vel": Vector2(dir_x * GameState.vrandf_range(120.0, 290.0), GameState.vrandf_range(-260.0, -70.0) - float(rows - ry_i) * 28.0),
					"rot": 0.0,
					"rot_vel": dir_x * GameState.vrandf_range(3.2, 7.2),
					"life": GameState.vrandf_range(0.62, 0.90),
					"age": 0.0,
				})


## Pushes normalized proximity warning strengths (0..1) so cracked walls pulse when fighters approach.
func set_wall_proximity_warn(left_w: float, right_w: float) -> void:
	wall_near_warn[0] = clampf(left_w, 0.0, 1.0)
	wall_near_warn[1] = clampf(right_w, 0.0, 1.0)


## Updates Wall-Break cutscene tunnel animation parameters for the stage backdrop layer.
func set_transition_visual(st: Dictionary) -> void:
	transition_state = st
	queue_redraw()


func _get_stage_crumb_color() -> Color:
	match stage_id:
		GameState.StageId.CORAL_REEF: return Color("#e2be8a")
		GameState.StageId.SUNKEN_TEMPLE: return Color("#bae6fd")
		GameState.StageId.KRAKEN_THRONE: return Color("#6d28d9")
		GameState.StageId.SUNKEN_GALLEON: return Color("#3a2e25")
		_: return Color("#3b4f73")


func _get_stage_wall_accent() -> Color:
	match stage_id:
		GameState.StageId.CORAL_REEF: return Color("#38bdf8")
		GameState.StageId.SUNKEN_TEMPLE: return Color("#22d3ee")
		GameState.StageId.KRAKEN_THRONE: return Color("#c084fc")
		GameState.StageId.SUNKEN_GALLEON: return Color("#34d399")
		_: return Color("#00e5ff")


func _get_stage_silt_color() -> Color:
	match stage_id:
		GameState.StageId.CORAL_REEF: return Color("#d6c29f")
		GameState.StageId.SUNKEN_TEMPLE: return Color("#94c5cc")
		GameState.StageId.KRAKEN_THRONE: return Color("#6b4c8a")
		GameState.StageId.SUNKEN_GALLEON: return Color("#3e6460")
		_: return Color("#3b5578")


## Syncs stage hazard state (vents, pillars, currents, crystals) and active Ink Veils from BattleArena.
func set_interactive_state(st: Dictionary, veils: Array[Dictionary]) -> void:
	interactive_state = st
	ink_veils = veils


## Enables or disables Abyssos Phase 2 crimson/void atmospheric embers and tinting.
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
	if diorama != null and diorama.active:
		diorama.set_camera_pos(Vector2(cam_x, cam_y))


func set_camera_pos(p: Vector2) -> void:
	cam_x = p.x
	cam_y = p.y
	if diorama != null and diorama.active:
		diorama.set_camera_pos(p)


func _exit_tree() -> void:
	if diorama != null:
		diorama.cleanup()
		diorama = null
	bg_tex = null
	wall_tex = null
	wall_cracked_tex = null
	prop_vent_tex = null
	prop_pillar_tex = null
	prop_pillar_cracked_tex = null
	prop_stump_tex = null
	prop_crystal_tex = null


## Records persistent floor scorch, crack, or ink puddle decals on the arena ground plane.
func add_floor_decal(x_pos: float, kind: String, col: Color) -> void:
	decals.append({"x": clampf(x_pos, 95.0, 1185.0), "kind": kind, "col": col, "life": 6.0, "age": 0.0, "seed": GameState.vrandf() * 10.0})
	if decals.size() > 10:
		decals.remove_at(0)


## Initializes stage textures, painted wall/prop sprites, background flora/critters, and the caustics shader overlay.
func setup(p_stage_id: int) -> void:
	_is_web = OS.has_feature("web")
	_gfx_tier = GameState.get_effective_graphics_tier()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	stage_id = p_stage_id
	boss_phase2_active = false
	_embers.clear()
	wall_cracks_left = 0
	wall_cracks_right = 0
	battle_scars.clear()
	wall_crack_blend = [0.0, 0.0]
	wall_impact_flash = [0.0, 0.0]
	wall_impact_y = [380.0, 380.0]
	wall_shake = [0.0, 0.0]
	wall_hidden = [false, false]
	wall_near_warn = [0.0, 0.0]
	wall_crumbs.clear()
	wall_chunks.clear()
	wall_silt.clear()
	wall_shock_rings.clear()
	interactive_state = {}
	ink_veils = []
	var bg_paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
		"res://assets/bg_sunken_galleon.jpg",
	]
	bg_tex = GameState.load_texture(bg_paths[clampi(stage_id, 0, bg_paths.size() - 1)])
	var wall_paths: Array[String] = [
		"res://assets/props/wall_coral_reef.png",
		"res://assets/props/wall_sunken_temple.png",
		"res://assets/props/wall_abyssal_trench.png",
		"res://assets/props/wall_kraken_throne.png",
		"res://assets/props/wall_sunken_galleon.png",
	]
	wall_tex = GameState.load_texture(wall_paths[clampi(stage_id, 0, wall_paths.size() - 1)])
	var wall_cracked_paths: Array[String] = [
		"res://assets/props/wall_coral_reef_cracked.png",
		"res://assets/props/wall_sunken_temple_cracked.png",
		"res://assets/props/wall_abyssal_trench_cracked.png",
		"res://assets/props/wall_kraken_throne_cracked.png",
		"res://assets/props/wall_sunken_galleon.png",
	]
	wall_cracked_tex = GameState.load_texture(wall_cracked_paths[clampi(stage_id, 0, wall_cracked_paths.size() - 1)])
	prop_vent_tex = GameState.load_texture("res://assets/props/prop_coral_vent.png")
	prop_pillar_tex = GameState.load_texture("res://assets/props/prop_temple_pillar.png")
	prop_pillar_cracked_tex = GameState.load_texture("res://assets/props/prop_temple_pillar_cracked.png")
	prop_stump_tex = GameState.load_texture("res://assets/props/prop_temple_stump.png")
	prop_crystal_tex = GameState.load_texture("res://assets/props/prop_throne_crystal.png")
	ko_flash_timer = 0.0
	ko_flash_pos = Vector2(640.0, 360.0)
	climax_heat = 0.0
	var g_kind: String = "manta"
	var g_col: Color = Color("#052236")
	var g_y: float = 152.0
	var g_sz: float = 78.0
	var g_spd: float = 24.0
	match stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			g_kind = "turtle"
			g_col = Color("#051e26")
			g_y = 140.0
			g_sz = 72.0
			g_spd = 18.0
		GameState.StageId.ABYSSAL_TRENCH:
			g_kind = "whale"
			g_col = Color("#030a18")
			g_y = 132.0
			g_sz = 112.0
			g_spd = 20.0
		GameState.StageId.KRAKEN_THRONE:
			g_kind = "kraken"
			g_col = Color("#0c041a")
			g_y = 128.0
			g_sz = 96.0
			g_spd = 16.0
	_giant_sil = {
		"kind": g_kind,
		"x": GameState.vrandf_range(160.0, 1080.0),
		"y": g_y,
		"vx": g_spd * (1.0 if GameState.vrandf() < 0.5 else -1.0),
		"sz": g_sz,
		"col": g_col,
		"phase": GameState.vrandf_range(0.0, TAU),
	}
	_fg_motes.clear()
	var mote_cnt: int = 6 if _gfx_tier == 0 else (10 if _gfx_tier == 1 else (14 if _is_web else 22))
	var mote_pal: Array[Color] = [Color("#7dd3fc"), Color("#fde047")]
	match stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			mote_pal = [Color("#5eead4"), Color("#38bdf8")]
		GameState.StageId.ABYSSAL_TRENCH:
			mote_pal = [Color("#60a5fa"), Color("#a78bfa")]
		GameState.StageId.KRAKEN_THRONE:
			mote_pal = [Color("#fb7185"), Color("#c084fc")]
		GameState.StageId.SUNKEN_GALLEON:
			mote_pal = [Color("#34d399"), Color("#f5c252")]
	for m_i in range(mote_cnt):
		var m_col: Color = mote_pal[m_i % mote_pal.size()]
		_fg_motes.append({
			"x": GameState.vrandf_range(-260.0, 1540.0),
			"y": GameState.vrandf_range(70.0, 690.0),
			"r": GameState.vrandf_range(6.5, 16.5),
			"vx": GameState.vrandf_range(-20.0, 20.0),
			"vy": GameState.vrandf_range(-18.0, -5.0),
			"col": m_col,
			"a": GameState.vrandf_range(0.16, 0.30),
			"p": GameState.vrandf_range(0.0, TAU),
		})

	bubbles.clear()
	critters.clear()
	kelp_strands.clear()
	decals.clear()
	var bubble_cnt: int = 12 if _gfx_tier == 0 else (22 if _gfx_tier == 1 else 38)
	for i in range(bubble_cnt):
		bubbles.append({
			"x": GameState.vrandf_range(-160.0, 1440.0),
			"y": GameState.vrandf_range(40.0, 620.0),
			"r": GameState.vrandf_range(2.5, 9.0),
			"spd": GameState.vrandf_range(24.0, 70.0),
			"phase": GameState.vrandf_range(0.0, TAU),
		})
	for k in range(6):
		var side_x: float = GameState.vrandf_range(18.0, 125.0) if k < 3 else GameState.vrandf_range(1155.0, 1262.0)
		kelp_strands.append({
			"x": side_x,
			"h": GameState.vrandf_range(85.0, 155.0),
			"phase": GameState.vrandf_range(0.0, TAU),
			"col": Color("#0f766e") if stage_id == 0 else (Color("#134e4a") if stage_id == 1 else Color("#312e81")),
		})
	if stage_id == GameState.StageId.CORAL_REEF:
		for f_i in range(8):
			var dir_f: float = 1.0 if f_i % 2 == 0 else -1.0
			critters.append({
				"kind": "fish",
				"x": GameState.vrandf_range(40.0, 1240.0),
				"y": GameState.vrandf_range(110.0, 460.0),
				"vx": dir_f * GameState.vrandf_range(42.0, 88.0),
				"sz": GameState.vrandf_range(8.0, 14.0),
				"col": Color("#fbbf24") if f_i % 2 == 0 else Color("#fb7185"),
				"p": GameState.vrandf_range(0.0, TAU),
			})
	elif stage_id == GameState.StageId.SUNKEN_TEMPLE:
		for j_i in range(5):
			critters.append({
				"kind": "jelly",
				"x": GameState.vrandf_range(90.0, 1190.0),
				"y": GameState.vrandf_range(130.0, 440.0),
				"vx": GameState.vrandf_range(-18.0, 18.0),
				"sz": GameState.vrandf_range(12.0, 18.0),
				"col": Color("#2dd4bf") if j_i % 2 == 0 else Color("#a78bfa"),
				"p": GameState.vrandf_range(0.0, TAU),
			})
	else:
		for m_i in range(3):
			var dir_m: float = 1.0 if m_i % 2 == 0 else -1.0
			critters.append({
				"kind": "manta",
				"x": GameState.vrandf_range(60.0, 1220.0),
				"y": GameState.vrandf_range(110.0, 340.0),
				"vx": dir_m * GameState.vrandf_range(35.0, 60.0),
				"sz": GameState.vrandf_range(26.0, 38.0),
				"col": Color("#6366f1") if stage_id == GameState.StageId.ABYSSAL_TRENCH else Color("#a855f7"),
				"p": GameState.vrandf_range(0.0, TAU),
			})
		if stage_id == GameState.StageId.KRAKEN_THRONE:
			for e_i in range(22):
				_embers.append({
					"x": GameState.vrandf_range(60.0, 1220.0),
					"y": GameState.vrandf_range(220.0, 650.0),
					"spd": GameState.vrandf_range(28.0, 68.0),
					"r": GameState.vrandf_range(2.2, 5.2),
					"p": GameState.vrandf_range(0.0, TAU),
				})
	_setup_caustics_shader()
	if diorama != null:
		diorama.cleanup()
		diorama = null
	if StageDiorama.supports_stage(stage_id):
		var dio := StageDiorama.new()
		if dio.setup(self, stage_id):
			diorama = dio
			if caustics_rect != null and is_instance_valid(caustics_rect):
				caustics_rect.queue_free()
				caustics_rect = null
			critters.clear()
			_giant_sil = {}
			kelp_strands.clear()
			diorama.set_boss_phase2(boss_phase2_active)
			diorama.set_camera_pos(Vector2(cam_x, cam_y))


func _setup_caustics_shader() -> void:
	if caustics_rect != null and is_instance_valid(caustics_rect):
		caustics_rect.queue_free()
		caustics_rect = null
	# Single-threaded WebGL skips the full-viewport per-pixel trig shader; vector god-rays & bubbles keep 60 FPS.
	if OS.has_feature("web"):
		return
	var sh_res: Resource = load("res://shaders/underwater_caustics.gdshader")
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


## Syncs normalized combat intensity (0..1) so ambient arena glow and embers pulse harder near climax.
func set_climax_heat(heat: float) -> void:
	climax_heat = clampf(heat, 0.0, 1.0)
	if diorama != null and diorama.active:
		diorama.set_climax_heat(climax_heat)


## Startles nearby background wildlife away from a heavy impact, wall break, super, or KO.
func scatter_wildlife(origin: Vector2, strength: float = 1.0) -> void:
	if diorama != null and diorama.active:
		diorama.scatter_wildlife(origin, strength)
		return
	var boost: float = clampf(strength, 0.35, 1.8)
	for c in critters:
		var dx: float = float(c["x"]) - origin.x
		var dy: float = float(c["y"]) - origin.y
		var d: float = sqrt(dx * dx + dy * dy)
		if d < 560.0:
			var dir_x: float = 1.0 if dx >= 0.0 else -1.0
			var base_vx: float = float(c.get("base_vx", c["vx"]))
			c["base_vx"] = base_vx
			c["vx"] = dir_x * (absf(base_vx) + 190.0 * boost * (1.0 - d / 640.0))
			c["burst_t"] = 1.35


## Pulses dynamic elemental mood lighting through the active 2.5D stage diorama.
func pulse_mood_light(col: Color, strength: float = 0.40, dur: float = 0.40) -> void:
	if diorama != null and diorama.active:
		diorama.pulse_mood_light(col, strength, dur)


## Applies a live graphics tier change (0=Low, 1=Medium, 2=High), trimming particles and updating shaders.
func apply_graphics_tier(tier: int) -> void:
	_gfx_tier = clampi(tier, 0, 2)
	var max_b: int = 12 if _gfx_tier == 0 else (22 if _gfx_tier == 1 else 38)
	if bubbles.size() > max_b:
		bubbles.resize(max_b)
	var max_m: int = 6 if _gfx_tier == 0 else (10 if _gfx_tier == 1 else (14 if _is_web else 22))
	if _fg_motes.size() > max_m:
		_fg_motes.resize(max_m)
	if diorama != null and diorama.active:
		diorama.apply_graphics_tier(_gfx_tier)


## Draws soft 2.5D foreground silhouettes, cinematic underwater vignette, surface sheen, and dual-layer bokeh motes.
func draw_foreground_layer(canvas: CanvasItem, cam_x_val: float) -> void:
	var px: float = cam_x_val - 640.0
	var wb: Vector2 = _get_world_x_bounds()
	var fg_col := Color(0.015, 0.045, 0.095, 0.28)
	var sheen_col := Color(0.45, 0.94, 1.0, 0.08)
	match stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			fg_col = Color(0.012, 0.040, 0.068, 0.30)
			sheen_col = Color(0.32, 0.96, 0.86, 0.07)
		GameState.StageId.ABYSSAL_TRENCH:
			fg_col = Color(0.008, 0.018, 0.048, 0.34)
			sheen_col = Color(0.34, 0.56, 1.0, 0.06)
		GameState.StageId.KRAKEN_THRONE:
			fg_col = Color(0.025, 0.008, 0.045, 0.32)
			sheen_col = Color(0.68, 0.38, 0.98, 0.07)
		GameState.StageId.SUNKEN_GALLEON:
			fg_col = Color(0.010, 0.032, 0.036, 0.34)
			sheen_col = Color(0.30, 0.94, 0.72, 0.08)

	# Outer corner foreground kelp/coral framing (parallax 1.34x painted DoF sprites)
	if diorama != null and diorama.active:
		diorama.draw_foreground(canvas, cam_x_val)
	else:
		var fg_anchors: Array = [
			[wb.x + 140.0, 1.0, 96.0],
			[-115.0, 1.0, 82.0],
			[1395.0, -1.0, 82.0],
			[wb.y - 140.0, -1.0, 96.0],
		]
		for fa in fg_anchors:
			var ax: float = float(fa[0]) - px * 0.26
			var side_s: float = float(fa[1])
			var fh: float = float(fa[2])
			var sway: float = sin(time * 1.45 + ax * 0.01) * 8.0
			var poly := PackedVector2Array([
				Vector2(ax - side_s * 96.0, 790.0),
				Vector2(ax - side_s * 74.0 + sway * 0.2, 728.0 - fh * 0.42),
				Vector2(ax - side_s * 38.0 + sway * 0.5, 724.0 - fh * 0.78),
				Vector2(ax - side_s * 8.0 + sway * 0.7, 722.0 - fh * 0.90),
				Vector2(ax + side_s * 24.0 + sway * 0.5, 726.0 - fh * 0.74),
				Vector2(ax + side_s * 54.0 + sway * 0.3, 732.0 - fh * 0.44),
				Vector2(ax + side_s * 88.0, 790.0),
			])
			canvas.draw_colored_polygon(poly, fg_col)

	# Lightweight pure-2D underwater corner vignette & subtle sunlit top water sheen (center stays 100% clear)
	if GameState.tex_glow != null:
		var vig_col := Color(0.006, 0.020, 0.052, 0.22 + climax_heat * 0.06)
		var v_corners: Array[Vector2] = [
			Vector2(wb.x - 40.0, -80.0),
			Vector2(wb.y + 40.0, -80.0),
			Vector2(wb.x - 40.0, 800.0),
			Vector2(wb.y + 40.0, 800.0),
		]
		for vc in v_corners:
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(vc.x - 460.0, vc.y - 340.0, 920.0, 680.0), false, vig_col)
		var sheen_pulse: float = 0.80 + 0.20 * sin(time * 1.4)
		canvas.draw_texture_rect(GameState.tex_glow, Rect2(cam_x_val - 540.0, -170.0, 1080.0, 260.0), false, Color(sheen_col.r, sheen_col.g, sheen_col.b, sheen_col.a * sheen_pulse))

	# Dual-layer drifting foreground plankton bokeh (soft wide halo + crisp inner core)
	if GameState.tex_glow != null:
		for m in _fg_motes:
			var mx: float = float(m["x"]) - px * 0.32 + sin(time * 1.6 + float(m["p"])) * 14.0
			var my: float = float(m["y"]) + cos(time * 1.2 + float(m["p"])) * 8.0
			var mr: float = float(m["r"])
			var mc: Color = m["col"]
			var ma: float = float(m["a"]) * (0.72 + 0.28 * sin(time * 2.4 + float(m["p"]))) * (1.0 + climax_heat * 0.32)
			var halo_r: float = mr * 1.45
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(mx - halo_r, my - halo_r, halo_r * 2.0, halo_r * 2.0), false, Color(mc.r, mc.g, mc.b, minf(0.32, ma * 0.72)))
			var core_r: float = mr * 0.42
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(mx - core_r, my - core_r, core_r * 2.0, core_r * 2.0), false, Color(minf(1.0, mc.r + 0.35), minf(1.0, mc.g + 0.35), minf(1.0, mc.b + 0.35), minf(0.56, ma * 1.65)))


func _process(dt: float) -> void:
	if paused:
		return
	time += dt
	if diorama != null and diorama.active:
		diorama.paused = paused
		diorama.set_boss_phase2(boss_phase2_active)
		diorama.step(dt)
	if ko_flash_timer > 0.0:
		ko_flash_timer = maxf(0.0, ko_flash_timer - dt)
	if super_flash_alpha > 0.0:
		super_flash_alpha = maxf(0.0, super_flash_alpha - dt * 1.45)
	for b in bubbles:
		b["y"] = float(b["y"]) - float(b["spd"]) * dt
		if float(b["y"]) < -20.0:
			b["y"] = Fighter.FLOOR_Y + 25.0
			b["x"] = GameState.vrandf_range(-160.0, 1440.0)
	for c in critters:
		if float(c.get("burst_t", 0.0)) > 0.0:
			c["burst_t"] = maxf(0.0, float(c["burst_t"]) - dt)
			var bvx: float = float(c.get("base_vx", c["vx"]))
			c["vx"] = lerpf(float(c["vx"]), bvx, clampf(dt * 2.6, 0.0, 1.0))
		c["x"] = float(c["x"]) + float(c["vx"]) * dt
		if float(c["x"]) < -260.0:
			c["x"] = 1540.0
		elif float(c["x"]) > 1540.0:
			c["x"] = -260.0
	if not _giant_sil.is_empty():
		var g_wb: Vector2 = _get_world_x_bounds()
		_giant_sil["x"] = float(_giant_sil["x"]) + float(_giant_sil["vx"]) * dt
		if float(_giant_sil["vx"]) > 0.0 and float(_giant_sil["x"]) > g_wb.y + 180.0:
			_giant_sil["x"] = g_wb.x - 180.0
		elif float(_giant_sil["vx"]) < 0.0 and float(_giant_sil["x"]) < g_wb.x - 180.0:
			_giant_sil["x"] = g_wb.y + 180.0
	for m in _fg_motes:
		m["x"] = float(m["x"]) + float(m["vx"]) * dt
		m["y"] = float(m["y"]) + float(m["vy"]) * dt
		if float(m["y"]) < 40.0:
			m["y"] = 720.0
			m["x"] = GameState.vrandf_range(-260.0, 1540.0)
		if float(m["x"]) < -340.0:
			m["x"] = 1620.0
		elif float(m["x"]) > 1620.0:
			m["x"] = -340.0
	for em in _embers:
		em["y"] = float(em["y"]) - float(em["spd"]) * (1.45 if boss_phase2_active else 1.0) * dt
		if float(em["y"]) < -20.0:
			em["y"] = 660.0
			em["x"] = GameState.vrandf_range(60.0, 1220.0)
	var d_i: int = decals.size() - 1
	while d_i >= 0:
		decals[d_i]["age"] = float(decals[d_i]["age"]) + dt
		if float(decals[d_i]["age"]) >= float(decals[d_i]["life"]):
			decals.remove_at(d_i)
		d_i -= 1
	for wi in range(2):
		if wall_shake[wi] > 0.0:
			wall_shake[wi] = maxf(0.0, wall_shake[wi] - dt * 28.0)
		var dmg_wi: int = wall_cracks_left if wi == 0 else wall_cracks_right
		if dmg_wi > 0:
			wall_crack_blend[wi] = minf(1.0, wall_crack_blend[wi] + dt * 6.5)
		else:
			wall_crack_blend[wi] = maxf(0.0, wall_crack_blend[wi] - dt * 6.5)
		if wall_impact_flash[wi] > 0.0:
			wall_impact_flash[wi] = maxf(0.0, wall_impact_flash[wi] - dt * 4.2)

	var drag: float = pow(0.28, dt)
	var has_cracked_pillar: bool = false
	if str(interactive_state.get("type", "")) == "pillars":
		for pil_chk in interactive_state.get("items", []):
			if int(pil_chk.get("hp", 0)) == 1:
				has_cracked_pillar = true
				break
	if wall_cracks_left > 0 or wall_cracks_right > 0 or has_cracked_pillar:
		_crumb_accum += dt
		var max_warn: float = maxf(wall_near_warn[0], wall_near_warn[1])
		var crumb_iv: float = 0.22 if max_warn > 0.25 else 0.42
		if _crumb_accum >= crumb_iv:
			_crumb_accum = 0.0
			var c_col: Color = _get_stage_crumb_color()
			var s_col: Color = _get_stage_silt_color()
			for wi in range(2):
				var dmg_w: int = wall_cracks_left if wi == 0 else wall_cracks_right
				if dmg_w > 0 and not wall_hidden[wi]:
					var inner_c: float = (Fighter.LEFT_WALL - 4.0) if wi == 0 else (Fighter.RIGHT_WALL + 4.0)
					var dir_c: float = 1.0 if wi == 0 else -1.0
					var spawn_x: float = inner_c - dir_c * GameState.vrandf_range(22.0, 56.0)
					var spawn_y: float = GameState.vrandf_range(210.0, 515.0)
					wall_crumbs.append({
						"pos": Vector2(spawn_x, spawn_y),
						"vel": Vector2(dir_c * GameState.vrandf_range(12.0, 48.0), GameState.vrandf_range(-18.0, 22.0)),
						"r": GameState.vrandf_range(2.8, 5.4),
						"col": c_col,
						"rot": GameState.vrandf_range(0.0, TAU),
						"rot_vel": GameState.vrandf_range(-6.0, 6.0),
						"life": 0.78,
						"age": 0.0,
					})
					if GameState.vrandf() < 0.55:
						wall_silt.append({
							"kind": "bubble" if GameState.vrandf() < 0.42 else "silt",
							"pos": Vector2(spawn_x, spawn_y),
							"vel": Vector2(dir_c * GameState.vrandf_range(8.0, 28.0), GameState.vrandf_range(-52.0, -18.0)),
							"r": GameState.vrandf_range(4.0, 8.0),
							"r_end": GameState.vrandf_range(12.0, 22.0),
							"col": s_col,
							"life": GameState.vrandf_range(0.65, 1.15),
							"age": 0.0,
						})
			if has_cracked_pillar:
				for pil_c in interactive_state.get("items", []):
					if int(pil_c.get("hp", 0)) == 1 and GameState.vrandf() < 0.65:
						var px_p: float = float(pil_c.get("x", 0.0)) + GameState.vrandf_range(-22.0, 22.0)
						var py_p: float = GameState.vrandf_range(Fighter.FLOOR_Y - 190.0, Fighter.FLOOR_Y - 45.0)
						wall_crumbs.append({
							"pos": Vector2(px_p, py_p),
							"vel": Vector2(GameState.vrandf_range(-22.0, 22.0), GameState.vrandf_range(-12.0, 14.0)),
							"r": GameState.vrandf_range(2.4, 4.4),
							"col": Color("#bae6fd"),
							"rot": GameState.vrandf_range(0.0, TAU),
							"rot_vel": GameState.vrandf_range(-5.0, 5.0),
							"life": 0.65,
							"age": 0.0,
						})
	var wc_i: int = wall_crumbs.size() - 1
	while wc_i >= 0:
		var wc: Dictionary = wall_crumbs[wc_i]
		wc["age"] = float(wc["age"]) + dt
		if float(wc["age"]) >= float(wc["life"]):
			wall_crumbs.remove_at(wc_i)
		else:
			wc["vel"] = (Vector2(wc["vel"]) + Vector2(0.0, 460.0 * dt)) * drag
			wc["pos"] = Vector2(wc["pos"]) + Vector2(wc["vel"]) * dt
			wc["rot"] = float(wc.get("rot", 0.0)) + float(wc.get("rot_vel", 0.0)) * dt
		wc_i -= 1
	var ws_i: int = wall_silt.size() - 1
	while ws_i >= 0:
		var ws: Dictionary = wall_silt[ws_i]
		ws["age"] = float(ws["age"]) + dt
		if float(ws["age"]) >= float(ws["life"]):
			wall_silt.remove_at(ws_i)
		else:
			ws["vel"] = (Vector2(ws["vel"]) + Vector2(0.0, -45.0 * dt)) * pow(0.18, dt)
			ws["pos"] = Vector2(ws["pos"]) + Vector2(ws["vel"]) * dt
		ws_i -= 1
	var wr_i: int = wall_shock_rings.size() - 1
	while wr_i >= 0:
		var wr: Dictionary = wall_shock_rings[wr_i]
		wr["age"] = float(wr["age"]) + dt
		if float(wr["age"]) >= float(wr["life"]):
			wall_shock_rings.remove_at(wr_i)
		wr_i -= 1
	var wch_i: int = wall_chunks.size() - 1
	while wch_i >= 0:
		var wch: Dictionary = wall_chunks[wch_i]
		wch["age"] = float(wch["age"]) + dt
		if float(wch["age"]) >= float(wch["life"]):
			wall_chunks.remove_at(wch_i)
		else:
			wch["vel"] = (Vector2(wch["vel"]) + Vector2(0.0, 360.0 * dt)) * drag
			wch["pos"] = Vector2(wch["pos"]) + Vector2(wch["vel"]) * dt
			wch["rot"] = float(wch.get("rot", 0.0)) + float(wch.get("rot_vel", 0.0)) * dt
		wch_i -= 1
	queue_redraw()


## Returns horizontal world bounds (min_x, max_x) wide enough to cover even ultra-wide Safari viewports.
func _get_world_x_bounds() -> Vector2:
	var vp_w: float = maxf(1280.0, get_viewport_rect().size.x)
	var pad_x: float = maxf(640.0, vp_w * 0.72)
	return Vector2(-pad_x, 1280.0 + pad_x)


func _draw() -> void:
	var px: float = cam_x - 640.0
	var wb: Vector2 = _get_world_x_bounds()
	var min_x: float = wb.x
	var max_x: float = wb.y
	var span_w: float = max_x - min_x
	# 1. Painted high-res anime underwater background (skipped when 5-layer 2.5D diorama handles backdrop!)
	var use_diorama: bool = (diorama != null and diorama.active)
	if not use_diorama and bg_tex != null:
		var is_throne: bool = (stage_id == GameState.StageId.KRAKEN_THRONE)
		var bg_y: float = -188.0 if is_throne else -132.0
		var bg_h: float = 940.0 if is_throne else 900.0
		var top_fill: Color = Color("#130a2a") if is_throne else (Color("#041226") if stage_id == GameState.StageId.ABYSSAL_TRENCH else Color("#063352"))
		var bot_fill: Color = Color("#8a7959")
		match stage_id:
			GameState.StageId.SUNKEN_TEMPLE: bot_fill = Color("#1d3c47")
			GameState.StageId.ABYSSAL_TRENCH: bot_fill = Color("#091528")
			GameState.StageId.KRAKEN_THRONE: bot_fill = Color("#1a0c2e")
		draw_rect(Rect2(min_x, bg_y - 420.0, span_w, 430.0), top_fill)
		draw_rect(Rect2(min_x, bg_y + bg_h - 4.0, span_w, 560.0), bot_fill)
		var bg_w: float = 2000.0
		var bg_left: float = -360.0 - px * 0.08
		var bg_right: float = bg_left + bg_w
		draw_texture_rect(bg_tex, Rect2(bg_left, bg_y, bg_w, bg_h), false)
		# Seamlessly mirror background outward on ultra-wide viewports (e.g. mobile Safari with tab bar)
		if min_x < bg_left:
			var lx: float = bg_left
			var flip_l: bool = true
			while lx > min_x:
				var seg_x: float = lx - bg_w
				if flip_l:
					draw_set_transform(Vector2(lx, 0.0), 0.0, Vector2(-1.0, 1.0))
					draw_texture_rect(bg_tex, Rect2(0.0, bg_y, bg_w, bg_h), false, Color(0.84, 0.90, 0.95, 1.0))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					draw_texture_rect(bg_tex, Rect2(seg_x, bg_y, bg_w, bg_h), false, Color(0.84, 0.90, 0.95, 1.0))
				lx = seg_x
				flip_l = not flip_l
		if max_x > bg_right:
			var rx: float = bg_right
			var flip_r: bool = true
			while rx < max_x:
				if flip_r:
					draw_set_transform(Vector2(rx + bg_w, 0.0), 0.0, Vector2(-1.0, 1.0))
					draw_texture_rect(bg_tex, Rect2(0.0, bg_y, bg_w, bg_h), false, Color(0.84, 0.90, 0.95, 1.0))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					draw_texture_rect(bg_tex, Rect2(rx, bg_y, bg_w, bg_h), false, Color(0.84, 0.90, 0.95, 1.0))
				rx += bg_w
				flip_r = not flip_r
		# Soft diagonal volumetric underwater sunlit god-rays!
		var ray_col := Color(0.55, 0.98, 1.0, 0.065) if stage_id == GameState.StageId.CORAL_REEF else (Color(0.28, 0.95, 0.85, 0.055) if stage_id == GameState.StageId.SUNKEN_TEMPLE else Color(0.45, 0.68, 1.0, 0.045))
		if stage_id == GameState.StageId.KRAKEN_THRONE:
			ray_col = Color(0.96, 0.36, 0.42, 0.075) if boss_phase2_active else Color(0.68, 0.48, 1.0, 0.055)
		if stage_id == GameState.StageId.KRAKEN_THRONE and boss_phase2_active:
			draw_rect(Rect2(min_x, -120.0, span_w, 980.0), Color(0.32, 0.04, 0.10, 0.24))
		# On Web, tile the pre-baked seamless caustic texture across the stage (fast manual tiling without texture_repeat seams!)
		if _is_web and GameState.tex_caustics != null:
			var c_tint := Color(ray_col.r, ray_col.g, ray_col.b, 0.65)
			var tw: float = 512.0
			var th: float = 512.0
			var ox: float = fposmod(-(time * 24.0 - px * 0.12), tw) - tw
			var oy: float = fposmod(time * 16.0, th) - th
			var x_cur: float = min_x + ox
			while x_cur < max_x:
				var y_cur: float = -120.0 + oy
				while y_cur < 860.0:
					draw_texture_rect(GameState.tex_caustics, Rect2(x_cur, y_cur, tw, th), false, c_tint)
					y_cur += th
				x_cur += tw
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
		draw_rect(Rect2(min_x, 638.0, span_w, 240.0), Color(0.02, 0.06, 0.14, 0.06))
		draw_rect(Rect2(min_x, 668.0, span_w, 210.0), Color(0.02, 0.06, 0.14, 0.08))
		draw_rect(Rect2(min_x, 696.0, span_w, 182.0), Color(0.02, 0.06, 0.14, 0.10))
		# Animated caustic light-shimmer patches across the seafloor (desktop only)
		if not _is_web:
			for sh_i in range(5):
				var sh_x: float = 140.0 + float(sh_i) * 250.0 + sin(time * 1.3 + float(sh_i) * 1.9) * 38.0 - px * 0.25
				var sh_w: float = 64.0 + sin(time * 2.1 + float(sh_i)) * 18.0
				draw_set_transform(Vector2(sh_x, Fighter.FLOOR_Y + 18.0), 0.0, Vector2(sh_w / 32.0, 0.22))
				draw_circle(Vector2.ZERO, 32.0, Color(ray_col.r, ray_col.g, ray_col.b, ray_col.a * 1.6))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif not use_diorama:
		# Graceful fallback gradient if texture is unavailable
		draw_rect(Rect2(min_x, -120.0, span_w, 980.0), Color("#083344"))
		draw_rect(Rect2(min_x, Fighter.FLOOR_Y, span_w, 260.0), Color("#264653"))

		# Soft climax ambient pulse near deep arena floor as battle heat peaks
		if climax_heat > 0.20 and GameState.tex_glow != null:
			var heat_k: float = (climax_heat - 0.20) / 0.80
			var pulse_h: float = 0.72 + 0.28 * sin(time * 4.2)
			var h_col: Color = Color("#f43f5e") if (stage_id == GameState.StageId.KRAKEN_THRONE or boss_phase2_active) else (Color("#38bdf8") if stage_id == GameState.StageId.CORAL_REEF else Color("#a855f7"))
			draw_texture_rect(GameState.tex_glow, Rect2(200.0 - px * 0.1, 220.0, 880.0, 480.0), false, Color(h_col.r, h_col.g, h_col.b, 0.11 * heat_k * pulse_h))

	# 1a. Distant Deep-Water Giant Silhouette (manta / turtle / whale / colossal kraken shadow)
	if not _giant_sil.is_empty():
		var gx: float = float(_giant_sil["x"]) - px * 0.10
		var gy: float = float(_giant_sil["y"]) + sin(time * 0.65 + float(_giant_sil["phase"])) * 14.0
		var gsz: float = float(_giant_sil["sz"])
		var gdir: float = 1.0 if float(_giant_sil["vx"]) >= 0.0 else -1.0
		var gcol_b: Color = _giant_sil["col"]
		var gc := Color(gcol_b.r, gcol_b.g, gcol_b.b, 0.16 if stage_id == GameState.StageId.CORAL_REEF else 0.24)
		var flap: float = sin(time * 1.4 + float(_giant_sil["phase"])) * gsz * 0.18
		var gkind: String = str(_giant_sil["kind"])
		if gkind == "manta":
			var mp := PackedVector2Array([
				Vector2(gx + gdir * gsz * 0.88, gy),
				Vector2(gx + gdir * gsz * 0.58, gy - gsz * 0.20 + flap * 0.35),
				Vector2(gx + gdir * gsz * 0.22, gy - gsz * 0.48 + flap * 0.85),
				Vector2(gx - gdir * gsz * 0.12, gy - gsz * 0.34 + flap),
				Vector2(gx - gdir * gsz * 0.42, gy - gsz * 0.14),
				Vector2(gx - gdir * gsz * 1.55, gy + flap * 0.38),
				Vector2(gx - gdir * gsz * 0.42, gy + gsz * 0.14),
				Vector2(gx - gdir * gsz * 0.12, gy + gsz * 0.34 - flap),
				Vector2(gx + gdir * gsz * 0.22, gy + gsz * 0.48 - flap * 0.85),
				Vector2(gx + gdir * gsz * 0.58, gy + gsz * 0.20 - flap * 0.35),
			])
			draw_colored_polygon(mp, gc)
		elif gkind == "turtle":
			var tp := PackedVector2Array([
				Vector2(gx + gdir * gsz * 0.85, gy - gsz * 0.05),
				Vector2(gx + gdir * gsz * 0.35, gy - gsz * 0.38),
				Vector2(gx - gdir * gsz * 0.35, gy - gsz * 0.36),
				Vector2(gx - gdir * gsz * 0.72, gy),
				Vector2(gx - gdir * gsz * 0.32, gy + gsz * 0.28),
				Vector2(gx + gdir * gsz * 0.25, gy + gsz * 0.52 - flap * 0.8),
				Vector2(gx + gdir * gsz * 0.52, gy + gsz * 0.18),
			])
			draw_colored_polygon(tp, gc)
		elif gkind == "whale":
			var wp := PackedVector2Array([
				Vector2(gx + gdir * gsz * 1.15, gy + gsz * 0.04),
				Vector2(gx + gdir * gsz * 0.55, gy - gsz * 0.34),
				Vector2(gx - gdir * gsz * 0.45, gy - gsz * 0.24),
				Vector2(gx - gdir * gsz * 1.35, gy - gsz * 0.06 + flap * 0.4),
				Vector2(gx - gdir * gsz * 1.62, gy - gsz * 0.38 + flap * 0.6),
				Vector2(gx - gdir * gsz * 1.48, gy + gsz * 0.04 + flap * 0.4),
				Vector2(gx - gdir * gsz * 1.62, gy + gsz * 0.36 + flap * 0.6),
				Vector2(gx - gdir * gsz * 1.15, gy + gsz * 0.14),
				Vector2(gx + gdir * gsz * 0.25, gy + gsz * 0.28),
			])
			draw_colored_polygon(wp, gc)
		else:
			draw_circle(Vector2(gx, gy - gsz * 0.12), gsz * 0.46, gc)
			for kt_i in range(-2, 3):
				var sw_k: float = sin(time * 1.8 + float(kt_i) * 1.1) * gsz * 0.22
				draw_line(
					Vector2(gx + float(kt_i) * gsz * 0.18, gy + gsz * 0.12),
					Vector2(gx + float(kt_i) * gsz * 0.34 + sw_k, gy + gsz * 1.25),
					gc,
					gsz * 0.10,
					false
				)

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

	var hide_old_floor: bool = bool(transition_state.get("active", false)) and float(transition_state.get("prog", 0.0)) > 0.16 and float(transition_state.get("prog", 0.0)) < 0.62
	# 1c. Persistent Battle Scars (kept across rounds) & Temporary Floor Impact Decals
	if not hide_old_floor:
		_draw_battle_scars()
	for dec in decals:
		if hide_old_floor:
			break
		var d_a: float = 1.0 - (float(dec["age"]) / float(dec["life"]))
		var dx: float = float(dec["x"])
		var d_col: Color = dec["col"]
		if str(dec["kind"]) == "crack":
			if GameState.tex_floor_crack != null:
				var ct_d: Color = _get_stage_crack_tint()
				draw_texture_rect(GameState.tex_floor_crack, Rect2(dx - 88.0, Fighter.FLOOR_Y - 18.0, 176.0, 54.0), false, Color(ct_d.r, ct_d.g, ct_d.b, 0.78 * d_a))
			else:
				var c_col := Color(0.05, 0.08, 0.14, 0.72 * d_a)
				draw_line(Vector2(dx - 38.0, Fighter.FLOOR_Y + 4.0), Vector2(dx, Fighter.FLOOR_Y - 2.0), c_col, 3.5, true)
				draw_line(Vector2(dx, Fighter.FLOOR_Y - 2.0), Vector2(dx + 42.0, Fighter.FLOOR_Y + 5.0), c_col, 3.5, true)
		else:
			if GameState.tex_ink_puddle != null:
				draw_texture_rect(GameState.tex_ink_puddle, Rect2(dx - 66.0, Fighter.FLOOR_Y - 14.0, 132.0, 44.0), false, Color(d_col.r, d_col.g, d_col.b, 0.72 * d_a))
			else:
				draw_set_transform(Vector2(dx, Fighter.FLOOR_Y + 3.0), 0.0, Vector2(1.4, 0.35))
				draw_circle(Vector2.ZERO, 32.0, Color(d_col.r, d_col.g, d_col.b, 0.65 * d_a))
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
		var k_phase: float = float(kp["phase"])
		var k_col: Color = kp["col"]
		var segs: int = 6
		var spine := PackedVector2Array()
		spine.resize(segs + 1)
		for s_i in range(segs + 1):
			var st_t: float = float(s_i) / float(segs)
			var bend: float = sin(time * 2.4 + k_phase + st_t * 2.6) * (16.0 * st_t) + kelp_surge * pow(st_t, 1.35)
			spine[s_i] = Vector2(kx + bend, Fighter.FLOOR_Y + 8.0 - kh * st_t)
		for s_i in range(segs):
			var st_t: float = float(s_i) / float(segs)
			var seg_w: float = lerpf(8.5, 3.0, st_t)
			draw_line(spine[s_i], spine[s_i + 1], Color(k_col.r, k_col.g, k_col.b, 0.46), seg_w, aa)
			if s_i >= 1 and s_i <= segs - 1:
				var leaf_dir: float = 1.0 if s_i % 2 == 0 else -1.0
				var lp0: Vector2 = spine[s_i]
				var leaf_len: float = lerpf(22.0, 11.0, st_t)
				var leaf_sw: float = sin(time * 3.1 + k_phase + float(s_i)) * 4.5
				var lp_tip: Vector2 = lp0 + Vector2(leaf_dir * leaf_len + kelp_surge * 0.25 + leaf_sw, -8.0 - float(s_i % 2) * 4.0)
				draw_line(lp0, lp_tip, Color(minf(1.0, k_col.r * 1.18), minf(1.0, k_col.g * 1.20), minf(1.0, k_col.b * 1.08), 0.42), seg_w * 0.72, aa)

	# 1e. Physical Painted Arena Walls, Signature Interactive Stage Props & Ink Veils
	_draw_transition_visual(aa)
	_draw_arena_walls(aa)
	_draw_wall_chunks()
	if not hide_old_floor:
		_draw_interactive_stage_elements(aa)
	_draw_wall_silt_and_rings(aa)
	_draw_wall_crumbs(aa)
	if not hide_old_floor:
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

	# 2b. Subtle Foreground Seafloor Depth Silhouettes & Climax Atmosphere Shift
	_draw_foreground_depth(px)
	if climax_heat > 0.35:
		var ch_k: float = clampf((climax_heat - 0.35) / 0.65, 0.0, 1.0)
		var pulse_c: float = 0.78 + 0.22 * sin(time * 3.8)
		var mood_col := Color(0.28, 0.08, 0.14, 0.16 * ch_k)
		match stage_id:
			GameState.StageId.SUNKEN_TEMPLE:
				mood_col = Color(0.06, 0.14, 0.24, 0.16 * ch_k)
			GameState.StageId.ABYSSAL_TRENCH:
				mood_col = Color(0.10, 0.04, 0.26, 0.20 * ch_k)
			GameState.StageId.KRAKEN_THRONE:
				mood_col = Color(0.32, 0.03, 0.12, 0.22 * ch_k)
		draw_rect(Rect2(min_x, -260.0, span_w, 1220.0), mood_col)
		if GameState.tex_glow != null:
			var edge_col := Color("#fb7185") if stage_id == GameState.StageId.KRAKEN_THRONE else (Color("#f59e0b") if stage_id == GameState.StageId.CORAL_REEF else Color("#38bdf8"))
			draw_texture_rect(GameState.tex_glow, Rect2(-220.0, 60.0, 440.0, 620.0), false, Color(edge_col.r, edge_col.g, edge_col.b, 0.18 * ch_k * pulse_c))
			draw_texture_rect(GameState.tex_glow, Rect2(1060.0, 60.0, 440.0, 620.0), false, Color(edge_col.r, edge_col.g, edge_col.b, 0.18 * ch_k * pulse_c))

	# 2c. Dramatic Anime KO Finish Backdrop
	if ko_flash_timer > 0.01:
		var k_prog: float = clampf(1.0 - (ko_flash_timer / maxf(ko_flash_dur, 0.01)), 0.0, 1.0)
		if k_prog < 0.24:
			var stark_a: float = (1.0 - k_prog / 0.24) * 0.88
			draw_rect(Rect2(min_x, -160.0, span_w, 1040.0), Color(0.01, 0.03, 0.10, stark_a))
		var ko_a: float = 1.0 - pow(k_prog, 1.45)
		var ray_cnt: int = 16 if not _is_web else 12
		for r_k in range(ray_cnt):
			var ang_k: float = float(r_k) * (TAU / float(ray_cnt)) + k_prog * 0.45
			var r_in: float = 34.0 + k_prog * 65.0
			var r_out: float = 920.0
			var rc: Color = Color.WHITE if r_k % 3 == 0 else ko_flash_color
			draw_line(ko_flash_pos + Vector2(cos(ang_k), sin(ang_k)) * r_in, ko_flash_pos + Vector2(cos(ang_k), sin(ang_k)) * r_out, Color(rc.r, rc.g, rc.b, ko_a * 0.72), 8.0 if r_k % 2 == 0 else 4.0, aa)
		if GameState.tex_glow != null:
			var glow_r: float = lerpf(150.0, 320.0, k_prog)
			draw_texture_rect(GameState.tex_glow, Rect2(ko_flash_pos.x - glow_r, ko_flash_pos.y - glow_r, glow_r * 2.0, glow_r * 2.0), false, Color(ko_flash_color.r, ko_flash_color.g, ko_flash_color.b, ko_a * 0.58))

	# 3. Dramatic anime radial speed-lines backdrop during 8-Arm Super!
	if super_flash_alpha > 0.01:
		draw_rect(Rect2(min_x, -120.0, span_w, 980.0), Color(0.01, 0.02, 0.08, super_flash_alpha * 0.85))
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
		GameState.StageId.SUNKEN_GALLEON: wall_fill = Color("#0c181a")

	var draw_h: float = 612.0
	var y_top: float = Fighter.FLOOR_Y + 18.0 - draw_h
	var draw_w: float = 212.0
	if wall_tex != null and wall_tex.get_height() > 0:
		draw_w = draw_h * (float(wall_tex.get_width()) / float(wall_tex.get_height()))
	var acc_col: Color = _get_stage_wall_accent()

	var wb: Vector2 = _get_world_x_bounds()
	var outer_left: float = wb.x - 120.0
	var outer_right: float = wb.y + 120.0

	for side_idx in range(2):
		if wall_hidden[side_idx]:
			continue
		var dmg: int = wall_cracks_left if side_idx == 0 else wall_cracks_right
		var warn: float = wall_near_warn[side_idx]
		var shk_x: float = sin(time * 58.0) * wall_shake[side_idx] if wall_shake[side_idx] > 0.1 else 0.0
		if dmg > 0 and warn > 0.35:
			shk_x += sin(time * 28.0) * 1.1 * warn

		var inner_x: float = (Fighter.LEFT_WALL - 4.0) if side_idx == 0 else (Fighter.RIGHT_WALL + 4.0)
		var x_sh: float = inner_x + shk_x
		var dir_in: float = 1.0 if side_idx == 0 else -1.0
		var c_blend: float = wall_crack_blend[side_idx]
		var imp_f: float = wall_impact_flash[side_idx]
		var imp_y: float = wall_impact_y[side_idx]

		# Soft feathered contact shadow under wall base
		if GameState.tex_glow != null:
			var wx_c: float = x_sh - dir_in * 78.0
			draw_texture_rect(GameState.tex_glow, Rect2(wx_c - 155.0, Fighter.FLOOR_Y - 12.0, 310.0, 50.0), false, Color(0.0, 0.02, 0.06, 0.62))
		else:
			draw_set_transform(Vector2(x_sh - dir_in * 78.0, Fighter.FLOOR_Y + 12.0), 0.0, Vector2(2.6, 0.34))
			draw_circle(Vector2.ZERO, 48.0, Color(0.0, 0.02, 0.06, 0.44))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if side_idx == 0:
			var left_join_x: float = x_sh - draw_w
			if left_join_x > outer_left and wall_tex != null:
				# Mirror u=0 directly onto u=0 at full brightness for a C0-continuous rock extension across ultrawide screens.
				var tile_x_l: float = left_join_x
				var tile_idx_l: int = 0
				while tile_x_l > outer_left and tile_idx_l < 4:
					var dim_l: float = 1.0 if tile_idx_l == 0 else clampf(0.94 - float(tile_idx_l - 1) * 0.10, 0.62, 0.94)
					var t_col_l := Color(dim_l, dim_l, dim_l, 1.0)
					if tile_idx_l % 2 == 0:
						draw_set_transform(Vector2(tile_x_l + 1.5, 0.0), 0.0, Vector2(-1.0, 1.0))
						draw_texture_rect(wall_tex, Rect2(0.0, y_top, draw_w, draw_h), false, t_col_l)
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					else:
						draw_texture_rect(wall_tex, Rect2(tile_x_l - draw_w + 1.5, y_top, draw_w, draw_h), false, t_col_l)
					if GameState.tex_glow != null:
						draw_texture_rect(GameState.tex_glow, Rect2(tile_x_l - draw_w, Fighter.FLOOR_Y - 14.0, draw_w + 40.0, 52.0), false, Color(0.0, 0.02, 0.05, 0.44))
					tile_x_l -= (draw_w - 2.0)
					tile_idx_l += 1
			var w_rect_l := Rect2(x_sh - draw_w, y_top, draw_w, draw_h)
			if wall_tex != null:
				draw_texture_rect(wall_tex, w_rect_l, false)
			if c_blend > 0.01 and wall_cracked_tex != null:
				draw_texture_rect(wall_cracked_tex, w_rect_l, false, Color(1.0, 1.0, 1.0, c_blend))
				if imp_f > 0.01:
					draw_texture_rect(wall_cracked_tex, w_rect_l, false, Color(1.0, 0.96, 0.85, imp_f * 0.42))
		else:
			var right_join_x: float = x_sh + draw_w
			if right_join_x < outer_right and wall_tex != null:
				var tile_x_r: float = right_join_x
				var tile_idx_r: int = 0
				while tile_x_r < outer_right and tile_idx_r < 4:
					var dim_r: float = 1.0 if tile_idx_r == 0 else clampf(0.94 - float(tile_idx_r - 1) * 0.10, 0.62, 0.94)
					var t_col_r := Color(dim_r, dim_r, dim_r, 1.0)
					if tile_idx_r % 2 == 0:
						draw_texture_rect(wall_tex, Rect2(tile_x_r - 1.5, y_top, draw_w, draw_h), false, t_col_r)
					else:
						draw_set_transform(Vector2(tile_x_r + draw_w - 1.5, 0.0), 0.0, Vector2(-1.0, 1.0))
						draw_texture_rect(wall_tex, Rect2(0.0, y_top, draw_w, draw_h), false, t_col_r)
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					if GameState.tex_glow != null:
						draw_texture_rect(GameState.tex_glow, Rect2(tile_x_r - 40.0, Fighter.FLOOR_Y - 14.0, draw_w + 40.0, 52.0), false, Color(0.0, 0.02, 0.05, 0.44))
					tile_x_r += (draw_w - 2.0)
					tile_idx_r += 1
			var w_rect_r := Rect2(-draw_w, y_top, draw_w, draw_h)
			draw_set_transform(Vector2(x_sh, 0.0), 0.0, Vector2(-1.0, 1.0))
			if wall_tex != null:
				draw_texture_rect(wall_tex, w_rect_r, false)
			if c_blend > 0.01 and wall_cracked_tex != null:
				draw_texture_rect(wall_cracked_tex, w_rect_r, false, Color(1.0, 1.0, 1.0, c_blend))
				if imp_f > 0.01:
					draw_texture_rect(wall_cracked_tex, w_rect_r, false, Color(1.0, 0.96, 0.85, imp_f * 0.42))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Localized impact glow burst at actual hit Y + gentle organic depth breath inside rock body when cornered
		if GameState.tex_glow != null:
			if imp_f > 0.01:
				var gx_imp: float = x_sh - dir_in * 38.0
				draw_texture_rect(GameState.tex_glow, Rect2(gx_imp - 90.0, imp_y - 90.0, 180.0, 180.0), false, Color(1.0, 0.92, 0.72, imp_f * 0.55))
			if dmg > 0 and warn > 0.08:
				var breath: float = 0.5 + 0.5 * sin(time * 3.0)
				var gx_body: float = x_sh - dir_in * 72.0
				draw_texture_rect(GameState.tex_glow, Rect2(gx_body - 70.0, 220.0, 140.0, 320.0), false, Color(acc_col.r, acc_col.g, acc_col.b, 0.18 * warn * breath))


func _draw_wall_chunks() -> void:
	if transition_state.get("active", false) and float(transition_state.get("prog", 0.0)) > 0.45:
		return
	for ch in wall_chunks:
		var t: float = clampf(float(ch["age"]) / float(ch["life"]), 0.0, 1.0)
		var a: float = clampf(1.0 - maxf(0.0, t - 0.55) / 0.45, 0.0, 1.0)
		var tex: Texture2D = ch["tex"]
		var src: Rect2 = ch["src"]
		var sz: Vector2 = ch["size"]
		var pos: Vector2 = ch["pos"]
		var rot: float = float(ch.get("rot", 0.0))
		var sc_x: float = -1.0 if bool(ch.get("flip_x", false)) else 1.0
		draw_set_transform(pos, rot, Vector2(sc_x, 1.0))
		draw_texture_rect_region(tex, Rect2(-sz.x * 0.5, -sz.y * 0.5, sz.x, sz.y), src, Color(1.0, 1.0, 1.0, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wall_silt_and_rings(aa: bool) -> void:
	for wr in wall_shock_rings:
		var t: float = clampf(float(wr["age"]) / float(wr["life"]), 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.2)
		var rad: float = lerpf(float(wr["r0"]), float(wr["r1"]), ease_t)
		var col: Color = wr["col"]
		var a: float = (1.0 - t) * 0.80
		var wp := Vector2(wr["pos"])
		if GameState.tex_shock_ring != null:
			var dr: float = rad * 1.25
			draw_texture_rect(GameState.tex_shock_ring, Rect2(wp.x - dr, wp.y - dr, dr * 2.0, dr * 2.0), false, Color(col.r, col.g, col.b, a))
		else:
			draw_arc(wp, rad, 0.0, TAU, 16 if _is_web else 24, Color(col.r, col.g, col.b, a), lerpf(4.5, 1.5, t), aa)
	for ws in wall_silt:
		var t: float = clampf(float(ws["age"]) / float(ws["life"]), 0.0, 1.0)
		var a: float = (1.0 - t)
		var pos: Vector2 = ws["pos"]
		var r: float = lerpf(float(ws["r"]), float(ws["r_end"]), 1.0 - pow(1.0 - t, 1.8))
		var col: Color = ws["col"]
		if str(ws.get("kind", "silt")) == "bubble":
			var br: float = float(ws["r"]) * lerpf(0.85, 1.15, t)
			if GameState.tex_bubble != null:
				draw_texture_rect(GameState.tex_bubble, Rect2(pos.x - br, pos.y - br, br * 2.0, br * 2.0), false, Color(0.90, 0.99, 1.0, a * 0.80))
		else:
			if GameState.tex_mist_puff != null:
				draw_texture_rect(GameState.tex_mist_puff, Rect2(pos.x - r, pos.y - r, r * 2.0, r * 2.0), false, Color(col.r, col.g, col.b, a * 0.44))
			elif GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(pos.x - r, pos.y - r, r * 2.0, r * 2.0), false, Color(col.r, col.g, col.b, a * 0.36))


func _draw_wall_crumbs(aa: bool) -> void:
	for wc in wall_crumbs:
		var t: float = clampf(float(wc["age"]) / float(wc["life"]), 0.0, 1.0)
		var a: float = 1.0 - t
		var pos := Vector2(wc["pos"])
		var r: float = float(wc["r"])
		var c: Color = wc["col"]
		var rot: float = float(wc.get("rot", 0.0))
		if GameState.tex_rock_shard != null:
			var cr: float = r * 1.65
			var tint_c: Color = c.lerp(Color.WHITE, 0.35)
			draw_set_transform(pos, rot, Vector2.ONE)
			draw_texture_rect(GameState.tex_rock_shard, Rect2(-cr, -cr, cr * 2.0, cr * 2.0), false, Color(tint_c.r, tint_c.g, tint_c.b, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var cs: float = cos(rot)
			var sn: float = sin(rot)
			var raw_pts := [
				Vector2(-r, -r * 0.5),
				Vector2(r * 0.8, -r * 0.8),
				Vector2(r, r * 0.6),
				Vector2(-r * 0.6, r),
			]
			var poly := PackedVector2Array()
			poly.resize(4)
			for pi in range(4):
				var rp: Vector2 = raw_pts[pi]
				poly[pi] = pos + Vector2(rp.x * cs - rp.y * sn, rp.x * sn + rp.y * cs)
			draw_colored_polygon(poly, Color(c.r, c.g, c.b, a))
			draw_polyline(poly, Color(0.05, 0.06, 0.10, a * 0.85), 1.6, aa)


func _get_stage_crack_tint() -> Color:
	match stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			return Color(0.42, 0.62, 0.66, 1.0)
		GameState.StageId.ABYSSAL_TRENCH, GameState.StageId.KRAKEN_THRONE:
			return Color(0.36, 0.46, 0.68, 1.0)
		GameState.StageId.SUNKEN_GALLEON:
			return Color(0.38, 0.30, 0.22, 1.0)
	return Color(0.58, 0.44, 0.28, 1.0)


func _draw_battle_scars() -> void:
	for sc in battle_scars:
		var sx: float = float(sc["x"])
		var sm: float = float(sc.get("scale", 1.0))
		var s_col: Color = sc["col"]
		var kind: String = str(sc.get("kind", "crater"))
		match kind:
			"scorch":
				if GameState.tex_ink_puddle != null:
					draw_texture_rect(GameState.tex_ink_puddle, Rect2(sx - 82.0 * sm, Fighter.FLOOR_Y - 12.0, 164.0 * sm, 42.0), false, Color(0.10, 0.06, 0.04, 0.62))
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(sx - 68.0 * sm, Fighter.FLOOR_Y - 16.0, 136.0 * sm, 34.0), false, Color(s_col.r, s_col.g * 0.65, s_col.b * 0.25, 0.30))
			"ink_stain":
				if GameState.tex_ink_puddle != null:
					draw_texture_rect(GameState.tex_ink_puddle, Rect2(sx - 78.0 * sm, Fighter.FLOOR_Y - 14.0, 156.0 * sm, 44.0), false, Color(s_col.r * 0.45, s_col.g * 0.45, s_col.b * 0.55, 0.66))
				if GameState.tex_ink_blot != null:
					draw_texture_rect(GameState.tex_ink_blot, Rect2(sx + 26.0 * sm, Fighter.FLOOR_Y - 6.0, 44.0 * sm, 26.0), false, Color(s_col.r * 0.35, s_col.g * 0.35, s_col.b * 0.48, 0.55))
			"rubble":
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(sx - 72.0 * sm, Fighter.FLOOR_Y - 8.0, 144.0 * sm, 28.0), false, Color(0.02, 0.04, 0.08, 0.42))
				if GameState.tex_rock_shard != null:
					for pb in sc.get("pebbles", []):
						var pr: float = float(pb["r"])
						draw_set_transform(Vector2(sx + float(pb["ox"]), Fighter.FLOOR_Y + float(pb["oy"])), float(pb["rot"]), Vector2(1.1, 0.72))
						draw_texture_rect(GameState.tex_rock_shard, Rect2(-pr, -pr, pr * 2.0, pr * 2.0), false, Color(0.88, 0.90, 0.94, 0.88))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_: # crater
				if GameState.tex_ink_puddle != null:
					draw_texture_rect(GameState.tex_ink_puddle, Rect2(sx - 84.0 * sm, Fighter.FLOOR_Y - 12.0, 168.0 * sm, 40.0), false, Color(0.04, 0.06, 0.10, 0.44))
				if GameState.tex_floor_crack != null:
					var ct_s: Color = _get_stage_crack_tint()
					draw_texture_rect(GameState.tex_floor_crack, Rect2(sx - 96.0 * sm, Fighter.FLOOR_Y - 18.0, 192.0 * sm, 56.0), false, Color(ct_s.r, ct_s.g, ct_s.b, 0.74))
				if GameState.tex_rock_shard != null:
					for pb in sc.get("pebbles", []):
						var pr: float = float(pb["r"]) * 0.82
						draw_set_transform(Vector2(sx + float(pb["ox"]), Fighter.FLOOR_Y + float(pb["oy"])), float(pb["rot"]), Vector2.ONE)
						draw_texture_rect(GameState.tex_rock_shard, Rect2(-pr, -pr, pr * 2.0, pr * 2.0), false, Color(0.92, 0.92, 0.96, 0.82))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_foreground_depth(_px: float) -> void:
	if diorama != null and diorama.active:
		return
	var wb: Vector2 = _get_world_x_bounds()
	var span_w: float = wb.y - wb.x
	draw_rect(Rect2(wb.x, 636.0, span_w, 60.0), Color(0.01, 0.03, 0.08, 0.10))
	draw_rect(Rect2(wb.x, 696.0, span_w, 84.0), Color(0.01, 0.03, 0.08, 0.16))
	draw_rect(Rect2(wb.x, 780.0, span_w, 200.0), Color(0.01, 0.03, 0.08, 0.24))


func _draw_transition_visual(aa: bool) -> void:
	if not bool(transition_state.get("active", false)):
		return
	var prog: float = clampf(float(transition_state.get("prog", 0.0)), 0.0, 1.0)
	if prog < 0.14 or prog > 0.90:
		return
	var dir_x: float = float(transition_state.get("dir", 1.0))
	var tun_a: float = sin(clampf((prog - 0.14) / 0.76, 0.0, 1.0) * PI)
	var acc: Color = transition_state.get("col", Color("#38bdf8"))
	var wb: Vector2 = _get_world_x_bounds()
	var span_w: float = wb.y - wb.x

	# Layered deep abyssal plunge atmosphere (opaque enough during peak plunge to feel like a true underwater vortex)
	draw_rect(Rect2(wb.x, -160.0, span_w, 1060.0), Color(0.015, 0.075, 0.165, 0.90 * tun_a))
	draw_rect(Rect2(wb.x, -160.0, span_w, 250.0), Color(0.008, 0.032, 0.085, 0.55 * tun_a))
	draw_rect(Rect2(wb.x, 510.0, span_w, 340.0), Color(0.008, 0.032, 0.085, 0.55 * tun_a))
	if GameState.tex_glow != null:
		draw_texture_rect(GameState.tex_glow, Rect2(200.0, 60.0, 880.0, 600.0), false, Color(0.16, 0.78, 0.96, 0.26 * tun_a))

	# Parallax Layer A: Sweeping curved hydrodynamic vortex ribbons + soft billowing mist plumes (zero flat diamond bars!)
	var flow_slope: float = -0.34 * dir_x
	for r_i in range(7):
		var cy_r: float = 95.0 + float(r_i) * 86.0
		var rib_spd: float = 1280.0 + float(r_i % 3) * 280.0
		var rx_head: float = fmod(time * rib_spd * (-dir_x) + float(r_i) * 320.0 + 5200.0, 2040.0) - 380.0
		var r_col := Color(0.24, 0.92, 0.88, 0.42 * tun_a) if r_i % 2 == 0 else Color(0.84, 0.98, 1.0, 0.34 * tun_a)
		var rib_pts := PackedVector2Array()
		rib_pts.resize(7)
		for s_k in range(7):
			var fk: float = float(s_k) / 6.0
			var px_k: float = rx_head - dir_x * (fk * 360.0)
			var py_k: float = cy_r + (px_k - rx_head) * flow_slope + sin(fk * PI * 2.0 + time * 12.0 + float(r_i)) * 14.0
			rib_pts[s_k] = Vector2(px_k, py_k)
		draw_polyline(rib_pts, r_col, 6.5 if r_i % 2 == 0 else 4.0, aa)
		draw_polyline(rib_pts, Color(1.0, 1.0, 1.0, 0.36 * tun_a), 2.2, aa)
		if GameState.tex_mist_puff != null:
			draw_texture_rect(GameState.tex_mist_puff, Rect2(rx_head - 92.0, cy_r - 44.0, 184.0, 88.0), false, Color(0.65, 0.95, 1.0, 0.28 * tun_a))

	# Parallax Layer B: Spinning rock & dark-oak ship debris shards flying across the plunge
	for d_i in range(12):
		var dy: float = fmod(time * (820.0 + float(d_i % 4) * 210.0) + float(d_i) * 135.0, 960.0) - 120.0
		var dx: float = fmod(time * (1050.0 + float(d_i % 3) * 240.0) * (-dir_x) + float(d_i) * 230.0 + 4800.0, 1720.0) - 220.0
		var dr: float = 12.0 + float(d_i % 3) * 7.0
		var rot_d: float = time * (6.0 + float(d_i % 3) * 2.5) * (-dir_x) + float(d_i)
		if GameState.tex_rock_shard != null and d_i % 2 == 0:
			draw_set_transform(Vector2(dx, dy), rot_d, Vector2(1.35, 0.85))
			draw_texture_rect(GameState.tex_rock_shard, Rect2(-dr, -dr, dr * 2.0, dr * 2.0), false, Color(0.45, 0.36, 0.28, 0.88 * tun_a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var cs_d: float = cos(rot_d)
			var sn_d: float = sin(rot_d)
			var d_poly := PackedVector2Array([
				Vector2(dx, dy) + Vector2(-dr * 1.45 * cs_d, -dr * 1.45 * sn_d),
				Vector2(dx, dy) + Vector2(dr * 1.45 * cs_d - dr * 0.42 * sn_d, dr * 1.45 * sn_d + dr * 0.42 * cs_d),
				Vector2(dx, dy) + Vector2(dr * 1.45 * cs_d + dr * 0.42 * sn_d, dr * 1.45 * sn_d - dr * 0.42 * cs_d),
				Vector2(dx, dy) + Vector2(-dr * 1.45 * cs_d + dr * 0.42 * sn_d, -dr * 1.45 * sn_d - dr * 0.42 * cs_d),
			])
			draw_colored_polygon(d_poly, Color(0.28, 0.18, 0.10, 0.88 * tun_a))

	# Parallax Layer C: Crisp diagonal anime speed-streaks + cascading foam bubble streams
	var streak_dir := Vector2(-dir_x, 0.36).normalized()
	for i in range(18):
		var sy: float = 40.0 + fmod(float(i) * 41.0 + time * 420.0, 660.0)
		var spd: float = 1950.0 + float(i % 4) * 380.0
		var sx: float = fmod(time * spd * (-dir_x) + float(i) * 260.0 + 4800.0, 1920.0) - 320.0
		var len_s: float = 130.0 + float(i % 3) * 85.0
		var p_a := Vector2(sx, sy)
		var p_b: Vector2 = p_a + streak_dir * len_s
		var col_s := Color(0.92, 0.99, 1.0, 0.62 * tun_a) if i % 2 == 0 else Color(acc.r, acc.g, acc.b, 0.56 * tun_a)
		draw_line(p_a, p_b, col_s, 3.2 if i % 3 == 0 else 1.8, aa)
		if GameState.tex_bubble != null:
			var br_t: float = 6.0 + float(i % 4) * 3.5
			draw_texture_rect(GameState.tex_bubble, Rect2(p_a.x - br_t, p_a.y - br_t, br_t * 2.0, br_t * 2.0), false, Color(0.92, 0.99, 1.0, 0.82 * tun_a))

	# Hydro-breakthrough lens flash around mid-transition stage swap
	var swap_flash: float = exp(-pow((prog - 0.54) / 0.085, 2.0)) * 0.62
	if swap_flash > 0.01:
		draw_rect(Rect2(wb.x, -160.0, span_w, 1060.0), Color(0.84, 0.98, 1.0, swap_flash))


func _draw_interactive_stage_elements(aa: bool) -> void:
	if interactive_state.is_empty():
		return
	var st_type: String = str(interactive_state.get("type", ""))
	if st_type == "vents":
		for vent in interactive_state.get("items", []):
			var vx: float = float(vent.get("x", 0.0))
			var vst: String = str(vent.get("state", "idle"))
			var jit_x: float = sin(time * 42.0) * 2.4 if vst == "telegraph" else 0.0
			# Soft feathered warm ground shadow beneath vent mound
			if GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(vx - 118.0, Fighter.FLOOR_Y - 14.0, 236.0, 44.0), false, Color(0.02, 0.07, 0.13, 0.56))
			else:
				draw_set_transform(Vector2(vx, Fighter.FLOOR_Y + 8.0), 0.0, Vector2(2.3, 0.35))
				draw_circle(Vector2.ZERO, 40.0, Color(0.02, 0.08, 0.14, 0.38))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if prop_vent_tex != null:
				draw_texture_rect(prop_vent_tex, Rect2(vx - 88.0 + jit_x, Fighter.FLOOR_Y - 38.0, 176.0, 50.0), false)
			else:
				draw_circle(Vector2(vx, Fighter.FLOOR_Y - 6.0), 28.0, Color("#0f4c5c"))
			if vst == "telegraph":
				var tp: float = 0.55 + 0.45 * sin(time * 18.0)
				var v_prog: float = 1.0 - clampf(float(vent.get("timer", 0.0)) / 1.25, 0.0, 1.0)
				if GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(vx - 54.0, Fighter.FLOOR_Y - 58.0, 108.0, 52.0), false, Color(0.22, 0.96, 1.0, 0.58 * tp))
				draw_arc(Vector2(vx, Fighter.FLOOR_Y - 26.0), lerpf(20.0, 48.0, v_prog), 0.0, TAU, 18, Color(0.55, 0.98, 1.0, 0.80 * tp), 3.0, aa)
				for ci_v in range(2):
					var vy_c: float = Fighter.FLOOR_Y - 48.0 - fmod(time * 68.0 + float(ci_v) * 26.0, 54.0)
					draw_polyline(PackedVector2Array([
						Vector2(vx - 12.0, vy_c + 7.0),
						Vector2(vx, vy_c - 5.0),
						Vector2(vx + 12.0, vy_c + 7.0),
					]), Color(0.75, 0.99, 1.0, 0.82 * tp), 3.0, aa)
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
					draw_texture_rect(GameState.tex_glow, Rect2(vx - 88.0, Fighter.FLOOR_Y - 265.0, 176.0, 265.0), false, Color(0.18, 0.92, 1.0, 0.44))
				if GameState.tex_vortex_ring != null:
					var vp_s: float = 0.90 + 0.14 * sin(time * 16.0)
					draw_texture_rect(GameState.tex_vortex_ring, Rect2(vx - 54.0 * vp_s, Fighter.FLOOR_Y - 40.0, 108.0 * vp_s, 38.0), false, Color(0.75, 0.98, 1.0, 0.85))
				# Dual layered painterly pressurized hydro-plume with feathered misty crown (zero flat top!)
				if GameState.tex_water_plume != null:
					var sw_a: float = sin(time * 8.5) * 0.045
					var sc_y_a: float = 0.94 + 0.08 * sin(time * 14.0)
					draw_set_transform(Vector2(vx, Fighter.FLOOR_Y - 18.0), sw_a, Vector2(1.0, sc_y_a))
					draw_texture_rect(GameState.tex_water_plume, Rect2(-68.0, -255.0, 136.0, 255.0), false, Color(0.28, 0.92, 1.0, 0.86))
					draw_set_transform(Vector2(vx, Fighter.FLOOR_Y - 18.0), -sw_a * 0.7, Vector2(-0.62, sc_y_a * 1.04))
					draw_texture_rect(GameState.tex_water_plume, Rect2(-52.0, -245.0, 104.0, 245.0), false, Color(0.95, 1.0, 1.0, 0.88))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				# Billowing mist spray crown & base foam
				if GameState.tex_mist_puff != null:
					for m_i in range(4):
						var mt: float = fposmod(time * 1.6 + float(m_i) * 0.25, 1.0)
						var mx: float = vx + sin(float(m_i) * 2.1 + time * 5.0) * lerpf(16.0, 42.0, mt)
						var my: float = Fighter.FLOOR_Y - 165.0 - mt * 95.0
						var mr: float = lerpf(28.0, 56.0, mt)
						draw_texture_rect(GameState.tex_mist_puff, Rect2(mx - mr, my - mr, mr * 2.0, mr * 2.0), false, Color(0.90, 0.99, 1.0, sin(mt * PI) * 0.56))
					draw_texture_rect(GameState.tex_mist_puff, Rect2(vx - 58.0, Fighter.FLOOR_Y - 46.0, 116.0, 44.0), false, Color(0.92, 0.99, 1.0, 0.62))
				for b_i in range(8):
					var bt: float = fmod(time * 2.2 + float(b_i) * 0.14, 1.0)
					var ry: float = Fighter.FLOOR_Y - 22.0 - bt * 225.0
					var rx: float = vx + sin(float(b_i) * 2.3 + time * 14.0) * lerpf(18.0, 38.0, bt)
					var brad: float = lerpf(9.0, 13.0, bt) * (1.0 - bt * 0.3)
					if GameState.tex_bubble != null:
						draw_texture_rect(GameState.tex_bubble, Rect2(rx - brad, ry - brad, brad * 2.0, brad * 2.0), false, Color(0.95, 1.0, 1.0, 0.88 * (1.0 - bt * 0.5)))
	elif st_type == "pillars":
		for pil in interactive_state.get("items", []):
			var px_i: float = float(pil.get("x", 0.0))
			var php: int = int(pil.get("hp", 0))
			var hit_cd_v: float = float(pil.get("hit_cd", 0.0))
			var p_shk: float = sin(time * 62.0) * 4.5 if hit_cd_v > 0.12 else 0.0
			if GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(px_i - 84.0, Fighter.FLOOR_Y - 10.0, 168.0, 38.0), false, Color(0.01, 0.04, 0.09, 0.62))
			else:
				draw_set_transform(Vector2(px_i, Fighter.FLOOR_Y + 9.0), 0.0, Vector2(1.75, 0.32))
				draw_circle(Vector2.ZERO, 34.0, Color(0.01, 0.04, 0.09, 0.46))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if php <= 0:
				if prop_stump_tex != null:
					draw_texture_rect(prop_stump_tex, Rect2(px_i - 44.0 + p_shk, Fighter.FLOOR_Y - 122.0, 88.0, 131.0), false)
			else:
				var pw: float = 82.0
				var ph: float = 252.0
				var p_rect := Rect2(px_i - pw * 0.5 + p_shk, Fighter.FLOOR_Y - ph + 9.0, pw, ph)
				if php == 1:
					if GameState.tex_glow != null:
						var g_pil: float = 0.22 + 0.14 * sin(time * 3.2)
						draw_texture_rect(GameState.tex_glow, Rect2(px_i - 58.0 + p_shk, Fighter.FLOOR_Y - 196.0, 116.0, 165.0), false, Color(0.18, 0.92, 1.0, g_pil))
					var fp_pil: float = 0.55 + 0.45 * sin(time * 9.0)
					draw_arc(Vector2(px_i + p_shk, Fighter.FLOOR_Y - 122.0), 42.0, 0.0, TAU, 18, Color(0.98, 0.84, 0.34, 0.62 * fp_pil), 2.8, aa)
					if prop_pillar_cracked_tex != null:
						draw_texture_rect(prop_pillar_cracked_tex, p_rect, false)
					elif prop_pillar_tex != null:
						draw_texture_rect(prop_pillar_tex, p_rect, false)
				elif prop_pillar_tex != null:
					draw_texture_rect(prop_pillar_tex, p_rect, false)
	elif st_type == "current":
		var cst: String = str(interactive_state.get("state", "idle"))
		var cdir: float = float(interactive_state.get("dir", 1))
		if cst == "telegraph" or cst == "active":
			var is_act: bool = (cst == "active")
			var a_c: float = 0.46 if is_act else (0.20 + 0.14 * sin(time * 9.0))
			var spd_c: float = 420.0 if is_act else 140.0
			if not is_act:
				var chev_a: float = 0.45 + 0.35 * sin(time * 10.0)
				for ch_i in range(3):
					var ch_x: float = 420.0 + float(ch_i) * 220.0 + fmod(time * 54.0 * cdir + 60.0, 44.0) - 22.0
					draw_polyline(PackedVector2Array([
						Vector2(ch_x - cdir * 16.0, 316.0),
						Vector2(ch_x + cdir * 12.0, 340.0),
						Vector2(ch_x - cdir * 16.0, 364.0),
					]), Color(0.45, 0.94, 1.0, chev_a), 4.0, aa)
			# Flowing feathered underwater slipstream ribbons (tex_slash_arc + tex_mist_puff + bubbles)
			for row_i in range(5):
				var base_y: float = 225.0 + float(row_i) * 72.0
				var travel: float = fmod(time * spd_c * cdir + float(row_i) * 290.0 + 3600.0, 1680.0) - 200.0
				if GameState.tex_slash_arc != null:
					draw_set_transform(Vector2(travel, base_y), sin(time * 4.5 + float(row_i)) * 0.06, Vector2(cdir, 1.0 if row_i % 2 == 0 else -1.0))
					var w_c: float = 310.0 if is_act else 190.0
					var h_c: float = 34.0 if is_act else 18.0
					draw_texture_rect(GameState.tex_slash_arc, Rect2(-w_c * 0.5, -h_c * 0.5, w_c, h_c), false, Color(0.24, 0.86, 1.0, a_c * 0.72))
					draw_texture_rect(GameState.tex_slash_arc, Rect2(-w_c * 0.36, -h_c * 0.22, w_c * 0.72, h_c * 0.44), false, Color(0.92, 0.99, 1.0, a_c * 0.85))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if GameState.tex_mist_puff != null and is_act:
					draw_texture_rect(GameState.tex_mist_puff, Rect2(travel - 58.0, base_y - 24.0, 116.0, 48.0), false, Color(0.75, 0.98, 1.0, a_c * 0.30))
			var streak_n: int = 12 if is_act else 6
			for s_i in range(streak_n):
				var sy: float = 195.0 + fmod(float(s_i) * 63.0, 360.0)
				var sx: float = fmod(time * (spd_c * 1.25) * cdir + float(s_i) * 195.0 + 4200.0, 1620.0) - 180.0
				if GameState.tex_bubble != null:
					var br_c: float = 5.0 if is_act else 3.8
					draw_texture_rect(GameState.tex_bubble, Rect2(sx - br_c, sy - br_c, br_c * 2.0, br_c * 2.0), false, Color(0.9, 1.0, 1.0, a_c * 0.92))
	elif st_type == "hull_surge":
		var hst: String = str(interactive_state.get("state", "idle"))
		var is_act: bool = (hst == "active")
		var is_tel: bool = (hst == "telegraph")
		var sway_amp: float = 0.25 if is_act else (0.14 if is_tel else 0.05)
		var sway_ang: float = sin(time * (4.1 if is_act else 1.7)) * sway_amp
		# Swaying wrought-iron ghost lantern hung from linked dark chain segments (clears HUD timer cleanly)
		var pivot := Vector2(640.0, -18.0)
		var chain_len: float = 136.0
		var chain_dir := Vector2(sin(sway_ang), cos(sway_ang))
		var l_pos: Vector2 = pivot + chain_dir * chain_len
		var link_count: int = 8
		var iron_col := Color(0.10, 0.13, 0.14, 0.96)
		var iron_hi := Color(0.28, 0.36, 0.36, 0.88)
		for li in range(link_count):
			var lp: Vector2 = pivot.lerp(l_pos, float(li) / float(link_count))
			draw_set_transform(lp, -sway_ang, Vector2(0.65 if (li % 2 == 0) else 0.92, 1.32))
			draw_circle(Vector2.ZERO, 6.2, iron_col)
			draw_circle(Vector2(-0.8, 0.0), 3.4, Color(0.03, 0.05, 0.06, 0.72))
			draw_circle(Vector2(-2.2, -1.5), 1.4, iron_hi)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Layered ectoplasmic sea-green & cursed-gold aura behind lantern housing
		var flare: float = (0.58 if is_act else (0.42 + 0.14 * sin(time * 12.0) if is_tel else 0.30))
		var flicker: float = 0.88 + 0.12 * sin(time * 9.5)
		if GameState.tex_glow != null:
			var g_rad: float = 96.0 if is_act else (78.0 if is_tel else 64.0)
			draw_texture_rect(GameState.tex_glow, Rect2(l_pos.x - g_rad, l_pos.y + 8.0 - g_rad, g_rad * 2.0, g_rad * 2.0), false, Color(0.20, 0.96, 0.76, flare * flicker))
			draw_texture_rect(GameState.tex_glow, Rect2(l_pos.x - 38.0, l_pos.y + 10.0 - 38.0, 76.0, 76.0), false, Color(0.96, 0.86, 0.44, flare * 0.48 * flicker))

		# Wrought-iron lantern cap, glass pane, vertical cage bars, and bottom finial
		draw_set_transform(l_pos, -sway_ang, Vector2.ONE)
		var glass_poly := PackedVector2Array([Vector2(-11.0, -2.0), Vector2(11.0, -2.0), Vector2(8.0, 22.0), Vector2(-8.0, 22.0)])
		draw_colored_polygon(glass_poly, Color(0.18, 0.84, 0.70, 0.90))
		var flame_h: float = 12.5 + sin(time * 13.0) * 2.5
		var flame_poly := PackedVector2Array([Vector2(-5.0, 18.0), Vector2(0.0, 18.0 - flame_h), Vector2(5.0, 18.0), Vector2(0.0, 20.0)])
		draw_colored_polygon(flame_poly, Color(0.84, 1.0, 0.92, 0.96))
		var cap_poly := PackedVector2Array([Vector2(-16.0, 0.0), Vector2(-8.0, -10.0), Vector2(8.0, -10.0), Vector2(16.0, 0.0)])
		draw_colored_polygon(cap_poly, iron_col)
		var base_poly := PackedVector2Array([Vector2(-11.0, 22.0), Vector2(11.0, 22.0), Vector2(0.0, 31.0)])
		draw_colored_polygon(base_poly, iron_col)
		draw_line(Vector2(-10.0, -1.0), Vector2(-7.5, 22.0), iron_col, 2.2, aa)
		draw_line(Vector2(0.0, -2.0), Vector2(0.0, 22.0), iron_col, 2.2, aa)
		draw_line(Vector2(10.0, -1.0), Vector2(7.5, 22.0), iron_col, 2.2, aa)
		draw_line(Vector2(-15.0, -0.5), Vector2(15.0, -0.5), iron_hi, 1.4, aa)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Inward dual-tone spectral turquoise & cursed-gold hull-surge deck streams
		if is_tel or is_act:
			var a_h: float = 0.48 if is_act else (0.20 + 0.14 * sin(time * 9.0))
			var spd_h: float = 340.0 if is_act else 120.0
			for side_h in [-1.0, 1.0]:
				for row_i in range(3):
					var base_y: float = Fighter.FLOOR_Y - 22.0 - float(row_i) * 48.0
					var p_run: float = fmod(time * spd_h + float(row_i) * 180.0, 480.0)
					var sx: float = 640.0 + side_h * (520.0 - p_run)
					var rib_col := Color(0.24, 0.94, 0.76, a_h * 0.72) if (row_i % 2 == 0) else Color(0.96, 0.82, 0.38, a_h * 0.62)
					if GameState.tex_slash_arc != null:
						draw_set_transform(Vector2(sx, base_y), 0.0, Vector2(-side_h, 0.72))
						draw_texture_rect(GameState.tex_slash_arc, Rect2(-115.0, -16.0, 230.0, 32.0), false, rib_col)
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					if GameState.tex_mist_puff != null and is_act:
						draw_texture_rect(GameState.tex_mist_puff, Rect2(sx - 56.0, base_y - 22.0, 112.0, 44.0), false, Color(0.28, 0.92, 0.76, a_h * 0.26))
	elif st_type == "crystals":
		for cry in interactive_state.get("items", []):
			var cx: float = float(cry.get("x", 0.0))
			var ready_c: bool = bool(cry.get("ready", true))
			var hover_bob: float = sin(time * 3.6 + cx * 0.01) * 5.0
			if GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(cx - 90.0, Fighter.FLOOR_Y - 12.0, 180.0, 42.0), false, Color(0.02, 0.01, 0.08, 0.64))
			else:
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
				draw_arc(Vector2(cx, Fighter.FLOOR_Y - 102.0 + hover_bob), 50.0 + sin(time * 5.0) * 5.0, 0.0, TAU, 20, Color(0.86, 0.52, 1.0, 0.58 * gp), 2.8, aa)
				if prop_crystal_tex != null:
					draw_texture_rect(prop_crystal_tex, draw_rect_c, false)
				var spark_p: float = sin(time * 16.0 + cx)
				if spark_p > 0.20:
					if GameState.tex_lightning_bolt != null:
						draw_set_transform(Vector2(cx, Fighter.FLOOR_Y - 126.0 + hover_bob), time * 3.2, Vector2.ONE)
						draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-42.0, -16.0, 84.0, 32.0), false, Color(1.0, 0.92, 0.35, 0.88))
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					if GameState.tex_spark_star != null:
						var sgr: float = 20.0 + spark_p * 10.0
						draw_texture_rect(GameState.tex_spark_star, Rect2(cx - sgr, Fighter.FLOOR_Y - 140.0 + hover_bob - sgr, sgr * 2.0, sgr * 2.0), false, Color(1.0, 0.95, 0.62, 0.85))
			else:
				if prop_crystal_tex != null:
					draw_texture_rect(prop_crystal_tex, Rect2(cx - cw * 0.5, Fighter.FLOOR_Y - ch + 12.0, cw, ch), false, Color(0.45, 0.45, 0.55, 0.40))
				var rec: float = clampf(1.0 - float(cry.get("recharge", 0.0)) / 8.0, 0.0, 1.0)
				if GameState.tex_vortex_ring != null:
					var r_sc: float = lerpf(0.45, 1.0, rec)
					draw_texture_rect(GameState.tex_vortex_ring, Rect2(cx - 48.0 * r_sc, Fighter.FLOOR_Y - 26.0, 96.0 * r_sc, 32.0), false, Color(0.76, 0.52, 1.0, 0.35 + rec * 0.55))


func _draw_ink_veil_backdrops(_aa: bool) -> void:
	for v in ink_veils:
		var pos: Vector2 = Vector2(v.get("pos", Vector2.ZERO))
		var rad: float = float(v.get("radius", 132.0))
		var age: float = float(v.get("age", 0.0))
		var dur: float = maxf(0.1, float(v.get("duration", 5.5)))
		var fade: float = minf(1.0, age / 0.18) * (1.0 if age < dur - 0.45 else maxf(0.0, (dur - age) / 0.45))
		var own_idx: int = int(v.get("owner_idx", 0))
		var rim_c: Color = Color("#38bdf8") if own_idx == 0 else Color("#e879f9")
		var base_c: Color = v.get("ink_col", Color("#1b1336"))
		var acc_c: Color = v.get("accent_col", rim_c).lerp(rim_c, 0.45)
		var syn_ready: bool = bool(v.get("owner_inside", false))
		# Grounded scalloped organic ink puddle along FLOOR_Y (zero wireframe dome!)
		if GameState.tex_ink_puddle != null:
			var pw: float = rad * 2.18
			var ph: float = rad * 0.62
			draw_texture_rect(GameState.tex_ink_puddle, Rect2(pos.x - pw * 0.5, Fighter.FLOOR_Y - ph * 0.42, pw, ph), false, Color(base_c.r, base_c.g, base_c.b, 0.86 * fade))
		elif GameState.tex_glow != null:
			draw_texture_rect(GameState.tex_glow, Rect2(pos.x - rad, Fighter.FLOOR_Y - 26.0, rad * 2.0, 52.0), false, Color(base_c.r, base_c.g, base_c.b, 0.65 * fade))
		# Subtle glowing floor swirl rim (pulses bright gold when Ink Synergy is ready!)
		if GameState.tex_vortex_ring != null:
			var vr_col: Color = Color(1.0, 0.92, 0.48, (0.62 + 0.28 * sin(time * 8.0)) * fade) if syn_ready else Color(acc_c.r, acc_c.g, acc_c.b, 0.52 * fade)
			var vr_sc: float = (0.94 + 0.08 * sin(time * 6.0)) if syn_ready else 0.92
			draw_texture_rect(GameState.tex_vortex_ring, Rect2(pos.x - rad * vr_sc, Fighter.FLOOR_Y - 30.0, rad * 2.0 * vr_sc, 66.0), false, vr_col)
		# Soft drifting ink mist puffs rising gently above the puddle
		if GameState.tex_mist_puff != null:
			for p_i in range(4):
				var mp_t: float = fposmod(time * 0.42 + float(p_i) * 0.25, 1.0)
				var mx: float = pos.x + sin(time * 1.4 + float(p_i) * 1.8) * rad * 0.46
				var my: float = Fighter.FLOOR_Y - 10.0 - mp_t * 62.0
				var mr: float = rad * lerpf(0.36, 0.54, mp_t)
				draw_texture_rect(GameState.tex_mist_puff, Rect2(mx - mr, my - mr * 0.62, mr * 2.0, mr * 1.24), false, Color(base_c.r, base_c.g, base_c.b, sin(mp_t * PI) * 0.48 * fade))
		if syn_ready and GameState.tex_glow != null:
			draw_texture_rect(GameState.tex_glow, Rect2(pos.x - rad * 0.85, Fighter.FLOOR_Y - 78.0, rad * 1.7, 92.0), false, Color(acc_c.r, acc_c.g, acc_c.b, 0.28 * fade))
