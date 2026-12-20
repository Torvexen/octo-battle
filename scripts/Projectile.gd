class_name Projectile
extends Node2D
## Multi-layered anime fighting-game projectiles powered by procedural GLSL 2D aura shaders,
## Bezier motion-history trails, shed micro-particles, and sculpted elemental art.

static var _aura_shader: Shader = null
static var _mirage_mantle_tex: Texture2D = null
static var _mirage_tent_tex: Texture2D = null
static var _kraken_tent_tex: Texture2D = null
static var _sprite_cache_init: bool = false


static func _ensure_fighter_sprites() -> void:
	if _sprite_cache_init:
		return
	_sprite_cache_init = true
	if ResourceLoader.exists("res://assets/fighters/mantle_mirage.png"):
		_mirage_mantle_tex = load("res://assets/fighters/mantle_mirage.png") as Texture2D
	if ResourceLoader.exists("res://assets/fighters/tentacle_mirage.png"):
		_mirage_tent_tex = load("res://assets/fighters/tentacle_mirage.png") as Texture2D
	if ResourceLoader.exists("res://assets/fighters/tentacle_kraken.png"):
		_kraken_tent_tex = load("res://assets/fighters/tentacle_kraken.png") as Texture2D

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
var is_free_shot: bool = false
var hit_height: int = 0

var trail: Array[Vector2] = []
var micro_parts: Array[Dictionary] = []
var _emit_accum: float = 0.0
var _aura_rect: ColorRect = null
var _aura_mat: ShaderMaterial = null
var _aa: bool = not OS.has_feature("web")


func _ensure_shader() -> void:
	if _aura_shader == null:
		_aura_shader = Shader.new()
		_aura_shader.code = AURA_SHADER_CODE


## Configures projectile type, initial motion, hit limits, and elemental aura shader material.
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
	is_free_shot = false
	hit_height = 0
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
	elif p_kind == "void_orb":
		knockback = Vector2(260.0, -140.0)
		hitstun = 0.36
	elif p_kind == "abyss_tentacle":
		knockback = Vector2(260.0, -410.0)
		hitstun = 0.44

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


## Advances projectile physics, wall/floor bounces, trail history, and micro-particles by dt seconds.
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


## Returns true when the projectile is active, past any telegraph window, and ready to score a hit.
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


## Decrements remaining hit count and triggers brief multi-hit cooldown or deactivation.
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
	var mp_tex: Texture2D = GameState.tex_mist_puff if kind in ["ink_cloud", "geyser", "tornado", "earth_spire", "shockwave", "ink_clone"] else GameState.tex_glow
	for mp in micro_parts:
		var t_mp: float = float(mp["age"]) / float(mp["life"])
		var a_mp: float = (1.0 - t_mp) * fade * 0.85
		var c_mp: Color = mp["col"]
		var p_loc: Vector2 = Vector2(mp["pos"]) - position
		var r_mp: float = float(mp["r"]) * (1.0 - t_mp * 0.45) * 1.9
		if mp_tex != null:
			draw_texture_rect(mp_tex, Rect2(p_loc.x - r_mp, p_loc.y - r_mp, r_mp * 2.0, r_mp * 2.0), false, Color(c_mp.r, c_mp.g, c_mp.b, a_mp))
		else:
			draw_circle(p_loc, r_mp * 0.52, Color(c_mp.r, c_mp.g, c_mp.b, a_mp))

	# 2. Painterly motion-history trail for high-speed projectiles
	if trail.size() >= 2 and kind in ["fireball", "ink_blade", "boulder", "bubble", "super_wave", "tidal_wave", "void_orb"]:
		var tr_tex: Texture2D = GameState.tex_slash_arc if GameState.tex_slash_arc != null else GameState.tex_glow
		for k in range(trail.size() - 1):
			var t_tr: float = 1.0 - float(k) / float(trail.size())
			var p_a: Vector2 = trail[k] - position
			var p_b: Vector2 = trail[k + 1] - position
			var seg_v: Vector2 = p_b - p_a
			var seg_len: float = seg_v.length()
			if seg_len < 1.0:
				continue
			var tr_w: float = radius * (0.95 if kind != "bubble" else 0.58) * t_tr
			var tr_col: Color = color_main
			if kind == "fireball":
				tr_col = Color(1.0, 0.42, 0.08)
			elif kind == "ink_blade":
				tr_col = color_dark.lerp(color_main, t_tr * 0.65)
			elif kind == "boulder":
				tr_col = Color(0.42, 0.34, 0.28).lerp(color_main, t_tr * 0.35)
			if tr_tex != null:
				draw_set_transform((p_a + p_b) * 0.5, seg_v.angle(), Vector2.ONE)
				draw_texture_rect(tr_tex, Rect2(-seg_len * 0.85, -tr_w * 0.85, seg_len * 1.7, tr_w * 1.7), false, Color(tr_col.r, tr_col.g, tr_col.b, 0.42 * t_tr * fade))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_line(p_a, p_b, Color(tr_col.r, tr_col.g, tr_col.b, 0.38 * t_tr * fade), tr_w, _aa)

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
	if GameState.tex_glow != null:
		var gr: float = radius * 1.75
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.34 * fade))
	if GameState.tex_bubble != null:
		var br: float = radius * 1.18
		draw_texture_rect(GameState.tex_bubble, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(0.86, 0.98, 1.0, 0.96 * fade))
		draw_texture_rect(GameState.tex_bubble, Rect2(-br * 0.9, -br * 0.9, br * 1.8, br * 1.8), false, Color(color_main.r, color_main.g, color_main.b, 0.45 * fade))
	else:
		draw_circle(Vector2.ZERO, radius, Color(color_main.r, color_main.g, color_main.b, 0.55 * fade))
	if GameState.tex_spark_star != null:
		var sr: float = radius * 0.48
		draw_texture_rect(GameState.tex_spark_star, Rect2(-radius * 0.36 - sr, -radius * 0.36 - sr, sr * 2.0, sr * 2.0), false, Color(1.0, 1.0, 1.0, 0.85 * fade))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ink_cloud(fade: float) -> void:
	var blot_tex: Texture2D = GameState.tex_ink_blot
	var mist_tex: Texture2D = GameState.tex_mist_puff
	if blot_tex != null:
		for i in range(4):
			var a: float = age * (1.2 if i % 2 == 0 else -0.95) + float(i) * (TAU / 4.0)
			var dist: float = radius * 0.28 * (0.78 + 0.22 * sin(age * 3.8 + float(i)))
			var p := Vector2(cos(a) * dist, sin(a) * dist * 0.72)
			var sz: float = radius * (1.42 + 0.16 * cos(age * 4.2 + float(i)))
			draw_set_transform(p, a * 0.45, Vector2.ONE)
			draw_texture_rect(blot_tex, Rect2(-sz, -sz, sz * 2.0, sz * 2.0), false, Color(color_dark.r * 0.65, color_dark.g * 0.55, color_dark.b * 0.85, 0.78 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mist_tex != null:
		for i in range(4):
			var sa: float = float(i) * (TAU / 4.0) + age * 2.0
			var sp := Vector2(cos(sa) * radius * 0.38, sin(sa) * radius * 0.26)
			var ms: float = radius * (0.98 + 0.14 * sin(age * 4.8 + float(i)))
			draw_texture_rect(mist_tex, Rect2(sp.x - ms, sp.y - ms, ms * 2.0, ms * 2.0), false, Color(color_main.r * 0.72, color_main.g * 0.72, color_main.b, 0.52 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = radius * 1.45
		var vh: float = radius * 0.82
		draw_set_transform(Vector2.ZERO, sin(age * 2.4) * 0.25, Vector2.ONE)
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vh, vw * 2.0, vh * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.62 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shockwave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var pulse: float = 0.90 + 0.10 * sin(age * 26.0)
	if GameState.tex_floor_crack != null:
		var cw: float = radius * 1.85
		draw_texture_rect(GameState.tex_floor_crack, Rect2(-cw, 4.0, cw * 2.0, radius * 0.62), false, Color(color_main.r, color_main.g, color_main.b, 0.86 * fade))
	if GameState.tex_mist_puff != null:
		var mw: float = radius * 1.45 * pulse
		var mh: float = radius * 1.05
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-mw, -mh * 0.95, mw * 2.0, mh * 1.5), false, Color(color_main.r, color_main.g * 0.82, color_main.b * 0.55, 0.58 * fade))
	if GameState.tex_water_plume != null:
		var pw: float = radius * 0.98
		var ph: float = radius * 1.85 * pulse
		draw_set_transform(Vector2(dir_x * radius * 0.1, 22.0), dir_x * 0.14, Vector2.ONE)
		draw_texture_rect(GameState.tex_water_plume, Rect2(-pw, -ph, pw * 2.0, ph), false, Color(color_main.r, color_main.g, color_main.b, 0.90 * fade))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-pw * 0.65, -ph * 0.84, pw * 1.3, ph * 0.84), false, Color(1.0, 0.95, 0.70, 0.86 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		var sw: float = radius * 1.55
		var sh: float = radius * 1.15
		draw_set_transform(Vector2(dir_x * radius * 0.25, -radius * 0.35), -dir_x * 0.28, Vector2(dir_x, 1.0))
		draw_texture_rect(GameState.tex_slash_arc, Rect2(-sw, -sh, sw * 2.0, sh * 2.0), false, Color(1.0, 0.92, 0.58, 0.85 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws a hand-painted tentacle sprite bent smoothly along a polyline spine using ArmSystem's UV layout:
## u = 0.0 (base) -> 1.0 (tip), v = 0.0 (dorsal) -> 1.0 (suckers, inverted when flip_v is true).
func _draw_uv_tentacle(
	pts: PackedVector2Array,
	tex: Texture2D,
	base_half_w: float,
	tip_half_w: float,
	tint_col: Color,
	flip_v: bool = false
) -> void:
	var n: int = pts.size()
	if n < 2 or tex == null:
		return
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.resize(n * 2)
	uvs.resize(n * 2)
	cols.resize(n * 2)
	cols.fill(tint_col)
	var v_neg: float = 1.0 if flip_v else 0.0
	var v_pos: float = 0.0 if flip_v else 1.0
	var denom: float = float(n - 1)
	for j in range(n):
		var tang: Vector2 = (pts[1] - pts[0]) if j == 0 else ((pts[n - 1] - pts[n - 2]) if j == n - 1 else (pts[j + 1] - pts[j - 1]))
		tang = tang.normalized() if tang.length_squared() > 0.001 else Vector2.DOWN
		var nm := Vector2(-tang.y, tang.x)
		var u: float = float(j) / denom
		var hw: float = lerpf(base_half_w, tip_half_w, pow(u, 0.85))
		if j == 0:
			hw *= 0.90
		verts[j * 2] = pts[j] - nm * hw
		verts[j * 2 + 1] = pts[j] + nm * hw
		uvs[j * 2] = Vector2(u, v_neg)
		uvs[j * 2 + 1] = Vector2(u, v_pos)
	var indices := PackedInt32Array()
	indices.resize((n - 1) * 6)
	var k: int = 0
	for j in range(n - 1):
		var i0: int = j * 2
		indices[k] = i0
		indices[k + 1] = i0 + 1
		indices[k + 2] = i0 + 2
		indices[k + 3] = i0 + 1
		indices[k + 4] = i0 + 3
		indices[k + 5] = i0 + 2
		k += 6
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, verts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


func _draw_ink_clone(fade: float) -> void:
	_ensure_fighter_sprites()
	var armed: bool = (age >= 0.28)
	var pulse: float = 0.72 + 0.28 * sin(age * 11.0)
	var ring_col: Color = color_main if armed else Color(0.55, 0.62, 0.92)
	var bob: float = sin(age * 5.8) * 3.5

	# Ink puddle base + swirling vortex anchor ring + soft phantom aura
	if GameState.tex_ink_puddle != null:
		var pw: float = radius * 1.68
		var ph: float = radius * 0.72
		draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw, 18.0, pw * 2.0, ph), false, Color(0.06, 0.14, 0.24, 0.86 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = radius * (1.28 + 0.08 * sin(age * 9.0))
		var vh: float = radius * 0.54
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, 14.0, vw * 2.0, vh), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.84 * pulse * fade))
	if GameState.tex_glow != null:
		var gr: float = radius * 1.65
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -24.0 + bob - gr, gr * 2.0, gr * 2.0), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.34 * pulse * fade))
	if GameState.tex_mist_puff != null:
		var ms: float = radius * 1.38
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-ms, -26.0 - ms * 0.58 + bob, ms * 2.0, ms * 1.55), false, Color(color_dark.r * 0.85, color_main.g * 0.75, color_main.b, 0.42 * fade))

	# 5 curved swaying UV-skinned phantom Mirage tentacles flowing beneath the mantle
	var phantom_tint := Color(color_dark.lerp(ring_col, 0.58).r, color_dark.lerp(ring_col, 0.58).g, color_dark.lerp(ring_col, 0.58).b, 0.86 * fade)
	var tent_tint := phantom_tint.darkened(0.08)
	tent_tint.a = 0.84 * fade
	if _mirage_tent_tex != null:
		var base_y: float = -2.0 + bob * 0.6
		var spread_x: Array[float] = [-26.0, -13.0, 0.0, 13.0, 26.0]
		for ti in range(5):
			var sx: float = spread_x[ti]
			var sway: float = sin(age * 6.2 + float(ti) * 1.35) * 9.0
			var root_p := Vector2(sx * 0.42, base_y)
			var c1 := Vector2(sx * 0.78 + sway * 0.35, base_y + 15.0)
			var c2 := Vector2(sx * 1.08 - sway * 0.45, base_y + 30.0)
			var tip_p := Vector2(sx * 1.18 + sway, base_y + 42.0 + float(ti % 2) * 3.0)
			var spine: PackedVector2Array = GameState.sample_cubic_bezier(root_p, c1, c2, tip_p, 8)
			_draw_uv_tentacle(spine, _mirage_tent_tex, 10.5, 4.2, tent_tint, ti < 2)

	# Painted phantom Mirage mantle cleanly above the tentacles (real painted eye visible, no forehead stars)
	if _mirage_mantle_tex != null:
		var m_rect := Rect2(-40.0, -56.0 + bob, 80.0, 72.0)
		draw_texture_rect(_mirage_mantle_tex, m_rect.grow(3.5), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.24 * pulse * fade))
		draw_texture_rect(_mirage_mantle_tex, m_rect, false, phantom_tint)
	elif GameState.tex_ink_blot != null:
		draw_texture_rect(GameState.tex_ink_blot, Rect2(-36.0, -48.0 + bob, 72.0, 72.0), false, phantom_tint)

	if armed and GameState.tex_shock_ring != null:
		var sr: float = radius * (0.95 + 0.24 * fmod(age * 1.85, 1.0))
		var sa: float = (1.0 - fmod(age * 1.85, 1.0)) * 0.56 * fade
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -10.0 - sr, sr * 2.0, sr * 2.0), false, Color(ring_col.r, ring_col.g, ring_col.b, sa))


func _draw_volt_mine(fade: float) -> void:
	var pulse: float = 0.72 + 0.28 * sin(age * 18.0)
	if GameState.tex_glow != null:
		var gr: float = radius * 1.95
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.68 * pulse * fade))
	if GameState.tex_vortex_ring != null:
		for ring_i in range(2):
			var tilt_a: float = (0.55 if ring_i == 0 else -0.55) + age * (3.2 if ring_i == 0 else -3.8)
			draw_set_transform(Vector2.ZERO, tilt_a, Vector2.ONE)
			var rw: float = radius * 1.42
			var rh: float = radius * 0.72
			draw_texture_rect(GameState.tex_vortex_ring, Rect2(-rw, -rh, rw * 2.0, rh * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.85 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var sr: float = radius * (1.05 + 0.14 * pulse)
		draw_set_transform(Vector2.ZERO, -age * 4.5, Vector2.ONE)
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(0.95, 0.98, 1.0, 0.72 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_lightning_bolt != null:
		for b_i in range(3):
			var ang: float = age * 7.2 + float(b_i) * (TAU / 3.0)
			draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
			var bw: float = radius * 1.55
			var bh: float = radius * 0.65
			draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-bw * 0.1, -bh * 0.5, bw, bh), false, Color(color_main.lerp(Color.WHITE, 0.45).r, color_main.lerp(Color.WHITE, 0.45).g, 1.0, 0.95 * pulse * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = radius * (0.98 + 0.18 * pulse)
		draw_set_transform(Vector2.ZERO, age * 5.2, Vector2.ONE)
		draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ink_blade(fade: float) -> void:
	var spin: float = age * 19.0
	if GameState.tex_glow != null:
		var gr: float = radius * 1.85
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.44 * fade))
	if GameState.tex_ink_blot != null:
		var br: float = radius * 1.32
		draw_set_transform(Vector2.ZERO, -spin * 0.72, Vector2.ONE)
		draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(color_dark.r, color_dark.g, color_dark.b, 0.92 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		var sr: float = radius * 1.56
		for bi in range(2):
			var ba: float = spin + float(bi) * PI
			draw_set_transform(Vector2.ZERO, ba, Vector2(1.12, 0.72))
			var col_b: Color = Color(color_main.r, color_main.g, color_main.b, 0.94 * fade) if bi == 0 else Color(color_dark.lerp(color_main, 0.55).r, color_dark.lerp(color_main, 0.55).g, color_dark.lerp(color_main, 0.55).b, 0.90 * fade)
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, col_b)
		draw_set_transform(Vector2.ZERO, -spin * 1.15, Vector2(0.95, 0.62))
		draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr * 0.82, -sr * 0.82, sr * 1.64, sr * 1.64), false, Color(1.0, 1.0, 1.0, 0.70 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var gs: float = radius * 0.72
		draw_set_transform(Vector2.ZERO, spin * 0.5, Vector2.ONE)
		draw_texture_rect(GameState.tex_spark_star, Rect2(-gs, -gs, gs * 2.0, gs * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_geyser(fade: float) -> void:
	if age < 0.18:
		var pulse_w: float = 0.65 + 0.35 * sin(age * 45.0)
		var warn_r: float = radius * (0.65 + age * 4.2)
		if GameState.tex_vortex_ring != null:
			draw_texture_rect(GameState.tex_vortex_ring, Rect2(-warn_r * 1.25, 22.0, warn_r * 2.5, warn_r * 0.95), false, Color(color_main.r, color_main.g, color_main.b, 0.85 * pulse_w))
		if GameState.tex_shock_ring != null:
			draw_set_transform(Vector2(0.0, 42.0), 0.0, Vector2(1.0, 0.36))
			draw_texture_rect(GameState.tex_shock_ring, Rect2(-warn_r, -warn_r, warn_r * 2.0, warn_r * 2.0), false, Color(0.88, 0.99, 1.0, 0.90))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_bubble != null:
			for b_i in range(4):
				var bx: float = sin(float(b_i) * 2.1 + age * 18.0) * radius * 0.6
				var by: float = 42.0 - fmod(age * 9.0 + float(b_i) * 0.25, 1.0) * 38.0
				draw_texture_rect(GameState.tex_bubble, Rect2(bx - 7.0, by - 7.0, 14.0, 14.0), false, Color(0.92, 0.99, 1.0, 0.90))
		return

	var er_t: float = clampf((age - 0.18) / 0.12, 0.0, 1.0)
	var h: float = 220.0 * er_t
	var sway: float = sin(age * 16.0) * 6.0
	if GameState.tex_water_plume != null:
		var pw: float = radius * 1.48
		draw_texture_rect(GameState.tex_water_plume, Rect2(-pw + sway * 0.3, 52.0 - h, pw * 2.0, h), false, Color(0.18, 0.62, 0.96, 0.78 * fade))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-pw * 0.78 - sway * 0.25, 52.0 - h * 1.04, pw * 1.56, h * 1.04), false, Color(0.82, 0.98, 1.0, 0.92 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = radius * 1.42
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, 24.0, vw * 2.0, radius * 0.85), false, Color(0.82, 0.99, 1.0, 0.88 * fade))
	if GameState.tex_mist_puff != null:
		var top_p := Vector2(sway, 48.0 - h)
		var ms: float = radius * 1.25
		draw_texture_rect(GameState.tex_mist_puff, Rect2(top_p.x - ms, top_p.y - ms * 0.65, ms * 2.0, ms * 1.4), false, Color(0.92, 0.99, 1.0, 0.82 * fade))
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-radius * 1.25, 18.0, radius * 2.5, radius * 0.95), false, Color(0.90, 0.98, 1.0, 0.76 * fade))
	if GameState.tex_bubble != null:
		for b_i in range(6):
			var bp: float = fmod(age * 3.8 + float(b_i) * 0.17, 1.0)
			var bx: float = sin(age * 11.0 + float(b_i) * 1.8) * radius * 0.72
			var by: float = 44.0 - bp * h
			var bs: float = 6.0 + (1.0 - bp) * 6.0
			draw_texture_rect(GameState.tex_bubble, Rect2(bx - bs, by - bs, bs * 2.0, bs * 2.0), false, Color(0.95, 1.0, 1.0, 0.88 * (1.0 - bp * 0.4) * fade))


func _draw_tornado(fade: float) -> void:
	if GameState.tex_mist_puff != null:
		for m_i in range(4):
			var mf: float = float(m_i) / 3.0
			var my: float = lerpf(32.0, -52.0, mf)
			var mw: float = radius * lerpf(0.65, 1.55, mf)
			var ox: float = sin(age * 18.0 + float(m_i) * 1.4) * 9.0
			draw_texture_rect(GameState.tex_mist_puff, Rect2(ox - mw, my - mw * 0.55, mw * 2.0, mw * 1.1), false, Color(color_main.r, color_main.g, color_main.b, (0.36 + mf * 0.12) * fade))
	if GameState.tex_vortex_ring != null:
		for k in range(5):
			var frac: float = float(k) / 4.0
			var ky: float = lerpf(36.0, -56.0, frac)
			var kw: float = radius * lerpf(0.62, 1.52, frac)
			var kh: float = kw * 0.48
			var ox: float = sin(age * 22.0 + float(k) * 1.3) * 10.0
			var flip_x: float = 1.0 if (int(age * 10.0) + k) % 2 == 0 else -1.0
			draw_set_transform(Vector2(ox, ky), sin(age * 12.0 + float(k)) * 0.14, Vector2(flip_x, 1.0))
			draw_texture_rect(GameState.tex_vortex_ring, Rect2(-kw, -kh, kw * 2.0, kh * 2.0), false, Color(color_main.lerp(Color.WHITE, frac * 0.45).r, color_main.lerp(Color.WHITE, frac * 0.45).g, color_main.lerp(Color.WHITE, frac * 0.45).b, 0.88 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		for w_i in range(2):
			var wy: float = lerpf(16.0, -34.0, float(w_i))
			var wr: float = radius * (1.05 + float(w_i) * 0.35)
			draw_set_transform(Vector2(0.0, wy), age * (11.0 if w_i == 0 else -13.0), Vector2(1.0, 0.55))
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-wr, -wr, wr * 2.0, wr * 2.0), false, Color(0.95, 1.0, 0.98, 0.65 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_boulder(fade: float) -> void:
	if GameState.tex_glow != null:
		var gr: float = radius * 1.75
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.36 * fade))
	if GameState.tex_mist_puff != null:
		var ms: float = radius * 1.48
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-ms, -ms * 0.92, ms * 2.0, ms * 1.84), false, Color(0.56, 0.46, 0.38, 0.44 * fade))

	var rot: float = age * 9.5 * signf(velocity.x if absf(velocity.x) > 1.0 else 1.0)
	draw_set_transform(Vector2.ZERO, rot, Vector2.ONE)
	if GameState.tex_boulder != null:
		var br: float = radius * 1.28
		draw_texture_rect(GameState.tex_boulder, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_spark_star != null:
			var sp_s: float = radius * 0.44
			draw_set_transform(Vector2(cos(rot) * radius * 0.72, sin(rot) * radius * 0.72), age * 7.0, Vector2.ONE)
			draw_texture_rect(GameState.tex_spark_star, Rect2(-sp_s, -sp_s, sp_s * 2.0, sp_s * 2.0), false, Color(0.75, 1.0, 0.80, 0.80 * fade))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Vector fallback if texture unavailable
	var c_dark: Color = color_main.darkened(0.28)
	c_dark.a = fade
	var c_lit: Color = color_main.lightened(0.30)
	c_lit.a = fade
	var out_c := Color(0.14, 0.10, 0.09, fade)
	for ci in range(3):
		var ca: float = float(ci) * (TAU / 3.0) + 0.4
		var c_base := Vector2(cos(ca), sin(ca)) * (radius * 0.72)
		var c_tip := Vector2(cos(ca), sin(ca)) * (radius * 1.28)
		GameState.draw_beveled_crystal(self, c_base, c_tip, radius * 0.22, c_lit, c_dark, out_c, 2.2, _aa)
		if GameState.tex_spark_star != null:
			draw_texture_rect(GameState.tex_spark_star, Rect2(c_tip.x - 10.0, c_tip.y - 10.0, 20.0, 20.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.75 * fade))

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
	draw_polyline(rock_pts, out_c, 3.6, _aa)
	draw_line(rock_pts[5], Vector2.ZERO, out_c, 2.2, _aa)

	# Glowing emerald fissure crack across boulder face
	draw_polyline(PackedVector2Array([
		Vector2(-radius * 0.52, -radius * 0.18),
		Vector2(-radius * 0.10, radius * 0.06),
		Vector2(radius * 0.14, -radius * 0.24),
		Vector2(radius * 0.50, radius * 0.16),
	]), Color(color_main.r, color_main.g, color_main.b, 0.94 * fade), 3.0, _aa)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_earth_spire(fade: float) -> void:
	if age < 0.08:
		var pulse_e: float = 0.7 + 0.3 * sin(age * 60.0)
		if GameState.tex_floor_crack != null:
			draw_texture_rect(GameState.tex_floor_crack, Rect2(-radius * 1.4, 24.0, radius * 2.8, 36.0), false, Color(color_main.r, color_main.g, color_main.b, pulse_e))
		if GameState.tex_shock_ring != null:
			draw_set_transform(Vector2(0.0, 44.0), 0.0, Vector2(1.0, 0.36))
			draw_texture_rect(GameState.tex_shock_ring, Rect2(-radius * 1.25, -radius * 1.25, radius * 2.5, radius * 2.5), false, Color(color_main.r, color_main.g, color_main.b, pulse_e))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var er_s: float = clampf((age - 0.08) / 0.10, 0.25, 1.0)
	var sh: float = 148.0 * er_s
	var out_c := Color(0.12, 0.09, 0.08, fade)
	var c_lit: Color = color_main.lightened(0.32)
	c_lit.a = fade
	var c_dark: Color = color_main.darkened(0.24)
	c_dark.a = fade

	if GameState.tex_glow != null:
		draw_texture_rect(GameState.tex_glow, Rect2(-radius * 1.6, 20.0 - sh * 0.9, radius * 3.2, sh * 1.1), false, Color(color_main.r, color_main.g, color_main.b, 0.30 * fade))
	if GameState.tex_floor_crack != null:
		draw_texture_rect(GameState.tex_floor_crack, Rect2(-radius * 1.5, 32.0, radius * 3.0, 38.0), false, Color(1.0, 0.85, 0.55, 0.85 * fade))
	if GameState.tex_vortex_ring != null:
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-radius * 1.4, 24.0, radius * 2.8, 42.0), false, Color(color_main.r, color_main.g, color_main.b, 0.55 * fade))
	if GameState.tex_mist_puff != null:
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-radius * 1.35, 12.0, radius * 2.7, 52.0), false, Color(0.58, 0.48, 0.38, 0.56 * fade))

	if GameState.tex_earth_spire != null:
		var sp_w: float = radius * 2.45
		var sp_h: float = 166.0 * er_s
		draw_texture_rect(GameState.tex_earth_spire, Rect2(-sp_w * 0.5, 52.0 - sp_h, sp_w, sp_h), false, Color(1.0, 1.0, 1.0, fade))
		if GameState.tex_spark_star != null:
			draw_texture_rect(GameState.tex_spark_star, Rect2(-22.0, 52.0 - sp_h - 18.0, 44.0, 44.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.88 * fade))
		return

	# Vector fallback if texture unavailable
	GameState.draw_beveled_crystal(self, Vector2(-radius * 0.42, 48.0), Vector2(-radius * 0.92, 48.0 - sh * 0.56), radius * 0.24, c_lit, c_dark, out_c, 2.2, _aa)
	GameState.draw_beveled_crystal(self, Vector2(radius * 0.42, 48.0), Vector2(radius * 0.92, 48.0 - sh * 0.52), radius * 0.24, c_lit, c_dark, out_c, 2.2, _aa)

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
	draw_polyline(full_out, out_c, 3.6, _aa)
	draw_line(Vector2(0.0, 48.0 - sh), Vector2(0.0, 48.0), Color(color_main.r, color_main.g, color_main.b, 0.95 * fade), 3.8, _aa)
	if GameState.tex_spark_star != null:
		draw_texture_rect(GameState.tex_spark_star, Rect2(-22.0, 48.0 - sh - 22.0, 44.0, 44.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.92 * fade))


func _draw_fireball(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var pulse: float = 0.90 + 0.10 * sin(age * 28.0)
	if GameState.tex_glow != null:
		var gr: float = radius * 2.15 * pulse
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(1.0, 0.42, 0.08, 0.68 * fade))
	# Layered horizontal painterly flame tongues trailing opposite to travel direction
	if GameState.tex_water_plume != null:
		var rot_tail: float = -PI * 0.5 if dir_x > 0.0 else PI * 0.5
		var sw1: float = sin(age * 24.0) * 0.09
		var sw2: float = cos(age * 29.0) * 0.08
		draw_set_transform(Vector2(dir_x * radius * 0.25, 0.0), rot_tail + sw1, Vector2(1.0, 1.05 * pulse))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 1.15, -radius * 3.1, radius * 2.3, radius * 3.1), false, Color(0.92, 0.18, 0.04, 0.88 * fade))
		draw_set_transform(Vector2(dir_x * radius * 0.30, -radius * 0.12), rot_tail - sw2, Vector2(0.82, 0.95 * pulse))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 0.95, -radius * 2.65, radius * 1.9, radius * 2.65), false, Color(1.0, 0.56, 0.10, 0.94 * fade))
		draw_set_transform(Vector2(dir_x * radius * 0.32, 0.0), rot_tail + sw2 * 0.5, Vector2(0.58, 0.85))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 0.78, -radius * 2.1, radius * 1.56, radius * 2.1), false, Color(1.0, 0.94, 0.52, 0.92 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_mist_puff != null:
		for m_i in range(2):
			var ox: float = -dir_x * radius * (1.05 + float(m_i) * 0.85)
			var oy: float = sin(age * 18.0 + float(m_i) * 2.1) * radius * 0.22
			var ms: float = radius * (1.05 + float(m_i) * 0.18)
			draw_texture_rect(GameState.tex_mist_puff, Rect2(ox - ms, oy - ms, ms * 2.0, ms * 2.0), false, Color(1.0, 0.38, 0.08, (0.48 - float(m_i) * 0.12) * fade))
	if GameState.tex_shock_ring != null:
		var sr: float = radius * 1.18 * pulse
		draw_set_transform(Vector2(dir_x * radius * 0.08, 0.0), age * 9.0 * dir_x, Vector2.ONE)
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(1.0, 0.68, 0.16, 0.82 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = radius * 1.12 * pulse
		draw_set_transform(Vector2(dir_x * radius * 0.16, 0.0), age * 12.0, Vector2.ONE)
		draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 0.96, 0.72, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tidal_wave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	var bob: float = sin(age * 14.0) * 4.0
	var deep_c := color_main.lerp(Color("#0369a1"), 0.55)
	if GameState.tex_glow != null:
		var gr: float = radius * 1.95
		draw_texture_rect(GameState.tex_glow, Rect2(-gr * 1.15, -gr * 0.85, gr * 2.3, gr * 1.7), false, Color(color_main.r, color_main.g, color_main.b, 0.42 * fade))
	# Multi-layered painterly surging ocean plumes curving forward in dir_x
	if GameState.tex_water_plume != null:
		draw_set_transform(Vector2(-dir_x * radius * 0.28, 44.0 + bob * 0.35), dir_x * 0.42, Vector2(dir_x, 1.0))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 1.25, -radius * 2.25, radius * 2.5, radius * 2.25), false, Color(deep_c.r, deep_c.g, deep_c.b, 0.90 * fade))
		draw_set_transform(Vector2(dir_x * radius * 0.08, 44.0 + bob * 0.5), dir_x * 0.54, Vector2(dir_x, 1.0))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 1.05, -radius * 2.05, radius * 2.1, radius * 2.05), false, Color(color_main.r, color_main.g, color_main.b, 0.92 * fade))
		draw_set_transform(Vector2(dir_x * radius * 0.28, 44.0 + bob * 0.65), dir_x * 0.66, Vector2(dir_x, 1.0))
		draw_texture_rect(GameState.tex_water_plume, Rect2(-radius * 0.78, -radius * 1.75, radius * 1.56, radius * 1.75), false, Color(0.84, 0.98, 1.0, 0.84 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Dual curling Hokusai foam crest ribbons along the leading lip
	if GameState.tex_slash_arc != null:
		draw_set_transform(Vector2(dir_x * radius * 0.18, -radius * 0.42 + bob), dir_x * 0.48, Vector2(dir_x * 1.15, 0.88))
		draw_texture_rect(GameState.tex_slash_arc, Rect2(-radius * 1.22, -radius * 1.12, radius * 2.44, radius * 2.24), false, Color(0.88, 0.99, 1.0, 0.92 * fade))
		draw_set_transform(Vector2(dir_x * radius * 0.36, -radius * 0.52 + bob), dir_x * 0.72, Vector2(dir_x * 0.95, 0.76))
		draw_texture_rect(GameState.tex_slash_arc, Rect2(-radius * 1.0, -radius * 0.95, radius * 2.0, radius * 1.9), false, Color(1.0, 1.0, 1.0, 0.90 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Billowing sea spray mist at crest lip & churned base foam
	if GameState.tex_mist_puff != null:
		draw_texture_rect(GameState.tex_mist_puff, Rect2(dir_x * radius * 0.42 - radius * 0.95, -radius * 1.15 + bob, radius * 1.9, radius * 1.25), false, Color(0.92, 0.99, 1.0, 0.82 * fade))
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-radius * 1.35, 14.0, radius * 2.7, radius * 0.95), false, Color(0.88, 0.98, 1.0, 0.78 * fade))
	# Rising crisp sea-foam bubbles
	if GameState.tex_bubble != null:
		for bi in range(4):
			var bp: float = fmod(age * 2.6 + float(bi) * 0.25, 1.0)
			var bx: float = dir_x * radius * (0.65 - bp * 1.25)
			var by: float = -radius * (0.75 - bp * 0.55) + sin(age * 12.0 + float(bi)) * 8.0 + bp * 32.0
			var bs: float = (9.5 - bp * 3.5)
			draw_texture_rect(GameState.tex_bubble, Rect2(bx - bs, by - bs, bs * 2.0, bs * 2.0), false, Color(0.95, 1.0, 1.0, 0.90 * (1.0 - bp * 0.45) * fade))


func _draw_super_wave(fade: float) -> void:
	var dir_x: float = signf(velocity.x) if absf(velocity.x) > 1.0 else 1.0
	if GameState.tex_glow != null:
		var gr: float = radius * 2.1
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(color_main.r, color_main.g, color_main.b, 0.52 * fade))
	if GameState.tex_slash_arc != null:
		for i in range(3):
			var oy: float = (float(i) - 1.0) * radius * 0.42
			var sr: float = radius * (1.65 - absf(float(i) - 1.0) * 0.25)
			draw_set_transform(Vector2(-dir_x * radius * (0.45 + float(i) * 0.18), oy), sin(age * 16.0 + float(i)) * 0.22, Vector2(dir_x * 1.45, 0.72))
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).r, color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).g, color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).b, 0.85 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var ring_r: float = radius * 1.45
		draw_set_transform(Vector2(dir_x * radius * 0.18, 0.0), age * 6.0 * dir_x, Vector2(0.55, 1.15))
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-ring_r, -ring_r, ring_r * 2.0, ring_r * 2.0), false, Color(1.0, 1.0, 1.0, 0.88 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_vortex_ring != null:
		var vw: float = radius * 1.65
		draw_set_transform(Vector2(-dir_x * radius * 0.6, 0.0), PI * 0.5, Vector2.ONE)
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vw * 0.45, vw * 2.0, vw * 0.9), false, Color(color_main.r, color_main.g, color_main.b, 0.78 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = radius * 1.25
		draw_set_transform(Vector2(dir_x * radius * 0.16, 0.0), age * 9.0, Vector2.ONE)
		draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 1.0, 1.0, 0.95 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_abyss_tentacle(_fade: float) -> void:
	_ensure_fighter_sprites()
	# Position anchor sits at (target_x, FLOOR_Y - 48.0), so floor level is local y = 48.0
	var floor_y_loc: float = 48.0
	var tele_dur: float = maxf(telegraph_duration, 0.25)
	if age < tele_dur:
		var prog: float = clampf(age / tele_dur, 0.0, 1.0)
		var pulse_w: float = 0.68 + 0.32 * sin(age * 28.0)
		if GameState.tex_ink_puddle != null:
			var pw: float = radius * 1.48
			draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw, floor_y_loc - pw * 0.26, pw * 2.0, pw * 0.52), false, Color(0.28, 0.04, 0.28, (0.55 + 0.30 * prog) * pulse_w))
		if GameState.tex_shock_ring != null:
			draw_set_transform(Vector2(0.0, floor_y_loc), 0.0, Vector2(1.0, 0.34))
			var sr_out: float = radius * 1.32
			draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr_out, -sr_out, sr_out * 2.0, sr_out * 2.0), false, Color(1.0, 0.30, 0.44, 0.92 * pulse_w))
			var shrink_r: float = maxf(10.0, radius * 1.25 * (1.0 - prog))
			draw_texture_rect(GameState.tex_shock_ring, Rect2(-shrink_r, -shrink_r, shrink_r * 2.0, shrink_r * 2.0), false, Color("#fde047"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_spark_star != null:
			for bi in range(3):
				var bp: float = fmod(age * 4.0 + float(bi) * 0.33, 1.0)
				var bx: float = sin(float(bi) * 2.4 + age * 14.0) * radius * 0.62
				var bs: float = (1.0 - bp * 0.45) * 10.0
				draw_texture_rect(GameState.tex_spark_star, Rect2(bx - bs, floor_y_loc - bp * 46.0 - bs, bs * 2.0, bs * 2.0), false, Color(1.0, 0.80, 0.22, 0.90 * (1.0 - bp)))
		return

	var after_t: float = age - tele_dur
	var retract_t: float = clampf((lifetime - age) / 0.14, 0.0, 1.0)
	var rise: float = minf(clampf(after_t / 0.10, 0.0, 1.0), retract_t)
	var h: float = 200.0 * rise
	if h < 12.0:
		return
	var base_p := Vector2(0.0, floor_y_loc + 6.0)
	var tip_p := Vector2(sin(age * 16.0) * 16.0, floor_y_loc - h)
	if GameState.tex_ink_puddle != null:
		var pw2: float = radius * 1.55
		draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw2, floor_y_loc - pw2 * 0.24, pw2 * 2.0, pw2 * 0.48), false, Color(0.14, 0.03, 0.22, 0.92 * rise))
	var ctrl_a := base_p + Vector2(-24.0, -h * 0.36)
	var ctrl_b := base_p + Vector2(20.0, -h * 0.72)
	var spine: PackedVector2Array = GameState.sample_cubic_bezier(base_p, ctrl_a, ctrl_b, tip_p, 12)
	if _kraken_tent_tex != null:
		_draw_uv_tentacle(spine, _kraken_tent_tex, radius * 0.86, 12.0, Color(1.0, 0.95, 1.0, rise), false)
	else:
		var n: int = spine.size()
		var pts := PackedVector2Array()
		var rim_pts := PackedVector2Array()
		pts.resize(n * 2)
		rim_pts.resize(n * 2)
		for j in range(n):
			var frac: float = float(j) / float(n - 1)
			var tang: Vector2 = (spine[1] - spine[0]) if j == 0 else ((spine[n - 1] - spine[n - 2]) if j == n - 1 else (spine[j + 1] - spine[j - 1]))
			tang = tang.normalized() if tang.length_squared() > 0.001 else Vector2.UP
			var nm := Vector2(-tang.y, tang.x)
			var r_w: float = lerpf(radius * 0.76, 5.5, pow(frac, 0.85))
			pts[j] = spine[j] + nm * r_w
			pts[n * 2 - 1 - j] = spine[j] - nm * r_w
			rim_pts[j] = spine[j] + nm * (r_w + 3.2)
			rim_pts[n * 2 - 1 - j] = spine[j] - nm * (r_w + 3.2)
		draw_colored_polygon(rim_pts, Color(0.08, 0.01, 0.16, 0.92 * rise))
		draw_colored_polygon(pts, Color(0.32, 0.09, 0.56, 0.98 * rise))
	if GameState.tex_spark_star != null:
		var ts: float = 18.0 * rise
		draw_texture_rect(GameState.tex_spark_star, Rect2(tip_p.x - ts, tip_p.y - ts, ts * 2.0, ts * 2.0), false, Color(1.0, 0.84, 0.36, 0.92 * rise))
	if GameState.tex_vortex_ring != null:
		var vw: float = radius * 1.38
		draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, floor_y_loc - vw * 0.34, vw * 2.0, vw * 0.68), false, Color(0.98, 0.78, 0.22, 0.90 * rise))
	if GameState.tex_mist_puff != null:
		draw_texture_rect(GameState.tex_mist_puff, Rect2(-radius * 1.3, floor_y_loc - 28.0, radius * 2.6, 56.0), false, Color(0.46, 0.16, 0.70, 0.65 * rise))


func _draw_void_orb(fade: float) -> void:
	var spin: float = age * 9.0
	if GameState.tex_glow != null:
		var gr: float = radius * 2.1
		draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(0.58, 0.18, 0.98, 0.56 * fade))
	if GameState.tex_ink_blot != null:
		var br: float = radius * 1.25
		draw_set_transform(Vector2.ZERO, spin * 0.45, Vector2.ONE)
		draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(0.10, 0.02, 0.22, 0.96 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var sr: float = radius * 1.22
		draw_set_transform(Vector2.ZERO, spin, Vector2.ONE)
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color("#fbbf24", 0.92 * fade))
		draw_set_transform(Vector2.ZERO, -spin * 1.25, Vector2.ONE)
		draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr * 0.78, -sr * 0.78, sr * 1.56, sr * 1.56), false, Color("#e879f9", 0.85 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = radius * 0.82
		draw_set_transform(Vector2.ZERO, -spin * 0.8, Vector2.ONE)
		draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color("#fef08a", fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
