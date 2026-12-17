class_name MainMenu
extends Control
## Clean arcade title screen with English default, intuitive native-script Globe language switcher,
## spacious icon-driven mode buttons, and organized Settings, Visual Records, and Tabbed Guide modals.

signal start_character_select
signal start_replay

var anim_t: float = 0.0
var _intro_t: float = 0.0
var bg_tex: Texture2D = null
var _roster: Array[Dictionary] = []
var _portraits: Array[Texture2D] = []
var bubbles: Array[Dictionary] = []

var _top_bar: HBoxContainer
var _menu_card: PanelContainer
var _btn_arcade: Button
var _btn_ai: Button
var _btn_2p: Button
var _btn_train: Button
var _btn_lang: Button
var _btn_records: Button
var _btn_guide: Button
var _btn_settings: Button

var _settings_overlay: ColorRect
var _records_overlay: ColorRect
var _guide_overlay: ColorRect
var _settings_panel: PanelContainer
var _records_panel: PanelContainer
var _guide_panel: PanelContainer
var _settings_close_btn: Button
var _records_close_btn: Button
var _records_replay_btn: Button
var _btn_guide_close: Button
var _guide_tab_ctrl: Button
var _guide_tab_mech: Button
var _guide_canvas: Control
var _records_canvas: Control
var _pad_label: Label
var _guide_tab: int = 0 # 0 = Controls, 1 = Mechanics

var _initializing: bool = false
var _last_touch_layout: bool = false
var _active_modal: String = "" # "", "settings", "records", "guide"
var _focus_map: Dictionary = {}
var _last_vp: Vector2 = Vector2.ZERO
var _settings_center: CenterContainer
var _records_center: CenterContainer
var _guide_center: CenterContainer


func _ready() -> void:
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
	_last_touch_layout = GameState.is_touch_active()
	for c in get_children():
		c.queue_free()

	var is_he: bool = GameState.is_rtl()

	# 1. Clean Top Utility Bar (Globe Language Switcher + Records + Guide + Settings)
	_top_bar = HBoxContainer.new()
	_top_bar.position = Vector2(28.0, 20.0)
	_top_bar.size = Vector2(1224.0, 46.0)
	_top_bar.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(_top_bar)
	add_child(_top_bar)

	var target_lang_dir: int = Control.TEXT_DIRECTION_RTL if GameState.language == "en" else Control.TEXT_DIRECTION_LTR
	_btn_lang = _make_icon_btn(GameState.t("lang_toggle"), "globe", Color("#0369a1"), 150.0, 46.0, 17, false, target_lang_dir, target_lang_dir == Control.TEXT_DIRECTION_RTL)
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

	_btn_records = _make_icon_btn(GameState.t("records_btn"), "trophy", Color("#0f3b5f"), 138.0, 46.0, 16, false, -1, is_he)
	_btn_records.pressed.connect(func(): _open_modal("records"))
	_top_bar.add_child(_btn_records)
	_focus_map["records"] = _btn_records

	_btn_guide = _make_icon_btn(GameState.t("guide_btn"), "help", Color("#0f766e"), 130.0, 46.0, 16, false, -1, is_he)
	_btn_guide.pressed.connect(func(): _open_modal("guide"))
	_top_bar.add_child(_btn_guide)
	_focus_map["guide"] = _btn_guide

	_btn_settings = _make_icon_btn(GameState.t("settings_btn"), "gear", Color("#1e3a5f"), 142.0, 46.0, 16, false, -1, is_he)
	_btn_settings.pressed.connect(func(): _open_modal("settings"))
	_top_bar.add_child(_btn_settings)
	_focus_map["settings"] = _btn_settings

	# 2. Airy Center Play Card (Title + 3..4 crisp mode buttons, zero explanatory clutter)
	var show_2p: bool = not _last_touch_layout
	var card_w: float = 460.0
	var card_y: float = 226.0 if show_2p else 252.0
	_menu_card = PanelContainer.new()
	_menu_card.position = Vector2((1280.0 - card_w) * 0.5, card_y)
	_menu_card.custom_minimum_size = Vector2(card_w, 0.0)
	_menu_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color("#38bdf8"), 24, 22, Color(0.020, 0.070, 0.155, 0.84))
	)
	if _intro_t < 1.0:
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		_menu_card.modulate.a = ease_i
		_menu_card.position.y = card_y + (1.0 - ease_i) * 14.0
	add_child(_menu_card)

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 12)
	_menu_card.add_child(center)

	_btn_arcade = _make_icon_btn(GameState.t("play_arcade"), "crown", Color("#d97706"), 0.0, 68.0, 24, true, -1, is_he)
	_btn_arcade.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.ARCADE
		start_character_select.emit()
	)
	center.add_child(_btn_arcade)
	_focus_map["arcade"] = _btn_arcade

	_btn_ai = _make_icon_btn(GameState.t("play_ai"), "sword", Color("#0ea5e9"), 0.0, 58.0, 21, false, -1, is_he)
	_btn_ai.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_AI
		start_character_select.emit()
	)
	center.add_child(_btn_ai)
	_focus_map["ai"] = _btn_ai

	_btn_2p = _make_icon_btn(GameState.t("play_2p"), "players", Color("#f43f5e"), 0.0, 58.0, 21, false, -1, is_he)
	_btn_2p.visible = show_2p
	_btn_2p.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_PLAYER
		start_character_select.emit()
	)
	center.add_child(_btn_2p)
	_focus_map["2p"] = _btn_2p

	_btn_train = _make_icon_btn(GameState.t("play_training"), "target", Color("#8b5cf6"), 0.0, 58.0, 21, false, -1, is_he)
	_btn_train.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.TRAINING
		start_character_select.emit()
	)
	center.add_child(_btn_train)
	_focus_map["training"] = _btn_train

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
	for b in [_btn_lang, _btn_records, _btn_guide, _btn_settings, _btn_arcade, _btn_ai, _btn_2p, _btn_train]:
		if b != null:
			b.focus_mode = fm


## Shows the named modal ("settings", "records", "guide"), traps focus, and moves focus onto its close button.
func _set_modal_visible(which: String) -> void:
	_active_modal = which
	_set_bg_focus_enabled(which == "")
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
	vbox.add_theme_constant_override("separation", 11)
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

	# Audio Row
	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_row.add_theme_constant_override("separation", 12)
	GameState.apply_row_dir(audio_row)
	vbox.add_child(audio_row)

	var snd_col: Color = Color("#0284c7") if GameState.sound_enabled else Color("#475569")
	var btn_snd := _make_menu_btn(GameState.t("sound_on") if GameState.sound_enabled else GameState.t("sound_off"), snd_col, 40.0, false, 16)
	btn_snd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_snd.pressed.connect(func():
		GameState.sound_enabled = not GameState.sound_enabled
		if GameState.sound_enabled:
			SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("sound", "settings")
	)
	audio_row.add_child(btn_snd)
	_focus_map["sound"] = btn_snd

	var mus_col: Color = Color("#0284c7") if GameState.music_enabled else Color("#475569")
	var btn_mus := _make_menu_btn(GameState.t("music_on") if GameState.music_enabled else GameState.t("music_off"), mus_col, 40.0, false, 16)
	btn_mus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mus.pressed.connect(func():
		GameState.music_enabled = not GameState.music_enabled
		SfxPlayer.refresh_bgm_mute()
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("music", "settings")
	)
	audio_row.add_child(btn_mus)
	_focus_map["music"] = btn_mus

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
	GameState.apply_font(title, 28, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	_records_canvas = _RecordsCanvas.new()
	_records_canvas.custom_minimum_size = Vector2(832.0, 404.0)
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
	tab_row.add_theme_constant_override("separation", 14)
	GameState.apply_row_dir(tab_row)
	vbox.add_child(tab_row)

	_guide_tab_ctrl = _make_menu_btn(GameState.t("guide_tab_controls"), Color("#0284c7") if _guide_tab == 0 else Color("#334155"), 42.0, _guide_tab == 0, 18)
	_guide_tab_ctrl.custom_minimum_size = Vector2(210.0, 42.0)
	_guide_tab_ctrl.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_guide_tab = 0
		_refresh_guide_tabs()
	)
	tab_row.add_child(_guide_tab_ctrl)

	_guide_tab_mech = _make_menu_btn(GameState.t("guide_tab_mechanics"), Color("#0284c7") if _guide_tab == 1 else Color("#334155"), 42.0, _guide_tab == 1, 18)
	_guide_tab_mech.custom_minimum_size = Vector2(210.0, 42.0)
	_guide_tab_mech.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_guide_tab = 1
		_refresh_guide_tabs()
	)
	tab_row.add_child(_guide_tab_mech)

	_guide_canvas = _GuideCanvas.new()
	_guide_canvas.custom_minimum_size = Vector2(872.0, 396.0)
	_guide_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_canvas.set_meta("menu", self)
	vbox.add_child(_guide_canvas)

	_btn_guide_close = _make_menu_btn(GameState.t("close"), Color("#059669"), 48.0, true, 18)
	_btn_guide_close.custom_minimum_size = Vector2(240.0, 48.0)
	_btn_guide_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_guide_close.pressed.connect(_close_modal)
	vbox.add_child(_btn_guide_close)


func _refresh_guide_tabs() -> void:
	if _guide_tab_ctrl != null:
		var act0: bool = (_guide_tab == 0)
		GameState.style_ocean_button(_guide_tab_ctrl, Color("#0284c7") if act0 else Color("#334155"), 12, act0, Color("#fef9c3") if act0 else Color("#f0f9ff"), 12, 6)
	if _guide_tab_mech != null:
		var act1: bool = (_guide_tab == 1)
		GameState.style_ocean_button(_guide_tab_mech, Color("#0284c7") if act1 else Color("#334155"), 12, act1, Color("#fef9c3") if act1 else Color("#f0f9ff"), 12, 6)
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
	align_icon_right: bool = false
) -> Button:
	var btn := _make_menu_btn(txt, col, h, is_primary, font_sz, force_dir)
	if min_w > 0.0:
		btn.custom_minimum_size = Vector2(min_w, h)
	var ov := _BtnIconOverlay.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.icon_kind = icon_kind
	ov.icon_col = Color("#fef9c3") if is_primary else Color("#bae6fd")
	ov.icon_r = clampf(h * 0.24, 9.0, 14.0)
	ov.align_right = align_icon_right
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
		_intro_t = minf(1.0, _intro_t + dt / 0.34)
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		var base_y: float = 226.0 if not touch_now else 252.0
		if _menu_card != null:
			_menu_card.modulate.a = ease_i
			_menu_card.position.y = base_y + (1.0 - ease_i) * 14.0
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

	# Soft translucent rising bubbles
	for b in bubbles:
		var bx: float = float(b["x"]) + sin(anim_t * 1.3 + float(b["p"])) * 8.0
		var by: float = float(b["y"])
		var br: float = float(b["r"])
		draw_circle(Vector2(bx, by), br, Color(0.65, 0.95, 1.0, 0.10))
		draw_arc(Vector2(bx, by), br, 0.0, TAU, 12, Color(0.85, 0.98, 1.0, 0.28), 1.3, true)
		draw_circle(Vector2(bx - br * 0.3, by - br * 0.3), br * 0.22, Color(1.0, 1.0, 1.0, 0.45))

	# Clean Underwater Crest & Title Emblem
	var f_bold: Font = GameState.ui_font_bold
	var bob: float = sin(anim_t * 1.5) * 3.0
	draw_circle(Vector2(640.0, 108.0 + bob), 145.0, Color(0.18, 0.72, 0.96, 0.07))
	draw_circle(Vector2(640.0, 108.0 + bob), 92.0, Color(1.0, 0.82, 0.35, 0.07))

	for off in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 4), Vector2(4, 5)]:
		GameState.draw_ui_text(self, f_bold, Vector2(0.0, 134.0 + bob) + off, GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color(0.02, 0.06, 0.14, 0.90), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 134.0 + bob), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color("#ffd166"), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 132.5 + bob), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color(1.0, 0.95, 0.65, 0.38), TextServer.DIRECTION_LTR)

	var fil_y: float = 172.0 + bob * 0.4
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

	GameState.draw_ui_text(self, f_bold, Vector2(1.5, 182.0 + bob * 0.4), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 26, Color(0.0, 0.0, 0.0, 0.82))
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 180.0 + bob * 0.4), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 26, Color("#bae6fd"))


class _BtnIconOverlay extends Control:
	var icon_kind: String = "star"
	var icon_col: Color = Color.WHITE
	var icon_r: float = 11.0
	var align_right: bool = false

	func _draw() -> void:
		var ix: float = (size.x - icon_r - 16.0) if align_right else (icon_r + 16.0)
		GameState.draw_vector_icon(self, icon_kind, Vector2(ix, size.y * 0.5), icon_r, icon_col, not OS.has_feature("web"))


class _RecordsCanvas extends Control:
	func _draw() -> void:
		var menu: MainMenu = get_meta("menu")
		if menu == null:
			return
		var f_bold: Font = GameState.ui_font_bold
		var is_he: bool = GameState.is_rtl()

		# 1. Top 4 Visual Stat Tiles
		var stats: Array = [
			[GameState.t("trophies"), str(GameState.arcade_wins), "trophy", Color("#ffd166")],
			[GameState.t("high_score"), str(GameState.arcade_high_score), "crown", Color("#38bdf8")],
			[GameState.t("max_combo"), str(GameState.best_combo), "power", Color("#fb923c")],
			[GameState.t("streak"), str(GameState.best_win_streak), "combo", Color("#4ade80")],
		]
		for i in range(stats.size()):
			var st: Array = stats[i]
			var col: Color = st[3]
			var box := Rect2(8.0 + float(i) * 206.0, 6.0, 196.0, 84.0)
			GameState.draw_ocean_card(self, box, Color(0.018, 0.06, 0.14, 0.86), col, 14, 2, 6)
			GameState.draw_vector_icon(self, str(st[2]), Vector2(box.position.x + 28.0, box.position.y + 42.0), 16.0, col, not OS.has_feature("web"))
			GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 52.0, box.position.y + 42.0), str(st[1]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 62.0, 30, Color.WHITE, TextServer.DIRECTION_LTR)
			GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 52.0, box.position.y + 70.0), str(st[0]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 62.0, 14, col)

		# 2. Champion Gold Status Pill
		var gold_r := Rect2(8.0, 102.0, 816.0, 34.0)
		var g_col: Color = Color("#ffd166") if GameState.golden_unlocked else Color("#64748b")
		GameState.draw_ocean_card(self, gold_r, Color(0.015, 0.05, 0.12, 0.82), g_col, 12, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(gold_r.position.x + 12.0, gold_r.position.y + 23.0), GameState.t("gold_status_on" if GameState.golden_unlocked else "gold_status_off"), HORIZONTAL_ALIGNMENT_CENTER, gold_r.size.x - 24.0, 15, g_col)

		# 3. 8-Octopus Arcade Clears Grid (2x4 Portraits + Best Rank Badges)
		GameState.draw_ui_text(self, f_bold, Vector2(8.0, 160.0), GameState.t("cleared_roster"), HORIZONTAL_ALIGNMENT_CENTER, 816.0, 16, Color("#bae6fd"))
		for i in range(mini(menu._roster.size(), 8)):
			var col_i: int = i % 4
			var row_i: int = i / 4
			var cr := Rect2(8.0 + float(col_i) * 206.0, 174.0 + float(row_i) * 112.0, 196.0, 102.0)
			var fdata: Dictionary = menu._roster[i]
			var fid: int = int(fdata["id"])
			var cleared: bool = (fid in GameState.arcade_cleared_ids)
			var bd_col: Color = Color("#ffd166") if cleared else Color(0.24, 0.36, 0.52, 0.55)
			var bg_col: Color = Color(0.05, 0.14, 0.28, 0.92) if cleared else Color(0.02, 0.05, 0.11, 0.72)
			GameState.draw_ocean_card(self, cr, bg_col, bd_col, 14, 2 if cleared else 1, 6 if cleared else 0)

			var pr := Rect2(cr.position.x + 10.0, cr.position.y + 11.0, 80.0, 80.0)
			var ptex: Texture2D = menu._portraits[i] if i < menu._portraits.size() else null
			if ptex != null:
				draw_texture_rect(ptex, pr, false, Color.WHITE if cleared else Color(0.45, 0.50, 0.58, 0.55))
			GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), bd_col, 8, 2, 0)

			var cn_s: String = GameState.get_short_fighter_name(str(fdata.get("codename", "")), is_he)
			GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 98.0, cr.position.y + 42.0), cn_s, HORIZONTAL_ALIGNMENT_CENTER, 90.0, 17, Color.WHITE if cleared else Color("#64748b"))
			if cleared:
				GameState.draw_vector_icon(self, "star", Vector2(cr.position.x + 124.0, cr.position.y + 72.0), 11.0, Color("#ffd166"), not OS.has_feature("web"))
				var rk: String = str(GameState.arcade_best_rank.get(str(fid), "A"))
				GameState.draw_ui_text(self, f_bold, Vector2(cr.position.x + 142.0, cr.position.y + 79.0), rk, HORIZONTAL_ALIGNMENT_LEFT, 40.0, 18, Color("#ffd166"), TextServer.DIRECTION_LTR)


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

		if menu._guide_tab == 0:
			# Tab 1: Visual Controls Grid (icons matched identically with TouchControls)
			var rows: Array = [
				["speed", Color("#38bdf8"), "מכה מהירה (+ קדימה / למטה)" if is_he else "Fast Strike (Neutral / Fwd / Low)", GameState.t("t_light") if is_touch else "J / F  |  Xbox X"],
				["power", Color("#f59e0b"), "חזקה (+ קדימה Overhead / למטה Low)" if is_he else "Heavy (Fwd=Overhead / Down=Low)", GameState.t("t_heavy") if is_touch else "K / G  |  Xbox Y"],
				["special_orb", Color("#a855f7"), "מיוחד חינם! (רגיל / קדימה / למטה / אוויר)" if is_he else "Free Special (5S / 6S / 2S / Air S)", GameState.t("t_special") if is_touch else "L / R  |  Xbox B"],
				["shield", Color("#14b8a6"), "הגנה (עמידה או כריעה) + הדיפה" if is_he else "Guard (Stand / Crouch) & Parry", GameState.t("t_block") if is_touch else "Back / U  |  Xbox LT"],
				["grab_claw", Color("#f43f5e"), "לפיתה כיוונית והטלה אווירית" if is_he else "Directional Grab & Air Throw", GameState.t("t_grab") if is_touch else "I / T  |  Xbox A / LB"],
				["star8", Color("#fbbf24"), "דיו חכם (25 EX | 50 זינוק | 100 סופר | חילוץ)" if is_he else "Smart Ink (EX 25 | Surge 50 | Super 100 | Burst)", "INK" if is_touch else "H / O / Q  |  Xbox RT"],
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
				var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
				GameState.draw_ui_text(self, f_bold, Vector2(tx_x, cr.position.y + 36.0), str(it[2]), align, tx_w, 17, Color.WHITE)
				var key_dir: int = TextServer.DIRECTION_LTR if not is_touch else -1
				GameState.draw_ui_text(self, f_bold, Vector2(tx_x, cr.position.y + 66.0), str(it[3]), align, tx_w, 15, col, key_dir)

			var foot_r := Rect2(8.0, 306.0, 856.0, 82.0)
			GameState.draw_ocean_card(self, foot_r, Color(0.015, 0.05, 0.12, 0.82), Color("#38bdf8"), 14, 1, 0)
			if is_touch:
				var foot_touch: String = "למעלה+מיוחד: מסך דיו  |  קיר+תנועה: הצמדות  |  קומבו מסתעף: קלה-קלה-(קדימה/למטה) חזקה" if is_he else "Up+Spec: Ink Veil  |  Air+Wall: Wall Cling  |  Branch: L-L-(Fwd/Down) H"
				GameState.draw_ui_text(self, f_bold, Vector2(foot_r.position.x + 14.0, foot_r.position.y + 46.0), foot_touch, HORIZONTAL_ALIGNMENT_CENTER, foot_r.size.x - 28.0, 15, Color("#e0f2fe"))
			else:
				var line1: String = "1P: WASD + Space  |  למעלה+מיוחד: מסך דיו  |  קיר באוויר: הצמדות  |  סילון: Shift" if is_he else "1P: WASD + Space  |  Up+Spec: Ink Veil  |  Air+Wall: Cling  |  Dash: Shift"
				var line2: String = "2P: שחקן 1 F G R T Q  |  שחקן 2 J K U I P  |  התגרות: V (+6 דיו)" if is_he else "2P: P1 F G R T Q  |  P2 J K U I P  |  Taunt: V (+6 Ink)"
				GameState.draw_ui_text(self, f_bold, Vector2(foot_r.position.x + 14.0, foot_r.position.y + 34.0), line1, HORIZONTAL_ALIGNMENT_CENTER, foot_r.size.x - 28.0, 15, Color("#e0f2fe"))
				GameState.draw_ui_text(self, f_bold, Vector2(foot_r.position.x + 14.0, foot_r.position.y + 62.0), line2, HORIZONTAL_ALIGNMENT_CENTER, foot_r.size.x - 28.0, 14, Color("#bae6fd"))
		else:
			# Tab 2: 4 Core Battle Mechanics Cards
			var cards: Array = [
				["players", Color("#38bdf8"), "כלכלת 8 זרועות ושליטה" if is_he else "8-ARM FLOW & GUARD",
				 "זרועות המגן משנות צבע כששחיקת ההגנה קרובה לשבירה.\nזינוק קיר/סילון טוען שטף 8 זרועות למכה הבאה (+10% טווח)!" if is_he else "Guard tentacles glow amber/red before Guard Break. Wall-Leap\nand Jet Dash charge 8-Arm Flow (+10% reach on your next hit)!"],
				["star", Color("#fbbf24"), "דיו חכם: EX, זינוק וסופר" if is_he else "SMART INK: EX, SURGE & SUPER",
				 "מיוחד תמיד חינם עם המתנה קצרה; כפתור דיו דורך EX (25),\nמבטל מכה לזינוק דיו (50) או משחרר סופר (100) / חילוץ!" if is_he else "Specials are always FREE! Smart Ink primes EX (25), cancels\nhits with Ink Surge (50), or unleashes Super (100) / Burst!"],
				["shield", Color("#f472b6"), "גבהים: עילית מול נמוכה" if is_he else "HIGH / LOW / OVERHEAD MIX-UPS",
				 "קדימה+חזקה (הבזק זהב) חודר חסימת כריעה.\nלמטה+חזקה/קלה (הבזק תכלת) חודר חסימת עמידה!" if is_he else "Forward+Heavy (gold flash) breaks crouch guards.\nDown+Light/Heavy (cyan sweep) hits standing guards!"],
				["crown", Color("#ef4444"), "זירות אינטראקטיביות ושבירת קיר" if is_he else "STAGES & WALL-BREAKS",
				 "לכל זירה מכניקה פעילה: בועות, עמודים, זרם או קריסטלים.\nמכות חזקות בפינה שוברות את הקיר ומעבירות זירה + מומנטום!" if is_he else "Every arena features live hazards: vents, pillars, currents or crystals.\nHeavy corner blows shatter walls, change arena & grant Momentum!"],
			]
			for i in range(cards.size()):
				var cd: Array = cards[i]
				var col: Color = cd[1]
				var c_idx: int = i % 2
				var r_idx: int = i / 2
				var cr := Rect2(8.0 + float(c_idx) * 434.0, 8.0 + float(r_idx) * 190.0, 422.0, 178.0)
				GameState.draw_ocean_card(self, cr, Color(0.018, 0.06, 0.14, 0.88), col, 16, 2, 8)
				var orb := Vector2((cr.end.x - 42.0) if is_he else (cr.position.x + 42.0), cr.position.y + 42.0)
				draw_circle(orb, 24.0, Color(col.r, col.g, col.b, 0.25))
				GameState.draw_vector_icon(self, str(cd[0]), orb, 15.0, col, aa)
				var hdr_x: float = (cr.position.x + 16.0) if is_he else (cr.position.x + 78.0)
				var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
				GameState.draw_ui_text(self, f_bold, Vector2(hdr_x, cr.position.y + 48.0), str(cd[2]), align, cr.size.x - 94.0, 18, col)
				GameState.draw_ui_multiline(self, f_reg, Vector2(cr.position.x + 20.0, cr.position.y + 84.0), str(cd[3]), align, cr.size.x - 40.0, 16, 4, Color("#e0f2fe"))
