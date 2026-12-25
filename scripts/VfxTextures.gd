class_name VfxTextures
extends RefCounted
## Procedural baked VFX textures (bubbles, suckers, glow, caustics, ink blot, slash arc) and painterly PNG texture loading.

## Loads painterly VFX sprites and pre-generates procedural bubble/glow/ink textures on GameState.
static func build_all(gs: Node) -> void:
	# 1. Translucent glossy bubble sprite (32x32 RGBA8)
	var b_sz: int = 32
	var b_img := Image.create(b_sz, b_sz, false, Image.FORMAT_RGBA8)
	var b_half: float = (float(b_sz) - 1.0) * 0.5
	var b_rad: float = b_half - 1.5
	for y in range(b_sz):
		for x in range(b_sz):
			var dx: float = (float(x) - b_half) / b_rad
			var dy: float = (float(y) - b_half) / b_rad
			var r: float = sqrt(dx * dx + dy * dy)
			if r >= 1.05:
				b_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge_fade: float = clampf((1.05 - r) * 8.0, 0.0, 1.0)
			var rim: float = smoothstep(0.68, 0.90, r) * edge_fade
			var spec_d: float = Vector2(dx + 0.34, dy + 0.34).length()
			var spec: float = clampf(1.0 - spec_d / 0.28, 0.0, 1.0)
			spec = spec * spec
			var fill_a: float = 0.20 * edge_fade
			var a: float = clampf(maxf(fill_a, maxf(rim * 0.62, spec * 0.85)), 0.0, 1.0)
			var col := Color(0.84, 0.98, 1.0, a).lerp(Color(1.0, 1.0, 1.0, a), clampf(rim * 0.5 + spec, 0.0, 1.0))
			b_img.set_pixel(x, y, col)
	gs.tex_bubble = ImageTexture.create_from_image(b_img)

	# 2. Detailed white-tintable suction cup sprite (24x24 RGBA8)
	var s_sz: int = 24
	var s_img := Image.create(s_sz, s_sz, false, Image.FORMAT_RGBA8)
	var s_half: float = (float(s_sz) - 1.0) * 0.5
	var s_rad: float = s_half - 1.2
	for y in range(s_sz):
		for x in range(s_sz):
			var dx: float = (float(x) - s_half) / s_rad
			var dy: float = (float(y) - s_half) / s_rad
			var r: float = sqrt(dx * dx + dy * dy)
			if r >= 1.08:
				s_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge_fade: float = clampf((1.08 - r) * 8.0, 0.0, 1.0)
			var inner_d: float = Vector2(dx, dy - 0.14).length()
			var spec_d: float = Vector2(dx + 0.02, dy + 0.32).length()
			var cup_col := Color(1.0, 1.0, 1.0, edge_fade)
			if r > 0.78:
				cup_col = Color(0.22, 0.20, 0.26, 0.78 * edge_fade)
			elif inner_d < 0.48:
				cup_col = Color(0.58, 0.60, 0.66, 0.96 * edge_fade)
			elif spec_d < 0.24:
				var sp_k: float = 1.0 - spec_d / 0.24
				cup_col = cup_col.lerp(Color(1.0, 1.0, 1.0, edge_fade), sp_k * 0.9)
			s_img.set_pixel(x, y, cup_col)
	gs.tex_sucker = ImageTexture.create_from_image(s_img)

	# 3. Radial soft glow sprite (64x64 RGBA8)
	var g_sz: int = 64
	var g_img := Image.create(g_sz, g_sz, false, Image.FORMAT_RGBA8)
	var g_half: float = (float(g_sz) - 1.0) * 0.5
	for y in range(g_sz):
		for x in range(g_sz):
			var dx: float = (float(x) - g_half) / g_half
			var dy: float = (float(y) - g_half) / g_half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - r, 0.0, 1.0), 2.1)
			g_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	gs.tex_glow = ImageTexture.create_from_image(g_img)

	# 4. Seamless tileable dual-layer underwater caustics web (256x256 RGBA8, Web fallback only)
	if OS.has_feature("web"):
		var c_sz: int = 256
		var c_img := Image.create(c_sz, c_sz, false, Image.FORMAT_RGBA8)
		for y in range(c_sz):
			var v: float = (float(y) / float(c_sz)) * TAU
			for x in range(c_sz):
				var u: float = (float(x) / float(c_sz)) * TAU
				var w1: float = sin(u * 2.0 + sin(v * 2.0))
				var w2: float = cos(v * 3.0 + cos(u * 2.0))
				var w3: float = sin((u + v) * 2.0)
				var web1: float = pow(clampf(1.0 - absf(w1 + w2 + w3) * 0.333, 0.0, 1.0), 3.6)
				var p1: float = sin(u * 3.0 - v * 2.0 + cos(v * 3.0))
				var p2: float = cos(u * 2.0 + v * 3.0)
				var web2: float = pow(clampf(1.0 - absf(p1 + p2) * 0.5, 0.0, 1.0), 4.0)
				var alpha: float = clampf((web1 * 0.65 + web2 * 0.45) * 0.34, 0.0, 0.40)
				c_img.set_pixel(x, y, Color(0.86, 0.99, 1.0, alpha))
		gs.tex_caustics = ImageTexture.create_from_image(c_img)

	# 5. Organic white-tintable ink blot sprite with ragged lobes and satellite drops (64x64 RGBA8)
	var ib_sz: int = 64
	var ib_img := Image.create(ib_sz, ib_sz, false, Image.FORMAT_RGBA8)
	var ib_half: float = (float(ib_sz) - 1.0) * 0.5
	var sat_drops: Array = [
		[Vector2(0.76, -0.34), 0.14],
		[Vector2(-0.74, 0.28), 0.12],
		[Vector2(0.32, 0.78), 0.11],
		[Vector2(-0.28, -0.78), 0.10],
	]
	for y in range(ib_sz):
		for x in range(ib_sz):
			var dx: float = (float(x) - ib_half) / ib_half
			var dy: float = (float(y) - ib_half) / ib_half
			var r: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			var lobe: float = 0.60 + 0.14 * sin(ang * 5.0) + 0.09 * cos(ang * 8.0 + 1.2)
			var a: float = clampf((lobe - r) * 14.0, 0.0, 1.0)
			for sd in sat_drops:
				var sd_p: Vector2 = sd[0]
				var sd_r: float = float(sd[1])
				var sd_d: float = Vector2(dx, dy).distance_to(sd_p)
				a = maxf(a, clampf((sd_r - sd_d) * 18.0, 0.0, 1.0))
			if a <= 0.01:
				ib_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var hi_d: float = Vector2(dx + 0.20, dy + 0.22).length()
			var hi_k: float = clampf(1.0 - hi_d / 0.30, 0.0, 1.0) * 0.28
			var lum: float = minf(1.0, 0.86 + hi_k)
			ib_img.set_pixel(x, y, Color(lum, lum, lum, a))
	gs.tex_ink_blot = ImageTexture.create_from_image(ib_img)

	# 6. Sweeping tapered calligraphy brush-slash arc (128x48 RGBA8, white-tintable)
	var sl_w: int = 128
	var sl_h: int = 48
	var sl_img := Image.create(sl_w, sl_h, false, Image.FORMAT_RGBA8)
	for y in range(sl_h):
		var v: float = float(y) / float(sl_h - 1)
		for x in range(sl_w):
			var u: float = float(x) / float(sl_w - 1)
			var curve_y: float = 0.72 - sin(u * PI) * 0.42
			var half_thick: float = pow(sin(u * PI), 1.15) * 0.34
			var dy: float = v - curve_y
			var dist: float = absf(dy)
			if dist > half_thick + 0.05:
				sl_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge: float = clampf((half_thick - dist) / maxf(half_thick * 0.38, 0.025), 0.0, 1.0)
			# Subtle dry-brush bristle streaks along the trailing edge
			if dy > 0.0:
				var bristle: float = 0.76 + 0.24 * sin(v * 68.0 + u * 5.0)
				edge *= lerpf(1.0, bristle, clampf(dy / maxf(half_thick, 0.01), 0.0, 1.0))
			var core: float = clampf(1.0 - dist / maxf(half_thick * 0.48, 0.02), 0.0, 1.0)
			var lum: float = lerpf(0.84, 1.0, core)
			sl_img.set_pixel(x, y, Color(lum, lum, lum, clampf(edge, 0.0, 1.0)))
	gs.tex_slash_arc = ImageTexture.create_from_image(sl_img)

	# 7. Pre-baked painterly VFX textures (loaded once, zero startup CPU synthesis)
	gs.tex_shock_ring = _load_vfx_tex("res://assets/vfx/vfx_shock_ring.png")
	gs.tex_lightning_bolt = _load_vfx_tex("res://assets/vfx/vfx_lightning_bolt.png")
	gs.tex_water_plume = _load_vfx_tex("res://assets/vfx/vfx_water_plume.png")
	gs.tex_mist_puff = _load_vfx_tex("res://assets/vfx/vfx_mist_puff.png")
	gs.tex_ink_puddle = _load_vfx_tex("res://assets/vfx/vfx_ink_puddle.png")
	gs.tex_floor_crack = _load_vfx_tex("res://assets/vfx/vfx_floor_crack.png")
	gs.tex_spark_star = _load_vfx_tex("res://assets/vfx/vfx_spark_star.png")
	gs.tex_vortex_ring = _load_vfx_tex("res://assets/vfx/vfx_vortex_ring.png")
	gs.tex_boulder = _load_vfx_tex("res://assets/vfx/vfx_boulder.png")
	gs.tex_earth_spire = _load_vfx_tex("res://assets/vfx/vfx_earth_spire.png")
	gs.tex_rock_shard = _load_vfx_tex("res://assets/vfx/vfx_rock_shard.png")


static func _load_vfx_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		return load(res_path) as Texture2D
	return null


## Loads settings and player records from SAVE_PATH with strict type/range validation.


## Releases all cached VFX texture references owned by GameState.
static func clear_all(gs: Node) -> void:
	gs.tex_bubble = null
	gs.tex_sucker = null
	gs.tex_glow = null
	gs.tex_caustics = null
	gs.tex_ink_blot = null
	gs.tex_slash_arc = null
	gs.tex_shock_ring = null
	gs.tex_lightning_bolt = null
	gs.tex_water_plume = null
	gs.tex_mist_puff = null
	gs.tex_ink_puddle = null
	gs.tex_floor_crack = null
	gs.tex_spark_star = null
	gs.tex_vortex_ring = null
	gs.tex_boulder = null
	gs.tex_earth_spire = null
	gs.tex_rock_shard = null
