class_name FighterRenderer
extends RefCounted

## Handles the unified 4-child CanvasGroup fighter render stack (all children at z_index = 0 on
## Desktop for uniform Ink Veil/flash/rim compositing; fast Node2D on Web): back arms + body core ->
## passive legs + Mantle-Crown Sandwich attack arms + back FighterAccessories -> painted mantle
## (`mantle_tint.gdshader` with underwater caustics) -> reactive eyes with opponent tracking ->
## guard shield arms (`tentacle_tint.gdshader`), plus silhouette afterimages and front accessories.

const MANTLE_SHADER_PATH: String = "res://shaders/mantle_tint.gdshader"
const TENTACLE_SHADER_PATH: String = "res://shaders/tentacle_tint.gdshader"

const MANTLE_LAYOUT: Dictionary = {
	"titan":  {"scale": 0.37, "collar_cx": 20.0, "collar_off_y": -86.0, "collar_hw": 46.0, "neck_h": 74.0, "breath_amp": 0.015, "sway_zone": Vector4(0.36, 0.0,  0.022, 0.0)},
	"spark":  {"scale": 0.37, "collar_cx": 53.0, "collar_off_y": -84.0, "collar_hw": 36.0, "neck_h": 78.0, "breath_amp": 0.016, "sway_zone": Vector4(0.0,  0.34, 0.008, 3.0)},
	"mirage": {"scale": 0.35, "collar_cx": 74.0, "collar_off_y": -84.0, "collar_hw": 36.0, "neck_h": 82.0, "breath_amp": 0.013, "sway_zone": Vector4(0.46, 0.0,  0.022, 0.0)},
	"cloud":  {"scale": 0.39, "collar_cx": 24.5, "collar_off_y": -80.0, "collar_hw": 42.0, "neck_h": 72.0, "breath_amp": 0.018, "sway_zone": Vector4(0.34, 0.0,  0.020, 2.0)},
	"zephyr": {"scale": 0.36, "collar_cx": 66.0, "collar_off_y": -78.0, "collar_hw": 38.0, "neck_h": 78.0, "breath_amp": 0.014, "sway_zone": Vector4(0.42, 0.0,  0.024, 0.0)},
	"terra":  {"scale": 0.38, "collar_cx": 22.0, "collar_off_y": -80.0, "collar_hw": 44.0, "neck_h": 72.0, "breath_amp": 0.007, "sway_zone": Vector4(0.0,  0.0,  0.000, 4.0)},
	"blaze":  {"scale": 0.34, "collar_cx": 64.5, "collar_off_y": -86.0, "collar_hw": 40.0, "neck_h": 80.0, "breath_amp": 0.015, "sway_zone": Vector4(0.36, 0.36, 0.022, 1.0)},
	"aqua":   {"scale": 0.36, "collar_cx": 58.0, "collar_off_y": -78.0, "collar_hw": 40.0, "neck_h": 80.0, "breath_amp": 0.016, "sway_zone": Vector4(0.36, 0.34, 0.020, 1.0)},
	"kraken": {"scale": 0.39, "collar_cx": 30.0, "collar_off_y": -84.0, "collar_hw": 44.0, "neck_h": 86.0, "breath_amp": 0.011, "sway_zone": Vector4(0.0,  0.0,  0.000, 4.0)},
}

# Verified 256x256 sprite-space eye ellipses (x, y, rx, ry) used for dynamic blink, wince, glint, and KO overlays.
const EYE_ANCHORS: Dictionary = {
	"titan":  {"near": Vector4(170.0, 129.0, 13.5, 8.5),  "far": Vector4(227.5, 130.5, 7.5, 6.5)},
	"spark":  {"near": Vector4(164.0, 152.0, 12.0, 10.0)},
	"mirage": {"near": Vector4(181.0, 165.0, 13.0, 11.0)},
	"cloud":  {"near": Vector4(138.0, 177.0, 14.5, 10.5), "far": Vector4(207.0, 172.0, 9.5, 10.0)},
	"zephyr": {"near": Vector4(181.0, 168.0, 12.0, 9.0)},
	"terra":  {"near": Vector4(145.0, 170.0, 13.0, 9.0),  "far": Vector4(206.0, 168.0, 9.0, 8.0)},
	"blaze":  {"near": Vector4(175.0, 174.0, 13.0, 9.0),  "far": Vector4(229.0, 170.0, 7.0, 8.0)},
	"aqua":   {"near": Vector4(171.0, 143.0, 13.0, 10.0)},
	"kraken": {"near": Vector4(152.0, 143.0, 13.0, 9.0),  "far": Vector4(209.0, 142.0, 9.0, 8.0), "third": Vector4(187.0, 109.0, 8.0, 14.0)},
}

const PALETTE1_SHADER_PARAMS: Dictionary = {
	"titan":  {"hue":  0.54, "sat": 1.08, "val": 1.02, "tint": Color("#38bdf8"), "mix": 0.24},
	"spark":  {"hue":  0.44, "sat": 1.15, "val": 1.02, "tint": Color("#38bdf8"), "mix": 0.24},
	"mirage": {"hue":  0.35, "sat": 0.72, "val": 0.78, "tint": Color("#c084fc"), "mix": 0.32},
	"cloud":  {"hue":  0.22, "sat": 1.25, "val": 0.96, "tint": Color("#fb7185"), "mix": 0.24},
	"zephyr": {"hue": -0.14, "sat": 1.35, "val": 0.95, "tint": Color("#34d399"), "mix": 0.28},
	"terra":  {"hue": -0.18, "sat": 0.45, "val": 0.78, "tint": Color("#f472b6"), "mix": 0.34},
	"blaze":  {"hue":  0.56, "sat": 1.12, "val": 1.04, "tint": Color("#38bdf8"), "mix": 0.22},
	"aqua":   {"hue": -0.07, "sat": 1.08, "val": 0.98, "tint": Color("#2dd4bf"), "mix": 0.22},
	"kraken": {"hue":  0.44, "sat": 1.15, "val": 1.05, "tint": Color("#14b8a6"), "mix": 0.22},
}

static var _mantle_unit_cache: Dictionary = {}
static var _mantle_tex_cache: Dictionary = {}
static var _tentacle_tex_cache: Dictionary = {}
static var _unit_ellipse_poly: PackedVector2Array = PackedVector2Array()


## Releases cached painted mantle and tentacle textures to reclaim Web/mobile memory between battles.
static func clear_static_cache() -> void:
	_mantle_tex_cache.clear()
	_tentacle_tex_cache.clear()
	_mantle_unit_cache.clear()

var _work_mantle_poly: PackedVector2Array = PackedVector2Array()
var _work_ellipse_poly: PackedVector2Array = PackedVector2Array()


## Builds or verifies the 3-layer render tree on f (CanvasGroup + unified shader on Desktop, fast Node2D on Web).
func ensure_render_layers(f: Fighter) -> void:
	if f._body_group != null:
		return
	f._use_web_fast_render = OS.has_feature("web")
	if f._use_web_fast_render:
		# Direct Node2D drawing on single-threaded WebGL skips expensive CanvasGroup FBO copies & 12-tap screen shader.
		f._body_group = Node2D.new()
		f._body_group.name = "BodyGroup"
		f._body_group.z_index = 0
		f._body_mat = null
	else:
		var cg := CanvasGroup.new()
		cg.name = "BodyGroup"
		cg.fit_margin = 48.0
		cg.clear_margin = 48.0
		cg.use_mipmaps = false
		cg.z_index = 0
		f._body_mat = ShaderMaterial.new()
		var sh: Shader = load(Fighter.UNIFIED_SHADER_PATH) as Shader
		if sh != null:
			f._body_mat.shader = sh
		cg.material = f._body_mat
		f._body_group = cg
	f.add_child(f._body_group)

	var t_mat := ShaderMaterial.new()
	var t_sh: Shader = load(TENTACLE_SHADER_PATH) as Shader
	if t_sh != null:
		t_mat.shader = t_sh
	f._tentacle_mat = t_mat

	# All CanvasGroup children MUST keep z_index = 0 so Godot 4 composites head, eyes, and arms as one unified layer.
	var body_c := Fighter._FighterBodyCanvas.new()
	body_c.name = "BodyCanvas"
	body_c.owner_fighter = f
	body_c.z_index = 0
	f._body_group.add_child(body_c)
	f._body_canvas = body_c

	var m_spr := Sprite2D.new()
	m_spr.name = "MantleSprite"
	m_spr.z_index = 0
	m_spr.centered = true
	m_spr.visible = false
	var m_mat := ShaderMaterial.new()
	var m_sh: Shader = load(MANTLE_SHADER_PATH) as Shader
	if m_sh != null:
		m_mat.shader = m_sh
	m_spr.material = m_mat
	f._body_group.add_child(m_spr)
	f._mantle_sprite = m_spr
	f._mantle_mat = m_mat

	var expr_c := Fighter._FighterExprCanvas.new()
	expr_c.name = "ExprCanvas"
	expr_c.owner_fighter = f
	expr_c.z_index = 0
	f._body_group.add_child(expr_c)
	f._expr_canvas = expr_c

	var front_c := Fighter._FighterFrontArmsCanvas.new()
	front_c.name = "FrontArmsCanvas"
	front_c.owner_fighter = f
	front_c.z_index = 0
	f._body_group.add_child(front_c)
	f._front_arms_canvas = front_c

	var over_c := Fighter._FighterOverlayCanvas.new()
	over_c.name = "OverlayCanvas"
	over_c.owner_fighter = f
	over_c.z_index = 1
	f.add_child(over_c)
	f._overlay_canvas = over_c


## Attaches the fighter's painted mantle Sprite2D and optional UV-skinned tentacle texture with palette uniforms.
func configure_mantle_sprite(f: Fighter) -> void:
	ensure_render_layers(f)
	var codename: String = str(f.data.get("codename", ""))
	var tex_path: String = "res://assets/fighters/mantle_%s.png" % codename
	var tex: Texture2D = null
	if _mantle_tex_cache.has(tex_path):
		tex = _mantle_tex_cache[tex_path]
	elif ResourceLoader.exists(tex_path):
		tex = load(tex_path) as Texture2D
		if tex != null:
			_mantle_tex_cache[tex_path] = tex

	var tent_path: String = "res://assets/fighters/tentacle_%s.png" % codename
	var tent_tex: Texture2D = null
	if _tentacle_tex_cache.has(tent_path):
		tent_tex = _tentacle_tex_cache[tent_path]
	elif ResourceLoader.exists(tent_path):
		tent_tex = load(tent_path) as Texture2D
		if tent_tex != null:
			_tentacle_tex_cache[tent_path] = tent_tex

	f._has_painted_mantle = (tex != null)
	f._tentacle_tex = tent_tex
	f._has_painted_tentacles = (tent_tex != null)
	if f._body_canvas != null:
		f._body_canvas.material = f._tentacle_mat if f._has_painted_tentacles else null
	if f._front_arms_canvas != null:
		f._front_arms_canvas.material = f._tentacle_mat if f._has_painted_tentacles else null

	if f._mantle_sprite == null:
		return
	f._mantle_sprite.texture = tex
	f._mantle_sprite.visible = f._has_painted_mantle
	var pal_mode: int = clampi(f.fighter_palette, 0, 4)
	for sh_mat in [f._mantle_mat, f._tentacle_mat]:
		if sh_mat == null:
			continue
		sh_mat.set_shader_parameter("palette_mode", pal_mode)
		if pal_mode == 1 and PALETTE1_SHADER_PARAMS.has(codename):
			var sp: Dictionary = PALETTE1_SHADER_PARAMS[codename]
			sh_mat.set_shader_parameter("hue_shift", float(sp["hue"]))
			sh_mat.set_shader_parameter("sat_mult", float(sp["sat"]))
			sh_mat.set_shader_parameter("val_mult", float(sp["val"]))
			sh_mat.set_shader_parameter("alt_tint_color", sp["tint"])
			sh_mat.set_shader_parameter("alt_tint_mix", float(sp["mix"]))
		else:
			sh_mat.set_shader_parameter("hue_shift", 0.0)
			sh_mat.set_shader_parameter("sat_mult", 1.0)
			sh_mat.set_shader_parameter("val_mult", 1.0)
			sh_mat.set_shader_parameter("alt_tint_mix", 0.0)
	f._sh_cache_key = ""
	f._sh_last_flash = -1.0
	f._sh_last_armor = -1.0
	f._sh_last_rage = -1.0
	f._sh_last_alpha = -1.0
	f._sh_last_fcol = Color(-1.0, -1.0, -1.0, -1.0)
	update_body_shader_uniforms(f)
	queue_all_redraws(f)


## Marks Fighter and all child render layers dirty for redraw on the current frame.
func queue_all_redraws(f: Fighter) -> void:
	f.queue_redraw()
	if f._body_canvas != null:
		f._body_canvas.queue_redraw()
	if f._expr_canvas != null:
		f._expr_canvas.queue_redraw()
	if f._front_arms_canvas != null:
		f._front_arms_canvas.queue_redraw()
	if f._overlay_canvas != null:
		f._overlay_canvas.queue_redraw()


## Maps active StageId to the ambient underwater rim-light tint used by the Desktop outline shader.
static func get_stage_rim_color(stage_id: int) -> Color:
	match stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			return Color(0.42, 0.94, 0.78, 1.0)
		GameState.StageId.ABYSSAL_TRENCH:
			return Color(0.45, 0.74, 1.0, 1.0)
		GameState.StageId.KRAKEN_THRONE:
			return Color(0.76, 0.48, 1.0, 1.0)
		GameState.StageId.SUNKEN_GALLEON:
			return Color(0.36, 0.96, 0.78, 1.0)
	return Color(0.55, 0.96, 1.0, 1.0)


## Returns the base collar half-width (in body_scale = 1.0 units) for anchoring ArmSystem roots cleanly.
static func get_collar_half_width(data: Dictionary) -> float:
	var codename: String = str(data.get("codename", ""))
	var lay: Dictionary = MANTLE_LAYOUT.get(codename, {"scale": 0.45, "collar_hw": 40.0})
	return float(lay["scale"]) * float(lay.get("collar_hw", 40.0))


## Returns the calibrated neck/shoulder pivot height above floor (in body_scale = 1.0 units).
static func get_neck_height(data: Dictionary) -> float:
	var codename: String = str(data.get("codename", ""))
	var lay: Dictionary = MANTLE_LAYOUT.get(codename, {"neck_h": 35.0})
	return float(lay.get("neck_h", 35.0))


## Returns true when the fighter's active move is a Super Finisher.
func _is_super_move(f: Fighter) -> bool:
	if bool(f.current_move.get("is_super", false)):
		return true
	var m_tag: String = str(f.current_move.get("tag", ""))
	return m_tag.begins_with("super_")


## Returns purely visual mantle squash/stretch for dramatic Super/Rage/Block/Attack silhouettes (zero sim mutation).
func _get_mantle_vis_squash(f: Fighter) -> Vector2:
	if f.state == Fighter.State.KO:
		return Vector2.ONE
	var is_sup: bool = _is_super_move(f)
	if is_sup and f.state == Fighter.State.ATTACK_STARTUP:
		return Vector2(0.84, 1.18)
	if is_sup and f.state == Fighter.State.ATTACK_ACTIVE:
		return Vector2(1.20, 0.84)
	if f.state == Fighter.State.HITSTUN:
		return Vector2(0.84, 1.18)
	if f.state == Fighter.State.BLOCKSTUN:
		return Vector2(1.13, 0.87)
	if f.is_guarding():
		return Vector2(1.07, 0.92)
	if f.state == Fighter.State.ATTACK_STARTUP:
		return Vector2(0.89, 1.11)
	if f.state == Fighter.State.ATTACK_ACTIVE:
		return Vector2(1.12, 0.90)
	if f.state == Fighter.State.JET_DASH:
		return Vector2(1.16, 0.86)
	if f.rage_active or (f.is_boss and f.boss_phase >= 2):
		var pulse: float = sin(f.anim_time * 13.0)
		return Vector2(1.0 + 0.036 * pulse, 1.0 - 0.028 * pulse)
	if f.arm_stance == Fighter.ArmStance.BARRAGE:
		var bp: float = sin(f.anim_time * 10.0)
		return Vector2(1.03 + 0.022 * bp, 0.97 - 0.018 * bp)
	if f.arm_stance == Fighter.ArmStance.ANCHOR:
		return Vector2(1.05, 0.94)
	return Vector2.ONE


## Advances purely visual spring-damper head offset, neck tilt, turn squash, shear, and impact wobble.
func step_visual_springs(f: Fighter, dt: float) -> void:
	var s: float = float(f.data.get("body_scale", 1.0)) if not f.data.is_empty() else 1.0
	var dir_f: float = 1.0 if f.facing >= 0 else -1.0
	if dt <= 0.0:
		f._vis_head_off = Vector2.ZERO
		f._vis_head_tilt = f._cached_tilt
		f._vis_turn_sx = 1.0
		f._vis_wobble = 0.0
		f._vis_shear_x = 0.0
		f._vis_prev_facing = f.facing
		return

	if f.facing != f._vis_prev_facing:
		f._vis_prev_facing = f.facing
		f._vis_turn_sx = 0.28

	var target_off := Vector2.ZERO
	var target_tilt: float = f._cached_tilt
	var target_shear: float = clampf(f.velocity.x * dir_f * 0.000022, -0.010, 0.012)
	var m_tag: String = str(f.current_move.get("tag", ""))
	var is_sup: bool = _is_super_move(f)
	var is_rage: bool = (f.rage_active or (f.is_boss and f.boss_phase >= 2)) and f.state != Fighter.State.KO
	var rage_boost: float = 1.18 if is_rage else 1.0

	match f.state:
		Fighter.State.ATTACK_STARTUP:
			if is_sup:
				target_off = Vector2(-dir_f * 11.5 * s, -6.5 * s)
				target_tilt = -dir_f * 0.28
				target_shear = -0.028
			elif m_tag in ["low_heavy", "cmd_2h_sweep", "water_slide", "spec_rekka_2_low"]:
				target_off = Vector2(dir_f * 5.0 * s, 6.0 * s)
				target_tilt = dir_f * 0.16 * rage_boost
				target_shear = 0.012
			elif m_tag in ["cmd_4h_sway_strike", "cmd_4h_undertow", "cmd_4l_check", "cmd_4s_retreat", "cmd_4s_stance"]:
				target_off = Vector2(-dir_f * 11.5 * s, 2.0 * s)
				target_tilt = -dir_f * 0.24 * rage_boost
				target_shear = -0.022
			else:
				target_off = Vector2(-dir_f * 10.5 * s, -4.5 * s)
				target_tilt = -dir_f * 0.22 * rage_boost
				target_shear = -0.026
		Fighter.State.ATTACK_ACTIVE:
			if is_sup:
				target_off = Vector2(dir_f * 16.0 * s, 3.0 * s)
				target_tilt = dir_f * 0.34
				target_shear = 0.038
			elif m_tag in ["anti_air", "special_updraft", "air_cutter", "geyser", "cmd_8h_clamp", "cmd_8h_spin_up", "cmd_8h_halo", "cmd_4h_launcher"]:
				target_off = Vector2(dir_f * 4.5 * s, -7.0 * s)
				target_tilt = -dir_f * 0.20 * rage_boost
				target_shear = 0.012
			elif m_tag in ["low_heavy", "cmd_2h_sweep", "water_slide", "spec_rekka_2_low"]:
				target_off = Vector2(dir_f * 9.5 * s, 7.0 * s)
				target_tilt = dir_f * 0.21 * rage_boost
				target_shear = 0.018
			elif m_tag in ["cmd_4s_retreat", "cmd_4s_stance"]:
				target_off = Vector2(-dir_f * 7.0 * s, 1.0 * s)
				target_tilt = -dir_f * 0.16 * rage_boost
				target_shear = -0.014
			else:
				target_off = Vector2(dir_f * 14.0 * s, 2.8 * s)
				target_tilt = dir_f * 0.26 * rage_boost
				target_shear = 0.030
		Fighter.State.BLOCKSTUN:
			target_off = Vector2(-dir_f * 10.5 * s, 6.5 * s)
			target_tilt = -dir_f * 0.26
			target_shear = -0.026
		Fighter.State.AIRBORNE:
			if f.velocity.y < -95.0:
				target_off = Vector2(dir_f * 4.0 * s, -5.0 * s)
				target_tilt = dir_f * 0.16 + clampf(f.velocity.x * 0.00052, -0.22, 0.22)
				target_shear = 0.012
			elif absf(f.velocity.y) <= 95.0:
				target_off = Vector2(0.0, -2.5 * s)
				target_tilt = clampf(f.velocity.x * 0.00036, -0.16, 0.16)
				target_shear = 0.0
			else:
				target_off = Vector2(dir_f * 3.0 * s, 2.5 * s)
				target_tilt = dir_f * 0.11 + clampf(f.velocity.x * 0.00032, -0.14, 0.14)
				target_shear = 0.008
		Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN:
			target_off = Vector2(-dir_f * 12.5 * s, -5.0 * s)
			target_tilt = -dir_f * 0.34
			target_shear = -0.032
		Fighter.State.JET_DASH:
			target_off = Vector2(dir_f * 11.5 * s, 4.5 * s)
			target_tilt = dir_f * 0.26
			target_shear = 0.024
		Fighter.State.TAUNT, Fighter.State.VICTORY:
			target_off = Vector2(-dir_f * 2.5 * s, -4.0 * s)
			target_tilt = -dir_f * 0.14
		Fighter.State.GRAPPLE_HOLD:
			target_off = Vector2(dir_f * 7.0 * s, 2.5 * s)
			target_tilt = dir_f * 0.15
		_:
			if f.is_guarding():
				target_off = Vector2(-dir_f * 5.6 * s, 4.8 * s)
				target_tilt = -dir_f * 0.16
				target_shear = -0.015
			elif f.arm_stance == Fighter.ArmStance.BARRAGE:
				target_off = Vector2(dir_f * 4.5 * s, -2.0 * s)
				target_tilt += dir_f * 0.10
				target_shear += 0.010
			elif f.arm_stance == Fighter.ArmStance.ANCHOR:
				target_off = Vector2(-dir_f * 2.0 * s, 4.5 * s)
				target_tilt -= dir_f * 0.05
			elif is_rage:
				target_off = Vector2(dir_f * 2.5 * s, -1.5 * s)
				target_tilt += dir_f * 0.06

	if is_rage and not (f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN, Fighter.State.KO]):
		target_off.x += sin(f.anim_time * 38.0) * 1.15 * s
		target_off.y += cos(f.anim_time * 31.0) * 0.85 * s
	target_tilt = clampf(target_tilt, -0.34, 0.34)

	var fast_combat: bool = f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE, Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN, Fighter.State.JET_DASH]
	var k_sp: float = clampf(dt * (28.0 if fast_combat else 22.0), 0.0, 1.0)
	f._vis_head_off = f._vis_head_off.lerp(target_off, k_sp)
	f._vis_head_tilt = lerpf(f._vis_head_tilt, target_tilt, k_sp)
	f._vis_shear_x = lerpf(f._vis_shear_x, target_shear, clampf(dt * 20.0, 0.0, 1.0))
	f._vis_turn_sx = lerpf(f._vis_turn_sx, 1.0, clampf(dt * 26.0, 0.0, 1.0))
	f._vis_wobble = maxf(0.0, f._vis_wobble - dt * 2.4)
	FighterAccessories.step(f, dt)


## Pushes live armor, rage, flash, stealth alpha, stage rim, and elastic deformation uniforms to mantle and body shaders.
func update_body_shader_uniforms(f: Fighter) -> void:
	if f.data.is_empty():
		return
	var s: float = float(f.data.get("body_scale", 1.0))
	var flash_amt: float = clampf(f.flash_timer / 0.14, 0.0, 1.0) * 0.78 if f.flash_timer > 0.0 else 0.0
	var rage_amt: float = (0.65 + 0.35 * sin(f.anim_time * 12.0)) if (f.rage_active and f.state != Fighter.State.KO) else 0.0
	var has_armor: bool = (f.round_armor_hits > 0 and f.state != Fighter.State.KO) or (f.super_armor_hits > 0 and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE, Fighter.State.JET_DASH])
	var armor_amt: float = (0.78 + 0.22 * sin(f.anim_time * 18.0)) if has_armor else 0.0
	var eff_alpha: float = clampf(f.camo_alpha * f._intro_alpha, 0.0, 1.0)
	if f._body_group != null:
		f._body_group.position = Vector2(f.hitstop_shake_x, 0.0)

	var st_id: int = f.active_stage_id
	var stage_light: Color = get_stage_rim_color(st_id)
	var rim_base: Color = f.data["colors"]["accent"]
	var rim_c: Color = rim_base.lerp(Color.WHITE, 0.45)
	var is_dark_stage: bool = (st_id == GameState.StageId.ABYSSAL_TRENCH or st_id == GameState.StageId.KRAKEN_THRONE or st_id == GameState.StageId.SUNKEN_GALLEON)
	var caust_str: float = 0.0 if (f.state == Fighter.State.KO or GameState.is_low_gpu()) else (0.08 if f.preview_mode else (0.095 if is_dark_stage else 0.13))
	var is_same_hue_coral: bool = (st_id == GameState.StageId.CORAL_REEF and str(f.data.get("codename", "")) in ["aqua", "titan"])
	var stage_rim_str: float = (0.50 if (is_dark_stage or is_same_hue_coral) else 0.34) if f._use_web_fast_render else (0.42 if (is_dark_stage or is_same_hue_coral) else 0.26)
	var comic_outline_str: float = 0.68 if f._use_web_fast_render else 0.34
	var comic_ink_col: Color = Color(f.data["colors"]["shadow"]).darkened(0.68)
	comic_ink_col.a = 1.0
	var is_sup: bool = _is_super_move(f)
	var crest_flare: float = 0.0
	if f.state != Fighter.State.KO:
		if is_sup and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]:
			crest_flare = 1.0
		elif f.rage_active or (f.is_boss and f.boss_phase >= 2):
			crest_flare = 0.68 + 0.16 * sin(f.anim_time * 14.0)
		elif f.state == Fighter.State.ATTACK_ACTIVE:
			crest_flare = 0.36
		elif f.state == Fighter.State.ATTACK_STARTUP or f.state == Fighter.State.JET_DASH:
			crest_flare = 0.18

	var codename: String = str(f.data.get("codename", ""))
	var static_key: String = "%s|%d|%d|%d|%d|%d" % [codename, st_id, int(f.state == Fighter.State.KO), int(f.preview_mode), int(f._use_web_fast_render), GameState.get_effective_graphics_tier()]
	var static_dirty: bool = (static_key != f._sh_cache_key)
	var fcol_dirty: bool = (f.flash_color != f._sh_last_fcol)
	var flash_dirty: bool = (absf(flash_amt - f._sh_last_flash) > 0.002)
	var armor_dirty: bool = (absf(armor_amt - f._sh_last_armor) > 0.002)
	var rage_dirty: bool = (absf(rage_amt - f._sh_last_rage) > 0.002)
	var alpha_dirty: bool = (absf(eff_alpha - f._sh_last_alpha) > 0.002)

	if f._mantle_sprite != null and f._has_painted_mantle:
		f._mantle_sprite.visible = true
		var lay: Dictionary = MANTLE_LAYOUT.get(codename, {"scale": 0.45, "collar_cx": 40.0, "collar_off_y": -100.0, "collar_hw": 40.0, "neck_h": 35.0, "breath_amp": 0.014, "sway_zone": Vector4(0.36, 0.0, 0.016, 0.0)})
		var l_scale: float = float(lay["scale"])
		var collar_cx: float = float(lay.get("collar_cx", 40.0))
		var collar_off_y: float = float(lay.get("collar_off_y", -100.0))
		var neck_h: float = float(lay.get("neck_h", 35.0))
		var dir_f: float = 1.0 if f.facing >= 0 else -1.0
		var neck_pos := Vector2(f._vis_head_off.x, -neck_h * s + f._cached_bob_y + f._vis_head_off.y)
		var vis_sq: Vector2 = _get_mantle_vis_squash(f)
		f._mantle_sprite.flip_h = false
		f._mantle_sprite.offset = Vector2(-collar_cx, collar_off_y)
		f._mantle_sprite.position = neck_pos
		f._mantle_sprite.rotation = f._vis_head_tilt
		f._mantle_sprite.scale = Vector2(dir_f * l_scale * s * f.squash.x * vis_sq.x * f._vis_turn_sx, l_scale * s * f.squash.y * vis_sq.y)
		if f._mantle_mat != null:
			var b_phase: float = f.anim_time * (5.0 if f.state == Fighter.State.HITSTUN else 3.2) + float(f.player_idx) * 1.4
			var b_amp: float = float(lay.get("breath_amp", 0.014)) * (0.35 if f.state == Fighter.State.KO else 1.0)
			var sway_v: float = clampf(f.velocity.x * dir_f / 420.0, -1.2, 1.2)
			f._mantle_mat.set_shader_parameter("breath_phase", b_phase)
			f._mantle_mat.set_shader_parameter("breath_amp", b_amp)
			f._mantle_mat.set_shader_parameter("shear_x", f._vis_shear_x)
			f._mantle_mat.set_shader_parameter("wobble_amt", f._vis_wobble)
			f._mantle_mat.set_shader_parameter("sway_time", f.anim_time + float(f.player_idx) * 0.9)
			f._mantle_mat.set_shader_parameter("sway_vel", sway_v)
			f._mantle_mat.set_shader_parameter("crest_flare", crest_flare)
			if static_dirty:
				f._mantle_mat.set_shader_parameter("sway_zone", lay.get("sway_zone", Vector4(0.36, 0.0, 0.016, 0.0)))
				f._mantle_mat.set_shader_parameter("rim_color", rim_c)
				f._mantle_mat.set_shader_parameter("rim_strength", stage_rim_str)
				f._mantle_mat.set_shader_parameter("outline_strength", comic_outline_str)
				f._mantle_mat.set_shader_parameter("outline_color", comic_ink_col)
				f._mantle_mat.set_shader_parameter("caustic_strength", caust_str)
				f._mantle_mat.set_shader_parameter("stage_light_color", stage_light)
				if not f._use_web_fast_render:
					f._mantle_mat.set_shader_parameter("flash_amount", 0.0)
					f._mantle_mat.set_shader_parameter("armor_amount", 0.0)
					f._mantle_mat.set_shader_parameter("rage_amount", 0.0)
					f._mantle_mat.set_shader_parameter("body_alpha", 1.0)
			if f._use_web_fast_render:
				if fcol_dirty:
					f._mantle_mat.set_shader_parameter("flash_color", f.flash_color)
				if flash_dirty:
					f._mantle_mat.set_shader_parameter("flash_amount", flash_amt)
				if armor_dirty:
					f._mantle_mat.set_shader_parameter("armor_amount", armor_amt)
				if rage_dirty:
					f._mantle_mat.set_shader_parameter("rage_amount", rage_amt)
				if alpha_dirty:
					f._mantle_mat.set_shader_parameter("body_alpha", eff_alpha)
	elif f._mantle_sprite != null:
		f._mantle_sprite.visible = false

	if f._tentacle_mat != null and f._has_painted_tentacles:
		if static_dirty:
			f._tentacle_mat.set_shader_parameter("rim_color", rim_c)
			f._tentacle_mat.set_shader_parameter("rim_strength", stage_rim_str)
			f._tentacle_mat.set_shader_parameter("outline_strength", comic_outline_str)
			f._tentacle_mat.set_shader_parameter("outline_color", comic_ink_col)
			f._tentacle_mat.set_shader_parameter("caustic_strength", caust_str)
			f._tentacle_mat.set_shader_parameter("stage_light_color", stage_light)
			if not f._use_web_fast_render:
				f._tentacle_mat.set_shader_parameter("flash_amount", 0.0)
				f._tentacle_mat.set_shader_parameter("armor_amount", 0.0)
				f._tentacle_mat.set_shader_parameter("rage_amount", 0.0)
				f._tentacle_mat.set_shader_parameter("body_alpha", 1.0)
		if f._use_web_fast_render:
			if fcol_dirty:
				f._tentacle_mat.set_shader_parameter("flash_color", f.flash_color)
			if flash_dirty:
				f._tentacle_mat.set_shader_parameter("flash_amount", flash_amt)
			if armor_dirty:
				f._tentacle_mat.set_shader_parameter("armor_amount", armor_amt)
			if rage_dirty:
				f._tentacle_mat.set_shader_parameter("rage_amount", rage_amt)
			if alpha_dirty:
				f._tentacle_mat.set_shader_parameter("body_alpha", eff_alpha)

	if static_dirty:
		f._sh_cache_key = static_key
	if f._use_web_fast_render:
		if fcol_dirty:
			f._sh_last_fcol = f.flash_color
		if flash_dirty:
			f._sh_last_flash = flash_amt
		if armor_dirty:
			f._sh_last_armor = armor_amt
		if rage_dirty:
			f._sh_last_rage = rage_amt
		if alpha_dirty:
			f._sh_last_alpha = eff_alpha

	if f._use_web_fast_render:
		if f._body_group != null:
			var mod_c := Color(1.0, 1.0, 1.0, eff_alpha)
			if armor_amt > 0.01:
				mod_c = mod_c.lerp(Color(1.0, 0.88, 0.36, eff_alpha), armor_amt * 0.45)
			elif rage_amt > 0.01:
				mod_c = mod_c.lerp(Color(1.0, 0.58, 0.42, eff_alpha), rage_amt * 0.35)
			if flash_amt > 0.01:
				var fc := Color(f.flash_color.r, f.flash_color.g, f.flash_color.b, eff_alpha)
				mod_c = mod_c.lerp(fc, clampf(flash_amt * 0.85, 0.0, 0.85))
			if f._has_painted_mantle:
				# On Web, mantle/tentacle shaders apply flash/armor/rage/alpha directly; modulate arm canvases only for vector fallbacks.
				f._body_group.modulate = Color.WHITE
				var arm_mod: Color = Color.WHITE if f._has_painted_tentacles else mod_c
				if f._body_canvas != null:
					f._body_canvas.modulate = arm_mod
				if f._front_arms_canvas != null:
					f._front_arms_canvas.modulate = arm_mod
			else:
				f._body_group.modulate = mod_c
				if f._body_canvas != null:
					f._body_canvas.modulate = Color.WHITE
				if f._front_arms_canvas != null:
					f._front_arms_canvas.modulate = Color.WHITE
		return
	if f._body_mat == null:
		return
	var colors: Dictionary = f.data["colors"]
	var sh_col: Color = colors["shadow"]
	var acc_col: Color = colors["accent"]
	var outline_col: Color = sh_col.darkened(0.56)
	var rim_col: Color = get_stage_rim_color(f.active_stage_id).lerp(acc_col.lightened(0.35), 0.28)
	var out_px: float = (1.55 if f._has_painted_tentacles else 2.8) * clampf(s, 0.92, 1.25)
	var rim_str: float = 0.12 if f._has_painted_tentacles else 0.42
	f._body_mat.set_shader_parameter("outline_color", outline_col)
	f._body_mat.set_shader_parameter("outline_px", out_px)
	f._body_mat.set_shader_parameter("rim_color", rim_col)
	f._body_mat.set_shader_parameter("rim_strength", rim_str)
	f._body_mat.set_shader_parameter("flash_color", f.flash_color)
	f._body_mat.set_shader_parameter("flash_amount", flash_amt)
	f._body_mat.set_shader_parameter("rage_amount", rage_amt)
	f._body_mat.set_shader_parameter("armor_amount", armor_amt)
	f._body_mat.set_shader_parameter("body_alpha", eff_alpha)


## Computes per-frame head bob and body tilt based on current locomotion/attack state.
func get_body_posture(f: Fighter) -> Dictionary:
	var st: String = str(f.data.get("style", ""))
	var dir_f: float = float(f.facing)
	var hover_off_y: float = 0.0
	if f.state != Fighter.State.KO and float(f.data.get("hover_height", 0.0)) > 0.0:
		var hover_freq: float = 4.6 if st == "air" else 3.8
		hover_off_y = -float(f.data.get("hover_height", 0.0)) + sin(f.anim_time * hover_freq) * 5.5

	var bob_y: float = hover_off_y
	var base_tilt: float = 0.0
	if f.grounded and f.state == Fighter.State.IDLE:
		match st:
			"fire":
				bob_y += -absf(sin(f.anim_time * 7.6)) * 6.8
				base_tilt = dir_f * 0.075
			"air":
				bob_y += sin(f.anim_time * 4.8) * 4.0
				base_tilt = dir_f * 0.04 + sin(f.anim_time * 2.4) * 0.035
			"earth":
				bob_y += sin(f.anim_time * 2.5) * 2.0
			"water":
				bob_y += sin(f.anim_time * 3.8) * 3.8
				base_tilt = sin(f.anim_time * 3.8) * 0.05
			"blue_ringed":
				bob_y += sin(f.anim_time * 6.0) * 2.2
				base_tilt = dir_f * 0.11
			"titan":
				bob_y += sin(f.anim_time * 3.0) * 2.6
				base_tilt = dir_f * 0.03
			"mimic":
				bob_y += sin(f.anim_time * 3.2) * 1.8
				base_tilt = -dir_f * 0.03
			_:
				bob_y += sin(f.anim_time * 4.2) * 3.0
	elif f.state == Fighter.State.WALK:
		var walk_bob: float = sin(f.arm_system.gait_phase * 2.0) * 3.5 if f.arm_system != null else 0.0
		bob_y += walk_bob
		if st == "fire":
			bob_y += -absf(sin(f.anim_time * 12.0)) * 5.0
			base_tilt = dir_f * 0.10
		elif st == "blue_ringed":
			base_tilt = clampf(f.velocity.x * 0.00055, -0.26, 0.26)
		elif st == "air":
			base_tilt = clampf(f.velocity.x * 0.00080, -0.30, 0.30)
		elif st == "water":
			bob_y += sin(f.anim_time * 6.0) * 3.2
			base_tilt = clampf(f.velocity.x * 0.00050, -0.22, 0.22)
		elif st == "titan":
			base_tilt = dir_f * 0.05 + clampf(f.velocity.x * 0.00032, -0.16, 0.16)

	if f.state == Fighter.State.CROUCH_ANCHOR:
		bob_y = 14.0 + hover_off_y * 0.4
		base_tilt = 0.0
	elif f.state == Fighter.State.ATTACK_STARTUP:
		base_tilt = -dir_f * (0.24 if _is_super_move(f) else 0.14)
	elif f.state == Fighter.State.ATTACK_ACTIVE:
		var m_tag_a: String = str(f.current_move.get("tag", ""))
		if m_tag_a == "ink_veil":
			bob_y -= 10.0
			base_tilt = -dir_f * 0.06
		else:
			base_tilt = dir_f * (0.28 if _is_super_move(f) else 0.16)
	elif f.state == Fighter.State.KNOCKDOWN or f.state == Fighter.State.KO:
		bob_y = 26.0

	var vel_tilt: float = clampf(f.velocity.x * (0.00075 if st == "air" else 0.00045), -0.26, 0.26)
	var tilt: float = base_tilt + vel_tilt * 0.65
	if f.state == Fighter.State.WALL_CLING:
		tilt = float(f.wall_cling_side) * 0.18
	elif f.state == Fighter.State.HITSTUN:
		tilt = -dir_f * 0.28
	elif f.state == Fighter.State.KO or f.state == Fighter.State.KNOCKDOWN:
		tilt = -dir_f * 0.72
	return {"bob_y": bob_y, "tilt": tilt}


## Draws floor shadow, Momentum speed halo, Anchor shield ring, Rage glow, and Overdrive/Armor aura behind the body.
func draw_base_aura(f: Fighter) -> void:
	if f.data.is_empty():
		return
	var aa: bool = not f._use_web_fast_render
	var colors: Dictionary = f.data["colors"]
	var s: float = float(f.data["body_scale"])

	var glow_tex: Texture2D = GameState.tex_glow
	var shock_tex: Texture2D = GameState.tex_shock_ring
	var mist_tex: Texture2D = GameState.tex_mist_puff
	var slash_tex: Texture2D = GameState.tex_slash_arc
	var vortex_tex: Texture2D = GameState.tex_vortex_ring

	# Universal painted-mantle silhouette afterimages (behind body)
	var mantle_tex: Texture2D = f._mantle_sprite.texture if (f._has_painted_mantle and f._mantle_sprite != null) else null
	for af in f.afterimages:
		var t_age: float = clampf(float(af["age"]) / 0.22, 0.0, 1.0)
		var a: float = pow(1.0 - t_age, 1.3) * 0.56
		var rel: Vector2 = Vector2(af["pos"]) - f.position
		var tint_c: Color = Color(af.get("tint", colors["accent"]))
		if mantle_tex != null and af.has("neck_pos"):
			var np: Vector2 = Vector2(af["neck_pos"])
			var sc: Vector2 = Vector2(af["spr_scale"])
			var off: Vector2 = Vector2(af["spr_offset"])
			f.draw_set_transform(rel + np, float(af["head_tilt"]), sc)
			f.draw_texture(mantle_tex, off - mantle_tex.get_size() * 0.5, Color(tint_c.r, tint_c.g, tint_c.b, a))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif glow_tex != null:
			var gr_af: float = 48.0 * s
			f.draw_texture_rect(glow_tex, Rect2(rel.x - gr_af, rel.y - 46.0 * s - gr_af, gr_af * 2.0, gr_af * 2.0), false, Color(tint_c.r, tint_c.g, tint_c.b, a * 0.65))

	# 2-layer grounded underwater contact shadow (wide soft penumbra + crisp inner core)
	var h_above: float = maxf(0.0, Fighter.FLOOR_Y - f.position.y)
	var sh_scale: float = clampf(1.0 - h_above / 450.0, 0.35, 1.0)
	if glow_tex != null:
		var sw_sh: float = 186.0 * sh_scale * s
		var sh_sh: float = 52.0 * sh_scale * s
		f.draw_texture_rect(glow_tex, Rect2(-sw_sh * 0.5, h_above - sh_sh * 0.5, sw_sh, sh_sh), false, Color(0.0, 0.025, 0.075, 0.60 * sh_scale))
		var cw_sh: float = 112.0 * sh_scale * s
		var ch_sh: float = 26.0 * sh_scale * s
		f.draw_texture_rect(glow_tex, Rect2(-cw_sh * 0.5, h_above - ch_sh * 0.5, cw_sh, ch_sh), false, Color(0.0, 0.015, 0.045, 0.78 * sh_scale))
	else:
		f.draw_set_transform(Vector2(0.0, h_above), 0.0, Vector2(sh_scale * s, sh_scale * 0.28 * s))
		f.draw_circle(Vector2.ZERO, 62.0, Color(0.0, 0.04, 0.10, 0.42 * sh_scale))
		f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Elemental seafloor glow pool when attacking, enraged, or Super Ready
	if glow_tex != null and f.state != Fighter.State.KO and (f.state == Fighter.State.ATTACK_ACTIVE or f.rage_active or f.ink >= Fighter.INK_MAX):
		var eg_col: Color = colors["accent"]
		var eg_a: float = (0.30 if f.state == Fighter.State.ATTACK_ACTIVE else (0.24 if f.rage_active else 0.18)) * sh_scale
		var eg_w: float = 176.0 * sh_scale * s
		var eg_h: float = 40.0 * sh_scale * s
		f.draw_texture_rect(glow_tex, Rect2(-eg_w * 0.5, h_above - eg_h * 0.5, eg_w, eg_h), false, Color(eg_col.r, eg_col.g, eg_col.b, eg_a))

	# Cohesive grounded suction-brace aura during CROUCH_ANCHOR (replaces noisy individual foot rings)
	if f.is_anchored() and f.state != Fighter.State.KO:
		var anc_p: float = 0.72 + 0.28 * sin(f.anim_time * 9.0)
		var anc_w: float = (138.0 + sin(f.anim_time * 6.5) * 6.0) * s
		var anc_h: float = 44.0 * s
		if glow_tex != null:
			f.draw_texture_rect(glow_tex, Rect2(-anc_w * 0.65, h_above - anc_h * 0.65, anc_w * 1.3, anc_h * 1.3), false, Color(1.0, 0.86, 0.34, 0.30 * anc_p))
		if vortex_tex != null:
			f.draw_texture_rect(vortex_tex, Rect2(-anc_w * 0.5, h_above - anc_h * 0.52, anc_w, anc_h), false, Color(1.0, 0.86, 0.34, 0.68 * anc_p))

	var neck_h: float = get_neck_height(f.data)
	var mantle_pos := Vector2(f._vis_head_off.x, -(neck_h + 23.0) * s + f._cached_bob_y + f._vis_head_off.y)

	# Active 8-Arm Stance Visual Auras: BARRAGE (fiery orange battle flame) / ANCHOR (teal seafloor stability ring)
	if f.state != Fighter.State.KO and not f.preview_mode:
		if f.arm_stance == Fighter.ArmStance.BARRAGE:
			var bar_p: float = 0.68 + 0.32 * sin(f.anim_time * 13.0)
			if glow_tex != null:
				var bg_r: float = (66.0 + sin(f.anim_time * 10.0) * 5.0) * s
				f.draw_texture_rect(glow_tex, Rect2(mantle_pos.x - bg_r, mantle_pos.y - bg_r, bg_r * 2.0, bg_r * 2.0), false, Color(0.98, 0.45, 0.09, 0.28 * bar_p))
			if mist_tex != null:
				var bm_r: float = 52.0 * s
				var bm_lift: float = fmod(f.anim_time * 28.0, 22.0) * s
				f.draw_texture_rect(mist_tex, Rect2(mantle_pos.x - bm_r, mantle_pos.y - bm_r * 1.15 - bm_lift, bm_r * 2.0, bm_r * 1.85), false, Color(1.0, 0.56, 0.14, 0.24 * bar_p))
			if slash_tex != null:
				var bs_r: float = 54.0 * s
				f.draw_set_transform(mantle_pos, f.anim_time * 2.8, Vector2.ONE)
				f.draw_texture_rect(slash_tex, Rect2(-bs_r, -bs_r, bs_r * 2.0, bs_r * 2.0), false, Color(1.0, 0.62, 0.16, 0.34 * bar_p))
				f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif f.arm_stance == Fighter.ArmStance.ANCHOR:
			var an_p: float = 0.72 + 0.28 * sin(f.anim_time * 6.5)
			var an_w: float = (132.0 + sin(f.anim_time * 4.5) * 5.0) * s
			var an_h: float = 38.0 * s
			if glow_tex != null:
				f.draw_texture_rect(glow_tex, Rect2(-an_w * 0.65, h_above - an_h * 0.65, an_w * 1.30, an_h * 1.30), false, Color(0.18, 0.83, 0.75, 0.26 * an_p))
			if vortex_tex != null:
				f.draw_texture_rect(vortex_tex, Rect2(-an_w * 0.5, h_above - an_h * 0.50, an_w, an_h), false, Color(0.18, 0.83, 0.75, 0.58 * an_p))
			else:
				f.draw_set_transform(Vector2(0.0, h_above), 0.0, Vector2(1.0, 0.28))
				f.draw_arc(Vector2.ZERO, an_w * 0.48, 0.0, TAU, 20, Color(0.18, 0.83, 0.75, 0.62 * an_p), 3.0, aa)
				f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Abyssal Rage / Gatekeeper Void / Phase 2 Boss Aura
	if f.is_sub_boss and f.state != Fighter.State.KO:
		var sb_p: float = 0.65 + 0.35 * sin(f.anim_time * 8.0)
		if glow_tex != null:
			var gr: float = 68.0 * s
			f.draw_texture_rect(glow_tex, Rect2(mantle_pos.x - gr, mantle_pos.y - gr, gr * 2.0, gr * 2.0), false, Color(0.58, 0.22, 0.96, 0.30 * sb_p))
		if shock_tex != null:
			var sr: float = (50.0 + sin(f.anim_time * 6.0) * 4.0) * s
			f.draw_set_transform(mantle_pos, f.anim_time * 1.4, Vector2.ONE)
			f.draw_texture_rect(shock_tex, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(0.78, 0.42, 1.0, 0.48 * sb_p))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if f.is_boss and f.boss_phase >= 2 and f.state != Fighter.State.KO:
		var bp: float = 0.68 + 0.32 * sin(f.anim_time * 13.0)
		if glow_tex != null:
			var br: float = (84.0 + sin(f.anim_time * 10.0) * 5.0) * s
			f.draw_texture_rect(glow_tex, Rect2(mantle_pos.x - br, mantle_pos.y - br, br * 2.0, br * 2.0), false, Color(0.92, 0.16, 0.42, 0.36 * bp))
		if shock_tex != null:
			var bsr: float = 64.0 * s
			f.draw_set_transform(mantle_pos, f.anim_time * 2.4, Vector2.ONE)
			f.draw_texture_rect(shock_tex, Rect2(-bsr, -bsr, bsr * 2.0, bsr * 2.0), false, Color(1.0, 0.78, 0.22, 0.56 * bp))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if f.rage_active and f.state != Fighter.State.KO:
		var r_pulse: float = 0.55 + 0.35 * sin(f.anim_time * 14.0)
		if glow_tex != null:
			var rr: float = (72.0 + sin(f.anim_time * 14.0) * 4.0) * s
			f.draw_texture_rect(glow_tex, Rect2(mantle_pos.x - rr, mantle_pos.y - rr, rr * 2.0, rr * 2.0), false, Color(0.98, 0.24, 0.32, 0.34 * r_pulse))
		if mist_tex != null:
			var mr: float = 54.0 * s
			f.draw_texture_rect(mist_tex, Rect2(mantle_pos.x - mr, mantle_pos.y - mr * 1.15, mr * 2.0, mr * 1.9), false, Color(1.0, 0.42, 0.18, 0.28 * r_pulse))

	# Super Ready flickering anime battle aura behind fighter when Ink == 100%!
	if f.ink >= Fighter.INK_MAX and f.state != Fighter.State.KO:
		var acc: Color = colors["accent"]
		if glow_tex != null:
			var sg: float = (66.0 + sin(f.anim_time * 12.0) * 6.0) * s
			f.draw_texture_rect(glow_tex, Rect2(mantle_pos.x - sg, mantle_pos.y - sg, sg * 2.0, sg * 2.0), false, Color(1.0, 0.85, 0.25, 0.30))
		if shock_tex != null:
			for k in range(2):
				var phase_a: float = fmod(f.anim_time * 2.4 + float(k) * 0.5, 1.0)
				var aura_r: float = (46.0 + phase_a * 34.0) * s
				var aura_a: float = (1.0 - phase_a) * 0.56
				f.draw_set_transform(mantle_pos, f.anim_time * (1.2 if k == 0 else -1.5), Vector2.ONE)
				f.draw_texture_rect(shock_tex, Rect2(-aura_r, -aura_r, aura_r * 2.0, aura_r * 2.0), false, Color(acc.r, acc.g, acc.b, aura_a))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Wall-Break Momentum golden-cyan slipstream aura
	if f.momentum_timer > 0.0 and f.state != Fighter.State.KO:
		var m_p: float = 0.65 + 0.35 * sin(f.anim_time * 15.0)
		if slash_tex != null:
			var mr2: float = 58.0 * s
			f.draw_set_transform(mantle_pos, f.anim_time * 3.0, Vector2.ONE)
			f.draw_texture_rect(slash_tex, Rect2(-mr2, -mr2, mr2 * 2.0, mr2 * 2.0), false, Color(1.0, 0.84, 0.32, 0.65 * m_p))
			f.draw_set_transform(mantle_pos, -f.anim_time * 2.6, Vector2.ONE)
			f.draw_texture_rect(slash_tex, Rect2(-mr2 * 0.86, -mr2 * 0.86, mr2 * 1.72, mr2 * 1.72), false, Color(0.22, 0.82, 0.98, 0.56 * m_p))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Ink Veil subtle swirling stealth contour wisps
	if f.in_ink_veil and f.state != Fighter.State.KO:
		var v_p: float = 0.55 + 0.35 * sin(f.anim_time * 8.5)
		if mist_tex != null:
			var vr: float = 56.0 * s
			f.draw_texture_rect(mist_tex, Rect2(mantle_pos.x - vr, mantle_pos.y - vr * 0.85, vr * 2.0, vr * 1.8), false, Color(0.22, 0.72, 0.96, 0.32 * v_p))
		if slash_tex != null:
			var vs: float = 50.0 * s
			f.draw_set_transform(mantle_pos, f.anim_time * 1.8, Vector2.ONE)
			f.draw_texture_rect(slash_tex, Rect2(-vs, -vs, vs * 2.0, vs * 2.0), false, Color(0.72, 0.42, 1.0, 0.45 * v_p))
			f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders the main body group layer: passive/back arms, mantle webbing skirt, and painted or procedural head + eyes.
func draw_body_inside_group(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty():
		return
	var colors: Dictionary = f.data["colors"]
	var style: String = str(f.data["style"])
	var s: float = float(f.data["body_scale"])
	var arm_thick: float = float(f.data.get("arm_thickness", 1.0))
	var active_atk: bool = (f.state == Fighter.State.ATTACK_ACTIVE)

	# 1. Back 4 arms (indices 0..3) behind the body core & mantle
	var t_tex: Texture2D = f._tentacle_tex
	f.arm_system.draw_arm_layer(canvas, 0, colors, style, s, active_atk, arm_thick, 1.0, t_tex)
	# 2. Passive front arms (LOCOMOTION/IDLE) tucked cleanly beneath the sculpted mantle base
	f.arm_system.draw_arm_layer(canvas, 1, colors, style, s, active_atk, arm_thick, 1.0, t_tex)

	# When using the painted Sprite2D (rendered at z_index = 1):
	# - Fighters with UV-skinned painted tentacles draw ATTACK/GRAPPLE behind the jaw/crown (pass_mode = 3) for seamless roots,
	#   while GUARD stays in FrontArmsCanvas (pass_mode = 4) at z_index = 3.
	if f._has_painted_mantle:
		if f._has_painted_tentacles:
			f.arm_system.draw_arm_layer(canvas, 3, colors, style, s, active_atk, arm_thick, 1.0, t_tex)
		FighterAccessories.draw_back(f, canvas)
	else:
		# 3. Procedural octopus mantle/head fallback when painted sprite is unavailable
		var mantle_pos := Vector2(0.0, -58.0 * s + f._cached_bob_y)
		canvas.draw_set_transform(mantle_pos, f._cached_tilt, f.squash)
		draw_mantle(f, canvas, colors, style, s, 1.0)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 4. Active combat front arms
		f.arm_system.draw_arm_layer(canvas, 2, colors, style, s, active_atk, arm_thick, 1.0, t_tex)


## Renders dynamic combat facial expressions directly over painted eye anchors for all 9 fighters:
## KO X_X, hitstun wince, Super/Rage overdrive roar + glowing eye trails, braced Block squint,
## Attack battle glare / furrowed brow, victory smirk, and idle blinks.
func draw_painted_expressions(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty() or not f._has_painted_mantle:
		return
	var codename: String = str(f.data.get("codename", ""))
	var anchors: Dictionary = EYE_ANCHORS.get(codename, {})
	if anchors.is_empty():
		return
	var s: float = float(f.data.get("body_scale", 1.0))
	var colors: Dictionary = f.data["colors"]
	var lay: Dictionary = MANTLE_LAYOUT.get(codename, {"scale": 0.45, "collar_cx": 40.0, "collar_off_y": -100.0, "neck_h": 35.0})
	var l_scale: float = float(lay["scale"])
	var collar_cx: float = float(lay.get("collar_cx", 40.0))
	var collar_off_y: float = float(lay.get("collar_off_y", -100.0))
	var neck_h: float = float(lay.get("neck_h", 35.0))
	var dir_f: float = 1.0 if f.facing >= 0 else -1.0
	var neck_pos := Vector2(f._vis_head_off.x, -neck_h * s + f._cached_bob_y + f._vis_head_off.y)
	var vis_sq: Vector2 = _get_mantle_vis_squash(f)
	var spr_scale := Vector2(dir_f * l_scale * s * f.squash.x * vis_sq.x * f._vis_turn_sx, l_scale * s * f.squash.y * vis_sq.y)
	var aa: bool = not f._use_web_fast_render
	var alpha_m: float = f.camo_alpha if f._use_web_fast_render else 1.0
	var ink_col := Color(0.05, 0.025, 0.08, alpha_m)
	var lid_col: Color = Color(0.18, 0.08, 0.07, alpha_m) if codename == "blaze" else Color(colors["body"].r, colors["body"].g, colors["body"].b, alpha_m)
	var acc_col := Color(colors["accent"].r, colors["accent"].g, colors["accent"].b, alpha_m)

	var eye_keys: Array[String] = ["near"]
	if anchors.has("far"):
		eye_keys.append("far")
	if anchors.has("third"):
		eye_keys.append("third")

	var is_sup_now: bool = _is_super_move(f) and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]
	var is_rage_now: bool = (f.rage_active or (f.is_boss and f.boss_phase >= 2)) and f.state != Fighter.State.KO
	var is_block_now: bool = (f.state == Fighter.State.BLOCKSTUN or f.is_guarding())
	var is_attack_now: bool = f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]

	canvas.draw_set_transform(neck_pos, f._vis_head_tilt, spr_scale)

	if f.state == Fighter.State.KO:
		var sclera_k := Color(0.95, 0.96, 0.98, 0.92 * alpha_m)
		for ek in eye_keys:
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var pts_e: PackedVector2Array = _build_ellipse_poly(ec, ea.z * 1.12, ea.w * 1.12)
			canvas.draw_colored_polygon(pts_e, sclera_k)
			canvas.draw_polyline(pts_e, ink_col, 2.8, aa)
			var xr: float = ea.z * 0.68
			var yr: float = ea.w * 0.68
			canvas.draw_line(ec + Vector2(-xr, -yr), ec + Vector2(xr, yr), ink_col, 3.8, aa)
			canvas.draw_line(ec + Vector2(xr, -yr), ec + Vector2(-xr, yr), ink_col, 3.8, aa)
	elif f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]:
		for ek in eye_keys:
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var pts_e: PackedVector2Array = _build_ellipse_poly(ec, ea.z * 1.08, ea.w * 1.08)
			canvas.draw_colored_polygon(pts_e, lid_col)
			var w_h: float = ea.w * 0.56
			var w_x: float = ea.z * 0.80
			canvas.draw_line(ec + Vector2(-w_x, -w_h), ec + Vector2(w_x * 0.45, 0.0), ink_col, 3.4, aa)
			canvas.draw_line(ec + Vector2(w_x * 0.45, 0.0), ec + Vector2(-w_x, w_h), ink_col, 3.4, aa)
		# Crisp anime impact shock ticks near the brow during hitstun
		var ne: Vector4 = anchors["near"]
		var bc := Vector2(ne.x - 128.0 - collar_cx - 22.0, ne.y - 128.0 + collar_off_y - 22.0)
		canvas.draw_line(bc, bc + Vector2(-10.0, -8.0), Color(1.0, 0.94, 0.55, 0.90 * alpha_m), 2.8, aa)
		canvas.draw_line(bc + Vector2(-3.0, 9.0), bc + Vector2(-14.0, 9.0), Color(1.0, 0.94, 0.55, 0.90 * alpha_m), 2.6, aa)
	elif is_sup_now or (is_rage_now and not is_block_now and not (f.state in [Fighter.State.TAUNT, Fighter.State.VICTORY])):
		# Overdrive roar: glowing iris flood, sweeping tapered flame eye trails, and fierce comic battle-cry brows
		var pulse_o: float = 0.78 + 0.22 * sin(f.anim_time * 22.0)
		var trail_len: float = (46.0 if is_sup_now else 28.0) * (0.90 + 0.20 * pulse_o)
		var glow_halo := Color(acc_col.r, acc_col.g, acc_col.b, (0.48 if is_sup_now else 0.34) * alpha_m)
		var glow_outer := Color(acc_col.r, acc_col.g, acc_col.b, (0.88 if is_sup_now else 0.72) * alpha_m)
		var glow_core := Color(1.0, 0.99, 0.90, (0.96 if is_sup_now else 0.86) * alpha_m)
		for ek in eye_keys:
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var rx: float = ea.z
			var ry: float = ea.w
			if ek == "third":
				# Kraken's vertical forehead mystic third eye flares upward into the crown instead of horizontally.
				var v_len: float = trail_len * 0.72
				var v_wave: float = sin(f.anim_time * 24.0) * 2.2
				var v_halo: PackedVector2Array = _build_vertical_eye_flare_poly(ec, maxf(rx * 0.92, 4.0), v_len * 1.12, v_wave)
				var v_mid: PackedVector2Array = _build_vertical_eye_flare_poly(ec, maxf(rx * 0.56, 2.6), v_len * 0.92, v_wave * 0.85)
				var v_core: PackedVector2Array = _build_vertical_eye_flare_poly(ec, maxf(rx * 0.28, 1.5), v_len * 0.62, v_wave * 0.65)
				canvas.draw_colored_polygon(v_halo, glow_halo)
				canvas.draw_colored_polygon(v_mid, glow_outer)
				canvas.draw_colored_polygon(v_core, glow_core)
				canvas.draw_colored_polygon(_build_ellipse_poly(ec, rx * 0.96, ry * 0.92), glow_outer)
				canvas.draw_colored_polygon(_build_ellipse_poly(ec, rx * 0.48, ry * 0.68), glow_core)
				continue
			var wave_y: float = sin(f.anim_time * 28.0 + ea.x * 0.1) * 3.0
			var tip_y: float = -ry * 0.62 + wave_y
			var t_w: float = maxf(ry * (0.64 if is_sup_now else 0.46), 3.0)
			# Strictly convex tapered flame eye-trail halo + inner ribbon streaming back-and-up from the outer corner.
			var halo_poly: PackedVector2Array = _build_eye_trail_poly(ec, rx, t_w * 0.82, trail_len * 1.12, tip_y)
			var trail_poly: PackedVector2Array = _build_eye_trail_poly(ec, rx, t_w * 0.50, trail_len * 0.92, tip_y)
			var core_poly: PackedVector2Array = _build_eye_trail_poly(ec, rx * 0.85, t_w * 0.24, trail_len * 0.62, tip_y * 0.78)
			canvas.draw_colored_polygon(halo_poly, glow_halo)
			canvas.draw_colored_polygon(trail_poly, glow_outer)
			canvas.draw_colored_polygon(core_poly, glow_core)
			# Bright glowing overdrive sclera + white-hot battle pupil
			var eye_fill: PackedVector2Array = _build_ellipse_poly(ec, rx * 0.94, ry * 0.78)
			canvas.draw_colored_polygon(eye_fill, glow_outer)
			var core_fill: PackedVector2Array = _build_ellipse_poly(ec + Vector2(rx * 0.12, 0.0), rx * 0.52, ry * 0.44)
			canvas.draw_colored_polygon(core_fill, glow_core)
			# Eye-conforming fierce slashed upper brow lid
			var slope_s: float = -1.0 if ek == "far" else 1.0
			var ly_s: float = -ry * (0.58 if slope_s > 0.0 else 0.05)
			var ry_s: float = -ry * (0.05 if slope_s > 0.0 else 0.58)
			var brow_pts: PackedVector2Array = _build_upper_lid_poly(ec, rx * 1.08, ry * 1.08, ly_s, ry_s)
			if brow_pts.size() >= 3:
				canvas.draw_colored_polygon(brow_pts, lid_col)
				canvas.draw_line(brow_pts[0], brow_pts[brow_pts.size() - 1], ink_col, 4.0, aa)
			var far_r: float = 0.48 if ek == "far" else 0.75
			canvas.draw_line(ec + Vector2(-rx * 0.72, ry * 0.78), ec + Vector2(rx * far_r, ry * 0.68), ink_col, 2.2, aa)
		if is_sup_now:
			# Crisp anime battle-roar energy ticks near the brow during Super activation
			var ne_s: Vector4 = anchors["near"]
			var rc := Vector2(ne_s.x - 128.0 - collar_cx - 18.0, ne_s.y - 128.0 + collar_off_y - 24.0)
			canvas.draw_line(rc, rc + Vector2(-13.0, -10.0), glow_core, 3.0, aa)
			canvas.draw_line(rc + Vector2(6.0, -8.0), rc + Vector2(-2.0, -20.0), acc_col, 2.8, aa)
			canvas.draw_line(rc + Vector2(-6.0, 10.0), rc + Vector2(-18.0, 6.0), glow_core, 2.6, aa)
	elif is_block_now:
		# Braced defensive squint: smooth convex ellipse-conforming upper & lower lids framing a tight slit
		var is_bstun: bool = (f.state == Fighter.State.BLOCKSTUN)
		var slit_h: float = 0.22 if is_bstun else 0.30
		for ek in eye_keys:
			if ek == "third":
				continue
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var rx: float = ea.z
			var ry: float = ea.w
			var slope_b: float = -1.0 if ek == "far" else 1.0
			var top_l: float = -ry * slit_h - (1.8 if slope_b > 0.0 else -1.8)
			var top_r: float = -ry * slit_h + (1.8 if slope_b > 0.0 else -1.8)
			var top_lid: PackedVector2Array = _build_upper_lid_poly(ec, rx * 1.10, ry * 1.08, top_l, top_r)
			var bot_lid: PackedVector2Array = _build_lower_lid_poly(ec, rx * 1.10, ry * 1.08, ry * slit_h)
			if top_lid.size() >= 3:
				canvas.draw_colored_polygon(top_lid, lid_col)
			if bot_lid.size() >= 3:
				canvas.draw_colored_polygon(bot_lid, lid_col)
			# Focused braced gleam peeking cleanly inside the defensive slit (clamped on far silhouette eyes)
			var gleam_r: float = 0.36 if ek == "far" else 0.58
			canvas.draw_line(ec + Vector2(-rx * 0.42, 0.0), ec + Vector2(rx * gleam_r, 0.0), Color(1.0, 0.97, 0.86, 0.78 * alpha_m), 2.2, aa)
			if top_lid.size() >= 3:
				canvas.draw_line(top_lid[0], top_lid[top_lid.size() - 1], ink_col, 3.6, aa)
			if bot_lid.size() >= 3:
				canvas.draw_line(bot_lid[0], bot_lid[bot_lid.size() - 1], ink_col, 2.6, aa)
		if is_bstun:
			var ne_b: Vector4 = anchors["near"]
			var sb := Vector2(ne_b.x - 128.0 - collar_cx - 20.0, ne_b.y - 128.0 + collar_off_y - 16.0)
			canvas.draw_line(sb, sb + Vector2(-9.0, -5.0), Color(0.65, 0.92, 1.0, 0.88 * alpha_m), 2.4, aa)
			canvas.draw_line(sb + Vector2(-2.0, 7.0), sb + Vector2(-11.0, 8.0), Color(0.65, 0.92, 1.0, 0.88 * alpha_m), 2.2, aa)
	elif is_attack_now:
		# Determined battle glare / furrowed brow during Attack Startup & Attack Active (convex eye-socket conforming)
		var is_act: bool = (f.state == Fighter.State.ATTACK_ACTIVE)
		for ek in eye_keys:
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var rx: float = ea.z
			var ry: float = ea.w
			if ek == "third":
				# Kraken's vertical third eye pulses with a focused mystic slit during attacks rather than a horizontal lid.
				var glow_a := Color(acc_col.r, acc_col.g, acc_col.b, (0.72 if is_act else 0.48) * alpha_m)
				canvas.draw_colored_polygon(_build_ellipse_poly(ec, rx * 0.84, ry * 0.88), glow_a)
				canvas.draw_line(ec + Vector2(0.0, -ry * 0.70), ec + Vector2(0.0, ry * 0.70), Color(1.0, 0.97, 0.82, 0.90 * alpha_m), 2.6, aa)
				continue
			var slope_a: float = -1.0 if ek == "far" else 1.0
			var drop_in: float = 0.02 if is_act else 0.14
			var drop_out: float = 0.56 if is_act else 0.66
			var ly_a: float = -ry * (drop_out if slope_a > 0.0 else drop_in)
			var ry_a: float = -ry * (drop_in if slope_a > 0.0 else drop_out)
			var glare_lid: PackedVector2Array = _build_upper_lid_poly(ec, rx * 1.08, ry * 1.08, ly_a, ry_a)
			if glare_lid.size() >= 3:
				canvas.draw_colored_polygon(glare_lid, lid_col)
				canvas.draw_line(glare_lid[0], glare_lid[glare_lid.size() - 1], ink_col, 3.8 if is_act else 3.2, aa)
			var far_ra: float = 0.46 if ek == "far" else 0.72
			canvas.draw_line(ec + Vector2(-rx * 0.72, ry * 0.80), ec + Vector2(rx * far_ra, ry * 0.68), ink_col, 2.2, aa)
	elif f.blink_duration > 0.0:
		for ek in eye_keys:
			if ek == "third":
				continue
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var pts_e: PackedVector2Array = _build_ellipse_poly(ec, ea.z * 1.05, ea.w * 1.02)
			canvas.draw_colored_polygon(pts_e, lid_col)
			canvas.draw_arc(ec + Vector2(0.0, -ea.w * 0.15), ea.z * 0.95, 0.15 * PI, 0.85 * PI, 10, ink_col, 3.0, aa)
	elif f.state in [Fighter.State.TAUNT, Fighter.State.VICTORY]:
		for ek in eye_keys:
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var pts_e: PackedVector2Array = _build_ellipse_poly(ec, ea.z * 1.04, ea.w * 0.96)
			canvas.draw_colored_polygon(pts_e, lid_col)
			canvas.draw_arc(ec + Vector2(0.0, ea.w * 0.35), ea.z * 0.92, 1.15 * PI, 1.85 * PI, 10, ink_col, 3.2, aa)
		var ne_v: Vector4 = anchors["near"]
		var gl_v := Vector2(ne_v.x - 128.0 - collar_cx + 4.0, ne_v.y - 128.0 + collar_off_y - 4.0)
		canvas.draw_line(gl_v + Vector2(-9.0, 0.0), gl_v + Vector2(9.0, 0.0), Color(1.0, 1.0, 1.0, 0.92 * alpha_m), 2.4, aa)
		canvas.draw_line(gl_v + Vector2(0.0, -9.0), gl_v + Vector2(0.0, 9.0), acc_col, 2.4, aa)
	else:
		# Subtle opponent-tracking specular catchlights so fighters visibly watch jumps and dashes.
		var lx: float = clampf(f.eye_look_target.x * dir_f, -1.0, 1.0)
		var ly: float = clampf(f.eye_look_target.y, -0.8, 0.8)
		var look_off := Vector2(lx * 3.4, ly * 2.4)
		for ek in eye_keys:
			if ek == "third":
				continue
			var ea: Vector4 = anchors[ek]
			var ec := Vector2(ea.x - 128.0 - collar_cx, ea.y - 128.0 + collar_off_y)
			var cp: Vector2 = ec + look_off
			canvas.draw_circle(cp, 3.4, Color(acc_col.r, acc_col.g, acc_col.b, 0.28 * alpha_m))
			canvas.draw_circle(cp, 2.0, Color(1.0, 1.0, 1.0, 0.72 * alpha_m))

	# Power eye flare star during Attack Active, Rage, Overdrive/Boss Phase 2, or active trait
	var power_glint: bool = (f.state == Fighter.State.ATTACK_ACTIVE or is_rage_now or (f.trait_active_flag and codename in ["spark", "blaze", "kraken"]))
	if power_glint and not (f.state in [Fighter.State.KO, Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]) and not is_block_now:
		var pulse: float = 0.72 + 0.28 * sin(f.anim_time * 18.0)
		var glint_key: String = "third" if (codename == "kraken" and anchors.has("third")) else "near"
		var ga: Vector4 = anchors[glint_key]
		var gc := Vector2(ga.x - 128.0 - collar_cx, ga.y - 128.0 + collar_off_y)
		var g_col := Color(acc_col.r, acc_col.g, acc_col.b, 0.42 * pulse * alpha_m)
		var star_r: float = (18.0 if is_sup_now else (15.0 if f.state == Fighter.State.ATTACK_ACTIVE else 12.0)) * (0.85 + 0.30 * pulse)
		canvas.draw_circle(gc, ga.z * 0.92, g_col)
		canvas.draw_line(gc + Vector2(-star_r, 0.0), gc + Vector2(star_r, 0.0), Color(1.0, 0.98, 0.85, 0.88 * pulse * alpha_m), 2.6, aa)
		canvas.draw_line(gc + Vector2(0.0, -star_r), gc + Vector2(0.0, star_r), Color(acc_col.r, acc_col.g, acc_col.b, 0.88 * pulse * alpha_m), 2.6, aa)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Helper building a closed ellipse polygon for expression eyelid fills.
func _build_ellipse_poly(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(12)
	for i in range(12):
		var a: float = float(i) * (TAU / 12.0)
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry)
	return pts


## Builds a strictly convex upper-ellipse-conforming eyelid cap ending along a slanted brow chord.
func _build_upper_lid_poly(center: Vector2, rx: float, ry: float, left_y: float, right_y: float) -> PackedVector2Array:
	var a0: float = PI - asin(clampf(left_y / maxf(ry, 1.0), -0.90, 0.90))
	var a1: float = TAU + asin(clampf(right_y / maxf(ry, 1.0), -0.90, 0.90))
	if a1 <= a0 + 0.08:
		return PackedVector2Array()
	var steps: int = 8
	var pts := PackedVector2Array()
	pts.resize(steps + 1)
	for i in range(steps + 1):
		var a: float = lerpf(a0, a1, float(i) / float(steps))
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry)
	return pts


## Builds a strictly convex lower-ellipse-conforming eyelid cap for braced defensive squints.
func _build_lower_lid_poly(center: Vector2, rx: float, ry: float, cut_y: float) -> PackedVector2Array:
	var a0: float = asin(clampf(cut_y / maxf(ry, 1.0), 0.0, 0.90))
	var a1: float = PI - a0
	if a1 <= a0 + 0.08:
		return PackedVector2Array()
	var steps: int = 8
	var pts := PackedVector2Array()
	pts.resize(steps + 1)
	for i in range(steps + 1):
		var a: float = lerpf(a0, a1, float(i) / float(steps))
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry)
	return pts


## Builds a guaranteed simple, non-self-intersecting tapered flame ribbon streaming backward from an eye corner.
func _build_eye_trail_poly(ec: Vector2, rx: float, half_w: float, trail_len: float, tip_y: float) -> PackedVector2Array:
	var hw: float = maxf(half_w, 1.2)
	var mid_x: float = -maxf(rx * 0.45, trail_len * 0.36)
	var mid_y: float = tip_y * 0.42
	var len_eff: float = maxf(trail_len, absf(mid_x) + 4.0)
	return PackedVector2Array([
		ec + Vector2(rx * 0.22, -hw * 0.45),
		ec + Vector2(mid_x, mid_y - hw),
		ec + Vector2(-len_eff, tip_y),
		ec + Vector2(mid_x, mid_y + hw),
		ec + Vector2(rx * 0.22, hw * 0.45),
	])


## Builds a guaranteed simple upward mystic flame spire for Kraken's vertical forehead third eye.
func _build_vertical_eye_flare_poly(ec: Vector2, half_w: float, spire_h: float, tip_x: float) -> PackedVector2Array:
	var hw: float = maxf(half_w, 1.2)
	var h_eff: float = maxf(spire_h, 10.0)
	var mid_y: float = -h_eff * 0.38
	var mid_x: float = tip_x * 0.45
	return PackedVector2Array([
		ec + Vector2(-hw * 0.55, 2.0),
		ec + Vector2(mid_x - hw, mid_y),
		ec + Vector2(tip_x, -h_eff),
		ec + Vector2(mid_x + hw, mid_y),
		ec + Vector2(hw * 0.55, 2.0),
	])


## Renders foreground attacking/guarding/grappling arms and suction-cup/elemental overlays in front of the mantle.
func draw_front_arms_layer(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty() or not f._has_painted_mantle:
		return
	var colors: Dictionary = f.data["colors"]
	var style: String = str(f.data["style"])
	var s: float = float(f.data["body_scale"])
	var arm_thick: float = float(f.data.get("arm_thickness", 1.0))
	var active_atk: bool = (f.state == Fighter.State.ATTACK_ACTIVE)

	# Guard arms (or all active combat arms on unmigrated fighters) render in front of the mantle.
	var front_pass: int = 4 if f._has_painted_tentacles else 2
	f.arm_system.draw_arm_layer(canvas, front_pass, colors, style, s, active_atk, arm_thick, 1.0, f._tentacle_tex)

	# Subtle state reaction overlays for painted sprites (KO dizzy halo / victory gleam)
	var aa: bool = not f._use_web_fast_render
	var neck_h: float = get_neck_height(f.data)
	var mantle_pos := Vector2(f._vis_head_off.x, -(neck_h + 33.0) * s + f._cached_bob_y + f._vis_head_off.y)
	if f.state == Fighter.State.KO:
		var halo_c: Color = Color(1.0, 0.90, 0.35, 0.94)
		for si in range(3):
			var ang: float = f.anim_time * 4.8 + float(si) * (TAU / 3.0)
			var sp: Vector2 = mantle_pos + Vector2(cos(ang) * 28.0 * s, -36.0 * s + sin(ang) * 7.0 * s)
			if GameState.tex_spark_star != null:
				var ss: float = 8.5 * s
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(sp.x - ss, sp.y - ss, ss * 2.0, ss * 2.0), false, halo_c)
			else:
				canvas.draw_circle(sp, 3.8 * s, halo_c)
	elif f.state == Fighter.State.TAUNT or f.state == Fighter.State.VICTORY:
		var acc_c: Color = colors["accent"]
		for vi in range(2):
			var vp: Vector2 = mantle_pos + Vector2((28.0 if vi == 0 else -24.0) * s, (-32.0 + sin(f.anim_time * 6.0 + float(vi) * 2.0) * 5.0) * s)
			if GameState.tex_spark_star != null:
				var vs: float = 11.0 * s
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(vp.x - vs, vp.y - vs, vs * 2.0, vs * 2.0), false, acc_c.lerp(Color.WHITE, 0.55))
			else:
				canvas.draw_line(vp + Vector2(-5.0 * s, 0.0), vp + Vector2(5.0 * s, 0.0), Color.WHITE, 2.2 * s, aa)
				canvas.draw_line(vp + Vector2(0.0, -5.0 * s), vp + Vector2(0.0, 5.0 * s), acc_c, 2.2 * s, aa)


## Draws unoutlined diegetic HUD elements on top of the fighter (P1/P2 marker, Guard shield pips, burn flames, ink drips).
func draw_overlay_layer(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty():
		return
	var aa: bool = not f._use_web_fast_render
	var colors: Dictionary = f.data["colors"]
	var s: float = float(f.data["body_scale"])
	var active_atk: bool = (f.state == Fighter.State.ATTACK_ACTIVE)
	var is_all_free_air: bool = (not f.grounded and f.arm_system.count_move == 0 and f.state in [Fighter.State.AIRBORNE, Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE])

	# Active attack slash smears & Anchor/Guard/Air-bonus rings outside CanvasGroup outline
	var is_ex_or_sup: bool = bool(f.current_move.get("is_ex_special", false)) or bool(f.current_move.get("is_super", false))
	var is_heavy_or_sup: bool = active_atk and (bool(f.current_move.get("heavy", false)) or is_ex_or_sup)
	f.arm_system.draw_arm_vfx_overlay(canvas, colors, s, active_atk, f.is_anchored(), is_all_free_air, clampf(f.guard_hp / 100.0, 0.0, 1.0), str(f.data.get("style", "")), is_heavy_or_sup, is_ex_or_sup)
	FighterAccessories.draw_front(f, canvas)

	var dir_f_ov: float = 1.0 if f.facing >= 0 else -1.0

	# Archetype Trait Ready Crown Orbit (signals armed passive/active signature across all 9 fighters)
	if f.trait_active_flag and f.state != Fighter.State.KO and not f.preview_mode:
		var t_acc: Color = colors["accent"].lerp(Color.WHITE, 0.35)
		var t_center := Vector2(f._vis_head_off.x, -96.0 * s + f._cached_bob_y)
		for ti in range(2):
			var ta: float = f.anim_time * 3.4 + float(ti) * PI
			var tp: Vector2 = t_center + Vector2(cos(ta) * 40.0 * s, sin(ta) * 10.0 * s)
			if GameState.tex_spark_star != null:
				var tr: float = 9.0 * s
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(tp.x - tr, tp.y - tr, tr * 2.0, tr * 2.0), false, t_acc)
			else:
				canvas.draw_circle(tp, 3.6 * s, t_acc)

	# 8-Arm Overwhelm Ready Slipstream Chevrons (dash/wall-leap boost armed)
	if f.overwhelm_timer > 0.0 and f.state != Fighter.State.KO and not f.preview_mode:
		var ow_a: float = clampf(f.overwhelm_timer / 0.42, 0.0, 1.0) * 0.85
		var ow_c := Color(0.22, 0.78, 0.99, ow_a)
		for oi in range(2):
			var ox: float = -dir_f_ov * (22.0 + float(oi) * 16.0) * s
			var oy: float = -54.0 * s + f._cached_bob_y
			var chev := PackedVector2Array([
				Vector2(ox - dir_f_ov * 8.0 * s, oy - 14.0 * s),
				Vector2(ox + dir_f_ov * 8.0 * s, oy),
				Vector2(ox - dir_f_ov * 8.0 * s, oy + 14.0 * s),
			])
			canvas.draw_polyline(chev, ow_c, 3.0 * s, aa)

	# Diegetic Super Armor & Counter Stance Shields (warn opponents before mashing)
	if f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE, Fighter.State.JET_DASH] and not f.preview_mode:
		if f.super_armor_hits > 0:
			var arm_p: float = 0.72 + 0.28 * sin(f.anim_time * 18.0)
			var arm_c := Color(1.0, 0.82, 0.24, 0.88 * arm_p)
			var ac := Vector2(0.0, -56.0 * s)
			canvas.draw_arc(ac, 48.0 * s, -0.82, 0.82, 12, arm_c, 4.2 * s, aa)
			canvas.draw_arc(ac, 48.0 * s, PI - 0.82, PI + 0.82, 12, arm_c, 4.2 * s, aa)
		if f.counter_hits_left > 0:
			var cnt_p: float = 0.65 + 0.35 * sin(f.anim_time * 16.0)
			var cc := Vector2(0.0, -56.0 * s)
			var cr: float = 42.0 * s
			var diam := PackedVector2Array([
				cc + Vector2(0.0, -cr),
				cc + Vector2(cr * 0.72, 0.0),
				cc + Vector2(0.0, cr),
				cc + Vector2(-cr * 0.72, 0.0),
				cc + Vector2(0.0, -cr),
			])
			canvas.draw_polyline(diam, Color(0.18, 0.94, 0.82, 0.85 * cnt_p), 3.0 * s, aa)

	# Live Grapple Hold Interactive Cues (teal Throw-Tech window -> golden Pummel ready)
	if f.state == Fighter.State.GRAPPLED and f.grappled_by != null and is_instance_valid(f.grappled_by):
		var g_elapsed: float = f.grappled_by.grapple_hold_elapsed
		var gc_pos := Vector2(0.0, -54.0 * s)
		if g_elapsed <= 0.16:
			var tech_k: float = clampf(g_elapsed / 0.16, 0.0, 1.0)
			var tech_r: float = lerpf(48.0, 20.0, tech_k) * s
			canvas.draw_arc(gc_pos, tech_r, 0.0, TAU, 20, Color(0.18, 0.92, 0.85, 0.90), 3.4 * s, aa)
		elif not f.grappled_by.grapple_pummel_done:
			var pm_p: float = 0.60 + 0.40 * sin(f.anim_time * 24.0)
			canvas.draw_arc(gc_pos, 32.0 * s, 0.0, TAU, 16, Color(1.0, 0.88, 0.24, 0.82 * pm_p), 2.8 * s, aa)

	# Diegetic Startup Telegraphs (Overhead / Low / Grab / Hold-S EX Charge Preview)
	if f.state == Fighter.State.ATTACK_STARTUP and not f.preview_mode:
		var tele_dur: float = maxf(0.04, float(f.current_move.get("startup", 0.14)))
		var tele_k: float = clampf(f.state_timer / tele_dur, 0.0, 1.0)
		var h_type_ov: int = int(f.current_move.get("hit_height", Fighter.HitHeight.MID))
		var is_grab_ov: bool = bool(f.current_move.get("is_grapple", false))
		if is_grab_ov:
			var gp := Vector2(dir_f_ov * 36.0 * s, -54.0 * s)
			var gr_ov: float = lerpf(18.0, 44.0, tele_k) * s
			canvas.draw_arc(gp, gr_ov, 0.0, TAU, 18, Color(0.96, 0.25, 0.37, 0.90), 3.6 * s, aa)
			canvas.draw_arc(gp, gr_ov * 0.65, -1.2, 1.2, 10, Color(1.0, 1.0, 1.0, 0.78), 2.2 * s, aa)
		elif h_type_ov == Fighter.HitHeight.OVERHEAD:
			var oh_p := Vector2(dir_f_ov * 14.0 * s, -124.0 * s + f._cached_bob_y - tele_k * 10.0 * s)
			var oh_col := Color(1.0, 0.75, 0.14, 0.94)
			var oh_chev := PackedVector2Array([
				oh_p + Vector2(-13.0 * s, -8.0 * s),
				oh_p + Vector2(0.0, 8.0 * s),
				oh_p + Vector2(13.0 * s, -8.0 * s),
			])
			canvas.draw_circle(oh_p, 16.0 * s, Color(1.0, 0.75, 0.14, 0.24))
			canvas.draw_polyline(oh_chev, oh_col, 4.2 * s, aa)
			canvas.draw_polyline(oh_chev, Color(1.0, 0.98, 0.85, 0.85), 1.8 * s, aa)
		elif h_type_ov == Fighter.HitHeight.LOW:
			var lw_p := Vector2(dir_f_ov * 44.0 * s, -8.0 * s)
			var lw_col := Color(0.22, 0.74, 0.97, 0.94)
			canvas.draw_line(lw_p + Vector2(-dir_f_ov * 18.0 * s, 0.0), lw_p + Vector2(dir_f_ov * 14.0 * s, 0.0), lw_col, 3.6 * s, aa)
			var lw_chev := PackedVector2Array([
				lw_p + Vector2(dir_f_ov * 6.0 * s, -7.0 * s),
				lw_p + Vector2(dir_f_ov * 18.0 * s, 0.0),
				lw_p + Vector2(dir_f_ov * 6.0 * s, 7.0 * s),
			])
			canvas.draw_polyline(lw_chev, lw_col, 3.2 * s, aa)
		if bool(f.current_move.get("heavy", false)) or is_ex_or_sup:
			var tele_c: Color = Color("#fde047") if is_ex_or_sup else colors["accent"]
			var tele_p := Vector2(dir_f_ov * 20.0 * s, -62.0 * s + f._cached_bob_y)
			var tele_r: float = lerpf(10.0, 32.0, tele_k) * s
			canvas.draw_arc(tele_p, tele_r, 0.0, TAU, 16, Color(tele_c.r, tele_c.g, tele_c.b, (1.0 - tele_k * 0.45) * 0.85), 2.8 * s, aa)
			if GameState.tex_spark_star != null:
				var ts: float = (11.0 if is_ex_or_sup else 8.0) * s * (0.65 + (1.0 - tele_k) * 0.55)
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(tele_p.x - ts, tele_p.y - ts, ts * 2.0, ts * 2.0), false, Color(1.0, 0.99, 0.88, 0.88))
		if bool(f.current_move.get("is_special", false)) and not bool(f.current_move.get("is_ex_special", false)) and f.ink >= Fighter.SPECIAL_COST:
			var ex_p := Vector2(dir_f_ov * 20.0 * s, -62.0 * s + f._cached_bob_y)
			canvas.draw_arc(ex_p, lerpf(24.0, 36.0, 1.0 - tele_k) * s, -0.9, 0.9, 10, Color(1.0, 0.88, 0.24, 0.82), 2.6 * s, aa)

	# Cancel-Ready Rim Spark (desktop cue for exact cancel link timing)
	if f.cancel_window and f.state in [Fighter.State.ATTACK_ACTIVE, Fighter.State.ATTACK_RECOVERY] and not f.preview_mode:
		var ck_p := Vector2(dir_f_ov * 34.0 * s, -72.0 * s)
		if GameState.tex_spark_star != null:
			var cs_r: float = 9.0 * s
			canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(ck_p.x - cs_r, ck_p.y - cs_r, cs_r * 2.0, cs_r * 2.0), false, Color(0.55, 0.95, 1.0, 0.88))
		else:
			canvas.draw_circle(ck_p, 4.0 * s, Color(0.55, 0.95, 1.0, 0.88))

	# Glowing curved Energy Guard Shield in front of the fighter when guarding (teal/amber/crimson + white-gold parry pulse)
	if f.is_guarding() and f.state != Fighter.State.KO:
		var g_pct: float = clampf(f.guard_hp / 100.0, 0.0, 1.0)
		var sh_col: Color = Color("#2dd4bf") if g_pct >= 0.55 else (Color("#fbbf24") if g_pct >= 0.25 else Color("#f43f5e"))
		if f.parry_window > 0.0:
			sh_col = Color("#fef08a").lerp(Color.WHITE, 0.55)
		var sh_pos := Vector2(dir_f_ov * 42.0 * s, (-44.0 if f.is_crouch_guarding() else -56.0) * s)
		var sh_r: float = (36.0 if f.is_crouch_guarding() else 42.0) * s
		var base_ang: float = 0.0 if f.facing >= 0 else PI
		if GameState.tex_glow != null:
			var gl_sz: float = sh_r * 1.9
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(sh_pos.x - gl_sz * 0.5, sh_pos.y - gl_sz * 0.5, gl_sz, gl_sz), false, Color(sh_col.r, sh_col.g, sh_col.b, 0.32 if f.parry_window > 0.0 else 0.18))
		canvas.draw_arc(sh_pos, sh_r, base_ang - 0.95, base_ang + 0.95, 18, Color(sh_col.r, sh_col.g, sh_col.b, 0.92), 6.2 * s if f.parry_window > 0.0 else 4.6 * s, aa)
		canvas.draw_arc(sh_pos, sh_r - 3.0 * s, base_ang - 0.85, base_ang + 0.85, 16, Color(1.0, 1.0, 1.0, 0.72), 2.0 * s, aa)
		if g_pct < 0.35:
			var cr_col := Color(1.0, 0.92, 0.92, 0.90)
			var c_a: Vector2 = sh_pos + Vector2(cos(base_ang - 0.25), sin(base_ang - 0.25)) * sh_r
			var c_b: Vector2 = sh_pos + Vector2(cos(base_ang + 0.30), sin(base_ang + 0.30)) * sh_r
			canvas.draw_polyline(PackedVector2Array([
				c_a,
				c_a + Vector2(-dir_f_ov * 9.0 * s, 7.0 * s),
				c_a + Vector2(-dir_f_ov * 3.0 * s, 14.0 * s),
			]), cr_col, 2.2 * s, aa)
			canvas.draw_polyline(PackedVector2Array([
				c_b,
				c_b + Vector2(-dir_f_ov * 10.0 * s, -6.0 * s),
				c_b + Vector2(-dir_f_ov * 4.0 * s, -13.0 * s),
			]), cr_col, 2.2 * s, aa)
	elif f.arm_stance == Fighter.ArmStance.BARRAGE and f.state != Fighter.State.KO:
		var od_pulse: float = 0.22 + 0.14 * sin(f.anim_time * 12.0)
		canvas.draw_arc(Vector2(0.0, -6.0 * s), 44.0 * s, 0.0, TAU, 24, Color(0.98, 0.54, 0.16, od_pulse), 3.0 * s, aa)

	var bob_y: float = f._cached_bob_y + f._vis_head_off.y
	var neck_h: float = get_neck_height(f.data)
	var mantle_pos := Vector2(f._vis_head_off.x, -(neck_h + 29.0) * s + bob_y)

	# Transient painterly elemental hit reaction overlay on struck defender
	if f.elem_react_timer > 0.0:
		var er_t: float = clampf(f.elem_react_timer / maxf(f.elem_react_dur, 0.01), 0.0, 1.0)
		var bolt_t: Texture2D = GameState.tex_lightning_bolt
		var mist_t: Texture2D = GameState.tex_mist_puff
		var shock_t: Texture2D = GameState.tex_shock_ring
		var slash_t: Texture2D = GameState.tex_slash_arc
		var bub_t: Texture2D = GameState.tex_bubble
		var spark_t: Texture2D = GameState.tex_spark_star
		match f.elem_react_kind:
			"fire":
				for fi in range(3):
					var f_ang: float = f.anim_time * 12.0 + float(fi) * 2.1
					var f_pos: Vector2 = mantle_pos + Vector2(sin(f_ang) * 24.0 * s, (12.0 - fmod(f.anim_time * 4.5 + float(fi) * 0.3, 1.0) * 52.0) * s)
					var ms: float = 16.0 * s * er_t
					if mist_t != null:
						canvas.draw_texture_rect(mist_t, Rect2(f_pos.x - ms, f_pos.y - ms, ms * 2.0, ms * 2.0), false, Color(1.0, 0.48, 0.12, er_t * 0.85))
					if spark_t != null:
						canvas.draw_texture_rect(spark_t, Rect2(f_pos.x - ms * 0.55, f_pos.y - ms * 0.55, ms * 1.1, ms * 1.1), false, Color(1.0, 0.94, 0.40, er_t * 0.92))
			"blue_ringed":
				if bolt_t != null:
					for bi in range(2):
						var zp: Vector2 = mantle_pos + Vector2(-8.0 + float(bi) * 16.0, -10.0 + float(bi) * 16.0) * s
						canvas.draw_set_transform(zp, sin(f.anim_time * 28.0 + float(bi)) * 0.6 + float(bi) * 1.1, Vector2.ONE)
						canvas.draw_texture_rect(bolt_t, Rect2(-28.0 * s, -11.0 * s, 56.0 * s, 22.0 * s), false, Color(0.99, 0.92, 0.38, er_t * 0.95))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"water":
				if shock_t != null:
					var wr: float = (40.0 + (1.0 - er_t) * 24.0) * s
					canvas.draw_texture_rect(shock_t, Rect2(mantle_pos.x - wr, mantle_pos.y - wr, wr * 2.0, wr * 2.0), false, Color(0.68, 0.94, 1.0, er_t * 0.78))
				if bub_t != null:
					for wi in range(3):
						var wp: Vector2 = mantle_pos + Vector2((-22.0 + float(wi) * 22.0) * s, (-24.0 + (1.0 - er_t) * 32.0) * s)
						var ws: float = 8.0 * s * er_t
						canvas.draw_texture_rect(bub_t, Rect2(wp.x - ws, wp.y - ws, ws * 2.0, ws * 2.0), false, Color(0.84, 0.98, 1.0, er_t * 0.90))
			"earth":
				if shock_t != null:
					var er_r: float = 42.0 * s
					canvas.draw_texture_rect(shock_t, Rect2(mantle_pos.x - er_r, mantle_pos.y - er_r, er_r * 2.0, er_r * 2.0), false, Color(0.96, 0.68, 0.16, er_t * 0.78))
				if mist_t != null:
					for ei in range(2):
						var ep: Vector2 = mantle_pos + Vector2((-22.0 if ei == 0 else 22.0) * s, 8.0 * s)
						var em: float = 18.0 * s * er_t
						canvas.draw_texture_rect(mist_t, Rect2(ep.x - em, ep.y - em, em * 2.0, em * 2.0), false, Color(0.82, 0.66, 0.38, er_t * 0.78))
			"air":
				if slash_t != null:
					var ar_s: float = 44.0 * s
					canvas.draw_set_transform(mantle_pos, f.anim_time * 10.0, Vector2.ONE)
					canvas.draw_texture_rect(slash_t, Rect2(-ar_s, -ar_s, ar_s * 2.0, ar_s * 2.0), false, Color(0.68, 0.98, 0.86, er_t * 0.88))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"titan":
				if shock_t != null:
					var tr_s: float = (38.0 + (1.0 - er_t) * 20.0) * s
					canvas.draw_texture_rect(shock_t, Rect2(mantle_pos.x - tr_s, mantle_pos.y - tr_s, tr_s * 2.0, tr_s * 2.0), false, Color(1.0, 0.84, 0.28, er_t * 0.86))
			_:
				if mist_t != null:
					for vi in range(2):
						var vp_e: Vector2 = mantle_pos + Vector2(cos(f.anim_time * 9.0 + float(vi) * PI) * 24.0, sin(f.anim_time * 9.0 + float(vi) * PI) * 16.0) * s
						var vm: float = 16.0 * s * er_t
						canvas.draw_texture_rect(mist_t, Rect2(vp_e.x - vm, vp_e.y - vm, vm * 2.0, vm * 2.0), false, Color(0.68, 0.36, 0.98, er_t * 0.75))

	# Venom Stacks / Venom Bubbles / Ink / Giant Bubble Trap overlays
	if f.venom_timer > 0.0:
		for vb_i in range(3):
			var vb_t: float = fmod(f.anim_time * 1.6 + float(vb_i) * 0.33, 1.0)
			var vb_x: float = ((-28.0 if vb_i == 0 else (28.0 if vb_i == 1 else 6.0)) + sin(f.anim_time * 7.0 + float(vb_i) * 2.1) * 6.0) * s
			var vb_y: float = (12.0 - vb_t * 58.0) * s
			var vb_p: Vector2 = mantle_pos + Vector2(vb_x, vb_y)
			var vb_a: float = (1.0 - vb_t) * 0.85
			if GameState.tex_bubble != null:
				var bs_v: float = 6.5 * s
				canvas.draw_texture_rect(GameState.tex_bubble, Rect2(vb_p.x - bs_v, vb_p.y - bs_v, bs_v * 2.0, bs_v * 2.0), false, Color(0.25, 0.98, 1.0, vb_a))
			else:
				canvas.draw_circle(vb_p, 4.2 * s, Color(0.0, 0.92, 1.0, vb_a * 0.45))
	if f.venom_stacks > 0:
		for vs in range(f.venom_stacks):
			var va: float = f.anim_time * 5.0 + float(vs) * (TAU / float(f.venom_stacks))
			var vp: Vector2 = mantle_pos + Vector2(cos(va) * 52.0 * s, sin(va) * 28.0 * s)
			if GameState.tex_glow != null:
				canvas.draw_texture_rect(GameState.tex_glow, Rect2(vp.x - 14.0, vp.y - 14.0, 28.0, 28.0), false, Color(0.0, 0.95, 1.0, 0.72))
			if GameState.tex_spark_star != null:
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(vp.x - 10.0, vp.y - 10.0, 20.0, 20.0), false, Color(0.72, 1.0, 1.0, 0.96))
	if f.ink_slow_timer > 0.0:
		if GameState.tex_ink_blot != null:
			canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(mantle_pos.x - 42.0, mantle_pos.y - 34.0, 44.0, 44.0), false, Color(0.08, 0.04, 0.16, 0.76))
			canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(mantle_pos.x - 2.0, mantle_pos.y - 14.0, 38.0, 38.0), false, Color(0.08, 0.04, 0.16, 0.72))
		else:
			canvas.draw_circle(mantle_pos + Vector2(-18.0, -14.0), 14.0, Color(0.1, 0.05, 0.2, 0.55))
	if f.is_bubble_trapped:
		var b_center := Vector2(0.0, -52.0 * s)
		var br: float = 72.0 * s
		if GameState.tex_glow != null:
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(b_center.x - br * 1.15, b_center.y - br * 1.15, br * 2.3, br * 2.3), false, Color(0.32, 0.92, 1.0, 0.34))
		if GameState.tex_bubble != null:
			canvas.draw_texture_rect(GameState.tex_bubble, Rect2(b_center.x - br, b_center.y - br, br * 2.0, br * 2.0), false, Color(0.84, 0.98, 1.0, 0.92))
		else:
			canvas.draw_circle(b_center, 66.0 * s, Color(0.34, 0.94, 1.0, 0.28))
		if GameState.tex_spark_star != null:
			var gls: float = 16.0 * s
			canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(b_center.x - 26.0 * s - gls, b_center.y - 28.0 * s - gls, gls * 2.0, gls * 2.0), false, Color(1.0, 1.0, 1.0, 0.85))

	# Hitstun / Knockdown directional water & sweat recoil droplets (deterministic anim_time math)
	if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]:
		var back_d: float = -float(f.facing)
		for dr_i in range(3):
			var ph: float = fposmod(f.anim_time * 3.8 + float(dr_i) * 0.33, 1.0)
			var dx: float = back_d * (22.0 + ph * (34.0 + float(dr_i) * 9.0)) * s
			var dy: float = (-18.0 - float(dr_i) * 10.0 - sin(ph * PI) * 18.0 + ph * 22.0) * s
			var dp: Vector2 = mantle_pos + Vector2(dx, dy)
			var dr: float = lerpf(5.8, 2.2, ph) * s
			var da: float = (1.0 - ph * 0.85) * 0.90
			canvas.draw_line(dp - Vector2(back_d * 8.0 * s, -3.0 * s), dp, Color(0.84, 0.96, 1.0, da * 0.72), 2.4 * s, aa)
			canvas.draw_circle(dp, dr, Color(0.95, 0.99, 1.0, da))

	# Hydrodynamic cavitation wake arcs during Jet Dash or high-speed lunges
	if (f.state == Fighter.State.JET_DASH or absf(f.velocity.x) > 370.0) and f.state != Fighter.State.KO:
		var trail_d: float = -signf(f.velocity.x) if absf(f.velocity.x) > 10.0 else -float(f.facing)
		var wk_acc: Color = colors["accent"].lerp(Color("#e0f2fe"), 0.55)
		for wk_i in range(3):
			var wy: float = (-32.0 - float(wk_i) * 24.0) * s + bob_y * 0.5
			var wx: float = trail_d * (34.0 + float(wk_i) * 18.0 + fmod(f.anim_time * 180.0 + float(wk_i) * 14.0, 26.0)) * s
			var wl: float = (34.0 + float(wk_i) * 10.0) * s
			var wa: float = 0.62 - float(wk_i) * 0.14
			canvas.draw_line(Vector2(wx, wy), Vector2(wx + trail_d * wl, wy + (float(wk_i - 1) * 4.0) * s), Color(wk_acc.r, wk_acc.g, wk_acc.b, wa), (3.4 - float(wk_i) * 0.7) * s, aa)
			canvas.draw_line(Vector2(wx, wy), Vector2(wx + trail_d * wl * 0.55, wy), Color(1.0, 1.0, 1.0, wa * 0.85), 1.6 * s, aa)

	# Orbiting golden-cyan KO stars halo above defeated fighter
	if f.state == Fighter.State.KO:
		var ko_halo_c: Vector2 = mantle_pos + Vector2(0.0, -34.0 * s)
		for st_i in range(3):
			var ang_s: float = f.anim_time * 3.2 + float(st_i) * (TAU / 3.0)
			var sp_s: Vector2 = ko_halo_c + Vector2(cos(ang_s) * 36.0 * s, sin(ang_s) * 11.0 * s)
			var sc_c: Color = Color("#ffd166") if st_i % 2 == 0 else Color("#7dd3fc")
			if GameState.tex_spark_star != null:
				var sr_k: float = (13.0 if sin(ang_s) >= 0.0 else 9.5) * s
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(sp_s.x - sr_k, sp_s.y - sr_k, sr_k * 2.0, sr_k * 2.0), false, sc_c)
			else:
				canvas.draw_circle(sp_s, 4.5 * s, sc_c)

	# Player tag badge above head (P1 / P2 / CPU) - hidden in non-combat UI showcases
	if not f.preview_mode:
		var tag_y: float = (-(neck_h + 78.0) if f._has_painted_tentacles else (-(neck_h + 100.0) if f._has_painted_mantle else -126.0)) * s + bob_y
		var badge_col: Color = Color("#38bdf8") if f.player_idx == 0 else (Color("#f43f5e") if not f.is_ai else Color("#fb923c"))
		var tri_out := PackedVector2Array([
			Vector2(0.0, tag_y + 12.0),
			Vector2(-10.0, tag_y - 3.5),
			Vector2(10.0, tag_y - 3.5),
		])
		canvas.draw_colored_polygon(tri_out, Color(0.04, 0.08, 0.16, 0.82))
		var tri := PackedVector2Array([
			Vector2(0.0, tag_y + 10.0),
			Vector2(-8.0, tag_y - 2.0),
			Vector2(8.0, tag_y - 2.0),
		])
		canvas.draw_colored_polygon(tri, badge_col)


func draw_mantle(f_node: Fighter, canvas: CanvasItem, colors: Dictionary, style: String, s: float, alpha_mult: float = 1.0) -> void:
	var aa: bool = not f_node._use_web_fast_render
	var body_col: Color = colors["body"]
	var hi_col: Color = colors["highlight"]
	var sh_col: Color = colors["shadow"]
	var outline_col: Color = sh_col.darkened(0.50)
	var acc_col: Color = colors["accent"]
	body_col.a *= alpha_mult
	hi_col.a *= alpha_mult
	sh_col.a *= alpha_mult
	outline_col.a *= alpha_mult
	acc_col.a *= alpha_mult

	var f: float = float(f_node.facing)
	var dims: Vector2 = _get_mantle_dims(style, s)
	var rx: float = dims.x
	var ry: float = dims.y
	var dome_off := Vector2(-f * 4.0 * s, -9.0 * s)
	var vel_lag: float = clampf(-f_node.velocity.x * 0.035, -14.0, 14.0) * s
	var inner_line_col := Color(outline_col.r, outline_col.g, outline_col.b, 0.56 * alpha_mult)
	var atime: float = f_node.anim_time

	# --- A. BACK ACCESSORIES (layered behind the mantle inside unified silhouette) ---
	if style == "titan":
		for t_i in range(2):
			var wave: float = sin(atime * 7.8 + float(t_i) * 1.5) * 9.0 * s
			var p0 := Vector2(-f * 32.0 * s, -13.0 * s + float(t_i) * 5.0 * s)
			var p1 := p0 + Vector2(-f * 20.0 * s + vel_lag * 0.4, -7.0 * s + wave * 0.45)
			var p2 := p0 + Vector2(-f * 42.0 * s + vel_lag * 0.8, 3.0 * s + wave)
			var p3 := p0 + Vector2(-f * 62.0 * s + vel_lag, 11.0 * s - wave * 0.5)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 6.2 * s, 2.0 * s, Color("#f59e0b", alpha_mult), inner_line_col, 1.4 * s)
	elif style == "mimic":
		for t_i in range(2):
			var wave: float = sin(atime * 7.2 + float(t_i) * 1.7) * 10.0 * s
			var p0 := Vector2(-f * 20.0 * s, 14.0 * s + float(t_i) * 4.0 * s)
			var p1 := p0 + Vector2(-f * 22.0 * s + vel_lag * 0.4, -4.0 * s + wave * 0.4)
			var p2 := p0 + Vector2(-f * 46.0 * s + vel_lag * 0.8, 8.0 * s + wave)
			var p3 := p0 + Vector2(-f * 68.0 * s + vel_lag, 16.0 * s - wave * 0.4)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 7.0 * s, 2.2 * s, Color("#0f766e", alpha_mult).lerp(acc_col, float(t_i) * 0.35), inner_line_col, 1.4 * s)
	elif style == "dumbo":
		var flap: float = sin(atime * (13.0 if not f_node.grounded else 6.2)) * 12.0 * s
		for side in [-1.0, 1.0]:
			var ear_root := dome_off + Vector2(side * (rx * 0.72), -4.0 * s)
			var ear_tip := ear_root + Vector2(side * 38.0 * s, (-18.0 + flap) * s)
			var ear_top := ear_root + Vector2(side * 22.0 * s, (-26.0 + flap * 0.5) * s)
			var ear_bot := ear_root + Vector2(side * 24.0 * s, (12.0 + flap * 0.6) * s)
			canvas.draw_circle(ear_tip, 18.0 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.24 * alpha_mult))
			var fin_pts := PackedVector2Array([
				ear_root + Vector2(0.0, -9.0 * s),
				ear_top,
				ear_tip,
				ear_tip + Vector2(-side * 4.0 * s, 11.0 * s),
				ear_bot,
				ear_root + Vector2(0.0, 11.0 * s),
			])
			var fin_out := _expand_poly(fin_pts, ear_root.lerp(ear_tip, 0.5), 1.6 * s)
			canvas.draw_colored_polygon(fin_out, inner_line_col)
			canvas.draw_colored_polygon(fin_pts, body_col.lightened(0.10))
			var inner_rib: PackedVector2Array = GameState.sample_cubic_bezier(ear_root, ear_root.lerp(ear_top, 0.65), ear_tip + Vector2(-side * 10.0 * s, -4.0 * s), ear_tip - Vector2(side * 5.0 * s, 0.0), 8)
			canvas.draw_polyline(inner_rib, Color(acc_col.r, acc_col.g, acc_col.b, 0.78 * alpha_mult), 3.4 * s, aa)
			canvas.draw_circle(ear_tip - Vector2(side * 6.0 * s, 1.0 * s), 6.5 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.85 * alpha_mult))
			canvas.draw_circle(ear_tip - Vector2(side * 7.5 * s, 2.5 * s), 2.5 * s, Color(1.0, 1.0, 1.0, alpha_mult))
	elif style == "air":
		for w_i in range(2):
			var sw: float = sin(atime * 9.0 + float(w_i) * 1.8) * 11.0 * s
			var p0 := dome_off + Vector2(-f * rx * 0.65, (-14.0 + float(w_i) * 14.0) * s)
			var p1 := p0 + Vector2(-f * 26.0 * s + vel_lag * 0.5, -14.0 * s + sw * 0.5)
			var p2 := p0 + Vector2(-f * 52.0 * s + vel_lag * 0.8, 4.0 * s - sw)
			var p3 := p0 + Vector2(-f * 74.0 * s + vel_lag, -18.0 * s + sw * 0.6)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 5.2 * s, 1.2 * s, Color(0.82, 0.99, 1.0, 0.68 * alpha_mult), Color(acc_col.r, acc_col.g, acc_col.b, 0.45 * alpha_mult), 1.3 * s)
	elif style == "fire":
		var glow_p: float = 0.78 + 0.22 * sin(atime * 11.0)
		canvas.draw_circle(dome_off + Vector2(0.0, -ry * 0.65), 42.0 * s, Color(1.0, 0.36, 0.08, 0.22 * glow_p * alpha_mult))
		canvas.draw_circle(dome_off + Vector2(0.0, -ry * 0.85), 25.0 * s, Color(1.0, 0.72, 0.18, 0.20 * glow_p * alpha_mult))
		var plume_specs: Array = [
			{"ox": -24.0, "oy": -0.58, "h": 30.0, "w": 11.0, "ang": -0.55, "ph": 0.0},
			{"ox": 24.0, "oy": -0.58, "h": 28.0, "w": 10.5, "ang": 0.55, "ph": 2.1},
			{"ox": -13.0, "oy": -0.82, "h": 38.0, "w": 12.5, "ang": -0.24, "ph": 1.1},
			{"ox": 13.0, "oy": -0.82, "h": 36.0, "w": 12.0, "ang": 0.24, "ph": 3.4},
			{"ox": 0.0, "oy": -0.92, "h": 46.0, "w": 14.5, "ang": -f * 0.08, "ph": 0.6},
		]
		for spec in plume_specs:
			var ph: float = float(spec["ph"])
			var fl_sway: float = (sin(atime * 13.5 + ph) * 8.0 + vel_lag * 0.85) * s
			var p_base: Vector2 = dome_off + Vector2(float(spec["ox"]) * s, ry * float(spec["oy"]) + 6.0 * s)
			var ang: float = float(spec["ang"])
			var p_h: float = (float(spec["h"]) + sin(atime * 16.0 + ph * 1.4) * 5.5) * s
			var p_tip: Vector2 = p_base + Vector2(sin(ang) * p_h + fl_sway, -cos(ang) * p_h)
			GameState.draw_flame_plume(
				canvas,
				p_base,
				p_tip,
				float(spec["w"]) * s,
				fl_sway,
				Color(0.88, 0.16, 0.05, 0.94 * alpha_mult),
				Color(1.0, 0.56, 0.10, 0.96 * alpha_mult),
				Color(1.0, 0.95, 0.55, 0.95 * alpha_mult),
				true
			)

	# --- B. SCULPTED PAINTERLY 3-TONE MANTLE SILHOUETTE ---
	var out_pad: float = (2.6 if f_node._use_web_fast_render else 1.5) * s
	var out_a: float = (0.90 if f_node._use_web_fast_render else 0.62) * alpha_mult
	_draw_cached_mantle(canvas, dome_off, rx + out_pad, ry + out_pad, style, f, Color(outline_col.r, outline_col.g, outline_col.b, out_a))
	_draw_cached_mantle(canvas, dome_off, rx, ry, style, f, body_col)

	_draw_cached_mantle(canvas, dome_off + Vector2(-f * 3.0 * s, 5.0 * s), rx * 0.93, ry * 0.88, style, f, Color(sh_col.r, sh_col.g, sh_col.b, 0.42 * alpha_mult))
	var bounce_col: Color = hi_col.lerp(acc_col, 0.24)
	_draw_ellipse(canvas, dome_off + Vector2(f * 5.0 * s, ry * 0.46), rx * 0.54, ry * 0.22, Color(bounce_col.r, bounce_col.g, bounce_col.b, 0.18 * alpha_mult))
	_draw_cached_mantle(canvas, dome_off + Vector2(f * 2.5 * s, -4.0 * s), rx * 0.84, ry * 0.78, style, f, body_col)

	canvas.draw_arc(dome_off + Vector2(-f * 2.0 * s, -3.5 * s), minf(rx, ry) * 0.88, PI * 1.16, PI * 1.82, 18, Color(0.84, 0.99, 1.0, 0.46 * alpha_mult), 2.4 * s, aa)
	_draw_ellipse(canvas, dome_off + Vector2(-f * 9.0 * s, -ry * 0.44), rx * 0.36, ry * 0.21, Color(hi_col.r, hi_col.g, hi_col.b, 0.56 * alpha_mult))
	_draw_ellipse(canvas, dome_off + Vector2(-f * 13.5 * s, -ry * 0.55), rx * 0.12, ry * 0.08, Color(1.0, 1.0, 1.0, 0.82 * alpha_mult))

	# --- C. INTEGRATED SKIN PATTERNS & ORGANIC HEADGEAR ---
	if style == "blue_ringed":
		var ring_pts: Array[Vector2] = [
			Vector2(-15.0, -20.0), Vector2(12.0, -22.0), Vector2(-20.0, 2.0), Vector2(21.0, -4.0)
		]
		var pulse: float = 0.72 + 0.28 * sin(atime * 10.0)
		for rp in ring_pts:
			var p: Vector2 = dome_off + rp * s
			canvas.draw_circle(p, 9.2 * s, Color(acc_col.r, acc_col.g, acc_col.b, pulse * 0.25))
			canvas.draw_circle(p, 6.4 * s, Color(0.03, 0.10, 0.22, 0.78))
			canvas.draw_arc(p, 5.0 * s, 0.0, TAU, 16, Color(acc_col.r, acc_col.g, acc_col.b, pulse), 2.3 * s, aa)
		var z_a: float = atime * 6.5
		var arc_pts := PackedVector2Array([
			dome_off + Vector2(-18.0 * s, -ry * 0.82),
			dome_off + Vector2(-4.0 * s + sin(z_a * 3.0) * 6.0 * s, -ry * 1.08),
			dome_off + Vector2(10.0 * s + cos(z_a * 2.5) * 6.0 * s, -ry * 0.98),
			dome_off + Vector2(22.0 * s, -ry * 0.72),
		])
		canvas.draw_polyline(arc_pts, Color(acc_col.r, acc_col.g, acc_col.b, 0.85 * alpha_mult), 3.2 * s, aa)
		canvas.draw_polyline(arc_pts, Color(1.0, 1.0, 1.0, 0.92 * alpha_mult), 1.5 * s, aa)
	elif style == "mimic":
		for k in range(-2, 3):
			var sy: float = dome_off.y + float(k) * 12.0 * s
			var ratio: float = clampf((sy - dome_off.y) / ry, -0.92, 0.92)
			var half_w: float = rx * sqrt(maxf(0.08, 1.0 - ratio * ratio)) * 0.86
			var band: PackedVector2Array = GameState.sample_cubic_bezier(
				Vector2(dome_off.x - half_w, sy + 2.0 * s),
				Vector2(dome_off.x - half_w * 0.35, sy - 4.0 * s),
				Vector2(dome_off.x + half_w * 0.35, sy - 6.0 * s),
				Vector2(dome_off.x + half_w, sy - 2.0 * s),
				8
			)
			canvas.draw_polyline(band, Color(sh_col.r, sh_col.g, sh_col.b, 0.82 * alpha_mult), 4.2 * s, aa)
		var collar := PackedVector2Array([
			Vector2(-26.0 * s, 15.0 * s),
			Vector2(0.0, 21.0 * s),
			Vector2(26.0 * s, 15.0 * s),
			Vector2(22.0 * s, 26.0 * s),
			Vector2(0.0, 29.0 * s),
			Vector2(-22.0 * s, 26.0 * s),
		])
		canvas.draw_colored_polygon(_expand_poly(collar, Vector2(0.0, 22.0 * s), 1.5 * s), inner_line_col)
		canvas.draw_colored_polygon(collar, Color(0.06, 0.46, 0.43, alpha_mult))
		canvas.draw_polyline(PackedVector2Array([Vector2(-22.0 * s, 17.5 * s), Vector2(0.0, 22.5 * s), Vector2(22.0 * s, 17.5 * s)]), acc_col, 2.2 * s, aa)
	elif style == "titan":
		var hb_y: float = dome_off.y - 4.0 * s
		var hb_top: PackedVector2Array = GameState.sample_cubic_bezier(
			Vector2(dome_off.x - rx * 0.94, hb_y - 3.0 * s),
			Vector2(dome_off.x - rx * 0.32, hb_y - 7.5 * s),
			Vector2(dome_off.x + rx * 0.32, hb_y - 6.0 * s),
			Vector2(dome_off.x + rx * 0.94, hb_y - 1.0 * s),
			10
		)
		var hb_bot: PackedVector2Array = GameState.sample_cubic_bezier(
			Vector2(dome_off.x + rx * 0.94, hb_y + 8.5 * s),
			Vector2(dome_off.x + rx * 0.32, hb_y + 4.0 * s),
			Vector2(dome_off.x - rx * 0.32, hb_y + 2.5 * s),
			Vector2(dome_off.x - rx * 0.94, hb_y + 6.5 * s),
			10
		)
		var hb_poly := PackedVector2Array()
		hb_poly.append_array(hb_top)
		hb_poly.append_array(hb_bot)
		canvas.draw_colored_polygon(_expand_poly(hb_poly, Vector2(dome_off.x, hb_y), 1.5 * s), inner_line_col)
		canvas.draw_colored_polygon(hb_poly, Color("#f59e0b", alpha_mult))
		canvas.draw_polyline(hb_top, Color("#fef08a", 0.90 * alpha_mult), 2.2 * s, aa)
		canvas.draw_line(dome_off + Vector2(-f * 14.0 * s, 12.0 * s), dome_off + Vector2(-f * 4.0 * s, 21.0 * s), inner_line_col, 2.0 * s, aa)
	elif style == "dumbo":
		_draw_ellipse(canvas, Vector2(-f * 2.0 * s, 14.0 * s), 7.5 * s, 4.2 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.40 * alpha_mult))
		_draw_ellipse(canvas, Vector2(f * 30.0 * s, 14.0 * s), 6.5 * s, 3.8 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.40 * alpha_mult))
		for b_i in range(3):
			var ba: float = atime * 3.0 + float(b_i) * (TAU / 3.0)
			var bp: Vector2 = dome_off + Vector2(cos(ba) * 35.0 * s, -ry * 0.68 + sin(ba * 2.0) * 6.0 * s)
			canvas.draw_circle(bp, 4.8 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.45 * alpha_mult))
			canvas.draw_arc(bp, 4.8 * s, 0.0, TAU, 12, Color(0.92, 0.99, 1.0, 0.8 * alpha_mult), 1.4 * s, aa)
			canvas.draw_circle(bp + Vector2(-1.4 * s, -1.4 * s), 1.6 * s, Color(1.0, 1.0, 1.0, alpha_mult))
	elif style == "air":
		var crown_p: Vector2 = dome_off + Vector2(-f * 2.0 * s, -ry * 0.92)
		canvas.draw_arc(crown_p, 13.0 * s, atime * 3.0, atime * 3.0 + PI * 1.65, 16, Color(0.92, 0.99, 1.0, 0.85 * alpha_mult), 3.0 * s, aa)
		canvas.draw_arc(crown_p + Vector2(f * 8.0 * s, 4.0 * s), 7.5 * s, -atime * 4.0, -atime * 4.0 + PI * 1.5, 12, Color(acc_col.r, acc_col.g, acc_col.b, 0.9 * alpha_mult), 2.2 * s, aa)
		var front_w := sin(atime * 7.5) * 6.0 * s
		_draw_bezier_ribbon(
			canvas,
			dome_off + Vector2(f * rx * 0.65, -ry * 0.35),
			dome_off + Vector2(f * 8.0 * s, -ry * 0.72 + front_w * 0.5),
			dome_off + Vector2(-f * 26.0 * s, -ry * 0.52 - front_w),
			dome_off + Vector2(-f * 58.0 * s + vel_lag, -ry * 0.75 + front_w),
			4.6 * s, 1.2 * s, Color(0.94, 1.0, 1.0, 0.88 * alpha_mult), Color(acc_col.r, acc_col.g, acc_col.b, 0.55 * alpha_mult), 1.3 * s
		)
	elif style == "earth":
		var cap_top: PackedVector2Array = GameState.sample_cubic_bezier(
			dome_off + Vector2(-rx * 0.84, -7.0 * s),
			dome_off + Vector2(-rx * 0.44, -ry * 0.90),
			dome_off + Vector2(rx * 0.44, -ry * 0.90),
			dome_off + Vector2(rx * 0.84, -7.0 * s),
			12
		)
		var cap_bot: PackedVector2Array = GameState.sample_cubic_bezier(
			dome_off + Vector2(rx * 0.78, -5.0 * s),
			dome_off + Vector2(rx * 0.30, -10.5 * s),
			dome_off + Vector2(-rx * 0.30, -10.5 * s),
			dome_off + Vector2(-rx * 0.78, -5.0 * s),
			10
		)
		var cap_poly := PackedVector2Array()
		cap_poly.append_array(cap_top)
		cap_poly.append_array(cap_bot)
		canvas.draw_colored_polygon(cap_poly, body_col.darkened(0.20))
		canvas.draw_polyline(cap_top, Color(hi_col.r, hi_col.g, hi_col.b, 0.34 * alpha_mult), 2.2 * s, aa)
		canvas.draw_polyline(cap_bot, Color(outline_col.r, outline_col.g, outline_col.b, 0.48 * alpha_mult), 1.6 * s, aa)

		var vein_glow := Color(acc_col.r, acc_col.g, acc_col.b, 0.34 * alpha_mult)
		var vein_core := Color(acc_col.lightened(0.32).r, acc_col.lightened(0.32).g, acc_col.lightened(0.32).b, 0.88 * alpha_mult)
		var vein_main: PackedVector2Array = GameState.sample_cubic_bezier(
			dome_off + Vector2(-rx * 0.44, -18.0 * s),
			dome_off + Vector2(-12.0 * s, -12.0 * s),
			dome_off + Vector2(8.0 * s, -11.0 * s),
			dome_off + Vector2(rx * 0.42, -16.5 * s),
			10
		)
		var vein_branch := PackedVector2Array([
			dome_off + Vector2(-2.0 * s, -12.0 * s),
			dome_off + Vector2(f * 3.0 * s, -ry * 0.62),
		])
		canvas.draw_polyline(vein_main, vein_glow, 4.6 * s, aa)
		canvas.draw_polyline(vein_main, vein_core, 1.9 * s, aa)
		canvas.draw_polyline(vein_branch, vein_glow, 4.0 * s, aa)
		canvas.draw_polyline(vein_branch, vein_core, 1.7 * s, aa)

		var cy: float = dome_off.y - ry * 0.76
		var c_specs: Array = [
			{"b": Vector2(dome_off.x - 16.0 * s, cy + 5.0 * s), "t": Vector2(dome_off.x - 24.0 * s, cy - 17.0 * s), "w": 6.2 * s},
			{"b": Vector2(dome_off.x + 16.0 * s, cy + 5.0 * s), "t": Vector2(dome_off.x + 24.0 * s, cy - 17.0 * s), "w": 6.2 * s},
			{"b": Vector2(dome_off.x, cy + 4.0 * s), "t": Vector2(dome_off.x + f * 3.0 * s, cy - 26.0 * s), "w": 8.2 * s},
		]
		for cs in c_specs:
			var cb: Vector2 = cs["b"]
			var ct: Vector2 = cs["t"]
			var cw: float = float(cs["w"])
			canvas.draw_circle(cb, cw * 1.15, Color(acc_col.r, acc_col.g, acc_col.b, 0.22 * alpha_mult))
			_draw_ellipse(canvas, cb + Vector2(0.0, 2.0 * s), cw * 0.95, cw * 0.45, body_col.darkened(0.36))
			GameState.draw_beveled_crystal(canvas, cb, ct, cw, acc_col.lightened(0.28), acc_col.darkened(0.26), Color(outline_col.r, outline_col.g, outline_col.b, 0.62 * alpha_mult), 1.5, aa)
	elif style == "fire":
		var lava_col := Color(1.0, 0.78, 0.22, (0.78 + 0.22 * sin(atime * 12.0)) * alpha_mult)
		canvas.draw_polyline(PackedVector2Array([
			dome_off + Vector2(-rx * 0.56, -ry * 0.42),
			dome_off + Vector2(-rx * 0.20, -ry * 0.22),
			dome_off + Vector2(-rx * 0.04, -ry * 0.54),
			dome_off + Vector2(rx * 0.26, -ry * 0.26),
			dome_off + Vector2(rx * 0.54, -ry * 0.46),
		]), lava_col, 2.4 * s, aa)
		GameState.draw_flame_plume(
			canvas,
			dome_off + Vector2(0.0, -ry * 0.80),
			dome_off + Vector2(vel_lag * 0.65, -ry * 1.18 + sin(atime * 15.0) * 3.0 * s),
			15.0 * s,
			vel_lag * 0.6,
			Color(1.0, 0.48, 0.08, 0.90 * alpha_mult),
			Color(1.0, 0.82, 0.25, 0.94 * alpha_mult),
			Color(1.0, 0.98, 0.78, 0.96 * alpha_mult),
			true
		)
		for e_i in range(4):
			var ep_t: float = fmod(atime * 1.8 + float(e_i) * 0.25, 1.0)
			var ex: float = dome_off.x + sin(atime * 6.0 + float(e_i) * 1.9) * 24.0 * s + vel_lag * ep_t
			var ey: float = dome_off.y - ry * 0.75 - ep_t * 36.0 * s
			canvas.draw_circle(Vector2(ex, ey), (3.4 - ep_t * 2.2) * s, Color(1.0, 0.88 - ep_t * 0.4, 0.2, (1.0 - ep_t) * alpha_mult))
	elif style == "water":
		var caust_a: float = (0.35 + 0.18 * sin(atime * 5.0)) * alpha_mult
		canvas.draw_arc(dome_off + Vector2(-f * 6.0 * s, -6.0 * s), rx * 0.56, 0.2, 2.5, 12, Color(0.82, 0.99, 1.0, caust_a), 2.2 * s, aa)
		var w_base: Vector2 = dome_off + Vector2(0.0, -ry * 0.78)
		var wave_sway: float = sin(atime * 5.5) * 3.5 * s
		var outer_wave := PackedVector2Array([
			w_base + Vector2(-24.0 * f * s, 8.0 * s),
			w_base + Vector2(-20.0 * f * s, -12.0 * s),
			w_base + Vector2(-4.0 * f * s, -22.0 * s + wave_sway),
			w_base + Vector2(18.0 * f * s, -24.0 * s + wave_sway),
			w_base + Vector2(28.0 * f * s, -12.0 * s + wave_sway),
			w_base + Vector2(22.0 * f * s, -4.0 * s),
			w_base + Vector2(14.0 * f * s, -11.0 * s),
			w_base + Vector2(-2.0 * f * s, -8.0 * s),
			w_base + Vector2(-10.0 * f * s, 8.0 * s),
		])
		canvas.draw_colored_polygon(_expand_poly(outer_wave, w_base + Vector2(0.0, -10.0 * s), 1.4 * s), inner_line_col)
		canvas.draw_colored_polygon(outer_wave, Color(0.14, 0.64, 0.96, 0.94 * alpha_mult))
		canvas.draw_polyline(PackedVector2Array([
			w_base + Vector2(-16.0 * f * s, -8.0 * s),
			w_base + Vector2(0.0, -19.0 * s + wave_sway),
			w_base + Vector2(19.0 * f * s, -21.0 * s + wave_sway),
			w_base + Vector2(27.0 * f * s, -11.0 * s + wave_sway),
		]), Color(0.92, 0.99, 1.0, 0.95 * alpha_mult), 3.4 * s, aa)
		canvas.draw_circle(w_base + Vector2(26.0 * f * s, -12.0 * s + wave_sway), 4.0 * s, Color(1.0, 1.0, 1.0, 0.92 * alpha_mult))
		for d_i in range(3):
			var da: float = atime * 3.6 + float(d_i) * (TAU / 3.0)
			var dp: Vector2 = dome_off + Vector2(cos(da) * 36.0 * s, sin(da) * 14.0 * s - 22.0 * s)
			canvas.draw_circle(dp, 3.8 * s, Color(0.80, 0.99, 1.0, 0.78 * alpha_mult))
			canvas.draw_circle(dp + Vector2(-1.0 * s, -1.0 * s), 1.4 * s, Color(1.0, 1.0, 1.0, alpha_mult))
	elif style == "kraken":
		var p2_glow: float = 0.78 + 0.22 * sin(atime * (12.0 if f_node.boss_phase >= 2 else 5.5))
		var fin_col: Color = Color(0.72, 0.18, 0.56, 0.85 * alpha_mult) if f_node.boss_phase >= 2 else Color(0.32, 0.14, 0.62, 0.85 * alpha_mult)
		for side in [-1.0, 1.0]:
			var fin_root := dome_off + Vector2(side * rx * 0.84, -8.0 * s)
			var fin_pts := PackedVector2Array([
				fin_root + Vector2(0.0, -14.0 * s),
				fin_root + Vector2(side * 24.0 * s, -28.0 * s),
				fin_root + Vector2(side * 34.0 * s, -6.0 * s),
				fin_root + Vector2(side * 20.0 * s, 14.0 * s),
				fin_root + Vector2(0.0, 10.0 * s),
			])
			canvas.draw_colored_polygon(_expand_poly(fin_pts, fin_root, 1.5 * s), inner_line_col)
			canvas.draw_colored_polygon(fin_pts, fin_col)
			canvas.draw_polyline(PackedVector2Array([fin_root, fin_root + Vector2(side * 26.0 * s, -12.0 * s)]), Color(acc_col.r, acc_col.g, acc_col.b, 0.75 * p2_glow * alpha_mult), 2.4 * s, aa)
		var rune_col := Color(1.0, 0.42, 0.48, 0.90 * p2_glow * alpha_mult) if f_node.boss_phase >= 2 else Color(0.82, 0.45, 1.0, 0.84 * p2_glow * alpha_mult)
		for side in [-1.0, 1.0]:
			canvas.draw_polyline(PackedVector2Array([
				dome_off + Vector2(side * rx * 0.62, -16.0 * s),
				dome_off + Vector2(side * rx * 0.34, -6.0 * s),
				dome_off + Vector2(side * rx * 0.54, 8.0 * s),
			]), rune_col, 2.5 * s, aa)

	# Ancient Fossil Bone & Gold Crown for Abyssos Boss!
	if f_node.is_boss:
		var cr_y: float = dome_off.y - ry * 0.84
		var bone_col := Color("#e7d8c5")
		var gem_col: Color = Color("#fb7185") if f_node.boss_phase >= 2 else Color("#a855f7")
		var bone_poly := PackedVector2Array([
			Vector2(dome_off.x - 28.0 * s, cr_y + 8.0 * s),
			Vector2(dome_off.x - 34.0 * s, cr_y - 22.0 * s),
			Vector2(dome_off.x - 16.0 * s, cr_y - 4.0 * s),
			Vector2(dome_off.x, cr_y - 34.0 * s),
			Vector2(dome_off.x + 16.0 * s, cr_y - 4.0 * s),
			Vector2(dome_off.x + 34.0 * s, cr_y - 22.0 * s),
			Vector2(dome_off.x + 28.0 * s, cr_y + 8.0 * s),
		])
		canvas.draw_colored_polygon(bone_poly, bone_col)
		canvas.draw_polyline(bone_poly, inner_line_col, 2.0 * s, aa)
		var trim_poly := PackedVector2Array([
			Vector2(dome_off.x - 24.0 * s, cr_y + 8.0 * s),
			Vector2(dome_off.x - 12.0 * s, cr_y - 6.0 * s),
			Vector2(dome_off.x, cr_y - 16.0 * s),
			Vector2(dome_off.x + 12.0 * s, cr_y - 6.0 * s),
			Vector2(dome_off.x + 24.0 * s, cr_y + 8.0 * s),
		])
		canvas.draw_colored_polygon(trim_poly, Color("#fbbf24"))
		canvas.draw_polyline(trim_poly, inner_line_col, 1.5 * s, aa)
		for gx in [-18.0, 0.0, 18.0]:
			var gy: float = cr_y - (4.0 if absf(gx) < 1.0 else -1.0) * s
			canvas.draw_circle(Vector2(dome_off.x + gx * s, gy), (5.0 if absf(gx) < 1.0 else 3.4) * s, gem_col)

	# --- D. SCULPTED ANIME CEPHALOPOD EYES ---
	draw_expressive_eyes(f_node, canvas, colors, style, s, f, alpha_mult)


func draw_expressive_eyes(f_node: Fighter, canvas: CanvasItem, colors: Dictionary, style: String, s: float, f: float, alpha_mult: float) -> void:
	var aa: bool = not f_node._use_web_fast_render
	var sh_col: Color = colors["shadow"]
	var outline_col: Color = sh_col.darkened(0.54)
	outline_col.a *= alpha_mult
	var acc_col: Color = colors["accent"]
	var sclera_col: Color = colors["eye_sclera"]
	sclera_col.a *= alpha_mult
	var pupil_col: Color = colors["eye_pupil"]
	pupil_col.a *= alpha_mult
	var iris_outer: Color = acc_col.darkened(0.24)
	var iris_inner: Color = acc_col.lightened(0.24)
	iris_outer.a *= alpha_mult
	iris_inner.a *= alpha_mult

	var is_fierce: bool = style in ["titan", "earth", "fire", "kraken"]
	var is_sleek: bool = style in ["blue_ringed", "mimic"]
	var is_cute: bool = (style == "dumbo")
	var combat_glare: bool = (f_node.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE, Fighter.State.GRAPPLE_HOLD]) or f_node.rage_active or (style == "kraken" and f_node.boss_phase >= 2)

	var base_w: float = (11.2 if is_cute else (10.4 if is_sleek else 10.8)) * s
	var base_h: float = (9.8 if is_cute else (6.6 if is_sleek else (7.6 if is_fierce else 8.4))) * s
	if combat_glare and not is_cute:
		base_h *= 0.86

	var eye_specs: Array = [
		{"pos": Vector2(f * 3.5 * s, 2.5 * s), "w": base_w * 0.90, "h": base_h * 0.96, "side": -1.0},
		{"pos": Vector2(f * 23.5 * s, 2.0 * s), "w": base_w * 1.04, "h": base_h, "side": 1.0},
	]

	for es in eye_specs:
		var e_pos: Vector2 = es["pos"]
		var ew: float = float(es["w"])
		var eh: float = float(es["h"])
		var side: float = float(es["side"])

		if f_node.state == Fighter.State.KO:
			var dx: float = ew * 0.62
			var dy: float = eh * 0.65
			canvas.draw_line(e_pos + Vector2(-dx, -dy), e_pos + Vector2(dx, dy), outline_col, 3.2 * s, aa)
			canvas.draw_line(e_pos + Vector2(dx, -dy), e_pos + Vector2(-dx, dy), outline_col, 3.2 * s, aa)
			continue

		if f_node.state == Fighter.State.HITSTUN or f_node.state == Fighter.State.KNOCKDOWN:
			var sgn: float = -side * f
			var w_pts := PackedVector2Array([
				e_pos + Vector2(-sgn * ew * 0.55, -eh * 0.55),
				e_pos + Vector2(sgn * ew * 0.45, 0.0),
				e_pos + Vector2(-sgn * ew * 0.55, eh * 0.55),
			])
			canvas.draw_polyline(w_pts, outline_col, 3.0 * s, aa)
			continue

		if f_node.state == Fighter.State.TAUNT or f_node.state == Fighter.State.VICTORY:
			var arc_h: PackedVector2Array = GameState.sample_cubic_bezier(
				e_pos + Vector2(-ew * 0.72, eh * 0.25),
				e_pos + Vector2(-ew * 0.24, -eh * 0.75),
				e_pos + Vector2(ew * 0.24, -eh * 0.75),
				e_pos + Vector2(ew * 0.72, eh * 0.25),
				8
			)
			canvas.draw_polyline(arc_h, outline_col, 3.2 * s, aa)
			continue

		if f_node.blink_duration > 0.0:
			var blink_pts: PackedVector2Array = GameState.sample_cubic_bezier(
				e_pos + Vector2(-ew * 0.78, 0.5 * s),
				e_pos + Vector2(-ew * 0.25, eh * 0.38),
				e_pos + Vector2(ew * 0.25, eh * 0.38),
				e_pos + Vector2(ew * 0.78, 0.5 * s),
				8
			)
			canvas.draw_polyline(blink_pts, outline_col, 2.8 * s, aa)
			continue

		var tilt_in: float = (0.34 if (is_fierce or is_sleek or combat_glare) else 0.14) * eh
		var left_y: float = -tilt_in * f * (-side)
		var right_y: float = tilt_in * f * (-side)
		var top_curve: PackedVector2Array = GameState.sample_cubic_bezier(
			e_pos + Vector2(-ew, left_y),
			e_pos + Vector2(-ew * 0.40, -eh * (1.16 if not is_fierce else 0.96)),
			e_pos + Vector2(ew * 0.40, -eh * (1.16 if not is_fierce else 0.96)),
			e_pos + Vector2(ew, right_y),
			9
		)
		var bot_curve: PackedVector2Array = GameState.sample_cubic_bezier(
			e_pos + Vector2(ew, right_y),
			e_pos + Vector2(ew * 0.38, eh * 1.06),
			e_pos + Vector2(-ew * 0.38, eh * 1.06),
			e_pos + Vector2(-ew, left_y),
			9
		)
		var eye_poly := PackedVector2Array()
		eye_poly.append_array(top_curve)
		eye_poly.append_array(bot_curve)

		canvas.draw_colored_polygon(_expand_poly(eye_poly, e_pos, 1.3 * s), Color(outline_col.r, outline_col.g, outline_col.b, 0.72 * alpha_mult))
		canvas.draw_colored_polygon(eye_poly, sclera_col)
		var upper_sh := PackedVector2Array()
		upper_sh.append_array(top_curve)
		upper_sh.append(e_pos + Vector2(ew * 0.85, right_y + eh * 0.32))
		upper_sh.append(e_pos + Vector2(0.0, -eh * 0.32))
		upper_sh.append(e_pos + Vector2(-ew * 0.85, left_y + eh * 0.32))
		canvas.draw_colored_polygon(upper_sh, Color(sh_col.r * 0.75, sh_col.g * 0.75, sh_col.b * 0.95, 0.24 * alpha_mult))

		var look: Vector2 = Vector2(clampf(f_node.eye_look_target.x, -1.0, 1.0) * ew * 0.26, clampf(f_node.eye_look_target.y, -0.7, 0.7) * eh * 0.20)
		var iris_pos: Vector2 = e_pos + look
		var iris_rx: float = minf(ew, eh) * 0.68
		var iris_ry: float = minf(ew, eh) * 0.74
		_draw_ellipse(canvas, iris_pos, iris_rx, iris_ry, iris_outer)
		_draw_ellipse(canvas, iris_pos + Vector2(0.0, iris_ry * 0.18), iris_rx * 0.74, iris_ry * 0.62, iris_inner)

		if is_cute:
			_draw_ellipse(canvas, iris_pos, iris_rx * 0.44, iris_ry * 0.56, pupil_col)
		else:
			_draw_ellipse(canvas, iris_pos, iris_rx * 0.62, iris_ry * 0.28, pupil_col)

		canvas.draw_circle(iris_pos + Vector2(-iris_rx * 0.42, -iris_ry * 0.42), maxf(1.8 * s, iris_rx * 0.34), Color(1.0, 1.0, 1.0, 0.95 * alpha_mult))
		canvas.draw_circle(iris_pos + Vector2(iris_rx * 0.36, iris_ry * 0.34), maxf(1.0 * s, iris_rx * 0.17), Color(1.0, 1.0, 1.0, 0.85 * alpha_mult))

		canvas.draw_polyline(top_curve, outline_col, (2.4 if is_cute else 2.8) * s, aa)
		if not is_cute:
			var brow_lift: float = -eh * (0.55 if combat_glare else 0.78)
			var brow_slope: float = (3.6 if combat_glare else (2.4 if is_fierce else 1.4)) * s
			var inner_b: Vector2 = e_pos + Vector2(-side * f * ew * 0.88, brow_lift + brow_slope)
			var outer_b: Vector2 = e_pos + Vector2(side * f * ew * 0.86, brow_lift - brow_slope * 0.6)
			var mid_b: Vector2 = inner_b.lerp(outer_b, 0.5) + Vector2(0.0, -2.2 * s)
			var brow_pts := GameState.sample_cubic_bezier(inner_b, inner_b.lerp(mid_b, 0.6), mid_b.lerp(outer_b, 0.6), outer_b, 7)
			canvas.draw_polyline(brow_pts, outline_col, (3.1 if is_fierce else 2.4) * s, aa)

	if style == "kraken" and f_node.state != Fighter.State.KO:
		var third_pos := Vector2(f * 10.0 * s, -22.0 * s)
		var ew3: float = 8.2 * s * (1.22 if f_node.boss_phase >= 2 else 1.0)
		var eh3: float = 12.0 * s * (1.22 if f_node.boss_phase >= 2 else 1.0)
		var diamond := PackedVector2Array([
			third_pos + Vector2(0.0, -eh3),
			third_pos + Vector2(ew3, 0.0),
			third_pos + Vector2(0.0, eh3),
			third_pos + Vector2(-ew3, 0.0),
		])
		var glow3 := Color(1.0, 0.32, 0.42, 0.42 * alpha_mult) if f_node.boss_phase >= 2 else Color(1.0, 0.78, 0.22, 0.32 * alpha_mult)
		canvas.draw_circle(third_pos, eh3 * 1.15, glow3)
		canvas.draw_colored_polygon(_expand_poly(diamond, third_pos, 1.8 * s), outline_col)
		canvas.draw_colored_polygon(diamond, Color("#fef08a", alpha_mult))
		_draw_ellipse(canvas, third_pos, ew3 * 0.34, eh3 * 0.56, Color("#dc2626", alpha_mult))
		canvas.draw_circle(third_pos + Vector2(-1.6 * s, -3.0 * s), 2.2 * s, Color(1.0, 1.0, 1.0, alpha_mult))


static func _get_mantle_dims(style: String, s: float) -> Vector2:
	match style:
		"titan": return Vector2(46.0 * s, 35.0 * s)
		"mimic": return Vector2(29.0 * s, 46.0 * s)
		"dumbo": return Vector2(39.0 * s, 36.0 * s)
		"blue_ringed": return Vector2(36.0 * s, 34.0 * s)
		"air": return Vector2(34.0 * s, 41.0 * s)
		"earth": return Vector2(42.0 * s, 37.0 * s)
		"fire": return Vector2(36.0 * s, 39.0 * s)
		"water": return Vector2(36.0 * s, 40.0 * s)
		"kraken": return Vector2(43.0 * s, 51.0 * s)
	return Vector2(36.0 * s, 38.0 * s)


static func _get_mantle_unit_poly(style: String, f: float) -> PackedVector2Array:
	var dir_key: int = 1 if f >= 0.0 else -1
	var key: String = "%s|%d" % [style, dir_key]
	if _mantle_unit_cache.has(key):
		return _mantle_unit_cache[key]
	var pts := PackedVector2Array()
	var segs: int = 36
	pts.resize(segs)
	for i in range(segs):
		var a: float = float(i) * (TAU / float(segs))
		var ca: float = cos(a)
		var sa: float = sin(a)
		var x_m: float = 1.0
		var y_m: float = 1.0
		var dx: float = 0.0
		match style:
			"titan":
				x_m = 1.04 + 0.08 * maxf(0.0, sa)
				y_m = 0.96 if sa < 0.0 else 1.02
			"mimic":
				x_m = 0.86 if sa < 0.0 else 1.04
				y_m = 1.08 if sa < 0.0 else 0.96
			"blue_ringed":
				dx = -float(dir_key) * sa * 0.08
				x_m = 0.95 + 0.07 * absf(ca)
			"dumbo":
				x_m = 1.05 + 0.06 * sa
				y_m = 0.98
			"air":
				dx = -float(dir_key) * (-sa) * 0.14
				x_m = 0.88 if sa < -0.3 else 1.0
			"earth":
				x_m = 1.08 - 0.10 * maxf(0.0, -sa)
				y_m = 0.92 if sa < -0.4 else 1.02
			"fire":
				x_m = 0.88 if sa < -0.2 else 1.04
				dx = -float(dir_key) * (-sa) * 0.06
			"water":
				x_m = 0.90 if sa < -0.2 else 1.05
				y_m = 1.04 if sa < 0.0 else 0.96
			"kraken":
				x_m = (0.84 + 0.16 * maxf(0.0, -sa)) if sa < 0.0 else 1.06
				y_m = 1.12 if sa < 0.0 else 0.96
				dx = -float(dir_key) * (-sa) * 0.05
		pts[i] = Vector2(ca * x_m + dx, sa * y_m)
	_mantle_unit_cache[key] = pts
	return pts


func _draw_cached_mantle(canvas: CanvasItem, center: Vector2, rx: float, ry: float, style: String, f: float, col: Color) -> void:
	var u: PackedVector2Array = _get_mantle_unit_poly(style, f)
	var n: int = u.size()
	if _work_mantle_poly.size() != n:
		_work_mantle_poly.resize(n)
	for i in range(n):
		_work_mantle_poly[i] = Vector2(center.x + u[i].x * rx, center.y + u[i].y * ry)
	canvas.draw_colored_polygon(_work_mantle_poly, col)


static func _draw_bezier_ribbon(canvas: CanvasItem, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, r0: float, r1: float, col: Color, outline_col: Color, outline_w: float) -> void:
	var n: int = 10
	var pts: PackedVector2Array = GameState.sample_cubic_bezier(p0, p1, p2, p3, n)
	var poly := PackedVector2Array()
	var out_poly := PackedVector2Array()
	poly.resize(n * 2)
	out_poly.resize(n * 2)
	for j in range(n):
		var tang: Vector2 = (pts[1] - pts[0]) if j == 0 else ((pts[n - 1] - pts[n - 2]) if j == n - 1 else (pts[j + 1] - pts[j - 1]))
		if tang.length_squared() < 0.001:
			tang = Vector2.RIGHT
		else:
			tang = tang.normalized()
		var nm := Vector2(-tang.y, tang.x)
		var r: float = lerpf(r0, r1, float(j) / float(n - 1))
		poly[j] = pts[j] + nm * r
		poly[n * 2 - 1 - j] = pts[j] - nm * r
		out_poly[j] = pts[j] + nm * (r + outline_w)
		out_poly[n * 2 - 1 - j] = pts[j] - nm * (r + outline_w)
	canvas.draw_colored_polygon(out_poly, outline_col)
	canvas.draw_colored_polygon(poly, col)


static func _expand_poly(pts: PackedVector2Array, center: Vector2, pad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		var d: Vector2 = pts[i] - center
		var l: float = d.length()
		out[i] = pts[i] + ((d / l) * pad if l > 0.001 else Vector2.ZERO)
	return out


func _draw_ellipse(canvas: CanvasItem, center: Vector2, rx: float, ry: float, col: Color) -> void:
	if _unit_ellipse_poly.is_empty():
		var segs: int = 20
		_unit_ellipse_poly.resize(segs)
		for i in range(segs):
			var a: float = float(i) * (TAU / float(segs))
			_unit_ellipse_poly[i] = Vector2(cos(a), sin(a))
	var n: int = _unit_ellipse_poly.size()
	if _work_ellipse_poly.size() != n:
		_work_ellipse_poly.resize(n)
	for i in range(n):
		_work_ellipse_poly[i] = Vector2(center.x + _unit_ellipse_poly[i].x * rx, center.y + _unit_ellipse_poly[i].y * ry)
	canvas.draw_colored_polygon(_work_ellipse_poly, col)
