class_name OnlineLobby
extends Control
## Bilingual (EN/HE RTL) Online 1v1 lobby screen with server wake-up status, room creation,
## 4-character room join input, shareable invite link copy, and automatic ?room= joining.

signal back_to_menu
signal enter_online_select

var auto_join_code: String = ""
var initial_error_msg: String = ""
var anim_t: float = 0.0

var _ui_root: Control = null
var _qm_card: PanelContainer = null
var _qm_search_card: PanelContainer = null
var _qm_timer_lbl: Label = null
var _qm_elapsed: float = 0.0
var _btn_qm: Button = null
var _btn_qm_cancel: Button = null
var _create_card: PanelContainer = null
var _join_card: PanelContainer = null
var _room_card: PanelContainer = null
var _btn_create: Button = null
var _btn_join: Button = null
var _btn_keypad: Button = null
var _btn_retry: Button = null
var _btn_share: Button = null
var _btn_copy: Button = null
var _btn_cancel: Button = null
var _btn_back: Button = null
var _code_input: LineEdit = null
var _err_label: Label = null
var _room_code_lbl: Label = null
var _keypad_overlay: ColorRect = null
var _keypad_inner: Control = null
var _keypad_slot_panels: Array[PanelContainer] = []
var _keypad_slot_labels: Array[Label] = []
var _keypad_submit_btn: Button = null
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

	if auto_join_code != "" and _code_input != null:
		_code_input.text = NetManager.extract_room_code(auto_join_code)
	if initial_error_msg != "":
		_set_error(initial_error_msg)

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
	if NetManager.quickmatch_queued.is_connected(_on_qm_queued):
		NetManager.quickmatch_queued.disconnect(_on_qm_queued)
	if NetManager.quickmatch_cancelled.is_connected(_on_qm_cancelled):
		NetManager.quickmatch_cancelled.disconnect(_on_qm_cancelled)
	if NetManager.quickmatch_matched.is_connected(_on_qm_matched):
		NetManager.quickmatch_matched.disconnect(_on_qm_matched)


func _connect_net_signals() -> void:
	NetManager.state_changed.connect(_on_net_state_changed)
	NetManager.room_created.connect(_on_room_created)
	NetManager.room_joined.connect(_on_room_joined)
	NetManager.peer_joined.connect(_on_peer_joined)
	NetManager.room_error.connect(_on_room_error)
	NetManager.quickmatch_queued.connect(_on_qm_queued)
	NetManager.quickmatch_cancelled.connect(_on_qm_cancelled)
	NetManager.quickmatch_matched.connect(_on_qm_matched)


func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_ui_root.size = Vector2(1280.0, 720.0)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_root)

	var is_he: bool = GameState.is_rtl()

	# Server retry button (visible only when OFFLINE)
	_btn_retry = _make_btn(GameState.t("online_retry"), Color("#0284c7"), false, 14)
	_btn_retry.position = Vector2(782.0, 104.0)
	_btn_retry.size = Vector2(124.0, 34.0)
	_btn_retry.visible = false
	_btn_retry.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -6.0)
		_set_error("")
		NetManager.connect_to_server()
	)
	_ui_root.add_child(_btn_retry)

	# Quickmatch Hero Card (top full-width - positioned cleanly below status & waking hint)
	_qm_card = PanelContainer.new()
	_qm_card.position = Vector2(180.0, 178.0)
	_qm_card.size = Vector2(920.0, 122.0)
	_qm_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#10b981"), 20, 22, Color(0.014, 0.072, 0.118, 0.92)))
	_ui_root.add_child(_qm_card)

	var qm_row := HBoxContainer.new()
	qm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	qm_row.add_theme_constant_override("separation", 24)
	GameState.apply_row_dir(qm_row)
	_qm_card.add_child(qm_row)

	var qm_txt := VBoxContainer.new()
	qm_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	qm_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qm_txt.add_theme_constant_override("separation", 6)
	qm_row.add_child(qm_txt)

	var qm_title := Label.new()
	qm_title.text = GameState.t("online_qm_title")
	GameState.apply_font(qm_title, 26, true)
	GameState.apply_body_align(qm_title)
	qm_title.add_theme_color_override("font_color", Color("#6ee7b7"))
	qm_txt.add_child(qm_title)

	var qm_desc := Label.new()
	qm_desc.text = GameState.t("online_qm_desc")
	qm_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(qm_desc, 15, false)
	GameState.apply_body_align(qm_desc)
	qm_desc.add_theme_color_override("font_color", Color("#d1fae5"))
	qm_txt.add_child(qm_desc)

	_btn_qm = _make_btn(GameState.t("online_qm_btn"), Color("#059669"), true, 22)
	_btn_qm.custom_minimum_size = Vector2(260.0, 62.0)
	_btn_qm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_qm.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -4.0)
		_set_error("")
		_qm_elapsed = 0.0
		NetManager.join_quickmatch()
	)
	qm_row.add_child(_btn_qm)

	# Create Room card (left)
	_create_card = PanelContainer.new()
	_create_card.position = Vector2(180.0, 314.0)
	_create_card.size = Vector2(446.0, 286.0)
	_create_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 20, 22, Color(0.020, 0.070, 0.155, 0.90)))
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
	_join_card.position = Vector2(654.0, 314.0)
	_join_card.size = Vector2(446.0, 286.0)
	_join_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#f59e0b"), 20, 22, Color(0.024, 0.068, 0.148, 0.90)))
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

	var code_row := HBoxContainer.new()
	code_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	code_row.alignment = BoxContainer.ALIGNMENT_CENTER
	code_row.add_theme_constant_override("separation", 8)
	j_box.add_child(code_row)

	_code_input = LineEdit.new()
	_code_input.max_length = 0
	_code_input.virtual_keyboard_enabled = false
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.placeholder_text = "K7M4"
	_code_input.custom_minimum_size = Vector2(184.0, 52.0)
	_code_input.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_code_input.text_direction = Control.TEXT_DIRECTION_LTR
	GameState.apply_font(_code_input, 28, true)
	_code_input.add_theme_color_override("font_color", Color("#fef08a"))
	_code_input.add_theme_stylebox_override("normal", GameState.make_ocean_panel_style(Color("#fbbf24"), 12, 8, Color(0.012, 0.036, 0.09, 0.96)))
	_code_input.add_theme_stylebox_override("focus", GameState.make_ocean_panel_style(Color("#38bdf8"), 12, 8, Color(0.016, 0.050, 0.12, 0.98)))
	_code_input.text_changed.connect(func(new_txt: String):
		var clean: String = NetManager.extract_room_code(new_txt)
		if clean != new_txt:
			_code_input.text = clean
			_code_input.caret_column = clean.length()
		_refresh_keypad_view()
	)
	_code_input.text_submitted.connect(func(_t: String):
		_on_join_pressed()
	)
	_code_input.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_code_input.accept_event()
			_open_keypad()
	)
	_code_input.focus_entered.connect(func():
		if GameState.is_touch_active():
			_code_input.release_focus()
			_open_keypad()
	)
	code_row.add_child(_code_input)

	_btn_keypad = _make_btn(GameState.t("online_keypad_btn"), Color("#0369a1"), false, 16)
	_btn_keypad.custom_minimum_size = Vector2(64.0, 52.0)
	_btn_keypad.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		_open_keypad()
	)
	code_row.add_child(_btn_keypad)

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

	# Quickmatch Searching Card (centered)
	_qm_search_card = PanelContainer.new()
	_qm_search_card.position = Vector2(360.0, 204.0)
	_qm_search_card.size = Vector2(560.0, 320.0)
	_qm_search_card.visible = false
	_qm_search_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#10b981"), 22, 28, Color(0.014, 0.072, 0.118, 0.94)))
	_ui_root.add_child(_qm_search_card)

	var qs_box := VBoxContainer.new()
	qs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	qs_box.add_theme_constant_override("separation", 18)
	_qm_search_card.add_child(qs_box)

	var qs_title := Label.new()
	qs_title.text = GameState.t("online_qm_searching")
	qs_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(qs_title, 28, true)
	qs_title.add_theme_color_override("font_color", Color("#6ee7b7"))
	qs_box.add_child(qs_title)

	_qm_timer_lbl = Label.new()
	_qm_timer_lbl.text = "0:00"
	_qm_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qm_timer_lbl.text_direction = Control.TEXT_DIRECTION_LTR
	GameState.apply_font(_qm_timer_lbl, 42, true)
	_qm_timer_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	qs_box.add_child(_qm_timer_lbl)

	var qs_hint := Label.new()
	qs_hint.text = GameState.t("online_qm_hint")
	qs_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qs_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(qs_hint, 15, false)
	qs_hint.add_theme_color_override("font_color", Color("#d1fae5"))
	qs_box.add_child(qs_hint)

	_btn_qm_cancel = _make_btn(GameState.t("online_qm_cancel"), Color("#475569"), false, 18)
	_btn_qm_cancel.custom_minimum_size = Vector2(220.0, 50.0)
	_btn_qm_cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_qm_cancel.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		NetManager.cancel_quickmatch()
		_refresh_view()
	)
	qs_box.add_child(_btn_qm_cancel)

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
	btn_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(btn_row)
	r_box.add_child(btn_row)

	if NetManager.can_web_share():
		_btn_share = _make_btn(GameState.t("online_share_link"), Color("#0284c7"), true, 16)
		_btn_share.custom_minimum_size = Vector2(162.0, 48.0)
		_btn_share.pressed.connect(func():
			NetManager.share_invite_link(NetManager.room_code)
			SfxPlayer.play("ui_confirm", 0.04, -5.0)
		)
		btn_row.add_child(_btn_share)

	_btn_copy = _make_btn(GameState.t("online_copy_link"), Color("#059669"), not NetManager.can_web_share(), 16)
	_btn_copy.custom_minimum_size = Vector2(178.0 if NetManager.can_web_share() else 210.0, 48.0)
	_btn_copy.pressed.connect(func():
		NetManager.copy_invite_link(NetManager.room_code)
		_copied_timer = 2.0
		_btn_copy.text = GameState.t("online_copied")
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
	)
	btn_row.add_child(_btn_copy)

	_btn_cancel = _make_btn(GameState.t("online_close_room"), Color("#475569"), false, 16)
	_btn_cancel.custom_minimum_size = Vector2(120.0 if NetManager.can_web_share() else 140.0, 48.0)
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

	_build_keypad_overlay()

	if is_he and _code_input != null:
		_code_input.placeholder_text = "K7M4"


func _build_keypad_overlay() -> void:
	_keypad_overlay = ColorRect.new()
	_keypad_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_keypad_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_keypad_overlay.color = Color(0.012, 0.036, 0.088, 0.86)
	_keypad_overlay.visible = false
	_keypad_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_keypad_overlay.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			_close_keypad()
	)
	add_child(_keypad_overlay)

	_keypad_inner = Control.new()
	_keypad_inner.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_keypad_inner.size = Vector2(1280.0, 720.0)
	_keypad_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keypad_overlay.add_child(_keypad_inner)

	var card := PanelContainer.new()
	card.position = Vector2(320.0, 152.0)
	card.size = Vector2(640.0, 444.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 20, Color(0.016, 0.058, 0.135, 0.98)))
	_keypad_inner.add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	var title := Label.new()
	title.text = GameState.t("online_keypad_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 22, true)
	title.add_theme_color_override("font_color", Color("#fef08a"))
	v.add_child(title)

	var slots_row := HBoxContainer.new()
	slots_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_row.add_theme_constant_override("separation", 14)
	v.add_child(slots_row)

	_keypad_slot_panels.clear()
	_keypad_slot_labels.clear()
	for _i in range(4):
		var sp := PanelContainer.new()
		sp.custom_minimum_size = Vector2(66.0, 58.0)
		sp.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#334155"), 12, 4, Color(0.008, 0.028, 0.070, 0.98)))
		var sl := Label.new()
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.text_direction = Control.TEXT_DIRECTION_LTR
		GameState.apply_font(sl, 32, true)
		sl.add_theme_color_override("font_color", Color("#fef08a"))
		sp.add_child(sl)
		slots_row.add_child(sp)
		_keypad_slot_panels.append(sp)
		_keypad_slot_labels.append(sl)

	var grid := GridContainer.new()
	grid.layout_direction = Control.LAYOUT_DIRECTION_LTR
	grid.columns = 8
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)

	var key_rows: Array[String] = [
		"23456789",
		"ABCDEFGH",
		"JKLMNPQR",
		"STUVWXYZ",
	]
	for row_s in key_rows:
		for k_i in range(row_s.length()):
			var ch: String = row_s.substr(k_i, 1)
			var is_num: bool = (ch >= "0" and ch <= "9")
			var kb := _make_btn(ch, Color("#0e7490") if is_num else Color("#1e3a5f"), false, 20)
			kb.custom_minimum_size = Vector2(58.0, 46.0)
			kb.pressed.connect(func():
				_keypad_append(ch)
			)
			grid.add_child(kb)

	var act_row := HBoxContainer.new()
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(act_row)
	v.add_child(act_row)

	var del_btn := _make_btn(GameState.t("online_key_del"), Color("#b45309"), false, 16)
	del_btn.custom_minimum_size = Vector2(110.0, 46.0)
	del_btn.pressed.connect(_keypad_backspace)
	act_row.add_child(del_btn)

	var clr_btn := _make_btn(GameState.t("online_key_clear"), Color("#475569"), false, 16)
	clr_btn.custom_minimum_size = Vector2(110.0, 46.0)
	clr_btn.pressed.connect(_keypad_clear)
	act_row.add_child(clr_btn)

	_keypad_submit_btn = _make_btn(GameState.t("online_join_btn"), Color("#059669"), true, 17)
	_keypad_submit_btn.custom_minimum_size = Vector2(160.0, 46.0)
	_keypad_submit_btn.pressed.connect(_keypad_submit)
	act_row.add_child(_keypad_submit_btn)

	var close_btn := _make_btn(GameState.t("back"), Color("#334155"), false, 16)
	close_btn.custom_minimum_size = Vector2(106.0, 46.0)
	close_btn.pressed.connect(_close_keypad)
	act_row.add_child(close_btn)


func _open_keypad() -> void:
	if _keypad_overlay == null:
		return
	if _code_input != null and _code_input.has_focus():
		_code_input.release_focus()
	_keypad_overlay.visible = true
	_refresh_keypad_view()


func _close_keypad() -> void:
	if _keypad_overlay != null:
		_keypad_overlay.visible = false


func _keypad_append(ch: String) -> void:
	if _code_input == null:
		return
	var cur: String = NetManager.extract_room_code(_code_input.text)
	if cur.length() >= 4:
		return
	var clean_ch: String = NetManager.extract_room_code(ch)
	if clean_ch == "":
		return
	_code_input.text = (cur + clean_ch.substr(0, 1)).substr(0, 4)
	_code_input.caret_column = _code_input.text.length()
	SfxPlayer.play("ui_move", 0.05, -7.0)
	_refresh_keypad_view()


func _keypad_backspace() -> void:
	if _code_input == null:
		return
	var cur: String = NetManager.extract_room_code(_code_input.text)
	if cur.length() > 0:
		_code_input.text = cur.substr(0, cur.length() - 1)
		_code_input.caret_column = _code_input.text.length()
		SfxPlayer.play("ui_move", 0.04, -8.0)
		_refresh_keypad_view()


func _keypad_clear() -> void:
	if _code_input == null:
		return
	_code_input.text = ""
	_code_input.caret_column = 0
	SfxPlayer.play("ui_move", 0.04, -8.0)
	_refresh_keypad_view()


func _keypad_submit() -> void:
	_close_keypad()
	if NetManager.state == NetManager.State.CONNECTED:
		_on_join_pressed()
	else:
		SfxPlayer.play("ui_confirm", 0.04, -6.0)


func _refresh_keypad_view() -> void:
	if _keypad_slot_labels.is_empty():
		return
	var cur: String = NetManager.extract_room_code(_code_input.text) if _code_input != null else ""
	for i in range(4):
		var sl: Label = _keypad_slot_labels[i]
		var sp: PanelContainer = _keypad_slot_panels[i]
		if i < cur.length():
			sl.text = cur.substr(i, 1)
			sp.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 12, 4, Color(0.014, 0.050, 0.120, 0.98)))
		elif i == cur.length():
			sl.text = "_"
			sp.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#fbbf24"), 12, 4, Color(0.022, 0.055, 0.110, 0.98)))
		else:
			sl.text = ""
			sp.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#334155"), 12, 4, Color(0.008, 0.028, 0.070, 0.98)))
	if _keypad_submit_btn != null:
		var ready: bool = (NetManager.state == NetManager.State.CONNECTED)
		_keypad_submit_btn.text = GameState.t("online_join_btn") if ready else GameState.t("online_key_done")
		_keypad_submit_btn.disabled = ready and cur.length() != 4


func _input(event: InputEvent) -> void:
	if _keypad_overlay != null and _keypad_overlay.visible:
		if event is InputEventKey:
			var ke: InputEventKey = event
			if ke.pressed and not ke.echo:
				if ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE:
					_close_keypad()
					get_viewport().set_input_as_handled()
				elif ke.physical_keycode == KEY_BACKSPACE or ke.keycode == KEY_BACKSPACE:
					_keypad_backspace()
					get_viewport().set_input_as_handled()
				elif ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER or ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
					_keypad_submit()
					get_viewport().set_input_as_handled()
				elif ke.unicode >= 48 and ke.unicode <= 122:
					var ch: String = String.chr(ke.unicode).to_upper()
					if ch in NetManager.CODE_ALPHABET:
						_keypad_append(ch)
						get_viewport().set_input_as_handled()
		return
	if Input.is_action_just_pressed("ui_cancel") and (_code_input == null or not _code_input.has_focus()):
		SfxPlayer.play("ui_move", 0.04, -6.0)
		NetManager.disconnect_session()
		back_to_menu.emit()
		get_viewport().set_input_as_handled()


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


func _on_qm_queued(_waiting: int) -> void:
	_qm_elapsed = 0.0
	_set_error("")
	_refresh_view()


func _on_qm_cancelled() -> void:
	_refresh_view()


func _on_qm_matched(_code: String, _slot: int) -> void:
	if _navigated_out:
		return
	_navigated_out = true
	GameState.game_mode = GameState.GameMode.VS_ONLINE
	SfxPlayer.play("round_bell", 0.02, -5.0)
	enter_online_select.emit()


func _refresh_view() -> void:
	var in_room: bool = (NetManager.state == NetManager.State.IN_ROOM and NetManager.room_code != "")
	var in_qm: bool = NetManager.in_quickmatch and not in_room
	var ready: bool = (NetManager.state == NetManager.State.CONNECTED)
	var offline: bool = (NetManager.state == NetManager.State.OFFLINE)
	if (in_room or in_qm) and _keypad_overlay != null:
		_keypad_overlay.visible = false
	if _qm_card != null:
		_qm_card.visible = not in_room and not in_qm
	if _qm_search_card != null:
		_qm_search_card.visible = in_qm
	if _create_card != null:
		_create_card.visible = not in_room and not in_qm
	if _join_card != null:
		_join_card.visible = not in_room and not in_qm
	if _room_card != null:
		_room_card.visible = in_room
	if _btn_qm != null:
		_btn_qm.disabled = not ready
	if _btn_create != null:
		_btn_create.disabled = not ready
	if _btn_join != null:
		_btn_join.disabled = not ready
	if _btn_retry != null:
		_btn_retry.visible = offline
	if _btn_back != null:
		_btn_back.visible = not in_room and not in_qm
	_refresh_keypad_view()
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
	if _keypad_inner != null:
		_keypad_inner.position = lay["pos"]
		_keypad_inner.scale = Vector2(s, s)
		_keypad_inner.size = Vector2(1280.0, 720.0)
	queue_redraw()


func _process(dt: float) -> void:
	anim_t += dt
	if NetManager.in_quickmatch and _qm_timer_lbl != null:
		_qm_elapsed += dt
		var secs: int = int(_qm_elapsed)
		_qm_timer_lbl.text = "%d:%02d" % [secs / 60, secs % 60]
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

	var pill_r := Rect2(440.0, 104.0, 324.0, 34.0) if NetManager.state == NetManager.State.OFFLINE else Rect2(478.0, 104.0, 324.0, 34.0)
	GameState.draw_ocean_card(self, pill_r, Color(0.015, 0.055, 0.130, 0.90), Color(dot_col.r, dot_col.g, dot_col.b, 0.72), 16, 1, 0)
	var pulse_r: float = 5.5 + (1.2 * sin(anim_t * 5.0) if dot_col != Color("#4ade80") else 0.0)
	draw_circle(Vector2(pill_r.position.x + 20.0, pill_r.get_center().y), pulse_r, dot_col)
	if NetManager.state >= NetManager.State.CONNECTED and NetManager.rtt_ms > 0:
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.position.x + 34.0, pill_r.position.y + 23.0), GameState.t("online_status_connected"), HORIZONTAL_ALIGNMENT_LEFT if not GameState.is_rtl() else HORIZONTAL_ALIGNMENT_RIGHT, 178.0, 14, Color("#e0f2fe"))
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.end.x - 96.0, pill_r.position.y + 23.0), GameState.t("online_ping_fmt") % NetManager.rtt_ms, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 13, Color("#4ade80"), TextServer.DIRECTION_LTR)
	else:
		GameState.draw_ui_text(self, f_bold, Vector2(pill_r.position.x + 34.0, pill_r.position.y + 23.0), status_txt, HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x - 46.0, 14, Color("#e0f2fe"))

	if NetManager.state == NetManager.State.WAKING:
		GameState.draw_ui_text(self, f_bold, Vector2(0.0, 161.0), GameState.t("online_status_waking_hint"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 14, Color("#93c5fd"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
