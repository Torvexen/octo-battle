class_name Fighter
extends Node2D
## Core fighting-game octopus fighter with 8-arm state allocation, balanced moveset,
## combo scaling, Anchor Armor, Suction Grapple, Venom/Ink debuffs, and expressive procedural rendering.

signal attack_hit_attempt(attacker: Fighter, move_data: Dictionary, hitbox_world: Rect2)
signal spawn_projectile(proj: Projectile)
signal spawn_vfx(kind: String, pos: Vector2, color: Color, text: String)
signal super_triggered(attacker: Fighter)
signal wall_bounced(fighter: Fighter)
signal burst_triggered(fighter: Fighter)
signal floor_decal_requested(x_pos: float, kind: String, col: Color)
signal boss_phase2_triggered(boss: Fighter)
signal ink_veil_requested(fighter: Fighter)
signal surge_triggered(fighter: Fighter)
signal projectile_shield_triggered(fighter: Fighter, radius: float)

enum HitHeight { MID, HIGH, LOW, OVERHEAD }

enum State {
	IDLE,
	WALK,
	CROUCH_ANCHOR,
	AIRBORNE,
	WALL_CLING,
	JET_DASH,
	ATTACK_STARTUP,
	ATTACK_ACTIVE,
	ATTACK_RECOVERY,
	GRAPPLE_HOLD,
	GRAPPLED,
	BLOCKSTUN,
	HITSTUN,
	KNOCKDOWN,
	GETUP,
	TAUNT,
	VICTORY,
	KO,
}

const FLOOR_Y: float = 582.0
const LEFT_WALL: float = 82.0
const RIGHT_WALL: float = 1198.0
const GRAVITY: float = 1520.0
const INK_MAX: float = 100.0
const SPECIAL_COST: float = 25.0
const WALL_CLING_MAX_TIME: float = 1.35
const UNIFIED_SHADER_PATH: String = "res://shaders/fighter_unified.gdshader"

var player_idx: int = 0
var is_ai: bool = false
var is_boss: bool = false
var is_sub_boss: bool = false
var boss_phase: int = 1
var boss_tentacle_telegraph: float = 0.72
var training_dummy_immortal: bool = false
var data: Dictionary = {}
var arm_system: ArmSystem = ArmSystem.new()

# Arcade Relic & Stage Modifier Multipliers
var dmg_deal_mult: float = 1.0
var ink_gain_mult: float = 1.0
var chip_dmg_mult: float = 1.0
var parry_bonus_window: float = 0.0
var super_heal_pct: float = 0.0
var round_start_armor: bool = false
var round_start_ink_bonus: float = 0.0
var combo_bonus_mult: float = 0.0
var move_speed_bonus: float = 1.0

# Live stats
var max_hp: float = 1000.0
var hp: float = 1000.0
var ink: float = 25.0
var facing: int = 1 # 1 = right, -1 = left
var velocity: Vector2 = Vector2.ZERO
var state: int = State.IDLE
var state_timer: float = 0.0
var grounded: bool = true
var rage_active: bool = false
var rage_announced: bool = false
var burst_ready: bool = true

# Per-match statistics
var stat_max_combo: int = 0
var stat_total_dmg: int = 0
var stat_parries: int = 0
var stat_grapples: int = 0
var stat_supers: int = 0

# Mobility & dash tracking
var air_flaps_left: int = 0
var air_dashes_left: int = 0
var dash_cooldown: float = 0.0
var dash_dir: int = 1
var last_tap_dir: int = 0
var last_tap_timer: float = 0.0
var light_buf_timer: float = 0.0
var heavy_buf_timer: float = 0.0
var invuln_timer: float = 0.0
var super_armor_hits: int = 0
var round_armor_hits: int = 0
var active_stage_id: int = GameState.StageId.CORAL_REEF
var ai_difficulty_level: int = GameState.AIDifficulty.MEDIUM
var glide_held: bool = false

# Distinct species mechanics & visual flair
var venom_stacks: int = 0
var venom_stack_timer: float = 0.0
var camo_alpha: float = 1.0
var afterimages: Array[Dictionary] = []
var afterimage_timer: float = 0.0
var footstep_timer: float = 0.0
var bull_rush_hit_done: bool = false
var is_bubble_trapped: bool = false

# Octopus depth mechanics & Wall-Break Momentum state
var wall_cling_side: int = 0
var wall_cling_timer: float = 0.0
var wall_cling_used: bool = false
var entangle_timer: float = 0.0
var entangled_arms: int = 0
var momentum_timer: float = 0.0
var in_ink_veil: bool = false
var in_enemy_veil: bool = false
var vent_cooldown: float = 0.0
var _vfx_accum_momentum: float = 0.0

# Archetype Signature Trait Resource (per-fighter mechanic)
var trait_value: float = 0.0
var trait_max: float = 100.0
var trait_timer: float = 0.0
var trait_active_flag: bool = false

# Smoothness & advanced combat polish timers
var buf_action: String = ""
var buf_timer: float = 0.0
var buf_down: bool = false
var buf_up: bool = false
var buf_forward: bool = false
var light_chain_step: int = 0
var parry_window: float = 0.0
var parry_cooldown: float = 0.0
var prev_block_held: bool = false
var grapple_tech_timer: float = 0.0
var wall_bounce_used: bool = false
var wakeup_roll_dir: int = 0

# OCTO-FLOW v2.0 Combat Depth: Height Mix-ups, Diegetic Guard, Free+EX Specials & Ink Surge
var guard_hp: float = 100.0
var guard_regen_delay: float = 0.0
var guard_switch_grace: float = 0.0
var prev_crouch_guard: bool = false
var crouch_block_held: bool = false
var special_cooldown: float = 0.0
var special_cooldown_max: float = 1.0
var free_proj_active: bool = false
var ex_prime_timer: float = 0.0
var ink_gain_lock_timer: float = 0.0
var surge_used_this_combo: bool = false
var combo_starter_scale: float = 1.0
var post_surge_scale: float = 1.0
var overwhelm_timer: float = 0.0
var throw_dir_choice: int = 0

# Active move data
var current_move: Dictionary = {}
var multi_hit_timer: float = 0.0
var multi_hits_left: int = 0
var cancel_window: bool = false

# Grapple references
var grapple_target: Fighter = null

# Status effects & combo tracking
var venom_timer: float = 0.0
var venom_tick: float = 0.0
var burn_timer: float = 0.0
var burn_tick: float = 0.0
var ink_slow_timer: float = 0.0
var flash_timer: float = 0.0
var flash_color: Color = Color.WHITE
var combo_hits: int = 0
var combo_damage: int = 0
var combo_display_timer: float = 0.0

# Visual breathing / squash-stretch & unified CanvasGroup layers
var anim_time: float = 0.0
var squash: Vector2 = Vector2.ONE
var eye_look_target: Vector2 = Vector2(1.0, 0.0)
var block_held: bool = false
var _body_group: Node2D = null
var _body_mat: ShaderMaterial = null
var _use_web_fast_render: bool = false
var _body_canvas: Node2D = null
static var _mantle_unit_cache: Dictionary = {}
static var _unit_ellipse_poly: PackedVector2Array = PackedVector2Array()
var _work_mantle_poly: PackedVector2Array = PackedVector2Array()
var _work_ellipse_poly: PackedVector2Array = PackedVector2Array()
var _overlay_canvas: Node2D = null
var blink_timer: float = 3.2
var blink_duration: float = 0.0
var _cached_bob_y: float = 0.0
var _cached_tilt: float = 0.0
var _vfx_accum_rage: float = 0.0
var _vfx_accum_dash: float = 0.0
var _vfx_accum_trait: float = 0.0
var intro_timer: float = 0.0
var intro_duration: float = 0.0
var intro_start_x: float = 0.0
var intro_target_x: float = 0.0
var intro_bubble_cd: float = 0.0
var intro_landed: bool = false
var elem_react_kind: String = ""
var elem_react_timer: float = 0.0
var elem_react_dur: float = 0.36


func _ready() -> void:
	_ensure_render_layers()


func _ensure_render_layers() -> void:
	if _body_group != null:
		return
	_use_web_fast_render = OS.has_feature("web")
	if _use_web_fast_render:
		# Direct Node2D drawing on single-threaded WebGL skips expensive CanvasGroup FBO copies & 12-tap screen shader.
		_body_group = Node2D.new()
		_body_group.name = "BodyGroup"
		_body_group.z_index = 0
		_body_mat = null
	else:
		var cg := CanvasGroup.new()
		cg.name = "BodyGroup"
		cg.fit_margin = 36.0
		cg.clear_margin = 36.0
		cg.use_mipmaps = false
		cg.z_index = 0
		_body_mat = ShaderMaterial.new()
		var sh: Shader = load(UNIFIED_SHADER_PATH) as Shader
		if sh != null:
			_body_mat.shader = sh
		cg.material = _body_mat
		_body_group = cg
	add_child(_body_group)

	var body_c := _FighterBodyCanvas.new()
	body_c.name = "BodyCanvas"
	body_c.owner_fighter = self
	_body_group.add_child(body_c)
	_body_canvas = body_c

	var over_c := _FighterOverlayCanvas.new()
	over_c.name = "OverlayCanvas"
	over_c.owner_fighter = self
	over_c.z_index = 1
	add_child(over_c)
	_overlay_canvas = over_c


func _queue_all_redraws() -> void:
	queue_redraw()
	if _body_canvas != null:
		_body_canvas.queue_redraw()
	if _overlay_canvas != null:
		_overlay_canvas.queue_redraw()


func _get_stage_rim_color() -> Color:
	match active_stage_id:
		GameState.StageId.SUNKEN_TEMPLE:
			return Color(0.42, 0.94, 0.78, 1.0)
		GameState.StageId.ABYSSAL_TRENCH:
			return Color(0.45, 0.74, 1.0, 1.0)
		GameState.StageId.KRAKEN_THRONE:
			return Color(0.76, 0.48, 1.0, 1.0)
	return Color(0.55, 0.96, 1.0, 1.0)


func _update_body_shader_uniforms() -> void:
	if data.is_empty():
		return
	var flash_amt: float = clampf(flash_timer / 0.14, 0.0, 1.0) * 0.78 if flash_timer > 0.0 else 0.0
	var rage_amt: float = (0.65 + 0.35 * sin(anim_time * 12.0)) if (rage_active and state != State.KO) else 0.0
	var has_armor: bool = (round_armor_hits > 0 and state != State.KO) or (super_armor_hits > 0 and state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE, State.JET_DASH])
	var armor_amt: float = (0.78 + 0.22 * sin(anim_time * 18.0)) if has_armor else 0.0
	if _use_web_fast_render:
		if _body_group != null:
			var mod_c := Color(1.0, 1.0, 1.0, camo_alpha)
			if armor_amt > 0.01:
				mod_c = mod_c.lerp(Color(1.0, 0.88, 0.36, camo_alpha), armor_amt * 0.45)
			elif rage_amt > 0.01:
				mod_c = mod_c.lerp(Color(1.0, 0.58, 0.42, camo_alpha), rage_amt * 0.35)
			if flash_amt > 0.01:
				var fc := Color(flash_color.r, flash_color.g, flash_color.b, camo_alpha)
				mod_c = mod_c.lerp(fc, clampf(flash_amt * 0.85, 0.0, 0.85))
			_body_group.modulate = mod_c
		return
	if _body_mat == null:
		return
	var colors: Dictionary = data["colors"]
	var sh_col: Color = colors["shadow"]
	var acc_col: Color = colors["accent"]
	var outline_col: Color = sh_col.darkened(0.56)
	var rim_col: Color = _get_stage_rim_color().lerp(acc_col.lightened(0.35), 0.28)
	var s: float = float(data.get("body_scale", 1.0))
	_body_mat.set_shader_parameter("outline_color", outline_col)
	_body_mat.set_shader_parameter("outline_px", 2.8 * clampf(s, 0.92, 1.25))
	_body_mat.set_shader_parameter("rim_color", rim_col)
	_body_mat.set_shader_parameter("rim_strength", 0.42)
	_body_mat.set_shader_parameter("flash_color", flash_color)
	_body_mat.set_shader_parameter("flash_amount", flash_amt)
	_body_mat.set_shader_parameter("rage_amount", rage_amt)
	_body_mat.set_shader_parameter("armor_amount", armor_amt)
	_body_mat.set_shader_parameter("body_alpha", camo_alpha)


func setup(p_idx: int, fighter_id: int, p_is_ai: bool, start_x: float, start_facing: int, palette_idx: int = 0, boss_mode: bool = false) -> void:
	_ensure_render_layers()
	player_idx = p_idx
	is_ai = p_is_ai
	is_boss = boss_mode
	is_sub_boss = false
	boss_phase = 1
	boss_tentacle_telegraph = 0.72
	active_stage_id = GameState.stage_id
	ai_difficulty_level = GameState.ai_difficulty
	round_armor_hits = 0
	dmg_deal_mult = 1.0
	ink_gain_mult = 1.0
	chip_dmg_mult = 1.0
	parry_bonus_window = 0.0
	super_heal_pct = 0.0
	round_start_armor = false
	round_start_ink_bonus = 0.0
	combo_bonus_mult = 0.0
	move_speed_bonus = 1.0
	if boss_mode:
		data = FighterRoster.get_boss_kraken()
	else:
		data = FighterRoster.get_by_id(fighter_id).duplicate(true)
		data["colors"] = FighterRoster.get_palette_colors(fighter_id, palette_idx)
	max_hp = roundf(float(data["max_hp"]) * GameState.get_match_hp_mult())
	hp = max_hp
	ink = 20.0
	stat_max_combo = 0
	stat_total_dmg = 0
	stat_parries = 0
	stat_grapples = 0
	stat_supers = 0
	reset_for_round(start_x, start_facing, true)


func apply_arcade_modifiers(
	relic_bonuses: Dictionary,
	stage_mod: String,
	enemy_hp_mult: float,
	enemy_dmg_mult: float,
	p1_bonus_hp: float,
	tentacle_telegraph: float,
	sub_boss_flag: bool,
	boss_hp_override: float
) -> void:
	boss_tentacle_telegraph = tentacle_telegraph
	is_sub_boss = sub_boss_flag and (player_idx == 1) and not is_boss
	var pace_hp_mult: float = GameState.get_match_hp_mult()
	if player_idx == 0:
		var rel_hp: float = float(relic_bonuses.get("bonus_hp", 0.0)) + p1_bonus_hp
		max_hp = maxf(400.0, roundf((float(data["max_hp"]) + rel_hp) * pace_hp_mult))
		hp = max_hp
		ink_gain_mult = float(relic_bonuses.get("ink_mult", 1.0))
		round_start_ink_bonus = float(relic_bonuses.get("start_ink", 0.0))
		ink = minf(INK_MAX, 20.0 + round_start_ink_bonus)
		move_speed_bonus = float(relic_bonuses.get("speed_mult", 1.0))
		dmg_deal_mult = float(relic_bonuses.get("dmg_mult", 1.0))
		chip_dmg_mult = float(relic_bonuses.get("chip_mult", 1.0))
		parry_bonus_window = float(relic_bonuses.get("parry_bonus", 0.0))
		super_heal_pct = float(relic_bonuses.get("super_heal_pct", 0.0))
		round_start_armor = bool(relic_bonuses.get("round_armor", false))
		combo_bonus_mult = float(relic_bonuses.get("combo_bonus", 0.0))
		round_armor_hits = 1 if round_start_armor else 0
	else:
		var base_enemy_hp: float = (boss_hp_override if (is_boss and boss_hp_override > 0.0) else float(data["max_hp"]) * enemy_hp_mult) * pace_hp_mult
		if stage_mod == "iron_guard" and not is_boss:
			base_enemy_hp *= 1.15
		max_hp = roundf(base_enemy_hp)
		hp = max_hp
		dmg_deal_mult = enemy_dmg_mult
		if is_sub_boss:
			move_speed_bonus *= 1.08

	match stage_mod:
		"charged_tide":
			ink_gain_mult *= 1.40
		"surge_speed":
			move_speed_bonus *= 1.14
		"high_stakes":
			dmg_deal_mult *= 1.15


func reset_for_round(start_x: float, start_facing: int, first_round: bool = false) -> void:
	hp = max_hp
	if first_round:
		ink = minf(INK_MAX, 20.0 + round_start_ink_bonus)
	else:
		ink = clampf(ink + 12.0 + round_start_ink_bonus * 0.5, 20.0, INK_MAX)
	position = Vector2(start_x, FLOOR_Y)
	facing = start_facing
	velocity = Vector2.ZERO
	state = State.IDLE
	state_timer = 0.0
	grounded = true
	rage_active = false
	rage_announced = false
	boss_phase = 1
	burst_ready = true
	air_flaps_left = int(data.get("air_flaps", 0))
	air_dashes_left = int(data.get("air_dash", 0))
	dash_cooldown = 0.0
	invuln_timer = 0.0
	super_armor_hits = 0
	round_armor_hits = 1 if round_start_armor else 0
	glide_held = false
	venom_stacks = 0
	venom_stack_timer = 0.0
	camo_alpha = 1.0
	afterimages.clear()
	afterimage_timer = 0.0
	footstep_timer = 0.0
	bull_rush_hit_done = false
	is_bubble_trapped = false
	buf_action = ""
	buf_timer = 0.0
	light_chain_step = 0
	parry_window = 0.0
	parry_cooldown = 0.0
	block_held = false
	prev_block_held = false
	grapple_tech_timer = 0.0
	wall_bounce_used = false
	wakeup_roll_dir = 0
	current_move = {}
	cancel_window = false
	grapple_target = null
	venom_timer = 0.0
	burn_timer = 0.0
	burn_tick = 0.0
	ink_slow_timer = 0.0
	flash_timer = 0.0
	combo_hits = 0
	combo_damage = 0
	combo_display_timer = 0.0
	squash = Vector2.ONE
	blink_timer = 2.6 + float(player_idx) * 0.9
	blink_duration = 0.0
	_vfx_accum_rage = 0.0
	_vfx_accum_dash = 0.0
	_vfx_accum_trait = 0.0
	_vfx_accum_momentum = 0.0
	intro_timer = 0.0
	intro_duration = 0.0
	intro_start_x = start_x
	intro_target_x = start_x
	intro_bubble_cd = 0.0
	intro_landed = false
	elem_react_kind = ""
	elem_react_timer = 0.0
	wall_cling_side = 0
	wall_cling_timer = 0.0
	wall_cling_used = false
	entangle_timer = 0.0
	entangled_arms = 0
	momentum_timer = 0.0
	in_ink_veil = false
	in_enemy_veil = false
	vent_cooldown = 0.0
	guard_hp = 100.0
	guard_regen_delay = 0.0
	guard_switch_grace = 0.0
	prev_crouch_guard = false
	crouch_block_held = false
	special_cooldown = 0.0
	special_cooldown_max = 1.0
	free_proj_active = false
	ex_prime_timer = 0.0
	ink_gain_lock_timer = 0.0
	surge_used_this_combo = false
	combo_starter_scale = 1.0
	post_surge_scale = 1.0
	overwhelm_timer = 0.0
	throw_dir_choice = 0
	buf_forward = false
	_reset_trait_for_round()
	arm_system = ArmSystem.new()
	_ensure_render_layers()
	_update_cached_posture()
	_update_body_shader_uniforms()
	_queue_all_redraws()


func _reset_trait_for_round() -> void:
	var c: String = str(data.get("codename", "titan"))
	trait_timer = 0.0
	if c in ["cloud", "zephyr", "terra", "aqua"]:
		trait_max = 3.0
		if c == "cloud":
			trait_value = 2.0
			trait_active_flag = true
		elif c == "terra":
			trait_value = 1.0
			trait_active_flag = false
		else:
			trait_value = 0.0
			trait_active_flag = false
	else:
		trait_max = 100.0
		trait_value = 0.0
		trait_active_flag = false


func get_trait_hud_info() -> Dictionary:
	var c: String = str(data.get("codename", "titan"))
	var colors: Dictionary = data.get("colors", {})
	var acc: Color = colors.get("accent", Color("#38bdf8"))
	var is_pips: bool = c in ["cloud", "zephyr", "terra", "aqua"]
	return {
		"label": GameState.t("trait_%s" % c),
		"is_pips": is_pips,
		"value": trait_value,
		"max": trait_max,
		"ready": trait_active_flag,
		"color": acc,
	}


func on_blaze_block_pressure() -> void:
	if str(data.get("codename", "")) == "blaze":
		trait_value = minf(100.0, trait_value + 12.0)
		trait_timer = 2.6
		trait_active_flag = (trait_value >= 100.0)


func on_aqua_evade_projectile() -> void:
	if str(data.get("codename", "")) != "aqua" or trait_timer > 0.0:
		return
	trait_timer = 0.45
	trait_value = minf(3.0, trait_value + 1.0)
	trait_active_flag = (trait_value >= 3.0)
	ink = minf(INK_MAX, ink + 8.0)
	hp = minf(max_hp, hp + 15.0)
	var acc: Color = data.get("colors", {}).get("accent", Color("#38bdf8"))
	SfxPlayer.play("bubble", 0.08, -7.0, 1.25)
	spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -32.0), acc, "")
	spawn_vfx.emit("callout", position + Vector2(0.0, -124.0), acc, GameState.t("call_flow_evade"))


func on_projectile_hit_connected(proj_kind: String) -> void:
	var codename: String = str(data.get("codename", ""))
	if codename == "spark" and proj_kind == "volt_mine" and not trait_active_flag:
		trait_value = minf(100.0, trait_value + 14.0)
	elif codename == "zephyr" and proj_kind == "tornado":
		var prev_tw: float = trait_value
		trait_value = minf(3.0, trait_value + 1.0)
		trait_timer = 3.6
		trait_active_flag = true
		air_dashes_left = 1
		if trait_value > prev_tw:
			spawn_vfx.emit("callout", position + Vector2(0.0, -126.0), data["colors"]["accent"], GameState.t("call_tailwind"))
	elif codename == "blaze" and proj_kind == "fireball":
		trait_value = minf(100.0, trait_value + 18.0)
		trait_timer = 2.6
		trait_active_flag = (trait_value >= 100.0)


func apply_entangle(duration: float, arms: int = 2) -> void:
	if state == State.KO:
		return
	entangle_timer = maxf(entangle_timer, duration)
	entangled_arms = clampi(maxi(entangled_arms, arms), 0, 2)
	SfxPlayer.play("grapple", 0.06, -5.0, 1.35)
	spawn_vfx.emit("hit_light", position + Vector2(0.0, -54.0), Color("#a855f7"), "")
	spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#c084fc"), GameState.t("entangled_call"))


func grant_wall_break_momentum(duration: float = 8.0) -> void:
	momentum_timer = maxf(momentum_timer, duration)
	ink = minf(INK_MAX, ink + 30.0)
	spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#ffd166"), "")


func is_guarding() -> bool:
	return state == State.BLOCKSTUN or (block_held and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR])


func is_crouch_guarding() -> bool:
	return is_guarding() and (state == State.CROUCH_ANCHOR or crouch_block_held)


func is_anchored() -> bool:
	return grounded and state == State.CROUCH_ANCHOR


func get_hurtbox_world() -> Rect2:
	var s: float = float(data["body_scale"])
	var is_sliding: bool = (state in [State.ATTACK_ACTIVE, State.ATTACK_STARTUP] and str(current_move.get("tag", "")) == "water_slide")
	var h: float = (62.0 if is_sliding else (86.0 if state == State.CROUCH_ANCHOR else 112.0)) * s
	var w: float = 68.0 * s
	return Rect2(position.x - w * 0.5, position.y - h, w, h)


func get_strike_visual_point() -> Vector2:
	return position + arm_system.get_active_strike_tip_local()


func get_active_hitbox_world() -> Rect2:
	if state != State.ATTACK_ACTIVE or current_move.is_empty():
		return Rect2()
	if bool(current_move.get("no_hitbox", false)) or float(current_move.get("damage", 0.0)) <= 0.0:
		return Rect2()
	var s: float = float(data["body_scale"])
	var ent_mult: float = 0.88 if entangled_arms >= 2 else (0.94 if entangled_arms == 1 else 1.0)
	var reach: float = float(current_move.get("reach", 120.0)) * float(data["arm_reach"]) * s * ent_mult
	var y_off: float = float(current_move.get("y_offset", -56.0)) * s
	var box_h: float = float(current_move.get("height", 64.0)) * s
	if bool(current_move.get("centered", false)):
		return Rect2(position.x - reach, position.y + y_off - box_h * 0.5, reach * 2.0, box_h)
	var x_start: float = position.x if facing > 0 else (position.x - reach)
	return Rect2(x_start, position.y + y_off - box_h * 0.5, reach, box_h)


func step_fighter(dt: float, inp: Dictionary, opponent: Fighter, can_control: bool) -> void:
	anim_time += dt
	squash = squash.lerp(Vector2.ONE, clampf(dt * 12.0, 0.0, 1.0))
	if blink_duration > 0.0:
		blink_duration = maxf(0.0, blink_duration - dt)
	else:
		blink_timer -= dt
		if blink_timer <= 0.0:
			if not (state in [State.KO, State.HITSTUN, State.KNOCKDOWN, State.ATTACK_ACTIVE]):
				blink_duration = 0.11
			blink_timer = 2.8 + fmod(anim_time * 1.7 + float(player_idx) * 1.3, 2.4)

	if dash_cooldown > 0.0:
		dash_cooldown = maxf(0.0, dash_cooldown - dt)
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - dt)
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - dt)
	if elem_react_timer > 0.0:
		elem_react_timer = maxf(0.0, elem_react_timer - dt)
	if entangle_timer > 0.0:
		entangle_timer = maxf(0.0, entangle_timer - dt)
		if entangle_timer <= 0.0:
			entangled_arms = 0
			spawn_vfx.emit("ring", position + Vector2(0.0, -54.0), Color("#c084fc"), "")
	if momentum_timer > 0.0:
		momentum_timer = maxf(0.0, momentum_timer - dt)
		_vfx_accum_momentum += dt
		if _vfx_accum_momentum >= 0.14:
			_vfx_accum_momentum = fmod(_vfx_accum_momentum, 0.14)
			spawn_vfx.emit("bubble_pop", position + Vector2(randf_range(-24.0, 24.0), -52.0), Color("#ffd166"), "")
	if vent_cooldown > 0.0:
		vent_cooldown = maxf(0.0, vent_cooldown - dt)
	if guard_regen_delay > 0.0:
		guard_regen_delay = maxf(0.0, guard_regen_delay - dt)
	if guard_switch_grace > 0.0:
		guard_switch_grace = maxf(0.0, guard_switch_grace - dt)
	if special_cooldown > 0.0:
		special_cooldown = maxf(0.0, special_cooldown - dt)
	if ex_prime_timer > 0.0:
		ex_prime_timer = maxf(0.0, ex_prime_timer - dt)
	if ink_gain_lock_timer > 0.0:
		ink_gain_lock_timer = maxf(0.0, ink_gain_lock_timer - dt)
	if overwhelm_timer > 0.0:
		overwhelm_timer = maxf(0.0, overwhelm_timer - dt)
	if last_tap_timer > 0.0:
		last_tap_timer = maxf(0.0, last_tap_timer - dt)
	if light_buf_timer > 0.0:
		light_buf_timer = maxf(0.0, light_buf_timer - dt)
	if heavy_buf_timer > 0.0:
		heavy_buf_timer = maxf(0.0, heavy_buf_timer - dt)
	if buf_timer > 0.0:
		buf_timer = maxf(0.0, buf_timer - dt)
		if buf_timer <= 0.0:
			buf_action = ""
	if parry_window > 0.0:
		parry_window = maxf(0.0, parry_window - dt)
	if parry_cooldown > 0.0:
		parry_cooldown = maxf(0.0, parry_cooldown - dt)
	if grapple_tech_timer > 0.0:
		grapple_tech_timer = maxf(0.0, grapple_tech_timer - dt)
	if bool(inp.get("light_just", false)):
		light_buf_timer = 0.065
	if bool(inp.get("heavy_just", false)):
		heavy_buf_timer = 0.065
	if bool(inp.get("grapple_just", false)):
		grapple_tech_timer = 0.16
	if can_control:
		_capture_input_buffer(inp)
	if combo_display_timer > 0.0:
		combo_display_timer = maxf(0.0, combo_display_timer - dt)
		if combo_display_timer <= 0.0:
			combo_hits = 0
			combo_damage = 0
			surge_used_this_combo = false
			combo_starter_scale = 1.0
			post_surge_scale = 1.0

	# Abyssal Rage Comeback (< 32% HP) + Passive Ink trickle
	if not training_dummy_immortal and state != State.KO and hp > 0.0 and hp <= max_hp * 0.32:
		rage_active = true
		if not rage_announced:
			rage_announced = true
			SfxPlayer.play("rage", 0.04, -4.0)
			SfxPlayer.rumble(player_idx, 0.45, 0.55, 0.22)
			spawn_vfx.emit("rage_flame", position + Vector2(0.0, -56.0), Color("#f43f5e"), "")
			spawn_vfx.emit("callout", position + Vector2(0.0, -145.0), Color("#f43f5e"), GameState.t("rage_call"))
		_vfx_accum_rage += dt
		if _vfx_accum_rage >= 0.105:
			_vfx_accum_rage = fmod(_vfx_accum_rage, 0.105)
			spawn_vfx.emit("rage_flame", position + Vector2(randf_range(-24.0, 24.0), -46.0), Color("#fbbf24"), "")
	if can_control and state != State.KO and state != State.VICTORY and ink_gain_lock_timer <= 0.0:
		var mom_ink: float = 1.35 if momentum_timer > 0.0 else 1.0
		ink = minf(INK_MAX, ink + (3.8 if rage_active else 1.9) * ink_gain_mult * mom_ink * dt)

	# Emergency Ink Burst (combo escape once per round — supports dedicated button, S+Grab chord, or smart INK button!)
	var ink_burst_cmd: bool = bool(inp.get("ink_act_just", false)) and state in [State.HITSTUN, State.BLOCKSTUN, State.KNOCKDOWN]
	var burst_cmd: bool = bool(inp.get("burst_just", false)) or ink_burst_cmd or (bool(inp.get("special_just", false)) and bool(inp.get("grapple_just", false)))
	if can_control and burst_ready and burst_cmd and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR, State.AIRBORNE, State.HITSTUN, State.BLOCKSTUN, State.KNOCKDOWN]:
		burst_ready = false
		invuln_timer = 0.32
		current_move = {}
		super_armor_hits = 0
		buf_action = ""
		buf_timer = 0.0
		light_buf_timer = 0.0
		heavy_buf_timer = 0.0
		grapple_tech_timer = 0.0
		can_control = false
		state = State.IDLE if grounded else State.AIRBORNE
		velocity = Vector2(0.0, -140.0 if not grounded else 0.0)
		burst_triggered.emit(self)
		floor_decal_requested.emit(position.x, "ink", data["colors"]["ink"])
		SfxPlayer.play("burst", 0.04, -3.0)
		SfxPlayer.rumble(player_idx, 0.55, 0.85, 0.24)
		spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -145.0), data["colors"]["accent"], GameState.t("burst_call"))

	# Status effects: Blue-Ring Venom DoT, Venom Stacks, Ink Cloud slow, Afterimages & Camouflage
	if venom_stack_timer > 0.0:
		venom_stack_timer -= dt
		if venom_stack_timer <= 0.0:
			venom_stacks = 0
	if venom_timer > 0.0 and state != State.KO:
		venom_timer -= dt
		venom_tick += dt
		if venom_tick >= 0.5:
			venom_tick -= 0.5
			hp = maxf(1.0, hp - 5.0)
			flash_timer = 0.08
			flash_color = Color("#00e5ff")
			spawn_vfx.emit("bubble_pop", position + Vector2(randf_range(-20, 20), -64), Color("#00e5ff"), "")
	if burn_timer > 0.0 and state != State.KO:
		burn_timer -= dt
		burn_tick += dt
		if burn_tick >= 0.45:
			burn_tick -= 0.45
			hp = maxf(1.0, hp - 4.0)
			flash_timer = 0.08
			flash_color = Color("#fb923c")
			spawn_vfx.emit("rage_flame", position + Vector2(randf_range(-20, 20), -58), Color("#fb923c"), "")
	if ink_slow_timer > 0.0:
		ink_slow_timer = maxf(0.0, ink_slow_timer - dt)

	# Fade Spark's speed afterimages
	var af_i: int = afterimages.size() - 1
	while af_i >= 0:
		afterimages[af_i]["age"] = float(afterimages[af_i]["age"]) + dt
		if float(afterimages[af_i]["age"]) >= 0.20:
			afterimages.remove_at(af_i)
		af_i -= 1

	var codename: String = str(data.get("codename", ""))
	if codename == "spark" and state in [State.JET_DASH, State.WALK, State.AIRBORNE, State.ATTACK_ACTIVE] and absf(velocity.x) > 260.0:
		afterimage_timer -= dt
		if afterimage_timer <= 0.0:
			afterimage_timer = 0.045
			afterimages.append({"pos": position, "facing": facing, "age": 0.0})
	elif codename == "titan" and state == State.WALK and grounded:
		footstep_timer -= dt
		if footstep_timer <= 0.0:
			footstep_timer = 0.30
			spawn_vfx.emit("bubble_pop", position + Vector2(randf_range(-24, 24), -4.0), Color("#d6b47c"), "")

	# Mirage Chameleon Camouflage shimmer when idle or walking backward!
	if codename == "mirage":
		var want_camo: bool = (state == State.IDLE) or (state == State.WALK and velocity.x * float(facing) < -10.0)
		var target_camo: float = 0.42 if want_camo else 1.0
		camo_alpha = lerpf(camo_alpha, target_camo, clampf(dt * (5.0 if want_camo else 16.0), 0.0, 1.0))
	else:
		camo_alpha = 1.0
	if in_ink_veil and state != State.KO:
		camo_alpha = minf(camo_alpha, 0.28)
		if codename == "mirage":
			trait_value = minf(100.0, trait_value + 32.0 * dt)
			trait_active_flag = (trait_value >= 75.0)

	# Archetype Signature Trait per-frame progression
	_step_archetype_trait(dt, codename)

	# Track opponent with eyes
	if opponent != null:
		var delta_eye: Vector2 = (opponent.position - position).normalized()
		eye_look_target = eye_look_target.lerp(delta_eye, clampf(dt * 10.0, 0.0, 1.0))

	# Auto-face opponent in neutral grounded states
	if opponent != null and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR]:
		if opponent.position.x > position.x + 8.0:
			facing = 1
		elif opponent.position.x < position.x - 8.0:
			facing = -1

	var move_x: float = float(inp.get("move_x", 0.0)) if can_control else 0.0
	var down_held: bool = bool(inp.get("down", false)) if can_control else false
	var up_just: bool = bool(inp.get("up_just", false)) if can_control else false
	var block_btn: bool = bool(inp.get("block_held", false)) if can_control else false
	glide_held = can_control and bool(inp.get("up_held", false))

	# Holding Back while opponent is attacking OR a projectile is approaching blocks automatically!
	var holding_back: bool = (move_x * float(facing) < -0.5)
	var proj_threat: bool = bool(inp.get("proj_threat", false))
	var opp_threatening: bool = proj_threat or (opponent != null and opponent.state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE, State.JET_DASH])
	block_held = can_control and (block_btn or (holding_back and opp_threatening and grounded))
	crouch_block_held = block_held and down_held
	var now_cg: bool = is_crouch_guarding()
	if block_held and now_cg != prev_crouch_guard:
		guard_switch_grace = 0.10
	prev_crouch_guard = now_cg
	if not is_guarding() and guard_regen_delay <= 0.0:
		guard_hp = minf(100.0, guard_hp + 24.0 * dt)

	# Rising edge of Guard opens a crisp Perfect Parry window (Aqua has an extended hydro-parry window!)
	if block_held and not prev_block_held and parry_cooldown <= 0.0 and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR]:
		if not is_ai or (ai_difficulty_level == GameState.AIDifficulty.HARD and randf() < 0.22):
			parry_window = (0.22 if codename == "aqua" else 0.13) + parry_bonus_window
			parry_cooldown = 0.36
	prev_block_held = block_held

	# Double-tap dash detection
	var tap_dir: int = int(inp.get("tap_dir", 0)) if can_control else 0
	var dash_triggered: bool = bool(inp.get("dash_just", false)) if can_control else false
	if tap_dir != 0:
		if tap_dir == last_tap_dir and last_tap_timer > 0.0:
			dash_triggered = true
			last_tap_timer = 0.0
		else:
			last_tap_dir = tap_dir
			last_tap_timer = 0.24

	# State machine processing
	match state:
		State.KO, State.VICTORY:
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 8.0, 0.0, 1.0))
			_apply_physics(dt)

		State.GRAPPLED:
			# Held by opponent's suction arms until thrown
			velocity = Vector2.ZERO

		State.GRAPPLE_HOLD:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 12.0, 0.0, 1.0))
			if is_instance_valid(grapple_target):
				var hold_pos := position + Vector2(float(facing) * 78.0, -28.0 if state_timer < 0.16 else -8.0)
				if codename == "titan":
					hold_pos = position + Vector2(float(facing) * 24.0, -148.0 if state_timer > 0.11 else -18.0)
				elif codename == "cloud":
					hold_pos = position + Vector2(float(facing) * 86.0, -122.0)
				grapple_target.position = grapple_target.position.lerp(hold_pos, clampf(dt * 20.0, 0.0, 1.0))
			if state_timer <= 0.0:
				_release_grapple_throw()

		State.HITSTUN, State.BLOCKSTUN:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * (10.0 if grounded else 2.2), 0.0, 1.0))
			_apply_physics(dt)
			if state_timer <= 0.0:
				state = State.IDLE if grounded else State.AIRBORNE

		State.KNOCKDOWN:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 6.0, 0.0, 1.0))
			_apply_physics(dt)
			if grounded and state_timer <= 0.0:
				state = State.GETUP
				state_timer = 0.24
				invuln_timer = 0.30
				wakeup_roll_dir = int(signf(move_x)) if (can_control and absf(move_x) > 0.35) else 0
				if wakeup_roll_dir != 0:
					SfxPlayer.play("jet_dash", 0.1, -9.0)
					spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -24.0), data["colors"]["accent"], "")

		State.GETUP:
			state_timer -= dt
			if wakeup_roll_dir != 0:
				velocity.x = float(wakeup_roll_dir) * 510.0
				_vfx_accum_dash += dt
				if _vfx_accum_dash >= 0.037:
					_vfx_accum_dash = fmod(_vfx_accum_dash, 0.037)
					spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -22.0), data["colors"]["accent"], "")
			else:
				velocity.x = 0.0
			_apply_physics(dt)
			if state_timer <= 0.0:
				wakeup_roll_dir = 0
				velocity.x *= 0.3
				state = State.IDLE
				wall_bounce_used = false

		State.TAUNT:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 14.0, 0.0, 1.0))
			_apply_physics(dt)
			if can_control and state_timer < 0.36:
				_check_attack_inputs(inp, opponent)
			if state == State.TAUNT and state_timer <= 0.0:
				state = State.IDLE if grounded else State.AIRBORNE

		State.JET_DASH:
			state_timer -= dt
			var dash_mult: float = 1.65 if codename == "titan" else 2.20
			velocity.x = float(dash_dir) * float(data["move_speed"]) * move_speed_bonus * dash_mult
			velocity.y = 0.0
			if codename == "titan" and not bull_rush_hit_done and opponent != null and opponent.state != State.KO:
				if get_hurtbox_world().intersects(opponent.get_hurtbox_world()):
					bull_rush_hit_done = true
					var r_rush: Dictionary = opponent.receive_hit(25.0, float(dash_dir), Vector2(360.0, -160.0), 0.30, 0.16, true, false, false, false, false, false, self)
					if str(r_rush["result"]) != "miss":
						SfxPlayer.play("heavy_hit", 0.06, -5.0)
						spawn_vfx.emit("hit_heavy", opponent.position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
						spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#ffb347"), GameState.t("bull_rush"))
			_vfx_accum_dash += dt
			if _vfx_accum_dash >= 0.030:
				_vfx_accum_dash = fmod(_vfx_accum_dash, 0.030)
				spawn_vfx.emit("bubble_pop", position + Vector2(-float(dash_dir) * 32.0, -45.0), data["colors"]["accent"], "")
			_apply_physics(dt, false)
			if codename == "titan" and bull_rush_hit_done and can_control and bool(inp.get("grapple_just", false)):
				_start_grapple()
			elif state_timer <= 0.0:
				velocity.x *= 0.45
				state = State.IDLE if grounded else State.AIRBORNE
			elif can_control:
				_check_attack_inputs(inp, opponent)

		State.ATTACK_STARTUP:
			state_timer -= dt
			_update_attack_movement(dt)
			if state_timer <= 0.0:
				_enter_attack_active(opponent)

		State.ATTACK_ACTIVE:
			state_timer -= dt
			_update_attack_movement(dt)
			# Instant Hit-Cancel on connect for buttery-smooth combos!
			if can_control and cancel_window and state == State.ATTACK_ACTIVE:
				if _check_cancel_inputs(inp, opponent):
					pass
			if state == State.ATTACK_ACTIVE and state_timer <= 0.0:
				# Visual whiff cue when a Heavy or Special misses cleanly
				if not cancel_window and bool(current_move.get("heavy", false)):
					spawn_vfx.emit("bubble_pop", position + Vector2(float(facing) * 62.0, -32.0), Color(0.75, 0.9, 1.0, 0.7), "")
				state = State.ATTACK_RECOVERY
				state_timer = float(current_move.get("recovery", 0.20))
				super_armor_hits = 0

		State.ATTACK_RECOVERY:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * (10.0 if grounded else 2.0), 0.0, 1.0))
			_apply_physics(dt)
			# Allow smooth Target Combos, Hit-Cancels, and Jump-Cancels on hit!
			if can_control and cancel_window:
				_check_cancel_inputs(inp, opponent)
			if state == State.ATTACK_RECOVERY and state_timer <= 0.0:
				current_move = {}
				cancel_window = false
				light_chain_step = 0
				state = State.IDLE if grounded else State.AIRBORNE

		State.WALL_CLING:
			wall_cling_timer -= dt
			position.y = minf(FLOOR_Y - 24.0, position.y + 18.0 * dt)
			grounded = false
			facing = -wall_cling_side
			velocity = Vector2.ZERO
			var away_dir: float = float(-wall_cling_side)
			if can_control and (bool(inp.get("light_just", false)) or bool(inp.get("heavy_just", false))):
				state = State.AIRBORNE
				velocity = Vector2(away_dir * 460.0, -180.0)
				spawn_vfx.emit("hit_water", position + Vector2(away_dir * 20.0, -48.0), data["colors"]["accent"], "")
				if bool(inp.get("heavy_just", false)):
					_start_heavy(inp)
				else:
					_start_light(inp)
			elif can_control and (bool(inp.get("up_just", false)) or bool(inp.get("dash_just", false)) or move_x * away_dir > 0.35):
				state = State.AIRBORNE
				velocity = Vector2(away_dir * 540.0, -470.0)
				invuln_timer = maxf(invuln_timer, 0.12)
				overwhelm_timer = 0.42
				squash = Vector2(1.24, 0.78)
				SfxPlayer.play("jet_dash", 0.06, -5.0, 1.15)
				spawn_vfx.emit("hit_water", position + Vector2(away_dir * 20.0, -46.0), data["colors"]["accent"], "")
				spawn_vfx.emit("ring", position + Vector2(away_dir * 16.0, -46.0), data["colors"]["accent"], "")
			elif wall_cling_timer <= 0.0 or (can_control and down_held):
				state = State.AIRBORNE
				velocity = Vector2(away_dir * 95.0, 40.0)

		State.IDLE, State.WALK, State.CROUCH_ANCHOR, State.AIRBORNE:
			light_chain_step = 0
			wall_bounce_used = false
			var eff_inp: Dictionary = _merge_buffered_input(inp) if can_control else inp
			var eff_up: bool = bool(eff_inp.get("up_just", false)) if can_control else false
			var eff_dash: bool = dash_triggered or (bool(eff_inp.get("dash_just", false)) if can_control else false)
			_handle_neutral_state(dt, eff_inp, opponent, can_control, move_x, down_held, eff_up, eff_dash)
			# Suction Wall-Cling when airborne near left or right wall and pushing into it!
			if state == State.AIRBORNE and can_control and not wall_cling_used and position.y < FLOOR_Y - 38.0:
				var cling_side: int = 0
				if position.x <= LEFT_WALL + 14.0 and move_x < -0.25:
					cling_side = -1
				elif position.x >= RIGHT_WALL - 14.0 and move_x > 0.25:
					cling_side = 1
				if cling_side != 0:
					state = State.WALL_CLING
					wall_cling_side = cling_side
					wall_cling_timer = WALL_CLING_MAX_TIME
					wall_cling_used = true
					facing = -cling_side
					velocity = Vector2.ZERO
					position.x = LEFT_WALL if cling_side < 0 else RIGHT_WALL
					SfxPlayer.play("block", 0.06, -7.0, 1.25)
					spawn_vfx.emit("bubble_pop", position + Vector2(float(cling_side) * 18.0, -52.0), data["colors"]["accent"], "")
					spawn_vfx.emit("callout", position + Vector2(-float(cling_side) * 32.0, -138.0), data["colors"]["accent"], GameState.t("wall_cling_call"))

	if super_armor_hits > 0 and not (state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE, State.JET_DASH]):
		super_armor_hits = 0

	# Update procedural 8-arm system
	var atk_info: Dictionary = _get_arm_attack_info()
	var grp_local: Vector2 = Vector2.ZERO
	var grp_arms: int = 0
	if state == State.GRAPPLE_HOLD and grapple_target != null:
		grp_local = (grapple_target.position - position) + Vector2(0.0, -54.0)
		grp_arms = int(current_move.get("arms_used", 3))
	elif state == State.ATTACK_ACTIVE and str(current_move.get("tag", "")) == "grapple":
		grp_local = Vector2(float(facing) * 95.0, -52.0)
		grp_arms = 3

	_update_cached_posture()

	arm_system.update_arms(
		dt,
		facing,
		Vector2(0.0, _cached_bob_y),
		velocity,
		grounded,
		maxf(0.0, FLOOR_Y - position.y),
		is_anchored(),
		is_guarding(),
		state == State.HITSTUN or state == State.KNOCKDOWN,
		state == State.KO,
		atk_info,
		grp_local,
		grp_arms,
		float(data["arm_reach"]),
		float(data["body_scale"]),
		float(data.get("hover_height", 0.0)) > 0.0,
		state == State.TAUNT,
		str(data["style"]),
		position,
		_cached_tilt,
		squash,
		state == State.JET_DASH,
		dash_dir,
		entangled_arms,
		state == State.WALL_CLING,
		wall_cling_side
	)
	for step_pos in arm_system.step_dust_events:
		spawn_vfx.emit("foot_dust", step_pos, data["colors"]["accent"], "")
	_update_body_shader_uniforms()
	_queue_all_redraws()


func start_round_intro(target_x: float, from_offset_x: float, dur: float) -> void:
	intro_target_x = target_x
	intro_start_x = target_x + from_offset_x
	intro_duration = maxf(0.05, dur)
	intro_timer = intro_duration
	intro_bubble_cd = 0.0
	intro_landed = false
	position = Vector2(intro_start_x, FLOOR_Y - (20.0 if absf(from_offset_x) > 80.0 else 0.0))
	velocity = Vector2(signf(-from_offset_x) * 260.0, 0.0)
	grounded = absf(from_offset_x) <= 80.0
	state = State.IDLE
	squash = Vector2(1.16, 0.86)


func step_intro_visual(dt: float) -> void:
	if data.is_empty():
		return
	anim_time += dt
	flash_timer = maxf(0.0, flash_timer - dt)
	squash = squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	if intro_duration > 0.0 and intro_timer > 0.0:
		intro_timer = maxf(0.0, intro_timer - dt)
		var prog: float = clampf(1.0 - (intro_timer / intro_duration), 0.0, 1.0)
		if prog < 0.78:
			var s_prog: float = prog / 0.78
			var ease_c: float = 1.0 - pow(1.0 - s_prog, 3.0)
			position.x = lerpf(intro_start_x, intro_target_x, ease_c)
			var swim_arc: float = 26.0 if absf(intro_target_x - intro_start_x) > 80.0 else 10.0
			position.y = FLOOR_Y - sin(s_prog * PI) * swim_arc
			grounded = false
			velocity = Vector2(signf(intro_target_x - intro_start_x) * 240.0 * (1.0 - s_prog), 0.0)
			intro_bubble_cd -= dt
			if intro_bubble_cd <= 0.0:
				intro_bubble_cd = 0.14
				spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -40.0), data["colors"]["accent"], "")
		else:
			position.x = intro_target_x
			position.y = FLOOR_Y
			grounded = true
			velocity = Vector2.ZERO
			if not intro_landed:
				intro_landed = true
				squash = Vector2(1.22, 0.80)
				state = State.TAUNT
				spawn_vfx.emit("land_puff", position, data["colors"]["accent"], "")
	else:
		position.x = intro_target_x
		position.y = FLOOR_Y
		grounded = true
		velocity = Vector2.ZERO
		state = State.IDLE
	_update_cached_posture()
	arm_system.update_arms(
		dt,
		facing,
		Vector2(0.0, _cached_bob_y),
		velocity,
		grounded,
		maxf(0.0, FLOOR_Y - position.y),
		false,
		false,
		false,
		false,
		{},
		Vector2.ZERO,
		0,
		float(data["arm_reach"]),
		float(data["body_scale"]),
		float(data.get("hover_height", 0.0)) > 0.0,
		state == State.TAUNT,
		str(data["style"]),
		position,
		_cached_tilt,
		squash,
		false,
		facing,
		0,
		false,
		0
	)
	_update_body_shader_uniforms()
	_queue_all_redraws()


func finish_round_intro() -> void:
	intro_timer = 0.0
	intro_duration = 0.0
	position = Vector2(intro_target_x, FLOOR_Y)
	velocity = Vector2.ZERO
	grounded = true
	state = State.IDLE


func trigger_element_reaction(style: String, dur: float = 0.36) -> void:
	elem_react_kind = style
	elem_react_dur = maxf(0.12, dur)
	elem_react_timer = elem_react_dur


func step_cutscene_visual(dt: float) -> void:
	if data.is_empty():
		return
	anim_time += dt
	flash_timer = maxf(0.0, flash_timer - dt)
	squash = squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	_update_cached_posture()
	arm_system.update_arms(
		dt,
		facing,
		Vector2(0.0, _cached_bob_y),
		velocity,
		grounded,
		maxf(0.0, FLOOR_Y - position.y),
		false,
		false,
		state == State.HITSTUN or state == State.KNOCKDOWN,
		state == State.KO,
		{},
		Vector2.ZERO,
		0,
		float(data["arm_reach"]),
		float(data["body_scale"]),
		float(data.get("hover_height", 0.0)) > 0.0,
		false,
		str(data["style"]),
		position,
		_cached_tilt,
		squash,
		false,
		facing,
		entangled_arms,
		false,
		0
	)
	_update_body_shader_uniforms()
	_queue_all_redraws()


func _step_archetype_trait(dt: float, codename: String) -> void:
	match codename:
		"titan":
			if state == State.CROUCH_ANCHOR and grounded:
				trait_value = minf(100.0, trait_value + 72.0 * dt)
			trait_active_flag = (trait_value >= 100.0)
		"spark":
			if trait_timer > 0.0:
				trait_timer = maxf(0.0, trait_timer - dt)
				trait_value = clampf((trait_timer / 5.0) * 100.0, 0.0, 100.0)
				trait_active_flag = (trait_timer > 0.0)
				dash_cooldown = 0.0
				_vfx_accum_trait += dt
				if _vfx_accum_trait >= 0.070:
					_vfx_accum_trait = fmod(_vfx_accum_trait, 0.070)
					spawn_vfx.emit("spark", position + Vector2(randf_range(-24.0, 24.0), -50.0), data["colors"]["accent"], "")
			else:
				trait_active_flag = false
				if state == State.JET_DASH or absf(velocity.x) > 230.0:
					trait_value = minf(100.0, trait_value + 25.0 * dt)
				if trait_value >= 100.0:
					trait_timer = 5.0
					trait_active_flag = true
					air_dashes_left = 2
					SfxPlayer.play("rage", 0.05, -6.0, 1.35)
					spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), data["colors"]["accent"], GameState.t("call_overdrive"))
		"mirage":
			if camo_alpha < 0.72:
				trait_value = minf(100.0, trait_value + 88.0 * dt)
			elif state in [State.WALK, State.AIRBORNE] and velocity.x * float(facing) > 40.0:
				trait_value = maxf(0.0, trait_value - 18.0 * dt)
			trait_active_flag = (trait_value >= 75.0)
		"cloud":
			if trait_value < 3.0:
				trait_timer += dt * (1.55 if not grounded else 1.0)
				if trait_timer >= 2.1:
					trait_timer = 0.0
					trait_value = minf(3.0, trait_value + 1.0)
			else:
				trait_timer = 0.0
			trait_active_flag = (trait_value >= 1.0)
		"zephyr":
			if trait_value > 0.0 and grounded and not (state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE]):
				trait_timer -= dt
				if trait_timer <= 0.0:
					trait_value = maxf(0.0, trait_value - 1.0)
					trait_timer = 3.2 if trait_value > 0.0 else 0.0
			trait_active_flag = (trait_value >= 1.0)
		"terra":
			trait_active_flag = (trait_value >= 3.0)
		"blaze":
			if trait_timer > 0.0:
				trait_timer = maxf(0.0, trait_timer - dt)
			elif trait_value > 0.0:
				trait_value = maxf(0.0, trait_value - 14.0 * dt)
			trait_active_flag = (trait_value >= 100.0)
		"aqua":
			if trait_timer > 0.0:
				trait_timer = maxf(0.0, trait_timer - dt)
			trait_active_flag = (trait_value >= 3.0)
		"kraken":
			if boss_phase >= 2:
				trait_value = 100.0
				trait_active_flag = true
			else:
				trait_value = clampf((1.0 - hp / maxf(max_hp, 1.0)) * 200.0, 0.0, 99.0)
				trait_active_flag = false


func _handle_neutral_state(
	dt: float,
	inp: Dictionary,
	opponent: Fighter,
	can_control: bool,
	move_x: float,
	down_held: bool,
	up_just: bool,
	dash_triggered: bool
) -> void:
	var spd: float = float(data["move_speed"]) * move_speed_bonus * (0.62 if ink_slow_timer > 0.0 else 1.0)
	if in_ink_veil:
		spd *= 1.14
	elif in_enemy_veil:
		spd *= 0.90
	if str(data.get("codename", "")) == "zephyr" and trait_value > 0.0:
		spd *= (1.0 + trait_value * 0.08)
	if grounded:
		wall_cling_used = false
		air_flaps_left = int(data.get("air_flaps", 0))
		air_dashes_left = int(data.get("air_dash", 0))
		if down_held or (block_held and absf(move_x) < 0.2):
			state = State.CROUCH_ANCHOR
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 18.0, 0.0, 1.0))
		elif absf(move_x) > 0.1:
			state = State.WALK
			var back_mult: float = 0.82 if (move_x * float(facing) < 0.0) else 1.0
			velocity.x = move_x * spd * back_mult
		else:
			state = State.IDLE
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 16.0, 0.0, 1.0))

		if up_just and can_control:
			velocity.y = -float(data["jump_force"])
			grounded = false
			state = State.AIRBORNE
			squash = Vector2(0.84, 1.22)
			SfxPlayer.play("jet_dash", 0.1, -10.0)
			spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -10.0), Color(0.75, 0.96, 1.0), "")
	else:
		state = State.AIRBORNE
		if absf(move_x) > 0.1:
			velocity.x = lerpf(velocity.x, move_x * spd * 0.92, clampf(dt * 6.0, 0.0, 1.0))
		# Dumbo Octopus mid-air ear-flap hover!
		if up_just and can_control and air_flaps_left > 0:
			air_flaps_left -= 1
			velocity.y = -float(data["jump_force"]) * 0.72
			squash = Vector2(1.18, 0.86)
			SfxPlayer.play("bubble", 0.1, -8.0)
			spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -30.0), data["colors"]["accent"], "")

	# Expressive Taunt (6-arm celebration wave +6 Ink!)
	if grounded and can_control and bool(inp.get("taunt_just", false)):
		state = State.TAUNT
		state_timer = 0.62
		ink = minf(INK_MAX, ink + 6.0)
		SfxPlayer.play("taunt", 0.08, -6.0)
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), data["colors"]["accent"], GameState.t("taunt_call"))
		return

	# Jet Dash (evades and closes gap, frees all 8 arms; Spark can dash in mid-air too!)
	var can_air_dash: bool = (not grounded and air_dashes_left > 0)
	if dash_triggered and dash_cooldown <= 0.0 and can_control and (grounded or can_air_dash):
		if not grounded:
			air_dashes_left -= 1
		bull_rush_hit_done = false
		dash_dir = int(signf(move_x)) if absf(move_x) > 0.1 else facing
		if dash_dir == 0:
			dash_dir = facing
		state = State.JET_DASH
		state_timer = 0.14 if str(data.get("codename", "")) == "titan" else 0.16
		dash_cooldown = 0.55
		invuln_timer = 0.10
		overwhelm_timer = 0.42
		if str(data.get("codename", "")) == "titan":
			super_armor_hits = 1
		squash = Vector2(1.24, 0.82)
		SfxPlayer.play("jet_dash", 0.08, -7.0)
		spawn_vfx.emit("ring", position + Vector2(0.0, -45.0), data["colors"]["accent"], "")
		return

	_apply_physics(dt)

	if can_control:
		_check_attack_inputs(inp, opponent)


func _apply_physics(dt: float, apply_gravity: bool = true) -> void:
	if apply_gravity and not grounded:
		var grav_mult: float = 1.0
		if bool(data.get("can_glide", false)) and velocity.y > 0.0 and glide_held and state == State.AIRBORNE:
			grav_mult = 0.22
			velocity.y = minf(velocity.y, 115.0)
		velocity.y += GRAVITY * grav_mult * dt
	position += velocity * dt

	if position.y >= FLOOR_Y:
		if not grounded:
			grounded = true
			wall_cling_used = false
			squash = Vector2(1.22, 0.80)
			spawn_vfx.emit("land_puff", Vector2(position.x, FLOOR_Y), data["colors"]["accent"], "")
			if state == State.AIRBORNE:
				state = State.IDLE
			elif state == State.ATTACK_RECOVERY and str(current_move.get("tag", "")) in ["air_light", "meteor"]:
				state_timer = minf(state_timer, 0.07)
		position.y = FLOOR_Y
		velocity.y = 0.0
	else:
		grounded = false

	# Wall Bounce! Launching a foe hard into the arena edge bounces them back once per combo
	if (state == State.HITSTUN or state == State.KNOCKDOWN) and not wall_bounce_used:
		if position.x <= LEFT_WALL and velocity.x < -290.0:
			position.x = LEFT_WALL + 2.0
			_trigger_wall_bounce(1.0)
		elif position.x >= RIGHT_WALL and velocity.x > 290.0:
			position.x = RIGHT_WALL - 2.0
			_trigger_wall_bounce(-1.0)

	position.x = clampf(position.x, LEFT_WALL, RIGHT_WALL)


func _trigger_wall_bounce(bounce_dir_x: float) -> void:
	wall_bounce_used = true
	velocity = Vector2(bounce_dir_x * 260.0, -370.0)
	grounded = false
	state = State.HITSTUN
	state_timer = 0.50
	squash = Vector2(0.72, 1.32)
	SfxPlayer.play("wall_bounce", 0.06, -4.0)
	spawn_vfx.emit("ring", position + Vector2(0.0, -56.0), Color("#ffd166"), "")
	spawn_vfx.emit("callout", position + Vector2(bounce_dir_x * 45.0, -135.0), Color("#ffd166"), GameState.t("wall_bounce"))
	wall_bounced.emit(self)


func _capture_input_buffer(inp: Dictionary) -> void:
	var act: String = ""
	if bool(inp.get("super_just", false)) or (light_buf_timer > 0.0 and heavy_buf_timer > 0.0):
		act = "super"
	elif bool(inp.get("ink_act_just", false)):
		act = "ink_act"
	elif bool(inp.get("special_just", false)):
		act = "special"
	elif bool(inp.get("grapple_just", false)):
		act = "grapple"
	elif bool(inp.get("heavy_just", false)):
		act = "heavy"
	elif bool(inp.get("light_just", false)):
		act = "light"
	elif bool(inp.get("dash_just", false)):
		act = "dash"
	elif bool(inp.get("up_just", false)):
		act = "jump"

	if act != "":
		buf_action = act
		buf_timer = 0.13
		buf_down = bool(inp.get("down", false))
		buf_up = bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))
		buf_forward = (float(inp.get("move_x", 0.0)) * float(facing) > 0.45)


func _clear_buffer() -> void:
	buf_action = ""
	buf_timer = 0.0


func _merge_buffered_input(inp: Dictionary) -> Dictionary:
	if buf_timer <= 0.0 or buf_action == "":
		return inp
	var merged: Dictionary = inp.duplicate()
	if buf_forward and absf(float(merged.get("move_x", 0.0))) < 0.2:
		merged["move_x"] = float(facing)
	match buf_action:
		"super": merged["super_just"] = true
		"ink_act": merged["ink_act_just"] = true
		"special":
			merged["special_just"] = true
			if buf_down:
				merged["down"] = true
			if buf_up:
				merged["up_held"] = true
		"grapple": merged["grapple_just"] = true
		"heavy":
			merged["heavy_just"] = true
			if buf_down:
				merged["down"] = true
			if buf_up:
				merged["up_held"] = true
		"light":
			merged["light_just"] = true
			if buf_down:
				merged["down"] = true
		"dash": merged["dash_just"] = true
		"jump": merged["up_just"] = true
	return merged


func _can_trigger_special(inp: Dictionary) -> bool:
	var blaze_free_ex: bool = (str(data.get("codename", "")) == "blaze" and trait_value >= 100.0)
	var is_up_spec: bool = (not bool(inp.get("down", false))) and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false)))
	if is_up_spec and ink >= SPECIAL_COST:
		return true
	if ex_prime_timer > 0.0 and ink >= SPECIAL_COST:
		return true
	if blaze_free_ex:
		return true
	return special_cooldown <= 0.0


func _check_attack_inputs(inp: Dictionary, opponent: Fighter) -> void:
	var chord_super: bool = (light_buf_timer > 0.0 and heavy_buf_timer > 0.0)
	var ink_act: bool = bool(inp.get("ink_act_just", false))
	var super_cmd: bool = bool(inp.get("super_just", false)) or chord_super or (ink_act and ink >= INK_MAX)
	if super_cmd and ink >= INK_MAX:
		light_buf_timer = 0.0
		heavy_buf_timer = 0.0
		_clear_buffer()
		_start_super(opponent)
		return
	if ink_act and ink >= SPECIAL_COST and ink < INK_MAX:
		_clear_buffer()
		ex_prime_timer = 1.8
		SfxPlayer.play("ui_confirm", 0.04, -5.0, 1.35)
		spawn_vfx.emit("ring", position + Vector2(0.0, -54.0), Color("#ffd166"), "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#ffd166"), GameState.t("ex_call"))
		return
	if bool(inp.get("special_just", false)) and _can_trigger_special(inp):
		_clear_buffer()
		_start_special(inp, opponent)
		return
	if bool(inp.get("grapple_just", false)):
		_clear_buffer()
		_start_grapple(inp)
		return
	if bool(inp.get("heavy_just", false)):
		_clear_buffer()
		_start_heavy(inp)
		return
	if bool(inp.get("light_just", false)):
		_clear_buffer()
		_start_light(inp)


func _trigger_ink_surge(_opponent: Fighter) -> void:
	ink = maxf(0.0, ink - 50.0)
	surge_used_this_combo = true
	ink_gain_lock_timer = 1.8
	post_surge_scale = 0.80
	ex_prime_timer = 0.0
	overwhelm_timer = 0.45
	current_move = {}
	cancel_window = false
	light_chain_step = 0
	multi_hits_left = 0
	state = State.IDLE if grounded else State.AIRBORNE
	velocity.x = float(facing) * 420.0
	if not grounded:
		velocity.y = minf(velocity.y, -90.0)
	squash = Vector2(1.26, 0.78)
	surge_triggered.emit(self)
	SfxPlayer.play("super_burst", 0.04, -5.0, 1.32)
	spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#38bdf8"), "")
	spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#38bdf8"), GameState.t("ink_surge_call"))


func _check_cancel_inputs(inp: Dictionary, opponent: Fighter) -> bool:
	var eff: Dictionary = _merge_buffered_input(inp)
	var cur_tag: String = str(current_move.get("tag", ""))
	var is_sup: bool = bool(current_move.get("is_super", false))
	var is_spec: bool = bool(current_move.get("is_special", false)) or cur_tag.begins_with("special_") or cur_tag.begins_with("spec_")
	var ink_act: bool = bool(eff.get("ink_act_just", false))

	# 1. Any hit can cancel into 8-Arm Super or Ink Surge (50 Ink)!
	var chord_super: bool = (light_buf_timer > 0.0 and heavy_buf_timer > 0.0)
	var super_cmd: bool = bool(eff.get("super_just", false)) or chord_super or (ink_act and ink >= INK_MAX and absf(float(eff.get("move_x", 0.0))) < 0.35)
	if super_cmd and ink >= INK_MAX and not is_sup:
		light_buf_timer = 0.0
		heavy_buf_timer = 0.0
		_clear_buffer()
		_start_super(opponent)
		return true
	if ink_act and not is_sup and ink >= 50.0 and not surge_used_this_combo:
		_clear_buffer()
		_trigger_ink_surge(opponent)
		return true

	# 1b. Blaze 6S Rekka step 1 cancels directly into Low (Down+S) or Overhead (S) finisher!
	if cur_tag == "spec_rekka_1" and bool(eff.get("special_just", false)):
		_clear_buffer()
		var rek2: Dictionary = MoveData.build_rekka_2(bool(eff.get("down", false)), float(data["speed_mult"]), float(data["power_mult"]), trait_value >= 60.0)
		_begin_move(rek2)
		return true

	# 2. Anti-Air Jump-Cancel (all fighters) & Zephyr Universal Air-Chase Jump-Cancel!
	var can_jump_chase: bool = (cur_tag in ["anti_air", "mimic_manta"]) or (str(data.get("codename", "")) == "zephyr" and cur_tag in ["light2", "light3", "light4", "air_cutter"])
	if can_jump_chase and grounded and bool(eff.get("up_just", false)):
		_clear_buffer()
		current_move = {}
		cancel_window = false
		velocity.y = -float(data["jump_force"]) * 1.04
		velocity.x = float(facing) * float(data["move_speed"]) * 0.65
		grounded = false
		state = State.AIRBORNE
		squash = Vector2(0.82, 1.24)
		SfxPlayer.play("jet_dash", 0.08, -8.0)
		spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -14.0), data["colors"]["accent"], "")
		return true

	# 2b. Spark Overdrive Dash-Cancel on hit!
	if str(data.get("codename", "")) == "spark" and trait_active_flag and not is_sup and bool(eff.get("dash_just", false)):
		_clear_buffer()
		current_move = {}
		cancel_window = false
		dash_dir = facing
		state = State.JET_DASH
		state_timer = 0.14
		dash_cooldown = 0.0
		invuln_timer = 0.10
		overwhelm_timer = 0.42
		squash = Vector2(1.24, 0.82)
		SfxPlayer.play("jet_dash", 0.08, -7.0, 1.25)
		spawn_vfx.emit("spark", position + Vector2(0.0, -48.0), data["colors"]["accent"], "")
		return true

	# 3. Normals cancel cleanly into Special (Free or EX)!
	if not is_spec and not is_sup and bool(eff.get("special_just", false)) and _can_trigger_special(eff):
		_clear_buffer()
		_start_special(eff, opponent)
		return true

	# 4. Light attacks branch cleanly into 5H / 6H Overhead / 2H Low Sweep!
	if cur_tag in ["light", "light2", "light3", "light4", "light5", "poke", "low", "air_light"] and bool(eff.get("heavy_just", false)):
		_clear_buffer()
		_start_heavy(eff)
		return true

	# 5. Light Target Combo (3-Hit normal, or 5-Hit Rapid Barrage for Spark!)
	var max_chain: int = int(data.get("max_light_chain", 3))
	if grounded and cur_tag in ["light", "poke", "light2", "light3", "light4"] and light_chain_step < max_chain and bool(eff.get("light_just", false)):
		_clear_buffer()
		_start_light(eff)
		return true

	return false


func _start_light(inp: Dictionary) -> void:
	var spd: float = float(data["speed_mult"])
	var pwr: float = float(data["power_mult"])
	var codename: String = str(data["codename"])
	var arms: int = 2 if codename in ["spark", "cloud"] else 1
	if not grounded:
		_begin_move({
			"tag": "air_light",
			"arms_used": 4,
			"startup": 0.075 / spd,
			"active": 0.13,
			"recovery": 0.13 / spd,
			"damage": 50.0 * pwr,
			"reach": 128.0,
			"y_offset": -38.0,
			"height": 78.0,
			"hit_height": HitHeight.OVERHEAD,
			"hitstun": 0.30,
			"blockstun": 0.16,
			"knockback": Vector2(180.0, -110.0),
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif bool(inp.get("down", false)) and light_chain_step == 0:
		var low_reach: float = 168.0 if codename == "aqua" else (160.0 if codename == "terra" else 134.0)
		var low_lunge: float = 210.0 if codename == "spark" else (120.0 if codename == "aqua" else 0.0)
		var low_kb: Vector2 = Vector2(120.0, -330.0) if codename == "zephyr" else Vector2(175.0, 0.0)
		var low_dmg: float = (58.0 if codename == "terra" else 50.0) * pwr
		if codename == "terra":
			floor_decal_requested.emit(position.x + float(facing) * 58.0, "crack", data["colors"]["accent"])
		_begin_move({
			"tag": "low",
			"arms_used": 2,
			"startup": (0.068 if codename == "spark" else 0.09) / spd,
			"active": 0.10,
			"recovery": 0.16 / spd,
			"damage": low_dmg,
			"reach": low_reach,
			"y_offset": -24.0,
			"height": 46.0,
			"hit_height": HitHeight.LOW,
			"starter_scale": 0.84,
			"hitstun": 0.34 if codename == "zephyr" else 0.28,
			"blockstun": 0.16,
			"knockback": low_kb,
			"lunge": low_lunge,
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif float(inp.get("move_x", 0.0)) * float(facing) > 0.45 and light_chain_step == 0:
		light_chain_step = 1
		_begin_move(MoveData.build_6l(codename, spd, pwr))
	elif light_chain_step == 1:
		light_chain_step = 2
		_begin_move({
			"tag": "light2",
			"arms_used": mini(arms + 1, 3),
			"startup": 0.075 / spd,
			"active": 0.09,
			"recovery": 0.15 / spd,
			"damage": 46.0 * pwr,
			"reach": 168.0 if codename == "mirage" else 134.0,
			"y_offset": -56.0,
			"height": 62.0,
			"hitstun": 0.30,
			"blockstun": 0.16,
			"knockback": Vector2(150.0, 0.0),
			"lunge": 115.0,
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})
	elif light_chain_step == 2:
		light_chain_step = 3
		var max_chain: int = int(data.get("max_light_chain", 3))
		var is_finisher: bool = (max_chain <= 3)
		var blaze_hot_finisher: bool = (codename == "blaze" and trait_value >= 60.0)
		_begin_move({
			"tag": "light3",
			"arms_used": 4 if is_finisher else 3,
			"startup": (0.095 if is_finisher else 0.075) / spd,
			"active": 0.11 if is_finisher else 0.10,
			"recovery": (0.21 if is_finisher else 0.14) / spd,
			"damage": ((62.0 if is_finisher else 36.0) * (1.18 if blaze_hot_finisher else 1.0)) * pwr,
			"reach": (178.0 if codename == "mirage" else 144.0) if is_finisher else 138.0,
			"y_offset": -56.0,
			"height": 68.0,
			"hitstun": 0.34,
			"blockstun": 0.17,
			"knockback": Vector2(290.0, -145.0) if is_finisher else Vector2(115.0, 0.0),
			"lunge": 140.0 if is_finisher else 110.0,
			"venom": (codename == "spark" and trait_active_flag),
			"burn": blaze_hot_finisher,
			"ink_gain": 9.0 if is_finisher else 7.0,
			"sfx": "heavy_hit" if is_finisher else "light_hit",
			"heavy": false,
		})
	elif light_chain_step == 3:
		light_chain_step = 4
		var is_finisher4: bool = (int(data.get("max_light_chain", 3)) <= 4)
		var zephyr_launch: bool = (codename == "zephyr")
		_begin_move({
			"tag": "light4",
			"arms_used": 4 if is_finisher4 else 3,
			"startup": (0.085 if is_finisher4 else 0.07) / spd,
			"active": 0.12 if is_finisher4 else 0.10,
			"recovery": (0.20 if is_finisher4 else 0.14) / spd,
			"damage": (58.0 if is_finisher4 else 36.0) * pwr,
			"reach": 150.0 if is_finisher4 else 140.0,
			"y_offset": -56.0,
			"height": 74.0 if is_finisher4 else 68.0,
			"hitstun": 0.42 if zephyr_launch else (0.38 if is_finisher4 else 0.34),
			"blockstun": 0.20 if is_finisher4 else 0.17,
			"knockback": Vector2(180.0, -340.0) if zephyr_launch else (Vector2(300.0, -165.0) if is_finisher4 else Vector2(110.0, 0.0)),
			"lunge": 145.0 if is_finisher4 else 115.0,
			"venom": (codename == "spark" and trait_active_flag),
			"ink_gain": 10.0 if is_finisher4 else 7.0,
			"sfx": "heavy_hit" if is_finisher4 else "light_hit",
			"heavy": false,
		})
	elif light_chain_step == 4:
		light_chain_step = 5
		_begin_move({
			"tag": "light5",
			"arms_used": 4,
			"startup": 0.085 / spd,
			"active": 0.12,
			"recovery": 0.20 / spd,
			"damage": 56.0 * pwr,
			"reach": 152.0,
			"y_offset": -56.0,
			"height": 76.0,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(310.0, -165.0),
			"lunge": 150.0,
			"venom": (codename == "spark" and trait_active_flag),
			"ink_gain": 10.0,
			"sfx": "heavy_hit",
			"heavy": false,
		})
	else:
		light_chain_step = 1
		var is_spark_start: bool = (int(data.get("max_light_chain", 3)) >= 5)
		_begin_move({
			"tag": "light",
			"arms_used": arms,
			"startup": 0.08 / spd,
			"active": 0.09,
			"recovery": 0.14 / spd,
			"damage": (30.0 if is_spark_start else 42.0) * pwr,
			"reach": 128.0,
			"y_offset": -56.0,
			"height": 58.0,
			"hitstun": 0.27,
			"blockstun": 0.15,
			"knockback": Vector2(105.0, 0.0) if is_spark_start else Vector2(145.0, 0.0),
			"ink_gain": 7.0,
			"sfx": "light_hit",
			"heavy": false,
		})


func _start_heavy(inp: Dictionary) -> void:
	var spd: float = float(data["speed_mult"])
	var pwr: float = float(data["power_mult"])
	var codename: String = str(data["codename"])

	if not grounded:
		if codename == "cloud":
			# Cloud fires a 3-Bubble (or Overpressurized 5-Bubble!) Diagonal Aerial Spread!
			var overp_air: bool = (trait_value >= 1.0)
			_begin_move({
				"tag": "special_cast",
				"arms_used": 5,
				"startup": 0.13 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "bubble_spread",
				"cloud_overpressure": overp_air,
				"proj_dmg": (38.0 if overp_air else 43.0) * pwr,
				"ink_gain": 6.0,
				"sfx": "bubble",
				"heavy": true,
			})
			return
		elif codename == "spark":
			# Lightning Diagonal Dive-Kick!
			velocity = Vector2(float(facing) * 430.0, 440.0)
			_begin_move({
				"tag": "meteor",
				"arms_used": 6,
				"startup": 0.10 / spd,
				"active": 0.18,
				"recovery": 0.16 / spd,
				"damage": 86.0 * pwr,
				"reach": 134.0,
				"y_offset": -24.0,
				"height": 84.0,
				"hit_height": HitHeight.OVERHEAD,
				"hitstun": 0.38,
				"blockstun": 0.19,
				"knockback": Vector2(240.0, 260.0),
				"dash_speed": 430.0,
				"venom": true,
				"ink_gain": 11.0,
				"sfx": "clash",
				"heavy": true,
			})
			return
		elif codename == "zephyr":
			# 2-Hit Cyclone Air Slash that pops target UP to keep air combos going!
			_begin_move({
				"tag": "air_cutter",
				"arms_used": 5,
				"startup": 0.10 / spd,
				"active": 0.20,
				"recovery": 0.16 / spd,
				"damage": 56.0 * pwr,
				"multi_hits": 2,
				"hit_interval": 0.09,
				"reach": 152.0,
				"y_offset": -46.0,
				"height": 96.0,
				"hit_height": HitHeight.OVERHEAD,
				"hitstun": 0.40,
				"blockstun": 0.18,
				"knockback": Vector2(140.0, -290.0),
				"ink_gain": 10.0,
				"sfx": "whiff",
				"heavy": true,
			})
			return
		_begin_move({
			"tag": "meteor",
			"arms_used": 6,
			"startup": 0.15 / spd,
			"active": 0.16,
			"recovery": 0.18 / spd,
			"damage": 98.0 * pwr,
			"reach": 132.0,
			"y_offset": -18.0,
			"height": 86.0,
			"hit_height": HitHeight.OVERHEAD,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(220.0, 320.0),
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"knockdown": true,
		})
		return

	if bool(inp.get("up_held", false)) or bool(inp.get("up_just", false)):
		invuln_timer = 0.14
		var is_manta: bool = (codename == "mirage")
		_begin_move({
			"tag": "mimic_manta" if is_manta else "anti_air",
			"arms_used": 6 if is_manta else 4,
			"startup": 0.12 / spd,
			"active": 0.14,
			"recovery": 0.26 / spd,
			"damage": 92.0 * pwr,
			"reach": 148.0 if is_manta else 116.0,
			"y_offset": -112.0,
			"height": 120.0 if is_manta else 112.0,
			"hitstun": 0.42,
			"blockstun": 0.22,
			"knockback": Vector2(160.0, -490.0),
			"ink_gain": 11.0,
			"sfx": "heavy_hit",
			"heavy": true,
		})
		return

	if bool(inp.get("down", false)):
		_begin_move(MoveData.build_2h(codename, spd, pwr))
		return

	if float(inp.get("move_x", 0.0)) * float(facing) > 0.45:
		_begin_move(MoveData.build_6h(codename, spd, pwr))
		return

	# Cloud (Dumbo) Ground Heavy shoots a pressurized Hydro Bubble Cannon (or 2 bubbles with Orb!)
	if codename == "cloud":
		var overp_g: bool = (trait_value >= 1.0)
		_begin_move({
			"tag": "special_cast",
			"arms_used": 4,
			"startup": 0.19 / spd,
			"active": 0.10,
			"recovery": 0.26 / spd,
			"damage": 0.0,
			"spawn_proj": "bubble",
			"cloud_overpressure": overp_g,
			"proj_dmg": (74.0 if overp_g else 94.0) * pwr,
			"ink_gain": 6.0,
			"sfx": "bubble",
			"heavy": true,
		})
		return

	# Titan Ground Heavy: Pure armored high-power melee ground slam (100% Tidal Might = Guard Crush!)
	if codename == "titan":
		var tidal_crush: bool = (trait_value >= 100.0)
		super_armor_hits = 1
		_begin_move({
			"tag": "titan_slam",
			"arms_used": 4,
			"startup": 0.21 / spd,
			"active": 0.14,
			"recovery": 0.27 / spd,
			"damage": (136.0 if tidal_crush else 104.0) * pwr,
			"reach": 164.0 if tidal_crush else 152.0,
			"y_offset": -44.0,
			"height": 84.0,
			"hitstun": 0.44,
			"blockstun": 0.22,
			"knockback": Vector2(360.0 if tidal_crush else 325.0, -210.0 if tidal_crush else -185.0),
			"guard_crush": tidal_crush,
			"consume_trait": "titan_crush" if tidal_crush else "",
			"ink_gain": 12.0,
			"sfx": "wall_bounce",
			"heavy": true,
			"knockdown": true,
			"lunge": 145.0,
		})
		return

	# Mirage Ground Heavy: Sea-Snake Whip with huge floor reach & trip!
	if codename == "mirage":
		_begin_move({
			"tag": "mimic_snake",
			"arms_used": 3,
			"startup": 0.18 / spd,
			"active": 0.14,
			"recovery": 0.26 / spd,
			"damage": 100.0 * pwr,
			"reach": 184.0,
			"y_offset": -24.0,
			"height": 58.0,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(280.0, -135.0),
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"knockdown": true,
			"lunge": 140.0,
		})
		return

	# Zephyr (Air) Heavy: Wide sweeping Gale Cutter wind slash
	if codename == "zephyr":
		_begin_move({
			"tag": "air_cutter",
			"arms_used": 4,
			"startup": 0.14 / spd,
			"active": 0.13,
			"recovery": 0.22 / spd,
			"damage": 94.0 * pwr,
			"reach": 168.0,
			"y_offset": -56.0,
			"height": 84.0,
			"hitstun": 0.36,
			"blockstun": 0.19,
			"knockback": Vector2(290.0, -170.0),
			"ink_gain": 11.0,
			"sfx": "whiff",
			"heavy": true,
			"lunge": 160.0,
		})
		return

	# Terra (Earth) Heavy: Armored Boulder Smash + seafloor crack (3 Shards = Emerald Shatter bonus spire!)
	if codename == "terra":
		super_armor_hits = 1
		var do_shatter: bool = (trait_value >= 3.0)
		_begin_move({
			"tag": "earth_boulder",
			"arms_used": 4,
			"startup": 0.21 / spd,
			"active": 0.14,
			"recovery": 0.28 / spd,
			"damage": (126.0 if do_shatter else 106.0) * pwr,
			"reach": 156.0 if do_shatter else 150.0,
			"y_offset": -46.0,
			"height": 80.0,
			"terra_shatter": do_shatter,
			"hitstun": 0.42,
			"blockstun": 0.22,
			"knockback": Vector2(330.0, -210.0 if do_shatter else -190.0),
			"ink_gain": 12.0,
			"sfx": "wall_bounce",
			"heavy": true,
			"knockdown": true,
			"lunge": 125.0,
		})
		return

	# Blaze (Fire) Heavy: Flame Whip that inflicts Burn DoT! (Hot 60%+ Heat = +18% dmg!)
	if codename == "blaze":
		var hot_whip: bool = (trait_value >= 60.0)
		_begin_move({
			"tag": "fire_whip",
			"arms_used": 4,
			"startup": 0.17 / spd,
			"active": 0.14,
			"recovery": 0.24 / spd,
			"damage": (104.0 if hot_whip else 92.0) * pwr,
			"reach": 164.0,
			"y_offset": -52.0,
			"height": 76.0,
			"hitstun": 0.38,
			"blockstun": 0.20,
			"knockback": Vector2(300.0, -155.0),
			"burn": true,
			"ink_gain": 12.0,
			"sfx": "heavy_hit",
			"heavy": true,
			"lunge": 155.0,
		})
		return

	# Aqua (Water) Heavy: Long-reach fluid Hydro Lash sweep (3 Flow = Tsunami Surge + Heal!)
	if codename == "aqua":
		var ts_surge: bool = (trait_value >= 3.0)
		_begin_move({
			"tag": "water_lash",
			"arms_used": 4,
			"startup": 0.17 / spd,
			"active": 0.15,
			"recovery": 0.24 / spd,
			"damage": (122.0 if ts_surge else 100.0) * pwr,
			"reach": 192.0 if ts_surge else 178.0,
			"y_offset": -38.0,
			"height": 72.0,
			"aqua_tsunami": ts_surge,
			"hitstun": 0.40,
			"blockstun": 0.20,
			"knockback": Vector2(310.0, -160.0),
			"ink_gain": 12.0,
			"sfx": "bubble",
			"heavy": true,
			"knockdown": true,
			"lunge": 145.0,
		})
		return

	# Spark Ground Heavy: Venom Whip
	_begin_move({
		"tag": "heavy",
		"arms_used": 3,
		"startup": 0.19 / spd,
		"active": 0.12,
		"recovery": 0.26 / spd,
		"damage": 98.0 * pwr,
		"reach": 150.0,
		"y_offset": -48.0,
		"height": 74.0,
		"hitstun": 0.38,
		"blockstun": 0.22,
		"knockback": Vector2(330.0, -150.0),
		"ink_gain": 12.0,
		"sfx": "heavy_hit",
		"heavy": true,
		"venom": true,
		"knockdown": false,
		"lunge": 185.0,
	})


func _start_grapple(inp: Dictionary = {}) -> void:
	var spd: float = float(data["speed_mult"])
	var pwr: float = float(data["power_mult"])
	var codename: String = str(data.get("codename", ""))
	var mx: float = float(inp.get("move_x", 0.0))
	if mx * float(facing) < -0.45:
		throw_dir_choice = -1
	elif bool(inp.get("down", false)):
		throw_dir_choice = 2
	else:
		throw_dir_choice = 0
	if not grounded:
		_begin_move(MoveData.build_air_throw(spd, pwr))
		return
	var g_reach: float = 106.0 * float(data.get("grapple_reach", 1.0))
	var g_dmg: float = 112.0 * pwr
	var g_titan_crush: bool = false
	if codename == "titan":
		super_armor_hits = 1
		g_dmg = 134.0 * pwr
		if trait_value >= 100.0:
			g_titan_crush = true
			g_dmg *= 1.24
	_begin_move({
		"tag": "grapple",
		"arms_used": 3,
		"startup": (0.10 if codename == "titan" else 0.11) / spd,
		"active": 0.10,
		"recovery": 0.30 / spd,
		"damage": g_dmg,
		"reach": g_reach,
		"y_offset": -54.0,
		"height": 76.0,
		"is_grapple": true,
		"starter_scale": 0.84,
		"consume_trait": "titan_crush" if g_titan_crush else "",
		"ink_gain": 10.0,
		"sfx": "grapple",
		"heavy": true,
	})


var _pending_spec_mode: int = 0 # 0=normal, 1=free special, 2=EX special

func _start_special(inp: Dictionary, opponent: Fighter) -> void:
	var spd: float = float(data["speed_mult"])
	var pwr: float = float(data["power_mult"])
	var codename: String = str(data["codename"])
	var is_down_spec: bool = bool(inp.get("down", false))
	var is_up_spec: bool = (not is_down_spec) and (bool(inp.get("up_held", false)) or bool(inp.get("up_just", false)))
	if is_up_spec and ink >= SPECIAL_COST:
		ink = maxf(0.0, ink - SPECIAL_COST)
		_pending_spec_mode = 0
		ink_veil_requested.emit(self)
		SfxPlayer.play("ink_splat", 0.05, -4.0, 1.05)
		spawn_vfx.emit("ink_burst", position + Vector2(0.0, -56.0), data["colors"]["ink"], "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), data["colors"]["accent"], GameState.t("ink_veil_call"))
		_begin_move({
			"tag": "ink_veil",
			"arms_used": 4,
			"startup": 0.08,
			"active": 0.04,
			"recovery": 0.12,
			"damage": 0.0,
			"reach": 0.0,
			"spec_cd": 0.45,
			"is_special": true,
			"no_hitbox": true,
		})
		return
	var blaze_ex: bool = (codename == "blaze" and trait_value >= 100.0)
	var is_ex: bool = (ex_prime_timer > 0.0 and ink >= SPECIAL_COST) or blaze_ex
	if ex_prime_timer > 0.0 and ink >= SPECIAL_COST:
		ex_prime_timer = 0.0
		if not blaze_ex:
			ink = maxf(0.0, ink - SPECIAL_COST)
		spawn_vfx.emit("super_ring", position + Vector2(0.0, -54.0), Color("#ffd166"), "")
		SfxPlayer.play("rage", 0.05, -7.0, 1.25)

	# Airborne Special (Air S) for all fighters!
	if not grounded:
		_pending_spec_mode = 0
		_begin_move(MoveData.build_air_s(codename, spd, pwr, is_ex))
		return

	# Forward + Special (6S) for all fighters!
	if not is_down_spec and float(inp.get("move_x", 0.0)) * float(facing) > 0.45:
		_pending_spec_mode = 0
		_begin_move(MoveData.build_6s(codename, spd, pwr, is_ex, trait_value))
		return

	_pending_spec_mode = 2 if is_ex else 1

	if is_down_spec:
		# Synchronized Down+Special: Tactical / Mobility / Close-Range Signature Move for ALL 8 fighters!
		match codename:
			"titan":
				# Armored Tidal Pull: long 4-arm yank toward Titan! (100% Tidal Might = extra shock dmg + stun)
				var t_full: bool = (trait_value >= 100.0)
				super_armor_hits = 1
				_begin_move({
					"tag": "special_pull",
					"arms_used": 4,
					"startup": 0.16 / spd,
					"active": 0.16,
					"recovery": 0.28 / spd,
					"damage": (108.0 if t_full else 82.0) * pwr,
					"reach": 245.0 if t_full else 225.0,
					"y_offset": -54.0,
					"height": 76.0,
					"hitstun": 0.56 if t_full else 0.48,
					"blockstun": 0.24,
					"knockback": Vector2(-360.0, -100.0),
					"guard_crush": t_full,
					"consume_trait": "titan_crush" if t_full else "",
					"pull_in": true,
					"ink_gain": 0.0,
					"sfx": "grapple",
					"heavy": true,
					"is_special": true,
				})
				return
			"spark":
				# Shock Dash: high-speed electrified rush with 6 trailing arms!
				_begin_move({
					"tag": "special_dash",
					"arms_used": 6,
					"startup": 0.10 / spd,
					"active": 0.24,
					"recovery": 0.22 / spd,
					"damage": 84.0 * pwr,
					"reach": 96.0,
					"y_offset": -52.0,
					"height": 78.0,
					"hitstun": 0.36,
					"blockstun": 0.20,
					"knockback": Vector2(280.0, -160.0),
					"dash_speed": 760.0,
					"venom": true,
					"ink_gain": 0.0,
					"blaze_ex_consume": blaze_ex,
					"sfx": "heavy_hit",
					"heavy": true,
					"is_special": true,
				})
				return
			"mirage":
				# Ink Mirage: puff decoy and blink behind opponent (or retreat if holding Back)
				var hold_back: bool = float(inp.get("move_x", 0.0)) * float(facing) < -0.5
				var target_x: float = position.x - float(facing) * 210.0
				if not hold_back and opponent != null:
					target_x = opponent.position.x + float(facing) * 115.0
				invuln_timer = 0.20
				_begin_move({
					"tag": "special_blink",
					"arms_used": 4,
					"startup": 0.12 / spd,
					"active": 0.13,
					"recovery": 0.20 / spd,
					"damage": 68.0 * pwr,
					"reach": 124.0,
					"y_offset": -54.0,
					"height": 84.0,
					"centered": true,
					"hitstun": 0.36,
					"blockstun": 0.18,
					"knockback": Vector2(210.0, -120.0),
					"blink_x": clampf(target_x, LEFT_WALL + 20.0, RIGHT_WALL - 20.0),
					"ink_gain": 0.0,
					"sfx": "ink_splat",
					"heavy": true,
					"is_special": true,
				})
				return
			"cloud":
				# Hydro Geyser: erupts under opponent's area (Overpressure Orb = Twin Geysers!)
				var gx: float = clampf(opponent.position.x if opponent != null else (position.x + float(facing) * 200.0), position.x - 360.0, position.x + 360.0)
				gx = clampf(gx, LEFT_WALL + 20.0, RIGHT_WALL - 20.0)
				var overp_gy: bool = (trait_value >= 1.0)
				_begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.14 / spd,
					"active": 0.14,
					"recovery": 0.22 / spd,
					"damage": 0.0,
					"spawn_proj": "geyser",
					"geyser_x": gx,
					"cloud_overpressure": overp_gy,
					"proj_dmg": (68.0 if overp_gy else 86.0) * pwr,
					"ink_gain": 0.0,
					"sfx": "bubble",
					"heavy": true,
					"is_special": true,
				})
				return
			"zephyr":
				# Rising Updraft: invincible sky-high cyclone leap!
				invuln_timer = 0.22
				air_dashes_left = 1
				_begin_move({
					"tag": "special_updraft",
					"arms_used": 6,
					"startup": 0.09 / spd,
					"active": 0.24,
					"recovery": 0.22 / spd,
					"damage": 94.0 * pwr,
					"reach": 134.0,
					"y_offset": -64.0,
					"height": 124.0,
					"centered": true,
					"rise_vel": -610.0,
					"dash_speed": 220.0,
					"hitstun": 0.44,
					"blockstun": 0.18,
					"knockback": Vector2(180.0, -470.0),
					"ink_gain": 0.0,
					"sfx": "jet_dash",
					"heavy": true,
					"is_special": true,
				})
				return
			"terra":
				# Erupting Crystal Spire under opponent area (armor only on EX!)
				var shat_sp: bool = (trait_value >= 3.0)
				var sx: float = clampf(opponent.position.x if opponent != null else (position.x + float(facing) * 190.0), position.x - 320.0, position.x + 320.0)
				sx = clampf(sx, LEFT_WALL + 20.0, RIGHT_WALL - 20.0)
				floor_decal_requested.emit(sx, "crack", Color("#10b981"))
				_begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.15 / spd,
					"active": 0.14,
					"recovery": 0.24 / spd,
					"damage": 0.0,
					"spawn_proj": "earth_spire",
					"spire_x": sx,
					"terra_shatter": shat_sp,
					"grant_armor": 1 if is_ex else 0,
					"proj_dmg": (104.0 if shat_sp else 88.0) * pwr,
					"ink_gain": 0.0,
					"sfx": "wall_bounce",
					"heavy": true,
					"is_special": true,
				})
				return
			"blaze":
				# Invincible Dragon Flame Uppercut! (100% Heat = 3-Hit EX Dragon Inferno!)
				invuln_timer = 0.24 if blaze_ex else 0.22
				var hot_up: bool = (trait_value >= 60.0) or blaze_ex
				_begin_move({
					"tag": "fire_upper",
					"arms_used": 6 if blaze_ex else 5,
					"startup": (0.075 if blaze_ex else 0.09) / spd,
					"active": 0.30 if blaze_ex else 0.26,
					"recovery": 0.26 / spd,
					"damage": (52.0 if blaze_ex else (56.0 if hot_up else 48.0)) * pwr,
					"multi_hits": 3 if blaze_ex else 2,
					"hit_interval": 0.085,
					"reach": 136.0 if blaze_ex else 124.0,
					"y_offset": -84.0,
					"height": 130.0 if blaze_ex else 124.0,
					"rise_vel": -590.0 if blaze_ex else -530.0,
					"dash_speed": 240.0 if blaze_ex else 210.0,
					"hitstun": 0.48 if blaze_ex else 0.44,
					"blockstun": 0.22 if blaze_ex else 0.20,
					"knockback": Vector2(240.0, -510.0) if blaze_ex else Vector2(210.0, -450.0),
					"burn": true,
					"ink_gain": 0.0,
					"blaze_ex_consume": blaze_ex,
					"sfx": "heavy_hit",
					"heavy": true,
					"is_special": true,
				})
				return
			"aqua":
				# Low Hydro-Jet Slide (ducks projectiles, sweeps feet!)
				_begin_move({
					"tag": "water_slide",
					"arms_used": 4,
					"startup": 0.10 / spd,
					"active": 0.26,
					"recovery": 0.22 / spd,
					"damage": 84.0 * pwr,
					"reach": 116.0,
					"y_offset": -24.0,
					"height": 54.0,
					"dash_speed": 690.0,
					"hitstun": 0.36,
					"blockstun": 0.18,
					"knockback": Vector2(260.0, -210.0),
					"knockdown": true,
					"ink_gain": 0.0,
					"sfx": "jet_dash",
					"heavy": true,
					"is_special": true,
				})
				return
			"kraken":
				# Telegraphed Rising Abyssal Floor Tentacles!
				var tx: float = opponent.position.x if opponent != null else (position.x + float(facing) * 240.0)
				_begin_move({
					"tag": "special_cast",
					"arms_used": 5,
					"startup": 0.18 / spd,
					"active": 0.14,
					"recovery": 0.32 / spd,
					"damage": 0.0,
					"spawn_proj": "abyss_tentacle",
					"tentacle_x": clampf(tx, LEFT_WALL + 40.0, RIGHT_WALL - 40.0),
					"tentacle_count": 3 if boss_phase >= 2 else (1 if ai_difficulty_level == GameState.AIDifficulty.EASY else 2),
					"proj_dmg": 78.0 * pwr,
					"ink_gain": 0.0,
					"sfx": "grapple",
					"heavy": true,
					"is_special": true,
				})
				return

	# Synchronized Neutral Special: ALWAYS Ranged / Projectile Shot across ALL 8 octopuses!
	if not is_ex and free_proj_active:
		_pending_spec_mode = 0
		_begin_move(MoveData.build_6s(codename, spd, pwr, false, trait_value))
		return
	match codename:
		"titan":
			# Seismic Shockwave projectile along seafloor (Armor on EX!)
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.17 / spd,
				"active": 0.12,
				"recovery": 0.24 / spd,
				"damage": 0.0,
				"spawn_proj": "shockwave",
				"grant_armor": 1 if is_ex else 0,
				"proj_dmg": 84.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "wall_bounce",
				"heavy": true,
				"is_special": true,
			})
		"spark":
			# Volt Orb: electrified cyan projectile that shocks & adds Venom!
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.12 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "volt_mine",
				"proj_dmg": 78.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "clash",
				"heavy": true,
				"is_special": true,
			})
		"mirage":
			# Shadow Ink Blade: fast spinning shuriken projectile across arena!
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.11 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "ink_blade",
				"proj_dmg": 76.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "whiff",
				"heavy": true,
				"is_special": true,
			})
		"cloud":
			# Ink Cloud Barrage: spawns drifting slowing dark ink cloud
			_begin_move({
				"tag": "special_cast",
				"arms_used": 3,
				"startup": 0.14 / spd,
				"active": 0.12,
				"recovery": 0.22 / spd,
				"damage": 0.0,
				"spawn_proj": "ink_cloud",
				"proj_dmg": 70.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "ink_splat",
				"heavy": true,
				"is_special": true,
			})
		"zephyr":
			# Tornado Spiral: launches lifting vertical cyclone!
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.13 / spd,
				"active": 0.12,
				"recovery": 0.20 / spd,
				"damage": 0.0,
				"spawn_proj": "tornado",
				"proj_dmg": 88.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "jet_dash",
				"heavy": true,
				"is_special": true,
			})
		"terra":
			# Rolling Boulder throw (Armor on EX! 3 Shards = Emerald Shatter bonus spire!)
			var shat_bd: bool = (trait_value >= 3.0)
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.18 / spd,
				"active": 0.12,
				"recovery": 0.24 / spd,
				"damage": 0.0,
				"spawn_proj": "boulder",
				"terra_shatter": shat_bd,
				"grant_armor": 1 if is_ex else 0,
				"proj_dmg": (100.0 if shat_bd else 84.0) * pwr,
				"ink_gain": 0.0,
				"sfx": "wall_bounce",
				"heavy": true,
				"is_special": true,
			})
		"blaze":
			# Magma Fireball that inflicts Burn (100% Heat = Twin Piercing EX Magma Blast!)
			var hot_fb: bool = (trait_value >= 60.0) or blaze_ex
			_begin_move({
				"tag": "special_cast",
				"arms_used": 5 if blaze_ex else 4,
				"startup": (0.12 if blaze_ex else 0.14) / spd,
				"active": 0.12,
				"recovery": 0.21 / spd,
				"damage": 0.0,
				"spawn_proj": "fireball",
				"ex_shot": blaze_ex,
				"blaze_ex_consume": blaze_ex,
				"proj_dmg": (90.0 if blaze_ex else (84.0 if hot_fb else 74.0)) * pwr,
				"ink_gain": 0.0,
				"sfx": "heavy_hit",
				"heavy": true,
				"is_special": true,
			})
		"aqua":
			# 2-Hit Cresting Tidal Wave (3 Flow = Tsunami Surge + Heal!)
			var ts_sp: bool = (trait_value >= 3.0)
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.15 / spd,
				"active": 0.12,
				"recovery": 0.22 / spd,
				"damage": 0.0,
				"spawn_proj": "tidal_wave",
				"aqua_tsunami": ts_sp,
				"proj_dmg": (58.0 if ts_sp else 48.0) * pwr,
				"ink_gain": 0.0,
				"sfx": "bubble",
				"heavy": true,
				"is_special": true,
			})
		"kraken":
			# Undulating Void Orbs (2 in Phase 1, 3 fan burst in Phase 2!)
			_begin_move({
				"tag": "special_cast",
				"arms_used": 4,
				"startup": 0.18 / spd,
				"active": 0.14,
				"recovery": 0.28 / spd,
				"damage": 0.0,
				"spawn_proj": "void_orb",
				"orb_count": 3 if boss_phase >= 2 else 2,
				"proj_dmg": 56.0 * pwr,
				"ink_gain": 0.0,
				"sfx": "ink_splat",
				"heavy": true,
				"is_special": true,
			})


func _start_super(_opponent: Fighter) -> void:
	ink = 0.0
	invuln_timer = 0.34
	stat_supers += 1
	super_triggered.emit(self)
	SfxPlayer.play("super_burst", 0.03, -4.0)
	spawn_vfx.emit("callout", position + Vector2(0.0, -145.0), Color("#ffd700"), GameState.t("super_call"))
	spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), data["colors"]["accent"], "")

	var pwr: float = float(data["power_mult"])
	var codename: String = str(data["codename"])
	match codename:
		"titan":
			_begin_move({
				"tag": "super_vortex",
				"arms_used": 8,
				"startup": 0.22,
				"active": 0.44,
				"recovery": 0.32,
				"damage": 80.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 175.0,
				"y_offset": -64.0,
				"height": 140.0,
				"centered": true,
				"hitstun": 0.46,
				"blockstun": 0.24,
				"knockback": Vector2(400.0, -260.0),
				"dash_speed": 260.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"spark":
			_begin_move({
				"tag": "super_blitz",
				"arms_used": 8,
				"startup": 0.16,
				"active": 0.46,
				"recovery": 0.28,
				"damage": 48.0 * pwr,
				"multi_hits": 5,
				"hit_interval": 0.085,
				"reach": 178.0,
				"y_offset": -56.0,
				"height": 100.0,
				"hitstun": 0.42,
				"blockstun": 0.20,
				"knockback": Vector2(360.0, -210.0),
				"dash_speed": 420.0,
				"venom": true,
				"knockdown": true,
				"is_super": true,
				"sfx": "light_hit",
				"heavy": true,
			})
		"mirage":
			_begin_move({
				"tag": "super_sweep",
				"arms_used": 8,
				"startup": 0.20,
				"active": 0.42,
				"recovery": 0.30,
				"damage": 82.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 250.0,
				"y_offset": -58.0,
				"height": 124.0,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(390.0, -230.0),
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"cloud":
			velocity.y = -320.0
			grounded = false
			_begin_move({
				"tag": "super_nova",
				"arms_used": 8,
				"startup": 0.24,
				"active": 0.30,
				"recovery": 0.30,
				"damage": 0.0,
				"spawn_proj": "super_wave",
				"proj_dmg": 84.0 * pwr,
				"is_super": true,
				"sfx": "super_burst",
				"heavy": true,
			})
		"zephyr":
			_begin_move({
				"tag": "super_hurricane",
				"arms_used": 8,
				"startup": 0.17,
				"active": 0.48,
				"recovery": 0.28,
				"damage": 48.0 * pwr,
				"multi_hits": 5,
				"hit_interval": 0.085,
				"reach": 195.0,
				"y_offset": -70.0,
				"height": 144.0,
				"centered": true,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(360.0, -320.0),
				"dash_speed": 340.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "jet_dash",
				"heavy": true,
			})
		"terra":
			super_armor_hits = 2
			floor_decal_requested.emit(position.x, "crack", Color("#10b981"))
			_begin_move({
				"tag": "super_vortex",
				"arms_used": 8,
				"startup": 0.22,
				"active": 0.44,
				"recovery": 0.30,
				"damage": 76.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 182.0,
				"y_offset": -58.0,
				"height": 130.0,
				"centered": true,
				"spawn_proj": "double_shockwave",
				"proj_dmg": 55.0 * pwr,
				"hitstun": 0.46,
				"blockstun": 0.24,
				"knockback": Vector2(390.0, -280.0),
				"knockdown": true,
				"is_super": true,
				"sfx": "wall_bounce",
				"heavy": true,
			})
		"blaze":
			_begin_move({
				"tag": "super_inferno",
				"arms_used": 8,
				"startup": 0.18,
				"active": 0.46,
				"recovery": 0.28,
				"damage": 62.0 * pwr,
				"multi_hits": 4,
				"hit_interval": 0.10,
				"reach": 190.0,
				"y_offset": -60.0,
				"height": 124.0,
				"hitstun": 0.44,
				"blockstun": 0.22,
				"knockback": Vector2(380.0, -250.0),
				"dash_speed": 380.0,
				"burn": true,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})
		"aqua":
			_begin_move({
				"tag": "super_nova",
				"arms_used": 8,
				"startup": 0.20,
				"active": 0.30,
				"recovery": 0.28,
				"damage": 0.0,
				"spawn_proj": "super_wave",
				"proj_dmg": 88.0 * pwr,
				"is_super": true,
				"sfx": "super_burst",
				"heavy": true,
			})
		"kraken":
			var tgt_x: float = _opponent.position.x if _opponent != null else (position.x + float(facing) * 260.0)
			_begin_move({
				"tag": "super_abyss",
				"arms_used": 8,
				"startup": 0.26,
				"active": 0.46,
				"recovery": 0.36,
				"damage": 66.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 192.0,
				"y_offset": -64.0,
				"height": 144.0,
				"centered": true,
				"spawn_proj": "abyss_tentacle",
				"tentacle_x": clampf(tgt_x, LEFT_WALL + 40.0, RIGHT_WALL - 40.0),
				"tentacle_count": 3 if boss_phase >= 2 else 2,
				"proj_dmg": 62.0 * pwr,
				"hitstun": 0.48,
				"blockstun": 0.26,
				"knockback": Vector2(410.0, -280.0),
				"dash_speed": 260.0,
				"knockdown": true,
				"is_super": true,
				"sfx": "heavy_hit",
				"heavy": true,
			})


func _begin_move(move_dict: Dictionary) -> void:
	var m: Dictionary = move_dict.duplicate()
	var spec_mode: int = _pending_spec_mode
	_pending_spec_mode = 0
	if spec_mode == 1:
		m["is_free_special"] = true
		m["is_ex_special"] = false
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * 0.82
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * 0.82
		m["ink_gain"] = 4.0
		if not m.has("spec_cd"):
			m["spec_cd"] = 1.35 if str(m.get("spawn_proj", "")) != "" else 0.90
	elif spec_mode == 2:
		m["is_free_special"] = false
		m["is_ex_special"] = true
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * 1.18
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * 1.18
		m["ink_gain"] = 0.0
		m["ex_shot"] = true
		m["spec_cd"] = 0.25

	if int(m.get("grant_armor", 0)) > 0:
		super_armor_hits = maxi(super_armor_hits, int(m["grant_armor"]))

	# Entangle Soft Friction: 2 tied arms add +3 frames (+0.05s) to heavy 4+ arm startups without ever locking buttons!
	if entangled_arms >= 2 and int(m.get("arms_used", 1)) >= 4:
		m["startup"] = float(m.get("startup", 0.12)) + 0.05

	# 8-Arm Overwhelm: attacking straight from Jet Dash / Wall-Leap / Ink Surge boosts reach (+10%) & wall knockback (+15%)!
	if overwhelm_timer > 0.0 and float(m.get("damage", 0.0)) > 0.0:
		overwhelm_timer = 0.0
		m["overwhelm_boost"] = true
		if float(m.get("reach", 0.0)) > 0.0:
			m["reach"] = float(m["reach"]) * 1.10
		if m.has("knockback"):
			var okb: Vector2 = m["knockback"]
			m["knockback"] = Vector2(okb.x * 1.15, okb.y)
		spawn_vfx.emit("bubble_pop", position + Vector2(float(facing) * 24.0, -56.0), Color("#38bdf8"), "")

	if bool(m.get("is_special", false)):
		special_cooldown = float(m.get("spec_cd", 0.90))
		special_cooldown_max = maxf(0.1, special_cooldown)

	var h_type: int = int(m.get("hit_height", HitHeight.MID))
	if h_type == HitHeight.OVERHEAD:
		spawn_vfx.emit("overhead_flash", position + Vector2(float(facing) * 18.0, -96.0), Color("#fbbf24"), "")
		SfxPlayer.play("ui_move", 0.05, -6.0, 1.45)
	elif h_type == HitHeight.LOW:
		spawn_vfx.emit("low_flash", position + Vector2(float(facing) * 28.0, -14.0), Color("#38bdf8"), "")

	var codename: String = str(data.get("codename", ""))
	if bool(m.get("is_super", false)) and super_heal_pct > 0.0:
		var heal_amt: float = max_hp * super_heal_pct
		hp = minf(max_hp, hp + heal_amt)
		spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -56.0), Color("#4ade80"), "")
	var dmg_mult: float = dmg_deal_mult * (1.18 if rage_active else 1.0)
	if is_boss and boss_phase >= 2:
		dmg_mult *= 1.08
	if combo_bonus_mult > 0.0 and combo_hits > 0:
		dmg_mult *= (1.0 + minf(0.30, float(combo_hits) * combo_bonus_mult))
	if not grounded and str(m.get("tag", "")) in ["air_light", "meteor", "air_cutter"]:
		dmg_mult *= 1.15
		if codename == "zephyr" and trait_value > 0.0:
			dmg_mult *= (1.0 + trait_value * 0.10)
	if codename == "mirage" and trait_value >= 75.0 and float(m.get("damage", 0.0)) > 0.0:
		dmg_mult *= 1.28
		m["ink_debuff"] = true
		m["mirage_ambush"] = true
	if dmg_mult != 1.0:
		if float(m.get("damage", 0.0)) > 0.0:
			m["damage"] = float(m["damage"]) * dmg_mult
		if float(m.get("proj_dmg", 0.0)) > 0.0:
			m["proj_dmg"] = float(m["proj_dmg"]) * dmg_mult
	current_move = m
	cancel_window = false
	multi_hits_left = int(m.get("multi_hits", 1))
	multi_hit_timer = 0.0
	state = State.ATTACK_STARTUP
	state_timer = float(m["startup"])
	squash = Vector2(0.91, 1.11)
	if grounded:
		velocity.x *= 0.25
	SfxPlayer.play("whiff", 0.12, -11.0)


func _enter_attack_active(opponent: Fighter) -> void:
	state = State.ATTACK_ACTIVE
	state_timer = float(current_move["active"])
	squash = Vector2(1.18, 0.86)

	var rise_v: float = float(current_move.get("rise_vel", 0.0))
	if rise_v != 0.0:
		velocity.y = rise_v
		grounded = false

	# Forward lunge for heavy strikes
	var lunge: float = float(current_move.get("lunge", 0.0))
	if lunge > 0.0 and grounded:
		velocity.x = float(facing) * lunge

	if str(current_move.get("tag", "")) in ["titan_slam", "earth_boulder"]:
		floor_decal_requested.emit(position.x + float(facing) * 65.0, "crack", data["colors"]["accent"])
	elif str(current_move.get("tag", "")) in ["fire_upper", "super_inferno", "fire_whip"]:
		spawn_vfx.emit("rage_flame", position + Vector2(float(facing) * 42.0, -64.0), Color("#fb923c"), "")

	if str(current_move.get("consume_trait", "")) == "titan_crush":
		trait_value = 0.0
		trait_active_flag = false
		spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#fbbf24"), GameState.t("call_crush"))
	if bool(current_move.get("mirage_ambush", false)):
		trait_value = 0.0
		trait_active_flag = false
		flash_timer = 0.10
		flash_color = Color("#2ec4b6")
		spawn_vfx.emit("ink_burst", position + Vector2(0.0, -54.0), Color("#2ec4b6"), "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#2ec4b6"), GameState.t("call_ambush"))
	if bool(current_move.get("blaze_ex_consume", false)):
		trait_value = 0.0
		trait_active_flag = false
		spawn_vfx.emit("rage_flame", position + Vector2(0.0, -56.0), Color("#fb923c"), "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#fde047"), GameState.t("call_ex_inferno"))
	if bool(current_move.get("cloud_overpressure", false)):
		trait_value = maxf(0.0, trait_value - 1.0)
		trait_active_flag = (trait_value >= 1.0)

	# Terra 3-Shard Emerald Shatter bonus spire eruption!
	if bool(current_move.get("terra_shatter", false)):
		trait_value = 0.0
		trait_active_flag = false
		var sh_x: float = clampf(opponent.position.x if opponent != null else (position.x + float(facing) * 200.0), LEFT_WALL + 20.0, RIGHT_WALL - 20.0)
		var sh_proj := Projectile.new()
		sh_proj.setup(player_idx, "earth_spire", Vector2(sh_x, FLOOR_Y - 48.0), Vector2.ZERO, 66.0 * float(data["power_mult"]), 44.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.65, false)
		spawn_projectile.emit(sh_proj)
		floor_decal_requested.emit(sh_x, "crack", Color("#10b981"))
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), data["colors"]["accent"], GameState.t("call_emerald_shatter"))

	# Aqua 3-Flow Tsunami Surge heal + bonus tidal wave!
	if bool(current_move.get("aqua_tsunami", false)):
		trait_value = 0.0
		trait_active_flag = false
		hp = minf(max_hp, hp + 35.0)
		spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), data["colors"]["accent"], GameState.t("call_tsunami_flow"))
		var ex_wave := Projectile.new()
		var tw_start := Vector2(position.x + float(facing) * 86.0, FLOOR_Y - 44.0)
		ex_wave.setup(player_idx, "tidal_wave", tw_start, Vector2(float(facing) * 520.0, 0.0), 46.0 * float(data["power_mult"]), 48.0, data["colors"]["accent"], data["colors"]["ink"], 2, 1.8, false)
		spawn_projectile.emit(ex_wave)

	if bool(current_move.get("clear_projs", false)):
		projectile_shield_triggered.emit(self, 165.0)
	if bool(current_move.get("cross_through", false)):
		position.x = clampf(position.x + float(facing) * 72.0, LEFT_WALL, RIGHT_WALL)
	if bool(current_move.get("spawn_clone", false)):
		var cl_trap := Projectile.new()
		cl_trap.setup(player_idx, "ink_clone", position + Vector2(0.0, -48.0), Vector2.ZERO, 60.0 * float(data["power_mult"]), 44.0, data["colors"]["accent"], data["colors"]["ink"], 1, 3.4, true)
		cl_trap.is_free_shot = bool(current_move.get("is_free_special", false))
		spawn_projectile.emit(cl_trap)

	# Mirage Ink Blink teleport + spawn exploding Ink Clone decoy trap at departure spot!
	if current_move.has("blink_x"):
		var clone := Projectile.new()
		clone.setup(player_idx, "ink_clone", position + Vector2(0.0, -48.0), Vector2.ZERO, 62.0 * float(data["power_mult"]), 44.0, data["colors"]["accent"], data["colors"]["ink"], 1, 3.6, true)
		spawn_projectile.emit(clone)
		floor_decal_requested.emit(position.x, "ink", data["colors"]["ink"])
		spawn_vfx.emit("ink_burst", position + Vector2(0.0, -56.0), data["colors"]["ink"], "")
		position.x = float(current_move["blink_x"])
		if opponent != null:
			facing = 1 if opponent.position.x > position.x else -1
		spawn_vfx.emit("ink_burst", position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
		SfxPlayer.play("ink_splat", 0.08, -7.0)

	# Projectile spawns (Cloud Heavy / Bubble Spread / Shockwave / Down+Special / Elementals / Super)
	var proj_kind: String = str(current_move.get("spawn_proj", ""))
	if proj_kind != "":
		var dmg: float = float(current_move.get("proj_dmg", 80.0))
		var free_shot: bool = bool(current_move.get("is_free_special", false))
		if proj_kind == "bubble_spread":
			var spread_origin := position + Vector2(float(facing) * 44.0, -36.0)
			spawn_vfx.emit("cast_bubble", spread_origin, data["colors"]["accent"], "")
			var overp_spread: bool = bool(current_move.get("cloud_overpressure", false))
			var vels: Array[Vector2] = [Vector2(float(facing) * 320.0, 340.0), Vector2(float(facing) * 420.0, 260.0), Vector2(float(facing) * 510.0, 175.0)]
			if overp_spread:
				velocity.y = minf(velocity.y, -230.0)
				spawn_vfx.emit("callout", position + Vector2(0.0, -130.0), data["colors"]["accent"], GameState.t("call_overpressure"))
				vels = [Vector2(float(facing) * 260.0, 380.0), Vector2(float(facing) * 350.0, 310.0), Vector2(float(facing) * 440.0, 240.0), Vector2(float(facing) * 520.0, 170.0), Vector2(float(facing) * 600.0, 100.0)]
			for b_vel in vels:
				var bp := Projectile.new()
				bp.setup(player_idx, "bubble", spread_origin, b_vel, dmg, 20.0, data["colors"]["accent"], data["colors"]["ink"], 1, 1.4, false)
				bp.is_free_shot = free_shot
				spawn_projectile.emit(bp)
			SfxPlayer.play("bubble", 0.08, -6.0)
			return
		elif proj_kind == "double_shockwave":
			spawn_vfx.emit("cast_earth", Vector2(position.x, FLOOR_Y - 12.0), data["colors"]["accent"], "")
			for dir_s in [-1.0, 1.0]:
				var sw := Projectile.new()
				sw.setup(player_idx, "shockwave", Vector2(position.x + dir_s * 56.0, FLOOR_Y - 18.0), Vector2(dir_s * 570.0, 0.0), dmg, 34.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.95, false)
				sw.is_free_shot = free_shot
				spawn_projectile.emit(sw)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
			return
		elif proj_kind == "void_orb":
			var start_vo := position + Vector2(float(facing) * 68.0, -64.0)
			spawn_vfx.emit("cast_ink", start_vo, Color("#a855f7"), "")
			var orb_n: int = clampi(int(current_move.get("orb_count", 2)), 1, 3)
			for o_i in range(orb_n):
				var vo := Projectile.new()
				var spd_o: float = 420.0 + float(o_i) * 95.0
				var yo: float = -float(o_i) * 28.0
				vo.setup(player_idx, "void_orb", start_vo + Vector2(float(facing) * float(o_i) * 16.0, yo), Vector2(float(facing) * spd_o, 0.0), dmg, 26.0, data["colors"]["accent"], data["colors"]["ink"], 1, 2.1, true)
				vo.is_free_shot = free_shot
				spawn_projectile.emit(vo)
			SfxPlayer.play("ink_splat", 0.06, -5.0)
			return
		elif proj_kind == "abyss_tentacle":
			var tx0: float = float(current_move.get("tentacle_x", position.x + float(facing) * 220.0))
			var tc: int = clampi(int(current_move.get("tentacle_count", 2)), 1, 3)
			var offsets: Array[float] = []
			if tc == 1:
				offsets = [0.0]
			elif tc == 2:
				offsets = [-78.0, 78.0]
			else:
				offsets = [-110.0, 0.0, 110.0]
			var tele_t: float = boss_tentacle_telegraph
			for t_i in range(offsets.size()):
				var rx: float = clampf(tx0 + offsets[t_i], LEFT_WALL + 40.0, RIGHT_WALL - 40.0)
				var st_d: float = tele_t + float(t_i) * (0.14 if boss_phase >= 2 else 0.18)
				var tent := Projectile.new()
				tent.telegraph_duration = st_d
				tent.setup(player_idx, "abyss_tentacle", Vector2(rx, FLOOR_Y - 48.0), Vector2.ZERO, dmg, 34.0, data["colors"]["accent"], data["colors"]["ink"], 1, st_d + 0.44, false)
				tent.knockback = Vector2(260.0, -410.0)
				spawn_projectile.emit(tent)
			SfxPlayer.play("grapple", 0.06, -4.0, 0.78)
			return
		var proj := Projectile.new()
		var start_p := position + Vector2(float(facing) * 68.0, -64.0)
		if proj_kind == "bubble":
			spawn_vfx.emit("cast_bubble", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "bubble", start_p, Vector2(float(facing) * 610.0, 0.0), dmg, 26.0, data["colors"]["accent"], data["colors"]["ink"], 1, 1.8, false)
			if bool(current_move.get("cloud_overpressure", false)):
				spawn_vfx.emit("callout", position + Vector2(0.0, -130.0), data["colors"]["accent"], GameState.t("call_overpressure"))
				var b2 := Projectile.new()
				b2.setup(player_idx, "bubble", start_p + Vector2(-float(facing) * 18.0, -24.0), Vector2(float(facing) * 520.0, 45.0), dmg, 23.0, data["colors"]["accent"], data["colors"]["ink"], 1, 1.8, false)
				spawn_projectile.emit(b2)
			SfxPlayer.play("bubble", 0.08, -6.0)
		elif proj_kind == "shockwave":
			floor_decal_requested.emit(position.x + float(facing) * 60.0, "crack", Color("#f59e0b"))
			var sw_pos := Vector2(position.x + float(facing) * 72.0, FLOOR_Y - 18.0)
			spawn_vfx.emit("cast_earth", sw_pos, data["colors"]["accent"], "")
			proj.setup(player_idx, "shockwave", sw_pos, Vector2(float(facing) * 570.0, 0.0), dmg, 34.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.95, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "ink_cloud":
			spawn_vfx.emit("cast_ink", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "ink_cloud", start_p, Vector2(float(facing) * 440.0, -15.0), dmg, 54.0, data["colors"]["accent"], data["colors"]["ink"], 1, 2.8, true)
			SfxPlayer.play("ink_splat", 0.08, -6.0)
		elif proj_kind == "volt_mine":
			spawn_vfx.emit("cast_electric", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "volt_mine", start_p, Vector2(float(facing) * 470.0, -6.0), dmg, 28.0, data["colors"]["accent"], data["colors"]["ink"], 1, 3.0, false, true)
			SfxPlayer.play("clash", 0.08, -7.0, 1.25)
		elif proj_kind == "ink_blade":
			spawn_vfx.emit("cast_ink", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "ink_blade", start_p, Vector2(float(facing) * 760.0, 0.0), dmg, 24.0, data["colors"]["accent"], data["colors"]["ink"], 1, 1.5, true)
			SfxPlayer.play("whiff", 0.08, -6.0, 1.2)
		elif proj_kind == "geyser":
			var gx_pos: float = float(current_move.get("geyser_x", position.x + float(facing) * 180.0))
			spawn_vfx.emit("cast_water", Vector2(gx_pos, FLOOR_Y - 12.0), data["colors"]["accent"], "")
			proj.setup(player_idx, "geyser", Vector2(gx_pos, FLOOR_Y - 48.0), Vector2.ZERO, dmg, 44.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.72, false)
			if bool(current_move.get("cloud_overpressure", false)):
				var gx2: float = clampf(gx_pos + float(facing) * 86.0, LEFT_WALL + 20.0, RIGHT_WALL - 20.0)
				spawn_vfx.emit("callout", position + Vector2(0.0, -130.0), data["colors"]["accent"], GameState.t("call_overpressure"))
				var gp2 := Projectile.new()
				gp2.setup(player_idx, "geyser", Vector2(gx2, FLOOR_Y - 48.0), Vector2.ZERO, dmg * 0.85, 42.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.72, false)
				spawn_projectile.emit(gp2)
			SfxPlayer.play("bubble", 0.06, -5.0, 0.85)
		elif proj_kind == "tornado":
			spawn_vfx.emit("cast_air", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "tornado", start_p, Vector2(float(facing) * 380.0, 0.0), dmg, 38.0, data["colors"]["accent"], data["colors"]["ink"], 1, 1.8, false)
			SfxPlayer.play("jet_dash", 0.08, -6.0)
		elif proj_kind == "boulder":
			spawn_vfx.emit("cast_earth", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "boulder", start_p, Vector2(float(facing) * 430.0, -160.0), dmg, 32.0, data["colors"]["accent"], data["colors"]["ink"], 1, 2.2, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "earth_spire":
			var sp_x: float = float(current_move.get("spire_x", position.x + float(facing) * 180.0))
			spawn_vfx.emit("cast_earth", Vector2(sp_x, FLOOR_Y - 12.0), data["colors"]["accent"], "")
			proj.setup(player_idx, "earth_spire", Vector2(sp_x, FLOOR_Y - 48.0), Vector2.ZERO, dmg, 42.0, data["colors"]["accent"], data["colors"]["ink"], 1, 0.65, false)
			SfxPlayer.play("wall_bounce", 0.08, -5.0)
		elif proj_kind == "fireball":
			spawn_vfx.emit("cast_fire", start_p, data["colors"]["accent"], "")
			var is_ex_fb: bool = bool(current_move.get("ex_shot", false))
			proj.setup(player_idx, "fireball", start_p, Vector2(float(facing) * (720.0 if is_ex_fb else 630.0), 0.0), dmg, 34.0 if is_ex_fb else 26.0, data["colors"]["accent"], data["colors"]["ink"], 2 if is_ex_fb else 1, 1.9, false, false, true)
			if is_ex_fb:
				var fb2 := Projectile.new()
				fb2.setup(player_idx, "fireball", start_p + Vector2(-float(facing) * 12.0, -24.0), Vector2(float(facing) * 650.0, -90.0), dmg * 0.6, 24.0, Color("#fde047"), data["colors"]["ink"], 1, 1.6, false, false, true)
				spawn_projectile.emit(fb2)
			SfxPlayer.play("heavy_hit", 0.08, -7.0, 1.35)
		elif proj_kind == "tidal_wave":
			var tw_pos := Vector2(position.x + float(facing) * 76.0, FLOOR_Y - 44.0)
			spawn_vfx.emit("cast_water", tw_pos, data["colors"]["accent"], "")
			proj.setup(player_idx, "tidal_wave", tw_pos, Vector2(float(facing) * 460.0, 0.0), dmg, 46.0, data["colors"]["accent"], data["colors"]["ink"], 2, 1.8, false)
			SfxPlayer.play("bubble", 0.08, -5.0)
		elif proj_kind == "super_wave":
			spawn_vfx.emit("cast_water", start_p, data["colors"]["accent"], "")
			proj.setup(player_idx, "super_wave", start_p, Vector2(float(facing) * 660.0, 20.0), dmg, 62.0, data["colors"]["accent"], data["colors"]["ink"], 3, 2.2, true)
			SfxPlayer.play("super_burst", 0.05, -5.0)
		proj.is_free_shot = free_shot
		spawn_projectile.emit(proj)


func _update_attack_movement(dt: float) -> void:
	var d_spd: float = float(current_move.get("dash_speed", 0.0))
	if state == State.ATTACK_ACTIVE and d_spd > 0.0:
		velocity.x = float(facing) * d_spd
		if str(current_move.get("tag", "")) == "special_dash":
			_vfx_accum_trait += dt
			if _vfx_accum_trait >= 0.028:
				_vfx_accum_trait = fmod(_vfx_accum_trait, 0.028)
				spawn_vfx.emit("spark", position + Vector2(-float(facing) * 30.0, -52.0), data["colors"]["accent"], "")
	elif str(current_move.get("tag", "")) == "super_nova":
		velocity.y = lerpf(velocity.y, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		_apply_physics(dt, false)
		return
	else:
		velocity.x = lerpf(velocity.x, 0.0, clampf(dt * (9.0 if grounded else 2.2), 0.0, 1.0))
	_apply_physics(dt)


func emit_active_hit_if_ready(dt: float) -> void:
	if state != State.ATTACK_ACTIVE or current_move.is_empty():
		return
	if float(current_move.get("damage", 0.0)) <= 0.0:
		return
	if multi_hit_timer > 0.0:
		multi_hit_timer -= dt
		return
	if multi_hits_left <= 0:
		return
	var hb: Rect2 = get_active_hitbox_world()
	if hb.size.x > 0.0:
		attack_hit_attempt.emit(self, current_move, hb)


func notify_hit_connected(was_grapple: bool, target: Fighter) -> void:
	multi_hits_left -= 1
	multi_hit_timer = float(current_move.get("hit_interval", 0.14))
	cancel_window = true
	light_buf_timer = 0.0
	heavy_buf_timer = 0.0
	var codename: String = str(data.get("codename", ""))
	var base_ink_gain: float = float(current_move.get("ink_gain", 6.0))
	if codename == "aqua" and trait_value > 0.0:
		base_ink_gain *= (1.0 + trait_value * 0.20)
	var mom_ink_mult: float = 1.35 if momentum_timer > 0.0 else 1.0
	if ink_gain_lock_timer <= 0.0:
		ink = minf(INK_MAX, ink + base_ink_gain * ink_gain_mult * mom_ink_mult)
	if codename == "spark" and not trait_active_flag:
		trait_value = minf(100.0, trait_value + 14.0)
	elif codename == "zephyr" and (not grounded or str(current_move.get("tag", "")) in ["special_updraft", "air_cutter", "anti_air"]):
		var prev_tw: float = trait_value
		trait_value = minf(3.0, trait_value + 1.0)
		trait_timer = 3.6
		trait_active_flag = true
		air_dashes_left = 1
		if trait_value > prev_tw:
			spawn_vfx.emit("callout", position + Vector2(0.0, -126.0), data["colors"]["accent"], GameState.t("call_tailwind"))
	elif codename == "blaze":
		var heat_gain: float = 24.0 if bool(current_move.get("heavy", false)) else 14.0
		trait_value = minf(100.0, trait_value + heat_gain)
		trait_timer = 2.6
		trait_active_flag = (trait_value >= 100.0)
	if was_grapple and is_instance_valid(target):
		stat_grapples += 1
		grapple_target = target
		state = State.GRAPPLE_HOLD
		state_timer = 0.34
		target.enter_grappled(codename == "cloud")


func enter_grappled(bubble_trap: bool = false) -> void:
	state = State.GRAPPLED
	is_bubble_trapped = bubble_trap
	velocity = Vector2.ZERO
	current_move = {}
	super_armor_hits = 0
	round_armor_hits = 0


func _release_grapple_throw() -> void:
	if is_instance_valid(grapple_target):
		grapple_target.is_bubble_trapped = false
		var codename: String = str(data.get("codename", ""))
		var dmg: float = float(current_move.get("damage", 112.0))
		var throw_kb := Vector2(float(facing) * 420.0, -320.0)
		if str(current_move.get("tag", "")) == "air_throw":
			throw_kb = Vector2(float(facing) * 240.0, 280.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
			spawn_vfx.emit("callout", grapple_target.position + Vector2(0.0, -110.0), data["colors"]["accent"], GameState.t("air_throw_call"))
		elif throw_dir_choice == -1:
			# Directional Back Throw swaps sides to throw foe into the corner!
			position.x = clampf(grapple_target.position.x + float(facing) * 76.0, LEFT_WALL, RIGHT_WALL)
			facing = -facing
			throw_kb = Vector2(float(facing) * 440.0, -290.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif throw_dir_choice == 2:
			# Directional Down Slam keeps foe close for tight Okizeme mix-ups!
			throw_kb = Vector2(float(facing) * 155.0, -220.0)
			floor_decal_requested.emit(grapple_target.position.x, "crack", data["colors"]["accent"])
			SfxPlayer.play("wall_bounce", 0.05, -4.0)
		elif codename == "titan":
			# Kraken Overhead Slam -> huge ground bounce!
			throw_kb = Vector2(float(facing) * 210.0, -455.0)
			SfxPlayer.play("wall_bounce", 0.05, -3.0)
			spawn_vfx.emit("super_ring", grapple_target.position + Vector2(0.0, -12.0), Color("#ffb347"), "")
		elif codename == "spark":
			# Vault Flip -> Spark leaps over foe & kicks them backward!
			position.x = clampf(grapple_target.position.x + float(facing) * 84.0, LEFT_WALL, RIGHT_WALL)
			facing = -facing
			throw_kb = Vector2(float(facing) * 430.0, -280.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "mirage":
			# Whip Snap -> pulls foe across Mirage to the opposite side!
			throw_kb = Vector2(-float(facing) * 420.0, -300.0)
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "cloud":
			# Giant Bubble Pop!
			throw_kb = Vector2(float(facing) * 340.0, -410.0)
			SfxPlayer.play("bubble", 0.05, -4.0)
			spawn_vfx.emit("super_ring", grapple_target.position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
		elif codename == "zephyr":
			# Tornado Toss -> high vertical launch for aerial juggle!
			throw_kb = Vector2(float(facing) * 180.0, -490.0)
			SfxPlayer.play("jet_dash", 0.05, -4.0)
			spawn_vfx.emit("super_ring", grapple_target.position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
		elif codename == "terra":
			# Stone Pillar Crush -> crack floor & ground bounce!
			throw_kb = Vector2(float(facing) * 240.0, -430.0)
			floor_decal_requested.emit(grapple_target.position.x, "crack", data["colors"]["accent"])
			SfxPlayer.play("wall_bounce", 0.05, -3.0)
		elif codename == "blaze":
			# Volcano Detonation -> applies Burn!
			grapple_target.burn_timer = 2.6
			throw_kb = Vector2(float(facing) * 380.0, -340.0)
			spawn_vfx.emit("rage_flame", grapple_target.position + Vector2(0.0, -56.0), Color("#fb923c"), "")
			spawn_vfx.emit("callout", grapple_target.position + Vector2(0.0, -125.0), Color("#fb923c"), GameState.t("burn"))
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		elif codename == "aqua":
			# Whirlpool Slam (+1 Flow Ring & heal!)
			trait_value = minf(3.0, trait_value + 1.0)
			trait_active_flag = (trait_value >= 3.0)
			hp = minf(max_hp, hp + 22.0)
			throw_kb = Vector2(float(facing) * 410.0, -300.0)
			spawn_vfx.emit("super_ring", grapple_target.position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
			SfxPlayer.play("bubble", 0.05, -4.0)
		else:
			SfxPlayer.play("heavy_hit", 0.05, -4.0)
		grapple_target.apply_direct_throw_damage(dmg, throw_kb, self)
		spawn_vfx.emit("hit_heavy", grapple_target.position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
	grapple_target = null
	current_move = {}
	state = State.IDLE if grounded else State.AIRBORNE


func register_combo_hit(dmg_dealt: int) -> void:
	combo_hits += 1
	combo_damage += dmg_dealt
	combo_display_timer = 1.65
	stat_total_dmg += dmg_dealt
	stat_max_combo = maxi(stat_max_combo, combo_hits)


func apply_direct_throw_damage(raw_damage: float, kb: Vector2, attacker: Fighter) -> void:
	var dmg: int = int(roundf(raw_damage))
	hp = maxf(0.0, hp - float(dmg))
	ink = minf(INK_MAX, ink + 8.0)
	attacker.register_combo_hit(dmg)
	flash_timer = 0.14
	flash_color = Color.WHITE
	velocity = kb / float(data["weight"])
	grounded = false
	if hp <= 0.0:
		_enter_ko(kb)
	else:
		state = State.KNOCKDOWN
		state_timer = 0.45


func receive_hit(
	raw_damage: float,
	kb_dir_x: float,
	kb_vec: Vector2,
	hitstun_dur: float,
	blockstun_dur: float,
	is_heavy: bool,
	is_super: bool,
	is_grapple: bool,
	applies_venom: bool,
	applies_ink: bool,
	causes_knockdown: bool,
	attacker: Fighter,
	applies_burn: bool = false,
	guard_crush: bool = false,
	hit_height: int = HitHeight.MID,
	starter_scale: float = 1.0
) -> Dictionary:
	# Returns { "result": "miss"|"blocked"|"armor"|"hit"|"grappled"|"ko", "damage": int }
	if state == State.KO or invuln_timer > 0.0:
		return {"result": "miss", "damage": 0}
	var codename: String = str(data.get("codename", ""))

	# Grapple breaks Guard & Anchor — supports both Ground Throws and Air Throws!
	if is_grapple:
		var atk_air: bool = (attacker != null and not attacker.grounded)
		if atk_air and grounded:
			return {"result": "miss", "damage": 0}
		if not atk_air and not grounded:
			return {"result": "miss", "damage": 0}
		var trying_grapple: bool = grapple_tech_timer > 0.0 or (state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE] and str(current_move.get("tag", "")) == "grapple")
		if trying_grapple and attacker != null:
			grapple_tech_timer = 0.0
			current_move = {}
			state = State.IDLE
			velocity.x = kb_dir_x * 280.0
			attacker.current_move = {}
			attacker.state = State.IDLE
			attacker.velocity.x = -kb_dir_x * 280.0
			SfxPlayer.play("grapple", 0.05, -4.0, 1.35)
			var mid_p: Vector2 = position.lerp(attacker.position, 0.5) + Vector2(0.0, -56.0)
			spawn_vfx.emit("ring", mid_p, Color("#38bdf8"), "")
			spawn_vfx.emit("bubble_pop", mid_p, Color("#38bdf8"), "")
			spawn_vfx.emit("callout", mid_p + Vector2(0.0, -76.0), Color("#38bdf8"), GameState.t("tech_break"))
			return {"result": "teched", "damage": 0}
		if is_guarding() or is_anchored():
			spawn_vfx.emit("callout", position + Vector2(0.0, -132.0), Color("#ff55ff"), GameState.t("guard_break"))
		SfxPlayer.play("grapple", 0.06, -4.0)
		spawn_vfx.emit("ring", position + Vector2(0.0, -56.0), Color("#ff66ff"), "")
		return {"result": "grappled", "damage": 0}

	# Check Block / Guard — with Perfect Parry, High/Low/Overhead Mix-Up, and Diegetic Guard Integrity!
	if is_guarding() and state != State.HITSTUN and state != State.KNOCKDOWN:
		var height_defeated: bool = false
		if parry_window <= 0.0 and guard_switch_grace <= 0.0 and not is_super:
			if hit_height == HitHeight.LOW and not is_crouch_guarding():
				height_defeated = true
				spawn_vfx.emit("callout", position + Vector2(0.0, -124.0), Color("#38bdf8"), GameState.t("low_call"))
			elif hit_height == HitHeight.OVERHEAD and is_crouch_guarding():
				height_defeated = true
				spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#fbbf24"), GameState.t("overhead_call"))
		if not height_defeated:
			if parry_window > 0.0:
				parry_window = 0.0
				stat_parries += 1
				ink = minf(INK_MAX, ink + 15.0)
				if codename == "terra":
					trait_value = minf(3.0, trait_value + 1.0)
					trait_active_flag = (trait_value >= 3.0)
				elif codename == "aqua":
					trait_value = minf(3.0, trait_value + 1.0)
					trait_active_flag = (trait_value >= 3.0)
					hp = minf(max_hp, hp + 22.0)
				invuln_timer = 0.14
				state = State.IDLE
				velocity.x = kb_dir_x * 90.0
				flash_timer = 0.16
				flash_color = Color("#00f5d4")
				squash = Vector2(1.18, 0.90)
				SfxPlayer.play("parry", 0.03, -4.0)
				spawn_vfx.emit("super_ring", position + Vector2(float(facing) * 30.0, -56.0), Color("#00f5d4"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#00f5d4"), GameState.t("parry"))
				return {"result": "parried", "damage": 0}
			if guard_crush:
				var crush_dmg: int = int(roundf(raw_damage * 0.35))
				hp = maxf(1.0, hp - float(crush_dmg))
				if attacker != null:
					attacker.register_combo_hit(crush_dmg)
				state = State.HITSTUN
				state_timer = 0.44
				velocity.x = kb_dir_x * 260.0
				flash_timer = 0.16
				flash_color = Color("#fbbf24")
				SfxPlayer.play("wall_bounce", 0.05, -4.0)
				spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -140.0), Color("#fbbf24"), GameState.t("call_crush"))
				return {"result": "hit", "damage": crush_dmg}
			if codename == "terra":
				if trait_value >= 1.0 and (is_heavy or is_super) and attacker != null and attacker != self:
					attacker.hp = maxf(1.0, attacker.hp - 12.0)
					attacker.flash_timer = 0.10
					attacker.flash_color = data["colors"]["accent"]
					ink = minf(INK_MAX, ink + 10.0)
					spawn_vfx.emit("ring", position + Vector2(float(facing) * 28.0, -56.0), data["colors"]["accent"], "")
					spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), data["colors"]["accent"], GameState.t("call_crystal_reflect"))
				if is_heavy or is_super:
					trait_value = minf(3.0, trait_value + 1.0)
					trait_active_flag = (trait_value >= 3.0)
			var guard_drain: float = (24.0 if is_super else (16.0 if is_heavy else 7.5)) + (4.0 if entangled_arms > 0 else 0.0)
			guard_hp = maxf(0.0, guard_hp - guard_drain)
			guard_regen_delay = 0.55
			var chip_ratio: float = (0.20 if is_super else (0.14 if is_heavy else 0.0)) + (0.05 * float(entangled_arms) if entangled_arms > 0 else 0.0)
			var chip: int = int(roundf(raw_damage * chip_dmg_mult * chip_ratio))
			hp = maxf(1.0 if not is_super else 0.0, hp - float(chip))
			ink = minf(INK_MAX, ink + 8.0)
			if guard_hp <= 0.0 and not is_super and hp > 0.0:
				guard_hp = 100.0
				state = State.HITSTUN
				state_timer = 0.65
				velocity.x = kb_dir_x * 290.0
				flash_timer = 0.16
				flash_color = Color("#fbbf24")
				SfxPlayer.play("wall_bounce", 0.05, -3.0)
				spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#fbbf24"), GameState.t("guard_break"))
				return {"result": "hit", "damage": chip}
			state = State.BLOCKSTUN
			state_timer = blockstun_dur
			velocity.x = kb_dir_x * kb_vec.x * (0.28 if is_anchored() else 0.45) / float(data["weight"])
			squash = Vector2(0.88, 1.12)
			flash_timer = 0.08
			flash_color = Color("#7ef7ff")
			SfxPlayer.play("block", 0.08, -6.0)
			spawn_vfx.emit("block", position + Vector2(float(facing) * 36.0, -56.0), Color("#7ef7ff"), "")
			if hp <= 0.0:
				_enter_ko(Vector2(kb_dir_x * 260.0, -240.0))
				return {"result": "ko", "damage": chip}
			return {"result": "blocked", "damage": chip}

	# Check Titan's Anchor Super Armor & Golden Shell round-start Armor!
	if (super_armor_hits > 0 or round_armor_hits > 0) and not is_super:
		if super_armor_hits > 0:
			super_armor_hits -= 1
		else:
			round_armor_hits -= 1
		if codename == "titan":
			trait_value = minf(100.0, trait_value + 35.0)
			trait_active_flag = (trait_value >= 100.0)
		elif codename == "terra":
			trait_value = minf(3.0, trait_value + 1.0)
			trait_active_flag = (trait_value >= 3.0)
		var armor_dmg: int = int(roundf(raw_damage * 0.5))
		hp = maxf(1.0, hp - float(armor_dmg))
		flash_timer = 0.14
		flash_color = Color("#ffd700")
		SfxPlayer.play("block", 0.05, -5.0)
		spawn_vfx.emit("callout", position + Vector2(0.0, -135.0), Color("#ffd700"), GameState.t("armor"))
		return {"result": "armor", "damage": armor_dmg}

	# Counter-hit bonus, Combo Scaling (0.25 floor), Wall-Break Momentum & Guts low-HP survival!
	wall_cling_timer = 0.0
	var is_counter: bool = (state == State.ATTACK_STARTUP)
	var combo_scale: float = 1.0
	var s_proration: float = 1.0
	var surge_proration: float = 1.0
	if attacker != null:
		if attacker.combo_hits == 0:
			attacker.combo_starter_scale = 1.08 if is_counter else starter_scale
		s_proration = attacker.combo_starter_scale
		surge_proration = attacker.post_surge_scale
		if state in [State.HITSTUN, State.KNOCKDOWN]:
			combo_scale = maxf(0.25, pow(0.82, float(attacker.combo_hits)))
	var mom_dmg_mult: float = 1.12 if (attacker != null and attacker.momentum_timer > 0.0) else 1.0
	var hp_pct: float = hp / maxf(max_hp, 1.0)
	var guts_mult: float = 0.75 if hp_pct <= 0.20 else (0.85 if hp_pct <= 0.40 else 1.0)
	if guts_mult < 1.0:
		spawn_vfx.emit("guts_glint", position + Vector2(0.0, -56.0), Color("#fde047"), "")
	var final_dmg: int = int(roundf(raw_damage * combo_scale * s_proration * surge_proration * mom_dmg_mult * guts_mult * (1.15 if is_counter else 1.0)))

	hp = maxf(0.0, hp - float(final_dmg))
	ink = minf(INK_MAX, ink + 6.5 * ink_gain_mult)
	if is_boss and boss_phase == 1 and hp > 0.0 and hp <= max_hp * 0.52:
		boss_phase = 2
		ink = minf(INK_MAX, ink + 30.0)
		boss_phase2_triggered.emit(self)
	if attacker != null:
		attacker.register_combo_hit(final_dmg)

	var triggered_venom_burst: bool = false
	if applies_venom:
		venom_timer = 3.0
		venom_stacks += 1
		venom_stack_timer = 4.5
		if venom_stacks >= 3 and hp > 0.0:
			venom_stacks = 0
			triggered_venom_burst = true
			final_dmg += 65
			hp = maxf(0.0, hp - 65.0)
			if attacker != null:
				attacker.register_combo_hit(65)
			SfxPlayer.play("clash", 0.04, -3.0, 1.3)
			spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#00e5ff"), "")
			spawn_vfx.emit("callout", position + Vector2(0.0, -134.0), Color("#00e5ff"), GameState.t("venom_burst"))
		elif hp > 0.0:
			spawn_vfx.emit("callout", position + Vector2(0.0, -122.0), Color("#00e5ff"), GameState.t("venom"))
	if applies_ink:
		ink_slow_timer = 2.4
		spawn_vfx.emit("callout", position + Vector2(0.0, -122.0), Color("#c77dff"), GameState.t("inked"))
	if applies_burn:
		burn_timer = 2.6
		spawn_vfx.emit("rage_flame", position + Vector2(0.0, -56.0), Color("#fb923c"), "")
		spawn_vfx.emit("callout", position + Vector2(0.0, -126.0), Color("#fb923c"), GameState.t("burn"))
	if is_counter:
		spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#ff9f1c"), GameState.t("counter"))

	# Compute knockback
	var w_scale: float = float(data["weight"])
	var kb_applied := Vector2(kb_dir_x * kb_vec.x / w_scale, kb_vec.y / w_scale)
	# Extra combo pushback prevents infinite loops
	if attacker != null and attacker.combo_hits >= 3:
		kb_applied.x *= 1.28
	if triggered_venom_burst:
		kb_applied.y = minf(kb_applied.y, -260.0)

	velocity = kb_applied
	if kb_applied.y < -60.0:
		grounded = false

	flash_timer = 0.14
	flash_color = Color.WHITE
	squash = Vector2(0.78, 1.24)
	current_move = {}
	super_armor_hits = 0
	round_armor_hits = 0

	if hp <= 0.0:
		squash = Vector2(1.28, 0.76)
		_enter_ko(kb_applied)
		return {"result": "ko", "damage": final_dmg, "counter": is_counter}

	if causes_knockdown:
		state = State.KNOCKDOWN
		state_timer = 0.44
	else:
		state = State.HITSTUN
		state_timer = hitstun_dur
	return {"result": "hit", "damage": final_dmg, "counter": is_counter}


func _enter_ko(kb: Vector2) -> void:
	if training_dummy_immortal:
		hp = 1.0
		state = State.KNOCKDOWN
		state_timer = 0.44
		return
	state = State.KO
	velocity = Vector2(kb.x * 1.15, minf(kb.y, -280.0))
	grounded = false
	current_move = {}
	super_armor_hits = 0
	round_armor_hits = 0
	grapple_target = null
	SfxPlayer.play("ko", 0.04, -3.0)


func _get_arm_attack_info() -> Dictionary:
	if current_move.is_empty():
		return {}
	var phase: String = ""
	var dur: float = 0.1
	if state == State.ATTACK_STARTUP:
		phase = "startup"
		dur = maxf(0.01, float(current_move.get("startup", 0.1)))
	elif state == State.ATTACK_ACTIVE:
		phase = "active"
		dur = maxf(0.01, float(current_move.get("active", 0.1)))
	elif state == State.ATTACK_RECOVERY:
		phase = "recovery"
		dur = maxf(0.01, float(current_move.get("recovery", 0.1)))
	else:
		return {}
	return {
		"arms_used": int(current_move.get("arms_used", 0)),
		"phase": phase,
		"progress": clampf(1.0 - (state_timer / dur), 0.0, 1.0),
		"tag": str(current_move.get("tag", "")),
		"spawn_proj": str(current_move.get("spawn_proj", "")),
	}


func _get_body_posture() -> Dictionary:
	var st: String = str(data.get("style", ""))
	var f: float = float(facing)
	var hover_off_y: float = 0.0
	if state != State.KO and float(data.get("hover_height", 0.0)) > 0.0:
		var hover_freq: float = 4.6 if st == "air" else 3.8
		hover_off_y = -float(data.get("hover_height", 0.0)) + sin(anim_time * hover_freq) * 5.5

	var bob_y: float = hover_off_y
	var base_tilt: float = 0.0
	if grounded and state == State.IDLE:
		match st:
			"fire":
				# Energetic martial-arts flame-boxer bounce
				bob_y += -absf(sin(anim_time * 7.6)) * 6.8
				base_tilt = f * 0.075
			"air":
				bob_y += sin(anim_time * 4.8) * 4.0
				base_tilt = f * 0.04 + sin(anim_time * 2.4) * 0.035
			"earth":
				# Heavy fortress breathing
				bob_y += sin(anim_time * 2.5) * 2.0
			"water":
				# Fluid wushu wave sway
				bob_y += sin(anim_time * 3.8) * 3.8
				base_tilt = sin(anim_time * 3.8) * 0.05
			"blue_ringed":
				bob_y += sin(anim_time * 6.0) * 2.2
				base_tilt = f * 0.11
			"titan":
				bob_y += sin(anim_time * 3.0) * 2.6
				base_tilt = f * 0.03
			"mimic":
				bob_y += sin(anim_time * 3.2) * 1.8
				base_tilt = -f * 0.03
			_:
				bob_y += sin(anim_time * 4.2) * 3.0
	elif state == State.WALK:
		if st == "fire":
			bob_y += -absf(sin(anim_time * 12.0)) * 5.0
			base_tilt = f * 0.10
		elif st == "blue_ringed":
			base_tilt = clampf(velocity.x * 0.00055, -0.26, 0.26)
		elif st == "air":
			base_tilt = clampf(velocity.x * 0.00080, -0.30, 0.30)
		elif st == "water":
			bob_y += sin(anim_time * 6.0) * 3.2
			base_tilt = clampf(velocity.x * 0.00050, -0.22, 0.22)

	if state == State.CROUCH_ANCHOR:
		bob_y = 14.0 + hover_off_y * 0.4
		base_tilt = 0.0
	elif state == State.ATTACK_STARTUP:
		base_tilt = -f * 0.12
	elif state == State.ATTACK_ACTIVE:
		base_tilt = f * 0.14
	elif state == State.KNOCKDOWN or state == State.KO:
		bob_y = 26.0

	var vel_tilt: float = clampf(velocity.x * (0.00075 if st == "air" else 0.00045), -0.26, 0.26)
	var tilt: float = base_tilt + vel_tilt * 0.65
	if state == State.WALL_CLING:
		tilt = float(wall_cling_side) * 0.18
	elif state == State.HITSTUN:
		tilt = -f * 0.28
	elif state == State.KO or state == State.KNOCKDOWN:
		tilt = -f * 0.72
	return {"bob_y": bob_y, "tilt": tilt}


func _update_cached_posture() -> void:
	var p: Dictionary = _get_body_posture()
	_cached_bob_y = float(p["bob_y"])
	_cached_tilt = float(p["tilt"])


func _draw() -> void:
	if data.is_empty():
		return
	var aa: bool = not _use_web_fast_render
	var colors: Dictionary = data["colors"]
	var s: float = float(data["body_scale"])

	# Spark's fading cyan-gold motion afterimages (behind body)
	for af in afterimages:
		var a: float = (1.0 - float(af["age"]) / 0.20) * 0.42
		var rel: Vector2 = Vector2(af["pos"]) - position
		var acc_c: Color = colors["accent"]
		draw_circle(rel + Vector2(0.0, -54.0 * s), 28.0 * s, Color(acc_c.r, acc_c.g, acc_c.b, a))
		draw_circle(rel + Vector2(0.0, -34.0 * s), 20.0 * s, Color(colors["body"].r, colors["body"].g, colors["body"].b, a * 0.7))

	# Soft underwater seafloor shadow
	var h_above: float = maxf(0.0, FLOOR_Y - position.y)
	var sh_scale: float = clampf(1.0 - h_above / 450.0, 0.35, 1.0)
	draw_set_transform(Vector2(0.0, h_above), 0.0, Vector2(sh_scale * s, sh_scale * 0.28 * s))
	draw_circle(Vector2.ZERO, 62.0, Color(0.0, 0.04, 0.10, 0.42 * sh_scale))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var mantle_pos := Vector2(0.0, -58.0 * s + _cached_bob_y)

	# Abyssal Rage soft crimson-gold halo behind fighter!
	# Abyssal Rage / Gatekeeper Void / Phase 2 Boss Aura
	if is_sub_boss and state != State.KO:
		var sb_p: float = 0.65 + 0.35 * sin(anim_time * 8.0)
		draw_circle(mantle_pos, 50.0 * s, Color(0.55, 0.22, 0.92, 0.16 * sb_p))
		draw_arc(mantle_pos, (46.0 + sin(anim_time * 6.0) * 4.0) * s, 0.0, TAU, 22, Color(0.75, 0.38, 1.0, 0.38 * sb_p), 3.0, aa)
	if is_boss and boss_phase >= 2 and state != State.KO:
		var bp: float = 0.68 + 0.32 * sin(anim_time * 13.0)
		draw_circle(mantle_pos, (64.0 + sin(anim_time * 10.0) * 5.0) * s, Color(0.88, 0.16, 0.42, 0.20 * bp))
		draw_arc(mantle_pos, 58.0 * s, anim_time * 2.2, anim_time * 2.2 + PI * 1.4, 24, Color(1.0, 0.78, 0.22, 0.46 * bp), 3.8, aa)
	if rage_active and state != State.KO:
		var r_pulse: float = 0.55 + 0.35 * sin(anim_time * 14.0)
		draw_circle(mantle_pos, (56.0 + sin(anim_time * 16.0) * 4.0) * s, Color(0.96, 0.22, 0.34, 0.16 * r_pulse))
		draw_circle(mantle_pos, (46.0 + sin(anim_time * 12.0) * 3.0) * s, Color(1.0, 0.48, 0.22, 0.14 * r_pulse))

	# Super Ready flickering anime battle aura behind fighter when Ink == 100%!
	if ink >= INK_MAX and state != State.KO:
		var acc: Color = colors["accent"]
		for k in range(3):
			var phase_a: float = fmod(anim_time * 3.2 + float(k) * 0.33, 1.0)
			var aura_r: float = (44.0 + phase_a * 32.0) * s
			var aura_a: float = (1.0 - phase_a) * 0.42
			draw_arc(mantle_pos, aura_r, 0.0, TAU, 24, Color(acc.r, acc.g, acc.b, aura_a), 4.5, aa)
		var pulse_gold: float = 0.3 + 0.25 * sin(anim_time * 12.0)
		draw_circle(mantle_pos, 48.0 * s, Color(1.0, 0.85, 0.25, pulse_gold * 0.28))

	# Wall-Break Momentum golden-cyan slipstream aura
	if momentum_timer > 0.0 and state != State.KO:
		var m_p: float = 0.65 + 0.35 * sin(anim_time * 15.0)
		var m_seg: int = 16 if _use_web_fast_render else 22
		draw_arc(mantle_pos, (50.0 + sin(anim_time * 11.0) * 3.0) * s, anim_time * 3.0, anim_time * 3.0 + PI * 1.35, m_seg, Color(1.0, 0.84, 0.32, 0.55 * m_p), 3.4, aa)
		draw_arc(mantle_pos, (43.0 - sin(anim_time * 11.0) * 2.5) * s, -anim_time * 2.6, -anim_time * 2.6 + PI * 1.25, m_seg, Color(0.22, 0.82, 0.98, 0.48 * m_p), 2.8, aa)

	# Ink Veil subtle swirling stealth contour arcs
	if in_ink_veil and state != State.KO:
		var v_seg: int = 14 if _use_web_fast_render else 20
		var v_p: float = 0.55 + 0.35 * sin(anim_time * 8.5)
		draw_arc(mantle_pos, 46.0 * s, anim_time * 1.8, anim_time * 1.8 + PI * 0.85, v_seg, Color(0.22, 0.74, 0.97, 0.48 * v_p), 2.4, aa)
		draw_arc(mantle_pos, 52.0 * s, anim_time * 1.8 + PI, anim_time * 1.8 + PI * 1.85, v_seg, Color(0.75, 0.38, 1.0, 0.42 * v_p), 2.2, aa)


func _draw_body_inside_group(canvas: CanvasItem) -> void:
	if data.is_empty():
		return
	var colors: Dictionary = data["colors"]
	var style: String = str(data["style"])
	var s: float = float(data["body_scale"])
	var arm_thick: float = float(data.get("arm_thickness", 1.0))
	var active_atk: bool = (state == State.ATTACK_ACTIVE)

	# 1. Back 4 arms (indices 0..3) behind the mantle
	arm_system.draw_arm_layer(canvas, 0, colors, style, s, active_atk, arm_thick, 1.0)
	# 2. Passive front arms (LOCOMOTION/IDLE) tucked cleanly beneath the sculpted mantle rim
	arm_system.draw_arm_layer(canvas, 1, colors, style, s, active_atk, arm_thick, 1.0)

	# 3. Painterly cel-shaded octopus mantle/head (naturally overlaps resting arm roots)
	var mantle_pos := Vector2(0.0, -58.0 * s + _cached_bob_y)
	canvas.draw_set_transform(mantle_pos, _cached_tilt, squash)
	_draw_mantle(canvas, colors, style, s, 1.0)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. Active combat front arms (ATTACK/GUARD/GRAPPLE) crossing cleanly in front of the mantle
	arm_system.draw_arm_layer(canvas, 2, colors, style, s, active_atk, arm_thick, 1.0)


func _draw_overlay_layer(canvas: CanvasItem) -> void:
	if data.is_empty():
		return
	var aa: bool = not _use_web_fast_render
	var colors: Dictionary = data["colors"]
	var s: float = float(data["body_scale"])
	var active_atk: bool = (state == State.ATTACK_ACTIVE)
	var is_all_free_air: bool = (not grounded and arm_system.count_move == 0 and state in [State.AIRBORNE, State.ATTACK_STARTUP, State.ATTACK_ACTIVE])

	# Active attack slash smears & Anchor/Guard/Air-bonus rings outside CanvasGroup outline
	var is_heavy_or_sup: bool = active_atk and (bool(current_move.get("heavy", false)) or bool(current_move.get("is_super", false)))
	arm_system.draw_arm_vfx_overlay(canvas, colors, s, active_atk, is_anchored(), is_all_free_air, clampf(guard_hp / 100.0, 0.0, 1.0), str(data.get("style", "")), is_heavy_or_sup)

	var bob_y: float = _cached_bob_y
	var mantle_pos := Vector2(0.0, -58.0 * s + bob_y)

	# Transient elemental hit reaction overlay on struck defender
	if elem_react_timer > 0.0:
		var er_t: float = clampf(elem_react_timer / maxf(elem_react_dur, 0.01), 0.0, 1.0)
		match elem_react_kind:
			"fire":
				for fi in range(3):
					var f_ang: float = anim_time * 12.0 + float(fi) * 2.1
					var f_pos: Vector2 = mantle_pos + Vector2(sin(f_ang) * 24.0 * s, (12.0 - fmod(anim_time * 4.5 + float(fi) * 0.3, 1.0) * 52.0) * s)
					canvas.draw_circle(f_pos, 7.5 * s * er_t, Color(0.98, 0.45, 0.09, er_t * 0.78))
					canvas.draw_circle(f_pos, 3.6 * s * er_t, Color(1.0, 0.90, 0.32, er_t * 0.92))
			"blue_ringed":
				for bi in range(2):
					var zp0: Vector2 = mantle_pos + Vector2(-28.0 + float(bi) * 22.0, -18.0 + float(bi) * 16.0) * s
					var zp1: Vector2 = zp0 + Vector2(18.0, -12.0 + sin(anim_time * 44.0 + float(bi)) * 10.0) * s
					var zp2: Vector2 = zp1 + Vector2(14.0, 14.0) * s
					canvas.draw_line(zp0, zp1, Color(0.22, 0.88, 1.0, er_t * 0.92), 2.8 * s, aa)
					canvas.draw_line(zp1, zp2, Color(1.0, 0.88, 0.24, er_t * 0.92), 2.4 * s, aa)
			"water":
				canvas.draw_arc(mantle_pos, (38.0 + (1.0 - er_t) * 22.0) * s, -PI * 0.85, -PI * 0.15, 10, Color(0.73, 0.92, 1.0, er_t * 0.85), 3.4 * s, aa)
				for wi in range(3):
					var wp: Vector2 = mantle_pos + Vector2((-22.0 + float(wi) * 22.0) * s, (-24.0 + (1.0 - er_t) * 32.0) * s)
					canvas.draw_circle(wp, 4.2 * s * er_t, Color(0.22, 0.78, 0.98, er_t * 0.80))
			"earth":
				canvas.draw_arc(mantle_pos, 40.0 * s, 0.0, TAU, 10, Color(0.96, 0.62, 0.06, er_t * 0.72), 3.2 * s, aa)
				for ei in range(3):
					var ep: Vector2 = mantle_pos + Vector2(cos(float(ei) * 2.1 + 0.5) * 34.0, sin(float(ei) * 2.1 + 0.5) * 26.0) * s
					canvas.draw_circle(ep, 4.5 * s * er_t, Color(0.84, 0.66, 0.36, er_t * 0.82))
			"air":
				for ai_i in range(2):
					var ang_a: float = anim_time * 10.0 + float(ai_i) * PI
					canvas.draw_arc(mantle_pos, 42.0 * s, ang_a, ang_a + PI * 0.65, 10, Color(0.65, 0.96, 0.82, er_t * 0.85), 2.8 * s, aa)
			"titan":
				canvas.draw_arc(mantle_pos, (34.0 + (1.0 - er_t) * 18.0) * s, 0.0, TAU, 12, Color(1.0, 0.82, 0.24, er_t * 0.80), 3.2 * s, aa)
			_:
				for vi in range(3):
					var vp_e: Vector2 = mantle_pos + Vector2(cos(anim_time * 9.0 + float(vi) * 2.1) * 30.0, sin(anim_time * 9.0 + float(vi) * 2.1) * 20.0) * s
					canvas.draw_circle(vp_e, 5.2 * s * er_t, Color(0.66, 0.33, 0.97, er_t * 0.78))

	# Venom Stacks / Venom Bubbles / Ink / Giant Bubble Trap overlays (Super Armor is rendered seamlessly in shader!)
	if venom_timer > 0.0:
		for vb_i in range(3):
			var vb_t: float = fmod(anim_time * 1.6 + float(vb_i) * 0.33, 1.0)
			var vb_x: float = ((-28.0 if vb_i == 0 else (28.0 if vb_i == 1 else 6.0)) + sin(anim_time * 7.0 + float(vb_i) * 2.1) * 6.0) * s
			var vb_y: float = (12.0 - vb_t * 58.0) * s
			var vb_p: Vector2 = mantle_pos + Vector2(vb_x, vb_y)
			var vb_a: float = (1.0 - vb_t) * 0.78
			canvas.draw_circle(vb_p, 4.2 * s, Color(0.0, 0.92, 1.0, vb_a * 0.45))
			canvas.draw_arc(vb_p, 4.2 * s, 0.0, TAU, 10, Color(0.55, 0.98, 1.0, vb_a), 1.5, aa)
	if venom_stacks > 0:
		for vs in range(venom_stacks):
			var va: float = anim_time * 5.0 + float(vs) * (TAU / float(venom_stacks))
			var vp: Vector2 = mantle_pos + Vector2(cos(va) * 52.0 * s, sin(va) * 28.0 * s)
			canvas.draw_circle(vp, 7.0, Color(0.0, 0.95, 1.0, 0.85))
			canvas.draw_arc(vp, 7.0, 0.0, TAU, 12, Color.WHITE, 2.0, aa)
	if ink_slow_timer > 0.0:
		canvas.draw_circle(mantle_pos + Vector2(-18.0, -14.0), 14.0, Color(0.1, 0.05, 0.2, 0.55))
		canvas.draw_circle(mantle_pos + Vector2(20.0, 8.0), 11.0, Color(0.1, 0.05, 0.2, 0.55))
	if is_bubble_trapped:
		var b_center := Vector2(0.0, -52.0 * s)
		canvas.draw_circle(b_center, 66.0 * s, Color(0.34, 0.94, 1.0, 0.28))
		canvas.draw_arc(b_center, 66.0 * s, 0.0, TAU, 28, Color(0.75, 0.98, 1.0, 0.92), 4.0, aa)
		canvas.draw_circle(b_center + Vector2(-22.0 * s, -22.0 * s), 12.0 * s, Color(1.0, 1.0, 1.0, 0.72))

	# Player tag badge above head (P1 / P2 / CPU) with subtle crisp rim
	var tag_y: float = -126.0 * s + bob_y
	var badge_col: Color = Color("#38bdf8") if player_idx == 0 else (Color("#f43f5e") if not is_ai else Color("#fb923c"))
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


func _draw_mantle(canvas: CanvasItem, colors: Dictionary, style: String, s: float, alpha_mult: float = 1.0) -> void:
	var aa: bool = not _use_web_fast_render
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

	var f: float = float(facing)
	var dims: Vector2 = _get_mantle_dims(style, s)
	var rx: float = dims.x
	var ry: float = dims.y
	var dome_off := Vector2(-f * 4.0 * s, -9.0 * s)
	var vel_lag: float = clampf(-velocity.x * 0.035, -14.0, 14.0) * s
	var inner_line_col := Color(outline_col.r, outline_col.g, outline_col.b, 0.56 * alpha_mult)

	# --- A. BACK ACCESSORIES (layered behind the mantle inside unified silhouette) ---
	if style == "titan":
		for t_i in range(2):
			var wave: float = sin(anim_time * 7.8 + float(t_i) * 1.5) * 9.0 * s
			var p0 := Vector2(-f * 32.0 * s, -13.0 * s + float(t_i) * 5.0 * s)
			var p1 := p0 + Vector2(-f * 20.0 * s + vel_lag * 0.4, -7.0 * s + wave * 0.45)
			var p2 := p0 + Vector2(-f * 42.0 * s + vel_lag * 0.8, 3.0 * s + wave)
			var p3 := p0 + Vector2(-f * 62.0 * s + vel_lag, 11.0 * s - wave * 0.5)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 6.2 * s, 2.0 * s, Color("#f59e0b", alpha_mult), inner_line_col, 1.4 * s)
	elif style == "mimic":
		for t_i in range(2):
			var wave: float = sin(anim_time * 7.2 + float(t_i) * 1.7) * 10.0 * s
			var p0 := Vector2(-f * 20.0 * s, 14.0 * s + float(t_i) * 4.0 * s)
			var p1 := p0 + Vector2(-f * 22.0 * s + vel_lag * 0.4, -4.0 * s + wave * 0.4)
			var p2 := p0 + Vector2(-f * 46.0 * s + vel_lag * 0.8, 8.0 * s + wave)
			var p3 := p0 + Vector2(-f * 68.0 * s + vel_lag, 16.0 * s - wave * 0.4)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 7.0 * s, 2.2 * s, Color("#0f766e", alpha_mult).lerp(acc_col, float(t_i) * 0.35), inner_line_col, 1.4 * s)
	elif style == "dumbo":
		var flap: float = sin(anim_time * (13.0 if not grounded else 6.2)) * 12.0 * s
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
			var sw: float = sin(anim_time * 9.0 + float(w_i) * 1.8) * 11.0 * s
			var p0 := dome_off + Vector2(-f * rx * 0.65, (-14.0 + float(w_i) * 14.0) * s)
			var p1 := p0 + Vector2(-f * 26.0 * s + vel_lag * 0.5, -14.0 * s + sw * 0.5)
			var p2 := p0 + Vector2(-f * 52.0 * s + vel_lag * 0.8, 4.0 * s - sw)
			var p3 := p0 + Vector2(-f * 74.0 * s + vel_lag, -18.0 * s + sw * 0.6)
			_draw_bezier_ribbon(canvas, p0, p1, p2, p3, 5.2 * s, 1.2 * s, Color(0.82, 0.99, 1.0, 0.68 * alpha_mult), Color(acc_col.r, acc_col.g, acc_col.b, 0.45 * alpha_mult), 1.3 * s)
	elif style == "fire":
		var glow_p: float = 0.78 + 0.22 * sin(anim_time * 11.0)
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
			var fl_sway: float = (sin(anim_time * 13.5 + ph) * 8.0 + vel_lag * 0.85) * s
			var p_base: Vector2 = dome_off + Vector2(float(spec["ox"]) * s, ry * float(spec["oy"]) + 6.0 * s)
			var ang: float = float(spec["ang"])
			var p_h: float = (float(spec["h"]) + sin(anim_time * 16.0 + ph * 1.4) * 5.5) * s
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

	# --- B. SCULPTED PAINTERLY 3-TONE MANTLE SILHOUETTE (cached 36-segment unit geometry!) ---
	var out_pad: float = (2.6 if _use_web_fast_render else 1.5) * s
	var out_a: float = (0.90 if _use_web_fast_render else 0.62) * alpha_mult
	_draw_cached_mantle(canvas, dome_off, rx + out_pad, ry + out_pad, style, f, Color(outline_col.r, outline_col.g, outline_col.b, out_a))
	_draw_cached_mantle(canvas, dome_off, rx, ry, style, f, body_col)

	# Full 3-tone painterly shading across both Web and Desktop (cached polygon, zero trig per frame!)
	_draw_cached_mantle(canvas, dome_off + Vector2(-f * 3.0 * s, 5.0 * s), rx * 0.93, ry * 0.88, style, f, Color(sh_col.r, sh_col.g, sh_col.b, 0.42 * alpha_mult))
	var bounce_col: Color = hi_col.lerp(acc_col, 0.24)
	_draw_ellipse(canvas, dome_off + Vector2(f * 5.0 * s, ry * 0.46), rx * 0.54, ry * 0.22, Color(bounce_col.r, bounce_col.g, bounce_col.b, 0.18 * alpha_mult))
	_draw_cached_mantle(canvas, dome_off + Vector2(f * 2.5 * s, -4.0 * s), rx * 0.84, ry * 0.78, style, f, body_col)

	# Glossy wet anime rim & soft top-edge specular sheen
	canvas.draw_arc(dome_off + Vector2(-f * 2.0 * s, -3.5 * s), minf(rx, ry) * 0.88, PI * 1.16, PI * 1.82, 18, Color(0.84, 0.99, 1.0, 0.46 * alpha_mult), 2.4 * s, aa)
	_draw_ellipse(canvas, dome_off + Vector2(-f * 9.0 * s, -ry * 0.44), rx * 0.36, ry * 0.21, Color(hi_col.r, hi_col.g, hi_col.b, 0.56 * alpha_mult))
	_draw_ellipse(canvas, dome_off + Vector2(-f * 13.5 * s, -ry * 0.55), rx * 0.12, ry * 0.08, Color(1.0, 1.0, 1.0, 0.82 * alpha_mult))

	# --- C. INTEGRATED SKIN PATTERNS & ORGANIC HEADGEAR ---
	if style == "blue_ringed":
		var ring_pts: Array[Vector2] = [
			Vector2(-15.0, -20.0), Vector2(12.0, -22.0), Vector2(-20.0, 2.0), Vector2(21.0, -4.0)
		]
		var pulse: float = 0.72 + 0.28 * sin(anim_time * 10.0)
		for rp in ring_pts:
			var p: Vector2 = dome_off + rp * s
			canvas.draw_circle(p, 9.2 * s, Color(acc_col.r, acc_col.g, acc_col.b, pulse * 0.25))
			canvas.draw_circle(p, 6.4 * s, Color(0.03, 0.10, 0.22, 0.78))
			canvas.draw_arc(p, 5.0 * s, 0.0, TAU, 16, Color(acc_col.r, acc_col.g, acc_col.b, pulse), 2.3 * s, aa)
		var z_a: float = anim_time * 6.5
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
			var ba: float = anim_time * 3.0 + float(b_i) * (TAU / 3.0)
			var bp: Vector2 = dome_off + Vector2(cos(ba) * 35.0 * s, -ry * 0.68 + sin(ba * 2.0) * 6.0 * s)
			canvas.draw_circle(bp, 4.8 * s, Color(acc_col.r, acc_col.g, acc_col.b, 0.45 * alpha_mult))
			canvas.draw_arc(bp, 4.8 * s, 0.0, TAU, 12, Color(0.92, 0.99, 1.0, 0.8 * alpha_mult), 1.4 * s, aa)
			canvas.draw_circle(bp + Vector2(-1.4 * s, -1.4 * s), 1.6 * s, Color(1.0, 1.0, 1.0, alpha_mult))
	elif style == "air":
		var crown_p: Vector2 = dome_off + Vector2(-f * 2.0 * s, -ry * 0.92)
		canvas.draw_arc(crown_p, 13.0 * s, anim_time * 3.0, anim_time * 3.0 + PI * 1.65, 16, Color(0.92, 0.99, 1.0, 0.85 * alpha_mult), 3.0 * s, aa)
		canvas.draw_arc(crown_p + Vector2(f * 8.0 * s, 4.0 * s), 7.5 * s, -anim_time * 4.0, -anim_time * 4.0 + PI * 1.5, 12, Color(acc_col.r, acc_col.g, acc_col.b, 0.9 * alpha_mult), 2.2 * s, aa)
		var front_w := sin(anim_time * 7.5) * 6.0 * s
		_draw_bezier_ribbon(
			canvas,
			dome_off + Vector2(f * rx * 0.65, -ry * 0.35),
			dome_off + Vector2(f * 8.0 * s, -ry * 0.72 + front_w * 0.5),
			dome_off + Vector2(-f * 26.0 * s, -ry * 0.52 - front_w),
			dome_off + Vector2(-f * 58.0 * s + vel_lag, -ry * 0.75 + front_w),
			4.6 * s, 1.2 * s, Color(0.94, 1.0, 1.0, 0.88 * alpha_mult), Color(acc_col.r, acc_col.g, acc_col.b, 0.55 * alpha_mult), 1.3 * s
		)
	elif style == "earth":
		# Organic contoured curved dome granite carapace (replaces harsh trapezoid & black bar)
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

		# Branching glowing emerald magma veins radiating organically from the crown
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

		# 3 Real 3D Dual-Facet Beveled Emerald Crystals nestled into dark stone sockets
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
		var lava_col := Color(1.0, 0.78, 0.22, (0.78 + 0.22 * sin(anim_time * 12.0)) * alpha_mult)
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
			dome_off + Vector2(vel_lag * 0.65, -ry * 1.18 + sin(anim_time * 15.0) * 3.0 * s),
			15.0 * s,
			vel_lag * 0.6,
			Color(1.0, 0.48, 0.08, 0.90 * alpha_mult),
			Color(1.0, 0.82, 0.25, 0.94 * alpha_mult),
			Color(1.0, 0.98, 0.78, 0.96 * alpha_mult),
			true
		)
		for e_i in range(4):
			var ep_t: float = fmod(anim_time * 1.8 + float(e_i) * 0.25, 1.0)
			var ex: float = dome_off.x + sin(anim_time * 6.0 + float(e_i) * 1.9) * 24.0 * s + vel_lag * ep_t
			var ey: float = dome_off.y - ry * 0.75 - ep_t * 36.0 * s
			canvas.draw_circle(Vector2(ex, ey), (3.4 - ep_t * 2.2) * s, Color(1.0, 0.88 - ep_t * 0.4, 0.2, (1.0 - ep_t) * alpha_mult))
	elif style == "water":
		var caust_a: float = (0.35 + 0.18 * sin(anim_time * 5.0)) * alpha_mult
		canvas.draw_arc(dome_off + Vector2(-f * 6.0 * s, -6.0 * s), rx * 0.56, 0.2, 2.5, 12, Color(0.82, 0.99, 1.0, caust_a), 2.2 * s, aa)
		var w_base: Vector2 = dome_off + Vector2(0.0, -ry * 0.78)
		var wave_sway: float = sin(anim_time * 5.5) * 3.5 * s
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
			var da: float = anim_time * 3.6 + float(d_i) * (TAU / 3.0)
			var dp: Vector2 = dome_off + Vector2(cos(da) * 36.0 * s, sin(da) * 14.0 * s - 22.0 * s)
			canvas.draw_circle(dp, 3.8 * s, Color(0.80, 0.99, 1.0, 0.78 * alpha_mult))
			canvas.draw_circle(dp + Vector2(-1.0 * s, -1.0 * s), 1.4 * s, Color(1.0, 1.0, 1.0, alpha_mult))
	elif style == "kraken":
		# Primordial Dorsal Void Fins + Bioluminescent Runic Markings!
		var p2_glow: float = 0.78 + 0.22 * sin(anim_time * (12.0 if boss_phase >= 2 else 5.5))
		var fin_col: Color = Color(0.72, 0.18, 0.56, 0.85 * alpha_mult) if boss_phase >= 2 else Color(0.32, 0.14, 0.62, 0.85 * alpha_mult)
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
		var rune_col := Color(1.0, 0.42, 0.48, 0.90 * p2_glow * alpha_mult) if boss_phase >= 2 else Color(0.82, 0.45, 1.0, 0.84 * p2_glow * alpha_mult)
		for side in [-1.0, 1.0]:
			canvas.draw_polyline(PackedVector2Array([
				dome_off + Vector2(side * rx * 0.62, -16.0 * s),
				dome_off + Vector2(side * rx * 0.34, -6.0 * s),
				dome_off + Vector2(side * rx * 0.54, 8.0 * s),
			]), rune_col, 2.5 * s, aa)

	# Ancient Fossil Bone & Gold Crown for Abyssos Boss!
	if is_boss:
		var cr_y: float = dome_off.y - ry * 0.84
		var bone_col := Color("#e7d8c5")
		var gem_col: Color = Color("#fb7185") if boss_phase >= 2 else Color("#a855f7")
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

	# --- D. SCULPTED ANIME CEPHALOPOD EYES (pure octopus face, zero cartoon mouth) ---
	_draw_expressive_eyes(canvas, colors, style, s, f, alpha_mult)


func _draw_expressive_eyes(canvas: CanvasItem, colors: Dictionary, style: String, s: float, f: float, alpha_mult: float) -> void:
	var aa: bool = not _use_web_fast_render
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
	var combat_glare: bool = (state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE, State.GRAPPLE_HOLD]) or rage_active or (style == "kraken" and boss_phase >= 2)

	var base_w: float = (11.2 if is_cute else (10.4 if is_sleek else 10.8)) * s
	var base_h: float = (9.8 if is_cute else (6.6 if is_sleek else (7.6 if is_fierce else 8.4))) * s
	if combat_glare and not is_cute:
		base_h *= 0.86

	# 3/4 perspective placement: rear/inner eye slightly smaller than front eye
	var eye_specs: Array = [
		{"pos": Vector2(f * 3.5 * s, 2.5 * s), "w": base_w * 0.90, "h": base_h * 0.96, "side": -1.0},
		{"pos": Vector2(f * 23.5 * s, 2.0 * s), "w": base_w * 1.04, "h": base_h, "side": 1.0},
	]

	for es in eye_specs:
		var e_pos: Vector2 = es["pos"]
		var ew: float = float(es["w"])
		var eh: float = float(es["h"])
		var side: float = float(es["side"]) # -1 = inner eye, +1 = outer eye

		if state == State.KO:
			var dx: float = ew * 0.62
			var dy: float = eh * 0.65
			canvas.draw_line(e_pos + Vector2(-dx, -dy), e_pos + Vector2(dx, dy), outline_col, 3.2 * s, aa)
			canvas.draw_line(e_pos + Vector2(dx, -dy), e_pos + Vector2(-dx, dy), outline_col, 3.2 * s, aa)
			continue

		if state == State.HITSTUN or state == State.KNOCKDOWN:
			# Crisp anime '> <' squeezed wince arcs
			var sgn: float = -side * f
			var w_pts := PackedVector2Array([
				e_pos + Vector2(-sgn * ew * 0.55, -eh * 0.55),
				e_pos + Vector2(sgn * ew * 0.45, 0.0),
				e_pos + Vector2(-sgn * ew * 0.55, eh * 0.55),
			])
			canvas.draw_polyline(w_pts, outline_col, 3.0 * s, aa)
			continue

		if state == State.TAUNT or state == State.VICTORY:
			# Happy confident '^ ^' curved squint
			var arc_h: PackedVector2Array = GameState.sample_cubic_bezier(
				e_pos + Vector2(-ew * 0.72, eh * 0.25),
				e_pos + Vector2(-ew * 0.24, -eh * 0.75),
				e_pos + Vector2(ew * 0.24, -eh * 0.75),
				e_pos + Vector2(ew * 0.72, eh * 0.25),
				8
			)
			canvas.draw_polyline(arc_h, outline_col, 3.2 * s, aa)
			continue

		if blink_duration > 0.0:
			var blink_pts: PackedVector2Array = GameState.sample_cubic_bezier(
				e_pos + Vector2(-ew * 0.78, 0.5 * s),
				e_pos + Vector2(-ew * 0.25, eh * 0.38),
				e_pos + Vector2(ew * 0.25, eh * 0.38),
				e_pos + Vector2(ew * 0.78, 0.5 * s),
				8
			)
			canvas.draw_polyline(blink_pts, outline_col, 2.8 * s, aa)
			continue

		# Sculpted almond/fierce/cute Bezier eye contour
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

		# Soft dark socket rim + bright sclera fill + subtle upper eyelid shadow
		canvas.draw_colored_polygon(_expand_poly(eye_poly, e_pos, 1.3 * s), Color(outline_col.r, outline_col.g, outline_col.b, 0.72 * alpha_mult))
		canvas.draw_colored_polygon(eye_poly, sclera_col)
		var upper_sh := PackedVector2Array()
		upper_sh.append_array(top_curve)
		upper_sh.append(e_pos + Vector2(ew * 0.85, right_y + eh * 0.32))
		upper_sh.append(e_pos + Vector2(0.0, -eh * 0.32))
		upper_sh.append(e_pos + Vector2(-ew * 0.85, left_y + eh * 0.32))
		canvas.draw_colored_polygon(upper_sh, Color(sh_col.r * 0.75, sh_col.g * 0.75, sh_col.b * 0.95, 0.24 * alpha_mult))

		# 3-layer luminous iris + authentic horizontal octopus slit pupil
		var look: Vector2 = Vector2(clampf(eye_look_target.x, -1.0, 1.0) * ew * 0.26, clampf(eye_look_target.y, -0.7, 0.7) * eh * 0.20)
		var iris_pos: Vector2 = e_pos + look
		var iris_rx: float = minf(ew, eh) * 0.68
		var iris_ry: float = minf(ew, eh) * 0.74
		_draw_ellipse(canvas, iris_pos, iris_rx, iris_ry, iris_outer)
		_draw_ellipse(canvas, iris_pos + Vector2(0.0, iris_ry * 0.18), iris_rx * 0.74, iris_ry * 0.62, iris_inner)

		# Octopus horizontal bar-slit pupil (vertical oval for cute dumbo!)
		if is_cute:
			_draw_ellipse(canvas, iris_pos, iris_rx * 0.44, iris_ry * 0.56, pupil_col)
		else:
			_draw_ellipse(canvas, iris_pos, iris_rx * 0.62, iris_ry * 0.28, pupil_col)

		# Crisp anime dual white specular catchlights
		canvas.draw_circle(iris_pos + Vector2(-iris_rx * 0.42, -iris_ry * 0.42), maxf(1.8 * s, iris_rx * 0.34), Color(1.0, 1.0, 1.0, 0.95 * alpha_mult))
		canvas.draw_circle(iris_pos + Vector2(iris_rx * 0.36, iris_ry * 0.34), maxf(1.0 * s, iris_rx * 0.17), Color(1.0, 1.0, 1.0, 0.85 * alpha_mult))

		# Upper eyelid lash line + tailored expressive curved brow
		canvas.draw_polyline(top_curve, outline_col, (2.4 if is_cute else 2.8) * s, aa)
		if not is_cute:
			var brow_lift: float = -eh * (0.55 if combat_glare else 0.78)
			var brow_slope: float = (3.6 if combat_glare else (2.4 if is_fierce else 1.4)) * s
			var inner_b: Vector2 = e_pos + Vector2(-side * f * ew * 0.88, brow_lift + brow_slope)
			var outer_b: Vector2 = e_pos + Vector2(side * f * ew * 0.86, brow_lift - brow_slope * 0.6)
			var mid_b: Vector2 = inner_b.lerp(outer_b, 0.5) + Vector2(0.0, -2.2 * s)
			var brow_pts := GameState.sample_cubic_bezier(inner_b, inner_b.lerp(mid_b, 0.6), mid_b.lerp(outer_b, 0.6), outer_b, 7)
			canvas.draw_polyline(brow_pts, outline_col, (3.1 if is_fierce else 2.4) * s, aa)

	# Abyssos's Iconic 3rd Forehead Eye (blazes brighter in Phase 2!)
	if style == "kraken" and state != State.KO:
		var third_pos := Vector2(f * 10.0 * s, -22.0 * s)
		var ew3: float = 8.2 * s * (1.22 if boss_phase >= 2 else 1.0)
		var eh3: float = 12.0 * s * (1.22 if boss_phase >= 2 else 1.0)
		var diamond := PackedVector2Array([
			third_pos + Vector2(0.0, -eh3),
			third_pos + Vector2(ew3, 0.0),
			third_pos + Vector2(0.0, eh3),
			third_pos + Vector2(-ew3, 0.0),
		])
		var glow3 := Color(1.0, 0.32, 0.42, 0.42 * alpha_mult) if boss_phase >= 2 else Color(1.0, 0.78, 0.22, 0.32 * alpha_mult)
		canvas.draw_circle(third_pos, eh3 * 1.15, glow3)
		canvas.draw_colored_polygon(_expand_poly(diamond, third_pos, 1.8 * s), outline_col)
		canvas.draw_colored_polygon(diamond, Color("#fef08a", alpha_mult))
		_draw_ellipse(canvas, third_pos, ew3 * 0.34, eh3 * 0.56, Color("#dc2626", alpha_mult))
		canvas.draw_circle(third_pos + Vector2(-1.6 * s, -3.0 * s), 2.2 * s, Color(1.0, 1.0, 1.0, alpha_mult))


func _get_mantle_dims(style: String, s: float) -> Vector2:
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


func _get_mantle_unit_poly(style: String, f: float) -> PackedVector2Array:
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


func _draw_bezier_ribbon(canvas: CanvasItem, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, r0: float, r1: float, col: Color, outline_col: Color, outline_w: float) -> void:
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


func _expand_poly(pts: PackedVector2Array, center: Vector2, pad: float) -> PackedVector2Array:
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


class _FighterBodyCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_body_inside_group(self)


class _FighterOverlayCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_overlay_layer(self)
