class_name BattlePostFX
extends RefCounted
## Conditional GLSL impact post-FX shader controller (shockwaves, impact frames, lens ink splatters, and dynamic light pools).

## Converts a world-space point into normalized screen UV coordinates (0..1) for impact post-FX shaders.
static func world_to_screen_uv(a: BattleArena, world_pos: Vector2) -> Vector2:
	var vp: Viewport = a.get_viewport()
	if vp == null:
		return Vector2(0.5, 0.5)
	var vp_sz: Vector2 = vp.get_visible_rect().size
	if vp_sz.x < 1.0 or vp_sz.y < 1.0:
		return Vector2(0.5, 0.5)
	var sp: Vector2 = vp.get_canvas_transform() * world_pos
	return Vector2(clampf(sp.x / vp_sz.x, 0.0, 1.0), clampf(sp.y / vp_sz.y, 0.0, 1.0))


## Triggers a ring-shaped underwater shockwave refraction ripple (max 2 concurrent slots).
static func trigger_shockwave(a: BattleArena, world_pos: Vector2, strength: float, max_r: float = 0.65, dur: float = 0.32) -> void:
	if a._is_resimulating or GameState.is_android_web():
		return
	a._shockwaves.append({
		"center": world_to_screen_uv(a, world_pos),
		"age": 0.0,
		"life": maxf(0.08, dur),
		"max_r": max_r,
		"strength": strength,
		"width": 0.09,
	})
	if a._shockwaves.size() > 2:
		a._shockwaves = a._shockwaves.slice(a._shockwaves.size() - 2)
	if a.post_fx_rect != null:
		a.post_fx_rect.visible = true


## Triggers a 2-3 frame high-contrast anime impact flash with optional radial chromatic aberration.
static func trigger_impact_frame(a: BattleArena, dur: float, tint: Color, invert: bool = false, chroma: float = 0.008) -> void:
	if a._is_resimulating or GameState.is_android_web():
		return
	a._impact_dur = maxf(0.03, dur)
	a._impact_timer = a._impact_dur
	a._impact_tint = tint
	a._impact_invert = 1.0 if invert else 0.0
	a._chroma_peak = maxf(a._chroma_peak, chroma)
	a._chroma_dur = maxf(0.16, dur * 3.0)
	a._chroma_timer = a._chroma_dur
	a._vignette_peak = maxf(a._vignette_peak, 0.42 if invert else 0.28)
	a._vignette_dur = 0.34
	a._vignette_timer = a._vignette_dur
	if a.post_fx_rect != null:
		a.post_fx_rect.visible = true


## Spawns edge-anchored camera-lens ink splatters that never obscure center combat.
static func trigger_lens_ink(a: BattleArena, col: Color, count: int = 5) -> void:
	if a._is_resimulating:
		return
	for k in range(count):
		var edge: int = k % 4
		var ux: float = 0.08
		var uy: float = 0.50
		match edge:
			0:
				ux = GameState.vrandf_range(0.02, 0.14)
				uy = GameState.vrandf_range(0.16, 0.84)
			1:
				ux = GameState.vrandf_range(0.86, 0.98)
				uy = GameState.vrandf_range(0.16, 0.84)
			2:
				ux = GameState.vrandf_range(0.08, 0.92)
				uy = GameState.vrandf_range(0.04, 0.14)
			_:
				ux = GameState.vrandf_range(0.08, 0.92)
				uy = GameState.vrandf_range(0.86, 0.96)
		a._lens_splats.append({
			"uv": Vector2(ux, uy),
			"r": GameState.vrandf_range(34.0, 68.0),
			"col": col,
			"rot": GameState.vrandf() * TAU,
			"age": 0.0,
			"life": GameState.vrandf_range(1.25, 1.95),
			"drip_spd": GameState.vrandf_range(8.0, 22.0),
		})
	if a._lens_splats.size() > 10:
		a._lens_splats = a._lens_splats.slice(a._lens_splats.size() - 10)
	if a.lens_fx_node != null:
		a.lens_fx_node.visible = true
		a.lens_fx_node.queue_redraw()


## Triggers pure-2D anime perimeter speedlines converging around world_pos (Web/iOS safe, zero screen copy).
static func trigger_speedlines(a: BattleArena, world_pos: Vector2, col: Color, strength: float = 0.65, dur: float = 0.26) -> void:
	if a._is_resimulating:
		return
	a._speedline_center_uv = world_to_screen_uv(a, world_pos)
	a._speedline_col = col
	a._speedline_strength = maxf(a._speedline_strength, clampf(strength, 0.1, 1.0))
	a._speedline_dur = maxf(0.08, dur)
	a._speedline_timer = maxf(a._speedline_timer, a._speedline_dur)
	if a.lens_fx_node != null:
		a.lens_fx_node.visible = true
		a.lens_fx_node.queue_redraw()


## Triggers a subtle screen-edge elemental flash border for crisp impact punch without screen-space shaders.
static func trigger_edge_flash(a: BattleArena, col: Color, strength: float = 0.36, dur: float = 0.16) -> void:
	if a._is_resimulating:
		return
	a._edge_flash_col = col
	a._edge_flash_strength = maxf(a._edge_flash_strength, clampf(strength, 0.08, 0.65))
	a._edge_flash_dur = maxf(0.06, dur)
	a._edge_flash_timer = maxf(a._edge_flash_timer, a._edge_flash_dur)
	if a.lens_fx_node != null:
		a.lens_fx_node.visible = true
		a.lens_fx_node.queue_redraw()


## Resets all post-processing timers, chromatic aberration, impact frames, and lens ink splatters.
static func reset_post_fx(a: BattleArena) -> void:
	a._clear_hitstop_shake()
	a._shockwaves.clear()
	a._impact_timer = 0.0
	a._chroma_timer = 0.0
	a._chroma_peak = 0.0
	a._vignette_timer = 0.0
	a._vignette_peak = 0.0
	a._lens_splats.clear()
	a._speedline_timer = 0.0
	a._speedline_strength = 0.0
	a._edge_flash_timer = 0.0
	a._edge_flash_strength = 0.0
	if a.post_fx_rect != null:
		a.post_fx_rect.visible = false
	if a.lens_fx_node != null:
		a.lens_fx_node.visible = false


## Triggers the cinematic impact beat and character-specific flourish on the finishing hit of an 8-Arm Super.
static func trigger_super_finisher(a: BattleArena, attacker: Fighter, defender: Fighter, hit_pt: Vector2) -> void:
	if a._is_resimulating:
		return
	var acc: Color = attacker.data["colors"]["accent"]
	var cname: String = str(attacker.data.get("codename", ""))
	trigger_impact_frame(a, 0.060, acc, false, 0.012)
	trigger_shockwave(a, hit_pt, 0.032, 0.68, 0.34)
	trigger_speedlines(a, hit_pt, acc, 0.92, 0.36)
	trigger_edge_flash(a, acc, 0.44, 0.20)
	if a.stage != null:
		a.stage.pulse_mood_light(acc, 0.55, 0.45)
	a.vfx.spawn("counter_flash", hit_pt, acc)
	a.vfx.spawn("hit_crit_burst", hit_pt, acc)
	a.vfx.spawn("super_ring", hit_pt, acc)
	a.dramatic_zoom = maxf(a.dramatic_zoom, 0.24)
	a.stage.scatter_wildlife(hit_pt, 1.35)
	match cname:
		"titan", "terra", "blaze":
			a.stage.add_floor_decal(defender.position.x, "crack", acc)
		"mirage", "kraken":
			a._spawn_ink_pool(attacker, Vector2(defender.position.x, Fighter.FLOOR_Y - 12.0), 4.5)
		"spark":
			a.vfx.spawn("hit_electric", hit_pt, Color("#fde047"))
		"cloud", "aqua":
			a.vfx.spawn("bubble_pop", hit_pt, Color("#bae6fd"))
			a.vfx.spawn("hit_water", hit_pt, acc)
		"zephyr":
			a.vfx.spawn("hit_air", hit_pt, acc)


## Advances active shockwave rings, anime impact frames, lens splatters, and dynamic fighter lighting.
static func step_post_fx(a: BattleArena, dt: float) -> void:
	var sw_i: int = a._shockwaves.size() - 1
	while sw_i >= 0:
		var sw: Dictionary = a._shockwaves[sw_i]
		sw["age"] = float(sw["age"]) + dt
		if float(sw["age"]) >= float(sw["life"]):
			a._shockwaves.remove_at(sw_i)
		sw_i -= 1

	if a._impact_timer > 0.0:
		a._impact_timer = maxf(0.0, a._impact_timer - dt)
	if a._chroma_timer > 0.0:
		a._chroma_timer = maxf(0.0, a._chroma_timer - dt)
		if a._chroma_timer <= 0.0:
			a._chroma_peak = 0.0
	if a._vignette_timer > 0.0:
		a._vignette_timer = maxf(0.0, a._vignette_timer - dt)
		if a._vignette_timer <= 0.0:
			a._vignette_peak = 0.0

	var any_shader: bool = (not a._shockwaves.is_empty()) or a._impact_timer > 0.0 or a._chroma_timer > 0.0 or a._vignette_timer > 0.0
	if a.post_fx_rect != null and a.post_fx_mat != null:
		a.post_fx_rect.visible = any_shader
		if any_shader:
			if a._shockwaves.size() >= 1:
				var s1: Dictionary = a._shockwaves[0]
				var t1: float = clampf(float(s1["age"]) / float(s1["life"]), 0.0, 1.0)
				a.post_fx_mat.set_shader_parameter("shock1_center", s1["center"])
				a.post_fx_mat.set_shader_parameter("shock1_radius", lerpf(0.03, float(s1["max_r"]), pow(t1, 0.72)))
				a.post_fx_mat.set_shader_parameter("shock1_strength", float(s1["strength"]) * (1.0 - t1))
				a.post_fx_mat.set_shader_parameter("shock1_width", float(s1["width"]))
			else:
				a.post_fx_mat.set_shader_parameter("shock1_strength", 0.0)
			if a._shockwaves.size() >= 2:
				var s2: Dictionary = a._shockwaves[1]
				var t2: float = clampf(float(s2["age"]) / float(s2["life"]), 0.0, 1.0)
				a.post_fx_mat.set_shader_parameter("shock2_center", s2["center"])
				a.post_fx_mat.set_shader_parameter("shock2_radius", lerpf(0.03, float(s2["max_r"]), pow(t2, 0.72)))
				a.post_fx_mat.set_shader_parameter("shock2_strength", float(s2["strength"]) * (1.0 - t2))
				a.post_fx_mat.set_shader_parameter("shock2_width", float(s2["width"]))
			else:
				a.post_fx_mat.set_shader_parameter("shock2_strength", 0.0)
			var imp_k: float = clampf(a._impact_timer / maxf(0.01, a._impact_dur), 0.0, 1.0)
			a.post_fx_mat.set_shader_parameter("impact_amount", imp_k * 0.78)
			a.post_fx_mat.set_shader_parameter("impact_invert", a._impact_invert)
			a.post_fx_mat.set_shader_parameter("impact_tint", a._impact_tint)
			var chr_k: float = clampf(a._chroma_timer / maxf(0.01, a._chroma_dur), 0.0, 1.0)
			a.post_fx_mat.set_shader_parameter("chroma_strength", a._chroma_peak * chr_k)
			var vig_k: float = clampf(a._vignette_timer / maxf(0.01, a._vignette_dur), 0.0, 1.0)
			a.post_fx_mat.set_shader_parameter("vignette_strength", a._vignette_peak * vig_k)

	if a._speedline_timer > 0.0:
		a._speedline_timer = maxf(0.0, a._speedline_timer - dt)
		if a._speedline_timer <= 0.0:
			a._speedline_strength = 0.0
	if a._edge_flash_timer > 0.0:
		a._edge_flash_timer = maxf(0.0, a._edge_flash_timer - dt)
		if a._edge_flash_timer <= 0.0:
			a._edge_flash_strength = 0.0

	var ls_i: int = a._lens_splats.size() - 1
	while ls_i >= 0:
		var ls: Dictionary = a._lens_splats[ls_i]
		ls["age"] = float(ls["age"]) + dt
		if float(ls["age"]) >= float(ls["life"]):
			a._lens_splats.remove_at(ls_i)
		ls_i -= 1
	if a.lens_fx_node != null:
		var has_lens: bool = (not a._lens_splats.is_empty()) or a._speedline_timer > 0.0 or a._edge_flash_timer > 0.0
		a.lens_fx_node.visible = has_lens
		if has_lens:
			a.lens_fx_node.queue_redraw()


## Collects up to 6 lightweight elemental light pools from active a.projectiles and charged/attacking fighters.
static func update_dynamic_lights(a: BattleArena) -> void:
	if a.vfx == null:
		return
	var lights: Array[Dictionary] = []
	for proj in a.projectiles:
		if lights.size() >= 4:
			break
		if is_instance_valid(proj) and proj.alive:
			lights.append({
				"pos": proj.position,
				"r": maxf(76.0, proj.radius * 3.1),
				"col": proj.color_main,
				"alpha": 0.28,
			})
	for f in [a.p1, a.p2]:
		if lights.size() >= 6:
			break
		if f != null and is_instance_valid(f):
			var is_sup_act: bool = bool(f.current_move.get("is_super", false)) and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]
			if f.rage_active or is_sup_act or f.state == Fighter.State.ATTACK_ACTIVE:
				lights.append({
					"pos": f.position + Vector2(0.0, -56.0),
					"r": 124.0 if is_sup_act else 94.0,
					"col": f.data["colors"]["accent"],
					"alpha": 0.24 if is_sup_act else 0.16,
				})
	a.vfx.set_dynamic_lights(lights)
