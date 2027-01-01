class_name BattleHUD
extends CanvasLayer
## High-polish anime arcade HUD: skewed metallic health bars, painted fighter portraits,
## GLSL liquid-ink Super meters, live 8-arm allocation capsules, dramatic Super Cut-in slash,
## Training toolbar/trials/micro-tip/input history, quick-audio Pause with structured Move Cards, and TouchControls host.

signal resume_requested
signal rematch_requested
signal char_select_requested
signal main_menu_requested
signal pause_toggle_requested
signal cycle_dummy_requested
signal reset_pos_requested
signal next_stage_requested
signal cycle_trial_requested
signal watch_replay_requested
signal toggle_hitboxes_requested
signal replay_takeover_requested
signal tutorial_start_arcade

var p1: Fighter
var p2: Fighter
var p1_portrait: Texture2D = null
var p2_portrait: Texture2D = null
var p1_wins: int = 0
var p2_wins: int = 0
var rounds_to_win: int = 2
var round_num: int = 1
var round_timer: float = 99.0
var training_best_combo: int = 0
var training_last_dmg: int = 0
var training_frame_adv: int = 0
var training_frame_adv_timer: float = 0.0
var survival_wave: int = 1
var p1_combat_badges: Array[Dictionary] = []
var p2_combat_badges: Array[Dictionary] = []
var train_hitbox_btn: Button
var replay_takeover_btn: Button
var input_history: Array[Dictionary] = []
var current_trial: Dictionary = {}
var trial_idx: int = 0
var trials_cleared: Array[bool] = [false, false, false]

# Smooth delayed damage bars & reactive portrait/combo feedback
var p1_hp_trail: float = 1.0
var p2_hp_trail: float = 1.0
var _p1_prev_hp: float = -1.0
var _p2_prev_hp: float = -1.0
var _p1_port_hit: float = 0.0
var _p2_port_hit: float = 0.0
var _p1_prev_combo: int = 0
var _p2_prev_combo: int = 0
var _p1_combo_pop: float = 0.0
var _p2_combo_pop: float = 0.0
var hud_time: float = 0.0
var _name_w_cache: Dictionary = {}
var _hud_web_accum: float = 0.0
var _hud_last_sig: String = ""

# Center banner animation
var banner_text: String = ""
var banner_subtext: String = ""
var banner_color: Color = Color("#ffd166")
var banner_timer: float = 0.0
var banner_duration: float = 1.2
var show_vs_splash: bool = false

# Cinematic Anime Super Cut-In state!
var super_cine_active: bool = false
var tutorial_step: int = 0
var tutorial_completed: bool = false
var _tutorial_done_card: PanelContainer = null
var _tutorial_skip_btn: Button = null
var cutin_timer: float = 0.0
var cutin_duration: float = 0.46
var cutin_portrait: Texture2D = null
var cutin_title: String = ""
var cutin_color: Color = Color("#ffd166")
var cutin_from_left: bool = true

# UI nodes
var hud_root: Control
var hud_canvas: Control
var ink_bar_p1: ColorRect
var ink_bar_p2: ColorRect
var pause_btn: Button
var pause_overlay: ColorRect
var match_over_overlay: ColorRect
var _pause_center: CenterContainer = null
var _match_over_center: CenterContainer = null
var _confirm_center: CenterContainer = null
var _pause_panel: PanelContainer = null
var _match_over_panel: PanelContainer = null
var _last_vp: Vector2 = Vector2.ZERO
var match_winner_label: Label
var match_extra_label: Label
var match_stats_label: Label
var match_stats_card: PanelContainer
var _match_spotlight_row: HBoxContainer = null
var _match_winner_port_rect: TextureRect = null
var _match_winner_port_panel: PanelContainer = null
var _match_grade_panel: PanelContainer = null
var _match_grade_lbl: Label = null
var _p1_moves_card: PanelContainer
var _p2_moves_card: PanelContainer
var _p1_moves_box: VBoxContainer
var _p2_moves_box: VBoxContainer
var _pause_sfx_btn: Button
var _pause_mus_btn: Button
var _pause_sfx_slider: HSlider
var _pause_mus_slider: HSlider
var _pause_sfx_pct: Label
var _pause_mus_pct: Label
var _training_tip_card: PanelContainer
var _training_tip_dismissed: bool = false
var pause_resume_btn: Button
var pause_rematch_btn: Button
var pause_chars_btn: Button
var pause_menu_btn: Button
var match_rematch_btn: Button
var match_next_btn: Button
var match_replay_btn: Button
var match_chars_btn: Button
var match_menu_btn: Button
var is_replay_mode: bool = false
var is_online: bool = false
var local_slot: int = 0
var online_syncing: bool = false
var resim_muted: bool = false
var _ach_toast_queue: Array[Dictionary] = []
var _ach_toast_active: Dictionary = {}
var _ach_toast_timer: float = 0.0
var _ach_toast_dur: float = 3.2
var confirm_overlay: ColorRect
var _confirm_panel: PanelContainer = null
var _confirm_stay_btn: Button
var _confirm_leave_btn: Button
var _confirm_callback: Callable = Callable()
var _match_confirm_exit: bool = false
var _cinema_overlay: _CinemaIntroOverlay = null
var _intro_active: bool = false
var _intro_letterbox_k: float = 0.0
var _intro_speaker: String = ""
var _intro_speaker_sub: String = ""
var _intro_line: String = ""
var _intro_accent: Color = Color("#38bdf8")
var _intro_can_skip: bool = false
var train_dummy_btn: Button
var train_reset_btn: Button
var train_trial_btn: Button
var touch_controls: TouchControls
var _suppress_focus_sfx: bool = false
var _last_touch_layout: bool = false
var _cached_has_pad: bool = false
var _pad_poll_timer: float = 0.0
var paused: bool = false


func _ready() -> void:
	layer = 10
	_cached_has_pad = not Input.get_connected_joypads().is_empty()
	hud_root = Control.new()
	hud_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	hud_root.size = Vector2(1280.0, 720.0)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)

	# Liquid-Ink GLSL Shader Bars behind the HUD overlay canvas
	_build_ink_shader_bars()

	hud_canvas = _HudDrawCanvas.new()
	hud_canvas.layout_direction = Control.LAYOUT_DIRECTION_LTR
	hud_canvas.position = Vector2.ZERO
	hud_canvas.size = Vector2(1280.0, 720.0)
	hud_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_canvas.set_meta("hud", self)
	hud_root.add_child(hud_canvas)

	pause_btn = Button.new()
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.text = GameState.t("moves_btn")
	pause_btn.clip_text = true
	pause_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(pause_btn, 12 if GameState.game_mode == GameState.GameMode.TRAINING else 13, true)
	GameState.style_ocean_button(pause_btn, Color("#0284c7"), 9, false, Color("#f0f9ff"), 8, 4)
	pause_btn.pressed.connect(func(): pause_toggle_requested.emit())
	hud_root.add_child(pause_btn)

	if GameState.game_mode == GameState.GameMode.TRAINING:
		train_dummy_btn = _make_toolbar_btn(GameState.t("cycle_dummy"), Vector2(382.0, 678.0), Color("#7c3aed"), 98.0)
		train_dummy_btn.pressed.connect(func(): cycle_dummy_requested.emit())
		hud_root.add_child(train_dummy_btn)

		train_reset_btn = _make_toolbar_btn(GameState.t("reset_pos"), Vector2(594.0, 678.0), Color("#0284c7"), 98.0)
		train_reset_btn.pressed.connect(func(): reset_pos_requested.emit())
		hud_root.add_child(train_reset_btn)

		train_trial_btn = _make_toolbar_btn(GameState.t("next_trial"), Vector2(698.0, 678.0), Color("#059669"), 98.0)
		train_trial_btn.pressed.connect(func(): cycle_trial_requested.emit())
		hud_root.add_child(train_trial_btn)

		train_hitbox_btn = _make_toolbar_btn(GameState.t("toggle_hitboxes"), Vector2(802.0, 678.0), Color("#0f766e"), 98.0)
		train_hitbox_btn.pressed.connect(func(): toggle_hitboxes_requested.emit())
		hud_root.add_child(train_hitbox_btn)

	replay_takeover_btn = _make_toolbar_btn(GameState.t("replay_takeover"), Vector2(572.0, 110.0), Color("#f59e0b"), 136.0)
	replay_takeover_btn.visible = false
	replay_takeover_btn.pressed.connect(func(): replay_takeover_requested.emit())
	hud_root.add_child(replay_takeover_btn)

	touch_controls = TouchControls.new()
	add_child(touch_controls)

	_cinema_overlay = _CinemaIntroOverlay.new()
	_cinema_overlay.hud = self
	_cinema_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_cinema_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cinema_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cinema_overlay.visible = false
	add_child(_cinema_overlay)

	_build_pause_overlay()
	_build_match_over_overlay()
	_build_confirm_overlay()
	if GameState.game_mode == GameState.GameMode.TRAINING and not GameState.tutorial_mode:
		_build_training_tip_card()
	if GameState.tutorial_mode:
		_build_tutorial_ui()
	_layout_for_touch(GameState.is_touch_active())
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	if not GameState.achievement_unlocked.is_connected(_on_achievement_unlocked):
		GameState.achievement_unlocked.connect(_on_achievement_unlocked)
	_sync_viewport_layout()


## Recomputes centered 1280x720 canvas scale, safe-area inset margins, and edge-pinned backdrop rects.
func _sync_viewport_layout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	var safe_r: Rect2 = lay["safe_rect"]
	if hud_root != null:
		hud_root.position = lay["pos"]
		hud_root.scale = Vector2(s, s)
		hud_root.size = Vector2(1280.0, 720.0)
	for ctr in [_pause_center, _match_over_center, _confirm_center]:
		if ctr != null:
			ctr.set_anchors_preset(Control.PRESET_TOP_LEFT)
			ctr.position = safe_r.position
			ctr.scale = Vector2(s, s)
			ctr.size = safe_r.size / s


## Repositions top toolbar/training panels when virtual TouchControls are active to avoid overlap on phones.
func _layout_for_touch(touch_on: bool) -> void:
	_last_touch_layout = touch_on
	if touch_on:
		ink_bar_p1.position = Vector2(104.0, 128.0)
		ink_bar_p1.size = Vector2(268.0, 16.0)
		ink_bar_p2.position = Vector2(908.0, 128.0)
		ink_bar_p2.size = Vector2(268.0, 16.0)
		pause_btn.text = GameState.t("moves_btn_touch")
		GameState.apply_font(pause_btn, 15, true)
		pause_btn.position = Vector2(586.0, 92.0)
		pause_btn.size = Vector2(108.0, 81.0)
		pause_btn.modulate = Color(1.0, 1.0, 1.0, 0.52)
		if train_dummy_btn != null:
			train_dummy_btn.text = GameState.t("cycle_dummy_touch")
			GameState.apply_font(train_dummy_btn, 14, true)
			train_dummy_btn.position = Vector2(394.0, 656.0)
			train_dummy_btn.size = Vector2(118.0, 56.0)
		if train_reset_btn != null:
			train_reset_btn.text = GameState.t("reset_pos_touch")
			GameState.apply_font(train_reset_btn, 14, true)
			train_reset_btn.position = Vector2(518.0, 656.0)
			train_reset_btn.size = Vector2(118.0, 56.0)
		if train_trial_btn != null:
			train_trial_btn.text = GameState.t("next_trial_touch")
			GameState.apply_font(train_trial_btn, 14, true)
			train_trial_btn.position = Vector2(642.0, 656.0)
			train_trial_btn.size = Vector2(118.0, 56.0)
		if train_hitbox_btn != null:
			train_hitbox_btn.text = GameState.t("toggle_hitboxes_touch")
			GameState.apply_font(train_hitbox_btn, 14, true)
			train_hitbox_btn.position = Vector2(766.0, 656.0)
			train_hitbox_btn.size = Vector2(118.0, 56.0)
	else:
		pause_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
		ink_bar_p1.position = Vector2(44.0, 668.0)
		ink_bar_p1.size = Vector2(330.0, 24.0)
		ink_bar_p2.position = Vector2(906.0, 668.0)
		ink_bar_p2.size = Vector2(330.0, 24.0)
		pause_btn.text = GameState.t("moves_btn")
		GameState.apply_font(pause_btn, 12 if GameState.game_mode == GameState.GameMode.TRAINING else 13, true)
		if GameState.game_mode == GameState.GameMode.TRAINING:
			pause_btn.position = Vector2(486.0, 678.0)
			pause_btn.size = Vector2(98.0, 32.0)
			if train_dummy_btn != null:
				train_dummy_btn.text = GameState.t("cycle_dummy")
				GameState.apply_font(train_dummy_btn, 11, true)
				train_dummy_btn.position = Vector2(382.0, 678.0)
				train_dummy_btn.size = Vector2(98.0, 32.0)
			if train_reset_btn != null:
				train_reset_btn.text = GameState.t("reset_pos")
				GameState.apply_font(train_reset_btn, 11, true)
				train_reset_btn.position = Vector2(590.0, 678.0)
				train_reset_btn.size = Vector2(98.0, 32.0)
			if train_trial_btn != null:
				train_trial_btn.text = GameState.t("next_trial")
				GameState.apply_font(train_trial_btn, 11, true)
				train_trial_btn.position = Vector2(694.0, 678.0)
				train_trial_btn.size = Vector2(98.0, 32.0)
			if train_hitbox_btn != null:
				train_hitbox_btn.text = GameState.t("toggle_hitboxes")
				GameState.apply_font(train_hitbox_btn, 11, true)
				train_hitbox_btn.position = Vector2(798.0, 678.0)
				train_hitbox_btn.size = Vector2(98.0, 32.0)
		else:
			pause_btn.position = Vector2(560.0, 678.0)
			pause_btn.size = Vector2(160.0, 32.0)

	if touch_controls != null:
		var hide_for_cinema: bool = _intro_active and _intro_letterbox_k > 0.05
		var show_touch: bool = touch_on and not hide_for_cinema
		touch_controls.visible = show_touch
		var modal_open: bool = (pause_overlay != null and pause_overlay.visible) or (match_over_overlay != null and match_over_overlay.visible)
		touch_controls.set_battle_active(show_touch and not modal_open)


func _make_toolbar_btn(txt: String, pos: Vector2, col: Color, w: float = 160.0) -> Button:
	var btn := Button.new()
	btn.position = pos
	btn.size = Vector2(w, 32.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.text = txt
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(btn, 12 if w < 140.0 else 13, true)
	GameState.style_ocean_button(btn, col, 9, false, Color("#f0f9ff"), 8, 4)
	return btn


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)
	if GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.disconnect(_sync_viewport_layout)
	if GameState.achievement_unlocked.is_connected(_on_achievement_unlocked):
		GameState.achievement_unlocked.disconnect(_on_achievement_unlocked)


func _on_achievement_unlocked(ach: Dictionary) -> void:
	if resim_muted:
		return
	_ach_toast_queue.append(ach)
	if _ach_toast_timer <= 0.0:
		_pop_next_ach_toast()


func _pop_next_ach_toast() -> void:
	if _ach_toast_queue.is_empty():
		_ach_toast_active.clear()
		_ach_toast_timer = 0.0
		return
	_ach_toast_active = _ach_toast_queue.pop_front()
	_ach_toast_timer = _ach_toast_dur
	SfxPlayer.play("trophy", 0.02, -4.0)


func _build_ink_shader_bars() -> void:
	var sh: Resource = load("res://shaders/ink_meter.gdshader")
	ink_bar_p1 = ColorRect.new()
	ink_bar_p1.position = Vector2(44.0, 668.0)
	ink_bar_p1.size = Vector2(330.0, 24.0)
	ink_bar_p1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sh != null:
		var m1 := ShaderMaterial.new()
		m1.shader = sh
		m1.set_shader_parameter("align_right", 0.0)
		ink_bar_p1.material = m1
	hud_root.add_child(ink_bar_p1)

	ink_bar_p2 = ColorRect.new()
	ink_bar_p2.position = Vector2(906.0, 668.0)
	ink_bar_p2.size = Vector2(330.0, 24.0)
	ink_bar_p2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sh != null:
		var m2 := ShaderMaterial.new()
		m2.shader = sh
		m2.set_shader_parameter("align_right", 1.0)
		ink_bar_p2.material = m2
	hud_root.add_child(ink_bar_p2)


## Binds both fighters to HUD meters, portraits, and TouchControls, resetting round-win pips.
func bind_fighters(f1: Fighter, f2: Fighter) -> void:
	p1 = f1
	p2 = f2
	p1_portrait = GameState.load_texture(str(p1.data.get("portrait", "")))
	p2_portrait = GameState.load_texture(str(p2.data.get("portrait", "")))
	p1_hp_trail = 1.0
	p2_hp_trail = 1.0
	ink_bar_p2.visible = true

	if ink_bar_p1.material is ShaderMaterial:
		var m1: ShaderMaterial = ink_bar_p1.material
		m1.set_shader_parameter("color_a", p1.data["colors"]["accent"])
		m1.set_shader_parameter("color_b", p1.data["colors"]["body"])
	if ink_bar_p2.material is ShaderMaterial:
		var m2: ShaderMaterial = ink_bar_p2.material
		m2.set_shader_parameter("color_a", p2.data["colors"]["accent"])
		m2.set_shader_parameter("color_b", p2.data["colors"]["body"])

	if touch_controls != null:
		var local_f: Fighter = f2 if (is_online and local_slot == 1) else f1
		touch_controls.bind_fighters(f1, f2, local_f)
	_layout_for_touch(GameState.is_touch_active())
	_refresh_move_lists()


## Displays an animated center battle banner (Round X, FIGHT!, KO, or pre-fight VS banner).
func show_banner(main_txt: String, sub_txt: String = "", col: Color = Color("#ffd166"), dur: float = 1.3, is_vs: bool = false) -> void:
	if resim_muted:
		return
	banner_text = main_txt
	banner_subtext = sub_txt
	banner_color = col
	banner_timer = dur
	banner_duration = maxf(0.1, dur)
	show_vs_splash = is_vs


## Pushes a sleek SF6-style side combat feed badge (max 2 stacked per side to prevent visual clutter).
func push_combat_badge(player_idx: int, label: String, col: Color) -> void:
	if resim_muted:
		return
	var list: Array[Dictionary] = p1_combat_badges if player_idx == 0 else p2_combat_badges
	list.push_front({"label": label, "col": col, "age": 0.0, "life": 1.65})
	while list.size() > 2:
		list.pop_back()


## Triggers the full-width anime portrait slash Cut-in when a fighter unleashes an 8-Arm Super.
func trigger_super_cutin(attacker: Fighter) -> void:
	if resim_muted:
		return
	cutin_timer = cutin_duration
	cutin_from_left = (attacker.player_idx == 0)
	cutin_portrait = p1_portrait if attacker.player_idx == 0 else p2_portrait
	cutin_color = attacker.data["colors"]["accent"]
	var k_sup: String = "super_name_he" if GameState.language == "he" else "super_name_en"
	cutin_title = str(attacker.data.get(k_sup, GameState.t("super_call")))


func _apply_pause_mode_buttons() -> void:
	if pause_resume_btn == null:
		return
	var mode: int = GameState.game_mode
	pause_resume_btn.visible = true
	if is_replay_mode:
		pause_rematch_btn.visible = false
		pause_chars_btn.visible = false
		pause_menu_btn.visible = true
		pause_menu_btn.text = GameState.t("replay_exit")
	elif mode == GameState.GameMode.ARCADE:
		pause_rematch_btn.visible = false
		pause_chars_btn.visible = false
		pause_menu_btn.visible = true
		pause_menu_btn.text = GameState.t("quit_arcade_btn")
	elif mode == GameState.GameMode.VS_ONLINE:
		pause_rematch_btn.visible = false
		pause_chars_btn.visible = true
		pause_menu_btn.visible = true
		pause_menu_btn.text = GameState.t("online_leave_match")
	elif mode == GameState.GameMode.TRAINING:
		pause_rematch_btn.visible = false
		pause_chars_btn.visible = true
		pause_menu_btn.visible = true
		pause_menu_btn.text = GameState.t("main_menu")
	else:
		pause_rematch_btn.visible = true
		pause_chars_btn.visible = true
		pause_menu_btn.visible = true
		pause_menu_btn.text = GameState.t("main_menu")


## Toggles the Pause modal overlay, refreshes localized controls copy, and hides virtual touch input while paused.
func set_paused_ui(is_paused: bool) -> void:
	if not is_paused and confirm_overlay != null:
		confirm_overlay.visible = false
	pause_overlay.visible = is_paused
	if touch_controls != null:
		touch_controls.set_battle_active(GameState.is_touch_active() and not is_paused and not match_over_overlay.visible)
	if is_paused:
		_apply_pause_mode_buttons()
		_refresh_pause_audio_btns()
		_refresh_move_lists()
		if pause_resume_btn != null:
			_suppress_focus_sfx = true
			pause_resume_btn.grab_focus()
			_suppress_focus_sfx = false
	if hud_canvas != null:
		hud_canvas.queue_redraw()


## Populates and reveals the Match-Over modal with stats, Arcade progression actions, and optional Replay playback button.
func show_match_over(
	winner_name: String,
	stats_text: String = "",
	show_next_stage: bool = false,
	extra_banner: String = "",
	next_btn_text: String = "",
	rematch_btn_text: String = "",
	allow_rematch: bool = true,
	allow_char_select: bool = true,
	allow_main_menu: bool = true,
	confirm_exit_arcade: bool = false,
	allow_replay: bool = false,
	raw_title: bool = false,
	winner_tex: Texture2D = null,
	winner_accent: Color = Color("#ffd166"),
	battle_grade: String = ""
) -> void:
	GameState.apply_font(match_winner_label, 34, true)
	GameState.apply_font(match_extra_label, 21, true)
	GameState.apply_font(match_stats_label, 16, false)
	if _match_spotlight_row != null:
		var has_spot: bool = (winner_tex != null or battle_grade != "")
		_match_spotlight_row.visible = has_spot
		if _match_winner_port_panel != null and _match_winner_port_rect != null:
			_match_winner_port_panel.visible = (winner_tex != null)
			_match_winner_port_rect.texture = winner_tex
			_match_winner_port_panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(winner_accent, 14, 4, Color(0.015, 0.045, 0.10, 0.96)))
		if _match_grade_panel != null and _match_grade_lbl != null:
			_match_grade_panel.visible = (battle_grade != "")
			var g_col: Color = Color("#ffd166") if battle_grade == "S" else (Color("#38bdf8") if battle_grade == "A" else (Color("#4ade80") if battle_grade == "B" else Color("#fb7185")))
			_match_grade_panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(g_col, 14, 8, Color(g_col.r * 0.14, g_col.g * 0.14, g_col.b * 0.18, 0.94)))
			_match_grade_lbl.text = "%s\n%s" % [battle_grade, GameState.t("match_grade_lbl")]
			_match_grade_lbl.add_theme_color_override("font_color", g_col)
	match_winner_label.text = winner_name if raw_title else (GameState.t("match_winner") + "  " + winner_name)
	match_extra_label.visible = (extra_banner != "")
	match_extra_label.text = extra_banner
	match_stats_label.visible = (stats_text != "")
	match_stats_label.text = stats_text
	if match_stats_card != null:
		match_stats_card.visible = (stats_text != "")
	match_next_btn.text = next_btn_text if next_btn_text != "" else GameState.t("next_stage")
	match_rematch_btn.text = rematch_btn_text if rematch_btn_text != "" else GameState.t("rematch")
	match_next_btn.visible = show_next_stage
	match_rematch_btn.visible = (not show_next_stage) and allow_rematch
	if match_replay_btn != null:
		match_replay_btn.visible = allow_replay
		match_replay_btn.text = GameState.t("watch_replay")
	match_chars_btn.visible = allow_char_select
	match_menu_btn.visible = allow_main_menu
	_match_confirm_exit = confirm_exit_arcade
	match_menu_btn.text = GameState.t("replay_exit") if is_replay_mode else (GameState.t("quit_arcade_btn") if confirm_exit_arcade else GameState.t("main_menu"))
	if confirm_overlay != null:
		confirm_overlay.visible = false
	match_over_overlay.visible = true
	if _match_over_panel != null:
		_match_over_panel.modulate.a = 0.0
		_match_over_panel.pivot_offset = _match_over_panel.size * 0.5
		_match_over_panel.scale = Vector2(0.92, 0.92)
		var tw_m := create_tween().set_parallel(true)
		tw_m.tween_property(_match_over_panel, "modulate:a", 1.0, 0.22)
		tw_m.tween_property(_match_over_panel, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if touch_controls != null:
		touch_controls.set_battle_active(false)
	_suppress_focus_sfx = true
	if show_next_stage and match_next_btn != null:
		match_next_btn.grab_focus()
	elif match_rematch_btn != null and match_rematch_btn.visible:
		match_rematch_btn.grab_focus()
	elif match_replay_btn != null and match_replay_btn.visible:
		match_replay_btn.grab_focus()
	elif match_chars_btn != null and match_chars_btn.visible:
		match_chars_btn.grab_focus()
	_suppress_focus_sfx = false


## Hides the Match-Over overlay and restores touch-overlay readiness.
func hide_match_over() -> void:
	if confirm_overlay != null:
		confirm_overlay.visible = false
	match_over_overlay.visible = false
	if match_rematch_btn != null:
		match_rematch_btn.disabled = false
	if touch_controls != null:
		touch_controls.set_battle_active(GameState.is_touch_active() and not pause_overlay.visible)


func _process(dt: float) -> void:
	var vp_now: Vector2 = get_viewport().get_visible_rect().size
	if vp_now.x >= 100.0 and vp_now != _last_vp:
		_sync_viewport_layout()
	var touch_now: bool = GameState.is_touch_active()
	if touch_now != _last_touch_layout:
		_layout_for_touch(touch_now)
	if _training_tip_card != null and not _training_tip_dismissed:
		if true in trials_cleared or training_last_dmg > 0 or GameState.tutorial_mode:
			_training_tip_dismissed = true
			_training_tip_card.visible = false
		else:
			_training_tip_card.visible = (GameState.game_mode == GameState.GameMode.TRAINING and not super_cine_active and cutin_timer <= 0.0 and not paused)
	if _tutorial_done_card != null:
		_tutorial_done_card.visible = (GameState.tutorial_mode and tutorial_completed and not paused)
	if _tutorial_skip_btn != null:
		_tutorial_skip_btn.visible = (GameState.tutorial_mode and not tutorial_completed and not paused)
	if not paused:
		hud_time += dt
		_pad_poll_timer -= dt
		if _pad_poll_timer <= 0.0:
			_pad_poll_timer = 0.5
			_cached_has_pad = not Input.get_connected_joypads().is_empty()
		if banner_timer > 0.0:
			banner_timer = maxf(0.0, banner_timer - dt)
			if banner_timer <= 0.0:
				show_vs_splash = false
		if training_frame_adv_timer > 0.0:
			training_frame_adv_timer = maxf(0.0, training_frame_adv_timer - dt)
		for b_list in [p1_combat_badges, p2_combat_badges]:
			var bi: int = b_list.size() - 1
			while bi >= 0:
				b_list[bi]["age"] = float(b_list[bi]["age"]) + dt
				if float(b_list[bi]["age"]) >= float(b_list[bi]["life"]):
					b_list.remove_at(bi)
				bi -= 1
		if replay_takeover_btn != null:
			replay_takeover_btn.visible = is_replay_mode
			if is_replay_mode:
				var rep_txt: String = GameState.t("replay_takeover_touch" if GameState.is_touch_active() else "replay_takeover")
				if replay_takeover_btn.text != rep_txt:
					replay_takeover_btn.text = rep_txt
		if cutin_timer > 0.0:
			cutin_timer = maxf(0.0, cutin_timer - dt)
		if _ach_toast_timer > 0.0:
			_ach_toast_timer = maxf(0.0, _ach_toast_timer - dt)
			if _ach_toast_timer <= 0.0:
				_pop_next_ach_toast()
		if _p1_port_hit > 0.0:
			_p1_port_hit = maxf(0.0, _p1_port_hit - dt)
		if _p2_port_hit > 0.0:
			_p2_port_hit = maxf(0.0, _p2_port_hit - dt)
		if _p1_combo_pop > 0.0:
			_p1_combo_pop = maxf(0.0, _p1_combo_pop - dt * 5.5)
		if _p2_combo_pop > 0.0:
			_p2_combo_pop = maxf(0.0, _p2_combo_pop - dt * 5.5)
		if p1 != null:
			if _p1_prev_hp >= 0.0 and p1.hp < _p1_prev_hp - 0.5:
				_p1_port_hit = 0.24
			_p1_prev_hp = p1.hp
			if p1.combo_hits > _p1_prev_combo and p1.combo_hits >= 2:
				_p1_combo_pop = 1.0
			_p1_prev_combo = p1.combo_hits
			var r1: float = clampf(p1.hp / p1.max_hp, 0.0, 1.0)
			p1_hp_trail = lerpf(p1_hp_trail, r1, clampf(dt * 4.5, 0.0, 1.0)) if p1_hp_trail > r1 else r1
			if ink_bar_p1.material is ShaderMaterial:
				(ink_bar_p1.material as ShaderMaterial).set_shader_parameter("fill_ratio", clampf(p1.ink / Fighter.INK_MAX, 0.0, 1.0))
		if p2 != null:
			if _p2_prev_hp >= 0.0 and p2.hp < _p2_prev_hp - 0.5:
				_p2_port_hit = 0.24
			_p2_prev_hp = p2.hp
			if p2.combo_hits > _p2_prev_combo and p2.combo_hits >= 2:
				_p2_combo_pop = 1.0
			_p2_prev_combo = p2.combo_hits
			var r2: float = clampf(p2.hp / p2.max_hp, 0.0, 1.0)
			p2_hp_trail = lerpf(p2_hp_trail, r2, clampf(dt * 4.5, 0.0, 1.0)) if p2_hp_trail > r2 else r2
			if ink_bar_p2.material is ShaderMaterial:
				(ink_bar_p2.material as ShaderMaterial).set_shader_parameter("fill_ratio", clampf(p2.ink / Fighter.INK_MAX, 0.0, 1.0))
		if not OS.has_feature("web"):
			hud_canvas.queue_redraw()
		else:
			var anim_active: bool = (
				banner_timer > 0.0
				or cutin_timer > 0.0
				or _p1_port_hit > 0.0
				or _p2_port_hit > 0.0
				or _p1_combo_pop > 0.0
				or _p2_combo_pop > 0.0
				or _ach_toast_timer > 0.0
				or not p1_combat_badges.is_empty()
				or not p2_combat_badges.is_empty()
				or show_vs_splash
				or super_cine_active
				or training_frame_adv_timer > 0.0
			)
			var trail_moving: bool = false
			if p1 != null and absf(p1_hp_trail - clampf(p1.hp / p1.max_hp, 0.0, 1.0)) > 0.002:
				trail_moving = true
			if p2 != null and absf(p2_hp_trail - clampf(p2.hp / p2.max_hp, 0.0, 1.0)) > 0.002:
				trail_moving = true
			var h_sig: String = ""
			if p1 != null and p2 != null and p1.arm_system != null and p2.arm_system != null:
				h_sig = "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s" % [
					int(roundf(p1.hp)), int(roundf(p2.hp)), int(ceilf(round_timer)),
					p1_wins, p2_wins, p1.combo_hits, p2.combo_hits,
					p1.arm_stance, p2.arm_stance,
					int(p1.rage_active), int(p2.rage_active),
					p1.arm_system.count_move, p1.arm_system.count_atk, p1.arm_system.count_grd,
					p2.arm_system.count_move, p2.arm_system.count_atk, p2.arm_system.count_grd,
					int(p1.guard_hp), int(p2.guard_hp),
					int(p1.ink), int(p2.ink),
					int(roundf(p1.trait_value * 10.0)), int(roundf(p2.trait_value * 10.0)),
					int(online_syncing), GameState.language,
				]
			if anim_active or trail_moving or h_sig != _hud_last_sig:
				_hud_last_sig = h_sig
				_hud_web_accum = 0.0
				hud_canvas.queue_redraw()
			else:
				_hud_web_accum += dt
				if _hud_web_accum >= 0.05:
					_hud_web_accum = 0.0
					hud_canvas.queue_redraw()


func _refresh_pause_audio_btns() -> void:
	var sfx_on: bool = GameState.sound_enabled and GameState.sound_volume > 0.001
	var mus_on: bool = GameState.music_enabled and GameState.music_volume > 0.001
	if _pause_sfx_btn != null:
		_pause_sfx_btn.text = GameState.t("vol_sfx")
		GameState.style_ocean_button(_pause_sfx_btn, Color("#0284c7") if sfx_on else Color("#475569"), 10, false, Color("#f0f9ff"), 8, 4)
	if _pause_sfx_slider != null:
		_pause_sfx_slider.set_value_no_signal(roundf(GameState.sound_volume * 100.0) if sfx_on else 0.0)
	if _pause_sfx_pct != null:
		_pause_sfx_pct.text = ("%d%%" % int(roundf(GameState.sound_volume * 100.0))) if sfx_on else GameState.t("vol_off")
	if _pause_mus_btn != null:
		_pause_mus_btn.text = GameState.t("vol_music")
		GameState.style_ocean_button(_pause_mus_btn, Color("#0284c7") if mus_on else Color("#475569"), 10, false, Color("#f0f9ff"), 8, 4)
	if _pause_mus_slider != null:
		_pause_mus_slider.set_value_no_signal(roundf(GameState.music_volume * 100.0) if mus_on else 0.0)
	if _pause_mus_pct != null:
		_pause_mus_pct.text = ("%d%%" % int(roundf(GameState.music_volume * 100.0))) if mus_on else GameState.t("vol_off")


func _populate_move_cards(box: VBoxContainer, fighter: Fighter, ctrl_items: Array, accent_col: Color, is_he: bool) -> void:
	if box == null or fighter == null or fighter.data.is_empty():
		return
	for ch in box.get_children():
		ch.queue_free()
	var k_name: String = "name_he" if is_he else "name_en"
	var k_inp: String = "input_he" if is_he else "input_en"
	var k_mv: String = "name_he" if is_he else "name_en"
	var k_tag: String = "tag_he" if is_he else "tag_en"

	var hdr := Label.new()
	hdr.text = str(fighter.data.get(k_name, ""))
	GameState.apply_font(hdr, 19, true)
	GameState.apply_body_align(hdr)
	hdr.add_theme_color_override("font_color", accent_col.lightened(0.22))
	box.add_child(hdr)

	if not ctrl_items.is_empty():
		var ctrl_flow := HFlowContainer.new()
		ctrl_flow.add_theme_constant_override("h_separation", 8)
		ctrl_flow.add_theme_constant_override("v_separation", 5)
		GameState.apply_row_dir(ctrl_flow)
		for raw_c in ctrl_items:
			var ci: Dictionary = raw_c
			var grp := HBoxContainer.new()
			grp.add_theme_constant_override("separation", 4)
			GameState.apply_row_dir(grp)
			var k_s: String = str(ci.get("key", ""))
			var l_s: String = str(ci.get("label", ""))
			var c_col: Color = ci.get("col", Color("#38bdf8"))
			if k_s != "":
				grp.add_child(GameState.make_keycap_badge(k_s, c_col, 10))
			if l_s != "":
				var cl := Label.new()
				cl.text = l_s
				cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				GameState.apply_font(cl, 12, false)
				cl.add_theme_color_override("font_color", Color("#cbd5e1"))
				grp.add_child(cl)
			ctrl_flow.add_child(grp)
		box.add_child(ctrl_flow)

	var cmd_list: Array = fighter.data.get("command_list", [])
	for i in range(cmd_list.size()):
		var entry: Dictionary = cmd_list[i]
		var cat: String = str(entry.get("cat", "combat"))
		var meta: Dictionary = Localization.classify_move_category(cat, is_he)
		var t_col: Color = meta["color"]
		var is_sup_row: bool = bool(meta["is_super"])
		var row_card := PanelContainer.new()
		var bg_tint := Color(0.06, 0.045, 0.015, 0.90) if is_sup_row else (Color(0.055, 0.04, 0.012, 0.88) if cat == "trait" else Color(0.012, 0.04, 0.095, 0.88))
		row_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color(t_col.r, t_col.g, t_col.b, 0.50), 9, 6, bg_tint))
		box.add_child(row_card)

		var row_h := HBoxContainer.new()
		row_h.add_theme_constant_override("separation", 10)
		GameState.apply_row_dir(row_h)
		row_card.add_child(row_h)

		var inp_p := PanelContainer.new()
		inp_p.custom_minimum_size = Vector2(114.0, 26.0)
		inp_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inp_p.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(t_col, 7, 3, Color(t_col.r * 0.20, t_col.g * 0.20, t_col.b * 0.20, 0.95)))
		row_h.add_child(inp_p)

		var inp_lbl := Label.new()
		inp_lbl.text = str(entry.get(k_inp, ""))
		inp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		GameState.apply_font(inp_lbl, 11, true)
		inp_lbl.add_theme_color_override("font_color", t_col.lightened(0.36))
		inp_p.add_child(inp_lbl)

		var mv_lbl := Label.new()
		mv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mv_lbl.text = str(entry.get(k_mv, ""))
		GameState.apply_font(mv_lbl, 14, is_sup_row or cat == "trait")
		GameState.apply_body_align(mv_lbl)
		mv_lbl.add_theme_color_override("font_color", Color("#fef08a") if is_sup_row else Color("#f0f9ff"))
		row_h.add_child(mv_lbl)

		var tag_txt: String = str(entry.get(k_tag, ""))
		if tag_txt != "":
			var tag_p := PanelContainer.new()
			tag_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var tag_sb := GameState.make_ocean_panel_style(Color(t_col.r, t_col.g, t_col.b, 0.55), 6, 3, Color(0.03, 0.08, 0.16, 0.90))
			tag_sb.content_margin_left = 8.0
			tag_sb.content_margin_right = 8.0
			tag_sb.set_border_width_all(1)
			tag_p.add_theme_stylebox_override("panel", tag_sb)
			var tag_lbl := Label.new()
			tag_lbl.text = tag_txt
			tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			GameState.apply_font(tag_lbl, 11, true)
			tag_lbl.add_theme_color_override("font_color", Color("#e0f2fe"))
			tag_p.add_child(tag_lbl)
			row_h.add_child(tag_p)


func _refresh_move_lists() -> void:
	if p1 == null or p2 == null:
		return
	var is_he: bool = (GameState.language == "he")
	var ctrl1: Array = []
	var ctrl2: Array = []
	if GameState.game_mode == GameState.GameMode.VS_ONLINE:
		var local_ctrls: Array = []
		if GameState.is_touch_active():
			local_ctrls = [
				{"key": "", "label": "סטיק שמאלי" if is_he else "Left Stick", "col": Color("#94a3b8")},
				{"key": "LIGHT", "label": "קלה" if is_he else "Light", "col": Color("#38bdf8")},
				{"key": "HEAVY", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
				{"key": "SPEC", "label": "מיוחד" if is_he else "Spec", "col": Color("#a855f7")},
				{"key": "GRAB", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
				{"key": "INK", "label": "דיו חכם" if is_he else "Smart Ink", "col": Color("#fbbf24")},
			]
		else:
			local_ctrls = [
				{"key": "WASD", "label": "תנועה" if is_he else "Move", "col": Color("#94a3b8")},
				{"key": "J", "label": "קלה" if is_he else "Light", "col": Color("#38bdf8")},
				{"key": "K", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
				{"key": "L", "label": "מיוחד" if is_he else "Spec", "col": Color("#a855f7")},
				{"key": "I", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
				{"key": "H", "label": "דיו חכם" if is_he else "Smart Ink", "col": Color("#fbbf24")},
			]
		var rival_ctrls: Array = [{"key": "NET", "label": GameState.t("online_rival_controls"), "col": Color("#f43f5e")}]
		if local_slot == 1:
			ctrl1 = rival_ctrls
			ctrl2 = local_ctrls
		else:
			ctrl1 = local_ctrls
			ctrl2 = rival_ctrls
	elif GameState.game_mode != GameState.GameMode.VS_PLAYER:
		if GameState.is_touch_active():
			ctrl1 = [
				{"key": "", "label": "סטיק שמאלי" if is_he else "Left Stick", "col": Color("#94a3b8")},
				{"key": "LIGHT", "label": "קלה" if is_he else "Light", "col": Color("#38bdf8")},
				{"key": "HEAVY", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
				{"key": "SPEC", "label": "מיוחד" if is_he else "Spec", "col": Color("#a855f7")},
				{"key": "GRAB", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
				{"key": "INK", "label": "דיו חכם" if is_he else "Smart Ink", "col": Color("#fbbf24")},
			]
		else:
			ctrl1 = [
				{"key": "WASD", "label": "תנועה" if is_he else "Move", "col": Color("#94a3b8")},
				{"key": "J", "label": "קלה" if is_he else "Light", "col": Color("#38bdf8")},
				{"key": "K", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
				{"key": "L", "label": "מיוחד" if is_he else "Spec", "col": Color("#a855f7")},
				{"key": "I", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
				{"key": "H", "label": "דיו חכם" if is_he else "Smart Ink", "col": Color("#fbbf24")},
			]
		if GameState.game_mode == GameState.GameMode.TRAINING:
			if GameState.is_touch_active():
				ctrl2 = [{"key": "", "label": "בובת אימון" if is_he else "Training Dummy", "col": Color("#c084fc")}]
			else:
				ctrl2 = [
					{"key": "F1", "label": "מצב בובה" if is_he else "Dummy", "col": Color("#c084fc")},
					{"key": "F2", "label": "איפוס" if is_he else "Reset", "col": Color("#38bdf8")},
					{"key": "F3", "label": "אתגר" if is_he else "Trial", "col": Color("#4ade80")},
					{"key": "F4", "label": "אזורים" if is_he else "Boxes", "col": Color("#2dd4bf")},
				]
		else:
			ctrl2 = [{"key": "CPU", "label": "יריב מחשב" if is_he else "Opponent", "col": Color("#f43f5e")}]
	else:
		ctrl1 = [
			{"key": "WASD", "label": "תנועה" if is_he else "Move", "col": Color("#94a3b8")},
			{"key": "F G R T Q", "label": "פעולות" if is_he else "Actions", "col": Color("#38bdf8")},
		]
		ctrl2 = [
			{"key": "Arrows", "label": "תנועה" if is_he else "Move", "col": Color("#94a3b8")},
			{"key": "J K U I P", "label": "פעולות" if is_he else "Actions", "col": Color("#f43f5e")},
		]

	if _p1_moves_card != null and _p2_moves_card != null:
		var is_2p: bool = (GameState.game_mode == GameState.GameMode.VS_PLAYER)
		_p1_moves_card.size_flags_stretch_ratio = 1.0 if is_2p else 1.28
		_p2_moves_card.size_flags_stretch_ratio = 1.0
	_populate_move_cards(_p1_moves_box, p1, ctrl1, Color("#38bdf8"), is_he)
	_populate_move_cards(_p2_moves_box, p2, ctrl2, Color("#f43f5e"), is_he)


func _build_tutorial_ui() -> void:
	if hud_root == null:
		return
	for tb in [train_dummy_btn, train_reset_btn, train_trial_btn, train_hitbox_btn]:
		if tb != null:
			tb.visible = false

	_tutorial_skip_btn = _make_toolbar_btn(GameState.t("tut_skip"), Vector2(586.0, 678.0), Color("#475569"), 108.0)
	_tutorial_skip_btn.pressed.connect(func():
		GameState.onboarding_seen = true
		GameState.save_progress()
		main_menu_requested.emit()
	)
	hud_root.add_child(_tutorial_skip_btn)

	_tutorial_done_card = PanelContainer.new()
	_tutorial_done_card.position = Vector2(360.0, 232.0)
	_tutorial_done_card.custom_minimum_size = Vector2(560.0, 0.0)
	_tutorial_done_card.visible = false
	_tutorial_done_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#4ade80"), 20, 22, Color(0.014, 0.050, 0.125, 0.95)))
	hud_root.add_child(_tutorial_done_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_tutorial_done_card.add_child(vbox)

	var hdr := Label.new()
	hdr.text = GameState.t("tut_done_title")
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(hdr, 34, true)
	hdr.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(hdr)

	var sub := Label.new()
	sub.text = GameState.t("tut_done_sub")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(500.0, 0.0)
	GameState.apply_font(sub, 16, false)
	sub.add_theme_color_override("font_color", Color("#e0f2fe"))
	vbox.add_child(sub)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	GameState.apply_row_dir(row)
	vbox.add_child(row)

	var go_btn := Button.new()
	go_btn.text = GameState.t("tut_go_arcade")
	go_btn.custom_minimum_size = Vector2(210.0, 50.0)
	GameState.apply_font(go_btn, 18, true)
	GameState.style_ocean_button(go_btn, Color("#059669"), 12, true, Color("#fef9c3"), 14, 6)
	go_btn.pressed.connect(func(): tutorial_start_arcade.emit())
	row.add_child(go_btn)

	var menu_btn := Button.new()
	menu_btn.text = GameState.t("main_menu")
	menu_btn.custom_minimum_size = Vector2(180.0, 50.0)
	GameState.apply_font(menu_btn, 17, true)
	GameState.style_ocean_button(menu_btn, Color("#334155"), 12, false, Color("#f0f9ff"), 14, 6)
	menu_btn.pressed.connect(func(): main_menu_requested.emit())
	row.add_child(menu_btn)


func _build_training_tip_card() -> void:
	if hud_root == null:
		return
	_training_tip_card = PanelContainer.new()
	_training_tip_card.position = Vector2(310.0, 108.0)
	_training_tip_card.custom_minimum_size = Vector2(520.0, 0.0)
	_training_tip_card.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 10, 8, Color(0.015, 0.050, 0.125, 0.86)))
	hud_root.add_child(_training_tip_card)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	GameState.apply_row_dir(top_r)
	_training_tip_card.add_child(top_r)

	var t_lbl := Label.new()
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.custom_minimum_size = Vector2(410.0, 0.0)
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.text = "%s: %s" % [GameState.t("training_tip_title"), GameState.t("training_tip_1")]
	GameState.apply_font(t_lbl, 12, false)
	GameState.apply_body_align(t_lbl)
	t_lbl.add_theme_color_override("font_color", Color("#e0f2fe"))
	top_r.add_child(t_lbl)

	var close_b := Button.new()
	close_b.text = GameState.t("dismiss_tip")
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(64.0, 26.0)
	GameState.apply_font(close_b, 12, true)
	GameState.style_ocean_button(close_b, Color("#334155"), 8, false, Color("#f0f9ff"), 6, 2)
	close_b.pressed.connect(func():
		_training_tip_dismissed = true
		if _training_tip_card != null:
			_training_tip_card.visible = false
	)
	top_r.add_child(close_b)


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.color = Color(0.01, 0.04, 0.10, 0.85)
	pause_overlay.visible = false
	add_child(pause_overlay)

	var center := CenterContainer.new()
	_pause_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_overlay.add_child(center)

	var panel := PanelContainer.new()
	_pause_panel = panel
	panel.custom_minimum_size = Vector2(1040.0, 560.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#38bdf8"), 22, 24))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = GameState.t("paused")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	GameState.apply_font(title, 29, true)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(title)

	var div_line := ColorRect.new()
	div_line.custom_minimum_size = Vector2(0.0, 2.0)
	div_line.color = Color(1.0, 0.82, 0.40, 0.42)
	div_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(div_line)

	# Quick Mid-Fight Audio Sliders (Music & SFX)
	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_row.add_theme_constant_override("separation", 18)
	GameState.apply_row_dir(audio_row)
	vbox.add_child(audio_row)

	var mus_group := HBoxContainer.new()
	mus_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mus_group.add_theme_constant_override("separation", 8)
	GameState.apply_row_dir(mus_group)
	audio_row.add_child(mus_group)

	_pause_mus_btn = _make_action_btn(GameState.t("vol_music"), Color("#0284c7"), false)
	_pause_mus_btn.custom_minimum_size = Vector2(96.0, 32.0)
	GameState.apply_font(_pause_mus_btn, 13, true)
	_pause_mus_btn.pressed.connect(func():
		GameState.music_enabled = not GameState.music_enabled
		if GameState.music_enabled and GameState.music_volume <= 0.001:
			GameState.music_volume = 0.80
		SfxPlayer.refresh_audio_levels()
		SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_refresh_pause_audio_btns()
	)
	_pause_mus_slider = HSlider.new()
	_pause_mus_slider.min_value = 0.0
	_pause_mus_slider.max_value = 100.0
	_pause_mus_slider.step = 5.0
	_pause_mus_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_mus_slider.custom_minimum_size = Vector2(120.0, 26.0)
	GameState.style_ocean_slider(_pause_mus_slider, Color("#38bdf8"))
	_pause_mus_slider.value_changed.connect(func(v: float):
		GameState.music_volume = clampf(v / 100.0, 0.0, 1.0)
		GameState.music_enabled = (v > 0.5)
		SfxPlayer.refresh_audio_levels()
		_refresh_pause_audio_btns()
	)
	_pause_mus_slider.drag_ended.connect(func(_changed: bool):
		GameState.save_progress()
	)
	_pause_mus_pct = Label.new()
	_pause_mus_pct.custom_minimum_size = Vector2(46.0, 26.0)
	_pause_mus_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_mus_pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(_pause_mus_pct, 13, true)
	_pause_mus_pct.add_theme_color_override("font_color", Color("#bae6fd"))
	mus_group.add_child(_pause_mus_btn)
	mus_group.add_child(_pause_mus_slider)
	mus_group.add_child(_pause_mus_pct)

	var sfx_group := HBoxContainer.new()
	sfx_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_group.add_theme_constant_override("separation", 8)
	GameState.apply_row_dir(sfx_group)
	audio_row.add_child(sfx_group)

	_pause_sfx_btn = _make_action_btn(GameState.t("vol_sfx"), Color("#0284c7"), false)
	_pause_sfx_btn.custom_minimum_size = Vector2(96.0, 32.0)
	GameState.apply_font(_pause_sfx_btn, 13, true)
	_pause_sfx_btn.pressed.connect(func():
		GameState.sound_enabled = not GameState.sound_enabled
		if GameState.sound_enabled and GameState.sound_volume <= 0.001:
			GameState.sound_volume = 0.80
		SfxPlayer.refresh_audio_levels()
		if GameState.sound_enabled and GameState.sound_volume > 0.001:
			SfxPlayer.play("ui_move", 0.04, -6.0)
		GameState.save_progress()
		_refresh_pause_audio_btns()
	)
	_pause_sfx_slider = HSlider.new()
	_pause_sfx_slider.min_value = 0.0
	_pause_sfx_slider.max_value = 100.0
	_pause_sfx_slider.step = 5.0
	_pause_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_sfx_slider.custom_minimum_size = Vector2(120.0, 26.0)
	GameState.style_ocean_slider(_pause_sfx_slider, Color("#fbbf24"))
	_pause_sfx_slider.value_changed.connect(func(v: float):
		GameState.sound_volume = clampf(v / 100.0, 0.0, 1.0)
		GameState.sound_enabled = (v > 0.5)
		SfxPlayer.refresh_audio_levels()
		_refresh_pause_audio_btns()
	)
	_pause_sfx_slider.drag_ended.connect(func(_changed: bool):
		GameState.save_progress()
		if GameState.sound_enabled and GameState.sound_volume > 0.001:
			SfxPlayer.play("ui_move", 0.04, -6.0)
	)
	_pause_sfx_pct = Label.new()
	_pause_sfx_pct.custom_minimum_size = Vector2(46.0, 26.0)
	_pause_sfx_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_sfx_pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(_pause_sfx_pct, 13, true)
	_pause_sfx_pct.add_theme_color_override("font_color", Color("#fde68a"))
	sfx_group.add_child(_pause_sfx_btn)
	sfx_group.add_child(_pause_sfx_slider)
	sfx_group.add_child(_pause_sfx_pct)
	_refresh_pause_audio_btns()

	var hbox := HBoxContainer.new()
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 16)
	vbox.add_child(hbox)

	var p1_card := PanelContainer.new()
	_p1_moves_card = p1_card
	p1_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p1_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p1_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color("#38bdf8"), 14, 14, Color(0.018, 0.06, 0.13, 0.85))
	)
	hbox.add_child(p1_card)

	var sc1 := ScrollContainer.new()
	sc1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc1.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p1_card.add_child(sc1)

	_p1_moves_box = VBoxContainer.new()
	_p1_moves_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p1_moves_box.add_theme_constant_override("separation", 6)
	sc1.add_child(_p1_moves_box)

	var p2_card := PanelContainer.new()
	_p2_moves_card = p2_card
	p2_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p2_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p2_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color("#f43f5e"), 14, 14, Color(0.06, 0.025, 0.08, 0.80))
	)
	hbox.add_child(p2_card)

	var sc2 := ScrollContainer.new()
	sc2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p2_card.add_child(sc2)

	_p2_moves_box = VBoxContainer.new()
	_p2_moves_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p2_moves_box.add_theme_constant_override("separation", 6)
	sc2.add_child(_p2_moves_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	GameState.apply_row_dir(btn_row)
	vbox.add_child(btn_row)

	pause_resume_btn = _make_action_btn(GameState.t("resume"), Color("#0284c7"), true)
	pause_resume_btn.pressed.connect(func(): resume_requested.emit())
	btn_row.add_child(pause_resume_btn)

	pause_rematch_btn = _make_action_btn(GameState.t("rematch"), Color("#059669"), false)
	pause_rematch_btn.pressed.connect(func(): rematch_requested.emit())
	btn_row.add_child(pause_rematch_btn)

	pause_chars_btn = _make_action_btn(GameState.t("char_select"), Color("#8b5cf6"), false)
	pause_chars_btn.pressed.connect(func(): char_select_requested.emit())
	btn_row.add_child(pause_chars_btn)

	pause_menu_btn = _make_action_btn(GameState.t("main_menu"), Color("#475569"), false)
	pause_menu_btn.pressed.connect(func():
		if GameState.game_mode == GameState.GameMode.ARCADE and not is_replay_mode:
			_open_quit_confirm(func(): main_menu_requested.emit())
		else:
			main_menu_requested.emit()
	)
	btn_row.add_child(pause_menu_btn)
	_apply_pause_mode_buttons()


func _build_match_over_overlay() -> void:
	match_over_overlay = ColorRect.new()
	match_over_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	match_over_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	match_over_overlay.color = Color(0.01, 0.03, 0.09, 0.76)
	match_over_overlay.visible = false
	add_child(match_over_overlay)

	var center := CenterContainer.new()
	_match_over_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match_over_overlay.add_child(center)

	var panel := PanelContainer.new()
	_match_over_panel = panel
	panel.custom_minimum_size = Vector2(740.0, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#ffd166"), 24, 28))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# Champion Spotlight Row (Winner Portrait + Battle Grade S/A/B/C)
	_match_spotlight_row = HBoxContainer.new()
	_match_spotlight_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_match_spotlight_row.add_theme_constant_override("separation", 22)
	_match_spotlight_row.visible = false
	GameState.apply_row_dir(_match_spotlight_row)
	vbox.add_child(_match_spotlight_row)

	_match_winner_port_panel = PanelContainer.new()
	_match_winner_port_panel.custom_minimum_size = Vector2(96.0, 96.0)
	_match_winner_port_panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#ffd166"), 14, 4, Color(0.015, 0.045, 0.10, 0.96)))
	_match_spotlight_row.add_child(_match_winner_port_panel)

	_match_winner_port_rect = TextureRect.new()
	_match_winner_port_rect.custom_minimum_size = Vector2(88.0, 88.0)
	_match_winner_port_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_match_winner_port_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_match_winner_port_panel.add_child(_match_winner_port_rect)

	_match_grade_panel = PanelContainer.new()
	_match_grade_panel.custom_minimum_size = Vector2(96.0, 96.0)
	_match_grade_panel.add_theme_stylebox_override("panel", GameState.make_ocean_panel_style(Color("#ffd166"), 14, 8, Color(0.14, 0.12, 0.03, 0.94)))
	_match_spotlight_row.add_child(_match_grade_panel)

	_match_grade_lbl = Label.new()
	_match_grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_grade_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	GameState.apply_font(_match_grade_lbl, 24, true)
	_match_grade_lbl.add_theme_color_override("font_color", Color("#ffd166"))
	_match_grade_panel.add_child(_match_grade_lbl)

	match_winner_label = Label.new()
	match_winner_label.custom_minimum_size = Vector2(660.0, 0.0)
	match_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(match_winner_label, 34, true)
	match_winner_label.add_theme_color_override("font_color", Color("#ffd166"))
	vbox.add_child(match_winner_label)

	match_extra_label = Label.new()
	match_extra_label.custom_minimum_size = Vector2(660.0, 0.0)
	match_extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match_extra_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(match_extra_label, 21, true)
	match_extra_label.add_theme_color_override("font_color", Color("#4ade80"))
	vbox.add_child(match_extra_label)

	var gold_div := ColorRect.new()
	gold_div.custom_minimum_size = Vector2(0.0, 2.0)
	gold_div.color = Color(1.0, 0.82, 0.40, 0.45)
	gold_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(gold_div)

	match_stats_card = PanelContainer.new()
	match_stats_card.add_theme_stylebox_override(
		"panel",
		GameState.make_ocean_panel_style(Color(0.22, 0.74, 0.97, 0.40), 12, 12, Color(0.015, 0.05, 0.11, 0.75))
	)
	vbox.add_child(match_stats_card)

	match_stats_label = Label.new()
	match_stats_label.custom_minimum_size = Vector2(640.0, 0.0)
	match_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GameState.apply_font(match_stats_label, 16, false)
	match_stats_label.add_theme_color_override("font_color", Color("#e0f2fe"))
	match_stats_card.add_child(match_stats_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	GameState.apply_row_dir(btn_row)
	vbox.add_child(btn_row)

	match_next_btn = _make_action_btn(GameState.t("next_stage"), Color("#d97706"), true)
	match_next_btn.pressed.connect(func(): next_stage_requested.emit())
	match_next_btn.visible = false
	btn_row.add_child(match_next_btn)

	match_rematch_btn = _make_action_btn(GameState.t("rematch"), Color("#059669"), true)
	match_rematch_btn.pressed.connect(func(): rematch_requested.emit())
	btn_row.add_child(match_rematch_btn)

	match_replay_btn = _make_action_btn(GameState.t("watch_replay"), Color("#7c3aed"), false)
	match_replay_btn.pressed.connect(func(): watch_replay_requested.emit())
	match_replay_btn.visible = false
	btn_row.add_child(match_replay_btn)

	match_chars_btn = _make_action_btn(GameState.t("char_select"), Color("#0284c7"), false)
	match_chars_btn.pressed.connect(func(): char_select_requested.emit())
	btn_row.add_child(match_chars_btn)

	match_menu_btn = _make_action_btn(GameState.t("main_menu"), Color("#475569"), false)
	match_menu_btn.pressed.connect(func():
		if _match_confirm_exit:
			_open_quit_confirm(func(): main_menu_requested.emit())
		else:
			main_menu_requested.emit()
	)
	btn_row.add_child(match_menu_btn)


func _build_confirm_overlay() -> void:
	confirm_overlay = ColorRect.new()
	confirm_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_overlay.color = Color(0.005, 0.02, 0.06, 0.86)
	confirm_overlay.visible = false
	confirm_overlay.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _confirm_panel == null or not _confirm_panel.get_global_rect().has_point(ev.global_position):
				SfxPlayer.play("ui_move", 0.04, -7.0)
				close_confirm()
	)
	add_child(confirm_overlay)

	var center := CenterContainer.new()
	_confirm_center = center
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_overlay.add_child(center)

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

	_confirm_stay_btn = _make_action_btn(GameState.t("confirm_stay"), Color("#0284c7"), true)
	_confirm_stay_btn.custom_minimum_size = Vector2(200.0, 48.0)
	_confirm_stay_btn.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		close_confirm()
	)
	btn_row.add_child(_confirm_stay_btn)

	_confirm_leave_btn = _make_action_btn(GameState.t("confirm_leave"), Color("#dc2626"), false)
	_confirm_leave_btn.custom_minimum_size = Vector2(200.0, 48.0)
	_confirm_leave_btn.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -6.0)
		GameState.arcade_tree.clear()
		GameState.arcade_current_node = {}
		confirm_overlay.visible = false
		if _confirm_callback.is_valid():
			_confirm_callback.call()
	)
	btn_row.add_child(_confirm_leave_btn)


func _set_bg_modal_focus(enabled: bool) -> void:
	var fm: Control.FocusMode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for b in [pause_resume_btn, pause_rematch_btn, pause_chars_btn, pause_menu_btn, _pause_sfx_btn, _pause_mus_btn, match_next_btn, match_rematch_btn, match_chars_btn, match_menu_btn]:
		if b != null:
			b.focus_mode = fm


func _open_quit_confirm(on_confirm: Callable) -> void:
	_confirm_callback = on_confirm
	_set_bg_modal_focus(false)
	confirm_overlay.visible = true
	SfxPlayer.play("ui_move", 0.04, -7.0)
	if _confirm_stay_btn != null:
		_suppress_focus_sfx = true
		_confirm_stay_btn.grab_focus()
		_suppress_focus_sfx = false


## Returns true if the destructive quit confirmation modal is currently visible.
func is_confirm_open() -> bool:
	return confirm_overlay != null and confirm_overlay.visible


## Updates the full-viewport cinema letterbox bars, speaker subtitle, and skip cue during pre-fight intros.
func set_intro_cinema(active: bool, letterbox_k: float, speaker: String, line: String, accent: Color, can_skip: bool, speaker_sub: String = "") -> void:
	_intro_active = active
	_intro_letterbox_k = clampf(letterbox_k, 0.0, 1.0)
	_intro_speaker = speaker
	_intro_speaker_sub = speaker_sub
	_intro_line = line
	_intro_accent = accent
	_intro_can_skip = can_skip
	if hud_root != null:
		hud_root.modulate.a = clampf(1.0 - _intro_letterbox_k * 1.15, 0.0, 1.0) if active else 1.0
	if touch_controls != null:
		var touch_on: bool = GameState.is_touch_active()
		var hide_for_cinema: bool = active and _intro_letterbox_k > 0.05
		var modal_open: bool = (pause_overlay != null and pause_overlay.visible) or (match_over_overlay != null and match_over_overlay.visible)
		var should_show: bool = touch_on and not hide_for_cinema
		touch_controls.visible = should_show
		touch_controls.set_battle_active(should_show and not modal_open)
	if _cinema_overlay != null:
		_cinema_overlay.visible = active and _intro_letterbox_k > 0.005
		if _cinema_overlay.visible:
			_cinema_overlay.queue_redraw()


## Dismisses the quit confirmation modal and restores background modal button focus.
func close_confirm() -> void:
	if confirm_overlay != null:
		confirm_overlay.visible = false
	_set_bg_modal_focus(true)
	_suppress_focus_sfx = true
	if pause_overlay != null and pause_overlay.visible and pause_resume_btn != null:
		pause_resume_btn.grab_focus()
	elif match_over_overlay != null and match_over_overlay.visible:
		if match_next_btn != null and match_next_btn.visible:
			match_next_btn.grab_focus()
		elif match_rematch_btn != null and match_rematch_btn.visible:
			match_rematch_btn.grab_focus()
	_suppress_focus_sfx = false


func _make_action_btn(txt: String, col: Color, is_primary: bool = false) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(180.0, 48.0)
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(btn, 16, true)
	var txt_col: Color = Color("#fef9c3") if is_primary else Color("#f0f9ff")
	GameState.style_ocean_button(btn, col, 12, is_primary, txt_col, 12, 8)
	btn.focus_entered.connect(func():
		if not _suppress_focus_sfx:
			SfxPlayer.play("ui_move", 0.05, -9.0)
	)
	return btn


class _CinemaIntroOverlay extends Control:
	var hud: BattleHUD = null

	func _draw() -> void:
		if hud == null or not hud._intro_active or hud._intro_letterbox_k <= 0.005:
			return
		var vp: Vector2 = size
		if vp.x < 10.0 or vp.y < 10.0:
			return
		var k: float = hud._intro_letterbox_k
		var safe_r: Rect2 = GameState.get_ui_layout(vp)["safe_rect"]
		var scale_f: float = clampf(vp.y / 720.0, 0.72, 1.35)
		var top_inset: float = maxf(0.0, safe_r.position.y)
		var bot_inset: float = maxf(0.0, vp.y - safe_r.end.y)
		var top_bar_h: float = maxf(roundf(vp.y * 0.125 * k), (top_inset + 34.0 * scale_f) * k)
		var bot_bar_h: float = maxf(roundf(vp.y * 0.135 * k), (bot_inset + 68.0 * scale_f) * k)
		var bar_col := Color(0.01, 0.015, 0.03, 0.94)
		var acc: Color = hud._intro_accent
		# Full-viewport edge-to-edge cinema letterbox bars (works on 16:9, 21:9, iPhones, Android, and 4:3)
		draw_rect(Rect2(0.0, 0.0, vp.x, top_bar_h), bar_col)
		draw_rect(Rect2(0.0, vp.y - bot_bar_h, vp.x, bot_bar_h), bar_col)
		# Crisp glowing accent trim lines along the cinema bar inner edges
		var trim_a: float = clampf((k - 0.15) / 0.85, 0.0, 1.0) * 0.65
		if trim_a > 0.02:
			draw_line(Vector2(0.0, top_bar_h - 1.0), Vector2(vp.x, top_bar_h - 1.0), Color(acc.r, acc.g, acc.b, trim_a), 2.0)
			draw_line(Vector2(0.0, vp.y - bot_bar_h + 1.0), Vector2(vp.x, vp.y - bot_bar_h + 1.0), Color(acc.r, acc.g, acc.b, trim_a), 2.0)

		if k < 0.45:
			return
		var txt_a: float = clampf((k - 0.45) / 0.45, 0.0, 1.0)
		var f_bold: Font = GameState.ui_font_bold
		var f_reg: Font = GameState.ui_font

		# Subtle skip badge centered inside top bar safe region (avoids notch/status bar)
		if hud._intro_can_skip:
			var skip_txt: String = GameState.t("intro_skip")
			var s_sz: int = int(roundf(14.0 * scale_f))
			var sx: float = (safe_r.position.x + 22.0) if GameState.is_rtl() else (safe_r.end.x - 240.0 * scale_f)
			var sy: float = top_inset + maxf(0.0, top_bar_h - top_inset) * 0.5 + 5.0 * scale_f
			GameState.draw_ui_text(self, f_bold, Vector2(sx, sy), skip_txt, HORIZONTAL_ALIGNMENT_LEFT if GameState.is_rtl() else HORIZONTAL_ALIGNMENT_RIGHT, 220.0 * scale_f, s_sz, Color(0.86, 0.94, 1.0, 0.74 * txt_a))

		# Speaker tag & matchup banter subtitle centered inside bottom bar safe region (avoids home indicator)
		if hud._intro_line != "":
			var spk: String = hud._intro_speaker
			var spk_sub: String = hud._intro_speaker_sub
			var is_rtl_i: bool = GameState.is_rtl()
			var sp_sz: int = int(roundf(16.0 * scale_f))
			var sb_sz: int = int(roundf(13.0 * scale_f))
			var ln_sz: int = int(roundf(22.0 * scale_f))
			var bar_top: float = vp.y - bot_bar_h
			var usable_h: float = maxf(48.0 * scale_f, bot_bar_h - bot_inset)
			var cw: float = maxf(240.0, safe_r.size.x - 48.0 * scale_f)
			var cx: float = safe_r.position.x + 24.0 * scale_f
			var sp_y: float = bar_top + usable_h * 0.34
			if spk_sub != "":
				var nm_w: float = ceilf(f_bold.get_string_size(spk, HORIZONTAL_ALIGNMENT_LEFT, -1, sp_sz).x) + 4.0
				var sub_w: float = ceilf(f_reg.get_string_size(spk_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sb_sz).x) + 4.0
				var sep_gap: float = 12.0 * scale_f
				var pair_w: float = nm_w + sep_gap * 2.0 + sub_w
				var px: float = safe_r.get_center().x - pair_w * 0.5
				if is_rtl_i:
					GameState.draw_ui_text(self, f_reg, Vector2(px, sp_y), spk_sub, HORIZONTAL_ALIGNMENT_RIGHT, sub_w, sb_sz, Color(0.80, 0.87, 0.96, 0.86 * txt_a), TextServer.DIRECTION_RTL)
					var div_x: float = px + sub_w + sep_gap
					draw_line(Vector2(div_x, sp_y - float(sb_sz) * 0.85), Vector2(div_x, sp_y + 2.0), Color(acc.r, acc.g, acc.b, 0.72 * txt_a), 2.0)
					GameState.draw_ui_text(self, f_bold, Vector2(div_x + sep_gap, sp_y), spk, HORIZONTAL_ALIGNMENT_RIGHT, nm_w, sp_sz, Color(acc.r, acc.g, acc.b, 0.98 * txt_a), TextServer.DIRECTION_RTL)
				else:
					GameState.draw_ui_text(self, f_bold, Vector2(px, sp_y), spk, HORIZONTAL_ALIGNMENT_LEFT, nm_w, sp_sz, Color(acc.r, acc.g, acc.b, 0.98 * txt_a), TextServer.DIRECTION_LTR)
					var div_x: float = px + nm_w + sep_gap
					draw_line(Vector2(div_x, sp_y - float(sb_sz) * 0.85), Vector2(div_x, sp_y + 2.0), Color(acc.r, acc.g, acc.b, 0.72 * txt_a), 2.0)
					GameState.draw_ui_text(self, f_reg, Vector2(div_x + sep_gap, sp_y), spk_sub, HORIZONTAL_ALIGNMENT_LEFT, sub_w, sb_sz, Color(0.80, 0.87, 0.96, 0.86 * txt_a), TextServer.DIRECTION_LTR)
			else:
				GameState.draw_ui_text(self, f_bold, Vector2(cx, sp_y), spk, HORIZONTAL_ALIGNMENT_CENTER, cw, sp_sz, Color(acc.r, acc.g, acc.b, 0.96 * txt_a))
			GameState.draw_ui_text(self, f_reg, Vector2(cx, bar_top + usable_h * 0.74), hud._intro_line, HORIZONTAL_ALIGNMENT_CENTER, cw, ln_sz, Color(0.96, 0.98, 1.0, 0.98 * txt_a))


class _HudDrawCanvas extends Control:
	func _draw() -> void:
		var hud: BattleHUD = get_meta("hud")
		if hud == null or hud.p1 == null or hud.p2 == null:
			return
		var f_bold: Font = GameState.ui_font_bold
		var f_reg: Font = GameState.ui_font
		var is_he: bool = (GameState.language == "he")
		var k_name: String = "name_he" if is_he else "name_en"

		# --- SKEWED ANIME ARCADE HEALTH BARS ---
		var bar_y: float = 30.0
		var bar_h: float = 30.0
		var bar_w: float = 456.0
		var skew: float = 14.0

		# P1 Bar (Left side, angled inward toward center timer)
		var p1_x: float = 104.0
		var p1_ratio: float = clampf(hud.p1.hp / hud.p1.max_hp, 0.0, 1.0)
		_draw_skew_bar(p1_x, bar_y, bar_w, bar_h, skew, 1.0, Color(0.03, 0.07, 0.14, 0.94), 3.5)
		_draw_skew_bar(p1_x, bar_y, bar_w, bar_h, skew, 1.0, Color(0.16, 0.06, 0.12, 0.92), 0.0)
		var hud_t: float = float(Time.get_ticks_msec()) * 0.001
		_draw_skew_bar_fill(p1_x, bar_y, bar_w, bar_h, skew, hud.p1_hp_trail, true, Color("#facc15"))
		var p1_hp_col: Color = Color("#22c55e") if p1_ratio > 0.35 else Color("#ef4444")
		_draw_skew_bar_fill(p1_x, bar_y, bar_w, bar_h, skew, p1_ratio, true, p1_hp_col)
		_draw_skew_bar_fill(p1_x, bar_y, bar_w, 9.0, skew * 0.3, p1_ratio, true, Color(1.0, 1.0, 1.0, 0.30))
		if p1_ratio <= 0.40 and hud.p1.hp > 0.0:
			var g1_a: float = 0.45 + 0.35 * sin(hud_t * 9.0)
			_draw_skew_bar_fill(p1_x, bar_y, bar_w, 4.0, skew * 0.14, p1_ratio, true, Color(1.0, 0.86, 0.30, g1_a))
		var p1_rim: Color = Color("#fb7185") if hud.p1.rage_active else Color("#38bdf8")
		_draw_skew_outline(p1_x, bar_y, bar_w, bar_h, skew, p1_rim, 3.6 if hud.p1.rage_active else 2.8)

		# P2 Bar (Right side, mirrored inward toward center timer)
		var p2_x: float = 720.0
		var p2_ratio: float = clampf(hud.p2.hp / hud.p2.max_hp, 0.0, 1.0)
		_draw_skew_bar(p2_x, bar_y, bar_w, bar_h, -skew, 1.0, Color(0.03, 0.07, 0.14, 0.94), 3.5)
		_draw_skew_bar(p2_x, bar_y, bar_w, bar_h, -skew, 1.0, Color(0.16, 0.06, 0.12, 0.92), 0.0)
		_draw_skew_bar_fill(p2_x, bar_y, bar_w, bar_h, -skew, hud.p2_hp_trail, false, Color("#facc15"))
		var p2_hp_col: Color = Color("#22c55e") if p2_ratio > 0.35 else Color("#ef4444")
		_draw_skew_bar_fill(p2_x, bar_y, bar_w, bar_h, -skew, p2_ratio, false, p2_hp_col)
		_draw_skew_bar_fill(p2_x, bar_y, bar_w, 9.0, -skew * 0.3, p2_ratio, false, Color(1.0, 1.0, 1.0, 0.30))
		if p2_ratio <= 0.40 and hud.p2.hp > 0.0:
			var g2_a: float = 0.45 + 0.35 * sin(hud_t * 9.0)
			_draw_skew_bar_fill(p2_x, bar_y, bar_w, 4.0, -skew * 0.14, p2_ratio, false, Color(1.0, 0.86, 0.30, g2_a))
		var p2_rim: Color = Color("#fb7185") if hud.p2.rage_active else Color("#f43f5e")
		_draw_skew_outline(p2_x, bar_y, bar_w, bar_h, -skew, p2_rim, 3.6 if hud.p2.rage_active else 2.8)

		# Painted High-Res Anime Portraits on Top Left & Right (reactive shake, glow, KO slash)!
		_draw_portrait_frame(Rect2(16.0, 14.0, 74.0, 74.0), hud.p1_portrait, hud.p1.data["colors"], Color("#38bdf8"), hud.p1, hud._p1_port_hit, hud_t)
		_draw_portrait_frame(Rect2(1190.0, 14.0, 74.0, 74.0), hud.p2_portrait, hud.p2.data["colors"], Color("#f43f5e"), hud.p2, hud._p2_port_hit, hud_t)

		# Hexagonal Center Round Timer Emblem
		var t_poly := PackedVector2Array([
			Vector2(586.0, 12.0), Vector2(694.0, 12.0),
			Vector2(708.0, 44.0), Vector2(692.0, 76.0),
			Vector2(588.0, 76.0), Vector2(572.0, 44.0),
		])
		draw_colored_polygon(t_poly, Color(0.04, 0.10, 0.22, 0.96))
		var t_out := PackedVector2Array(t_poly)
		t_out.append(t_poly[0])
		draw_polyline(t_out, Color("#ffd166"), 3.2, true)
		var t_int: int = clampi(int(ceilf(hud.round_timer)), 0, 99)
		var t_col: Color = Color("#ef4444") if (t_int <= 15 and GameState.game_mode != GameState.GameMode.TRAINING) else Color.WHITE
		var t_str: String = "∞" if GameState.game_mode == GameState.GameMode.TRAINING else ("%02d" % t_int)
		GameState.draw_ui_text(self, f_bold, Vector2(580.0, 61.0), t_str, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 40, t_col, TextServer.DIRECTION_LTR)

		if hud.is_replay_mode:
			var pill := Rect2(572.0, 82.0, 136.0, 24.0)
			GameState.draw_ocean_card(self, pill, Color(0.04, 0.06, 0.14, 0.88), Color("#ef4444"), 10, 2, 4)
			var pulse_dot: float = 0.5 + 0.5 * sin(hud_t * 6.5)
			draw_circle(Vector2(588.0, 94.0), 5.0, Color(0.95, 0.22, 0.28, 0.45 + 0.55 * pulse_dot))
			GameState.draw_ui_text(self, f_bold, Vector2(596.0, 98.5), GameState.t("replay_badge"), HORIZONTAL_ALIGNMENT_CENTER, 102.0, 12, Color("#fecaca"))
		elif GameState.game_mode == GameState.GameMode.ARCADE:
			var arc_txt: String = GameState.t("boss_intro") if GameState.arcade_stage >= ArcadeData.TOTAL_STAGES - 1 else ("%s %d/%d" % [GameState.t("arcade_banner"), GameState.arcade_stage + 1, ArcadeData.TOTAL_STAGES])
			var arc_pill := Rect2(566.0, 81.0, 148.0, 22.0)
			GameState.draw_ocean_card(self, arc_pill, Color(0.015, 0.050, 0.120, 0.88), Color("#ffd166"), 8, 1, 2)
			GameState.draw_ui_text(self, f_bold, Vector2(567.0, 97.5), arc_txt, HORIZONTAL_ALIGNMENT_CENTER, 148.0, 13, Color(0.0, 0.0, 0.0, 0.90))
			GameState.draw_ui_text(self, f_bold, Vector2(566.0, 96.5), arc_txt, HORIZONTAL_ALIGNMENT_CENTER, 148.0, 13, Color("#ffd166"))
		elif GameState.game_mode == GameState.GameMode.SURVIVAL:
			var wav_txt: String = GameState.t("survival_wave") % hud.survival_wave
			var wav_pill := Rect2(570.0, 81.0, 140.0, 22.0)
			GameState.draw_ocean_card(self, wav_pill, Color(0.015, 0.050, 0.120, 0.88), Color("#2dd4bf"), 8, 1, 2)
			GameState.draw_ui_text(self, f_bold, Vector2(571.0, 97.5), wav_txt, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(0.0, 0.0, 0.0, 0.90))
			GameState.draw_ui_text(self, f_bold, Vector2(570.0, 96.5), wav_txt, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color("#5eead4"))

		# Fighter Names & Golden Round Win Stars
		var p1_name: String = str(hud.p1.data[k_name])
		var p2_suffix: String = ""
		if GameState.game_mode == GameState.GameMode.TRAINING:
			p2_suffix = " (" + GameState.t("dummy_short") + ")"
		elif hud.p2.is_ai and not hud.p2.is_boss:
			p2_suffix = " (" + GameState.t("cpu_short") + ")"
		var p2_name: String = str(hud.p2.data[k_name]) + p2_suffix
		var p1_nw: float
		if hud._name_w_cache.has(p1_name):
			p1_nw = float(hud._name_w_cache[p1_name])
		else:
			if hud._name_w_cache.size() > 16:
				hud._name_w_cache.clear()
			p1_nw = minf(340.0, ceilf(f_bold.get_string_size(p1_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x) + 18.0)
			hud._name_w_cache[p1_name] = p1_nw
		var p2_nw: float
		if hud._name_w_cache.has(p2_name):
			p2_nw = float(hud._name_w_cache[p2_name])
		else:
			if hud._name_w_cache.size() > 16:
				hud._name_w_cache.clear()
			p2_nw = minf(340.0, ceilf(f_bold.get_string_size(p2_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x) + 18.0)
			hud._name_w_cache[p2_name] = p2_nw
		draw_rect(Rect2(98.0, 5.0, p1_nw, 23.0), Color(0.012, 0.040, 0.095, 0.72))
		draw_rect(Rect2(1182.0 - p2_nw, 5.0, p2_nw, 23.0), Color(0.012, 0.040, 0.095, 0.72))
		GameState.draw_ui_text(self, f_bold, Vector2(107.5, 24.5), p1_name, HORIZONTAL_ALIGNMENT_LEFT, 360.0, 19, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, f_bold, Vector2(106.0, 23.0), p1_name, HORIZONTAL_ALIGNMENT_LEFT, 360.0, 19, Color.WHITE)
		GameState.draw_ui_text(self, f_bold, Vector2(815.5, 24.5), p2_name, HORIZONTAL_ALIGNMENT_RIGHT, 360.0, 19, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, f_bold, Vector2(814.0, 23.0), p2_name, HORIZONTAL_ALIGNMENT_RIGHT, 360.0, 19, Color.WHITE)

		if GameState.game_mode != GameState.GameMode.TRAINING:
			var pip_step: float = 21.0 if hud.rounds_to_win >= 3 else 24.0
			for w in range(hud.rounds_to_win):
				var c1: Color = Color("#ffd166") if w < hud.p1_wins else Color(0.20, 0.28, 0.42, 0.8)
				draw_circle(Vector2(544.0 - float(w) * pip_step, 17.0), 8.0 if hud.rounds_to_win >= 3 else 8.5, c1)
				draw_arc(Vector2(544.0 - float(w) * pip_step, 17.0), 8.0 if hud.rounds_to_win >= 3 else 8.5, 0.0, TAU, 14, Color.WHITE, 1.8, true)
				var c2: Color = Color("#ffd166") if w < hud.p2_wins else Color(0.20, 0.28, 0.42, 0.8)
				draw_circle(Vector2(736.0 + float(w) * pip_step, 17.0), 8.0 if hud.rounds_to_win >= 3 else 8.5, c2)
				draw_arc(Vector2(736.0 + float(w) * pip_step, 17.0), 8.0 if hud.rounds_to_win >= 3 else 8.5, 0.0, TAU, 14, Color.WHITE, 1.8, true)

		# --- LIVE 8-ARM ALLOCATION INDICATOR BAR & ARCHETYPE TRAIT GAUGE ---
		_draw_arm_status_bar(Vector2(104.0, 70.0), hud.p1.arm_system, true, f_reg, hud.p1.arm_stance)
		_draw_trait_gauge(Vector2(104.0, 88.0), hud.p1, true, f_bold)
		_draw_arm_status_bar(Vector2(720.0, 70.0), hud.p2.arm_system, false, f_reg, hud.p2.arm_stance)
		_draw_trait_gauge(Vector2(720.0, 88.0), hud.p2, false, f_bold)

		# --- ONLINE 1v1 TRANSPORT / PING / ROLLBACK PILL & LOCAL PLAYER INDICATOR ---
		if hud.is_online:
			var rtt: int = NetManager.get_effective_rtt_ms()
			var is_p2p: bool = NetManager.rtc_open
			var p_col: Color = Color("#4ade80") if (is_p2p or (rtt > 0 and rtt < 80)) else (Color("#fbbf24") if rtt < 150 else Color("#fb7185"))
			var transport_tag: String = GameState.t("online_p2p_tag") if is_p2p else GameState.t("online_relay_tag")
			var ping_txt: String = ("%s %d ms" % [transport_tag, rtt]) if rtt > 0 else ("%s -- ms" % transport_tag)
			if NetManager.last_rollback_frames > 0:
				ping_txt += "  " + (GameState.t("online_rb_fmt") % NetManager.last_rollback_frames)
			var pp := Rect2(552.0, 72.0, 176.0, 22.0)
			GameState.draw_ocean_card(self, pp, Color(0.015, 0.055, 0.130, 0.90), Color(p_col.r, p_col.g, p_col.b, 0.72), 8, 1, 0)
			draw_circle(Vector2(pp.position.x + 12.0, pp.get_center().y), 3.8, p_col)
			GameState.draw_ui_text(self, f_bold, Vector2(pp.position.x + 18.0, pp.position.y + 15.5), ping_txt, HORIZONTAL_ALIGNMENT_CENTER, pp.size.x - 22.0, 11, Color("#e0f2fe"), TextServer.DIRECTION_LTR)
			var tag_x: float = 438.0 if hud.local_slot == 0 else 788.0
			var tag_c: Color = Color("#38bdf8") if hud.local_slot == 0 else Color("#f43f5e")
			GameState.draw_ocean_card(self, Rect2(tag_x, 7.0, 54.0, 19.0), Color(tag_c.r * 0.22, tag_c.g * 0.22, tag_c.b * 0.22, 0.94), tag_c, 6, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(tag_x, 21.0), GameState.t("online_you_tag"), HORIZONTAL_ALIGNMENT_CENTER, 54.0, 10, Color.WHITE)
			if hud.online_syncing:
				var sy_sync: float = 150.0 if GameState.is_touch_active() else 102.0
				GameState.draw_ocean_card(self, Rect2(560.0, sy_sync, 160.0, 26.0), Color(0.06, 0.04, 0.01, 0.92), Color("#fbbf24"), 9, 1, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(564.0, sy_sync + 17.5), GameState.t("online_syncing"), HORIZONTAL_ALIGNMENT_CENTER, 152.0, 12, Color("#fef08a"))

		# --- SF6-STYLE SIDE COMBAT FEED BADGES (dynamically cleared below combo counter) ---
		var p1_cb_has_combo: bool = (hud.p1 != null and hud.p1.combo_hits >= 2 and hud.p1.combo_display_timer > 0.0)
		var p2_cb_has_combo: bool = (hud.p2 != null and hud.p2.combo_hits >= 2 and hud.p2.combo_display_timer > 0.0 and not (GameState.is_touch_active() and GameState.game_mode == GameState.GameMode.TRAINING))
		_draw_combat_badges(hud.p1_combat_badges, true, f_bold, p1_cb_has_combo)
		_draw_combat_badges(hud.p2_combat_badges, false, f_bold, p2_cb_has_combo)

		# --- ACHIEVEMENT UNLOCK TOAST ---
		if hud._ach_toast_timer > 0.0 and not hud._ach_toast_active.is_empty():
			var ta: Dictionary = hud._ach_toast_active
			var rem_t: float = hud._ach_toast_timer
			var elap_t: float = hud._ach_toast_dur - rem_t
			var alpha_t: float = clampf(minf(elap_t / 0.22, rem_t / 0.35), 0.0, 1.0)
			var ty_toast: float = (148.0 if GameState.is_touch_active() else 112.0) - (1.0 - alpha_t) * 14.0
			var tr := Rect2(440.0, ty_toast, 400.0, 58.0)
			var toast_col: Color = ta.get("color", Color("#ffd166"))
			GameState.draw_ocean_card(self, tr, Color(0.016, 0.058, 0.135, 0.94 * alpha_t), Color(toast_col.r, toast_col.g, toast_col.b, alpha_t), 14, 2, 10)
			GameState.draw_vector_icon(self, str(ta.get("icon", "trophy")), Vector2(tr.position.x + 30.0, tr.get_center().y), 16.0, Color(toast_col.r, toast_col.g, toast_col.b, alpha_t), not OS.has_feature("web"))
			var is_he_t: bool = GameState.is_rtl()
			var t_hdr: String = GameState.t("ach_unlocked_banner")
			var t_title: String = str(ta.get("title_he" if is_he_t else "title_en", ""))
			var t_rew: String = str(ta.get("reward_tag_he" if is_he_t else "reward_tag_en", ""))
			if t_rew != "":
				t_title += "  •  +" + t_rew
			GameState.draw_ui_text(self, f_bold, Vector2(tr.position.x + 56.0, tr.position.y + 21.0), t_hdr, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x - 68.0, 11, Color(toast_col.r, toast_col.g, toast_col.b, alpha_t))
			GameState.draw_ui_text(self, f_bold, Vector2(tr.position.x + 56.0, tr.position.y + 44.0), t_title, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x - 68.0, 16, Color(1.0, 1.0, 1.0, alpha_t))

		# --- INK / SUPER METER FRAMES & BURST BADGES ---
		var cd1: float = clampf(hud.p1.special_cooldown / maxf(hud.p1.special_cooldown_max, 0.1), 0.0, 1.0)
		var cd2: float = clampf(hud.p2.special_cooldown / maxf(hud.p2.special_cooldown_max, 0.1), 0.0, 1.0)
		_draw_ink_frame(hud.ink_bar_p1.position, hud.ink_bar_p1.size.x, hud.ink_bar_p1.size.y, hud.p1.ink, true, f_bold, hud.p1.burst_ready, hud.p1.momentum_timer > 0.0, hud.p1.ex_prime_timer > 0.0, cd1)
		_draw_ink_frame(hud.ink_bar_p2.position, hud.ink_bar_p2.size.x, hud.ink_bar_p2.size.y, hud.p2.ink, false, f_bold, hud.p2.burst_ready, hud.p2.momentum_timer > 0.0, hud.p2.ex_prime_timer > 0.0, cd2)

		# Quick control hint strip with keycap pills above Pause button (strictly between the two Ink bars)
		if not GameState.is_touch_active():
			var has_pad: bool = hud._cached_has_pad
			var hint_items: Array = []
			if has_pad:
				hint_items = [
					{"key": "X", "label": "קומבו" if is_he else "Attack", "col": Color("#38bdf8")},
					{"key": "Y", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
					{"key": "B", "label": "מיוחד" if is_he else "Spec", "col": Color("#a855f7")},
					{"key": "A", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
					{"key": "↓/LT", "label": "הגנה" if is_he else "Guard", "col": Color("#14b8a6")},
					{"key": "RT", "label": "סופר/חילוץ" if is_he else "Super", "col": Color("#fbbf24")},
				]
			elif GameState.game_mode != GameState.GameMode.VS_PLAYER:
				hint_items = [
					{"key": "J", "label": "קומבו" if is_he else "Attack", "col": Color("#38bdf8")},
					{"key": "K", "label": "חזקה" if is_he else "Heavy", "col": Color("#f59e0b")},
					{"key": "L", "label": "מיוחד (EX)" if is_he else "Spec (EX)", "col": Color("#a855f7")},
					{"key": "I", "label": "לפיתה" if is_he else "Grab", "col": Color("#f43f5e")},
					{"key": "↓/←", "label": "הגנה" if is_he else "Guard", "col": Color("#14b8a6")},
					{"key": "H", "label": "סופר/חילוץ" if is_he else "Super/Burst", "col": Color("#fbbf24")},
				]
			else:
				hint_items = [
					{"key": "F G R T Q E", "label": "שחקן 1" if is_he else "P1", "col": Color("#38bdf8")},
					{"key": "J K U I P ;", "label": "שחקן 2" if is_he else "P2", "col": Color("#f43f5e")},
				]
			var strip_y: float = 632.0 if GameState.game_mode == GameState.GameMode.TRAINING else 646.0
			GameState.draw_hint_strip(self, f_bold, f_reg, 640.0, strip_y, hint_items, 11, 486.0, true)
			if hud.pause_btn != null and hud.pause_btn.visible and (GameState.game_mode != GameState.GameMode.TRAINING or GameState.tutorial_mode):
				var pb_r := Rect2(hud.pause_btn.position, hud.pause_btn.size)
				var esc_x: float = (pb_r.position.x - 40.0) if GameState.tutorial_mode else (pb_r.end.x + 6.0)
				GameState.draw_keycap_pill(self, f_bold, Vector2(esc_x, pb_r.position.y + 6.0), "ESC", Color("#38bdf8"), 10, 20.0)
			if hud.replay_takeover_btn != null and hud.replay_takeover_btn.visible:
				var rt_r := Rect2(hud.replay_takeover_btn.position, hud.replay_takeover_btn.size)
				GameState.draw_keycap_pill(self, f_bold, Vector2(rt_r.end.x + 6.0, rt_r.position.y + 6.0), "F5", Color("#f59e0b"), 10, 20.0)
			if GameState.game_mode == GameState.GameMode.TRAINING and not GameState.tutorial_mode:
				for tb_pair in [
					[hud.train_dummy_btn, "F1", Color("#c084fc")],
					[hud.pause_btn, "ESC", Color("#38bdf8")],
					[hud.train_reset_btn, "F2", Color("#38bdf8")],
					[hud.train_trial_btn, "F3", Color("#4ade80")],
					[hud.train_hitbox_btn, "F4", Color("#2dd4bf")],
				]:
					var tb: Button = tb_pair[0]
					if tb != null and tb.visible:
						var tb_r := Rect2(tb.position, tb.size)
						GameState.draw_keycap_pill(self, f_bold, Vector2(tb_r.get_center().x - 14.0, tb_r.position.y - 16.0), str(tb_pair[1]), tb_pair[2], 9, 14.0)
		elif hud.pause_btn != null and hud.pause_btn.visible:
			var pb_rt := Rect2(hud.pause_btn.position, hud.pause_btn.size)
			GameState.draw_vector_icon(self, "pause", Vector2(pb_rt.position.x + 22.0, pb_rt.get_center().y), 9.0, Color("#e0f2fe"), true)

		# --- ANIME COMBO COUNTERS ---
		var touch_on_hud: bool = GameState.is_touch_active()
		var is_train_hud: bool = (GameState.game_mode == GameState.GameMode.TRAINING)
		var p1_has_combo: bool = (hud.p1.combo_hits >= 2 and hud.p1.combo_display_timer > 0.0)
		var p2_has_combo: bool = (hud.p2.combo_hits >= 2 and hud.p2.combo_display_timer > 0.0 and not (touch_on_hud and is_train_hud))
		if p1_has_combo:
			var c1_x: float = (122.0 if (touch_on_hud and is_train_hud) else 44.0)
			var c1_y: float = 204.0 if touch_on_hud else 168.0
			_draw_combo_badge(Vector2(c1_x, c1_y), hud.p1.combo_hits, hud.p1.combo_damage, Color("#38bdf8"), f_bold, true, hud._p1_combo_pop)
		if p2_has_combo:
			var c2_y: float = 204.0 if touch_on_hud else 168.0
			_draw_combo_badge(Vector2(1016.0, c2_y), hud.p2.combo_hits, hud.p2.combo_damage, Color("#f43f5e"), f_bold, false, hud._p2_combo_pop)

		# --- TRAINING MODE LIVE INFO & MOVE GUIDE (auto-hidden during cinematic Supers & Tutorial) ---
		if GameState.game_mode == GameState.GameMode.TRAINING and not GameState.tutorial_mode and not hud.super_cine_active and hud.cutin_timer <= 0.0:
			_draw_training_panel(hud, f_bold, f_reg)
		elif GameState.tutorial_mode and not hud.tutorial_completed and not hud.super_cine_active and hud.cutin_timer <= 0.0:
			_draw_tutorial_card(hud, f_bold)

		# --- CINEMATIC ANIME 8-ARM SUPER CUT-IN SLASH! ---
		if hud.cutin_timer > 0.0:
			_draw_super_cutin(hud, f_bold)

		# --- CENTER ROUND / VS / KO BANNER ---
		if hud.banner_timer > 0.0 and hud.banner_text != "":
			var vp_b: Vector2 = get_viewport().get_visible_rect().size
			var off_b: Vector2 = hud.hud_root.position if hud.hud_root != null else Vector2.ZERO
			var s_b: float = maxf(hud.hud_root.scale.x, 0.01) if hud.hud_root != null else 1.0
			var bx_min: float = minf(-360.0, (-off_b.x - 20.0) / s_b)
			var bx_max: float = maxf(1640.0, (vp_b.x - off_b.x + 20.0) / s_b)
			var bw_full: float = bx_max - bx_min
			var prog: float = 1.0 - (hud.banner_timer / hud.banner_duration)
			var alpha: float = 1.0 if prog < 0.78 else (1.0 - (prog - 0.78) / 0.22)
			var pop_s: float = lerpf(1.26, 1.0, pow(clampf(prog / 0.16, 0.0, 1.0), 0.55))
			draw_rect(Rect2(bx_min, 260.0, bw_full, 146.0), Color(0.02, 0.06, 0.15, 0.82 * alpha))
			for sl_i in range(4):
				var sl_y: float = 282.0 + float(sl_i) * 32.0
				draw_line(Vector2(bx_min, sl_y), Vector2(bx_max, sl_y), Color(hud.banner_color.r, hud.banner_color.g, hud.banner_color.b, 0.12 * alpha), 2.5)
			draw_line(Vector2(bx_min, 260.0), Vector2(bx_max, 260.0), Color(hud.banner_color.r, hud.banner_color.g, hud.banner_color.b, alpha), 4.5)
			draw_line(Vector2(bx_min, 406.0), Vector2(bx_max, 406.0), Color(hud.banner_color.r, hud.banner_color.g, hud.banner_color.b, alpha), 4.5)

			if not hud.show_vs_splash and GameState.tex_glow != null:
				var gl_w: float = 420.0 * pop_s
				draw_texture_rect(GameState.tex_glow, Rect2(640.0 - gl_w * 0.5, 333.0 - 95.0, gl_w, 190.0), false, Color(hud.banner_color.r, hud.banner_color.g, hud.banner_color.b, 0.34 * alpha))

			if hud.show_vs_splash:
				if hud.p1_portrait != null:
					draw_texture_rect(hud.p1_portrait, Rect2(260.0, 272.0, 122.0, 122.0), false, Color(1, 1, 1, alpha))
					draw_rect(Rect2(260.0, 272.0, 122.0, 122.0), Color(0.22, 0.74, 0.97, alpha), false, 3.5)
				if hud.p2_portrait != null:
					draw_texture_rect(hud.p2_portrait, Rect2(898.0, 272.0, 122.0, 122.0), false, Color(1, 1, 1, alpha))
					draw_rect(Rect2(898.0, 272.0, 122.0, 122.0), Color(0.95, 0.25, 0.37, alpha), false, 3.5)

			var b_fsz: int = int(roundf(68.0 * pop_s))
			var b_yoff: float = 345.0 + (pop_s - 1.0) * 18.0
			GameState.draw_ui_text(self, f_bold, Vector2(4.0, b_yoff + 5.0), hud.banner_text, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, b_fsz, Color(0.0, 0.0, 0.0, 0.8 * alpha))
			GameState.draw_ui_text(self, f_bold, Vector2(0.0, b_yoff), hud.banner_text, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, b_fsz, Color(hud.banner_color.r, hud.banner_color.g, hud.banner_color.b, alpha))
			if hud.banner_subtext != "":
				GameState.draw_ui_text(self, f_bold, Vector2(0.0, 390.0), hud.banner_subtext, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 25, Color(1.0, 1.0, 1.0, alpha))


	func _draw_tutorial_card(hud: BattleHUD, f_bold: Font) -> void:
		var card_r := Rect2(290.0, 108.0, 700.0, 62.0)
		GameState.draw_ocean_card(self, card_r, Color(0.014, 0.052, 0.130, 0.92), Color("#38bdf8"), 14, 2, 8)
		# 3 progress pips centered along top edge
		var pip_y: float = card_r.position.y + 16.0
		for pi in range(3):
			var px: float = card_r.get_center().x + float(pi - 1) * 34.0
			var is_done: bool = (pi < hud.tutorial_step)
			var is_cur: bool = (pi == hud.tutorial_step)
			var pcol: Color = Color("#4ade80") if is_done else (Color("#ffd166") if is_cur else Color("#334155"))
			draw_circle(Vector2(px, pip_y), 7.5 if is_cur else 6.0, pcol)
			draw_arc(Vector2(px, pip_y), 7.5 if is_cur else 6.0, 0.0, TAU, 14, Color.WHITE, 1.5, true)
		var is_t: bool = GameState.is_touch_active()
		var key_name: String = "tut_step_1_touch" if is_t else "tut_step_1_kb"
		if hud.tutorial_step == 1:
			key_name = "tut_step_2_touch" if is_t else "tut_step_2_kb"
		elif hud.tutorial_step >= 2:
			key_name = "tut_step_3_touch" if is_t else "tut_step_3_kb"
		var msg: String = GameState.t(key_name)
		GameState.draw_ui_text(self, f_bold, Vector2(card_r.position.x + 17.0, card_r.position.y + 50.0), msg, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 32.0, 18, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, f_bold, Vector2(card_r.position.x + 16.0, card_r.position.y + 49.0), msg, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 32.0, 18, Color("#fef08a"))


	func _draw_training_panel(hud: BattleHUD, f_bold: Font, f_reg: Font) -> void:
		var d_key: String = "dummy_stand"
		if GameState.training_dummy_mode == GameState.DummyMode.GUARD:
			d_key = "dummy_guard"
		elif GameState.training_dummy_mode == GameState.DummyMode.AUTO_GUARD:
			d_key = "dummy_auto_guard"
		elif GameState.training_dummy_mode == GameState.DummyMode.JUMP:
			d_key = "dummy_jump"

		var is_he: bool = (GameState.language == "he")
		var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
		var stat_pairs: Array = [
			{"label": GameState.t("last_hit"), "value": str(hud.training_last_dmg), "col": Color("#ffd166")},
			{"label": GameState.t("max_combo"), "value": str(hud.training_best_combo), "col": Color("#4ade80")},
		]

		if GameState.is_touch_active():
			# Compact card safely between P2 Ink bar (y<=144) and Touch Burst button (y>=394)
			var mob_r := Rect2(884.0, 152.0, 378.0, 118.0)
			GameState.draw_ocean_card(self, mob_r, Color(0.025, 0.075, 0.16, 0.84), Color(0.49, 0.23, 0.93, 0.85), 12, 2, 6)
			GameState.draw_ui_text(self, f_bold, Vector2(898.0, 174.0), GameState.t(d_key), align, 350.0, 15, Color("#c084fc"))
			GameState.draw_stat_row(self, f_bold, f_reg, Rect2(892.0, 180.0, 362.0, 24.0), stat_pairs, 13)
			if not hud.current_trial.is_empty():
				var cleared_m: bool = hud.trials_cleared[clampi(hud.trial_idx, 0, hud.trials_cleared.size() - 1)]
				var tr_hdr_m: String = "%s %d/3" % [GameState.t("trial_title"), hud.trial_idx + 1]
				if cleared_m:
					tr_hdr_m += (" (הושלם)" if is_he else " (OK)")
				var k_tr_m: String = "title_he" if is_he else "title_en"
				GameState.draw_ui_text(self, f_bold, Vector2(898.0, 224.0), tr_hdr_m, align, 350.0, 13, Color("#4ade80") if cleared_m else Color("#fbbf24"))
				GameState.draw_ui_text(self, f_reg, Vector2(898.0, 248.0), str(hud.current_trial.get(k_tr_m, "")), align, 350.0, 13, Color.WHITE)

			# Compact Input History cleanly above left stick grab zone (y < 302)
			var mob_h_cnt: int = mini(hud.input_history.size(), 5)
			for h_i in range(mob_h_cnt):
				var h_item: Dictionary = hud.input_history[h_i]
				var hy: float = 156.0 + float(h_i) * 24.0
				var hc: Color = h_item["col"]
				GameState.draw_ocean_card(self, Rect2(18.0, hy, 86.0, 20.0), Color(0.03, 0.085, 0.17, 0.88), hc, 7, 2, 4)
				GameState.draw_ui_text(self, f_bold, Vector2(22.0, hy + 15.0), str(h_item["label"]), HORIZONTAL_ALIGNMENT_CENTER, 78.0, 12, Color.WHITE)
			return

		var panel_r := Rect2(848.0, 108.0, 414.0, 248.0)
		GameState.draw_ocean_card(self, panel_r, Color(0.025, 0.075, 0.16, 0.84), Color(0.49, 0.23, 0.93, 0.85), 14, 2, 8)

		GameState.draw_ui_text(self, f_bold, Vector2(862.0, 130.0), GameState.t(d_key), align, 386.0, 16, Color("#c084fc"))
		GameState.draw_stat_row(self, f_bold, f_reg, Rect2(856.0, 136.0, 398.0, 24.0), stat_pairs, 13)
		if hud.training_frame_adv_timer > 0.0:
			var fa: int = hud.training_frame_adv
			var fa_col: Color = Color("#38bdf8") if fa > 0 else (Color("#fb7185") if fa < 0 else Color("#fde047"))
			var fa_txt: String = (GameState.t("frame_adv_plus") % fa) if fa > 0 else ((GameState.t("frame_adv_minus") % fa) if fa < 0 else GameState.t("frame_adv_even"))
			var fa_x: float = 860.0 if is_he else 1110.0
			GameState.draw_ocean_card(self, Rect2(fa_x, 113.0, 138.0, 24.0), Color(0.03, 0.08, 0.16, 0.92), fa_col, 8, 2, 4)
			GameState.draw_ui_text(self, f_bold, Vector2(fa_x + 4.0, 129.5), fa_txt, HORIZONTAL_ALIGNMENT_CENTER, 130.0, 12, fa_col)

		var cmd_list_tr: Array = hud.p1.data.get("command_list", [])
		var k_inp_tr: String = "input_he" if is_he else "input_en"
		var k_mv_tr: String = "name_he" if is_he else "name_en"
		var tr_rows: int = mini(cmd_list_tr.size(), 6)
		for m_i in range(tr_rows):
			var ce: Dictionary = cmd_list_tr[m_i]
			var meta_tr: Dictionary = Localization.classify_move_category(str(ce.get("cat", "combat")), is_he)
			var c_tr: Color = meta_tr["color"]
			var ry: float = 166.0 + float(m_i) * 30.0
			var inp_w: float = 104.0
			var ix: float = (panel_r.end.x - 14.0 - inp_w) if is_he else (panel_r.position.x + 14.0)
			GameState.draw_ocean_card(self, Rect2(ix, ry, inp_w, 22.0), Color(c_tr.r * 0.18, c_tr.g * 0.18, c_tr.b * 0.18, 0.92), Color(c_tr.r, c_tr.g, c_tr.b, 0.72), 6, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(ix + 4.0, ry + 15.0), str(ce.get(k_inp_tr, "")), HORIZONTAL_ALIGNMENT_CENTER, inp_w - 8.0, 10, c_tr.lightened(0.32))
			var tx_tr: float = (panel_r.position.x + 14.0) if is_he else (ix + inp_w + 10.0)
			var tw_tr: float = panel_r.size.x - inp_w - 38.0
			GameState.draw_ui_text(self, f_reg, Vector2(tx_tr, ry + 16.0), str(ce.get(k_mv_tr, "")), align, tw_tr, 13, Color("#e0f2fe"))

		# Combo Trial Card directly below Training move guide
		if not hud.current_trial.is_empty():
			var tr_r := Rect2(848.0, 364.0, 414.0, 52.0)
			var cleared: bool = hud.trials_cleared[clampi(hud.trial_idx, 0, hud.trials_cleared.size() - 1)]
			var tr_bg: Color = Color(0.03, 0.14, 0.12, 0.88) if cleared else Color(0.035, 0.095, 0.20, 0.88)
			var tr_bd: Color = Color("#4ade80") if cleared else Color("#fbbf24")
			GameState.draw_ocean_card(self, tr_r, tr_bg, tr_bd, 12, 2, 6)
			var k_tr: String = "title_he" if is_he else "title_en"
			var tr_hdr: String = "%s %d/3" % [GameState.t("trial_title"), hud.trial_idx + 1]
			if cleared:
				tr_hdr += (" (הושלם)" if is_he else " (OK)")
			GameState.draw_ui_text(self, f_bold, Vector2(862.0, 384.0), tr_hdr, align, 386.0, 13, Color("#4ade80") if cleared else Color("#fbbf24"))
			GameState.draw_ui_text(self, f_reg, Vector2(862.0, 406.0), str(hud.current_trial.get(k_tr, "")), align, 386.0, 13, Color.WHITE)

		# Live Input History pills on left edge
		for h_i in range(hud.input_history.size()):
			var h_item: Dictionary = hud.input_history[h_i]
			var hy: float = 250.0 + float(h_i) * 28.0
			var hc: Color = h_item["col"]
			GameState.draw_ocean_card(self, Rect2(18.0, hy, 88.0, 22.0), Color(0.03, 0.085, 0.17, 0.88), hc, 8, 2, 4)
			GameState.draw_ui_text(self, f_bold, Vector2(22.0, hy + 16.0), str(h_item["label"]), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 12, Color.WHITE)


	func _draw_super_cutin(hud: BattleHUD, font: Font) -> void:
		var vp_c: Vector2 = get_viewport().get_visible_rect().size
		var off_c: Vector2 = hud.hud_root.position if hud.hud_root != null else Vector2.ZERO
		var s_c: float = maxf(hud.hud_root.scale.x, 0.01) if hud.hud_root != null else 1.0
		var cx_min: float = minf(-360.0, (-off_c.x - 20.0) / s_c)
		var cx_max: float = maxf(1640.0, (vp_c.x - off_c.x + 20.0) / s_c)
		var cy_min: float = minf(-120.0, (-off_c.y - 20.0) / s_c)
		var cy_max: float = maxf(840.0, (vp_c.y - off_c.y + 20.0) / s_c)
		var prog: float = 1.0 - (hud.cutin_timer / hud.cutin_duration)
		var slide_in: float = clampf(prog * 6.5, 0.0, 1.0)
		var exit_t: float = 0.0 if prog < 0.58 else clampf((prog - 0.58) / 0.42, 0.0, 1.0)
		var fade_out: float = 1.0 - exit_t
		var dir_cut: float = 1.0 if hud.cutin_from_left else -1.0
		var slide_x: float = lerpf(-380.0 * dir_cut, 0.0, pow(slide_in, 0.45)) + exit_t * exit_t * 420.0 * dir_cut

		# Subtle vignette dim that keeps both fighters fully readable on the stage below
		draw_rect(Rect2(cx_min, cy_min, cx_max - cx_min, cy_max - cy_min), Color(0.01, 0.02, 0.07, 0.26 * fade_out))

		# Upper-third slanted anime band (y = 110..264): sits above fighter heads and below HP/Ink bars
		var band := PackedVector2Array([
			Vector2(cx_min, 134.0), Vector2(cx_max, 110.0),
			Vector2(cx_max, 240.0), Vector2(cx_min, 264.0),
		])
		draw_colored_polygon(band, Color(0.02, 0.04, 0.12, 0.86 * fade_out))
		var c: Color = hud.cutin_color
		draw_line(Vector2(cx_min, 130.0), Vector2(cx_max, 106.0), Color(c.r, c.g, c.b, 0.35 * fade_out), 8.0)
		draw_line(Vector2(cx_min, 134.0), Vector2(cx_max, 110.0), Color(c.r, c.g, c.b, fade_out), 4.5)
		draw_line(Vector2(cx_min, 264.0), Vector2(cx_max, 240.0), Color(1.0, 0.84, 0.25, fade_out), 4.5)

		# High-speed scrolling anime streak lines inside band + racing specular sweep
		for i in range(7):
			var ly: float = 138.0 + float(i) * 16.0
			var dash_off: float = fmod(hud.hud_time * 1750.0 * dir_cut + float(i) * 210.0 + 3200.0, 1800.0) - 300.0
			draw_line(Vector2(cx_min, ly + 6.0), Vector2(cx_max, ly - 18.0), Color(c.r, c.g, c.b, 0.22 * fade_out), 2.0)
			draw_line(Vector2(dash_off - 90.0, ly), Vector2(dash_off + 90.0, ly - 4.0), Color(1.0, 1.0, 1.0, 0.32 * fade_out), 2.6)

		var sweep_t: float = clampf(prog * 2.0, 0.0, 1.2)
		if sweep_t < 1.1:
			var sw_x: float = lerpf(cx_min, cx_max, sweep_t / 1.1) if hud.cutin_from_left else lerpf(cx_max, cx_min, sweep_t / 1.1)
			draw_line(Vector2(sw_x - 24.0, 262.0), Vector2(sw_x + 38.0, 110.0), Color(1.0, 1.0, 1.0, 0.30 * fade_out), 26.0)

		# Compact portrait (132x132) + elemental halo + bevel frame + Super Name
		var px: float = (118.0 if hud.cutin_from_left else 1030.0) + slide_x
		var p_rect := Rect2(px, 122.0, 132.0, 132.0)
		if GameState.tex_glow != null:
			draw_texture_rect(GameState.tex_glow, Rect2(px - 26.0, 96.0, 184.0, 184.0), false, Color(c.r, c.g, c.b, 0.60 * fade_out))
		if hud.cutin_portrait != null:
			draw_texture_rect(hud.cutin_portrait, p_rect, false, Color(1.0, 1.0, 1.0, fade_out))
		if prog < 0.16:
			var wf_a: float = (1.0 - prog / 0.16) * 0.55
			draw_rect(p_rect, Color(1.0, 1.0, 1.0, wf_a), true)
		draw_rect(Rect2(px - 3.0, 119.0, 138.0, 138.0), Color(c.r, c.g, c.b, 0.85 * fade_out), false, 2.5)
		draw_rect(p_rect, Color(1.0, 0.84, 0.25, fade_out), false, 3.5)

		var tx: float = (270.0 if hud.cutin_from_left else 190.0) + slide_x * 0.45
		var title_pop: int = int(roundf(44.0 * lerpf(1.15, 1.0, clampf(prog * 5.0, 0.0, 1.0))))
		var sub_super: String = "סופר 8 זרועות" if GameState.language == "he" else "8-ARM SUPER"
		GameState.draw_ui_text(self, font, Vector2(tx, 166.0), sub_super, HORIZONTAL_ALIGNMENT_CENTER, 820.0, 17, Color(c.r, c.g, c.b, fade_out))
		GameState.draw_ui_text(self, font, Vector2(tx + 3.0, 219.0), hud.cutin_title, HORIZONTAL_ALIGNMENT_CENTER, 820.0, title_pop, Color(0.0, 0.0, 0.0, 0.9 * fade_out))
		GameState.draw_ui_text(self, font, Vector2(tx, 216.0), hud.cutin_title, HORIZONTAL_ALIGNMENT_CENTER, 820.0, title_pop, Color(1.0, 0.88, 0.30, fade_out))


	func _draw_combat_badges(badges: Array[Dictionary], is_left: bool, f_bold: Font, has_combo: bool = false) -> void:
		if badges.is_empty():
			return
		var is_t: bool = GameState.is_touch_active()
		var base_y: float = (248.0 if has_combo else 146.0) if is_t else (218.0 if has_combo else 148.0)
		var step_y: float = 26.0 if is_t else 28.0
		var bw: float = 196.0
		var bh: float = 22.0 if is_t else 24.0
		for i in range(badges.size()):
			var b: Dictionary = badges[i]
			var age: float = float(b["age"])
			var life: float = maxf(0.1, float(b["life"]))
			var slide_k: float = clampf(age / 0.10, 0.0, 1.0)
			var slide_e: float = 1.0 - pow(1.0 - slide_k, 3.0)
			var fade_out: float = 1.0 if age < life - 0.30 else clampf((life - age) / 0.30, 0.0, 1.0)
			var off_x: float = (1.0 - slide_e) * (-bw if is_left else bw)
			var bx: float = (18.0 if is_left else (1262.0 - bw)) + off_x
			var by: float = base_y + float(i) * step_y
			var col: Color = b["col"]
			var bg := Color(0.025, 0.065, 0.145, 0.88 * fade_out)
			var bd := Color(col.r, col.g, col.b, 0.95 * fade_out)
			GameState.draw_ocean_card(self, Rect2(bx, by, bw, bh), bg, bd, 8, 2, 4)
			var accent_x: float = (bx + 4.0) if is_left else (bx + bw - 8.0)
			draw_rect(Rect2(accent_x, by + 4.0, 4.0, bh - 8.0), Color(col.r, col.g, col.b, fade_out), true)
			GameState.draw_ui_text(self, f_bold, Vector2(bx + 12.0, by + bh - 6.0), str(b["label"]), HORIZONTAL_ALIGNMENT_CENTER, bw - 24.0, 12, Color(col.r, col.g, col.b, fade_out).lerp(Color(1.0, 1.0, 1.0, fade_out), 0.35))


	func _draw_skew_bar(x: float, y: float, w: float, h: float, skew: float, ratio: float, col: Color, pad: float) -> void:
		var poly := PackedVector2Array([
			Vector2(x - pad, y - pad),
			Vector2(x + w * ratio + pad, y - pad),
			Vector2(x + w * ratio + skew + pad, y + h + pad),
			Vector2(x + skew - pad, y + h + pad),
		])
		draw_colored_polygon(poly, col)


	func _draw_skew_bar_fill(x: float, y: float, w: float, h: float, skew: float, ratio: float, align_right_edge: bool, col: Color) -> void:
		var fw: float = w * clampf(ratio, 0.0, 1.0)
		if fw <= 1.0:
			return
		var sx: float = (x + w - fw) if align_right_edge else x
		var poly := PackedVector2Array([
			Vector2(sx, y),
			Vector2(sx + fw, y),
			Vector2(sx + fw + skew, y + h),
			Vector2(sx + skew, y + h),
		])
		draw_colored_polygon(poly, col)


	func _draw_skew_outline(x: float, y: float, w: float, h: float, skew: float, col: Color, thickness: float) -> void:
		var pts := PackedVector2Array([
			Vector2(x, y),
			Vector2(x + w, y),
			Vector2(x + w + skew, y + h),
			Vector2(x + skew, y + h),
			Vector2(x, y),
		])
		draw_polyline(pts, col, thickness, true)


	func _draw_portrait_frame(r: Rect2, tex: Texture2D, colors: Dictionary, rim: Color, fighter: Fighter = null, hit_t: float = 0.0, hud_t: float = 0.0) -> void:
		var shake := Vector2.ZERO
		var is_hit: bool = (hit_t > 0.0) or (fighter != null and fighter.state == Fighter.State.HITSTUN)
		var is_ko: bool = (fighter != null and fighter.state == Fighter.State.KO)
		var is_powered: bool = (fighter != null and not is_ko and (fighter.ink >= Fighter.INK_MAX or fighter.rage_active or (fighter.is_boss and fighter.boss_phase >= 2)))
		if hit_t > 0.0:
			var hk: float = clampf(hit_t / 0.24, 0.0, 1.0)
			shake = Vector2(sin(hud_t * 68.0) * 5.0 * hk, cos(hud_t * 54.0) * 3.0 * hk)
		var dr := Rect2(r.position + shake, r.size)
		if is_powered:
			var gp: float = 0.55 + 0.45 * sin(hud_t * 10.0)
			var glow_col: Color = Color("#fb7185") if (fighter != null and fighter.rage_active) else Color("#ffd166")
			draw_rect(dr.grow(6.5), Color(glow_col.r, glow_col.g, glow_col.b, 0.42 * gp))
		draw_rect(dr.grow(3.5), Color(0.03, 0.07, 0.15, 0.96))
		if tex != null:
			var mod_c: Color = Color(0.45, 0.46, 0.52, 0.92) if is_ko else (Color(1.0, 0.72, 0.72, 1.0) if is_hit else Color.WHITE)
			draw_texture_rect(tex, dr, false, mod_c)
		else:
			draw_rect(dr, colors["body"])
		if is_hit and not is_ko:
			draw_rect(dr, Color(1.0, 0.18, 0.26, 0.24))
		if is_ko:
			draw_line(dr.position + Vector2(6.0, 6.0), dr.end - Vector2(6.0, 6.0), Color(0.95, 0.22, 0.30, 0.85), 4.0, true)
			draw_line(Vector2(dr.end.x - 6.0, dr.position.y + 6.0), Vector2(dr.position.x + 6.0, dr.end.y - 6.0), Color(0.95, 0.22, 0.30, 0.85), 4.0, true)
		var active_rim: Color = Color("#ef4444") if (is_hit or is_ko) else (Color("#ffd166") if is_powered else rim)
		draw_rect(dr, active_rim, false, 3.6 if is_powered else 3.2)
		draw_rect(dr.grow(3.5), Color("#ffd166"), false, 1.8)


	func _draw_arm_status_bar(pos: Vector2, arms: ArmSystem, align_left: bool, font: Font, arm_stance: int = 0) -> void:
		var cap_w: float = 24.0
		var cap_h: float = 12.0
		var gap: float = 5.0
		var total_w: float = 8.0 * cap_w + 7.0 * gap
		var start_x: float = pos.x if align_left else (pos.x + 456.0 - total_w)

		for i in range(ArmSystem.ARM_COUNT):
			var r: int = arms.roles[i]
			var col: Color = Color("#38bdf8")
			match r:
				ArmSystem.Role.IDLE: col = Color("#4ade80")
				ArmSystem.Role.ATTACK: col = Color("#f97316")
				ArmSystem.Role.GUARD: col = Color("#facc15")
				ArmSystem.Role.GRAPPLE: col = Color("#e879f9")
				ArmSystem.Role.ENTANGLED: col = Color("#a855f7")
				ArmSystem.Role.WALL_CLING: col = Color("#22d3ee")
			var rx: float = start_x + float(i) * (cap_w + gap)
			draw_rect(Rect2(rx, pos.y, cap_w, cap_h), col)
			draw_rect(Rect2(rx, pos.y, cap_w, 4.0), Color(1.0, 1.0, 1.0, 0.30))
			draw_rect(Rect2(rx, pos.y, cap_w, cap_h), Color(0.02, 0.05, 0.1, 0.8), false, 1.5)
			if r == ArmSystem.Role.ENTANGLED:
				var e_pulse: float = 0.55 + 0.45 * sin(float(Time.get_ticks_msec()) * 0.012 + float(i))
				draw_rect(Rect2(rx - 2.0, pos.y - 2.0, cap_w + 4.0, cap_h + 4.0), Color(0.85, 0.48, 1.0, e_pulse), false, 2.2)
				draw_line(Vector2(rx + 4.0, pos.y + 2.0), Vector2(rx + cap_w - 4.0, pos.y + cap_h - 2.0), Color.WHITE, 1.8)
				draw_line(Vector2(rx + cap_w - 4.0, pos.y + 2.0), Vector2(rx + 4.0, pos.y + cap_h - 2.0), Color.WHITE, 1.8)

		var combat_arms: int = arms.count_atk + arms.count_grd + arms.count_grp
		var summary: String
		if arms.count_entangled > 0:
			summary = "%s %d  •  %s %d  •  %s %d" % [
				GameState.t("arms_locked"), arms.count_entangled,
				GameState.t("arms_atk"), combat_arms,
				GameState.t("arms_free"), arms.count_free
			]
		elif arm_stance == Fighter.ArmStance.BARRAGE:
			summary = GameState.t("stance_barrage")
		elif arm_stance == Fighter.ArmStance.ANCHOR:
			summary = GameState.t("stance_anchor")
		elif combat_arms > 0:
			summary = "%s %d  •  %s %d  •  %s %d" % [
				GameState.t("arms_move"), arms.count_move,
				GameState.t("arms_atk"), combat_arms,
				GameState.t("arms_free"), arms.count_free
			]
		else:
			summary = "%s %d  •  %s %d" % [
				GameState.t("arms_move"), arms.count_move,
				GameState.t("arms_free"), arms.count_free
			]
		var txt_x: float = (start_x + total_w + 10.0) if align_left else (start_x - 220.0)
		var sum_align := HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_RIGHT
		var arm_bg_x: float = (txt_x - 4.0) if align_left else (txt_x + 34.0)
		var arm_fsz: int = 13
		var arm_bd_col: Color = Color("#f97316") if arm_stance == Fighter.ArmStance.BARRAGE else (Color("#2dd4bf") if arm_stance == Fighter.ArmStance.ANCHOR else Color(0.22, 0.74, 0.97, 0.40))
		draw_rect(Rect2(arm_bg_x, pos.y - 1.0, 184.0, 16.0), Color(0.015, 0.050, 0.120, 0.84))
		if arm_stance != Fighter.ArmStance.BALANCED:
			draw_rect(Rect2(arm_bg_x, pos.y - 1.0, 184.0, 16.0), arm_bd_col, false, 1.2)
		var arm_txt_col: Color = Color(0.94, 0.98, 1.0, 0.98)
		if arms.count_entangled > 0:
			arm_txt_col = Color("#e879f9")
		elif arm_stance == Fighter.ArmStance.BARRAGE:
			arm_txt_col = Color("#fdba74")
		elif arm_stance == Fighter.ArmStance.ANCHOR:
			arm_txt_col = Color("#5eead4")
		elif arms.count_free >= 4 and arms.count_move >= 4:
			arm_txt_col = Color("#7dd3fc")
		GameState.draw_ui_text(self, font, Vector2(txt_x + 1.0, pos.y + 12.5), summary, sum_align, 210.0, arm_fsz, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, font, Vector2(txt_x, pos.y + 11.5), summary, sum_align, 210.0, arm_fsz, arm_txt_col)


	func _draw_trait_gauge(pos: Vector2, fighter: Fighter, align_left: bool, font: Font) -> void:
		if fighter == null or fighter.data.is_empty():
			return
		var info: Dictionary = fighter.get_trait_hud_info()
		var lbl: String = str(info.get("label", ""))
		var is_pips: bool = bool(info.get("is_pips", false))
		var val: float = float(info.get("value", 0.0))
		var max_v: float = maxf(1.0, float(info.get("max", 100.0)))
		var is_ready: bool = bool(info.get("ready", false))
		var col: Color = info.get("color", Color("#38bdf8"))
		var pulse_col: Color = Color("#fde047") if is_ready else col

		var gauge_w: float = 152.0
		var gauge_x: float = pos.x if align_left else (pos.x + 456.0 - gauge_w)
		var bar_y: float = pos.y + 3.0
		if is_pips:
			var pip_count: int = int(roundf(max_v))
			var pip_w: float = 42.0
			var pip_gap: float = 6.0
			for p_i in range(pip_count):
				var active_p: bool = (float(p_i) + 0.5 <= val)
				var px: float = gauge_x + (float(p_i) * (pip_w + pip_gap) if align_left else (gauge_w - float(p_i + 1) * pip_w - float(p_i) * pip_gap))
				var pr := Rect2(px, bar_y, pip_w, 9.0)
				draw_rect(pr, pulse_col if active_p else Color(0.08, 0.14, 0.24, 0.85))
				if active_p:
					draw_rect(Rect2(px, bar_y, pip_w, 3.0), Color(1.0, 1.0, 1.0, 0.35))
				draw_rect(pr, Color("#fde047") if (is_ready and active_p) else Color(col.r, col.g, col.b, 0.55), false, 1.6)
		else:
			var ratio: float = clampf(val / max_v, 0.0, 1.0)
			var bg_r := Rect2(gauge_x, bar_y, gauge_w, 9.0)
			draw_rect(bg_r, Color(0.06, 0.11, 0.20, 0.88))
			if ratio > 0.01:
				var fill_w: float = gauge_w * ratio
				var fx: float = gauge_x if align_left else (gauge_x + gauge_w - fill_w)
				draw_rect(Rect2(fx, bar_y, fill_w, 9.0), pulse_col)
				draw_rect(Rect2(fx, bar_y, fill_w, 3.0), Color(1.0, 1.0, 1.0, 0.35))
			draw_rect(bg_r, Color("#fde047") if is_ready else Color(col.r, col.g, col.b, 0.65), false, 1.6)

		var lbl_x: float = (gauge_x + gauge_w + 10.0) if align_left else (gauge_x - 220.0)
		var lbl_col: Color = Color("#fde047") if is_ready else col.lightened(0.32)
		var tr_align := HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_RIGHT
		var tr_fsz: int = 13 if GameState.is_touch_active() else 12
		if lbl != "":
			var tr_bg_x: float = (lbl_x - 4.0) if align_left else (lbl_x + 44.0)
			draw_rect(Rect2(tr_bg_x, pos.y + 0.0, 170.0, 16.0), Color(0.015, 0.050, 0.120, 0.78))
		GameState.draw_ui_text(self, font, Vector2(lbl_x + 1.0, pos.y + 13.5), lbl, tr_align, 210.0, tr_fsz, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, font, Vector2(lbl_x, pos.y + 12.5), lbl, tr_align, 210.0, tr_fsz, lbl_col)
		if fighter.momentum_timer > 0.0:
			var mx: float = (pos.x + 368.0) if align_left else pos.x
			var mr := Rect2(mx, pos.y + 1.0, 86.0, 15.0)
			draw_rect(mr, Color(0.28, 0.18, 0.02, 0.92))
			draw_rect(mr, Color("#ffd166"), false, 1.5)
			GameState.draw_ui_text(self, font, Vector2(mx, pos.y + 12.0), GameState.t("momentum_tag"), HORIZONTAL_ALIGNMENT_CENTER, 86.0, 10, Color("#fde047"))


	func _draw_ink_frame(pos: Vector2, w: float, h: float, ink_val: float, align_left: bool, font: Font, burst_ok: bool = true, has_momentum: bool = false, ex_primed: bool = false, spec_cd_ratio: float = 0.0) -> void:
		var is_full: bool = ink_val >= Fighter.INK_MAX
		for k in [1, 2, 3]:
			var tx: float = pos.x + (w * (float(k) * 0.25) if align_left else w * (1.0 - float(k) * 0.25))
			var tick_col: Color = Color("#f59e0b") if k == 1 else (Color("#38bdf8") if k == 2 else Color(0.02, 0.05, 0.12, 0.85))
			draw_line(Vector2(tx, pos.y), Vector2(tx, pos.y + h), tick_col if ink_val >= float(k) * 25.0 else Color(0.02, 0.05, 0.12, 0.85), 2.5)

		if spec_cd_ratio > 0.01:
			var cd_w: float = w * clampf(spec_cd_ratio, 0.0, 1.0)
			var cd_x: float = pos.x if align_left else (pos.x + w - cd_w)
			draw_rect(Rect2(cd_x, pos.y - 4.0, cd_w, 3.0), Color("#c084fc"))

		if has_momentum or ex_primed:
			var m_pulse: float = 0.55 + 0.45 * sin(float(Time.get_ticks_msec()) * 0.014)
			var m_col: Color = Color("#fde047").lerp(Color("#38bdf8") if has_momentum else Color("#f59e0b"), m_pulse)
			draw_rect(Rect2(pos.x - 3.0, pos.y - 3.0, w + 6.0, h + 6.0), Color(m_col.r, m_col.g, m_col.b, 0.60), false, 3.0)
			draw_rect(Rect2(pos.x, pos.y, w, h), m_col, false, 3.2)
		else:
			var rim: Color = Color("#ffd166") if is_full else Color("#7dd3fc")
			draw_rect(Rect2(pos.x, pos.y, w, h), rim, false, 3.0)

		var lbl: String = GameState.t("ink_ready") if is_full else ("%s %d%%" % [GameState.t("ink_meter"), int(ink_val)])
		var lbl_col: Color = Color("#ffd166") if is_full else Color.WHITE
		var fsz_ink: int = 14 if h < 22.0 else 15
		var lbl_w: float = clampf(ceilf(font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_ink).x) + 16.0, 78.0, maxf(78.0, w - 68.0))
		var lbl_rx: float = pos.x if align_left else (pos.x + w - lbl_w)
		var rim_pill: Color = Color("#ffd166") if is_full else Color("#7dd3fc")
		draw_rect(Rect2(lbl_rx, pos.y - 24.0, lbl_w, 19.0), Color(0.012, 0.042, 0.098, 0.84))
		draw_rect(Rect2(lbl_rx, pos.y - 24.0, lbl_w, 19.0), Color(rim_pill.r, rim_pill.g, rim_pill.b, 0.45), false, 1.0)
		GameState.draw_ui_text(self, font, Vector2(lbl_rx + 1.0, pos.y - 9.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, lbl_w, fsz_ink, Color(0.0, 0.0, 0.0, 0.90))
		GameState.draw_ui_text(self, font, Vector2(lbl_rx, pos.y - 10.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, lbl_w, fsz_ink, lbl_col)

		# Burst Ready Indicator Badge
		var bx: float = (pos.x + w - 62.0) if align_left else pos.x
		var br := Rect2(bx, pos.y - 24.0, 62.0, 18.0)
		draw_rect(br, Color("#701a75") if burst_ok else Color(0.10, 0.14, 0.22, 0.7))
		draw_rect(br, Color("#e879f9") if burst_ok else Color("#334155"), false, 1.5)
		GameState.draw_ui_text(self, font, Vector2(bx, pos.y - 10.0), GameState.t("burst_ready"), HORIZONTAL_ALIGNMENT_CENTER, 62.0, 11, Color.WHITE if burst_ok else Color("#64748b"))


	func _draw_combo_badge(pos: Vector2, hits: int, dmg: int, col: Color, font: Font, align_left: bool = true, pop_k: float = 0.0) -> void:
		var h_align := HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_RIGHT
		var tier_txt: String = ""
		var tier_col: Color = col.lightened(0.25)
		if hits >= 12:
			tier_txt = GameState.t("combo_tier_abyssal")
			tier_col = Color("#f43f5e")
		elif hits >= 8:
			tier_txt = GameState.t("combo_tier_brutal")
			tier_col = Color("#fb923c")
		elif hits >= 5:
			tier_txt = GameState.t("combo_tier_great")
			tier_col = Color("#ffd166")
		elif hits >= 3:
			tier_txt = GameState.t("combo_tier_good")
			tier_col = Color("#4ade80")
		var sk: float = 12.0 if align_left else -12.0
		var box_x: float = pos.x - 10.0 if align_left else pos.x - 8.0
		var bg_poly := PackedVector2Array([
			Vector2(box_x, pos.y - 34.0),
			Vector2(box_x + 236.0, pos.y - 38.0),
			Vector2(box_x + 236.0 - sk, pos.y + 38.0),
			Vector2(box_x - sk, pos.y + 40.0),
		])
		draw_colored_polygon(bg_poly, Color(0.012, 0.042, 0.105, 0.80))
		var bg_out := PackedVector2Array(bg_poly)
		bg_out.append(bg_poly[0])
		draw_polyline(bg_out, Color(tier_col.r, tier_col.g, tier_col.b, 0.85), 2.5, true)
		var fsz_hit: int = int(roundf(38.0 * (1.0 + clampf(pop_k, 0.0, 1.0) * 0.24)))
		GameState.draw_ui_text(self, font, pos + Vector2(3.0, 3.0), "%d %s!" % [hits, GameState.t("hits")], h_align, 218.0, fsz_hit, Color(0.0, 0.0, 0.0, 0.88))
		GameState.draw_ui_text(self, font, pos, "%d %s!" % [hits, GameState.t("hits")], h_align, 218.0, fsz_hit, tier_col)
		var sub_txt: String = "%d %s" % [dmg, GameState.t("dmg")]
		if tier_txt != "":
			sub_txt += "  -  " + tier_txt
		GameState.draw_ui_text(self, font, pos + Vector2(2.0, 29.0), sub_txt, h_align, 218.0, 17, Color(0.0, 0.0, 0.0, 0.8))
		GameState.draw_ui_text(self, font, pos + Vector2(0.0, 27.0), sub_txt, h_align, 218.0, 17, Color("#ffd166"))
