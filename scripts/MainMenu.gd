class_name MainMenu
extends Control
## Arcade title screen featuring live animated showcase fighters, quick-mute control,
## smooth hover/focus polish, difficulty/win mastery Records, and a 3-tab illustrated Guide modal.

signal start_character_select
signal start_online_lobby
signal start_replay
signal start_tutorial

var anim_t: float = 0.0
var _intro_t: float = 0.0
var bg_tex: Texture2D = null
var _roster: Array[Dictionary] = []
var _portraits: Array[Texture2D] = []
var bubbles: Array[Dictionary] = []

var _top_bar: HBoxContainer
var _menu_card: PanelContainer
var _onboard_card: PanelContainer = null
var _btn_arcade: Button
var _btn_online: Button
var _btn_survival: Button
var _btn_ai: Button
var _btn_2p: Button
var _btn_train: Button
var _btn_lang: Button
var _btn_mute: Button
var _btn_records: Button
var _btn_guide: Button
var _btn_settings: Button
var _mode_tip_lbl: Label = null
var _hovered_mode: String = "arcade"
var _rival_pairs: Array = [[0, 5], [6, 7], [1, 2], [3, 4]]
var _rival_idx: int = 0
var _rival_timer: float = 0.0
var _pose_timer: float = 1.6
var _pose_flip: bool = false
var _left_id: int = 0
var _right_id: int = 5

var _showcase_layer: Node2D = null
var _left_fighter: Fighter = null
var _right_fighter: Fighter = null
var _audio_mem_sfx: bool = true
var _audio_mem_mus: bool = true

var _settings_overlay: ColorRect
var _records_overlay: ColorRect
var _guide_overlay: ColorRect
var _settings_panel: PanelContainer
var _records_panel: PanelContainer
var _guide_panel: PanelContainer
var _settings_close_btn: Button
var _records_close_btn: Button
var _records_replay_btn: Button
var _rec_tab_records: Button
var _rec_tab_ach: Button
var _records_tab: int = 0 # 0 = Records & Roster, 1 = Achievements (16)
var _btn_guide_close: Button
var _guide_tab_ctrl: Button
var _guide_tab_ink: Button
var _guide_tab_mech: Button
var _guide_canvas: Control
var _records_canvas: Control
var _pad_label: Label
var _guide_tab: int = 0 # 0 = Controls, 1 = Ink & 8-Arms, 2 = Defense & Arenas

var _initializing: bool = false
var _last_touch_layout: bool = false
var _active_modal: String = "" # "", "settings", "records", "guide"
var _focus_map: Dictionary = {}
var _last_vp: Vector2 = Vector2.ZERO
var _settings_center: CenterContainer
var _records_center: CenterContainer
var _guide_center: CenterContainer


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	_intro_t = 0.0
	bg_tex = GameState.load_texture("res://assets/bg_main_menu.jpg")
	_roster = FighterRoster.get_all()
	_portraits.clear()
	for fdata in _roster:
		_portraits.append(GameState.load_texture(str(fdata.get("portrait", ""))))
	for i in range(20):
		bubbles.append({
			"x": randf_range(20.0, 1260.0),
			"y": randf_range(20.0, 700.0),
			"r": randf_range(2.5, 8.5),
			"spd": randf_range(18.0, 46.0),
			"p": randf_range(0.0, TAU),
		})
	_rebuild_ui("arcade")
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	_sync_viewport_layout()
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.play_bgm("menu_title")
	NetManager.prewarm_server()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)
	if GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.disconnect(_sync_viewport_layout)
	bg_tex = null
	_portraits.clear()


## Scales and centers MainMenu inside safe insets and aligns modal backdrop overlays across wide/4:3 screens.
func _sync_viewport_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	var safe_r: Rect2 = lay["safe_rect"]
	position = lay["pos"]
	scale = Vector2(s, s)
	size = Vector2(1280.0, 720.0)
	for ov in [_settings_overlay, _records_overlay, _guide_overlay]:
		if ov != null:
			ov.set_anchors_preset(Control.PRESET_TOP_LEFT)
			ov.position = -position / s
			ov.size = vp / s
	for ctr in [_settings_center, _records_center, _guide_center]:
		if ctr != null:
			ctr.set_anchors_preset(Control.PRESET_TOP_LEFT)
			ctr.position = safe_r.position / s
			ctr.size = safe_r.size / s


## Rebuilds top bar, mode buttons, and Settings/Records/Guide modals cleanly (used on init and language switches).
func _rebuild_ui(focus_key: String = "arcade", reopen_modal: String = "") -> void:
	_initializing = true
	_focus_map.clear()
	_left_fighter = null
	_right_fighter = null
	_showcase_layer = null
	_last_touch_layout = GameState.is_touch_active()
	for c in get_children():
		c.queue_free()

	var is_he: bool = GameState.is_rtl()
	var is_touch_menu: bool = _last_touch_layout

	# 0. Live Animated Title Fighters (Hero Stage Half on Desktop, flanking on Mobile)
	_showcase_layer = Node2D.new()
	add_child(_showcase_layer)
	_left_id = clampi(int(_rival_pairs[_rival_idx][0]), 0, maxi(_roster.size() - 1, 0))
	_right_id = clampi(int(_rival_pairs[_rival_idx][1]), 0, maxi(_roster.size() - 1, 0))
	var p_scale: float = 0.84 if is_touch_menu else 1.12
	var hero_cx: float = 640.0 if is_touch_menu else (400.0 if is_he else 880.0)
	var lx_pos: float = 168.0 if is_touch_menu else (hero_cx - 175.0)
	var rx_pos: float = 1112.0 if is_touch_menu else (hero_cx + 175.0)
	var fy_pos: float = 578.0 if is_touch_menu else 556.0
	_left_fighter = Fighter.new()
	_left_fighter.position = Vector2(lx_pos, fy_pos)
	_left_fighter.scale = Vector2(p_scale, p_scale)
	_showcase_layer.add_child(_left_fighter)
	_left_fighter.setup_preview(_left_id, 1, 2 if (GameState.golden_unlocked and _left_id == GameState.p1_fighter_id) else 0, false)

	_right_fighter = Fighter.new()
	_right_fighter.position = Vector2(rx_pos, fy_pos)
	_right_fighter.scale = Vector2(p_scale, p_scale)
	_showcase_layer.add_child(_right_fighter)
	_right_fighter.setup_preview(_right_id, -1, 0, false)

	# 1. Clean Top Utility Bar (Globe Language Switcher + Quick Mute + Records + Guide + Settings)
	var tb_touch: bool = _last_touch_layout
	var tb_h: float = 82.0 if tb_touch else 46.0
	var tb_fsz: int = 20 if tb_touch else 16
	_top_bar = HBoxContainer.new()
	_top_bar.position = Vector2(24.0 if tb_touch else 28.0, 10.0 if tb_touch else 20.0)
	_top_bar.size = Vector2(1232.0 if tb_touch else 1224.0, tb_h)
	_top_bar.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(_top_bar)
	add_child(_top_bar)

	var target_lang_dir: int = Control.TEXT_DIRECTION_RTL if GameState.language == "en" else Control.TEXT_DIRECTION_LTR
	_btn_lang = _make_icon_btn(GameState.t("lang_toggle"), "globe", Color("#0369a1"), 192.0 if tb_touch else 162.0, tb_h, 20 if tb_touch else 17, false, target_lang_dir, target_lang_dir == Control.TEXT_DIRECTION_RTL)
	_btn_lang.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.language = "he" if GameState.language == "en" else "en"
		GameState.sync_web_language()
		GameState.save_progress()
		_rebuild_ui("lang", _active_modal)
	)
	_top_bar.add_child(_btn_lang)
	_focus_map["lang"] = _btn_lang

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(top_spacer)

	_btn_records = _make_icon_btn(GameState.t("records_btn"), "trophy", Color("#0f3b5f"), 196.0 if tb_touch else 156.0, tb_h, tb_fsz, false, -1, is_he)
	_btn_records.pressed.connect(func(): _open_modal("records"))
	_top_bar.add_child(_btn_records)
	_focus_map["records"] = _btn_records

	_btn_guide = _make_icon_btn(GameState.t("guide_btn"), "help", Color("#0f766e"), 182.0 if tb_touch else 146.0, tb_h, tb_fsz, false, -1, is_he)
	_btn_guide.pressed.connect(func(): _open_modal("guide"))
	_top_bar.add_child(_btn_guide)
	_focus_map["guide"] = _btn_guide

	_btn_settings = _make_icon_btn(GameState.t("settings_btn"), "gear", Color("#1e3a5f"), 198.0 if tb_touch else 158.0, tb_h, tb_fsz, false, -1, is_he)
	_btn_settings.pressed.connect(func(): _open_modal("settings"))
	_top_bar.add_child(_btn_settings)
	_focus_map["settings"] = _btn_settings

	var any_audio: bool = GameState.sound_enabled or GameState.music_enabled
	_btn_mute = _make_icon_btn("", "sound_on" if any_audio else "sound_off", Color("#0f3b5f") if any_audio else Color("#475569"), 84.0 if tb_touch else 52.0, tb_h, tb_fsz, false, -1, false, true)
	_btn_mute.pressed.connect(func():
		var now_any: bool = GameState.sound_enabled or GameState.music_enabled
		if now_any:
			_audio_mem_sfx = GameState.sound_enabled
			_audio_mem_mus = GameState.music_enabled
			GameState.sound_enabled = false
			GameState.music_enabled = false
		else:
			GameState.sound_enabled = _audio_mem_sfx if (_audio_mem_sfx or _audio_mem_mus) else true
			GameState.music_enabled = _audio_mem_mus if (_audio_mem_sfx or _audio_mem_mus) else true
		SfxPlayer.refresh_bgm_mute()
		if GameState.sound_enabled:
			SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("mute", _active_modal)
	)
	_top_bar.add_child(_btn_mute)
	_focus_map["mute"] = _btn_mute

	# 2. Asymmetric Fighting-Game Mode Column on Desktop (Centered 2x2 Grid on Mobile Touch)
	var show_2p: bool = not _last_touch_layout
	var card_w: float = 680.0 if is_touch_menu else 420.0
	var card_x: float = ((1280.0 - card_w) * 0.5) if is_touch_menu else (812.0 if is_he else 48.0)
	var card_y: float = 204.0 if is_touch_menu else 118.0
	_menu_card = PanelContainer.new()
	_menu_card.position = Vector2(card_x, card_y)
	_menu_card.custom_minimum_size = Vector2(card_w, 0.0)
	_menu_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color("#38bdf8"), 24, 18 if not is_touch_menu else 20, Color(0.018, 0.064, 0.145, 0.88))
	)
	if _intro_t < 1.0:
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		_menu_card.modulate.a = ease_i
		_menu_card.position.y = card_y + (1.0 - ease_i) * 16.0
	add_child(_menu_card)

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 12 if is_touch_menu else 9)
	_menu_card.add_child(center)

	var prim_h: float = 84.0 if is_touch_menu else 54.0
	var sec_h: float = 82.0 if is_touch_menu else 46.0
	var trn_h: float = 82.0 if is_touch_menu else 48.0
	var sec_fsz: int = 21 if is_touch_menu else 18

	_btn_arcade = _make_icon_btn(GameState.t("play_arcade"), "crown", Color("#d97706"), 0.0, prim_h, 24 if is_touch_menu else 21, true, -1, is_he)
	_btn_arcade.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.ARCADE
		start_character_select.emit()
	)
	_bind_mode_tip(_btn_arcade, "arcade")
	center.add_child(_btn_arcade)
	_focus_map["arcade"] = _btn_arcade

	_btn_online = _make_icon_btn(GameState.t("play_online"), "globe", Color("#0891b2"), 0.0, sec_h, sec_fsz, false, -1, is_he)
	_btn_online.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_ONLINE
		start_online_lobby.emit()
	)
	_bind_mode_tip(_btn_online, "online")
	_focus_map["online"] = _btn_online

	_btn_survival = _make_icon_btn(GameState.t("play_survival"), "power", Color("#0f766e"), 0.0, sec_h, sec_fsz, false, -1, is_he)
	_btn_survival.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.SURVIVAL
		start_character_select.emit()
	)
	_bind_mode_tip(_btn_survival, "survival")
	_focus_map["survival"] = _btn_survival

	_btn_ai = _make_icon_btn(GameState.t("play_ai"), "sword", Color("#0ea5e9"), 0.0, sec_h, sec_fsz, false, -1, is_he)
	_btn_ai.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_AI
		start_character_select.emit()
	)
	_bind_mode_tip(_btn_ai, "ai")
	_focus_map["ai"] = _btn_ai

	_btn_2p = _make_icon_btn(GameState.t("play_2p"), "players", Color("#f43f5e"), 0.0, sec_h, sec_fsz, false, -1, is_he)
	_btn_2p.visible = show_2p
	_btn_2p.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_PLAYER
		start_character_select.emit()
	)
	_bind_mode_tip(_btn_2p, "2p")
	_focus_map["2p"] = _btn_2p

	_btn_train = _make_icon_btn(GameState.t("play_training"), "target", Color("#8b5cf6"), 0.0, trn_h, 21 if is_touch_menu else 19, false, -1, is_he)
	_btn_train.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.TRAINING
		start_character_select.emit()
	)
	_bind_mode_tip(_btn_train, "training")
	_focus_map["training"] = _btn_train

	if is_touch_menu:
		# 2x2 ergonomic mobile touch grid (>= 82px logical -> >= 45px physical CSS at 852x393)
		var row1 := HBoxContainer.new()
		row1.add_theme_constant_override("separation", 12)
		GameState.apply_row_dir(row1)
		_btn_online.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btn_survival.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row1.add_child(_btn_online)
		row1.add_child(_btn_survival)
		center.add_child(row1)

		var row2 := HBoxContainer.new()
		row2.add_theme_constant_override("separation", 12)
		GameState.apply_row_dir(row2)
		_btn_ai.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btn_train.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(_btn_ai)
		row2.add_child(_btn_train)
		center.add_child(row2)
		center.add_child(_btn_2p)
	else:
		center.add_child(_btn_online)
		center.add_child(_btn_survival)
		center.add_child(_btn_ai)
		center.add_child(_btn_2p)
		center.add_child(_btn_train)
		var tip_card := PanelContainer.new()
		tip_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color(0.22, 0.74, 0.97, 0.35), 10, 10, Color(0.008, 0.032, 0.075, 0.86)))
		center.add_child(tip_card)
		_mode_tip_lbl = Label.new()
		_mode_tip_lbl.custom_minimum_size = Vector2(360.0, 42.0)
		_mode_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mode_tip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		GameState.apply_font(_mode_tip_lbl, 13, false)
		GameState.apply_body_align(_mode_tip_lbl)
		_mode_tip_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
		tip_card.add_child(_mode_tip_lbl)
		_update_mode_tip(_hovered_mode)

	# First-time non-blocking onboarding strip docked cleanly at bottom of screen
	_onboard_card = PanelContainer.new()
	if is_touch_menu:
		_onboard_card.position = Vector2(90.0, 588.0)
		_onboard_card.custom_minimum_size = Vector2(1100.0, 106.0)
		_onboard_card.size = Vector2(1100.0, 106.0)
	else:
		_onboard_card.position = Vector2(140.0, 636.0)
		_onboard_card.custom_minimum_size = Vector2(1000.0, 54.0)
		_onboard_card.size = Vector2(1000.0, 54.0)
	_onboard_card.visible = not GameState.onboarding_seen
	_onboard_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#fbbf24"), 14, 10 if is_touch_menu else 8, Color(0.014, 0.050, 0.120, 0.92)))
	add_child(_onboard_card)

	var ob_row := HBoxContainer.new()
	ob_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ob_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(ob_row)
	_onboard_card.add_child(ob_row)

	var ob_lbl := Label.new()
	ob_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ob_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ob_lbl.text = GameState.t("onboard_bar_touch" if is_touch_menu else "onboard_bar")
	GameState.apply_font(ob_lbl, 17 if is_touch_menu else 14, true)
	GameState.apply_body_align(ob_lbl)
	ob_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	ob_row.add_child(ob_lbl)

	var ob_btn_h: float = 80.0 if is_touch_menu else 36.0
	var ob_btn_fsz: int = 18 if is_touch_menu else 13

	var ob_tut := Button.new()
	ob_tut.text = GameState.t("onboard_tut_btn")
	ob_tut.focus_mode = Control.FOCUS_NONE
	ob_tut.custom_minimum_size = Vector2(174.0 if is_touch_menu else 130.0, ob_btn_h)
	GameState.apply_font(ob_tut, ob_btn_fsz, true)
	GameState.style_ocean_button(ob_tut, Color("#059669"), 10, true, Color("#fef9c3"), 12, 4)
	ob_tut.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.onboarding_seen = true
		GameState.save_progress()
		if _onboard_card != null:
			_onboard_card.visible = false
		start_tutorial.emit()
	)
	ob_row.add_child(ob_tut)

	var ob_guide := Button.new()
	ob_guide.text = GameState.t("onboard_guide_btn")
	ob_guide.focus_mode = Control.FOCUS_NONE
	ob_guide.custom_minimum_size = Vector2(160.0 if is_touch_menu else 118.0, ob_btn_h)
	GameState.apply_font(ob_guide, ob_btn_fsz, true)
	GameState.style_ocean_button(ob_guide, Color("#0284c7"), 10, true, Color("#f0f9ff"), 10, 4)
	ob_guide.pressed.connect(func():
		GameState.onboarding_seen = true
		GameState.save_progress()
		if _onboard_card != null:
			_onboard_card.visible = false
		_guide_tab = 0
		_set_modal_visible("guide")
	)
	ob_row.add_child(ob_guide)

	var ob_ok := Button.new()
	ob_ok.text = GameState.t("onboard_dismiss")
	ob_ok.focus_mode = Control.FOCUS_NONE
	ob_ok.custom_minimum_size = Vector2(118.0 if is_touch_menu else 88.0, ob_btn_h)
	GameState.apply_font(ob_ok, ob_btn_fsz, true)
	GameState.style_ocean_button(ob_ok, Color("#475569"), 10, false, Color("#f0f9ff"), 10, 4)
	ob_ok.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.onboarding_seen = true
		GameState.save_progress()
		if _onboard_card != null:
			_onboard_card.visible = false
	)
	ob_row.add_child(ob_ok)

	_build_settings_modal()
	_build_records_modal()
	_build_guide_modal()
	_sync_viewport_layout()

	if reopen_modal != "":
		_set_modal_visible(reopen_modal)
		if focus_key != "" and _focus_map.has(focus_key):
			var mb: Button = _focus_map[focus_key]
			if mb != null and mb.visible:
				mb.grab_focus()
	else:
		var target_btn: Button = _focus_map.get(focus_key, _btn_arcade)
		if target_btn != null and target_btn.visible:
			target_btn.grab_focus()
		elif _btn_arcade != null:
			_btn_arcade.grab_focus()
	_initializing = false


func _open_modal(which: String) -> void:
	SfxPlayer.play("ui_move", 0.04, -6.0)
	_set_modal_visible(which)


## Disables background menu focus traversal while a modal overlay is open so keyboard/gamepad focus stays trapped.
func _set_bg_focus_enabled(enabled: bool) -> void:
	var fm: Control.FocusMode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for b in [_btn_lang, _btn_mute, _btn_records, _btn_guide, _btn_settings, _btn_arcade, _btn_online, _btn_survival, _btn_ai, _btn_2p, _btn_train]:
		if b != null:
			b.focus_mode = fm


## Shows the named modal ("settings", "records", "guide"), traps focus, and moves focus onto its close button.
func _set_modal_visible(which: String) -> void:
	_active_modal = which
	_set_bg_focus_enabled(which == "")
	if _onboard_card != null:
		_onboard_card.visible = (which == "" and not GameState.onboarding_seen)
	if _settings_overlay != null:
		_settings_overlay.visible = (which == "settings")
	if _records_overlay != null:
		_records_overlay.visible = (which == "records")
		if _records_canvas != null and _records_overlay.visible:
			_records_canvas.queue_redraw()
	if _guide_overlay != null:
		_guide_overlay.visible = (which == "guide")
		if _guide_canvas != null and _guide_overlay.visible:
			_guide_canvas.queue_redraw()
	SfxPlayer.set_music_muffled(which != "")
	if which == "settings":
		_update_pad_label()
		if _settings_close_btn != null:
			_settings_close_btn.grab_focus()
	elif which == "records":
		if _records_replay_btn != null:
			_records_replay_btn.visible = ReplaySystem.has_replay()
			_records_replay_btn.text = GameState.t("watch_last_replay")
		if _records_close_btn != null:
			_records_close_btn.grab_focus()
	elif which == "guide" and _btn_guide_close != null:
		_btn_guide_close.grab_focus()


## Closes the active modal overlay and restores focus to the triggering top-bar button.
func _close_modal() -> void:
	var prev: String = _active_modal
	SfxPlayer.play("ui_move", 0.04, -6.0)
	_set_modal_visible("")
	var ret_btn: Button = _focus_map.get(prev, _btn_arcade)
	if ret_btn != null and ret_btn.visible:
		ret_btn.grab_focus()


func _bind_backdrop_close(ov: ColorRect, panel: PanelContainer) -> void:
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	ov.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if panel == null or not panel.get_global_rect().has_point(ev.global_position):
				_close_modal()
	)


## Builds the Settings modal (audio toggles, AI difficulty, touch mode, match pace, rounds to win, fullscreen).
func _build_settings_modal() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_settings_overlay.color = Color(0.01, 0.04, 0.10, 0.86)
	_settings_overlay.visible = false
	add_child(_settings_overlay)

	var center := CenterContainer.new()
	_settings_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	_settings_panel = panel
	panel.custom_minimum_size = Vector2(680.0, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 20))
	center.add_child(panel)
	_bind_backdrop_close(_settings_overlay, _settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = GameState.t("settings_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 28, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = Color(1.0, 0.82, 0.40, 0.42)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(div)

	# Difficulty Row
	var diff_row := HBoxContainer.new()
	diff_row.alignment = BoxContainer.ALIGNMENT_CENTER
	diff_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(diff_row)
	vbox.add_child(diff_row)

	var d_lbl := Label.new()
	d_lbl.text = GameState.t("diff_label")
	d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(d_lbl, 18, true)
	d_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	diff_row.add_child(d_lbl)

	for item in [
		[GameState.AIDifficulty.EASY, GameState.t("diff_easy"), "diff_0"],
		[GameState.AIDifficulty.MEDIUM, GameState.t("diff_medium"), "diff_1"],
		[GameState.AIDifficulty.HARD, GameState.t("diff_hard"), "diff_2"],
	]:
		var d_val: int = int(item[0])
		var d_key: String = str(item[2])
		var active: bool = (GameState.ai_difficulty == d_val)
		var b := _make_menu_btn(str(item[1]), Color("#d97706") if active else Color("#334155"), 40.0, active, 16)
		b.custom_minimum_size = Vector2(126.0, 40.0)
		b.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.05, -6.0)
			GameState.ai_difficulty = d_val
			GameState.save_progress()
			_rebuild_ui(d_key, "settings")
		)
		diff_row.add_child(b)
		_focus_map[d_key] = b

	# Match Pace Row
	var pace_row := HBoxContainer.new()
	pace_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pace_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(pace_row)
	vbox.add_child(pace_row)

	var p_lbl := Label.new()
	p_lbl.text = GameState.t("match_length_label")
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(p_lbl, 17, true)
	p_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	pace_row.add_child(p_lbl)

	for p_item in [
		[GameState.MatchLength.QUICK, GameState.t("pace_quick"), "pace_0"],
		[GameState.MatchLength.STANDARD, GameState.t("pace_standard"), "pace_1"],
		[GameState.MatchLength.LONG, GameState.t("pace_long"), "pace_2"],
	]:
		var p_val: int = int(p_item[0])
		var p_key: String = str(p_item[2])
		var p_act: bool = (GameState.match_length == p_val)
		var pb := _make_menu_btn(str(p_item[1]), Color("#0ea5e9") if p_act else Color("#334155"), 40.0, p_act, 16)
		pb.custom_minimum_size = Vector2(126.0, 40.0)
		pb.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.05, -6.0)
			GameState.match_length = p_val
			GameState.save_progress()
			_rebuild_ui(p_key, "settings")
		)
		pace_row.add_child(pb)
		_focus_map[p_key] = pb

	# Graphics Quality Row (Auto / High / Balanced / Fast)
	var gfx_row := HBoxContainer.new()
	gfx_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gfx_row.add_theme_constant_override("separation", 8)
	GameState.apply_row_dir(gfx_row)
	vbox.add_child(gfx_row)

	var g_lbl := Label.new()
	g_lbl.text = GameState.t("gfx_label")
	g_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(g_lbl, 16, true)
	g_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	gfx_row.add_child(g_lbl)

	for g_item in [
		[GameState.GraphicsQuality.AUTO, GameState.t("gfx_auto"), "gfx_0"],
		[GameState.GraphicsQuality.HIGH, GameState.t("gfx_high"), "gfx_1"],
		[GameState.GraphicsQuality.MEDIUM, GameState.t("gfx_med"), "gfx_2"],
		[GameState.GraphicsQuality.LOW, GameState.t("gfx_low"), "gfx_3"],
	]:
		var g_val: int = int(g_item[0])
		var g_key: String = str(g_item[2])
		var g_act: bool = (GameState.graphics_quality == g_val)
		var gb := _make_menu_btn(str(g_item[1]), Color("#0ea5e9") if g_act else Color("#334155"), 36.0, g_act, 14)
		gb.custom_minimum_size = Vector2(104.0, 36.0)
		gb.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.05, -6.0)
			GameState.set_graphics_quality(g_val)
			_rebuild_ui(g_key, "settings")
		)
		gfx_row.add_child(gb)
		_focus_map[g_key] = gb

	# Audio Volume Sliders (Music & SFX)
	var mus_row := HBoxContainer.new()
	mus_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mus_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(mus_row)
	vbox.add_child(mus_row)

	var mus_on_init: bool = GameState.music_enabled and GameState.music_volume > 0.001
	var btn_mus := _make_menu_btn(GameState.t("vol_music"), Color("#0284c7") if mus_on_init else Color("#475569"), 36.0, false, 15)
	btn_mus.custom_minimum_size = Vector2(134.0, 36.0)
	var mus_slider := HSlider.new()
	mus_slider.min_value = 0.0
	mus_slider.max_value = 100.0
	mus_slider.step = 5.0
	mus_slider.value = roundf(GameState.music_volume * 100.0) if GameState.music_enabled else 0.0
	mus_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mus_slider.custom_minimum_size = Vector2(220.0, 30.0)
	GameState.style_ocean_slider(mus_slider, Color("#38bdf8"))
	var mus_pct := Label.new()
	mus_pct.custom_minimum_size = Vector2(56.0, 30.0)
	mus_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mus_pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(mus_pct, 15, true)
	mus_pct.add_theme_color_override("font_color", Color("#bae6fd"))
	mus_pct.text = ("%d%%" % int(roundf(GameState.music_volume * 100.0))) if mus_on_init else GameState.t("vol_off")
	btn_mus.pressed.connect(func():
		GameState.music_enabled = not GameState.music_enabled
		if GameState.music_enabled and GameState.music_volume <= 0.001:
			GameState.music_volume = 0.80
		var on_now: bool = GameState.music_enabled and GameState.music_volume > 0.001
		mus_slider.set_value_no_signal(roundf(GameState.music_volume * 100.0) if on_now else 0.0)
		mus_pct.text = ("%d%%" % int(roundf(GameState.music_volume * 100.0))) if on_now else GameState.t("vol_off")
		GameState.style_ocean_button(btn_mus, Color("#0284c7") if on_now else Color("#475569"), 10, false, Color("#f0f9ff"), 10, 4)
		SfxPlayer.refresh_audio_levels()
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
	)
	mus_slider.value_changed.connect(func(v: float):
		GameState.music_volume = clampf(v / 100.0, 0.0, 1.0)
		GameState.music_enabled = (v > 0.5)
		var on_now: bool = GameState.music_enabled and GameState.music_volume > 0.001
		mus_pct.text = ("%d%%" % int(roundf(v))) if on_now else GameState.t("vol_off")
		GameState.style_ocean_button(btn_mus, Color("#0284c7") if on_now else Color("#475569"), 10, false, Color("#f0f9ff"), 10, 4)
		SfxPlayer.refresh_audio_levels()
	)
	mus_slider.drag_ended.connect(func(_changed: bool):
		GameState.save_progress()
	)
	mus_row.add_child(btn_mus)
	mus_row.add_child(mus_slider)
	mus_row.add_child(mus_pct)
	_focus_map["music"] = btn_mus

	var sfx_row := HBoxContainer.new()
	sfx_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sfx_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(sfx_row)
	vbox.add_child(sfx_row)

	var sfx_on_init: bool = GameState.sound_enabled and GameState.sound_volume > 0.001
	var btn_snd := _make_menu_btn(GameState.t("vol_sfx"), Color("#0284c7") if sfx_on_init else Color("#475569"), 36.0, false, 15)
	btn_snd.custom_minimum_size = Vector2(134.0, 36.0)
	var sfx_slider := HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 100.0
	sfx_slider.step = 5.0
	sfx_slider.value = roundf(GameState.sound_volume * 100.0) if GameState.sound_enabled else 0.0
	sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_slider.custom_minimum_size = Vector2(220.0, 30.0)
	GameState.style_ocean_slider(sfx_slider, Color("#fbbf24"))
	var sfx_pct := Label.new()
	sfx_pct.custom_minimum_size = Vector2(56.0, 30.0)
	sfx_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sfx_pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(sfx_pct, 15, true)
	sfx_pct.add_theme_color_override("font_color", Color("#fde68a"))
	sfx_pct.text = ("%d%%" % int(roundf(GameState.sound_volume * 100.0))) if sfx_on_init else GameState.t("vol_off")
	btn_snd.pressed.connect(func():
		GameState.sound_enabled = not GameState.sound_enabled
		if GameState.sound_enabled and GameState.sound_volume <= 0.001:
			GameState.sound_volume = 0.80
		var on_now: bool = GameState.sound_enabled and GameState.sound_volume > 0.001
		sfx_slider.set_value_no_signal(roundf(GameState.sound_volume * 100.0) if on_now else 0.0)
		sfx_pct.text = ("%d%%" % int(roundf(GameState.sound_volume * 100.0))) if on_now else GameState.t("vol_off")
		GameState.style_ocean_button(btn_snd, Color("#0284c7") if on_now else Color("#475569"), 10, false, Color("#f0f9ff"), 10, 4)
		SfxPlayer.refresh_audio_levels()
		if on_now:
			SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
	)
	sfx_slider.value_changed.connect(func(v: float):
		GameState.sound_volume = clampf(v / 100.0, 0.0, 1.0)
		GameState.sound_enabled = (v > 0.5)
		var on_now: bool = GameState.sound_enabled and GameState.sound_volume > 0.001
		sfx_pct.text = ("%d%%" % int(roundf(v))) if on_now else GameState.t("vol_off")
		GameState.style_ocean_button(btn_snd, Color("#0284c7") if on_now else Color("#475569"), 10, false, Color("#f0f9ff"), 10, 4)
		SfxPlayer.refresh_audio_levels()
	)
	sfx_slider.drag_ended.connect(func(_changed: bool):
		GameState.save_progress()
		if GameState.sound_enabled and GameState.sound_volume > 0.001:
			SfxPlayer.play("ui_move", 0.04, -6.0)
	)
	sfx_row.add_child(btn_snd)
	sfx_row.add_child(sfx_slider)
	sfx_row.add_child(sfx_pct)
	_focus_map["sound"] = btn_snd

	# Controls & Screen Row
	var ctrl_row := HBoxContainer.new()
	ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(ctrl_row)
	vbox.add_child(ctrl_row)

	var t_keys: Array[String] = ["touch_auto", "touch_on", "touch_off"]
	var t_col := Color("#0284c7") if GameState.touch_mode == GameState.TouchMode.ON else Color("#475569")
	var btn_touch := _make_menu_btn(GameState.t(t_keys[clampi(GameState.touch_mode, 0, 2)]), t_col, 40.0, false, 15)
	btn_touch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_touch.pressed.connect(func():
		GameState.touch_mode = (GameState.touch_mode + 1) % 3
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("touch", "settings")
	)
	ctrl_row.add_child(btn_touch)
	_focus_map["touch"] = btn_touch

	var r_lbl: String = GameState.t("rounds_bo5") if GameState.rounds_to_win >= 3 else GameState.t("rounds_bo3")
	var r_col := Color("#0284c7") if GameState.rounds_to_win >= 3 else Color("#334155")
	var btn_rounds := _make_menu_btn(r_lbl, r_col, 40.0, false, 15)
	btn_rounds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rounds.pressed.connect(func():
		GameState.rounds_to_win = 3 if GameState.rounds_to_win == 2 else 2
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("rounds", "settings")
	)
	ctrl_row.add_child(btn_rounds)
	_focus_map["rounds"] = btn_rounds

	var fs_lbl: String = GameState.t("fullscreen_btn_touch") if GameState.is_touch_active() else GameState.t("fullscreen_btn")
	var btn_fs := _make_menu_btn(fs_lbl, Color("#334155"), 40.0, false, 15)
	btn_fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fs.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.toggle_fullscreen()
	)
	ctrl_row.add_child(btn_fs)
	_focus_map["fullscreen"] = btn_fs

	var dlg_lbl: String = GameState.t("skip_dialogues_on" if GameState.arcade_skip_dialogues else "skip_dialogues_off")
	var dlg_col := Color("#0284c7") if GameState.arcade_skip_dialogues else Color("#334155")
	var btn_dlg := _make_menu_btn(dlg_lbl, dlg_col, 40.0, false, 14)
	btn_dlg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_dlg.pressed.connect(func():
		GameState.arcade_skip_dialogues = not GameState.arcade_skip_dialogues
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("skip_dlg", "settings")
	)
	ctrl_row.add_child(btn_dlg)
	_focus_map["skip_dlg"] = btn_dlg

	# Controller status pill inside Settings modal
	var pad_card := PanelContainer.new()
	pad_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color(0.22, 0.74, 0.97, 0.35), 14, 12, Color(0.015, 0.05, 0.11, 0.78))
	)
	vbox.add_child(pad_card)

	_pad_label = Label.new()
	_pad_label.custom_minimum_size = Vector2(580.0, 0.0)
	_pad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(_pad_label, 15, false)
	_pad_label.add_theme_color_override("font_color", Color("#bae6fd"))
	pad_card.add_child(_pad_label)
	_update_pad_label()

	_settings_close_btn = _make_menu_btn(GameState.t("close"), Color("#059669"), 44.0, true, 17)
	_settings_close_btn.custom_minimum_size = Vector2(230.0, 44.0)
	_settings_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_settings_close_btn.pressed.connect(_close_modal)
	vbox.add_child(_settings_close_btn)


## Builds the Visual Records modal (combo/streak/score stats, per-fighter Arcade medals, and Watch Last Match replay).
func _build_records_modal() -> void:
	_records_overlay = ColorRect.new()
	_records_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_records_overlay.color = Color(0.01, 0.04, 0.10, 0.86)
	_records_overlay.visible = false
	add_child(_records_overlay)

	var center := CenterContainer.new()
	_records_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_records_overlay.add_child(center)

	var panel := PanelContainer.new()
	_records_panel = panel
	panel.custom_minimum_size = Vector2(880.0, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#ffd166"), 22, 24))
	center.add_child(panel)
	_bind_backdrop_close(_records_overlay, _records_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = GameState.t("records_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 26, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	var r_tab_row := HBoxContainer.new()
	r_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	r_tab_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(r_tab_row)
	vbox.add_child(r_tab_row)

	_rec_tab_records = _make_menu_btn(GameState.t("ach_tab_records"), Color("#d97706") if _records_tab == 0 else Color("#334155"), 40.0, _records_tab == 0, 15)
	_rec_tab_records.custom_minimum_size = Vector2(230.0, 40.0)
	_rec_tab_records.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_records_tab = 0
		_refresh_records_tabs()
	)
	r_tab_row.add_child(_rec_tab_records)

	_rec_tab_ach = _make_menu_btn(GameState.t("ach_tab_achievements") % GameState.unlocked_achievements.size(), Color("#d97706") if _records_tab == 1 else Color("#334155"), 40.0, _records_tab == 1, 15)
	_rec_tab_ach.custom_minimum_size = Vector2(240.0, 40.0)
	_rec_tab_ach.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_records_tab = 1
		_refresh_records_tabs()
	)
	r_tab_row.add_child(_rec_tab_ach)

	_records_canvas = _RecordsCanvas.new()
	_records_canvas.custom_minimum_size = Vector2(832.0, 424.0)
	_records_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_records_canvas.set_meta("menu", self)
	vbox.add_child(_records_canvas)

	var rec_btn_row := HBoxContainer.new()
	rec_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rec_btn_row.add_theme_constant_override("separation", 14)
	GameState.apply_row_dir(rec_btn_row)
	vbox.add_child(rec_btn_row)

	_records_replay_btn = _make_menu_btn(GameState.t("watch_last_replay"), Color("#7c3aed"), 48.0, false, 16)
	_records_replay_btn.custom_minimum_size = Vector2(220.0, 48.0)
	_records_replay_btn.visible = ReplaySystem.has_replay()
	_records_replay_btn.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		_close_modal()
		start_replay.emit()
	)
	rec_btn_row.add_child(_records_replay_btn)

	_records_close_btn = _make_menu_btn(GameState.t("close"), Color("#059669"), 48.0, true, 18)
	_records_close_btn.custom_minimum_size = Vector2(220.0, 48.0)
	_records_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_records_close_btn.pressed.connect(_close_modal)
	rec_btn_row.add_child(_records_close_btn)


func _refresh_records_tabs() -> void:
	if _rec_tab_records != null:
		GameState.style_ocean_button(_rec_tab_records, Color("#d97706") if _records_tab == 0 else Color("#334155"), 12, _records_tab == 0, Color("#f0f9ff"), 10, 6)
	if _rec_tab_ach != null:
		_rec_tab_ach.text = GameState.t("ach_tab_achievements") % GameState.unlocked_achievements.size()
		GameState.style_ocean_button(_rec_tab_ach, Color("#d97706") if _records_tab == 1 else Color("#334155"), 12, _records_tab == 1, Color("#f0f9ff"), 10, 6)
	if _records_canvas != null:
		_records_canvas.queue_redraw()


## Builds the tabbed Guide modal covering Controls (Desktop/Gamepad/Touch) and 8-Arm / OCTO-FLOW combat mechanics.
func _build_guide_modal() -> void:
	_guide_overlay = ColorRect.new()
	_guide_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_guide_overlay.color = Color(0.01, 0.04, 0.10, 0.86)
	_guide_overlay.visible = false
	add_child(_guide_overlay)

	var center := CenterContainer.new()
	_guide_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_overlay.add_child(center)

	var panel := PanelContainer.new()
	_guide_panel = panel
	panel.custom_minimum_size = Vector2(920.0, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 24))
	center.add_child(panel)
	_bind_backdrop_close(_guide_overlay, _guide_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var tab_row := HBoxContainer.new()
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(tab_row)
	vbox.add_child(tab_row)

	_guide_tab_ctrl = _make_menu_btn(GameState.t("guide_tab_controls"), Color("#0284c7") if _guide_tab == 0 else Color("#334155"), 42.0, _guide_tab == 0, 16)
	_guide_tab_ctrl.custom_minimum_size = Vector2(210.0, 42.0)
	_guide_tab_ctrl.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_guide_tab = 0
		_refresh_guide_tabs()
	)
	tab_row.add_child(_guide_tab_ctrl)

	_guide_tab_ink = _make_menu_btn(GameState.t("guide_tab_ink_arms"), Color("#0284c7") if _guide_tab == 1 else Color("#334155"), 42.0, _guide_tab == 1, 16)
	_guide_tab_ink.custom_minimum_size = Vector2(220.0, 42.0)
	_guide_tab_ink.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_guide_tab = 1
		_refresh_guide_tabs()
	)
	tab_row.add_child(_guide_tab_ink)

	_guide_tab_mech = _make_menu_btn(GameState.t("guide_tab_defense_arena"), Color("#0284c7") if _guide_tab == 2 else Color("#334155"), 42.0, _guide_tab == 2, 16)
	_guide_tab_mech.custom_minimum_size = Vector2(220.0, 42.0)
	_guide_tab_mech.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_guide_tab = 2
		_refresh_guide_tabs()
	)
	tab_row.add_child(_guide_tab_mech)

	_guide_canvas = _GuideCanvas.new()
	_guide_canvas.custom_minimum_size = Vector2(872.0, 396.0)
	_guide_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_canvas.set_meta("menu", self)
	vbox.add_child(_guide_canvas)

	var g_foot := HBoxContainer.new()
	g_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	g_foot.add_theme_constant_override("separation", 14)
	GameState.apply_row_dir(g_foot)
	vbox.add_child(g_foot)

	var g_tut := _make_menu_btn(GameState.t("onboard_tut_btn"), Color("#0284c7"), 48.0, true, 17)
	g_tut.custom_minimum_size = Vector2(210.0, 48.0)
	g_tut.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		start_tutorial.emit()
	)
	g_foot.add_child(g_tut)

	_btn_guide_close = _make_menu_btn(GameState.t("close"), Color("#059669"), 48.0, true, 18)
	_btn_guide_close.custom_minimum_size = Vector2(200.0, 48.0)
	_btn_guide_close.pressed.connect(_close_modal)
	g_foot.add_child(_btn_guide_close)


func _refresh_guide_tabs() -> void:
	if _guide_tab_ctrl != null:
		var act0: bool = (_guide_tab == 0)
		GameState.style_ocean_button(_guide_tab_ctrl, Color("#0284c7") if act0 else Color("#334155"), 12, act0, Color("#fef9c3") if act0 else Color("#f0f9ff"), 12, 6)
	if _guide_tab_ink != null:
		var act1: bool = (_guide_tab == 1)
		GameState.style_ocean_button(_guide_tab_ink, Color("#0284c7") if act1 else Color("#334155"), 12, act1, Color("#fef9c3") if act1 else Color("#f0f9ff"), 12, 6)
	if _guide_tab_mech != null:
		var act2: bool = (_guide_tab == 2)
		GameState.style_ocean_button(_guide_tab_mech, Color("#0284c7") if act2 else Color("#334155"), 12, act2, Color("#fef9c3") if act2 else Color("#f0f9ff"), 12, 6)
	if _guide_canvas != null:
		_guide_canvas.queue_redraw()


func _make_menu_btn(
	txt: String,
	col: Color,
	h: float,
	is_primary: bool = false,
	font_sz: int = 17,
	force_dir: int = -1
) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0.0, h)
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(btn, font_sz, true, force_dir)
	var text_col: Color = Color("#fef9c3") if is_primary else Color("#f0f9ff")
	GameState.style_ocean_button(btn, col, 14, is_primary, text_col, 14, 6)
	btn.focus_entered.connect(func():
		if not _initializing:
			SfxPlayer.play("ui_move", 0.05, -9.0)
	)
	return btn


func _make_icon_btn(
	txt: String,
	icon_kind: String,
	col: Color,
	min_w: float,
	h: float,
	font_sz: int,
	is_primary: bool = false,
	force_dir: int = -1,
	align_icon_right: bool = false,
	center_icon: bool = false
) -> Button:
	var btn := _make_menu_btn(txt, col, h, is_primary, font_sz, force_dir)
	if min_w > 0.0:
		btn.custom_minimum_size = Vector2(min_w, h)
	var ov := _BtnIconOverlay.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.icon_kind = icon_kind
	ov.icon_col = Color("#fef9c3") if is_primary else Color("#bae6fd")
	ov.icon_r = clampf(h * 0.21, 9.0, 13.0)
	ov.align_right = align_icon_right
	ov.center_icon = center_icon
	btn.add_child(ov)
	return btn


func _update_pad_label() -> void:
	if _pad_label == null:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		_pad_label.text = GameState.t("pad_touch") if GameState.is_touch_active() else GameState.t("pad_none")
	else:
		var names: PackedStringArray = PackedStringArray()
		for id in pads:
			names.append(Input.get_joy_name(id))
		_pad_label.text = GameState.t("pad_connected") + " " + ", ".join(names)


func _bind_mode_tip(btn: Button, mode_key: String) -> void:
	if btn == null:
		return
	btn.mouse_entered.connect(func(): _update_mode_tip(mode_key))
	btn.focus_entered.connect(func(): _update_mode_tip(mode_key))


func _update_mode_tip(mode_key: String) -> void:
	_hovered_mode = mode_key
	if _mode_tip_lbl == null:
		return
	var txt: String = GameState.t("mode_tip_" + mode_key)
	var is_he: bool = GameState.is_rtl()
	if mode_key == "arcade" and GameState.arcade_high_score > 0:
		txt += "\n" + (("שיא: %d" if is_he else "Best: %d") % GameState.arcade_high_score)
	elif mode_key == "survival" and GameState.survival_best_wave > 0:
		txt += "\n" + (("שיא גלים: %d" if is_he else "Best Wave: %d") % GameState.survival_best_wave)
	elif mode_key == "online":
		var rtt: int = NetManager.get_effective_rtt_ms()
		if rtt > 0:
			txt += "\n" + (("פינג: %d ms" if is_he else "Ping: %d ms") % rtt)
	_mode_tip_lbl.text = txt


func _advance_rival_pair() -> void:
	if _roster.is_empty() or _left_fighter == null or _right_fighter == null:
		return
	_rival_idx = (_rival_idx + 1) % _rival_pairs.size()
	_left_id = clampi(int(_rival_pairs[_rival_idx][0]), 0, maxi(_roster.size() - 1, 0))
	_right_id = clampi(int(_rival_pairs[_rival_idx][1]), 0, maxi(_roster.size() - 1, 0))
	_left_fighter.setup_preview(_left_id, 1, 2 if (GameState.golden_unlocked and _left_id == GameState.p1_fighter_id) else 0, false)
	_right_fighter.setup_preview(_right_id, -1, 0, false)
	_left_fighter.trigger_preview_pose("taunt", 0.55)
	_right_fighter.trigger_preview_pose("strike", 0.55)


func _process(dt: float) -> void:
	var vp_now: Vector2 = get_viewport_rect().size
	if vp_now.x >= 100.0 and vp_now != _last_vp:
		_sync_viewport_layout()
	var touch_now: bool = GameState.is_touch_active()
	if touch_now != _last_touch_layout:
		_rebuild_ui("arcade", _active_modal)
		return
	if _active_modal != "":
		if Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("game_pause"):
			_close_modal()
	anim_t += dt
	if _intro_t < 1.0:
		_intro_t = minf(1.0, _intro_t + dt / 0.42)
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		var base_y: float = 118.0 if not touch_now else 204.0
		if _menu_card != null:
			_menu_card.modulate.a = ease_i
			_menu_card.position.y = base_y + (1.0 - ease_i) * 16.0
	if _active_modal == "":
		_rival_timer += dt
		_pose_timer -= dt
		if _rival_timer >= 9.5:
			_rival_timer = 0.0
			_advance_rival_pair()
		if _pose_timer <= 0.0:
			_pose_timer = 3.2
			_pose_flip = not _pose_flip
			if _left_fighter != null:
				_left_fighter.trigger_preview_pose("strike" if _pose_flip else "taunt", 0.55)
			if _right_fighter != null:
				_right_fighter.trigger_preview_pose("taunt" if _pose_flip else "strike", 0.55)
		if _left_fighter != null:
			_left_fighter.step_preview(dt)
		if _right_fighter != null:
			_right_fighter.step_preview(dt)
	for mb in [_btn_arcade, _btn_online, _btn_survival, _btn_ai, _btn_2p, _btn_train]:
		if mb != null and mb.visible:
			mb.pivot_offset = mb.size * 0.5
			var active_b: bool = mb.is_hovered() or mb.has_focus()
			var target_sc: Vector2 = Vector2(1.035, 1.035) if (active_b and _active_modal == "") else Vector2.ONE
			mb.scale = mb.scale.lerp(target_sc, clampf(dt * 14.0, 0.0, 1.0))
	for b in bubbles:
		b["y"] = float(b["y"]) - float(b["spd"]) * dt
		if float(b["y"]) < -20.0:
			b["y"] = 740.0
			b["x"] = randf_range(20.0, 1260.0)
	if _active_modal == "settings" and int(anim_t * 2.0) != int((anim_t - dt) * 2.0):
		_update_pad_label()
	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var s: float = maxf(scale.x, 0.01)

	# Fullscreen painted anime backdrop & drifting ocean atmosphere spanning edge-to-edge
	draw_set_transform(-position / s, 0.0, Vector2(1.0 / s, 1.0 / s))
	if bg_tex != null:
		var z: float = 1.015 + sin(anim_t * 0.45) * 0.008
		draw_texture_rect(bg_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, bg_tex, z), false)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.055, 0.13, 0.38))
	else:
		var step_h: float = ceilf(vp.y / 20.0) + 2.0
		for i in range(20):
			var t: float = float(i) / 19.0
			var c: Color = Color("#0c4a6e").lerp(Color("#041526"), t)
			draw_rect(Rect2(0.0, float(i) * step_h, vp.x, step_h), c)
	GameState.draw_ocean_atmosphere(self, vp, anim_t)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Underwater spotlight puddles & rival duel stage
	var is_touch_view: bool = GameState.is_touch_active()
	var is_he_view: bool = GameState.is_rtl()
	var hero_cx: float = 640.0 if is_touch_view else (400.0 if is_he_view else 880.0)
	var lx: float = 168.0 if is_touch_view else (hero_cx - 175.0)
	var rx: float = 1112.0 if is_touch_view else (hero_cx + 175.0)
	var spot_y: float = 505.0 if is_touch_view else 468.0
	var shadow_y: float = 584.0 if is_touch_view else 562.0
	var spot_pulse: float = 0.85 + 0.15 * sin(anim_t * 2.1)
	if not is_touch_view:
		# Shared glowing duel pedestal & diagonal comic clash slash between the live rivals
		draw_set_transform(Vector2(hero_cx, shadow_y + 2.0), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, 290.0, Color(0.01, 0.04, 0.10, 0.62))
		draw_arc(Vector2.ZERO, 286.0, 0.0, TAU, 36, Color(0.22, 0.74, 0.97, 0.34 * spot_pulse), 3.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_line(Vector2(hero_cx + 28.0, 260.0), Vector2(hero_cx - 28.0, 560.0), Color(1.0, 0.84, 0.30, 0.22 * spot_pulse), 5.0, true)
	for sx in [lx, rx]:
		var spot_c := Vector2(sx, spot_y)
		draw_circle(spot_c, 138.0, Color(0.16, 0.68, 0.96, 0.08 * spot_pulse))
		draw_circle(spot_c, 82.0, Color(0.35, 0.88, 1.0, 0.10 * spot_pulse))
		draw_set_transform(Vector2(sx, shadow_y), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, 96.0, Color(0.01, 0.03, 0.08, 0.56))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Crisp fighter nameplates beneath the two dueling rivals on Desktop
	var f_bold: Font = GameState.ui_font_bold
	if not is_touch_view and _left_id < _roster.size() and _right_id < _roster.size():
		var k_nm: String = "name_he" if is_he_view else "name_en"
		var l_nm: String = str(_roster[_left_id].get(k_nm, ""))
		var r_nm: String = str(_roster[_right_id].get(k_nm, ""))
		var l_acc: Color = _roster[_left_id]["colors"]["accent"]
		var r_acc: Color = _roster[_right_id]["colors"]["accent"]
		var lp := Rect2(lx - 108.0, 576.0, 216.0, 28.0)
		var rp := Rect2(rx - 108.0, 576.0, 216.0, 28.0)
		GameState.draw_ocean_card(self, lp, Color(0.012, 0.042, 0.105, 0.86), l_acc, 9, 2, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(lp.position.x + 6.0, lp.position.y + 19.5), l_nm, HORIZONTAL_ALIGNMENT_CENTER, lp.size.x - 12.0, 14, Color.WHITE)
		GameState.draw_ocean_card(self, rp, Color(0.012, 0.042, 0.105, 0.86), r_acc, 9, 2, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(rp.position.x + 6.0, rp.position.y + 19.5), r_nm, HORIZONTAL_ALIGNMENT_CENTER, rp.size.x - 12.0, 14, Color.WHITE)

	# Soft translucent rising bubbles
	for b in bubbles:
		var bx: float = float(b["x"]) + sin(anim_t * 1.3 + float(b["p"])) * 8.0
		var by: float = float(b["y"])
		var br: float = float(b["r"])
		draw_circle(Vector2(bx, by), br, Color(0.65, 0.95, 1.0, 0.10))
		draw_arc(Vector2(bx, by), br, 0.0, TAU, 12, Color(0.85, 0.98, 1.0, 0.28), 1.3, true)
		draw_circle(Vector2(bx - br * 0.3, by - br * 0.3), br * 0.22, Color(1.0, 1.0, 1.0, 0.45))

	# Clean Underwater Crest & Title Emblem (centered on Hero Stage Half on Desktop)
	var bob: float = sin(anim_t * 1.5) * 3.0
	var title_fsz: int = 64 if is_touch_view else 76
	var title_x0: float = 0.0 if is_touch_view else (hero_cx - 380.0)
	var title_w: float = 1280.0 if is_touch_view else 760.0
	var title_y: float = (146.0 if is_touch_view else 174.0) + bob
	var emblem_c := Vector2(title_x0 + title_w * 0.5, title_y - 26.0)
	draw_circle(emblem_c, 155.0, Color(0.18, 0.72, 0.96, 0.08))
	draw_circle(emblem_c, 98.0, Color(1.0, 0.82, 0.35, 0.08))

	for off in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 4), Vector2(4, 5)]:
		GameState.draw_ui_text(self, f_bold, Vector2(title_x0, title_y) + off, GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, title_w, title_fsz, Color(0.02, 0.06, 0.14, 0.90), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(title_x0, title_y), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, title_w, title_fsz, Color("#ffd166"), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(title_x0, title_y - 1.5), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, title_w, title_fsz, Color(1.0, 0.95, 0.65, 0.38), TextServer.DIRECTION_LTR)
	if not is_touch_view:
		var sub_r := Rect2(emblem_c.x - 165.0, title_y + 18.0, 330.0, 26.0)
		GameState.draw_ocean_card(self, sub_r, Color(0.012, 0.048, 0.115, 0.82), Color(0.22, 0.74, 0.97, 0.65), 10, 1, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(sub_r.position.x + 6.0, sub_r.position.y + 18.0), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, sub_r.size.x - 12.0, 14, Color("#bae6fd"))

	if is_touch_view:
		var fil_y: float = 178.0 + bob * 0.4
		draw_line(Vector2(300.0, fil_y), Vector2(448.0, fil_y), Color(0.45, 0.85, 1.0, 0.42), 1.6)
		draw_line(Vector2(832.0, fil_y), Vector2(980.0, fil_y), Color(0.45, 0.85, 1.0, 0.42), 1.6)
		for dx in [454.0, 826.0]:
			var pearl := PackedVector2Array([
				Vector2(dx, fil_y - 5.0),
				Vector2(dx + 5.0, fil_y),
				Vector2(dx, fil_y + 5.0),
				Vector2(dx - 5.0, fil_y),
			])
			draw_colored_polygon(pearl, Color("#ffd166"))

		var sub_y: float = 188.0 + bob * 0.4
		GameState.draw_ui_text(self, f_bold, Vector2(1.5, sub_y + 2.0), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 22, Color(0.0, 0.0, 0.0, 0.82))
		GameState.draw_ui_text(self, f_bold, Vector2(0.0, sub_y), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 22, Color("#bae6fd"))


class _BtnIconOverlay extends Control:
	var icon_kind: String = "star"
	var icon_col: Color = Color.WHITE
	var icon_r: float = 11.0
	var align_right: bool = false
	var center_icon: bool = false

	func _draw() -> void:
		var ix: float = (size.x * 0.5) if center_icon else ((size.x - icon_r - 12.0) if align_right else (icon_r + 12.0))
		GameState.draw_vector_icon(self, icon_kind, Vector2(ix, size.y * 0.5), icon_r, icon_col, not OS.has_feature("web"))


class _RecordsCanvas extends Control:
	func _draw() -> void:
		var menu: MainMenu = get_meta("menu")
		if menu == null:
			return
		var f_bold: Font = GameState.ui_font_bold
		var is_he: bool = GameState.is_rtl()
		var aa: bool = not OS.has_feature("web")

		if menu._records_tab == 1:
			# Tab 1: Reward Milestones + 16 Achievements Grid (2 cols x 8 rows)
			var milestones: Array = [
				[GameState.t("ach_reward_gold"), GameState.golden_unlocked, Color("#ffd166")],
				[GameState.t("ach_reward_neon_abyss"), GameState.neon_abyss_unlocked, Color("#22d3ee")],
				[GameState.t("ach_reward_coral_ghost"), GameState.coral_ghost_unlocked, Color("#fb7185")],
				[GameState.t("ach_reward_abyssos"), GameState.abyssos_unlocked, Color("#c084fc")],
			]
			for m_i in range(milestones.size()):
				var ms: Array = milestones[m_i]
				var m_on: bool = bool(ms[1])
				var m_col: Color = ms[2]
				var mr := Rect2(8.0 + float(m_i) * 206.0, 6.0, 198.0, 34.0)
				GameState.draw_ocean_card(self, mr, Color(m_col.r * 0.22, m_col.g * 0.22, m_col.b * 0.22, 0.92) if m_on else Color(0.016, 0.045, 0.10, 0.85), m_col if m_on else Color(0.32, 0.42, 0.56, 0.55), 10, 2 if m_on else 1, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(mr.position.x + 8.0, mr.position.y + 22.0), ("✓ " if m_on else "") + str(ms[0]), HORIZONTAL_ALIGNMENT_CENTER, mr.size.x - 16.0, 12, m_col if m_on else Color("#64748b"))

			var all_ach: Array[Dictionary] = AchievementsData.get_all()
			var align_a := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
			for a_i in range(all_ach.size()):
				var ach: Dictionary = all_ach[a_i]
				var unlocked: bool = GameState.is_achievement_unlocked(str(ach["id"]))
				var col_a: Color = ach["color"]
				var c_a: int = a_i % 2
				var r_a: int = a_i / 2
				var ar := Rect2(8.0 + float(c_a) * 412.0, 50.0 + float(r_a) * 46.5, 404.0, 41.0)
				GameState.draw_ocean_card(self, ar, Color(0.035, 0.11, 0.22, 0.92) if unlocked else Color(0.018, 0.045, 0.10, 0.78), col_a if unlocked else Color(0.24, 0.34, 0.48, 0.52), 10, 2 if unlocked else 1, 0)
				var ic_x: float = (ar.end.x - 24.0) if is_he else (ar.position.x + 24.0)
				GameState.draw_vector_icon(self, str(ach["icon"]), Vector2(ic_x, ar.get_center().y), 11.0, col_a if unlocked else Color("#475569"), aa)
				var tx_x: float = (ar.position.x + 36.0) if is_he else (ar.position.x + 46.0)
				var tx_w: float = ar.size.x - 86.0
				var title_s: String = str(ach["title_he" if is_he else "title_en"])
				var desc_s: String = str(ach["desc_he" if is_he else "desc_en"])
				GameState.draw_ui_text(self, f_bold, Vector2(tx_x, ar.position.y + 16.5), title_s, align_a, tx_w, 13, Color.WHITE if unlocked else Color("#94a3b8"))
				GameState.draw_ui_text(self, GameState.ui_font, Vector2(tx_x, ar.position.y + 33.0), desc_s, align_a, tx_w, 11, Color("#bae6fd") if unlocked else Color("#64748b"))
				var chk_x: float = (ar.position.x + 12.0) if is_he else (ar.end.x - 30.0)
				GameState.draw_ui_text(self, f_bold, Vector2(chk_x, ar.position.y + 26.0), "✓" if unlocked else "○", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 15, Color("#4ade80") if unlocked else Color("#475569"))
			return

		# Tab 0: Top 4 Visual Stat Tiles + Unlock Status + 9-Fighter 3x3 Grid
		var stats: Array = [
			[GameState.t("trophies"), str(GameState.arcade_wins), "trophy", Color("#ffd166")],
			[GameState.t("high_score"), str(GameState.arcade_high_score), "crown", Color("#38bdf8")],
			[GameState.t("max_combo"), str(GameState.best_combo), "power", Color("#fb923c")],
			[GameState.t("streak"), str(GameState.best_win_streak), "combo", Color("#4ade80")],
		]
		for i in range(stats.size()):
			var st: Array = stats[i]
			var col: Color = st[3]
			var box := Rect2(8.0 + float(i) * 206.0, 4.0, 196.0, 74.0)
			GameState.draw_ocean_card(self, box, Color(0.018, 0.06, 0.14, 0.86), col, 14, 2, 6)
			GameState.draw_vector_icon(self, str(st[2]), Vector2(box.position.x + 28.0, box.position.y + 37.0), 15.0, col, aa)
			GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 52.0, box.position.y + 37.0), str(st[1]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 62.0, 28, Color.WHITE, TextServer.DIRECTION_LTR)
			GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 52.0, box.position.y + 62.0), str(st[0]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 62.0, 13, col)

		var gold_r := Rect2(8.0, 88.0, 816.0, 28.0)
		var g_col: Color = Color("#ffd166") if GameState.golden_unlocked else Color("#64748b")
		GameState.draw_ocean_card(self, gold_r, Color(0.015, 0.05, 0.12, 0.82), g_col, 10, 1, 0)
		var prog_txt: String = "%s  •  %s  •  %s" % [
			GameState.t("ach_progress_fmt") % GameState.unlocked_achievements.size(),
			GameState.t("gold_status_on" if GameState.golden_unlocked else "gold_status_off"),
			GameState.t("abyssos_unlocked_short" if GameState.abyssos_unlocked else "abyssos_locked_tag"),
		]
		GameState.draw_ui_text(self, f_bold, Vector2(gold_r.position.x + 12.0, gold_r.position.y + 19.0), prog_txt, HORIZONTAL_ALIGNMENT_CENTER, gold_r.size.x - 24.0, 13, g_col)

		var clr_hdr: String = "%s  (%d/9)" % [GameState.t("cleared_roster"), GameState.arcade_cleared_ids.size()]
		GameState.draw_ui_text(self, f_bold, Vector2(8.0, 137.0), clr_hdr, HORIZONTAL_ALIGNMENT_CENTER, 816.0, 15, Color("#bae6fd"))
		for i in range(mini(menu._roster.size(), 9)):
			var col_i: int = i % 3
			var row_i: int = i / 3
			var cr := Rect2(8.0 + float(col_i) * 274.0, 148.0 + float(row_i) * 90.0, 266.0, 82.0)
			var fdata: Dictionary = menu._roster[i]
			var fid: int = int(fdata["id"])
			var is_unl: bool = GameState.is_fighter_unlocked(fid)
			var cleared: bool = (fid in GameState.arcade_cleared_ids)
			var bd_col: Color = Color("#ffd166") if cleared else (Color("#7e22ce") if (fid == 8 and is_unl) else Color(0.24, 0.36, 0.52, 0.55))
			var bg_col: Color = Color(0.05, 0.14, 0.28, 0.92) if cleared else Color(0.02, 0.05, 0.11, 0.72)
			GameState.draw_ocean_card(self, cr, bg_col, bd_col, 12, 2 if cleared else 1, 5 if cleared else 0)

			var pr := Rect2(cr.position.x + 10.0, cr.position.y + 10.0, 62.0, 62.0)
			var ptex: Texture2D = menu._portraits[i] if i < menu._portraits.size() else null
			if ptex != null:
				draw_texture_rect(ptex, pr, false, Color.WHITE if (cleared or is_unl) else Color(0.32, 0.34, 0.44, 0.55))
			GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), bd_col, 8, 2, 0)

			var cn_s: String = GameState.get_short_fighter_name(str(fdata.get("codename", "")), is_he)
			GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 82.0, cr.position.y + 28.0), cn_s, HORIZONTAL_ALIGNMENT_CENTER, 174.0, 15, Color.WHITE if is_unl else Color("#64748b"))

			var wins_n: int = int(GameState.fighter_wins.get(str(fid), 0))
			if cleared:
				GameState.draw_vector_icon(self, "star", Vector2(cr.position.x + 112.0, cr.position.y + 47.0), 9.0, Color("#ffd166"), aa)
				var rk: String = str(GameState.arcade_best_rank.get(str(fid), "A"))
				GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 125.0, cr.position.y + 52.5), rk, HORIZONTAL_ALIGNMENT_LEFT, 24.0, 15, Color("#ffd166"), TextServer.DIRECTION_LTR)
				var df: int = clampi(int(GameState.arcade_cleared_diffs.get(str(fid), 1)), 0, 2)
				var df_col: Color = Color("#4ade80") if df == 0 else (Color("#38bdf8") if df == 1 else Color("#fb7185"))
				var df_box := Rect2(cr.position.x + 158.0, cr.position.y + 37.0, 44.0, 18.0)
				GameState.draw_ocean_card(self, df_box, Color(df_col.r * 0.25, df_col.g * 0.25, df_col.b * 0.25, 0.92), df_col, 5, 1, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(df_box.position.x + 2.0, df_box.position.y + 13.0), GameState.t("diff_badge_%d" % df), HORIZONTAL_ALIGNMENT_CENTER, df_box.size.x - 4.0, 10, df_col)
			elif not is_unl:
				GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 82.0, cr.position.y + 50.0), GameState.t("abyssos_locked_tag"), HORIZONTAL_ALIGNMENT_CENTER, 174.0, 12, Color("#a855f7"))
			else:
				GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 82.0, cr.position.y + 50.0), "--", HORIZONTAL_ALIGNMENT_CENTER, 174.0, 13, Color("#475569"), TextServer.DIRECTION_LTR)

			var w_pill := Rect2(cr.position.x + 84.0, cr.end.y - 22.0, 170.0, 16.0)
			GameState.draw_ocean_card(self, w_pill, Color(0.015, 0.045, 0.11, 0.85), Color(0.22, 0.74, 0.97, 0.28), 5, 1, 0)
			var w_lbl: String = "%s: %d" % [GameState.t("mastery_wins"), wins_n]
			GameState.draw_ui_text(self, f_bold, Vector2(w_pill.position.x + 4.0, w_pill.position.y + 12.0), w_lbl, HORIZONTAL_ALIGNMENT_CENTER, w_pill.size.x - 8.0, 10, Color("#7dd3fc") if wins_n > 0 else Color("#64748b"))


class _GuideCanvas extends Control:
	func _draw() -> void:
		var menu: MainMenu = get_meta("menu")
		if menu == null:
			return
		var f_bold: Font = GameState.ui_font_bold
		var f_reg: Font = GameState.ui_font
		var is_he: bool = GameState.is_rtl()
		var is_touch: bool = GameState.is_touch_active()
		var aa: bool = not OS.has_feature("web")
		var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT

		if menu._guide_tab == 0:
			var has_pad: bool = not Input.get_connected_joypads().is_empty()
			# Tab 0: Visual Controls Grid (icons matched identically with TouchControls)
			var rows: Array = [
				["speed", Color("#38bdf8"), "מכה מהירה (קומבו אוטומטי של 3 מכות)" if is_he else "Attack (3-Hit Auto-Combo)", GameState.t("t_light") if is_touch else "J / F", "Xbox X"],
				["power", Color("#f59e0b"), "חזקה (למטה: טאטוא • למעלה: העפה • קדימה: עילית)" if is_he else "Heavy (Down: Sweep • Up: Launch • Fwd: Overhead)", GameState.t("t_heavy") if is_touch else "K / G", "Xbox Y"],
				["special_orb", Color("#a855f7"), "מיוחד (3 מהלכים • החזק ל-EX)" if is_he else "Special (3 Moves • Hold for EX)", GameState.t("t_special") if is_touch else "L / R", "Xbox B"],
				["shield", Color("#14b8a6"), "הגנה במקום (למטה / אחורה / הדיפה)" if is_he else "Guard in Place (Down / Back / Parry)", GameState.t("t_block") if is_touch else ("↓ / אחורה / U" if is_he else "Down / Back / U"), "Xbox LT"],
				["grab_claw", Color("#f43f5e"), "לפיתה (שוברת כל הגנה)" if is_he else "Grab (Breaks Any Guard)", GameState.t("t_grab") if is_touch else "I / T", "Xbox A"],
				["star8", Color("#fbbf24"), "סופר (100% דיו) / חילוץ בזמן ספיגה" if is_he else "Super (100% Ink) / Burst on Hit", ("סופר" if is_he else "SUPER") if is_touch else "H / O / Q", "Xbox RT"],
			]
			for i in range(rows.size()):
				var it: Array = rows[i]
				var col: Color = it[1]
				var c_idx: int = i % 2
				var r_idx: int = i / 2
				var cr := Rect2(8.0 + float(c_idx) * 434.0, 8.0 + float(r_idx) * 98.0, 422.0, 88.0)
				GameState.draw_ocean_card(self, cr, Color(0.018, 0.06, 0.14, 0.86), col, 14, 2, 6)

				var orb_x: float = (cr.end.x - 46.0) if is_he else (cr.position.x + 46.0)
				var orb := Vector2(orb_x, cr.position.y + 44.0)
				draw_circle(orb, 28.0, Color(col.r, col.g, col.b, 0.25))
				draw_arc(orb, 28.0, 0.0, TAU, 22, col, 2.8, aa)
				GameState.draw_vector_icon(self, str(it[0]), orb, 16.0, Color.WHITE, aa)

				var tx_x: float = (cr.position.x + 14.0) if is_he else (cr.position.x + 92.0)
				var tx_w: float = cr.size.x - 106.0
				GameState.draw_ui_text(self, f_bold, Vector2(tx_x, cr.position.y + 34.0), str(it[2]), align, tx_w, 16, Color.WHITE)
				var k_main: String = str(it[3])
				var k_pad: String = str(it[4])
				if is_touch or not has_pad:
					var kb_w: float = maxf(24.0, ceilf(f_bold.get_string_size(k_main, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 12.0)
					var kx_t: float = (tx_x + tx_w - kb_w) if is_he else tx_x
					GameState.draw_keycap_pill(self, f_bold, Vector2(kx_t, cr.position.y + 48.0), k_main, col, 12, 22.0)
				else:
					var kb1_w: float = maxf(24.0, ceilf(f_bold.get_string_size(k_main, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 12.0)
					var kb2_w: float = maxf(24.0, ceilf(f_bold.get_string_size(k_pad, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 12.0)
					if is_he:
						var kx1: float = tx_x + tx_w - kb1_w
						GameState.draw_keycap_pill(self, f_bold, Vector2(kx1, cr.position.y + 48.0), k_main, col, 12, 22.0)
						GameState.draw_keycap_pill(self, f_bold, Vector2(kx1 - 8.0 - kb2_w, cr.position.y + 48.0), k_pad, Color("#94a3b8"), 12, 22.0)
					else:
						var w_drawn: float = GameState.draw_keycap_pill(self, f_bold, Vector2(tx_x, cr.position.y + 48.0), k_main, col, 12, 22.0)
						GameState.draw_keycap_pill(self, f_bold, Vector2(tx_x + w_drawn + 8.0, cr.position.y + 48.0), k_pad, Color("#94a3b8"), 12, 22.0)

			var foot_r := Rect2(8.0, 306.0, 856.0, 82.0)
			GameState.draw_ocean_card(self, foot_r, Color(0.015, 0.05, 0.12, 0.82), Color("#38bdf8"), 14, 1, 0)
			if is_touch:
				var foot_items: Array = [
					{"key": "למטה" if is_he else "Down", "label": "הגנה במקום" if is_he else "Anchor Guard", "col": Color("#14b8a6")},
					{"key": "החזק מיוחד" if is_he else "Hold Spec", "label": "EX משופר" if is_he else "EX Boost", "col": Color("#fbbf24")},
					{"key": "לחיצה כפולה" if is_he else "2x Tap", "label": "סילון / Dash" if is_he else "Jet Dash", "col": Color("#38bdf8")},
				]
				GameState.draw_hint_strip(self, f_bold, f_reg, foot_r.get_center().x, foot_r.position.y + 30.0, foot_items, 13, foot_r.size.x - 28.0)
			else:
				var f_row1: Array = [
					{"key": "WASD / חצים" if is_he else "WASD + Space", "label": "תנועה" if is_he else "Move", "col": Color("#94a3b8")},
					{"key": "Shift / 2x", "label": "סילון" if is_he else "Dash", "col": Color("#38bdf8")},
					{"key": "↓ / ←", "label": "הגנה במקום" if is_he else "Anchor Guard", "col": Color("#14b8a6")},
					{"key": "V", "label": "התגרות (\u2066+6\u2069 דיו)" if is_he else "Taunt (+6 Ink)", "col": Color("#fbbf24")},
				]
				var f_row2: Array = [
					{"key": "F G R T Q", "label": "שחקן 1" if is_he else "2P P1", "col": Color("#38bdf8")},
					{"key": "J K U I P", "label": "שחקן 2" if is_he else "2P P2", "col": Color("#f43f5e")},
					{"key": "אוויר + קיר" if is_he else "Air+Wall", "label": "הצמדות לקיר" if is_he else "Wall Cling", "col": Color("#22d3ee")},
				]
				GameState.draw_hint_strip(self, f_bold, f_reg, foot_r.get_center().x, foot_r.position.y + 15.0, f_row1, 13, foot_r.size.x - 28.0)
				GameState.draw_hint_strip(self, f_bold, f_reg, foot_r.get_center().x, foot_r.position.y + 47.0, f_row2, 13, foot_r.size.x - 28.0)

		elif menu._guide_tab == 1:
			# Tab 1: Illustrated Smart Ink Meter + 8-Arm Economy Diagrams
			var ink_card := Rect2(8.0, 8.0, 856.0, 182.0)
			GameState.draw_ocean_card(self, ink_card, Color(0.018, 0.06, 0.14, 0.88), Color("#fbbf24"), 16, 2, 8)
			GameState.draw_vector_icon(self, "ink", Vector2(822.0 if is_he else 42.0, 36.0), 14.0, Color("#38bdf8"), aa)
			var hdr_ink: String = "סרגל הדיו החכם • מיוחדים תמיד בחינם" if is_he else "SMART INK METER • BASE SPECIALS ARE FREE"
			GameState.draw_ui_text(self, f_bold, Vector2(18.0 if is_he else 70.0, 42.0), hdr_ink, align, 760.0, 18, Color("#fbbf24"))

			# Segmented Visual Ink Gauge (25 EX / 50 Surge / 100 Super) + Burst pill
			var bar_r := Rect2(26.0, 62.0, 646.0, 34.0)
			GameState.draw_ocean_card(self, bar_r, Color("#0b172a"), Color("#7dd3fc"), 10, 2, 0)
			var seg_cols: Array[Color] = [Color("#0284c7"), Color("#7c3aed"), Color("#f59e0b"), Color("#fbbf24")]
			var seg_w: float = bar_r.size.x * 0.25
			for s_i in range(4):
				var sr := Rect2(bar_r.position.x + float(s_i) * seg_w + 3.0, bar_r.position.y + 4.0, seg_w - 6.0, bar_r.size.y - 8.0)
				draw_rect(sr, seg_cols[s_i])
				draw_rect(Rect2(sr.position.x, sr.position.y, sr.size.x, 7.0), Color(1.0, 1.0, 1.0, 0.25))
			for m_i in range(1, 4):
				var mx: float = bar_r.position.x + float(m_i) * seg_w
				draw_line(Vector2(mx, bar_r.position.y - 4.0), Vector2(mx, bar_r.end.y + 4.0), Color.WHITE, 2.5)
			var ex_pos := Vector2(bar_r.position.x + seg_w, bar_r.end.y + 20.0)
			var sg_pos := Vector2(bar_r.position.x + seg_w * 2.0, bar_r.end.y + 20.0)
			var sp_pos := Vector2(bar_r.end.x - 42.0, bar_r.end.y + 20.0)
			GameState.draw_ui_text(self, f_bold, Vector2(ex_pos.x - 80.0, ex_pos.y), "25 EX" if not is_he else "25 EX מוכן", HORIZONTAL_ALIGNMENT_CENTER, 160.0, 14, Color("#38bdf8"))
			GameState.draw_ui_text(self, f_bold, Vector2(sg_pos.x - 95.0, sg_pos.y), "50 SURGE" if not is_he else "50 זינוק דיו", HORIZONTAL_ALIGNMENT_CENTER, 190.0, 14, Color("#c084fc"))
			GameState.draw_ui_text(self, f_bold, Vector2(sp_pos.x - 95.0, sp_pos.y), "100 SUPER" if not is_he else "100 סופר", HORIZONTAL_ALIGNMENT_CENTER, 190.0, 14, Color("#fde047"))

			var burst_r := Rect2(686.0, 58.0, 162.0, 44.0)
			GameState.draw_ocean_card(self, burst_r, Color("#701a75"), Color("#e879f9"), 10, 2, 6)
			if is_he:
				GameState.draw_vector_icon(self, "burst_ring", Vector2(burst_r.end.x - 22.0, burst_r.get_center().y), 11.0, Color("#f0abfc"), aa)
				GameState.draw_ui_text(self, f_bold, Vector2(burst_r.position.x + 8.0, burst_r.position.y + 28.0), "חילוץ (\u20661\u2069/סיבוב)", HORIZONTAL_ALIGNMENT_CENTER, burst_r.size.x - 44.0, 12, Color.WHITE)
			else:
				GameState.draw_vector_icon(self, "burst_ring", Vector2(burst_r.position.x + 22.0, burst_r.get_center().y), 11.0, Color("#f0abfc"), aa)
				GameState.draw_ui_text(self, f_bold, Vector2(burst_r.position.x + 38.0, burst_r.position.y + 28.0), "BURST (1/Rnd)", HORIZONTAL_ALIGNMENT_CENTER, burst_r.size.x - 46.0, 12, Color.WHITE)

			var ink_sub: String = "החזק מיוחד (25 דיו) ל-EX מחוזק. ב-100 דיו לחץ סופר (H). בזמן ספיגה לחץ לחילוץ." if is_he else "Hold Special (25 Ink) for boosted EX. At 100 Ink cast Super (H). Tap while hit to Burst."
			GameState.draw_ui_text(self, f_reg, Vector2(24.0, 168.0), ink_sub, HORIZONTAL_ALIGNMENT_CENTER, 824.0, 14, Color("#e0f2fe"))

			# Bottom Card: Living 8-Arms (Automatic - zero manual Stance button!)
			var arm_card := Rect2(8.0, 202.0, 856.0, 184.0)
			GameState.draw_ocean_card(self, arm_card, Color(0.018, 0.06, 0.14, 0.88), Color("#38bdf8"), 16, 2, 8)
			GameState.draw_vector_icon(self, "players", Vector2(822.0 if is_he else 42.0, 230.0), 14.0, Color("#38bdf8"), aa)
			var hdr_arm: String = "8 זרועות חיות (אוטומטי — ללא כפתור!)" if is_he else "LIVING 8-ARMS (AUTOMATIC — NO BUTTON NEEDED!)"
			GameState.draw_ui_text(self, f_bold, Vector2(18.0 if is_he else 70.0, 236.0), hdr_arm, align, 760.0, 18, Color("#38bdf8"))

			var pillars: Array = [
				[Color("#38bdf8"), "מאוזן \u20664/4\u2069" if is_he else "4/4 BALANCED", "תנועה רגילה: מהירות מלאה ומכות חדות" if is_he else "Neutral play: full speed & sharp hits", 4],
				[Color("#f97316"), "הסתערות (אוטו')" if is_he else "AUTO OVERDRIVE", "קומבו 2+ או זעם: \u2066+16%\u2069 נזק ודיו" if is_he else "2+ Combo / Rage: +16% DMG & Ink", 6],
				[Color("#2dd4bf"), "עיגון (אוטו')" if is_he else "AUTO ANCHOR", "הגנה / למטה: מגן חזק והדיפה רחבה" if is_he else "Hold Down / Guard: tough shield & Parry", 6],
			]
			for p_i in range(pillars.size()):
				var p_col: Color = pillars[p_i][0]
				var px: float = 22.0 + float(p_i) * 282.0
				var pr := Rect2(px, 254.0, 268.0, 114.0)
				GameState.draw_ocean_card(self, pr, Color(0.015, 0.045, 0.10, 0.88), p_col, 12, 2, 4)
				GameState.draw_ui_text(self, f_bold, Vector2(px + 10.0, pr.position.y + 26.0), str(pillars[p_i][1]), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 20.0, 16, p_col)
				var pips_n: int = int(pillars[p_i][3])
				var pip_w: float = 26.0 if pips_n >= 6 else 34.0
				var pip_gap: float = 6.0 if pips_n >= 6 else 8.0
				var start_px: float = px + (pr.size.x - (float(pips_n) * pip_w + float(pips_n - 1) * pip_gap)) * 0.5
				for pk in range(pips_n):
					var p_r := Rect2(start_px + float(pk) * (pip_w + pip_gap), pr.position.y + 42.0, pip_w, 14.0)
					draw_rect(p_r, p_col)
					draw_rect(p_r, Color.WHITE, false, 1.5)
				GameState.draw_ui_text(self, f_reg, Vector2(px + 10.0, pr.position.y + 88.0), str(pillars[p_i][2]), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 20.0, 13, Color("#e0f2fe"))

		else:
			# Tab 2: High/Low/Overhead Visual Diagrams + Wall Break & Stage Hazards
			var def_card := Rect2(8.0, 8.0, 856.0, 182.0)
			GameState.draw_ocean_card(self, def_card, Color(0.018, 0.06, 0.14, 0.88), Color("#f472b6"), 16, 2, 8)
			GameState.draw_vector_icon(self, "shield", Vector2(822.0 if is_he else 42.0, 36.0), 14.0, Color("#f472b6"), aa)
			var hdr_def: String = "קריאת גבהים: עילית מול נמוכה והדיפה" if is_he else "HEIGHT MIX-UPS & PERFECT PARRY"
			GameState.draw_ui_text(self, f_bold, Vector2(18.0 if is_he else 70.0, 42.0), hdr_def, align, 760.0, 18, Color("#f472b6"))

			var mixes: Array = [
				[Color("#fbbf24"), "עילית (קדימה + חזקה)" if is_he else "OVERHEAD (Fwd + Heavy)", "הבזק זהב. חסימה בעמידה." if is_he else "Gold flash. Block standing.", "arrow_down"],
				[Color("#22d3ee"), "נמוכה (למטה + מכה)" if is_he else "LOW SWEEP (Down + Hit)", "הבזק תכלת. חסימה בכריעה." if is_he else "Cyan flash. Block crouching.", "arrow_up"],
				[Color("#ffd166"), "הדיפה מושלמת" if is_he else "PERFECT PARRY", "הגנה ברגע הפגיעה ל-+16 דיו." if is_he else "Tap Guard on hit for +16 Ink.", "star8"],
			]
			for m_i in range(mixes.size()):
				var mc: Color = mixes[m_i][0]
				var mx: float = 22.0 + float(m_i) * 282.0
				var mr := Rect2(mx, 58.0, 268.0, 114.0)
				GameState.draw_ocean_card(self, mr, Color(0.015, 0.045, 0.10, 0.88), mc, 12, 2, 4)
				var ic_c := Vector2(mr.get_center().x, mr.position.y + 32.0)
				draw_circle(ic_c, 18.0, Color(mc.r, mc.g, mc.b, 0.22))
				draw_arc(ic_c, 18.0, 0.0, TAU, 16, mc, 2.2, aa)
				if str(mixes[m_i][3]) == "arrow_down":
					draw_line(ic_c + Vector2(0, -10), ic_c + Vector2(0, 10), mc, 3.2, aa)
					draw_polyline(PackedVector2Array([ic_c + Vector2(-7, 2), ic_c + Vector2(0, 10), ic_c + Vector2(7, 2)]), mc, 3.0, aa)
				elif str(mixes[m_i][3]) == "arrow_up":
					draw_line(ic_c + Vector2(-12, 6), ic_c + Vector2(12, 6), mc, 3.4, aa)
					draw_polyline(PackedVector2Array([ic_c + Vector2(4, -1), ic_c + Vector2(12, 6), ic_c + Vector2(4, 12)]), mc, 2.8, aa)
				else:
					GameState.draw_vector_icon(self, "star8", ic_c, 11.0, mc, aa)
				GameState.draw_ui_text(self, f_bold, Vector2(mx + 8.0, mr.position.y + 72.0), str(mixes[m_i][1]), HORIZONTAL_ALIGNMENT_CENTER, mr.size.x - 16.0, 15, mc)
				GameState.draw_ui_text(self, f_reg, Vector2(mx + 8.0, mr.position.y + 98.0), str(mixes[m_i][2]), HORIZONTAL_ALIGNMENT_CENTER, mr.size.x - 16.0, 13, Color("#e0f2fe"))

			# Bottom Card: Interactive Arenas & Wall-Break Pipeline
			var st_card := Rect2(8.0, 202.0, 856.0, 184.0)
			GameState.draw_ocean_card(self, st_card, Color(0.018, 0.06, 0.14, 0.88), Color("#ef4444"), 16, 2, 8)
			GameState.draw_vector_icon(self, "crown", Vector2(822.0 if is_he else 42.0, 230.0), 14.0, Color("#ef4444"), aa)
			var hdr_st: String = "שבירת קיר וזירות אינטראקטיביות" if is_he else "CORNER WALL-BREAK & INTERACTIVE ARENAS"
			GameState.draw_ui_text(self, f_bold, Vector2(18.0 if is_he else 70.0, 236.0), hdr_st, align, 760.0, 18, Color("#fb7185"))

			var wb_steps: Array = [
				[Color("#f59e0b"), "1. סדק בקיר" if is_he else "1. WALL CRACK"],
				[Color("#ef4444"), "2. שבירת קיר" if is_he else "2. WALL BREAK"],
				[Color("#38bdf8"), "3. מעבר זירה ומומנטום" if is_he else "3. NEW ARENA & MOMENTUM"],
			]
			for wi in range(wb_steps.size()):
				var wcol: Color = wb_steps[wi][0]
				var wx: float = 24.0 + float(wi) * 280.0
				var wr := Rect2(wx, 252.0, 260.0, 42.0)
				GameState.draw_ocean_card(self, wr, Color(wcol.r * 0.16, wcol.g * 0.16, wcol.b * 0.16, 0.90), wcol, 10, 2, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(wx + 8.0, wr.position.y + 27.0), str(wb_steps[wi][1]), HORIZONTAL_ALIGNMENT_CENTER, wr.size.x - 16.0, 14, Color.WHITE)

			var hazards: Array = [
				[Color("#38bdf8"), "שונית: סילוני בועות" if is_he else "Coral Reef: Bubble Vents"],
				[Color("#2dd4bf"), "מקדש: עמודים שבירים" if is_he else "Temple: Smash Pillars"],
				[Color("#818cf8"), "תהום: זרם סוחף" if is_he else "Abyss: Surge Current"],
				[Color("#e879f9"), "כס התהום: קריסטלי אנרגיה" if is_he else "Throne: Void Crystals"],
			]
			for hi in range(hazards.size()):
				var hcol: Color = hazards[hi][0]
				var hx: float = 24.0 + float(hi) * 208.0
				var hr := Rect2(hx, 310.0, 198.0, 56.0)
				GameState.draw_ocean_card(self, hr, Color(0.015, 0.045, 0.10, 0.88), hcol, 10, 1, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(hx + 8.0, hr.position.y + 34.0), str(hazards[hi][1]), HORIZONTAL_ALIGNMENT_CENTER, hr.size.x - 16.0, 13, hcol)
