extends SceneTree
## Post-processes the hand-painted anime Ghost Captain's Shattered Stern artwork into
## engine-ready assets for StageId.SUNKEN_GALLEON:
## - res://assets/bg_sunken_galleon.jpg (1376x768 JPEG, level back deck ledge)
## - res://assets/props/wall_sunken_galleon.png (cropped left-flush RGBA PNG, height 640)
## - res://assets/stages/sunken_galleon/fg_frame.png (512x420 DoF corner framing silhouette)

const SRC_BG: String = "C:/Users/Ilann/.gemini/antigravity/brain/e98c906e-51e7-4c00-a763-8612a99b484b/ghost_captain_shattered_stern_stage_1798217687360.jpg"
const SRC_WALL: String = "C:/Users/Ilann/.gemini/antigravity/brain/e98c906e-51e7-4c00-a763-8612a99b484b/shipwreck_left_wall_pillar_clean_1798217712134.jpg"

const OUT_BG: String = "res://assets/bg_sunken_galleon.jpg"
const OUT_WALL: String = "res://assets/props/wall_sunken_galleon.png"
const OUT_FG_DIR: String = "res://assets/stages/sunken_galleon/"
const OUT_FG: String = "res://assets/stages/sunken_galleon/fg_frame.png"

const BG_W: int = 1376
const BG_H: int = 768
const WALL_TARGET_H: int = 640


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_FG_DIR))

	var bg_img := Image.new()
	var err_bg: int = bg_img.load(SRC_BG)
	if err_bg != OK:
		push_error("Failed to load SRC_BG: " + str(err_bg))
		quit(1)
		return
	print("SRC_BG size: ", bg_img.get_width(), "x", bg_img.get_height())
	if bg_img.get_width() != BG_W or bg_img.get_height() != BG_H:
		bg_img.resize(BG_W, BG_H, Image.INTERPOLATE_LANCZOS)
	bg_img.convert(Image.FORMAT_RGBA8)
	bg_img.save_jpg(ProjectSettings.globalize_path(OUT_BG), 0.90)
	print("SAVED " + OUT_BG + " (" + str(BG_W) + "x" + str(BG_H) + ")")

	_measure_deck_horizon(bg_img)
	_save_grid_overlay(bg_img)

	var wall_src := Image.new()
	var err_w: int = wall_src.load(SRC_WALL)
	if err_w != OK:
		push_error("Failed to load SRC_WALL: " + str(err_w))
		quit(1)
		return
	print("SRC_WALL size: ", wall_src.get_width(), "x", wall_src.get_height())
	var wall_out: Image = _extract_wall_alpha(wall_src)
	wall_out.save_png(ProjectSettings.globalize_path(OUT_WALL))
	print("SAVED " + OUT_WALL + " (" + str(wall_out.get_width()) + "x" + str(wall_out.get_height()) + ")")

	var fg_out: Image = _build_fg_frame(wall_out)
	fg_out.save_png(ProjectSettings.globalize_path(OUT_FG))
	print("SAVED " + OUT_FG + " (" + str(fg_out.get_width()) + "x" + str(fg_out.get_height()) + ")")
	print("SUNKEN_GALLEON_POSTPROCESS_OK")
	quit(0)


## Measures the strongest horizontal ledge row across the middle 60% of the deck edge.
func _measure_deck_horizon(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var y_start: int = int(float(h) * 0.68)
	var y_end: int = int(float(h) * 0.82)
	var x_start: int = int(float(w) * 0.12)
	var x_end: int = int(float(w) * 0.88)
	var best_y: int = y_start
	var best_grad: float = -1.0
	var top_rows: Array = []
	for y in range(y_start, y_end):
		var g_sum: float = 0.0
		for x in range(x_start, x_end, 4):
			var c0: Color = img.get_pixel(x, y - 1)
			var c1: Color = img.get_pixel(x, y + 1)
			var d: float = absf(c1.r - c0.r) + absf(c1.g - c0.g) + absf(c1.b - c0.b)
			g_sum += d
		var avg_g: float = g_sum / float((x_end - x_start) / 4)
		top_rows.append({"y": y, "g": avg_g})
		if avg_g > best_grad:
			best_grad = avg_g
			best_y = y
	top_rows.sort_custom(func(a, b): return float(a["g"]) > float(b["g"]))
	print("HORIZON_BEST y=", best_y, " v0=", snappedf(float(best_y) / float(h), 0.001), " grad=", snappedf(best_grad, 0.001))
	for i in range(mini(8, top_rows.size())):
		var ry: int = int(top_rows[i]["y"])
		print("  EDGE_CAND y=", ry, " v0=", snappedf(float(ry) / float(h), 0.001), " grad=", snappedf(float(top_rows[i]["g"]), 0.001))


## Saves a labeled coordinate grid image in scratch for pixel-accurate eye/horizon anchoring.
func _save_grid_overlay(bg_img: Image) -> void:
	var dbg: Image = bg_img.duplicate()
	var w: int = dbg.get_width()
	var h: int = dbg.get_height()
	for x in range(0, w, 100):
		for y in range(h):
			if y % 2 == 0:
				var c: Color = dbg.get_pixel(x, y)
				dbg.set_pixel(x, y, c.lerp(Color(1.0, 0.9, 0.2, 1.0), 0.45))
	for y in range(0, h, 100):
		for x in range(w):
			if x % 2 == 0:
				var c: Color = dbg.get_pixel(x, y)
				dbg.set_pixel(x, y, c.lerp(Color(1.0, 0.9, 0.2, 1.0), 0.45))
	# Highlight y=550..600 in cyan every 10px for exact ledge verification
	for y in range(540, 611, 10):
		var col := Color(1.0, 0.2, 0.8, 1.0) if y == 570 or y == 580 else Color(0.2, 1.0, 1.0, 1.0)
		for x in range(0, w):
			if (x / 6) % 2 == 0:
				dbg.set_pixel(x, y, col)
	dbg.save_png("C:/Users/Ilann/.gemini/antigravity/brain/e98c906e-51e7-4c00-a763-8612a99b484b/scratch/galleon_bg_grid.png")


## Extracts transparent RGBA pillar from solid white background via border flood-fill + anti-halo cleanup.
func _extract_wall_alpha(src: Image) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var img: Image = src.duplicate()
	img.convert(Image.FORMAT_RGBA8)

	# Flood-fill from right edge and top/bottom right corners to mark exterior white background
	var is_bg := PackedByteArray()
	is_bg.resize(w * h)
	var queue := PackedInt32Array()
	var push_px := func(px: int, py: int) -> void:
		var idx: int = py * w + px
		if is_bg[idx] != 0:
			return
		var c: Color = img.get_pixel(px, py)
		var mn: float = minf(c.r, minf(c.g, c.b))
		var mx: float = maxf(c.r, maxf(c.g, c.b))
		var sat: float = mx - mn
		if mn >= 0.88 and sat <= 0.10:
			is_bg[idx] = 1
			queue.append(idx)

	for y in range(h):
		push_px.call(w - 1, y)
	for x in range(w):
		push_px.call(x, 0)
		push_px.call(x, h - 1)

	var head: int = 0
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var px: int = idx % w
		var py: int = idx / w
		if px > 0:
			push_px.call(px - 1, py)
		if px + 1 < w:
			push_px.call(px + 1, py)
		if py > 0:
			push_px.call(px, py - 1)
		if py + 1 < h:
			push_px.call(px, py + 1)

	# Also clear pure white enclosed gaps strictly inside the right chain loop
	for y in range(h):
		for x in range(w):
			var c: Color = img.get_pixel(x, y)
			var mn: float = minf(c.r, minf(c.g, c.b))
			var mx: float = maxf(c.r, maxf(c.g, c.b))
			if is_bg[y * w + x] == 0 and mn >= 0.965 and (mx - mn) <= 0.04:
				# Exclude the bright center of the glowing spectral green lantern
				if not (c.g > c.r + 0.025 or c.b > c.r + 0.025):
					is_bg[y * w + x] = 1

	# Apply alpha and soft 1px white-fringe decontamination along boundary
	var max_x: int = 0
	for y in range(h):
		for x in range(w):
			var idx: int = y * w + x
			if is_bg[idx] != 0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var adj_bg: bool = false
			if x > 0 and is_bg[idx - 1] != 0: adj_bg = true
			elif x + 1 < w and is_bg[idx + 1] != 0: adj_bg = true
			elif y > 0 and is_bg[idx - w] != 0: adj_bg = true
			elif y + 1 < h and is_bg[idx + w] != 0: adj_bg = true
			var c: Color = img.get_pixel(x, y)
			if adj_bg:
				var lum: float = (c.r + c.g + c.b) / 3.0
				if lum > 0.72 and (maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))) < 0.14:
					var na: float = clampf((0.92 - lum) / 0.22, 0.0, 1.0)
					img.set_pixel(x, y, Color(c.r * 0.45, c.g * 0.45, c.b * 0.45, na))
			if img.get_pixel(x, y).a > 0.15 and x > max_x:
				max_x = x

	var crop_w: int = clampi(max_x + 14, 128, w)
	var cropped: Image = img.get_region(Rect2i(0, 0, crop_w, h))
	var scale: float = float(WALL_TARGET_H) / float(h)
	var out_w: int = maxi(128, int(round(float(crop_w) * scale)))
	cropped.resize(out_w, WALL_TARGET_H, Image.INTERPOLATE_LANCZOS)
	return cropped


## Builds a soft blurred DoF outer-corner framing silhouette matching kraken_throne/fg_frame.png.
func _build_fg_frame(wall_img: Image) -> Image:
	var ow: int = 512
	var oh: int = 420
	var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
	var ww: int = wall_img.get_width()
	var wh: int = wall_img.get_height()
	var dark_hull := Color(0.020, 0.036, 0.042, 1.0)
	var teal_rim := Color(0.16, 0.46, 0.40, 1.0)

	for y in range(oh):
		var vy: float = float(y) / float(oh - 1)
		var top_fade: float = smoothstep(0.0, 0.28, vy)
		for x in range(ow):
			var ux: float = float(x) / float(ow - 1)
			var right_fade: float = smoothstep(0.94, 0.56, ux)
			var src_x: int = clampi(int(ux * float(ww) * 0.96), 0, ww - 1)
			var src_y: int = clampi(int((0.28 + vy * 0.72) * float(wh)), 0, wh - 1)
			var wc: Color = wall_img.get_pixel(src_x, src_y)
			if wc.a < 0.05 and ux > 0.62:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var lum: float = wc.get_luminance()
			var solid_core: float = smoothstep(0.55, 0.22, ux)
			var col: Color = dark_hull.lerp(teal_rim, clampf(lum * 0.42 + (1.0 - solid_core) * 0.16, 0.0, 0.62))
			var alpha: float = clampf(maxf(wc.a, solid_core) * top_fade * right_fade * 0.94, 0.0, 1.0)
			out.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return _box_blur_rgba(out, 4)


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
