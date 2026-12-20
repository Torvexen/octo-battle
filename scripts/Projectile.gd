class_name Projectile
extends Node2D
## Multi-layered anime fighting-game projectiles powered by procedural GLSL 2D aura shaders,
## Bezier motion-history trails, shed micro-particles, and sculpted elemental art.

static var _aura_shader: Shader = null


## Releases cached shaders, fighter textures, and UV work buffers during shutdown.
static func clear_static_cache() -> void:
	_aura_shader = null
	ProjectileRenderer.clear_static_cache()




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
				var ba: float = GameState.vrandf_range(-PI * 0.92, -PI * 0.08)
				var bspd: float = GameState.vrandf_range(90.0, 240.0)
				micro_parts.append({
					"pos": Vector2(position.x + GameState.vrandf_range(-10.0, 10.0), Fighter.FLOOR_Y - 4.0),
					"vel": Vector2(cos(ba), sin(ba)) * bspd,
					"r": GameState.vrandf_range(3.5, 7.0),
					"age": 0.0,
					"life": GameState.vrandf_range(0.22, 0.42),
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
		var p_off := Vector2(GameState.vrandf_range(-radius * 0.65, radius * 0.65), GameState.vrandf_range(-radius * 0.55, radius * 0.55))
		var p_vel := -velocity * 0.16 + Vector2(GameState.vrandf_range(-45.0, 45.0), GameState.vrandf_range(-65.0, 25.0))
		var p_col: Color = color_main
		var p_r: float = GameState.vrandf_range(3.0, 6.2)
		if kind == "fireball":
			p_vel.y -= 75.0
			p_col = Color("#fde047") if GameState.vrandf() < 0.45 else Color("#fb923c")
		elif kind == "boulder":
			p_vel.y += 40.0
			p_col = color_main if GameState.vrandf() < 0.35 else Color(0.45, 0.36, 0.31)
		elif kind in ["tidal_wave", "geyser", "super_wave"]:
			p_off.y = GameState.vrandf_range(-radius * 0.9, 18.0)
			p_col = Color(0.92, 0.99, 1.0) if GameState.vrandf() < 0.5 else color_main
		elif kind == "tornado":
			var ta: float = age * 14.0 + GameState.vrandf() * TAU
			p_off = Vector2(cos(ta) * radius * 0.8, GameState.vrandf_range(-52.0, 32.0))
			p_vel = Vector2(-sin(ta) * 90.0, -55.0)
			p_col = Color(0.90, 0.99, 1.0)
		elif kind in ["ink_cloud", "ink_blade", "ink_clone"]:
			p_col = color_dark if GameState.vrandf() < 0.65 else color_main
		elif kind == "volt_mine":
			var va: float = GameState.vrandf() * TAU
			p_vel = Vector2(cos(va), sin(va)) * 120.0
			p_col = Color.WHITE if GameState.vrandf() < 0.5 else color_main
		micro_parts.append({
			"pos": position + p_off,
			"vel": p_vel,
			"r": p_r,
			"age": 0.0,
			"life": GameState.vrandf_range(0.18, 0.36),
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
	ProjectileRenderer.draw(self)

































