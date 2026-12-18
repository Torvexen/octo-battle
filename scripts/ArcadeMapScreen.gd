class_name ArcadeMapScreen
extends Control
## Interactive 8-Stage Abyssal Arcade Campaign Hub:
## Features biome-shifted backdrops, a vertical Abyssal Depth Descent map with interactive blessing badges,
## typewriter Pre-Fight Dialogues with skip-dialogue support, Blessing drafts, and celebratory S/A/B/C Endings.

signal launch_stage_battle
signal back_to_char_select
signal back_to_main_menu

enum Mode { MAP, DIALOGUE, RELIC, ENDING }

var mode: int = Mode.MAP
var initial_mode: int = Mode.MAP
var anim_t: float = 0.0
var _mode_t: float = 0.0
var _line_t: float = 0.0
var bg_tex: Texture2D = null
var _stage_bgs: Array[Texture2D] = []
var portraits: Dictionary = {} # fighter_id -> Texture2D
var roster: Array[Dictionary] = []

# Map state (Abyssal Depth Descent & Interactive Blessing Badges)
var _active_card_rect: Rect2 = Rect2()
var _hovered_active: bool = false
var _owned_relic_rects: Array[Rect2] = []
var _hovered_owned_relic: int = -1

# Dialogue state
var dialogue_lines: Array[Dictionary] = []
var dialogue_idx: int = 0

# Relic Draft state
var relic_choices: Array[Dictionary] = []
var relic_focus: int = 1
var _relic_rects: Array[Rect2] = []
var _hovered_relic: int = -1

# Ending state
var ending_data: Dictionary = {}
var final_rank: String = "A"

# UI controls
var _action_bar: HBoxContainer
var _btn_primary: Button
var _btn_secondary: Button
var _btn_tertiary: Button
var _confirm_overlay: ColorRect = null
var _confirm_center: CenterContainer = null
var _confirm_panel: PanelContainer = null
var _confirm_stay_btn: Button = null
var _confirm_leave_btn: Button = null
var _last_vp: Vector2 = Vector2.ZERO


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	_sync_viewport_layout()
	bg_tex = GameState.load_texture("res://assets/bg_abyssal_trench.jpg")
	_stage_bgs = [
		GameState.load_texture("res://assets/bg_coral_reef.jpg"),
		GameState.load_texture("res://assets/bg_sunken_temple.jpg"),
		GameState.load_texture("res://assets/bg_abyssal_trench.jpg"),
		GameState.load_texture("res://assets/bg_kraken_throne.jpg"),
	]
	roster = FighterRoster.get_all()
	for f in roster:
		var fid: int = int(f["id"])
		portraits[fid] = GameState.load_texture(str(f.get("portrait", "")))
	portraits[99] = GameState.load_texture("res://assets/portrait_kraken.jpg")

	if GameState.arcade_tree.is_empty():
		GameState.start_arcade_run(GameState.p1_fighter_id)

	SfxPlayer.set_music_muffled(false)
	SfxPlayer.set_combat_intensity(0.0)
	_build_confirm_modal()
	_switch_mode(initial_mode)
	_sync_viewport_layout()


## Returns true once the player has cleared at least Stage 1 or drafted a blessing (triggers quit confirmation).
func _is_run_in_progress() -> bool:
	return GameState.arcade_stage > 0 or not GameState.arcade_relics.is_empty()


func _build_confirm_modal() -> void:
	_confirm_overlay = ColorRect.new()
	_confirm_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_confirm_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.color = Color(0.005, 0.02, 0.06, 0.86)
	_confirm_overlay.visible = false
	_confirm_overlay.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _confirm_panel == null or not _confirm_panel.get_global_rect().has_point(ev.global_position):
				SfxPlayer.play("ui_move", 0.04, -7.0)
				_close_quit_confirm()
	)
	add_child(_confirm_overlay)

	var center := CenterContainer.new()
	_confirm_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_overlay.add_child(center)

	var panel := PanelContainer.new()
	_confirm_panel = panel
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#f59e0b"), 22, 26))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = GameState.t("confirm_quit_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 26, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	var body := Label.new()
	body.text = GameState.t("confirm_quit_body")
	body.custom_minimum_size = Vector2(500.0, 0.0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(body, 17, false)
	body.add_theme_color_override("font_color", Color("#e0f2fe"))
	vbox.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	GameState.apply_row_dir(btn_row)
	vbox.add_child(btn_row)

	_confirm_stay_btn = _make_btn(GameState.t("confirm_stay"), Color("#0284c7"), true, 200.0)
	_confirm_stay_btn.focus_mode = Control.FOCUS_ALL
	_confirm_stay_btn.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_close_quit_confirm()
	)
	btn_row.add_child(_confirm_stay_btn)

	_confirm_leave_btn = _make_btn(GameState.t("confirm_leave"), Color("#dc2626"), false, 200.0)
	_confirm_leave_btn.focus_mode = Control.FOCUS_ALL
	_confirm_leave_btn.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -6.0)
		GameState.arcade_tree.clear()
		GameState.arcade_current_node = {}
		_confirm_overlay.visible = false
		back_to_main_menu.emit()
	)
	btn_row.add_child(_confirm_leave_btn)


func _open_quit_confirm() -> void:
	if _confirm_overlay == null:
		return
	_sync_viewport_layout()
	for b in [_btn_primary, _btn_secondary, _btn_tertiary]:
		if b != null:
			b.focus_mode = Control.FOCUS_NONE
	_confirm_overlay.visible = true
	move_child(_confirm_overlay, -1)
	SfxPlayer.play("ui_move", 0.04, -7.0)
	if _confirm_stay_btn != null:
		_confirm_stay_btn.grab_focus()


func _close_quit_confirm() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if mode == Mode.ENDING:
		for b in [_btn_primary, _btn_secondary, _btn_tertiary]:
			if b != null:
				b.focus_mode = Control.FOCUS_ALL
		if _btn_primary != null:
			_btn_primary.grab_focus()


## Switches the Arcade hub between MAP, DIALOGUE, RELIC, and ENDING modes and rebuilds buttons/BGM.
func _switch_mode(new_mode: int) -> void:
	mode = new_mode
	_mode_t = 0.0
	_line_t = 0.0
	_hovered_active = false
	_hovered_relic = -1
	_hovered_owned_relic = -1
	if mode == Mode.MAP:
		var depth: int = clampi(GameState.arcade_stage, 0, maxi(GameState.arcade_tree.size() - 1, 0))
		if not GameState.arcade_tree.is_empty():
			GameState.arcade_current_node = GameState.arcade_tree[depth]
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.DIALOGUE:
		dialogue_lines = ArcadeData.get_prefight_dialogue(GameState.p1_fighter_id, GameState.arcade_current_node)
		dialogue_idx = 0
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.RELIC:
		var cur_node: Dictionary = GameState.arcade_current_node
		var boost: bool = bool(cur_node.get("rare_reward", false)) or bool(cur_node.get("is_sub_boss", false))
		relic_choices = ArcadeData.roll_relic_choices(GameState.arcade_relics, boost)
		relic_focus = mini(1, maxi(relic_choices.size() - 1, 0))
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.ENDING:
		ending_data = ArcadeData.get_ending(GameState.p1_fighter_id)
		final_rank = ArcadeData.compute_rank(GameState.arcade_score, GameState.arcade_continues_used, GameState.ai_difficulty)
		SfxPlayer.play_bgm("arcade_ending")
	_rebuild_buttons()
	queue_redraw()


func _begin_next_stage_flow() -> void:
	if GameState.arcade_skip_dialogues:
		SfxPlayer.play("round_bell", 0.03, -5.0)
		launch_stage_battle.emit()
	else:
		SfxPlayer.play("ui_confirm", 0.04, -5.0)
		_switch_mode(Mode.DIALOGUE)


func _rebuild_buttons() -> void:
	for c in get_children():
		if c != _confirm_overlay:
			c.queue_free()

	_action_bar = HBoxContainer.new()
	_action_bar.position = Vector2(180.0, 646.0)
	_action_bar.size = Vector2(920.0, 56.0)
	_action_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_bar.add_theme_constant_override("separation", 18)
	GameState.apply_row_dir(_action_bar)
	add_child(_action_bar)

	if mode == Mode.MAP:
		_btn_primary = _make_btn(GameState.t("map_descend"), Color("#059669"), true, 240.0)
		_btn_primary.pressed.connect(_begin_next_stage_flow)
		var dlg_txt: String = GameState.t("skip_dialogues_on" if GameState.arcade_skip_dialogues else "skip_dialogues_off")
		_btn_tertiary = _make_btn(dlg_txt, Color("#0284c7") if GameState.arcade_skip_dialogues else Color("#334155"), false, 170.0)
		_btn_tertiary.pressed.connect(func():
			GameState.arcade_skip_dialogues = not GameState.arcade_skip_dialogues
			GameState.save_progress()
			SfxPlayer.play("ui_move", 0.04, -6.0)
			_rebuild_buttons()
			queue_redraw()
		)
		if _is_run_in_progress():
			_btn_secondary = _make_btn(GameState.t("quit_arcade_btn"), Color("#475569"), false, 180.0)
			_btn_secondary.pressed.connect(_open_quit_confirm)
		else:
			_btn_secondary = _make_btn(GameState.t("back"), Color("#475569"), false, 160.0)
			_btn_secondary.pressed.connect(func():
				SfxPlayer.play("ui_move", 0.04, -6.0)
				back_to_char_select.emit()
			)
		_action_bar.add_child(_btn_primary)
		_action_bar.add_child(_btn_tertiary)
		_action_bar.add_child(_btn_secondary)
	elif mode == Mode.DIALOGUE:
		_btn_primary = _make_btn(GameState.t("next_line"), Color("#0284c7"), true, 210.0)
		_btn_primary.pressed.connect(_advance_dialogue)
		_btn_secondary = _make_btn(GameState.t("skip_dialogue"), Color("#475569"), false, 150.0)
		_btn_secondary.pressed.connect(func():
			SfxPlayer.play("round_bell", 0.03, -5.0)
			launch_stage_battle.emit()
		)
		_action_bar.add_child(_btn_primary)
		_action_bar.add_child(_btn_secondary)
	elif mode == Mode.RELIC:
		_btn_primary = _make_btn(GameState.t("to_relics"), Color("#d97706"), true, 260.0)
		_btn_primary.pressed.connect(func():
			_pick_relic(relic_focus)
		)
		_action_bar.add_child(_btn_primary)
	elif mode == Mode.ENDING:
		_btn_primary = _make_btn(GameState.t("restart_arcade"), Color("#059669"), true, 200.0)
		_btn_primary.focus_mode = Control.FOCUS_ALL
		_btn_primary.pressed.connect(func():
			SfxPlayer.play("ui_confirm", 0.04, -5.0)
			GameState.start_arcade_run(GameState.p1_fighter_id)
			_switch_mode(Mode.MAP)
		)
		_btn_secondary = _make_btn(GameState.t("char_select"), Color("#0284c7"), false, 190.0)
		_btn_secondary.focus_mode = Control.FOCUS_ALL
		_btn_secondary.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.04, -6.0)
			back_to_char_select.emit()
		)
		_btn_tertiary = _make_btn(GameState.t("back_menu"), Color("#475569"), false, 180.0)
		_btn_tertiary.focus_mode = Control.FOCUS_ALL
		_btn_tertiary.pressed.connect(func():
			SfxPlayer.play("ui_move", 0.04, -6.0)
			back_to_main_menu.emit()
		)
		_action_bar.add_child(_btn_primary)
		_action_bar.add_child(_btn_secondary)
		_action_bar.add_child(_btn_tertiary)
		_btn_primary.grab_focus()
	if _confirm_overlay != null:
		move_child(_confirm_overlay, -1)


func _make_btn(txt: String, col: Color, is_primary: bool, min_w: float) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(min_w, 48.0)
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(btn, 18 if is_primary else 16, true)
	GameState.style_ocean_button(btn, col, 12, is_primary, Color("#fef9c3") if is_primary else Color("#f0f9ff"), 14, 8)
	return btn


func _advance_dialogue() -> void:
	if not dialogue_lines.is_empty():
		var is_he: bool = GameState.is_rtl()
		var line: Dictionary = dialogue_lines[clampi(dialogue_idx, 0, dialogue_lines.size() - 1)]
		var body_txt: String = str(line.get("text_he" if is_he else "text_en", ""))
		if int(floorf(_line_t * 62.0)) < body_txt.length():
			_line_t = 999.0
			SfxPlayer.play("ui_move", 0.04, -9.0)
			queue_redraw()
			return
	dialogue_idx += 1
	_line_t = 0.0
	if dialogue_idx >= dialogue_lines.size():
		SfxPlayer.play("round_bell", 0.03, -5.0)
		launch_stage_battle.emit()
	else:
		SfxPlayer.play("ui_move", 0.05, -7.0)
		queue_redraw()


func _pick_relic(idx: int) -> void:
	if relic_choices.is_empty():
		return
	var chosen: Dictionary = relic_choices[clampi(idx, 0, relic_choices.size() - 1)]
	GameState.arcade_relics.append(chosen)
	GameState.arcade_pending_relic = false
	SfxPlayer.play("trophy", 0.03, -4.0)
	if GameState.arcade_stage < ArcadeData.TOTAL_STAGES - 1:
		GameState.arcade_stage += 1
	_switch_mode(Mode.MAP)


func _gui_input(event: InputEvent) -> void:
	if _confirm_overlay != null and _confirm_overlay.visible:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		if mode == Mode.MAP:
			_hovered_active = _active_card_rect.has_point(mp)
			_hovered_owned_relic = -1
			for bi in range(_owned_relic_rects.size()):
				if _owned_relic_rects[bi].has_point(mp):
					_hovered_owned_relic = bi
					break
		elif mode == Mode.RELIC:
			_hovered_relic = -1
			for i in range(_relic_rects.size()):
				if _relic_rects[i].has_point(mp):
					_hovered_relic = i
					break
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		if mode == Mode.MAP:
			for bi in range(_owned_relic_rects.size()):
				if _owned_relic_rects[bi].has_point(mp):
					_hovered_owned_relic = -1 if _hovered_owned_relic == bi else bi
					SfxPlayer.play("ui_move", 0.04, -8.0)
					queue_redraw()
					return
			if _hovered_owned_relic >= 0:
				_hovered_owned_relic = -1
				queue_redraw()
			if _active_card_rect.has_point(mp):
				_begin_next_stage_flow()
				return
		elif mode == Mode.DIALOGUE:
			if mp.y < 635.0:
				_advance_dialogue()
				return
		elif mode == Mode.RELIC:
			for i in range(_relic_rects.size()):
				if _relic_rects[i].has_point(mp):
					_pick_relic(i)
					return


func _process(dt: float) -> void:
	var vp_now: Vector2 = get_viewport_rect().size
	if vp_now.x >= 100.0 and vp_now != _last_vp:
		_sync_viewport_layout()
	anim_t += dt
	_mode_t += dt
	_line_t += dt
	if _confirm_overlay != null and _confirm_overlay.visible:
		if Input.is_action_just_pressed("ui_cancel"):
			SfxPlayer.play("ui_move", 0.04, -7.0)
			_close_quit_confirm()
		queue_redraw()
		return
	if mode == Mode.MAP:
		if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("menu_start"):
			_begin_next_stage_flow()
		elif Input.is_action_just_pressed("ui_cancel"):
			if _is_run_in_progress():
				_open_quit_confirm()
			else:
				SfxPlayer.play("ui_move", 0.04, -6.0)
				back_to_char_select.emit()
	elif mode == Mode.DIALOGUE:
		if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("menu_start"):
			_advance_dialogue()
		elif Input.is_action_just_pressed("ui_cancel"):
			SfxPlayer.play("round_bell", 0.03, -5.0)
			launch_stage_battle.emit()
	elif mode == Mode.RELIC:
		var rc: int = maxi(relic_choices.size(), 1)
		if Input.is_action_just_pressed("ui_left"):
			relic_focus = (relic_focus + rc - 1) % rc
			SfxPlayer.play("ui_move", 0.04, -7.0)
		elif Input.is_action_just_pressed("ui_right"):
			relic_focus = (relic_focus + 1) % rc
			SfxPlayer.play("ui_move", 0.04, -7.0)
		elif Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("menu_start"):
			_pick_relic(relic_focus)
	elif mode == Mode.ENDING:
		if Input.is_action_just_pressed("ui_cancel"):
			back_to_main_menu.emit()
	queue_redraw()


func _get_fighter_info(fid: int) -> Dictionary:
	if fid == 99:
		return FighterRoster.get_boss_kraken()
	return FighterRoster.get_by_id(fid)


## Scales and centers the 1280x720 hub within viewport safe-area insets and aligns the quit modal.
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
	if _confirm_overlay != null:
		_confirm_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_confirm_overlay.position = -position / s
		_confirm_overlay.size = vp / s
	if _confirm_center != null:
		_confirm_center.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_confirm_center.position = safe_r.position / s
		_confirm_center.size = safe_r.size / s


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var s: float = maxf(scale.x, 0.01)

	draw_set_transform(-position / s, 0.0, Vector2(1.0 / s, 1.0 / s))
	var cur_st_id: int = int(GameState.arcade_current_node.get("stage_id", 2)) if mode != Mode.ENDING else GameState.StageId.KRAKEN_THRONE
	var active_bg: Texture2D = _stage_bgs[clampi(cur_st_id, 0, maxi(_stage_bgs.size() - 1, 0))] if not _stage_bgs.is_empty() else bg_tex
	if active_bg == null:
		active_bg = bg_tex
	var depth_ratio: float = clampf(float(GameState.arcade_stage) / 7.0, 0.0, 1.0)
	var dim_alpha: float = lerpf(0.58, 0.76, depth_ratio)
	var ray_col := Color(0.28, 0.88, 1.0, 0.045)
	if cur_st_id == 1:
		ray_col = Color(0.45, 0.86, 0.72, 0.04)
	elif cur_st_id == 2:
		ray_col = Color(0.35, 0.65, 1.0, 0.04)
	elif cur_st_id >= 3:
		ray_col = Color(0.68, 0.35, 0.96, 0.045)
	if active_bg != null:
		var z: float = 1.015 + sin(anim_t * 0.4) * 0.008
		draw_texture_rect(active_bg, GameState.get_cover_bg_rect(vp, Vector2.ZERO, active_bg, z), false)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.012, 0.045, 0.12, dim_alpha))
	else:
		draw_rect(Rect2(Vector2.ZERO, vp), Color("#041426"))
	GameState.draw_ocean_atmosphere(self, vp, anim_t, ray_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var is_he: bool = GameState.is_rtl()
	var f_bold: Font = GameState.ui_font_bold
	var f_reg: Font = GameState.ui_font

	if mode == Mode.MAP:
		_draw_map_view(is_he, f_bold, f_reg)
	elif mode == Mode.DIALOGUE:
		_draw_dialogue_view(is_he, f_bold, f_reg)
	elif mode == Mode.RELIC:
		_draw_relic_view(is_he, f_bold, f_reg)
	elif mode == Mode.ENDING:
		_draw_ending_view(is_he, f_bold, f_reg)


func _node_center(depth: int, is_he: bool) -> Vector2:
	# 2-tier Descent Path inside center zone x=122..846 (mirrored smoothly for Hebrew RTL)
	var xs: Array[float] = [208.0, 388.0, 568.0, 748.0]
	var row: int = 0 if depth < 4 else 1
	var col: int = depth if row == 0 else (7 - depth)
	var x_ltr: float = xs[clampi(col, 0, 3)]
	var cx: float = (956.0 - x_ltr) if is_he else x_ltr
	var cy: float = 166.0 if row == 0 else 364.0
	return Vector2(cx, cy)


## Draws compact collected blessing icon badges inside row_rect, populating out_rects for hover/tap inspection.
func _draw_blessing_badges(row_rect: Rect2, relics: Array[Dictionary], is_he: bool, f_bold: Font, f_reg: Font, hovered_idx: int, out_rects: Array[Rect2]) -> void:
	out_rects.clear()
	if relics.is_empty():
		return
	var aa: bool = not OS.has_feature("web")
	var cnt: int = relics.size()
	var gap: float = 10.0
	var max_bw: float = minf(240.0, (row_rect.size.x - float(maxi(cnt - 1, 0)) * gap) / float(cnt))
	var bw: float = maxf(130.0, max_bw)
	var bh: float = row_rect.size.y
	var total_w: float = float(cnt) * bw + float(cnt - 1) * gap
	var start_x: float = row_rect.position.x + (row_rect.size.x - total_w) * 0.5
	for i in range(cnt):
		var rel: Dictionary = relics[i]
		var slot: int = (cnt - 1 - i) if is_he else i
		var br := Rect2(start_x + float(slot) * (bw + gap), row_rect.position.y, bw, bh)
		out_rects.append(br)
		var rc: Color = rel.get("color", Color("#38bdf8"))
		var is_hov: bool = (i == hovered_idx)
		var bg: Color = Color(0.06, 0.14, 0.28, 0.96) if is_hov else Color(0.02, 0.065, 0.15, 0.88)
		GameState.draw_ocean_card(self, br, bg, Color("#ffd166") if is_hov else rc, 12, 2 if is_hov else 1, 6 if is_hov else 2)
		var icon_x: float = (br.end.x - 24.0) if is_he else (br.position.x + 24.0)
		var icon_c := Vector2(icon_x, br.get_center().y)
		draw_circle(icon_c, 16.0, Color(rc.r, rc.g, rc.b, 0.24))
		draw_arc(icon_c, 16.0, 0.0, TAU, 16, rc, 1.8, aa)
		GameState.draw_vector_icon(self, str(rel.get("icon", "star")), icon_c, 9.5, Color.WHITE, aa)
		var tx_x: float = (br.position.x + 8.0) if is_he else (br.position.x + 48.0)
		var tx_w: float = br.size.x - 56.0
		var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
		var r_name: String = str(rel["name_he" if is_he else "name_en"])
		var r_short: String = str(rel.get("stat_short_he" if is_he else "stat_short_en", ""))
		GameState.draw_ui_text(self, f_bold, Vector2(tx_x, br.position.y + bh * 0.44), r_name, align, tx_w, 13, Color.WHITE)
		GameState.draw_ui_text(self, f_reg, Vector2(tx_x, br.position.y + bh * 0.78), r_short, align, tx_w, 12, rc)

	# Floating tooltip for hovered/tapped blessing badge
	if hovered_idx >= 0 and hovered_idx < relics.size() and hovered_idx < out_rects.size():
		var h_rel: Dictionary = relics[hovered_idx]
		var anchor: Rect2 = out_rects[hovered_idx]
		var rc_t: Color = h_rel.get("color", Color("#ffd166"))
		var tip_w: float = 340.0
		var tip_h: float = 82.0
		var tip_x: float = clampf(anchor.get_center().x - tip_w * 0.5, 24.0, 1256.0 - tip_w)
		var tip_y: float = maxf(20.0, anchor.position.y - tip_h - 10.0)
		var tip_r := Rect2(tip_x, tip_y, tip_w, tip_h)
		GameState.draw_ocean_card(self, tip_r, Color(0.015, 0.05, 0.13, 0.97), rc_t, 12, 2, 12)
		var align_t := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
		var t_nm: String = str(h_rel["name_he" if is_he else "name_en"])
		var t_ds: String = str(h_rel["desc_he" if is_he else "desc_en"])
		GameState.draw_ui_text(self, f_bold, Vector2(tip_r.position.x + 12.0, tip_r.position.y + 24.0), t_nm, align_t, tip_w - 24.0, 15, rc_t)
		GameState.draw_ui_multiline(self, f_reg, Vector2(tip_r.position.x + 12.0, tip_r.position.y + 48.0), t_ds, align_t, tip_w - 24.0, 13, 2, Color("#f0f9ff"))


## Draws the Abyssal Depth Descent map: vertical depth gauge, 8-stage node path, encounter spotlight, and blessing badges.
func _draw_map_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	var aa: bool = not OS.has_feature("web")
	# Header pill
	GameState.draw_ocean_card(self, Rect2(220.0, 14.0, 840.0, 44.0), Color(0.02, 0.075, 0.165, 0.88), Color(0.22, 0.74, 0.97, 0.6), 16, 2, 10)
	GameState.draw_ui_text(self, f_bold, Vector2(232.0, 43.0), GameState.t("map_title"), HORIZONTAL_ALIGNMENT_CENTER, 816.0, 21, Color("#ffd166"))

	var tree: Array[Dictionary] = GameState.arcade_tree
	var cur_d: int = clampi(GameState.arcade_stage, 0, maxi(tree.size() - 1, 0))
	var cnode: Dictionary = GameState.arcade_current_node
	_active_card_rect = Rect2()

	# 1. Left Vertical Abyssal Depth Gauge (x=22..106, y=72..614)
	var gauge_card := Rect2(22.0, 72.0, 84.0, 542.0)
	GameState.draw_ocean_card(self, gauge_card, Color(0.015, 0.055, 0.135, 0.88), Color(0.22, 0.74, 0.97, 0.48), 16, 2, 8)
	GameState.draw_ui_text(self, f_bold, Vector2(gauge_card.position.x + 4.0, gauge_card.position.y + 24.0), GameState.t("depth_label"), HORIZONTAL_ALIGNMENT_CENTER, gauge_card.size.x - 8.0, 12, Color("#7dd3fc"))
	var trk_x: float = gauge_card.position.x + 26.0
	var trk_top: float = gauge_card.position.y + 46.0
	var trk_bot: float = gauge_card.end.y - 42.0
	draw_line(Vector2(trk_x, trk_top), Vector2(trk_x, trk_bot), Color(0.15, 0.28, 0.44, 0.75), 5.0, aa)
	var cur_y_trk: float = lerpf(trk_top, trk_bot, float(cur_d) / 7.0)
	draw_line(Vector2(trk_x, trk_top), Vector2(trk_x, cur_y_trk), Color("#38bdf8"), 5.0, aa)
	for td in range(mini(tree.size(), 8)):
		var ty: float = lerpf(trk_top, trk_bot, float(td) / 7.0)
		var tc: Color = Color("#ffd166") if td == cur_d else (Color("#4ade80") if td < cur_d else Color("#64748b"))
		draw_circle(Vector2(trk_x, ty), 5.5 if td == cur_d else 4.0, tc)
		if td == cur_d:
			var dp_r: float = 8.0 + sin(anim_t * 5.0) * 2.0
			draw_arc(Vector2(trk_x, ty), dp_r, 0.0, TAU, 14, Color("#ffd166"), 1.8, aa)
		var d_m: String = str(tree[td].get("depth_m", ""))
		GameState.draw_ui_text(self, f_bold, Vector2(trk_x + 9.0, ty + 4.0), d_m, HORIZONTAL_ALIGNMENT_LEFT, 48.0, 10, tc, TextServer.DIRECTION_LTR)
	var cur_depth_m: String = str(cnode.get("depth_m", "-40m"))
	GameState.draw_ui_text(self, f_bold, Vector2(gauge_card.position.x + 4.0, gauge_card.end.y - 12.0), cur_depth_m, HORIZONTAL_ALIGNMENT_CENTER, gauge_card.size.x - 8.0, 13, Color("#ffd166"), TextServer.DIRECTION_LTR)

	# 2. Central 8-Node Descent Path + Glowing Ocean-Current Streamlines (x=122..846, y=72..468)
	var map_panel := Rect2(120.0, 72.0, 728.0, 396.0)
	GameState.draw_ocean_card(self, map_panel, Color(0.015, 0.055, 0.13, 0.62), Color(0.22, 0.74, 0.97, 0.35), 18, 1, 6)

	for d in range(tree.size() - 1):
		var p0: Vector2 = _node_center(d, is_he)
		var p1: Vector2 = _node_center(d + 1, is_he)
		var is_cleared_seg: bool = (d < cur_d - 1)
		var is_leading_seg: bool = (d == cur_d - 1)
		var l_col: Color = Color("#4ade80", 0.85) if is_cleared_seg else (Color("#ffd166", 0.90) if is_leading_seg else Color(0.24, 0.62, 0.88, 0.48))
		draw_line(p0, p1, l_col, 4.0 if (is_cleared_seg or is_leading_seg) else 2.5, aa)
		if d == cur_d or is_leading_seg:
			var flow_t: float = fmod(anim_t * 0.85, 1.0)
			var orb_p: Vector2 = p0.lerp(p1, flow_t)
			draw_circle(orb_p, 4.5, Color("#ffd166"))

	var p1_id_cur: int = GameState.p1_fighter_id
	var p1_tex: Texture2D = portraits.get(p1_id_cur, null)
	for d in range(tree.size()):
		var nd: Dictionary = tree[d]
		var center: Vector2 = _node_center(d, is_he)
		var is_boss_node: bool = bool(nd.get("is_boss", false)) or (d == tree.size() - 1)
		var card_w: float = 170.0 if is_boss_node else 160.0
		var card_h: float = 156.0 if is_boss_node else 146.0
		var r := Rect2(center.x - card_w * 0.5, center.y - card_h * 0.5, card_w, card_h)
		var is_done: bool = (d < cur_d)
		var is_cur: bool = (d == cur_d)
		if is_cur:
			if _hovered_active:
				r.position.y -= 4.0
			_active_card_rect = r

		var border_c: Color = Color("#334155")
		var bg_c: Color = Color(0.025, 0.08, 0.17, 0.90)
		if is_cur:
			border_c = Color("#ffd166")
			bg_c = Color(0.06, 0.16, 0.30, 0.97)
		elif is_done:
			border_c = Color("#4ade80")
			bg_c = Color(0.03, 0.14, 0.12, 0.92)
		elif is_boss_node:
			border_c = Color("#f43f5e")
			bg_c = Color(0.11, 0.03, 0.11, 0.94)
		elif str(nd.get("kind", "")) == "sub_boss":
			border_c = Color("#c084fc")
		elif str(nd.get("kind", "")) == "rival":
			border_c = Color("#fb923c")
		elif str(nd.get("kind", "")) == "trial":
			border_c = Color("#38bdf8")

		GameState.draw_ocean_card(self, r, bg_c, border_c, 14, 3 if is_cur else 2, 12 if is_cur else 5)
		if is_cur:
			var pulse_a: float = 0.55 + 0.35 * sin(anim_t * 5.0)
			GameState.draw_ocean_card(self, r.grow(4.5), Color(0, 0, 0, 0), Color(1.0, 0.84, 0.25, pulse_a), 17, 2, 0)

		# Mini top strip: stage # + depth + milestone/trial glyph
		var top_bar := Rect2(r.position.x + 8.0, r.position.y + 6.0, r.size.x - 16.0, 22.0)
		GameState.draw_ocean_card(self, top_bar, Color(0.015, 0.045, 0.11, 0.72), Color(border_c.r, border_c.g, border_c.b, 0.42), 7, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(top_bar.position.x + 6.0, top_bar.position.y + 16.0), "#%d" % (d + 1), HORIZONTAL_ALIGNMENT_LEFT, 36.0, 12, Color("#ffd166") if is_cur else Color("#e0f2fe"), TextServer.DIRECTION_LTR)
		GameState.draw_ui_text(self, f_bold, Vector2(top_bar.position.x + 6.0, top_bar.position.y + 16.0), str(nd.get("depth_m", "")), HORIZONTAL_ALIGNMENT_RIGHT, top_bar.size.x - 12.0, 11, Color("#7dd3fc"), TextServer.DIRECTION_LTR)
		if not is_done and ArcadeData.grants_relic_after_stage(d):
			GameState.draw_vector_icon(self, "star", Vector2(top_bar.get_center().x - 8.0, top_bar.get_center().y), 6.5, Color("#ffd166"), aa)

		# Centered opponent portrait inside node
		var fid: int = int(nd["fighter_id"])
		var fdata: Dictionary = _get_fighter_info(fid)
		var psz: float = 72.0 if is_boss_node else 68.0
		var pr := Rect2(r.get_center().x - psz * 0.5, r.position.y + 34.0, psz, psz)
		var ptex: Texture2D = portraits.get(fid, null)
		if ptex != null:
			draw_texture_rect(ptex, pr, false, Color.WHITE if (is_cur or is_done) else Color(0.78, 0.84, 0.92, 0.90))
		GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), border_c, 9, 2, 0)

		# Player diver chip pinned on active stage node
		if is_cur and p1_tex != null:
			var p1_chip := Rect2(r.position.x - 8.0, r.position.y + 24.0, 32.0, 32.0)
			draw_texture_rect(p1_tex, p1_chip, false)
			GameState.draw_ocean_card(self, p1_chip, Color(0, 0, 0, 0), Color("#38bdf8"), 6, 2, 0)

		var nm_txt: String = ("אביסוס" if is_he else "ABYSSOS") if fid == 99 else GameState.get_short_fighter_name(str(fdata.get("codename", "")), is_he)
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 8.0, pr.end.y + 18.0), nm_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 14, Color.WHITE)

		var kind_s: String = str(nd.get("kind", "normal"))
		var tag_txt: String = GameState.t("stage_%d" % int(nd["stage_id"]))
		var tag_col: Color = Color("#bae6fd")
		if is_done:
			tag_txt = "הובס" if is_he else "CLEARED"
			tag_col = Color("#4ade80")
		elif is_cur:
			tag_txt = "◄ הבא" if is_he else "► NEXT"
			tag_col = Color("#ffd166")
		elif kind_s == "trial":
			tag_txt = "♦ %s" % ("אתגר" if is_he else "TRIAL")
			tag_col = Color("#38bdf8")
		elif kind_s == "rival":
			tag_txt = "יריב מושבע" if is_he else "RIVAL"
			tag_col = Color("#fb923c")
		elif kind_s == "sub_boss":
			tag_txt = GameState.t("sub_boss_tag")
			tag_col = Color("#c084fc")
		elif kind_s == "boss":
			tag_txt = "בוס סופי" if is_he else "FINAL BOSS"
			tag_col = Color("#f43f5e")
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 8.0, r.end.y - 10.0), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 11, tag_col)

	# 3. Right "Next Encounter" Spotlight Card (x=864..1258, y=72..468)
	var spot_r := Rect2(864.0, 72.0, 394.0, 396.0)
	var cfid: int = int(cnode.get("fighter_id", 1))
	var cfdata: Dictionary = _get_fighter_info(cfid)
	var spot_col: Color = Color("#f43f5e") if bool(cnode.get("is_boss", false)) else Color("#ffd166")
	GameState.draw_ocean_card(self, spot_r, Color(0.02, 0.075, 0.165, 0.92), spot_col, 18, 2, 12)

	GameState.draw_ui_text(self, f_bold, Vector2(spot_r.position.x + 16.0, spot_r.position.y + 30.0), GameState.t("next_encounter"), HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT, spot_r.size.x - 32.0, 14, spot_col)
	GameState.draw_ui_text(self, f_bold, Vector2(spot_r.position.x + 16.0, spot_r.position.y + 30.0), str(cnode.get("depth_m", "")), HORIZONTAL_ALIGNMENT_LEFT if is_he else HORIZONTAL_ALIGNMENT_RIGHT, spot_r.size.x - 32.0, 14, Color("#7dd3fc"), TextServer.DIRECTION_LTR)

	var c_port := Rect2(spot_r.get_center().x - 68.0, spot_r.position.y + 44.0, 136.0, 136.0)
	var opp_c: Color = cfdata.get("colors", {}).get("accent", spot_col)
	draw_circle(c_port.get_center(), 78.0, Color(opp_c.r, opp_c.g, opp_c.b, 0.16))
	if portraits.get(cfid, null) != null:
		draw_texture_rect(portraits[cfid], c_port, false)
	GameState.draw_ocean_card(self, c_port, Color(0, 0, 0, 0), opp_c, 12, 3, 6)

	var title_k: String = "title_he" if is_he else "title_en"
	var name_k: String = "name_he" if is_he else "name_en"
	GameState.draw_ui_text(self, f_bold, Vector2(spot_r.position.x + 14.0, c_port.end.y + 26.0), str(cfdata.get(name_k, "")), HORIZONTAL_ALIGNMENT_CENTER, spot_r.size.x - 28.0, 21, Color.WHITE)
	var st_sub: String = "%s  •  %s" % [str(cnode.get(title_k, "")), GameState.t("stage_%d" % int(cnode.get("stage_id", 0)))]
	GameState.draw_ui_text(self, f_bold, Vector2(spot_r.position.x + 14.0, c_port.end.y + 50.0), st_sub, HORIZONTAL_ALIGNMENT_CENTER, spot_r.size.x - 28.0, 13, Color("#bae6fd"))

	var call_box := Rect2(spot_r.position.x + 16.0, spot_r.position.y + 244.0, spot_r.size.x - 32.0, 96.0)
	var mod_id: String = str(cnode.get("modifier", ""))
	var call_col: Color = Color("#38bdf8")
	var call_hdr: String = GameState.t("blessing_ahead") if ArcadeData.grants_relic_after_stage(cur_d) else GameState.t("arcade_banner")
	var call_body: String = str(cfdata.get("role_he" if is_he else "role_en", ""))
	if mod_id != "":
		var minfo: Dictionary = ArcadeData.get_modifier_info(mod_id)
		call_col = minfo.get("col", Color("#fbbf24"))
		call_hdr = "♦ " + str(minfo["name_he" if is_he else "name_en"])
		call_body = str(minfo["desc_he" if is_he else "desc_en"])
	elif str(cnode.get("kind", "")) == "boss":
		call_col = Color("#f43f5e")
		call_hdr = GameState.t("boss_intro")
		call_body = str(cfdata["desc_he" if is_he else "desc_en"])
	elif ArcadeData.grants_relic_after_stage(cur_d):
		call_col = Color("#4ade80")
	GameState.draw_ocean_card(self, call_box, Color(0.015, 0.045, 0.11, 0.85), call_col, 12, 1, 0)
	GameState.draw_ui_text(self, f_bold, Vector2(call_box.position.x + 12.0, call_box.position.y + 24.0), call_hdr, HORIZONTAL_ALIGNMENT_CENTER, call_box.size.x - 24.0, 14, call_col)
	GameState.draw_ui_multiline(self, f_reg, Vector2(call_box.position.x + 12.0, call_box.position.y + 46.0), call_body, HORIZONTAL_ALIGNMENT_CENTER, call_box.size.x - 24.0, 13, 3, Color("#e0f2fe"))

	# Score & Continues Mini Pills inside Spotlight footer
	var pill_w: float = (spot_r.size.x - 42.0) * 0.5
	for si in range(2):
		var px_s: float = spot_r.position.x + 16.0 + float(si) * (pill_w + 10.0)
		var pr_s := Rect2(px_s, spot_r.end.y - 44.0, pill_w, 32.0)
		var pc_s: Color = Color("#ffd166") if si == 0 else Color("#4ade80")
		var pt_s: String = ("%s: %d" % [GameState.t("score"), GameState.arcade_score]) if si == 0 else ("%s: %d" % [GameState.t("continues_left"), GameState.arcade_continues])
		GameState.draw_ocean_card(self, pr_s, Color(0.015, 0.045, 0.10, 0.88), Color(pc_s.r, pc_s.g, pc_s.b, 0.55), 9, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(px_s + 6.0, pr_s.position.y + 22.0), pt_s, HORIZONTAL_ALIGNMENT_CENTER, pill_w - 12.0, 14, pc_s)

	# 4. Interactive Collected Blessings Strip (x=120..1258, y=482..614)
	var rel_bar := Rect2(120.0, 482.0, 1138.0, 132.0)
	GameState.draw_ocean_card(self, rel_bar, Color(0.02, 0.075, 0.165, 0.90), Color("#38bdf8"), 16, 2, 8)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
	GameState.draw_ui_text(self, f_bold, Vector2(rel_bar.position.x + 18.0, rel_bar.position.y + 26.0), GameState.t("active_blessings"), align, rel_bar.size.x - 36.0, 16, Color("#ffd166"))

	var leg_x: float = (rel_bar.position.x + 22.0) if is_he else (rel_bar.end.x - 240.0)
	GameState.draw_vector_icon(self, "star", Vector2(leg_x + 8.0, rel_bar.position.y + 19.0), 6.0, Color("#ffd166"), aa)
	var leg_txt: String = "ברכה   |   ♦ אתגר" if is_he else "Blessing   |   ♦ Trial"
	GameState.draw_ui_text(self, f_bold, Vector2(leg_x + 20.0, rel_bar.position.y + 24.0), leg_txt, HORIZONTAL_ALIGNMENT_LEFT, 200.0, 13, Color("#bae6fd"))

	_owned_relic_rects.clear()
	if GameState.arcade_relics.is_empty():
		GameState.draw_ui_text(self, f_reg, Vector2(rel_bar.position.x + 20.0, rel_bar.position.y + 82.0), GameState.t("no_blessings_yet"), HORIZONTAL_ALIGNMENT_CENTER, rel_bar.size.x - 40.0, 16, Color("#94a3b8"))
	else:
		_draw_blessing_badges(Rect2(rel_bar.position.x + 16.0, rel_bar.position.y + 38.0, rel_bar.size.x - 32.0, 62.0), GameState.arcade_relics, is_he, f_bold, f_reg, _hovered_owned_relic, _owned_relic_rects)
		GameState.draw_ui_text(self, f_reg, Vector2(rel_bar.position.x + 20.0, rel_bar.end.y - 10.0), GameState.t("tap_blessing_hint"), HORIZONTAL_ALIGNMENT_CENTER, rel_bar.size.x - 40.0, 12, Color("#7dd3fc"))


func _draw_dialogue_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	var cnode: Dictionary = GameState.arcade_current_node
	var p1_id: int = GameState.p1_fighter_id
	var p2_id: int = int(cnode.get("fighter_id", 1))
	var p1_data: Dictionary = _get_fighter_info(p1_id)
	var p2_data: Dictionary = _get_fighter_info(p2_id)
	var line: Dictionary = dialogue_lines[clampi(dialogue_idx, 0, maxi(dialogue_lines.size() - 1, 0))] if not dialogue_lines.is_empty() else {}
	var spk: String = str(line.get("speaker", "narrator"))

	# Stage title pill
	var title_k: String = "title_he" if is_he else "title_en"
	GameState.draw_ocean_card(self, Rect2(310.0, 26.0, 660.0, 44.0), Color(0.02, 0.075, 0.165, 0.88), Color("#ffd166"), 14, 2, 8)
	GameState.draw_ui_text(self, f_bold, Vector2(320.0, 56.0), str(cnode.get(title_k, "")), HORIZONTAL_ALIGNMENT_CENTER, 640.0, 22, Color("#ffd166"))

	# Animated slide-in + speaker focus pop
	var slide_e: float = 1.0 - pow(1.0 - clampf(_mode_t / 0.28, 0.0, 1.0), 3.0)
	var off1: float = -150.0 * (1.0 - slide_e)
	var off2: float = 150.0 * (1.0 - slide_e)
	var p1_active: bool = (spk == "p1")
	var p2_active: bool = (spk == "p2")
	var p1_sz: float = 282.0 if p1_active else 264.0
	var p2_sz: float = 282.0 if p2_active else 264.0
	var r1 := Rect2(275.0 - p1_sz * 0.5 + off1, 243.0 - p1_sz * 0.5, p1_sz, p1_sz)
	var r2 := Rect2(1005.0 - p2_sz * 0.5 + off2, 243.0 - p2_sz * 0.5, p2_sz, p2_sz)

	GameState.draw_ocean_card(self, r1.grow(8.0), Color(0.02, 0.08, 0.18, 0.90), Color("#38bdf8") if p1_active else Color(0.22, 0.42, 0.62, 0.45), 18, 4 if p1_active else 2, 16 if p1_active else 4)
	if portraits.get(p1_id, null) != null:
		draw_texture_rect(portraits[p1_id], r1, false, Color.WHITE if p1_active else Color(0.68, 0.72, 0.80, 0.78))

	GameState.draw_ocean_card(self, r2.grow(8.0), Color(0.06, 0.04, 0.14, 0.90), Color("#f43f5e") if p2_active else Color(0.45, 0.28, 0.40, 0.45), 18, 4 if p2_active else 2, 16 if p2_active else 4)
	if portraits.get(p2_id, null) != null:
		draw_texture_rect(portraits[p2_id], r2, false, Color.WHITE if p2_active else Color(0.68, 0.72, 0.80, 0.78))

	var vs_s: float = lerpf(0.7, 1.0, slide_e) + sin(anim_t * 3.5) * 0.02
	draw_set_transform(Vector2(640.0, 244.0), 0.0, Vector2(vs_s, vs_s))
	GameState.draw_ui_text(self, f_bold, Vector2(-80.0, 16.0), GameState.t("vs_word"), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 44, Color("#ffd166"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var name_k: String = "name_he" if is_he else "name_en"
	GameState.draw_ui_text(self, f_bold, Vector2(120.0 + off1, 412.0), str(p1_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 310.0, 18, Color("#7dd3fc"))
	GameState.draw_ui_text(self, f_bold, Vector2(850.0 + off2, 412.0), str(p2_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 310.0, 18, Color("#fda4af"))

	# Dialogue Speech Box with Typewriter Reveal
	var box := Rect2(130.0, 442.0, 1020.0, 178.0)
	var spk_col: Color = Color("#38bdf8") if p1_active else (Color("#f43f5e") if p2_active else Color("#ffd166"))
	GameState.draw_ocean_card(self, box, Color(0.02, 0.075, 0.165, 0.94), spk_col, 18, 3, 16)

	var spk_name: String = ""
	if spk == "p1":
		spk_name = str(p1_data[name_k])
	elif spk == "p2":
		spk_name = str(p2_data[name_k])
	else:
		spk_name = "קול המעמקים" if is_he else "VOICE OF THE DEEP"
	var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
	GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 28.0, box.position.y + 40.0), spk_name, align, box.size.x - 56.0, 22, spk_col)
	var full_body: String = str(line.get("text_he" if is_he else "text_en", ""))
	var rev_n: int = clampi(int(floorf(_line_t * 62.0)), 1, maxi(full_body.length(), 1))
	var shown_body: String = full_body.substr(0, rev_n) if full_body.length() > 0 else ""
	GameState.draw_ui_multiline(self, f_reg, Vector2(box.position.x + 28.0, box.position.y + 80.0), shown_body, align, box.size.x - 56.0, 22, 3, Color("#f0f9ff"))
	var step_ind: String = "%d / %d" % [dialogue_idx + 1, maxi(dialogue_lines.size(), 1)]
	GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 28.0, box.end.y - 16.0), step_ind, HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 56.0, 14, Color(0.75, 0.88, 0.98, 0.72))


## Draws the 3-card Abyssal Blessing draft screen at milestone stages (after Stages 2, 4, and 6).
func _draw_relic_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	GameState.draw_ocean_card(self, Rect2(200.0, 22.0, 880.0, 84.0), Color(0.02, 0.075, 0.165, 0.90), Color("#ffd166"), 18, 2, 12)
	GameState.draw_ui_text(self, f_bold, Vector2(220.0, 62.0), GameState.t("relic_title"), HORIZONTAL_ALIGNMENT_CENTER, 840.0, 27, Color("#ffd166"))
	GameState.draw_ui_text(self, f_reg, Vector2(220.0, 90.0), GameState.t("relic_sub"), HORIZONTAL_ALIGNMENT_CENTER, 840.0, 15, Color("#bae6fd"))

	# Owned Blessings strip so players draft synergies knowingly
	var dummy_rects: Array[Rect2] = []
	if not GameState.arcade_relics.is_empty():
		_draw_blessing_badges(Rect2(140.0, 118.0, 1000.0, 52.0), GameState.arcade_relics, is_he, f_bold, f_reg, -1, dummy_rects)

	var card_top: float = 186.0 if not GameState.arcade_relics.is_empty() else 146.0
	var card_h: float = 416.0 if GameState.arcade_relics.is_empty() else 402.0
	_relic_rects.clear()
	for i in range(relic_choices.size()):
		var rel: Dictionary = relic_choices[i]
		var is_rare: bool = bool(rel.get("rare", false))
		var is_foc: bool = (i == relic_focus) or (i == _hovered_relic)
		var pop_in: float = clampf((_mode_t - float(i) * 0.06) / 0.22, 0.0, 1.0)
		var rx: float = 115.0 + float(i) * 365.0
		var ry: float = card_top + (1.0 - pop_in) * 20.0 - (6.0 if is_foc else 0.0)
		var r := Rect2(rx, ry, 320.0, card_h)
		_relic_rects.append(r)

		var r_col: Color = rel["color"]
		var border_c: Color = Color("#ffd166") if is_foc else (Color("#facc15") if is_rare else r_col)
		var bg_c: Color = Color(0.06, 0.14, 0.28, 0.95) if is_foc else Color(0.025, 0.08, 0.18, 0.90)
		GameState.draw_ocean_card(self, r, bg_c, border_c, 20, 4 if is_foc else (3 if is_rare else 2), 16 if is_foc else 8)
		if is_rare:
			var r_glow: float = 0.28 + 0.18 * sin(anim_t * 4.5 + float(i))
			GameState.draw_ocean_card(self, r.grow(4.0), Color(0, 0, 0, 0), Color(1.0, 0.84, 0.28, r_glow), 22, 2, 0)

		# Tag pill
		var tag_r := Rect2(r.position.x + 85.0, r.position.y + 20.0, 150.0, 28.0)
		GameState.draw_ocean_card(self, tag_r, Color(r_col.r, r_col.g, r_col.b, 0.22), border_c, 12, 1, 0)
		var tag_txt: String = GameState.t("rare_tag") if is_rare else str(rel.get("tag", ""))
		GameState.draw_ui_text(self, f_bold, Vector2(tag_r.position.x, tag_r.position.y + 20.0), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, 14, border_c)

		# Bioluminescent emblem orb with crisp vector icon
		var orb_c := Vector2(r.position.x + r.size.x * 0.5, r.position.y + 118.0)
		draw_circle(orb_c, 54.0, Color(r_col.r, r_col.g, r_col.b, 0.18 + 0.06 * sin(anim_t * 3.5 + float(i))))
		draw_arc(orb_c, 44.0, 0.0, TAU, 24, r_col, 3.4, not OS.has_feature("web"))
		draw_circle(orb_c, 30.0, Color(r_col.r, r_col.g, r_col.b, 0.36))
		GameState.draw_vector_icon(self, str(rel.get("icon", "star")), orb_c, 25.0, Color.WHITE, not OS.has_feature("web"))

		var nm: String = str(rel["name_he"] if is_he else rel["name_en"])
		var stat_s: String = str(rel.get("stat_short_he" if is_he else "stat_short_en", ""))
		var ds: String = str(rel["desc_he"] if is_he else rel["desc_en"])
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 18.0, r.position.y + 214.0), nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 36.0, 22, Color.WHITE)
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 18.0, r.position.y + 248.0), stat_s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 36.0, 19, r_col)
		GameState.draw_ui_multiline(self, f_reg, Vector2(r.position.x + 22.0, r.position.y + 286.0), ds, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 44.0, 16, 4, Color("#e0f2fe"))


## Draws the champion epilogue card, run stats summary, winning build blessings, and animated S/A/B/C rank stamp.
func _draw_ending_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	var card := Rect2(95.0, 36.0, 1090.0, 594.0)
	GameState.draw_ocean_card(self, card, Color(0.025, 0.08, 0.18, 0.94), Color("#ffd166"), 24, 3, 22)

	var p1_id: int = GameState.p1_fighter_id
	var p1_data: Dictionary = _get_fighter_info(p1_id)
	var name_k: String = "name_he" if is_he else "name_en"

	# Left Portrait + Champion Gold Ribbon + Animated Rank Stamp Slam
	var pr := Rect2(142.0, 72.0, 264.0, 250.0)
	draw_circle(pr.get_center(), 144.0, Color(1.0, 0.84, 0.28, 0.14 + 0.04 * sin(anim_t * 3.0)))
	if portraits.get(p1_id, null) != null:
		draw_texture_rect(portraits[p1_id], pr, false)
	GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), Color("#ffd166"), 16, 4, 10)
	GameState.draw_ui_text(self, f_bold, Vector2(132.0, 354.0), str(p1_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 284.0, 22, Color.WHITE)

	if GameState.golden_unlocked:
		var gold_rib := Rect2(142.0, 366.0, 264.0, 26.0)
		GameState.draw_ocean_card(self, gold_rib, Color(0.28, 0.20, 0.02, 0.92), Color("#ffd166"), 9, 1, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(gold_rib.position.x + 8.0, gold_rib.position.y + 18.0), GameState.t("gold_unlocked"), HORIZONTAL_ALIGNMENT_CENTER, gold_rib.size.x - 16.0, 12, Color("#fde047"))

	var rk_box := Rect2(142.0, 402.0, 264.0, 194.0)
	var rk_col: Color = Color("#ffd166") if final_rank == "S" else (Color("#38bdf8") if final_rank == "A" else Color("#4ade80"))
	GameState.draw_ocean_card(self, rk_box, Color(0.015, 0.05, 0.12, 0.85), rk_col, 16, 2, 8)
	GameState.draw_ui_text(self, f_bold, Vector2(rk_box.position.x + 10.0, rk_box.position.y + 32.0), GameState.t("ending_rank"), HORIZONTAL_ALIGNMENT_CENTER, rk_box.size.x - 20.0, 18, Color("#bae6fd"))

	var slam_p: float = clampf(_mode_t / 0.36, 0.0, 1.0)
	var stamp_s: float = lerpf(2.2, 1.0, 1.0 - pow(1.0 - slam_p, 3.0))
	var stamp_piv := Vector2(rk_box.get_center().x, rk_box.position.y + 116.0)
	if slam_p > 0.65 and slam_p < 1.0:
		var ring_r: float = 52.0 + (slam_p - 0.65) * 180.0
		draw_arc(stamp_piv, ring_r, 0.0, TAU, 24, Color(rk_col.r, rk_col.g, rk_col.b, (1.0 - slam_p) * 1.8), 3.0, true)
	draw_set_transform(stamp_piv, 0.0, Vector2(stamp_s, stamp_s))
	GameState.draw_ui_text(self, f_bold, Vector2(-120.0, 34.0), final_rank, HORIZONTAL_ALIGNMENT_CENTER, 240.0, 102, rk_col, TextServer.DIRECTION_LTR)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Right Column: Cleared Banner + Epilogue Story + Stats + Winning Build Blessings
	var rx: float = 446.0
	var rw: float = 696.0
	var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
	GameState.draw_ui_text(self, f_bold, Vector2(rx, 86.0), GameState.t("ending_cleared"), align, rw, 20, Color("#4ade80"))
	var ep_title: String = str(ending_data.get("title_he" if is_he else "title_en", ""))
	GameState.draw_ui_text(self, f_bold, Vector2(rx, 126.0), ep_title, align, rw, 32, Color("#ffd166"))

	var story_box := Rect2(rx, 144.0, rw, 178.0)
	GameState.draw_ocean_card(self, story_box, Color(0.018, 0.055, 0.13, 0.82), Color(0.22, 0.74, 0.97, 0.45), 16, 1, 0)
	var ep_story: String = str(ending_data.get("story_he" if is_he else "story_en", ""))
	GameState.draw_ui_multiline(self, f_reg, Vector2(rx + 20.0, story_box.position.y + 34.0), ep_story, align, rw - 40.0, 18, 5, Color("#f0f9ff"))

	var st_box := Rect2(rx, 334.0, rw, 138.0)
	GameState.draw_ocean_card(self, st_box, Color(0.018, 0.055, 0.13, 0.82), Color(1.0, 0.82, 0.40, 0.45), 16, 1, 0)
	var lines: Array[String] = [
		"%s: %d   |   %s: %d" % [GameState.t("score"), GameState.arcade_score, "שיא ארקייד" if is_he else "High Score", GameState.arcade_high_score],
		"%s: %d   |   %s: %d" % [GameState.t("max_combo"), GameState.arcade_run_max_combo, GameState.t("stat_parries"), GameState.arcade_run_parries],
		"%s: %d   |   %s: %d / 8" % ["המשכים שנוצלו" if is_he else "Continues Used", GameState.arcade_continues_used, "תמנונים שהשלימו" if is_he else "Roster Cleared", GameState.arcade_cleared_ids.size()],
	]
	for li in range(lines.size()):
		GameState.draw_ui_text(self, f_bold, Vector2(rx + 20.0, st_box.position.y + 36.0 + float(li) * 38.0), lines[li], align, rw - 40.0, 17, Color("#e0f2fe"))

	var build_box := Rect2(rx, 484.0, rw, 112.0)
	GameState.draw_ocean_card(self, build_box, Color(0.018, 0.055, 0.13, 0.82), Color("#38bdf8"), 16, 1, 0)
	GameState.draw_ui_text(self, f_bold, Vector2(rx + 18.0, build_box.position.y + 24.0), GameState.t("ending_build_title"), align, rw - 36.0, 14, Color("#7dd3fc"))
	var end_rects: Array[Rect2] = []
	if GameState.arcade_relics.is_empty():
		GameState.draw_ui_text(self, f_reg, Vector2(rx + 18.0, build_box.position.y + 70.0), "--", HORIZONTAL_ALIGNMENT_CENTER, rw - 36.0, 16, Color("#64748b"))
	else:
		_draw_blessing_badges(Rect2(rx + 14.0, build_box.position.y + 36.0, rw - 28.0, 62.0), GameState.arcade_relics, is_he, f_bold, f_reg, -1, end_rects)
