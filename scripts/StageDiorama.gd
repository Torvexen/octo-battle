class_name StageDiorama
extends RefCounted
## Modular 5-layer 2.5D underwater parallax diorama subsystem for all 4 battle arenas.
## Separates sky/god-rays (0.12x), far silhouettes/landmarks & drifting wildlife (0.30x),
## mid-ground architecture/reefs with wildlife & GPU-swaying kelp (0.58x), perspective-projected
## seafloor (1.00x camera-locked), and out-of-focus foreground framing (1.28x).
## Uses GameState.visual_rng exclusively so gameplay replays remain 100% deterministic.

const PARALLAX_SKY: float = 0.12
const PARALLAX_FAR: float = 0.30
const PARALLAX_MID: float = 0.58
const PARALLAX_FLOOR: float = 1.00
const PARALLAX_FG: float = 1.28

var host: Node2D = null
var stage_id: int = GameState.StageId.CORAL_REEF
var active: bool = false
var paused: bool = false
var time: float = 0.0
var cam_x: float = 640.0
var cam_y: float = 360.0
var climax_heat: float = 0.0
var boss_phase2: bool = false
var _phase2_blend: float = 0.0

var tex_sky: Texture2D = null
var tex_far: Texture2D = null
var tex_mid: Texture2D = null
var tex_sand: Texture2D = null
var tex_fg: Texture2D = null
var tex_manta: Texture2D = null
var tex_fish: Texture2D = null
var tex_kelp: Texture2D = null
var tex_jelly: Texture2D = null

var _cfg: Dictionary = {}
var _nodes: Array[Node] = []
var _layer_sky: _DioramaCanvas = null
var _layer_far: _DioramaCanvas = null
var _layer_mid: _DioramaCanvas = null
var _godrays_rect: ColorRect = null
var _godrays_mat: ShaderMaterial = null
var _floor_rect: ColorRect = null
var _floor_mat: ShaderMaterial = null
var _kelp_nodes: Array[Dictionary] = []

var _manta: Dictionary = {}
var _fish_schools: Array[Dictionary] = []
var _jellies: Array[Dictionary] = []


## Returns true if the given stage_id has a 5-layer 2.5D diorama asset pack enabled.
static func supports_stage(p_stage_id: int) -> bool:
	return (
		p_stage_id == GameState.StageId.CORAL_REEF
		or p_stage_id == GameState.StageId.SUNKEN_TEMPLE
		or p_stage_id == GameState.StageId.ABYSSAL_TRENCH
		or p_stage_id == GameState.StageId.KRAKEN_THRONE
	)


## Returns per-stage layer paths, lighting palette, placement geometry, and wildlife tuning.
static func _get_stage_config(p_stage_id: int) -> Dictionary:
	match p_stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			return {
				"dir": "res://assets/stages/sunken_temple/",
				"far_file": "far_layer.png",
				"mid_file": "mid_layer.png",
				"floor_file": "floor_tile.jpg",
				"fg_file": "fg_frame.png",
				"sky_top": Color("#052c38"),
				"sky_bot": Color("#083a44"),
				"ray_col": Color(0.42, 0.98, 0.92, 1.0),
				"ray_int": 0.22,
				"fog_col": Color(0.03, 0.22, 0.28, 1.0),
				"caustic_col": Color(0.42, 0.99, 0.90, 1.0),
				"caustic_str": 0.32,
				"sand_tint": Color(0.95, 1.0, 0.98, 1.0),
				"cloud_col": Color(0.04, 0.32, 0.38, 0.08),
				"far_tint": Color(0.84, 0.98, 0.96, 0.94),
				"far_y": 118.0,
				"far_h": 442.0,
				"mid_y": 12.0,
				"mid_h": 546.0,
				"kelp_mod": Color(0.48, 0.78, 0.72, 0.72),
				"fg_alpha": 0.66,
				"wildlife": "temple",
			}
		GameState.StageId.ABYSSAL_TRENCH:
			return {
				"dir": "res://assets/stages/abyssal_trench/",
				"far_file": "far_layer.png",
				"mid_file": "mid_layer.png",
				"floor_file": "floor_tile.jpg",
				"fg_file": "fg_frame.png",
				"sky_top": Color("#05081d"),
				"sky_bot": Color("#080f2a"),
				"ray_col": Color(0.42, 0.56, 1.0, 1.0),
				"ray_int": 0.16,
				"fog_col": Color(0.03, 0.06, 0.18, 1.0),
				"caustic_col": Color(0.28, 0.88, 1.0, 1.0),
				"caustic_str": 0.20,
				"sand_tint": Color(0.94, 0.96, 1.0, 1.0),
				"cloud_col": Color(0.08, 0.16, 0.42, 0.09),
				"far_tint": Color(0.84, 0.90, 1.0, 0.94),
				"far_y": 118.0,
				"far_h": 442.0,
				"mid_y": 52.0,
				"mid_h": 506.0,
				"kelp_mod": Color(0.46, 0.62, 0.96, 0.72),
				"fg_alpha": 0.72,
				"wildlife": "trench",
			}
		GameState.StageId.KRAKEN_THRONE:
			return {
				"dir": "res://assets/stages/kraken_throne/",
				"far_file": "far_layer.png",
				"mid_file": "mid_layer.png",
				"floor_file": "floor_tile.jpg",
				"fg_file": "fg_frame.png",
				"sky_top": Color("#051224"),
				"sky_bot": Color("#070c1c"),
				"ray_col": Color(0.40, 0.84, 0.98, 1.0),
				"ray_int": 0.20,
				"fog_col": Color(0.05, 0.04, 0.14, 1.0),
				"caustic_col": Color(0.56, 0.44, 1.0, 1.0),
				"caustic_str": 0.22,
				"sand_tint": Color(0.96, 0.94, 1.0, 1.0),
				"cloud_col": Color(0.14, 0.08, 0.28, 0.09),
				"far_tint": Color(0.94, 0.96, 1.0, 0.98),
				"far_y": 78.0,
				"far_h": 478.0,
				"mid_y": -10.0,
				"mid_h": 574.0,
				"kelp_mod": Color(0.26, 0.20, 0.46, 0.65),
				"fg_alpha": 0.72,
				"wildlife": "throne",
			}
		_:
			return {
				"dir": "res://assets/stages/coral_reef/",
				"far_file": "far_reef.png",
				"mid_file": "mid_reef.png",
				"floor_file": "sand_tile.jpg",
				"fg_file": "fg_coral.png",
				"sky_top": Color("#084f6b"),
				"sky_bot": Color("#0d586e"),
				"ray_col": Color(0.68, 0.99, 1.0, 1.0),
				"ray_int": 0.24,
				"fog_col": Color(0.06, 0.36, 0.48, 1.0),
				"caustic_col": Color(0.76, 0.99, 1.0, 1.0),
				"caustic_str": 0.36,
				"sand_tint": Color(1.0, 0.98, 0.92, 1.0),
				"cloud_col": Color(0.08, 0.50, 0.62, 0.08),
				"far_tint": Color(0.86, 0.98, 1.0, 0.94),
				"far_y": 148.0,
				"far_h": 430.0,
				"mid_y": 98.0,
				"mid_h": 475.0,
				"kelp_mod": Color(0.74, 0.90, 0.88, 0.82),
				"fg_alpha": 0.68,
				"wildlife": "reef",
			}


## Removes all spawned diorama child nodes from host cleanly.
func cleanup() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	_kelp_nodes.clear()
	_jellies.clear()
	_fish_schools.clear()
	_manta = {}
	_layer_sky = null
	_layer_far = null
	_layer_mid = null
	_godrays_rect = null
	_godrays_mat = null
	_floor_rect = null
	_floor_mat = null
	active = false


## Initializes the 5-layer diorama for p_stage_id as ordered child nodes under p_host.
func setup(p_host: Node2D, p_stage_id: int) -> bool:
	cleanup()
	host = p_host
	stage_id = p_stage_id
	if not supports_stage(p_stage_id):
		return false

	_cfg = _get_stage_config(p_stage_id)
	var dir: String = str(_cfg["dir"])
	tex_sky = GameState.load_texture(dir + "sky.jpg")
	tex_far = GameState.load_texture(dir + str(_cfg["far_file"]))
	tex_mid = GameState.load_texture(dir + str(_cfg["mid_file"]))
	tex_sand = GameState.load_texture(dir + str(_cfg["floor_file"]))
	tex_fg = GameState.load_texture(dir + str(_cfg["fg_file"]))
	tex_manta = GameState.load_texture("res://assets/stages/coral_reef/manta.png")
	tex_fish = GameState.load_texture("res://assets/stages/coral_reef/fish.png")
	tex_kelp = GameState.load_texture("res://assets/stages/coral_reef/kelp.png")
	tex_jelly = GameState.load_texture("res://assets/stages/abyssal_trench/jelly.png")

	if tex_sky == null or tex_far == null or tex_mid == null or tex_sand == null:
		return false

	active = true
	time = 0.0
	climax_heat = 0.0
	boss_phase2 = false
	_phase2_blend = 0.0

	# Layer 0: Ocean Sky & Surface (z = -30, parallax 0.12x)
	_layer_sky = _DioramaCanvas.new()
	_layer_sky.diorama = self
	_layer_sky.layer_kind = "sky"
	_layer_sky.z_index = -30
	host.add_child(_layer_sky)
	_nodes.append(_layer_sky)

	# Soft volumetric diagonal sunbeams shader (z = -28, locked to sky 0.12x)
	var ray_shader: Shader = load("res://shaders/ocean_godrays.gdshader") as Shader
	if ray_shader != null:
		_godrays_rect = ColorRect.new()
		_godrays_rect.position = Vector2(-680.0, -240.0)
		_godrays_rect.size = Vector2(2640.0, 920.0)
		_godrays_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_godrays_rect.z_index = -28
		_godrays_mat = ShaderMaterial.new()
		_godrays_mat.shader = ray_shader
		_godrays_mat.set_shader_parameter("ray_color", _cfg["ray_col"])
		_godrays_mat.set_shader_parameter("intensity", float(_cfg["ray_int"]))
		_godrays_rect.material = _godrays_mat
		host.add_child(_godrays_rect)
		_nodes.append(_godrays_rect)

	# Layer 1: Atmospheric Far Silhouettes / Throne + Drifting Wildlife (z = -24, parallax 0.30x)
	_layer_far = _DioramaCanvas.new()
	_layer_far.diorama = self
	_layer_far.layer_kind = "far"
	_layer_far.z_index = -24
	host.add_child(_layer_far)
	_nodes.append(_layer_far)

	# Layer 2: Mid-Ground Reef / Colonnade / Cliffs + Wildlife (z = -18, parallax 0.58x)
	_layer_mid = _DioramaCanvas.new()
	_layer_mid.diorama = self
	_layer_mid.layer_kind = "mid"
	_layer_mid.z_index = -18
	host.add_child(_layer_mid)
	_nodes.append(_layer_mid)

	# GPU-swaying kelp accents tucked into the outer left & right silhouettes (z = -16, locked to mid 0.58x)
	var sway_shader: Shader = load("res://shaders/water_sway.gdshader") as Shader
	if tex_kelp != null:
		var specs: Array = [
			{"x": 128.0, "y": 554.0, "sc": 0.54, "flip": false, "ph": 0.3},
			{"x": 205.0, "y": 560.0, "sc": 0.42, "flip": true, "ph": 1.8},
			{"x": 1075.0, "y": 560.0, "sc": 0.44, "flip": false, "ph": 2.4},
			{"x": 1152.0, "y": 554.0, "sc": 0.56, "flip": true, "ph": 3.5},
		]
		var k_mod: Color = _cfg["kelp_mod"]
		for sp_i in range(specs.size()):
			var sp: Dictionary = specs[sp_i]
			var spr := Sprite2D.new()
			spr.texture = tex_kelp
			spr.centered = true
			spr.offset = Vector2(0.0, -float(tex_kelp.get_height()) * 0.5)
			spr.scale = Vector2(-float(sp["sc"]) if bool(sp["flip"]) else float(sp["sc"]), float(sp["sc"]))
			spr.position = Vector2(float(sp["x"]), float(sp["y"]))
			spr.modulate = k_mod
			spr.z_index = -16
			var mat: ShaderMaterial = null
			if sway_shader != null:
				mat = ShaderMaterial.new()
				mat.shader = sway_shader
				mat.set_shader_parameter("sway_amp", 14.0)
				mat.set_shader_parameter("sway_speed", 1.45 + float(sp_i % 3) * 0.22)
				mat.set_shader_parameter("phase", float(sp["ph"]))
				mat.set_shader_parameter("blast_push", 0.0)
				spr.material = mat
			host.add_child(spr)
			_nodes.append(spr)
			_kelp_nodes.append({
				"node": spr,
				"mat": mat,
				"base_x": float(sp["x"]),
				"base_y": float(sp["y"]),
				"push": 0.0,
			})

	# Layer 3: True 2.5D Perspective Seafloor Plane (z = -14, 1.00x locked at Fighter.FLOOR_Y)
	var floor_shader: Shader = load("res://shaders/seafloor_25d.gdshader") as Shader
	if floor_shader != null:
		_floor_rect = ColorRect.new()
		_floor_rect.position = Vector2(-680.0, 496.0)
		_floor_rect.size = Vector2(2640.0, 390.0)
		_floor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_floor_rect.z_index = -14
		_floor_mat = ShaderMaterial.new()
		_floor_mat.shader = floor_shader
		_floor_mat.set_shader_parameter("sand_tex", tex_sand)
		_floor_mat.set_shader_parameter("plane_left", -680.0)
		_floor_mat.set_shader_parameter("world_width", 2640.0)
		_floor_mat.set_shader_parameter("fog_color", _cfg["fog_col"])
		_floor_mat.set_shader_parameter("caustic_color", _cfg["caustic_col"])
		_floor_mat.set_shader_parameter("caustic_strength", float(_cfg["caustic_str"]))
		_floor_mat.set_shader_parameter("sand_tint", _cfg["sand_tint"])
		_floor_mat.set_shader_parameter("anchor_uv_y", clampf((Fighter.FLOOR_Y - 496.0) / 390.0, 0.05, 0.90))
		_floor_rect.material = _floor_mat
		host.add_child(_floor_rect)
		_nodes.append(_floor_rect)

	_init_wildlife()
	_sync_node_positions()
	_sync_uniforms()
	return true


func _init_wildlife() -> void:
	_manta = {}
	_fish_schools.clear()
	_jellies.clear()
	var kind: String = str(_cfg.get("wildlife", "reef"))
	var is_web: bool = OS.has_feature("web")

	if kind == "reef" or kind == "temple":
		_manta = {
			"x": GameState.vrandf_range(340.0, 920.0),
			"y": 236.0 if kind == "reef" else 206.0,
			"vx": 24.0 if kind == "reef" else 18.0,
			"phase": GameState.vrandf_range(0.0, TAU),
			"sc": 0.50 if kind == "reef" else 0.44,
			"tint": Color(0.32, 0.68, 0.78, 0.36) if kind == "reef" else Color(0.18, 0.58, 0.58, 0.28),
		}
		var counts: Array = [4 if is_web else 6, 3 if is_web else 5]
		var tints: Array = (
			[Color(0.84, 0.92, 0.90, 0.72), Color(0.88, 0.72, 0.80, 0.68)]
			if kind == "reef"
			else [Color(0.62, 0.88, 0.86, 0.56), Color(0.48, 0.78, 0.82, 0.52)]
		)
		var bases: Array = [Vector2(360.0, 290.0), Vector2(920.0, 335.0)]
		var dirs: Array = [1.0, -1.0]
		for si in range(2):
			var members: Array = []
			for _mi in range(int(counts[si])):
				members.append({
					"ox": GameState.vrandf_range(-56.0, 56.0),
					"oy": GameState.vrandf_range(-28.0, 28.0),
					"sz": GameState.vrandf_range(0.22, 0.34),
					"ph": GameState.vrandf_range(0.0, TAU),
					"panic": Vector2.ZERO,
				})
			_fish_schools.append({
				"cx": float(bases[si].x),
				"cy": float(bases[si].y),
				"vx": float(dirs[si]) * GameState.vrandf_range(44.0, 62.0),
				"tint": tints[si],
				"phase": GameState.vrandf_range(0.0, TAU),
				"members": members,
			})
	elif kind == "trench" or kind == "throne":
		var j_cnt: int = (3 if is_web else 5) if kind == "trench" else (2 if is_web else 4)
		var palette: Array = (
			[Color(0.36, 0.95, 1.0, 0.58), Color(0.86, 0.44, 1.0, 0.52)]
			if kind == "trench"
			else [Color(0.72, 0.48, 1.0, 0.42), Color(0.42, 0.86, 1.0, 0.36)]
		)
		for ji in range(j_cnt):
			var layer_str: String = "far" if (ji % 2 == 0) else "mid"
			_jellies.append({
				"x": lerpf(240.0, 1040.0, float(ji) / maxf(1.0, float(j_cnt - 1))) + GameState.vrandf_range(-55.0, 55.0),
				"y": GameState.vrandf_range(160.0, 340.0),
				"vx": GameState.vrandf_range(10.0, 20.0) * (1.0 if (ji % 2 == 0) else -1.0),
				"sc": GameState.vrandf_range(0.30, 0.46) if layer_str == "far" else GameState.vrandf_range(0.40, 0.56),
				"ph": GameState.vrandf_range(0.0, TAU),
				"tint": palette[ji % palette.size()],
				"layer": layer_str,
				"panic": Vector2.ZERO,
			})


## Smoothly shifts atmosphere colors for Kraken's Throne Boss Phase 2.
func set_boss_phase2(p_active: bool) -> void:
	boss_phase2 = p_active


## Returns the true optical parallax speed for a named layer (0.0 = infinity, 1.0 = combat plane, >1.0 = foreground).
func get_layer_parallax(kind: String) -> float:
	match kind:
		"sky":
			return PARALLAX_SKY
		"far":
			return PARALLAX_FAR
		"mid":
			return PARALLAX_MID
		"floor":
			return PARALLAX_FLOOR
		"fg":
			return PARALLAX_FG
	return 1.0


## Returns the world-space position offset for a layer so screen displacement equals -s * (cam - center).
func get_layer_world_offset(kind: String, p_cam_x: float = cam_x, p_cam_y: float = cam_y) -> Vector2:
	var s: float = get_layer_parallax(kind)
	var sy: float = lerpf(1.0, s, 0.75)
	return Vector2((p_cam_x - 640.0) * (1.0 - s), (p_cam_y - 360.0) * (1.0 - sy))


## Returns the screen-space X coordinate of a layer anchor at a given camera X position.
func get_layer_screen_x(kind: String, world_anchor_x: float, p_cam_x: float = cam_x) -> float:
	return (world_anchor_x + get_layer_world_offset(kind, p_cam_x, cam_y).x) - p_cam_x + 640.0


## Updates camera coordinates for parallax layers and shaders (horizon always remains 0.0 deg).
func set_camera_pos(p: Vector2) -> void:
	cam_x = p.x
	cam_y = p.y
	_sync_node_positions()
	_sync_uniforms()
	_queue_layers()


## Returns true screen-space X deltas [sky, far, mid, floor, fg] at cam_x_val relative to center.
func get_parallax_offsets(cam_x_val: float) -> Array[float]:
	return [
		get_layer_screen_x("sky", 640.0, cam_x_val) - 640.0,
		get_layer_screen_x("far", 640.0, cam_x_val) - 640.0,
		get_layer_screen_x("mid", 640.0, cam_x_val) - 640.0,
		get_layer_screen_x("floor", 640.0, cam_x_val) - 640.0,
		get_layer_screen_x("fg", 640.0, cam_x_val) - 640.0,
	]


## Scatters fish schools / jellyfish and bends nearby swaying kelp fronds outward from combat impacts.
func scatter_wildlife(world_pos: Vector2, strength: float = 1.0) -> void:
	if not active:
		return
	var st: float = clampf(strength, 0.3, 1.8)
	for sch in _fish_schools:
		var sx: float = float(sch["cx"])
		var away_dir: float = 1.0 if sx >= world_pos.x else -1.0
		if absf(sx - world_pos.x) < 420.0:
			sch["vx"] = away_dir * maxf(absf(float(sch["vx"])), 155.0 * st)
			for m in sch["members"]:
				m["panic"] = Vector2(
					away_dir * GameState.vrandf_range(45.0, 125.0) * st,
					GameState.vrandf_range(-52.0, 32.0) * st
				)
	for j in _jellies:
		var jx: float = float(j["x"])
		if absf(jx - world_pos.x) < 440.0:
			var away_j: float = 1.0 if jx >= world_pos.x else -1.0
			j["panic"] = Vector2(
				away_j * GameState.vrandf_range(55.0, 115.0) * st,
				GameState.vrandf_range(-42.0, -14.0) * st
			)
	for kn in _kelp_nodes:
		var kx: float = float(kn["base_x"])
		var dist: float = absf(kx - world_pos.x)
		if dist < 440.0:
			var push_dir: float = 1.0 if kx >= world_pos.x else -1.0
			var k_falloff: float = 1.0 - (dist / 440.0)
			kn["push"] = clampf(float(kn["push"]) + push_dir * 1.45 * st * k_falloff, -2.4, 2.4)


func set_climax_heat(heat: float) -> void:
	climax_heat = clampf(heat, 0.0, 1.0)


func step(dt: float) -> void:
	if not active or paused:
		return
	time += dt
	var target_p2: float = 1.0 if (stage_id == GameState.StageId.KRAKEN_THRONE and boss_phase2) else 0.0
	_phase2_blend = lerpf(_phase2_blend, target_p2, clampf(dt * 2.5, 0.0, 1.0))

	# Giant manta glides smoothly behind mid-ground reef/colonnade
	if not _manta.is_empty():
		_manta["x"] = float(_manta["x"]) + float(_manta["vx"]) * dt
		if float(_manta["vx"]) > 0.0 and float(_manta["x"]) > 1520.0:
			_manta["x"] = -240.0
		elif float(_manta["vx"]) < 0.0 and float(_manta["x"]) < -240.0:
			_manta["x"] = 1520.0

	# Coordinated fish schools swim & recover smoothly from scatter bursts
	for sch in _fish_schools:
		var cur_vx: float = float(sch["vx"])
		var base_spd: float = 52.0 * (1.0 if cur_vx >= 0.0 else -1.0)
		sch["vx"] = lerpf(cur_vx, base_spd, clampf(dt * 1.6, 0.0, 1.0))
		sch["cx"] = float(sch["cx"]) + float(sch["vx"]) * dt
		if float(sch["cx"]) > 1480.0:
			sch["cx"] = -200.0
		elif float(sch["cx"]) < -200.0:
			sch["cx"] = 1480.0
		for m in sch["members"]:
			m["panic"] = Vector2(m["panic"]).lerp(Vector2.ZERO, clampf(dt * 2.1, 0.0, 1.0))

	# Bioluminescent jellyfish drift gracefully and recover from combat shockwaves
	for j in _jellies:
		j["x"] = float(j["x"]) + float(j["vx"]) * dt
		if float(j["vx"]) > 0.0 and float(j["x"]) > 1480.0:
			j["x"] = -200.0
		elif float(j["vx"]) < 0.0 and float(j["x"]) < -200.0:
			j["x"] = 1480.0
		j["panic"] = Vector2(j["panic"]).lerp(Vector2.ZERO, clampf(dt * 1.8, 0.0, 1.0))

	# Update kelp shockwave bend decay and synchronize node transforms
	for kn in _kelp_nodes:
		kn["push"] = lerpf(float(kn["push"]), 0.0, clampf(dt * 3.2, 0.0, 1.0))
		var mat: ShaderMaterial = kn["mat"]
		if mat != null:
			mat.set_shader_parameter("blast_push", float(kn["push"]))

	_sync_node_positions()
	_sync_uniforms()
	_queue_layers()


## Keeps child nodes (god-rays, kelp) locked to their exact parent parallax plane with zero frame lag.
func _sync_node_positions() -> void:
	if _godrays_rect != null:
		_godrays_rect.position = Vector2(-680.0, -240.0) + get_layer_world_offset("sky")
	var mid_off: Vector2 = get_layer_world_offset("mid")
	for kn in _kelp_nodes:
		var spr: Sprite2D = kn["node"]
		if is_instance_valid(spr):
			spr.position = Vector2(float(kn["base_x"]), float(kn["base_y"])) + mid_off


func _sync_uniforms() -> void:
	var p2: float = _phase2_blend
	if _godrays_mat != null:
		var rc: Color = _cfg.get("ray_col", Color(0.68, 0.99, 1.0, 1.0))
		var ri: float = float(_cfg.get("ray_int", 0.24))
		if stage_id == GameState.StageId.KRAKEN_THRONE and p2 > 0.005:
			rc = rc.lerp(Color(1.0, 0.32, 0.34, 1.0), p2)
			ri = lerpf(ri, 0.26, p2)
		_godrays_mat.set_shader_parameter("ray_color", rc)
		_godrays_mat.set_shader_parameter("intensity", ri)
		_godrays_mat.set_shader_parameter("cam_x", cam_x)
		_godrays_mat.set_shader_parameter("time", time)
		_godrays_mat.set_shader_parameter("climax_heat", climax_heat)
	if _floor_mat != null:
		var fc: Color = _cfg.get("fog_col", Color(0.06, 0.36, 0.48, 1.0))
		var cc: Color = _cfg.get("caustic_col", Color(0.76, 0.99, 1.0, 1.0))
		if stage_id == GameState.StageId.KRAKEN_THRONE and p2 > 0.005:
			fc = fc.lerp(Color(0.18, 0.03, 0.08, 1.0), p2)
			cc = cc.lerp(Color(1.0, 0.34, 0.30, 1.0), p2)
		_floor_mat.set_shader_parameter("fog_color", fc)
		_floor_mat.set_shader_parameter("caustic_color", cc)
		_floor_mat.set_shader_parameter("cam_x", cam_x)
		_floor_mat.set_shader_parameter("time", time)
		_floor_mat.set_shader_parameter("climax_heat", climax_heat)


func _queue_layers() -> void:
	if _layer_sky != null:
		_layer_sky.queue_redraw()
	if _layer_far != null:
		_layer_far.queue_redraw()
	if _layer_mid != null:
		_layer_mid.queue_redraw()


func _draw_jellies(canvas: CanvasItem, layer_name: String, off_x: float, off_y: float) -> void:
	if tex_jelly == null or _jellies.is_empty():
		return
	var jw: float = float(tex_jelly.get_width())
	var jh: float = float(tex_jelly.get_height())
	for j in _jellies:
		if str(j["layer"]) != layer_name:
			continue
		var ph: float = float(j["ph"])
		var pan: Vector2 = j["panic"]
		var jx: float = float(j["x"]) + off_x + pan.x
		var jy: float = float(j["y"]) + off_y + sin(time * 0.95 + ph) * 18.0 + pan.y
		var pulse: float = 1.0 + sin(time * 2.2 + ph) * 0.08
		var sc: float = float(j["sc"])
		var tilt: float = sin(time * 0.8 + ph) * 0.09
		var col: Color = j["tint"]
		if stage_id == GameState.StageId.KRAKEN_THRONE and _phase2_blend > 0.01:
			col = col.lerp(Color(1.0, 0.34, 0.38, col.a), _phase2_blend)
		canvas.draw_set_transform(Vector2(jx, jy), tilt, Vector2(pulse, 1.0 / pulse))
		canvas.draw_texture_rect(tex_jelly, Rect2(-jw * sc * 0.5, -jh * sc * 0.42, jw * sc, jh * sc), false, col)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_layer(canvas: CanvasItem, kind: String) -> void:
	if not active:
		return
	var min_x: float = -720.0
	var max_x: float = 2000.0
	var span_w: float = max_x - min_x

	match kind:
		"sky":
			if tex_sky == null:
				return
			var off: Vector2 = get_layer_world_offset("sky")
			var off_x: float = off.x
			var off_y: float = off.y
			canvas.draw_rect(Rect2(min_x, -420.0, span_w, 420.0), _cfg["sky_top"])
			canvas.draw_rect(Rect2(min_x, 540.0, span_w, 480.0), _cfg["sky_bot"])
			var sw: float = 1620.0
			var sh: float = 640.0
			var sx: float = -170.0 + off_x
			canvas.draw_texture_rect(tex_sky, Rect2(sx, -80.0 + off_y, sw, sh), false)
			# Seamless mirrored extension for ultra-wide mobile viewports
			if sx > min_x:
				canvas.draw_set_transform(Vector2(sx, 0.0), 0.0, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(tex_sky, Rect2(0.0, -80.0 + off_y, sw, sh), false)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if sx + sw < max_x:
				canvas.draw_set_transform(Vector2(sx + sw * 2.0, 0.0), 0.0, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(tex_sky, Rect2(0.0, -80.0 + off_y, sw, sh), false)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		"far":
			var off: Vector2 = get_layer_world_offset("far")
			var off_x: float = off.x
			var off_y: float = off.y
			if tex_far != null:
				var fw: float = 1480.0
				var fh: float = float(_cfg["far_h"])
				var fy: float = float(_cfg["far_y"]) + off_y
				var fx: float = -100.0 + off_x
				var ftint: Color = _cfg["far_tint"]
				canvas.draw_texture_rect(tex_far, Rect2(fx, fy, fw, fh), false, ftint)
				if fx > min_x:
					canvas.draw_set_transform(Vector2(fx, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect(tex_far, Rect2(0.0, fy, fw, fh), false, ftint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if fx + fw < max_x:
					canvas.draw_set_transform(Vector2(fx + fw * 2.0, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect(tex_far, Rect2(0.0, fy, fw, fh), false, ftint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Giant painted manta gliding BEHIND mid-ground reefs/colonnade, locked to Layer 1 parallax
			if tex_manta != null and not _manta.is_empty():
				var mx: float = float(_manta["x"]) + off_x
				var my: float = float(_manta["y"]) + off_y + sin(time * 0.85 + float(_manta["phase"])) * 16.0
				var flap_y: float = 1.0 + sin(time * 2.1 + float(_manta["phase"])) * 0.08
				var sc: float = float(_manta["sc"])
				var dir_m: float = 1.0 if float(_manta["vx"]) >= 0.0 else -1.0
				var mw: float = float(tex_manta.get_width()) * sc
				var mh: float = float(tex_manta.get_height()) * sc
				canvas.draw_set_transform(Vector2(mx, my), sin(time * 0.7 + float(_manta["phase"])) * 0.05, Vector2(dir_m, flap_y))
				canvas.draw_texture_rect(tex_manta, Rect2(-mw * 0.5, -mh * 0.5, mw, mh), false, _manta["tint"])
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			_draw_jellies(canvas, "far", off_x, off_y)

			# Soft feathered atmospheric depth clouds separating Layer 1 from Layer 2 (no hard horizontal edge)
			if GameState.tex_glow != null:
				var cloud_col: Color = _cfg["cloud_col"]
				var cloud_xs: Array = [-40.0, 390.0, 820.0, 1250.0]
				var cloud_ys: Array = [445.0, 468.0, 438.0, 462.0]
				for ci in range(cloud_xs.size()):
					var cx: float = float(cloud_xs[ci]) + off_x
					var cy: float = float(cloud_ys[ci]) + off_y
					canvas.draw_texture_rect(GameState.tex_glow, Rect2(cx - 380.0, cy - 110.0, 760.0, 220.0), false, cloud_col)
				if stage_id == GameState.StageId.KRAKEN_THRONE:
					var lava_col := Color(0.95, 0.30, 0.14, 0.10 + 0.16 * _phase2_blend)
					var l_pulse: float = 0.85 + 0.15 * sin(time * 2.4)
					canvas.draw_texture_rect(GameState.tex_glow, Rect2(640.0 + off_x - 360.0, 470.0 + off_y - 95.0, 720.0, 190.0), false, Color(lava_col.r, lava_col.g, lava_col.b, lava_col.a * l_pulse))

		"mid":
			var off: Vector2 = get_layer_world_offset("mid")
			var off_x: float = off.x
			var off_y: float = off.y
			if tex_mid != null:
				var mw_r: float = 1480.0
				var mh_r: float = float(_cfg["mid_h"])
				var my_r: float = float(_cfg["mid_y"]) + off_y
				var mx_r: float = -100.0 + off_x
				canvas.draw_texture_rect(tex_mid, Rect2(mx_r, my_r, mw_r, mh_r), false)
				if mx_r > min_x:
					canvas.draw_set_transform(Vector2(mx_r, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect(tex_mid, Rect2(0.0, my_r, mw_r, mh_r), false)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if mx_r + mw_r < max_x:
					canvas.draw_set_transform(Vector2(mx_r + mw_r * 2.0, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect(tex_mid, Rect2(0.0, my_r, mw_r, mh_r), false)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Coordinated flocking schools of painted reef/temple fish, locked to Layer 2 parallax
			if tex_fish != null and not _fish_schools.is_empty():
				var fw_s: float = float(tex_fish.get_width())
				var fh_s: float = float(tex_fish.get_height())
				for sch in _fish_schools:
					var sc_dir: float = 1.0 if float(sch["vx"]) >= 0.0 else -1.0
					var tint: Color = sch["tint"]
					var scx: float = float(sch["cx"]) + off_x
					var scy: float = float(sch["cy"]) + off_y + sin(time * 1.4 + float(sch["phase"])) * 14.0
					for m in sch["members"]:
						var pan: Vector2 = m["panic"]
						var fx_m: float = scx + float(m["ox"]) + pan.x
						var fy_m: float = scy + float(m["oy"]) + pan.y + sin(time * 3.2 + float(m["ph"])) * 6.0
						var sz: float = float(m["sz"])
						var wobble_x: float = 1.0 + sin(time * 8.5 + float(m["ph"])) * 0.07
						canvas.draw_set_transform(Vector2(fx_m, fy_m), sin(time * 2.4 + float(m["ph"])) * 0.08, Vector2(sc_dir * wobble_x, 1.0))
						canvas.draw_texture_rect(tex_fish, Rect2(-fw_s * sz * 0.5, -fh_s * sz * 0.5, fw_s * sz, fh_s * sz), false, tint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			_draw_jellies(canvas, "mid", off_x, off_y)


## Draws out-of-focus backlit foreground framing at 1.28x parallax along outer screen corners (z = 12).
func draw_foreground(canvas: CanvasItem, cam_x_val: float) -> void:
	if not active or tex_fg == null:
		return
	var off_x: float = get_layer_world_offset("fg", cam_x_val, cam_y).x
	var sway_l: float = sin(time * 1.15) * 8.0
	var sway_r: float = sin(time * 1.05 + 1.8) * 8.0
	var fw: float = 340.0
	var fh: float = 280.0
	var fg_a: float = float(_cfg.get("fg_alpha", 0.68))
	# Tucked cleanly at lower outer corners so center arena & mobile touch zones stay clear
	canvas.draw_texture_rect(tex_fg, Rect2(-180.0 + off_x + sway_l, 528.0, fw, fh), false, Color(1.0, 1.0, 1.0, fg_a))
	canvas.draw_set_transform(Vector2(1460.0 + off_x + sway_r, 528.0), 0.0, Vector2(-1.0, 1.0))
	canvas.draw_texture_rect(tex_fg, Rect2(0.0, 0.0, fw, fh), false, Color(1.0, 1.0, 1.0, fg_a))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class _DioramaCanvas extends Node2D:
	var diorama: StageDiorama = null
	var layer_kind: String = "sky"

	func _draw() -> void:
		if diorama != null:
			diorama._draw_layer(self, layer_kind)
