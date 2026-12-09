class_name MainMenu
extends Control
## Vibrant animated underwater title screen with 1P vs AI, 2P Local, guide modal,
## language switch (Hebrew/English), sound toggle, and connected gamepad indicator.

signal start_character_select

var anim_t: float = 0.0
var _intro_t: float = 0.0
var bg_tex: Texture2D = null
var bubbles: Array[Dictionary] = []
var guide_overlay: ColorRect
var pad_label: Label
var _menu_card: PanelContainer
var _pad_panel: PanelContainer
var _guide_panel: PanelContainer = null
var _initializing: bool = false
var _btn_guide_ref: Button
var _btn_guide_close: Button
var _focus_map: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	_intro_t = 0.0
	bg_tex = GameState.load_texture("res://assets/bg_main_menu.jpg")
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
	_sync_viewport_layout()
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.play_bgm("menu_title")


func _sync_viewport_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	position = GameState.get_viewport_offset(vp)
	size = Vector2(1280.0, 720.0)
	if guide_overlay != null:
		guide_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
		guide_overlay.position = -position
		guide_overlay.size = vp
	if _guide_panel != null:
		_guide_panel.position = Vector2(120.0, 52.0) + position


func _rebuild_ui(focus_key: String = "arcade") -> void:
	_initializing = true
	_focus_map.clear()
	for c in get_children():
		c.queue_free()

	# Frosted Abyssal Glass Menu Card
	_menu_card = PanelContainer.new()
	_menu_card.position = Vector2(340.0, 216.0)
	_menu_card.size = Vector2(600.0, 434.0)
	_menu_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 20, Color(0.022, 0.075, 0.160, 0.84))
	)
	if _intro_t < 1.0:
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		_menu_card.modulate.a = ease_i
		_menu_card.position.y = 216.0 + (1.0 - ease_i) * 14.0
	add_child(_menu_card)

	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 7)
	_menu_card.add_child(center)

	var btn_arcade := _make_menu_btn(GameState.t("play_arcade"), Color("#d97706"), 48.0, true, 19)
	btn_arcade.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.ARCADE
		start_character_select.emit()
	)
	center.add_child(btn_arcade)
	_focus_map["arcade"] = btn_arcade

	var btn_ai := _make_menu_btn(GameState.t("play_ai"), Color("#0ea5e9"), 42.0, false, 17)
	btn_ai.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_AI
		start_character_select.emit()
	)
	center.add_child(btn_ai)
	_focus_map["ai"] = btn_ai

	var btn_2p := _make_menu_btn(GameState.t("play_2p"), Color("#f43f5e"), 42.0, false, 17)
	btn_2p.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.VS_PLAYER
		start_character_select.emit()
	)
	center.add_child(btn_2p)
	_focus_map["2p"] = btn_2p

	var btn_train := _make_menu_btn(GameState.t("play_training"), Color("#8b5cf6"), 40.0, false, 17)
	btn_train.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		GameState.game_mode = GameState.GameMode.TRAINING
		start_character_select.emit()
	)
	center.add_child(btn_train)
	_focus_map["training"] = btn_train

	# Difficulty segmented row
	var diff_row := HBoxContainer.new()
	diff_row.alignment = BoxContainer.ALIGNMENT_CENTER
	diff_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(diff_row)
	center.add_child(diff_row)

	var d_lbl := Label.new()
	d_lbl.text = GameState.t("diff_label")
	d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(d_lbl, 17, true)
	d_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	diff_row.add_child(d_lbl)

	var diffs: Array = [
		[GameState.AIDifficulty.EASY, GameState.t("diff_easy"), "diff_0"],
		[GameState.AIDifficulty.MEDIUM, GameState.t("diff_medium"), "diff_1"],
		[GameState.AIDifficulty.HARD, GameState.t("diff_hard"), "diff_2"],
	]
	for item in diffs:
		var d_val: int = int(item[0])
		var d_key: String = str(item[2])
		var active: bool = (GameState.ai_difficulty == d_val)
		var b := _make_menu_btn(
			str(item[1]),
			Color("#d97706") if active else Color("#334155"),
			36.0,
			active,
			15
		)
		b.custom_minimum_size = Vector2(110.0, 36.0)
		b.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.05, -6.0)
			GameState.ai_difficulty = d_val
			GameState.save_progress()
			_rebuild_ui(d_key)
		)
		diff_row.add_child(b)
		_focus_map[d_key] = b

	var btn_guide := _make_menu_btn(GameState.t("how_to_play"), Color("#14b8a6"), 40.0, false, 16)
	btn_guide.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		SfxPlayer.set_music_muffled(true)
		guide_overlay.visible = true
		if _btn_guide_close != null:
			_btn_guide_close.grab_focus()
	)
	center.add_child(btn_guide)
	_btn_guide_ref = btn_guide
	_focus_map["guide"] = btn_guide

	# Subtle translucent aqua divider between play modes & settings
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 2.0)
	sep.color = Color(0.22, 0.74, 0.97, 0.25)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(sep)

	# Utility row 1: Language + SFX + Music
	var util_row := HBoxContainer.new()
	util_row.alignment = BoxContainer.ALIGNMENT_CENTER
	util_row.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(util_row)
	center.add_child(util_row)

	var lang_dir: int = Control.TEXT_DIRECTION_LTR if GameState.is_rtl() else Control.TEXT_DIRECTION_RTL
	var btn_lang := _make_menu_btn(GameState.t("lang_toggle"), Color("#0284c7"), 36.0, false, 15, lang_dir)
	btn_lang.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_lang.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.language = "en" if GameState.language == "he" else "he"
		GameState.save_progress()
		_rebuild_ui("lang")
	)
	util_row.add_child(btn_lang)
	_focus_map["lang"] = btn_lang

	var snd_col: Color = Color("#0284c7") if GameState.sound_enabled else Color("#475569")
	var btn_snd := _make_menu_btn(GameState.t("sound_on") if GameState.sound_enabled else GameState.t("sound_off"), snd_col, 36.0, false, 15)
	btn_snd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_snd.pressed.connect(func():
		GameState.sound_enabled = not GameState.sound_enabled
		if GameState.sound_enabled:
			SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("sound")
	)
	util_row.add_child(btn_snd)
	_focus_map["sound"] = btn_snd

	var mus_col: Color = Color("#0284c7") if GameState.music_enabled else Color("#475569")
	var btn_mus := _make_menu_btn(GameState.t("music_on") if GameState.music_enabled else GameState.t("music_off"), mus_col, 36.0, false, 15)
	btn_mus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mus.pressed.connect(func():
		GameState.music_enabled = not GameState.music_enabled
		SfxPlayer.refresh_bgm_mute()
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("music")
	)
	util_row.add_child(btn_mus)
	_focus_map["music"] = btn_mus

	# Utility row 2: Touch Mode + Fullscreen
	var util_row2 := HBoxContainer.new()
	util_row2.alignment = BoxContainer.ALIGNMENT_CENTER
	util_row2.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(util_row2)
	center.add_child(util_row2)

	var t_keys: Array[String] = ["touch_auto", "touch_on", "touch_off"]
	var t_col := Color("#0284c7") if GameState.touch_mode == GameState.TouchMode.ON else Color("#475569")
	var btn_touch := _make_menu_btn(GameState.t(t_keys[clampi(GameState.touch_mode, 0, 2)]), t_col, 35.0, false, 15)
	btn_touch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_touch.pressed.connect(func():
		GameState.touch_mode = (GameState.touch_mode + 1) % 3
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_rebuild_ui("touch")
	)
	util_row2.add_child(btn_touch)
	_focus_map["touch"] = btn_touch

	var fs_lbl: String = GameState.t("fullscreen_btn_touch") if GameState.is_touch_active() else GameState.t("fullscreen_btn")
	var btn_fs := _make_menu_btn(fs_lbl, Color("#475569"), 35.0, false, 15)
	btn_fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fs.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.toggle_fullscreen()
	)
	util_row2.add_child(btn_fs)
	_focus_map["fullscreen"] = btn_fs

	# Connected Gamepads sleek status pill
	_pad_panel = PanelContainer.new()
	_pad_panel.position = Vector2(210.0, 664.0)
	_pad_panel.size = Vector2(860.0, 38.0)
	_pad_panel.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color(0.22, 0.74, 0.97, 0.35), 14, 6, Color(0.02, 0.07, 0.15, 0.78))
	)
	add_child(_pad_panel)

	pad_label = Label.new()
	pad_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pad_label.clip_text = true
	pad_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(pad_label, 15, false)
	pad_label.add_theme_color_override("font_color", Color("#bae6fd"))
	_pad_panel.add_child(pad_label)
	_update_pad_label()

	_build_guide_modal()
	_sync_viewport_layout()

	var target_btn: Button = _focus_map.get(focus_key, btn_arcade)
	if target_btn != null:
		target_btn.grab_focus()
	_initializing = false


func _build_guide_modal() -> void:
	guide_overlay = ColorRect.new()
	guide_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	guide_overlay.color = Color(0.01, 0.04, 0.10, 0.86)
	guide_overlay.visible = false
	add_child(guide_overlay)

	var panel := PanelContainer.new()
	_guide_panel = panel
	panel.position = Vector2(120.0, 52.0)
	panel.size = Vector2(1040.0, 616.0)
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 26))
	guide_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = GameState.t("guide_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 28, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	var title_div := ColorRect.new()
	title_div.custom_minimum_size = Vector2(0.0, 2.0)
	title_div.color = Color(1.0, 0.82, 0.40, 0.42)
	title_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_div)

	var body_card := PanelContainer.new()
	body_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color(0.22, 0.74, 0.97, 0.35), 14, 16, Color(0.015, 0.05, 0.11, 0.75))
	)
	vbox.add_child(body_card)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_card.add_child(scroll)

	var body := Label.new()
	body.text = GameState.t("guide_body")
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(body, 16, false)
	GameState.apply_body_align(body)
	body.add_theme_color_override("font_color", Color("#e0f2fe"))
	scroll.add_child(body)

	_btn_guide_close = _make_menu_btn(GameState.t("close"), Color("#059669"), 48.0, true, 18)
	_btn_guide_close.custom_minimum_size = Vector2(260.0, 48.0)
	_btn_guide_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_guide_close.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -6.0)
		SfxPlayer.set_music_muffled(false)
		guide_overlay.visible = false
		if _btn_guide_ref != null:
			_btn_guide_ref.grab_focus()
	)
	vbox.add_child(_btn_guide_close)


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
	GameState.style_ocean_button(btn, col, 12, is_primary, text_col, 12, 6)
	btn.focus_entered.connect(func():
		if not _initializing:
			SfxPlayer.play("ui_move", 0.05, -9.0)
	)
	return btn


func _update_pad_label() -> void:
	if pad_label == null:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		pad_label.text = GameState.t("pad_touch") if GameState.is_touch_active() else GameState.t("pad_none")
	else:
		var names: PackedStringArray = PackedStringArray()
		for id in pads:
			names.append(Input.get_joy_name(id))
		pad_label.text = GameState.t("pad_connected") + " " + ", ".join(names)


func _process(dt: float) -> void:
	if guide_overlay != null and guide_overlay.visible:
		if Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("game_pause"):
			SfxPlayer.play("ui_move", 0.04, -6.0)
			SfxPlayer.set_music_muffled(false)
			guide_overlay.visible = false
			if _btn_guide_ref != null:
				_btn_guide_ref.grab_focus()
	anim_t += dt
	if _intro_t < 1.0:
		_intro_t = minf(1.0, _intro_t + dt / 0.34)
		var ease_i: float = 1.0 - pow(1.0 - _intro_t, 3.0)
		if _menu_card != null:
			_menu_card.modulate.a = ease_i
			_menu_card.position.y = 216.0 + (1.0 - ease_i) * 14.0
		if _pad_panel != null:
			_pad_panel.modulate.a = ease_i
	for b in bubbles:
		b["y"] = float(b["y"]) - float(b["spd"]) * dt
		if float(b["y"]) < -20.0:
			b["y"] = 740.0
			b["x"] = randf_range(20.0, 1260.0)
	if int(anim_t * 2.0) != int((anim_t - dt) * 2.0):
		_update_pad_label()
	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var full_rect := Rect2(-position.x, -position.y, vp.x, vp.y)

	# High-res painted anime key art with calm underwater breathing zoom
	if bg_tex != null:
		var z: float = 1.015 + sin(anim_t * 0.45) * 0.008
		draw_texture_rect(bg_tex, GameState.get_cover_bg_rect(vp, position, bg_tex, z), false)
		draw_rect(full_rect, Color(0.015, 0.055, 0.13, 0.38))
	else:
		var step_h: float = ceilf(vp.y / 20.0) + 2.0
		for i in range(20):
			var t: float = float(i) / 19.0
			var c: Color = Color("#0c4a6e").lerp(Color("#041526"), t)
			draw_rect(Rect2(full_rect.position.x, full_rect.position.y + float(i) * step_h, vp.x, step_h), c)

	# Sunlit volumetric light shafts & calm drifting plankton motes across full expanded viewport
	draw_set_transform(-position, 0.0, Vector2.ONE)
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

	# Refined Underwater Crest & Title Emblem
	var f_bold: Font = GameState.ui_font_bold
	var bob: float = sin(anim_t * 1.5) * 3.0
	# Soft radial aqua-gold aura behind title
	draw_circle(Vector2(640.0, 86.0 + bob), 145.0, Color(0.18, 0.72, 0.96, 0.07))
	draw_circle(Vector2(640.0, 86.0 + bob), 92.0, Color(1.0, 0.82, 0.35, 0.07))

	for off in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 4), Vector2(4, 5)]:
		GameState.draw_ui_text(self, f_bold, Vector2(0.0, 106.0 + bob) + off, GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color(0.02, 0.06, 0.14, 0.90), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 106.0 + bob), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color("#ffd166"), TextServer.DIRECTION_LTR)
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 104.5 + bob), GameState.t("title"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 78, Color(1.0, 0.95, 0.65, 0.38), TextServer.DIRECTION_LTR)

	# Nautical filigree wings flanking the subtitle
	var fil_y: float = 144.0 + bob * 0.4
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

	GameState.draw_ui_text(self, f_bold, Vector2(1.5, 154.0 + bob * 0.4), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 27, Color(0.0, 0.0, 0.0, 0.82))
	GameState.draw_ui_text(self, f_bold, Vector2(0.0, 152.0 + bob * 0.4), GameState.t("subtitle"), HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 27, Color("#bae6fd"))

	if GameState.arcade_wins > 0 or GameState.best_combo > 0 or GameState.best_win_streak > 0:
		GameState.draw_ocean_card(self, Rect2(390.0, 170.0, 500.0, 30.0), Color(0.02, 0.07, 0.15, 0.78), Color(1.0, 0.82, 0.40, 0.45), 15, 1, 6)
		var rec_str: String = "%s: %d  |  %s: %d  |  %s: %d" % [
			GameState.t("trophies"), GameState.arcade_wins,
			GameState.t("max_combo"), GameState.best_combo,
			GameState.t("streak"), GameState.best_win_streak
		]
		GameState.draw_ui_text(self, GameState.ui_font_bold, Vector2(396.0, 190.0), rec_str, HORIZONTAL_ALIGNMENT_CENTER, 488.0, 14, Color("#ffd166"))
