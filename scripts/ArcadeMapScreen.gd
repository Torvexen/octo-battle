class_name ArcadeMapScreen
extends Control
## Interactive 8-Stage Abyssal Arcade Campaign Hub:
## Handles Abyssal Depth Map selection, Pre-Fight Story Dialogues, Abyssal Blessing (Relic) draft,
## and Unique Character Ending Epilogues with S/A/B/C Ranking.

signal launch_stage_battle
signal back_to_char_select
signal back_to_main_menu

enum Mode { MAP, DIALOGUE, RELIC, ENDING }

var mode: int = Mode.MAP
var initial_mode: int = Mode.MAP
var anim_t: float = 0.0
var bg_tex: Texture2D = null
var portraits: Dictionary = {} # fighter_id -> Texture2D
var roster: Array[Dictionary] = []

# Map state (8-Stage Single-Path Serpentine Progression)
var _active_card_rect: Rect2 = Rect2()
var _hovered_active: bool = false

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
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	_sync_viewport_layout()
	bg_tex = GameState.load_texture("res://assets/bg_abyssal_trench.jpg")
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
	_hovered_active = false
	_hovered_relic = -1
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
		_btn_primary.pressed.connect(func():
			SfxPlayer.play("ui_confirm", 0.04, -5.0)
			_switch_mode(Mode.DIALOGUE)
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
	dialogue_idx += 1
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
			if _active_card_rect.has_point(mp):
				SfxPlayer.play("ui_confirm", 0.04, -5.0)
				_switch_mode(Mode.DIALOGUE)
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
	if _confirm_overlay != null and _confirm_overlay.visible:
		if Input.is_action_just_pressed("ui_cancel"):
			SfxPlayer.play("ui_move", 0.04, -7.0)
			_close_quit_confirm()
		queue_redraw()
		return
	if mode == Mode.MAP:
		if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("menu_start"):
			SfxPlayer.play("ui_confirm", 0.04, -5.0)
			_switch_mode(Mode.DIALOGUE)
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
	if bg_tex != null:
		var z: float = 1.015 + sin(anim_t * 0.4) * 0.008
		draw_texture_rect(bg_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, bg_tex, z), false)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.05, 0.13, 0.72))
	else:
		draw_rect(Rect2(Vector2.ZERO, vp), Color("#041426"))
	GameState.draw_ocean_atmosphere(self, vp, anim_t, Color(0.35, 0.75, 1.0, 0.04))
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
	# Serpentine 2-row S-curve for 8 stages (Row 0: 1->2->3->4, Row 1: 5->6->7->8 Boss)
	var xs: Array[float] = [176.0, 485.0, 795.0, 1104.0]
	var row: int = 0 if depth < 4 else 1
	var col: int = depth if row == 0 else (7 - depth)
	var x_ltr: float = xs[clampi(col, 0, 3)]
	var cx: float = (1280.0 - x_ltr) if is_he else x_ltr
	var cy: float = 172.0 if row == 0 else 374.0
	return Vector2(cx, cy)


## Draws the serpentine 8-stage Arcade campaign map with rival badges, trial tags, and active stage highlight.
func _draw_map_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	# Header pill
	GameState.draw_ocean_card(self, Rect2(220.0, 14.0, 840.0, 46.0), Color(0.02, 0.075, 0.165, 0.88), Color(0.22, 0.74, 0.97, 0.6), 16, 2, 10)
	GameState.draw_ui_text(self, f_bold, Vector2(232.0, 45.0), GameState.t("map_title"), HORIZONTAL_ALIGNMENT_CENTER, 816.0, 22, Color("#ffd166"))

	var tree: Array[Dictionary] = GameState.arcade_tree
	var cur_d: int = clampi(GameState.arcade_stage, 0, maxi(tree.size() - 1, 0))
	_active_card_rect = Rect2()

	# Draw serpentine connecting ocean lines + directional chevrons (Stage 1 -> ... -> Stage 8 Boss)
	for d in range(tree.size() - 1):
		var p0: Vector2 = _node_center(d, is_he)
		var p1: Vector2 = _node_center(d + 1, is_he)
		var is_cleared_seg: bool = (d < cur_d - 1)
		var is_leading_seg: bool = (d == cur_d - 1)
		var l_col: Color = Color("#4ade80", 0.85) if is_cleared_seg else (Color("#ffd166", 0.90) if is_leading_seg else Color(0.24, 0.62, 0.88, 0.48))
		draw_line(p0, p1, l_col, 4.5 if (is_cleared_seg or is_leading_seg) else 3.0, true)
		# Directional midpoint chevron
		var mid: Vector2 = p0.lerp(p1, 0.5)
		var dir_v: Vector2 = (p1 - p0).normalized()
		var perp_v := Vector2(-dir_v.y, dir_v.x)
		var tip: Vector2 = mid + dir_v * 9.0
		var b_a: Vector2 = mid - dir_v * 6.0 + perp_v * 7.5
		var b_b: Vector2 = mid - dir_v * 6.0 - perp_v * 7.5
		draw_colored_polygon(PackedVector2Array([tip, b_a, b_b]), l_col)

	# Draw all 8 sequential stage cards
	for d in range(tree.size()):
		var nd: Dictionary = tree[d]
		var center: Vector2 = _node_center(d, is_he)
		var is_boss_node: bool = bool(nd.get("is_boss", false)) or (d == tree.size() - 1)
		var card_w: float = 244.0 if is_boss_node else 232.0
		var card_h: float = 166.0 if is_boss_node else 154.0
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

		GameState.draw_ocean_card(self, r, bg_c, border_c, 15, 3 if is_cur else 2, 12 if is_cur else 6)
		if is_cur:
			var pulse_a: float = 0.55 + 0.35 * sin(anim_t * 5.0)
			GameState.draw_ocean_card(self, r.grow(5.0), Color(0, 0, 0, 0), Color(1.0, 0.84, 0.25, pulse_a), 18, 2, 0)

		# Top strip inside card: Stage # and Depth (m)
		var st_badge: String = ("שלב %d" if is_he else "STAGE %d") % (d + 1)
		var dp_txt: String = str(nd.get("depth_m", ""))
		var top_bar := Rect2(r.position.x + 10.0, r.position.y + 8.0, r.size.x - 20.0, 24.0)
		GameState.draw_ocean_card(self, top_bar, Color(0.015, 0.045, 0.11, 0.72), Color(border_c.r, border_c.g, border_c.b, 0.45), 8, 1, 0)
		var has_blessing: bool = (not is_done and ArcadeData.grants_relic_after_stage(d))
		GameState.draw_ui_text(self, f_bold, Vector2(top_bar.position.x + 8.0, top_bar.position.y + 18.0), st_badge, HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT, top_bar.size.x - 16.0, 12, Color("#ffd166") if is_cur else Color("#e0f2fe"))
		if has_blessing:
			var bx_star: float = top_bar.position.x + top_bar.size.x * 0.5 - 12.0 if is_he else top_bar.position.x + top_bar.size.x * 0.5 + 12.0
			GameState.draw_vector_icon(self, "star", Vector2(bx_star, top_bar.position.y + 12.0), 6.5, Color("#ffd166"), not OS.has_feature("web"))
		GameState.draw_ui_text(self, f_bold, Vector2(top_bar.position.x + 8.0, top_bar.position.y + 18.0), dp_txt, HORIZONTAL_ALIGNMENT_LEFT if is_he else HORIZONTAL_ALIGNMENT_RIGHT, top_bar.size.x - 16.0, 12, Color("#7dd3fc"), TextServer.DIRECTION_LTR)

		# Portrait & Fighter / Tag details side-by-side cleanly
		var fid: int = int(nd["fighter_id"])
		var fdata: Dictionary = _get_fighter_info(fid)
		var psz: float = 92.0 if is_boss_node else 84.0
		var px: float = (r.end.x - 12.0 - psz) if is_he else (r.position.x + 12.0)
		var py: float = r.position.y + 42.0 + ((card_h - 48.0 - psz) * 0.5)
		var pr := Rect2(px, py, psz, psz)
		var ptex: Texture2D = portraits.get(fid, null)
		if ptex != null:
			draw_texture_rect(ptex, pr, false, Color.WHITE if (is_cur or is_done) else Color(0.78, 0.82, 0.90, 0.92))
		GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), border_c, 10, 2, 0)

		var tx_x: float = (r.position.x + 12.0) if is_he else (pr.end.x + 10.0)
		var tx_w: float = r.size.x - psz - 34.0
		var align_c := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
		var nm_txt: String = ("אביסוס" if is_he else "ABYSSOS") if fid == 99 else str(fdata["name_he"] if is_he else fdata["name_en"])
		GameState.draw_ui_multiline(self, f_bold, Vector2(tx_x, py + 16.0), nm_txt, align_c, tx_w, 14, 2, Color.WHITE)

		var kind_s: String = str(nd.get("kind", "normal"))
		var sub_txt: String = ""
		var sub_col: Color = Color("#bae6fd")
		if is_done:
			sub_txt = "● %s" % ("הובס" if is_he else "CLEARED")
			sub_col = Color("#4ade80")
		elif kind_s == "trial":
			sub_txt = "♦ %s" % ("אתגר" if is_he else "TRIAL")
			sub_col = Color("#fbbf24")
		elif kind_s == "rival":
			sub_txt = "יריב מושבע" if is_he else "RIVAL"
			sub_col = Color("#fb923c")
		elif kind_s == "sub_boss":
			sub_txt = GameState.t("sub_boss_tag")
			sub_col = Color("#c084fc")
		elif kind_s == "boss":
			sub_txt = "FINAL BOSS" if not is_he else "בוס סופי"
			sub_col = Color("#f43f5e")
		else:
			sub_txt = GameState.t("stage_%d" % int(nd["stage_id"]))
		GameState.draw_ui_text(self, f_bold, Vector2(tx_x, py + 58.0), sub_txt, align_c, tx_w, 12, sub_col)

		if is_cur:
			var go_txt: String = "◄ הבא בתור" if is_he else "► NEXT"
			GameState.draw_ui_text(self, f_bold, Vector2(tx_x, py + 82.0), go_txt, align_c, tx_w, 12, Color("#ffd166"))

	# Bottom Info Bar: Current Stage Details + Relics + Score + Continues
	var info_r := Rect2(44.0, 496.0, 1192.0, 126.0)
	GameState.draw_ocean_card(self, info_r, Color(0.02, 0.075, 0.165, 0.90), Color("#38bdf8"), 16, 2, 10)
	var cnode: Dictionary = GameState.arcade_current_node
	var cfid: int = int(cnode.get("fighter_id", 1))
	var cfdata: Dictionary = _get_fighter_info(cfid)
	var title_k: String = "title_he" if is_he else "title_en"
	var name_k: String = "name_he" if is_he else "name_en"
	var mod_id: String = str(cnode.get("modifier", ""))
	var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT

	var hdr_line: String = "%s  —  %s (%s)" % [
		str(cnode.get(title_k, "")),
		str(cfdata.get(name_k, "")),
		GameState.t("stage_%d" % int(cnode.get("stage_id", 0)))
	]
	GameState.draw_ui_text(self, f_bold, Vector2(info_r.position.x + 20.0, info_r.position.y + 30.0), hdr_line, align, info_r.size.x - 240.0 if not is_he else info_r.size.x - 40.0, 20, Color("#ffd166"))
	var leg_x: float = (info_r.position.x + 24.0) if is_he else (info_r.end.x - 230.0)
	GameState.draw_vector_icon(self, "star", Vector2(leg_x + 8.0, info_r.position.y + 23.0), 6.0, Color("#ffd166"), not OS.has_feature("web"))
	var leg_txt: String = "ברכה   |   ♦ אתגר" if is_he else "Blessing   |   ♦ Trial"
	GameState.draw_ui_text(self, f_bold, Vector2(leg_x + 20.0, info_r.position.y + 28.0), leg_txt, HORIZONTAL_ALIGNMENT_LEFT, 195.0, 13, Color("#bae6fd"))

	var sub_line: String = GameState.t("map_pick_path")
	if mod_id != "":
		var minfo: Dictionary = ArcadeData.get_modifier_info(mod_id)
		sub_line = str(minfo["name_he"] if is_he else minfo["name_en"]) + ": " + str(minfo["desc_he"] if is_he else minfo["desc_en"])
	elif str(cnode.get("kind", "")) == "boss":
		sub_line = str(cfdata["desc_he"] if is_he else cfdata["desc_en"])
	GameState.draw_ui_text(self, f_reg, Vector2(info_r.position.x + 20.0, info_r.position.y + 58.0), sub_line, align, info_r.size.x - 40.0, 15, Color("#e0f2fe"))

	# Relics & Campaign stats row
	var rel_names: PackedStringArray = PackedStringArray()
	for rel in GameState.arcade_relics:
		rel_names.append(str(rel["name_he"] if is_he else rel["name_en"]))
	var rel_txt: String = (", ".join(rel_names)) if not rel_names.is_empty() else ("אין ברכות עדיין" if is_he else "None yet")
	var stat_line: String = "%s: %d   |   %s: %d   |   %s: %s" % [
		GameState.t("score"), GameState.arcade_score,
		GameState.t("continues_left"), GameState.arcade_continues,
		"ברכות" if is_he else "Blessings", rel_txt
	]
	GameState.draw_ui_text(self, f_bold, Vector2(info_r.position.x + 20.0, info_r.position.y + 96.0), stat_line, align, info_r.size.x - 40.0, 14, Color("#4ade80"))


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

	# Left P1 & Right Opponent Large Portraits
	var r1 := Rect2(140.0, 108.0, 270.0, 270.0)
	var r2 := Rect2(870.0, 108.0, 270.0, 270.0)
	var p1_active: bool = (spk == "p1")
	var p2_active: bool = (spk == "p2")

	GameState.draw_ocean_card(self, r1.grow(8.0), Color(0.02, 0.08, 0.18, 0.90), Color("#38bdf8") if p1_active else Color(0.22, 0.42, 0.62, 0.45), 18, 4 if p1_active else 2, 16 if p1_active else 4)
	if portraits.get(p1_id, null) != null:
		draw_texture_rect(portraits[p1_id], r1, false, Color.WHITE if p1_active else Color(0.68, 0.72, 0.80, 0.78))

	GameState.draw_ocean_card(self, r2.grow(8.0), Color(0.06, 0.04, 0.14, 0.90), Color("#f43f5e") if p2_active else Color(0.45, 0.28, 0.40, 0.45), 18, 4 if p2_active else 2, 16 if p2_active else 4)
	if portraits.get(p2_id, null) != null:
		draw_texture_rect(portraits[p2_id], r2, false, Color.WHITE if p2_active else Color(0.68, 0.72, 0.80, 0.78))

	GameState.draw_ui_text(self, f_bold, Vector2(560.0, 260.0), GameState.t("vs_word"), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 44, Color("#ffd166"))
	var name_k: String = "name_he" if is_he else "name_en"
	GameState.draw_ui_text(self, f_bold, Vector2(120.0, 412.0), str(p1_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 310.0, 18, Color("#7dd3fc"))
	GameState.draw_ui_text(self, f_bold, Vector2(850.0, 412.0), str(p2_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 310.0, 18, Color("#fda4af"))

	# Dialogue Speech Box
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
	var body_txt: String = str(line.get("text_he" if is_he else "text_en", ""))
	GameState.draw_ui_multiline(self, f_reg, Vector2(box.position.x + 28.0, box.position.y + 80.0), body_txt, align, box.size.x - 56.0, 22, 3, Color("#f0f9ff"))
	var step_ind: String = "%d / %d" % [dialogue_idx + 1, maxi(dialogue_lines.size(), 1)]
	GameState.draw_ui_text(self, f_bold, Vector2(box.position.x + 28.0, box.end.y - 16.0), step_ind, HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 56.0, 14, Color(0.75, 0.88, 0.98, 0.72))


## Draws the 3-card Abyssal Blessing draft screen at milestone stages (after Stages 2, 4, and 6).
func _draw_relic_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	GameState.draw_ocean_card(self, Rect2(200.0, 32.0, 880.0, 90.0), Color(0.02, 0.075, 0.165, 0.90), Color("#ffd166"), 18, 2, 12)
	GameState.draw_ui_text(self, f_bold, Vector2(220.0, 74.0), GameState.t("relic_title"), HORIZONTAL_ALIGNMENT_CENTER, 840.0, 28, Color("#ffd166"))
	GameState.draw_ui_text(self, f_reg, Vector2(220.0, 104.0), GameState.t("relic_sub"), HORIZONTAL_ALIGNMENT_CENTER, 840.0, 16, Color("#bae6fd"))

	_relic_rects.clear()
	for i in range(relic_choices.size()):
		var rel: Dictionary = relic_choices[i]
		var is_rare: bool = bool(rel.get("rare", false))
		var is_foc: bool = (i == relic_focus) or (i == _hovered_relic)
		var rx: float = 115.0 + float(i) * 365.0
		var ry: float = 166.0 - (6.0 if is_foc else 0.0)
		var r := Rect2(rx, ry, 320.0, 410.0)
		_relic_rects.append(r)

		var r_col: Color = rel["color"]
		var border_c: Color = Color("#ffd166") if is_foc else (Color("#facc15") if is_rare else r_col)
		var bg_c: Color = Color(0.06, 0.14, 0.28, 0.95) if is_foc else Color(0.025, 0.08, 0.18, 0.90)
		GameState.draw_ocean_card(self, r, bg_c, border_c, 20, 4 if is_foc else 2, 16 if is_foc else 8)

		# Tag pill
		var tag_r := Rect2(r.position.x + 85.0, r.position.y + 22.0, 150.0, 30.0)
		GameState.draw_ocean_card(self, tag_r, Color(r_col.r, r_col.g, r_col.b, 0.22), border_c, 12, 1, 0)
		var tag_txt: String = GameState.t("rare_tag") if is_rare else str(rel.get("tag", ""))
		GameState.draw_ui_text(self, f_bold, Vector2(tag_r.position.x, tag_r.position.y + 21.0), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, 14, border_c)

		# Bioluminescent emblem orb with crisp vector icon
		var orb_c := Vector2(r.position.x + r.size.x * 0.5, r.position.y + 124.0)
		draw_circle(orb_c, 56.0, Color(r_col.r, r_col.g, r_col.b, 0.18 + 0.06 * sin(anim_t * 3.5 + float(i))))
		draw_arc(orb_c, 46.0, 0.0, TAU, 24, r_col, 3.4, not OS.has_feature("web"))
		draw_circle(orb_c, 32.0, Color(r_col.r, r_col.g, r_col.b, 0.36))
		GameState.draw_vector_icon(self, str(rel.get("icon", "star")), orb_c, 26.0, Color.WHITE, not OS.has_feature("web"))

		var nm: String = str(rel["name_he"] if is_he else rel["name_en"])
		var stat_s: String = str(rel.get("stat_short_he" if is_he else "stat_short_en", ""))
		var ds: String = str(rel["desc_he"] if is_he else rel["desc_en"])
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 18.0, r.position.y + 224.0), nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 36.0, 22, Color.WHITE)
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 18.0, r.position.y + 258.0), stat_s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 36.0, 19, r_col)
		GameState.draw_ui_multiline(self, f_reg, Vector2(r.position.x + 22.0, r.position.y + 296.0), ds, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 44.0, 16, 4, Color("#e0f2fe"))


## Draws the champion epilogue card, run stats summary, and calibrated S/A/B/C rank stamp.
func _draw_ending_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	var card := Rect2(95.0, 42.0, 1090.0, 584.0)
	GameState.draw_ocean_card(self, card, Color(0.025, 0.08, 0.18, 0.94), Color("#ffd166"), 24, 3, 22)

	var p1_id: int = GameState.p1_fighter_id
	var p1_data: Dictionary = _get_fighter_info(p1_id)
	var name_k: String = "name_he" if is_he else "name_en"

	# Left Portrait + Crown Halo + Rank Emblem
	var pr := Rect2(142.0, 86.0, 264.0, 264.0)
	draw_circle(pr.get_center(), 148.0, Color(1.0, 0.84, 0.28, 0.14 + 0.04 * sin(anim_t * 3.0)))
	if portraits.get(p1_id, null) != null:
		draw_texture_rect(portraits[p1_id], pr, false)
	GameState.draw_ocean_card(self, pr, Color(0, 0, 0, 0), Color("#ffd166"), 16, 4, 10)
	GameState.draw_ui_text(self, f_bold, Vector2(132.0, 384.0), str(p1_data[name_k]), HORIZONTAL_ALIGNMENT_CENTER, 284.0, 22, Color.WHITE)

	# Rank Card under portrait
	var rk_box := Rect2(142.0, 408.0, 264.0, 176.0)
	var rk_col: Color = Color("#ffd166") if final_rank == "S" else (Color("#38bdf8") if final_rank == "A" else Color("#4ade80"))
	GameState.draw_ocean_card(self, rk_box, Color(0.015, 0.05, 0.12, 0.85), rk_col, 16, 2, 8)
	GameState.draw_ui_text(self, f_bold, Vector2(rk_box.position.x + 10.0, rk_box.position.y + 34.0), GameState.t("ending_rank"), HORIZONTAL_ALIGNMENT_CENTER, rk_box.size.x - 20.0, 18, Color("#bae6fd"))
	GameState.draw_ui_text(self, f_bold, Vector2(rk_box.position.x + 10.0, rk_box.position.y + 132.0), final_rank, HORIZONTAL_ALIGNMENT_CENTER, rk_box.size.x - 20.0, 96, rk_col, TextServer.DIRECTION_LTR)

	# Right Column: Cleared Banner + Epilogue Title & Story + Campaign Stats
	var rx: float = 446.0
	var rw: float = 696.0
	var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
	GameState.draw_ui_text(self, f_bold, Vector2(rx, 98.0), GameState.t("ending_cleared"), align, rw, 20, Color("#4ade80"))
	var ep_title: String = str(ending_data.get("title_he" if is_he else "title_en", ""))
	GameState.draw_ui_text(self, f_bold, Vector2(rx, 138.0), ep_title, align, rw, 34, Color("#ffd166"))

	var story_box := Rect2(rx, 158.0, rw, 222.0)
	GameState.draw_ocean_card(self, story_box, Color(0.018, 0.055, 0.13, 0.82), Color(0.22, 0.74, 0.97, 0.45), 16, 1, 0)
	var ep_story: String = str(ending_data.get("story_he" if is_he else "story_en", ""))
	GameState.draw_ui_multiline(self, f_reg, Vector2(rx + 22.0, story_box.position.y + 40.0), ep_story, align, rw - 44.0, 20, 6, Color("#f0f9ff"))

	var st_box := Rect2(rx, 408.0, rw, 176.0)
	GameState.draw_ocean_card(self, st_box, Color(0.018, 0.055, 0.13, 0.82), Color(1.0, 0.82, 0.40, 0.45), 16, 1, 0)
	var lines: Array[String] = [
		"%s: %d   |   %s: %d" % [GameState.t("score"), GameState.arcade_score, "שיא ארקייד" if is_he else "High Score", GameState.arcade_high_score],
		"%s: %d   |   %s: %d" % [GameState.t("max_combo"), GameState.arcade_run_max_combo, GameState.t("stat_parries"), GameState.arcade_run_parries],
		"%s: %d   |   %s: %d / 8" % ["המשכים שנוצלו" if is_he else "Continues Used", GameState.arcade_continues_used, "תמנונים שהשלימו" if is_he else "Roster Cleared", GameState.arcade_cleared_ids.size()],
	]
	for li in range(lines.size()):
		GameState.draw_ui_text(self, f_bold, Vector2(rx + 22.0, st_box.position.y + 44.0 + float(li) * 44.0), lines[li], align, rw - 44.0, 18, Color("#e0f2fe"))
