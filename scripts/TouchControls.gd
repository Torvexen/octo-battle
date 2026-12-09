class_name TouchControls
extends Control
## Responsive multi-touch fighting game overlay: edge-anchored floating left analog/8-way stick
## with safe-area padding + ergonomic thumb-arc action buttons with crisp vector icons
## and smart contextual visibility for Super and Burst.

const STICK_DEADZONE: float = 0.24
const TOUCH_ACTIONS: Array[String] = [
	"left", "right", "up", "down",
	"dash", "light", "heavy", "special", "grapple", "block", "super", "burst",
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


func _ready() -> void:
	_is_web = OS.has_feature("web")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not get_viewport().size_changed.is_connected(_update_layout):
		get_viewport().size_changed.connect(_update_layout)
	_update_layout()


func _update_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	# Safe-area horizontal padding clears iPhone Dynamic Island and Android display cutouts
	var side_pad: float = clampf(vp.x * 0.036, 36.0, 74.0)
	var rx: float = vp.x - side_pad
	var by: float = vp.y

	_stick_origin = Vector2(side_pad + 106.0, by - 166.0)
	if _stick_finger == -1:
		_stick_center = _stick_origin
		_stick_knob = _stick_origin

	_buttons = [
		{"act": "dash", "pos": Vector2(side_pad + 248.0, by - 84.0), "r": 44.0, "col": Color("#06b6d4"), "lbl": "t_dash", "contextual": false},
		{"act": "light", "pos": Vector2(rx - 186.0, by - 98.0), "r": 56.0, "col": Color("#38bdf8"), "lbl": "t_light", "contextual": false},
		{"act": "heavy", "pos": Vector2(rx - 74.0, by - 168.0), "r": 54.0, "col": Color("#f59e0b"), "lbl": "t_heavy", "contextual": false},
		{"act": "special", "pos": Vector2(rx - 74.0, by - 66.0), "r": 48.0, "col": Color("#a855f7"), "lbl": "t_special", "contextual": false},
		{"act": "block", "pos": Vector2(rx - 294.0, by - 78.0), "r": 46.0, "col": Color("#14b8a6"), "lbl": "t_block", "contextual": false},
		{"act": "grapple", "pos": Vector2(rx - 184.0, by - 216.0), "r": 45.0, "col": Color("#f43f5e"), "lbl": "t_grab", "contextual": false},
		{"act": "super", "pos": Vector2(rx - 296.0, by - 196.0), "r": 52.0, "col": Color("#fbbf24"), "lbl": "t_super", "contextual": true},
		{"act": "burst", "pos": Vector2(rx - 78.0, by - 282.0), "r": 44.0, "col": Color("#fb7185"), "lbl": "t_burst", "contextual": true},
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
	queue_redraw()


func _is_button_visible(act: String) -> bool:
	if act == "super":
		return p1 != null and p1.ink >= Fighter.INK_MAX
	if act == "burst":
		if p1 == null or not p1.burst_ready:
			return false
		if GameState.game_mode == GameState.GameMode.TRAINING:
			return true
		return p1.state == Fighter.State.HITSTUN or p1.state == Fighter.State.KNOCKDOWN or p1.hp < p1.max_hp * 0.45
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
	var side_pad: float = clampf(vp.x * 0.036, 36.0, 74.0)
	if _stick_finger == -1 and pos.x < vp.x * 0.36 and pos.y > vp.y * 0.34:
		_stick_finger = idx
		_stick_center = Vector2(clampf(pos.x, side_pad + 70.0, side_pad + 200.0), clampf(pos.y, vp.y - 260.0, vp.y - 98.0))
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
	if _stick_finger != -1:
		if _stick_vec.x <= -STICK_DEADZONE:
			held["left"] = true
		elif _stick_vec.x >= STICK_DEADZONE:
			held["right"] = true
		if _stick_vec.y <= -0.34:
			held["up"] = true
		elif _stick_vec.y >= 0.34:
			held["down"] = true
	for act_val in _btn_fingers.values():
		var act_s: String = str(act_val)
		if _is_button_visible(act_s):
			held[act_s] = true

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
		if act == "super":
			halo_pulse = 0.5 + 0.5 * sin(_anim_t * 10.0)
		elif act == "burst":
			halo_pulse = 0.4 + 0.4 * sin(_anim_t * 11.0)
		elif act == "special" and p1 != null and p1.ink < Fighter.SPECIAL_COST:
			avail_alpha = 0.48

		if halo_pulse > 0.0:
			draw_circle(bp, r_draw + 9.0 + halo_pulse * 5.0, Color(col.r, col.g, col.b, 0.36 * halo_pulse))

		var bg_a: float = (0.86 if pressed_now else 0.54) * avail_alpha
		draw_circle(bp, r_draw, Color(col.r, col.g, col.b, bg_a))
		draw_circle(bp, r_draw * 0.87, Color(0.025, 0.065, 0.14, (0.58 if pressed_now else 0.74) * avail_alpha))
		if pressed_now:
			draw_circle(bp, r_draw * 0.84, Color(1.0, 1.0, 1.0, 0.24))
		var rim_col: Color = Color.WHITE if (pressed_now or halo_pulse > 0.45) else Color(col.r, col.g, col.b, 0.96 * avail_alpha)
		draw_arc(bp, r_draw, 0.0, TAU, 24 if _is_web else 28, rim_col, 4.4 if pressed_now else 3.4, aa)

		var icon_center: Vector2 = bp + Vector2(0.0, -r_draw * 0.22)
		var icon_r: float = r_draw * 0.31
		var icon_col := Color(1.0, 1.0, 1.0, 0.95 * avail_alpha) if pressed_now else Color(col.lightened(0.45).r, col.lightened(0.45).g, col.lightened(0.45).b, 0.96 * avail_alpha)
		_draw_btn_icon(act, icon_center, icon_r, icon_col, aa)

		var lbl_txt: String = GameState.t(str(b["lbl"]))
		var fsz: int = 17 if br >= 52.0 else 15
		var lbl_pos: Vector2 = bp + Vector2(-r_draw, r_draw * 0.56)
		GameState.draw_ui_text(self, f_bold, lbl_pos + Vector2(1.5, 1.5), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 2.0, fsz, Color(0.0, 0.0, 0.0, 0.92 * avail_alpha))
		GameState.draw_ui_text(self, f_bold, lbl_pos, lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 2.0, fsz, Color(1.0, 1.0, 1.0, 0.98 * avail_alpha))


func _draw_btn_icon(act: String, c: Vector2, r: float, col: Color, aa: bool) -> void:
	match act:
		"light":
			var pts := PackedVector2Array([
				c + Vector2(r * 0.25, -r * 0.95),
				c + Vector2(-r * 0.55, r * 0.05),
				c + Vector2(r * 0.05, r * 0.05),
				c + Vector2(-r * 0.25, r * 0.95),
				c + Vector2(r * 0.60, -r * 0.12),
				c + Vector2(-r * 0.02, -r * 0.12),
			])
			draw_colored_polygon(pts, col)
		"heavy":
			_draw_star_icon(c, r * 1.02, r * 0.44, 6, -PI * 0.5, col)
		"special":
			draw_circle(c, r * 0.44, col)
			draw_arc(c, r * 0.88, -PI * 0.82, PI * 0.18, 12, col, 2.8, aa)
			draw_arc(c, r * 0.88, PI * 0.18, PI * 1.18, 12, Color(1.0, 1.0, 1.0, col.a * 0.55), 2.0, aa)
		"block":
			var sh := PackedVector2Array([
				c + Vector2(-r * 0.72, -r * 0.75),
				c + Vector2(0.0, -r * 0.92),
				c + Vector2(r * 0.72, -r * 0.75),
				c + Vector2(r * 0.64, r * 0.18),
				c + Vector2(0.0, r * 0.92),
				c + Vector2(-r * 0.64, r * 0.18),
			])
			draw_colored_polygon(sh, col)
		"grapple":
			draw_arc(c + Vector2(-r * 0.30, 0.0), r * 0.62, PI * 0.55, PI * 1.55, 10, col, 3.2, aa)
			draw_arc(c + Vector2(r * 0.30, 0.0), r * 0.62, -PI * 0.55, PI * 0.45, 10, col, 3.2, aa)
			draw_circle(c + Vector2(-r * 0.18, -r * 0.58), r * 0.20, col)
			draw_circle(c + Vector2(r * 0.18, -r * 0.58), r * 0.20, col)
		"dash":
			for k in [-0.34, 0.30]:
				var ox: float = r * k
				var chev := PackedVector2Array([
					c + Vector2(ox - r * 0.38, -r * 0.62),
					c + Vector2(ox + r * 0.36, 0.0),
					c + Vector2(ox - r * 0.38, r * 0.62),
				])
				draw_polyline(chev, col, 3.4, aa)
		"super":
			_draw_star_icon(c, r * 1.06, r * 0.46, 8, _anim_t * 1.5, col)
		"burst":
			draw_arc(c, r * 0.68, 0.0, TAU, 16, col, 2.8, aa)
			for i in range(4):
				var a: float = float(i) * (PI * 0.5) + PI * 0.25
				var dir := Vector2(cos(a), sin(a))
				draw_line(c + dir * (r * 0.30), c + dir * (r * 0.98), col, 2.8, aa)


func _draw_star_icon(center: Vector2, r_out: float, r_in: float, pts_cnt: int, rot: float, col: Color) -> void:
	var total: int = pts_cnt * 2
	var poly := PackedVector2Array()
	poly.resize(total)
	for i in range(total):
		var a: float = rot + float(i) * (TAU / float(total))
		var rr: float = r_out if i % 2 == 0 else r_in
		poly[i] = center + Vector2(cos(a) * rr, sin(a) * rr)
	draw_colored_polygon(poly, col)
