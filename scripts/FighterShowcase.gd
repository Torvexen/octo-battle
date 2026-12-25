class_name FighterShowcase
extends RefCounted
## Intro animations, character-select/menu preview poses, and cutscene visual stepping for Fighter.

## Enters the character-unique round-intro entrance animation toward target_x.
static func start_round_intro(f: Fighter, target_x: float, from_offset_x: float, dur: float) -> void:
	f.intro_target_x = target_x
	f.intro_start_x = target_x + from_offset_x
	f.intro_duration = maxf(0.05, dur)
	f.intro_timer = f.intro_duration
	f.intro_bubble_cd = 0.0
	f.intro_landed = false
	f.hitstop_shake_x = 0.0
	var cname: String = "abyssos" if f.is_boss else str(f.data.get("codename", "titan"))
	var is_first_intro: bool = absf(from_offset_x) > 80.0
	if not is_first_intro:
		f._intro_alpha = 1.0
		f.position = Vector2(f.intro_start_x, Fighter.FLOOR_Y)
		f.velocity = Vector2(signf(-from_offset_x) * 200.0, 0.0)
		f.grounded = true
		f.state = Fighter.State.IDLE
		f.squash = Vector2(1.10, 0.90)
		return
	f._intro_alpha = 0.0 if cname == "mirage" else 1.0
	match cname:
		"titan":
			f.position = Vector2(target_x + signf(from_offset_x) * 65.0, Fighter.FLOOR_Y - 220.0)
			f.grounded = false
			f.velocity = Vector2(0.0, 340.0)
		"spark":
			f.position = Vector2(target_x + signf(from_offset_x) * 280.0, Fighter.FLOOR_Y - 12.0)
			f.grounded = false
			f.velocity = Vector2(signf(-from_offset_x) * 520.0, 0.0)
		"mirage":
			f.position = Vector2(target_x, Fighter.FLOOR_Y)
			f.grounded = true
			f.velocity = Vector2.ZERO
			f.spawn_vfx.emit("ink_burst", Vector2(target_x, Fighter.FLOOR_Y - 56.0), f.data["colors"]["accent"], "")
		"cloud":
			f.position = Vector2(target_x + signf(from_offset_x) * 140.0, Fighter.FLOOR_Y - 185.0)
			f.grounded = false
			f.velocity = Vector2(signf(-from_offset_x) * 140.0, 120.0)
		"zephyr":
			f.position = Vector2(target_x + signf(from_offset_x) * 240.0, Fighter.FLOOR_Y - 140.0)
			f.grounded = false
			f.velocity = Vector2(signf(-from_offset_x) * 300.0, 80.0)
		"terra":
			f.position = Vector2(target_x, Fighter.FLOOR_Y + 48.0)
			f.grounded = true
			f.velocity = Vector2.ZERO
			f.spawn_vfx.emit("hit_earth", Vector2(target_x, Fighter.FLOOR_Y - 8.0), f.data["colors"]["accent"], "")
		"blaze":
			f.position = Vector2(target_x + signf(from_offset_x) * 180.0, Fighter.FLOOR_Y - 205.0)
			f.grounded = false
			f.velocity = Vector2(signf(-from_offset_x) * 220.0, 260.0)
			f.spawn_vfx.emit("rage_flame", f.position + Vector2(0.0, -40.0), f.data["colors"]["accent"], "")
		"aqua":
			f.position = Vector2(target_x + signf(from_offset_x) * 270.0, Fighter.FLOOR_Y)
			f.grounded = true
			f.velocity = Vector2(signf(-from_offset_x) * 420.0, 0.0)
			f.spawn_vfx.emit("hit_water", Vector2(f.position.x, Fighter.FLOOR_Y - 18.0), f.data["colors"]["accent"], "")
		_: # abyssos / boss
			f.position = Vector2(target_x, Fighter.FLOOR_Y - 190.0)
			f.grounded = false
			f.velocity = Vector2(0.0, 140.0)
			f.spawn_vfx.emit("super_ring", Vector2(target_x, Fighter.FLOOR_Y - 120.0), f.data["colors"]["accent"], "")
	f.state = Fighter.State.IDLE
	f.squash = Vector2(1.16, 0.86)


## Advances the character-unique round-intro entrance animation and eye/arm motion.
static func step_intro_visual(f: Fighter, dt: float) -> void:
	if f.data.is_empty():
		return
	f.anim_time += dt
	f.flash_timer = maxf(0.0, f.flash_timer - dt)
	f.squash = f.squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	var cname: String = "abyssos" if f.is_boss else str(f.data.get("codename", "titan"))
	var is_first_intro: bool = absf(f.intro_target_x - f.intro_start_x) > 80.0
	if f.intro_duration > 0.0 and f.intro_timer > 0.0:
		f.intro_timer = maxf(0.0, f.intro_timer - dt)
		var prog: float = clampf(1.0 - (f.intro_timer / f.intro_duration), 0.0, 1.0)
		if prog < 0.78:
			var s_prog: float = prog / 0.78
			var ease_c: float = 1.0 - pow(1.0 - s_prog, 3.0)
			f.intro_bubble_cd -= dt
			if not is_first_intro:
				f._intro_alpha = 1.0
				f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
				f.position.y = Fighter.FLOOR_Y - sin(s_prog * PI) * 10.0
				f.grounded = s_prog > 0.85
			else:
				match cname:
					"titan":
						f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
						f.position.y = lerpf(Fighter.FLOOR_Y - 220.0, Fighter.FLOOR_Y, s_prog * s_prog)
						f.grounded = false
						f.velocity = Vector2(0.0, 380.0 * s_prog)
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.16
							f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -40.0), f.data["colors"]["accent"], "")
					"spark":
						var dir_s: float = signf(f.intro_target_x - f.intro_start_x)
						if s_prog < 0.48:
							f.position.x = lerpf(f.intro_start_x, f.intro_target_x - dir_s * 110.0, s_prog / 0.48)
						else:
							f.position.x = lerpf(f.intro_target_x - dir_s * 110.0, f.intro_target_x, (s_prog - 0.48) / 0.52)
						f.position.y = Fighter.FLOOR_Y - absf(sin(s_prog * TAU)) * 18.0
						f.grounded = false
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.16
							f.spawn_vfx.emit("hit_electric", f.position + Vector2(0.0, -42.0), f.data["colors"]["accent"], "")
					"mirage":
						f._intro_alpha = clampf(s_prog * 1.15, 0.0, 1.0)
						f.position = Vector2(f.intro_target_x, Fighter.FLOOR_Y)
						f.grounded = true
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.24
							f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -48.0), f.data["colors"]["accent"], "")
					"cloud":
						f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
						f.position.y = lerpf(Fighter.FLOOR_Y - 185.0, Fighter.FLOOR_Y, ease_c) - sin(s_prog * PI * 2.0) * 14.0
						f.grounded = false
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.16
							f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -34.0), f.data["colors"]["accent"], "")
					"zephyr":
						f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
						f.position.y = lerpf(Fighter.FLOOR_Y - 140.0, Fighter.FLOOR_Y, ease_c) + sin(s_prog * PI * 3.0) * 20.0 * (1.0 - s_prog)
						f.grounded = false
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.18
							f.spawn_vfx.emit("hit_air", f.position + Vector2(0.0, -44.0), f.data["colors"]["accent"], "")
					"terra":
						f.position.x = f.intro_target_x
						f.position.y = lerpf(Fighter.FLOOR_Y + 48.0, Fighter.FLOOR_Y, ease_c)
						f.grounded = true
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.22
							f.spawn_vfx.emit("foot_dust", Vector2(f.intro_target_x, Fighter.FLOOR_Y), f.data["colors"]["accent"], "")
					"blaze":
						f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
						f.position.y = lerpf(Fighter.FLOOR_Y - 205.0, Fighter.FLOOR_Y, s_prog * s_prog)
						f.grounded = false
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.14
							f.spawn_vfx.emit("rage_flame", f.position + Vector2(0.0, -40.0), f.data["colors"]["accent"], "")
					"aqua":
						f.position.x = lerpf(f.intro_start_x, f.intro_target_x, ease_c)
						f.position.y = Fighter.FLOOR_Y
						f.grounded = true
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.16
							f.spawn_vfx.emit("hit_water", Vector2(f.position.x, Fighter.FLOOR_Y - 14.0), f.data["colors"]["accent"], "")
					_: # abyssos / boss
						f.position.x = f.intro_target_x
						f.position.y = lerpf(Fighter.FLOOR_Y - 190.0, Fighter.FLOOR_Y, ease_c)
						f.grounded = false
						if f.intro_bubble_cd <= 0.0:
							f.intro_bubble_cd = 0.22
							f.spawn_vfx.emit("hit_void", f.position + Vector2(0.0, -56.0), f.data["colors"]["accent"], "")
		else:
			f._intro_alpha = 1.0
			f.position.x = f.intro_target_x
			f.position.y = Fighter.FLOOR_Y
			f.grounded = true
			f.velocity = Vector2.ZERO
			if not f.intro_landed:
				f.intro_landed = true
				f.squash = Vector2(1.32, 0.72) if cname in ["titan", "terra", "abyssos"] else Vector2(1.22, 0.80)
				f.state = Fighter.State.TAUNT
				f.spawn_vfx.emit("land_puff", f.position, f.data["colors"]["accent"], "")
				if is_first_intro:
					match cname:
						"titan", "terra": f.spawn_vfx.emit("hit_earth", f.position, f.data["colors"]["accent"], "")
						"blaze": f.spawn_vfx.emit("hit_fire", f.position + Vector2(0.0, -24.0), f.data["colors"]["accent"], "")
						"aqua": f.spawn_vfx.emit("hit_water", f.position + Vector2(0.0, -18.0), f.data["colors"]["accent"], "")
						"spark": f.spawn_vfx.emit("hit_electric", f.position + Vector2(0.0, -34.0), f.data["colors"]["accent"], "")
						"abyssos": f.spawn_vfx.emit("hit_void", f.position + Vector2(0.0, -48.0), f.data["colors"]["accent"], "")
	else:
		f._intro_alpha = 1.0
		f.position.x = f.intro_target_x
		f.position.y = Fighter.FLOOR_Y
		f.grounded = true
		f.velocity = Vector2.ZERO
		f.state = Fighter.State.IDLE
	f._update_cached_posture(dt)
	f.arm_system.update_arms(
		dt,
		f.facing,
		Vector2(f._vis_head_off.x, f._cached_bob_y + f._vis_head_off.y),
		f.velocity,
		f.grounded,
		maxf(0.0, Fighter.FLOOR_Y - f.position.y),
		false,
		false,
		false,
		false,
		{},
		Vector2.ZERO,
		0,
		float(f.data["arm_reach"]),
		float(f.data["body_scale"]),
		float(f.data.get("hover_height", 0.0)) > 0.0,
		f.state == Fighter.State.TAUNT,
		str(f.data["style"]),
		f.position,
		f._vis_head_tilt,
		f.squash,
		false,
		f.facing,
		0,
		false,
		0,
		FighterRenderer.get_collar_half_width(f.data),
		FighterRenderer.get_neck_height(f.data)
	)
	f._update_body_shader_uniforms()
	f._queue_all_redraws()


## Snaps to the round start stance cleanly once the intro sequence finishes.
static func finish_round_intro(f: Fighter) -> void:
	f.intro_timer = 0.0
	f.intro_duration = 0.0
	f._intro_alpha = 1.0
	f.hitstop_shake_x = 0.0
	f.position = Vector2(f.intro_target_x, Fighter.FLOOR_Y)
	f.velocity = Vector2.ZERO
	f.grounded = true
	f.state = Fighter.State.IDLE


## Initializes this Fighter node as a lightweight live animated UI showcase preview (no combat HUD badge or physics).
static func setup_preview(f: Fighter, fighter_id: int, start_facing: int, palette_idx: int = 0, boss_mode: bool = false) -> void:
	var keep_pos: Vector2 = f.position
	f.setup(0, fighter_id, false, 0.0, start_facing, palette_idx, boss_mode)
	f.preview_mode = true
	f._preview_pose_timer = 0.0
	f.position = keep_pos
	f.velocity = Vector2.ZERO
	f.grounded = true
	f.state = Fighter.State.IDLE
	f.current_move = {}
	step_preview(f, 0.016)


## Updates palette colors live on an active UI preview Fighter without recreating the node.
static func set_preview_palette(f: Fighter, fighter_id: int, palette_idx: int, boss_mode: bool = false) -> void:
	f.fighter_palette = palette_idx
	if not boss_mode:
		f.data["colors"] = FighterRoster.get_palette_colors(fighter_id, palette_idx)
	f._get_renderer().configure_mantle_sprite(f)
	f.squash = Vector2(1.12, 0.90)
	f._update_body_shader_uniforms()
	f._queue_all_redraws()


## Triggers a short non-combat showcase pose ("taunt" or "strike") on an active UI preview Fighter.
static func trigger_preview_pose(f: Fighter, kind: String = "taunt", dur: float = 0.56) -> void:
	var pose_dur: float = maxf(0.15, dur)
	f._preview_pose_timer = pose_dur
	f.state_timer = pose_dur
	if kind == "strike":
		f.state = Fighter.State.ATTACK_ACTIVE
		f.current_move = {"tag": "heavy_punch", "damage": 65, "arms_used": 3, "active": pose_dur}
		f.squash = Vector2(1.18, 0.86)
	else:
		f.state = Fighter.State.TAUNT
		f.current_move = {}
		f.squash = Vector2(1.14, 0.88)


## Advances procedural breathing, blinking, arm sway, and optional showcase pose for UI previews.
static func step_preview(f: Fighter, dt: float) -> void:
	if f.data.is_empty():
		return
	f.anim_time += dt
	f.flash_timer = maxf(0.0, f.flash_timer - dt)
	f.squash = f.squash.lerp(Vector2.ONE, minf(1.0, dt * 11.0))
	f.blink_timer -= dt
	if f.blink_timer <= 0.0:
		f.blink_duration = 0.12
		f.blink_timer = GameState.vrandf_range(2.6, 5.2)
	if f.blink_duration > 0.0:
		f.blink_duration = maxf(0.0, f.blink_duration - dt)
	if f._preview_pose_timer > 0.0:
		f._preview_pose_timer = maxf(0.0, f._preview_pose_timer - dt)
		f.state_timer = f._preview_pose_timer
		if f._preview_pose_timer <= 0.0:
			f.state = Fighter.State.IDLE
			f.current_move = {}
	f._update_cached_posture(dt)
	var atk_info: Dictionary = f._get_arm_attack_info()
	f.arm_system.update_arms(
		dt,
		f.facing,
		Vector2(f._vis_head_off.x, f._cached_bob_y + f._vis_head_off.y),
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
		float(f.data["arm_reach"]),
		float(f.data["body_scale"]),
		float(f.data.get("hover_height", 0.0)) > 0.0,
		f.state == Fighter.State.TAUNT,
		str(f.data["style"]),
		f.position,
		f._vis_head_tilt,
		f.squash,
		false,
		f.facing,
		0,
		false,
		0,
		FighterRenderer.get_collar_half_width(f.data),
		FighterRenderer.get_neck_height(f.data)
	)
	f._update_body_shader_uniforms()
	f._queue_all_redraws()


## Flashes an elemental status tint reaction on hit (electric, fire, ink, void, etc.).
static func trigger_element_reaction(f: Fighter, style: String, dur: float = 0.36) -> void:
	f.elem_react_kind = style
	f.elem_react_dur = maxf(0.12, dur)
	f.elem_react_timer = f.elem_react_dur


## Animates procedural posture, body lean, and arm motion during cutscenes and Super choreographies.
## Optional overrides allow 3-beat Super cinematics to drive live 8-arm poses, visual velocity, and grounded flags.
static func step_cutscene_visual(
	f: Fighter,
	dt: float,
	attack_info_override: Dictionary = {},
	vis_vel_override: Variant = null,
	grounded_override: Variant = null
) -> void:
	if f.data.is_empty():
		return
	f.anim_time += dt
	f.flash_timer = maxf(0.0, f.flash_timer - dt)
	f.squash = f.squash.lerp(Vector2.ONE, minf(1.0, dt * 12.0))
	f._update_cached_posture(dt)
	var use_vel: Vector2 = vis_vel_override if vis_vel_override is Vector2 else f.velocity
	var use_grounded: bool = bool(grounded_override) if grounded_override != null else f.grounded
	if not attack_info_override.is_empty():
		var ov_phase: String = str(attack_info_override.get("phase", ""))
		var dir_f: float = float(f.facing)
		if ov_phase == "startup":
			f._cached_tilt = -dir_f * 0.14
		elif ov_phase == "active":
			f._cached_tilt = dir_f * 0.16
		elif ov_phase == "recovery":
			f._cached_tilt = dir_f * 0.06
	f.arm_system.update_arms(
		dt,
		f.facing,
		Vector2(f._vis_head_off.x, f._cached_bob_y + f._vis_head_off.y),
		use_vel,
		use_grounded,
		maxf(0.0, Fighter.FLOOR_Y - f.position.y),
		false,
		false,
		f.state == Fighter.State.HITSTUN or f.state == Fighter.State.KNOCKDOWN,
		f.state == Fighter.State.KO,
		attack_info_override,
		Vector2.ZERO,
		0,
		float(f.data["arm_reach"]),
		float(f.data["body_scale"]),
		float(f.data.get("hover_height", 0.0)) > 0.0,
		false,
		str(f.data["style"]),
		f.position,
		f._vis_head_tilt,
		f.squash,
		false,
		f.facing,
		f.entangled_arms,
		false,
		0,
		FighterRenderer.get_collar_half_width(f.data),
		FighterRenderer.get_neck_height(f.data)
	)
	f._update_body_shader_uniforms()
	f._queue_all_redraws()


