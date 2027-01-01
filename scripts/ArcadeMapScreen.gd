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
var _active_stage_bg_id: int = -1
var _active_stage_bg_tex: Texture2D = null
var portraits: Dictionary = {} # fighter_id -> Texture2D
var roster: Array[Dictionary] = []

# Map state (Cinematic Live VS Descent Hub & Interactive Timeline)
var _active_card_rect: Rect2 = Rect2()
var _hovered_active: bool = false
var _owned_relic_rects: Array[Rect2] = []
var _hovered_owned_relic: int = -1
var _node_centers: Array[Vector2] = []
var _hovered_node: int = -1
var _dive_t: float = 1.0
var _dive_from_stage: int = 0
var _stamp_timer: float = 0.0
var _vs_layer: Node2D = null
var _p1_preview: Fighter = null
var _p2_preview: Fighter = null
var _p1_base_pos: Vector2 = Vector2(200.0, 520.0)
var _p2_base_pos: Vector2 = Vector2(1080.0, 520.0)
var _dive_bubbles: Array[Dictionary] = []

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
	if not OS.has_feature("web"):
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
	_build_vs_fighters()
	_build_confirm_modal()
	_switch_mode(initial_mode)
	_sync_viewport_layout()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)
	if GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.disconnect(_sync_viewport_layout)
	bg_tex = null
	_active_stage_bg_tex = null
	_active_stage_bg_id = -1
	_stage_bgs.clear()
	portraits.clear()


## Returns the active stage background texture, lazily loading only 1 background at a time on Web.
func _get_active_stage_bg(cur_st_id: int) -> Texture2D:
	var sid: int = clampi(cur_st_id, 0, 3)
	if not _stage_bgs.is_empty():
		return _stage_bgs[clampi(sid, 0, _stage_bgs.size() - 1)]
	if _active_stage_bg_id == sid and _active_stage_bg_tex != null:
		return _active_stage_bg_tex
	var paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
	]
	_active_stage_bg_id = sid
	_active_stage_bg_tex = GameState.load_texture(paths[sid])
	return _active_stage_bg_tex


func _build_vs_fighters() -> void:
	_vs_layer = Node2D.new()
	add_child(_vs_layer)
	_p1_preview = Fighter.new()
	_p2_preview = Fighter.new()
	_vs_layer.add_child(_p1_preview)
	_vs_layer.add_child(_p2_preview)


func _refresh_vs_fighters() -> void:
	if _vs_layer == null or _p1_preview == null or _p2_preview == null:
		return
	var show_vs: bool = (mode == Mode.MAP)
	_vs_layer.visible = show_vs
	if not show_vs:
		return
	var is_he: bool = GameState.is_rtl()
	var cnode: Dictionary = GameState.arcade_current_node
	var opp_id: int = int(cnode.get("fighter_id", 1))
	var is_boss_n: bool = bool(cnode.get("is_boss", false)) or (opp_id == 99)
	var is_sub_n: bool = bool(cnode.get("is_sub_boss", false))
	var has_relics: bool = not GameState.arcade_relics.is_empty()
	var fy: float = 492.0 if has_relics else 522.0
	_p1_base_pos = Vector2(1080.0 if is_he else 200.0, fy)
	_p2_base_pos = Vector2(200.0 if is_he else 1080.0, fy)
	var s1: float = 0.88 if has_relics else 0.94
	var s2: float = (0.78 if has_relics else 0.84) if is_boss_n else s1
	_p1_preview.scale = Vector2(s1, s1)
	_p2_preview.scale = Vector2(s2, s2)
	_p1_preview.position = _p1_base_pos
	_p2_preview.position = _p2_base_pos
	_p1_preview.setup_preview(GameState.p1_fighter_id, -1 if is_he else 1, GameState.p1_palette, false)
	_p2_preview.setup_preview(0 if is_boss_n else opp_id, 1 if is_he else -1, 0, is_boss_n)
	_p2_preview.is_sub_boss = is_sub_n
	if _dive_t < 1.0:
		_p2_preview.trigger_preview_pose("strike", 0.45)
	_vs_layer.queue_redraw()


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
	_hovered_node = -1
	if mode == Mode.MAP:
		var depth: int = clampi(GameState.arcade_stage, 0, maxi(GameState.arcade_tree.size() - 1, 0))
		if not GameState.arcade_tree.is_empty():
			GameState.arcade_current_node = GameState.arcade_tree[depth]
		if GameState.arcade_just_advanced and GameState.arcade_stage > 0:
			GameState.arcade_just_advanced = false
			_dive_from_stage = maxi(0, GameState.arcade_stage - 1)
			_dive_t = 0.0
			_stamp_timer = 3.4
			_dive_bubbles.clear()
			for bi in range(18):
				_dive_bubbles.append({
					"x": GameState.vrandf_range(30.0, 1250.0),
					"y": GameState.vrandf_range(300.0, 760.0),
					"spd": GameState.vrandf_range(220.0, 420.0),
					"r": GameState.vrandf_range(4.0, 11.0),
				})
		else:
			_dive_t = 1.0
			_dive_from_stage = depth
			_stamp_timer = 0.0
		_refresh_vs_fighters()
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.DIALOGUE:
		_refresh_vs_fighters()
		dialogue_lines = ArcadeData.get_prefight_dialogue(GameState.p1_fighter_id, GameState.arcade_current_node)
		dialogue_idx = 0
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.RELIC:
		_refresh_vs_fighters()
		var cur_node: Dictionary = GameState.arcade_current_node
		var boost: bool = bool(cur_node.get("rare_reward", false)) or bool(cur_node.get("is_sub_boss", false))
		relic_choices = ArcadeData.roll_relic_choices(GameState.arcade_relics, boost)
		relic_focus = mini(1, maxi(relic_choices.size() - 1, 0))
		SfxPlayer.play_bgm("arcade_map")
	elif mode == Mode.ENDING:
		_refresh_vs_fighters()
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
		if c != _confirm_overlay and c != _vs_layer:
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
			_hovered_node = -1
			for ni in range(_node_centers.size()):
				if mp.distance_to(_node_centers[ni]) <= 28.0:
					_hovered_node = ni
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
			for ni in range(_node_centers.size()):
				if mp.distance_to(_node_centers[ni]) <= 28.0:
					_hovered_node = -1 if _hovered_node == ni else ni
					SfxPlayer.play("ui_move", 0.04, -8.0)
					queue_redraw()
					return
			if _hovered_owned_relic >= 0 or _hovered_node >= 0:
				_hovered_owned_relic = -1
				_hovered_node = -1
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
	if _dive_t < 1.0:
		_dive_t = minf(1.0, _dive_t + dt / 0.85)
	if _stamp_timer > 0.0:
		_stamp_timer = maxf(0.0, _stamp_timer - dt)
	if not _dive_bubbles.is_empty():
		var keep_b: Array[Dictionary] = []
		for b in _dive_bubbles:
			var ny: float = float(b["y"]) - float(b["spd"]) * dt
			if ny > -30.0:
				b["y"] = ny
				keep_b.append(b)
		_dive_bubbles = keep_b
	if mode == Mode.MAP and _p2_preview != null and _p1_preview != null:
		var is_he_p: bool = GameState.is_rtl()
		var ease_d: float = 1.0 - pow(1.0 - _dive_t, 3.0)
		var slide_dir: float = -1.0 if is_he_p else 1.0
		_p1_preview.position = _p1_base_pos
		_p2_preview.position = _p2_base_pos + Vector2(slide_dir * 210.0 * (1.0 - ease_d), 0.0)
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
	var active_bg: Texture2D = _get_active_stage_bg(cur_st_id)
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


## Draws the Cinematic Live VS Descent Hub:
## - Compact top 8-stage timeline with progressive mystery reveal & live run telemetry
## - Live animated fighters flanking a context-adaptive Matchup Intel Card
## - Optional Post-Fight Stamp banner on dive transitions
## - Compact collected Blessings strip ONLY when at least 1 blessing is owned
func _draw_map_view(is_he: bool, f_bold: Font, f_reg: Font) -> void:
	var aa: bool = not OS.has_feature("web")
	var tree: Array[Dictionary] = GameState.arcade_tree
	var cur_d: int = clampi(GameState.arcade_stage, 0, maxi(tree.size() - 1, 0))
	var cnode: Dictionary = GameState.arcade_current_node
	var has_relics: bool = not GameState.arcade_relics.is_empty()
	_active_card_rect = Rect2()
	_node_centers.clear()

	# Upward bubble rush during dive transitions
	for b in _dive_bubbles:
		var bx: float = float(b["x"])
		var by: float = float(b["y"])
		var br: float = float(b["r"])
		if GameState.tex_bubble != null:
			draw_texture_rect(GameState.tex_bubble, Rect2(bx - br, by - br, br * 2.0, br * 2.0), false, Color(0.84, 0.98, 1.0, 0.55))
		else:
			draw_arc(Vector2(bx, by), br, 0.0, TAU, 10, Color(0.84, 0.98, 1.0, 0.45), 1.4, aa)

	# 1. Compact Top Abyssal Descent Timeline (x=26..1254, y=14..104)
	var bar_r := Rect2(26.0, 14.0, 1228.0, 90.0)
	GameState.draw_ocean_card(self, bar_r, Color(0.014, 0.052, 0.128, 0.90), Color(0.22, 0.74, 0.97, 0.55), 16, 2, 10)

	# Top telemetry row (depth drawn separately with explicit LTR direction so "-2,050m" never flips in Hebrew)
	var cur_depth_m: String = str(cnode.get("depth_m", "-40m"))
	var pace_rank: String = ArcadeData.compute_projected_rank(GameState.arcade_score, cur_d, GameState.arcade_continues_used, GameState.ai_difficulty)
	var stage_lbl: String = "%s %d/8" % [GameState.t("arcade_banner"), cur_d + 1]
	var tele_lbl: String = "%s: %d   •   %s: %d   •   %s: %s" % [
		GameState.t("score"), GameState.arcade_score,
		GameState.t("continues_left"), GameState.arcade_continues,
		GameState.t("arcade_rank_est"), pace_rank,
	]
	if is_he:
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.end.x - 280.0, bar_r.position.y + 24.0), stage_lbl, HORIZONTAL_ALIGNMENT_RIGHT, 260.0, 14, Color("#ffd166"))
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.end.x - 390.0, bar_r.position.y + 24.0), cur_depth_m, HORIZONTAL_ALIGNMENT_RIGHT, 96.0, 14, Color("#7dd3fc"), TextServer.DIRECTION_LTR)
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.position.x + 20.0, bar_r.position.y + 24.0), tele_lbl, HORIZONTAL_ALIGNMENT_LEFT, 560.0, 13, Color("#bae6fd"))
	else:
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.position.x + 20.0, bar_r.position.y + 24.0), stage_lbl, HORIZONTAL_ALIGNMENT_LEFT, 220.0, 14, Color("#ffd166"))
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.position.x + 210.0, bar_r.position.y + 24.0), cur_depth_m, HORIZONTAL_ALIGNMENT_LEFT, 110.0, 14, Color("#7dd3fc"), TextServer.DIRECTION_LTR)
		GameState.draw_ui_text(self, f_bold, Vector2(bar_r.end.x - 620.0, bar_r.position.y + 24.0), tele_lbl, HORIZONTAL_ALIGNMENT_RIGHT, 600.0, 13, Color("#bae6fd"))

	# Horizontal 8-node progress rail
	var rail_y: float = 68.0
	var rail_l: float = 92.0
	var rail_r: float = 1188.0
	var cnt: int = maxi(tree.size(), 1)
	for d in range(cnt):
		var frac: float = float(d) / float(maxi(cnt - 1, 1))
		var nx: float = lerpf(rail_r, rail_l, frac) if is_he else lerpf(rail_l, rail_r, frac)
		_node_centers.append(Vector2(nx, rail_y))

	if _node_centers.size() >= 2:
		var start_p: Vector2 = _node_centers[0]
		var end_p: Vector2 = _node_centers[_node_centers.size() - 1]
		draw_line(start_p, end_p, Color(0.16, 0.28, 0.44, 0.80), 4.5, aa)
		var ease_d: float = 1.0 - pow(1.0 - _dive_t, 3.0)
		var prog_f: float = lerpf(float(_dive_from_stage), float(cur_d), ease_d) / float(maxi(cnt - 1, 1))
		var fill_p: Vector2 = start_p.lerp(end_p, clampf(prog_f, 0.0, 1.0))
		draw_line(start_p, fill_p, Color("#38bdf8"), 4.5, aa)
		if _dive_t < 1.0:
			draw_circle(fill_p, 6.5, Color("#ffd166"))

	var p1_mini: Texture2D = portraits.get(GameState.p1_fighter_id, null)
	for d in range(tree.size()):
		var nd: Dictionary = tree[d]
		var nc: Vector2 = _node_centers[d]
		var is_done: bool = (d < cur_d)
		var is_cur: bool = (d == cur_d)
		var is_next_up: bool = (d == cur_d + 1)
		var is_boss_n: bool = bool(nd.get("is_boss", false)) or (d == tree.size() - 1)
		var kind_s: String = str(nd.get("kind", "normal"))
		var rad: float = 25.0 if is_cur else (20.0 if (is_boss_n or is_next_up) else 18.0)
		if d == _hovered_node:
			rad += 2.5

		var rim_c: Color = Color("#475569")
		if is_done:
			rim_c = Color("#4ade80")
		elif is_cur:
			rim_c = Color("#f43f5e") if is_boss_n else Color("#ffd166")
		elif is_boss_n:
			rim_c = Color("#f43f5e")
		elif kind_s == "sub_boss":
			rim_c = Color("#c084fc")
		elif kind_s == "rival":
			rim_c = Color("#fb923c")
		elif kind_s == "trial":
			rim_c = Color("#38bdf8")

		if is_cur:
			var pulse_a: float = 0.45 + 0.35 * sin(anim_t * 5.2)
			draw_arc(nc, rad + 5.0, 0.0, TAU, 24, Color(rim_c.r, rim_c.g, rim_c.b, pulse_a), 2.5, aa)

		var pr := Rect2(nc.x - rad + 2.0, nc.y - rad + 2.0, (rad - 2.0) * 2.0, (rad - 2.0) * 2.0)
		draw_circle(nc, rad, Color(0.02, 0.06, 0.14, 0.96))

		var revealed: bool = (is_done or is_cur or is_next_up)
		if revealed:
			var fid_n: int = int(nd["fighter_id"])
			var ptex: Texture2D = portraits.get(fid_n, null)
			if ptex != null:
				var tint_p: Color = Color.WHITE if is_cur else (Color(0.55, 0.72, 0.62, 0.65) if is_done else Color(0.68, 0.76, 0.88, 0.78))
				draw_texture_rect(ptex, pr, false, tint_p)
			if is_done:
				GameState.draw_vector_icon(self, "check", nc, 10.0, Color("#4ade80"), aa)
		else:
			if is_boss_n:
				GameState.draw_vector_icon(self, "crown", nc, 10.5, Color("#f43f5e"), aa)
			elif kind_s == "trial":
				GameState.draw_vector_icon(self, "diamond", nc, 9.0, Color("#38bdf8"), aa)
			else:
				GameState.draw_ui_text(self, f_bold, Vector2(nc.x - 14.0, nc.y + 6.0), "?", HORIZONTAL_ALIGNMENT_CENTER, 28.0, 17, rim_c.lightened(0.25), TextServer.DIRECTION_LTR)

		draw_arc(nc, rad, 0.0, TAU, 24, rim_c, 3.0 if is_cur else 2.0, aa)

		# Small milestone glyph pinned at bottom-center of node
		if not is_done and ArcadeData.grants_relic_after_stage(d):
			GameState.draw_vector_icon(self, "star", Vector2(nc.x, nc.y + rad + 2.0), 6.0, Color("#ffd166"), aa)
		elif not is_done and kind_s == "trial" and revealed:
			GameState.draw_vector_icon(self, "diamond", Vector2(nc.x, nc.y + rad + 2.0), 5.5, Color("#38bdf8"), aa)

		# Tiny P1 diver indicator pinned on top corner of active node
		if is_cur and p1_mini != null:
			var pc := Rect2(nc.x - rad - 4.0, nc.y - rad - 2.0, 18.0, 18.0)
			draw_texture_rect(p1_mini, pc, false)
			GameState.draw_ocean_card(self, pc, Color(0, 0, 0, 0), Color("#38bdf8"), 4, 1, 0)

	# 2. Optional Post-Fight Stamp Banner (when _stamp_timer > 0)
	if _stamp_timer > 0.0 and cur_d > 0:
		var st_fade: float = clampf(_stamp_timer / 0.5, 0.0, 1.0)
		var st_rect := Rect2(390.0, 108.0, 500.0, 32.0)
		GameState.draw_ocean_card(self, st_rect, Color(0.03, 0.16, 0.12, 0.94 * st_fade), Color(0.29, 0.87, 0.50, st_fade), 12, 2, 8)
		var st_txt: String = GameState.t("arcade_stage_cleared_fmt") % [cur_d, GameState.arcade_last_stage_gain, GameState.arcade_last_stage_combo]
		GameState.draw_ui_text(self, f_bold, Vector2(st_rect.position.x + 10.0, st_rect.position.y + 22.0), st_txt, HORIZONTAL_ALIGNMENT_CENTER, st_rect.size.x - 20.0, 14, Color(0.99, 0.94, 0.58, st_fade))

	# 3. Dynamic Center Matchup Intel Card (x=380..900, w=520)
	var card_y: float = 158.0 if (_stamp_timer > 0.0 and cur_d > 0) else (142.0 if has_relics else 156.0)
	var card_h: float = 356.0 if has_relics else 368.0
	var card_r := Rect2(380.0, card_y, 520.0, card_h)
	if _hovered_active:
		card_r.position.y -= 3.0
	_active_card_rect = card_r

	var cfid: int = int(cnode.get("fighter_id", 1))
	var cfdata: Dictionary = _get_fighter_info(cfid)
	var p1_data: Dictionary = _get_fighter_info(GameState.p1_fighter_id)
	var kind_cur: String = str(cnode.get("kind", "normal"))
	var mod_id: String = str(cnode.get("modifier", ""))
	var grants_b: bool = ArcadeData.grants_relic_after_stage(cur_d)

	var accent_c: Color = Color("#ffd166")
	var badge_txt: String = GameState.t("blessing_ahead") if grants_b else ("%s %d/8" % [GameState.t("arcade_banner"), cur_d + 1])
	if kind_cur == "boss":
		accent_c = Color("#f43f5e")
		badge_txt = GameState.t("arcade_boss_lbl")
	elif kind_cur == "sub_boss":
		accent_c = Color("#c084fc")
		badge_txt = GameState.t("arcade_gatekeeper_lbl")
	elif kind_cur == "rival":
		accent_c = Color("#fb923c")
		badge_txt = GameState.t("arcade_rival_lbl")
	elif mod_id != "":
		accent_c = Color("#38bdf8")
		badge_txt = GameState.t("arcade_trial_lbl")
	elif grants_b:
		accent_c = Color("#4ade80")

	GameState.draw_ocean_card(self, card_r, Color(0.016, 0.060, 0.145, 0.90), accent_c, 20, 3 if _hovered_active else 2, 14 if _hovered_active else 9)

	# Badge pill + Depth chip inside card header
	var bp_r := Rect2(card_r.position.x + 18.0, card_r.position.y + 16.0, 290.0, 30.0)
	if is_he:
		bp_r.position.x = card_r.end.x - 18.0 - bp_r.size.x
	GameState.draw_ocean_card(self, bp_r, Color(accent_c.r, accent_c.g, accent_c.b, 0.20), accent_c, 10, 1, 0)
	GameState.draw_ui_text(self, f_bold, Vector2(bp_r.position.x + 10.0, bp_r.position.y + 21.0), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, bp_r.size.x - 20.0, 13, accent_c.lightened(0.18))
	var dp_x: float = (card_r.position.x + 20.0) if is_he else (card_r.end.x - 110.0)
	GameState.draw_ui_text(self, f_bold, Vector2(dp_x, card_r.position.y + 37.0), cur_depth_m, HORIZONTAL_ALIGNMENT_LEFT if is_he else HORIZONTAL_ALIGNMENT_RIGHT, 90.0, 14, Color("#7dd3fc"), TextServer.DIRECTION_LTR)

	# Matchup headline: <P1>  VS  <Opponent> + Stage Title
	var p1_short: String = GameState.get_short_fighter_name(str(p1_data.get("codename", "")), is_he)
	var p2_short: String = ("אביסוס" if is_he else "ABYSSOS") if cfid == 99 else GameState.get_short_fighter_name(str(cfdata.get("codename", "")), is_he)
	var vs_line: String = "%s   %s   %s" % [p1_short, GameState.t("vs_word"), p2_short]
	GameState.draw_ui_text(self, f_bold, Vector2(card_r.position.x + 18.0, card_r.position.y + 88.0), vs_line, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 36.0, 28, Color.WHITE)
	var st_title: String = str(cnode.get("title_he" if is_he else "title_en", ""))
	GameState.draw_ui_text(self, f_bold, Vector2(card_r.position.x + 18.0, card_r.position.y + 116.0), st_title, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 36.0, 14, Color("#bae6fd"))

	# Context-adaptive Primary Intel Box
	var intel_box := Rect2(card_r.position.x + 22.0, card_r.position.y + 136.0, card_r.size.x - 44.0, card_h - 234.0)
	var intel_hdr: String = GameState.t("arcade_tactic_lbl")
	var intel_body: String = str(ArcadeData.get_matchup_tip(cfid).get("he" if is_he else "en", ""))
	var intel_col: Color = accent_c
	if mod_id != "":
		var minfo: Dictionary = ArcadeData.get_modifier_info(mod_id)
		intel_col = minfo.get("col", Color("#38bdf8"))
		intel_hdr = str(minfo["name_he" if is_he else "name_en"])
		intel_body = str(minfo["desc_he" if is_he else "desc_en"])
	elif kind_cur in ["rival", "sub_boss", "boss"]:
		var dlines: Array[Dictionary] = ArcadeData.get_prefight_dialogue(GameState.p1_fighter_id, cnode)
		var taunt_txt: String = ""
		for dl in dlines:
			if str(dl.get("speaker", "")) == "p2":
				taunt_txt = str(dl.get("text_he" if is_he else "text_en", ""))
				break
		if taunt_txt == "" and not dlines.is_empty():
			taunt_txt = str(dlines[0].get("text_he" if is_he else "text_en", ""))
		if taunt_txt != "":
			intel_hdr = p2_short
			intel_body = "\"%s\"" % taunt_txt
	GameState.draw_ocean_card(self, intel_box, Color(0.012, 0.042, 0.105, 0.85), Color(intel_col.r, intel_col.g, intel_col.b, 0.65), 14, 1, 0)
	GameState.draw_ui_text(self, f_bold, Vector2(intel_box.position.x + 16.0, intel_box.position.y + 30.0), intel_hdr, HORIZONTAL_ALIGNMENT_CENTER, intel_box.size.x - 32.0, 15, intel_col)
	GameState.draw_ui_multiline(self, f_reg, Vector2(intel_box.position.x + 18.0, intel_box.position.y + 62.0), intel_body, HORIZONTAL_ALIGNMENT_CENTER, intel_box.size.x - 36.0, 15, 3, Color("#f0f9ff"))

	# Arena Hazard Strip at bottom of center card
	var cur_st_id: int = int(cnode.get("stage_id", 0))
	var hz_info: Dictionary = ArcadeData.get_stage_hazard_info(cur_st_id)
	var hz_col: Color = hz_info.get("col", Color("#38bdf8"))
	var hz_bar := Rect2(card_r.position.x + 22.0, card_r.end.y - 78.0, card_r.size.x - 44.0, 56.0)
	GameState.draw_ocean_card(self, hz_bar, Color(0.012, 0.042, 0.105, 0.88), Color(hz_col.r, hz_col.g, hz_col.b, 0.55), 12, 1, 0)
	var hz_icon_x: float = (hz_bar.end.x - 28.0) if is_he else (hz_bar.position.x + 28.0)
	GameState.draw_vector_icon(self, str(hz_info.get("icon", "star")), Vector2(hz_icon_x, hz_bar.get_center().y), 11.0, hz_col, aa)
	var hz_tx_x: float = (hz_bar.position.x + 12.0) if is_he else (hz_bar.position.x + 50.0)
	var hz_tx_w: float = hz_bar.size.x - 62.0
	var hz_align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
	GameState.draw_ui_text(self, f_bold, Vector2(hz_tx_x, hz_bar.position.y + 22.0), GameState.t("arcade_hazard_lbl"), hz_align, hz_tx_w, 11, hz_col)
	var hz_line: String = "%s  •  %s" % [GameState.t("stage_%d" % cur_st_id), str(hz_info["name_he" if is_he else "name_en"])]
	GameState.draw_ui_text(self, f_bold, Vector2(hz_tx_x, hz_bar.position.y + 44.0), hz_line, hz_align, hz_tx_w, 14, Color.WHITE)

	# 4. Fighter Nameplates beneath live animated fighters (zero overlap with center card!)
	var np_y: float = 506.0 if has_relics else 536.0
	var left_info: Dictionary = cfdata if is_he else p1_data
	var right_info: Dictionary = p1_data if is_he else cfdata
	var left_col: Color = accent_c if is_he else Color("#38bdf8")
	var right_col: Color = Color("#38bdf8") if is_he else accent_c
	var left_nm: String = ("אביסוס" if is_he else "ABYSSOS") if (is_he and cfid == 99) else str(left_info.get("name_he" if is_he else "name_en", ""))
	var right_nm: String = ("אביסוס" if is_he else "ABYSSOS") if (not is_he and cfid == 99) else str(right_info.get("name_he" if is_he else "name_en", ""))
	var l_plate := Rect2(46.0, np_y, 308.0, 42.0)
	var r_plate := Rect2(926.0, np_y, 308.0, 42.0)
	GameState.draw_ocean_card(self, l_plate, Color(0.014, 0.05, 0.12, 0.86), left_col, 12, 2, 6)
	GameState.draw_ui_text(self, f_bold, Vector2(l_plate.position.x + 10.0, l_plate.position.y + 28.0), left_nm, HORIZONTAL_ALIGNMENT_CENTER, l_plate.size.x - 20.0, 17, Color.WHITE)
	GameState.draw_ocean_card(self, r_plate, Color(0.014, 0.05, 0.12, 0.86), right_col, 12, 2, 6)
	GameState.draw_ui_text(self, f_bold, Vector2(r_plate.position.x + 10.0, r_plate.position.y + 28.0), right_nm, HORIZONTAL_ALIGNMENT_CENTER, r_plate.size.x - 20.0, 17, Color.WHITE)

	# 5. Dynamic Collected Blessings Bar (ONLY rendered when at least 1 blessing is owned!)
	_owned_relic_rects.clear()
	if has_relics:
		var rel_bar := Rect2(110.0, 562.0, 1060.0, 68.0)
		GameState.draw_ocean_card(self, rel_bar, Color(0.018, 0.068, 0.155, 0.90), Color("#38bdf8"), 14, 2, 8)
		_draw_blessing_badges(Rect2(rel_bar.position.x + 14.0, rel_bar.position.y + 7.0, rel_bar.size.x - 28.0, 54.0), GameState.arcade_relics, is_he, f_bold, f_reg, _hovered_owned_relic, _owned_relic_rects)

	# 6. Timeline Node Hover/Tap Tooltip (drawn last so it always sits cleanly on top)
	if _hovered_node >= 0 and _hovered_node < tree.size() and _hovered_node < _node_centers.size():
		var hnd: Dictionary = tree[_hovered_node]
		var hnc: Vector2 = _node_centers[_hovered_node]
		var h_rev: bool = (_hovered_node <= cur_d + 1)
		var h_fid: int = int(hnd.get("fighter_id", 0))
		var h_fd: Dictionary = _get_fighter_info(h_fid)
		var h_nm: String = (("אביסוס" if is_he else "ABYSSOS") if h_fid == 99 else GameState.get_short_fighter_name(str(h_fd.get("codename", "")), is_he)) if h_rev else GameState.t("arcade_unknown_foe")
		var h_depth: String = ("עומק %s מ'" % str(hnd.get("depth_m", "")).replace("-", "").replace("m", "")) if is_he else str(hnd.get("depth_m", ""))
		var h_sub: String = "#%d • %s • %s" % [_hovered_node + 1, h_depth, GameState.t("arcade_next_up") if _hovered_node == cur_d + 1 else (str(hnd.get("title_he" if is_he else "title_en", "")) if h_rev else "???")]
		var tw: float = 290.0
		var tx: float = clampf(hnc.x - tw * 0.5, 28.0, 1252.0 - tw)
		var tr := Rect2(tx, 108.0, tw, 54.0)
		GameState.draw_ocean_card(self, tr, Color(0.012, 0.044, 0.115, 0.96), Color("#7dd3fc"), 11, 2, 10)
		GameState.draw_ui_text(self, f_bold, Vector2(tr.position.x + 10.0, tr.position.y + 22.0), h_nm, HORIZONTAL_ALIGNMENT_CENTER, tw - 20.0, 14, Color.WHITE)
		GameState.draw_ui_text(self, f_reg, Vector2(tr.position.x + 10.0, tr.position.y + 42.0), h_sub, HORIZONTAL_ALIGNMENT_CENTER, tw - 20.0, 11, Color("#bae6fd"))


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
	var stat_rows: Array = [
		[
			{"label": GameState.t("score"), "value": str(GameState.arcade_score), "col": Color("#ffd166")},
			{"label": "שיא ארקייד" if is_he else "High Score", "value": str(GameState.arcade_high_score), "col": Color("#38bdf8")},
		],
		[
			{"label": GameState.t("max_combo"), "value": str(GameState.arcade_run_max_combo), "col": Color("#4ade80")},
			{"label": GameState.t("stat_parries"), "value": str(GameState.arcade_run_parries), "col": Color("#c084fc")},
		],
		[
			{"label": "המשכים שנוצלו" if is_he else "Continues Used", "value": str(GameState.arcade_continues_used), "col": Color("#fb923c")},
			{"label": "תמנונים שהשלימו" if is_he else "Roster Cleared", "value": "%d / 8" % GameState.arcade_cleared_ids.size(), "col": Color("#4ade80")},
		],
	]
	for li in range(stat_rows.size()):
		var row_r := Rect2(rx + 12.0, st_box.position.y + 12.0 + float(li) * 38.0, rw - 24.0, 34.0)
		GameState.draw_stat_row(self, f_bold, f_reg, row_r, stat_rows[li], 16)
		if li < stat_rows.size() - 1:
			draw_line(
				Vector2(rx + 20.0, row_r.end.y + 2.0),
				Vector2(rx + rw - 20.0, row_r.end.y + 2.0),
				Color(0.55, 0.80, 1.0, 0.14),
				1.0
			)

	var build_box := Rect2(rx, 484.0, rw, 112.0)
	GameState.draw_ocean_card(self, build_box, Color(0.018, 0.055, 0.13, 0.82), Color("#38bdf8"), 16, 1, 0)
	GameState.draw_ui_text(self, f_bold, Vector2(rx + 18.0, build_box.position.y + 24.0), GameState.t("ending_build_title"), align, rw - 36.0, 14, Color("#7dd3fc"))
	var end_rects: Array[Rect2] = []
	if GameState.arcade_relics.is_empty():
		GameState.draw_ui_text(self, f_reg, Vector2(rx + 18.0, build_box.position.y + 70.0), "--", HORIZONTAL_ALIGNMENT_CENTER, rw - 36.0, 16, Color("#64748b"))
	else:
		_draw_blessing_badges(Rect2(rx + 14.0, build_box.position.y + 36.0, rw - 28.0, 62.0), GameState.arcade_relics, is_he, f_bold, f_reg, -1, end_rects)
