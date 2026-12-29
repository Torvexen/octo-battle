class_name ProjectileRenderer
extends RefCounted
## Procedural and painted elemental projectile renderer with reusable UV work buffers.

static var _mirage_mantle_tex: Texture2D = null
static var _mirage_tent_tex: Texture2D = null
static var _kraken_tent_tex: Texture2D = null
static var _sprite_cache_init: bool = false
static var _uv_verts := PackedVector2Array()
static var _uv_uvs := PackedVector2Array()
static var _uv_cols := PackedColorArray()
static var _uv_indices := PackedInt32Array()

## Releases cached fighter textures and UV work buffers during shutdown.
static func clear_static_cache() -> void:
	_mirage_mantle_tex = null
	_mirage_tent_tex = null
	_kraken_tent_tex = null
	_sprite_cache_init = false
	_uv_verts = PackedVector2Array()
	_uv_uvs = PackedVector2Array()
	_uv_cols = PackedColorArray()
	_uv_indices = PackedInt32Array()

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

## Dispatches rendering for a projectile instance to its species/element-specific draw helper.
static func draw(p: Projectile) -> void:
	if not p.alive:
		return
	var fade: float = clampf((p.lifetime - p.age) * 3.0, 0.0, 1.0)
	var pop_s: float = lerpf(0.58, 1.0, minf(p.age / 0.08, 1.0))

	# 1. Shed elemental flight micro-particles (world positions offset into local coords)
	var mp_tex: Texture2D = GameState.tex_mist_puff if p.kind in ["ink_cloud", "geyser", "tornado", "earth_spire", "shockwave", "ink_clone"] else GameState.tex_glow
	for mp in p.micro_parts:
		var t_mp: float = float(mp["age"]) / float(mp["life"])
		var a_mp: float = (1.0 - t_mp) * fade * 0.85
		var c_mp: Color = mp["col"]
		var p_loc: Vector2 = Vector2(mp["pos"]) - p.position
		var r_mp: float = float(mp["r"]) * (1.0 - t_mp * 0.45) * 1.9
		if mp_tex != null:
			p.draw_texture_rect(mp_tex, Rect2(p_loc.x - r_mp, p_loc.y - r_mp, r_mp * 2.0, r_mp * 2.0), false, Color(c_mp.r, c_mp.g, c_mp.b, a_mp))
		else:
			p.draw_circle(p_loc, r_mp * 0.52, Color(c_mp.r, c_mp.g, c_mp.b, a_mp))

	# 2. Painterly motion-history trail for high-speed projectiles
	if p.trail.size() >= 2 and p.kind in ["fireball", "ink_blade", "boulder", "bubble", "super_wave", "tidal_wave", "void_orb"]:
		var tr_tex: Texture2D = GameState.tex_slash_arc if GameState.tex_slash_arc != null else GameState.tex_glow
		for k in range(p.trail.size() - 1):
			var t_tr: float = 1.0 - float(k) / float(p.trail.size())
			var p_a: Vector2 = p.trail[k] - p.position
			var p_b: Vector2 = p.trail[k + 1] - p.position
			var seg_v: Vector2 = p_b - p_a
			var seg_len: float = seg_v.length()
			if seg_len < 1.0:
				continue
			var tr_w: float = p.radius * (0.95 if p.kind != "bubble" else 0.58) * t_tr
			var tr_col: Color = p.color_main
			if p.kind == "fireball":
				tr_col = Color(1.0, 0.42, 0.08)
			elif p.kind == "ink_blade":
				tr_col = p.color_dark.lerp(p.color_main, t_tr * 0.65)
			elif p.kind == "boulder":
				tr_col = Color(0.42, 0.34, 0.28).lerp(p.color_main, t_tr * 0.35)
			if tr_tex != null:
				p.draw_set_transform((p_a + p_b) * 0.5, seg_v.angle(), Vector2.ONE)
				p.draw_texture_rect(tr_tex, Rect2(-seg_len * 0.85, -tr_w * 0.85, seg_len * 1.7, tr_w * 1.7), false, Color(tr_col.r, tr_col.g, tr_col.b, 0.42 * t_tr * fade))
				p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				p.draw_line(p_a, p_b, Color(tr_col.r, tr_col.g, tr_col.b, 0.38 * t_tr * fade), tr_w, p._aa)

	if p._aura_rect == null and p.kind != "abyss_tentacle":
		var ar: float = p.radius * 1.9
		if GameState.tex_glow != null:
			p.draw_texture_rect(GameState.tex_glow, Rect2(-ar, -ar, ar * 2.0, ar * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.48 * fade))
		else:
			p.draw_circle(Vector2.ZERO, p.radius * 1.42, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.24 * fade))

	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2(pop_s, pop_s))
	match p.kind:
		"bubble": draw_bubble(p, fade)
		"ink_cloud": draw_ink_cloud(p, fade)
		"shockwave": draw_shockwave(p, fade)
		"ink_clone": draw_ink_clone(p, fade)
		"volt_mine": draw_volt_mine(p, fade)
		"ink_blade": draw_ink_blade(p, fade)
		"geyser": draw_geyser(p, fade)
		"tornado": draw_tornado(p, fade)
		"boulder": draw_boulder(p, fade)
		"earth_spire": draw_earth_spire(p, fade)
		"fireball": draw_fireball(p, fade)
		"tidal_wave": draw_tidal_wave(p, fade)
		"super_wave": draw_super_wave(p, fade)
		"abyss_tentacle": draw_abyss_tentacle(p, fade)
		"void_orb": draw_void_orb(p, fade)
	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders a translucent iridescent pressure bubble projectile.
static func draw_bubble(p: Projectile, fade: float) -> void:
	var dir_n: Vector2 = p.velocity.normalized() if p.velocity.length_squared() > 1.0 else Vector2.RIGHT
	var wob: float = 1.0 + sin(p.age * 20.0) * 0.08
	var stretch := Vector2(wob * 1.12, (2.0 - wob) * 0.92)
	p.draw_set_transform(Vector2.ZERO, dir_n.angle(), stretch)
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.75
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.34 * fade))
	if GameState.tex_bubble != null:
		var br: float = p.radius * 1.18
		p.draw_texture_rect(GameState.tex_bubble, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(0.86, 0.98, 1.0, 0.96 * fade))
		p.draw_texture_rect(GameState.tex_bubble, Rect2(-br * 0.9, -br * 0.9, br * 1.8, br * 1.8), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.45 * fade))
	else:
		p.draw_circle(Vector2.ZERO, p.radius, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.55 * fade))
	if GameState.tex_spark_star != null:
		var sr: float = p.radius * 0.48
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-p.radius * 0.36 - sr, -p.radius * 0.36 - sr, sr * 2.0, sr * 2.0), false, Color(1.0, 1.0, 1.0, 0.85 * fade))
	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders an expanding dark ink cloud projectile with swirling inner mist.
static func draw_ink_cloud(p: Projectile, fade: float) -> void:
	var blot_tex: Texture2D = GameState.tex_ink_blot
	var mist_tex: Texture2D = GameState.tex_mist_puff
	if blot_tex != null:
		for i in range(4):
			var a: float = p.age * (1.2 if i % 2 == 0 else -0.95) + float(i) * (TAU / 4.0)
			var dist: float = p.radius * 0.28 * (0.78 + 0.22 * sin(p.age * 3.8 + float(i)))
			var puff_p := Vector2(cos(a) * dist, sin(a) * dist * 0.72)
			var sz: float = p.radius * (1.42 + 0.16 * cos(p.age * 4.2 + float(i)))
			p.draw_set_transform(puff_p, a * 0.45, Vector2.ONE)
			p.draw_texture_rect(blot_tex, Rect2(-sz, -sz, sz * 2.0, sz * 2.0), false, Color(p.color_dark.r * 0.65, p.color_dark.g * 0.55, p.color_dark.b * 0.85, 0.78 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mist_tex != null:
		for i in range(4):
			var sa: float = float(i) * (TAU / 4.0) + p.age * 2.0
			var sp := Vector2(cos(sa) * p.radius * 0.38, sin(sa) * p.radius * 0.26)
			var ms: float = p.radius * (0.98 + 0.14 * sin(p.age * 4.8 + float(i)))
			p.draw_texture_rect(mist_tex, Rect2(sp.x - ms, sp.y - ms, ms * 2.0, ms * 2.0), false, Color(p.color_main.r * 0.72, p.color_main.g * 0.72, p.color_main.b, 0.52 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = p.radius * 1.45
		var vh: float = p.radius * 0.82
		p.draw_set_transform(Vector2.ZERO, sin(p.age * 2.4) * 0.25, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vh, vw * 2.0, vh * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.62 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders a seismic shockwave crest traveling along the arena floor.
static func draw_shockwave(p: Projectile, fade: float) -> void:
	var dir_x: float = signf(p.velocity.x) if absf(p.velocity.x) > 1.0 else 1.0
	var pulse: float = 0.90 + 0.10 * sin(p.age * 26.0)
	if GameState.tex_floor_crack != null:
		var cw: float = p.radius * 1.85
		p.draw_texture_rect(GameState.tex_floor_crack, Rect2(-cw, 4.0, cw * 2.0, p.radius * 0.62), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.86 * fade))
	if GameState.tex_mist_puff != null:
		var mw: float = p.radius * 1.45 * pulse
		var mh: float = p.radius * 1.05
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-mw, -mh * 0.95, mw * 2.0, mh * 1.5), false, Color(p.color_main.r, p.color_main.g * 0.82, p.color_main.b * 0.55, 0.58 * fade))
	if GameState.tex_water_plume != null:
		var pw: float = p.radius * 0.98
		var ph: float = p.radius * 1.85 * pulse
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.1, 22.0), dir_x * 0.14, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-pw, -ph, pw * 2.0, ph), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.90 * fade))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-pw * 0.65, -ph * 0.84, pw * 1.3, ph * 0.84), false, Color(1.0, 0.95, 0.70, 0.86 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		var sw: float = p.radius * 1.55
		var sh: float = p.radius * 1.15
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.25, -p.radius * 0.35), -dir_x * 0.28, Vector2(dir_x, 1.0))
		p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-sw, -sh, sw * 2.0, sh * 2.0), false, Color(1.0, 0.92, 0.58, 0.85 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws a hand-painted tentacle sprite bent smoothly along a polyline spine using ArmSystem's UV layout:
## u = 0.0 (base) -> 1.0 (tip), v = 0.0 (dorsal) -> 1.0 (suckers, inverted when flip_v is true).
static func draw_uv_tentacle(p: Projectile, pts: PackedVector2Array, 	tex: Texture2D, 	base_half_w: float, 	tip_half_w: float, 	tint_col: Color, 	flip_v: bool = false) -> void:
	var n: int = pts.size()
	if n < 2 or tex == null:
		return
	var v_cnt: int = n * 2
	if _uv_verts.size() != v_cnt:
		_uv_verts.resize(v_cnt)
		_uv_uvs.resize(v_cnt)
		_uv_cols.resize(v_cnt)
	_uv_cols.fill(tint_col)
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
		_uv_verts[j * 2] = pts[j] - nm * hw
		_uv_verts[j * 2 + 1] = pts[j] + nm * hw
		_uv_uvs[j * 2] = Vector2(u, v_neg)
		_uv_uvs[j * 2 + 1] = Vector2(u, v_pos)
	var idx_cnt: int = (n - 1) * 6
	if _uv_indices.size() != idx_cnt:
		_uv_indices.resize(idx_cnt)
		var k: int = 0
		for j in range(n - 1):
			var i0: int = j * 2
			_uv_indices[k] = i0
			_uv_indices[k + 1] = i0 + 1
			_uv_indices[k + 2] = i0 + 2
			_uv_indices[k + 3] = i0 + 1
			_uv_indices[k + 4] = i0 + 3
			_uv_indices[k + 5] = i0 + 2
			k += 6
	RenderingServer.canvas_item_add_triangle_array(p.get_canvas_item(), _uv_indices, _uv_verts, _uv_cols, _uv_uvs, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


## Renders Mirage's translucent ink decoy clone silhouette.
static func draw_ink_clone(p: Projectile, fade: float) -> void:
	_ensure_fighter_sprites()
	var armed: bool = (p.age >= 0.28)
	var pulse: float = 0.72 + 0.28 * sin(p.age * 11.0)
	var ring_col: Color = p.color_main if armed else Color(0.55, 0.62, 0.92)
	var bob: float = sin(p.age * 5.8) * 3.5

	# Ink puddle base + swirling vortex anchor ring + soft phantom aura
	if GameState.tex_ink_puddle != null:
		var pw: float = p.radius * 1.68
		var ph: float = p.radius * 0.72
		p.draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw, 18.0, pw * 2.0, ph), false, Color(0.06, 0.14, 0.24, 0.86 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = p.radius * (1.28 + 0.08 * sin(p.age * 9.0))
		var vh: float = p.radius * 0.54
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, 14.0, vw * 2.0, vh), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.84 * pulse * fade))
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.65
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -24.0 + bob - gr, gr * 2.0, gr * 2.0), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.34 * pulse * fade))
	if GameState.tex_mist_puff != null:
		var ms: float = p.radius * 1.38
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-ms, -26.0 - ms * 0.58 + bob, ms * 2.0, ms * 1.55), false, Color(p.color_dark.r * 0.85, p.color_main.g * 0.75, p.color_main.b, 0.42 * fade))

	# 5 curved swaying UV-skinned phantom Mirage tentacles flowing beneath the mantle
	var phantom_tint := Color(p.color_dark.lerp(ring_col, 0.58).r, p.color_dark.lerp(ring_col, 0.58).g, p.color_dark.lerp(ring_col, 0.58).b, 0.86 * fade)
	var tent_tint := phantom_tint.darkened(0.08)
	tent_tint.a = 0.84 * fade
	if _mirage_tent_tex != null:
		var base_y: float = -2.0 + bob * 0.6
		var spread_x: Array[float] = [-26.0, -13.0, 0.0, 13.0, 26.0]
		for ti in range(5):
			var sx: float = spread_x[ti]
			var sway: float = sin(p.age * 6.2 + float(ti) * 1.35) * 9.0
			var root_p := Vector2(sx * 0.42, base_y)
			var c1 := Vector2(sx * 0.78 + sway * 0.35, base_y + 15.0)
			var c2 := Vector2(sx * 1.08 - sway * 0.45, base_y + 30.0)
			var tip_p := Vector2(sx * 1.18 + sway, base_y + 42.0 + float(ti % 2) * 3.0)
			var spine: PackedVector2Array = GameState.sample_cubic_bezier(root_p, c1, c2, tip_p, 8)
			draw_uv_tentacle(p, spine, _mirage_tent_tex, 10.5, 4.2, tent_tint, ti < 2)

	# Painted phantom Mirage mantle cleanly above the tentacles (real painted eye visible, no forehead stars)
	if _mirage_mantle_tex != null:
		var m_rect := Rect2(-40.0, -56.0 + bob, 80.0, 72.0)
		p.draw_texture_rect(_mirage_mantle_tex, m_rect.grow(3.5), false, Color(ring_col.r, ring_col.g, ring_col.b, 0.24 * pulse * fade))
		p.draw_texture_rect(_mirage_mantle_tex, m_rect, false, phantom_tint)
	elif GameState.tex_ink_blot != null:
		p.draw_texture_rect(GameState.tex_ink_blot, Rect2(-36.0, -48.0 + bob, 72.0, 72.0), false, phantom_tint)

	if armed and GameState.tex_shock_ring != null:
		var sr: float = p.radius * (0.95 + 0.24 * fmod(p.age * 1.85, 1.0))
		var sa: float = (1.0 - fmod(p.age * 1.85, 1.0)) * 0.56 * fade
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -10.0 - sr, sr * 2.0, sr * 2.0), false, Color(ring_col.r, ring_col.g, ring_col.b, sa))


## Renders Spark's pulsing electric proximity mine trap.
static func draw_volt_mine(p: Projectile, fade: float) -> void:
	var pulse: float = 0.72 + 0.28 * sin(p.age * 18.0)
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.95
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.68 * pulse * fade))
	if GameState.tex_vortex_ring != null:
		for ring_i in range(2):
			var tilt_a: float = (0.55 if ring_i == 0 else -0.55) + p.age * (3.2 if ring_i == 0 else -3.8)
			p.draw_set_transform(Vector2.ZERO, tilt_a, Vector2.ONE)
			var rw: float = p.radius * 1.42
			var rh: float = p.radius * 0.72
			p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-rw, -rh, rw * 2.0, rh * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.85 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var sr: float = p.radius * (1.05 + 0.14 * pulse)
		p.draw_set_transform(Vector2.ZERO, -p.age * 4.5, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(0.95, 0.98, 1.0, 0.72 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_lightning_bolt != null:
		for b_i in range(3):
			var ang: float = p.age * 7.2 + float(b_i) * (TAU / 3.0)
			p.draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
			var bw: float = p.radius * 1.55
			var bh: float = p.radius * 0.65
			p.draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-bw * 0.1, -bh * 0.5, bw, bh), false, Color(p.color_main.lerp(Color.WHITE, 0.45).r, p.color_main.lerp(Color.WHITE, 0.45).g, 1.0, 0.95 * pulse * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = p.radius * (0.98 + 0.18 * pulse)
		p.draw_set_transform(Vector2.ZERO, p.age * 5.2, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders a fast crescent ink-blade slash projectile.
static func draw_ink_blade(p: Projectile, fade: float) -> void:
	var spin: float = p.age * 19.0
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.85
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.44 * fade))
	if GameState.tex_ink_blot != null:
		var br: float = p.radius * 1.32
		p.draw_set_transform(Vector2.ZERO, -spin * 0.72, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(p.color_dark.r, p.color_dark.g, p.color_dark.b, 0.92 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		var sr: float = p.radius * 1.56
		for bi in range(2):
			var ba: float = spin + float(bi) * PI
			p.draw_set_transform(Vector2.ZERO, ba, Vector2(1.12, 0.72))
			var col_b: Color = Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.94 * fade) if bi == 0 else Color(p.color_dark.lerp(p.color_main, 0.55).r, p.color_dark.lerp(p.color_main, 0.55).g, p.color_dark.lerp(p.color_main, 0.55).b, 0.90 * fade)
			p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, col_b)
		p.draw_set_transform(Vector2.ZERO, -spin * 1.15, Vector2(0.95, 0.62))
		p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr * 0.82, -sr * 0.82, sr * 1.64, sr * 1.64), false, Color(1.0, 1.0, 1.0, 0.70 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var gs: float = p.radius * 0.72
		p.draw_set_transform(Vector2.ZERO, spin * 0.5, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-gs, -gs, gs * 2.0, gs * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders an erupting vertical hydro geyser column.
static func draw_geyser(p: Projectile, fade: float) -> void:
	if p.age < 0.18:
		var pulse_w: float = 0.65 + 0.35 * sin(p.age * 45.0)
		var warn_r: float = p.radius * (0.65 + p.age * 4.2)
		if GameState.tex_vortex_ring != null:
			p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-warn_r * 1.25, 22.0, warn_r * 2.5, warn_r * 0.95), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.85 * pulse_w))
		if GameState.tex_shock_ring != null:
			p.draw_set_transform(Vector2(0.0, 42.0), 0.0, Vector2(1.0, 0.36))
			p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-warn_r, -warn_r, warn_r * 2.0, warn_r * 2.0), false, Color(0.88, 0.99, 1.0, 0.90))
			p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_bubble != null:
			for b_i in range(4):
				var bx: float = sin(float(b_i) * 2.1 + p.age * 18.0) * p.radius * 0.6
				var by: float = 42.0 - fmod(p.age * 9.0 + float(b_i) * 0.25, 1.0) * 38.0
				p.draw_texture_rect(GameState.tex_bubble, Rect2(bx - 7.0, by - 7.0, 14.0, 14.0), false, Color(0.92, 0.99, 1.0, 0.90))
		return

	var er_t: float = clampf((p.age - 0.18) / 0.12, 0.0, 1.0)
	var h: float = 220.0 * er_t
	var sway: float = sin(p.age * 16.0) * 6.0
	if GameState.tex_water_plume != null:
		var pw: float = p.radius * 1.48
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-pw + sway * 0.3, 52.0 - h, pw * 2.0, h), false, Color(0.18, 0.62, 0.96, 0.78 * fade))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-pw * 0.78 - sway * 0.25, 52.0 - h * 1.04, pw * 1.56, h * 1.04), false, Color(0.82, 0.98, 1.0, 0.92 * fade))
	if GameState.tex_vortex_ring != null:
		var vw: float = p.radius * 1.42
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, 24.0, vw * 2.0, p.radius * 0.85), false, Color(0.82, 0.99, 1.0, 0.88 * fade))
	if GameState.tex_mist_puff != null:
		var top_p := Vector2(sway, 48.0 - h)
		var ms: float = p.radius * 1.25
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(top_p.x - ms, top_p.y - ms * 0.65, ms * 2.0, ms * 1.4), false, Color(0.92, 0.99, 1.0, 0.82 * fade))
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-p.radius * 1.25, 18.0, p.radius * 2.5, p.radius * 0.95), false, Color(0.90, 0.98, 1.0, 0.76 * fade))
	if GameState.tex_bubble != null:
		for b_i in range(6):
			var bp: float = fmod(p.age * 3.8 + float(b_i) * 0.17, 1.0)
			var bx: float = sin(p.age * 11.0 + float(b_i) * 1.8) * p.radius * 0.72
			var by: float = 44.0 - bp * h
			var bs: float = 6.0 + (1.0 - bp) * 6.0
			p.draw_texture_rect(GameState.tex_bubble, Rect2(bx - bs, by - bs, bs * 2.0, bs * 2.0), false, Color(0.95, 1.0, 1.0, 0.88 * (1.0 - bp * 0.4) * fade))


## Renders Zephyr's spinning gale tornado funnel projectile.
static func draw_tornado(p: Projectile, fade: float) -> void:
	if GameState.tex_mist_puff != null:
		for m_i in range(4):
			var mf: float = float(m_i) / 3.0
			var my: float = lerpf(32.0, -52.0, mf)
			var mw: float = p.radius * lerpf(0.65, 1.55, mf)
			var ox: float = sin(p.age * 18.0 + float(m_i) * 1.4) * 9.0
			p.draw_texture_rect(GameState.tex_mist_puff, Rect2(ox - mw, my - mw * 0.55, mw * 2.0, mw * 1.1), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, (0.36 + mf * 0.12) * fade))
	if GameState.tex_vortex_ring != null:
		for k in range(5):
			var frac: float = float(k) / 4.0
			var ky: float = lerpf(36.0, -56.0, frac)
			var kw: float = p.radius * lerpf(0.62, 1.52, frac)
			var kh: float = kw * 0.48
			var ox: float = sin(p.age * 22.0 + float(k) * 1.3) * 10.0
			var flip_x: float = 1.0 if (int(p.age * 10.0) + k) % 2 == 0 else -1.0
			p.draw_set_transform(Vector2(ox, ky), sin(p.age * 12.0 + float(k)) * 0.14, Vector2(flip_x, 1.0))
			p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-kw, -kh, kw * 2.0, kh * 2.0), false, Color(p.color_main.lerp(Color.WHITE, frac * 0.45).r, p.color_main.lerp(Color.WHITE, frac * 0.45).g, p.color_main.lerp(Color.WHITE, frac * 0.45).b, 0.88 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_slash_arc != null:
		for w_i in range(2):
			var wy: float = lerpf(16.0, -34.0, float(w_i))
			var wr: float = p.radius * (1.05 + float(w_i) * 0.35)
			p.draw_set_transform(Vector2(0.0, wy), p.age * (11.0 if w_i == 0 else -13.0), Vector2(1.0, 0.55))
			p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-wr, -wr, wr * 2.0, wr * 2.0), false, Color(0.95, 1.0, 0.98, 0.65 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders Terra's rotating hand-painted granite boulder projectile.
static func draw_boulder(p: Projectile, fade: float) -> void:
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.75
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.36 * fade))
	if GameState.tex_mist_puff != null:
		var ms: float = p.radius * 1.48
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-ms, -ms * 0.92, ms * 2.0, ms * 1.84), false, Color(0.56, 0.46, 0.38, 0.44 * fade))

	var rot: float = p.age * 9.5 * signf(p.velocity.x if absf(p.velocity.x) > 1.0 else 1.0)
	p.draw_set_transform(Vector2.ZERO, rot, Vector2.ONE)
	if GameState.tex_boulder != null:
		var br: float = p.radius * 1.28
		p.draw_texture_rect(GameState.tex_boulder, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(1.0, 1.0, 1.0, fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_spark_star != null:
			var sp_s: float = p.radius * 0.44
			p.draw_set_transform(Vector2(cos(rot) * p.radius * 0.72, sin(rot) * p.radius * 0.72), p.age * 7.0, Vector2.ONE)
			p.draw_texture_rect(GameState.tex_spark_star, Rect2(-sp_s, -sp_s, sp_s * 2.0, sp_s * 2.0), false, Color(0.75, 1.0, 0.80, 0.80 * fade))
			p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Vector fallback if texture unavailable
	var c_dark: Color = p.color_main.darkened(0.28)
	c_dark.a = fade
	var c_lit: Color = p.color_main.lightened(0.30)
	c_lit.a = fade
	var out_c := Color(0.14, 0.10, 0.09, fade)
	for ci in range(3):
		var ca: float = float(ci) * (TAU / 3.0) + 0.4
		var c_base := Vector2(cos(ca), sin(ca)) * (p.radius * 0.72)
		var c_tip := Vector2(cos(ca), sin(ca)) * (p.radius * 1.28)
		GameState.draw_beveled_crystal(p, c_base, c_tip, p.radius * 0.22, c_lit, c_dark, out_c, 2.2, p._aa)
		if GameState.tex_spark_star != null:
			p.draw_texture_rect(GameState.tex_spark_star, Rect2(c_tip.x - 10.0, c_tip.y - 10.0, 20.0, 20.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.75 * fade))

	# Multi-faceted sculpted granite rock body
	var rock_pts := PackedVector2Array()
	rock_pts.resize(8)
	for i in range(8):
		var a: float = float(i) * (TAU / 8.0)
		var rr: float = p.radius * (1.06 if i % 2 == 0 else 0.86)
		rock_pts[i] = Vector2(cos(a) * rr, sin(a) * rr)
	p.draw_colored_polygon(rock_pts, Color(0.32, 0.25, 0.22, fade))

	# Lit top-left & dark bottom-right rock facets for solid 3D mass
	var lit_facet := PackedVector2Array([rock_pts[4], rock_pts[5], rock_pts[6], rock_pts[7], Vector2.ZERO])
	var dark_facet := PackedVector2Array([rock_pts[0], rock_pts[1], rock_pts[2], rock_pts[3], Vector2.ZERO])
	p.draw_colored_polygon(lit_facet, Color(0.48, 0.39, 0.34, fade))
	p.draw_colored_polygon(dark_facet, Color(0.22, 0.17, 0.15, fade))
	p.draw_polyline(rock_pts, out_c, 3.6, p._aa)
	p.draw_line(rock_pts[5], Vector2.ZERO, out_c, 2.2, p._aa)

	# Glowing emerald fissure crack across boulder face
	p.draw_polyline(PackedVector2Array([
		Vector2(-p.radius * 0.52, -p.radius * 0.18),
		Vector2(-p.radius * 0.10, p.radius * 0.06),
		Vector2(p.radius * 0.14, -p.radius * 0.24),
		Vector2(p.radius * 0.50, p.radius * 0.16),
	]), Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.94 * fade), 3.0, p._aa)
	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders Terra's rising jagged stone spire hazard.
static func draw_earth_spire(p: Projectile, fade: float) -> void:
	if p.age < 0.08:
		var pulse_e: float = 0.7 + 0.3 * sin(p.age * 60.0)
		if GameState.tex_floor_crack != null:
			p.draw_texture_rect(GameState.tex_floor_crack, Rect2(-p.radius * 1.4, 24.0, p.radius * 2.8, 36.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, pulse_e))
		if GameState.tex_shock_ring != null:
			p.draw_set_transform(Vector2(0.0, 44.0), 0.0, Vector2(1.0, 0.36))
			p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-p.radius * 1.25, -p.radius * 1.25, p.radius * 2.5, p.radius * 2.5), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, pulse_e))
			p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var er_s: float = clampf((p.age - 0.08) / 0.10, 0.25, 1.0)
	var sh: float = 148.0 * er_s
	var out_c := Color(0.12, 0.09, 0.08, fade)
	var c_lit: Color = p.color_main.lightened(0.32)
	c_lit.a = fade
	var c_dark: Color = p.color_main.darkened(0.24)
	c_dark.a = fade

	if GameState.tex_glow != null:
		p.draw_texture_rect(GameState.tex_glow, Rect2(-p.radius * 1.6, 20.0 - sh * 0.9, p.radius * 3.2, sh * 1.1), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.30 * fade))
	if GameState.tex_floor_crack != null:
		p.draw_texture_rect(GameState.tex_floor_crack, Rect2(-p.radius * 1.5, 32.0, p.radius * 3.0, 38.0), false, Color(1.0, 0.85, 0.55, 0.85 * fade))
	if GameState.tex_vortex_ring != null:
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-p.radius * 1.4, 24.0, p.radius * 2.8, 42.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.55 * fade))
	if GameState.tex_mist_puff != null:
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-p.radius * 1.35, 12.0, p.radius * 2.7, 52.0), false, Color(0.58, 0.48, 0.38, 0.56 * fade))

	if GameState.tex_earth_spire != null:
		var sp_w: float = p.radius * 2.45
		var sp_h: float = 166.0 * er_s
		p.draw_texture_rect(GameState.tex_earth_spire, Rect2(-sp_w * 0.5, 52.0 - sp_h, sp_w, sp_h), false, Color(1.0, 1.0, 1.0, fade))
		if GameState.tex_spark_star != null:
			p.draw_texture_rect(GameState.tex_spark_star, Rect2(-22.0, 52.0 - sp_h - 18.0, 44.0, 44.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.88 * fade))
		return

	# Vector fallback if texture unavailable
	GameState.draw_beveled_crystal(p, Vector2(-p.radius * 0.42, 48.0), Vector2(-p.radius * 0.92, 48.0 - sh * 0.56), p.radius * 0.24, c_lit, c_dark, out_c, 2.2, p._aa)
	GameState.draw_beveled_crystal(p, Vector2(p.radius * 0.42, 48.0), Vector2(p.radius * 0.92, 48.0 - sh * 0.52), p.radius * 0.24, c_lit, c_dark, out_c, 2.2, p._aa)

	# Central jagged granite spire
	var s_left := PackedVector2Array([
		Vector2(-p.radius * 0.68, 48.0),
		Vector2(-p.radius * 0.36, 48.0 - sh * 0.55),
		Vector2(-p.radius * 0.12, 48.0 - sh * 0.78),
		Vector2(0.0, 48.0 - sh),
		Vector2(0.0, 48.0),
	])
	var s_right := PackedVector2Array([
		Vector2(0.0, 48.0),
		Vector2(0.0, 48.0 - sh),
		Vector2(p.radius * 0.18, 48.0 - sh * 0.72),
		Vector2(p.radius * 0.38, 48.0 - sh * 0.48),
		Vector2(p.radius * 0.68, 48.0),
	])
	p.draw_colored_polygon(s_left, Color(0.46, 0.37, 0.33, fade))
	p.draw_colored_polygon(s_right, Color(0.24, 0.19, 0.18, fade))
	var full_out := PackedVector2Array()
	full_out.append_array(s_left.slice(0, 4))
	full_out.append_array(s_right.slice(2, 5))
	p.draw_polyline(full_out, out_c, 3.6, p._aa)
	p.draw_line(Vector2(0.0, 48.0 - sh), Vector2(0.0, 48.0), Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.95 * fade), 3.8, p._aa)
	if GameState.tex_spark_star != null:
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-22.0, 48.0 - sh - 22.0, 44.0, 44.0), false, Color(c_lit.r, c_lit.g, c_lit.b, 0.92 * fade))


## Renders Blaze's molten fireball projectile with trailing embers.
static func draw_fireball(p: Projectile, fade: float) -> void:
	var dir_x: float = signf(p.velocity.x) if absf(p.velocity.x) > 1.0 else 1.0
	var pulse: float = 0.90 + 0.10 * sin(p.age * 28.0)
	if GameState.tex_glow != null:
		var gr: float = p.radius * 2.15 * pulse
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(1.0, 0.42, 0.08, 0.68 * fade))
	# Layered horizontal painterly flame tongues trailing opposite to travel direction
	if GameState.tex_water_plume != null:
		var rot_tail: float = -PI * 0.5 if dir_x > 0.0 else PI * 0.5
		var sw1: float = sin(p.age * 24.0) * 0.09
		var sw2: float = cos(p.age * 29.0) * 0.08
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.25, 0.0), rot_tail + sw1, Vector2(1.0, 1.05 * pulse))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 1.15, -p.radius * 3.1, p.radius * 2.3, p.radius * 3.1), false, Color(0.92, 0.18, 0.04, 0.88 * fade))
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.30, -p.radius * 0.12), rot_tail - sw2, Vector2(0.82, 0.95 * pulse))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 0.95, -p.radius * 2.65, p.radius * 1.9, p.radius * 2.65), false, Color(1.0, 0.56, 0.10, 0.94 * fade))
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.32, 0.0), rot_tail + sw2 * 0.5, Vector2(0.58, 0.85))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 0.78, -p.radius * 2.1, p.radius * 1.56, p.radius * 2.1), false, Color(1.0, 0.94, 0.52, 0.92 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_mist_puff != null:
		for m_i in range(2):
			var ox: float = -dir_x * p.radius * (1.05 + float(m_i) * 0.85)
			var oy: float = sin(p.age * 18.0 + float(m_i) * 2.1) * p.radius * 0.22
			var ms: float = p.radius * (1.05 + float(m_i) * 0.18)
			p.draw_texture_rect(GameState.tex_mist_puff, Rect2(ox - ms, oy - ms, ms * 2.0, ms * 2.0), false, Color(1.0, 0.38, 0.08, (0.48 - float(m_i) * 0.12) * fade))
	if GameState.tex_shock_ring != null:
		var sr: float = p.radius * 1.18 * pulse
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.08, 0.0), p.age * 9.0 * dir_x, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(1.0, 0.68, 0.16, 0.82 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = p.radius * 1.12 * pulse
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.16, 0.0), p.age * 12.0, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 0.96, 0.72, fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders Aqua's cresting tidal wave wall projectile.
static func draw_tidal_wave(p: Projectile, fade: float) -> void:
	var dir_x: float = signf(p.velocity.x) if absf(p.velocity.x) > 1.0 else 1.0
	var bob: float = sin(p.age * 14.0) * 4.0
	var deep_c := p.color_main.lerp(Color("#0369a1"), 0.55)
	if GameState.tex_glow != null:
		var gr: float = p.radius * 1.95
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr * 1.15, -gr * 0.85, gr * 2.3, gr * 1.7), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.42 * fade))
	# Multi-layered painterly surging ocean plumes curving forward in dir_x
	if GameState.tex_water_plume != null:
		p.draw_set_transform(Vector2(-dir_x * p.radius * 0.28, 44.0 + bob * 0.35), dir_x * 0.42, Vector2(dir_x, 1.0))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 1.25, -p.radius * 2.25, p.radius * 2.5, p.radius * 2.25), false, Color(deep_c.r, deep_c.g, deep_c.b, 0.90 * fade))
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.08, 44.0 + bob * 0.5), dir_x * 0.54, Vector2(dir_x, 1.0))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 1.05, -p.radius * 2.05, p.radius * 2.1, p.radius * 2.05), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.92 * fade))
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.28, 44.0 + bob * 0.65), dir_x * 0.66, Vector2(dir_x, 1.0))
		p.draw_texture_rect(GameState.tex_water_plume, Rect2(-p.radius * 0.78, -p.radius * 1.75, p.radius * 1.56, p.radius * 1.75), false, Color(0.84, 0.98, 1.0, 0.84 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Dual curling Hokusai foam crest ribbons along the leading lip
	if GameState.tex_slash_arc != null:
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.18, -p.radius * 0.42 + bob), dir_x * 0.48, Vector2(dir_x * 1.15, 0.88))
		p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-p.radius * 1.22, -p.radius * 1.12, p.radius * 2.44, p.radius * 2.24), false, Color(0.88, 0.99, 1.0, 0.92 * fade))
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.36, -p.radius * 0.52 + bob), dir_x * 0.72, Vector2(dir_x * 0.95, 0.76))
		p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-p.radius * 1.0, -p.radius * 0.95, p.radius * 2.0, p.radius * 1.9), false, Color(1.0, 1.0, 1.0, 0.90 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Billowing sea spray mist at crest lip & churned base foam
	if GameState.tex_mist_puff != null:
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(dir_x * p.radius * 0.42 - p.radius * 0.95, -p.radius * 1.15 + bob, p.radius * 1.9, p.radius * 1.25), false, Color(0.92, 0.99, 1.0, 0.82 * fade))
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-p.radius * 1.35, 14.0, p.radius * 2.7, p.radius * 0.95), false, Color(0.88, 0.98, 1.0, 0.78 * fade))
	# Rising crisp sea-foam bubbles
	if GameState.tex_bubble != null:
		for bi in range(4):
			var bp: float = fmod(p.age * 2.6 + float(bi) * 0.25, 1.0)
			var bx: float = dir_x * p.radius * (0.65 - bp * 1.25)
			var by: float = -p.radius * (0.75 - bp * 0.55) + sin(p.age * 12.0 + float(bi)) * 8.0 + bp * 32.0
			var bs: float = (9.5 - bp * 3.5)
			p.draw_texture_rect(GameState.tex_bubble, Rect2(bx - bs, by - bs, bs * 2.0, bs * 2.0), false, Color(0.95, 1.0, 1.0, 0.90 * (1.0 - bp * 0.45) * fade))


## Renders an oversized energized wave surge used during Super attacks.
static func draw_super_wave(p: Projectile, fade: float) -> void:
	var dir_x: float = signf(p.velocity.x) if absf(p.velocity.x) > 1.0 else 1.0
	if GameState.tex_glow != null:
		var gr: float = p.radius * 2.1
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.52 * fade))
	if GameState.tex_slash_arc != null:
		for i in range(3):
			var oy: float = (float(i) - 1.0) * p.radius * 0.42
			var sr: float = p.radius * (1.65 - absf(float(i) - 1.0) * 0.25)
			p.draw_set_transform(Vector2(-dir_x * p.radius * (0.45 + float(i) * 0.18), oy), sin(p.age * 16.0 + float(i)) * 0.22, Vector2(dir_x * 1.45, 0.72))
			p.draw_texture_rect(GameState.tex_slash_arc, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(p.color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).r, p.color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).g, p.color_main.lerp(Color.WHITE, 0.35 if i == 1 else 0.0).b, 0.85 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var ring_r: float = p.radius * 1.45
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.18, 0.0), p.age * 6.0 * dir_x, Vector2(0.55, 1.15))
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-ring_r, -ring_r, ring_r * 2.0, ring_r * 2.0), false, Color(1.0, 1.0, 1.0, 0.88 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_vortex_ring != null:
		var vw: float = p.radius * 1.65
		p.draw_set_transform(Vector2(-dir_x * p.radius * 0.6, 0.0), PI * 0.5, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vw * 0.45, vw * 2.0, vw * 0.9), false, Color(p.color_main.r, p.color_main.g, p.color_main.b, 0.78 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = p.radius * 1.25
		p.draw_set_transform(Vector2(dir_x * p.radius * 0.16, 0.0), p.age * 9.0, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color(1.0, 1.0, 1.0, 0.95 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders Abyssos's rising abyssal floor tentacle strike.
static func draw_abyss_tentacle(p: Projectile, _fade: float) -> void:
	_ensure_fighter_sprites()
	# Position anchor sits at (target_x, FLOOR_Y - 48.0), so floor level is local y = 48.0
	var floor_y_loc: float = 48.0
	var tele_dur: float = maxf(p.telegraph_duration, 0.25)
	if p.age < tele_dur:
		var prog: float = clampf(p.age / tele_dur, 0.0, 1.0)
		var pulse_w: float = 0.68 + 0.32 * sin(p.age * 28.0)
		if GameState.tex_ink_puddle != null:
			var pw: float = p.radius * 1.48
			p.draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw, floor_y_loc - pw * 0.26, pw * 2.0, pw * 0.52), false, Color(0.28, 0.04, 0.28, (0.55 + 0.30 * prog) * pulse_w))
		if GameState.tex_shock_ring != null:
			p.draw_set_transform(Vector2(0.0, floor_y_loc), 0.0, Vector2(1.0, 0.34))
			var sr_out: float = p.radius * 1.32
			p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr_out, -sr_out, sr_out * 2.0, sr_out * 2.0), false, Color(1.0, 0.30, 0.44, 0.92 * pulse_w))
			var shrink_r: float = maxf(10.0, p.radius * 1.25 * (1.0 - prog))
			p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-shrink_r, -shrink_r, shrink_r * 2.0, shrink_r * 2.0), false, Color("#fde047"))
			p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if GameState.tex_spark_star != null:
			for bi in range(3):
				var bp: float = fmod(p.age * 4.0 + float(bi) * 0.33, 1.0)
				var bx: float = sin(float(bi) * 2.4 + p.age * 14.0) * p.radius * 0.62
				var bs: float = (1.0 - bp * 0.45) * 10.0
				p.draw_texture_rect(GameState.tex_spark_star, Rect2(bx - bs, floor_y_loc - bp * 46.0 - bs, bs * 2.0, bs * 2.0), false, Color(1.0, 0.80, 0.22, 0.90 * (1.0 - bp)))
		return

	var after_t: float = p.age - tele_dur
	var retract_t: float = clampf((p.lifetime - p.age) / 0.14, 0.0, 1.0)
	var rise: float = minf(clampf(after_t / 0.10, 0.0, 1.0), retract_t)
	var h: float = 200.0 * rise
	if h < 12.0:
		return
	var base_p := Vector2(0.0, floor_y_loc + 6.0)
	var tip_p := Vector2(sin(p.age * 16.0) * 16.0, floor_y_loc - h)
	if GameState.tex_ink_puddle != null:
		var pw2: float = p.radius * 1.55
		p.draw_texture_rect(GameState.tex_ink_puddle, Rect2(-pw2, floor_y_loc - pw2 * 0.24, pw2 * 2.0, pw2 * 0.48), false, Color(0.14, 0.03, 0.22, 0.92 * rise))
	var ctrl_a := base_p + Vector2(-24.0, -h * 0.36)
	var ctrl_b := base_p + Vector2(20.0, -h * 0.72)
	var spine: PackedVector2Array = GameState.sample_cubic_bezier(base_p, ctrl_a, ctrl_b, tip_p, 12)
	if _kraken_tent_tex != null:
		draw_uv_tentacle(p, spine, _kraken_tent_tex, p.radius * 0.86, 12.0, Color(1.0, 0.95, 1.0, rise), false)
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
			var r_w: float = lerpf(p.radius * 0.76, 5.5, pow(frac, 0.85))
			pts[j] = spine[j] + nm * r_w
			pts[n * 2 - 1 - j] = spine[j] - nm * r_w
			rim_pts[j] = spine[j] + nm * (r_w + 3.2)
			rim_pts[n * 2 - 1 - j] = spine[j] - nm * (r_w + 3.2)
		p.draw_colored_polygon(rim_pts, Color(0.08, 0.01, 0.16, 0.92 * rise))
		p.draw_colored_polygon(pts, Color(0.32, 0.09, 0.56, 0.98 * rise))
	if GameState.tex_spark_star != null:
		var ts: float = 18.0 * rise
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(tip_p.x - ts, tip_p.y - ts, ts * 2.0, ts * 2.0), false, Color(1.0, 0.84, 0.36, 0.92 * rise))
	if GameState.tex_vortex_ring != null:
		var vw: float = p.radius * 1.38
		p.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, floor_y_loc - vw * 0.34, vw * 2.0, vw * 0.68), false, Color(0.98, 0.78, 0.22, 0.90 * rise))
	if GameState.tex_mist_puff != null:
		p.draw_texture_rect(GameState.tex_mist_puff, Rect2(-p.radius * 1.3, floor_y_loc - 28.0, p.radius * 2.6, 56.0), false, Color(0.46, 0.16, 0.70, 0.65 * rise))


## Renders Abyssos's glowing dark void orb projectile.
static func draw_void_orb(p: Projectile, fade: float) -> void:
	var spin: float = p.age * 9.0
	if GameState.tex_glow != null:
		var gr: float = p.radius * 2.1
		p.draw_texture_rect(GameState.tex_glow, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(0.58, 0.18, 0.98, 0.56 * fade))
	if GameState.tex_ink_blot != null:
		var br: float = p.radius * 1.25
		p.draw_set_transform(Vector2.ZERO, spin * 0.45, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(0.10, 0.02, 0.22, 0.96 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_shock_ring != null:
		var sr: float = p.radius * 1.22
		p.draw_set_transform(Vector2.ZERO, spin, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color("#fbbf24", 0.92 * fade))
		p.draw_set_transform(Vector2.ZERO, -spin * 1.25, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_shock_ring, Rect2(-sr * 0.78, -sr * 0.78, sr * 1.56, sr * 1.56), false, Color("#e879f9", 0.85 * fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if GameState.tex_spark_star != null:
		var cs: float = p.radius * 0.82
		p.draw_set_transform(Vector2.ZERO, -spin * 0.8, Vector2.ONE)
		p.draw_texture_rect(GameState.tex_spark_star, Rect2(-cs, -cs, cs * 2.0, cs * 2.0), false, Color("#fef08a", fade))
		p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


