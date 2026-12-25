extends SceneTree
## High-detail procedural cel-shaded painter for the Sunken Galleon Hold Breach Arena:
## - res://assets/bg_sunken_galleon.jpg (1376x768)
## - res://assets/props/wall_sunken_galleon.png (320x640, transparent alpha)
## - res://assets/stages/sunken_galleon/fg_frame.png (512x420, DoF corner silhouette)

const OUT_BG: String = "res://assets/bg_sunken_galleon.jpg"
const OUT_WALL: String = "res://assets/props/wall_sunken_galleon.png"
const OUT_FG_DIR: String = "res://assets/stages/sunken_galleon/"
const OUT_FG: String = "res://assets/stages/sunken_galleon/fg_frame.png"

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_FG_DIR))
	var bg_img: Image = _build_galleon_bg()
	bg_img.save_jpg(ProjectSettings.globalize_path(OUT_BG), 0.90)
	print("SAVED " + OUT_BG)

	var wall_img: Image = _build_bulkhead_wall()
	wall_img.save_png(ProjectSettings.globalize_path(OUT_WALL))
	print("SAVED " + OUT_WALL)

	var fg_img: Image = _build_fg_frame(bg_img)
	fg_img.save_png(ProjectSettings.globalize_path(OUT_FG))
	print("SAVED " + OUT_FG)
	print("SUNKEN_GALLEON_ASSETS_BUILT_OK")
	quit(0)


func _hash(x: float, y: float) -> float:
	var s: float = sin(x * 127.1 + y * 311.7) * 43758.5453123
	return s - floor(s)


func _vnoise(x: float, y: float) -> float:
	var ix: float = floor(x)
	var iy: float = floor(y)
	var fx: float = x - ix
	var fy: float = y - iy
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash(ix, iy)
	var b: float = _hash(ix + 1.0, iy)
	var c: float = _hash(ix, iy + 1.0)
	var d: float = _hash(ix + 1.0, iy + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


func _blend(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var a: float = clampf(col.a, 0.0, 1.0)
	if a <= 0.002:
		return
	var dst: Color = img.get_pixel(x, y)
	var na: float = a + dst.a * (1.0 - a)
	if na <= 0.001:
		return
	img.set_pixel(x, y, Color(
		(col.r * a + dst.r * dst.a * (1.0 - a)) / na,
		(col.g * a + dst.g * dst.a * (1.0 - a)) / na,
		(col.b * a + dst.b * dst.a * (1.0 - a)) / na,
		na
	))


func _rect_fill(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	var sx: int = clampi(x0, 0, img.get_width() - 1)
	var ex: int = clampi(x0 + w, 0, img.get_width())
	var sy: int = clampi(y0, 0, img.get_height() - 1)
	var ey: int = clampi(y0 + h, 0, img.get_height())
	for y in range(sy, ey):
		for x in range(sx, ex):
			_blend(img, x, y, col)


func _disc(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color, soft: float = 0.25) -> void:
	var x0: int = clampi(int(cx - rx - 2.0), 0, img.get_width() - 1)
	var x1: int = clampi(int(cx + rx + 2.0), 0, img.get_width() - 1)
	var y0: int = clampi(int(cy - ry - 2.0), 0, img.get_height() - 1)
	var y1: int = clampi(int(cy + ry + 2.0), 0, img.get_height() - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx: float = (float(x) - cx) / maxf(rx, 0.5)
			var ny: float = (float(y) - cy) / maxf(ry, 0.5)
			var d: float = sqrt(nx * nx + ny * ny)
			if d >= 1.0:
				continue
			var cov: float = clampf((1.0 - d) / maxf(soft, 0.05), 0.0, 1.0)
			_blend(img, x, y, Color(col.r, col.g, col.b, col.a * cov))


func _thick_line(img: Image, p0: Vector2, p1: Vector2, rad: float, col: Color) -> void:
	var dist: float = p0.distance_to(p1)
	var steps: int = maxi(1, int(dist / maxf(1.0, rad * 0.45)))
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var p: Vector2 = p0.lerp(p1, t)
		_disc(img, p.x, p.y, rad, rad, col, 0.35)


func _build_galleon_bg() -> Image:
	var w: int = 1376
	var h: int = 768
	var hy: int = int(float(h) * 0.765) # 587
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)

	# 1. Back hold timber wall + deep underwater teal atmosphere
	for y in range(hy):
		var vy: float = float(y) / float(hy)
		var plank_row: float = fposmod(float(y), 46.0)
		var is_seam: float = 1.0 - smoothstep(0.0, 3.0, minf(plank_row, 46.0 - plank_row))
		var row_id: float = floor(float(y) / 46.0)
		for x in range(w):
			var ux: float = float(x) / float(w)
			var dist_c: float = absf(ux - 0.5) * 2.0
			var grain: float = _vnoise(float(x) * 0.015 + row_id * 3.1, float(y) * 0.14)
			var vjoint: float = fposmod(float(x) + row_id * 137.0, 290.0)
			var is_vj: float = 1.0 - smoothstep(0.0, 2.5, minf(vjoint, 290.0 - vjoint))
			var seam: float = maxf(is_seam * 0.92, is_vj * 0.75)

			var wood := Color(0.14, 0.095, 0.065, 1.0).lerp(Color(0.24, 0.16, 0.10, 1.0), grain)
			var water_haze := Color(0.04, 0.24, 0.31, 1.0).lerp(Color(0.08, 0.42, 0.48, 1.0), clampf((1.0 - vy) * 0.85 + (1.0 - dist_c) * 0.35, 0.0, 1.0))
			var col: Color = wood.lerp(water_haze, clampf(0.46 + (1.0 - dist_c) * 0.26 - vy * 0.12, 0.18, 0.78))
			col = col.lerp(Color(0.03, 0.02, 0.015, 1.0), seam * 0.72)

			# Overhead shattered ceiling breach light flood
			var breach_dx: float = (ux - 0.5) * 2.2
			var breach_glow: float = exp(-breach_dx * breach_dx * 2.2) * exp(-vy * 2.1)
			col = col.lerp(Color(0.42, 0.94, 0.88, 1.0), clampf(breach_glow * 0.75, 0.0, 0.75))

			# Crisp straight shadow at base of wall right before deck floor
			var base_ao: float = smoothstep(0.90, 1.0, vy) * 0.45
			col *= (1.0 - base_ao)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))

	# 2. Portholes along back mid-wall (cyan moonlight ocean peering through)
	for px_f in [0.24, 0.37, 0.63, 0.76]:
		var pcx: float = float(w) * px_f
		var pcy: float = 290.0
		_disc(img, pcx, pcy, 44.0, 44.0, Color(0.06, 0.05, 0.04, 1.0), 0.12)
		_disc(img, pcx, pcy, 36.0, 36.0, Color(0.18, 0.15, 0.11, 1.0), 0.12)
		_disc(img, pcx, pcy, 29.0, 29.0, Color(0.10, 0.56, 0.66, 1.0), 0.16)
		_disc(img, pcx - 4.0, pcy - 7.0, 18.0, 14.0, Color(0.46, 0.95, 0.96, 0.62), 0.55)
		for ri in range(8):
			var ang: float = float(ri) * (TAU / 8.0)
			_disc(img, pcx + cos(ang) * 33.0, pcy + sin(ang) * 33.0, 3.5, 3.5, Color(0.32, 0.25, 0.18, 1.0), 0.25)

	# 3. Recessed curved dark-oak back hull ribs (creating authentic galleon ribcage architecture)
	var rib_xs: Array = [0.09, 0.19, 0.31, 0.69, 0.81, 0.91]
	for rf in rib_xs:
		var rx_base: float = float(w) * float(rf)
		var side: float = -1.0 if float(rf) < 0.5 else 1.0
		var rib_w: float = 28.0 if absf(float(rf) - 0.5) < 0.25 else 38.0
		for y in range(0, hy):
			var vy: float = float(y) / float(hy)
			var arch: float = -side * pow(1.0 - vy, 1.8) * (95.0 if absf(float(rf) - 0.5) > 0.30 else 48.0)
			var cx: float = rx_base + arch
			var x0: int = clampi(int(cx - rib_w), 0, w - 1)
			var x1: int = clampi(int(cx + rib_w), 0, w - 1)
			for x in range(x0, x1 + 1):
				var u: float = (float(x) - (cx - rib_w)) / maxf(1.0, rib_w * 2.0)
				var edge: float = minf(u, 1.0 - u)
				var g: float = _vnoise(float(x) * 0.04, float(y) * 0.08)
				var shade: Color = Color(0.11, 0.075, 0.045, 1.0).lerp(Color(0.24, 0.16, 0.095, 1.0), g * 0.7 + sin(u * PI) * 0.35)
				if edge < 0.08:
					shade = Color(0.03, 0.02, 0.015, 1.0)
				elif (side < 0.0 and u > 0.80) or (side > 0.0 and u < 0.20):
					shade = shade.lerp(Color(0.32, 0.82, 0.78, 1.0), 0.34)
				_blend(img, x, y, shade)

	# 4. Upper deck shattered timber breach & glowing ocean opening
	for x in range(w):
		var ux: float = float(x) / float(w)
		var dc: float = absf(ux - 0.5)
		var jagged: float = sin(float(x) * 0.045) * 14.0 + cos(float(x) * 0.11) * 8.0
		var beam_y: float = 112.0 + smoothstep(0.08, 0.36, dc) * 32.0 + jagged * (1.0 - smoothstep(0.18, 0.32, dc))
		if dc < 0.24:
			# Open ocean skylight through shattered deck hole
			for y in range(0, int(clampf(beam_y, 20.0, 180.0))):
				var wy: float = float(y) / maxf(1.0, beam_y)
				var sky_c: Color = Color(0.56, 0.99, 0.96, 1.0).lerp(Color(0.10, 0.52, 0.60, 1.0), wy * 0.88)
				_blend(img, x, y, Color(sky_c.r, sky_c.g, sky_c.b, 0.92 - wy * 0.28))
		else:
			# Heavy dark ceiling oak decking on left & right wings
			for y in range(0, int(clampf(beam_y, 40.0, 190.0))):
				var g: float = _vnoise(float(x) * 0.03, float(y) * 0.09)
				var col_c: Color = Color(0.07, 0.05, 0.035, 1.0).lerp(Color(0.15, 0.10, 0.06, 1.0), g)
				if y > int(beam_y) - 6:
					col_c = Color(0.025, 0.02, 0.015, 1.0)
				_blend(img, x, y, col_c)

	# 5. Volumetric golden-turquoise sunbeams pouring down through the deck breach
	for y in range(0, h):
		var vy: float = float(y) / float(h)
		for x in range(w):
			var ux: float = float(x) / float(w)
			var spread: float = 0.14 + vy * 0.36
			var dist_r: float = absf(ux - 0.5) / spread
			if dist_r > 1.2:
				continue
			var rays: float = pow(maxf(0.0, sin((ux - 0.5) * 34.0 / (0.6 + vy * 0.9))), 2.8) * 0.65 + 0.35
			var env: float = (1.0 - smoothstep(0.15, 1.15, dist_r)) * (1.0 - smoothstep(0.55, 1.0, vy))
			var alpha: float = rays * env * 0.22
			_blend(img, x, y, Color(0.68, 0.99, 0.92, alpha))

	# 6. Rusted iron anchor chains hanging down flanks
	for ch_x in [0.15, 0.85]:
		var cx: float = float(w) * float(ch_x)
		for ci in range(18):
			var cy: float = 110.0 + float(ci) * 26.0
			var ox: float = sin(float(ci) * 0.45) * 4.0
			_disc(img, cx + ox, cy, 8.0, 14.0, Color(0.08, 0.08, 0.09, 0.92), 0.2)
			_disc(img, cx + ox, cy, 4.0, 9.0, Color(0.28, 0.22, 0.16, 0.72), 0.3)

	# 7. Overflowing pirate treasure chests tucked cleanly at outer left & right back walls
	for chest_spec in [
		{"x": 225, "flip": false},
		{"x": 1150, "flip": true},
	]:
		_draw_treasure_chest(img, int(chest_spec["x"]), hy - 4)

	# 8. Warm glowing brass ghost lanterns mounted along left & right ribs
	for lpos in [
		Vector2(260.0, 228.0),
		Vector2(425.0, 210.0),
		Vector2(951.0, 210.0),
		Vector2(1116.0, 228.0),
	]:
		_draw_lantern(img, lpos)

	# 9. Straight-on 2D fighting-game weathered wooden plank deck floor (y = hy..h, razor sharp!)
	for y in range(hy, h):
		var vy: float = float(y - hy) / maxf(1.0, float(h - hy))
		# Subtle perspective plank height growth toward bottom edge
		var row_coord: float = pow(vy, 0.78) * 7.5
		var row_f: float = fposmod(row_coord, 1.0)
		var row_id: float = floor(row_coord)
		var is_hseam: float = 1.0 - smoothstep(0.0, 0.085, minf(row_f, 1.0 - row_f))
		for x in range(w):
			var ux: float = float(x) / float(w)
			# Mild perspective convergence of vertical plank butt joints
			var px_persp: float = (ux - 0.5) / lerpf(0.76, 1.0, vy) + 0.5
			var vjoint: float = fposmod(px_persp * 6.0 + row_id * 0.63, 1.0)
			var is_vseam: float = 1.0 - smoothstep(0.0, 0.025, minf(vjoint, 1.0 - vjoint))
			var grain: float = _vnoise(px_persp * 32.0 + row_id * 4.7, vy * 9.0 + row_id * 11.3)
			var plank_var: float = _hash(row_id, floor(px_persp * 6.0 + row_id * 0.63))
			var plank_base: Color = Color(0.24, 0.165, 0.105, 1.0).lerp(Color(0.38, 0.27, 0.165, 1.0), grain * 0.65 + plank_var * 0.35)
			# Sunlit turquoise-gold pool glowing across center deck from breach above
			var center_pool: float = exp(-pow((ux - 0.5) * 2.1, 2.0)) * (0.45 + 0.55 * (1.0 - vy * 0.55))
			plank_base = plank_base.lerp(Color(0.46, 0.68, 0.58, 1.0), center_pool * 0.34)
			var seam: float = maxf(is_hseam, is_vseam * 0.85)
			plank_base = plank_base.lerp(Color(0.05, 0.035, 0.025, 1.0), seam * 0.85)
			# Subtle wet specular gleam along plank centers
			var wet: float = smoothstep(0.62, 0.90, _vnoise(px_persp * 14.0, vy * 18.0)) * center_pool * 0.14
			plank_base = plank_base.lerp(Color(0.76, 0.96, 0.88, 1.0), wet)
			# Subtle horizon contact bevel line right at y = hy
			if y - hy < 4:
				plank_base = plank_base.lerp(Color(0.04, 0.03, 0.02, 1.0), (1.0 - float(y - hy) / 4.0) * 0.72)
			# Nail rivets near vertical plank seams
			if is_vseam > 0.02 and (row_f > 0.22 and row_f < 0.32 or row_f > 0.68 and row_f < 0.78):
				plank_base = plank_base.darkened(0.18)
			img.set_pixel(x, y, Color(plank_base.r, plank_base.g, plank_base.b, 1.0))

	# 10. Crisp scattered gold coins glinting near the treasure chests
	for ci in range(28):
		var side_c: int = 225 if ci < 14 else 1150
		var gx: float = float(side_c) + (_hash(float(ci), 1.3) - 0.5) * 145.0
		var gy: float = float(hy) + 6.0 + _hash(float(ci), 4.7) * 32.0
		_disc(img, gx, gy, 5.5, 3.2, Color(0.98, 0.82, 0.24, 0.96), 0.22)
		_disc(img, gx - 1.0, gy - 0.8, 2.2, 1.2, Color(1.0, 0.97, 0.76, 0.90), 0.30)

	return img


func _draw_treasure_chest(img: Image, cx: int, base_y: int) -> void:
	# Soft grounding shadow
	_disc(img, float(cx), float(base_y + 4), 76.0, 14.0, Color(0.02, 0.015, 0.01, 0.55), 0.6)
	# Glowing gold mound spilling out of open lid
	_disc(img, float(cx), float(base_y - 62), 54.0, 26.0, Color(0.98, 0.82, 0.22, 0.96), 0.25)
	_disc(img, float(cx), float(base_y - 68), 46.0, 18.0, Color(1.0, 0.94, 0.52, 0.85), 0.40)
	# Open curved chest lid behind gold
	_rect_fill(img, cx - 58, base_y - 98, 116, 40, Color(0.18, 0.11, 0.06, 1.0))
	_rect_fill(img, cx - 54, base_y - 94, 108, 32, Color(0.32, 0.20, 0.11, 1.0))
	# Chest body
	_rect_fill(img, cx - 60, base_y - 58, 120, 58, Color(0.05, 0.035, 0.02, 1.0))
	_rect_fill(img, cx - 56, base_y - 54, 112, 50, Color(0.36, 0.22, 0.12, 1.0))
	# Brass iron straps & lockplate
	_rect_fill(img, cx - 42, base_y - 58, 12, 58, Color(0.76, 0.58, 0.24, 1.0))
	_rect_fill(img, cx + 30, base_y - 58, 12, 58, Color(0.76, 0.58, 0.24, 1.0))
	_rect_fill(img, cx - 12, base_y - 44, 24, 24, Color(0.88, 0.70, 0.28, 1.0))
	_disc(img, float(cx), float(base_y - 32), 4.0, 5.0, Color(0.10, 0.07, 0.04, 1.0), 0.2)


func _draw_lantern(img: Image, pos: Vector2) -> void:
	# Soft warm golden halo + faint turquoise outer rim
	_disc(img, pos.x, pos.y + 8.0, 72.0, 72.0, Color(0.98, 0.74, 0.24, 0.24), 0.85)
	_disc(img, pos.x, pos.y + 8.0, 38.0, 38.0, Color(1.0, 0.88, 0.48, 0.45), 0.75)
	# Chain stub & iron cap
	_thick_line(img, pos + Vector2(0, -34), pos + Vector2(0, -14), 3.0, Color(0.10, 0.09, 0.08, 1.0))
	_rect_fill(img, int(pos.x - 14), int(pos.y - 14), 28, 8, Color(0.24, 0.18, 0.12, 1.0))
	# Glowing lantern glass
	_rect_fill(img, int(pos.x - 11), int(pos.y - 6), 22, 26, Color(1.0, 0.90, 0.54, 0.98))
	_disc(img, pos.x, pos.y + 7.0, 8.0, 10.0, Color(1.0, 0.98, 0.86, 0.95), 0.5)
	_rect_fill(img, int(pos.x - 14), int(pos.y + 20), 28, 7, Color(0.24, 0.18, 0.12, 1.0))


func _build_bulkhead_wall() -> Image:
	var w: int = 320
	var h: int = 640
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var x0: int = 58
	var x1: int = 262

	for y in range(18, h - 10):
		var vy: float = float(y) / float(h)
		for x in range(x0, x1):
			var u: float = float(x - x0) / float(x1 - x0)
			# Vertical dark-oak ship timbers
			var plank_u: float = fposmod(u * 4.0, 1.0)
			var is_seam: float = 1.0 - smoothstep(0.0, 0.075, minf(plank_u, 1.0 - plank_u))
			var grain: float = _vnoise(u * 18.0, vy * 24.0)
			var wood := Color(0.16, 0.105, 0.068, 1.0).lerp(Color(0.30, 0.20, 0.125, 1.0), grain)
			wood = wood.lerp(Color(0.04, 0.028, 0.02, 1.0), is_seam * 0.88)
			# Warm lantern + turquoise rim light along inner edges
			var edge_l: float = 1.0 - smoothstep(0.0, 0.12, u)
			var edge_r: float = smoothstep(0.86, 1.0, u)
			wood = wood.lerp(Color(0.42, 0.90, 0.84, 1.0), edge_r * 0.34)
			wood = wood.lerp(Color(0.88, 0.72, 0.36, 1.0), edge_l * 0.22)
			# Heavy outer comic ink outline
			if x < x0 + 5 or x > x1 - 6 or y < 23 or y > h - 16:
				wood = Color(0.03, 0.025, 0.02, 1.0)
			img.set_pixel(x, y, Color(wood.r, wood.g, wood.b, 1.0))

	# Heavy bolted wrought-iron straps across bulkhead height
	for strap_y in [78, 224, 382, 536]:
		_rect_fill(img, x0 - 6, strap_y, (x1 - x0) + 12, 34, Color(0.04, 0.04, 0.05, 1.0))
		_rect_fill(img, x0 - 2, strap_y + 4, (x1 - x0) + 4, 26, Color(0.24, 0.26, 0.30, 1.0))
		_rect_fill(img, x0 - 2, strap_y + 4, (x1 - x0) + 4, 7, Color(0.44, 0.48, 0.52, 0.65))
		# Rusted rivets
		for rx in range(x0 + 22, x1 - 12, 42):
			_disc(img, float(rx), float(strap_y + 17), 6.5, 6.5, Color(0.08, 0.07, 0.06, 1.0), 0.2)
			_disc(img, float(rx) - 1.5, float(strap_y + 15.5), 4.0, 4.0, Color(0.56, 0.42, 0.28, 1.0), 0.3)

	# Heavy iron mooring ring mounted at center
	var rcx: float = 160.0
	var rcy: float = 318.0
	_disc(img, rcx, rcy - 18.0, 18.0, 18.0, Color(0.18, 0.19, 0.22, 1.0), 0.2)
	for ri in range(36):
		var a: float = float(ri) * (TAU / 36.0)
		_disc(img, rcx + cos(a) * 32.0, rcy + 12.0 + sin(a) * 32.0, 7.5, 7.5, Color(0.14, 0.15, 0.18, 1.0), 0.25)
		_disc(img, rcx + cos(a) * 32.0 - 1.0, rcy + 10.5 + sin(a) * 32.0, 3.5, 3.5, Color(0.48, 0.54, 0.58, 0.55), 0.35)

	# Barnacle clusters
	for bp in [Vector2(92, 148), Vector2(218, 294), Vector2(108, 466), Vector2(226, 488)]:
		for bi in range(4):
			var bo := Vector2((_hash(bp.x, float(bi)) - 0.5) * 26.0, (_hash(bp.y, float(bi)) - 0.5) * 20.0)
			_disc(img, bp.x + bo.x, bp.y + bo.y, 7.5, 6.0, Color(0.56, 0.62, 0.58, 0.92), 0.25)
			_disc(img, bp.x + bo.x, bp.y + bo.y, 3.2, 2.5, Color(0.14, 0.16, 0.15, 0.92), 0.35)
	return img


func _build_fg_frame(bg_img: Image) -> Image:
	var ow: int = 512
	var oh: int = 420
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var dark_col := Color(0.03, 0.025, 0.02, 1.0)
	var rim_col := Color(0.28, 0.52, 0.46, 1.0)
	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			# Curved corner timber silhouette framing bottom outer edges cleanly
			var curve: float = 0.55 + 0.42 * pow(1.0 - vy, 1.5)
			var mask: float = smoothstep(curve, curve - 0.20, ux) * smoothstep(0.0, 0.32, vy)
			if mask <= 0.01:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var bgc: Color = bg_img.get_pixel(clampi(int(ux * 300.0), 0, bg_img.get_width() - 1), clampi(int(vy * 540.0), 0, bg_img.get_height() - 1))
			var rim: float = smoothstep(curve - 0.20, curve - 0.04, ux) * 0.55
			var col: Color = dark_col.lerp(rim_col, clampf(rim + bgc.get_luminance() * 0.18, 0.0, 0.65))
			out.set_pixel(x, y, Color(col.r, col.g, col.b, mask * 0.90))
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
				var c: Color = src.get_pixel(clampi(x + dx, 0, w - 1), y)
				pr += c.r * c.a; pg += c.g * c.a; pb += c.b * c.a; pa += c.a
			pa /= denom
			if pa > 0.002:
				tmp.set_pixel(x, y, Color(pr / (pa * denom), pg / (pa * denom), pb / (pa * denom), pa))
	for y in range(h):
		for x in range(w):
			var pr: float = 0.0; var pg: float = 0.0; var pb: float = 0.0; var pa: float = 0.0
			for dy in range(-r, r + 1):
				var c: Color = tmp.get_pixel(x, clampi(y + dy, 0, h - 1))
				pr += c.r * c.a; pg += c.g * c.a; pb += c.b * c.a; pa += c.a
			pa /= denom
			if pa > 0.002:
				out.set_pixel(x, y, Color(pr / (pa * denom), pg / (pa * denom), pb / (pa * denom), pa))
	return out
