class_name ArmSystem
extends RefCounted
## UV-skinned hand-painted 8-arm biomechanics system (with procedural cel-shaded fallback),
## metachronal 4-leg octopus walking gait, inward-tucked Mantle-Crown Sandwich strike roots,
## wave-propagated chain physics, and 3-phase airborne & projectile-cast choreography.

enum Role {
	LOCOMOTION, # Gripping/walking on seafloor
	IDLE,       # Free floating martial-arts guard/ready
	ATTACK,     # Actively winding up or whipping in an attack
	GUARD,      # Curled in front of head/body as tentacle shield
	GRAPPLE,    # Latched onto opponent with suction cups
	ENTANGLED,  # Coiled/bound by enemy counter/clash
	WALL_CLING, # Latched onto arena edge via suction cups
}

const ARM_COUNT: int = 8
const POINTS_PER_ARM: int = 14

# Arm state arrays (size 8)
var roles: Array[int] = []
var points: Array = [] # Array of PackedVector2Array (each length POINTS_PER_ARM)
var tip_history: Array = [] # Array of Array[Vector2] (last 7 tip positions for anime slash smears)
var mid_history: Array = [] # Array of Array[Vector2] (mid-arm points for filled smear ribbons)
var walk_phase: float = 0.0
var gait_phase: float = 0.0
var walk_blend: float = 0.0
var anim_time: float = 0.0

# World-space IK foot-planting state (prevents foot sliding & syncs steps to terrain)
var planted_world: Array[Vector2] = []
var step_start_world: Array[Vector2] = []
var step_target_world: Array[Vector2] = []
var step_t: Array[float] = []
var step_initialized: Array[bool] = []
var _prev_gait_swing: Array[bool] = []
var prev_world_pos: Vector2 = Vector2.ZERO
var has_prev_world: bool = false
var step_dust_events: Array[Vector2] = []

# Cached mantle & neck collar transform for seamless webbing skirt and root AO rendering
var cached_roots: Array[Vector2] = []
var cached_mantle_pos: Vector2 = Vector2(0.0, -58.0)
var cached_neck_pos: Vector2 = Vector2(0.0, -35.0)
var cached_collar_half_w: float = 18.0
var cached_facing: float = 1.0
var cached_mantle_tilt: float = 0.0
var cached_mantle_squash: Vector2 = Vector2.ONE
var cached_grounded: bool = true

# Allocation summary counts for HUD display
var count_move: int = 4
var count_free: int = 4
var count_atk: int = 0
var count_grd: int = 0
var count_grp: int = 0
var count_entangled: int = 0
var count_wall: int = 0
var _is_web: bool = false

# Precomputed indexed triangle-strip buffers (1 draw call per cel-shaded arm pass)
const _CAP_COS: Array[float] = [0.8660254, 0.5, 0.0, -0.5, -0.8660254]
const _CAP_SIN: Array[float] = [0.5, 0.8660254, 1.0, 0.8660254, 0.5]
static var _ribbon_idx_cache: Dictionary = {}
static var _ribbon4_idx_cache: Dictionary = {}
static var _tex_ribbon_idx_cache: Dictionary = {}
var _work_verts: PackedVector2Array = PackedVector2Array()
var _work_cols: PackedColorArray = PackedColorArray()
var _work_uvs: PackedVector2Array = PackedVector2Array()
var _work_poly_pts: PackedVector2Array = PackedVector2Array()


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

# Recessed base attachment offsets tucked cleanly inside lower mantle (below eyes)
const ATTACH_OFFSETS: Array[Vector2] = [
	Vector2(-26.0, 17.0), # 0: back outer rear
	Vector2(-10.0, 20.0), # 1: back inner rear
	Vector2(10.0, 20.0),  # 2: back inner front
	Vector2(26.0, 17.0),  # 3: back outer front
	Vector2(-21.0, 19.0), # 4: front outer rear
	Vector2(-7.0, 22.0),  # 5: front inner rear
	Vector2(7.0, 22.0),   # 6: front inner front
	Vector2(21.0, 19.0),  # 7: front outer front
]

# Natural left-to-right ground slot X offset per arm index so legs never cross under the belly
const GROUND_SLOT_BY_ARM: Array[float] = [
	-74.0, # 0: far rear
	-34.0, # 1: inner rear
	26.0,  # 2: inner front
	66.0,  # 3: outer front
	-52.0, # 4: outer-mid rear
	-16.0, # 5: center rear
	42.0,  # 6: mid front
	80.0,  # 7: far front
]

# Diagonal metachronal gait offsets so all walking legs step in rhythmic alternating pairs
const GAIT_PHASE_BY_ARM: Array[float] = [
	0.0,           # 0: Pair A rear-outer
	0.5 * PI,      # 1: Quarter-cycle inner-rear
	PI + 0.38,     # 2: Pair B front-inner
	1.5 * PI + 0.38,# 3: Three-quarter outer-front
	PI,            # 4: Pair B rear-mid
	1.5 * PI,      # 5: Three-quarter center-rear
	0.38,          # 6: Pair A front-mid
	0.5 * PI + 0.38,# 7: Quarter-cycle far-front
]


## Pre-populates the 8-arm point/history/IK arrays and detects WebGL mode.
func _init() -> void:
	_is_web = OS.has_feature("web")
	roles.resize(ARM_COUNT)
	points.resize(ARM_COUNT)
	tip_history.resize(ARM_COUNT)
	mid_history.resize(ARM_COUNT)
	planted_world.resize(ARM_COUNT)
	step_start_world.resize(ARM_COUNT)
	step_target_world.resize(ARM_COUNT)
	step_t.resize(ARM_COUNT)
	step_initialized.resize(ARM_COUNT)
	_prev_gait_swing.resize(ARM_COUNT)
	cached_roots.resize(ARM_COUNT)
	for i in range(ARM_COUNT):
		roles[i] = Role.LOCOMOTION if i in [0, 4, 2, 6] else Role.IDLE
		var arr := PackedVector2Array()
		arr.resize(POINTS_PER_ARM)
		for j in range(POINTS_PER_ARM):
			arr[j] = Vector2(ATTACH_OFFSETS[i].x, -34.0 + float(j) * 3.0)
		points[i] = arr
		tip_history[i] = []
		mid_history[i] = []
		planted_world[i] = Vector2.ZERO
		step_start_world[i] = Vector2.ZERO
		step_target_world[i] = Vector2.ZERO
		step_t[i] = 1.0
		step_initialized[i] = false
		_prev_gait_swing[i] = false
		cached_roots[i] = ATTACH_OFFSETS[i]


## Re-allocates the 8-arm pool across LOCOMOTION, IDLE, ATTACK, GUARD, GRAPPLE, ENTANGLED, and WALL_CLING
## roles, then steps world-space foot IK, wave physics, and tip trails for slash smears.
func update_arms(
	dt: float,
	facing: int,
	body_offset: Vector2,
	vel: Vector2,
	grounded: bool,
	height_above_floor: float,
	is_anchored: bool,
	is_guarding: bool,
	is_hit: bool,
	is_ko: bool,
	attack_info: Dictionary,
	grapple_target_local: Vector2,
	grapple_arms: int,
	reach_mult: float,
	body_scale: float,
	hover_mode: bool = false,
	is_taunting: bool = false,
	style: String = "",
	world_pos: Vector2 = Vector2.ZERO,
	mantle_tilt: float = 0.0,
	mantle_squash: Vector2 = Vector2.ONE,
	is_dashing: bool = false,
	dash_dir: int = 1,
	entangled_count: int = 0,
	is_wall_clinging: bool = false,
	wall_cling_side: int = 0,
	collar_half_w: float = 18.0,
	neck_height: float = 35.0
) -> void:
	anim_time += dt
	step_dust_events.clear()

	if grounded and absf(vel.x) > 12.0:
		var walk_spd_mult: float = 1.28 if style in ["blue_ringed", "fire"] else (0.78 if style in ["titan", "earth"] else 1.0)
		walk_phase += dt * clampf(absf(vel.x) * 0.032, 3.0, 14.0) * walk_spd_mult * signf(vel.x * float(facing))
	else:
		walk_phase += dt * (2.0 if style in ["fire", "blue_ringed"] else 1.4)

	# Detect abrupt teleport/reset so world-space feet re-plant cleanly without snapping across screen
	var world_delta := Vector2.ZERO
	if has_prev_world:
		var raw_d: Vector2 = world_pos - prev_world_pos
		if raw_d.length() > 135.0:
			for k in range(ARM_COUNT):
				step_initialized[k] = false
				step_t[k] = 1.0
				_prev_gait_swing[k] = false
		else:
			world_delta = raw_d
	prev_world_pos = world_pos
	has_prev_world = true

	# Advance metachronal diagonal 4-leg gait smoothly whenever walking on the ground
	if grounded and absf(vel.x) > 14.0 and not is_anchored and not is_ko and not is_hit and not is_wall_clinging:
		var step_dx: float = world_delta.x if absf(world_delta.x) > 0.05 else (vel.x * dt)
		var spd_scale: float = 1.24 if style in ["blue_ringed", "fire"] else (0.94 if style in ["titan", "earth"] else 1.08)
		gait_phase += (step_dx / maxf(24.0 * body_scale, 1.0)) * spd_scale * float(facing)
		walk_blend = minf(1.0, walk_blend + dt * 9.0)
	else:
		walk_blend = maxf(0.0, walk_blend - dt * 10.0)

	# 1. Allocate arm roles cleanly according to current fighter state
	var atk_arms: int = int(attack_info.get("arms_used", 0))
	var atk_phase: String = str(attack_info.get("phase", ""))
	var atk_prog: float = float(attack_info.get("progress", 0.0))
	var atk_tag: String = str(attack_info.get("tag", ""))
	var atk_proj: String = str(attack_info.get("spawn_proj", ""))

	var desired_ground: int = 0
	if is_ko or is_dashing or is_wall_clinging:
		desired_ground = 0
	elif not grounded:
		desired_ground = 0
	elif hover_mode and not is_anchored and not is_guarding:
		desired_ground = 2 # Cloud hovers gracefully with 2 rear/front stabilizer arms
	elif is_taunting:
		desired_ground = 2
	elif is_anchored or is_guarding:
		desired_ground = 6 if is_anchored else 4
	else:
		desired_ground = 4

	var combat_needed: int = maxi(atk_arms, grapple_arms)
	if combat_needed > 0:
		desired_ground = mini(desired_ground, ARM_COUNT - combat_needed)

	var desired_guard: int = 0
	if is_guarding and combat_needed == 0 and not is_ko and not is_wall_clinging:
		desired_guard = ARM_COUNT - desired_ground

	for i in range(ARM_COUNT):
		roles[i] = Role.IDLE

	# Assign upper/front combat arms FIRST so a 4-arm or 6-arm attack never cannibalizes standing front/rear legs!
	# - 4-arm attack uses [7, 3, 5, 1] leaving all 4 legs [6, 0, 2, 4] firmly planted on the floor.
	# - 6-arm attack uses [7, 3, 5, 1, 2, 4] leaving front brace [6] + rear anchor [0] balanced.
	var combat_order: Array[int] = [7, 3, 5, 1, 2, 4, 6, 0]
	var ground_order: Array[int] = [6, 0, 2, 4, 5, 1, 3, 7]

	if is_wall_clinging and not is_ko:
		for idx in [0, 1, 4, 5]:
			roles[idx] = Role.WALL_CLING
	else:
		var assigned_atk: int = 0
		if atk_arms > 0:
			for idx in combat_order:
				if assigned_atk >= atk_arms:
					break
				roles[idx] = Role.ATTACK
				assigned_atk += 1
		elif grapple_arms > 0:
			var assigned_grp: int = 0
			for idx in combat_order:
				if assigned_grp >= grapple_arms:
					break
				roles[idx] = Role.GRAPPLE
				assigned_grp += 1

		var assigned_ground: int = 0
		for idx in ground_order:
			if assigned_ground >= desired_ground:
				break
			if roles[idx] == Role.IDLE:
				roles[idx] = Role.LOCOMOTION
				assigned_ground += 1

		if desired_guard > 0:
			var assigned_grd: int = 0
			for idx in combat_order:
				if assigned_grd >= desired_guard:
					break
				if roles[idx] == Role.IDLE:
					roles[idx] = Role.GUARD
					assigned_grd += 1

	if entangled_count > 0 and not is_ko:
		var ent_left: int = clampi(entangled_count, 0, 2)
		# Bind rear/secondary arms first during active attacks/clings, or front arms in idle
		var ent_order: Array[int] = [6, 2, 5, 1, 4, 0]
		if combat_needed > 0:
			ent_order = [0, 4, 1, 5, 2, 6]
		for idx in ent_order:
			if ent_left <= 0:
				break
			if roles[idx] != Role.ATTACK and roles[idx] != Role.GRAPPLE:
				roles[idx] = Role.ENTANGLED
				ent_left -= 1

	count_move = 0
	count_free = 0
	count_atk = 0
	count_grd = 0
	count_grp = 0
	count_entangled = 0
	count_wall = 0
	for r in roles:
		match r:
			Role.LOCOMOTION: count_move += 1
			Role.IDLE: count_free += 1
			Role.ATTACK: count_atk += 1
			Role.GUARD: count_grd += 1
			Role.GRAPPLE: count_grp += 1
			Role.ENTANGLED: count_entangled += 1
			Role.WALL_CLING: count_wall += 1

	# 2. Compute neck-matched root points & target curves for all 8 arms
	var mantle_center := Vector2(0.0, -(neck_height + 23.0) * body_scale) + body_offset
	var neck_center := Vector2(0.0, -neck_height * body_scale) + body_offset
	var eff_collar_hw: float = clampf(collar_half_w, 12.0, 28.0) * body_scale
	cached_mantle_pos = mantle_center
	cached_neck_pos = neck_center
	cached_collar_half_w = eff_collar_hw
	cached_facing = float(facing)
	cached_mantle_tilt = mantle_tilt
	cached_mantle_squash = mantle_squash
	cached_grounded = grounded
	var f: float = float(facing)
	var is_attacking_ground: bool = (grounded and combat_needed > 0)

	# Pre-count currently stepping locomotion arms to keep an organic alternating gait (max 2 lifted at once)
	var stepping_count: int = 0
	for k in range(ARM_COUNT):
		if roles[k] == Role.LOCOMOTION and step_t[k] < 1.0:
			stepping_count += 1

	var target_curves: Array = []
	target_curves.resize(ARM_COUNT)

	var ground_slot: int = 0
	var atk_slot: int = 0
	var idle_slot: int = 0
	var guard_slot: int = 0
	var grp_slot: int = 0
	var wall_slot: int = 0
	var ent_slot: int = 0

	var root_span_x: float = eff_collar_hw * 0.72
	for i in range(ARM_COUNT):
		var role: int = roles[i]
		# Pack all 8 arm roots cleanly inside the muscular crown; tuck ATTACK/GRAPPLE roots deep inward behind the jaw.
		var norm_x: float = clampf(ATTACH_OFFSETS[i].x / 26.0, -1.0, 1.0)
		var base_off: Vector2
		if role in [Role.ATTACK, Role.GRAPPLE]:
			var eff_norm_x: float = norm_x * 0.42
			var tuck_y: float = (2.0 + (1.0 - absf(eff_norm_x)) * 2.5) * body_scale
			base_off = Vector2(eff_norm_x * root_span_x * f - f * 5.0 * body_scale, tuck_y)
		else:
			var tuck_y: float = (2.5 + (1.0 - absf(norm_x)) * 3.5) * body_scale
			if role == Role.GUARD:
				tuck_y += 6.0 * body_scale
			base_off = Vector2(norm_x * root_span_x * f, tuck_y)
		base_off *= mantle_squash
		base_off = base_off.rotated(mantle_tilt)
		var root: Vector2 = neck_center + base_off
		cached_roots[i] = root
		if role != Role.LOCOMOTION:
			step_initialized[i] = false
			step_t[i] = 1.0
			_prev_gait_swing[i] = false

		var target_pts: PackedVector2Array
		if is_ko:
			target_pts = _curve_ko(root, i, f, height_above_floor, body_scale)
		elif is_hit:
			target_pts = _curve_hit(root, i, f, body_scale)
		elif role == Role.LOCOMOTION:
			if hover_mode and not is_anchored:
				target_pts = _curve_hover_bell(root, ground_slot, f, vel, body_scale)
			else:
				var res_pair: Array = _step_and_curve_locomotion(
					i, root, f, vel, is_anchored, height_above_floor, body_scale, style, world_pos, dt, is_attacking_ground
				)
				target_pts = res_pair[0]
			ground_slot += 1
		elif role == Role.ATTACK:
			target_pts = _curve_attack(root, atk_slot, maxi(count_atk, 1), f, atk_tag, atk_phase, atk_prog, reach_mult, body_scale, style, atk_proj)
			atk_slot += 1
		elif role == Role.GRAPPLE:
			target_pts = _curve_grapple(root, grp_slot, maxi(count_grp, 1), grapple_target_local, body_scale)
			grp_slot += 1
		elif role == Role.GUARD:
			target_pts = _curve_guard(root, guard_slot, maxi(count_grd, 1), f, body_scale)
			guard_slot += 1
		elif role == Role.WALL_CLING:
			target_pts = _curve_wall_cling(root, wall_slot, maxi(count_wall, 1), wall_cling_side, body_scale)
			wall_slot += 1
		elif role == Role.ENTANGLED:
			target_pts = _curve_entangled(root, ent_slot, f, body_scale)
			ent_slot += 1
		elif is_taunting:
			target_pts = _curve_taunt(root, idle_slot, maxi(count_free, 1), f, body_scale)
			idle_slot += 1
		else:
			target_pts = _curve_idle(root, idle_slot, maxi(count_free, 1), f, grounded, height_above_floor, vel, body_scale, style, is_dashing, dash_dir)
			idle_slot += 1

		target_curves[i] = target_pts

	# 3. Anti-clumping separation pass on IDLE arms so free tentacles keep distinct readable silhouettes
	var idle_indices: Array[int] = []
	for i in range(ARM_COUNT):
		if roles[i] == Role.IDLE and not is_hit and not is_ko and not is_taunting:
			idle_indices.append(i)
	var min_sep: float = 28.0 * body_scale
	for a_idx in range(idle_indices.size()):
		for b_idx in range(a_idx + 1, idle_indices.size()):
			var ia: int = idle_indices[a_idx]
			var ib: int = idle_indices[b_idx]
			var pa: PackedVector2Array = target_curves[ia]
			var pb: PackedVector2Array = target_curves[ib]
			var ta: Vector2 = pa[POINTS_PER_ARM - 1]
			var tb: Vector2 = pb[POINTS_PER_ARM - 1]
			var diff: Vector2 = ta - tb
			var dist: float = diff.length()
			if dist < min_sep:
				var push_dir: Vector2 = (diff / dist) if dist > 0.01 else Vector2(0.0, -1.0 if ia < ib else 1.0)
				var push: Vector2 = push_dir * ((min_sep - dist) * 0.52)
				pa = _nudge_curve_tip(pa, push)
				pb = _nudge_curve_tip(pb, -push)
				target_curves[ia] = pa
				target_curves[ib] = pb

	# 4. Wave-propagated chain follow-through + soft segment-length preservation
	for i in range(ARM_COUNT):
		var role: int = roles[i]
		var target_pts: PackedVector2Array = target_curves[i]
		var cur: PackedVector2Array = points[i]

		# Slash smear history
		var hist: Array = tip_history[i]
		var m_hist: Array = mid_history[i]
		if role == Role.ATTACK and atk_phase == "active":
			hist.push_front(cur[POINTS_PER_ARM - 1])
			m_hist.push_front(cur[int(POINTS_PER_ARM * 0.55)])
			if hist.size() > 7:
				hist.pop_back()
			if m_hist.size() > 7:
				m_hist.pop_back()
		else:
			hist.clear()
			m_hist.clear()

		# Compute total curve length for biological non-stretchy segment constraints
		var target_len: float = 0.0
		for j in range(POINTS_PER_ARM - 1):
			target_len += target_pts[j].distance_to(target_pts[j + 1])
		var seg_len: float = maxf(4.2 * body_scale, target_len / float(POINTS_PER_ARM - 1))

		cur[0] = target_pts[0]
		var is_free_wave: bool = (role == Role.IDLE or (role == Role.LOCOMOTION and hover_mode and not is_anchored)) and not is_ko

		for j in range(1, POINTS_PER_ARM):
			var t_seg: float = float(j) / float(POINTS_PER_ARM - 1)
			# Underwater drag lag opposite fighter velocity (except planted tips!)
			var drag_fac: float = 0.0
			if role == Role.LOCOMOTION and not hover_mode:
				drag_fac = 0.10 * sin(t_seg * PI)
			elif not grounded or is_dashing:
				drag_fac = 0.34 * t_seg
			elif role == Role.IDLE:
				drag_fac = 0.14 * t_seg
			cur[j] -= world_delta * drag_fac

			var stiff_j: float = 18.0
			if is_hit or is_ko:
				stiff_j = 26.0 - t_seg * 6.0
			elif role == Role.LOCOMOTION:
				if j == POINTS_PER_ARM - 1:
					stiff_j = 38.0
				else:
					stiff_j = lerpf(28.0, 22.0, sin(t_seg * PI))
			elif role == Role.ATTACK or role == Role.GRAPPLE:
				if atk_phase == "startup":
					stiff_j = lerpf(26.0, 14.0, t_seg)
				elif atk_phase == "active":
					stiff_j = lerpf(36.0, 28.0, t_seg)
				else:
					stiff_j = lerpf(21.0, 12.0, t_seg)
			else:
				# Root reacts fast, tip trails smoothly like a real octopus arm in water
				stiff_j = lerpf(23.0, 11.5, pow(t_seg, 0.85))

			var alpha: float = clampf(dt * stiff_j, 0.12, 0.94)
			var goal_pt: Vector2 = target_pts[j]
			if is_free_wave and j >= 2:
				var tang: Vector2 = (target_pts[j] - target_pts[j - 1])
				if tang.length_squared() > 0.01:
					tang = tang.normalized()
					var norm_v := Vector2(-tang.y, tang.x)
					var wave_amp: float = (2.8 if not grounded else 2.2) * body_scale * t_seg
					goal_pt += norm_v * sin(anim_time * 4.8 - t_seg * 5.2 + float(i) * 1.45) * wave_amp

			cur[j] = cur[j].lerp(goal_pt, alpha)

		# Soft distance constraints preserve arm volume without rubber-banding
		var planted_tip: Vector2 = target_pts[POINTS_PER_ARM - 1]
		var pin_foot: bool = (role == Role.LOCOMOTION and not hover_mode and not is_hit and not is_ko)
		for _pass_idx in range(2):
			cur[0] = target_pts[0]
			for j in range(1, POINTS_PER_ARM):
				var seg_v: Vector2 = cur[j] - cur[j - 1]
				var d: float = seg_v.length()
				if d > 0.001:
					var clamped_d: float = clampf(d, seg_len * 0.84, seg_len * 1.16)
					cur[j] = cur[j].lerp(cur[j - 1] + (seg_v / d) * clamped_d, 0.65)
			if pin_foot:
				cur[POINTS_PER_ARM - 1] = planted_tip
				for j in range(POINTS_PER_ARM - 2, 0, -1):
					var seg_b: Vector2 = cur[j] - cur[j + 1]
					var db: float = seg_b.length()
					if db > 0.001:
						var clamped_db: float = clampf(db, seg_len * 0.84, seg_len * 1.16)
						cur[j] = cur[j].lerp(cur[j + 1] + (seg_b / db) * clamped_db, 0.55)
				cur[0] = target_pts[0]

		points[i] = cur


func _nudge_curve_tip(pts: PackedVector2Array, delta: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(POINTS_PER_ARM)
	for j in range(POINTS_PER_ARM):
		var t: float = float(j) / float(POINTS_PER_ARM - 1)
		out[j] = pts[j] + delta * (t * t)
	return out


func _build_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> PackedVector2Array:
	var arr := PackedVector2Array()
	arr.resize(POINTS_PER_ARM)
	for j in range(POINTS_PER_ARM):
		var t: float = float(j) / float(POINTS_PER_ARM - 1)
		var omt: float = 1.0 - t
		arr[j] = (
			p0 * (omt * omt * omt)
			+ p1 * (3.0 * omt * omt * t)
			+ p2 * (3.0 * omt * t * t)
			+ p3 * (t * t * t)
		)
	return arr


func _step_and_curve_locomotion(
	arm_idx: int,
	root: Vector2,
	f: float,
	vel: Vector2,
	anchored: bool,
	height_above_floor: float,
	s: float,
	style: String,
	world_pos: Vector2,
	_dt: float,
	is_attacking_ground: bool = false
) -> Array:
	var stance_w: float = 1.24 if style == "kraken" else (1.22 if style == "titan" else (1.18 if style == "earth" else (1.06 if style == "water" else (1.04 if style == "fire" else (1.00 if style == "air" else (0.98 if style == "dumbo" else (0.96 if style == "mimic" else (0.94 if style == "blue_ringed" else 1.0))))))))
	var slot_x: float = GROUND_SLOT_BY_ARM[arm_idx] * stance_w * s * f
	if anchored:
		slot_x *= 1.24
	elif is_attacking_ground:
		# Transfer weight into a braced martial-arts lunge: front support steps forward, rear drives back
		if arm_idx in [2, 3, 6, 7]:
			slot_x += f * 18.0 * s
		else:
			slot_x -= f * 12.0 * s

	var floor_world_y: float = world_pos.y + height_above_floor
	var step_dx_gait: float = 0.0
	var step_lift: float = 0.0

	if not anchored and walk_blend > 0.01:
		var phase_off: float = GAIT_PHASE_BY_ARM[arm_idx]
		var cy: float = fposmod(gait_phase + phase_off, TAU) / TAU
		var stride: float = (34.0 if style in ["titan", "earth"] else 30.0) * s * f
		var is_swing: bool = (cy >= 0.56)
		if not is_swing:
			# Stance phase: foot grips the seafloor and drives smoothly backward relative to facing
			var st: float = cy / 0.56
			step_dx_gait = lerpf(stride, -stride, st)
			if _prev_gait_swing[arm_idx]:
				step_dust_events.append(Vector2(world_pos.x + slot_x + step_dx_gait, floor_world_y))
		else:
			# Peel-and-curl swing phase: leg lifts cleanly in an octopus arc to reach forward
			var sw: float = (cy - 0.56) / 0.44
			var sw_s: float = sw * sw * (3.0 - 2.0 * sw)
			step_dx_gait = lerpf(-stride, stride, sw_s)
			var lift_amp: float = (34.0 if style in ["titan", "earth"] else 28.0) * s
			step_lift = sin(sw * PI) * lift_amp
		_prev_gait_swing[arm_idx] = is_swing
	else:
		_prev_gait_swing[arm_idx] = false

	var tip_x: float = clampf(slot_x + step_dx_gait * walk_blend, -96.0 * s, 96.0 * s)
	var lift_cur: float = step_lift * walk_blend
	var tip := Vector2(tip_x, height_above_floor - lift_cur)
	var out_dir: float = signf(tip.x - root.x)
	if out_dir == 0.0:
		out_dir = signf(slot_x)
	var drop_y: float = maxf(24.0 * s, tip.y - root.y)
	var peel_ratio: float = clampf(lift_cur / maxf(26.0 * s, 1.0), 0.0, 1.0)
	var mid1 := root + Vector2(out_dir * (20.0 + peel_ratio * 6.0) * s + (tip.x - root.x) * 0.28, drop_y * 0.24 - lift_cur * 0.12)
	var mid2 := tip + Vector2(-out_dir * lerpf(18.0, 10.0, peel_ratio) * s, -drop_y * (0.38 if style in ["titan", "earth"] else 0.34) - lift_cur * 0.58)
	return [_build_bezier(root, mid1, mid2, tip), false]


func _curve_hover_bell(root: Vector2, slot: int, f: float, vel: Vector2, s: float) -> PackedVector2Array:
	var side: float = -1.0 if slot % 2 == 0 else 1.0
	var drift: float = clampf(-vel.x * 0.08, -28.0 * s, 28.0 * s)
	var wave: float = sin(anim_time * 4.4 + float(slot) * 1.9) * 11.0 * s
	var tip := root + Vector2(side * (40.0 + float(slot) * 14.0) * s * f + drift + wave, 44.0 * s + cos(anim_time * 3.2 + float(slot)) * 7.0 * s)
	var mid1 := root + Vector2(side * 22.0 * s * f, 18.0 * s)
	var mid2 := tip + Vector2(wave * 0.5, -16.0 * s)
	return _build_bezier(root, mid1, mid2, tip)


func _curve_idle(
	root: Vector2,
	slot: int,
	total: int,
	f: float,
	grounded: bool,
	height_above_floor: float,
	vel: Vector2,
	s: float,
	style: String = "",
	is_dashing: bool = false,
	dash_dir: int = 1
) -> PackedVector2Array:
	var wave: float = sin(anim_time * 3.8 + float(slot) * 1.55)
	var wave2: float = cos(anim_time * 2.9 + float(slot) * 1.15)
	var ratio: float = (float(slot) / float(maxi(total - 1, 1))) - 0.5

	# Jet Dash: streamlined hydro-torpedo trail behind dash vector
	if is_dashing:
		var back_d: float = -float(dash_dir)
		var fan_y: float = ratio * 64.0 * s + sin(anim_time * 26.0 + float(slot) * 1.2) * 8.0 * s
		var tip_d := root + Vector2(back_d * (86.0 - absf(ratio) * 20.0) * s, fan_y)
		var p1_d := root + Vector2(back_d * 28.0 * s, fan_y * 0.35)
		var p2_d := root + Vector2(back_d * 60.0 * s, fan_y * 0.9 - wave * 5.0 * s)
		return _build_bezier(root, p1_d, p2_d, tip_d)

	# Airborne 3-phase biomechanics: Fluid S-Curve Swim Rise -> Umbrella Apex -> Landing Brace Fall
	if not grounded:
		if vel.y < -95.0:
			# Rising: hydrodynamic teardrop wake flowing smoothly from the full crown width
			var drag_dir: Vector2 = (-vel).normalized() if vel.length_squared() > 25.0 else Vector2.DOWN
			var perp := Vector2(-drag_dir.y, drag_dir.x)
			var s_sign: float = -1.0 if slot % 2 == 0 else 1.0
			var swim_wave: float = sin(anim_time * 9.0 + float(slot) * 1.45)
			var spread: float = ratio * 68.0 * s
			var reach_d: float = (78.0 - absf(ratio) * 12.0) * s
			var tip_r := root + drag_dir * reach_d + perp * (spread * 0.68 + swim_wave * 14.0 * s)
			var p1_r := root + drag_dir * (24.0 * s) + perp * (spread * 0.78 + s_sign * 10.0 * s + swim_wave * 5.0 * s)
			var p2_r := root + drag_dir * (54.0 * s) + perp * (spread * 0.80 - s_sign * 12.0 * s - swim_wave * 8.0 * s)
			return _build_bezier(root, p1_r, p2_r, tip_r)
		elif absf(vel.y) <= 95.0:
			# Apex: graceful wide octopus parachute/bloom across bottom hemisphere
			var bloom_ang: float = PI * 0.5 + ratio * (PI * 1.48)
			var bloom_r: float = 68.0 * s
			var tip_a := root + Vector2(cos(bloom_ang) * bloom_r, sin(bloom_ang) * bloom_r * 0.72 + wave2 * 6.0 * s)
			var p1_a := root + Vector2(cos(bloom_ang) * 24.0 * s, 18.0 * s)
			var p2_a := tip_a + Vector2(-cos(bloom_ang) * 16.0 * s, -16.0 * s)
			return _build_bezier(root, p1_a, p2_a, tip_a)
		else:
			# Falling: lower half reach down toward floor to absorb landing, outer half flare up with water drag
			var reach_down: bool = (slot >= total / 2 - 1 and slot <= total / 2 + 2)
			if reach_down:
				var span_x: float = ratio * 108.0 * s - clampf(vel.x * 0.06, -18.0, 18.0) * s
				var reach_y: float = minf(height_above_floor * 0.85, 68.0 * s)
				var tip_f := root + Vector2(span_x, reach_y + wave * 5.0 * s)
				var p1_f := root + Vector2(span_x * 0.35, 18.0 * s)
				var p2_f := tip_f + Vector2(-signf(span_x) * 10.0 * s, -18.0 * s)
				return _build_bezier(root, p1_f, p2_f, tip_f)
			else:
				var flare_x: float = signf(ratio if absf(ratio) > 0.05 else (-1.0 if slot % 2 == 0 else 1.0)) * (56.0 + absf(ratio) * 26.0) * s - vel.x * 0.05
				var tip_u := root + Vector2(flare_x, -26.0 * s + absf(ratio) * 18.0 * s + wave2 * 6.0 * s)
				var p1_u := root + Vector2(flare_x * 0.4, 8.0 * s)
				var p2_u := tip_u + Vector2(-signf(flare_x) * 14.0 * s, 14.0 * s)
				return _build_bezier(root, p1_u, p2_u, tip_u)

	# Grounded free arms: spread across 4 clearly separated spatial quadrants (no overlapping tips!)
	var idx4: int = slot % 4
	var tier: float = float(slot / 4)
	match style:
		"titan":
			# Heavyweight juggernaut twin coiled guards framing broad stance
			var targets_t: Array[Vector2] = [
				Vector2(-f * 62.0 * s, -6.0 * s + wave * 5.0 * s),
				Vector2(-f * 46.0 * s, -38.0 * s + wave2 * 5.0 * s),
				Vector2(f * 76.0 * s, -12.0 * s + wave * 5.0 * s),
				Vector2(f * 68.0 * s, -46.0 * s + wave2 * 5.0 * s),
			]
			var off_t: Vector2 = targets_t[idx4] + Vector2(tier * f * 12.0 * s, tier * 10.0 * s)
			var tip_t := root + off_t
			return _build_bezier(root, root + Vector2(off_t.x * 0.45, 16.0 * s), root.lerp(tip_t, 0.74) + Vector2(signf(off_t.x) * 14.0 * s, 10.0 * s), tip_t)
		"blue_ringed":
			# Sleek crouched electric dagger fan with crisp micro-tremor
			var vib: float = sin(anim_time * 16.0 + float(slot) * 2.1) * 4.0 * s
			var targets_b: Array[Vector2] = [
				Vector2(-f * 70.0 * s, -18.0 * s + vib),
				Vector2(-f * 52.0 * s, 12.0 * s - vib),
				Vector2(f * 78.0 * s, 6.0 * s + vib),
				Vector2(f * 68.0 * s, -24.0 * s - vib),
			]
			var off_b: Vector2 = targets_b[idx4] + Vector2(tier * f * 10.0 * s, 0.0)
			var tip_b := root + off_b
			return _build_bezier(root, root + Vector2(off_b.x * 0.45, 16.0 * s), root.lerp(tip_b, 0.74) + Vector2(-signf(off_b.x) * 10.0 * s, -6.0 * s + vib), tip_b)
		"mimic":
			# Long sweeping asymmetric shinobi whip curves
			var targets_m: Array[Vector2] = [
				Vector2(-f * 78.0 * s, -30.0 * s + wave * 6.0 * s),
				Vector2(-f * 62.0 * s, 16.0 * s + wave2 * 6.0 * s),
				Vector2(f * 66.0 * s, -36.0 * s + wave * 6.0 * s),
				Vector2(f * 76.0 * s, 6.0 * s + wave2 * 6.0 * s),
			]
			var off_m: Vector2 = targets_m[idx4]
			var tip_m := root + off_m
			return _build_bezier(root, root + Vector2(off_m.x * 0.32, -8.0 * s), root.lerp(tip_m, 0.72) + Vector2(signf(off_m.x) * 12.0 * s, 12.0 * s), tip_m)
		"dumbo":
			# Graceful wide bell-drape fan underneath elevated floating body
			var spread_d: float = ratio * 108.0 * s
			var w_d: float = sin(anim_time * 4.2 + float(slot) * 1.4) * 8.0 * s
			var tip_du := root + Vector2(spread_d + w_d, (46.0 + absf(ratio) * 20.0) * s + wave2 * 4.0 * s)
			return _build_bezier(root, root + Vector2(spread_d * 0.55, 18.0 * s), root.lerp(tip_du, 0.72) + Vector2(-w_d * 0.6, -12.0 * s), tip_du)
		"air":
			# Aerodynamic swept-back wind ribbons streaming behind high hover posture
			var drift_a: float = clampf(-vel.x * 0.08, -26.0, 26.0) * s
			var fan_h: Array[float] = [-42.0, -14.0, 14.0, -28.0]
			var fan_len: Array[float] = [78.0, 92.0, 72.0, 62.0]
			var stream_y: float = fan_h[idx4] * s + sin(anim_time * 6.4 + float(slot) * 1.5) * 9.0 * s
			var bx_a: float = (-f if idx4 < 3 else f * 0.65) * fan_len[idx4] * s + drift_a
			var tip_air := root + Vector2(bx_a, stream_y)
			return _build_bezier(root, root + Vector2(bx_a * 0.38, 12.0 * s), root + Vector2(bx_a * 0.72, stream_y - 12.0 * s), tip_air)
		"earth":
			# Heavy Fortress Bastion: broad armored stone shields framing wide stance
			var targets_e: Array[Vector2] = [
				Vector2(-f * 64.0 * s, 8.0 * s + wave * 3.0 * s),
				Vector2(-f * 52.0 * s, -32.0 * s - wave * 3.0 * s),
				Vector2(f * 72.0 * s, -34.0 * s + wave2 * 3.0 * s),
				Vector2(f * 64.0 * s, 6.0 * s - wave2 * 3.0 * s),
			]
			var off_e: Vector2 = targets_e[idx4]
			var tip_e := root + off_e
			return _build_bezier(root, root + Vector2(off_e.x * 0.46, 20.0 * s), root.lerp(tip_e, 0.74) + Vector2(f * 10.0 * s, -10.0 * s if idx4 % 2 == 0 else 10.0 * s), tip_e)
		"fire":
			# Agile Flame-Boxer sleek extended whip guard: long front fists + trailing flame tails
			var jab_bob: float = sin(anim_time * 9.5 + float(slot) * 1.8) * 8.0 * s
			var targets_f: Array[Vector2] = [
				Vector2(-f * 70.0 * s, -20.0 * s - jab_bob * 0.6),
				Vector2(-f * 56.0 * s, 12.0 * s + jab_bob * 0.5),
				Vector2(f * 82.0 * s, -14.0 * s + jab_bob),
				Vector2(f * 72.0 * s, -46.0 * s - jab_bob * 0.7),
			]
			var off_f: Vector2 = targets_f[idx4]
			var tip_f := root + off_f
			return _build_bezier(root, root + Vector2(off_f.x * 0.48, 16.0 * s), root.lerp(tip_f, 0.74) + Vector2(signf(off_f.x) * 12.0 * s, 10.0 * s if idx4 >= 2 else -10.0 * s), tip_f)
		"water":
			# Flowing Wushu graceful extended figure-8 whip curves
			var phase8: float = anim_time * 3.6 + float(slot) * 1.65
			var fig_x: float = cos(phase8) * 14.0 * s
			var fig_y: float = sin(phase8 * 2.0) * 11.0 * s
			var targets_w: Array[Vector2] = [
				Vector2(-f * 68.0 * s, -24.0 * s),
				Vector2(-f * 56.0 * s, 14.0 * s),
				Vector2(f * 76.0 * s, 6.0 * s),
				Vector2(f * 68.0 * s, -30.0 * s),
			]
			var off_w: Vector2 = targets_w[idx4] + Vector2(fig_x, fig_y)
			var tip_w := root + off_w
			return _build_bezier(root, root + Vector2(off_w.x * 0.45, 16.0 * s), root.lerp(tip_w, 0.74) + Vector2(-signf(off_w.x) * 10.0 * s, -12.0 * s), tip_w)
		"kraken":
			# Towering Abyssal Sovereign menacing wide tentacle crown
			var targets_k: Array[Vector2] = [
				Vector2(-f * 78.0 * s, -14.0 * s + wave * 6.0 * s),
				Vector2(-f * 58.0 * s, -50.0 * s + wave2 * 6.0 * s),
				Vector2(f * 86.0 * s, -18.0 * s + wave * 6.0 * s),
				Vector2(f * 76.0 * s, -56.0 * s + wave2 * 6.0 * s),
			]
			var off_k: Vector2 = targets_k[idx4]
			var tip_k := root + off_k
			return _build_bezier(root, root + Vector2(off_k.x * 0.46, 18.0 * s), root.lerp(tip_k, 0.74) + Vector2(signf(off_k.x) * 14.0 * s, 8.0 * s), tip_k)

	var gen_ang: float = ratio * PI * 1.15
	var gen_tip := root + Vector2(sin(gen_ang) * 58.0 * s * f + wave * 7.0, -cos(gen_ang) * 28.0 * s + wave2 * 6.0)
	return _build_bezier(root, root + Vector2((gen_tip.x - root.x) * 0.4, 14.0 * s), gen_tip + Vector2(-f * 10.0 * s, -18.0 * s), gen_tip)


func _curve_taunt(root: Vector2, slot: int, total: int, f: float, s: float) -> PackedVector2Array:
	var spread: float = (float(slot) - float(maxi(total - 1, 1)) * 0.5) * 24.0 * s
	var dance: float = sin(anim_time * 16.0 + float(slot) * 0.9) * 26.0 * s
	var tip := root + Vector2(f * 36.0 * s + spread * 0.7, (-78.0 + dance) * s)
	var p1 := root + Vector2(spread * 0.4, -28.0 * s)
	var p2 := tip + Vector2(-dance * 0.5, 20.0 * s)
	return _build_bezier(root, p1, p2, tip)


func _curve_guard(root: Vector2, slot: int, total: int, f: float, s: float) -> PackedVector2Array:
	var ratio: float = float(slot) / float(maxi(total - 1, 1)) - 0.5
	var shield_x: float = f * 44.0 * s
	var shield_y: float = root.y - 20.0 * s + ratio * 52.0 * s
	var p1 := root + Vector2(f * 26.0 * s, 10.0 * s)
	var p2 := Vector2(shield_x + f * 14.0 * s, shield_y + 12.0 * s)
	var tip := Vector2(shield_x - f * 6.0 * s, shield_y - 16.0 * s)
	return _build_bezier(root, p1, p2, tip)


func _curve_wall_cling(root: Vector2, slot: int, total: int, wall_side: int, s: float) -> PackedVector2Array:
	var dir_w: float = float(wall_side) if wall_side != 0 else -1.0
	var y_spread: float = lerpf(-52.0, 22.0, float(slot) / float(maxi(total - 1, 1))) * s
	var wall_x: float = dir_w * 34.0 * s
	var tip := Vector2(wall_x, root.y + y_spread)
	var p1 := root + Vector2(dir_w * 12.0 * s, y_spread * 0.25 - 10.0 * s)
	var p2 := Vector2(wall_x - dir_w * 12.0 * s, root.y + y_spread * 0.72)
	return _build_bezier(root, p1, p2, tip)


func _curve_entangled(root: Vector2, slot: int, f: float, s: float) -> PackedVector2Array:
	var vib: float = sin(anim_time * 28.0 + float(slot) * 2.1) * 4.5 * s
	var coil_c: Vector2 = Vector2(f * (18.0 + float(slot) * 8.0) * s, root.y + 8.0 * s + vib)
	var p1 := root + Vector2(f * 22.0 * s, 16.0 * s)
	var p2 := coil_c + Vector2(-f * 18.0 * s, -14.0 * s)
	var tip := coil_c + Vector2(f * 10.0 * s, 10.0 * s)
	return _build_bezier(root, p1, p2, tip)


func _curve_grapple(root: Vector2, slot: int, total: int, target_local: Vector2, s: float) -> PackedVector2Array:
	var spread: float = (float(slot) - float(total - 1) * 0.5) * 26.0 * s
	var wrap_angle: float = anim_time * 9.0 + float(slot) * 2.1
	var tip := target_local + Vector2(cos(wrap_angle) * 24.0 * s, spread + sin(wrap_angle) * 16.0 * s)
	var mid := root.lerp(target_local, 0.5) + Vector2(0.0, spread * 0.65)
	return _build_bezier(root, mid, target_local + Vector2(0.0, spread * 0.9), tip)


func _curve_hit(root: Vector2, idx: int, f: float, s: float) -> PackedVector2Array:
	var a: float = -2.2 + float(idx) * 0.55 + sin(anim_time * 22.0 + float(idx)) * 0.35
	var dir := Vector2(cos(a) * -f, sin(a))
	var tip := root + dir * 72.0 * s
	var p1 := root + dir * 28.0 * s + Vector2(0.0, -16.0)
	var p2 := root + dir * 56.0 * s + Vector2(0.0, 14.0)
	return _build_bezier(root, p1, p2, tip)


func _curve_ko(root: Vector2, idx: int, f: float, height_above_floor: float, s: float) -> PackedVector2Array:
	var side: float = -1.0 if idx < 4 else 1.0
	var spread: float = (float(idx % 4) + 0.6) * 26.0 * s * side * f
	var tip := Vector2(root.x + spread, height_above_floor - 4.0)
	var p1 := root + Vector2(spread * 0.35, 16.0 * s)
	var p2 := Vector2(root.x + spread * 0.75, height_above_floor - 10.0)
	return _build_bezier(root, p1, p2, tip)


func _curve_attack(
	root: Vector2,
	slot: int,
	total: int,
	f: float,
	tag: String,
	phase: String,
	prog: float,
	reach: float,
	s: float,
	style: String = "",
	proj_kind: String = ""
) -> PackedVector2Array:
	var r: float = reach * s
	var spread: float = (float(slot) - float(total - 1) * 0.5)

	if phase == "startup":
		var coil: float = sin(prog * PI * 0.5)
		if proj_kind in ["boulder", "earth_spire"]:
			# Reach down to scoop rock out of the seafloor!
			var tip_ec := root + Vector2(f * (34.0 + spread * 14.0) * r, (30.0 * coil) * s)
			return _build_bezier(root, root + Vector2(f * 26.0 * r, 24.0 * s), tip_ec + Vector2(-f * 12.0 * s, -16.0 * s), tip_ec)
		var back := Vector2(-f * (40.0 + absf(spread) * 10.0) * r * coil, (-28.0 + spread * 16.0) * s)
		var tip := root + back
		var p1 := root + Vector2(-f * 18.0 * r, 14.0 * s)
		var p2 := tip + Vector2(f * 16.0 * s, -24.0 * s)
		return _build_bezier(root, p1, p2, tip)

	var ext: float = 1.0 if phase == "active" else (1.0 - prog * 0.72)

	match tag:
		"light", "air_light":
			if style == "fire":
				var f_ang: float = 0.25 - prog * 0.95 + spread * 0.15
				var f_len: float = 118.0 * r * ext
				var tip := root + Vector2(cos(f_ang) * f_len * f, sin(f_ang) * f_len - 10.0 * s)
				return _build_bezier(root, root + Vector2(f * 32.0 * r, 18.0 * s), root + Vector2(f * 76.0 * r * ext, sin(f_ang) * f_len * 0.4), tip)
			elif style == "water":
				var wx: float = f * (124.0 * r * ext)
				var wy: float = (-18.0 + sin(prog * PI * 2.5 + float(slot) * 0.9) * 32.0 + spread * 16.0) * s
				var tip := root + Vector2(wx, wy)
				return _build_bezier(root, root + Vector2(wx * 0.35, -34.0 * s), root + Vector2(wx * 0.72, wy + 24.0 * s), tip)
			elif style == "earth":
				var ex: float = f * (118.0 * r * ext)
				var ey: float = lerpf(-58.0 * s, 22.0 * s, prog) + spread * 14.0 * s
				var tip := root + Vector2(ex, ey)
				return _build_bezier(root, root + Vector2(f * 36.0 * r, -54.0 * s), root + Vector2(ex * 0.8, ey - 24.0 * s), tip)
			elif style == "air":
				var a_ang: float = -0.85 + prog * 1.45 + spread * 0.18
				var a_len: float = 128.0 * r * ext
				var tip := root + Vector2(cos(a_ang) * a_len * f, sin(a_ang) * a_len * 0.78 - 10.0 * s)
				return _build_bezier(root, root + Vector2(f * 40.0 * r, -30.0 * s), root + Vector2(cos(a_ang - 0.25) * a_len * 0.7 * f, sin(a_ang - 0.25) * a_len * 0.5), tip)
			elif style == "blue_ringed":
				var nx: float = f * (126.0 * r * ext)
				var ny: float = (-12.0 + spread * 10.0) * s
				var tip := root + Vector2(nx, ny)
				return _build_bezier(root, root + Vector2(nx * 0.4, ny * 0.4), root + Vector2(nx * 0.78, ny * 0.9), tip)
			var r_var: float = 1.07 - absf(spread) * 0.09
			var arc_s: float = -1.0 if slot % 2 == 0 else 1.0
			var punch_x: float = f * (116.0 * r * r_var * ext)
			var punch_y: float = (-14.0 + spread * 12.0 + sin(prog * PI * 3.0 + float(slot)) * 14.0) * s
			var tip := root + Vector2(punch_x, punch_y)
			var p1 := root + Vector2(f * (34.0 + arc_s * 6.0) * r * ext, (-20.0 + arc_s * 16.0 + spread * 10.0) * s)
			var p2 := root + Vector2(f * (84.0 * r_var) * r * ext, punch_y - arc_s * 14.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"light2":
			if style == "fire":
				var f2_x: float = f * 128.0 * r * ext
				var f2_y: float = lerpf(16.0 * s, -48.0 * s, prog) + spread * 14.0 * s
				var tip := root + Vector2(f2_x, f2_y)
				return _build_bezier(root, root + Vector2(f * 32.0 * r, 22.0 * s), root + Vector2(f2_x * 0.78, f2_y + 18.0 * s), tip)
			elif style == "water":
				var w2_ang: float = 0.7 - prog * 1.4 + spread * 0.2
				var w2_len: float = 136.0 * r * ext
				var tip := root + Vector2(cos(w2_ang) * w2_len * f, sin(w2_ang) * w2_len * 0.75 - 12.0 * s)
				return _build_bezier(root, root + Vector2(f * 36.0 * r, 24.0 * s), root + Vector2(cos(w2_ang + 0.25) * w2_len * 0.7 * f, sin(w2_ang + 0.25) * w2_len * 0.5), tip)
			elif style == "mimic":
				var m2_x: float = f * 148.0 * r * ext
				var m2_y: float = (-18.0 + sin(prog * PI * 4.0 + float(slot)) * 24.0) * s
				var tip := root + Vector2(m2_x, m2_y)
				return _build_bezier(root, root + Vector2(m2_x * 0.3, -38.0 * s), root + Vector2(m2_x * 0.72, m2_y + 28.0 * s), tip)
			var cross_x: float = f * (126.0 * r * ext)
			var cross_y: float = (-26.0 + spread * 34.0 + cos(prog * PI * 2.5 + float(slot)) * 18.0) * s
			var tip := root + Vector2(cross_x, cross_y)
			var p1 := root + Vector2(f * 30.0 * r, 24.0 * s - spread * 20.0)
			var p2 := root + Vector2(f * 92.0 * r * ext, cross_y - 16.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"light3":
			var fin_ang: float = -0.55 + prog * 1.15 + spread * 0.25
			var fin_len: float = 144.0 * r * ext
			var tip := root + Vector2(cos(fin_ang) * fin_len * f, sin(fin_ang) * fin_len * 0.72 - 14.0 * s)
			var p1 := root + Vector2(f * 42.0 * r, -32.0 * s + spread * 14.0)
			var p2 := root + Vector2(cos(fin_ang - 0.25) * fin_len * 0.72 * f, sin(fin_ang - 0.25) * fin_len * 0.45)
			return _build_bezier(root, p1, p2, tip)
		"light4":
			var up_slash_y: float = (-42.0 + spread * 26.0 + sin(prog * PI * 4.0 + float(slot)) * 18.0) * s
			var tip := root + Vector2(f * 136.0 * r * ext, up_slash_y)
			return _build_bezier(root, root + Vector2(f * 36.0 * r, 20.0 * s), root + Vector2(f * 96.0 * r * ext, up_slash_y * 1.2), tip)
		"light5":
			var blitz_ang: float = -0.65 + prog * 1.35 + spread * 0.22
			var blitz_len: float = 154.0 * r * ext
			var tip := root + Vector2(cos(blitz_ang) * blitz_len * f, sin(blitz_ang) * blitz_len * 0.65 - 8.0 * s)
			return _build_bezier(root, root + Vector2(f * 44.0 * r, -24.0 * s), root + Vector2(cos(blitz_ang - 0.2) * blitz_len * 0.7 * f, sin(blitz_ang - 0.2) * blitz_len * 0.45), tip)
		"titan_slam":
			var r_var_t: float = 1.08 - absf(spread) * 0.11
			var arc_s_t: float = -1.0 if slot % 2 == 0 else 1.0
			var smash_x: float = f * (134.0 * r_var_t + spread * 12.0) * r * ext
			var smash_y: float = lerpf(-88.0 * s, 30.0 * s, clampf(prog * 1.4, 0.0, 1.0)) + spread * 10.0 * s
			var tip := root + Vector2(smash_x, smash_y)
			var p1 := root + Vector2(f * (42.0 + arc_s_t * 8.0) * r, (-84.0 + spread * 26.0) * s * (1.0 - prog * 0.85))
			var p2 := root + Vector2(smash_x * 0.78, smash_y + (-36.0 + arc_s_t * 16.0) * s)
			return _build_bezier(root, p1, p2, tip)
		"mimic_snake":
			var sn_x: float = f * (186.0 * r * ext)
			var wave_y: float = sin(prog * PI * 3.0 + float(slot) * 0.7) * 14.0 * s
			var tip := Vector2(root.x + sn_x, -10.0 + spread * 6.0)
			var p1 := root + Vector2(sn_x * 0.35, -24.0 * s + wave_y)
			var p2 := Vector2(root.x + sn_x * 0.72, -4.0 - wave_y)
			return _build_bezier(root, p1, p2, tip)
		"mimic_manta":
			var fan_ang: float = -1.65 + spread * 0.42
			var fan_len: float = 150.0 * r * ext
			var tip := root + Vector2(cos(fan_ang) * fan_len * f * 0.85 + f * 36.0 * r, sin(fan_ang) * fan_len)
			var p1 := root + Vector2(f * 42.0 * r, -16.0 * s + spread * 12.0)
			var p2 := root.lerp(tip, 0.65) + Vector2(f * 20.0 * r, -18.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"low":
			var sweep_x: float = f * (124.0 * r * ext)
			var tip := Vector2(root.x + sweep_x, -6.0 + spread * 6.0)
			var p1 := root + Vector2(f * 32.0 * r, 24.0 * s)
			var p2 := Vector2(root.x + sweep_x * 0.65, -2.0)
			return _build_bezier(root, p1, p2, tip)
		"anti_air":
			var up_x: float = f * (68.0 + spread * 18.0) * r * ext
			var up_y: float = -132.0 * r * ext
			var tip := root + Vector2(up_x, up_y)
			var p1 := root + Vector2(f * 38.0 * r, -16.0 * s)
			var p2 := root + Vector2(up_x * 0.9, up_y * 0.55)
			return _build_bezier(root, p1, p2, tip)
		"meteor":
			var dn_x: float = f * (96.0 + spread * 16.0) * r * ext
			var dn_y: float = 84.0 * r * ext
			var tip := root + Vector2(dn_x, dn_y)
			var p1 := root + Vector2(f * 45.0 * r, -26.0 * s)
			var p2 := root + Vector2(dn_x * 0.8, dn_y * 0.4)
			return _build_bezier(root, p1, p2, tip)
		"heavy":
			if proj_kind == "bubble_spread" or proj_kind == "bubble":
				var b_ang: float = -0.35 + spread * 0.34
				var b_len: float = 110.0 * r * ext
				var tip_bh := root + Vector2(cos(b_ang) * b_len * f, sin(b_ang) * b_len * 0.65)
				return _build_bezier(root, root + Vector2(f * 36.0 * r, -22.0 * s), tip_bh + Vector2(-f * 20.0 * s, 14.0 * s), tip_bh)
			var r_var_h: float = 1.08 - absf(spread) * 0.11
			var arc_s_h: float = -1.0 if slot % 2 == 0 else 1.0
			var slam_x: float = f * (148.0 * r * r_var_h * ext)
			var base_hy: float = (-36.0 * (1.0 - prog) + 22.0 * prog) * s
			var arc_y: float = base_hy + spread * 11.0 * s
			var tip := root + Vector2(slam_x, arc_y)
			var p1 := root + Vector2(f * (42.0 + arc_s_h * 6.0) * r, (-32.0 + spread * 9.0) * s)
			var p2 := root + Vector2(f * (104.0 * r_var_h) * r * ext, arc_y + (-12.0 + arc_s_h * 8.0) * s)
			return _build_bezier(root, p1, p2, tip)
		"special_pull":
			var pull_x: float = f * (218.0 * r * ext)
			var tip := root + Vector2(pull_x, (-10.0 + spread * 18.0) * s)
			var p1 := root + Vector2(pull_x * 0.35, spread * 24.0 * s)
			var p2 := root + Vector2(pull_x * 0.72, -spread * 16.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"special_dash":
			var trail_x: float = -f * (95.0 * r * ext)
			var tip := root + Vector2(trail_x, (spread * 16.0 + sin(anim_time * 30.0 + float(slot)) * 12.0) * s)
			var p1 := root + Vector2(-f * 32.0 * r, spread * 10.0 * s)
			var p2 := tip + Vector2(f * 26.0 * r, -spread * 8.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"special_cast", "special_blink":
			if proj_kind == "boulder" or proj_kind == "earth_spire":
				# Earth throw/erupt: heave boulders upward from low ground
				var eb_y: float = lerpf(32.0 * s, -48.0 * s, prog) + spread * 14.0 * s
				var tip_er := root + Vector2(f * 116.0 * r * ext, eb_y)
				return _build_bezier(root, root + Vector2(f * 36.0 * r, 24.0 * s), root + Vector2(f * 84.0 * r * ext, eb_y + 20.0 * s), tip_er)
			elif proj_kind == "fireball":
				# Twin dragon-flame funnel arms thrusting forward
				var spread_fb: float = spread * (26.0 - prog * 10.0) * s
				var tip_fb := root + Vector2(f * 124.0 * r * ext, -18.0 * s + spread_fb)
				return _build_bezier(root, root + Vector2(f * 38.0 * r, spread_fb * 1.4), tip_fb + Vector2(-f * 24.0 * r, -spread_fb * 0.6), tip_fb)
			elif proj_kind == "tidal_wave" or proj_kind == "geyser":
				# Wide graceful water-parting sweep
				var w_ang: float = lerpf(-0.9, 0.45, prog) + spread * 0.24
				var w_len: float = 122.0 * r * ext
				var tip_wa := root + Vector2(cos(w_ang) * w_len * f, sin(w_ang) * w_len * 0.72)
				return _build_bezier(root, root + Vector2(f * 38.0 * r, -24.0 * s), root + Vector2(cos(w_ang) * w_len * 0.7 * f, sin(w_ang) * w_len * 0.42), tip_wa)
			elif proj_kind == "tornado":
				# Counter-rotating cyclone spiral funnel
				var cy_a: float = anim_time * 20.0 + float(slot) * 2.1
				var tip_to := root + Vector2(f * 110.0 * r * ext, -20.0 * s + sin(cy_a) * 32.0 * s)
				return _build_bezier(root, root + Vector2(f * 34.0 * r, cos(cy_a) * 30.0 * s), tip_to + Vector2(-f * 26.0 * r, -sin(cy_a) * 24.0 * s), tip_to)
			var cast_x: float = f * (116.0 * r * ext)
			var tip := root + Vector2(cast_x, (-20.0 + spread * 28.0) * s)
			var p1 := root + Vector2(f * 38.0 * r, spread * 32.0 * s)
			var p2 := tip + Vector2(-f * 24.0 * r, -spread * 16.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"special_updraft":
			var up_ang: float = anim_time * 22.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var up_rad: float = (94.0 + sin(prog * PI) * 42.0) * r * ext
			var up_h: float = (-46.0 - float(slot) * 10.0) * s
			var tip := root + Vector2(cos(up_ang) * up_rad, up_h + sin(up_ang) * 28.0 * s)
			var p1 := root + Vector2(cos(up_ang - 0.65) * up_rad * 0.45, up_h * 0.35)
			var p2 := root + Vector2(cos(up_ang - 0.30) * up_rad * 0.85, up_h * 0.75)
			return _build_bezier(root, p1, p2, tip)
		"special_quake":
			var q_side: float = -1.0 if slot % 2 == 0 else 1.0
			var q_x: float = q_side * (56.0 + absf(spread) * 24.0) * r * ext
			var q_y: float = lerpf(-78.0 * s, 28.0 * s, clampf(prog * 1.35, 0.0, 1.0))
			var tip := root + Vector2(q_x, q_y)
			return _build_bezier(root, root + Vector2(q_x * 0.35, -52.0 * s), root + Vector2(q_x * 0.78, q_y - 24.0 * s), tip)
		"super_vortex":
			var ang: float = anim_time * 18.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var rad: float = 156.0 * r * ext
			var tip := root + Vector2(cos(ang) * rad, sin(ang) * rad * 0.75 - 12.0 * s)
			var p1 := root + Vector2(cos(ang - 0.7) * rad * 0.45, sin(ang - 0.7) * rad * 0.35)
			var p2 := root + Vector2(cos(ang - 0.35) * rad * 0.85, sin(ang - 0.35) * rad * 0.6)
			return _build_bezier(root, p1, p2, tip)
		"super_blitz":
			var flurry_x: float = f * (158.0 + sin(anim_time * 42.0 + float(slot) * 1.4) * 38.0) * r * ext
			var flurry_y: float = (spread * 22.0 + cos(anim_time * 36.0 + float(slot)) * 18.0) * s
			var tip := root + Vector2(flurry_x, flurry_y)
			var p1 := root + Vector2(f * 50.0 * r, flurry_y * 0.4)
			var p2 := root + Vector2(flurry_x * 0.72, flurry_y * 1.2)
			return _build_bezier(root, p1, p2, tip)
		"super_sweep":
			var wave_ang: float = -0.75 + prog * 1.55 + spread * 0.16
			var len_s: float = 198.0 * r * ext
			var tip := root + Vector2(cos(wave_ang) * len_s * f, sin(wave_ang) * len_s * 0.75)
			var p1 := root + Vector2(f * 52.0 * r, -35.0 * s + spread * 14.0)
			var p2 := root + Vector2(cos(wave_ang - 0.25) * len_s * 0.7 * f, sin(wave_ang - 0.25) * len_s * 0.5)
			return _build_bezier(root, p1, p2, tip)
		"super_nova":
			var star_ang: float = float(slot) * (TAU / 8.0) + anim_time * 4.5
			var star_r: float = 138.0 * r * ext
			var tip := root + Vector2(cos(star_ang) * star_r, sin(star_ang) * star_r)
			var p1 := root + Vector2(cos(star_ang) * star_r * 0.45, sin(star_ang) * star_r * 0.45)
			var p2 := root + Vector2(cos(star_ang + 0.3) * star_r * 0.8, sin(star_ang + 0.3) * star_r * 0.8)
			return _build_bezier(root, p1, p2, tip)
		"air_cutter":
			var ac_ang: float = -0.9 + prog * 1.85 + spread * 0.22
			var ac_len: float = 165.0 * r * ext
			var tip := root + Vector2(cos(ac_ang) * ac_len * f, sin(ac_ang) * ac_len * 0.65 - 12.0 * s)
			return _build_bezier(root, root + Vector2(f * 42.0 * r, -32.0 * s), root + Vector2(cos(ac_ang - 0.2) * ac_len * 0.7 * f, sin(ac_ang - 0.2) * ac_len * 0.45), tip)
		"earth_boulder":
			var eb_x: float = f * (135.0 + spread * 14.0) * r * ext
			var eb_y: float = lerpf(-90.0 * s, 28.0 * s, clampf(prog * 1.4, 0.0, 1.0))
			var tip := root + Vector2(eb_x, eb_y)
			return _build_bezier(root, root + Vector2(f * 48.0 * r, -80.0 * s), root + Vector2(eb_x * 0.85, eb_y - 30.0 * s), tip)
		"fire_whip":
			var fw_x: float = f * 162.0 * r * ext
			var fw_y: float = (-24.0 + sin(prog * PI * 3.0 + float(slot)) * 28.0 + spread * 14.0) * s
			var tip := root + Vector2(fw_x, fw_y)
			return _build_bezier(root, root + Vector2(fw_x * 0.38, -28.0 * s), root + Vector2(fw_x * 0.75, fw_y + 18.0 * s), tip)
		"fire_upper":
			var fu_x: float = f * (74.0 + spread * 14.0) * r * ext
			var fu_y: float = -148.0 * r * ext
			var tip := root + Vector2(fu_x, fu_y)
			return _build_bezier(root, root + Vector2(f * 36.0 * r, -24.0 * s), root + Vector2(fu_x * 0.85, fu_y * 0.55), tip)
		"water_lash":
			var wl_x: float = f * 176.0 * r * ext
			var wave_w: float = sin(prog * PI * 3.5 + float(slot) * 0.8) * 18.0 * s
			var tip := root + Vector2(wl_x, -12.0 * s + wave_w)
			return _build_bezier(root, root + Vector2(wl_x * 0.35, -30.0 * s + wave_w), root + Vector2(wl_x * 0.72, 8.0 - wave_w), tip)
		"water_slide":
			var ws_x: float = -f * 85.0 * r * ext
			var tip := root + Vector2(ws_x, (18.0 + spread * 12.0) * s)
			return _build_bezier(root, root + Vector2(-f * 28.0 * r, 22.0 * s), tip + Vector2(f * 20.0 * r, 4.0 * s), tip)
		"super_hurricane":
			var h_ang: float = anim_time * 22.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var h_rad: float = 166.0 * r * ext
			var tip := root + Vector2(cos(h_ang) * h_rad, sin(h_ang) * h_rad * 0.8 - 22.0 * s)
			return _build_bezier(root, root + Vector2(cos(h_ang - 0.6) * h_rad * 0.45, sin(h_ang - 0.6) * h_rad * 0.35), root + Vector2(cos(h_ang - 0.3) * h_rad * 0.85, sin(h_ang - 0.3) * h_rad * 0.6), tip)
		"super_inferno":
			var f_x: float = f * (170.0 + sin(anim_time * 38.0 + float(slot)) * 34.0) * r * ext
			var f_y: float = (spread * 24.0 + cos(anim_time * 30.0 + float(slot)) * 20.0) * s
			var tip := root + Vector2(f_x, f_y)
			return _build_bezier(root, root + Vector2(f * 50.0 * r, f_y * 0.4), root + Vector2(f_x * 0.72, f_y * 1.15), tip)
		"super_abyss":
			var ab_ang: float = anim_time * 16.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var ab_rad: float = 178.0 * r * ext
			var wave_y: float = sin(anim_time * 24.0 + float(slot) * 1.1) * 30.0 * s
			var tip := root + Vector2(cos(ab_ang) * ab_rad, sin(ab_ang) * ab_rad * 0.78 - 18.0 * s + wave_y)
			var p1 := root + Vector2(cos(ab_ang - 0.75) * ab_rad * 0.48, sin(ab_ang - 0.75) * ab_rad * 0.36)
			var p2 := root + Vector2(cos(ab_ang - 0.35) * ab_rad * 0.88, sin(ab_ang - 0.35) * ab_rad * 0.68 - wave_y * 0.5)
			return _build_bezier(root, p1, p2, tip)
		"poke":
			var pk_x: float = f * (146.0 * r * ext)
			var tip := root + Vector2(pk_x, (-10.0 + spread * 10.0) * s)
			return _build_bezier(root, root + Vector2(pk_x * 0.35, -16.0 * s), root + Vector2(pk_x * 0.72, spread * 8.0 * s), tip)
		"overhead", "spec_rekka_2_over":
			var ov_ang: float = lerpf(-1.75, 0.38, prog) + spread * 0.18
			var ov_len: float = 152.0 * r * ext
			var tip := root + Vector2(cos(ov_ang) * ov_len * f, sin(ov_ang) * ov_len * 0.78 - 16.0 * s)
			return _build_bezier(root, root + Vector2(f * 34.0 * r, -68.0 * s), root + Vector2(cos(ov_ang - 0.3) * ov_len * 0.65 * f, sin(ov_ang - 0.3) * ov_len * 0.55 - 24.0 * s), tip)
		"low_heavy", "spec_rekka_2_low":
			var lh_x: float = f * (152.0 * r * ext)
			var tip := Vector2(root.x + lh_x, -6.0 + spread * 5.0)
			return _build_bezier(root, root + Vector2(f * 36.0 * r, 26.0 * s), Vector2(root.x + lh_x * 0.68, -4.0), tip)
		"air_throw":
			var at_ang: float = anim_time * 12.0 + float(slot) * 1.6
			var tip := root + Vector2(f * 78.0 * r * ext + cos(at_ang) * 18.0 * s, (18.0 + spread * 24.0 + sin(at_ang) * 14.0) * s)
			return _build_bezier(root, root + Vector2(f * 34.0 * r, -10.0 * s), tip + Vector2(-f * 20.0 * s, -22.0 * s), tip)
		"spec_rekka_1", "spec_6s_rush":
			var sr_x: float = f * (132.0 * r * ext)
			var sr_y: float = (spread * 20.0 + sin(prog * PI * 3.0 + float(slot)) * 16.0) * s
			var tip := root + Vector2(sr_x, sr_y)
			return _build_bezier(root, root + Vector2(f * 42.0 * r, sr_y * 0.35), root + Vector2(sr_x * 0.75, sr_y * 1.15), tip)
		"spec_6s_whip":
			var wh_x: float = f * (205.0 * r * ext)
			var wh_y: float = (spread * 12.0 + sin(prog * PI * 2.5 + float(slot)) * 12.0) * s
			var tip := root + Vector2(wh_x, wh_y)
			return _build_bezier(root, root + Vector2(wh_x * 0.35, -22.0 * s), root + Vector2(wh_x * 0.70, wh_y + 14.0 * s), tip)
		"spec_6s_shield":
			var sh_a: float = float(slot) * (TAU / float(maxi(total, 1))) + anim_time * 8.0
			var sh_r: float = 92.0 * r * ext
			var tip := root + Vector2(cos(sh_a) * sh_r, sin(sh_a) * sh_r * 0.85)
			return _build_bezier(root, root + Vector2(cos(sh_a - 0.5) * sh_r * 0.45, sin(sh_a - 0.5) * sh_r * 0.4), tip + Vector2(sin(sh_a) * 18.0 * s, -cos(sh_a) * 18.0 * s), tip)
		"spec_air_dive":
			var ad_x: float = f * (112.0 + spread * 14.0) * r * ext
			var ad_y: float = 94.0 * r * ext
			var tip := root + Vector2(ad_x, ad_y)
			return _build_bezier(root, root + Vector2(-f * 26.0 * r, -30.0 * s), root + Vector2(ad_x * 0.72, ad_y * 0.45), tip)
		"spec_air_cast":
			var ac_x: float = f * (96.0 + spread * 18.0) * r * ext
			var tip := root + Vector2(ac_x, (32.0 + spread * 18.0) * s)
			return _build_bezier(root, root + Vector2(f * 32.0 * r, -16.0 * s), tip + Vector2(-f * 18.0 * s, -12.0 * s), tip)
		_:
			var r_var_def: float = 1.06 - absf(spread) * 0.10
			var arc_s_def: float = -1.0 if slot % 2 == 0 else 1.0
			var def_x: float = f * (118.0 * r * r_var_def * ext)
			var tip := root + Vector2(def_x, (-10.0 + spread * 12.0) * s)
			var p1 := root + Vector2(f * 36.0 * r, (spread * 24.0 + arc_s_def * 12.0) * s)
			var p2 := root + Vector2(def_x * 0.72, tip.y - arc_s_def * 14.0 * s)
			return _build_bezier(root, p1, p2, tip)


## Returns the local-space coordinate of the leading active attack arm tip for hit VFX placement.
func get_active_strike_tip_local() -> Vector2:
	for i in [7, 3, 6, 2, 5, 1, 4, 0]:
		if roles[i] == Role.ATTACK:
			var pts: PackedVector2Array = points[i]
			return pts[POINTS_PER_ARM - 1]
	return Vector2(0.0, -56.0)


func _compute_normals(pts: PackedVector2Array) -> PackedVector2Array:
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


func _draw_tapered_capsule_chain(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	norms: PackedVector2Array,
	r_base: float,
	r_tip: float,
	col: Color,
	start_j: int = 0,
	start_cap: bool = true
) -> void:
	## Single indexed triangle-array call with full 14-point smooth curvature and rounded caps.
	var n: int = pts.size()
	if n < 2 or start_j >= n - 1:
		return
	var m: int = n - start_j
	var v_cnt: int = m * 2 + 6 + (6 if start_cap else 0)
	if _work_verts.size() != v_cnt:
		_work_verts.resize(v_cnt)
		_work_cols.resize(v_cnt)
	_work_cols.fill(col)

	var denom: float = float(n - 1)
	for k in range(m):
		var j: int = start_j + k
		var r_j: float = lerpf(r_base, r_tip, pow(float(j) / denom, 0.85))
		if k == 0 and not start_cap:
			r_j *= 0.76
		var off: Vector2 = norms[j] * r_j
		_work_verts[k * 2] = pts[j] + off
		_work_verts[k * 2 + 1] = pts[j] - off

	var tip_c_idx: int = m * 2
	var tip_pt: Vector2 = pts[n - 1]
	var tan_tip: Vector2 = (pts[n - 1] - pts[n - 2])
	tan_tip = tan_tip.normalized() if tan_tip.length_squared() > 0.001 else Vector2.DOWN
	var nm_tip: Vector2 = norms[n - 1]
	_work_verts[tip_c_idx] = tip_pt
	for c in range(5):
		_work_verts[tip_c_idx + 1 + c] = tip_pt + (nm_tip * _CAP_COS[c] + tan_tip * _CAP_SIN[c]) * r_tip

	if start_cap:
		var root_c_idx: int = tip_c_idx + 6
		var root_pt: Vector2 = pts[start_j]
		var r_start: float = lerpf(r_base, r_tip, pow(float(start_j) / denom, 0.85))
		var tan_root: Vector2 = (pts[start_j + 1] - pts[start_j])
		tan_root = tan_root.normalized() if tan_root.length_squared() > 0.001 else Vector2.DOWN
		var nm_root: Vector2 = norms[start_j]
		_work_verts[root_c_idx] = root_pt
		for c in range(5):
			_work_verts[root_c_idx + 1 + c] = root_pt + (-nm_root * _CAP_COS[c] - tan_root * _CAP_SIN[c]) * r_start

	var indices: PackedInt32Array = _get_ribbon_indices(m, start_cap)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, _work_verts, _work_cols)


func _draw_shifted_accent_chain(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	r_base: float,
	r_tip: float,
	width_ratio: float,
	shift_ratio: float,
	col: Color,
	prefer_top: bool
) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	var poly_cnt: int = n - 1
	if _work_poly_pts.size() != poly_cnt:
		_work_poly_pts.resize(poly_cnt)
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
		_work_poly_pts[out_n] = pts[j] + seg_n * (r0 * shift_ratio)
		out_n += 1
	if out_n >= 2:
		var line_pts := _work_poly_pts.slice(0, out_n) if out_n < poly_cnt else _work_poly_pts
		var avg_w: float = maxf(1.5, (r_base + r_tip) * 0.42 * width_ratio)
		canvas.draw_polyline(line_pts, col, avg_w, not _is_web)


## Renders a 4-vertex-wide per-segment cel-shaded tentacle ribbon with upper wet highlight,
## core body tone, lower shadow band, and collar ambient occlusion near the neck root.
func _draw_shaded_ribbon(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	norms: PackedVector2Array,
	r_base: float,
	r_tip: float,
	body_col: Color,
	hi_col: Color,
	sh_col: Color,
	ao_strength: float,
	start_j: int = 0,
	start_cap: bool = true
) -> void:
	var n: int = pts.size()
	if n < 2 or start_j >= n - 1:
		return
	var m: int = n - start_j
	var v_cnt: int = m * 4 + 6 + (6 if start_cap else 0)
	if _work_verts.size() != v_cnt:
		_work_verts.resize(v_cnt)
		_work_cols.resize(v_cnt)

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
		_work_verts[row + 0] = pts[j] - nm * r_j
		_work_verts[row + 1] = pts[j] - nm * (r_j * 0.24)
		_work_verts[row + 2] = pts[j] + nm * (r_j * 0.24)
		_work_verts[row + 3] = pts[j] + nm * r_j
		_work_cols[row + 0] = c_neg
		_work_cols[row + 1] = c_mid_neg
		_work_cols[row + 2] = c_mid_pos
		_work_cols[row + 3] = c_pos

	var tip_c_idx: int = m * 4
	var tip_pt: Vector2 = pts[n - 1]
	var tan_tip: Vector2 = (pts[n - 1] - pts[n - 2])
	tan_tip = tan_tip.normalized() if tan_tip.length_squared() > 0.001 else Vector2.DOWN
	var nm_tip: Vector2 = norms[n - 1]
	_work_verts[tip_c_idx] = tip_pt
	_work_cols[tip_c_idx] = body_col
	for c in range(5):
		_work_verts[tip_c_idx + 1 + c] = tip_pt + (nm_tip * _CAP_COS[c] + tan_tip * _CAP_SIN[c]) * r_tip
		_work_cols[tip_c_idx + 1 + c] = cel_sh.lerp(body_col, 0.55)

	if start_cap:
		var root_c_idx: int = tip_c_idx + 6
		var root_pt: Vector2 = pts[start_j]
		var r_start: float = lerpf(r_base, r_tip, pow(float(start_j) / denom, 0.72))
		var tan_root: Vector2 = (pts[start_j + 1] - pts[start_j])
		tan_root = tan_root.normalized() if tan_root.length_squared() > 0.001 else Vector2.DOWN
		var nm_root: Vector2 = norms[start_j]
		var r_col: Color = body_col.lerp(ao_tint, ao_strength)
		_work_verts[root_c_idx] = root_pt
		_work_cols[root_c_idx] = r_col
		for c in range(5):
			_work_verts[root_c_idx + 1 + c] = root_pt + (-nm_root * _CAP_COS[c] - tan_root * _CAP_SIN[c]) * r_start
			_work_cols[root_c_idx + 1 + c] = r_col

	var indices: PackedInt32Array = _get_ribbon4_indices(m, start_cap)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, _work_verts, _work_cols)


## Renders a UV-skinned hand-painted tentacle sprite bent smoothly along the 14-point arm spine.
## Automatically aligns dorsal skin (v = 0) outward/upward and suction cups (v = 1) inward/downward.
func _draw_textured_tentacle(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	norms: PackedVector2Array,
	tex: Texture2D,
	half_h: float,
	tint_col: Color,
	arm_idx: int = 0
) -> void:
	var n: int = pts.size()
	if n < 2 or tex == null:
		return
	var v_cnt: int = n * 2
	if _work_verts.size() != v_cnt:
		_work_verts.resize(v_cnt)
		_work_cols.resize(v_cnt)
	if _work_uvs.size() != v_cnt:
		_work_uvs.resize(v_cnt)
	_work_cols.fill(tint_col)

	var avg_n := Vector2.ZERO
	for nm in norms:
		avg_n += nm
	avg_n = avg_n.normalized() if avg_n.length_squared() > 0.001 else Vector2.DOWN
	var dorsal_pref: Vector2
	if absf(avg_n.x) > absf(avg_n.y) * 0.95:
		var mid_pt: Vector2 = pts[int(n / 2)] * 0.65 + pts[n - 1] * 0.35
		var dx_out: float = mid_pt.x - cached_neck_pos.x
		var out_x: float = signf(dx_out) if absf(dx_out) > 6.0 else (-cached_facing if arm_idx in [0, 1, 4, 5] else cached_facing)
		dorsal_pref = Vector2(out_x * 0.92, -0.38)
	else:
		dorsal_pref = Vector2(cached_facing * 0.25, -1.0)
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
		var hw_j: float = lerpf(half_h, half_h * 0.66, u * u)
		if j == 0:
			hw_j *= 0.88
		elif j == 1:
			hw_j *= 0.96
		_work_verts[j * 2] = pts[j] - sm_n * hw_j
		_work_verts[j * 2 + 1] = pts[j] + sm_n * hw_j
		_work_uvs[j * 2] = Vector2(u, v_neg)
		_work_uvs[j * 2 + 1] = Vector2(u, v_pos)

	var indices: PackedInt32Array = _get_tex_ribbon_indices(n)
	RenderingServer.canvas_item_add_triangle_array(
		canvas.get_canvas_item(),
		indices,
		_work_verts,
		_work_cols,
		_work_uvs,
		PackedInt32Array(),
		PackedFloat32Array(),
		tex.get_rid()
	)


## Draws a smooth muscular interbrachial crown tucked cleanly under the head so all 8 arms flow out seamlessly.
func _draw_body_core(
	canvas: CanvasItem,
	colors: Dictionary,
	style: String,
	body_scale: float,
	alpha_mult: float
) -> void:
	var npos: Vector2 = cached_neck_pos
	var hw: float = cached_collar_half_w * 0.92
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
	var vert_r: float = (22.0 if not cached_grounded else 16.0) * s
	var pouch := PackedVector2Array()
	var steps: int = 12
	for k in range(steps + 1):
		var ang: float = lerpf(-0.25 * PI, 1.25 * PI, float(k) / float(steps))
		var rx: float = cos(ang) * hw
		var ry: float = sin(ang) * vert_r - 4.0 * s
		var rel: Vector2 = Vector2(rx, ry) * cached_mantle_squash
		pouch.append(npos + rel.rotated(cached_mantle_tilt))
	canvas.draw_colored_polygon(pouch, core_col)


## Draws the muscular scalloped webbing skirt and dark collar cavity shadow anchoring arms to the neck rim.
func _draw_collar_webbing(
	canvas: CanvasItem,
	colors: Dictionary,
	body_scale: float,
	alpha_mult: float
) -> void:
	var npos: Vector2 = cached_neck_pos
	var hw: float = cached_collar_half_w * 0.92
	var s: float = body_scale
	var web_fill: Color = colors["body"].lerp(colors["shadow"], 0.44)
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
		rel *= cached_mantle_squash
		skirt[k] = npos + rel.rotated(cached_mantle_tilt)
	canvas.draw_colored_polygon(skirt, web_fill)
	canvas.draw_polyline(skirt, web_rim, maxf(1.8, 2.2 * s), not _is_web)

	# Dark neck-cavity occlusion shadow tucked right under the painted collar rim.
	var cavity_col := Color(0.04, 0.02, 0.07, 0.56 * alpha_mult)
	var cav := PackedVector2Array([
		npos + Vector2(-hw * 0.92, -1.5 * s).rotated(cached_mantle_tilt),
		npos + Vector2(-hw * 0.45, 5.8 * s).rotated(cached_mantle_tilt),
		npos + Vector2(hw * 0.45, 5.8 * s).rotated(cached_mantle_tilt),
		npos + Vector2(hw * 0.92, -1.5 * s).rotated(cached_mantle_tilt),
	])
	canvas.draw_colored_polygon(cav, cavity_col)


## Renders background, passive, active attack/grapple, or guard arm layers (supports painted Mantle-Crown Sandwich).
func draw_arm_layer(
	canvas: CanvasItem,
	pass_mode: int,
	colors: Dictionary,
	style: String,
	body_scale: float,
	is_active_attack: bool,
	arm_thickness: float = 1.0,
	alpha_mult: float = 1.0,
	tentacle_tex: Texture2D = null
) -> void:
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
			var pts: PackedVector2Array = points[i]
			var role: int = roles[i]
			var is_combat_front: bool = role in [Role.ATTACK, Role.GUARD, Role.GRAPPLE]
			if pass_mode == 1 and is_combat_front:
				continue
			if pass_mode == 2 and not is_combat_front:
				continue
			if pass_mode == 3 and not (role in [Role.ATTACK, Role.GRAPPLE]):
				continue
			if pass_mode == 4 and role != Role.GUARD:
				continue
			var norms: PackedVector2Array = _compute_normals(pts)
			var hh: float = 15.4 * body_scale * eff_thick * depth_thick_t
			var t_col: Color = front_tint if is_front_layer else back_tint
			if role == Role.ATTACK and is_active_attack:
				t_col = Color(minf(1.12, t_col.r * 1.08), minf(1.12, t_col.g * 1.06), minf(1.12, t_col.b * 1.04), alpha_mult)
			elif role == Role.ENTANGLED:
				t_col = t_col.lerp(Color(0.75, 0.45, 1.0, alpha_mult), 0.38)
			_draw_textured_tentacle(canvas, pts, norms, tentacle_tex, hh, t_col, i)
			if role == Role.GRAPPLE and pts.size() >= POINTS_PER_ARM:
				var gp: Vector2 = pts[POINTS_PER_ARM - 2]
				var g_col: Color = colors["accent"]
				if GameState.tex_glow != null:
					var gg: float = 18.0 * body_scale
					canvas.draw_texture_rect(GameState.tex_glow, Rect2(gp.x - gg, gp.y - gg, gg * 2.0, gg * 2.0), false, Color(g_col.r, g_col.g, g_col.b, 0.56 * alpha_mult))
				if GameState.tex_vortex_ring != null:
					var gw: float = 16.0 * body_scale
					var gh: float = 10.0 * body_scale
					canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(gp.x - gw, gp.y - gh, gw * 2.0, gh * 2.0), false, Color(g_col.lerp(Color.WHITE, 0.35).r, g_col.lerp(Color.WHITE, 0.35).g, g_col.lerp(Color.WHITE, 0.35).b, 0.85 * alpha_mult))
				else:
					canvas.draw_arc(gp, 12.0 * body_scale, 0.0, TAU, 12 if _is_web else 18, Color(g_col.r, g_col.g, g_col.b, 0.78 * alpha_mult), 2.6, not _is_web)
		if pass_mode == 0:
			_draw_body_core(canvas, colors, style, body_scale, alpha_mult)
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
		var pts: PackedVector2Array = points[i]
		var role: int = roles[i]
		var is_combat_front: bool = role in [Role.ATTACK, Role.GUARD, Role.GRAPPLE]
		if pass_mode == 1 and is_combat_front:
			continue
		if pass_mode == 2 and not is_combat_front:
			continue
		var norms: PackedVector2Array = _compute_normals(pts)
		var arm_col: Color = base_col
		if role == Role.ATTACK and is_active_attack:
			arm_col = base_col.lightened(0.12)
		elif role == Role.GRAPPLE:
			arm_col = base_col.lerp(accent_col, 0.22)
		elif role == Role.ENTANGLED:
			arm_col = base_col.lerp(Color("#a855f7"), 0.42)
		elif role == Role.WALL_CLING:
			arm_col = base_col.lerp(accent_col, 0.16)

		# 1. Crisp comic ink silhouette outline + single-pass 3-band cel-shaded body with collar AO
		var thick: float = body_scale * arm_thickness * depth_thick
		var r_base: float = 9.4 * thick
		var r_tip: float = 1.45 * thick
		var out_start: int = 1 if pass_mode == 2 else 0
		var use_start_cap: bool = (pass_mode != 2)
		var out_pad_b: float = (2.35 if _is_web else 1.75) * thick
		var out_pad_t: float = (1.65 if _is_web else 1.25) * thick
		var out_alpha: float = ((0.94 if is_front_layer else 0.78) if _is_web else (0.86 if is_front_layer else 0.62)) * alpha_mult
		var inner_arm_out := Color(outline_col.r, outline_col.g, outline_col.b, out_alpha)
		var ao_strength: float = 0.0 if pass_mode == 2 else (0.68 if is_front_layer else 0.80)

		_draw_tapered_capsule_chain(canvas, pts, norms, r_base + out_pad_b, r_tip + out_pad_t, inner_arm_out, out_start, use_start_cap)
		_draw_shaded_ribbon(canvas, pts, norms, r_base, r_tip, arm_col, hi_col, shadow_col, ao_strength, 0, use_start_cap)

		# 2. Species-specific painted markings & ink-rimmed suction cups
		var aa: bool = not _is_web
		for j in range(1, POINTS_PER_ARM - 1):
			var t0: float = float(j) / float(POINTS_PER_ARM - 1)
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

			if style == "dumbo" and j >= POINTS_PER_ARM - 4:
				var g_a: float = 0.42 + 0.30 * sin(anim_time * 7.0 + float(i))
				canvas.draw_circle(pt, rad * 1.05, Color(accent_col.r, accent_col.g, accent_col.b, g_a * 0.40))
				canvas.draw_circle(pt, rad * 0.65, accent_col)

			if style == "blue_ringed" and (j == 2 or j == 5 or j == 8):
				var pulse: float = 0.72 + 0.28 * sin(anim_time * 10.0 + float(i) + float(j))
				canvas.draw_circle(pt, rad * 0.68, Color(0.02, 0.08, 0.18, 0.85))
				canvas.draw_arc(pt, rad * 0.52, 0.0, TAU, 10 if _is_web else 14, Color(accent_col.r, accent_col.g, accent_col.b, pulse), 2.2 * body_scale, aa)
				if not _is_web:
					canvas.draw_arc(pt, rad * 0.76, 0.0, TAU, 14, Color(accent_col.r, accent_col.g, accent_col.b, pulse * 0.35), 1.8 * body_scale, true)

			if style == "kraken" and (j == 3 or j == 6 or j == 9):
				var tangent_k := Vector2(-nm.y, nm.x)
				var r_col := Color(0.75, 0.42, 1.0, 0.82 * alpha_mult)
				canvas.draw_line(pt - tangent_k * (rad * 0.55), pt + tangent_k * (rad * 0.55), r_col, 1.8 * body_scale, aa)
				canvas.draw_line(pt - nm * (rad * 0.40), pt + nm * (rad * 0.40), r_col, 1.4 * body_scale, aa)

			if style == "air" and j >= 4 and j % 3 == 1:
				var sw_a: float = anim_time * 7.0 + float(i) + float(j) * 0.5
				canvas.draw_arc(pt, rad * 1.12, sw_a, sw_a + PI * 1.15, 8 if _is_web else 10, Color(0.88, 0.99, 1.0, 0.65 * alpha_mult), 1.9 * body_scale, aa)
				canvas.draw_arc(pt, rad * 0.78, sw_a + PI, sw_a + PI * 1.8, 6 if _is_web else 8, Color(accent_col.r, accent_col.g, accent_col.b, 0.62 * alpha_mult), 1.6 * body_scale, aa)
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
			elif style == "fire" and j >= 2 and j <= POINTS_PER_ARM - 2:
				var next_pt: Vector2 = pts[j + 1]
				var zig: Vector2 = nm * (rad * (0.28 if j % 2 == 0 else -0.26))
				var n_zig: Vector2 = norms[j + 1] * (rad * (-0.24 if j % 2 == 0 else 0.24))
				canvas.draw_line(pt + zig, next_pt + n_zig, Color(1.0, 0.42, 0.04, 0.88 * alpha_mult), maxf(2.0, rad * 0.34), aa)
				canvas.draw_line(pt + zig, next_pt + n_zig, Color(1.0, 0.90, 0.36, 0.85 * alpha_mult), maxf(1.1, rad * 0.15), aa)
			elif style == "water" and j >= 3 and j % 2 == 0:
				canvas.draw_arc(pt, rad * 0.86, -PI * 0.8, 0.2, 6 if _is_web else 8, Color(0.84, 0.99, 1.0, 0.70 * alpha_mult), 1.9 * body_scale, aa)
				canvas.draw_circle(pt + nm * (rad * 0.42), rad * 0.28, Color(1.0, 1.0, 1.0, 0.74 * alpha_mult))

			if j >= 3 and j % 2 == 1:
				var down_n: Vector2 = nm if nm.y >= 0.0 else -nm
				var cup_pos: Vector2 = pt + down_n * (rad * 0.76)
				var cup_r: float = clampf(rad * 0.27, 1.5, 2.9 * body_scale)
				var c_col: Color = accent_col if role == Role.GRAPPLE else sucker_col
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
		_draw_collar_webbing(canvas, colors, body_scale, alpha_mult)


## Draws stylized elemental smear ribbons along active strike history curves without body-outline contamination.
func draw_arm_vfx_overlay(
	canvas: CanvasItem,
	colors: Dictionary,
	body_scale: float,
	is_active_attack: bool,
	is_anchored: bool,
	is_all_free_air: bool = false,
	guard_ratio: float = 1.0,
	style: String = "",
	is_heavy_or_super: bool = false
) -> void:
	## Draws glowing attack slash smears & stance rings OUTSIDE CanvasGroup silhouette outline.
	var accent_col: Color = colors["accent"]
	var aa: bool = not _is_web
	var w_mult: float = 1.32 if is_heavy_or_super else 1.0
	var slash_tex: Texture2D = GameState.tex_slash_arc
	var glow_tex: Texture2D = GameState.tex_glow
	var spark_tex: Texture2D = GameState.tex_spark_star
	var shock_tex: Texture2D = GameState.tex_shock_ring
	var vortex_tex: Texture2D = GameState.tex_vortex_ring
	var bolt_tex: Texture2D = GameState.tex_lightning_bolt
	var mist_tex: Texture2D = GameState.tex_mist_puff
	var blot_tex: Texture2D = GameState.tex_ink_blot
	var bub_tex: Texture2D = GameState.tex_bubble

	for i in range(ARM_COUNT):
		var pts: PackedVector2Array = points[i]
		var role: int = roles[i]
		var hist: Array = tip_history[i]
		if role == Role.ATTACK and is_active_attack and hist.size() >= 2:
			var trail_pts := PackedVector2Array()
			trail_pts.append(pts[POINTS_PER_ARM - 1])
			for hp in hist:
				trail_pts.append(hp)
			var tip_now: Vector2 = pts[POINTS_PER_ARM - 1]
			var seg_cnt: int = trail_pts.size() - 1
			for k in range(seg_cnt):
				var p0: Vector2 = trail_pts[k]
				var p1: Vector2 = trail_pts[k + 1]
				var dv: Vector2 = p1 - p0
				var seg_len: float = dv.length()
				if seg_len < 1.5:
					continue
				var alpha: float = (1.0 - float(k) / float(seg_cnt)) * 0.78
				var sw: float = lerpf(28.0, 9.0, float(k) / float(seg_cnt)) * body_scale * w_mult
				if slash_tex != null:
					canvas.draw_set_transform((p0 + p1) * 0.5, dv.angle(), Vector2.ONE)
					canvas.draw_texture_rect(slash_tex, Rect2(-seg_len * 0.9, -sw, seg_len * 1.8, sw * 2.0), false, Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.78))
					canvas.draw_texture_rect(slash_tex, Rect2(-seg_len * 0.75, -sw * 0.45, seg_len * 1.5, sw * 0.9), false, Color(1.0, 1.0, 1.0, alpha * 0.85))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					canvas.draw_line(p0, p1, Color(accent_col.r, accent_col.g, accent_col.b, alpha * 0.68), sw, aa)

			# Signature elemental painterly crest overlays along active strike arc
			var n_smear: int = mini(seg_cnt, 3)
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
							canvas.draw_set_transform((p0 + p1) * 0.5, dv.angle() + sin(anim_time * 32.0 + float(k)) * 0.18, Vector2.ONE)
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
							canvas.draw_set_transform(trail_pts[k + 1], anim_time * 8.0 + float(k), Vector2.ONE)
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
				canvas.draw_set_transform(tip_now, anim_time * 12.0 + float(i), Vector2.ONE)
				canvas.draw_texture_rect(spark_tex, Rect2(-ss, -ss, ss * 2.0, ss * 2.0), false, Color(1.0, 1.0, 1.0, 0.95))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if is_anchored and role == Role.LOCOMOTION:
			var tip_pt: Vector2 = pts[POINTS_PER_ARM - 1]
			if glow_tex != null:
				var ar: float = 7.5 * body_scale
				canvas.draw_texture_rect(glow_tex, Rect2(tip_pt.x - ar, tip_pt.y - ar * 0.65, ar * 2.0, ar * 1.3), false, Color(1.0, 0.88, 0.38, 0.34))
		elif role == Role.WALL_CLING:
			var w_pt: Vector2 = pts[POINTS_PER_ARM - 1]
			if shock_tex != null:
				var rp: float = fmod(anim_time * 2.2 + float(i) * 0.25, 1.0)
				var rr: float = (9.0 + rp * 13.0) * body_scale
				canvas.draw_texture_rect(shock_tex, Rect2(w_pt.x - rr, w_pt.y - rr, rr * 2.0, rr * 2.0), false, Color(0.55, 0.94, 1.0, (1.0 - rp) * 0.82))
			if glow_tex != null:
				var wg: float = 9.0 * body_scale
				canvas.draw_texture_rect(glow_tex, Rect2(w_pt.x - wg, w_pt.y - wg, wg * 2.0, wg * 2.0), false, Color("#fde047", 0.72))
		elif role == Role.ENTANGLED:
			var e_p: float = 0.72 + 0.28 * sin(anim_time * 16.0 + float(i))
			var e_mid: Vector2 = pts[int(POINTS_PER_ARM * 0.65)]
			var prev_e: Vector2 = pts[maxi(0, int(POINTS_PER_ARM * 0.65) - 1)]
			var tang_e: float = (e_mid - prev_e).angle()
			if vortex_tex != null:
				canvas.draw_set_transform(e_mid, tang_e + PI * 0.5, Vector2.ONE)
				var vw: float = 18.0 * body_scale
				var vh: float = 11.0 * body_scale
				canvas.draw_texture_rect(vortex_tex, Rect2(-vw, -vh, vw * 2.0, vh * 2.0), false, Color(0.75, 0.38, 1.0, 0.92 * e_p))
				canvas.draw_set_transform(e_mid, tang_e + PI * 0.5 + sin(anim_time * 8.0) * 0.25, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(vortex_tex, Rect2(-vw * 0.85, -vh * 0.85, vw * 1.7, vh * 1.7), false, Color(0.22, 0.78, 0.98, 0.82 * e_p))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if spark_tex != null:
				var es: float = 9.0 * body_scale * e_p
				canvas.draw_texture_rect(spark_tex, Rect2(e_mid.x - es, e_mid.y - es, es * 2.0, es * 2.0), false, Color("#e879f9", 0.90))
		elif role == Role.GUARD:
			var g_pt: Vector2 = pts[POINTS_PER_ARM - 3]
			var g_col: Color = Color(0.35, 0.96, 1.0, 0.72)
			if guard_ratio < 0.25:
				var gp: float = 0.58 + 0.42 * sin(anim_time * 24.0)
				g_col = Color(1.0, 0.24, 0.30, 0.95 * gp)
			elif guard_ratio < 0.55:
				g_col = Color(1.0, 0.74, 0.22, 0.84)
			if shock_tex != null:
				var gr: float = 15.0 * body_scale
				canvas.draw_texture_rect(shock_tex, Rect2(g_pt.x - gr, g_pt.y - gr, gr * 2.0, gr * 2.0), false, g_col)
			if guard_ratio < 0.25 and spark_tex != null:
				var cs: float = 10.0 * body_scale
				canvas.draw_texture_rect(spark_tex, Rect2(g_pt.x - cs, g_pt.y - cs, cs * 2.0, cs * 2.0), false, Color.WHITE)
		elif is_all_free_air and role == Role.IDLE:
			var air_pt: Vector2 = pts[POINTS_PER_ARM - 1]
			var sp_a: float = 0.35 + 0.25 * sin(anim_time * 10.0 + float(i))
			if spark_tex != null:
				var asz: float = 6.5 * body_scale
				canvas.draw_texture_rect(spark_tex, Rect2(air_pt.x - asz, air_pt.y - asz, asz * 2.0, asz * 2.0), false, Color(accent_col.r, accent_col.g, accent_col.b, sp_a))
