class_name FighterAccessories
extends RefCounted
## Purely visual secondary-physics species accessories anchored to painted mantle coordinates.
## Runs zero simulation or RNG mutations and reuses fixed-size PackedVector2Array chains on Fighter.

const CHAIN_LEN: int = 5


## Clears cached Verlet ribbon chains on round reset or spawn.
static func reset(f: Fighter) -> void:
	f._vis_acc_state.clear()


## Computes a sprite-local 256x256 offset mapped into Fighter-local space (matching MantleSprite transform).
static func _sprite_to_local(f: Fighter, px: float, py: float) -> Vector2:
	var codename: String = str(f.data.get("codename", ""))
	var s: float = float(f.data.get("body_scale", 1.0))
	var lay: Dictionary = FighterRenderer.MANTLE_LAYOUT.get(codename, {"scale": 0.36, "collar_cx": 40.0, "collar_off_y": -84.0, "neck_h": 76.0})
	var l_scale: float = float(lay["scale"])
	var collar_cx: float = float(lay.get("collar_cx", 40.0))
	var collar_off_y: float = float(lay.get("collar_off_y", -84.0))
	var neck_h: float = float(lay.get("neck_h", 76.0))
	var dir_f: float = 1.0 if f.facing >= 0 else -1.0
	var neck_pos := Vector2(f._vis_head_off.x, -neck_h * s + f._cached_bob_y + f._vis_head_off.y)
	var sp := Vector2(px - 128.0 - collar_cx, py - 128.0 + collar_off_y)
	var scaled := Vector2(sp.x * dir_f * l_scale * s * f.squash.x * f._vis_turn_sx, sp.y * l_scale * s * f.squash.y)
	return neck_pos + scaled.rotated(f._vis_head_tilt)


## Returns the exact head-crown center in Fighter-local space for orbiting front accessories.
static func _get_crown_center(f: Fighter) -> Vector2:
	var codename: String = str(f.data.get("codename", ""))
	var s: float = float(f.data.get("body_scale", 1.0))
	var neck_h: float = FighterRenderer.get_neck_height(f.data)
	var off_y: float = 42.0
	if codename == "kraken":
		off_y = 50.0
	elif codename == "blaze":
		off_y = 46.0
	elif codename == "terra":
		off_y = 32.0
	return Vector2(f._vis_head_off.x, -(neck_h + off_y) * s + f._cached_bob_y + f._vis_head_off.y)


## Initializes or updates a fixed-size ribbon chain using a single cheap Verlet drag pass.
static func _step_chain(state: Dictionary, key: String, anchor_local: Vector2, rest_dir: Vector2, seg_len: float, vel_drag: Vector2, anim_t: float, phase: float, dt: float, snap: bool) -> void:
	var pts: PackedVector2Array
	if not state.has(key):
		pts = PackedVector2Array()
		pts.resize(CHAIN_LEN)
		for i in range(CHAIN_LEN):
			pts[i] = anchor_local + rest_dir * (seg_len * float(i))
		state[key] = pts
		return
	pts = state[key]
	if pts.size() != CHAIN_LEN:
		pts.resize(CHAIN_LEN)
		snap = true
	if snap or pts[0].distance_to(anchor_local) > 160.0:
		for i in range(CHAIN_LEN):
			pts[i] = anchor_local + rest_dir * (seg_len * float(i))
		state[key] = pts
		return
	pts[0] = anchor_local
	var k_follow: float = clampf(dt * 18.0, 0.0, 1.0)
	for i in range(1, CHAIN_LEN):
		var fi: float = float(i)
		var wave_y: float = sin(anim_t * 6.4 - fi * 0.9 + phase) * (2.6 + fi * 1.1)
		var wave_x: float = cos(anim_t * 4.2 - fi * 0.7 + phase) * (1.2 + fi * 0.5)
		var target: Vector2 = pts[i - 1] + rest_dir * seg_len + Vector2(wave_x, wave_y) * dt * 10.0 + vel_drag * (0.012 * fi * dt * 60.0)
		var p: Vector2 = pts[i].lerp(target, k_follow)
		var dv: Vector2 = p - pts[i - 1]
		var dist: float = dv.length()
		if dist > 0.001:
			p = pts[i - 1] + (dv / dist) * seg_len
		else:
			p = pts[i - 1] + rest_dir * seg_len
		pts[i] = p
	state[key] = pts


## Advances trailing ribbon physics for fighters with cloth, scarf, wind, or water streamers.
static func step(f: Fighter, dt: float) -> void:
	if f.data.is_empty() or not f._has_painted_mantle:
		return
	var codename: String = str(f.data.get("codename", ""))
	if not (codename in ["mirage", "zephyr", "aqua"]):
		return
	var s: float = float(f.data.get("body_scale", 1.0))
	var dir_f: float = 1.0 if f.facing >= 0 else -1.0
	var snap: bool = (dt <= 0.0)
	var eff_dt: float = maxf(dt, 0.001)
	var vel_drag: Vector2 = Vector2(-clampf(f.velocity.x, -420.0, 420.0) * 0.042, -clampf(f.velocity.y, -320.0, 320.0) * 0.028)
	var anim_t: float = f.anim_time + float(f.player_idx) * 1.1

	if codename == "mirage":
		var m1: Vector2 = _sprite_to_local(f, 114.0, 178.0)
		var m2: Vector2 = _sprite_to_local(f, 102.0, 192.0)
		_step_chain(f._vis_acc_state, "t0", m1, Vector2(-dir_f * 0.92, 0.28).normalized(), 12.0 * s, vel_drag, anim_t, 0.3, eff_dt, snap)
		_step_chain(f._vis_acc_state, "t1", m2, Vector2(-dir_f * 0.88, 0.44).normalized(), 10.5 * s, vel_drag, anim_t, 1.9, eff_dt, snap)
	elif codename == "zephyr":
		var tw_stacks: float = clampf(f.trait_value, 0.0, 3.0)
		var z_len: float = (10.5 + tw_stacks * 2.2) * s
		var z1: Vector2 = _sprite_to_local(f, 116.0, 114.0)
		var z2: Vector2 = _sprite_to_local(f, 108.0, 144.0)
		_step_chain(f._vis_acc_state, "t0", z1, Vector2(-dir_f * 0.98, -0.16).normalized(), z_len, vel_drag * 1.25, anim_t * 1.2, 0.0, eff_dt, snap)
		_step_chain(f._vis_acc_state, "t1", z2, Vector2(-dir_f * 0.95, 0.20).normalized(), z_len * 0.90, vel_drag * 1.25, anim_t * 1.2, 1.4, eff_dt, snap)
	elif codename == "aqua":
		var q1: Vector2 = _sprite_to_local(f, 108.0, 116.0)
		var q2: Vector2 = _sprite_to_local(f, 104.0, 146.0)
		_step_chain(f._vis_acc_state, "t0", q1, Vector2(-dir_f * 0.95, -0.12).normalized(), 11.0 * s, vel_drag, anim_t, 0.6, eff_dt, snap)
		_step_chain(f._vis_acc_state, "t1", q2, Vector2(-dir_f * 0.93, 0.22).normalized(), 9.8 * s, vel_drag, anim_t, 2.2, eff_dt, snap)


## Draws a tapered polygon ribbon along a chain with optional outline and tip highlight.
static func _draw_ribbon(canvas: CanvasItem, pts: PackedVector2Array, w_base: float, w_tip: float, fill_col: Color, rim_col: Color, tip_col: Color, aa: bool) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var poly := PackedVector2Array()
	poly.resize(n * 2)
	var denom: float = float(n - 1)
	for i in range(n):
		var tan_v: Vector2
		if i == 0:
			tan_v = pts[1] - pts[0]
		elif i == n - 1:
			tan_v = pts[n - 1] - pts[n - 2]
		else:
			tan_v = pts[i + 1] - pts[i - 1]
		var nrm: Vector2 = Vector2(-tan_v.y, tan_v.x).normalized() if tan_v.length_squared() > 0.001 else Vector2.UP
		var hw: float = lerpf(w_base, w_tip, float(i) / denom)
		poly[i] = pts[i] + nrm * hw
		poly[n * 2 - 1 - i] = pts[i] - nrm * hw
	canvas.draw_colored_polygon(poly, fill_col)
	if rim_col.a > 0.02:
		var closed := PackedVector2Array()
		closed.append_array(poly)
		closed.append(poly[0])
		canvas.draw_polyline(closed, rim_col, 1.5, aa)
	if tip_col.a > 0.02 and n >= 3:
		canvas.draw_line(pts[n - 2], pts[n - 1], tip_col, maxf(1.6, w_tip * 1.4), aa)


## Renders trailing ribbons BEHIND the painted mantle inside BodyCanvas (inherits flash/camo/armor shaders).
static func draw_back(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty() or not f._has_painted_mantle:
		return
	var codename: String = str(f.data.get("codename", ""))
	if not (codename in ["mirage", "zephyr", "aqua"]):
		return
	if not f._vis_acc_state.has("t0"):
		return
	var s: float = float(f.data.get("body_scale", 1.0))
	var aa: bool = not f._use_web_fast_render
	var eff_a: float = clampf(f.camo_alpha * f._intro_alpha, 0.0, 1.0)
	var pts0: PackedVector2Array = f._vis_acc_state["t0"]
	var pts1: PackedVector2Array = f._vis_acc_state["t1"] if f._vis_acc_state.has("t1") else PackedVector2Array()
	var ink_rim := Color(0.08, 0.04, 0.12, 0.72 * eff_a)

	if codename == "mirage":
		var veil_dim: float = 0.52 if f.in_ink_veil else 0.78
		var sc_c := Color(0.14, 0.62, 0.68, veil_dim * eff_a)
		var sc_tip := Color(0.68, 0.98, 0.96, veil_dim * eff_a)
		_draw_ribbon(canvas, pts0, 6.8 * s, 1.6 * s, sc_c, Color(0.04, 0.12, 0.18, 0.45 * eff_a), sc_tip, aa)
		if pts1.size() >= 2:
			_draw_ribbon(canvas, pts1, 5.4 * s, 1.2 * s, sc_c.darkened(0.20), Color(0.04, 0.12, 0.18, 0.40 * eff_a), sc_tip, aa)
	elif codename == "zephyr":
		var tw: float = clampf(f.trait_value / 3.0, 0.0, 1.0)
		var z_a: float = (0.58 + tw * 0.34) * eff_a
		var z_fill := Color(0.42, 0.96, 0.82, z_a)
		var z_tip := Color(0.92, 1.0, 0.96, z_a)
		_draw_ribbon(canvas, pts0, (4.4 + tw * 1.4) * s, 1.4 * s, z_fill, Color(0.06, 0.28, 0.28, 0.35 * eff_a), z_tip, aa)
		if pts1.size() >= 2:
			_draw_ribbon(canvas, pts1, (3.6 + tw * 1.2) * s, 1.2 * s, z_fill.lightened(0.14), Color(0.06, 0.28, 0.28, 0.30 * eff_a), z_tip, aa)
	elif codename == "aqua":
		var q_a: float = 0.72 * eff_a
		var q_fill := Color(0.28, 0.84, 1.0, q_a)
		var q_tip := Color(0.92, 0.99, 1.0, 0.92 * eff_a)
		_draw_ribbon(canvas, pts0, 5.4 * s, 1.5 * s, q_fill, Color(0.04, 0.22, 0.44, 0.36 * eff_a), q_tip, aa)
		if pts1.size() >= 2:
			_draw_ribbon(canvas, pts1, 4.4 * s, 1.2 * s, q_fill.lightened(0.18), Color(0.04, 0.22, 0.44, 0.30 * eff_a), q_tip, aa)


## Renders luminous/orbiting species accessories in OverlayCanvas outside CanvasGroup clipping.
static func draw_front(f: Fighter, canvas: CanvasItem) -> void:
	if f.data.is_empty() or not f._has_painted_mantle or f.state == Fighter.State.KO:
		return
	var codename: String = str(f.data.get("codename", ""))
	var s: float = float(f.data.get("body_scale", 1.0))
	var aa: bool = not f._use_web_fast_render
	var eff_a: float = clampf(f.camo_alpha * f._intro_alpha, 0.0, 1.0)
	if eff_a <= 0.04:
		return
	var crown: Vector2 = _get_crown_center(f)
	var t: float = f.anim_time + float(f.player_idx) * 1.3
	var glow_tex: Texture2D = GameState.tex_glow
	var bub_tex: Texture2D = GameState.tex_bubble

	if codename == "spark":
		var charge: float = clampf(f.trait_value / 100.0, 0.0, 1.0)
		var arc_cnt: int = 2 if charge < 0.5 else 3
		for k in range(arc_cnt):
			var phase: float = t * (9.5 + charge * 6.0) + float(k) * 2.1
			var a0: float = -PI * 0.85 + float(k) * 0.62 + sin(phase) * 0.25
			var r: float = (34.0 + sin(phase * 1.7) * 3.5) * s
			var p0: Vector2 = crown + Vector2(cos(a0) * r, sin(a0) * r * 0.72 + 12.0 * s)
			var p1: Vector2 = crown + Vector2(cos(a0 + 0.34) * (r + 5.0 * s), sin(a0 + 0.34) * (r * 0.72) + 8.0 * s)
			var p2: Vector2 = crown + Vector2(cos(a0 + 0.66) * (r - 2.0 * s), sin(a0 + 0.66) * (r * 0.72) + 14.0 * s)
			var e_a: float = (0.42 + 0.38 * charge) * eff_a * (0.55 + 0.45 * absf(sin(phase * 2.4)))
			var col_e := Color(0.28, 0.92, 1.0, e_a)
			var col_w := Color(1.0, 0.98, 0.72, e_a * 0.85)
			canvas.draw_line(p0, p1, col_e, 2.8 * s, aa)
			canvas.draw_line(p1, p2, col_e, 2.4 * s, aa)
			canvas.draw_line(p0, p1, col_w, 1.2 * s, aa)
	elif codename == "cloud":
		var ear_l: Vector2 = _sprite_to_local(f, 52.0, 146.0)
		var ear_r: Vector2 = _sprite_to_local(f, 206.0, 144.0)
		var pulse_c: float = 0.52 + 0.36 * sin(t * 4.5)
		if glow_tex != null:
			var er: float = 16.0 * s
			var ec := Color(0.76, 0.90, 1.0, 0.34 * pulse_c * eff_a)
			canvas.draw_texture_rect(glow_tex, Rect2(ear_l.x - er, ear_l.y - er, er * 2.0, er * 2.0), false, ec)
			canvas.draw_texture_rect(glow_tex, Rect2(ear_r.x - er, ear_r.y - er, er * 2.0, er * 2.0), false, ec)
		if (not f.grounded or f.velocity.y < -10.0) and bub_tex != null:
			for bi in range(3):
				var bt: float = fmod(t * 1.1 + float(bi) * 0.33, 1.0)
				var bp: Vector2 = crown + Vector2((-24.0 + float(bi) * 24.0 + sin(t * 3.0 + float(bi)) * 6.0) * s, (18.0 - bt * 48.0) * s)
				var bs: float = (5.0 + float(bi % 2) * 2.0) * s
				canvas.draw_texture_rect(bub_tex, Rect2(bp.x - bs, bp.y - bs, bs * 2.0, bs * 2.0), false, Color(0.84, 0.96, 1.0, (1.0 - bt) * 0.65 * eff_a))
	elif codename == "terra":
		var armored: bool = (f.round_armor_hits > 0 or f.super_armor_hits > 0 or f.is_guarding())
		var shard_col: Color = Color(1.0, 0.86, 0.28, 0.92 * eff_a) if armored else Color(0.28, 0.92, 0.62, 0.86 * eff_a)
		var shard_hi: Color = Color(1.0, 0.98, 0.84, 0.92 * eff_a) if armored else Color(0.76, 1.0, 0.86, 0.85 * eff_a)
		var orbit_c: Vector2 = crown + Vector2(0.0, 24.0 * s)
		for k in range(3):
			var ang: float = t * 1.9 + float(k) * (TAU / 3.0)
			var ox: float = cos(ang) * 46.0 * s
			var oy: float = sin(ang) * 14.0 * s
			var sp: Vector2 = orbit_c + Vector2(ox, oy)
			var d_scale: float = 0.80 + 0.25 * (sin(ang) * 0.5 + 0.5)
			var sz: float = (7.5 if armored else 6.2) * s * d_scale
			var poly := PackedVector2Array([
				sp + Vector2(0.0, -sz * 1.35),
				sp + Vector2(sz * 0.72, 0.0),
				sp + Vector2(0.0, sz * 1.15),
				sp + Vector2(-sz * 0.72, 0.0),
			])
			canvas.draw_colored_polygon(poly, shard_col)
			canvas.draw_line(poly[0], poly[2], shard_hi, 1.4 * s, aa)
	elif codename == "blaze":
		# Soft painterly magma glow + rising embers complementing Blaze's hand-painted crown flames
		var heat: float = clampf(f.trait_value / 100.0, 0.0, 1.0)
		var pulse_b: float = 0.78 + 0.22 * sin(t * 10.5)
		if glow_tex != null:
			var gr_b: float = (34.0 + heat * 20.0) * s
			var gc_b: Color = Color(1.0, 0.88, 0.42, (0.20 + heat * 0.20) * pulse_b * eff_a) if heat >= 0.85 else Color(1.0, 0.46, 0.08, (0.18 + heat * 0.20) * pulse_b * eff_a)
			canvas.draw_texture_rect(glow_tex, Rect2(crown.x - gr_b, crown.y - gr_b * 1.15, gr_b * 2.0, gr_b * 1.9), false, gc_b)
		var ember_cnt: int = 3 if heat < 0.6 else 5
		var spark_tex: Texture2D = GameState.tex_spark_star
		for k in range(ember_cnt):
			var et: float = fmod(t * (0.95 + float(k % 2) * 0.28) + float(k) * 0.23, 1.0)
			var ex: float = crown.x + (-18.0 + float(k) * 9.0 + sin(t * 5.2 + float(k) * 1.7) * 7.0) * s
			var ey: float = crown.y - (8.0 + et * (38.0 + heat * 26.0)) * s
			var ea_e: float = sin(et * PI) * (0.55 + heat * 0.40) * eff_a
			var er_e: float = (2.6 + (1.0 - et) * 2.0) * s
			var ec_e: Color = Color(1.0, 0.94, 0.56, ea_e) if (k % 2 == 0 or heat >= 0.85) else Color(1.0, 0.48, 0.12, ea_e)
			if spark_tex != null and k % 2 == 0:
				var ss: float = er_e * 2.1
				canvas.draw_texture_rect(spark_tex, Rect2(ex - ss, ey - ss, ss * 2.0, ss * 2.0), false, ec_e)
			else:
				canvas.draw_circle(Vector2(ex, ey), er_e, ec_e)
	elif codename == "aqua":
		var stacks: int = clampi(int(round(f.trait_value)), 0, 3)
		for k in range(stacks):
			var ang: float = t * 2.4 + float(k) * (TAU / maxf(1.0, float(stacks)))
			var pp: Vector2 = crown + Vector2(cos(ang) * 38.0 * s, 8.0 * s + sin(ang) * 11.0 * s)
			if glow_tex != null:
				var pr: float = 11.0 * s
				canvas.draw_texture_rect(glow_tex, Rect2(pp.x - pr, pp.y - pr, pr * 2.0, pr * 2.0), false, Color(0.32, 0.90, 1.0, 0.48 * eff_a))
			canvas.draw_circle(pp, 4.6 * s, Color(0.76, 0.98, 1.0, 0.92 * eff_a))
			canvas.draw_circle(pp + Vector2(-1.4 * s, -1.4 * s), 1.8 * s, Color(1.0, 1.0, 1.0, 0.95 * eff_a))
	elif codename == "kraken":
		var surge: bool = (f.boss_phase >= 2 or f.rage_active)
		var r_col: Color = Color(1.0, 0.24, 0.36, 0.92 * eff_a) if surge else Color(0.74, 0.38, 1.0, 0.88 * eff_a)
		var r_hi: Color = Color(1.0, 0.88, 0.36, 0.94 * eff_a) if surge else Color(0.92, 0.80, 1.0, 0.88 * eff_a)
		for k in range(3):
			var ang: float = t * (2.6 if surge else 1.7) + float(k) * (TAU / 3.0)
			var rp: Vector2 = crown + Vector2(cos(ang) * 44.0 * s, -8.0 * s + sin(ang) * 12.0 * s)
			if glow_tex != null:
				var gr: float = 13.0 * s
				canvas.draw_texture_rect(glow_tex, Rect2(rp.x - gr, rp.y - gr, gr * 2.0, gr * 2.0), false, Color(r_col.r, r_col.g, r_col.b, 0.42 * eff_a))
			var sz: float = (7.2 if surge else 5.8) * s
			var rune := PackedVector2Array([
				rp + Vector2(0.0, -sz * 1.25),
				rp + Vector2(sz * 0.68, 0.0),
				rp + Vector2(0.0, sz * 1.25),
				rp + Vector2(-sz * 0.68, 0.0),
			])
			canvas.draw_colored_polygon(rune, r_col)
			canvas.draw_line(rune[0], rune[2], r_hi, 1.5 * s, aa)
