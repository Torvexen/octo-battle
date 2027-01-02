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
signal reversal_triggered(fighter: Fighter)

enum HitHeight { MID, HIGH, LOW, OVERHEAD }
enum ArmStance { BALANCED, BARRAGE, ANCHOR }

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
var arm_stance: int = ArmStance.BALANCED
var stance_cooldown: float = 0.0
var _test_stance_lock: bool = false
var _special_ex_upgraded: bool = false
var _move_elapsed: float = 0.0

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
var buf_back: bool = false
var counter_hits_left: int = 0
var light_chain_step: int = 0
var parry_window: float = 0.0
var parry_cooldown: float = 0.0
var reversal_window: float = 0.0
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
var _barrage_linger: float = 0.0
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
var _pending_spec_mode: int = 0 # 0=normal, 1=free special, 2=EX special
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
var skip_visual_step: bool = false
var _sh_cache_key: String = ""
var _sh_last_flash: float = -1.0
var _sh_last_armor: float = -1.0
var _sh_last_rage: float = -1.0
var _sh_last_alpha: float = -1.0
var _sh_last_fcol: Color = Color(-1.0, -1.0, -1.0, -1.0)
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
var _vis_acc_state: Dictionary = {}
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
	FighterAccessories.reset(self)
	afterimage_timer = 0.0
	footstep_timer = 0.0
	bull_rush_hit_done = false
	is_bubble_trapped = false
	buf_action = ""
	buf_timer = 0.0
	light_chain_step = 0
	parry_window = 0.0
	parry_cooldown = 0.0
	reversal_window = 0.0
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
	_barrage_linger = 0.0
	arm_stance = ArmStance.BALANCED
	stance_cooldown = 0.0
	_special_ex_upgraded = false
	_move_elapsed = 0.0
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
	var is_sliding: bool = (state in [State.ATTACK_ACTIVE, State.ATTACK_STARTUP] and (str(current_move.get("tag", "")) == "water_slide" or bool(current_move.get("low_slide_evade", false))))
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
			spawn_vfx.emit("bubble_pop", position + Vector2(GameState.vrandf_range(-24.0, 24.0), -52.0), Color("#ffd166"), "")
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
	if _barrage_linger > 0.0:
		_barrage_linger = maxf(0.0, _barrage_linger - dt)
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
	if reversal_window > 0.0:
		reversal_window = maxf(0.0, reversal_window - dt)
	if grapple_tech_timer > 0.0:
		grapple_tech_timer = maxf(0.0, grapple_tech_timer - dt)
	if stance_cooldown > 0.0:
		stance_cooldown = maxf(0.0, stance_cooldown - dt)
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
			spawn_vfx.emit("rage_flame", position + Vector2(GameState.vrandf_range(-24.0, 24.0), -46.0), Color("#fbbf24"), "")
	if can_control and state != State.KO and state != State.VICTORY and ink_gain_lock_timer <= 0.0:
		var mom_ink: float = 1.35 if momentum_timer > 0.0 else 1.0
		ink = minf(INK_MAX, ink + (3.8 if rage_active else 1.9) * ink_gain_mult * mom_ink * dt)

	# Emergency Ink Burst (combo escape once per round - supports dedicated button, S+Grab chord, or smart INK button!)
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
			spawn_vfx.emit("bubble_pop", position + Vector2(GameState.vrandf_range(-20, 20), -64), Color("#00e5ff"), "")
	if burn_timer > 0.0 and state != State.KO:
		burn_timer -= dt
		burn_tick += dt
		if burn_tick >= 0.45:
			burn_tick -= 0.45
			hp = maxf(1.0, hp - 4.0)
			flash_timer = 0.08
			flash_color = Color("#fb923c")
			spawn_vfx.emit("rage_flame", position + Vector2(GameState.vrandf_range(-20, 20), -58), Color("#fb923c"), "")
	if ink_slow_timer > 0.0:
		ink_slow_timer = maxf(0.0, ink_slow_timer - dt)
	if ink_drop_cd > 0.0:
		ink_drop_cd = maxf(0.0, ink_drop_cd - dt)
	if ink_synergy_cd > 0.0:
		ink_synergy_cd = maxf(0.0, ink_synergy_cd - dt)
	if grapple_pummel_vis_t > 0.0:
		grapple_pummel_vis_t = maxf(0.0, grapple_pummel_vis_t - dt)

	# Fade universal painted-mantle silhouette afterimages
	var af_i: int = afterimages.size() - 1
	while af_i >= 0:
		afterimages[af_i]["age"] = float(afterimages[af_i]["age"]) + dt
		if float(afterimages[af_i]["age"]) >= 0.22:
			afterimages.remove_at(af_i)
		af_i -= 1

	var codename: String = str(data.get("codename", ""))
	var is_ex_move: bool = bool(current_move.get("is_ex_special", false))
	var is_sup_move: bool = bool(current_move.get("is_super", false))
	var want_ghost: bool = state != State.KO and (
		state == State.JET_DASH
		or ((is_ex_move or is_sup_move) and state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE])
		or ((codename == "spark" or arm_stance == ArmStance.BARRAGE or momentum_timer > 0.0) and state in [State.WALK, State.AIRBORNE, State.ATTACK_ACTIVE] and absf(velocity.x) > 320.0)
	)
	if want_ghost:
		afterimage_timer -= dt
		if afterimage_timer <= 0.0:
			afterimage_timer = 0.052 if _use_web_fast_render else 0.042
			var acc_col: Color = data["colors"]["accent"]
			var ghost_tint: Color = Color("#fde047") if is_ex_move else (Color("#ff4d6d").lerp(acc_col, 0.45) if is_sup_move else acc_col.lerp(Color.WHITE, 0.22))
			afterimages.append({
				"pos": position,
				"facing": facing,
				"neck_pos": _mantle_sprite.position if _mantle_sprite != null else Vector2(0.0, -76.0),
				"head_tilt": _vis_head_tilt,
				"spr_scale": _mantle_sprite.scale if _mantle_sprite != null else Vector2(0.36, 0.36),
				"spr_offset": _mantle_sprite.offset if _mantle_sprite != null else Vector2(-40.0, -80.0),
				"tint": ghost_tint,
				"age": 0.0,
			})
			while afterimages.size() > 4:
				afterimages.remove_at(0)
	elif codename == "titan" and state == State.WALK and grounded:
		footstep_timer -= dt
		if footstep_timer <= 0.0:
			footstep_timer = 0.30
			spawn_vfx.emit("bubble_pop", position + Vector2(GameState.vrandf_range(-24, 24), -4.0), Color("#d6b47c"), "")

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

	# Stationary Down-Guard: holding Down anchors & guards in place without moving!
	# Holding Back while threatened still auto-guards standing/overhead attacks; dedicated Guard button also works.
	var holding_back: bool = (move_x * float(facing) < -0.5)
	var proj_threat: bool = bool(inp.get("proj_threat", false))
	var opp_threatening: bool = proj_threat or (opponent != null and opponent.state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE, State.JET_DASH])
	block_held = can_control and (block_btn or (down_held and grounded and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR]) or (holding_back and opp_threatening and grounded))
	crouch_block_held = block_held and down_held
	# Automatic Living 8-Arm Stance (evaluated AFTER block_held so frame-1 Guard/Down immediately gets ANCHOR Parry!):
	if is_guarding() or state == State.CROUCH_ANCHOR:
		_barrage_linger = 0.0
	elif (combo_hits >= 1 and combo_display_timer > 0.0) or overwhelm_timer > 0.0:
		_barrage_linger = 1.15
	if not _test_stance_lock:
		var next_st: int = ArmStance.BALANCED
		if is_guarding() or state == State.CROUCH_ANCHOR:
			next_st = ArmStance.ANCHOR
		elif _barrage_linger > 0.0 or momentum_timer > 0.0 or rage_active:
			next_st = ArmStance.BARRAGE
		if next_st != arm_stance:
			var prev_st: int = arm_stance
			arm_stance = next_st
			if next_st == ArmStance.BARRAGE and prev_st != ArmStance.BARRAGE and stance_cooldown <= 0.0:
				stance_cooldown = 1.2
				spawn_vfx.emit("bubble_pop", position + Vector2(0.0, -52.0), Color("#f97316"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#f97316"), GameState.t("stance_barrage"))
	var now_cg: bool = is_crouch_guarding()
	if block_held and now_cg != prev_crouch_guard:
		guard_switch_grace = 0.10
	prev_crouch_guard = now_cg
	if not is_guarding() and guard_regen_delay <= 0.0:
		var gr_mult: float = 1.35 if arm_stance == ArmStance.ANCHOR else 1.0
		guard_hp = minf(100.0, guard_hp + 24.0 * gr_mult * dt)

	# Rising edge of Guard opens a crisp Perfect Parry window (ignored when pressing an attack button so 2S spam cannot auto-parry!)
	var atk_pressed_edge: bool = bool(inp.get("light_just", false)) or bool(inp.get("heavy_just", false)) or bool(inp.get("special_just", false)) or bool(inp.get("grapple_just", false))
	if block_held and not prev_block_held and not atk_pressed_edge and parry_cooldown <= 0.0 and state in [State.IDLE, State.WALK, State.CROUCH_ANCHOR]:
		if not is_ai or bool(inp.get("ai_allow_parry", false)):
			var st_parry_adj: float = 0.028 if arm_stance == ArmStance.ANCHOR else (-0.02 if arm_stance == ArmStance.BARRAGE else 0.0)
			parry_window = maxf(0.075, (0.135 if codename == "aqua" else 0.100) + parry_bonus_window + st_parry_adj)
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
				reversal_window = 0.11

		State.KNOCKDOWN:
			state_timer -= dt
			velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 6.0, 0.0, 1.0))
			_apply_physics(dt)
			if grounded and state_timer <= 0.0:
				state = State.GETUP
				state_timer = 0.24
				invuln_timer = 0.30
				reversal_window = 0.26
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
					var r_rush: Dictionary = opponent.receive_hit(48.0, float(dash_dir), Vector2(170.0, -110.0), 0.30, 0.16, true, false, false, false, false, false, self)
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
			_move_elapsed += dt
			# Zero-lag Hold-Special to EX upgrade (scaled threshold so even fastest 0.08s specials can upgrade cleanly!)
			var ex_thresh: float = minf(0.055, float(current_move.get("startup", 0.12)) * 0.60)
			if bool(current_move.get("is_special", false)) and not bool(current_move.get("is_ex_special", false)) and not _special_ex_upgraded and bool(inp.get("special_held", false)) and _move_elapsed >= ex_thresh and ink >= SPECIAL_COST:
				_special_ex_upgraded = true
				ink = maxf(0.0, ink - SPECIAL_COST)
				current_move["is_ex_special"] = true
				current_move["is_free_special"] = false
				if float(current_move.get("damage", 0.0)) > 0.0:
					current_move["damage"] = float(current_move["damage"]) * 1.30
					super_armor_hits = maxi(super_armor_hits, 1)
				if float(current_move.get("proj_dmg", 0.0)) > 0.0:
					current_move["proj_dmg"] = float(current_move["proj_dmg"]) * 1.30
				SfxPlayer.play("rage", 0.05, -7.0, 1.25, position.x)
				spawn_vfx.emit("super_ring", position + Vector2(0.0, -54.0), Color("#ffd166"), "")
				spawn_vfx.emit("callout", position + Vector2(0.0, -138.0), Color("#ffd166"), GameState.t("ex_call"))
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
	if counter_hits_left > 0 and not (state in [State.ATTACK_STARTUP, State.ATTACK_ACTIVE]):
		counter_hits_left = 0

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
		spawn_vfx.emit("foot_dust", position, data["colors"]["accent"], "")
	if not skip_visual_step:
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
		FighterRenderer.get_neck_height(data),
		arm_stance,
		skip_visual_step
	)
	if skip_visual_step:
		return
	for step_pos in arm_system.step_dust_events:
		spawn_vfx.emit("foot_dust", step_pos, data["colors"]["accent"], "")
	_update_body_shader_uniforms()
	_queue_all_redraws()


func start_round_intro(target_x: float, from_offset_x: float, dur: float) -> void:
	FighterShowcase.start_round_intro(self, target_x, from_offset_x, dur)



func step_intro_visual(dt: float) -> void:
	FighterShowcase.step_intro_visual(self, dt)



func finish_round_intro() -> void:
	FighterShowcase.finish_round_intro(self)



func setup_preview(fighter_id: int, start_facing: int, palette_idx: int = 0, boss_mode: bool = false) -> void:
	FighterShowcase.setup_preview(self, fighter_id, start_facing, palette_idx, boss_mode)



func set_preview_palette(fighter_id: int, palette_idx: int, boss_mode: bool = false) -> void:
	FighterShowcase.set_preview_palette(self, fighter_id, palette_idx, boss_mode)



func trigger_preview_pose(kind: String = "taunt", dur: float = 0.56) -> void:
	FighterShowcase.trigger_preview_pose(self, kind, dur)



func step_preview(dt: float) -> void:
	FighterShowcase.step_preview(self, dt)



func trigger_element_reaction(style: String, dur: float = 0.36) -> void:
	FighterShowcase.trigger_element_reaction(self, style, dur)



func step_cutscene_visual(
	dt: float,
	attack_info_override: Dictionary = {},
	vis_vel_override: Variant = null,
	grounded_override: Variant = null
) -> void:
	FighterShowcase.step_cutscene_visual(self, dt, attack_info_override, vis_vel_override, grounded_override)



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
	if arm_system != null:
		if arm_stance == ArmStance.BARRAGE:
			spd *= 0.93
		elif arm_stance == ArmStance.ANCHOR:
			spd *= 0.95
		elif arm_system.count_move >= 4 and entangled_arms == 0:
			spd *= 1.06
		if entangled_arms == 1:
			spd *= 0.92
		elif entangled_arms >= 2:
			spd *= 0.84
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

		if up_just and can_control and not bool(inp.get("heavy_just", false)):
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
		if grounded:
			spawn_vfx.emit("foot_dust", position, data["colors"]["accent"], "")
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
	spawn_vfx.emit("bounce_lift", position + Vector2(0.0, -48.0), Color("#ffd166"), "")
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
		buf_timer = 0.20
		buf_down = bool(inp.get("down", false))
		buf_up = bool(inp.get("up_held", false)) or bool(inp.get("up_just", false))
		var b_mx: float = float(inp.get("move_x", 0.0)) * float(facing)
		buf_forward = (b_mx > 0.35)
		buf_back = (b_mx < -0.35)


func _clear_buffer() -> void:
	buf_action = ""
	buf_timer = 0.0
	buf_forward = false
	buf_back = false


func _merge_buffered_input(inp: Dictionary) -> Dictionary:
	if buf_timer <= 0.0 or buf_action == "":
		return inp
	var merged: Dictionary = inp.duplicate()
	if absf(float(merged.get("move_x", 0.0))) < 0.2:
		if buf_forward:
			merged["move_x"] = float(facing)
		elif buf_back:
			merged["move_x"] = -float(facing)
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

	# 1b. Blaze 6S Rekka step 1 cancels directly into Low (Down+S) or Overhead (S) finisher!
	if cur_tag == "spec_rekka_1" and bool(eff.get("special_just", false)):
		_clear_buffer()
		var rek2: Dictionary = MoveData.build_rekka_2(bool(eff.get("down", false)), float(data["speed_mult"]), float(data["power_mult"]), trait_value >= 60.0)
		_begin_move(rek2)
		return true

	# 2. Anti-Air / Launcher Jump-Cancel & Zephyr Universal Air-Chase Jump-Cancel!
	var can_jump_chase: bool = bool(current_move.get("jump_cancel", false)) or (cur_tag in ["anti_air", "mimic_manta"]) or (str(data.get("codename", "")) == "zephyr" and cur_tag in ["light2", "light3", "light4", "air_cutter", "cmd_4l_check", "cmd_4h_launcher"])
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
		spawn_vfx.emit("air_chase_ring", position + Vector2(0.0, -24.0), data["colors"]["accent"], "")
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

	# 4. Light attacks branch cleanly into 5H / 6H / 4H / 2H / 8H!
	if cur_tag in ["light", "light2", "light3", "light4", "light5", "poke", "cmd_6l_jab", "cmd_6l_double", "cmd_4l_check", "low", "air_light"] and bool(eff.get("heavy_just", false)):
		_clear_buffer()
		_start_heavy(eff)
		return true

	# 5. Light Target Combo (3-Hit normal, or 5-Hit Rapid Barrage for Spark!)
	var max_chain: int = int(data.get("max_light_chain", 3))
	if grounded and cur_tag in ["light", "poke", "cmd_6l_jab", "cmd_6l_double", "light2", "light3", "light4"] and light_chain_step < max_chain and bool(eff.get("light_just", false)):
		_clear_buffer()
		_start_light(eff)
		return true

	return false


func _start_light(inp: Dictionary) -> void:
	FighterMoves.start_light(self, inp)



func _start_heavy(inp: Dictionary) -> void:
	FighterMoves.start_heavy(self, inp)



func _start_grapple(inp: Dictionary = {}) -> void:
	FighterMoves.start_grapple(self, inp)


func _start_special(inp: Dictionary, opponent: Fighter) -> void:
	FighterMoves.start_special(self, inp, opponent)



func _start_super(_opponent: Fighter) -> void:
	FighterMoves.start_super(self, _opponent)



func _begin_move(move_dict: Dictionary) -> void:
	if reversal_window > 0.0 and (bool(move_dict.get("is_special", false)) or bool(move_dict.get("is_super", false)) or str(move_dict.get("tag", "")).begins_with("cmd_4s_")):
		reversal_window = 0.0
		reversal_triggered.emit(self)
	FighterCombat.begin_move(self, move_dict)



func _enter_attack_active(opponent: Fighter) -> void:
	FighterCombat.enter_attack_active(self, opponent)



func _update_attack_movement(dt: float) -> void:
	FighterCombat.update_attack_movement(self, dt)



func emit_active_hit_if_ready(dt: float) -> void:
	FighterCombat.emit_active_hit_if_ready(self, dt)



func notify_hit_connected(was_grapple: bool, target: Fighter) -> void:
	FighterCombat.notify_hit_connected(self, was_grapple, target)



func enter_grappled(bubble_trap: bool = false) -> void:
	FighterCombat.enter_grappled(self, bubble_trap)



func _release_grapple_throw() -> void:
	FighterCombat.release_grapple_throw(self)



func register_combo_hit(dmg_dealt: int) -> void:
	FighterCombat.register_combo_hit(self, dmg_dealt)



func apply_direct_throw_damage(raw_damage: float, kb: Vector2, attacker: Fighter) -> void:
	FighterCombat.apply_direct_throw_damage(self, raw_damage, kb, attacker)



func receive_hit(raw_damage: float, 	kb_dir_x: float, 	kb_vec: Vector2, 	hitstun_dur: float, 	blockstun_dur: float, 	is_heavy: bool, 	is_super: bool, 	is_grapple: bool, 	applies_venom: bool, 	applies_ink: bool, 	causes_knockdown: bool, 	attacker: Fighter, 	applies_burn: bool = false, 	guard_crush: bool = false, 	hit_height: int = HitHeight.MID, 	starter_scale: float = 1.0) -> Dictionary:
	return FighterCombat.receive_hit(self, raw_damage, kb_dir_x, kb_vec, hitstun_dur, blockstun_dur, is_heavy, is_super, is_grapple, applies_venom, applies_ink, causes_knockdown, attacker, applies_burn, guard_crush, hit_height, starter_scale)



func _enter_ko(kb: Vector2) -> void:
	FighterCombat.enter_ko(self, kb)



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


func _exit_tree() -> void:
	if _body_canvas != null:
		_body_canvas.owner_fighter = null
	if _expr_canvas != null:
		_expr_canvas.owner_fighter = null
	if _front_arms_canvas != null:
		_front_arms_canvas.owner_fighter = null
	if _overlay_canvas != null:
		_overlay_canvas.owner_fighter = null
	grapple_target = null
	grappled_by = null


func _draw() -> void:
	_get_renderer().draw_base_aura(self)


func _draw_body_inside_group(canvas: CanvasItem) -> void:
	_get_renderer().draw_body_inside_group(self, canvas)


func _draw_front_arms_layer(canvas: CanvasItem) -> void:
	_get_renderer().draw_front_arms_layer(self, canvas)


func _draw_expr_layer(canvas: CanvasItem) -> void:
	_get_renderer().draw_painted_expressions(self, canvas)


## Captures a deterministic snapshot of all simulation fields for Rollback Netcode resimulation.
func save_state() -> Dictionary:
	var arm_snap: Dictionary = {}
	if arm_system != null:
		arm_snap = {
			"roles": arm_system.roles.duplicate(),
			"count_move": arm_system.count_move,
			"count_free": arm_system.count_free,
			"count_atk": arm_system.count_atk,
			"count_grd": arm_system.count_grd,
			"count_grp": arm_system.count_grp,
			"count_entangled": arm_system.count_entangled,
			"count_wall": arm_system.count_wall,
			"walk_phase": arm_system.walk_phase,
			"gait_phase": arm_system.gait_phase,
			"walk_blend": arm_system.walk_blend,
			"anim_time": arm_system.anim_time,
		}
	return {
		"position": position,
		"velocity": velocity,
		"facing": facing,
		"hp": hp,
		"max_hp": max_hp,
		"ink": ink,
		"state": state,
		"state_timer": state_timer,
		"grounded": grounded,
		"rage_active": rage_active,
		"rage_announced": rage_announced,
		"burst_ready": burst_ready,
		"arm_stance": arm_stance,
		"stance_cooldown": stance_cooldown,
		"stat_max_combo": stat_max_combo,
		"stat_total_dmg": stat_total_dmg,
		"stat_parries": stat_parries,
		"stat_grapples": stat_grapples,
		"stat_supers": stat_supers,
		"air_flaps_left": air_flaps_left,
		"air_dashes_left": air_dashes_left,
		"dash_cooldown": dash_cooldown,
		"dash_dir": dash_dir,
		"last_tap_dir": last_tap_dir,
		"last_tap_timer": last_tap_timer,
		"light_buf_timer": light_buf_timer,
		"heavy_buf_timer": heavy_buf_timer,
		"invuln_timer": invuln_timer,
		"super_armor_hits": super_armor_hits,
		"round_armor_hits": round_armor_hits,
		"glide_held": glide_held,
		"venom_stacks": venom_stacks,
		"venom_stack_timer": venom_stack_timer,
		"camo_alpha": camo_alpha,
		"bull_rush_hit_done": bull_rush_hit_done,
		"is_bubble_trapped": is_bubble_trapped,
		"wall_cling_side": wall_cling_side,
		"wall_cling_timer": wall_cling_timer,
		"wall_cling_used": wall_cling_used,
		"entangle_timer": entangle_timer,
		"entangled_arms": entangled_arms,
		"momentum_timer": momentum_timer,
		"in_ink_veil": in_ink_veil,
		"in_enemy_veil": in_enemy_veil,
		"ink_drop_cd": ink_drop_cd,
		"ink_synergy_cd": ink_synergy_cd,
		"grappled_by_idx": grappled_by.player_idx if (grappled_by != null and is_instance_valid(grappled_by)) else -1,
		"grapple_target_idx": grapple_target.player_idx if (grapple_target != null and is_instance_valid(grapple_target)) else -1,
		"grapple_hold_elapsed": grapple_hold_elapsed,
		"grapple_pummel_done": grapple_pummel_done,
		"vent_cooldown": vent_cooldown,
		"trait_value": trait_value,
		"trait_max": trait_max,
		"trait_timer": trait_timer,
		"trait_active_flag": trait_active_flag,
		"buf_action": buf_action,
		"buf_timer": buf_timer,
		"buf_down": buf_down,
		"buf_up": buf_up,
		"buf_forward": buf_forward,
		"buf_back": buf_back,
		"counter_hits_left": counter_hits_left,
		"light_chain_step": light_chain_step,
		"parry_window": parry_window,
		"parry_cooldown": parry_cooldown,
		"reversal_window": reversal_window,
		"prev_block_held": prev_block_held,
		"grapple_tech_timer": grapple_tech_timer,
		"wall_bounce_used": wall_bounce_used,
		"wakeup_roll_dir": wakeup_roll_dir,
		"guard_hp": guard_hp,
		"guard_regen_delay": guard_regen_delay,
		"guard_switch_grace": guard_switch_grace,
		"prev_crouch_guard": prev_crouch_guard,
		"crouch_block_held": crouch_block_held,
		"special_cooldown": special_cooldown,
		"special_cooldown_max": special_cooldown_max,
		"free_proj_active": free_proj_active,
		"ex_prime_timer": ex_prime_timer,
		"ink_gain_lock_timer": ink_gain_lock_timer,
		"surge_used_this_combo": surge_used_this_combo,
		"combo_starter_scale": combo_starter_scale,
		"post_surge_scale": post_surge_scale,
		"overwhelm_timer": overwhelm_timer,
		"throw_dir_choice": throw_dir_choice,
		"current_move": current_move.duplicate(true) if not current_move.is_empty() else {},
		"multi_hit_timer": multi_hit_timer,
		"multi_hits_left": multi_hits_left,
		"cancel_window": cancel_window,
		"venom_timer": venom_timer,
		"venom_tick": venom_tick,
		"burn_timer": burn_timer,
		"burn_tick": burn_tick,
		"ink_slow_timer": ink_slow_timer,
		"_pending_spec_mode": _pending_spec_mode,
		"combo_hits": combo_hits,
		"combo_damage": combo_damage,
		"combo_display_timer": combo_display_timer,
		"block_held": block_held,
		"anim_time": anim_time,
		"arm_system": arm_snap,
	}


## Restores all simulation fields from a snapshot produced by save_state(), re-linking grapple references via opp.
func load_state(s: Dictionary, opp: Fighter) -> void:
	position = Vector2(s["position"])
	velocity = Vector2(s["velocity"])
	facing = int(s["facing"])
	hp = float(s["hp"])
	max_hp = float(s["max_hp"])
	ink = float(s["ink"])
	state = int(s["state"])
	state_timer = float(s["state_timer"])
	grounded = bool(s["grounded"])
	rage_active = bool(s["rage_active"])
	rage_announced = bool(s["rage_announced"])
	burst_ready = bool(s["burst_ready"])
	arm_stance = int(s["arm_stance"])
	stance_cooldown = float(s["stance_cooldown"])
	stat_max_combo = int(s["stat_max_combo"])
	stat_total_dmg = int(s["stat_total_dmg"])
	stat_parries = int(s["stat_parries"])
	stat_grapples = int(s["stat_grapples"])
	stat_supers = int(s["stat_supers"])
	air_flaps_left = int(s["air_flaps_left"])
	air_dashes_left = int(s["air_dashes_left"])
	dash_cooldown = float(s["dash_cooldown"])
	dash_dir = int(s["dash_dir"])
	last_tap_dir = int(s["last_tap_dir"])
	last_tap_timer = float(s["last_tap_timer"])
	light_buf_timer = float(s["light_buf_timer"])
	heavy_buf_timer = float(s["heavy_buf_timer"])
	invuln_timer = float(s["invuln_timer"])
	super_armor_hits = int(s["super_armor_hits"])
	round_armor_hits = int(s["round_armor_hits"])
	glide_held = bool(s["glide_held"])
	venom_stacks = int(s["venom_stacks"])
	venom_stack_timer = float(s["venom_stack_timer"])
	camo_alpha = float(s["camo_alpha"])
	bull_rush_hit_done = bool(s["bull_rush_hit_done"])
	is_bubble_trapped = bool(s["is_bubble_trapped"])
	wall_cling_side = int(s["wall_cling_side"])
	wall_cling_timer = float(s["wall_cling_timer"])
	wall_cling_used = bool(s["wall_cling_used"])
	entangle_timer = float(s["entangle_timer"])
	entangled_arms = int(s["entangled_arms"])
	momentum_timer = float(s["momentum_timer"])
	in_ink_veil = bool(s["in_ink_veil"])
	in_enemy_veil = bool(s["in_enemy_veil"])
	ink_drop_cd = float(s["ink_drop_cd"])
	ink_synergy_cd = float(s["ink_synergy_cd"])
	var gby_idx: int = int(s["grappled_by_idx"])
	grappled_by = opp if (opp != null and gby_idx == opp.player_idx) else null
	var gtgt_idx: int = int(s["grapple_target_idx"])
	grapple_target = opp if (opp != null and gtgt_idx == opp.player_idx) else null
	grapple_hold_elapsed = float(s["grapple_hold_elapsed"])
	grapple_pummel_done = bool(s["grapple_pummel_done"])
	vent_cooldown = float(s["vent_cooldown"])
	trait_value = float(s["trait_value"])
	trait_max = float(s["trait_max"])
	trait_timer = float(s["trait_timer"])
	trait_active_flag = bool(s["trait_active_flag"])
	buf_action = str(s["buf_action"])
	buf_timer = float(s["buf_timer"])
	buf_down = bool(s["buf_down"])
	buf_up = bool(s["buf_up"])
	buf_forward = bool(s["buf_forward"])
	buf_back = bool(s["buf_back"])
	counter_hits_left = int(s["counter_hits_left"])
	light_chain_step = int(s["light_chain_step"])
	parry_window = float(s["parry_window"])
	parry_cooldown = float(s["parry_cooldown"])
	reversal_window = float(s["reversal_window"])
	prev_block_held = bool(s["prev_block_held"])
	grapple_tech_timer = float(s["grapple_tech_timer"])
	wall_bounce_used = bool(s["wall_bounce_used"])
	wakeup_roll_dir = int(s["wakeup_roll_dir"])
	guard_hp = float(s["guard_hp"])
	guard_regen_delay = float(s["guard_regen_delay"])
	guard_switch_grace = float(s["guard_switch_grace"])
	prev_crouch_guard = bool(s["prev_crouch_guard"])
	crouch_block_held = bool(s["crouch_block_held"])
	special_cooldown = float(s["special_cooldown"])
	special_cooldown_max = float(s["special_cooldown_max"])
	free_proj_active = bool(s["free_proj_active"])
	ex_prime_timer = float(s["ex_prime_timer"])
	ink_gain_lock_timer = float(s["ink_gain_lock_timer"])
	surge_used_this_combo = bool(s["surge_used_this_combo"])
	combo_starter_scale = float(s["combo_starter_scale"])
	post_surge_scale = float(s["post_surge_scale"])
	overwhelm_timer = float(s["overwhelm_timer"])
	throw_dir_choice = int(s["throw_dir_choice"])
	var mv: Dictionary = s["current_move"]
	current_move = mv.duplicate(true) if not mv.is_empty() else {}
	multi_hit_timer = float(s["multi_hit_timer"])
	multi_hits_left = int(s["multi_hits_left"])
	cancel_window = bool(s["cancel_window"])
	venom_timer = float(s["venom_timer"])
	venom_tick = float(s["venom_tick"])
	burn_timer = float(s["burn_timer"])
	burn_tick = float(s["burn_tick"])
	ink_slow_timer = float(s["ink_slow_timer"])
	_pending_spec_mode = int(s["_pending_spec_mode"])
	combo_hits = int(s["combo_hits"])
	combo_damage = int(s["combo_damage"])
	combo_display_timer = float(s["combo_display_timer"])
	block_held = bool(s["block_held"])
	anim_time = float(s["anim_time"])
	var arm_snap: Dictionary = s.get("arm_system", {})
	if arm_system != null and not arm_snap.is_empty():
		var saved_roles: Array = arm_snap.get("roles", [])
		if saved_roles.size() == arm_system.roles.size():
			for ri in range(saved_roles.size()):
				arm_system.roles[ri] = int(saved_roles[ri])
		arm_system.count_move = int(arm_snap.get("count_move", 4))
		arm_system.count_free = int(arm_snap.get("count_free", 4))
		arm_system.count_atk = int(arm_snap.get("count_atk", 0))
		arm_system.count_grd = int(arm_snap.get("count_grd", 0))
		arm_system.count_grp = int(arm_snap.get("count_grp", 0))
		arm_system.count_entangled = int(arm_snap.get("count_entangled", 0))
		arm_system.count_wall = int(arm_snap.get("count_wall", 0))
		arm_system.walk_phase = float(arm_snap.get("walk_phase", 0.0))
		arm_system.gait_phase = float(arm_snap.get("gait_phase", 0.0))
		arm_system.walk_blend = float(arm_snap.get("walk_blend", 0.0))
		arm_system.anim_time = float(arm_snap.get("anim_time", 0.0))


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
