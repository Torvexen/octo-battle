extends SceneTree
## Decomposes the remaining three battle arenas (Sunken Temple, Abyssal Trench, Kraken's Throne)
## into cohesive 5-layer 2.5D parallax textures under res://assets/stages/<stage_id>/.
## Leaves res://assets/stages/coral_reef/ untouched.
##
## Anti-defect invariants applied across all builders:
## - Every alpha boundary uses smoothstep() fading (zero hard horizontal/vertical cutoffs).
## - Every floor tile uses highlight softening + half-offset cosine cross-fade for seamless tiling.
## - Every foreground frame uses premultiplied 2-pass box blur (radius=3) for clean DoF softness.

const TEMPLE_SRC: String = "res://assets/bg_sunken_temple.jpg"
const TRENCH_SRC: String = "res://assets/bg_abyssal_trench.jpg"
const THRONE_SRC: String = "res://assets/bg_kraken_throne.jpg"

const TEMPLE_DIR: String = "res://assets/stages/sunken_temple/"
const TRENCH_DIR: String = "res://assets/stages/abyssal_trench/"
const THRONE_DIR: String = "res://assets/stages/kraken_throne/"

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_build_temple_pack()
	_build_trench_pack()
	_build_throne_pack()
	print("ALL_3_STAGE_25D_ASSETS_BUILT_OK")
	quit(0)


func _load_rgba(res_path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	if img == null or img.is_empty():
		printerr("FAILED to load source background: ", res_path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _build_temple_pack() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEMPLE_DIR))
	var src: Image = _load_rgba(TEMPLE_SRC)
	if src == null:
		quit(1)
		return
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	print("Building sunken_temple pack from %dx%d" % [sw, sh])

	var sky_img: Image = _build_sky_gradient(
		src, sw, sh,
		Color("#052c38"), Color("#0b5c69"), Color("#04222c"),
		0.26, 0.44
	)
	var far_img: Image = _build_temple_far(src, sw, sh)
	var mid_img: Image = _build_temple_mid(src, sw, sh)
	var floor_img: Image = _build_floor_tile(src, sw, sh, 0.78, 0.98, 0.16, 0.96, 0.56)
	var fg_img: Image = _build_fg_frame(mid_img, Color(0.015, 0.06, 0.09, 1.0), Color(0.14, 0.56, 0.58, 1.0), 0.28)

	sky_img.save_jpg(ProjectSettings.globalize_path(TEMPLE_DIR + "sky.jpg"), 0.88)
	far_img.save_png(ProjectSettings.globalize_path(TEMPLE_DIR + "far_layer.png"))
	mid_img.save_png(ProjectSettings.globalize_path(TEMPLE_DIR + "mid_layer.png"))
	floor_img.save_jpg(ProjectSettings.globalize_path(TEMPLE_DIR + "floor_tile.jpg"), 0.88)
	fg_img.save_png(ProjectSettings.globalize_path(TEMPLE_DIR + "fg_frame.png"))
	print("SAVED sunken_temple pack")


func _build_trench_pack() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TRENCH_DIR))
	var src: Image = _load_rgba(TRENCH_SRC)
	if src == null:
		quit(1)
		return
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	print("Building abyssal_trench pack from %dx%d" % [sw, sh])

	var sky_img: Image = _build_sky_gradient(
		src, sw, sh,
		Color("#05081d"), Color("#162162"), Color("#060b24"),
		0.30, 0.52
	)
	var far_img: Image = _build_trench_far(src, sw, sh)
	var mid_img: Image = _build_trench_mid(src, sw, sh)
	var floor_img: Image = _build_floor_tile(src, sw, sh, 0.77, 0.98, 0.14, 0.98, 0.22)
	var fg_img: Image = _build_fg_frame(mid_img, Color(0.015, 0.02, 0.06, 1.0), Color(0.24, 0.44, 0.88, 1.0), 0.30)
	var jelly_img: Image = _build_jelly_sprite()

	sky_img.save_jpg(ProjectSettings.globalize_path(TRENCH_DIR + "sky.jpg"), 0.88)
	far_img.save_png(ProjectSettings.globalize_path(TRENCH_DIR + "far_layer.png"))
	mid_img.save_png(ProjectSettings.globalize_path(TRENCH_DIR + "mid_layer.png"))
	floor_img.save_jpg(ProjectSettings.globalize_path(TRENCH_DIR + "floor_tile.jpg"), 0.88)
	fg_img.save_png(ProjectSettings.globalize_path(TRENCH_DIR + "fg_frame.png"))
	jelly_img.save_png(ProjectSettings.globalize_path(TRENCH_DIR + "jelly.png"))
	print("SAVED abyssal_trench pack + shared jelly.png")


func _build_throne_pack() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(THRONE_DIR))
	var src: Image = _load_rgba(THRONE_SRC)
	if src == null:
		quit(1)
		return
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	print("Building kraken_throne pack from %dx%d" % [sw, sh])

	var sky_img: Image = _build_sky_gradient(
		src, sw, sh,
		Color("#051224"), Color("#0b3a4f"), Color("#060b1c"),
		0.24, 0.44
	)
	var far_img: Image = _build_throne_far(src, sw, sh)
	var mid_img: Image = _build_throne_mid(src, sw, sh)
	var floor_img: Image = _build_floor_tile(src, sw, sh, 0.83, 0.99, 0.16, 0.98, 0.34)
	var fg_img: Image = _build_fg_frame(mid_img, Color(0.02, 0.015, 0.05, 1.0), Color(0.32, 0.24, 0.56, 1.0), 0.30)

	sky_img.save_jpg(ProjectSettings.globalize_path(THRONE_DIR + "sky.jpg"), 0.88)
	far_img.save_png(ProjectSettings.globalize_path(THRONE_DIR + "far_layer.png"))
	mid_img.save_png(ProjectSettings.globalize_path(THRONE_DIR + "mid_layer.png"))
	floor_img.save_jpg(ProjectSettings.globalize_path(THRONE_DIR + "floor_tile.jpg"), 0.88)
	fg_img.save_png(ProjectSettings.globalize_path(THRONE_DIR + "fg_frame.png"))
	print("SAVED kraken_throne pack")


## Builds a smooth, clean underwater ocean sky backdrop with overhead sunlit surface blend.
func _build_sky_gradient(
	src: Image, sw: int, sh: int,
	top_col: Color, mid_glow: Color, bot_col: Color,
	surface_keep_end: float, center_w: float
) -> Image:
	var ow: int = 1280
	var oh: int = 640
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(vy * float(sh) * 0.58), 0, sh - 1)
		var base_row: Color = top_col.lerp(mid_glow, smoothstep(0.0, 0.34, vy) * (1.0 - smoothstep(0.34, 0.86, vy)))
		base_row = base_row.lerp(bot_col, smoothstep(0.42, 1.0, vy))
		var surf_keep: float = 1.0 - smoothstep(0.08, surface_keep_end, vy)
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var sc: Color = src.get_pixel(sx, sy)
			var center_mask: float = 1.0 - smoothstep(center_w * 0.35, center_w, absf(ux - 0.5))
			# Preserve authentic painted water surface ripple right near top center
			var col: Color = base_row.lerp(sc, clampf(surf_keep * (0.28 + 0.72 * center_mask), 0.0, 0.90))
			var corner_dark: float = smoothstep(0.28, 0.54, absf(ux - 0.5)) * smoothstep(0.18, 0.92, vy)
			col = col.lerp(bot_col.darkened(0.25), corner_dark * 0.35)
			var shimmer: float = sin(ux * TAU * 3.0 + vy * 4.5) * 0.008
			out.set_pixel(x, y, Color(
				clampf(col.r + shimmer, 0.0, 1.0),
				clampf(col.g + shimmer * 1.1, 0.0, 1.0),
				clampf(col.b + shimmer * 1.2, 0.0, 1.0),
				1.0
			))
	return out


## Distant submerged temple spires & dark underwater citadel silhouettes (zero hard cuts).
func _build_temple_far(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 440
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_start: int = int(float(sh) * 0.14)
	var y_end: int = int(float(sh) * 0.76)
	var haze_col := Color(0.04, 0.27, 0.33, 1.0)
	var deep_sil := Color(0.02, 0.14, 0.20, 1.0)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(lerpf(float(y_start), float(y_end), vy)), 0, sh - 1)
		var top_fade: float = smoothstep(0.06, 0.34, vy)
		var bot_fade: float = 1.0 - smoothstep(0.90, 1.0, vy) * 0.36
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			# Extract darker silhouette ruins behind bright sunlit cyan water
			var dark_mask: float = smoothstep(0.32, 0.12, lum)
			var ridge_h: float = 0.64 + 0.08 * sin(ux * TAU * 4.0 + 1.1) + 0.05 * cos(ux * TAU * 7.0)
			var base_sil: float = smoothstep(ridge_h, ridge_h + 0.14, vy) * 0.85
			var edge_fade: float = smoothstep(0.0, 0.09, ux) * smoothstep(1.0, 0.91, ux)
			var a: float = clampf(maxf(dark_mask * 0.86, base_sil) * edge_fade * top_fade * bot_fade, 0.0, 1.0)
			if a <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var tone_k: float = clampf(vy * 0.58 + (0.35 - lum) * 1.4, 0.0, 1.0)
			var col: Color = haze_col.lerp(deep_sil, tone_k * 0.82)
			out.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.90))
	return out


## Full-width ruined marble colonnade, arch, mossy entablature, and glowing cyan runes.
func _build_temple_mid(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 480
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_end: int = int(float(sh) * 0.765)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(vy * float(y_end)), 0, sh - 1)
		var top_fade: float = smoothstep(0.0, 0.04, vy)
		var bot_fade: float = 1.0 - smoothstep(0.94, 1.0, vy) * 0.18
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			# Warm/bright marble stone, green moss, and lit rune pillars stay opaque;
			# dark open abyssal water and bright sunlit cyan gaps turn transparent.
			var neutral_stone: float = 1.0 - smoothstep(0.10, 0.34, c.b - c.r)
			var green_moss: float = maxf(0.0, c.g - c.b * 0.95) * 2.2
			var bright_marble: float = smoothstep(0.30, 0.56, lum) * neutral_stone
			var mid_stone: float = smoothstep(0.18, 0.38, lum) * (1.0 - smoothstep(0.18, 0.42, c.b - c.r))
			var col_score: float = maxf(bright_marble * 1.15, maxf(green_moss, mid_stone * 0.92))
			# Keep outer columns solidly grounded while opening the central cyan sky arch
			var outer_boost: float = smoothstep(0.14, 0.34, absf(ux - 0.5)) * 0.48
			var base_ground: float = smoothstep(0.84, 0.94, vy) * smoothstep(0.08, 0.24, absf(ux - 0.5)) * 0.68
			# Suppress bright upper-center sunbeam rays so god-ray shader & sky shine cleanly
			var sky_window: float = (1.0 - smoothstep(0.08, 0.24, absf(ux - 0.5))) * (1.0 - smoothstep(0.36, 0.64, vy))
			var is_cyan_water: float = smoothstep(0.12, 0.28, c.b - c.r) * smoothstep(0.06, 0.20, c.g - c.r)
			var score: float = col_score + outer_boost + base_ground - is_cyan_water * 0.62 - sky_window * 0.55
			var a: float = smoothstep(0.32, 0.54, score) * top_fade * bot_fade
			if a <= 0.02:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Mild despill on soft translucent cyan rims
			var r_c: float = c.r
			var g_c: float = c.g
			var b_c: float = c.b
			if a < 0.72 and b_c > r_c * 1.30:
				b_c = lerpf(b_c, r_c * 0.92, 0.42)
			out.set_pixel(x, y, Color(r_c, g_c, b_c, a))
	return out


## Distant jagged abyssal canyon walls & misty trench ridges.
func _build_trench_far(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 440
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_start: int = int(float(sh) * 0.12)
	var y_end: int = int(float(sh) * 0.74)
	var haze_col := Color(0.06, 0.11, 0.30, 1.0)
	var deep_sil := Color(0.025, 0.04, 0.13, 1.0)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(lerpf(float(y_start), float(y_end), vy)), 0, sh - 1)
		var top_fade: float = smoothstep(0.08, 0.34, vy)
		var bot_fade: float = 1.0 - smoothstep(0.88, 1.0, vy) * 0.35
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			# Extract dark canyon ridges + soft hydrothermal cyan chimney wisps
			var dark_rock: float = smoothstep(0.24, 0.07, lum)
			var cyan_plume: float = smoothstep(0.18, 0.48, c.g + c.b - c.r * 1.4) * smoothstep(0.14, 0.38, lum) * 0.55
			var valley_ridge: float = 0.68 - 0.18 * pow(absf(ux - 0.5) * 2.0, 1.4) + 0.04 * sin(ux * TAU * 5.0)
			var base_sil: float = smoothstep(valley_ridge, valley_ridge + 0.14, vy) * 0.88
			var edge_fade: float = smoothstep(0.0, 0.06, ux) * smoothstep(1.0, 0.94, ux)
			var a: float = clampf(maxf(maxf(dark_rock * 0.88, cyan_plume), base_sil) * edge_fade * top_fade * bot_fade, 0.0, 1.0)
			if a <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col: Color = haze_col.lerp(deep_sil, clampf(vy * 0.62 + (0.28 - lum) * 1.6, 0.0, 1.0))
			if cyan_plume > dark_rock * 0.8:
				col = col.lerp(Color(0.10, 0.62, 0.82, 1.0), 0.38)
			out.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.90))
	return out


## Outer basalt trench cliffs, glowing neon corals, and hydrothermal vents framing the open chasm.
func _build_trench_mid(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 480
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_end: int = int(float(sh) * 0.742)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(vy * float(y_end)), 0, sh - 1)
		var top_fade: float = smoothstep(0.0, 0.06, vy)
		var bot_fade: float = 1.0 - smoothstep(0.92, 1.0, vy) * 0.22
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var dist_center: float = absf(ux - 0.5)
			var side_mask: float = smoothstep(0.09, 0.25, dist_center)
			# Keep low rocky floor rim on sides while keeping open deep chasm center
			var rim_keep: float = smoothstep(0.76, 0.92, vy) * smoothstep(0.06, 0.18, dist_center)
			var mask_x: float = maxf(side_mask, rim_keep)
			if mask_x <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			var neon_coral: float = smoothstep(0.20, 0.45, maxf(c.g, c.r) - c.b * 0.35) + smoothstep(0.24, 0.55, c.r + c.b - c.g * 1.1) * 0.7
			var solid_cliff: float = smoothstep(0.24, 0.42, dist_center) * smoothstep(0.18, 0.06, lum + 0.02)
			var is_void: float = (1.0 - smoothstep(0.18, 0.36, dist_center)) * smoothstep(0.18, 0.42, c.b - c.r)
			var score: float = maxf(neon_coral, maxf(solid_cliff * 0.95, rim_keep * 0.85)) + smoothstep(0.32, 0.46, dist_center) * 0.65 - is_void * 0.48
			var a: float = smoothstep(0.26, 0.48, score) * mask_x * top_fade * bot_fade
			if a <= 0.02:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			out.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return out


## Central Kraken Bone Throne, distant circular colonnade, and glowing magma chasm rim (Layer 1, 0.30x).
func _build_throne_far(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 460
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_start: int = int(float(sh) * 0.14)
	var y_end: int = int(float(sh) * 0.81)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(lerpf(float(y_start), float(y_end), vy)), 0, sh - 1)
		var top_fade: float = smoothstep(0.05, 0.24, vy)
		var bot_fade: float = 1.0 - smoothstep(0.92, 1.0, vy) * 0.26
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var dist_center: float = absf(ux - 0.5)
			var center_mask: float = 1.0 - smoothstep(0.34, 0.48, dist_center)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			# Preserve bone throne details, warm magma cracks, and arched sanctuary silhouettes
			var warm_lava: float = smoothstep(0.08, 0.28, c.r - c.b)
			var bone_detail: float = smoothstep(0.12, 0.32, lum) * (1.0 - smoothstep(0.24, 0.48, c.b - c.r) * (1.0 - vy))
			var dark_arch: float = smoothstep(0.24, 0.08, lum) * smoothstep(0.28, 0.58, vy)
			var score: float = maxf(warm_lava * 1.4, maxf(bone_detail * 1.1, dark_arch * 0.90))
			var a: float = smoothstep(0.16, 0.40, score) * center_mask * top_fade * bot_fade
			if a <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Slight atmospheric depth tint (keep glowing lava fissures crisp & warm!)
			var haze := Color(0.05, 0.14, 0.22, 1.0)
			var tint_k: float = (1.0 - warm_lava) * 0.26
			var col: Color = c.lerp(haze, tint_k)
			out.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.96))
	return out


## Massive outer carved runic cathedral pillars and vaulted upper arch framing the Bone Throne (Layer 2, 0.58x).
func _build_throne_mid(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 1280
	var oh: int = 500
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_end: int = int(float(sh) * 0.81)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(vy * float(y_end)), 0, sh - 1)
		var top_fade: float = smoothstep(0.0, 0.04, vy)
		var bot_fade: float = 1.0 - smoothstep(0.95, 1.0, vy) * 0.18
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var dist_center: float = absf(ux - 0.5)
			# Keep center 34%..66% wide open so Bone Throne shines behind on Layer 1
			var pillar_mask: float = smoothstep(0.16, 0.30, dist_center)
			# Keep slender upper vaulted arch ribs cleanly across top corners
			var top_arch_keep: float = (1.0 - smoothstep(0.04, 0.20, vy)) * smoothstep(0.10, 0.24, dist_center)
			var mask_x: float = maxf(pillar_mask, top_arch_keep)
			if mask_x <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			var lum: float = c.get_luminance()
			var rune_glow: float = smoothstep(0.14, 0.38, absf(c.r - c.g) + absf(c.b - c.g))
			var solid_pillar: float = smoothstep(0.28, 0.42, dist_center) * 0.90
			var stone: float = smoothstep(0.08, 0.24, lum) * 0.55 + (1.0 - smoothstep(0.18, 0.36, c.b - c.r)) * 0.45
			var score: float = maxf(solid_pillar, maxf(rune_glow * 1.1, stone)) * mask_x
			var a: float = smoothstep(0.24, 0.48, score) * top_fade * bot_fade
			if a <= 0.02:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			out.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return out


## Seamless tileable seafloor texture with gentle highlight softening and half-offset cosine cross-fade.
func _build_floor_tile(
	src: Image, sw: int, sh: int,
	y0_frac: float, y1_frac: float, x_margin: float,
	soft_hi: float, soft_strength: float
) -> Image:
	var ow: int = 512
	var oh: int = 512
	var sy0: int = int(float(sh) * y0_frac)
	var sy1: int = int(float(sh) * y1_frac)
	var sx0: int = int(float(sw) * x_margin)
	var sx_w: int = int(float(sw) * (1.0 - x_margin * 2.0))
	var crop := src.get_region(Rect2i(sx0, sy0, sx_w, sy1 - sy0))
	crop.resize(ow, oh, Image.INTERPOLATE_LANCZOS)

	var ar: float = 0.0; var ag: float = 0.0; var ab: float = 0.0
	for y in range(0, oh, 8):
		for x in range(0, ow, 8):
			var c: Color = crop.get_pixel(x, y)
			ar += c.r; ag += c.g; ab += c.b
	var n: float = float((oh / 8) * (ow / 8))
	var avg := Color(ar / n, ag / n, ab / n, 1.0)

	var softened := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	for y in range(oh):
		for x in range(ow):
			var c: Color = crop.get_pixel(x, y)
			var luma: float = c.get_luminance()
			var k: float = smoothstep(0.66, soft_hi, luma) * soft_strength + 0.08
			var sc: Color = c.lerp(avg, k)
			softened.set_pixel(x, y, Color(sc.r, sc.g, sc.b, 1.0))

	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	for y in range(oh):
		var wy: float = 0.5 - 0.5 * cos(TAU * float(y) / float(oh))
		for x in range(ow):
			var wx: float = 0.5 - 0.5 * cos(TAU * float(x) / float(ow))
			var w: float = wx * wy
			var c1: Color = softened.get_pixel(x, y)
			var c2: Color = softened.get_pixel((x + ow / 2) % ow, (y + oh / 2) % oh)
			var c: Color = c2.lerp(c1, w)
			out.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return out


## Dark backlit Depth-of-Field foreground framing sprite carved from stage mid_layer edge.
func _build_fg_frame(mid_img: Image, dark_col: Color, rim_col: Color, crop_w_frac: float) -> Image:
	var ow: int = 512
	var oh: int = 420
	var mw: int = mid_img.get_width()
	var mh: int = mid_img.get_height()
	var crop := mid_img.get_region(Rect2i(0, int(float(mh) * 0.14), int(float(mw) * crop_w_frac), int(float(mh) * 0.86)))
	crop.resize(ow, oh, Image.INTERPOLATE_LANCZOS)

	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var top_soft: float = smoothstep(0.0, 0.22, vy)
		for x in range(ow):
			var c: Color = crop.get_pixel(x, y)
			if c.a <= 0.02:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var luma: float = c.get_luminance()
			var edge_rim: float = 0.0
			if y > 4 and crop.get_pixel(x, y - 4).a < 0.25:
				edge_rim += 0.55
			if x < ow - 4 and crop.get_pixel(x + 4, y).a < 0.25:
				edge_rim += 0.45
			var shade: Color = dark_col.lerp(rim_col, clampf(edge_rim * 0.62 + luma * 0.24, 0.0, 0.72))
			out.set_pixel(x, y, Color(shade.r, shade.g, shade.b, c.a * 0.90 * top_soft))
	return _box_blur_rgba(out, 3)


func _box_blur_rgba(src: Image, r: int) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var tmp := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var denom: float = float(r * 2 + 1)
	for y in range(h):
		for x in range(w):
			var pr: float = 0.0; var pg: float = 0.0; var pb: float = 0.0; var pa: float = 0.0
			for dx in range(-r, r + 1):
				var sx: int = clampi(x + dx, 0, w - 1)
				var c: Color = src.get_pixel(sx, y)
				pr += c.r * c.a; pg += c.g * c.a; pb += c.b * c.a; pa += c.a
			pa /= denom
			if pa > 0.002:
				tmp.set_pixel(x, y, Color(pr / (pa * denom), pg / (pa * denom), pb / (pa * denom), pa))
			else:
				tmp.set_pixel(x, y, Color(0, 0, 0, 0))
	for y in range(h):
		for x in range(w):
			var pr: float = 0.0; var pg: float = 0.0; var pb: float = 0.0; var pa: float = 0.0
			for dy in range(-r, r + 1):
				var sy: int = clampi(y + dy, 0, h - 1)
				var c: Color = tmp.get_pixel(x, sy)
				pr += c.r * c.a; pg += c.g * c.a; pb += c.b * c.a; pa += c.a
			pa /= denom
			if pa > 0.002:
				out.set_pixel(x, y, Color(pr / (pa * denom), pg / (pa * denom), pb / (pa * denom), pa))
			else:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
	return out


## 2x-supersampled painterly translucent bioluminescent jellyfish (shared by Abyssal Trench & Kraken's Throne).
func _build_jelly_sprite() -> Image:
	var w: int = 320
	var h: int = 440
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = 160.0
	var cy: float = 128.0

	# Soft bioluminescent outer halo
	for y in range(h):
		for x in range(w):
			var dx: float = (float(x) - cx) / 118.0
			var dy: float = (float(y) - (cy - 6.0)) / 92.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d < 1.0:
				var ga: float = pow(1.0 - d, 2.2) * 0.24
				_blend_px(img, x, y, Color(0.75, 0.94, 1.0, ga))

	# Delicate undulating trailing tentacles (drawn behind bell rim)
	var tent_offsets: Array = [-60.0, -40.0, -22.0, -6.0, 12.0, 28.0, 46.0, 62.0]
	for ti in range(tent_offsets.size()):
		var ox: float = float(tent_offsets[ti])
		var length: float = 200.0 + sin(float(ti) * 1.7) * 58.0
		var ph: float = float(ti) * 0.85
		for s in range(110):
			var t: float = float(s) / 109.0
			var tx: float = cx + ox * (1.0 - t * 0.35) + sin(t * 9.0 + ph) * (8.0 + t * 18.0)
			var ty: float = cy + 28.0 + t * length
			var r: float = lerpf(4.2, 1.0, t)
			var a: float = lerpf(0.70, 0.04, pow(t, 1.25))
			_set_aa_dot(img, tx, ty, r, r, Color(0.88, 0.96, 1.0, a))

	# Translucent bell dome
	for y in range(30, 175):
		for x in range(52, 268):
			var nx: float = (float(x) - cx) / 96.0
			var ny: float = (float(y) - (cy + 26.0)) / 86.0
			var r2: float = nx * nx + ny * ny
			if ny <= 0.08 and r2 <= 1.0:
				var rim_wave: float = sin(nx * 14.0) * 0.045
				if ny > 0.02 + rim_wave:
					continue
				var edge: float = smoothstep(0.55, 1.0, sqrt(r2))
				var inner_core: float = pow(clampf(1.0 - sqrt(nx * nx * 1.5 + (ny + 0.34) * (ny + 0.34) * 2.1), 0.0, 1.0), 1.8)
				var a: float = clampf(0.28 + edge * 0.56 + inner_core * 0.42, 0.0, 0.92)
				var col: Color = Color(0.62, 0.88, 1.0, 1.0).lerp(Color(1.0, 1.0, 1.0, 1.0), edge * 0.55 + inner_core * 0.65)
				_blend_px(img, x, y, Color(col.r, col.g, col.b, a))

	# Frilled scalloped bell edge glow
	for i in range(60):
		var u: float = lerpf(-0.95, 0.95, float(i) / 59.0)
		var rx: float = cx + u * 94.0
		var ry: float = cy + 26.0 + sin(u * 14.0) * 4.0
		_set_aa_dot(img, rx, ry, 4.5, 3.0, Color(0.95, 0.99, 1.0, 0.72))

	img.resize(160, 220, Image.INTERPOLATE_LANCZOS)
	return img


func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var cov: float = col.a
	if cov <= 0.002:
		return
	var dst: Color = img.get_pixel(x, y)
	var na: float = cov + dst.a * (1.0 - cov)
	if na <= 0.001:
		return
	img.set_pixel(x, y, Color(
		(col.r * cov + dst.r * dst.a * (1.0 - cov)) / na,
		(col.g * cov + dst.g * dst.a * (1.0 - cov)) / na,
		(col.b * cov + dst.b * dst.a * (1.0 - cov)) / na,
		na
	))


func _set_aa_dot(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var pad: float = maxf(rx, ry) + 2.0
	var x0: int = clampi(int(cx - pad), 0, w - 1)
	var x1: int = clampi(int(cx + pad), 0, w - 1)
	var y0: int = clampi(int(cy - pad), 0, h - 1)
	var y1: int = clampi(int(cy + pad), 0, h - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var lx: float = (float(x) - cx) / maxf(rx, 0.5)
			var ly: float = (float(y) - cy) / maxf(ry, 0.5)
			var d: float = sqrt(lx * lx + ly * ly)
			if d >= 1.06:
				continue
			var cov: float = clampf((1.06 - d) * 8.0, 0.0, 1.0) * col.a
			_blend_px(img, x, y, Color(col.r, col.g, col.b, cov))
