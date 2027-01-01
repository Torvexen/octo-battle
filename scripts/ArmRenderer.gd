class_name ArmRenderer
extends RefCounted
## Procedural cel-shaded and UV-textured tentacle renderer for ArmSystem.

static var _ribbon_idx_cache: Dictionary = {}
static var _ribbon4_idx_cache: Dictionary = {}
static var _tex_ribbon_idx_cache: Dictionary = {}
static var _smear_idx_cache: Dictionary = {}

## Builds and caches triangle strip indices for continuous swept attack smear ribbons.
static func _get_smear_indices(cnt: int) -> PackedInt32Array:
	if _smear_idx_cache.has(cnt):
		return _smear_idx_cache[cnt]
	var idx := PackedInt32Array()
	for k in range(cnt - 1):
		var a: int = k * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	_smear_idx_cache[cnt] = idx
	return idx

## Builds and caches triangle strip indices for UV-skinned textured tentacle ribbons.
static func _get_tex_ribbon_indices(n: int) -> PackedInt32Array:
	if _tex_ribbon_idx_cache.has(n):
		return _tex_ribbon_idx_cache[n]
	var idx := PackedInt32Array()
	for k in range(n - 1):
		var a: int = k * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	_tex_ribbon_idx_cache[n] = idx
	return idx


## Builds and caches triangle indices for the 4-vertex-wide cel-shaded tentacle ribbon + rounded caps.
static func _get_ribbon4_indices(m: int, has_start_cap: bool) -> PackedInt32Array:
	var key: int = m * 2 + (1 if has_start_cap else 0)
	if _ribbon4_idx_cache.has(key):
		return _ribbon4_idx_cache[key]
	var idx := PackedInt32Array()
	for k in range(m - 1):
		var a: int = k * 4
		var b: int = (k + 1) * 4
		for band in range(3):
			var a0: int = a + band
			var a1: int = a + band + 1
			var b0: int = b + band
			var b1: int = b + band + 1
			idx.append_array([a0, b0, a1, a1, b0, b1])
	var tip_c: int = m * 4
	var last_row: int = (m - 1) * 4
	var p1: int = tip_c + 1
	idx.append_array([
		tip_c, last_row + 3, p1,
		tip_c, p1, p1 + 1,
		tip_c, p1 + 1, p1 + 2,
		tip_c, p1 + 2, p1 + 3,
		tip_c, p1 + 3, p1 + 4,
		tip_c, p1 + 4, last_row,
	])
	if has_start_cap:
		var root_c: int = tip_c + 6
		var r1: int = root_c + 1
		idx.append_array([
			root_c, 0, r1,
			root_c, r1, r1 + 1,
			root_c, r1 + 1, r1 + 2,
			root_c, r1 + 2, r1 + 3,
			root_c, r1 + 3, r1 + 4,
			root_c, r1 + 4, 3,
		])
	_ribbon4_idx_cache[key] = idx
	return idx


static func _get_ribbon_indices(m: int, has_start_cap: bool) -> PackedInt32Array:
	var key: int = m * 2 + (1 if has_start_cap else 0)
	if _ribbon_idx_cache.has(key):
		return _ribbon_idx_cache[key]
	var idx := PackedInt32Array()
	for k in range(m - 1):
		var a: int = k * 2
		idx.append(a)
		idx.append(a + 2)
		idx.append(a + 1)
		idx.append(a + 1)
		idx.append(a + 2)
		idx.append(a + 3)
	var tip_c: int = m * 2
	var tip_l: int = (m - 1) * 2
	var tip_r: int = tip_l + 1
	var p1: int = tip_c + 1
	idx.append_array([
		tip_c, tip_l, p1,
		tip_c, p1, p1 + 1,
		tip_c, p1 + 1, p1 + 2,
		tip_c, p1 + 2, p1 + 3,
		tip_c, p1 + 3, p1 + 4,
		tip_c, p1 + 4, tip_r,
	])
	if has_start_cap:
		var root_c: int = tip_c + 6
		var r1: int = root_c + 1
		idx.append_array([
			root_c, 1, r1,
			root_c, r1, r1 + 1,
			root_c, r1 + 1, r1 + 2,
			root_c, r1 + 2, r1 + 3,
			root_c, r1 + 3, r1 + 4,
			root_c, r1 + 4, 0,
		])
	_ribbon_idx_cache[key] = idx
	return idx




static func compute_normals(a: ArmSystem, pts: PackedVector2Array) -> PackedVector2Array:
	var norms := PackedVector2Array()
	var n: int = pts.size()
	norms.resize(n)
	for j in range(n):
		var tangent: Vector2
		if j == 0:
			tangent = pts[1] - pts[0]
		elif j == n - 1:
			tangent = pts[n - 1] - pts[n - 2]
		else:
			tangent = pts[j + 1] - pts[j - 1]
		if tangent.length_squared() < 0.001:
			tangent = Vector2.RIGHT
		else:
			tangent = tangent.normalized()
		norms[j] = Vector2(-tangent.y, tangent.x)
	return norms


static func draw_tapered_capsule_chain(a: ArmSystem, canvas: CanvasItem, 	pts: PackedVector2Array, 	norms: PackedVector2Array, 	r_base: float, 	r_tip: float, 	col: Color, 	start_j: int = 0, 	start_cap: bool = true) -> void:
	## Single indexed triangle-array call with full 14-point smooth curvature and rounded caps.
	var n: int = pts.size()
	if n < 2 or start_j >= n - 1:
		return
	var m: int = n - start_j
	var v_cnt: int = m * 2 + 6 + (6 if start_cap else 0)
	if a._work_verts.size() != v_cnt:
		a._work_verts.resize(v_cnt)
		a._work_cols.resize(v_cnt)
	a._work_cols.fill(col)

	var denom: float = float(n - 1)
	for k in range(m):
		var j: int = start_j + k
		var r_j: float = lerpf(r_base, r_tip, pow(float(j) / denom, 0.85))
		if k == 0 and not start_cap:
			r_j *= 0.76
		var off: Vector2 = norms[j] * r_j
		a._work_verts[k * 2] = pts[j] + off
		a._work_verts[k * 2 + 1] = pts[j] - off

	var tip_c_idx: int = m * 2
	var tip_pt: Vector2 = pts[n - 1]
	var tan_tip: Vector2 = (pts[n - 1] - pts[n - 2])
	tan_tip = tan_tip.normalized() if tan_tip.length_squared() > 0.001 else Vector2.DOWN
	var nm_tip: Vector2 = norms[n - 1]
	a._work_verts[tip_c_idx] = tip_pt
	for c in range(5):
		a._work_verts[tip_c_idx + 1 + c] = tip_pt + (nm_tip * ArmSystem._CAP_COS[c] + tan_tip * ArmSystem._CAP_SIN[c]) * r_tip

	if start_cap:
		var root_c_idx: int = tip_c_idx + 6
		var root_pt: Vector2 = pts[start_j]
		var r_start: float = lerpf(r_base, r_tip, pow(float(start_j) / denom, 0.85))
		var tan_root: Vector2 = (pts[start_j + 1] - pts[start_j])
		tan_root = tan_root.normalized() if tan_root.length_squared() > 0.001 else Vector2.DOWN
		var nm_root: Vector2 = norms[start_j]
		a._work_verts[root_c_idx] = root_pt
		for c in range(5):
			a._work_verts[root_c_idx + 1 + c] = root_pt + (-nm_root * ArmSystem._CAP_COS[c] - tan_root * ArmSystem._CAP_SIN[c]) * r_start

	var indices: PackedInt32Array = _get_ribbon_indices(m, start_cap)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, a._work_verts, a._work_cols)


static func draw_shifted_accent_chain(a: ArmSystem, canvas: CanvasItem, 	pts: PackedVector2Array, 	r_base: float, 	r_tip: float, 	width_ratio: float, 	shift_ratio: float, 	col: Color, 	prefer_top: bool) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var poly_cnt: int = n - 1
	if a._work_poly_pts.size() != poly_cnt:
		a._work_poly_pts.resize(poly_cnt)
	var out_n: int = 0
	var denom: float = float(n - 1)
	for j in range(0, n - 1):
		var seg_v: Vector2 = pts[j + 1] - pts[j]
		if seg_v.length_squared() <= 0.01:
			continue
		var seg_n := Vector2(-seg_v.y, seg_v.x).normalized()
		if (prefer_top and seg_n.y > 0.0) or ((not prefer_top) and seg_n.y < 0.0):
			seg_n = -seg_n
		var r0: float = lerpf(r_base, r_tip, pow(float(j) / denom, 0.85))
		a._work_poly_pts[out_n] = pts[j] + seg_n * (r0 * shift_ratio)
		out_n += 1
	if out_n >= 2:
		var line_pts := a._work_poly_pts.slice(0, out_n) if out_n < poly_cnt else a._work_poly_pts
		var avg_w: float = maxf(1.5, (r_base + r_tip) * 0.42 * width_ratio)
		canvas.draw_polyline(line_pts, col, avg_w, not a._is_web)


## Renders a 4-vertex-wide per-segment cel-shaded tentacle ribbon with upper wet highlight,
## core body tone, lower shadow band, and collar ambient occlusion near the neck root.
static func draw_shaded_ribbon(a: ArmSystem, canvas: CanvasItem, 	pts: PackedVector2Array, 	norms: PackedVector2Array, 	r_base: float, 	r_tip: float, 	body_col: Color, 	hi_col: Color, 	sh_col: Color, 	ao_strength: float, 	start_j: int = 0, 	start_cap: bool = true) -> void:
	var n: int = pts.size()
	if n < 2 or start_j >= n - 1:
		return
	var m: int = n - start_j
	var v_cnt: int = m * 4 + 6 + (6 if start_cap else 0)
	if a._work_verts.size() != v_cnt:
		a._work_verts.resize(v_cnt)
		a._work_cols.resize(v_cnt)

	var light_dir := Vector2(-0.35, -0.94)
	var denom: float = float(n - 1)
	var rim_lit: Color = body_col.lerp(hi_col, 0.52)
	var core_lit: Color = body_col.lerp(hi_col, 0.14)
	var cel_sh: Color = body_col.lerp(sh_col, 0.58)
	var ao_tint := Color(sh_col.r * 0.58, sh_col.g * 0.55, sh_col.b * 0.62, body_col.a)

	for k in range(m):
		var j: int = start_j + k
		var t_j: float = float(j) / denom
		var r_j: float = lerpf(r_base, r_tip, pow(t_j, 0.72))
		if k == 0 and not start_cap:
			r_j *= 0.76
		var nm: Vector2 = norms[j]
		var lk: float = clampf(nm.dot(light_dir), -1.0, 1.0)
		var w_pos: float = clampf(0.5 + 0.5 * lk, 0.0, 1.0)
		var c_pos: Color = cel_sh.lerp(rim_lit, w_pos)
		var c_neg: Color = cel_sh.lerp(rim_lit, 1.0 - w_pos)
		var c_mid_pos: Color = body_col.lerp(core_lit, w_pos)
		var c_mid_neg: Color = body_col.lerp(core_lit, 1.0 - w_pos)

		# Darken root vertices near the collar rim for seamless neck ambient occlusion.
		var ao_raw: float = clampf(float(j) / 3.2, 0.0, 1.0)
		var ao_w: float = (1.0 - ao_raw * ao_raw * (3.0 - 2.0 * ao_raw)) * ao_strength
		if ao_w > 0.001:
			c_pos = c_pos.lerp(ao_tint, ao_w)
			c_neg = c_neg.lerp(ao_tint, ao_w)
			c_mid_pos = c_mid_pos.lerp(ao_tint, ao_w)
			c_mid_neg = c_mid_neg.lerp(ao_tint, ao_w)

		var row: int = k * 4
		a._work_verts[row + 0] = pts[j] - nm * r_j
		a._work_verts[row + 1] = pts[j] - nm * (r_j * 0.24)
		a._work_verts[row + 2] = pts[j] + nm * (r_j * 0.24)
		a._work_verts[row + 3] = pts[j] + nm * r_j
		a._work_cols[row + 0] = c_neg
		a._work_cols[row + 1] = c_mid_neg
		a._work_cols[row + 2] = c_mid_pos
		a._work_cols[row + 3] = c_pos

	var tip_c_idx: int = m * 4
	var tip_pt: Vector2 = pts[n - 1]
	var tan_tip: Vector2 = (pts[n - 1] - pts[n - 2])
	tan_tip = tan_tip.normalized() if tan_tip.length_squared() > 0.001 else Vector2.DOWN
	var nm_tip: Vector2 = norms[n - 1]
	a._work_verts[tip_c_idx] = tip_pt
	a._work_cols[tip_c_idx] = body_col
	for c in range(5):
		a._work_verts[tip_c_idx + 1 + c] = tip_pt + (nm_tip * ArmSystem._CAP_COS[c] + tan_tip * ArmSystem._CAP_SIN[c]) * r_tip
		a._work_cols[tip_c_idx + 1 + c] = cel_sh.lerp(body_col, 0.55)

	if start_cap:
		var root_c_idx: int = tip_c_idx + 6
		var root_pt: Vector2 = pts[start_j]
		var r_start: float = lerpf(r_base, r_tip, pow(float(start_j) / denom, 0.72))
		var tan_root: Vector2 = (pts[start_j + 1] - pts[start_j])
		tan_root = tan_root.normalized() if tan_root.length_squared() > 0.001 else Vector2.DOWN
		var nm_root: Vector2 = norms[start_j]
		var r_col: Color = body_col.lerp(ao_tint, ao_strength)
		a._work_verts[root_c_idx] = root_pt
		a._work_cols[root_c_idx] = r_col
		for c in range(5):
			a._work_verts[root_c_idx + 1 + c] = root_pt + (-nm_root * ArmSystem._CAP_COS[c] - tan_root * ArmSystem._CAP_SIN[c]) * r_start
			a._work_cols[root_c_idx + 1 + c] = r_col

	var indices: PackedInt32Array = _get_ribbon4_indices(m, start_cap)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, a._work_verts, a._work_cols)


## Renders a UV-skinned hand-painted tentacle sprite bent smoothly along the 14-point arm spine.
## Automatically aligns dorsal skin (v = 0) outward/upward and suction cups (v = 1) inward/downward.
static func draw_textured_tentacle(a: ArmSystem, canvas: CanvasItem, 	pts: PackedVector2Array, 	norms: PackedVector2Array, 	tex: Texture2D, 	half_h: float, 	tint_col: Color, 	arm_idx: int = 0) -> void:
	var n: int = pts.size()
	if n < 2 or tex == null:
		return
	var v_cnt: int = n * 2
	if a._work_verts.size() != v_cnt:
		a._work_verts.resize(v_cnt)
		a._work_cols.resize(v_cnt)
	if a._work_uvs.size() != v_cnt:
		a._work_uvs.resize(v_cnt)
	a._work_cols.fill(tint_col)

	var avg_n := Vector2.ZERO
	for nm in norms:
		avg_n += nm
	avg_n = avg_n.normalized() if avg_n.length_squared() > 0.001 else Vector2.DOWN
	var dorsal_pref: Vector2
	if absf(avg_n.x) > absf(avg_n.y) * 0.95:
		var mid_pt: Vector2 = pts[int(n / 2)] * 0.65 + pts[n - 1] * 0.35
		var dx_out: float = mid_pt.x - a.cached_neck_pos.x
		var out_x: float = signf(dx_out) if absf(dx_out) > 6.0 else (-a.cached_facing if arm_idx in [0, 1, 4, 5] else a.cached_facing)
		dorsal_pref = Vector2(out_x * 0.92, -0.38)
	else:
		dorsal_pref = Vector2(a.cached_facing * 0.25, -1.0)
	var neg_is_dorsal: bool = ((-avg_n).dot(dorsal_pref) >= 0.0)
	var v_neg: float = 0.0 if neg_is_dorsal else 1.0
	var v_pos: float = 1.0 if neg_is_dorsal else 0.0

	var denom: float = float(n - 1)
	for j in range(n):
		var sm_n: Vector2 = norms[j]
		if j > 0 and j < n - 1:
			sm_n = (norms[j - 1] + norms[j] * 2.0 + norms[j + 1]).normalized()
		elif j == n - 1 and n >= 2:
			sm_n = (norms[n - 2] + norms[n - 1]).normalized()
		var u: float = float(j) / denom
		var hw_j: float = lerpf(half_h * 1.12, half_h * 0.64, u * u)
		if j == 0:
			hw_j *= 0.90
		elif j == 1:
			hw_j *= 0.98
		a._work_verts[j * 2] = pts[j] - sm_n * hw_j
		a._work_verts[j * 2 + 1] = pts[j] + sm_n * hw_j
		a._work_uvs[j * 2] = Vector2(u, v_neg)
		a._work_uvs[j * 2 + 1] = Vector2(u, v_pos)

	var indices: PackedInt32Array = _get_tex_ribbon_indices(n)
	RenderingServer.canvas_item_add_triangle_array(
		canvas.get_canvas_item(),
		indices,
		a._work_verts,
		a._work_cols,
		a._work_uvs,
		PackedInt32Array(),
		PackedFloat32Array(),
		tex.get_rid()
	)


## Draws a smooth muscular interbrachial crown tucked cleanly under the head so all 8 arms flow out seamlessly.
static func draw_body_core(a: ArmSystem, canvas: CanvasItem, 	colors: Dictionary, 	style: String, 	body_scale: float, 	alpha_mult: float) -> void:
	var npos: Vector2 = a.cached_neck_pos
	var hw: float = a.cached_collar_half_w * 0.92
	var s: float = body_scale
	var core_col: Color = colors["body"].lerp(colors["shadow"], 0.62)
	if style == "fire":
		core_col = colors["shadow"].darkened(0.72)
	elif style == "blue_ringed":
		core_col = core_col.lerp(colors["ink"].darkened(0.45), 0.72)
	elif style == "earth":
		core_col = colors["body"].lerp(colors["shadow"], 0.68).darkened(0.18)
	elif style == "kraken":
		core_col = colors["shadow"].darkened(0.42)
	elif style == "mimic":
		core_col = colors["body"].lerp(colors["shadow"], 0.56)
	core_col.a *= alpha_mult
	var vert_r: float = (22.0 if not a.cached_grounded else 16.0) * s
	var pouch := PackedVector2Array()
	var steps: int = 12
	for k in range(steps + 1):
		var ang: float = lerpf(-0.25 * PI, 1.25 * PI, float(k) / float(steps))
		var rx: float = cos(ang) * hw
		var ry: float = sin(ang) * vert_r - 4.0 * s
		var rel: Vector2 = Vector2(rx, ry) * a.cached_mantle_squash
		pouch.append(npos + rel.rotated(a.cached_mantle_tilt))
	canvas.draw_colored_polygon(pouch, core_col)


## Draws the muscular scalloped webbing skirt and dark collar cavity shadow anchoring arms to the neck rim.
static func draw_collar_webbing(a: ArmSystem, canvas: CanvasItem, 	colors: Dictionary, 	body_scale: float, 	alpha_mult: float, 	style: String = "") -> void:
	var npos: Vector2 = a.cached_neck_pos
	var hw: float = a.cached_collar_half_w * 0.92
	var s: float = body_scale
	var web_fill: Color = colors["body"].lerp(colors["shadow"], 0.44)
	if style == "fire":
		web_fill = colors["shadow"].darkened(0.68)
	elif style == "blue_ringed":
		web_fill = colors["body"].lerp(colors["ink"].darkened(0.45), 0.72)
	elif style == "earth":
		web_fill = colors["body"].lerp(colors["shadow"], 0.65).darkened(0.16)
	elif style == "kraken":
		web_fill = colors["shadow"].darkened(0.40)
	web_fill.a *= alpha_mult
	var web_rim: Color = Color(0.05, 0.025, 0.08, 0.88 * alpha_mult).lerp(Color(colors["shadow"].r, colors["shadow"].g, colors["shadow"].b, 0.88 * alpha_mult), 0.35)
	var skirt := PackedVector2Array([
		npos + Vector2(-hw, -2.0 * s),
		npos + Vector2(-hw * 0.56, 13.0 * s),
		npos + Vector2(-hw * 0.22, 10.5 * s),
		npos + Vector2(0.0, 15.0 * s),
		npos + Vector2(hw * 0.22, 10.5 * s),
		npos + Vector2(hw * 0.56, 13.0 * s),
		npos + Vector2(hw, -2.0 * s),
	])
	for k in range(skirt.size()):
		var rel: Vector2 = skirt[k] - npos
		rel *= a.cached_mantle_squash
		skirt[k] = npos + rel.rotated(a.cached_mantle_tilt)
	canvas.draw_colored_polygon(skirt, web_fill)
	canvas.draw_polyline(skirt, web_rim, maxf(1.8, 2.2 * s), not a._is_web)

	# Dark neck-cavity occlusion shadow tucked right under the painted collar rim.
	var cavity_col := Color(0.04, 0.02, 0.07, 0.56 * alpha_mult)
	var cav := PackedVector2Array([
		npos + Vector2(-hw * 0.92, -1.5 * s).rotated(a.cached_mantle_tilt),
		npos + Vector2(-hw * 0.45, 5.8 * s).rotated(a.cached_mantle_tilt),
		npos + Vector2(hw * 0.45, 5.8 * s).rotated(a.cached_mantle_tilt),
		npos + Vector2(hw * 0.92, -1.5 * s).rotated(a.cached_mantle_tilt),
	])
	canvas.draw_colored_polygon(cav, cavity_col)


## Renders background, passive, active attack/grapple, or guard arm layers (supports painted Mantle-Crown Sandwich).
static func draw_arm_layer(a: ArmSystem, canvas: CanvasItem, 	pass_mode: int, 	colors: Dictionary, 	style: String, 	body_scale: float, 	is_active_attack: bool, 	arm_thickness: float = 1.0, 	alpha_mult: float = 1.0, 	tentacle_tex: Texture2D = null) -> void:
	# pass_mode:
	#   0 = BACK (0..3 behind torso/mantle) + body core
	#   1 = FRONT_PASSIVE (4..7 locomotion/idle behind mantle)
	#   2 = FRONT_ACTIVE (4..7 all ATTACK/GUARD/GRAPPLE in front, for unmigrated fighters)
	#   3 = FRONT_ATTACK_BEHIND_HEAD (4..7 ATTACK/GRAPPLE behind painted head yet over legs)
	#   4 = FRONT_GUARD_ONLY (4..7 GUARD in front of painted head)
	var is_front_layer: bool = (pass_mode != 0)
	var start_idx: int = 4 if is_front_layer else 0
	var end_idx: int = 8 if is_front_layer else 4

	var use_tex: bool = (tentacle_tex != null)
	if use_tex:
		var back_tint := Color(0.72, 0.70, 0.78, alpha_mult)
		var front_tint := Color(1.0, 1.0, 1.0, alpha_mult)
		var depth_thick_t: float = 1.0 if is_front_layer else 0.88
		var eff_thick: float = pow(maxf(arm_thickness, 0.5), 0.52)
		for i in range(start_idx, end_idx):
			var pts: PackedVector2Array = a.points[i]
			var role: int = a.roles[i]
			var is_combat_front: bool = role in [ArmSystem.Role.ATTACK, ArmSystem.Role.GUARD, ArmSystem.Role.GRAPPLE]
			if pass_mode == 1 and is_combat_front:
				continue
			if pass_mode == 2 and not is_combat_front:
				continue
			if pass_mode == 3 and not (role in [ArmSystem.Role.ATTACK, ArmSystem.Role.GRAPPLE]):
				continue
			if pass_mode == 4 and role != ArmSystem.Role.GUARD:
				continue
			var norms: PackedVector2Array = compute_normals(a, pts)
			var hh: float = 15.4 * body_scale * eff_thick * depth_thick_t
			var t_col: Color = front_tint if is_front_layer else back_tint
			if role == ArmSystem.Role.ATTACK and is_active_attack:
				t_col = Color(minf(1.12, t_col.r * 1.08), minf(1.12, t_col.g * 1.06), minf(1.12, t_col.b * 1.04), alpha_mult)
			elif role == ArmSystem.Role.ENTANGLED:
				t_col = t_col.lerp(Color(0.75, 0.45, 1.0, alpha_mult), 0.38)
			draw_textured_tentacle(a, canvas, pts, norms, tentacle_tex, hh, t_col, i)
			if role == ArmSystem.Role.GRAPPLE and pts.size() >= ArmSystem.POINTS_PER_ARM:
				var gp: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 2]
				var g_col: Color = colors["accent"]
				if GameState.tex_glow != null:
					var gg: float = 18.0 * body_scale
					canvas.draw_texture_rect(GameState.tex_glow, Rect2(gp.x - gg, gp.y - gg, gg * 2.0, gg * 2.0), false, Color(g_col.r, g_col.g, g_col.b, 0.56 * alpha_mult))
				if GameState.tex_vortex_ring != null:
					var gw: float = 16.0 * body_scale
					var gh: float = 10.0 * body_scale
					canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(gp.x - gw, gp.y - gh, gw * 2.0, gh * 2.0), false, Color(g_col.lerp(Color.WHITE, 0.35).r, g_col.lerp(Color.WHITE, 0.35).g, g_col.lerp(Color.WHITE, 0.35).b, 0.85 * alpha_mult))
				else:
					canvas.draw_arc(gp, 12.0 * body_scale, 0.0, TAU, 12 if a._is_web else 18, Color(g_col.r, g_col.g, g_col.b, 0.78 * alpha_mult), 2.6, not a._is_web)
		if pass_mode == 0:
			draw_body_core(a, canvas, colors, style, body_scale, alpha_mult)
		if pass_mode == 1:
			draw_collar_webbing(a, canvas, colors, body_scale, alpha_mult, style)
		return

	var base_col: Color = colors["body"] if is_front_layer else colors["body"].darkened(0.24)
	if style == "fire":
		# Charred basalt arm tone matches Blaze's painted volcanic dome while keeping magma cracks vivid.
		base_col = base_col.lerp(colors["shadow"].darkened(0.42), 0.52)
	elif style == "blue_ringed":
		# Deep midnight-navy arm tone matches Spark's painted blue-ringed head across all palettes.
		base_col = base_col.lerp(colors["ink"].darkened(0.32), 0.72)
	base_col.a *= alpha_mult
	var hi_col: Color = colors["highlight"] if is_front_layer else colors["highlight"].darkened(0.22)
	if style == "blue_ringed":
		hi_col = hi_col.lerp(colors["accent"], 0.45)
	hi_col.a *= alpha_mult
	var shadow_col: Color = colors["shadow"]
	if style == "blue_ringed":
		shadow_col = shadow_col.lerp(colors["ink"].darkened(0.55), 0.78)
	shadow_col.a *= alpha_mult
	var ink_black := Color(0.055, 0.03, 0.085, alpha_mult)
	var outline_col: Color = ink_black.lerp(Color(shadow_col.r, shadow_col.g, shadow_col.b, alpha_mult), 0.34)
	var sucker_col: Color = colors["sucker"] if is_front_layer else colors["sucker"].darkened(0.18)
	sucker_col.a *= alpha_mult
	var accent_col: Color = colors["accent"]
	accent_col.a *= alpha_mult

	var depth_thick: float = 1.0 if is_front_layer else 0.88

	for i in range(start_idx, end_idx):
		var pts: PackedVector2Array = a.points[i]
		var role: int = a.roles[i]
		var is_combat_front: bool = role in [ArmSystem.Role.ATTACK, ArmSystem.Role.GUARD, ArmSystem.Role.GRAPPLE]
		if pass_mode == 1 and is_combat_front:
			continue
		if pass_mode == 2 and not is_combat_front:
			continue
		var norms: PackedVector2Array = compute_normals(a, pts)
		var arm_col: Color = base_col
		if role == ArmSystem.Role.ATTACK and is_active_attack:
			arm_col = base_col.lightened(0.12)
		elif role == ArmSystem.Role.GRAPPLE:
			arm_col = base_col.lerp(accent_col, 0.22)
		elif role == ArmSystem.Role.ENTANGLED:
			arm_col = base_col.lerp(Color("#a855f7"), 0.42)
		elif role == ArmSystem.Role.WALL_CLING:
			arm_col = base_col.lerp(accent_col, 0.16)

		# 1. Crisp comic ink silhouette outline + single-pass 3-band cel-shaded body with collar AO
		var thick: float = body_scale * arm_thickness * depth_thick
		var r_base: float = 9.4 * thick
		var r_tip: float = 1.45 * thick
		var out_start: int = 1 if pass_mode == 2 else 0
		var use_start_cap: bool = (pass_mode != 2)
		var out_pad_b: float = (2.35 if a._is_web else 1.75) * thick
		var out_pad_t: float = (1.65 if a._is_web else 1.25) * thick
		var out_alpha: float = ((0.94 if is_front_layer else 0.78) if a._is_web else (0.86 if is_front_layer else 0.62)) * alpha_mult
		var inner_arm_out := Color(outline_col.r, outline_col.g, outline_col.b, out_alpha)
		var ao_strength: float = 0.0 if pass_mode == 2 else (0.68 if is_front_layer else 0.80)

		draw_tapered_capsule_chain(a, canvas, pts, norms, r_base + out_pad_b, r_tip + out_pad_t, inner_arm_out, out_start, use_start_cap)
		draw_shaded_ribbon(a, canvas, pts, norms, r_base, r_tip, arm_col, hi_col, shadow_col, ao_strength, 0, use_start_cap)

		# 2. Species-specific painted markings & ink-rimmed suction cups
		var aa: bool = not a._is_web
		for j in range(1, ArmSystem.POINTS_PER_ARM - 1):
			var t0: float = float(j) / float(ArmSystem.POINTS_PER_ARM - 1)
			var rad: float = lerpf(r_base, r_tip, pow(t0, 0.72))
			var pt: Vector2 = pts[j]
			var nm: Vector2 = norms[j]

			if style == "titan" and j >= 2 and j <= 10 and j % 2 == 0:
				var up_n_t: Vector2 = nm if nm.y <= 0.0 else -nm
				var sp_pos: Vector2 = pt + up_n_t * (rad * 0.24)
				canvas.draw_circle(sp_pos, rad * 0.36, Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.56 * alpha_mult))
				if j % 4 == 0:
					canvas.draw_circle(pt - up_n_t * (rad * 0.16), rad * 0.24, Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.45 * alpha_mult))

			if style == "mimic" and j % 2 == 1:
				var band_a: Vector2 = pt + nm * (rad * 0.86)
				var band_b: Vector2 = pt - nm * (rad * 0.86)
				canvas.draw_line(band_a, band_b, Color(outline_col.r, outline_col.g, outline_col.b, 0.85 * alpha_mult), maxf(2.6, rad * 0.58), aa)

			if style == "dumbo" and j >= ArmSystem.POINTS_PER_ARM - 4:
				var g_a: float = 0.42 + 0.30 * sin(a.anim_time * 7.0 + float(i))
				canvas.draw_circle(pt, rad * 1.05, Color(accent_col.r, accent_col.g, accent_col.b, g_a * 0.40))
				canvas.draw_circle(pt, rad * 0.65, accent_col)

			if style == "blue_ringed" and (j == 2 or j == 5 or j == 8):
				var pulse: float = 0.72 + 0.28 * sin(a.anim_time * 10.0 + float(i) + float(j))
				canvas.draw_circle(pt, rad * 0.68, Color(0.02, 0.08, 0.18, 0.85))
				canvas.draw_arc(pt, rad * 0.52, 0.0, TAU, 10 if a._is_web else 14, Color(accent_col.r, accent_col.g, accent_col.b, pulse), 2.2 * body_scale, aa)
				if not a._is_web:
					canvas.draw_arc(pt, rad * 0.76, 0.0, TAU, 14, Color(accent_col.r, accent_col.g, accent_col.b, pulse * 0.35), 1.8 * body_scale, true)

			if style == "kraken" and (j == 3 or j == 6 or j == 9):
				var tangent_k := Vector2(-nm.y, nm.x)
				var r_col := Color(0.75, 0.42, 1.0, 0.82 * alpha_mult)
				canvas.draw_line(pt - tangent_k * (rad * 0.55), pt + tangent_k * (rad * 0.55), r_col, 1.8 * body_scale, aa)
				canvas.draw_line(pt - nm * (rad * 0.40), pt + nm * (rad * 0.40), r_col, 1.4 * body_scale, aa)

			if style == "air" and j >= 4 and j % 3 == 1:
				var sw_a: float = a.anim_time * 7.0 + float(i) + float(j) * 0.5
				canvas.draw_arc(pt, rad * 1.12, sw_a, sw_a + PI * 1.15, 8 if a._is_web else 10, Color(0.88, 0.99, 1.0, 0.65 * alpha_mult), 1.9 * body_scale, aa)
				canvas.draw_arc(pt, rad * 0.78, sw_a + PI, sw_a + PI * 1.8, 6 if a._is_web else 8, Color(accent_col.r, accent_col.g, accent_col.b, 0.62 * alpha_mult), 1.6 * body_scale, aa)
			elif style == "earth" and (j == 3 or j == 6 or j == 9):
				# Organic contoured granite ridge plate + glowing emerald vein with comic ink rim
				var tangent_v := Vector2(-nm.y, nm.x)
				var up_n: Vector2 = nm if nm.y <= 0.0 else -nm
				var pr: float = rad * 0.86
				var ridge_poly := PackedVector2Array([
					pt - tangent_v * (pr * 0.82) - up_n * (pr * 0.12),
					pt - tangent_v * (pr * 0.50) + up_n * (pr * 0.84),
					pt + tangent_v * (pr * 0.50) + up_n * (pr * 0.84),
					pt + tangent_v * (pr * 0.82) - up_n * (pr * 0.12),
					pt + tangent_v * (pr * 0.46) - up_n * (pr * 0.42),
					pt - tangent_v * (pr * 0.46) - up_n * (pr * 0.42),
				])
				canvas.draw_colored_polygon(ridge_poly, base_col.darkened(0.24))
				canvas.draw_polyline(ridge_poly, Color(outline_col.r, outline_col.g, outline_col.b, 0.75 * alpha_mult), 1.4 * body_scale, aa)
				canvas.draw_line(
					pt - tangent_v * (pr * 0.48) + up_n * (pr * 0.18),
					pt + tangent_v * (pr * 0.48) + up_n * (pr * 0.18),
					Color(accent_col.r, accent_col.g, accent_col.b, 0.88 * alpha_mult),
					1.7 * body_scale,
					aa
				)
			elif style == "fire" and j >= 2 and j <= ArmSystem.POINTS_PER_ARM - 2:
				var next_pt: Vector2 = pts[j + 1]
				var zig: Vector2 = nm * (rad * (0.28 if j % 2 == 0 else -0.26))
				var n_zig: Vector2 = norms[j + 1] * (rad * (-0.24 if j % 2 == 0 else 0.24))
				canvas.draw_line(pt + zig, next_pt + n_zig, Color(1.0, 0.42, 0.04, 0.88 * alpha_mult), maxf(2.0, rad * 0.34), aa)
				canvas.draw_line(pt + zig, next_pt + n_zig, Color(1.0, 0.90, 0.36, 0.85 * alpha_mult), maxf(1.1, rad * 0.15), aa)
			elif style == "water" and j >= 3 and j % 2 == 0:
				canvas.draw_arc(pt, rad * 0.86, -PI * 0.8, 0.2, 6 if a._is_web else 8, Color(0.84, 0.99, 1.0, 0.70 * alpha_mult), 1.9 * body_scale, aa)
				canvas.draw_circle(pt + nm * (rad * 0.42), rad * 0.28, Color(1.0, 1.0, 1.0, 0.74 * alpha_mult))

			if j >= 3 and j % 2 == 1:
				var down_n: Vector2 = nm if nm.y >= 0.0 else -nm
				var cup_pos: Vector2 = pt + down_n * (rad * 0.76)
				var cup_r: float = clampf(rad * 0.27, 1.5, 2.9 * body_scale)
				var c_col: Color = accent_col if role == ArmSystem.Role.GRAPPLE else sucker_col
				var rim_col := Color(outline_col.r, outline_col.g, outline_col.b, 0.78 * alpha_mult)
				if GameState.tex_sucker != null:
					var sr: float = cup_r + 0.65
					canvas.draw_circle(cup_pos, sr + 0.6, rim_col)
					canvas.draw_texture_rect(GameState.tex_sucker, Rect2(cup_pos.x - sr, cup_pos.y - sr, sr * 2.0, sr * 2.0), false, c_col)
				else:
					canvas.draw_circle(cup_pos, cup_r + 0.85, rim_col)
					canvas.draw_circle(cup_pos, cup_r, c_col)

	# Draw muscular collar webbing skirt cleanly over the passive arm roots right behind the painted collar rim.
	if pass_mode == 1:
		draw_collar_webbing(a, canvas, colors, body_scale, alpha_mult, style)


## Draws stylized elemental smear ribbons along active strike history curves without body-outline contamination.
static func draw_arm_vfx_overlay(a: ArmSystem, canvas: CanvasItem, 	colors: Dictionary, 	body_scale: float, 	is_active_attack: bool, 	is_anchored: bool, 	is_all_free_air: bool = false, 	guard_ratio: float = 1.0, 	style: String = "", 	is_heavy_or_super: bool = false, 	is_ex_or_super: bool = false) -> void:
	## Draws glowing attack slash smears & stance rings OUTSIDE CanvasGroup silhouette outline.
	var accent_col: Color = colors["accent"]
	var smear_col: Color = accent_col.lerp(Color("#fde047"), 0.45) if is_ex_or_super else accent_col
	var aa: bool = not a._is_web
	var w_mult: float = 1.35 if (is_heavy_or_super or is_ex_or_super) else 1.0
	var glow_tex: Texture2D = GameState.tex_glow
	var spark_tex: Texture2D = GameState.tex_spark_star
	var shock_tex: Texture2D = GameState.tex_shock_ring
	var vortex_tex: Texture2D = GameState.tex_vortex_ring
	var bolt_tex: Texture2D = GameState.tex_lightning_bolt
	var mist_tex: Texture2D = GameState.tex_mist_puff
	var blot_tex: Texture2D = GameState.tex_ink_blot
	var bub_tex: Texture2D = GameState.tex_bubble

	for i in range(ArmSystem.ARM_COUNT):
		var pts: PackedVector2Array = a.points[i]
		var role: int = a.roles[i]
		var hist: Array = a.tip_history[i]
		var m_hist: Array = a.mid_history[i]
		if role == ArmSystem.Role.ATTACK and is_active_attack and hist.size() >= 2:
			var trail_pts := PackedVector2Array()
			var inner_pts := PackedVector2Array()
			var mid_idx: int = int(ArmSystem.POINTS_PER_ARM * 0.55)
			trail_pts.append(pts[ArmSystem.POINTS_PER_ARM - 1])
			inner_pts.append(pts[mid_idx])
			var pair_cnt: int = mini(hist.size(), m_hist.size())
			for k in range(pair_cnt):
				trail_pts.append(hist[k])
				inner_pts.append(m_hist[k])
			var tip_now: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 1]
			var pt_cnt: int = trail_pts.size()
			var seg_cnt: int = pt_cnt - 1
			var arc_len: float = 0.0
			for k in range(seg_cnt):
				arc_len += trail_pts[k].distance_to(trail_pts[k + 1])

			# Continuous 3-layer swept crescent smear ribbon bridging tip_history and mid_history
			if pt_cnt >= 2 and arc_len >= 6.0:
				var v_cnt: int = pt_cnt * 2
				if a._smear_verts.size() != v_cnt:
					a._smear_verts.resize(v_cnt)
					a._smear_cols.resize(v_cnt)
				var s_idx: PackedInt32Array = _get_smear_indices(pt_cnt)
				var inv_seg: float = 1.0 / float(maxi(1, seg_cnt))
				var boost_px: float = 10.0 * body_scale * (w_mult - 0.85)
				for k in range(pt_cnt):
					var tk: float = float(k) * inv_seg
					var fade: float = pow(1.0 - tk, 1.35)
					var out_p: Vector2 = trail_pts[k]
					var in_p: Vector2 = inner_pts[k]
					var rad_v: Vector2 = out_p - in_p
					var rad_len: float = rad_v.length()
					if rad_len > 0.5:
						out_p += (rad_v / rad_len) * (boost_px * fade)
					var c_out := Color(smear_col.r, smear_col.g, smear_col.b, 0.78 * fade)
					var c_in := Color(smear_col.r, smear_col.g, smear_col.b, 0.14 * fade)
					a._smear_verts[k * 2] = out_p
					a._smear_verts[k * 2 + 1] = in_p.lerp(out_p, tk * 0.65)
					a._smear_cols[k * 2] = c_out
					a._smear_cols[k * 2 + 1] = c_in
				RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), s_idx, a._smear_verts, a._smear_cols)

				# Layer 2: inner white-hot leading crescent core
				for k in range(pt_cnt):
					var tk: float = float(k) * inv_seg
					var fade: float = pow(1.0 - tk, 1.5)
					var out_p: Vector2 = trail_pts[k]
					var in_p: Vector2 = inner_pts[k]
					var core_in: Vector2 = in_p.lerp(out_p, 0.68 + tk * 0.24)
					a._smear_verts[k * 2] = out_p
					a._smear_verts[k * 2 + 1] = core_in
					a._smear_cols[k * 2] = Color(1.0, 0.99, 0.92, 0.85 * fade)
					a._smear_cols[k * 2 + 1] = Color(1.0, 0.98, 0.86, 0.0)
				RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), s_idx, a._smear_verts, a._smear_cols)

				# Layer 3: crisp dark comic ink outer contour + white-hot leading-edge gleam
				var ink_pts := PackedVector2Array()
				var edge_cnt: int = mini(pt_cnt, 5)
				ink_pts.resize(edge_cnt)
				for k in range(edge_cnt):
					ink_pts[k] = trail_pts[k]
				canvas.draw_polyline(ink_pts, Color(0.06, 0.03, 0.10, 0.52), maxf(1.8, 2.8 * body_scale), aa)
				if edge_cnt >= 2:
					var lead_pts := PackedVector2Array()
					var l_cnt: int = mini(edge_cnt, 3)
					lead_pts.resize(l_cnt)
					for k in range(l_cnt):
						lead_pts[k] = trail_pts[k]
					canvas.draw_polyline(lead_pts, Color(1.0, 0.99, 0.94, 0.82), maxf(1.4, 2.2 * body_scale), aa)

			# Signature elemental painterly crest overlays along active strike arc (kept crisp and sparing)
			var n_smear: int = mini(seg_cnt, 2)
			match style:
				"blue_ringed":
					if bolt_tex != null:
						for k in range(n_smear):
							var p0: Vector2 = trail_pts[k]
							var p1: Vector2 = trail_pts[k + 1]
							var dv: Vector2 = p1 - p0
							var bl: float = maxf(26.0 * body_scale, dv.length() * 1.45)
							var bh: float = 18.0 * body_scale * w_mult
							var a_e: float = (1.0 - float(k) / float(n_smear)) * 0.95
							canvas.draw_set_transform((p0 + p1) * 0.5, dv.angle() + sin(a.anim_time * 32.0 + float(k)) * 0.18, Vector2.ONE)
							canvas.draw_texture_rect(bolt_tex, Rect2(-bl * 0.5, -bh * 0.5, bl, bh), false, Color(0.99, 0.92, 0.35, a_e))
						canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				"fire":
					for k in range(n_smear):
						var a_f: float = (1.0 - float(k) / float(n_smear)) * 0.82
						var ms: float = (20.0 - float(k) * 3.5) * body_scale * w_mult
						if mist_tex != null:
							canvas.draw_texture_rect(mist_tex, Rect2(trail_pts[k].x - ms, trail_pts[k].y - ms, ms * 2.0, ms * 2.0), false, Color(1.0, 0.42, 0.08, a_f))
						if glow_tex != null:
							canvas.draw_texture_rect(glow_tex, Rect2(trail_pts[k].x - ms * 0.8, trail_pts[k].y - ms * 0.8, ms * 1.6, ms * 1.6), false, Color(1.0, 0.88, 0.28, a_f * 0.72))
				"water":
					for k in range(n_smear):
						var a_w: float = (1.0 - float(k) / float(n_smear)) * 0.88
						var bs: float = (10.0 - float(k) * 1.8) * body_scale * w_mult
						if bub_tex != null:
							canvas.draw_texture_rect(bub_tex, Rect2(trail_pts[k + 1].x - bs, trail_pts[k + 1].y - bs, bs * 2.0, bs * 2.0), false, Color(0.84, 0.98, 1.0, a_w))
				"earth", "titan":
					if spark_tex != null:
						for k in range(mini(seg_cnt, 2)):
							var sp_s: float = (16.0 - float(k) * 4.0) * body_scale * w_mult
							var col_e: Color = Color("#fde047") if style == "titan" else (Color("#4ade80") if k == 0 else Color("#fbbf24"))
							canvas.draw_set_transform(trail_pts[k + 1], a.anim_time * 8.0 + float(k), Vector2.ONE)
							canvas.draw_texture_rect(spark_tex, Rect2(-sp_s, -sp_s, sp_s * 2.0, sp_s * 2.0), false, col_e)
						canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				"air":
					if mist_tex != null:
						for k in range(n_smear):
							var a_air: float = (1.0 - float(k) / float(n_smear)) * 0.72
							var ms_a: float = (18.0 - float(k) * 3.0) * body_scale * w_mult
							canvas.draw_texture_rect(mist_tex, Rect2(trail_pts[k].x - ms_a, trail_pts[k].y - ms_a, ms_a * 2.0, ms_a * 2.0), false, Color(0.75, 0.98, 0.88, a_air))
				"mimic", "dumbo", "kraken":
					for k in range(n_smear):
						var a_v: float = (1.0 - float(k) / float(n_smear)) * 0.78
						var vs: float = (19.0 - float(k) * 3.0) * body_scale * w_mult
						if blot_tex != null:
							canvas.draw_texture_rect(blot_tex, Rect2(trail_pts[k].x - vs, trail_pts[k].y - vs, vs * 2.0, vs * 2.0), false, Color(0.28, 0.08, 0.45, a_v))

			if glow_tex != null:
				var gs: float = (22.0 if is_heavy_or_super else 18.0) * body_scale
				canvas.draw_texture_rect(glow_tex, Rect2(tip_now.x - gs, tip_now.y - gs, gs * 2.0, gs * 2.0), false, Color(accent_col.r, accent_col.g, accent_col.b, 0.78))
			if spark_tex != null:
				var ss: float = (16.0 if is_heavy_or_super else 12.0) * body_scale
				canvas.draw_set_transform(tip_now, a.anim_time * 12.0 + float(i), Vector2.ONE)
				canvas.draw_texture_rect(spark_tex, Rect2(-ss, -ss, ss * 2.0, ss * 2.0), false, Color(1.0, 1.0, 1.0, 0.95))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if is_anchored and role == ArmSystem.Role.LOCOMOTION:
			var tip_pt: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 1]
			if glow_tex != null:
				var ar: float = 7.5 * body_scale
				canvas.draw_texture_rect(glow_tex, Rect2(tip_pt.x - ar, tip_pt.y - ar * 0.65, ar * 2.0, ar * 1.3), false, Color(1.0, 0.88, 0.38, 0.34))
		elif role == ArmSystem.Role.WALL_CLING:
			var w_pt: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 1]
			if shock_tex != null:
				var rp: float = fmod(a.anim_time * 2.2 + float(i) * 0.25, 1.0)
				var rr: float = (9.0 + rp * 13.0) * body_scale
				canvas.draw_texture_rect(shock_tex, Rect2(w_pt.x - rr, w_pt.y - rr, rr * 2.0, rr * 2.0), false, Color(0.55, 0.94, 1.0, (1.0 - rp) * 0.82))
			if glow_tex != null:
				var wg: float = 9.0 * body_scale
				canvas.draw_texture_rect(glow_tex, Rect2(w_pt.x - wg, w_pt.y - wg, wg * 2.0, wg * 2.0), false, Color("#fde047", 0.72))
		elif role == ArmSystem.Role.ENTANGLED:
			var e_p: float = 0.72 + 0.28 * sin(a.anim_time * 16.0 + float(i))
			var e_mid: Vector2 = pts[int(ArmSystem.POINTS_PER_ARM * 0.65)]
			var prev_e: Vector2 = pts[maxi(0, int(ArmSystem.POINTS_PER_ARM * 0.65) - 1)]
			var tang_e: float = (e_mid - prev_e).angle()
			if vortex_tex != null:
				canvas.draw_set_transform(e_mid, tang_e + PI * 0.5, Vector2.ONE)
				var vw: float = 18.0 * body_scale
				var vh: float = 11.0 * body_scale
				canvas.draw_texture_rect(vortex_tex, Rect2(-vw, -vh, vw * 2.0, vh * 2.0), false, Color(0.75, 0.38, 1.0, 0.92 * e_p))
				canvas.draw_set_transform(e_mid, tang_e + PI * 0.5 + sin(a.anim_time * 8.0) * 0.25, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(vortex_tex, Rect2(-vw * 0.85, -vh * 0.85, vw * 1.7, vh * 1.7), false, Color(0.22, 0.78, 0.98, 0.82 * e_p))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if spark_tex != null:
				var es: float = 9.0 * body_scale * e_p
				canvas.draw_texture_rect(spark_tex, Rect2(e_mid.x - es, e_mid.y - es, es * 2.0, es * 2.0), false, Color("#e879f9", 0.90))
		elif role == ArmSystem.Role.GUARD:
			var g_pt: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 3]
			var g_col: Color = Color(0.35, 0.96, 1.0, 0.72)
			if guard_ratio < 0.25:
				var gp: float = 0.58 + 0.42 * sin(a.anim_time * 24.0)
				g_col = Color(1.0, 0.24, 0.30, 0.95 * gp)
			elif guard_ratio < 0.55:
				g_col = Color(1.0, 0.74, 0.22, 0.84)
			if shock_tex != null:
				var gr: float = 15.0 * body_scale
				canvas.draw_texture_rect(shock_tex, Rect2(g_pt.x - gr, g_pt.y - gr, gr * 2.0, gr * 2.0), false, g_col)
			if guard_ratio < 0.25 and spark_tex != null:
				var cs: float = 10.0 * body_scale
				canvas.draw_texture_rect(spark_tex, Rect2(g_pt.x - cs, g_pt.y - cs, cs * 2.0, cs * 2.0), false, Color.WHITE)
		elif is_all_free_air and role == ArmSystem.Role.IDLE:
			var air_pt: Vector2 = pts[ArmSystem.POINTS_PER_ARM - 1]
			var sp_a: float = 0.35 + 0.25 * sin(a.anim_time * 10.0 + float(i))
			if spark_tex != null:
				var asz: float = 6.5 * body_scale
				canvas.draw_texture_rect(spark_tex, Rect2(air_pt.x - asz, air_pt.y - asz, asz * 2.0, asz * 2.0), false, Color(accent_col.r, accent_col.g, accent_col.b, sp_a))


