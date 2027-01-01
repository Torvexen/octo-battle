class_name StageDiorama
extends RefCounted
## Native-resolution 2.5D horizon-split parallax diorama subsystem for all 5 battle arenas
## (including the Sunken Galleon Hold breach arena).
## Uses each stage's intact painted bg_*.jpg for both the crisp upper backdrop (0.42x) and
## the razor-sharp 1:1 linear perspective seafloor (0.42x locked at horizon -> 1.00x locked
## at Fighter.FLOOR_Y -> 1.26x at screen bottom). Adds volumetric god-rays (0.18x), living
## mid-water wildlife & GPU-swaying shockwave-reactive kelp (0.68x), and soft outer foreground
## corner silhouettes (1.28x). Uses GameState.visual_rng exclusively for replay determinism.

const PARALLAX_RAYS: float = 0.18
const PARALLAX_BACK: float = 0.42
const PARALLAX_MID: float = 0.68
const PARALLAX_FLOOR: float = 1.00
const PARALLAX_FG: float = 1.28

const BG_LEFT: float = -140.0
const BG_W: float = 1560.0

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
var _mood_tint: Color = Color.WHITE
var _mood_str: float = 0.0
var _mood_timer: float = 0.0
var _mood_dur: float = 0.40
var _gfx_tier: int = 2
var _back_last_cam_x: float = -9999.0
var _back_last_p2: float = -1.0
var _back_last_vp_x: float = -1.0

var tex_bg: Texture2D = null
var tex_fg: Texture2D = null
var tex_manta: Texture2D = null
var tex_fish: Texture2D = null
var tex_kelp: Texture2D = null
var tex_jelly: Texture2D = null

var _cfg: Dictionary = {}
var _nodes: Array[Node] = []
var _layer_back: _DioramaCanvas = null
var _layer_mid: _DioramaCanvas = null
var _godrays_rect: ColorRect = null
var _godrays_mat: ShaderMaterial = null
var _floor_rect: ColorRect = null
var _floor_mat: ShaderMaterial = null
var _kelp_nodes: Array[Dictionary] = []

var _manta: Dictionary = {}
var _fish_schools: Array[Dictionary] = []
var _jellies: Array[Dictionary] = []
var _galleon_eyes: Array[Dictionary] = []
var _galleon_mist: Array[Dictionary] = []


## Returns true if the given stage_id has the 2.5D horizon-split diorama enabled.
static func supports_stage(p_stage_id: int) -> bool:
	return (
		p_stage_id == GameState.StageId.CORAL_REEF
		or p_stage_id == GameState.StageId.SUNKEN_TEMPLE
		or p_stage_id == GameState.StageId.ABYSSAL_TRENCH
		or p_stage_id == GameState.StageId.KRAKEN_THRONE
		or p_stage_id == GameState.StageId.SUNKEN_GALLEON
	)


## Returns per-stage intact painted background, exact horizon split, lighting, and wildlife config.
static func _get_stage_config(p_stage_id: int) -> Dictionary:
	match p_stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			return {
				"bg_file": "res://assets/bg_sunken_temple.jpg",
				"fg_file": "res://assets/stages/sunken_temple/fg_frame.png",
				"floor_v0": 0.765,
				"horizon_y": 544.0,
				"bg_top_y": -32.0,
				"floor_span_h": 188.0,
				"sky_top": Color("#052c38"),
				"sky_bot": Color("#0b3a44"),
				"ray_col": Color(0.42, 0.98, 0.92, 1.0),
				"ray_int": 0.20,
				"caustic_col": Color(0.42, 0.99, 0.90, 1.0),
				"caustic_str": 0.27,
				"kelp_mod": Color(0.46, 0.76, 0.70, 0.68),
				"fg_alpha": 0.52,
				"wildlife": "temple",
			}
		GameState.StageId.ABYSSAL_TRENCH:
			return {
				"bg_file": "res://assets/bg_abyssal_trench.jpg",
				"fg_file": "res://assets/stages/abyssal_trench/fg_frame.png",
				"floor_v0": 0.742,
				"horizon_y": 536.0,
				"bg_top_y": -42.0,
				"floor_span_h": 202.0,
				"sky_top": Color("#05081d"),
				"sky_bot": Color("#09112c"),
				"ray_col": Color(0.44, 0.58, 1.0, 1.0),
				"ray_int": 0.17,
				"caustic_col": Color(0.28, 0.90, 1.0, 1.0),
				"caustic_str": 0.20,
				"kelp_mod": Color(0.44, 0.60, 0.94, 0.68),
				"fg_alpha": 0.58,
				"wildlife": "trench",
			}
		GameState.StageId.SUNKEN_GALLEON:
			return {
				"bg_file": "res://assets/bg_sunken_galleon.jpg",
				"fg_file": "res://assets/stages/sunken_galleon/fg_frame.png",
				"floor_v0": 0.768,
				"horizon_y": 546.0,
				"bg_top_y": -48.0,
				"floor_span_h": 186.0,
				"sky_top": Color("#08161e"),
				"sky_bot": Color("#07151a"),
				"ray_col": Color(0.32, 0.96, 0.78, 1.0),
				"ray_int": 0.21,
				"caustic_col": Color(0.30, 0.95, 0.76, 1.0),
				"caustic_str": 0.24,
				"kelp_mod": Color(0.24, 0.56, 0.48, 0.64),
				"fg_alpha": 0.62,
				"wildlife": "galleon",
			}
		GameState.StageId.KRAKEN_THRONE:
			return {
				"bg_file": "res://assets/bg_kraken_throne.jpg",
				"fg_file": "res://assets/stages/kraken_throne/fg_frame.png",
				"floor_v0": 0.812,
				"horizon_y": 550.0,
				"bg_top_y": -46.0,
				"floor_span_h": 178.0,
				"sky_top": Color("#051224"),
				"sky_bot": Color("#080d1e"),
				"ray_col": Color(0.40, 0.84, 0.98, 1.0),
				"ray_int": 0.19,
				"caustic_col": Color(0.56, 0.44, 1.0, 1.0),
				"caustic_str": 0.22,
				"kelp_mod": Color(0.26, 0.20, 0.46, 0.60),
				"fg_alpha": 0.58,
				"wildlife": "throne",
			}
		_:
			return {
				"bg_file": "res://assets/bg_coral_reef.jpg",
				"fg_file": "res://assets/stages/coral_reef/fg_coral.png",
				"floor_v0": 0.745,
				"horizon_y": 536.0,
				"bg_top_y": -48.0,
				"floor_span_h": 200.0,
				"sky_top": Color("#084f6b"),
				"sky_bot": Color("#0d586e"),
				"ray_col": Color(0.68, 0.99, 1.0, 1.0),
				"ray_int": 0.23,
				"caustic_col": Color(0.78, 0.99, 1.0, 1.0),
				"caustic_str": 0.30,
				"kelp_mod": Color(0.72, 0.88, 0.86, 0.76),
				"fg_alpha": 0.56,
				"wildlife": "reef",
			}


## Removes all spawned diorama child nodes from host cleanly.
func cleanup() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n is _DioramaCanvas:
				(n as _DioramaCanvas).diorama = null
			n.queue_free()
	_nodes.clear()
	_kelp_nodes.clear()
	_jellies.clear()
	_fish_schools.clear()
	_galleon_eyes.clear()
	_galleon_mist.clear()
	_manta = {}
	_layer_back = null
	_layer_mid = null
	_godrays_rect = null
	_godrays_mat = null
	_floor_rect = null
	_floor_mat = null
	host = null
	active = false


## Initializes the native-resolution 2.5D diorama for p_stage_id under p_host.
func setup(p_host: Node2D, p_stage_id: int) -> bool:
	cleanup()
	host = p_host
	stage_id = p_stage_id
	if not supports_stage(p_stage_id):
		return false

	_cfg = _get_stage_config(p_stage_id)
	tex_bg = GameState.load_texture(str(_cfg["bg_file"]))
	tex_fg = GameState.load_texture(str(_cfg["fg_file"]))
	tex_manta = GameState.load_texture("res://assets/stages/coral_reef/manta.png")
	tex_fish = GameState.load_texture("res://assets/stages/coral_reef/fish.png")
	tex_kelp = GameState.load_texture("res://assets/stages/coral_reef/kelp.png")
	tex_jelly = GameState.load_texture("res://assets/stages/abyssal_trench/jelly.png")

	if tex_bg == null:
		return false

	active = true
	_gfx_tier = GameState.get_effective_graphics_tier()
	time = 0.0
	climax_heat = 0.0
	boss_phase2 = false
	_phase2_blend = 0.0
	_back_last_cam_x = -9999.0
	_back_last_p2 = -1.0
	_back_last_vp_x = -1.0

	# Layer 0: Intact high-res painted upper backdrop (z = -30, parallax 0.42x)
	_layer_back = _DioramaCanvas.new()
	_layer_back.diorama = self
	_layer_back.layer_kind = "back"
	_layer_back.z_index = -30
	host.add_child(_layer_back)
	_nodes.append(_layer_back)

	# Layer 1: Subtle volumetric diagonal god-rays over water only (z = -24, parallax 0.18x)
	var ray_shader: Shader = load("res://shaders/ocean_godrays.gdshader") as Shader
	if ray_shader != null:
		_godrays_rect = ColorRect.new()
		_godrays_rect.position = Vector2(-320.0, -80.0)
		_godrays_rect.size = Vector2(1920.0, 620.0)
		_godrays_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_godrays_rect.z_index = -24
		_godrays_mat = ShaderMaterial.new()
		_godrays_mat.shader = ray_shader
		_godrays_mat.set_shader_parameter("ray_color", _cfg["ray_col"])
		_godrays_mat.set_shader_parameter("intensity", float(_cfg["ray_int"]))
		_godrays_mat.set_shader_parameter("low_gpu", 1.0 if _gfx_tier <= 1 else 0.0)
		_godrays_rect.material = _godrays_mat
		host.add_child(_godrays_rect)
		_nodes.append(_godrays_rect)

	# Layer 2: Living mid-water wildlife (z = -18, parallax 0.68x)
	_layer_mid = _DioramaCanvas.new()
	_layer_mid.diorama = self
	_layer_mid.layer_kind = "mid"
	_layer_mid.z_index = -18
	host.add_child(_layer_mid)
	_nodes.append(_layer_mid)

	# GPU-swaying kelp accents tucked organically into outer corners (z = -16, locked to mid 0.68x)
	var sway_shader: Shader = load("res://shaders/water_sway.gdshader") as Shader
	if tex_kelp != null:
		var specs: Array = [
			{"x": 116.0, "y": 560.0, "sc": 0.48, "flip": false, "ph": 0.3},
			{"x": 188.0, "y": 564.0, "sc": 0.38, "flip": true, "ph": 1.8},
			{"x": 1092.0, "y": 564.0, "sc": 0.40, "flip": false, "ph": 2.4},
			{"x": 1164.0, "y": 560.0, "sc": 0.50, "flip": true, "ph": 3.5},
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
			if sway_shader != null and _gfx_tier >= 2:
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

	# Layer 3: Razor-sharp native-resolution perspective seafloor (z = -14)
	# Exact depth lock: 0.42x at horizon_y -> 1.00x at Fighter.FLOOR_Y -> 1.26x at y=720
	var floor_shader: Shader = load("res://shaders/seafloor_25d.gdshader") as Shader
	if floor_shader != null:
		var hy: float = float(_cfg["horizon_y"])
		var f_top: float = hy - 4.0
		var f_h: float = 380.0
		var f_bot: float = 1.26
		var ratio_y: float = clampf((Fighter.FLOOR_Y - hy) / maxf(720.0 - hy, 60.0), 0.05, 0.90)
		var ratio_k: float = clampf((PARALLAX_FLOOR - PARALLAX_BACK) / (f_bot - PARALLAX_BACK), 0.05, 0.95)
		var depth_exp: float = log(ratio_k) / log(ratio_y)

		_floor_rect = ColorRect.new()
		_floor_rect.position = Vector2(-440.0, f_top)
		_floor_rect.size = Vector2(2160.0, f_h)
		_floor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_floor_rect.z_index = -14
		_floor_mat = ShaderMaterial.new()
		_floor_mat.shader = floor_shader
		_floor_mat.set_shader_parameter("floor_tex", tex_bg)
		_floor_mat.set_shader_parameter("plane_left", -440.0)
		_floor_mat.set_shader_parameter("world_width", 2160.0)
		_floor_mat.set_shader_parameter("plane_top", f_top)
		_floor_mat.set_shader_parameter("plane_height", f_h)
		_floor_mat.set_shader_parameter("bg_left", BG_LEFT)
		_floor_mat.set_shader_parameter("bg_w", BG_W)
		_floor_mat.set_shader_parameter("horizon_y", hy)
		_floor_mat.set_shader_parameter("floor_span_h", float(_cfg["floor_span_h"]))
		_floor_mat.set_shader_parameter("floor_v0", float(_cfg["floor_v0"]))
		_floor_mat.set_shader_parameter("depth_back", PARALLAX_BACK)
		_floor_mat.set_shader_parameter("depth_bottom", f_bot)
		_floor_mat.set_shader_parameter("depth_exp", depth_exp)
		_floor_mat.set_shader_parameter("caustic_color", _cfg["caustic_col"])
		_floor_mat.set_shader_parameter("caustic_strength", float(_cfg["caustic_str"]))
		_floor_mat.set_shader_parameter("tint_color", Color.WHITE)
		_floor_mat.set_shader_parameter("low_gpu", 1.0 if _gfx_tier <= 1 else 0.0)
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
	_galleon_eyes.clear()
	_galleon_mist.clear()
	var kind: String = str(_cfg.get("wildlife", "reef"))
	var is_web: bool = OS.has_feature("web")

	if kind == "reef" or kind == "temple":
		_manta = {
			"x": GameState.vrandf_range(360.0, 920.0),
			"y": 218.0 if kind == "reef" else 198.0,
			"vx": 22.0 if kind == "reef" else 17.0,
			"phase": GameState.vrandf_range(0.0, TAU),
			"sc": 0.44 if kind == "reef" else 0.40,
			"tint": Color(0.28, 0.66, 0.78, 0.34) if kind == "reef" else Color(0.18, 0.56, 0.58, 0.28),
		}
		var counts: Array = [2, 2] if _gfx_tier == 0 else ([3, 2] if _gfx_tier == 1 else [4 if is_web else 5, 3 if is_web else 4])
		var tints: Array = (
			[Color(0.86, 0.94, 0.92, 0.72), Color(0.90, 0.74, 0.80, 0.68)]
			if kind == "reef"
			else [Color(0.64, 0.90, 0.86, 0.58), Color(0.50, 0.80, 0.84, 0.52)]
		)
		var bases: Array = [Vector2(360.0, 275.0), Vector2(920.0, 320.0)]
		var dirs: Array = [1.0, -1.0]
		for si in range(2):
			var members: Array = []
			for _mi in range(int(counts[si])):
				members.append({
					"ox": GameState.vrandf_range(-52.0, 52.0),
					"oy": GameState.vrandf_range(-26.0, 26.0),
					"sz": GameState.vrandf_range(0.20, 0.32),
					"ph": GameState.vrandf_range(0.0, TAU),
					"panic": Vector2.ZERO,
				})
			_fish_schools.append({
				"cx": float(bases[si].x),
				"cy": float(bases[si].y),
				"vx": float(dirs[si]) * GameState.vrandf_range(40.0, 58.0),
				"tint": tints[si],
				"phase": GameState.vrandf_range(0.0, TAU),
				"members": members,
			})
	elif kind == "galleon":
		# Translucent spectral fish drifting gently through the stern cavern
		var g_cnt: int = 2 if _gfx_tier == 0 else (3 if (_gfx_tier == 1 or is_web) else 5)
		var g_members: Array = []
		for _gi in range(g_cnt):
			g_members.append({
				"ox": GameState.vrandf_range(-56.0, 56.0),
				"oy": GameState.vrandf_range(-28.0, 28.0),
				"sz": GameState.vrandf_range(0.18, 0.28),
				"ph": GameState.vrandf_range(0.0, TAU),
				"panic": Vector2.ZERO,
			})
		_fish_schools.append({
			"cx": 640.0,
			"cy": 286.0,
			"vx": 32.0,
			"tint": Color(0.45, 1.0, 0.85, 0.42),
			"phase": GameState.vrandf_range(0.0, TAU),
			"members": g_members,
		})
		# Slow ghostly jellyfish / spirit wisps floating across the shattered gothic windows
		var g_j_tints: Array = [Color(0.32, 1.0, 0.78, 0.34), Color(0.95, 0.86, 0.45, 0.28)]
		for gji in range(2):
			_jellies.append({
				"x": 420.0 + float(gji) * 440.0 + GameState.vrandf_range(-40.0, 40.0),
				"y": GameState.vrandf_range(175.0, 290.0),
				"vx": (14.0 if gji == 0 else -12.0),
				"sc": GameState.vrandf_range(0.30, 0.40),
				"ph": GameState.vrandf_range(0.0, TAU),
				"tint": g_j_tints[gji],
				"panic": Vector2.ZERO,
			})
		# Kid-friendly blinking glowing eyes anchored in UV space inside the dark gunport shadows (0.42x back plane)
		var eye_uvs: Array = [
			{"u": 0.070, "v": 0.500, "col": Color(0.34, 1.0, 0.78, 1.0), "sep": 6.2, "r": 2.8},
			{"u": 0.701, "v": 0.540, "col": Color(1.0, 0.88, 0.42, 1.0), "sep": 5.2, "r": 2.6},
			{"u": 0.919, "v": 0.505, "col": Color(0.38, 0.98, 0.84, 1.0), "sep": 6.2, "r": 2.8},
		]
		for ei in range(eye_uvs.size()):
			var es: Dictionary = eye_uvs[ei]
			_galleon_eyes.append({
				"u": float(es["u"]),
				"v": float(es["v"]),
				"col": es["col"],
				"sep": float(es["sep"]),
				"r": float(es["r"]),
				"blink_cd": GameState.vrandf_range(1.6, 4.8),
				"blink_t": 0.0,
				"scare_t": 0.0,
				"phase": GameState.vrandf_range(0.0, TAU),
			})
		# Subtle low creeping spectral floor mist wisps along the back deck ledge
		var m_cnt: int = 3 if is_web else 4
		for mi in range(m_cnt):
			_galleon_mist.append({
				"x": lerpf(160.0, 1120.0, float(mi) / maxf(1.0, float(m_cnt - 1))),
				"oy": GameState.vrandf_range(-10.0, 6.0),
				"vx": GameState.vrandf_range(14.0, 26.0) * (1.0 if mi % 2 == 0 else -1.0),
				"w": GameState.vrandf_range(240.0, 340.0),
				"h": GameState.vrandf_range(54.0, 74.0),
				"a": GameState.vrandf_range(0.16, 0.22),
				"ph": GameState.vrandf_range(0.0, TAU),
			})
	elif kind == "trench" or kind == "throne":
		var j_cnt: int = (2 if is_web else 3) if kind == "trench" else (2 if is_web else 3)
		var palette: Array = (
			[Color(0.38, 0.95, 1.0, 0.58), Color(0.86, 0.46, 1.0, 0.52)]
			if kind == "trench"
			else [Color(0.72, 0.48, 1.0, 0.42), Color(0.42, 0.86, 1.0, 0.36)]
		)
		for ji in range(j_cnt):
			_jellies.append({
				"x": lerpf(280.0, 1000.0, float(ji) / maxf(1.0, float(j_cnt - 1))) + GameState.vrandf_range(-40.0, 40.0),
				"y": GameState.vrandf_range(165.0, 325.0),
				"vx": GameState.vrandf_range(10.0, 18.0) * (1.0 if (ji % 2 == 0) else -1.0),
				"sc": GameState.vrandf_range(0.34, 0.48),
				"ph": GameState.vrandf_range(0.0, TAU),
				"tint": palette[ji % palette.size()],
				"panic": Vector2.ZERO,
			})


## Smoothly shifts atmosphere colors for Kraken's Throne Boss Phase 2.
func set_boss_phase2(p_active: bool) -> void:
	boss_phase2 = p_active


## Returns the true optical parallax speed for a named layer (0.0 = infinity, 1.0 = combat plane, >1.0 = foreground).
func get_layer_parallax(kind: String) -> float:
	match kind:
		"rays", "sky":
			return PARALLAX_RAYS
		"back", "far":
			return PARALLAX_BACK
		"mid":
			return PARALLAX_MID
		"floor":
			return PARALLAX_FLOOR
		"fg":
			return PARALLAX_FG
	return 1.0


## Returns the world-space position offset for a layer so screen displacement equals -s * (cam - center).
## Keeps vertical offset locked at 0.0 for backdrop, mid, floor, and fg so mobile cam_y shifts never shear the horizon.
func get_layer_world_offset(kind: String, p_cam_x: float = cam_x, p_cam_y: float = cam_y) -> Vector2:
	var s: float = get_layer_parallax(kind)
	var oy: float = (p_cam_y - 360.0) * 0.15 if (kind == "rays" or kind == "sky") else 0.0
	return Vector2((p_cam_x - 640.0) * (1.0 - s), oy)


## Returns the screen-space X coordinate of a layer anchor at a given camera X position.
func get_layer_screen_x(kind: String, world_anchor_x: float, p_cam_x: float = cam_x) -> float:
	return (world_anchor_x + get_layer_world_offset(kind, p_cam_x, cam_y).x) - p_cam_x + 640.0


## Evaluates the seafloor shader's exact parallax speed depth_k at world coordinate y.
func get_floor_depth_at_y(world_y: float) -> float:
	if _cfg.is_empty():
		return 1.0
	var hy: float = float(_cfg["horizon_y"])
	var f_bot: float = 1.26
	var ratio_y: float = clampf((Fighter.FLOOR_Y - hy) / maxf(720.0 - hy, 60.0), 0.05, 0.90)
	var ratio_k: float = clampf((PARALLAX_FLOOR - PARALLAX_BACK) / (f_bot - PARALLAX_BACK), 0.05, 0.95)
	var depth_exp: float = log(ratio_k) / log(ratio_y)
	var u_depth: float = clampf((world_y - hy) / maxf(720.0 - hy, 60.0), 0.0, 1.35)
	return PARALLAX_BACK + (f_bot - PARALLAX_BACK) * pow(u_depth, depth_exp)


## Updates camera coordinates for parallax layers and shaders (horizon always remains 0.0 deg).
func set_camera_pos(p: Vector2) -> void:
	cam_x = p.x
	cam_y = p.y
	_sync_node_positions()
	_sync_uniforms()
	_queue_layers()


## Returns true screen-space X deltas [rays, back, mid, floor, fg] at cam_x_val relative to center.
func get_parallax_offsets(cam_x_val: float) -> Array[float]:
	return [
		get_layer_screen_x("rays", 640.0, cam_x_val) - 640.0,
		get_layer_screen_x("back", 640.0, cam_x_val) - 640.0,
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
	# Startle peeking ghost-ship gunport eyes shut on heavy impacts
	if st >= 0.85:
		for ge in _galleon_eyes:
			ge["scare_t"] = maxf(float(ge["scare_t"]), 2.2)


## Updates normalized combat climax intensity (0..1) for subtle caustic and ray amplification.
func set_climax_heat(heat: float) -> void:
	climax_heat = clampf(heat, 0.0, 1.0)


## Applies a live graphics tier change (0=Low, 1=Medium, 2=High) to active stage shaders.
func apply_graphics_tier(tier: int) -> void:
	_gfx_tier = clampi(tier, 0, 2)
	var low_f: float = 1.0 if _gfx_tier <= 1 else 0.0
	if _godrays_mat != null:
		_godrays_mat.set_shader_parameter("low_gpu", low_f)
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("low_gpu", low_f)


## Pulses elemental mood lighting across underwater god-rays and seafloor caustics on big impacts.
func pulse_mood_light(col: Color, strength: float = 0.40, dur: float = 0.40) -> void:
	var eff_dur: float = maxf(0.08, dur)
	var cur_k: float = clampf(_mood_timer / maxf(_mood_dur, 0.01), 0.0, 1.0) * _mood_str
	var new_s: float = clampf(strength, 0.0, 0.90)
	if cur_k > new_s * 0.65:
		_mood_tint = _mood_tint.lerp(col, 0.55)
		_mood_str = maxf(_mood_str, new_s)
	else:
		_mood_tint = col
		_mood_str = new_s
	_mood_dur = maxf(_mood_dur * cur_k, eff_dur)
	_mood_timer = maxf(_mood_timer, eff_dur)


## Advances diorama wildlife motion, kelp shockwave decay, Phase 2 blending, and shader uniforms.
func step(dt: float) -> void:
	if not active or paused:
		return
	time += dt
	if _mood_timer > 0.0:
		_mood_timer = maxf(0.0, _mood_timer - dt)
		if _mood_timer <= 0.0:
			_mood_str = 0.0
	var target_p2: float = 1.0 if (stage_id == GameState.StageId.KRAKEN_THRONE and boss_phase2) else 0.0
	_phase2_blend = lerpf(_phase2_blend, target_p2, clampf(dt * 2.5, 0.0, 1.0))

	if not _manta.is_empty():
		_manta["x"] = float(_manta["x"]) + float(_manta["vx"]) * dt
		if float(_manta["vx"]) > 0.0 and float(_manta["x"]) > 1520.0:
			_manta["x"] = -240.0
		elif float(_manta["vx"]) < 0.0 and float(_manta["x"]) < -240.0:
			_manta["x"] = 1520.0

	for sch in _fish_schools:
		var cur_vx: float = float(sch["vx"])
		var base_spd: float = 50.0 * (1.0 if cur_vx >= 0.0 else -1.0)
		sch["vx"] = lerpf(cur_vx, base_spd, clampf(dt * 1.6, 0.0, 1.0))
		sch["cx"] = float(sch["cx"]) + float(sch["vx"]) * dt
		if float(sch["cx"]) > 1480.0:
			sch["cx"] = -200.0
		elif float(sch["cx"]) < -200.0:
			sch["cx"] = 1480.0
		for m in sch["members"]:
			m["panic"] = Vector2(m["panic"]).lerp(Vector2.ZERO, clampf(dt * 2.1, 0.0, 1.0))

	for j in _jellies:
		j["x"] = float(j["x"]) + float(j["vx"]) * dt
		if float(j["vx"]) > 0.0 and float(j["x"]) > 1480.0:
			j["x"] = -200.0
		elif float(j["vx"]) < 0.0 and float(j["x"]) < -200.0:
			j["x"] = 1480.0
		j["panic"] = Vector2(j["panic"]).lerp(Vector2.ZERO, clampf(dt * 1.8, 0.0, 1.0))

	for kn in _kelp_nodes:
		kn["push"] = lerpf(float(kn["push"]), 0.0, clampf(dt * 3.2, 0.0, 1.0))
		var mat: ShaderMaterial = kn["mat"]
		if mat != null:
			mat.set_shader_parameter("blast_push", float(kn["push"]))

	for ge in _galleon_eyes:
		ge["scare_t"] = maxf(0.0, float(ge["scare_t"]) - dt)
		var bt: float = float(ge["blink_t"])
		if bt > 0.0:
			ge["blink_t"] = maxf(0.0, bt - dt)
		else:
			var bcd: float = float(ge["blink_cd"]) - dt
			if bcd <= 0.0:
				ge["blink_t"] = 0.24
				ge["blink_cd"] = GameState.vrandf_range(2.6, 5.8)
			else:
				ge["blink_cd"] = bcd

	for gm in _galleon_mist:
		gm["x"] = float(gm["x"]) + float(gm["vx"]) * dt
		if float(gm["vx"]) > 0.0 and float(gm["x"]) > 1520.0:
			gm["x"] = -240.0
		elif float(gm["vx"]) < 0.0 and float(gm["x"]) < -240.0:
			gm["x"] = 1520.0

	_sync_node_positions()
	_sync_uniforms()
	_queue_layers()


## Computes conservative visible horizontal world-space bounds covering 16:9, 4:3, and ultra-wide mobile viewports.
func _get_visible_world_x_bounds() -> Vector2:
	var vp_x: float = 1280.0
	if host != null and host.get_viewport() != null:
		vp_x = maxf(1280.0, host.get_viewport().get_visible_rect().size.x)
	var half_w: float = (vp_x * 0.5) / 0.90 + 180.0
	return Vector2(minf(-520.0, cam_x - half_w), maxf(1800.0, cam_x + half_w))


## Keeps child nodes (god-rays, kelp, floor span) locked to their exact parent parallax plane with zero frame lag.
func _sync_node_positions() -> void:
	var vp_x: float = 1280.0
	if host != null and host.get_viewport() != null:
		vp_x = maxf(1280.0, host.get_viewport().get_visible_rect().size.x)
	var half_w_static: float = (vp_x * 0.5) / 0.85 + 520.0
	if _godrays_rect != null:
		var r_left: float = minf(-360.0, 640.0 - half_w_static)
		var r_width: float = maxf(2000.0, half_w_static * 2.0)
		_godrays_rect.size = Vector2(r_width, 760.0)
		_godrays_rect.position = Vector2(r_left, -220.0) + get_layer_world_offset("rays")
	if _floor_rect != null:
		var f_left: float = minf(-540.0, 640.0 - half_w_static)
		var f_width: float = maxf(2360.0, half_w_static * 2.0)
		_floor_rect.position.x = f_left
		_floor_rect.size.x = f_width
		if _floor_mat != null:
			_floor_mat.set_shader_parameter("plane_left", f_left)
			_floor_mat.set_shader_parameter("world_width", f_width)
	var mid_off: Vector2 = get_layer_world_offset("mid")
	for kn in _kelp_nodes:
		var spr: Sprite2D = kn["node"]
		if is_instance_valid(spr):
			spr.position = Vector2(float(kn["base_x"]), float(kn["base_y"])) + mid_off


func _sync_uniforms() -> void:
	var p2: float = _phase2_blend
	var mood_k: float = clampf(_mood_timer / maxf(_mood_dur, 0.01), 0.0, 1.0) * _mood_str
	var cl_k: float = clampf((climax_heat - 0.35) / 0.65, 0.0, 1.0)
	if _godrays_mat != null:
		var rc: Color = _cfg.get("ray_col", Color(0.68, 0.99, 1.0, 1.0))
		var ri: float = float(_cfg.get("ray_int", 0.20))
		if stage_id == GameState.StageId.KRAKEN_THRONE and p2 > 0.005:
			rc = rc.lerp(Color(1.0, 0.32, 0.34, 1.0), p2)
			ri = lerpf(ri, 0.26, p2)
		if cl_k > 0.01:
			var cl_ray: Color = Color(1.0, 0.44, 0.50, 1.0) if stage_id == GameState.StageId.KRAKEN_THRONE else Color(1.0, 0.86, 0.52, 1.0)
			rc = rc.lerp(cl_ray, cl_k * 0.28)
			ri += cl_k * 0.04
		if mood_k > 0.005:
			rc = rc.lerp(_mood_tint, minf(0.68, mood_k * 1.15))
			ri = minf(0.38, ri + mood_k * 0.14)
		_godrays_mat.set_shader_parameter("ray_color", rc)
		_godrays_mat.set_shader_parameter("intensity", ri)
		_godrays_mat.set_shader_parameter("cam_x", cam_x)
		_godrays_mat.set_shader_parameter("time", time)
		_godrays_mat.set_shader_parameter("climax_heat", climax_heat)
	if _floor_mat != null:
		var cc: Color = _cfg.get("caustic_col", Color(0.76, 0.99, 1.0, 1.0))
		var ft: Color = Color.WHITE
		if stage_id == GameState.StageId.KRAKEN_THRONE and p2 > 0.005:
			cc = cc.lerp(Color(1.0, 0.34, 0.30, 1.0), p2)
			ft = Color.WHITE.lerp(Color(1.0, 0.72, 0.74, 1.0), p2)
		if cl_k > 0.01:
			var cl_floor: Color = Color(1.0, 0.78, 0.80, 1.0) if stage_id == GameState.StageId.KRAKEN_THRONE else Color(1.0, 0.92, 0.80, 1.0)
			ft = ft.lerp(cl_floor, cl_k * 0.18)
		if mood_k > 0.005:
			cc = cc.lerp(_mood_tint, minf(0.65, mood_k * 1.1))
			ft = ft.lerp(_mood_tint.lerp(Color.WHITE, 0.42), minf(0.45, mood_k * 0.80))
		_floor_mat.set_shader_parameter("caustic_color", cc)
		_floor_mat.set_shader_parameter("tint_color", ft)
		_floor_mat.set_shader_parameter("cam_x", cam_x)
		_floor_mat.set_shader_parameter("time", time)
		_floor_mat.set_shader_parameter("climax_heat", climax_heat)


func _queue_layers() -> void:
	if _layer_back != null:
		var vp_x: float = 1280.0
		if host != null and host.get_viewport() != null:
			vp_x = host.get_viewport().get_visible_rect().size.x
		if (
			(not _galleon_eyes.is_empty())
			or absf(cam_x - _back_last_cam_x) > 0.25
			or absf(_phase2_blend - _back_last_p2) > 0.005
			or absf(vp_x - _back_last_vp_x) > 0.5
		):
			_back_last_cam_x = cam_x
			_back_last_p2 = _phase2_blend
			_back_last_vp_x = vp_x
			_layer_back.queue_redraw()
	if _layer_mid != null:
		_layer_mid.queue_redraw()


func _draw_layer(canvas: CanvasItem, kind: String) -> void:
	if not active:
		return
	var wb: Vector2 = _get_visible_world_x_bounds()
	var min_x: float = wb.x
	var max_x: float = wb.y
	var span_w: float = max_x - min_x

	match kind:
		"back":
			if tex_bg == null:
				return
			var off_x: float = get_layer_world_offset("back").x
			var top_y: float = float(_cfg["bg_top_y"])
			var hy: float = float(_cfg["horizon_y"])
			var v0: float = float(_cfg["floor_v0"])
			var draw_h: float = (hy - top_y) + 10.0
			var src_w: float = float(tex_bg.get_width())
			var src_h: float = float(tex_bg.get_height()) * clampf(v0 + 0.015, 0.5, 0.98)
			var src_rect := Rect2(0.0, 0.0, src_w, src_h)
			var bx: float = BG_LEFT + off_x
			var tint := Color.WHITE
			if stage_id == GameState.StageId.KRAKEN_THRONE and _phase2_blend > 0.005:
				tint = Color.WHITE.lerp(Color(1.0, 0.68, 0.72, 1.0), _phase2_blend)

			# Solid fills for ultra-tall 4:3 and mobile safe-area edges
			canvas.draw_rect(Rect2(min_x, -420.0, span_w, top_y + 424.0), _cfg["sky_top"])
			canvas.draw_rect(Rect2(min_x, hy, span_w, 520.0), _cfg["sky_bot"])

			canvas.draw_texture_rect_region(tex_bg, Rect2(bx, top_y, BG_W, draw_h), src_rect, tint)
			# Seamless horizontal mirror extensions for wide mobile viewports & extreme camera pans
			var lx: float = bx
			var l_flip: bool = true
			var l_iters: int = 0
			while lx > min_x and l_iters < 4:
				var seg_x: float = lx - BG_W
				if l_flip:
					canvas.draw_set_transform(Vector2(lx, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect_region(tex_bg, Rect2(0.0, top_y, BG_W, draw_h), src_rect, tint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					canvas.draw_texture_rect_region(tex_bg, Rect2(seg_x, top_y, BG_W, draw_h), src_rect, tint)
				lx = seg_x
				l_flip = not l_flip
				l_iters += 1
			var rx: float = bx + BG_W
			var r_flip: bool = true
			var r_iters: int = 0
			while rx < max_x and r_iters < 4:
				if r_flip:
					canvas.draw_set_transform(Vector2(rx + BG_W, 0.0), 0.0, Vector2(-1.0, 1.0))
					canvas.draw_texture_rect_region(tex_bg, Rect2(0.0, top_y, BG_W, draw_h), src_rect, tint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					canvas.draw_texture_rect_region(tex_bg, Rect2(rx, top_y, BG_W, draw_h), src_rect, tint)
				rx += BG_W
				r_flip = not r_flip
				r_iters += 1

			# Subtle glowing eyes peering from dark gunport recesses (locked strictly to the 0.42x backdrop plane)
			if not _galleon_eyes.is_empty():
				var v_span: float = clampf(v0 + 0.015, 0.5, 0.98)
				for ge in _galleon_eyes:
					var scare_k: float = float(ge["scare_t"])
					if scare_k > 0.35:
						continue
					var open_k: float = 1.0
					if float(ge["blink_t"]) > 0.0:
						var bf: float = float(ge["blink_t"]) / 0.24
						open_k = absf(bf * 2.0 - 1.0)
					if scare_k > 0.0:
						open_k *= clampf(1.0 - scare_k / 0.35, 0.0, 1.0)
					if open_k <= 0.06:
						continue
					var ex_c: float = bx + float(ge["u"]) * BG_W
					var ey_c: float = top_y + (float(ge["v"]) / v_span) * draw_h
					var sep: float = float(ge["sep"])
					var er: float = float(ge["r"])
					var pulse: float = 0.78 + 0.22 * sin(time * 2.4 + float(ge["phase"]))
					var ec: Color = ge["col"]
					for side_e in [-1.0, 1.0]:
						var ep := Vector2(ex_c + side_e * sep, ey_c)
						if GameState.tex_glow != null:
							var gr: float = er * 3.8
							canvas.draw_texture_rect(GameState.tex_glow, Rect2(ep.x - gr, ep.y - gr * 0.78, gr * 2.0, gr * 1.56), false, Color(ec.r, ec.g, ec.b, 0.46 * pulse * open_k))
						canvas.draw_set_transform(ep, 0.0, Vector2(1.15, maxf(0.15, open_k)))
						canvas.draw_circle(Vector2.ZERO, er, Color(ec.r, ec.g, ec.b, 0.90 * pulse))
						canvas.draw_circle(Vector2(0.0, -er * 0.12), er * 0.48, Color(0.95, 1.0, 0.96, 0.94 * pulse))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		"mid":
			var off_x: float = get_layer_world_offset("mid").x
			# Graceful distant manta gliding gently through open mid-water (0.54x feel)
			if tex_manta != null and not _manta.is_empty():
				var m_off_x: float = (cam_x - 640.0) * (1.0 - 0.54)
				var mx: float = float(_manta["x"]) + m_off_x
				var my: float = float(_manta["y"]) + sin(time * 0.85 + float(_manta["phase"])) * 14.0
				var flap_y: float = 1.0 + sin(time * 2.1 + float(_manta["phase"])) * 0.08
				var sc: float = float(_manta["sc"])
				var dir_m: float = 1.0 if float(_manta["vx"]) >= 0.0 else -1.0
				var mw: float = float(tex_manta.get_width()) * sc
				var mh: float = float(tex_manta.get_height()) * sc
				canvas.draw_set_transform(Vector2(mx, my), sin(time * 0.7 + float(_manta["phase"])) * 0.05, Vector2(dir_m, flap_y))
				canvas.draw_texture_rect(tex_manta, Rect2(-mw * 0.5, -mh * 0.5, mw, mh), false, _manta["tint"])
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Coordinated flocking fish schools (0.68x)
			if tex_fish != null and not _fish_schools.is_empty():
				var fw_s: float = float(tex_fish.get_width())
				var fh_s: float = float(tex_fish.get_height())
				for sch in _fish_schools:
					var sc_dir: float = 1.0 if float(sch["vx"]) >= 0.0 else -1.0
					var tint: Color = sch["tint"]
					var scx: float = float(sch["cx"]) + off_x
					var scy: float = float(sch["cy"]) + sin(time * 1.4 + float(sch["phase"])) * 12.0
					for m in sch["members"]:
						var pan: Vector2 = m["panic"]
						var fx_m: float = scx + float(m["ox"]) + pan.x
						var fy_m: float = scy + float(m["oy"]) + pan.y + sin(time * 3.2 + float(m["ph"])) * 6.0
						var sz: float = float(m["sz"])
						var wobble_x: float = 1.0 + sin(time * 8.5 + float(m["ph"])) * 0.07
						canvas.draw_set_transform(Vector2(fx_m, fy_m), sin(time * 2.4 + float(m["ph"])) * 0.08, Vector2(sc_dir * wobble_x, 1.0))
						canvas.draw_texture_rect(tex_fish, Rect2(-fw_s * sz * 0.5, -fh_s * sz * 0.5, fw_s * sz, fh_s * sz), false, tint)
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Bioluminescent pulsing jellyfish (0.68x)
			if tex_jelly != null and not _jellies.is_empty():
				var jw: float = float(tex_jelly.get_width())
				var jh: float = float(tex_jelly.get_height())
				for j in _jellies:
					var ph: float = float(j["ph"])
					var pan: Vector2 = j["panic"]
					var jx: float = float(j["x"]) + off_x + pan.x
					var jy: float = float(j["y"]) + sin(time * 0.95 + ph) * 16.0 + pan.y
					var pulse: float = 1.0 + sin(time * 2.2 + ph) * 0.08
					var sc_j: float = float(j["sc"])
					var tilt: float = sin(time * 0.8 + ph) * 0.09
					var col: Color = j["tint"]
					if stage_id == GameState.StageId.KRAKEN_THRONE and _phase2_blend > 0.01:
						col = col.lerp(Color(1.0, 0.34, 0.38, col.a), _phase2_blend)
					canvas.draw_set_transform(Vector2(jx, jy), tilt, Vector2(pulse, 1.0 / pulse))
					canvas.draw_texture_rect(tex_jelly, Rect2(-jw * sc_j * 0.5, -jh * sc_j * 0.42, jw * sc_j, jh * sc_j), false, col)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Low creeping spectral floor mist wisps drifting along the back deck ledge (0.68x)
			if not _galleon_mist.is_empty() and GameState.tex_mist_puff != null:
				var hy_m: float = float(_cfg.get("horizon_y", 546.0))
				for gm in _galleon_mist:
					var gmx: float = float(gm["x"]) + off_x
					var gmy: float = hy_m + float(gm["oy"]) + sin(time * 1.1 + float(gm["ph"])) * 4.0
					var gmw: float = float(gm["w"])
					var gmh: float = float(gm["h"])
					var gma: float = float(gm["a"]) * (0.82 + 0.18 * sin(time * 0.9 + float(gm["ph"])))
					canvas.draw_texture_rect(GameState.tex_mist_puff, Rect2(gmx - gmw * 0.5, gmy - gmh * 0.65, gmw, gmh), false, Color(0.28, 0.88, 0.74, gma))


## Draws out-of-focus backlit foreground framing at 1.28x parallax along outer screen corners (z = 12).
func draw_foreground(canvas: CanvasItem, cam_x_val: float) -> void:
	if not active or tex_fg == null:
		return
	var off_x: float = get_layer_world_offset("fg", cam_x_val, cam_y).x
	var sway_l: float = sin(time * 1.15) * 7.0
	var sway_r: float = sin(time * 1.05 + 1.8) * 7.0
	var fw: float = 320.0
	var fh: float = 260.0
	var fg_a: float = float(_cfg.get("fg_alpha", 0.56))
	var extra_w: float = 0.0
	if host != null and host.get_viewport() != null:
		var vp_w: float = host.get_viewport().get_visible_rect().size.x
		extra_w = maxf(0.0, (vp_w - 1280.0) * 0.5)
	var left_x: float = -180.0 - extra_w + off_x + sway_l
	var right_x: float = 1460.0 + extra_w + off_x + sway_r
	canvas.draw_texture_rect(tex_fg, Rect2(left_x, 538.0, fw, fh), false, Color(1.0, 1.0, 1.0, fg_a))
	canvas.draw_set_transform(Vector2(right_x, 538.0), 0.0, Vector2(-1.0, 1.0))
	canvas.draw_texture_rect(tex_fg, Rect2(0.0, 0.0, fw, fh), false, Color(1.0, 1.0, 1.0, fg_a))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class _DioramaCanvas extends Node2D:
	var diorama: StageDiorama = null
	var layer_kind: String = "back"

	func _draw() -> void:
		if diorama != null:
			diorama._draw_layer(self, layer_kind)
