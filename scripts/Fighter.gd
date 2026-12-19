class_name Fighter
extends Node2D
## Core fighting-game octopus fighter state machine with 8-arm allocation, OCTO-FLOW moveset,
## combo scaling, Anchor Armor, Suction Grapple, Wall Cling/Bounce, and Venom/Ink/Burn debuffs.
## Rendering and signature trait state updates are delegated to FighterRenderer and FighterTraits.

signal attack_hit_attempt(attacker: Fighter, move_data: Dictionary, hitbox_world: Rect2)
signal spawn_projectile(proj: Projectile)
signal spawn_vfx(kind: String, pos: Vector2, color: Color, text: String)
signal super_triggered(attacker: Fighter)
signal wall_bounced(fighter: Fighter)
signal burst_triggered(fighter: Fighter)
signal floor_decal_requested(x_pos: float, kind: String, col: Color)
signal boss_phase2_triggered(boss: Fighter)
signal ink_veil_requested(fighter: Fighter)
signal ink_synergy_requested(fighter: Fighter)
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
var ink_drop_cd: float = 0.0
var ink_synergy_cd: float = 0.0
var grappled_by: Fighter = null
var grapple_hold_elapsed: float = 0.0
var grapple_pummel_done: bool = false
var grapple_pummel_vis_t: float = 0.0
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
var hitstop_shake_x: float = 0.0
var _intro_alpha: float = 1.0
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
var _mantle_sprite: Sprite2D = null
var _mantle_mat: ShaderMaterial = null
var _expr_canvas: Node2D = null
var _front_arms_canvas: Node2D = null
var _tentacle_mat: ShaderMaterial = null
var _tentacle_tex: Texture2D = null
var _has_painted_tentacles: bool = false
var _overlay_canvas: Node2D = null
var _renderer: FighterRenderer = null
var fighter_palette: int = 0
var _has_painted_mantle: bool = false
var blink_timer: float = 3.2
var blink_duration: float = 0.0
var _cached_bob_y: float = 0.0
var _cached_tilt: float = 0.0
# Purely visual neck-pivot spring states (never mutate simulation/hitbox/replay state)
var _vis_head_off: Vector2 = Vector2.ZERO
var _vis_head_tilt: float = 0.0
var _vis_turn_sx: float = 1.0
var _vis_wobble: float = 0.0
var _vis_shear_x: float = 0.0
var _vis_prev_facing: int = 1
var _vis_prev_grounded: bool = true
var _vfx_accum_rage: float = 0.0
var _vfx_accum_dash: float = 0.0
var _vfx_accum_trait: float = 0.0
var intro_timer: float = 0.0
var intro_duration: float = 0.0
var intro_start_x: float = 0.0
var intro_target_x: float = 0.0
var intro_bubble_cd: float = 0.0
var intro_landed: bool = false
var preview_mode: bool = false
var _preview_pose_timer: float = 0.0
var elem_react_kind: String = ""
var elem_react_timer: float = 0.0
var elem_react_dur: float = 0.36


func _ready() -> void:
	_ensure_render_layers()


func _get_renderer() -> FighterRenderer:
	if _renderer == null:
		_renderer = FighterRenderer.new()
	return _renderer


func _ensure_render_layers() -> void:
	_get_renderer().ensure_render_layers(self)


func _queue_all_redraws() -> void:
	_get_renderer().queue_all_redraws(self)


func _get_stage_rim_color() -> Color:
	return FighterRenderer.get_stage_rim_color(active_stage_id)


func _update_body_shader_uniforms() -> void:
	_get_renderer().update_body_shader_uniforms(self)


## Initializes fighter identity, palette, base stats, and render layers, then resets for round 1.
func setup(p_idx: int, fighter_id: int, p_is_ai: bool, start_x: float, start_facing: int, palette_idx: int = 0, boss_mode: bool = false) -> void:
	_ensure_render_layers()
	player_idx = p_idx
	is_ai = p_is_ai
	is_boss = boss_mode
	fighter_palette = palette_idx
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
	_get_renderer().configure_mantle_sprite(self)
	max_hp = roundf(float(data["max_hp"]) * GameState.get_match_hp_mult())
	hp = max_hp
	ink = 20.0
	stat_max_combo = 0
	stat_total_dmg = 0
	stat_parries = 0
	stat_grapples = 0
	stat_supers = 0
	reset_for_round(start_x, start_facing, true)


## Applies Arcade Blessings, stage hazard modifiers, and difficulty HP/damage tuning before combat begins.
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


## Resets HP, timers, debuffs, arm allocations, and position for the start of a round.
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
	ink_drop_cd = 0.0
	ink_synergy_cd = 0.0
	grappled_by = null
	grapple_hold_elapsed = 0.0
	grapple_pummel_done = false
	grapple_pummel_vis_t = 0.0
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
	_cached_bob_y = 0.0
	_cached_tilt = 0.0
	_vis_head_off = Vector2.ZERO
	_vis_head_tilt = 0.0
	_vis_turn_sx = 1.0
	_vis_wobble = 0.0
	_vis_shear_x = 0.0
	_vis_prev_facing = start_facing
	_vis_prev_grounded = true
	_reset_trait_for_round()
	arm_system = ArmSystem.new()
	_ensure_render_layers()
	_update_cached_posture(0.0)
	_update_body_shader_uniforms()
	_queue_all_redraws()


func _reset_trait_for_round() -> void:
	FighterTraits.reset_for_round(self)


func get_trait_hud_info() -> Dictionary:
	return FighterTraits.get_hud_info(self)


func on_blaze_block_pressure() -> void:
	FighterTraits.on_blaze_block_pressure(self)


func on_aqua_evade_projectile() -> void:
	FighterTraits.on_aqua_evade_projectile(self)


func on_projectile_hit_connected(proj_kind: String) -> void:
	FighterTraits.on_projectile_hit_connected(self, proj_kind)


## Temporarily restricts up to 2 opponent arms via Tentacle Clash entanglement, trimming reach cleanly.
func apply_entangle(duration: float, arms: int = 2) -> void:
	if state == State.KO:
		return
	entangle_timer = maxf(entangle_timer, duration)
	entangled_arms = clampi(maxi(entangled_arms, arms), 0, 2)
	SfxPlayer.play("grapple", 0.06, -5.0, 1.35, position.x)
	spawn_vfx.emit("hit_light", position + Vector2(0.0, -54.0), Color("#a855f7"), "")
	spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#c084fc"), GameState.t("entangled_call"))


## Grants Wall-Break Momentum speed/ink bonus to the attacker upon shattering an arena boundary.
func grant_wall_break_momentum(duration: float = 8.0) -> void:
	momentum_timer = maxf(momentum_timer, duration)
	ink = minf(INK_MAX, ink + 30.0)
	spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#ffd166"), "")


## Returns true if the fighter is actively guarding or locked in blockstun.
func is_guarding() -> bool:
	return state == State.BLOCKSTUN or (block_held and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR])


## Returns true when holding a low/crouching guard that stops lows but loses to overheads.
func is_crouch_guarding() -> bool:
	return is_guarding() and (state == State.CROUCH_ANCHOR or crouch_block_held)


func is_anchored() -> bool:
	return grounded and state == State.CROUCH_ANCHOR


## Computes the fighter's world-space hurtbox Rect2 (lowered when crouching or Aqua sliding).
func get_hurtbox_world() -> Rect2:
	var s: float = float(data["body_scale"])
	var is_sliding: bool = (state in [State.ATTACK_ACTIVE, State.ATTACK_STARTUP] and str(current_move.get("tag", "")) == "water_slide")
	var h: float = (62.0 if is_sliding else (86.0 if state == State.CROUCH_ANCHOR else 112.0)) * s
	var w: float = 68.0 * s
	return Rect2(position.x - w * 0.5, position.y - h, w, h)


func get_strike_visual_point() -> Vector2:
	return position + arm_system.get_active_strike_tip_local()


## Returns the active world-space hitbox Rect2 during ATTACK_ACTIVE, or an empty Rect2 otherwise.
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


## Advances one deterministic physics/state-machine tick: timers, inputs, moves, IK arms, and shader uniforms.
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
			SfxPlayer.play("rage", 0.04, -4.0, -1.0, position.x)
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
		SfxPlayer.play("burst", 0.04, -3.0, -1.0, position.x)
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
	if ink_drop_cd > 0.0:
		ink_drop_cd = maxf(0.0, ink_drop_cd - dt)
	if ink_synergy_cd > 0.0:
		ink_synergy_cd = maxf(0.0, ink_synergy_cd - dt)
	if grapple_pummel_vis_t > 0.0:
		grapple_pummel_vis_t = maxf(0.0, grapple_pummel_vis_t - dt)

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
			# Held by opponent's suction arms until thrown; defender can live-tech in the first 0.16s!
			velocity = Vector2.ZERO
			if can_control and grappled_by != null and is_instance_valid(grappled_by) and grappled_by.state == State.GRAPPLE_HOLD:
				if grappled_by.grapple_hold_elapsed <= 0.16 and bool(inp.get("grapple_just", false)):
					var atk_f: Fighter = grappled_by
					var kb_d: float = 1.0 if position.x >= atk_f.position.x else -1.0
					grappled_by = null
					is_bubble_trapped = false
					state = State.IDLE
					velocity.x = kb_d * 280.0
					atk_f.grapple_target = null
					atk_f.current_move = {}
					atk_f.state = State.IDLE
					atk_f.velocity.x = -kb_d * 280.0
					SfxPlayer.play("grapple", 0.05, -4.0, 1.35)
					var mid_p: Vector2 = position.lerp(atk_f.position, 0.5) + Vector2(0.0, -56.0)
					spawn_vfx.emit("ring", mid_p, Color("#38bdf8"), "")
					spawn_vfx.emit("bubble_pop", mid_p, Color("#38bdf8"), "")
					spawn_vfx.emit("callout", mid_p + Vector2(0.0, -76.0), Color("#38bdf8"), GameState.t("tech_break"))

		State.GRAPPLE_HOLD:
			state_timer -= dt
			grapple_hold_elapsed += dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 12.0, 0.0, 1.0))
			if can_control:
				var h_mx: float = float(inp.get("move_x", 0.0))
				if h_mx * float(facing) < -0.45:
					throw_dir_choice = -1
				elif h_mx * float(facing) > 0.45:
					throw_dir_choice = 1
				elif bool(inp.get("down", false)):
					throw_dir_choice = 2
				# Mid-hold Suction Pummel (transfers 28 dmg from release to mid-hold + 6 Ink, identical total dmg!)
				if (not grapple_pummel_done) and grapple_hold_elapsed >= 0.16 and state_timer > 0.06 and is_instance_valid(grapple_target):
					if bool(inp.get("light_just", false)) or bool(inp.get("heavy_just", false)):
						grapple_pummel_done = true
						grapple_pummel_vis_t = 0.16
						var pummel_dmg: float = 28.0
						grapple_target.hp = maxf(1.0, grapple_target.hp - pummel_dmg)
						grapple_target.flash_timer = 0.11
						grapple_target.flash_color = Color("#fde047")
						stat_total_dmg += int(pummel_dmg)
						ink = minf(INK_MAX, ink + 6.0)
						SfxPlayer.play("suction_pummel", 0.04, -3.0, 1.08, grapple_target.position.x)
						spawn_vfx.emit("hit_light", grapple_target.position + Vector2(0.0, -54.0), data["colors"]["accent"], "")
						spawn_vfx.emit("callout", grapple_target.position + Vector2(0.0, -118.0), Color("#fde047"), GameState.t("pummel_call"))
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

	var landed_this_tick: bool = (not _vis_prev_grounded and grounded)
	_vis_prev_grounded = grounded
	if landed_this_tick:
		_vis_wobble = maxf(_vis_wobble, 0.65)
	_update_cached_posture(dt)

	arm_system.update_arms(
		dt,
		facing,
		Vector2(_vis_head_off.x, _cached_bob_y + _vis_head_off.y),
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
		_vis_head_tilt,
		squash,
		state == State.JET_DASH,
		dash_dir,
		entangled_arms,
		state == State.WALL_CLING,
		wall_cling_side,
		FighterRenderer.get_collar_half_width(data),
		FighterRenderer.get_neck_height(data)
	)
	for step_pos in arm_system.step_dust_events:
		spawn_vfx.emit("foot_dust", step_pos, data["colors"]["accent"], "")
	_update_body_shader_uniforms()
	_queue_all_redraws()


## Enters the character-unique round-intro entrance animation toward target_x.
func start_round_intro(target_x: float, from_offset_x: float, dur: float) -> void:
	intro_target_x = target_x
	intro_start_x = target_x + from_offset_x
	intro_duration = maxf(0.05, dur)
	intro_timer = intro_duration
	intro_bubble_cd = 0.0
	intro_landed = false
	hitstop_shake_x = 0.0
	var cname: String = "abyssos" if is_boss else str(data.get("codename", "titan"))
	var is_first_intro: bool = absf(from_offset_x) > 80.0
	if not is_first_intro:
		_intro_alpha = 1.0
		position = Vector2(intro_start_x, FLOOR_Y)
		velocity = Vector2(signf(-from_offset_x) * 200.0, 0.0)
		grounded = true
		state = State.IDLE
		squash = Vector2(1.10, 0.90)
		return
	_intro_alpha = 0.0 if cname == "mirage" else 1.0
	match cname:
		"titan":
			position = Vector2(target_x + signf(from_offset_x) * 65.0, FLOOR_Y - 220.0)
			grounded = false
			velocity = Vector2(0.0, 340.0)
		"spark":
			position = Vector2(target_x + signf(from_offset_x) * 280.0, FLOOR_Y - 12.0)
			grounded = false
			velocity = Vector2(signf(-from_offset_x) * 520.0, 0.0)
		"mirage":
			position = Vector2(target_x, FLOOR_Y)
			grounded = true
			velocity = Vector2.ZERO
			spawn_vfx.emit("ink_burst", Vector2(target_x, FLOOR_Y - 56.0), data["colors"]["accent"], "")
		"cloud":
			position = Vector2(target_x + signf(from_offset_x) * 140.0, FLOOR_Y - 185.0)
			grounded = false
			velocity = Vector2(signf(-from_offset_x) * 140.0, 120.0)
		"zephyr":
			position = Vector2(target_x + signf(from_offset_x) * 240.0, FLOOR_Y - 140.0)
			grounded = false
			velocity = Vector2(signf(-from_offset_x) * 300.0, 80.0)
		"terra":
			position = Vector2(target_x, FLOOR_Y + 48.0)
			grounded = true
			velocity = Vector2.ZERO
			spawn_vfx.emit("hit_earth", Vector2(target_x, FLOOR_Y - 8.0), data["colors"]["accent"], "")
		"blaze":
			position = Vector2(target_x + signf(from_offset_x) * 180.0, FLOOR_Y - 205.0)
			grounded = false
			velocity = Vector2(signf(-from_offset_x) * 220.0, 260.0)
			spawn_vfx.emit("rage_flame", position + Vector2(0.0, -40.0), data["colors"]["accent"], "")
		"aqua":
			position = Vector2(target_x + signf(from_offset_x) * 270.0, FLOOR_Y)
			grounded = true
			velocity = Vector2(signf(-from_offset_x) * 420.0, 0.0)
			spawn_vfx.emit("hit_water", Vector2(position.x, FLOOR_Y - 18.0), data["colors"]["accent"], "")
		_: # abyssos / boss
			position = Vector2(target_x, FLOOR_Y - 190.0)
			grounded = false
			velocity = Vector2(0.0, 140.0)
			spawn_vfx.emit("super_ring", Vector2(target_x, FLOOR_Y - 120.0), data["colors"]["accent"], "")
	state = State.IDLE
	squash = Vector2(1.16, 0.86)


## Advances the character-unique round-intro entrance animation and eye/arm motion.
func step_intro_visual(dt: float) -> void:
	if data.is_empty():
		return
	anim_time += dt
	flash_timer = maxf(0.0, flash_timer - dt)
	squash = squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	var cname: String = "abyssos" if is_boss else str(data.get("codename", "titan"))
	var is_first_intro: bool = absf(intro_target_x - intro_start_x) > 80.0
	if intro_duration > 0.0 and intro_timer > 0.0:
		intro_timer = maxf(0.0, intro_timer - dt)
		var prog: float = clampf(1.0 - (intro_timer / intro_duration), 0.0, 1.0)
		if prog < 0.78:
			var s_prog: float = prog / 0.78
			var ease_c: float = 1.0 - pow(1.0 - s_prog, 3.0)
			intro_bubble_cd -= dt
			if not is_first_intro:
				_intro_alpha = 1.0
				position.x = lerpf(intro_start_x, intro_target_x, ease_c)
				position.y = FLOOR_Y - sin(s_prog * PI) * 10.0
				grounded = s_prog > 0.85
			else:
				match cname:
					"titan":
						position.x = lerpf(intro_start_x, intro_target_x, ease_c)
						position.y = lerpf(FLOOR_Y - 220.0, FLOOR_Y, s_prog * s_prog)
						grounded = false
						velocity = Vector2(0.0, 380.0 * s_prog)
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.16
							spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -40.0), data["colors"]["accent"], "")
					"spark":
						var dir_s: float = signf(intro_target_x - intro_start_x)
						if s_prog < 0.48:
							position.x = lerpf(intro_start_x, intro_target_x - dir_s * 110.0, s_prog / 0.48)
						else:
							position.x = lerpf(intro_target_x - dir_s * 110.0, intro_target_x, (s_prog - 0.48) / 0.52)
						position.y = FLOOR_Y - absf(sin(s_prog * TAU)) * 18.0
						grounded = false
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.16
							spawn_vfx.emit("hit_electric", position + Vector2(0.0, -42.0), data["colors"]["accent"], "")
					"mirage":
						_intro_alpha = clampf(s_prog * 1.15, 0.0, 1.0)
						position = Vector2(intro_target_x, FLOOR_Y)
						grounded = true
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.24
							spawn_vfx.emit("ink_burst", position + Vector2(0.0, -48.0), data["colors"]["accent"], "")
					"cloud":
						position.x = lerpf(intro_start_x, intro_target_x, ease_c)
						position.y = lerpf(FLOOR_Y - 185.0, FLOOR_Y, ease_c) - sin(s_prog * PI * 2.0) * 14.0
						grounded = false
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.16
							spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -34.0), data["colors"]["accent"], "")
					"zephyr":
						position.x = lerpf(intro_start_x, intro_target_x, ease_c)
						position.y = lerpf(FLOOR_Y - 140.0, FLOOR_Y, ease_c) + sin(s_prog * PI * 3.0) * 20.0 * (1.0 - s_prog)
						grounded = false
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.18
							spawn_vfx.emit("hit_air", position + Vector2(0.0, -44.0), data["colors"]["accent"], "")
					"terra":
						position.x = intro_target_x
						position.y = lerpf(FLOOR_Y + 48.0, FLOOR_Y, ease_c)
						grounded = true
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.22
							spawn_vfx.emit("foot_dust", Vector2(intro_target_x, FLOOR_Y), data["colors"]["accent"], "")
					"blaze":
						position.x = lerpf(intro_start_x, intro_target_x, ease_c)
						position.y = lerpf(FLOOR_Y - 205.0, FLOOR_Y, s_prog * s_prog)
						grounded = false
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.14
							spawn_vfx.emit("rage_flame", position + Vector2(0.0, -40.0), data["colors"]["accent"], "")
					"aqua":
						position.x = lerpf(intro_start_x, intro_target_x, ease_c)
						position.y = FLOOR_Y
						grounded = true
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.16
							spawn_vfx.emit("hit_water", Vector2(position.x, FLOOR_Y - 14.0), data["colors"]["accent"], "")
					_: # abyssos / boss
						position.x = intro_target_x
						position.y = lerpf(FLOOR_Y - 190.0, FLOOR_Y, ease_c)
						grounded = false
						if intro_bubble_cd <= 0.0:
							intro_bubble_cd = 0.22
							spawn_vfx.emit("hit_void", position + Vector2(0.0, -56.0), data["colors"]["accent"], "")
		else:
			_intro_alpha = 1.0
			position.x = intro_target_x
			position.y = FLOOR_Y
			grounded = true
			velocity = Vector2.ZERO
			if not intro_landed:
				intro_landed = true
				squash = Vector2(1.32, 0.72) if cname in ["titan", "terra", "abyssos"] else Vector2(1.22, 0.80)
				state = State.TAUNT
				spawn_vfx.emit("land_puff", position, data["colors"]["accent"], "")
				if is_first_intro:
					match cname:
						"titan", "terra": spawn_vfx.emit("hit_earth", position, data["colors"]["accent"], "")
						"blaze": spawn_vfx.emit("hit_fire", position + Vector2(0.0, -24.0), data["colors"]["accent"], "")
						"aqua": spawn_vfx.emit("hit_water", position + Vector2(0.0, -18.0), data["colors"]["accent"], "")
						"spark": spawn_vfx.emit("hit_electric", position + Vector2(0.0, -34.0), data["colors"]["accent"], "")
						"abyssos": spawn_vfx.emit("hit_void", position + Vector2(0.0, -48.0), data["colors"]["accent"], "")
	else:
		_intro_alpha = 1.0
		position.x = intro_target_x
		position.y = FLOOR_Y
		grounded = true
		velocity = Vector2.ZERO
		state = State.IDLE
	_update_cached_posture(dt)
	arm_system.update_arms(
		dt,
		facing,
		Vector2(_vis_head_off.x, _cached_bob_y + _vis_head_off.y),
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
		_vis_head_tilt,
		squash,
		false,
		facing,
		0,
		false,
		0,
		FighterRenderer.get_collar_half_width(data),
		FighterRenderer.get_neck_height(data)
	)
	_update_body_shader_uniforms()
	_queue_all_redraws()


## Snaps to the round start stance cleanly once the intro sequence finishes.
func finish_round_intro() -> void:
	intro_timer = 0.0
	intro_duration = 0.0
	_intro_alpha = 1.0
	hitstop_shake_x = 0.0
	position = Vector2(intro_target_x, FLOOR_Y)
	velocity = Vector2.ZERO
	grounded = true
	state = State.IDLE


## Initializes this Fighter node as a lightweight live animated UI showcase preview (no combat HUD badge or physics).
func setup_preview(fighter_id: int, start_facing: int, palette_idx: int = 0, boss_mode: bool = false) -> void:
	var keep_pos: Vector2 = position
	setup(0, fighter_id, false, 0.0, start_facing, palette_idx, boss_mode)
	preview_mode = true
	_preview_pose_timer = 0.0
	position = keep_pos
	velocity = Vector2.ZERO
	grounded = true
	state = State.IDLE
	current_move = {}
	step_preview(0.016)


## Updates palette colors live on an active UI preview Fighter without recreating the node.
func set_preview_palette(fighter_id: int, palette_idx: int, boss_mode: bool = false) -> void:
	fighter_palette = palette_idx
	if not boss_mode:
		data["colors"] = FighterRoster.get_palette_colors(fighter_id, palette_idx)
	_get_renderer().configure_mantle_sprite(self)
	squash = Vector2(1.12, 0.90)
	_update_body_shader_uniforms()
	_queue_all_redraws()


## Triggers a short non-combat showcase pose ("taunt" or "strike") on an active UI preview Fighter.
func trigger_preview_pose(kind: String = "taunt", dur: float = 0.56) -> void:
	var pose_dur: float = maxf(0.15, dur)
	_preview_pose_timer = pose_dur
	state_timer = pose_dur
	if kind == "strike":
		state = State.ATTACK_ACTIVE
		current_move = {"tag": "heavy_punch", "damage": 65, "arms_used": 3, "active": pose_dur}
		squash = Vector2(1.18, 0.86)
	else:
		state = State.TAUNT
		current_move = {}
		squash = Vector2(1.14, 0.88)


## Advances procedural breathing, blinking, arm sway, and optional showcase pose for UI previews.
func step_preview(dt: float) -> void:
	if data.is_empty():
		return
	anim_time += dt
	flash_timer = maxf(0.0, flash_timer - dt)
	squash = squash.lerp(Vector2.ONE, minf(1.0, dt * 11.0))
	blink_timer -= dt
	if blink_timer <= 0.0:
		blink_duration = 0.12
		blink_timer = randf_range(2.6, 5.2)
	if blink_duration > 0.0:
		blink_duration = maxf(0.0, blink_duration - dt)
	if _preview_pose_timer > 0.0:
		_preview_pose_timer = maxf(0.0, _preview_pose_timer - dt)
		state_timer = _preview_pose_timer
		if _preview_pose_timer <= 0.0:
			state = State.IDLE
			current_move = {}
	_update_cached_posture(dt)
	var atk_info: Dictionary = _get_arm_attack_info()
	arm_system.update_arms(
		dt,
		facing,
		Vector2(_vis_head_off.x, _cached_bob_y + _vis_head_off.y),
		Vector2.ZERO,
		true,
		0.0,
		false,
		false,
		false,
		false,
		atk_info,
		Vector2.ZERO,
		0,
		float(data["arm_reach"]),
		float(data["body_scale"]),
		float(data.get("hover_height", 0.0)) > 0.0,
		state == State.TAUNT,
		str(data["style"]),
		position,
		_vis_head_tilt,
		squash,
		false,
		facing,
		0,
		false,
		0,
		FighterRenderer.get_collar_half_width(data),
		FighterRenderer.get_neck_height(data)
	)
	_update_body_shader_uniforms()
	_queue_all_redraws()


## Flashes an elemental status tint reaction on hit (electric, fire, ink, void, etc.).
func trigger_element_reaction(style: String, dur: float = 0.36) -> void:
	elem_react_kind = style
	elem_react_dur = maxf(0.12, dur)
	elem_react_timer = elem_react_dur


## Animates procedural posture and arm trailing during Wall-Break cutscene transitions.
func step_cutscene_visual(dt: float) -> void:
	if data.is_empty():
		return
	anim_time += dt
	flash_timer = maxf(0.0, flash_timer - dt)
	squash = squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	_update_cached_posture(dt)
	arm_system.update_arms(
		dt,
		facing,
		Vector2(_vis_head_off.x, _cached_bob_y + _vis_head_off.y),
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
		_vis_head_tilt,
		squash,
		false,
		facing,
		entangled_arms,
		false,
		0,
		FighterRenderer.get_collar_half_width(data),
		FighterRenderer.get_neck_height(data)
	)
	_update_body_shader_uniforms()
	_queue_all_redraws()


func _step_archetype_trait(dt: float, codename: String) -> void:
	FighterTraits.step_trait(self, dt, codename)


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
	SfxPlayer.play("wall_bounce", 0.06, -4.0, -1.0, position.x)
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
				"damage": 88.0 * pwr,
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
				"damage": 43.0 * pwr,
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
				"damage": 46.0 * pwr,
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
				"damage": 72.0 * pwr,
				"multi_hits": 3,
				"hit_interval": 0.13,
				"reach": 182.0,
				"y_offset": -58.0,
				"height": 130.0,
				"centered": true,
				"spawn_proj": "double_shockwave",
				"proj_dmg": 52.0 * pwr,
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
				"damage": 64.0 * pwr,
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
				"proj_dmg": 84.0 * pwr,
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

	# Trigger elemental Ink Pool synergy when executing a Special or Heavy inside own Ink Pool!
	if in_ink_veil and ink_synergy_cd <= 0.0 and str(m.get("tag", "")) != "ink_veil":
		var can_syn: bool = bool(m.get("is_special", false)) or (bool(m.get("heavy", false)) and not bool(m.get("is_grapple", false)) and not bool(m.get("is_super", false)))
		if can_syn:
			ink_synergy_cd = 1.1
			ink_synergy_requested.emit(self)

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
	SfxPlayer.play("whiff", 0.12, -11.0, -1.0, position.x)
	if bool(m.get("heavy", false)) and not bool(m.get("is_super", false)):
		SfxPlayer.play_vocal(str(data.get("codename", "")), "attack", position.x)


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

	FighterTraits.on_active_move_triggers(self, opponent)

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


## Emits attack_hit_attempt during active strike frames when multi_hits_left > 0.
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


## Updates attacker combo state, cancel eligibility, and grapple hold transition when a strike connects.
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
	FighterTraits.on_melee_hit_connected(self, codename)
	if was_grapple and is_instance_valid(target):
		stat_grapples += 1
		grapple_target = target
		state = State.GRAPPLE_HOLD
		state_timer = 0.38
		grapple_hold_elapsed = 0.0
		grapple_pummel_done = false
		target.grappled_by = self
		target.enter_grappled(codename == "cloud")


## Places the defender into GRAPPLED state when caught by a throw or bubble trap.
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
		grapple_target.grappled_by = null
		var codename: String = str(data.get("codename", ""))
		var dmg: float = float(current_move.get("damage", 112.0))
		if grapple_pummel_done:
			dmg = maxf(24.0, dmg - 28.0)
			grapple_pummel_done = false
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
		elif throw_dir_choice == 1:
			# Directional Forward Power Toss drives foe harder toward the wall for Wall-Bounce setups!
			throw_kb = Vector2(float(facing) * 490.0, -240.0)
			SfxPlayer.play("heavy_hit", 0.05, -3.5)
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
			FighterTraits.on_aqua_throw(self)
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
	_vis_wobble = maxf(_vis_wobble, 1.0)
	velocity = kb / float(data["weight"])
	grounded = false
	if hp <= 0.0:
		_enter_ko(kb)
	else:
		state = State.KNOCKDOWN
		state_timer = 0.45


## Resolves incoming strike/projectile damage, guard/parry checks, super armor, debuffs, knockback, and KO.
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
				FighterTraits.on_parry(self, codename)
				invuln_timer = 0.14
				state = State.IDLE
				velocity.x = kb_dir_x * 90.0
				flash_timer = 0.16
				flash_color = Color("#00f5d4")
				squash = Vector2(1.18, 0.90)
				SfxPlayer.play("parry", 0.03, -4.0, -1.0, position.x)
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
				_vis_wobble = maxf(_vis_wobble, 0.90)
				SfxPlayer.play("guard_crush", 0.04, -2.5, 1.0, position.x)
				SfxPlayer.play_announcer("guard_crush")
				spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -140.0), Color("#fbbf24"), GameState.t("call_crush"))
				return {"result": "hit", "damage": crush_dmg}
			FighterTraits.on_terra_heavy_block(self, attacker, is_heavy, is_super)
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
				_vis_wobble = maxf(_vis_wobble, 0.90)
				SfxPlayer.play("guard_crush", 0.04, -2.5, 1.0, position.x)
				SfxPlayer.play_announcer("guard_crush")
				spawn_vfx.emit("super_ring", position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -142.0), Color("#fbbf24"), GameState.t("guard_break"))
				return {"result": "hit", "damage": chip}
			state = State.BLOCKSTUN
			state_timer = blockstun_dur
			velocity.x = kb_dir_x * kb_vec.x * (0.28 if is_anchored() else 0.45) / float(data["weight"])
			squash = Vector2(0.88, 1.12)
			_vis_wobble = maxf(_vis_wobble, 0.45)
			flash_timer = 0.08
			flash_color = Color("#7ef7ff")
			SfxPlayer.play("block", 0.08, -6.0, -1.0, position.x)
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
		FighterTraits.on_armor_absorb(self, codename)
		var armor_dmg: int = int(roundf(raw_damage * 0.5))
		hp = maxf(1.0, hp - float(armor_dmg))
		flash_timer = 0.14
		flash_color = Color("#ffd700")
		_vis_wobble = maxf(_vis_wobble, 0.80)
		SfxPlayer.play("block", 0.05, -5.0, -1.0, position.x)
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
	_vis_wobble = maxf(_vis_wobble, 1.0)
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
	return _get_renderer().get_body_posture(self)


func _update_cached_posture(dt: float = 0.0) -> void:
	var p: Dictionary = _get_body_posture()
	_cached_bob_y = float(p["bob_y"])
	_cached_tilt = float(p["tilt"])
	_get_renderer().step_visual_springs(self, dt)


func _draw() -> void:
	_get_renderer().draw_base_aura(self)


func _draw_body_inside_group(canvas: CanvasItem) -> void:
	_get_renderer().draw_body_inside_group(self, canvas)


func _draw_front_arms_layer(canvas: CanvasItem) -> void:
	_get_renderer().draw_front_arms_layer(self, canvas)


func _draw_expr_layer(canvas: CanvasItem) -> void:
	_get_renderer().draw_painted_expressions(self, canvas)


func _draw_overlay_layer(canvas: CanvasItem) -> void:
	_get_renderer().draw_overlay_layer(self, canvas)


class _FighterBodyCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_body_inside_group(self)


class _FighterExprCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_expr_layer(self)


class _FighterFrontArmsCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_front_arms_layer(self)


class _FighterOverlayCanvas extends Node2D:
	var owner_fighter: Fighter = null

	func _draw() -> void:
		if owner_fighter != null:
			owner_fighter._draw_overlay_layer(self)
