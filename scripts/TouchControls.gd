class_name TouchControls
extends Control
## Responsive multi-touch fighting game overlay: edge-anchored floating left analog/8-way stick
## with safe-area padding + ergonomic thumb-arc action buttons with crisp vector icons
## and smart contextual visibility for Super and Burst.

const STICK_DEADZONE: float = 0.24
const TOUCH_ACTIONS: Array[String] = [
	"left", "right", "up", "down",
	"dash", "light", "heavy", "special", "grapple", "block", "ink_act",
]

var battle_active: bool = false
var p1: Fighter = null
var _is_web: bool = false
var _last_vp: Vector2 = Vector2.ZERO
var _stick_origin := Vector2(150.0, 554.0)
var _stick_outer_r: float = 96.0
var _stick_knob_r: float = 40.0
var _stick_finger: int = -1
var _stick_center: Vector2 = Vector2(150.0, 554.0)
var _stick_knob: Vector2 = Vector2(150.0, 554.0)
var _stick_vec: Vector2 = Vector2.ZERO
var _btn_fingers: Dictionary = {} # finger_index -> action_suffix
var _anim_t: float = 0.0
var _buttons: Array[Dictionary] = []
var _last_draw_sig: String = ""


func _ready() -> void:
	_is_web = OS.has_feature("web")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not get_viewport().size_changed.is_connected(_update_layout):
		get_viewport().size_changed.connect(_update_layout)
	if not GameState.safe_area_changed.is_connected(_update_layout):
		GameState.safe_area_changed.connect(_update_layout)
	_update_layout()


func _update_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	# Safe-area padding clears iPhone Dynamic Island, Home Indicator, and Android display cutouts
	var insets: Vector4 = GameState.get_safe_insets(vp)
	var side_pad: float = clampf(vp.x * 0.036, 36.0, 74.0)
	var left_pad: float = maxf(side_pad, insets.x + 8.0)
	var right_pad: float = maxf(side_pad, insets.z + 8.0)
	var rx: float = vp.x - right_pad
	var by: float = vp.y - insets.w

	_stick_origin = Vector2(left_pad + 106.0, by - 166.0)
	if _stick_finger == -1:
		_stick_center = _stick_origin
		_stick_knob = _stick_origin

	_buttons = [
		{"act": "dash", "pos": Vector2(left_pad + 248.0, by - 84.0), "r": 44.0, "col": Color("#06b6d4"), "lbl": "t_dash", "contextual": false},
		{"act": "light", "pos": Vector2(rx - 188.0, by - 102.0), "r": 56.0, "col": Color("#38bdf8"), "lbl": "t_light", "contextual": false},
		{"act": "heavy", "pos": Vector2(rx - 76.0, by - 172.0), "r": 54.0, "col": Color("#f59e0b"), "lbl": "t_heavy", "contextual": false},
		{"act": "special", "pos": Vector2(rx - 76.0, by - 66.0), "r": 50.0, "col": Color("#a855f7"), "lbl": "t_special", "contextual": false},
		{"act": "block", "pos": Vector2(rx - 296.0, by - 82.0), "r": 48.0, "col": Color("#14b8a6"), "lbl": "t_block", "contextual": false},
		{"act": "grapple", "pos": Vector2(rx - 188.0, by - 218.0), "r": 46.0, "col": Color("#f43f5e"), "lbl": "t_grab", "contextual": false},
		{"act": "ink_act", "pos": Vector2(rx - 296.0, by - 196.0), "r": 50.0, "col": Color("#fbbf24"), "lbl": "t_ink_ex", "contextual": false},
	]


func bind_fighter(f: Fighter) -> void:
	p1 = f


func set_battle_active(active: bool) -> void:
	battle_active = active
	if not active:
		reset_touches()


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
	var need_pulse: bool = (_stick_finger != -1 or not _btn_fingers.is_empty())
	var sig: String = ""
	if p1 != null:
		if p1.special_cooldown > 0.0 or p1.ex_prime_timer > 0.0 or p1.ink >= Fighter.INK_MAX:
			need_pulse = true
		sig = "%d|%d|%d|%d" % [p1.state, int(p1.ink >= 25.0) + int(p1.ink >= 50.0) + int(p1.ink >= Fighter.INK_MAX), int(p1.cancel_window), int(p1.burst_ready)]
	if need_pulse or sig != _last_draw_sig:
		_last_draw_sig = sig
		queue_redraw()


func _get_ink_mode() -> Dictionary:
	if p1 != null:
		if p1.state in [Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN, Fighter.State.KNOCKDOWN] and p1.burst_ready:
			return {"lbl": "t_ink_burst", "icon": "burst_ring", "col": Color("#fb7185"), "active": true, "pulse": true}
		if p1.state in [Fighter.State.ATTACK_ACTIVE, Fighter.State.ATTACK_RECOVERY] and p1.cancel_window and p1.ink >= 50.0 and not p1.surge_used_this_combo:
			return {"lbl": "t_ink_surge", "icon": "combo", "col": Color("#38bdf8"), "active": true, "pulse": true}
		if p1.ink >= Fighter.INK_MAX:
			return {"lbl": "t_ink_super", "icon": "star8", "col": Color("#fbbf24"), "active": true, "pulse": true}
		if p1.ink >= Fighter.SPECIAL_COST:
			return {"lbl": "t_ink_ex", "icon": "star8", "col": Color("#f59e0b"), "active": true, "pulse": p1.ex_prime_timer > 0.0}
	return {"lbl": "t_ink_ex", "icon": "ink", "col": Color("#475569"), "active": false, "pulse": false}


func _is_button_visible(_act: String) -> bool:
	return true


func _input(event: InputEvent) -> void:
	if not visible or not battle_active:
		return

	if event is InputEventScreenTouch:
		var ev_t: InputEventScreenTouch = event
		var lp: Vector2 = (make_input_local(ev_t) as InputEventScreenTouch).position
		if ev_t.pressed:
			_handle_finger_down(ev_t.index, lp)
		else:
			_handle_finger_up(ev_t.index)
	elif event is InputEventScreenDrag:
		var ev_d: InputEventScreenDrag = event
		var lp: Vector2 = (make_input_local(ev_d) as InputEventScreenDrag).position
		_handle_finger_move(ev_d.index, lp)
	elif GameState.touch_mode == GameState.TouchMode.ON:
		# Allow left-mouse emulation on PC only when user explicitly forces TouchMode.ON for testing
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var ev_mb: InputEventMouseButton = event
			var lp: Vector2 = (make_input_local(ev_mb) as InputEventMouseButton).position
			if ev_mb.pressed:
				_handle_finger_down(99, lp)
			else:
				_handle_finger_up(99)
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
		var br: float = float(b["r"]) + 16.0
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
	var max_stick_x: float = minf(vp.x * 0.34, left_pad + 286.0)
	if _stick_finger == -1 and pos.x < max_stick_x and pos.y > vp.y * 0.42:
		_stick_finger = idx
		_stick_center = Vector2(clampf(pos.x, left_pad + 70.0, left_pad + 200.0), clampf(pos.y, vp.y - insets.w - 260.0, vp.y - insets.w - 98.0))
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

	# 1. Left Analog / 8-Way Virtual Stick
	var st_col := Color("#38bdf8") if _stick_finger != -1 else Color(0.62, 0.88, 1.0, 0.85)
	draw_circle(_stick_center, _stick_outer_r, Color(0.02, 0.06, 0.14, 0.56 if _stick_finger == -1 else 0.70))
	draw_arc(_stick_center, _stick_outer_r, 0.0, TAU, 36, Color(st_col.r, st_col.g, st_col.b, 0.85), 3.4, aa)
	draw_arc(_stick_center, _stick_outer_r * 0.54, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.20), 1.6, aa)

	var dirs: Array = [
		[Vector2(-1, 0), "◄", bool(active_held.get("left", false))],
		[Vector2(1, 0), "►", bool(active_held.get("right", false))],
		[Vector2(0, -1), "▲", bool(active_held.get("up", false))],
		[Vector2(0, 1), "▼", bool(active_held.get("down", false))],
	]
	for d in dirs:
		var dv: Vector2 = d[0]
		var on: bool = bool(d[2])
		var dp: Vector2 = _stick_center + dv * (_stick_outer_r - 20.0)
		var dc: Color = Color("#ffd166") if on else Color(0.84, 0.94, 1.0, 0.68)
		GameState.draw_ui_text(self, f_bold, dp + Vector2(-14.0, 6.0), str(d[1]), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 16, dc, TextServer.DIRECTION_LTR)

	draw_circle(_stick_knob, _stick_knob_r, Color(st_col.r, st_col.g, st_col.b, 0.68 if _stick_finger == -1 else 0.92))
	draw_arc(_stick_knob, _stick_knob_r, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.94), 3.0, aa)

	# 2. Ergonomic Action Buttons + Vector Icons + High-Contrast Outlined Labels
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
		elif act == "special" and p1 != null:
			if p1.ex_prime_timer > 0.0:
				col = Color("#fbbf24")
				halo_pulse = 0.5 + 0.5 * sin(_anim_t * 12.0)
			elif p1.special_cooldown > 0.0:
				avail_alpha = 0.72
				cd_ratio = clampf(p1.special_cooldown / maxf(p1.special_cooldown_max, 0.1), 0.0, 1.0)

		if halo_pulse > 0.0:
			draw_circle(bp, r_draw + 9.0 + halo_pulse * 5.0, Color(col.r, col.g, col.b, 0.36 * halo_pulse))

		var bg_a: float = (0.86 if pressed_now else 0.54) * avail_alpha
		draw_circle(bp, r_draw, Color(col.r, col.g, col.b, bg_a))
		draw_circle(bp, r_draw * 0.87, Color(0.025, 0.065, 0.14, (0.58 if pressed_now else 0.74) * avail_alpha))
		if pressed_now:
			draw_circle(bp, r_draw * 0.84, Color(1.0, 1.0, 1.0, 0.24))
		var rim_col: Color = Color.WHITE if (pressed_now or halo_pulse > 0.45) else Color(col.r, col.g, col.b, 0.96 * avail_alpha)
		draw_arc(bp, r_draw, 0.0, TAU, 24 if _is_web else 28, rim_col, 4.4 if pressed_now else 3.4, aa)
		if cd_ratio > 0.01:
			draw_arc(bp, r_draw * 0.88, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cd_ratio), 16, Color("#e9d5ff", 0.85), 3.0, aa)

		var icon_center: Vector2 = bp + Vector2(0.0, -r_draw * 0.22)
		var icon_r: float = r_draw * 0.31
		var icon_col := Color(1.0, 1.0, 1.0, 0.95 * avail_alpha) if pressed_now else Color(col.lightened(0.45).r, col.lightened(0.45).g, col.lightened(0.45).b, 0.96 * avail_alpha)
		if act == "ink_act":
			GameState.draw_vector_icon(self, icon_act, icon_center, icon_r, icon_col, aa)
		else:
			_draw_btn_icon(act, icon_center, icon_r, icon_col, aa)

		var lbl_txt: String = GameState.t(lbl_key)
		var fsz: int = 17 if br >= 52.0 else 15
		var lbl_pos: Vector2 = bp + Vector2(-r_draw, r_draw * 0.56)
		GameState.draw_ui_text(self, f_bold, lbl_pos + Vector2(1.5, 1.5), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 2.0, fsz, Color(0.0, 0.0, 0.0, 0.92 * avail_alpha))
		GameState.draw_ui_text(self, f_bold, lbl_pos, lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 2.0, fsz, Color(1.0, 1.0, 1.0, 0.98 * avail_alpha))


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
		"dash":
			GameState.draw_vector_icon(self, "combo", c, r, col, aa)
		"super":
			GameState.draw_star_poly(self, c, r * 1.06, r * 0.46, 8, _anim_t * 1.5, col)
		"burst":
			GameState.draw_vector_icon(self, "burst_ring", c, r, col, aa)
