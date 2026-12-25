extends SceneTree
## Decomposes res://assets/bg_coral_reef.jpg into 5 cohesive 2.5D parallax layers and
## renders 2x-supersampled painterly flora/wildlife sprites into res://assets/stages/coral_reef/.
## Also writes a 2x4 visual inspection sheet to scratch/coral_layers_sheet.png.

const SRC_BG: String = "res://assets/bg_coral_reef.jpg"
const OUT_DIR: String = "res://assets/stages/coral_reef/"
const SHEET_PATH: String = "C:/Users/Ilann/.gemini/antigravity/brain/e98c906e-51e7-4c00-a763-8612a99b484b/scratch/coral_layers_sheet.png"

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var src := Image.load_from_file(ProjectSettings.globalize_path(SRC_BG))
	if src == null or src.is_empty():
		printerr("FAILED to load source background: ", SRC_BG)
		quit(1)
		return
	src.convert(Image.FORMAT_RGBA8)
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	print("Loaded bg_coral_reef.jpg: %dx%d" % [sw, sh])

	# Build clean sky color reference per row by averaging center open-lagoon pixels (x = 43%..57%)
	var sky_ref: Array[Color] = []
	sky_ref.resize(sh)
	for y in range(sh):
		var sr: float = 0.0
		var sg: float = 0.0
		var sb: float = 0.0
		var cnt: int = 0
		var x0: int = int(float(sw) * 0.43)
		var x1: int = int(float(sw) * 0.57)
		for x in range(x0, x1, 4):
			var c: Color = src.get_pixel(x, y)
			sr += c.r; sg += c.g; sb += c.b; cnt += 1
		sky_ref[y] = Color(sr / float(cnt), sg / float(cnt), sb / float(cnt), 1.0)

	var sky_img: Image = _build_sky(src, sw, sh, sky_ref)
	var far_img: Image = _build_far_reef(src, sw, sh, sky_ref)
	var mid_img: Image = _build_mid_reef(src, sw, sh, sky_ref)
	var sand_img: Image = _build_sand_tile(src, sw, sh)
	var fg_img: Image = _build_fg_coral(mid_img)
	var kelp_img: Image = _build_kelp_sprite()
	var manta_img: Image = _build_manta_sprite()
	var fish_img: Image = _build_fish_sprite()

	sky_img.save_jpg(ProjectSettings.globalize_path(OUT_DIR + "sky.jpg"), 0.90)
	far_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "far_reef.png"))
	mid_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "mid_reef.png"))
	sand_img.save_jpg(ProjectSettings.globalize_path(OUT_DIR + "sand_tile.jpg"), 0.90)
	fg_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "fg_coral.png"))
	kelp_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "kelp.png"))
	manta_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "manta.png"))
	fish_img.save_png(ProjectSettings.globalize_path(OUT_DIR + "fish.png"))

	_save_contact_sheet([sky_img, far_img, mid_img, sand_img, fg_img, kelp_img, manta_img, fish_img])
	print("CORAL_25D_ASSETS_BUILT_OK")
	quit(0)


func _build_sky(src: Image, sw: int, sh: int, sky_ref: Array[Color]) -> Image:
	var ow: int = 1280
	var oh: int = 640
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var surface_end_y: float = 0.28
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(vy * float(sh) * 0.72), 0, sh - 1)
		var open_c: Color = sky_ref[clampi(int(minf(vy, 0.56) * float(sh)), 0, sh - 1)]
		var deep_tint := Color(0.04, 0.30, 0.42, 1.0)
		var target_row: Color = open_c.lerp(deep_tint, smoothstep(0.45, 1.0, vy) * 0.55)
		var surf_keep: float = 1.0 - smoothstep(surface_end_y - 0.10, surface_end_y + 0.16, vy)
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var sc: Color = src.get_pixel(sx, sy)
			# Blend outward from crisp water surface at top into clean open turquoise-teal lagoon gradient
			var edge_soft: float = 1.0 - smoothstep(0.16, 0.36, absf(ux - 0.5))
			var col: Color = target_row.lerp(sc, clampf(surf_keep * (0.45 + 0.55 * edge_soft), 0.0, 1.0))
			# Gently darken outer horizontal corners for natural underwater lens depth
			var corner: float = smoothstep(0.32, 0.55, absf(ux - 0.5)) * smoothstep(0.20, 0.90, vy)
			col = col.lerp(Color(0.04, 0.24, 0.36, 1.0), corner * 0.28)
			# Subtle horizontal seam smoothing near x=0 / x=1
			var shimmer: float = sin(ux * TAU * 4.0 + vy * 5.0) * 0.012
			col = Color(clampf(col.r + shimmer, 0.0, 1.0), clampf(col.g + shimmer * 1.1, 0.0, 1.0), clampf(col.b + shimmer * 1.2, 0.0, 1.0), 1.0)
			out.set_pixel(x, y, col)
	return out


func _build_far_reef(src: Image, sw: int, sh: int, sky_ref: Array[Color]) -> Image:
	var ow: int = 1280
	var oh: int = 440
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_start: int = int(float(sh) * 0.26)
	var y_end: int = int(float(sh) * 0.742)
	var haze_col := Color(0.06, 0.42, 0.54, 1.0)
	var deep_sil := Color(0.04, 0.28, 0.40, 1.0)

	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(lerpf(float(y_start), float(y_end), vy)), 0, sh - 1)
		var ref: Color = sky_ref[minf(sy, int(float(sh) * 0.48))]
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			# Focus on cool blue-teal distant spires in the middle band (x=18%..82%)
			var dist_sky: float = Vector3(c.r - ref.r, c.g - ref.g, c.b - ref.b).length()
			var darkness: float = clampf((ref.get_luminance() - c.get_luminance()) * 2.8, 0.0, 1.0)
			var is_cool: float = 1.0 - smoothstep(0.06, 0.22, c.r - c.b)
			var mask: float = smoothstep(0.075, 0.19, dist_sky) * (0.45 + 0.55 * darkness) * is_cool
			# Suppress bright warm foreground coral at outer edges so far reef stays clean haze silhouettes
			var edge_fade: float = 1.0
			if ux < 0.14:
				edge_fade = smoothstep(0.0, 0.14, ux)
			elif ux > 0.86:
				edge_fade = smoothstep(1.0, 0.86, ux)
			# Keep low reef ridge anchored smoothly along the bottom edge
			var ridge_h: float = 0.62 + 0.10 * sin(ux * TAU * 3.0 + 0.7) + 0.06 * cos(ux * TAU * 7.0)
			var base_sil: float = smoothstep(ridge_h, ridge_h + 0.14, vy) * 0.88
			var a: float = clampf(maxf(mask * edge_fade, base_sil), 0.0, 1.0)
			# Soft fade out near top (eliminates any horizon cut line!) and bottom to melt seamlessly into water haze
			a *= smoothstep(0.0, 0.28, vy)
			a *= (1.0 - smoothstep(0.88, 1.0, vy) * 0.42)
			# Suppress faint diagonal ray artifacts near upper left/right corners
			if vy < 0.24:
				a *= 0.0
			if a <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Soft atmospheric blue-teal silhouette shading
			var tone_k: float = clampf(vy * 0.65 + (1.0 - c.get_luminance()) * 0.45, 0.0, 1.0)
			var col: Color = haze_col.lerp(deep_sil, tone_k * 0.85)
			out.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.90))
	return out


func _build_mid_reef(src: Image, sw: int, sh: int, sky_ref: Array[Color]) -> Image:
	var ow: int = 1280
	var oh: int = 480
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var y_start: int = int(float(sh) * 0.14)
	var y_end: int = int(float(sh) * 0.742)

	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var sy: int = clampi(int(lerpf(float(y_start), float(y_end), vy)), 0, sh - 1)
		var ref: Color = sky_ref[minf(sy, int(float(sh) * 0.50))]
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			# Keep center lagoon completely open so fighters & far manta stay clearly visible!
			var side_mask: float = smoothstep(0.11, 0.25, absf(ux - 0.5))
			if side_mask <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var sx: int = clampi(int(ux * float(sw - 1)), 0, sw - 1)
			var c: Color = src.get_pixel(sx, sy)
			# Key out open cyan/blue water accurately (even on darker outer edges away from the center sunbeam!)
			var d_sky: float = Vector3(c.r - ref.r, c.g - ref.g, c.b - ref.b).length()
			var water_blue: float = minf(c.b / maxf(c.r, 0.08), c.g / maxf(c.r, 0.08))
			var is_open_water: float = smoothstep(1.38, 1.85, water_blue) * smoothstep(0.30, 0.50, c.b) * smoothstep(0.28, 0.48, c.g)
			var warm_or_green: float = maxf(0.0, c.r - c.b * 0.80) + maxf(0.0, c.g - c.b * 1.10) * 1.1
			var purple: float = maxf(0.0, (c.r + c.b) * 0.5 - c.g) * 1.3
			var score: float = d_sky * 1.05 + warm_or_green * 1.35 + purple * 1.2 - is_open_water * 0.85
			var a: float = smoothstep(0.18, 0.34, score) * side_mask
			# Also remove isolated water pixels in upper third where corals taper out
			if vy < 0.28 and is_open_water > 0.35:
				a = 0.0
			# Fade inner spires cleanly out at very top & dissolve base slightly into sand mist
			a *= smoothstep(0.0, 0.06, vy)
			a *= (1.0 - smoothstep(0.92, 1.0, vy) * 0.22)
			if a <= 0.02:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Mild despill toward coral rim so no cyan halo clings to outer outlines
			var r_c: float = c.r
			var g_c: float = c.g
			var b_c: float = c.b
			if a < 0.72 and b_c > r_c * 1.25:
				b_c = lerpf(b_c, r_c * 0.9, 0.45)
			out.set_pixel(x, y, Color(r_c, g_c, b_c, a))
	return out


func _build_sand_tile(src: Image, sw: int, sh: int) -> Image:
	var ow: int = 512
	var oh: int = 512
	# Sample pure golden sunlit sand strip (y = 77%..98%, avoiding reef bottom edge)
	var sy0: int = int(float(sh) * 0.78)
	var sy1: int = int(float(sh) * 0.98)
	var crop := src.get_region(Rect2i(int(float(sw) * 0.18), sy0, int(float(sw) * 0.64), sy1 - sy0))
	crop.resize(ow, oh, Image.INTERPOLATE_LANCZOS)

	# Compute average warm sand color to soften overly harsh baked caustic lines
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
			# Pull bright white caustic peaks gently down toward warm golden sand while preserving ripples
			var k: float = smoothstep(0.68, 0.96, luma) * 0.58 + 0.16
			var sc: Color = c.lerp(avg, k)
			softened.set_pixel(x, y, Color(sc.r, sc.g, sc.b, 1.0))

	# Make seamlessly tileable via half-offset cosine cross-fade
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


func _build_fg_coral(mid_img: Image) -> Image:
	var ow: int = 512
	var oh: int = 420
	var mw: int = mid_img.get_width()
	var mh: int = mid_img.get_height()
	var crop := mid_img.get_region(Rect2i(0, int(float(mh) * 0.08), int(float(mw) * 0.34), int(float(mh) * 0.92)))
	crop.resize(ow, oh, Image.INTERPOLATE_LANCZOS)

	# Shade into rich backlit deep-teal foreground silhouette with subtle rim light
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var dark_col := Color(0.025, 0.10, 0.18, 1.0)
	var rim_col := Color(0.16, 0.56, 0.68, 1.0)
	for y in range(oh):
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
			var shade: Color = dark_col.lerp(rim_col, clampf(edge_rim * 0.65 + luma * 0.22, 0.0, 0.72))
			out.set_pixel(x, y, Color(shade.r, shade.g, shade.b, c.a * 0.92))

	# 2-pass separable box blur (radius=3) for authentic Depth-of-Field foreground softness
	return _box_blur_rgba(out, 3)


func _box_blur_rgba(src: Image, r: int) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var tmp := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var denom: float = float(r * 2 + 1)
	# Horizontal pass (premultiplied alpha so edges stay dark/clean!)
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
	# Vertical pass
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


func _set_aa_dot(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color, rot: float = 0.0) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var pad: float = maxf(rx, ry) + 2.0
	var x0: int = clampi(int(cx - pad), 0, w - 1)
	var x1: int = clampi(int(cx + pad), 0, w - 1)
	var y0: int = clampi(int(cy - pad), 0, h - 1)
	var y1: int = clampi(int(cy + pad), 0, h - 1)
	var cs: float = cos(-rot)
	var sn: float = sin(-rot)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var lx: float = (dx * cs - dy * sn) / maxf(rx, 0.5)
			var ly: float = (dx * sn + dy * cs) / maxf(ry, 0.5)
			var d: float = sqrt(lx * lx + ly * ly)
			if d >= 1.06:
				continue
			var cov: float = clampf((1.06 - d) * 8.0, 0.0, 1.0) * col.a
			var dst: Color = img.get_pixel(x, y)
			var na: float = cov + dst.a * (1.0 - cov)
			if na <= 0.001:
				continue
			var nr: float = (col.r * cov + dst.r * dst.a * (1.0 - cov)) / na
			var ng: float = (col.g * cov + dst.g * dst.a * (1.0 - cov)) / na
			var nb: float = (col.b * cov + dst.b * dst.a * (1.0 - cov)) / na
			img.set_pixel(x, y, Color(nr, ng, nb, na))


func _build_kelp_sprite() -> Image:
	var img := Image.create(192, 384, false, Image.FORMAT_RGBA8)
	var fronds: Array = [
		{"bx": 92.0, "h": 320.0, "amp": 22.0, "ph": 0.2, "scale": 1.0, "dark": false},
		{"bx": 68.0, "h": 270.0, "amp": -18.0, "ph": 1.4, "scale": 0.86, "dark": true},
		{"bx": 118.0, "h": 250.0, "amp": 20.0, "ph": 2.3, "scale": 0.84, "dark": true},
		{"bx": 98.0, "h": 210.0, "amp": -14.0, "ph": 0.9, "scale": 0.72, "dark": false},
	]
	for fr in fronds:
		var bx: float = float(fr["bx"])
		var fh: float = float(fr["h"])
		var amp: float = float(fr["amp"])
		var ph: float = float(fr["ph"])
		var sc: float = float(fr["scale"])
		var is_dark: bool = bool(fr["dark"])
		var stem_col: Color = Color("#0c4a46") if is_dark else Color("#0f766e")
		var leaf_col: Color = Color("#0f766e") if is_dark else Color("#16a34a")
		var rim_col: Color = Color("#2dd4bf") if is_dark else Color("#86efac")
		var out_col := Color("#042228")

		# Leaf blades along gracefully curving spine
		for i in range(4, 30):
			var t: float = float(i) / 30.0
			var cx: float = bx + sin(t * 4.4 + ph) * amp * pow(t, 0.8)
			var cy: float = 372.0 - t * fh
			var side: float = 1.0 if i % 2 == 0 else -1.0
			var llen: float = (34.0 - t * 14.0) * sc
			var lwid: float = (13.5 - t * 4.8) * sc
			var ang: float = side * -0.58 + sin(t * 3.0 + ph) * 0.16
			var lx: float = cx + cos(ang) * llen * side * 0.68
			var ly: float = cy - sin(absf(ang)) * llen * 0.42
			_set_aa_dot(img, lx, ly, llen * 0.68, lwid * 0.62, out_col, ang * side)
			_set_aa_dot(img, lx, ly, llen * 0.58, lwid * 0.50, leaf_col, ang * side)
			_set_aa_dot(img, lx, ly - 1.8, llen * 0.40, lwid * 0.24, Color(rim_col.r, rim_col.g, rim_col.b, 0.72), ang * side)
		# Tapered stem ribbon
		for s in range(60):
			var t: float = float(s) / 59.0
			var sx: float = bx + sin(t * 4.4 + ph) * amp * pow(t, 0.8)
			var sy: float = 372.0 - t * fh
			var sr: float = lerpf(6.5, 2.2, t) * sc
			_set_aa_dot(img, sx, sy, sr + 1.8, sr + 1.8, out_col)
			_set_aa_dot(img, sx, sy, sr, sr, stem_col)
			_set_aa_dot(img, sx - sr * 0.25, sy, sr * 0.42, sr * 0.42, Color(rim_col.r, rim_col.g, rim_col.b, 0.45))
	return img


func _build_manta_sprite() -> Image:
	var img := Image.create(384, 192, false, Image.FORMAT_RGBA8)
	var body_dark := Color(0.06, 0.24, 0.36, 0.94)
	var body_mid := Color(0.11, 0.38, 0.52, 0.94)
	var belly_hi := Color(0.46, 0.82, 0.90, 0.85)
	var spot_col := Color(0.62, 0.92, 0.96, 0.38)

	# Long trailing whip tail
	for i in range(70):
		var t: float = float(i) / 69.0
		var tx: float = lerpf(185.0, 22.0, t)
		var ty: float = 96.0 + sin(t * 5.2) * (10.0 * t)
		var tr: float = lerpf(6.0, 1.2, t)
		_set_aa_dot(img, tx, ty, tr, tr * 0.85, body_dark)

	# Sculpted upper & lower gliding wing arches (3/4 underwater side profile)
	for i in range(90):
		var t: float = float(i) / 89.0
		# Upper sweeping wing
		var ux: float = lerpf(230.0, 118.0, t)
		var uy: float = lerpf(90.0, 22.0, pow(t, 0.82)) + sin(t * PI) * -8.0
		var urx: float = lerpf(56.0, 8.0, pow(t, 0.88))
		var ury: float = lerpf(22.0, 6.0, t)
		_set_aa_dot(img, ux, uy, urx, ury, body_dark, -0.32)
		_set_aa_dot(img, ux + 6.0, uy + 3.0, urx * 0.78, ury * 0.72, body_mid, -0.32)
		# Lower wing slightly darker / perspective-foreshortened
		var lx: float = lerpf(228.0, 152.0, t)
		var ly: float = lerpf(104.0, 162.0, pow(t, 0.85))
		var lrx: float = lerpf(52.0, 7.0, pow(t, 0.9))
		var lry: float = lerpf(20.0, 5.0, t)
		_set_aa_dot(img, lx, ly, lrx, lry, belly_hi if t < 0.45 else body_mid, 0.36)

	# Graceful body core & sunlit cyan-teal belly highlight
	_set_aa_dot(img, 240.0, 96.0, 92.0, 34.0, body_dark, 0.04)
	_set_aa_dot(img, 244.0, 92.0, 82.0, 26.0, body_mid, 0.04)
	_set_aa_dot(img, 248.0, 108.0, 68.0, 16.0, belly_hi, 0.06)
	# Twin curved cephalic head fins leading right
	_set_aa_dot(img, 332.0, 84.0, 26.0, 7.5, body_mid, -0.18)
	_set_aa_dot(img, 330.0, 106.0, 24.0, 6.5, belly_hi, 0.22)
	# Faint dappled dorsal markings
	for sp in [Vector2(218, 72), Vector2(192, 60), Vector2(246, 78), Vector2(204, 86), Vector2(174, 48)]:
		_set_aa_dot(img, sp.x, sp.y, 7.0, 4.2, spot_col, -0.25)
	return img


func _build_fish_sprite() -> Image:
	var img := Image.create(128, 96, false, Image.FORMAT_RGBA8)
	var out_col := Color("#13202c")
	var gold := Color("#f59e0b")
	var bright := Color("#fef08a")
	var deep := Color("#c2410c")
	var stripe := Color("#f8fafc")

	# Scanline-rasterized sleek tropical butterflyfish/angelfish silhouette (pointed snout right, forked tail left)
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y in range(h):
		var dy: float = (float(y) - 48.0) / 36.0
		for x in range(w):
			var nx: float = (float(x) - 68.0) / 48.0 # -1.4..+1.25
			# Body + pointed nose + sweeping curved dorsal/anal profile
			var inside_body: bool = false
			var is_fin: bool = false
			var dist_edge: float = 999.0

			if nx >= -0.78 and nx <= 0.92:
				var u: float = (nx + 0.78) / 1.70 # 0=tail base, 1=snout
				var half_h: float = 0.62 * sin(pow(clampf(u, 0.0, 1.0), 0.72) * PI) + (0.04 if u > 0.8 else 0.0)
				if u > 0.75:
					half_h *= (1.0 - (u - 0.75) * 0.45)
				var d: float = absf(dy) - half_h
				if d < dist_edge:
					dist_edge = d
				if d <= 0.0:
					inside_body = true

			# Forked swallowtail fin (left side: x = 14..40)
			if nx >= -1.16 and nx <= -0.58:
				var tu: float = (-0.58 - nx) / 0.58 # 0=base, 1=tip
				var outer_h: float = lerpf(0.14, 0.58, tu)
				var notch_h: float = lerpf(0.0, 0.24, maxf(0.0, tu - 0.18) / 0.82)
				var d_tail: float = maxf(absf(dy) - outer_h, notch_h - absf(dy))
				if d_tail < dist_edge:
					dist_edge = d_tail
				if d_tail <= 0.0 and not inside_body:
					is_fin = true

			# Sweeping curved dorsal fin sweeping back
			if nx >= -0.52 and nx <= 0.46 and dy < -0.18:
				var du: float = (nx + 0.52) / 0.98
				var top_fin: float = -0.52 - 0.34 * sin(pow(clampf(1.0 - du, 0.0, 1.0), 0.65) * PI)
				var d_dors: float = top_fin - dy
				if d_dors < dist_edge and not inside_body:
					dist_edge = d_dors
				if d_dors <= 0.0 and dy < -0.25 and not inside_body:
					is_fin = true

			# Sweeping anal fin underneath
			if nx >= -0.48 and nx <= 0.32 and dy > 0.18:
				var au: float = (nx + 0.48) / 0.80
				var bot_fin: float = 0.48 + 0.28 * sin(pow(clampf(1.0 - au, 0.0, 1.0), 0.7) * PI)
				var d_anal: float = dy - bot_fin
				if d_anal < dist_edge and not inside_body:
					dist_edge = d_anal
				if d_anal <= 0.0 and dy > 0.25 and not inside_body:
					is_fin = true

			if not inside_body and not is_fin:
				continue
			var aa: float = clampf((-dist_edge) * 18.0, 0.0, 1.0)
			var col: Color
			if dist_edge > -0.065:
				col = out_col
			elif is_fin:
				var ft: float = clampf(absf(dy), 0.0, 1.0)
				col = gold.lerp(deep, ft * 0.55)
				col.a = 0.90
			else:
				var shade_y: float = clampf((dy + 0.6) / 1.2, 0.0, 1.0)
				col = bright.lerp(gold, smoothstep(0.10, 0.65, shade_y)).lerp(deep, smoothstep(0.70, 1.0, shade_y) * 0.6)
				# Curved tropical white stripes angled softly backward
				var st1: float = absf((nx - 0.18) + dy * 0.14)
				var st2: float = absf((nx + 0.22) + dy * 0.18)
				if st1 < 0.095 or st2 < 0.085:
					var sk: float = smoothstep(0.095, 0.055, minf(st1, st2))
					col = col.lerp(stripe, sk * 0.92)
				# Crisp dark accent band near eye
				if absf((nx - 0.54) + dy * 0.10) < 0.065:
					col = col.lerp(Color("#1e293b"), 0.75)
			col.a *= aa
			img.set_pixel(x, y, col)

	# Glossy eye with specular highlight
	_set_aa_dot(img, 93.0, 44.0, 4.8, 4.8, Color.WHITE)
	_set_aa_dot(img, 94.2, 44.0, 2.7, 2.7, Color("#0f172a"))
	_set_aa_dot(img, 95.0, 42.6, 1.1, 1.1, Color.WHITE)
	return img


func _save_contact_sheet(imgs: Array) -> void:
	var cw: int = 320
	var ch: int = 180
	var sheet := Image.create(cw * 4, ch * 2, false, Image.FORMAT_RGBA8)
	# Subtle dark ocean checkerboard so alpha transparency is unmistakably visible
	for y in range(ch * 2):
		for x in range(cw * 4):
			var chk: bool = ((x / 16) + (y / 16)) % 2 == 0
			sheet.set_pixel(x, y, Color("#0d2233") if chk else Color("#15324a"))
	for i in range(imgs.size()):
		var img: Image = imgs[i].duplicate()
		var sc: float = minf(float(cw - 8) / float(img.get_width()), float(ch - 8) / float(img.get_height()))
		var tw: int = maxi(1, int(roundf(float(img.get_width()) * sc)))
		var th: int = maxi(1, int(roundf(float(img.get_height()) * sc)))
		img.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		var ox: int = (i % 4) * cw + (cw - tw) / 2
		var oy: int = (i / 4) * ch + (ch - th) / 2
		sheet.blend_rect(img, Rect2i(0, 0, tw, th), Vector2i(ox, oy))
	sheet.save_png(SHEET_PATH)
	print("CONTACT_SHEET_SAVED=" + SHEET_PATH)
