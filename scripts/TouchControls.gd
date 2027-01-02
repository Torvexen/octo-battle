class_name TouchControls
extends Control
## Responsive multi-touch fighting game overlay: edge-anchored floating left analog/8-way stick
## with safe-area padding, thumb-arc action buttons with vector icons, contextual Super/EX Ink button
## modes, and proximity auto-fade when fighters move near the bottom screen corners.

const STICK_DEADZONE: float = 0.24
const TOUCH_ACTIONS: Array[String] = [
	"left", "right", "up", "down",
	"light", "heavy", "special", "grapple", "block", "ink_act",
]

var battle_active: bool = false
var p1: Fighter = null
var p2: Fighter = null
var local_fighter: Fighter = null
var _is_web: bool = false
var _last_vp: Vector2 = Vector2.ZERO
var _btn_scale: float = 1.0
var _left_fade: float = 1.0
var _right_fade: float = 1.0
var _stick_origin := Vector2(150.0, 554.0)
var _stick_outer_r: float = 88.0
var _stick_knob_r: float = 36.0
var _stick_finger: int = -1
var _stick_center: Vector2 = Vector2(150.0, 554.0)
var _stick_knob: Vector2 = Vector2(150.0, 554.0)
var _stick_vec: Vector2 = Vector2.ZERO
var _btn_fingers: Dictionary = {} # finger_index -> action_suffix
var _anim_t: float = 0.0
var _buttons: Array[Dictionary] = []
var _last_draw_sig: String = ""
var _btn_fsz_cache: Dictionary = {}
var _btn_fsz_lang: String = ""
var _pulse_accum: float = 0.0


func _ready() -> void:
	_is_web = OS.has_feature("web")
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not get_viewport().size_changed.is_connected(_update_layout):
		get_viewport().size_changed.connect(_update_layout)
	if not GameState.safe_area_changed.is_connected(_update_layout):
		GameState.safe_area_changed.connect(_update_layout)
	_update_layout()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_update_layout):
		vp.size_changed.disconnect(_update_layout)
	if GameState.safe_area_changed.is_connected(_update_layout):
		GameState.safe_area_changed.disconnect(_update_layout)


## Recomputes floating joystick bounds and ergonomic right-thumb action arc positions within viewport safe insets.
func _update_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	position = Vector2.ZERO
	size = vp
	# Safe-area padding clears iPhone Dynamic Island, Home Indicator, and Android display cutouts
	var insets: Vector4 = GameState.get_safe_insets(vp)
	var side_pad: float = clampf(vp.x * 0.036, 36.0, 74.0)
	var left_pad: float = maxf(side_pad, insets.x + 8.0)
	var right_pad: float = maxf(side_pad, insets.z + 8.0)
	var rx: float = vp.x - right_pad
	var by: float = vp.y - insets.w
	var aspect: float = vp.x / maxf(vp.y, 1.0)
	var sc: float = clampf(lerpf(0.84, 0.94, clampf((aspect - 1.33) / 0.65, 0.0, 1.0)), 0.84, 0.94)
	_btn_scale = sc
	_stick_outer_r = 88.0 * sc
	_stick_knob_r = 36.0 * sc

	_stick_origin = Vector2(left_pad + 96.0 * sc, by - 134.0 * sc)
	if _stick_finger == -1:
		_stick_center = _stick_origin
		_stick_knob = _stick_origin

	_buttons = [
		{"act": "light", "side": "right", "pos": Vector2(rx - 172.0 * sc, by - 78.0 * sc), "r": 54.0 * sc, "col": Color("#38bdf8"), "lbl": "t_light", "contextual": false},
		{"act": "heavy", "side": "right", "pos": Vector2(rx - 64.0 * sc, by - 142.0 * sc), "r": 52.0 * sc, "col": Color("#f59e0b"), "lbl": "t_heavy", "contextual": false},
		{"act": "special", "side": "right", "pos": Vector2(rx - 64.0 * sc, by - 50.0 * sc), "r": 48.0 * sc, "col": Color("#a855f7"), "lbl": "t_special", "contextual": false},
		{"act": "grapple", "side": "right", "pos": Vector2(rx - 172.0 * sc, by - 184.0 * sc), "r": 46.0 * sc, "col": Color("#f43f5e"), "lbl": "t_grab", "contextual": false},
		{"act": "block", "side": "right", "pos": Vector2(rx - 282.0 * sc, by - 74.0 * sc), "r": 46.0 * sc, "col": Color("#14b8a6"), "lbl": "t_block", "contextual": false},
		{"act": "ink_act", "side": "right", "pos": Vector2(rx - 282.0 * sc, by - 180.0 * sc), "r": 48.0 * sc, "col": Color("#fbbf24"), "lbl": "t_ink_super", "contextual": true},
	]
	_btn_fsz_cache.clear()
	queue_redraw()


func bind_fighter(f: Fighter) -> void:
	p1 = f
	local_fighter = f


## Binds both fighters so TouchControls can adapt Ink button state and proximity-fade near corners.
func bind_fighters(f1: Fighter, f2: Fighter, local_f: Fighter = null) -> void:
	p1 = f1
	p2 = f2
	local_fighter = local_f if local_f != null else f1


## Enables or disables virtual touch capture; clears held touch actions when disabled.
func set_battle_active(active: bool) -> void:
	battle_active = active
	if not active:
		reset_touches()


## Releases all tracked touch fingers and resets joystick/button input state cleanly.
func reset_touches() -> void:
	_stick_finger = -1
	_stick_center = _stick_origin
	_stick_knob = _stick_origin
	_stick_vec = Vector2.ZERO
	_btn_fingers.clear()
	GameState.clear_touch_actions()
	queue_redraw()


func _process(dt: float) -> void:
	if not visible:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp != _last_vp and vp.x >= 100.0:
		_update_layout()
	_anim_t += dt
	var target_left: float = 1.0
	var target_right: float = 1.0
	if battle_active:
		var insets_p: Vector4 = GameState.get_safe_insets(vp)
		var side_p: float = clampf(vp.x * 0.036, 36.0, 74.0)
		var lp_x: float = maxf(side_p, insets_p.x + 8.0)
		var rp_x: float = vp.x - maxf(side_p, insets_p.z + 8.0)
		var by_p: float = vp.y - insets_p.w
		for f_ref in [p1, p2]:
			if f_ref != null and is_instance_valid(f_ref) and f_ref.is_inside_tree():
				var sp: Vector2 = f_ref.get_global_transform_with_canvas() * Vector2(0.0, -28.0)
				if sp.x < lp_x + 305.0 * _btn_scale and sp.y > by_p - 255.0 * _btn_scale:
					target_left = 0.28
				if sp.x > rp_x - 340.0 * _btn_scale and sp.y > by_p - 265.0 * _btn_scale:
					target_right = 0.28
	var prev_lf: float = _left_fade
	var prev_rf: float = _right_fade
	var fade_step: float = clampf(dt * 10.0, 0.0, 1.0)
	_left_fade = lerpf(_left_fade, target_left, fade_step)
	_right_fade = lerpf(_right_fade, target_right, fade_step)
	var fade_moved: bool = absf(_left_fade - prev_lf) > 0.01 or absf(_right_fade - prev_rf) > 0.01

	var urgent_redraw: bool = (_stick_finger != -1 or not _btn_fingers.is_empty() or fade_moved)
	var idle_pulse: bool = false
	var sig: String = ""
	var lf: Fighter = local_fighter if local_fighter != null else p1
	if lf != null:
		if lf.special_cooldown > 0.0 or lf.ex_prime_timer > 0.0 or lf.ink >= Fighter.INK_MAX:
			idle_pulse = true
		sig = "%d|%d|%d|%d|%d|%d|%d" % [
			lf.state,
			int(lf.ink >= 25.0) + int(lf.ink >= 50.0) + int(lf.ink >= Fighter.INK_MAX),
			int(lf.cancel_window),
			int(lf.burst_ready),
			lf.arm_stance,
			lf.light_chain_step,
			int(str(lf.current_move.get("tag", "")) == "spec_rekka_1"),
		]
	if urgent_redraw or sig != _last_draw_sig:
		_last_draw_sig = sig
		_pulse_accum = 0.0
		queue_redraw()
	elif idle_pulse:
		if _is_web:
			_pulse_accum += dt
			if _pulse_accum >= 0.033:
				_pulse_accum = 0.0
				queue_redraw()
		else:
			queue_redraw()


## Computes the contextual SUPER / BURST button appearance (visible ONLY when ready!).
func _get_ink_mode() -> Dictionary:
	var lf: Fighter = local_fighter if local_fighter != null else p1
	if lf != null:
		if lf.state in [Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN, Fighter.State.KNOCKDOWN] and lf.burst_ready:
			return {"lbl": "t_ink_burst", "icon": "burst_ring", "col": Color("#fb7185"), "active": true, "pulse": true}
		if lf.ink >= Fighter.INK_MAX:
			return {"lbl": "t_ink_super", "icon": "star8", "col": Color("#fbbf24"), "active": true, "pulse": true}
	return {"lbl": "t_ink_super", "icon": "star8", "col": Color("#475569"), "active": false, "pulse": false}


func _is_button_visible(act: String) -> bool:
	if act == "ink_act":
		return bool(_get_ink_mode().get("active", false))
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			reset_touches()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_touches()


func _input(event: InputEvent) -> void:
	# Always process finger release/cancel even while hidden or paused so touch holds never latch stuck.
	if event is InputEventScreenTouch:
		var ev_rel: InputEventScreenTouch = event
		if not ev_rel.pressed or ev_rel.canceled:
			_handle_finger_up(ev_rel.index)
			return
	elif GameState.touch_mode == GameState.TouchMode.ON and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var ev_mb_rel: InputEventMouseButton = event
		if not ev_mb_rel.pressed:
			_handle_finger_up(99)
			return

	if not visible or not battle_active:
		return

	if event is InputEventScreenTouch:
		var ev_t: InputEventScreenTouch = event
		var lp: Vector2 = (make_input_local(ev_t) as InputEventScreenTouch).position
		_handle_finger_down(ev_t.index, lp)
	elif event is InputEventScreenDrag:
		var ev_d: InputEventScreenDrag = event
		var lp: Vector2 = (make_input_local(ev_d) as InputEventScreenDrag).position
		_handle_finger_move(ev_d.index, lp)
	elif GameState.touch_mode == GameState.TouchMode.ON:
		# Allow left-mouse emulation on PC only when user explicitly forces TouchMode.ON for testing
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var ev_mb: InputEventMouseButton = event
			var lp: Vector2 = (make_input_local(ev_mb) as InputEventMouseButton).position
			_handle_finger_down(99, lp)
		elif event is InputEventMouseMotion and (_stick_finger == 99 or _btn_fingers.has(99)):
			var ev_mm: InputEventMouseMotion = event
			var lp: Vector2 = (make_input_local(ev_mm) as InputEventMouseMotion).position
			_handle_finger_move(99, lp)


func _find_button_at(pos: Vector2) -> String:
	var best_act: String = ""
	var best_dist: float = 9999.0
	for b in _buttons:
		var act: String = str(b["act"])
		if not _is_button_visible(act):
			continue
		var bp: Vector2 = b["pos"]
		var br: float = float(b["r"]) + 18.0
		var d: float = pos.distance_to(bp)
		if d <= br and d < best_dist:
			best_dist = d
			best_act = act
	return best_act


func _handle_finger_down(idx: int, pos: Vector2) -> void:
	var hit_btn: String = _find_button_at(pos)
	if hit_btn != "":
		_btn_fingers[idx] = hit_btn
		_sync_actions()
		return

	var vp: Vector2 = _last_vp if _last_vp.x >= 100.0 else Vector2(1280.0, 720.0)
	var insets: Vector4 = GameState.get_safe_insets(vp)
	var side_pad: float = clampf(vp.x * 0.036, 36.0, 74.0)
	var left_pad: float = maxf(side_pad, insets.x + 8.0)
	var max_stick_x: float = minf(vp.x * 0.34, left_pad + 266.0 * _btn_scale)
	# Allow a new touch in the stick zone to reclaim ownership cleanly if a prior touchend was dropped.
	if pos.x < max_stick_x and pos.y > vp.y * 0.42:
		_stick_finger = idx
		_stick_center = Vector2(clampf(pos.x, left_pad + 64.0 * _btn_scale, left_pad + 190.0 * _btn_scale), clampf(pos.y, vp.y - insets.w - 240.0 * _btn_scale, vp.y - insets.w - 88.0 * _btn_scale))
		_update_stick_pos(pos)
		_sync_actions()


func _handle_finger_move(idx: int, pos: Vector2) -> void:
	if idx == _stick_finger:
		_update_stick_pos(pos)
		_sync_actions()
	elif _btn_fingers.has(idx):
		var new_btn: String = _find_button_at(pos)
		if new_btn != str(_btn_fingers[idx]):
			if new_btn == "":
				_btn_fingers.erase(idx)
			else:
				_btn_fingers[idx] = new_btn
			_sync_actions()


func _handle_finger_up(idx: int) -> void:
	var changed: bool = false
	if idx == _stick_finger:
		_stick_finger = -1
		_stick_center = _stick_origin
		_stick_knob = _stick_origin
		_stick_vec = Vector2.ZERO
		changed = true
	if _btn_fingers.has(idx):
		_btn_fingers.erase(idx)
		changed = true
	if changed:
		_sync_actions()


func _update_stick_pos(pos: Vector2) -> void:
	var delta: Vector2 = pos - _stick_center
	var dist: float = delta.length()
	if dist > _stick_outer_r:
		delta = (delta / dist) * _stick_outer_r
	_stick_knob = _stick_center + delta
	_stick_vec = delta / _stick_outer_r


## Maps analog stick deflection into virtual Left/Right/Up/Down actions using tuned jump/crouch thresholds.
func _sync_actions() -> void:
	var held: Dictionary = {}
	for act_val in _btn_fingers.values():
		var act_s: String = str(act_val)
		if _is_button_visible(act_s):
			held[act_s] = true
	if _stick_finger != -1:
		if _stick_vec.x <= -STICK_DEADZONE:
			held["left"] = true
		elif _stick_vec.x >= STICK_DEADZONE:
			held["right"] = true
		var down_thresh: float = 0.35 if (bool(held.get("block", false)) or absf(_stick_vec.x) >= STICK_DEADZONE) else 0.46
		if _stick_vec.y <= -0.56:
			held["up"] = true
		elif _stick_vec.y >= down_thresh:
			held["down"] = true

	for act_name in TOUCH_ACTIONS:
		GameState.set_touch_action(act_name, bool(held.get(act_name, false)))


func _draw() -> void:
	if not visible:
		return
	var f_bold: Font = GameState.ui_font_bold
	var active_held: Dictionary = GameState.touch_pressed
	var aa: bool = not _is_web

	# 1. Left Analog / 8-Way Virtual Stick (glassy profile + proximity auto-fade)
	var st_fade: float = 1.0 if _stick_finger != -1 else _left_fade
	var st_col := Color("#38bdf8") if _stick_finger != -1 else Color(0.62, 0.88, 1.0, 0.88 * lerpf(0.50, 1.0, st_fade))
	draw_circle(_stick_center, _stick_outer_r, Color(0.02, 0.06, 0.14, (0.58 if _stick_finger != -1 else 0.34) * st_fade))
	draw_arc(_stick_center, _stick_outer_r, 0.0, TAU, 36, Color(st_col.r, st_col.g, st_col.b, lerpf(0.45, 0.88, st_fade)), 3.2, aa)
	draw_arc(_stick_center, _stick_outer_r * 0.54, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.18 * st_fade), 1.5, aa)

	var dirs: Array = [
		[Vector2(-1, 0), "◄", bool(active_held.get("left", false))],
		[Vector2(1, 0), "►", bool(active_held.get("right", false))],
		[Vector2(0, -1), "▲", bool(active_held.get("up", false))],
		[Vector2(0, 1), "▼", bool(active_held.get("down", false))],
	]
	for d in dirs:
		var dv: Vector2 = d[0]
		var on: bool = bool(d[2])
		var dp: Vector2 = _stick_center + dv * (_stick_outer_r - 18.0 * _btn_scale)
		var dc: Color = Color("#ffd166") if on else Color(0.84, 0.94, 1.0, 0.68 * lerpf(0.50, 1.0, st_fade))
		GameState.draw_ui_text(self, f_bold, dp + Vector2(-14.0, 6.0), str(d[1]), HORIZONTAL_ALIGNMENT_CENTER, 28.0, int(roundf(15.0 * _btn_scale)), dc, TextServer.DIRECTION_LTR)

	draw_circle(_stick_knob, _stick_knob_r, Color(st_col.r, st_col.g, st_col.b, (0.86 if _stick_finger != -1 else 0.46) * st_fade))
	draw_arc(_stick_knob, _stick_knob_r, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, lerpf(0.50, 0.94, st_fade)), 2.8, aa)

	# 2. Ergonomic Action Buttons + Glassy Auto-Fade + Vector Icons + Outlined Labels
	if _btn_fsz_lang != GameState.language:
		_btn_fsz_lang = GameState.language
		_btn_fsz_cache.clear()
	for b in _buttons:
		var act: String = str(b["act"])
		if not _is_button_visible(act):
			continue
		var bp: Vector2 = b["pos"]
		var br: float = float(b["r"])
		var col: Color = b["col"]
		var pressed_now: bool = bool(active_held.get(act, false))
		var sc: float = 1.07 if pressed_now else 1.0
		var r_draw: float = br * sc
		var side_fade: float = 1.0 if pressed_now else (_left_fade if str(b.get("side", "right")) == "left" else _right_fade)

		var avail_alpha: float = 1.0
		var halo_pulse: float = 0.0
		var lbl_key: String = str(b["lbl"])
		var icon_act: String = act
		var cd_ratio: float = 0.0
		if act == "ink_act":
			var ink_m: Dictionary = _get_ink_mode()
			col = ink_m["col"]
			lbl_key = str(ink_m["lbl"])
			icon_act = str(ink_m["icon"])
			if not bool(ink_m["active"]):
				avail_alpha = 0.46
			if bool(ink_m["pulse"]):
				halo_pulse = 0.45 + 0.55 * sin(_anim_t * 10.0)
		elif act == "special":
			var lf_sp: Fighter = local_fighter if local_fighter != null else p1
			if lf_sp != null:
				if (pressed_now and lf_sp.ink >= Fighter.SPECIAL_COST) or lf_sp._special_ex_upgraded:
					col = Color("#fbbf24")
					halo_pulse = 0.55 + 0.45 * sin(_anim_t * 14.0)
				elif lf_sp.special_cooldown > 0.0:
					avail_alpha = 0.72
					cd_ratio = clampf(lf_sp.special_cooldown / maxf(lf_sp.special_cooldown_max, 0.1), 0.0, 1.0)

		var eff_a: float = avail_alpha * side_fade
		var content_a: float = avail_alpha * lerpf(0.42, 0.98, side_fade)
		var rim_a: float = avail_alpha * lerpf(0.45, 0.94, side_fade)

		if halo_pulse > 0.0:
			draw_circle(bp, r_draw + 8.0 + halo_pulse * 5.0, Color(col.r, col.g, col.b, 0.34 * halo_pulse * lerpf(0.45, 1.0, side_fade)))

		var bg_a: float = (0.82 if pressed_now else 0.36) * eff_a
		draw_circle(bp, r_draw, Color(col.r, col.g, col.b, bg_a))
		draw_circle(bp, r_draw * 0.87, Color(0.025, 0.065, 0.14, (0.56 if pressed_now else 0.48) * eff_a))
		if pressed_now:
			draw_circle(bp, r_draw * 0.84, Color(1.0, 1.0, 1.0, 0.24))
		var rim_col: Color = Color.WHITE if (pressed_now or halo_pulse > 0.45) else Color(col.r, col.g, col.b, rim_a)
		draw_arc(bp, r_draw, 0.0, TAU, 24 if _is_web else 28, rim_col, 4.2 if pressed_now else 3.2, aa)
		if cd_ratio > 0.01:
			draw_arc(bp, r_draw * 0.88, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cd_ratio), 16, Color("#e9d5ff", 0.85 * eff_a), 3.0, aa)

		# Cancel-link outer ring highlights on Mobile when the next combo step is ready
		var lf_c: Fighter = local_fighter if local_fighter != null else p1
		if (not pressed_now) and lf_c != null and lf_c.cancel_window and lf_c.state in [Fighter.State.ATTACK_ACTIVE, Fighter.State.ATTACK_RECOVERY]:
			var cur_tag_c: String = str(lf_c.current_move.get("tag", ""))
			var is_sup_c: bool = bool(lf_c.current_move.get("is_super", false))
			var is_spec_c: bool = bool(lf_c.current_move.get("is_special", false)) or cur_tag_c.begins_with("special_") or cur_tag_c.begins_with("spec_")
			var link_hint: bool = false
			var link_col: Color = Color("#38bdf8")
			if act == "light" and lf_c.grounded and cur_tag_c in ["light", "poke", "cmd_6l_jab", "cmd_6l_double", "light2", "light3", "light4"] and lf_c.light_chain_step < int(lf_c.data.get("max_light_chain", 3)):
				link_hint = true
				link_col = Color("#38bdf8")
			elif act == "heavy" and cur_tag_c in ["light", "light2", "light3", "light4", "light5", "poke", "cmd_6l_jab", "cmd_6l_double", "cmd_4l_check", "low", "air_light"]:
				link_hint = true
				link_col = Color("#fbbf24")
			elif act == "special":
				if cur_tag_c == "spec_rekka_1":
					link_hint = true
					link_col = Color("#fb923c")
				elif (not is_spec_c) and (not is_sup_c) and (lf_c.special_cooldown <= 0.0 or lf_c.ink >= Fighter.SPECIAL_COST):
					link_hint = true
					link_col = Color("#c084fc")
			if link_hint:
				draw_arc(bp, r_draw + 4.5, 0.0, TAU, 24, Color(link_col.r, link_col.g, link_col.b, 0.82 * side_fade), 2.6, aa)

		var icon_center: Vector2 = bp + Vector2(0.0, -r_draw * 0.22)
		var icon_r: float = r_draw * 0.31
		var icon_col := Color(1.0, 1.0, 1.0, content_a) if pressed_now else Color(col.lightened(0.45).r, col.lightened(0.45).g, col.lightened(0.45).b, content_a)
		if act == "ink_act":
			GameState.draw_vector_icon(self, icon_act, icon_center, icon_r, icon_col, aa)
		else:
			_draw_btn_icon(act, icon_center, icon_r, icon_col, aa)

		var lbl_txt: String = GameState.t(lbl_key)
		var fsz_key: String = "%s|%d" % [lbl_key, int(roundf(r_draw))]
		var fsz: int
		if _btn_fsz_cache.has(fsz_key):
			fsz = int(_btn_fsz_cache[fsz_key])
		else:
			fsz = 16 if br >= 48.0 else 13
			var max_lbl_w: float = r_draw * 1.66
			while fsz > 10 and f_bold.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > max_lbl_w:
				fsz -= 1
			_btn_fsz_cache[fsz_key] = fsz
		var lbl_pos: Vector2 = bp + Vector2(-r_draw * 0.90, r_draw * 0.54)
		GameState.draw_ui_text(self, f_bold, lbl_pos + Vector2(1.5, 1.5), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 1.80, fsz, Color(0.0, 0.0, 0.0, 0.90 * content_a))
		GameState.draw_ui_text(self, f_bold, lbl_pos, lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 1.80, fsz, Color(1.0, 1.0, 1.0, content_a))


func _draw_btn_icon(act: String, c: Vector2, r: float, col: Color, aa: bool) -> void:
	match act:
		"light":
			GameState.draw_vector_icon(self, "speed", c, r * 1.04, col, aa)
		"heavy":
			GameState.draw_star_poly(self, c, r * 1.02, r * 0.44, 6, -PI * 0.5, col)
		"special":
			GameState.draw_vector_icon(self, "special_orb", c, r, col, aa)
		"block":
			GameState.draw_vector_icon(self, "shield", c, r * 1.04, col, aa)
		"grapple":
			GameState.draw_vector_icon(self, "grab_claw", c, r, col, aa)
		"super":
			GameState.draw_star_poly(self, c, r * 1.06, r * 0.46, 8, _anim_t * 1.5, col)
		"burst":
			GameState.draw_vector_icon(self, "burst_ring", c, r, col, aa)
