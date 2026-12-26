class_name UITheme
extends RefCounted
## Shared ocean-glass UI styles, vector icons, Bezier/crystal/flame helpers, and ambient atmosphere rendering.

static var _draw_sb: StyleBoxFlat = null


static func clear_static_cache() -> void:
	_draw_sb = null


static func draw_vector_icon(canvas: CanvasItem, kind: String, c: Vector2, r: float, col: Color, aa: bool = true) -> void:
	var w: float = maxf(1.8, r * 0.16)
	match kind:
		"globe":
			canvas.draw_arc(c, r * 0.88, 0.0, TAU, 20, col, w, aa)
			canvas.draw_line(c + Vector2(-r * 0.86, 0.0), c + Vector2(r * 0.86, 0.0), col, w * 0.8, aa)
			canvas.draw_line(c + Vector2(0.0, -r * 0.86), c + Vector2(0.0, r * 0.86), col, w * 0.8, aa)
			var rx_pts := PackedVector2Array()
			var lx_pts := PackedVector2Array()
			for k in range(13):
				var ang: float = -PI * 0.5 + (float(k) / 12.0) * PI
				rx_pts.append(c + Vector2(cos(ang) * r * 0.44, sin(ang) * r * 0.86))
				lx_pts.append(c + Vector2(-cos(ang) * r * 0.44, sin(ang) * r * 0.86))
			canvas.draw_polyline(rx_pts, col, w * 0.78, aa)
			canvas.draw_polyline(lx_pts, col, w * 0.78, aa)
		"trophy":
			var cup := PackedVector2Array([
				c + Vector2(-r * 0.62, -r * 0.75),
				c + Vector2(r * 0.62, -r * 0.75),
				c + Vector2(r * 0.44, r * 0.08),
				c + Vector2(0.0, r * 0.34),
				c + Vector2(-r * 0.44, r * 0.08),
			])
			canvas.draw_colored_polygon(cup, col)
			canvas.draw_arc(c + Vector2(-r * 0.58, -r * 0.36), r * 0.28, PI * 0.45, PI * 1.65, 8, col, w * 0.8, aa)
			canvas.draw_arc(c + Vector2(r * 0.58, -r * 0.36), r * 0.28, -PI * 0.65, PI * 0.55, 8, col, w * 0.8, aa)
			canvas.draw_line(c + Vector2(0.0, r * 0.28), c + Vector2(0.0, r * 0.76), col, w * 1.25, aa)
			canvas.draw_line(c + Vector2(-r * 0.48, r * 0.80), c + Vector2(r * 0.48, r * 0.80), col, w * 1.25, aa)
		"help":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 20, col, w, aa)
			canvas.draw_arc(c + Vector2(0.0, -r * 0.16), r * 0.30, PI * 0.95, PI * 2.25, 10, col, w, aa)
			canvas.draw_line(c + Vector2(0.0, r * 0.10), c + Vector2(0.0, r * 0.32), col, w, aa)
			canvas.draw_circle(c + Vector2(0.0, r * 0.54), maxf(1.8, r * 0.12), col)
		"gear":
			canvas.draw_arc(c, r * 0.52, 0.0, TAU, 16, col, w * 1.35, aa)
			for i in range(8):
				var a: float = float(i) * (TAU / 8.0)
				var dv := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dv * (r * 0.58), c + dv * (r * 0.92), col, w * 1.25, aa)
		"crown":
			var cr := PackedVector2Array([
				c + Vector2(-r * 0.86, r * 0.56),
				c + Vector2(-r * 0.92, -r * 0.42),
				c + Vector2(-r * 0.36, r * 0.06),
				c + Vector2(0.0, -r * 0.74),
				c + Vector2(r * 0.36, r * 0.06),
				c + Vector2(r * 0.92, -r * 0.42),
				c + Vector2(r * 0.86, r * 0.56),
			])
			canvas.draw_colored_polygon(cr, col)
		"sword":
			canvas.draw_line(c + Vector2(-r * 0.76, -r * 0.76), c + Vector2(r * 0.78, r * 0.78), col, w * 1.35, aa)
			canvas.draw_line(c + Vector2(r * 0.76, -r * 0.76), c + Vector2(-r * 0.78, r * 0.78), col, w * 1.35, aa)
			canvas.draw_line(c + Vector2(-r * 0.68, r * 0.32), c + Vector2(-r * 0.32, r * 0.68), col, w, aa)
			canvas.draw_line(c + Vector2(r * 0.68, r * 0.32), c + Vector2(r * 0.32, r * 0.68), col, w, aa)
		"cpu":
			var r_box := Rect2(c.x - r * 0.58, c.y - r * 0.58, r * 1.16, r * 1.16)
			canvas.draw_rect(r_box, col, false, w)
			canvas.draw_rect(Rect2(c.x - r * 0.28, c.y - r * 0.28, r * 0.56, r * 0.56), col)
			for p in [-0.30, 0.30]:
				canvas.draw_line(c + Vector2(r * p, -r * 0.58), c + Vector2(r * p, -r * 0.88), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(r * p, r * 0.58), c + Vector2(r * p, r * 0.88), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(-r * 0.58, r * p), c + Vector2(-r * 0.88, r * p), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(r * 0.58, r * p), c + Vector2(r * 0.88, r * p), col, w * 0.8, aa)
		"players":
			for side in [-0.42, 0.42]:
				var cx: float = c.x + r * side
				canvas.draw_circle(Vector2(cx, c.y - r * 0.32), r * 0.28, col)
				canvas.draw_arc(Vector2(cx, c.y + r * 0.58), r * 0.44, PI, TAU, 10, col, w * 1.1, aa)
		"target":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 18, col, w, aa)
			canvas.draw_arc(c, r * 0.48, 0.0, TAU, 14, col, w * 0.9, aa)
			canvas.draw_circle(c, maxf(2.5, r * 0.20), col)
		"heart":
			canvas.draw_circle(c + Vector2(-r * 0.34, -r * 0.22), r * 0.40, col)
			canvas.draw_circle(c + Vector2(r * 0.34, -r * 0.22), r * 0.40, col)
			var tri := PackedVector2Array([
				c + Vector2(-r * 0.72, -r * 0.06),
				c + Vector2(r * 0.72, -r * 0.06),
				c + Vector2(0.0, r * 0.82),
			])
			canvas.draw_colored_polygon(tri, col)
		"power":
			var pts := PackedVector2Array()
			pts.resize(12)
			for i in range(12):
				var a: float = -PI * 0.5 + float(i) * (TAU / 12.0)
				var rr: float = r * 0.95 if i % 2 == 0 else r * 0.44
				pts[i] = c + Vector2(cos(a) * rr, sin(a) * rr)
			canvas.draw_colored_polygon(pts, col)
		"speed":
			var bolt := PackedVector2Array([
				c + Vector2(r * 0.22, -r * 0.92),
				c + Vector2(-r * 0.56, r * 0.06),
				c + Vector2(r * 0.04, r * 0.06),
				c + Vector2(-r * 0.24, r * 0.92),
				c + Vector2(r * 0.58, -r * 0.08),
				c + Vector2(-r * 0.02, -r * 0.08),
			])
			canvas.draw_colored_polygon(bolt, col)
		"ink":
			var drop := PackedVector2Array([
				c + Vector2(0.0, -r * 0.92),
				c + Vector2(r * 0.64, r * 0.14),
				c + Vector2(r * 0.42, r * 0.72),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.42, r * 0.72),
				c + Vector2(-r * 0.64, r * 0.14),
			])
			canvas.draw_colored_polygon(drop, col)
		"shield":
			var sh := PackedVector2Array([
				c + Vector2(-r * 0.70, -r * 0.70),
				c + Vector2(0.0, -r * 0.90),
				c + Vector2(r * 0.70, -r * 0.70),
				c + Vector2(r * 0.62, r * 0.18),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.62, r * 0.18),
			])
			canvas.draw_colored_polygon(sh, col)
		"combo":
			for k in [-0.34, 0.30]:
				var ox: float = r * k
				var chev := PackedVector2Array([
					c + Vector2(ox - r * 0.38, -r * 0.64),
					c + Vector2(ox + r * 0.36, 0.0),
					c + Vector2(ox - r * 0.38, r * 0.64),
				])
				canvas.draw_polyline(chev, col, w * 1.4, aa)
		"heal":
			var t_bar: float = r * 0.28
			canvas.draw_rect(Rect2(c.x - t_bar, c.y - r * 0.78, t_bar * 2.0, r * 1.56), col)
			canvas.draw_rect(Rect2(c.x - r * 0.78, c.y - t_bar, r * 1.56, t_bar * 2.0), col)
		"reach":
			canvas.draw_line(c + Vector2(-r * 0.78, 0.0), c + Vector2(r * 0.78, 0.0), col, w * 1.15, aa)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.38, -r * 0.42), c + Vector2(-r * 0.84, 0.0), c + Vector2(-r * 0.38, r * 0.42)]), col, w * 1.1, aa)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(r * 0.38, -r * 0.42), c + Vector2(r * 0.84, 0.0), c + Vector2(r * 0.38, r * 0.42)]), col, w * 1.1, aa)
		"special_orb":
			canvas.draw_circle(c, r * 0.44, col)
			canvas.draw_arc(c, r * 0.88, -PI * 0.82, PI * 0.18, 12, col, maxf(2.2, w * 1.25), aa)
			canvas.draw_arc(c, r * 0.88, PI * 0.18, PI * 1.18, 12, Color(1.0, 1.0, 1.0, col.a * 0.55), maxf(1.8, w), aa)
		"grab_claw":
			canvas.draw_arc(c + Vector2(-r * 0.30, 0.0), r * 0.62, PI * 0.55, PI * 1.55, 10, col, maxf(2.4, w * 1.3), aa)
			canvas.draw_arc(c + Vector2(r * 0.30, 0.0), r * 0.62, -PI * 0.55, PI * 0.45, 10, col, maxf(2.4, w * 1.3), aa)
			canvas.draw_circle(c + Vector2(-r * 0.18, -r * 0.58), r * 0.20, col)
			canvas.draw_circle(c + Vector2(r * 0.18, -r * 0.58), r * 0.20, col)
		"burst_ring":
			canvas.draw_arc(c, r * 0.68, 0.0, TAU, 16, col, maxf(2.2, w * 1.2), aa)
			for i in range(4):
				var a: float = float(i) * (PI * 0.5) + PI * 0.25
				var dir := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dir * (r * 0.30), c + dir * (r * 0.98), col, maxf(2.2, w * 1.2), aa)
		"sound_on":
			var spk := PackedVector2Array([
				c + Vector2(-r * 0.78, -r * 0.28),
				c + Vector2(-r * 0.34, -r * 0.28),
				c + Vector2(r * 0.14, -r * 0.68),
				c + Vector2(r * 0.14, r * 0.68),
				c + Vector2(-r * 0.34, r * 0.28),
				c + Vector2(-r * 0.78, r * 0.28),
			])
			canvas.draw_colored_polygon(spk, col)
			canvas.draw_arc(c + Vector2(r * 0.18, 0.0), r * 0.36, -0.75, 0.75, 8, col, w * 1.15, aa)
			canvas.draw_arc(c + Vector2(r * 0.18, 0.0), r * 0.68, -0.75, 0.75, 10, col, w * 1.15, aa)
		"sound_off":
			var spk_m := PackedVector2Array([
				c + Vector2(-r * 0.78, -r * 0.28),
				c + Vector2(-r * 0.34, -r * 0.28),
				c + Vector2(r * 0.14, -r * 0.68),
				c + Vector2(r * 0.14, r * 0.68),
				c + Vector2(-r * 0.34, r * 0.28),
				c + Vector2(-r * 0.78, r * 0.28),
			])
			canvas.draw_colored_polygon(spk_m, col)
			canvas.draw_line(c + Vector2(r * 0.28, -r * 0.34), c + Vector2(r * 0.84, r * 0.34), Color("#f87171"), w * 1.35, aa)
			canvas.draw_line(c + Vector2(r * 0.84, -r * 0.34), c + Vector2(r * 0.28, r * 0.34), Color("#f87171"), w * 1.35, aa)
		"palette":
			canvas.draw_arc(c, r * 0.82, 0.35, TAU - 0.15, 20, col, w * 1.25, aa)
			canvas.draw_circle(c + Vector2(-r * 0.34, -r * 0.22), maxf(2.0, r * 0.20), Color("#38bdf8"))
			canvas.draw_circle(c + Vector2(r * 0.18, -r * 0.38), maxf(2.0, r * 0.20), Color("#fbbf24"))
			canvas.draw_circle(c + Vector2(r * 0.36, r * 0.12), maxf(2.0, r * 0.20), Color("#f43f5e"))
			canvas.draw_circle(c + Vector2(-r * 0.18, r * 0.36), maxf(2.0, r * 0.18), Color("#4ade80"))
		"random":
			var die_r := Rect2(c.x - r * 0.76, c.y - r * 0.76, r * 1.52, r * 1.52)
			canvas.draw_rect(die_r, col, false, w * 1.15)
			var pip_r: float = maxf(2.0, r * 0.16)
			for dp in [Vector2(-0.36, -0.36), Vector2(0.36, -0.36), Vector2(0.0, 0.0), Vector2(-0.36, 0.36), Vector2(0.36, 0.36)]:
				canvas.draw_circle(c + dp * r, pip_r, col)
		"info":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 20, col, w, aa)
			canvas.draw_circle(c + Vector2(0.0, -r * 0.42), maxf(2.0, r * 0.14), col)
			canvas.draw_line(c + Vector2(0.0, -r * 0.10), c + Vector2(0.0, r * 0.52), col, w * 1.25, aa)
		"skip":
			for sx in [-0.34, 0.22]:
				var tri := PackedVector2Array([
					c + Vector2(r * (sx - 0.36), -r * 0.56),
					c + Vector2(r * (sx + 0.34), 0.0),
					c + Vector2(r * (sx - 0.36), r * 0.56),
				])
				canvas.draw_colored_polygon(tri, col)
		"moves":
			for ly in [-0.46, 0.0, 0.46]:
				canvas.draw_circle(c + Vector2(-r * 0.62, r * ly), maxf(2.0, r * 0.14), col)
				canvas.draw_line(c + Vector2(-r * 0.26, r * ly), c + Vector2(r * 0.74, r * ly), col, w * 1.15, aa)
		"check":
			var ck_pts := PackedVector2Array([
				c + Vector2(-r * 0.65, r * 0.04),
				c + Vector2(-r * 0.16, r * 0.56),
				c + Vector2(r * 0.72, -r * 0.52),
			])
			canvas.draw_polyline(ck_pts, col, maxf(2.2, r * 0.24), aa)
		"pause":
			canvas.draw_rect(Rect2(c.x - r * 0.46, c.y - r * 0.66, r * 0.30, r * 1.32), col)
			canvas.draw_rect(Rect2(c.x + r * 0.16, c.y - r * 0.66, r * 0.30, r * 1.32), col)
		"diamond":
			var dm := PackedVector2Array([
				c + Vector2(0.0, -r * 0.88),
				c + Vector2(r * 0.68, 0.0),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.68, 0.0),
			])
			canvas.draw_colored_polygon(dm, col)
		"star8":
			draw_star_poly(canvas, c, r * 1.02, r * 0.45, 8, -PI * 0.5, col)
		"star", _:
			draw_star_poly(canvas, c, r * 0.94, r * 0.42, 5, -PI * 0.5, col)


static func sample_cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, count: int) -> PackedVector2Array:
	var arr := PackedVector2Array()
	arr.resize(count)
	var denom: float = float(maxi(count - 1, 1))
	for j in range(count):
		var t: float = float(j) / denom
		var omt: float = 1.0 - t
		arr[j] = p0 * (omt * omt * omt) + p1 * (3.0 * omt * omt * t) + p2 * (3.0 * omt * t * t) + p3 * (t * t * t)
	return arr


static func draw_flame_plume(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	base_w: float,
	sway: float,
	outer_col: Color,
	mid_col: Color,
	core_col: Color,
	horizontal_sway: bool = true
) -> void:
	var axis: Vector2 = tip - base
	var len_f: float = maxf(axis.length(), 4.0)
	var dir: Vector2 = axis / len_f
	var perp := Vector2(-dir.y, dir.x)
	var sw_vec := Vector2(sway, 0.0) if horizontal_sway else Vector2(0.0, sway)
	for pass_i in range(3):
		var scale_w: float = 1.0 if pass_i == 0 else (0.64 if pass_i == 1 else 0.34)
		var scale_h: float = 1.0 if pass_i == 0 else (0.76 if pass_i == 1 else 0.50)
		var col: Color = outer_col if pass_i == 0 else (mid_col if pass_i == 1 else core_col)
		var cur_tip: Vector2 = base + axis * scale_h
		var left_curve: PackedVector2Array = sample_cubic_bezier(
			base - perp * (base_w * scale_w),
			base + axis * (0.28 * scale_h) - perp * (base_w * 0.92 * scale_w) + sw_vec * 0.25,
			base + axis * (0.65 * scale_h) - perp * (base_w * 0.36 * scale_w) - sw_vec * 0.15,
			cur_tip,
			6
		)
		var right_curve: PackedVector2Array = sample_cubic_bezier(
			cur_tip,
			base + axis * (0.65 * scale_h) + perp * (base_w * 0.36 * scale_w) - sw_vec * 0.15,
			base + axis * (0.28 * scale_h) + perp * (base_w * 0.92 * scale_w) + sw_vec * 0.25,
			base + perp * (base_w * scale_w),
			6
		)
		var f_poly := PackedVector2Array()
		f_poly.append_array(left_curve)
		f_poly.append_array(right_curve)
		canvas.draw_colored_polygon(f_poly, col)


static func draw_beveled_crystal(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	half_w: float,
	bright_col: Color,
	dark_col: Color,
	outline_col: Color,
	line_w: float = 1.5,
	aa: bool = true
) -> void:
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
	canvas.draw_colored_polygon(full_poly, dark_col)
	canvas.draw_colored_polygon(left_face, bright_col)
	canvas.draw_colored_polygon(right_face, dark_col)
	canvas.draw_polyline(full_poly, outline_col, line_w, aa)
	canvas.draw_line(ridge, tip, Color(1.0, 1.0, 1.0, 0.72), 1.4, aa)


static func draw_star_poly(canvas: CanvasItem, center: Vector2, outer_r: float, inner_r: float, num_pts: int, rot: float, col: Color) -> void:
	var n: int = maxi(num_pts, 3) * 2
	var pts := PackedVector2Array()
	pts.resize(n)
	for i in range(n):
		var a: float = rot + float(i) * (TAU / float(n))
		var rr: float = outer_r if i % 2 == 0 else inner_r
		pts[i] = center + Vector2(cos(a) * rr, sin(a) * rr)
	canvas.draw_colored_polygon(pts, col)


static func make_ocean_panel_style(
	border_col: Color = Color("#38bdf8"),
	radius: int = 20,
	margin: int = 24,
	bg_col: Color = Color(0.024, 0.082, 0.172, 0.90)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = Color(border_col.r, border_col.g, border_col.b, 0.85)
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.0, 0.025, 0.075, 0.62)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0.0, 8.0)
	return sb


static func make_ocean_btn_style(
	accent_col: Color,
	state: String = "normal",
	radius: int = 12,
	is_primary: bool = false,
	pad_h: int = 12,
	pad_v: int = 8,
	rtl: bool = false
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var deep_base := Color(0.035, 0.105, 0.215, 0.90)
	if is_primary:
		match state:
			"hover":
				sb.bg_color = deep_base.lerp(accent_col, 0.88)
				sb.border_color = Color("#fef08a")
			"pressed":
				sb.bg_color = deep_base.lerp(accent_col, 0.56)
				sb.border_color = accent_col.lightened(0.20)
			"focus":
				sb.bg_color = deep_base.lerp(accent_col, 0.84)
				sb.border_color = Color("#ffd166")
			_:
				sb.bg_color = deep_base.lerp(accent_col, 0.72)
				sb.border_color = accent_col.lightened(0.40)
	else:
		match state:
			"hover":
				sb.bg_color = deep_base.lerp(accent_col, 0.42)
				sb.border_color = accent_col.lightened(0.28)
			"pressed":
				sb.bg_color = deep_base.lerp(accent_col, 0.18)
				sb.border_color = accent_col.lightened(0.10)
			"focus":
				sb.bg_color = deep_base.lerp(accent_col, 0.40)
				sb.border_color = Color("#ffd166")
			_:
				sb.bg_color = deep_base.lerp(accent_col, 0.24)
				sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.68)

	if state == "focus":
		sb.set_border_width_all(3)
		sb.shadow_color = Color(1.0, 0.82, 0.28, 0.42)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2.ZERO
	else:
		if is_primary:
			sb.set_border_width_all(2)
		else:
			sb.border_width_top = 1
			sb.border_width_bottom = 2
			if rtl:
				sb.border_width_right = 5
				sb.border_width_left = 1
			else:
				sb.border_width_left = 5
				sb.border_width_right = 1
		sb.shadow_color = Color(0.0, 0.02, 0.06, 0.42)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0.0, 3.0)

	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


## Applies rounded ocean-themed track, fill bar, and focus styles to an HSlider control.
static func style_ocean_slider(sl: HSlider, fill_col: Color = Color("#38bdf8")) -> void:
	sl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	sl.custom_minimum_size = Vector2(maxf(sl.custom_minimum_size.x, 140.0), maxf(sl.custom_minimum_size.y, 28.0))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.12, 0.22, 0.92)
	track.border_color = Color(fill_col.r, fill_col.g, fill_col.b, 0.42)
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(fill_col.r, fill_col.g, fill_col.b, 0.88)
	fill.set_corner_radius_all(6)
	var fill_hi := StyleBoxFlat.new()
	fill_hi.bg_color = fill_col.lightened(0.22)
	fill_hi.set_corner_radius_all(6)
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


static func style_ocean_button(
	btn: Button,
	accent_col: Color,
	radius: int = 12,
	is_primary: bool = false,
	text_col: Color = Color("#f0f9ff"),
	pad_h: int = 12,
	pad_v: int = 8,
	rtl: bool = false
) -> void:
	btn.add_theme_stylebox_override("normal", make_ocean_btn_style(accent_col, "normal", radius, is_primary, pad_h, pad_v, rtl))
	btn.add_theme_stylebox_override("hover", make_ocean_btn_style(accent_col, "hover", radius, is_primary, pad_h, pad_v, rtl))
	btn.add_theme_stylebox_override("pressed", make_ocean_btn_style(accent_col, "pressed", radius, is_primary, pad_h, pad_v, rtl))
	btn.add_theme_stylebox_override("focus", make_ocean_btn_style(accent_col, "focus", radius, is_primary, pad_h, pad_v, rtl))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color("#fef9c3"))
	btn.add_theme_color_override("font_pressed_color", text_col.darkened(0.08))


static func make_focus_style(col: Color, radius: int = 12) -> StyleBoxFlat:
	return make_ocean_btn_style(col, "focus", radius, false)


static func draw_ocean_card(
	canvas: CanvasItem,
	rect: Rect2,
	bg: Color,
	border: Color,
	radius: int = 14,
	border_w: int = 2,
	shadow_sz: int = 10
) -> void:
	if _draw_sb == null:
		_draw_sb = StyleBoxFlat.new()
	_draw_sb.bg_color = bg
	_draw_sb.border_color = border
	_draw_sb.set_border_width_all(border_w)
	_draw_sb.set_corner_radius_all(radius)
	_draw_sb.shadow_color = Color(0.0, 0.02, 0.06, 0.48 if shadow_sz > 0 else 0.0)
	_draw_sb.shadow_size = shadow_sz
	_draw_sb.shadow_offset = Vector2(0.0, 4.0 if shadow_sz > 0 else 0.0)
	_draw_sb.draw(canvas.get_canvas_item(), rect)


static func draw_ocean_atmosphere(
	canvas: CanvasItem,
	gs: Node,
	sz: Vector2,
	t: float,
	ray_tint: Color = Color(0.32, 0.86, 1.0, 0.05),
	mote_tint: Color = Color(0.62, 0.96, 1.0, 0.42)
) -> void:
	# Soft diagonal sunlit underwater light shafts
	for i in range(5):
		var sway: float = sin(t * 0.32 + float(i) * 1.35) * 28.0
		var base_x: float = sz.x * (0.12 + float(i) * 0.19) + sway
		var top_w: float = 54.0 + float(i % 2) * 26.0
		var bot_w: float = 135.0 + float(i % 3) * 32.0
		var bot_x: float = base_x + 110.0 + sway * 0.65
		var bot_y: float = sz.y * 0.85
		var pulse_a: float = ray_tint.a * (0.78 + 0.22 * sin(t * 0.55 + float(i) * 1.1))
		var ray_poly := PackedVector2Array([
			Vector2(base_x - top_w * 0.5, 0.0),
			Vector2(base_x + top_w * 0.5, 0.0),
			Vector2(bot_x + bot_w * 0.5, bot_y),
			Vector2(bot_x - bot_w * 0.5, bot_y),
		])
		canvas.draw_colored_polygon(ray_poly, Color(ray_tint.r, ray_tint.g, ray_tint.b, pulse_a))

	# Subtle top & bottom depth vignette framing
	for b_i in range(4):
		var a: float = (4 - b_i) * 0.055
		var top_h: float = 16.0
		var bot_h: float = 18.0
		canvas.draw_rect(Rect2(0.0, float(b_i) * top_h, sz.x, top_h), Color(0.01, 0.03, 0.08, a))
		canvas.draw_rect(Rect2(0.0, sz.y - float(b_i + 1) * bot_h, sz.x, bot_h), Color(0.01, 0.03, 0.08, a))

	# Calm drifting bioluminescent plankton motes
	for m_i in range(16):
		var fi: float = float(m_i)
		var speed: float = 0.035 + float(m_i % 4) * 0.012
		var prog: float = fmod(t * speed + fi * 0.193, 1.0)
		var mx: float = fmod(fi * 97.3 + 48.0, sz.x - 40.0) + 20.0 + sin(t * 0.85 + fi * 1.7) * 18.0
		var my: float = sz.y - prog * (sz.y + 40.0) + 20.0
		var fade_edge: float = sin(prog * PI)
		var ma: float = clampf(mote_tint.a * fade_edge, 0.0, 0.38)
		var mr: float = 1.4 + float(m_i % 3) * 0.7
		canvas.draw_circle(Vector2(mx, my), mr * 2.4, Color(mote_tint.r, mote_tint.g, mote_tint.b, ma * 0.28))
		canvas.draw_circle(Vector2(mx, my), mr, Color(0.88, 0.99, 1.0, ma))


## Draws a compact rounded keycap badge in LTR order and returns its rendered width.
static func draw_keycap_pill(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	key_txt: String,
	col: Color,
	font_size: int = 12,
	h: float = 20.0
) -> float:
	if font == null or key_txt == "":
		return 0.0
	var txt_w: float = font.get_string_size(key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var w: float = maxf(h, ceilf(txt_w) + 12.0)
	var rect := Rect2(pos.x, pos.y, w, h)
	draw_ocean_card(
		canvas,
		rect,
		Color(col.r * 0.18, col.g * 0.18, col.b * 0.18, 0.94),
		Color(col.r, col.g, col.b, 0.85),
		5,
		1,
		0
	)
	canvas.draw_line(
		Vector2(rect.position.x + 4.0, rect.position.y + 1.5),
		Vector2(rect.end.x - 4.0, rect.position.y + 1.5),
		Color(1.0, 1.0, 1.0, 0.18),
		1.0
	)
	var baseline_y: float = pos.y + (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	canvas.draw_string(
		font,
		Vector2(pos.x, baseline_y),
		key_txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		w,
		font_size,
		col.lightened(0.38)
	)
	return w


## Draws a centered horizontal hint strip of keycap pills and labels separated by subtle hairlines.
## Each item dictionary expects {"key": String, "label": String, "col": Color}.
static func draw_hint_strip(
	canvas: CanvasItem,
	gs: Node,
	f_bold: Font,
	f_reg: Font,
	center_x: float,
	y_top: float,
	items: Array,
	font_size: int = 12,
	is_rtl: bool = false,
	max_w: float = 1200.0,
	with_backdrop: bool = false
) -> void:
	if items.is_empty() or f_bold == null or f_reg == null:
		return
	var pill_h: float = maxf(18.0, float(font_size) + 7.0)
	var key_fsz: int = maxi(10, font_size - 1)
	var key_lbl_gap: float = 5.0
	var measured: Array[Dictionary] = []
	var sum_item_w: float = 0.0
	for raw in items:
		var it: Dictionary = raw
		var k_txt: String = str(it.get("key", ""))
		var lbl_txt: String = str(it.get("label", ""))
		var col: Color = it.get("col", Color("#38bdf8"))
		var kw: float = 0.0
		if k_txt != "":
			kw = maxf(pill_h, ceilf(f_bold.get_string_size(k_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, key_fsz).x) + 12.0)
		var lw: float = 0.0
		if lbl_txt != "":
			lw = ceilf(f_reg.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 2.0
		var item_w: float = kw + lw + (key_lbl_gap if (kw > 0.0 and lw > 0.0) else 0.0)
		measured.append({"key": k_txt, "label": lbl_txt, "col": col, "kw": kw, "lw": lw, "w": item_w})
		sum_item_w += item_w

	var n: int = measured.size()
	var gap: float = 16.0
	if n > 1:
		var total_est: float = sum_item_w + float(n - 1) * gap
		if total_est > max_w:
			gap = clampf((max_w - sum_item_w) / float(n - 1), 6.0, 16.0)
	var total_w: float = sum_item_w + float(maxi(n - 1, 0)) * gap
	var cur_x: float = center_x - total_w * 0.5
	var baseline_y: float = y_top + (pill_h + f_reg.get_ascent(font_size) - f_reg.get_descent(font_size)) * 0.5

	if with_backdrop:
		var pad_x: float = 12.0
		var pad_y: float = 4.0
		draw_ocean_card(
			canvas,
			Rect2(cur_x - pad_x, y_top - pad_y, total_w + pad_x * 2.0, pill_h + pad_y * 2.0),
			Color(0.012, 0.042, 0.098, 0.86),
			Color(0.38, 0.78, 0.98, 0.42),
			11,
			1,
			4
		)

	for idx in range(n):
		var src_i: int = (n - 1 - idx) if is_rtl else idx
		var m: Dictionary = measured[src_i]
		var col: Color = m["col"]
		var kw: float = float(m["kw"])
		var lw: float = float(m["lw"])
		var k_txt: String = str(m["key"])
		var lbl_txt: String = str(m["label"])
		if is_rtl:
			if lw > 0.0:
				gs.draw_ui_text(canvas, f_reg, Vector2(cur_x, baseline_y), lbl_txt, HORIZONTAL_ALIGNMENT_RIGHT, lw, font_size, Color(0.88, 0.95, 1.0, 0.92), TextServer.DIRECTION_RTL)
				cur_x += lw + (key_lbl_gap if kw > 0.0 else 0.0)
			if kw > 0.0:
				draw_keycap_pill(canvas, f_bold, Vector2(cur_x, y_top), k_txt, col, key_fsz, pill_h)
				cur_x += kw
		else:
			if kw > 0.0:
				draw_keycap_pill(canvas, f_bold, Vector2(cur_x, y_top), k_txt, col, key_fsz, pill_h)
				cur_x += kw + (key_lbl_gap if lw > 0.0 else 0.0)
			if lw > 0.0:
				gs.draw_ui_text(canvas, f_reg, Vector2(cur_x, baseline_y), lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, lw, font_size, Color(0.88, 0.95, 1.0, 0.92), TextServer.DIRECTION_LTR)
				cur_x += lw
		if idx < n - 1:
			var div_x: float = cur_x + gap * 0.5
			canvas.draw_line(
				Vector2(div_x, y_top + 4.0),
				Vector2(div_x, y_top + pill_h - 4.0),
				Color(0.65, 0.84, 1.0, 0.22),
				1.0
			)
			cur_x += gap


## Draws a clean multi-column stat row separated by subtle vertical hairlines instead of pipe characters.
## Each pair dictionary expects {"label": String, "value": String, "col": Color}.
static func draw_stat_row(
	canvas: CanvasItem,
	gs: Node,
	f_bold: Font,
	f_reg: Font,
	rect: Rect2,
	pairs: Array,
	is_rtl: bool = false,
	font_size: int = 15
) -> void:
	if pairs.is_empty() or f_bold == null or f_reg == null:
		return
	var n: int = pairs.size()
	var col_w: float = rect.size.x / float(n)
	var pad_x: float = minf(14.0, col_w * 0.08)
	var baseline_y: float = rect.position.y + (rect.size.y + f_bold.get_ascent(font_size) - f_bold.get_descent(font_size)) * 0.5
	for i in range(n):
		var src_i: int = (n - 1 - i) if is_rtl else i
		var p: Dictionary = pairs[src_i]
		var cx: float = rect.position.x + float(i) * col_w
		var lbl: String = str(p.get("label", ""))
		var val: String = str(p.get("value", ""))
		var vcol: Color = p.get("col", Color("#f0f9ff"))
		var inner_w: float = maxf(24.0, col_w - pad_x * 2.0)
		if is_rtl:
			gs.draw_ui_text(canvas, f_reg, Vector2(cx + pad_x, baseline_y), lbl, HORIZONTAL_ALIGNMENT_RIGHT, inner_w, maxi(11, font_size - 1), Color(0.68, 0.80, 0.94, 0.92), TextServer.DIRECTION_RTL)
			gs.draw_ui_text(canvas, f_bold, Vector2(cx + pad_x, baseline_y), val, HORIZONTAL_ALIGNMENT_LEFT, inner_w, font_size, vcol, TextServer.DIRECTION_LTR)
		else:
			gs.draw_ui_text(canvas, f_reg, Vector2(cx + pad_x, baseline_y), lbl, HORIZONTAL_ALIGNMENT_LEFT, inner_w, maxi(11, font_size - 1), Color(0.68, 0.80, 0.94, 0.92), TextServer.DIRECTION_LTR)
			gs.draw_ui_text(canvas, f_bold, Vector2(cx + pad_x, baseline_y), val, HORIZONTAL_ALIGNMENT_RIGHT, inner_w, font_size, vcol, TextServer.DIRECTION_LTR)
		if i < n - 1:
			var dx: float = cx + col_w
			canvas.draw_line(
				Vector2(dx, rect.position.y + 4.0),
				Vector2(dx, rect.end.y - 4.0),
				Color(0.55, 0.80, 1.0, 0.22),
				1.0
			)


## Builds a compact styled PanelContainer keycap badge for Control-based containers such as the Pause Menu.
static func make_keycap_badge(gs: Node, key_txt: String, col: Color, font_size: int = 11) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := make_ocean_panel_style(Color(col.r, col.g, col.b, 0.88), 5, 3, Color(col.r * 0.18, col.g * 0.18, col.b * 0.18, 0.95))
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = key_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.text_direction = Control.TEXT_DIRECTION_LTR
	gs.apply_font(lbl, font_size, true)
	lbl.add_theme_color_override("font_color", col.lightened(0.38))
	pc.add_child(lbl)
	return pc


## Loads and caches a Texture2D from res_path with raw Image fallback for unimported paths.
