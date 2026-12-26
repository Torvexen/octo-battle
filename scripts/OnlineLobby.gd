class_name OnlineLobby
extends Control
## Bilingual (EN/HE RTL) Online 1v1 lobby screen with server wake-up status, room creation,
## 4-character room join input, shareable invite link copy, and automatic ?room= joining.

signal back_to_menu
signal enter_online_select

var auto_join_code: String = ""
var anim_t: float = 0.0

var _ui_root: Control = null
var _create_card: PanelContainer = null
var _join_card: PanelContainer = null
var _room_card: PanelContainer = null
var _btn_create: Button = null
var _btn_join: Button = null
var _btn_retry: Button = null
var _btn_copy: Button = null
var _btn_cancel: Button = null
var _btn_back: Button = null
var _code_input: LineEdit = null
var _err_label: Label = null
var _room_code_lbl: Label = null
var _copied_timer: float = 0.0
var _auto_join_sent: bool = false
var _navigated_out: bool = false


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_connect_net_signals()
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	_sync_viewport_layout()

	if NetManager.state == NetManager.State.OFFLINE:
		NetManager.connect_to_server()
	elif NetManager.state == NetManager.State.CONNECTED and auto_join_code != "" and not _auto_join_sent:
		_auto_join_sent = true
		NetManager.join_room(auto_join_code)
	_refresh_view()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)
	if GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.disconnect(_sync_viewport_layout)
	if NetManager.state_changed.is_connected(_on_net_state_changed):
		NetManager.state_changed.disconnect(_on_net_state_changed)
	if NetManager.room_created.is_connected(_on_room_created):
		NetManager.room_created.disconnect(_on_room_created)
	if NetManager.room_joined.is_connected(_on_room_joined):
		NetManager.room_joined.disconnect(_on_room_joined)
	if NetManager.peer_joined.is_connected(_on_peer_joined):
		NetManager.peer_joined.disconnect(_on_peer_joined)
	if NetManager.room_error.is_connected(_on_room_error):
		NetManager.room_error.disconnect(_on_room_error)


func _connect_net_signals() -> void:
	NetManager.state_changed.connect(_on_net_state_changed)
	NetManager.room_created.connect(_on_room_created)
	NetManager.room_joined.connect(_on_room_joined)
	NetManager.peer_joined.connect(_on_peer_joined)
	NetManager.room_error.connect(_on_room_error)


func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_ui_root.size = Vector2(1280.0, 720.0)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_root)

	var is_he: bool = GameState.is_rtl()

	# Server retry button (visible only when OFFLINE)
	_btn_retry = _make_btn(GameState.t("online_retry"), Color("#0284c7"), false, 14)
	_btn_retry.position = Vector2(782.0, 108.0)
	_btn_retry.size = Vector2(124.0, 34.0)
	_btn_retry.visible = false
	_btn_retry.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -6.0)
		_set_error("")
		NetManager.connect_to_server()
	)
	_ui_root.add_child(_btn_retry)

	# Create Room card (left)
	_create_card = PanelContainer.new()
	_create_card.position = Vector2(180.0, 210.0)
	_create_card.size = Vector2(430.0, 316.0)
	_create_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 20, 26, Color(0.020, 0.070, 0.155, 0.90)))
	_ui_root.add_child(_create_card)

	var c_box := VBoxContainer.new()
	c_box.alignment = BoxContainer.ALIGNMENT_CENTER
	c_box.add_theme_constant_override("separation", 18)
	_create_card.add_child(c_box)

	var c_title := Label.new()
	c_title.text = GameState.t("online_create_title")
	c_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(c_title, 26, true)
	c_title.add_theme_color_override("font_color", Color("#7dd3fc"))
	c_box.add_child(c_title)

	var c_desc := Label.new()
	c_desc.text = GameState.t("online_create_desc")
	c_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(c_desc, 16, false)
	c_desc.add_theme_color_override("font_color", Color("#cbd5e1"))
	c_box.add_child(c_desc)

	var c_sp := Control.new()
	c_sp.custom_minimum_size = Vector2(0.0, 18.0)
	c_box.add_child(c_sp)

	_btn_create = _make_btn(GameState.t("online_create_btn"), Color("#0284c7"), true, 20)
	_btn_create.custom_minimum_size = Vector2(280.0, 56.0)
	_btn_create.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_create.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		_set_error("")
		NetManager.create_room()
	)
	c_box.add_child(_btn_create)

	# Join Room card (right)
	_join_card = PanelContainer.new()
	_join_card.position = Vector2(670.0, 210.0)
	_join_card.size = Vector2(430.0, 316.0)
	_join_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#f59e0b"), 20, 26, Color(0.024, 0.068, 0.148, 0.90)))
	_ui_root.add_child(_join_card)

	var j_box := VBoxContainer.new()
	j_box.alignment = BoxContainer.ALIGNMENT_CENTER
	j_box.add_theme_constant_override("separation", 14)
	_join_card.add_child(j_box)

	var j_title := Label.new()
	j_title.text = GameState.t("online_join_title")
	j_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(j_title, 26, true)
	j_title.add_theme_color_override("font_color", Color("#fde68a"))
	j_box.add_child(j_title)

	var j_desc := Label.new()
	j_desc.text = GameState.t("online_join_desc")
	j_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	j_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(j_desc, 15, false)
	j_desc.add_theme_color_override("font_color", Color("#cbd5e1"))
	j_box.add_child(j_desc)

	_code_input = LineEdit.new()
	_code_input.max_length = 4
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.placeholder_text = "K7M4"
	_code_input.custom_minimum_size = Vector2(220.0, 52.0)
	_code_input.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_code_input.text_direction = Control.TEXT_DIRECTION_LTR
	GameState.apply_font(_code_input, 28, true)
	_code_input.add_theme_color_override("font_color", Color("#fef08a"))
	_code_input.add_theme_stylebox_override("normal", GameState.make_ocean_panel_style(Color("#fbbf24"), 12, 8, Color(0.012, 0.036, 0.09, 0.96)))
	_code_input.add_theme_stylebox_override("focus", GameState.make_ocean_panel_style(Color("#38bdf8"), 12, 8, Color(0.016, 0.050, 0.12, 0.98)))
	_code_input.text_changed.connect(func(new_txt: String):
		var up: String = new_txt.to_upper()
		if up != new_txt:
			_code_input.text = up
			_code_input.caret_column = up.length()
	)
	_code_input.text_submitted.connect(func(_t: String):
		_on_join_pressed()
	)
	j_box.add_child(_code_input)

	_btn_join = _make_btn(GameState.t("online_join_btn"), Color("#d97706"), true, 20)
	_btn_join.custom_minimum_size = Vector2(220.0, 50.0)
	_btn_join.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_join.pressed.connect(_on_join_pressed)
	j_box.add_child(_btn_join)

	_err_label = Label.new()
	_err_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(_err_label, 14, true)
	_err_label.add_theme_color_override("font_color", Color("#fb7185"))
	j_box.add_child(_err_label)

	# Waiting-in-Room card (centered when Host has created a room)
	_room_card = PanelContainer.new()
	_room_card.position = Vector2(360.0, 204.0)
	_room_card.size = Vector2(560.0, 344.0)
	_room_card.visible = false
	_room_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#4ade80"), 22, 28, Color(0.018, 0.068, 0.148, 0.92)))
	_ui_root.add_child(_room_card)

	var r_box := VBoxContainer.new()
	r_box.alignment = BoxContainer.ALIGNMENT_CENTER
	r_box.add_theme_constant_override("separation", 16)
	_room_card.add_child(r_box)

	var r_hdr := Label.new()
	r_hdr.text = GameState.t("online_room_code")
	r_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(r_hdr, 18, true)
	r_hdr.add_theme_color_override("font_color", Color("#7dd3fc"))
	r_box.add_child(r_hdr)

	var code_panel := PanelContainer.new()
	code_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	code_panel.custom_minimum_size = Vector2(320.0, 86.0)
	code_panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#ffd166"), 16, 12, Color(0.010, 0.032, 0.082, 0.96)))
	r_box.add_child(code_panel)

	_room_code_lbl = Label.new()
	_room_code_lbl.text = "----"
	_room_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_code_lbl.text_direction = Control.TEXT_DIRECTION_LTR
	GameState.apply_font(_room_code_lbl, 46, true)
	_room_code_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	code_panel.add_child(_room_code_lbl)

	var wait_lbl := Label.new()
	wait_lbl.text = GameState.t("online_waiting_peer")
	wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(wait_lbl, 17, false)
	wait_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	r_box.add_child(wait_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	GameState.apply_row_dir(btn_row)
	r_box.add_child(btn_row)

	_btn_copy = _make_btn(GameState.t("online_copy_link"), Color("#059669"), true, 17)
	_btn_copy.custom_minimum_size = Vector2(210.0, 48.0)
	_btn_copy.pressed.connect(func():
		NetManager.copy_invite_link(NetManager.room_code)
		_copied_timer = 2.0
		_btn_copy.text = GameState.t("online_copied")
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
	)
	btn_row.add_child(_btn_copy)

	_btn_cancel = _make_btn(GameState.t("back"), Color("#475569"), false, 16)
	_btn_cancel.custom_minimum_size = Vector2(140.0, 48.0)
	_btn_cancel.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		NetManager.disconnect_session()
		NetManager.connect_to_server()
		_refresh_view()
	)
	btn_row.add_child(_btn_cancel)

	# Bottom Back Button
	_btn_back = _make_btn(GameState.t("back"), Color("#475569"), false, 18)
	_btn_back.position = Vector2(540.0, 614.0)
	_btn_back.size = Vector2(200.0, 52.0)
	_btn_back.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		NetManager.disconnect_session()
		back_to_menu.emit()
	)
	_ui_root.add_child(_btn_back)

	if is_he and _code_input != null:
		_code_input.placeholder_text = "K7M4"


func _make_btn(txt: String, col: Color, is_primary: bool, font_sz: int) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.focus_mode = Control.FOCUS_NONE
	GameState.apply_font(btn, font_sz, true)
	GameState.style_ocean_button(btn, col, 12, is_primary, Color("#f0f9ff"), 12, 8)
	return btn


func _on_join_pressed() -> void:
	if _code_input == null:
		return
	var code: String = _code_input.text.strip_edges().to_upper()
	SfxPlayer.play("ui_confirm", 0.04, -5.0)
	_set_error("")
	NetManager.join_room(code)


func _set_error(msg: String) -> void:
	if _err_label != null:
		_err_label.text = msg


func _on_net_state_changed(new_state: int) -> void:
	if new_state == NetManager.State.CONNECTED and auto_join_code != "" and not _auto_join_sent:
		_auto_join_sent = true
		_code_input.text = auto_join_code.to_upper()
		NetManager.join_room(auto_join_code)
	_refresh_view()


func _on_room_created(code: String) -> void:
	var spaced: String = ""
	for i in range(code.length()):
		spaced += code.substr(i, 1)
		if i < code.length() - 1:
			spaced += "  "
	if _room_code_lbl != null:
		_room_code_lbl.text = spaced
	_set_error("")
	_refresh_view()


func _on_room_joined(_code: String, _slot: int) -> void:
	if _navigated_out:
		return
	_navigated_out = true
	GameState.game_mode = GameState.GameMode.VS_ONLINE
	SfxPlayer.play("ui_confirm", 0.04, -5.0)
	enter_online_select.emit()


func _on_peer_joined() -> void:
	if _navigated_out:
		return
	_navigated_out = true
	GameState.game_mode = GameState.GameMode.VS_ONLINE
	SfxPlayer.play("round_bell", 0.02, -5.0)
	enter_online_select.emit()


func _on_room_error(reason: String) -> void:
	match reason:
		"not_found":
			_set_error(GameState.t("online_err_not_found"))
		"full":
			_set_error(GameState.t("online_err_full"))
		"server_full":
			_set_error(GameState.t("online_err_server_full"))
		_:
			_set_error(GameState.t("online_err_offline"))
	_refresh_view()


func _refresh_view() -> void:
	var in_room: bool = (NetManager.state == NetManager.State.IN_ROOM and NetManager.room_code != "")
	var ready: bool = (NetManager.state == NetManager.State.CONNECTED)
	var offline: bool = (NetManager.state == NetManager.State.OFFLINE)
	if _create_card != null:
		_create_card.visible = not in_room
	if _join_card != null:
		_join_card.visible = not in_room
	if _room_card != null:
		_room_card.visible = in_room
	if _btn_create != null:
		_btn_create.disabled = not ready
	if _btn_join != null:
		_btn_join.disabled = not ready
	if _btn_retry != null:
		_btn_retry.visible = offline
	queue_redraw()


func _sync_viewport_layout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	if _ui_root != null:
		_ui_root.position = lay["pos"]
		_ui_root.scale = Vector2(s, s)
		_ui_root.size = Vector2(1280.0, 720.0)
	queue_redraw()


func _process(dt: float) -> void:
	anim_t += dt
	if _copied_timer > 0.0:
		_copied_timer -= dt
		if _copied_timer <= 0.0 and _btn_copy != null:
			_btn_copy.text = GameState.t("online_copy_link")
	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Color("#051126"))
	GameState.draw_ocean_atmosphere(self, vp, anim_t, Color(0.24, 0.78, 1.0, 0.055), Color(0.55, 0.92, 1.0, 0.40))

	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	var off: Vector2 = lay["pos"]
	draw_set_transform(off, 0.0, Vector2(s, s))

	var f_bold: Font = GameState.ui_font_bold
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 72.0), GameState.t("online_title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 42, Color("#fef08a"))

	# Server status pill
	var status_txt: String = GameState.t("online_status_offline")
	var dot_col: Color = Color("#fb7185")
	match NetManager.state:
		NetManager.State.WAKING:
			status_txt = GameState.t("online_status_waking")
			dot_col = Color("#fbbf24")
		NetManager.State.CONNECTING:
			status_txt = GameState.t("online_status_connecting")
			dot_col = Color("#38bdf8")
		NetManager.State.CONNECTED, NetManager.State.IN_ROOM, NetManager.State.MATCH_ACTIVE:
			status_txt = GameState.t("online_status_connected")
			dot_col = Color("#4ade80")
			if NetManager.rtt_ms > 0:
				status_txt += "  •  " + (GameState.t("online_ping_fmt") % NetManager.rtt_ms)

	var pill_r := Rect2(440.0, 108.0, 324.0, 34.0) if NetManager.state == NetManager.State.OFFLINE else Rect2(478.0, 108.0, 324.0, 34.0)
	GameState.draw_ocean_card(self, pill_r, Color(0.015, 0.055, 0.130, 0.90), Color(dot_col.r, dot_col.g, dot_col.b, 0.72), 16, 1, 0)
	var pulse_r: float = 5.5 + (1.2 * sin(anim_t * 5.0) if dot_col != Color("#4ade80") else 0.0)
	draw_circle(Vector2(pill_r.position.x + 20.0, pill_r.get_center().y), pulse_r, dot_col)
	if NetManager.state >= NetManager.State.CONNECTED and NetManager.rtt_ms > 0:
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.position.x + 34.0, pill_r.position.y + 23.0), GameState.t("online_status_connected"), HORIZONTAL_ALIGNMENT_LEFT if not GameState.is_rtl() else HORIZONTAL_ALIGNMENT_RIGHT, 178.0, 14, Color("#e0f2fe"))
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.end.x - 96.0, pill_r.position.y + 23.0), GameState.t("online_ping_fmt") % NetManager.rtt_ms, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 13, Color("#4ade80"), TextServer.DIRECTION_LTR)
	else:
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.position.x + 34.0, pill_r.position.y + 23.0), status_txt, HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x - 46.0, 14, Color("#e0f2fe"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
