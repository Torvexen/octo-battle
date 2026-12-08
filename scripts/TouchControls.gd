class_name TouchControls
extends Control
## Responsive multi-touch fighting game overlay: left floating analog/8-way stick +
## Dash button, right 4-button arc (Light, Heavy, Special, Grapple) + Guard, Super & Burst.
## Supports simultaneous multi-finger input and mouse testing when TouchMode.ON is set.

const STICK_ORIGIN := Vector2(146.0, 562.0)
const STICK_OUTER_R: float = 84.0
const STICK_KNOB_R: float = 34.0
const STICK_DEADZONE: float = 0.24
const TOUCH_ACTIONS: Array[String] = [
	"left", "right", "up", "down",
	"dash", "light", "heavy", "special", "grapple", "block", "super", "burst",
]

var battle_active: bool = false
var p1: Fighter = null
var _stick_finger: int = -1
var _stick_center: Vector2 = STICK_ORIGIN
var _stick_knob: Vector2 = STICK_ORIGIN
var _stick_vec: Vector2 = Vector2.ZERO
var _btn_fingers: Dictionary = {} # finger_index -> action_suffix
var _anim_t: float = 0.0

var _buttons: Array[Dictionary] = [
	{"act": "dash", "pos": Vector2(286.0, 636.0), "r": 38.0, "col": Color("#06b6d4"), "lbl": "t_dash"},
	{"act": "light", "pos": Vector2(1046.0, 566.0), "r": 45.0, "col": Color("#38bdf8"), "lbl": "t_light"},
	{"act": "heavy", "pos": Vector2(1152.0, 502.0), "r": 45.0, "col": Color("#f59e0b"), "lbl": "t_heavy"},
	{"act": "special", "pos": Vector2(1162.0, 616.0), "r": 45.0, "col": Color("#a855f7"), "lbl": "t_special"},
	{"act": "grapple", "pos": Vector2(1050.0, 464.0), "r": 39.0, "col": Color("#f43f5e"), "lbl": "t_grab"},
	{"act": "block", "pos": Vector2(948.0, 624.0), "r": 41.0, "col": Color("#14b8a6"), "lbl": "t_block"},
	{"act": "super", "pos": Vector2(950.0, 514.0), "r": 43.0, "col": Color("#fbbf24"), "lbl": "t_super"},
	{"act": "burst", "pos": Vector2(894.0, 456.0), "r": 31.0, "col": Color("#fb7185"), "lbl": "t_burst"},
]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind_fighter(f: Fighter) -> void:
	p1 = f


func set_battle_active(active: bool) -> void:
	battle_active = active
	if not active:
		reset_touches()


func reset_touches() -> void:
	_stick_finger = -1
	_stick_center = STICK_ORIGIN
	_stick_knob = STICK_ORIGIN
	_stick_vec = Vector2.ZERO
	_btn_fingers.clear()
	GameState.clear_touch_actions()
	queue_redraw()


func _process(dt: float) -> void:
	if not visible:
		return
	_anim_t += dt
	queue_redraw()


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
		var bp: Vector2 = b["pos"]
		var br: float = float(b["r"]) + 14.0
		var d: float = pos.distance_to(bp)
		if d <= br and d < best_dist:
			best_dist = d
			best_act = str(b["act"])
	return best_act


func _handle_finger_down(idx: int, pos: Vector2) -> void:
	var hit_btn: String = _find_button_at(pos)
	if hit_btn != "":
		_btn_fingers[idx] = hit_btn
		_sync_actions()
		return

	if _stick_finger == -1 and pos.x < 380.0 and pos.y > 340.0:
		_stick_finger = idx
		_stick_center = Vector2(clampf(pos.x, 96.0, 224.0), clampf(pos.y, 460.0, 622.0))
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
		_stick_center = STICK_ORIGIN
		_stick_knob = STICK_ORIGIN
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
	if dist > STICK_OUTER_R:
		delta = (delta / dist) * STICK_OUTER_R
	_stick_knob = _stick_center + delta
	_stick_vec = delta / STICK_OUTER_R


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
		held[str(act_val)] = true

	for act_name in TOUCH_ACTIONS:
		GameState.set_touch_action(act_name, bool(held.get(act_name, false)))


func _draw() -> void:
	if not visible:
		return
	var f_bold: Font = GameState.ui_font_bold
	var active_held: Dictionary = GameState.touch_pressed

	# 1. Left Analog / 8-Way Virtual Stick
	var st_col := Color("#38bdf8") if _stick_finger != -1 else Color(0.55, 0.82, 0.96, 0.72)
	draw_circle(_stick_center, STICK_OUTER_R, Color(0.03, 0.08, 0.16, 0.42 if _stick_finger == -1 else 0.56))
	draw_arc(_stick_center, STICK_OUTER_R, 0.0, TAU, 36, Color(st_col.r, st_col.g, st_col.b, 0.65), 3.0, true)
	draw_arc(_stick_center, STICK_OUTER_R * 0.56, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.16), 1.5, true)

	# Directional hints inside ring
	var dirs: Array = [
		[Vector2(-1, 0), "◀", bool(active_held.get("left", false))],
		[Vector2(1, 0), "▶", bool(active_held.get("right", false))],
		[Vector2(0, -1), "▲", bool(active_held.get("up", false))],
		[Vector2(0, 1), "▼", bool(active_held.get("down", false))],
	]
	for d in dirs:
		var dv: Vector2 = d[0]
		var on: bool = bool(d[2])
		var dp: Vector2 = _stick_center + dv * (STICK_OUTER_R - 18.0)
		var dc: Color = Color("#ffd166") if on else Color(0.75, 0.90, 1.0, 0.48)
		GameState.draw_ui_text(self, f_bold, dp + Vector2(-14.0, 6.0), str(d[1]), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 14, dc, TextServer.DIRECTION_LTR)

	draw_circle(_stick_knob, STICK_KNOB_R, Color(st_col.r, st_col.g, st_col.b, 0.55 if _stick_finger == -1 else 0.85))
	draw_arc(_stick_knob, STICK_KNOB_R, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.88), 2.5, true)

	# 2. Right Action Buttons + Dash
	for b in _buttons:
		var act: String = str(b["act"])
		var bp: Vector2 = b["pos"]
		var br: float = float(b["r"])
		var col: Color = b["col"]
		var pressed_now: bool = bool(active_held.get(act, false))
		var sc: float = 0.90 if pressed_now else 1.0
		var r_draw: float = br * sc

		var avail_alpha: float = 1.0
		var super_pulse: float = 0.0
		if act == "super" and p1 != null:
			if p1.ink >= Fighter.INK_MAX:
				super_pulse = 0.5 + 0.5 * sin(_anim_t * 10.0)
			else:
				avail_alpha = 0.36
		elif act == "special" and p1 != null and p1.ink < Fighter.SPECIAL_COST:
			avail_alpha = 0.42
		elif act == "burst" and p1 != null and not p1.burst_ready:
			avail_alpha = 0.25

		if super_pulse > 0.0:
			draw_circle(bp, r_draw + 9.0 + super_pulse * 5.0, Color(1.0, 0.85, 0.22, 0.34 * super_pulse))

		var bg_a: float = (0.72 if pressed_now else 0.42) * avail_alpha
		draw_circle(bp, r_draw, Color(col.r, col.g, col.b, bg_a))
		draw_circle(bp, r_draw * 0.86, Color(0.04, 0.10, 0.20, 0.48 * avail_alpha))
		var rim_col: Color = Color.WHITE if (pressed_now or super_pulse > 0.4) else Color(col.r, col.g, col.b, 0.92 * avail_alpha)
		draw_arc(bp, r_draw, 0.0, TAU, 28, rim_col, 3.2 if pressed_now else 2.5, true)

		var lbl_txt: String = GameState.t(str(b["lbl"]))
		var fsz: int = 13 if br < 40.0 else 15
		GameState.draw_ui_text(self, f_bold, bp + Vector2(-r_draw, 5.0), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, r_draw * 2.0, fsz, Color(1.0, 1.0, 1.0, 0.96 * avail_alpha))
