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
var _work_verts: PackedVector2Array = PackedVector2Array()
var _work_cols: PackedColorArray = PackedColorArray()
var _work_uvs: PackedVector2Array = PackedVector2Array()
var _work_poly_pts: PackedVector2Array = PackedVector2Array()
var _smear_verts: PackedVector2Array = PackedVector2Array()
var _smear_cols: PackedColorArray = PackedColorArray()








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
	neck_height: float = 35.0,
	arm_stance: int = 0,
	skip_visual_curves: bool = false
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
	elif arm_stance == 1: # BARRAGE: 2 move / 6 combat-ready arms raised
		desired_ground = 1 if hover_mode else 2
	elif arm_stance == 2: # ANCHOR: 6 seafloor anchor arms / 2 free
		desired_ground = 4 if hover_mode else 6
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

	if skip_visual_curves:
		return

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
	var r: float = lerpf(1.0, reach * s, 0.40)
	var spread: float = (float(slot) - float(total - 1) * 0.5)

	if phase == "startup":
		var coil: float = sin(prog * PI * 0.5)
		if tag.begins_with("super_"):
			# Dramatic radial 8-arm charging crown so Super startup reads unmistakably
			var s_ang: float = float(slot) * (TAU / float(maxi(total, 1))) - PI * 0.5 + sin(anim_time * 14.0 + float(slot)) * 0.10
			var s_rad: float = lerpf(58.0, 128.0, coil) * r
			var tip_sc := root + Vector2(cos(s_ang) * s_rad - f * 24.0 * r * coil, sin(s_ang) * s_rad * 0.85 - 16.0 * s)
			var p1_sc := root + Vector2(cos(s_ang - 0.35) * s_rad * 0.42, sin(s_ang - 0.35) * s_rad * 0.36)
			var p2_sc := tip_sc + Vector2(cos(s_ang + 0.55) * 28.0 * s, sin(s_ang + 0.55) * 22.0 * s)
			return _build_bezier(root, p1_sc, p2_sc, tip_sc)
		if proj_kind in ["boulder", "earth_spire"]:
			# Reach down to scoop rock out of the seafloor!
			var tip_ec := root + Vector2(f * (34.0 + spread * 14.0) * r, (30.0 * coil) * s)
			return _build_bezier(root, root + Vector2(f * 26.0 * r, 24.0 * s), tip_ec + Vector2(-f * 12.0 * s, -16.0 * s), tip_ec)
		var back := Vector2(-f * (40.0 + absf(spread) * 10.0) * r * coil, (-28.0 + spread * 16.0) * s)
		var tip := root + back
		var p1 := root + Vector2(-f * 18.0 * r, 14.0 * s)
		var p2 := tip + Vector2(f * 16.0 * s, -24.0 * s)
		return _build_bezier(root, p1, p2, tip)

	var ext: float = 1.0
	if phase != "active":
		ext = (1.0 - pow(prog, 1.6) * 0.62) if (tag == "special_cast" or tag.begins_with("super_")) else (1.0 - prog * 0.72)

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
			elif proj_kind == "shockwave":
				# Heavy two-arm ground-pound downward slam arc
				var sw_side: float = -1.0 if slot % 2 == 0 else 1.0
				var sw_y: float = lerpf(-96.0 * s, 26.0 * s, clampf(prog * 1.35, 0.0, 1.0))
				var tip_sw := root + Vector2(f * (96.0 + sw_side * 24.0) * r * ext, sw_y + absf(spread) * 6.0 * s)
				return _build_bezier(root, root + Vector2(f * 28.0 * r, -78.0 * s), root + Vector2(f * 72.0 * r * ext, sw_y - 26.0 * s), tip_sw)
			elif proj_kind == "volt_mine":
				# Rapid low electric whip-flick forward-down
				var vm_ang: float = lerpf(-0.45, 0.62, prog) + spread * 0.14
				var vm_len: float = 132.0 * r * ext
				var tip_vm := root + Vector2(cos(vm_ang) * vm_len * f, sin(vm_ang) * vm_len * 0.68 + 8.0 * s)
				return _build_bezier(root, root + Vector2(f * 46.0 * r, -16.0 * s), tip_vm + Vector2(-f * 28.0 * r, -22.0 * s), tip_vm)
			elif proj_kind == "ink_blade":
				# Razor-sharp diagonal cross-scythe slash arc
				var ib_dir: float = -1.0 if slot % 2 == 0 else 1.0
				var ib_ang: float = ib_dir * lerpf(-0.95, 0.55, prog)
				var ib_len: float = 158.0 * r * ext
				var tip_ib := root + Vector2(cos(ib_ang) * ib_len * f, sin(ib_ang) * ib_len * 0.72 - 18.0 * s)
				return _build_bezier(root, root + Vector2(f * 36.0 * r, ib_dir * -44.0 * s), root + Vector2(cos(ib_ang - 0.28 * ib_dir) * ib_len * 0.72 * f, sin(ib_ang - 0.28 * ib_dir) * ib_len * 0.58 - 18.0 * s), tip_ib)
			elif proj_kind == "ink_cloud":
				# Buoyant upward petal-lofting arc
				var ic_ang: float = lerpf(0.25, -1.05, prog) + spread * 0.26
				var ic_len: float = 118.0 * r * ext
				var tip_ic := root + Vector2(cos(ic_ang) * ic_len * f, sin(ic_ang) * ic_len * 0.85 - 24.0 * s)
				return _build_bezier(root, root + Vector2(f * 34.0 * r, 8.0 * s), root + Vector2(cos(ic_ang + 0.35) * ic_len * 0.68 * f, sin(ic_ang + 0.35) * ic_len * 0.62 - 12.0 * s), tip_ic)
			elif proj_kind == "void_orb" or proj_kind == "abyss_tentacle":
				# Regal wide-spread twin-claw dark summoning thrust
				var vo_side: float = -1.0 if slot % 2 == 0 else 1.0
				var vo_y: float = vo_side * (38.0 + absf(spread) * 16.0) * s - 16.0 * s
				var tip_vo := root + Vector2(f * 138.0 * r * ext, vo_y)
				return _build_bezier(root, root + Vector2(f * 26.0 * r, vo_y * 1.45), tip_vo + Vector2(-f * 32.0 * r, vo_y * -0.45), tip_vo)
			var cast_x: float = f * (116.0 * r * ext)
			var tip := root + Vector2(cast_x, (-20.0 + spread * 28.0) * s)
			var p1 := root + Vector2(f * 38.0 * r, spread * 32.0 * s)
			var p2 := tip + Vector2(-f * 24.0 * r, -spread * 16.0 * s)
			return _build_bezier(root, p1, p2, tip)
		"ink_veil":
			# Swirling upward 8-arm ink-shroud vortex wrapping around the mantle and flaring outward
			var iv_a: float = anim_time * 16.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var iv_rad: float = lerpf(58.0, 108.0, sin(clampf(prog, 0.0, 1.0) * PI)) * r * ext
			var iv_y: float = (-38.0 + sin(iv_a * 1.3) * 30.0 + spread * 8.0) * s
			var tip_iv := root + Vector2(cos(iv_a) * iv_rad, iv_y)
			return _build_bezier(root, root + Vector2(cos(iv_a - 0.8) * iv_rad * 0.55, 8.0 * s), root + Vector2(cos(iv_a - 0.35) * iv_rad * 0.92, iv_y * 0.65), tip_iv)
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
			var ws_fwd: bool = (slot % 2 == 0)
			var ws_x: float = (f * 112.0 if ws_fwd else -f * 85.0) * r * ext
			var tip := root + Vector2(ws_x, (16.0 + spread * 12.0) * s)
			return _build_bezier(root, root + Vector2((f * 32.0 if ws_fwd else -f * 28.0) * r, 22.0 * s), tip + Vector2((-f * 20.0 if ws_fwd else f * 20.0) * r, 4.0 * s), tip)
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
		"super_tectonic":
			# Twin seismic overhead tectonic slams + radiating emerald earth-crusher tentacles
			if slot < 2 or slot >= total - 2:
				var st_a: float = lerpf(-2.15, 0.42, clampf(prog * 1.15, 0.0, 1.0)) + spread * 0.12
				var st_len: float = 178.0 * r * ext
				var tip_st := root + Vector2(cos(st_a) * st_len * f, sin(st_a) * st_len * 0.88 - 10.0 * s)
				return _build_bezier(root, root + Vector2(f * 22.0 * r, -96.0 * s), root + Vector2(cos(st_a - 0.3) * st_len * 0.7 * f, sin(st_a - 0.3) * st_len * 0.65 - 24.0 * s), tip_st)
			var ec_ang: float = float(slot) * (TAU / 8.0) + sin(anim_time * 12.0) * 0.25
			var ec_rad: float = (138.0 + sin(prog * PI) * 44.0) * r * ext
			var tip_ec := root + Vector2(cos(ec_ang) * ec_rad, sin(ec_ang) * ec_rad * 0.58 + 12.0 * s)
			return _build_bezier(root, root + Vector2(cos(ec_ang) * ec_rad * 0.42, -32.0 * s), tip_ec + Vector2(-cos(ec_ang) * 26.0 * s, -22.0 * s), tip_ec)
		"super_tsunami":
			# Dual-tier sculpted Hokusai wave crest (upper 4 arms arch high & curl forward) + counter-swirling undertow (lower 4 arms)
			if slot < 4:
				var tier_t: float = float(slot) / 3.0
				var crest_surge: float = sin(prog * PI * 1.45 + tier_t * 0.85)
				var w_len: float = lerpf(145.0, 205.0, tier_t) * r * ext
				var tip_y: float = lerpf(-92.0, -18.0, tier_t) * s + crest_surge * 24.0 * s
				var tip_ts := root + Vector2(f * w_len, tip_y)
				var p1_ts := root + Vector2(f * w_len * 0.28, lerpf(-118.0, -76.0, tier_t) * s - crest_surge * 14.0 * s)
				var p2_ts := root + Vector2(f * w_len * 0.86, tip_y - (46.0 - tier_t * 14.0) * s)
				return _build_bezier(root, p1_ts, p2_ts, tip_ts)
			else:
				var low_t: float = float(slot - 4) / 3.0
				var vort_a: float = anim_time * 13.0 + low_t * TAU * 0.72
				var u_len: float = lerpf(126.0, 178.0, low_t) * r * ext
				var u_y: float = (18.0 + sin(vort_a) * 38.0 + (low_t - 0.5) * 26.0) * s
				var tip_ut := root + Vector2(f * (u_len + cos(vort_a) * 22.0 * s), u_y)
				var p1_ut := root + Vector2(f * u_len * 0.34, 34.0 * s - cos(vort_a) * 24.0 * s)
				var p2_ut := root + Vector2(f * u_len * 0.72, u_y + sin(vort_a + 1.1) * 32.0 * s)
				return _build_bezier(root, p1_ut, p2_ut, tip_ut)
		"super_abyss":
			var ab_ang: float = anim_time * 16.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var ab_rad: float = 178.0 * r * ext
			var wave_y: float = sin(anim_time * 24.0 + float(slot) * 1.1) * 30.0 * s
			var tip := root + Vector2(cos(ab_ang) * ab_rad, sin(ab_ang) * ab_rad * 0.78 - 18.0 * s + wave_y)
			var p1 := root + Vector2(cos(ab_ang - 0.75) * ab_rad * 0.48, sin(ab_ang - 0.75) * ab_rad * 0.36)
			var p2 := root + Vector2(cos(ab_ang - 0.35) * ab_rad * 0.88, sin(ab_ang - 0.35) * ab_rad * 0.68 - wave_y * 0.5)
			return _build_bezier(root, p1, p2, tip)
		"poke":
			var pk_x: float = f * (162.0 * r * ext)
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
			var ad_x: float = f * (106.0 + spread * 12.0) * r * ext
			var ad_y: float = 90.0 * r * ext
			var tip := root + Vector2(ad_x, ad_y)
			return _build_bezier(root, root + Vector2(-f * 24.0 * r, -28.0 * s), root + Vector2(ad_x * 0.72, ad_y * 0.45), tip)
		"spec_air_cast":
			var ac_x: float = f * (96.0 + spread * 18.0) * r * ext
			var tip := root + Vector2(ac_x, (32.0 + spread * 18.0) * s)
			return _build_bezier(root, root + Vector2(f * 32.0 * r, -16.0 * s), tip + Vector2(-f * 18.0 * s, -12.0 * s), tip)
		"cmd_6l_jab":
			var j6_x: float = f * (158.0 * r * ext)
			var j6_y: float = (-12.0 + spread * 10.0) * s
			var tip := root + Vector2(j6_x, j6_y)
			return _build_bezier(root, root + Vector2(j6_x * 0.28, -22.0 * s), root + Vector2(j6_x * 0.72, j6_y - 6.0 * s), tip)
		"cmd_6l_double":
			var dbl_dir: float = -1.0 if slot % 2 == 0 else 1.0
			var dbl_ext: float = ext * (0.72 + 0.34 * sin(prog * PI * 2.0 + float(slot) * 1.4))
			var tip := root + Vector2(f * 158.0 * r * dbl_ext, (dbl_dir * 20.0 + sin(prog * PI * 4.0) * 14.0) * s)
			return _build_bezier(root, root + Vector2(f * 42.0 * r, -dbl_dir * 24.0 * s), tip + Vector2(-f * 32.0 * r, dbl_dir * 16.0 * s), tip)
		"cmd_4l_check":
			var c4_x: float = f * (116.0 * r * ext)
			var c4_y: float = (-18.0 + spread * 18.0) * s
			var tip := root + Vector2(c4_x, c4_y)
			return _build_bezier(root, root + Vector2(-f * 14.0 * r, -26.0 * s), root + Vector2(c4_x * 0.56, c4_y - 18.0 * s), tip)
		"cmd_6h_hammer":
			var hm_a: float = lerpf(-2.15, 0.48, clampf(prog, 0.0, 1.0)) + spread * 0.14
			var hm_len: float = 158.0 * r * ext
			var tip := root + Vector2(cos(hm_a) * hm_len * f, sin(hm_a) * hm_len * 0.88 - 18.0 * s)
			return _build_bezier(root, root + Vector2(f * 14.0 * r, -84.0 * s), root + Vector2(cos(hm_a - 0.35) * hm_len * 0.68 * f, sin(hm_a - 0.35) * hm_len * 0.66 - 24.0 * s), tip)
		"cmd_6h_flip":
			var fl_a: float = lerpf(-2.4, 0.32, clampf(prog, 0.0, 1.0)) + spread * 0.22
			var fl_len: float = 148.0 * r * ext
			var tip := root + Vector2(cos(fl_a) * fl_len * f, sin(fl_a) * fl_len * 0.90 - 20.0 * s)
			return _build_bezier(root, root + Vector2(-f * 18.0 * r, -64.0 * s), tip + Vector2(-f * 24.0 * r, -34.0 * s), tip)
		"cmd_6h_whip_over":
			var wo_a: float = lerpf(-1.65, 0.42, clampf(prog, 0.0, 1.0)) + spread * 0.12
			var wo_len: float = 186.0 * r * ext
			var tip := root + Vector2(cos(wo_a) * wo_len * f, sin(wo_a) * wo_len * 0.72 - 14.0 * s)
			return _build_bezier(root, root + Vector2(f * 52.0 * r, -96.0 * s), root + Vector2(cos(wo_a - 0.2) * wo_len * 0.72 * f, -58.0 * s), tip)
		"cmd_4h_stomp":
			var st_y: float = lerpf(-78.0, 10.0, clampf(prog * 1.15, 0.0, 1.0))
			var tip := Vector2(root.x + f * (138.0 + spread * 22.0) * r * ext, minf(-2.0, st_y))
			return _build_bezier(root, root + Vector2(f * 24.0 * r, -70.0 * s), root + Vector2(f * 92.0 * r * ext, -34.0 * s + st_y * 0.4), tip)
		"cmd_4h_sway_strike":
			var sw_x: float = lerpf(-38.0, 162.0, clampf(prog * 1.2, 0.0, 1.0)) * f * r * ext
			var tip := root + Vector2(sw_x, (-18.0 + spread * 14.0) * s)
			return _build_bezier(root, root + Vector2(-f * 36.0 * r, -10.0 * s), root + Vector2(sw_x * 0.58, -32.0 * s + spread * 12.0 * s), tip)
		"cmd_4h_launcher":
			var lc_a: float = lerpf(0.65, -1.75, clampf(prog, 0.0, 1.0)) + spread * 0.16
			var lc_len: float = 152.0 * r * ext
			var tip := root + Vector2(cos(lc_a) * lc_len * f, sin(lc_a) * lc_len * 0.92 - 20.0 * s)
			return _build_bezier(root, root + Vector2(f * 46.0 * r, 10.0 * s), root + Vector2(cos(lc_a + 0.3) * lc_len * 0.65 * f, sin(lc_a + 0.3) * lc_len * 0.62), tip)
		"cmd_4h_lob":
			var lb_x: float = f * (104.0 + spread * 16.0) * r * ext
			var tip := root + Vector2(lb_x, (-66.0 + spread * 18.0) * s)
			return _build_bezier(root, root + Vector2(f * 20.0 * r, 8.0 * s), tip + Vector2(-f * 30.0 * r, -26.0 * s), tip)
		"cmd_4h_undertow":
			var ut_a: float = lerpf(-0.9, 0.9, clampf(prog, 0.0, 1.0))
			var ut_x: float = f * (166.0 - 44.0 * prog) * r * ext
			var tip := root + Vector2(ut_x, (sin(ut_a) * 32.0 + spread * 16.0) * s)
			return _build_bezier(root, root + Vector2(f * 58.0 * r, -44.0 * s), root + Vector2(ut_x * 0.85, 28.0 * s), tip)
		"cmd_2h_sweep":
			var swp_x: float = f * (174.0 * r * ext)
			var tip := Vector2(root.x + swp_x, -4.0 + spread * 4.0)
			return _build_bezier(root, root + Vector2(f * 32.0 * r, 32.0 * s), Vector2(root.x + swp_x * 0.65, -2.0), tip)
		"cmd_8h_clamp":
			var cl_side: float = -1.0 if slot % 2 == 0 else 1.0
			var cl_x: float = f * (64.0 + cl_side * lerpf(56.0, 8.0, prog)) * r
			var tip := root + Vector2(cl_x, (-136.0 + absf(spread) * 18.0) * r * ext)
			return _build_bezier(root, root + Vector2(f * cl_side * 58.0 * r, -44.0 * s), tip + Vector2(f * cl_side * 22.0 * r, 36.0 * s), tip)
		"cmd_8h_spin_up":
			var sp_a: float = anim_time * 20.0 + float(slot) * (TAU / float(maxi(total, 1)))
			var sp_r: float = lerpf(32.0, 74.0, clampf(prog, 0.0, 1.0)) * r
			var tip := root + Vector2(cos(sp_a) * sp_r + f * 32.0 * r, -138.0 * r * ext + sin(sp_a) * 18.0 * s)
			return _build_bezier(root, root + Vector2(cos(sp_a - 0.8) * sp_r * 0.65, -42.0 * s), root + Vector2(cos(sp_a - 0.4) * sp_r * 0.9, -98.0 * s), tip)
		"cmd_8h_halo":
			var hl_a: float = -PI * 0.5 + (float(slot) - float(total - 1) * 0.5) * 0.48
			var hl_r: float = 128.0 * r * ext
			var tip := root + Vector2(cos(hl_a) * hl_r + f * 18.0 * r, sin(hl_a) * hl_r - 22.0 * s)
			return _build_bezier(root, root + Vector2(cos(hl_a) * 44.0 * r, -38.0 * s), tip + Vector2(-cos(hl_a) * 20.0 * s, 26.0 * s), tip)
		"cmd_4s_stance":
			var st_a: float = float(slot) * (TAU / float(maxi(total, 1))) + anim_time * 7.5
			var st_r: float = 78.0 * r * ext
			var tip := root + Vector2(cos(st_a) * st_r, sin(st_a) * st_r * 0.90)
			return _build_bezier(root, root + Vector2(cos(st_a - 0.65) * st_r * 0.52, sin(st_a - 0.65) * st_r * 0.46), tip + Vector2(sin(st_a) * 20.0 * s, -cos(st_a) * 20.0 * s), tip)
		"cmd_4s_retreat":
			var rt_x: float = f * (96.0 + spread * 14.0) * r * ext
			var tip := root + Vector2(rt_x, (8.0 + spread * 24.0) * s)
			return _build_bezier(root, root + Vector2(-f * 26.0 * r, -18.0 * s), root + Vector2(rt_x * 0.55, 22.0 * s), tip)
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
















func draw_arm_layer(canvas: CanvasItem, 	pass_mode: int, 	colors: Dictionary, 	style: String, 	body_scale: float, 	is_active_attack: bool, 	arm_thickness: float = 1.0, 	alpha_mult: float = 1.0, 	tentacle_tex: Texture2D = null) -> void:
	ArmRenderer.draw_arm_layer(self, canvas, pass_mode, colors, style, body_scale, is_active_attack, arm_thickness, alpha_mult, tentacle_tex)



func draw_arm_vfx_overlay(canvas: CanvasItem, 	colors: Dictionary, 	body_scale: float, 	is_active_attack: bool, 	is_anchored: bool, 	is_all_free_air: bool = false, 	guard_ratio: float = 1.0, 	style: String = "", 	is_heavy_or_super: bool = false, 	is_ex_or_super: bool = false) -> void:
	ArmRenderer.draw_arm_vfx_overlay(self, canvas, colors, body_scale, is_active_attack, is_anchored, is_all_free_air, guard_ratio, style, is_heavy_or_super, is_ex_or_super)

