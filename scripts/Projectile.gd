class_name Projectile
extends Node2D
## Multi-layered anime fighting-game projectiles powered by procedural GLSL 2D aura shaders,
## Bezier motion-history trails, shed micro-particles, and sculpted elemental art.

static var _aura_shader: Shader = null

const AURA_SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;

uniform float effect_mode = 0.0;
uniform vec4 col_primary : source_color = vec4(1.0, 0.55, 0.1, 1.0);
uniform vec4 col_secondary : source_color = vec4(0.15, 0.05, 0.25, 1.0);
uniform float dir_x = 1.0;
uniform float fade = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = p * 2.05 + vec2(3.1, 1.7);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float radial = smoothstep(0.98, 0.18, r);
	vec3 col = col_primary.rgb;
	float alpha = 0.0;

	if (effect_mode < 0.5) {
		// Fire: flowing directional flames
		vec2 flow = vec2(uv.x * 2.4 - TIME * 4.8 * dir_x, uv.y * 3.0);
		float n = fbm(flow + vec2(fbm(flow * 1.3), 0.0));
		float rim = smoothstep(0.95, 0.25, length(vec2(uv.x * 0.72 + dir_x * 0.16, uv.y * 1.05)));
		float flame = clamp(n * 1.45 - r * 0.55, 0.0, 1.0);
		col = mix(vec3(0.95, 0.22, 0.04), col_primary.rgb, flame);
		col = mix(col, vec3(1.0, 0.94, 0.58), smoothstep(0.62, 0.92, flame));
		alpha = rim * flame * 0.72;
	} else if (effect_mode < 1.5) {
		// Water: shimmering caustics & frothy spray glow
		vec2 wuv = uv * 3.2 - vec2(TIME * 2.6 * dir_x, TIME * 1.4);
		float n1 = vnoise(wuv);
		float n2 = vnoise(wuv * 1.8 - vec2(TIME * 1.8, -TIME * 2.1));
		float caustic = pow(1.0 - abs(n1 - n2), 3.0);
		col = mix(col_primary.rgb, vec3(0.92, 0.99, 1.0), caustic * 0.85);
		alpha = radial * (0.24 + caustic * 0.45);
	} else if (effect_mode < 2.5) {
		// Ink: dark swirling viscous blobs with bioluminescent edges
		float ang = atan(uv.y, uv.x);
		float n = fbm(uv * 2.8 + vec2(cos(ang + TIME * 1.8), sin(ang + TIME * 1.8)));
		float blob = smoothstep(0.32, 0.68, n + radial * 0.55 - r * 0.35);
		float edge = smoothstep(0.28, 0.46, n) * (1.0 - smoothstep(0.48, 0.68, n));
		col = mix(col_secondary.rgb, col_primary.rgb, edge * 1.25);
		alpha = radial * (blob * 0.58 + edge * 0.42);
	} else if (effect_mode < 3.5) {
		// Air: spinning spiral gale mist
		float ang = atan(uv.y, uv.x);
		float swirl = sin(ang * 3.0 - TIME * 11.0 + r * 7.5);
		float n = fbm(vec2(r * 3.0, ang * 1.5 - TIME * 3.0));
		float ring = smoothstep(0.96, 0.22, r) * (0.45 + 0.55 * clamp(swirl * 0.5 + 0.5, 0.0, 1.0));
		col = mix(col_primary.rgb, vec3(0.92, 0.99, 1.0), n * 0.8);
		alpha = ring * (0.35 + n * 0.35);
	} else if (effect_mode < 4.5) {
		// Electric: crackling jagged high-frequency arcs
		float ang = atan(uv.y, uv.x);
		float arc_n = vnoise(vec2(ang * 4.0 + TIME * 9.0, r * 6.0 - TIME * 14.0));
		float bolt = smoothstep(0.70, 0.92, arc_n);
		col = mix(col_primary.rgb, vec3(1.0, 1.0, 1.0), bolt);
		alpha = radial * (0.28 + bolt * 0.62);
	} else if (effect_mode < 5.5) {
		// Earth: glowing emerald fissure aura around stone
		float n = fbm(uv * 3.6 + vec2(TIME * 1.4, -TIME * 1.1));
		float vein = 1.0 - smoothstep(0.0, 0.14, abs(n - 0.5));
		col = mix(col_secondary.rgb, col_primary.rgb, vein * 1.2);
		alpha = radial * (0.18 + vein * 0.55);
	} else {
		// Bubble: thin-film iridescent rainbow halo
		float ang = atan(uv.y, uv.x);
		vec3 irid = 0.55 + 0.45 * cos(ang * 2.0 + TIME * 3.5 + vec3(0.0, 2.1, 4.2));
		float ring_b = smoothstep(0.95, 0.55, r) * smoothstep(0.20, 0.52, r);
		col = mix(col_primary.rgb, irid, 0.55);
		alpha = ring_b * 0.52 + smoothstep(0.55, 0.1, r) * 0.16;
	}

	COLOR = vec4(col, clamp(alpha * fade, 0.0, 0.85));
}
"""

var owner_idx: int = 0
var kind: String = "bubble"
var velocity: Vector2 = Vector2.ZERO
var radius: float = 28.0
var damage: float = 80.0
var knockback: Vector2 = Vector2(260.0, -100.0)
var hitstun: float = 0.32
var color_main: Color = Color("#56f0ff")
var color_dark: Color = Color("#1b1336")
var lifetime: float = 2.2
var age: float = 0.0
var hits_remaining: int = 1
var hit_cooldown: float = 0.0
var alive: bool = true
var applies_ink_debuff: bool = false
var applies_venom: bool = false
var applies_burn: bool = false
var just_bounced: bool = false
var hit_target: bool = false
var telegraph_duration: float = 0.0

var trail: Array[Vector2] = []
var micro_parts: Array[Dictionary] = []
var _emit_accum: float = 0.0
var _aura_rect: ColorRect = null
var _aura_mat: ShaderMaterial = null


func _ensure_shader() -> void:
	if _aura_shader == null:
		_aura_shader = Shader.new()
		_aura_shader.code = AURA_SHADER_CODE


func setup(
	p_owner: int,
	p_kind: String,
	start_pos: Vector2,
	p_vel: Vector2,
	p_dmg: float,
	p_radius: float,
	p_col: Color,
	p_dark: Color,
	p_hits: int = 1,
	p_life: float = 2.0,
	p_ink: bool = false,
	p_venom: bool = false,
	p_burn: bool = false
) -> void:
	owner_idx = p_owner
	kind = p_kind
	position = start_pos
	velocity = p_vel
	damage = p_dmg
	radius = p_radius
	color_main = p_col
	color_dark = p_dark
	hits_remaining = p_hits
	lifetime = p_life
	applies_ink_debuff = p_ink
	applies_venom = p_venom
	applies_burn = p_burn
	just_bounced = false
	hit_target = false
	trail.clear()
	micro_parts.clear()
	_emit_accum = 0.0

	if p_kind == "ink_cloud":
		knockback = Vector2(180.0, -70.0)
	elif p_kind == "super_wave":
		knockback = Vector2(360.0, -180.0)
	elif p_kind == "shockwave":
		knockback = Vector2(260.0, -240.0)
		hitstun = 0.36
	elif p_kind == "ink_clone":
		knockback = Vector2(240.0, -180.0)
		hitstun = 0.38
	elif p_kind == "volt_mine":
		knockback = Vector2(190.0, -220.0)
		hitstun = 0.40
	elif p_kind == "ink_blade":
		knockback = Vector2(260.0, -120.0)
		hitstun = 0.34
	elif p_kind == "geyser":
		knockback = Vector2(90.0, -480.0)
		hitstun = 0.44
	elif p_kind == "tornado":
		knockback = Vector2(140.0, -470.0)
		hitstun = 0.44
	elif p_kind == "boulder":
		knockback = Vector2(320.0, -200.0)
		hitstun = 0.38
	elif p_kind == "earth_spire":
		knockback = Vector2(210.0, -430.0)
		hitstun = 0.42
	elif p_kind == "fireball":
		knockback = Vector2(270.0, -130.0)
		hitstun = 0.36
	elif p_kind == "tidal_wave":
		knockback = Vector2(310.0, -160.0)
		hitstun = 0.38

	_setup_shader_aura()


func _setup_shader_aura() -> void:
	if OS.has_feature("web"):
		return
	_ensure_shader()
	if _aura_rect == null:
		_aura_rect = ColorRect.new()
		_aura_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_aura_rect.show_behind_parent = true
		_aura_rect.color = Color.WHITE
		add_child(_aura_rect)
	if _aura_mat == null:
		_aura_mat = ShaderMaterial.new()
		_aura_mat.shader = _aura_shader
		_aura_rect.material = _aura_mat

	var mode_f: float = 1.0
	var rect_size := Vector2(radius * 3.8, radius * 3.8)
	var rect_center := Vector2.ZERO
	match kind:
		"fireball":
			mode_f = 0.0
			rect_size = Vector2(radius * 4.4, radius * 3.6)
		"tidal_wave", "super_wave":
			mode_f = 1.0
			rect_size = Vector2(radius * 4.2, radius * 3.8)
		"geyser":
			mode_f = 1.0
			rect_size = Vector2(radius * 3.6, 220.0)
			rect_center = Vector2(0.0, -44.0)
		"ink_cloud", "ink_blade", "ink_clone":
			mode_f = 2.0
		"tornado":
			mode_f = 3.0
			rect_size = Vector2(radius * 3.8, radius * 4.2)
		"volt_mine":
			mode_f = 4.0
		"boulder", "shockwave":
			mode_f = 5.0
			rect_size = Vector2(radius * 4.0, radius * 3.4)
		"earth_spire":
			mode_f = 5.0
			rect_size = Vector2(radius * 3.6, 175.0)
			rect_center = Vector2(0.0, -24.0)
		"abyss_tentacle":
			mode_f = 2.0
			rect_size = Vector2(radius * 4.2, 230.0)
			rect_center = Vector2(0.0, -56.0)
		"void_orb":
			mode_f = 2.0
			rect_size = Vector2(radius * 4.2, radius * 4.2)
		"bubble":
			mode_f = 6.0

	_aura_rect.size = rect_size
	_aura_rect.position = rect_center - rect_size * 0.5
	var dir_s: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	_aura_mat.set_shader_parameter("effect_mode", mode_f)
	_aura_mat.set_shader_parameter("col_primary", color_main)
	_aura_mat.set_shader_parameter("col_secondary", color_dark)
	_aura_mat.set_shader_parameter("dir_x", dir_s)
	_aura_mat.set_shader_parameter("fade", 1.0)


func step(dt: float) -> void:
	if not alive:
		return
	age += dt
	just_bounced = false
	if hit_cooldown > 0.0:
		hit_cooldown -= dt

	trail.push_front(position)
	if trail.size() > 10:
		trail.pop_back()

	if kind == "ink_cloud":
		velocity *= pow(0.35, dt)
		position += velocity * dt
		position.y += sin(age * 4.0) * 18.0 * dt
	elif kind == "ink_clone" or kind == "geyser" or kind == "earth_spire" or kind == "abyss_tentacle":
		if kind == "ink_clone":
			position.y += sin(age * 5.0) * 8.0 * dt
	elif kind == "void_orb":
		position += velocity * dt
		position.y += sin(age * 7.5) * 95.0 * dt
	elif kind == "boulder":
		velocity.y += 1180.0 * dt
		position += velocity * dt
		if position.y >= Fighter.FLOOR_Y - radius:
			position.y = Fighter.FLOOR_Y - radius
			velocity.y = -absf(velocity.y) * 0.62
			if absf(velocity.y) < 120.0:
				velocity.y = -210.0
			just_bounced = true
			for bi in range(6):
				var ba: float = randf_range(-PI * 0.92, -PI * 0.08)
				var bspd: float = randf_range(90.0, 240.0)
				micro_parts.append({
					"pos": Vector2(position.x + randf_range(-10.0, 10.0), Fighter.FLOOR_Y - 4.0),
					"vel": Vector2(cos(ba), sin(ba)) * bspd,
					"r": randf_range(3.5, 7.0),
					"age": 0.0,
					"life": randf_range(0.22, 0.42),
					"col": Color(0.45, 0.36, 0.30) if bi % 2 == 0 else color_main,
				})
	elif kind == "volt_mine":
		velocity *= pow(0.68, dt)
		position += velocity * dt
		position.y += sin(age * 7.0) * 26.0 * dt
	else:
		position += velocity * dt
		if kind == "bubble" and velocity.y > 0.0 and position.y >= Fighter.FLOOR_Y - 12.0:
			alive = false

	_step_micro_particles(dt)

	if _aura_mat != null:
		var fade_val: float = clampf((lifetime - age) * 3.0, 0.0, 1.0)
		if (kind == "geyser" and age < 0.18) or (kind == "earth_spire" and age < 0.08):
			fade_val *= 0.45
		_aura_mat.set_shader_parameter("fade", fade_val)
		if absf(velocity.x) > 1.0:
			_aura_mat.set_shader_parameter("dir_x", signf(velocity.x))

	if age >= lifetime or position.x < -120.0 or position.x > 1400.0:
		alive = false
	queue_redraw()


func _step_micro_particles(dt: float) -> void:
	_emit_accum += dt
	var rate: float = 0.032 if kind in ["fireball", "super_wave", "tornado", "tidal_wave"] else 0.055
	while _emit_accum >= rate and micro_parts.size() < 26:
		_emit_accum -= rate
		var p_off := Vector2(randf_range(-radius * 0.65, radius * 0.65), randf_range(-radius * 0.55, radius * 0.55))
		var p_vel := -velocity * 0.16 + Vector2(randf_range(-45.0, 45.0), randf_range(-65.0, 25.0))
		var p_col: Color = color_main
		var p_r: float = randf_range(3.0, 6.2)
		if kind == "fireball":
			p_vel.y -= 75.0
			p_col = Color("#fde047") if randf() < 0.45 else Color("#fb923c")
		elif kind == "boulder":
			p_vel.y += 40.0
			p_col = color_main if randf() < 0.35 else Color(0.45, 0.36, 0.31)
		elif kind in ["tidal_wave", "geyser", "super_wave"]:
			p_off.y = randf_range(-radius * 0.9, 18.0)
			p_col = Color(0.92, 0.99, 1.0) if randf() < 0.5 else color_main
		elif kind == "tornado":
			var ta: float = age * 14.0 + randf() * TAU
			p_off = Vector2(cos(ta) * radius * 0.8, randf_range(-52.0, 32.0))
			p_vel = Vector2(-sin(ta) * 90.0, -55.0)
			p_col = Color(0.90, 0.99, 1.0)
		elif kind in ["ink_cloud", "ink_blade", "ink_clone"]:
			p_col = color_dark if randf() < 0.65 else color_main
		elif kind == "volt_mine":
			var va: float = randf() * TAU
			p_vel = Vector2(cos(va), sin(va)) * 120.0
			p_col = Color.WHITE if randf() < 0.5 else color_main
		micro_parts.append({
			"pos": position + p_off,
			"vel": p_vel,
			"r": p_r,
			"age": 0.0,
			"life": randf_range(0.18, 0.36),
			"col": p_col,
		})

	var idx: int = micro_parts.size() - 1
	while idx >= 0:
		var mp: Dictionary = micro_parts[idx]
		mp["age"] = float(mp["age"]) + dt
		if float(mp["age"]) >= float(mp["life"]):
			micro_parts.remove_at(idx)
		else:
			mp["pos"] = Vector2(mp["pos"]) + Vector2(mp["vel"]) * dt
		idx -= 1


func can_hit() -> bool:
	if kind == "ink_clone" and age < 0.28:
		return false
	if kind == "geyser" and (age < 0.18 or age > 0.65):
		return false
	if kind == "earth_spire" and (age < 0.08 or age > 0.55):
		return false
	if kind == "abyss_tentacle" and (age < telegraph_duration or age > lifetime - 0.14):
		return false
	return alive and hits_remaining > 0 and hit_cooldown <= 0.0


func on_hit_registered() -> void:
	hit_target = true
	hits_remaining -= 1
	hit_cooldown = 0.14
	if hits_remaining <= 0 and kind != "ink_cloud":
		alive = false


func _draw() -> void:
	if not alive:
		return
	var fade: float = clampf((lifetime - age) * 3.0, 0.0, 1.0)
	var pop_s: float = lerpf(0.58, 1.0, minf(age / 0.08, 1.0))

	# 1. Shed elemental flight micro-particles (world positions offset into local coords)
	for mp in micro_parts:
		var t_mp: float = float(mp["age"]) / float(mp["life"])
		var a_mp: float = (1.0 - t_mp) * fade * 0.88
		var c_mp: Color = mp["col"]
		var p_loc: Vector2 = Vector2(mp["pos"]) - position
		var r_mp: float = float(mp["r"]) * (1.0 - t_mp * 0.55)
		draw_circle(p_loc, r_mp, Color(c_mp.r, c_mp.g, c_mp.b, a_mp))

	# 2. Motion-history ribbon trail for high-speed projectiles
	if trail.size() >= 2 and kind in ["fireball", "ink_blade", "boulder", "bubble", "super_wave", "tidal_wave", "void_orb"]:
		for k in range(trail.size() - 1):
			var t_tr: float = 1.0 - float(k) / float(trail.size())
			var p_a: Vector2 = trail[k] - position
			var p_b: Vector2 = trail[k + 1] - position
			var tr_w: float = radius * (0.85 if kind != "bubble" else 0.52) * t_tr
			var tr_col: Color = color_main
			if kind == "fireball":
				tr_col = Color(1.0, 0.36, 0.06)
			elif kind == "ink_blade":
				tr_col = color_dark.lerp(color_main, t_tr * 0.55)
			elif kind == "boulder":
				tr_col = Color(0.36, 0.28, 0.24).lerp(color_main, t_tr * 0.35)
			draw_line(p_a, p_b, Color(tr_col.r, tr_col.g, tr_col.b, 0.42 * t_tr * fade), tr_w, true)

	if _aura_rect == null and kind != "abyss_tentacle":
		var ar: float = radius * 1.9
		if GameState.tex_glow != null:
			draw_texture_rect(GameState.tex_glow, Rect2(-ar, -ar, ar * 2.0, ar * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.48 * fade))
		else:
			draw_circle(Vector2.ZERO, radius * 1.42, Color(color_main.r, color_main.g, color_main.b, 0.24 * fade))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2(pop_s, pop_s))
	match kind:
		"bubble": _draw_bubble(fade)
		"ink_cloud": _draw_ink_cloud(fade)
		"shockwave": _draw_shockwave(fade)
		"ink_clone": _draw_ink_clone(fade)
		"volt_mine": _draw_volt_mine(fade)
		"ink_blade": _draw_ink_blade(fade)
		"geyser": _draw_geyser(fade)
		"tornado": _draw_tornado(fade)
		"boulder": _draw_boulder(fade)
		"earth_spire": _draw_earth_spire(fade)
		"fireball": _draw_fireball(fade)
		"tidal_wave": _draw_tidal_wave(fade)
		"super_wave": _draw_super_wave(fade)
		"abyss_tentacle": _draw_abyss_tentacle(fade)
		"void_orb": _draw_void_orb(fade)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_bubble(fade: float) -> void:
	var dir_n: Vector2 = velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.RIGHT
	var wob: float = 1.0 + sin(age * 20.0) * 0.08
	var stretch := Vector2(wob * 1.12, (2.0 - wob) * 0.92)
	draw_set_transform(Vector2.ZERO, dir_n.angle(), stretch)
	draw_circle(Vector2.ZERO, radius + 6.0, Color(color_main.r, color_main.g, color_main.b, 0.24 * fade))
	draw_circle(Vector2.ZERO, radius, Color(color_main.r, color_main.g, color_main.b, 0.55 * fade))
	draw_arc(Vector2.ZERO, radius * 0.86, 0.3, 2.3, 14, Color(0.90, 0.65, 1.0, 0.55 * fade), 4.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 26, Color(0.92, 0.99, 1.0, 0.94 * fade), 3.2, true)
	draw_arc(Vector2.ZERO, radius * 0.72, -2.5, -0.9, 12, Color(1.0, 1.0, 1.0, 0.90 * fade), 3.6, true)
	draw_circle(Vector2(-radius * 0.35, -radius * 0.35), radius * 0.18, Color(1.0, 1.0, 1.0, 0.94 * fade))
	draw_circle(Vector2(radius * 0.32, radius * 0.32), radius * 0.09, Color(1.0, 1.0, 1.0, 0.72 * fade))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ink_cloud(fade: float) -> void:
	var lobes: int = 8
	for pass_idx in range(2):
		var col: Color = Color(0.05, 0.02, 0.10, 0.86 * fade) if pass_idx == 0 else Color(color_dark.r, color_dark.g, color_dark.b, 0.90 * fade)
		var r_pad: float = 3.5 if pass_idx == 0 else 0.0
		for i in range(lobes):
			var a: float = float(i) * (TAU / float(lobes)) + age * (1.8 if i % 2 == 0 else -1.3)
			var dist: float = radius * 0.44 * (0.72 + 0.28 * sin(age * 3.6 + float(i)))
			var p := Vector2(cos(a) * dist, sin(a) * dist * 0.76)
			var r_l: float = radius * (0.56 + 0.14 * cos(age * 4.5 + float(i))) + r_pad
			draw_circle(p, r_l, col)
		draw_circle(Vector2.ZERO, radius * 0.68 + r_pad, col)

	# Glossy anime ink sheen + swirling glowing mist rings
	for i in range(5):
		var sa: float = float(i) * (TAU / 5.0) + age * 2.1
		var sp := Vector2(cos(sa) * radius * 0.36, sin(sa) * radius * 0.28)
		draw_circle(sp + Vector2(-5.0, -5.0), radius * 0.14, Color(0.65, 0.75, 1.0, 0.36 * fade))
	draw_arc(Vector2.ZERO, radius * 0.88, age * 2.5, age * 2.5 + PI * 1.25, 18, Color(color_main.r, color_main.g, color_main.b, 0.65 * fade), 3.4, true)
	draw_arc(Vector2.ZERO, radius * 0.56, -age * 3.2, -age * 3.2 + PI * 1.1, 14, Color(color_main.r, color_main.g, color_main.b, 0.50 * fade), 2.5, true)


func _draw_shockwave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var out_col := Color(0.28, 0.14, 0.04, 0.92 * fade)
	# Layered surging 3-peak golden seismic crest + bright molten inner fracture
	for layer in range(2):
		var sc: float = 1.0 if layer == 0 else 0.72
		var off_x: float = 0.0 if layer == 0 else -dir_x * radius * 0.22
		var h_j: float = sin(age * 28.0 + float(layer)) * 5.0
		var poly := PackedVector2Array([
			Vector2(-dir_x * radius * 1.38 * sc + off_x, 18.0),
			Vector2(-dir_x * radius * 0.85 * sc + off_x, -radius * 0.58 * sc + h_j),
			Vector2(-dir_x * radius * 0.36 * sc + off_x, -radius * 0.24 * sc),
			Vector2(dir_x * radius * 0.08 * sc + off_x, -radius * 0.96 * sc - h_j),
			Vector2(dir_x * radius * 0.42 * sc + off_x, -radius * 0.44 * sc),
			Vector2(dir_x * radius * 0.86 * sc + off_x, -radius * 1.26 * sc + h_j),
			Vector2(dir_x * radius * 1.18 * sc + off_x, 18.0),
		])
		var fill_c: Color = Color(color_main.r, color_main.g, color_main.b, 0.86 * fade) if layer == 0 else Color(1.0, 0.94, 0.68, 0.90 * fade)
		draw_colored_polygon(poly, fill_c)
		if layer == 0:
			draw_polyline(poly, out_col, 3.6, true)
	draw_line(Vector2(-dir_x * radius * 1.1, 14.0), Vector2(dir_x * radius * 1.05, 14.0), Color(1.0, 0.96, 0.75, 0.92 * fade), 4.0, true)


func _draw_ink_clone(fade: float) -> void:
	var armed: bool = (age >= 0.28)
	var pulse: float = 0.65 + 0.35 * sin(age * 12.0)
	var ring_col: Color = color_main if armed else Color(0.65, 0.55, 0.85)
	draw_set_transform(Vector2(0.0, 26.0), 0.0, Vector2(1.0, 0.38))
	draw_arc(Vector2.ZERO, radius * (0.95 + 0.1 * sin(age * 8.0)), 0.0, TAU, 24, Color(ring_col.r, ring_col.g, ring_col.b, pulse * fade), 4.5, true)
	draw_arc(Vector2.ZERO, radius * 0.62, age * 4.0, age * 4.0 + PI * 1.4, 16, Color(1.0, 1.0, 1.0, 0.7 * pulse * fade), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 6 swaying phantom octopus tentacles
	for t_i in range(6):
		var side: float = (float(t_i) - 2.5) * 9.0
		var sway: float = sin(age * 9.0 + float(t_i) * 1.2) * 8.0
		var pts: PackedVector2Array = _sample_cubic_bezier(
			Vector2(side * 0.45, 2.0),
			Vector2(side * 0.85 + sway * 0.4, 16.0),
			Vector2(side * 1.05 - sway * 0.5, 28.0),
			Vector2(side * 0.95 + sway, 38.0),
			7
		)
		draw_polyline(pts, Color(color_dark.r, color_dark.g, color_dark.b, 0.88 * fade), 6.5, true)
		draw_polyline(pts, Color(ring_col.r, ring_col.g, ring_col.b, 0.45 * fade), 2.0, true)

	# Sculpted phantom decoy dome + glowing turquoise eyes
	var bob: float = sin(age * 6.0) * 3.0
	var head_c := Vector2(0.0, -14.0 + bob)
	draw_circle(head_c, 22.0, Color(color_dark.r, color_dark.g, color_dark.b, 0.92 * fade))
	draw_arc(head_c, 22.0, 0.0, TAU, 22, Color(ring_col.r, ring_col.g, ring_col.b, 0.86 * fade), 2.8, true)
	draw_circle(head_c + Vector2(-7.0, 2.0), 4.2, Color(ring_col.r, ring_col.g, ring_col.b, fade))
	draw_circle(head_c + Vector2(7.0, 2.0), 4.2, Color(ring_col.r, ring_col.g, ring_col.b, fade))
	draw_circle(head_c + Vector2(-7.0, 2.0), 1.8, Color(1.0, 1.0, 1.0, fade))
	draw_circle(head_c + Vector2(7.0, 2.0), 1.8, Color(1.0, 1.0, 1.0, fade))


func _draw_volt_mine(fade: float) -> void:
	var pulse: float = 0.72 + 0.28 * sin(age * 18.0)
	# Counter-rotating tilted energy orbit rings
	for ring_i in range(2):
		var tilt_a: float = (0.55 if ring_i == 0 else -0.55) + age * (3.5 if ring_i == 0 else -4.2)
		draw_set_transform(Vector2.ZERO, tilt_a, Vector2(1.18, 0.48))
		draw_arc(Vector2.ZERO, radius * 1.15, 0.0, TAU, 22, Color(color_main.r, color_main.g, color_main.b, 0.75 * fade), 3.2, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Plasma core layers
	draw_circle(Vector2.ZERO, radius * 0.96, Color(color_main.r, color_main.g, color_main.b, 0.34 * fade))
	draw_circle(Vector2.ZERO, radius * 0.66, Color(color_main.r, color_main.g, color_main.b, 0.92 * fade))
	draw_circle(Vector2.ZERO, radius * 0.36, Color(1.0, 1.0, 1.0, fade))

	# 5 jagged multi-segment procedural lightning bolts
	for b_i in range(5):
		var base_a: float = age * 7.5 + float(b_i) * (TAU / 5.0)
		var b_pts := PackedVector2Array()
		b_pts.resize(4)
		for seg in range(4):
			var frac: float = 0.35 + float(seg) * 0.34
			var jitter: float = sin(age * 42.0 + float(b_i * 7 + seg * 13)) * 0.36 if (seg == 1 or seg == 2) else 0.0
			var a: float = base_a + jitter
			b_pts[seg] = Vector2(cos(a), sin(a)) * (radius * frac)
		draw_polyline(b_pts, Color(color_main.r, color_main.g, color_main.b, 0.85 * pulse * fade), 4.5, true)
		draw_polyline(b_pts, Color(1.0, 1.0, 1.0, pulse * fade), 2.0, true)


func _draw_ink_blade(fade: float) -> void:
	var spin: float = age * 19.0
	# Curved glowing motion smear arc + concave razor 4-blade ink shuriken
	draw_arc(Vector2.ZERO, radius * 1.24, spin - 1.8, spin + 0.5, 14, Color(color_main.r, color_main.g, color_main.b, 0.65 * fade), 5.0, true)
	for pass_i in range(2):
		var sc: float = 1.0 if pass_i == 0 else 0.66
		var col: Color = Color(color_dark.r, color_dark.g, color_dark.b, 0.94 * fade) if pass_i == 0 else Color(color_main.r, color_main.g, color_main.b, 0.88 * fade)
		var b_pts := PackedVector2Array()
		b_pts.resize(8)
		for i in range(8):
			var a: float = spin + float(i) * (TAU / 8.0) + (0.28 if i % 2 == 1 else 0.0)
			var rr: float = radius * sc * (1.30 if i % 2 == 0 else 0.38)
			b_pts[i] = Vector2(cos(a) * rr, sin(a) * rr)
		draw_colored_polygon(b_pts, col)
		if pass_i == 0:
			draw_polyline(b_pts, Color(color_main.r, color_main.g, color_main.b, 0.95 * fade), 2.6, true)
	draw_circle(Vector2.ZERO, radius * 0.24, Color(1.0, 1.0, 1.0, fade))


func _draw_geyser(fade: float) -> void:
	if age < 0.18:
		var pulse_w: float = 0.6 + 0.4 * sin(age * 45.0)
		var warn_r: float = radius * (0.45 + age * 4.2)
		draw_set_transform(Vector2(0.0, 44.0), 0.0, Vector2(1.0, 0.38))
		draw_circle(Vector2.ZERO, warn_r, Color(color_main.r, color_main.g, color_main.b, 0.28 * pulse_w))
		draw_arc(Vector2.ZERO, warn_r, 0.0, TAU, 22, Color(0.88, 0.99, 1.0, 0.95), 4.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for b_i in range(4):
			var bx: float = sin(float(b_i) * 2.1 + age * 18.0) * radius * 0.6
			var by: float = 42.0 - fmod(age * 9.0 + float(b_i) * 0.25, 1.0) * 36.0
			draw_circle(Vector2(bx, by), 5.0, Color(0.88, 0.99, 1.0, 0.85))
		return

	var er_t: float = clampf((age - 0.18) / 0.12, 0.0, 1.0)
	var h: float = 205.0 * er_t
	var segs: int = 12
	# Multi-layer undulating turbulent water column (outer sapphire -> cyan core -> white helical spray)
	for pass_idx in range(3):
		var col_c: Color = Color(0.08, 0.42, 0.82, 0.80 * fade) if pass_idx == 0 else (Color(color_main.r, color_main.g, color_main.b, 0.82 * fade) if pass_idx == 1 else Color(0.94, 0.99, 1.0, 0.86 * fade))
		var w_scale: float = 0.86 if pass_idx == 0 else (0.56 if pass_idx == 1 else 0.26)
		var left_pts := PackedVector2Array()
		var right_pts := PackedVector2Array()
		left_pts.resize(segs)
		right_pts.resize(segs)
		for k in range(segs):
			var frac: float = float(k) / float(segs - 1)
			var y_k: float = 48.0 - h * frac
			var wobble: float = sin(frac * 8.0 - age * 24.0 + float(pass_idx)) * (8.0 * w_scale)
			var half_w: float = radius * w_scale * (1.12 - frac * 0.35 + 0.12 * cos(frac * 6.0 - age * 20.0))
			left_pts[k] = Vector2(-half_w + wobble, y_k)
			right_pts[k] = Vector2(half_w + wobble, y_k)
		var poly := PackedVector2Array()
		poly.append_array(left_pts)
		for k in range(segs - 1, -1, -1):
			poly.append(right_pts[k])
		draw_colored_polygon(poly, col_c)

	# Roaring splashing crown at peak + base churn
	var top_p := Vector2(sin(age * 20.0) * 6.0, 48.0 - h)
	draw_circle(top_p, radius * 0.92, Color(color_main.r, color_main.g, color_main.b, 0.78 * fade))
	for sp_i in range(5):
		var sa: float = -PI + float(sp_i) * (PI / 4.0) + sin(age * 16.0 + float(sp_i)) * 0.18
		var sp_p: Vector2 = top_p + Vector2(cos(sa) * radius * 0.95, sin(sa) * radius * 0.55)
		draw_circle(sp_p, 8.5, Color(1.0, 1.0, 1.0, 0.90 * fade))
	draw_circle(Vector2(-radius * 0.55, 42.0), 12.0, Color(0.92, 0.99, 1.0, 0.85 * fade))
	draw_circle(Vector2(radius * 0.55, 42.0), 12.0, Color(0.92, 0.99, 1.0, 0.85 * fade))


func _draw_tornado(fade: float) -> void:
	# Tapered wind core funnel + back & front spiraling 3D wind ribbons
	var funnel := PackedVector2Array([
		Vector2(-radius * 0.34, 44.0),
		Vector2(-radius * 1.18, -56.0),
		Vector2(radius * 1.18, -56.0),
		Vector2(radius * 0.34, 44.0),
	])
	draw_colored_polygon(funnel, Color(color_main.r, color_main.g, color_main.b, 0.24 * fade))

	for k in range(6):
		var frac: float = float(k) / 5.0
		var ky: float = lerpf(38.0, -54.0, frac)
		var kw: float = radius * lerpf(0.38, 1.24, frac)
		var ox: float = sin(age * 22.0 + float(k) * 1.3) * 11.0
		var rot_a: float = age * 14.0 + float(k) * 1.1
		draw_set_transform(Vector2(ox, ky), 0.0, Vector2(1.0, 0.36))
		draw_arc(Vector2.ZERO, kw, rot_a, rot_a + PI * 1.45, 18, Color(color_main.r, color_main.g, color_main.b, (0.92 - frac * 0.14) * fade), 4.6, true)
		draw_arc(Vector2.ZERO, kw * 0.72, -rot_a, -rot_a + PI * 1.25, 14, Color(0.95, 0.99, 1.0, 0.82 * fade), 2.8, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_boulder(fade: float) -> void:
	var rot: float = age * 9.5 * signf(velocity.x if absf(velocity.x) > 1.0 else 1.0)
	draw_set_transform(Vector2.ZERO, rot, Vector2.ONE)

	# 3 protruding emerald crystals around the boulder
	var c_dark: Color = color_main.darkened(0.28)
	c_dark.a = fade
	var c_lit: Color = color_main.lightened(0.30)
	c_lit.a = fade
	var out_c := Color(0.14, 0.10, 0.09, fade)
	for ci in range(3):
		var ca: float = float(ci) * (TAU / 3.0) + 0.4
		var c_base := Vector2(cos(ca), sin(ca)) * (radius * 0.72)
		var c_tip := Vector2(cos(ca), sin(ca)) * (radius * 1.28)
		_draw_beveled_crystal(c_base, c_tip, radius * 0.22, c_lit, c_dark, out_c)

	# Multi-faceted sculpted granite rock body
	var rock_pts := PackedVector2Array()
	rock_pts.resize(8)
	for i in range(8):
		var a: float = float(i) * (TAU / 8.0)
		var rr: float = radius * (1.06 if i % 2 == 0 else 0.86)
		rock_pts[i] = Vector2(cos(a) * rr, sin(a) * rr)
	draw_colored_polygon(rock_pts, Color(0.32, 0.25, 0.22, fade))

	# Lit top-left & dark bottom-right rock facets for solid 3D mass
	var lit_facet := PackedVector2Array([rock_pts[4], rock_pts[5], rock_pts[6], rock_pts[7], Vector2.ZERO])
	var dark_facet := PackedVector2Array([rock_pts[0], rock_pts[1], rock_pts[2], rock_pts[3], Vector2.ZERO])
	draw_colored_polygon(lit_facet, Color(0.48, 0.39, 0.34, fade))
	draw_colored_polygon(dark_facet, Color(0.22, 0.17, 0.15, fade))
	draw_polyline(rock_pts, out_c, 3.6, true)
	draw_line(rock_pts[5], Vector2.ZERO, out_c, 2.2, true)

	# Glowing emerald fissure crack across boulder face
	draw_polyline(PackedVector2Array([
		Vector2(-radius * 0.52, -radius * 0.18),
		Vector2(-radius * 0.10, radius * 0.06),
		Vector2(radius * 0.14, -radius * 0.24),
		Vector2(radius * 0.50, radius * 0.16),
	]), Color(color_main.r, color_main.g, color_main.b, 0.94 * fade), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_earth_spire(fade: float) -> void:
	if age < 0.08:
		var pulse_e: float = 0.7 + 0.3 * sin(age * 60.0)
		draw_set_transform(Vector2(0.0, 44.0), 0.0, Vector2(1.0, 0.38))
		draw_arc(Vector2.ZERO, radius * 1.05, 0.0, TAU, 18, Color(color_main.r, color_main.g, color_main.b, pulse_e), 4.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(Vector2(-radius * 0.7, 44.0), Vector2(radius * 0.7, 44.0), Color(color_main.r, color_main.g, color_main.b, 0.95), 4.0, true)
		return

	var er_s: float = clampf((age - 0.08) / 0.10, 0.25, 1.0)
	var sh: float = 148.0 * er_s
	var out_c := Color(0.12, 0.09, 0.08, fade)
	var c_lit: Color = color_main.lightened(0.32)
	c_lit.a = fade
	var c_dark: Color = color_main.darkened(0.24)
	c_dark.a = fade

	# Flanking angled emerald crystal spikes
	_draw_beveled_crystal(Vector2(-radius * 0.42, 48.0), Vector2(-radius * 0.92, 48.0 - sh * 0.56), radius * 0.24, c_lit, c_dark, out_c)
	_draw_beveled_crystal(Vector2(radius * 0.42, 48.0), Vector2(radius * 0.92, 48.0 - sh * 0.52), radius * 0.24, c_lit, c_dark, out_c)

	# Central jagged granite spire
	var s_left := PackedVector2Array([
		Vector2(-radius * 0.68, 48.0),
		Vector2(-radius * 0.36, 48.0 - sh * 0.55),
		Vector2(-radius * 0.12, 48.0 - sh * 0.78),
		Vector2(0.0, 48.0 - sh),
		Vector2(0.0, 48.0),
	])
	var s_right := PackedVector2Array([
		Vector2(0.0, 48.0),
		Vector2(0.0, 48.0 - sh),
		Vector2(radius * 0.18, 48.0 - sh * 0.72),
		Vector2(radius * 0.38, 48.0 - sh * 0.48),
		Vector2(radius * 0.68, 48.0),
	])
	draw_colored_polygon(s_left, Color(0.46, 0.37, 0.33, fade))
	draw_colored_polygon(s_right, Color(0.24, 0.19, 0.18, fade))
	var full_out := PackedVector2Array()
	full_out.append_array(s_left.slice(0, 4))
	full_out.append_array(s_right.slice(2, 5))
	draw_polyline(full_out, out_c, 3.6, true)
	draw_line(Vector2(0.0, 48.0 - sh), Vector2(0.0, 48.0), Color(color_main.r, color_main.g, color_main.b, 0.95 * fade), 3.8, true)


func _draw_fireball(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var sw1: float = sin(age * 24.0) * radius * 0.28
	var sw2: float = cos(age * 29.0) * radius * 0.24

	# 3 sculpted Bezier flame tongues licking backward
	var specs: Array = [
		{"oy": -radius * 0.48, "len": radius * 2.5, "w": radius * 0.38, "sw": sw1},
		{"oy": radius * 0.48, "len": radius * 2.4, "w": radius * 0.38, "sw": -sw2},
		{"oy": 0.0, "len": radius * 3.1, "w": radius * 0.78, "sw": sw2 * 0.7},
	]
	for sp in specs:
		var base_p := Vector2(dir_x * radius * 0.18, float(sp["oy"]))
		var tip_p := Vector2(-dir_x * float(sp["len"]), float(sp["oy"]) * 0.65 + float(sp["sw"]))
		_draw_flame_plume(
			base_p, tip_p, float(sp["w"]), float(sp["sw"]),
			Color(0.88, 0.16, 0.04, 0.86 * fade),
			Color(1.0, 0.56, 0.10, 0.92 * fade),
			Color(1.0, 0.96, 0.62, 0.94 * fade)
		)

	# Rotating spiked solar corona + blazing white-gold core
	var spin_pts := PackedVector2Array()
	spin_pts.resize(10)
	for i in range(10):
		var a: float = age * 12.0 + float(i) * (TAU / 10.0)
		var rr: float = radius * (1.08 if i % 2 == 0 else 0.72)
		spin_pts[i] = Vector2(cos(a) * rr, sin(a) * rr)
	draw_colored_polygon(spin_pts, Color(1.0, 0.46, 0.06, 0.92 * fade))
	draw_circle(Vector2(dir_x * 4.0, 0.0), radius * 0.68, Color(1.0, 0.82, 0.22, fade))
	draw_circle(Vector2(dir_x * 6.0, 0.0), radius * 0.40, Color(1.0, 0.98, 0.82, fade))


func _draw_tidal_wave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var bob: float = sin(age * 16.0) * 5.0
	# Rear translucent sapphire swell
	var back_pts: PackedVector2Array = _sample_cubic_bezier(
		Vector2(-dir_x * radius * 1.45, 44.0),
		Vector2(-dir_x * radius * 0.95, -radius * 0.45),
		Vector2(-dir_x * radius * 0.25, -radius * 1.20 + bob),
		Vector2(dir_x * radius * 0.45, -radius * 1.02 + bob),
		8
	)
	var front_pts: PackedVector2Array = _sample_cubic_bezier(
		Vector2(dir_x * radius * 0.45, -radius * 1.02 + bob),
		Vector2(dir_x * radius * 1.12, -radius * 0.78 + bob),
		Vector2(dir_x * radius * 0.48, -radius * 0.12),
		Vector2(dir_x * radius * 0.62, 44.0),
		8
	)
	var wave_poly := PackedVector2Array()
	wave_poly.append_array(back_pts)
	wave_poly.append_array(front_pts)
	draw_colored_polygon(wave_poly, Color(color_main.lerp(Color("#0369a1"), 0.35).r, color_main.lerp(Color("#0369a1"), 0.35).g, color_main.lerp(Color("#0369a1"), 0.35).b, 0.86 * fade))

	# Bright translucent aqua inner curl
	var inner_poly := PackedVector2Array()
	for p in back_pts:
		inner_poly.append(p * 0.80 + Vector2(0.0, 8.0))
	for p in front_pts:
		inner_poly.append(p * 0.80 + Vector2(0.0, 8.0))
	draw_colored_polygon(inner_poly, Color(color_main.r, color_main.g, color_main.b, 0.78 * fade))

	# Crisp Hokusai white foam claws & crest outline
	var crest_line := PackedVector2Array()
	crest_line.append_array(back_pts.slice(3, 8))
	crest_line.append_array(front_pts.slice(0, 3))
	draw_polyline(crest_line, Color(0.95, 0.99, 1.0, fade), 5.0, true)
	for cl in range(4):
		var c_pos := Vector2(dir_x * radius * (0.25 + float(cl) * 0.24), -radius * (1.05 - float(cl) * 0.15) + bob)
		draw_circle(c_pos, 7.5 - float(cl) * 0.9, Color(1.0, 1.0, 1.0, 0.92 * fade))
	draw_circle(Vector2(-dir_x * radius * 0.9, 40.0), 10.0, Color(0.92, 0.99, 1.0, 0.78 * fade))


func _draw_super_wave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	# Trailing swirling energy tendrils
	for i in range(5):
		var oy: float = (float(i) - 2.0) * radius * 0.38
		var sw: float = sin(age * 20.0 + float(i) * 1.3) * 20.0
		var rib_pts: PackedVector2Array = _sample_cubic_bezier(
			Vector2(0.0, oy * 0.45),
			Vector2(-dir_x * radius * 0.65, oy * 0.75 + sw * 0.5),
			Vector2(-dir_x * radius * 1.45, oy - sw),
			Vector2(-dir_x * radius * 2.25, oy * 1.15 + sw * 0.6),
			8
		)
		draw_polyline(rib_pts, Color(color_main.r, color_main.g, color_main.b, 0.72 * fade), 11.0, true)
		draw_polyline(rib_pts, Color(1.0, 1.0, 1.0, 0.85 * fade), 4.0, true)

	# Colossal surging head + outer compression shock ring + white-hot core
	draw_circle(Vector2.ZERO, radius * 1.32, Color(color_main.r, color_main.g, color_main.b, 0.32 * fade))
	draw_arc(Vector2(dir_x * radius * 0.35, 0.0), radius * 1.15, -1.1, 1.1, 14, Color(1.0, 1.0, 1.0, 0.82 * fade), 5.0, true)
	draw_circle(Vector2.ZERO, radius, Color(color_main.r, color_main.g, color_main.b, 0.90 * fade))
	draw_circle(Vector2(dir_x * radius * 0.18, 0.0), radius * 0.64, Color(1.0, 1.0, 1.0, 0.92 * fade))


func _sample_cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, count: int) -> PackedVector2Array:
	var arr := PackedVector2Array()
	arr.resize(count)
	for j in range(count):
		var t: float = float(j) / float(maxi(count - 1, 1))
		var omt: float = 1.0 - t
		arr[j] = p0 * (omt * omt * omt) + p1 * (3.0 * omt * omt * t) + p2 * (3.0 * omt * t * t) + p3 * (t * t * t)
	return arr


func _draw_flame_plume(base: Vector2, tip: Vector2, base_w: float, sway: float, outer_col: Color, mid_col: Color, core_col: Color) -> void:
	var axis: Vector2 = tip - base
	var len_f: float = maxf(axis.length(), 4.0)
	var dir: Vector2 = axis / len_f
	var perp := Vector2(-dir.y, dir.x)
	for pass_i in range(3):
		var scale_w: float = 1.0 if pass_i == 0 else (0.64 if pass_i == 1 else 0.34)
		var scale_h: float = 1.0 if pass_i == 0 else (0.76 if pass_i == 1 else 0.50)
		var col: Color = outer_col if pass_i == 0 else (mid_col if pass_i == 1 else core_col)
		var cur_tip: Vector2 = base + axis * scale_h
		var left_curve: PackedVector2Array = _sample_cubic_bezier(
			base - perp * (base_w * scale_w),
			base + axis * (0.28 * scale_h) - perp * (base_w * 0.92 * scale_w) + Vector2(0.0, sway * 0.25),
			base + axis * (0.65 * scale_h) - perp * (base_w * 0.36 * scale_w) - Vector2(0.0, sway * 0.15),
			cur_tip,
			6
		)
		var right_curve: PackedVector2Array = _sample_cubic_bezier(
			cur_tip,
			base + axis * (0.65 * scale_h) + perp * (base_w * 0.36 * scale_w) - Vector2(0.0, sway * 0.15),
			base + axis * (0.28 * scale_h) + perp * (base_w * 0.92 * scale_w) + Vector2(0.0, sway * 0.25),
			base + perp * (base_w * scale_w),
			6
		)
		var f_poly := PackedVector2Array()
		f_poly.append_array(left_curve)
		f_poly.append_array(right_curve)
		draw_colored_polygon(f_poly, col)


func _draw_beveled_crystal(base: Vector2, tip: Vector2, half_w: float, bright_col: Color, dark_col: Color, outline_col: Color) -> void:
	var axis: Vector2 = tip - base
	var len_c: float = maxf(axis.length(), 4.0)
	var dir: Vector2 = axis / len_c
	var perp := Vector2(-dir.y, dir.x)
	var mid_l: Vector2 = base + axis * 0.42 - perp * half_w
	var mid_r: Vector2 = base + axis * 0.42 + perp * half_w
	var ridge: Vector2 = base + axis * 0.35
	var b_l: Vector2 = base - perp * (half_w * 0.65)
	var b_r: Vector2 = base + perp * (half_w * 0.65)
	var full_poly := PackedVector2Array([b_l, mid_l, tip, mid_r, b_r])
	var left_face := PackedVector2Array([b_l, mid_l, tip, ridge])
	var right_face := PackedVector2Array([ridge, tip, mid_r, b_r])
	draw_colored_polygon(full_poly, dark_col)
	draw_colored_polygon(left_face, bright_col)
	draw_colored_polygon(right_face, dark_col)
	draw_polyline(full_poly, outline_col, 2.2, true)
	draw_line(ridge, tip, Color(1.0, 1.0, 1.0, 0.72), 1.5, true)


func _draw_abyss_tentacle(_fade: float) -> void:
	# Position anchor sits at (target_x, FLOOR_Y - 48.0), so floor level is local y = 48.0
	var floor_y_loc: float = 48.0
	var tele_dur: float = maxf(telegraph_duration, 0.25)
	if age < tele_dur:
		var prog: float = clampf(age / tele_dur, 0.0, 1.0)
		var pulse_w: float = 0.65 + 0.35 * sin(age * 28.0)
		draw_set_transform(Vector2(0.0, floor_y_loc), 0.0, Vector2(1.0, 0.34))
		draw_circle(Vector2.ZERO, radius * 1.15, Color(0.55, 0.10, 0.42, (0.28 + 0.25 * prog) * pulse_w))
		draw_arc(Vector2.ZERO, radius * 1.15, 0.0, TAU, 26, Color(1.0, 0.32, 0.42, 0.92), 3.8, true)
		var shrink_r: float = maxf(6.0, radius * 1.15 * (1.0 - prog))
		draw_arc(Vector2.ZERO, shrink_r, 0.0, TAU, 22, Color("#fde047"), 3.2, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for bi in range(4):
			var bp: float = fmod(age * 4.0 + float(bi) * 0.25, 1.0)
			var bx: float = sin(float(bi) * 2.2 + age * 14.0) * radius * 0.65
			draw_circle(Vector2(bx, floor_y_loc - bp * 42.0), 4.0 * (1.0 - bp * 0.5), Color("#fbbf24", 0.85))
		return

	var after_t: float = age - tele_dur
	var retract_t: float = clampf((lifetime - age) / 0.14, 0.0, 1.0)
	var rise: float = minf(clampf(after_t / 0.10, 0.0, 1.0), retract_t)
	var h: float = 190.0 * rise
	if h < 12.0:
		return
	var base_p := Vector2(0.0, floor_y_loc + 2.0)
	var tip_p := Vector2(sin(age * 16.0) * 14.0, floor_y_loc - h)
	var ctrl_a := base_p + Vector2(-18.0, -h * 0.38)
	var ctrl_b := base_p + Vector2(16.0, -h * 0.72)
	var spine: PackedVector2Array = _sample_cubic_bezier(base_p, ctrl_a, ctrl_b, tip_p, 11)
	var n: int = spine.size()
	var poly := PackedVector2Array()
	var out_poly := PackedVector2Array()
	poly.resize(n * 2)
	out_poly.resize(n * 2)
	for j in range(n):
		var tang: Vector2 = (spine[1] - spine[0]) if j == 0 else ((spine[n - 1] - spine[n - 2]) if j == n - 1 else (spine[j + 1] - spine[j - 1]))
		tang = tang.normalized() if tang.length_squared() > 0.001 else Vector2.UP
		var nm := Vector2(-tang.y, tang.x)
		var r_w: float = lerpf(radius * 0.78, 6.0, float(j) / float(n - 1))
		poly[j] = spine[j] + nm * r_w
		poly[n * 2 - 1 - j] = spine[j] - nm * r_w
		out_poly[j] = spine[j] + nm * (r_w + 3.0)
		out_poly[n * 2 - 1 - j] = spine[j] - nm * (r_w + 3.0)
	draw_colored_polygon(out_poly, Color(0.05, 0.01, 0.10, 0.94))
	draw_colored_polygon(poly, Color("#4c1d95"))
	# Bioluminescent golden ridge & glowing suckers
	draw_polyline(spine, Color(0.98, 0.75, 0.15, 0.75), 4.0, true)
	for s_i in range(2, n - 1, 2):
		draw_circle(spine[s_i] + Vector2(6.0, 0.0), 4.8, Color("#fde047"))
	# Base rupture ring
	draw_set_transform(base_p, 0.0, Vector2(1.0, 0.34))
	draw_arc(Vector2.ZERO, radius * 1.1, 0.0, TAU, 20, Color("#fbbf24"), 3.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_void_orb(fade: float) -> void:
	var spin: float = age * 10.0
	draw_circle(Vector2.ZERO, radius * 1.28, Color(0.55, 0.18, 0.95, 0.26 * fade))
	draw_circle(Vector2.ZERO, radius * 0.94, Color(0.12, 0.03, 0.24, 0.96 * fade))
	draw_arc(Vector2.ZERO, radius * 0.94, spin, spin + PI * 1.4, 22, Color("#fbbf24", 0.94 * fade), 3.6, true)
	draw_arc(Vector2.ZERO, radius * 0.62, -spin * 1.3, -spin * 1.3 + PI * 1.2, 16, Color("#e879f9", 0.88 * fade), 2.8, true)
	draw_circle(Vector2.ZERO, radius * 0.34, Color("#fef08a", fade))
