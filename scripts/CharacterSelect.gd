class_name CharacterSelect
extends Control
## Interactive arcade character and stage selection screen supporting Mouse, Touch, Keyboard, and Gamepads,
## featuring live animated UV-skinned Fighter previews with real-time palette swaps, Random Pick, and a tabbed Dossier.

signal back_to_menu
signal start_battle
signal online_peer_disconnected

var roster: Array[Dictionary] = []
var portraits: Array[Texture2D] = []
var stage_bgs: Array[Texture2D] = []
var anim_t: float = 0.0
var _prev_stage_id: int = 0
var _stage_fade_t: float = 1.0
var _hovered_card: int = -1
var _hovered_showcase: int = -1
var _hovered_stage: int = -1
var picking_slot: int = 0 # 0 = choosing P1, 1 = choosing P2/CPU
var p1_id: int = 0
var p2_id: int = 1
var p1_pal: int = 0
var p2_pal: int = 0
var stage_id: int = 0

var nav_row: int = 0 # 0=P1, 1=CPU (1P only), 2=Stage, 3=Start/Back
var bottom_col: int = 0 # 0=Start Fight, 1=Back
var input_cooldown: float = 0.0

var card_rects: Array[Rect2] = []
var p1_btn: Button
var p2_btn: Button
var p1_pal_btn: Button
var p2_pal_btn: Button
var p1_info_btn: Button
var p2_info_btn: Button
var btn_random: Button
var btn_back: Button
var btn_go: Button
var stage_rects: Array[Rect2] = []

var _preview_layer: Node2D = null
var _p1_preview: Fighter = null
var _p2_preview: Fighter = null
var _last_p1_id: int = -1
var _last_p2_id: int = -1
var _last_p1_pal: int = -1
var _last_p2_pal: int = -1

var info_open: bool = false
var info_fighter_id: int = 0
var info_pal_idx: int = 0
var _dossier_tab: int = 0 # 0 = Profile & Stats, 1 = Moves & Super
var dossier_overlay: Control
var _dossier_inner: Control
var dossier_canvas: Control
var _dossier_preview_layer: Node2D = null
var _dossier_preview: Fighter = null
var _dossier_pal_btn: Button
var _dossier_pose_btn: Button
var _dossier_tab_profile: Button
var _dossier_tab_moves: Button
var dossier_prev_btn: Button
var dossier_next_btn: Button
var dossier_close_btn: Button
var _last_vp: Vector2 = Vector2.ZERO

# Online 1v1 lobby sync state
var _is_online: bool = false
var _local_ready: bool = false
var _remote_ready: bool = false
var _online_launch_sent: bool = false
var _lock_hint_text: String = ""
var _lock_hint_timer: float = 0.0
var _diff_btns: Array[Button] = []
var stage_thumbs: Array[Texture2D] = []
var _stage_bg_cache: Dictionary = {}
var _p1_lock_flash: float = 0.0
var _p2_lock_flash: float = 0.0


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	if not get_viewport().size_changed.is_connected(_sync_viewport_layout):
		get_viewport().size_changed.connect(_sync_viewport_layout)
	if not GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.connect(_sync_viewport_layout)
	_sync_viewport_layout()
	roster = FighterRoster.get_all()
	portraits.clear()
	for fdata in roster:
		portraits.append(GameState.load_texture(str(fdata.get("portrait", ""))))
	stage_thumbs = [
		GameState.load_texture("res://assets/stages/thumb_stage_0.jpg"),
		GameState.load_texture("res://assets/stages/thumb_stage_1.jpg"),
		GameState.load_texture("res://assets/stages/thumb_stage_2.jpg"),
		GameState.load_texture("res://assets/stages/thumb_stage_3.jpg"),
	]
	if not OS.has_feature("web"):
		stage_bgs = [
			GameState.load_texture("res://assets/bg_coral_reef.jpg"),
			GameState.load_texture("res://assets/bg_sunken_temple.jpg"),
			GameState.load_texture("res://assets/bg_abyssal_trench.jpg"),
			GameState.load_texture("res://assets/bg_kraken_throne.jpg"),
		]
	p1_id = GameState.p1_fighter_id
	p2_id = GameState.p2_fighter_id
	p1_pal = GameState.p1_palette
	p2_pal = GameState.p2_palette
	if not GameState.is_palette_unlocked(p1_pal):
		p1_pal = 0
	if not GameState.is_palette_unlocked(p2_pal):
		p2_pal = 0
	if not GameState.is_fighter_unlocked(p1_id):
		p1_id = 0
	if not GameState.is_fighter_unlocked(p2_id):
		p2_id = 1
	stage_id = GameState.stage_id
	_prev_stage_id = stage_id
	_stage_fade_t = 1.0
	_is_online = (GameState.game_mode == GameState.GameMode.VS_ONLINE)
	if _is_online:
		picking_slot = clampi(NetManager.local_slot, 0, 1)
		nav_row = 0 if NetManager.local_slot == 0 else 1
		_local_ready = false
		_remote_ready = false
		_online_launch_sent = false
		if not NetManager.peer_selection_updated.is_connected(_on_online_peer_sel):
			NetManager.peer_selection_updated.connect(_on_online_peer_sel)
		if not NetManager.match_start_received.is_connected(_on_online_match_start):
			NetManager.match_start_received.connect(_on_online_match_start)
		if not NetManager.peer_left.is_connected(_on_online_peer_left):
			NetManager.peer_left.connect(_on_online_peer_left)
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.play_bgm("menu_select")
	_build_ui()
	if _is_online:
		if not NetManager.last_peer_sel.is_empty():
			_on_online_peer_sel(NetManager.last_peer_sel)
		_send_online_selection()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)
	if GameState.safe_area_changed.is_connected(_sync_viewport_layout):
		GameState.safe_area_changed.disconnect(_sync_viewport_layout)
	if NetManager.peer_selection_updated.is_connected(_on_online_peer_sel):
		NetManager.peer_selection_updated.disconnect(_on_online_peer_sel)
	if NetManager.match_start_received.is_connected(_on_online_match_start):
		NetManager.match_start_received.disconnect(_on_online_match_start)
	if NetManager.peer_left.is_connected(_on_online_peer_left):
		NetManager.peer_left.disconnect(_on_online_peer_left)
	portraits.clear()
	stage_thumbs.clear()
	stage_bgs.clear()
	_stage_bg_cache.clear()


## Lazily loads and caches a single stage background texture on Web to keep iOS Safari RAM lean.
func _get_stage_bg(sid: int) -> Texture2D:
	var idx: int = clampi(sid, 0, 3)
	if not stage_bgs.is_empty():
		return stage_bgs[clampi(idx, 0, stage_bgs.size() - 1)]
	if _stage_bg_cache.has(idx):
		return _stage_bg_cache[idx]
	var paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
	]
	var tex: Texture2D = GameState.load_texture(paths[idx])
	if OS.has_feature("web") and _stage_bg_cache.size() >= 2:
		_stage_bg_cache.clear()
	_stage_bg_cache[idx] = tex
	return tex


func _send_online_selection() -> void:
	if not _is_online:
		return
	var my_fid: int = p1_id if NetManager.local_slot == 0 else p2_id
	var my_pal: int = p1_pal if NetManager.local_slot == 0 else p2_pal
	NetManager.send_selection(my_fid, my_pal, stage_id, _local_ready)


func _on_online_peer_sel(data: Dictionary) -> void:
	if not _is_online:
		return
	var peer_fid: int = clampi(int(data.get("fid", 0)), 0, maxi(roster.size() - 1, 0))
	var peer_pal: int = clampi(int(data.get("pal", 0)), 0, 4)
	var peer_stage: int = clampi(int(data.get("stage", stage_id)), 0, 3)
	_remote_ready = bool(data.get("ready", false))
	if NetManager.local_slot == 0:
		p2_id = peer_fid
		p2_pal = peer_pal
	else:
		p1_id = peer_fid
		p1_pal = peer_pal
		_set_stage(peer_stage)
	_refresh_labels(true)
	_try_host_online_launch()


func _try_host_online_launch() -> void:
	if not _is_online or _online_launch_sent:
		return
	if NetManager.local_slot != 0:
		return
	if _local_ready and _remote_ready:
		_online_launch_sent = true
		var match_seed: int = int(Time.get_ticks_usec() & 0x7FFFFFFF)
		if match_seed == 0:
			match_seed = 1337
		var cfg: Dictionary = {
			"seed": match_seed,
			"p1_id": p1_id,
			"p2_id": p2_id,
			"p1_pal": p1_pal,
			"p2_pal": p2_pal,
			"stage_id": stage_id,
			"rounds_to_win": GameState.get_effective_rounds_to_win(),
			"match_length": GameState.match_length,
			"delay": NetManager.compute_recommended_delay(),
		}
		NetManager.send_match_start(cfg)


func _on_online_match_start(cfg: Dictionary) -> void:
	if not _is_online:
		return
	GameState.p1_fighter_id = int(cfg.get("p1_id", p1_id))
	GameState.p2_fighter_id = int(cfg.get("p2_id", p2_id))
	GameState.p1_palette = int(cfg.get("p1_pal", p1_pal))
	GameState.p2_palette = int(cfg.get("p2_pal", p2_pal))
	GameState.stage_id = int(cfg.get("stage_id", stage_id))
	SfxPlayer.play("round_bell", 0.02, -5.0)
	start_battle.emit()


func _on_online_peer_left() -> void:
	if not _is_online:
		return
	NetManager.disconnect_session()
	SfxPlayer.play("ui_move", 0.04, -6.0)
	if online_peer_disconnected.get_connections().size() > 0:
		online_peer_disconnected.emit()
	else:
		back_to_menu.emit()


## Recomputes centered 1280x720 scale inside device safe insets and sizes the full-screen dossier overlay.
func _sync_viewport_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	_last_vp = vp
	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	position = lay["pos"]
	scale = Vector2(s, s)
	size = Vector2(1280.0, 720.0)
	if dossier_overlay != null:
		dossier_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
		dossier_overlay.position = -position / s
		dossier_overlay.size = vp / s
	if _dossier_inner != null:
		_dossier_inner.position = position / s
		_dossier_inner.size = Vector2(1280.0, 720.0)


## Constructs top action pills, palette selectors, fighter info triggers, and Start/Back buttons.
func _build_ui() -> void:
	_p1_preview = null
	_p2_preview = null
	_dossier_preview = null
	_preview_layer = null
	_dossier_preview_layer = null
	_last_p1_id = -1
	_last_p2_id = -1
	_last_p1_pal = -1
	_last_p2_pal = -1
	for c in get_children():
		c.queue_free()
	card_rects.clear()
	stage_rects.clear()

	# Live Animated Showcase Layer rendered over the backdrop panels
	_preview_layer = Node2D.new()
	add_child(_preview_layer)

	_p1_preview = Fighter.new()
	_p1_preview.position = Vector2(177.0, 256.0)
	_p1_preview.scale = Vector2(0.78, 0.78)
	_preview_layer.add_child(_p1_preview)

	_p2_preview = Fighter.new()
	_p2_preview.position = Vector2(1103.0, 256.0)
	_p2_preview.scale = Vector2(0.78, 0.78)
	_preview_layer.add_child(_p2_preview)

	# 9 interactive fighter cards in a clean 5 + 4 staggered center grid flanked by P1 & P2 showcase panels
	var card_w: float = 108.0
	var card_h: float = 182.0
	var gap_x: float = 10.0
	for i in range(roster.size()):
		if i < 5:
			var r0 := Rect2(350.0 + float(i) * (card_w + gap_x), 82.0, card_w, card_h)
			card_rects.append(r0)
		else:
			var col1: int = i - 5
			var r1 := Rect2(409.0 + float(col1) * (card_w + gap_x), 282.0, card_w, card_h)
			card_rects.append(r1)

	# Integrated Showcase Card Palette & Info buttons
	p1_pal_btn = _make_pill_btn("", Color("#334155"), false, 13)
	p1_pal_btn.position = Vector2(36.0, 416.0)
	p1_pal_btn.size = Vector2(138.0, 38.0)
	p1_pal_btn.pressed.connect(func():
		if _is_online and NetManager.local_slot != 0:
			return
		p1_pal = _next_palette(p1_pal)
		if _is_online:
			_local_ready = false
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_refresh_labels()
		_send_online_selection()
	)
	add_child(p1_pal_btn)

	p1_info_btn = _make_pill_btn(GameState.t("p1_info_btn"), Color("#0369a1"), false, 13)
	p1_info_btn.position = Vector2(182.0, 416.0)
	p1_info_btn.size = Vector2(136.0, 38.0)
	p1_info_btn.pressed.connect(func():
		_open_dossier(p1_id, p1_pal)
	)
	add_child(p1_info_btn)

	p2_pal_btn = _make_pill_btn("", Color("#334155"), false, 13)
	p2_pal_btn.position = Vector2(962.0, 416.0)
	p2_pal_btn.size = Vector2(138.0, 38.0)
	p2_pal_btn.pressed.connect(func():
		if _is_online and NetManager.local_slot != 1:
			return
		p2_pal = _next_palette(p2_pal)
		if _is_online:
			_local_ready = false
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_refresh_labels()
		_send_online_selection()
	)
	add_child(p2_pal_btn)

	p2_info_btn = _make_pill_btn(GameState.t("p2_info_btn"), Color("#be123c"), false, 13)
	p2_info_btn.position = Vector2(1108.0, 416.0)
	p2_info_btn.size = Vector2(136.0, 38.0)
	p2_info_btn.pressed.connect(func():
		_open_dossier(p2_id, p2_pal)
	)
	add_child(p2_info_btn)

	# Clean Center Row: P1 Slot + Random Pick + P2 Slot
	p1_btn = _make_pill_btn("", Color("#0284c7"), false, 16)
	p1_btn.position = Vector2(170.0, 470.0)
	p1_btn.size = Vector2(360.0, 44.0)
	p1_btn.pressed.connect(func():
		if _is_online and NetManager.local_slot != 0:
			return
		picking_slot = 0
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_refresh_labels()
	)
	add_child(p1_btn)

	btn_random = _make_pill_btn(GameState.t("random_btn"), Color("#7c3aed"), false, 15)
	btn_random.position = Vector2(550.0, 470.0)
	btn_random.size = Vector2(180.0, 44.0)
	btn_random.pressed.connect(_pick_random_for_active_slot)
	add_child(btn_random)

	p2_btn = _make_pill_btn("", Color("#e11d48"), false, 16)
	p2_btn.position = Vector2(750.0, 470.0)
	p2_btn.size = Vector2(360.0, 44.0)
	p2_btn.pressed.connect(func():
		if _is_online and NetManager.local_slot != 1:
			return
		picking_slot = 1
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_refresh_labels()
	)
	add_child(p2_btn)

	# Visual Arena Thumbnail Cards (4 painted stages, ordered LTR or RTL cleanly)
	if (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL):
		var is_he: bool = GameState.is_rtl()
		var st_w: float = 188.0
		var st_h: float = 64.0
		var st_gap: float = 18.0
		var st_start_x: float = (1280.0 - (4.0 * st_w + 3.0 * st_gap)) * 0.5
		for s_idx in range(4):
			var slot_i: int = (3 - s_idx) if is_he else s_idx
			stage_rects.append(Rect2(st_start_x + float(slot_i) * (st_w + st_gap), 542.0, st_w, st_h))

	# Bottom Back + Start Fight buttons (raised cleanly in Arcade where no stage row is shown)
	var is_arc_mode: bool = ((GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL))
	var go_y: float = 562.0 if is_arc_mode else 616.0
	var back_y: float = 570.0 if is_arc_mode else 624.0
	btn_back = _make_pill_btn(GameState.t("back"), Color("#475569"), false, 18)
	btn_back.position = Vector2(1044.0 if GameState.is_rtl() else 56.0, back_y)
	btn_back.size = Vector2(180.0, 54.0)
	btn_back.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -6.0)
		back_to_menu.emit()
	)
	add_child(btn_back)

	btn_go = _make_pill_btn(GameState.t("start_fight"), Color("#059669"), true, 26)
	btn_go.position = Vector2(440.0, go_y)
	btn_go.size = Vector2(400.0, 66.0)
	btn_go.pressed.connect(_confirm_start)
	add_child(btn_go)

	# Surface Difficulty selector directly on Character Select for CPU modes
	if GameState.game_mode in [GameState.GameMode.VS_AI, GameState.GameMode.ARCADE, GameState.GameMode.SURVIVAL]:
		var diff_base_x: float = 56.0 if GameState.is_rtl() else 920.0
		var diff_labels: Array[String] = [GameState.t("diff_easy"), GameState.t("diff_medium"), GameState.t("diff_hard")]
		for d_i in range(3):
			var db: Button = _make_pill_btn(diff_labels[d_i], Color("#0e7490"), false, 14)
			var slot_d: int = (2 - d_i) if GameState.is_rtl() else d_i
			db.position = Vector2(diff_base_x + float(slot_d) * 104.0, back_y + 4.0)
			db.size = Vector2(98.0, 46.0)
			var cap_d: int = d_i
			db.pressed.connect(func():
				GameState.ai_difficulty = cap_d
				GameState.save_progress()
				SfxPlayer.play("ui_move", 0.04, -6.0)
				_refresh_diff_btns()
				queue_redraw()
			)
			add_child(db)
			_diff_btns.append(db)
		_refresh_diff_btns()

	_build_dossier_overlay()
	_sync_viewport_layout()
	_refresh_labels()


func _refresh_diff_btns() -> void:
	for d_i in range(_diff_btns.size()):
		var b: Button = _diff_btns[d_i]
		var active: bool = (GameState.ai_difficulty == d_i)
		var col: Color = Color("#16a34a") if d_i == 0 else (Color("#d97706") if d_i == 1 else Color("#dc2626"))
		b.modulate = Color(1.0, 1.0, 1.0, 1.0) if active else Color(0.75, 0.80, 0.88, 0.72)
		var txt_col: Color = Color("#fef9c3") if active else Color("#cbd5e1")
		GameState.style_ocean_button(b, col if active else Color("#1e293b"), 12, active, txt_col, 8, 4)


func _set_stage(new_id: int) -> void:
	var target: int = clampi(new_id, 0, 3)
	if target != stage_id:
		_prev_stage_id = stage_id
		stage_id = target
		_stage_fade_t = 0.0


func _next_palette(cur: int) -> int:
	var unlocked: Array[int] = GameState.get_unlocked_palettes()
	if unlocked.is_empty():
		return 0
	var idx: int = unlocked.find(cur)
	if idx < 0:
		return unlocked[0]
	return unlocked[(idx + 1) % unlocked.size()]


func _step_unlocked_fighter(cur: int, delta: int) -> int:
	var r_cnt: int = maxi(roster.size(), 1)
	var next_id: int = (cur + delta + r_cnt) % r_cnt
	for _attempt in range(r_cnt):
		if GameState.is_fighter_unlocked(next_id):
			return next_id
		next_id = (next_id + delta + r_cnt) % r_cnt
	return 0


func _pick_random_for_active_slot() -> void:
	var pool: Array[int] = []
	for fid in range(roster.size()):
		if GameState.is_fighter_unlocked(fid):
			pool.append(fid)
	if pool.size() <= 1:
		return
	var target_is_p2: bool = (picking_slot == 1 and (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL))
	var cur_val: int = p2_id if target_is_p2 else p1_id
	var cands: Array[int] = []
	for fid in pool:
		if fid != cur_val:
			cands.append(fid)
	var next_id: int = cands[randi() % cands.size()]
	if target_is_p2:
		p2_id = next_id
	else:
		p1_id = next_id
	if _is_online:
		_local_ready = false
		_send_online_selection()
	SfxPlayer.play("ui_confirm", 0.05, -6.0)
	_refresh_labels(true)


func _sync_live_previews(pose_on_change: bool = false) -> void:
	var is_arc: bool = ((GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL))
	if _p1_preview != null:
		if _last_p1_id != p1_id:
			_last_p1_id = p1_id
			_last_p1_pal = p1_pal
			_p1_preview.setup_preview(p1_id, 1, p1_pal, false)
			if pose_on_change:
				_p1_preview.trigger_preview_pose("strike", 0.48)
				_p1_lock_flash = 0.38
				SfxPlayer.play_vocal(str(roster[clampi(p1_id, 0, roster.size() - 1)].get("codename", "titan")), "attack", 240.0)
		elif _last_p1_pal != p1_pal:
			_last_p1_pal = p1_pal
			_p1_preview.set_preview_palette(p1_id, p1_pal, false)
			_p1_preview.trigger_preview_pose("taunt", 0.36)
	if _p2_preview != null:
		_p2_preview.visible = not is_arc
		if not is_arc:
			if _last_p2_id != p2_id:
				_last_p2_id = p2_id
				_last_p2_pal = p2_pal
				_p2_preview.setup_preview(p2_id, -1, p2_pal, false)
				if pose_on_change:
					_p2_preview.trigger_preview_pose("strike", 0.48)
					_p2_lock_flash = 0.38
					SfxPlayer.play_vocal(str(roster[clampi(p2_id, 0, roster.size() - 1)].get("codename", "spark")), "attack", 1040.0)
			elif _last_p2_pal != p2_pal:
				_last_p2_pal = p2_pal
				_p2_preview.set_preview_palette(p2_id, p2_pal, false)
				_p2_preview.trigger_preview_pose("taunt", 0.36)


func _refresh_labels(pose_on_change: bool = false) -> void:
	var is_he: bool = (GameState.language == "he")
	var is_arc: bool = ((GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL))
	p2_btn.visible = not is_arc
	p2_pal_btn.visible = not is_arc
	p2_info_btn.visible = not is_arc
	if is_arc:
		p1_btn.position = Vector2(350.0, 470.0)
		p1_btn.size = Vector2(380.0, 44.0)
		if btn_random != null:
			btn_random.position = Vector2(748.0, 470.0)
			btn_random.size = Vector2(182.0, 44.0)
	else:
		p1_btn.position = Vector2(170.0, 470.0)
		p1_btn.size = Vector2(360.0, 44.0)
		if btn_random != null:
			btn_random.position = Vector2(550.0, 470.0)
			btn_random.size = Vector2(180.0, 44.0)
	var k_name: String = "name_he" if is_he else "name_en"
	var arrow: String = "◄ " if is_he else "► "
	var p1_pre: String = arrow if picking_slot == 0 else ""
	var p2_pre: String = arrow if picking_slot == 1 else ""
	var p2_tag: String = GameState.t("p2_label")
	if GameState.game_mode == GameState.GameMode.VS_AI:
		p2_tag = GameState.t("cpu_short")
	elif GameState.game_mode == GameState.GameMode.TRAINING:
		p2_tag = GameState.t("dummy_short")
	p1_btn.text = p1_pre + GameState.t("p1_label") + ": " + str(roster[p1_id][k_name])
	p2_btn.text = p2_pre + p2_tag + ": " + str(roster[p2_id][k_name])

	p1_pal_btn.text = GameState.t("pal_%d" % p1_pal)
	p2_pal_btn.text = GameState.t("pal_%d" % p2_pal)
	var c1: Dictionary = FighterRoster.get_palette_colors(p1_id, p1_pal)
	var c2: Dictionary = FighterRoster.get_palette_colors(p2_id, p2_pal)
	GameState.style_ocean_button(p1_btn, Color("#0ea5e9"), 12, picking_slot == 0, Color("#f0f9ff"), 10, 6)
	GameState.style_ocean_button(p2_btn, Color("#f43f5e"), 12, picking_slot == 1, Color("#fff1f2"), 10, 6)
	p1_pal_btn.add_theme_color_override("font_color", c1["accent"])
	p2_pal_btn.add_theme_color_override("font_color", c2["accent"])
	if _is_online and btn_go != null:
		if _local_ready:
			btn_go.text = GameState.t("online_waiting_ready")
			GameState.style_ocean_button(btn_go, Color("#0284c7"), 14, false, Color("#fef9c3"), 12, 8)
		else:
			btn_go.text = GameState.t("online_ready_btn")
			GameState.style_ocean_button(btn_go, Color("#059669"), 14, true, Color("#f0f9ff"), 12, 8)
	_sync_live_previews(pose_on_change)
	queue_redraw()


## Commits chosen fighters, palettes, and stage to GameState and launches BattleArena or ArcadeMapScreen.
func _confirm_start() -> void:
	if _is_online:
		var my_fid: int = p1_id if NetManager.local_slot == 0 else p2_id
		if not GameState.is_fighter_unlocked(my_fid):
			_lock_hint_text = GameState.t("abyssos_unlock_hint")
			_lock_hint_timer = 2.6
			SfxPlayer.play("ui_move", 0.04, -6.0, 0.72)
			return
		_local_ready = not _local_ready
		SfxPlayer.play("ui_confirm" if _local_ready else "ui_move", 0.04, -5.0)
		_refresh_labels()
		_send_online_selection()
		_try_host_online_launch()
		return
	var is_arc_check: bool = (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL)
	if not GameState.is_fighter_unlocked(p1_id) or (not is_arc_check and not GameState.is_fighter_unlocked(p2_id)):
		_lock_hint_text = GameState.t("abyssos_unlock_hint")
		_lock_hint_timer = 2.6
		SfxPlayer.play("ui_move", 0.04, -6.0, 0.72)
		return
	GameState.p1_fighter_id = p1_id
	GameState.p2_fighter_id = p2_id
	GameState.p1_palette = p1_pal
	GameState.p2_palette = p2_pal
	GameState.stage_id = stage_id
	if (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL):
		GameState.start_arcade_run(p1_id)
	SfxPlayer.play("round_bell", 0.02, -5.0)
	start_battle.emit()


func _make_pill_btn(txt: String, col: Color, is_primary: bool = false, font_sz: int = 16) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.focus_mode = Control.FOCUS_NONE
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	GameState.apply_font(btn, font_sz, true)
	var txt_col: Color = Color("#fef9c3") if is_primary else Color("#f0f9ff")
	GameState.style_ocean_button(btn, col, 12, is_primary, txt_col, 10, 6)
	return btn


func _gui_input(event: InputEvent) -> void:
	if info_open:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		_hovered_card = -1
		for i in range(card_rects.size()):
			if card_rects[i].has_point(mp):
				_hovered_card = i
				break
		if Rect2(24.0, 82.0, 306.0, 330.0).has_point(mp):
			_hovered_showcase = 0
		elif (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL) and Rect2(950.0, 82.0, 306.0, 330.0).has_point(mp):
			_hovered_showcase = 1
		else:
			_hovered_showcase = -1
		_hovered_stage = -1
		if (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL):
			for s_i in range(stage_rects.size()):
				if stage_rects[s_i].has_point(mp):
					_hovered_stage = s_i
					break
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		if (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL):
			for s_i in range(stage_rects.size()):
				if stage_rects[s_i].has_point(mp):
					if _is_online and NetManager.local_slot != 0:
						return
					_set_stage(s_i)
					if _is_online:
						_local_ready = false
						_send_online_selection()
					SfxPlayer.play("ui_move", 0.04, -7.0)
					_refresh_labels()
					return
		if Rect2(24.0, 82.0, 306.0, 330.0).has_point(mp):
			_open_dossier(p1_id, p1_pal)
			return
		if (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL) and Rect2(950.0, 82.0, 306.0, 330.0).has_point(mp):
			_open_dossier(p2_id, p2_pal)
			return
		for i in range(card_rects.size()):
			if card_rects[i].has_point(mp):
				if not GameState.is_fighter_unlocked(i):
					_lock_hint_text = GameState.t("abyssos_unlock_hint")
					_lock_hint_timer = 2.6
					SfxPlayer.play("ui_move", 0.04, -6.0, 0.72)
					return
				if _is_online:
					if NetManager.local_slot == 0:
						p1_id = i
					else:
						p2_id = i
					picking_slot = NetManager.local_slot
					_local_ready = false
					_send_online_selection()
				elif (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL):
					p1_id = i
					picking_slot = 0
				elif picking_slot == 0:
					p1_id = i
					picking_slot = 1
				else:
					p2_id = i
					picking_slot = 0
				SfxPlayer.play("ui_confirm", 0.05, -6.0)
				_refresh_labels(true)
				return


func _process(dt: float) -> void:
	var vp_now: Vector2 = get_viewport_rect().size
	if vp_now.x >= 100.0 and vp_now != _last_vp:
		_sync_viewport_layout()
	anim_t += dt
	if _lock_hint_timer > 0.0:
		_lock_hint_timer = maxf(0.0, _lock_hint_timer - dt)
	if _p1_lock_flash > 0.0:
		_p1_lock_flash = maxf(0.0, _p1_lock_flash - dt)
	if _p2_lock_flash > 0.0:
		_p2_lock_flash = maxf(0.0, _p2_lock_flash - dt)
	if _stage_fade_t < 1.0:
		_stage_fade_t = minf(1.0, _stage_fade_t + dt * 3.6)
	if input_cooldown > 0.0:
		input_cooldown = maxf(0.0, input_cooldown - dt)

	var r_cnt: int = maxi(roster.size(), 1)
	if info_open:
		if _dossier_preview != null:
			_dossier_preview.step_preview(dt)
		if Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("p1_heavy"):
			_close_dossier()
			return
		if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_down"):
			_set_dossier_tab(1 - _dossier_tab)
			SfxPlayer.play("ui_move", 0.04, -7.0)
		elif input_cooldown <= 0.0 and (Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("menu_lb")):
			info_fighter_id = (info_fighter_id + r_cnt - 1) % r_cnt
			info_pal_idx = 0
			input_cooldown = 0.14
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_sync_dossier_fighter()
		elif input_cooldown <= 0.0 and (Input.is_action_just_pressed("ui_right") or Input.is_action_just_pressed("menu_rb")):
			info_fighter_id = (info_fighter_id + 1) % r_cnt
			info_pal_idx = 0
			input_cooldown = 0.14
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_sync_dossier_fighter()
		elif Input.is_action_just_pressed("p1_light"):
			info_pal_idx = _next_palette(info_pal_idx)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_sync_dossier_palette()
		if dossier_canvas != null:
			dossier_canvas.queue_redraw()
		return

	if _p1_preview != null:
		_p1_preview.step_preview(dt)
	if _p2_preview != null and _p2_preview.visible:
		_p2_preview.step_preview(dt)

	# Open Character Info Dossier via Xbox Y (p1_heavy) or Keyboard I (solo_grapple)!
	if Input.is_action_just_pressed("p1_heavy") or Input.is_action_just_pressed("solo_grapple"):
		if picking_slot == 1 and (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL):
			_open_dossier(p2_id, p2_pal)
		else:
			_open_dossier(p1_id, p1_pal)
		return

	# Quick Start (Start button on Xbox or Enter) launches fight unless Back is highlighted!
	if Input.is_action_just_pressed("menu_start") and not (nav_row == 3 and bottom_col == 1):
		_confirm_start()
		return

	# Cancel / Back (Xbox B or ESC)
	if Input.is_action_just_pressed("ui_cancel"):
		SfxPlayer.play("ui_move", 0.04, -6.0)
		back_to_menu.emit()
		return

	# LB / RB (or Q / E) cycles Stage from anywhere (or P1 Color in Arcade)!
	if Input.is_action_just_pressed("menu_lb"):
		if _is_online:
			if NetManager.local_slot != 0:
				pass
			else:
				_set_stage((stage_id + 3) % 4)
				_local_ready = false
				_send_online_selection()
				SfxPlayer.play("ui_move", 0.05, -7.0)
				_refresh_labels()
		else:
			if (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL):
				p1_pal = _next_palette(p1_pal)
			else:
				_set_stage((stage_id + 3) % 4)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()
	elif Input.is_action_just_pressed("menu_rb"):
		if _is_online:
			if NetManager.local_slot != 0:
				pass
			else:
				_set_stage((stage_id + 1) % 4)
				_local_ready = false
				_send_online_selection()
				SfxPlayer.play("ui_move", 0.05, -7.0)
				_refresh_labels()
		else:
			if (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL):
				p1_pal = _next_palette(p1_pal)
			else:
				_set_stage((stage_id + 1) % 4)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()

	# Cycle active slot's color palette via Xbox X (or Keyboard J / F / J+Num1)
	if Input.is_action_just_pressed("p1_light") or (GameState.game_mode != GameState.GameMode.VS_PLAYER and Input.is_action_just_pressed("solo_light")):
		if _is_online:
			if NetManager.local_slot == 0:
				p1_pal = _next_palette(p1_pal)
			else:
				p2_pal = _next_palette(p2_pal)
			_local_ready = false
			_send_online_selection()
		elif picking_slot == 1 and (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL) and GameState.game_mode != GameState.GameMode.VS_PLAYER:
			p2_pal = _next_palette(p2_pal)
		else:
			p1_pal = _next_palette(p1_pal)
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_refresh_labels()
	elif GameState.game_mode == GameState.GameMode.VS_PLAYER and Input.is_action_just_pressed("p2_light"):
		p2_pal = _next_palette(p2_pal)
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_refresh_labels()

	# In 2P Local mode, P2 can independently pick with Arrows while P1 picks with WASD ONLY when on Fighter row (nav_row == 0)!
	if GameState.game_mode == GameState.GameMode.VS_PLAYER and nav_row == 0:
		if Input.is_action_just_pressed("p1_left"):
			p1_id = _step_unlocked_fighter(p1_id, -1)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()
		elif Input.is_action_just_pressed("p1_right"):
			p1_id = _step_unlocked_fighter(p1_id, 1)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()
		if Input.is_action_just_pressed("p2_left"):
			p2_id = _step_unlocked_fighter(p2_id, -1)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()
		elif Input.is_action_just_pressed("p2_right"):
			p2_id = _step_unlocked_fighter(p2_id, 1)
			SfxPlayer.play("ui_move", 0.05, -7.0)
			_refresh_labels()

	# Unified Xbox Controller & Keyboard row navigation
	if input_cooldown <= 0.0:
		var move_v: int = 0
		if Input.is_action_just_pressed("ui_up"):
			move_v = -1
		elif Input.is_action_just_pressed("ui_down"):
			move_v = 1

		if move_v != 0:
			if _is_online:
				var allowed_rows: Array[int] = [0, 2, 3] if NetManager.local_slot == 0 else [1, 3]
				var cur_idx: int = allowed_rows.find(nav_row)
				if cur_idx < 0:
					cur_idx = 0
				nav_row = allowed_rows[(cur_idx + move_v + allowed_rows.size()) % allowed_rows.size()]
				picking_slot = clampi(NetManager.local_slot, 0, 1)
			else:
				nav_row = (nav_row + move_v + 4) % 4
				if (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL) and (nav_row == 1 or nav_row == 2):
					nav_row = 3 if move_v > 0 else 0
				elif GameState.game_mode == GameState.GameMode.VS_PLAYER and nav_row == 1:
					nav_row = 2 if move_v > 0 else 0
				picking_slot = 1 if nav_row == 1 else 0
			input_cooldown = 0.14
			SfxPlayer.play("ui_move", 0.04, -7.0)
			_refresh_labels()

		var move_h: int = 0
		if Input.is_action_just_pressed("ui_left"):
			move_h = -1
		elif Input.is_action_just_pressed("ui_right"):
			move_h = 1

		if move_h != 0:
			input_cooldown = 0.14
			var is_single_slot_nav: bool = (GameState.game_mode != GameState.GameMode.VS_PLAYER)
			if _is_online:
				if nav_row == 0 and NetManager.local_slot == 0:
					p1_id = _step_unlocked_fighter(p1_id, move_h)
					_local_ready = false
					_send_online_selection()
					SfxPlayer.play("ui_move", 0.05, -7.0)
					_refresh_labels()
				elif nav_row == 1 and NetManager.local_slot == 1:
					p2_id = _step_unlocked_fighter(p2_id, move_h)
					_local_ready = false
					_send_online_selection()
					SfxPlayer.play("ui_move", 0.05, -7.0)
					_refresh_labels()
				elif nav_row == 2 and NetManager.local_slot == 0:
					var st_delta_on: int = -move_h if GameState.is_rtl() else move_h
					_set_stage((stage_id + st_delta_on + 4) % 4)
					_local_ready = false
					_send_online_selection()
					SfxPlayer.play("ui_move", 0.05, -7.0)
					_refresh_labels()
				elif nav_row == 3:
					bottom_col = 1 - bottom_col
					SfxPlayer.play("ui_move", 0.05, -7.0)
			elif nav_row == 0 and is_single_slot_nav:
				p1_id = _step_unlocked_fighter(p1_id, move_h)
				SfxPlayer.play("ui_move", 0.05, -7.0)
				_refresh_labels()
			elif nav_row == 1 and is_single_slot_nav:
				p2_id = _step_unlocked_fighter(p2_id, move_h)
				SfxPlayer.play("ui_move", 0.05, -7.0)
				_refresh_labels()
			elif nav_row == 2:
				var st_delta: int = -move_h if GameState.is_rtl() else move_h
				_set_stage((stage_id + st_delta + 4) % 4)
				SfxPlayer.play("ui_move", 0.05, -7.0)
				_refresh_labels()
			elif nav_row == 3:
				bottom_col = 1 - bottom_col
				SfxPlayer.play("ui_move", 0.05, -7.0)

	# Confirm / Advance with Xbox A (or Enter/Space)
	if Input.is_action_just_pressed("ui_accept"):
		if _is_online:
			if nav_row == 0 and NetManager.local_slot == 0:
				nav_row = 2
				SfxPlayer.play("ui_confirm", 0.04, -6.0)
				_refresh_labels()
			elif nav_row == 1 and NetManager.local_slot == 1:
				nav_row = 3
				bottom_col = 0
				SfxPlayer.play("ui_confirm", 0.04, -6.0)
				_refresh_labels()
			elif nav_row == 2:
				nav_row = 3
				bottom_col = 0
				SfxPlayer.play("ui_confirm", 0.04, -6.0)
				_refresh_labels()
			elif nav_row == 3:
				if bottom_col == 0:
					_confirm_start()
				else:
					SfxPlayer.play("ui_move", 0.04, -6.0)
					back_to_menu.emit()
		elif nav_row == 0:
			nav_row = 3 if (GameState.game_mode == GameState.GameMode.ARCADE or GameState.game_mode == GameState.GameMode.SURVIVAL) else (1 if GameState.game_mode != GameState.GameMode.VS_PLAYER else 2)
			picking_slot = 1 if nav_row == 1 else 0
			SfxPlayer.play("ui_confirm", 0.04, -6.0)
			_refresh_labels()
		elif nav_row == 1:
			nav_row = 2
			SfxPlayer.play("ui_confirm", 0.04, -6.0)
			_refresh_labels()
		elif nav_row == 2:
			nav_row = 3
			bottom_col = 0
			SfxPlayer.play("ui_confirm", 0.04, -6.0)
			_refresh_labels()
		elif nav_row == 3:
			if bottom_col == 0:
				_confirm_start()
			else:
				SfxPlayer.play("ui_move", 0.04, -6.0)
				back_to_menu.emit()

	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var s: float = maxf(scale.x, 0.01)

	# Fullscreen stage backdrop & drifting ocean atmosphere spanning edge-to-edge
	var z: float = 1.015 + sin(anim_t * 0.4) * 0.008
	var cur_stage_tex: Texture2D = _get_stage_bg(stage_id)
	var prev_stage_tex: Texture2D = _get_stage_bg(_prev_stage_id) if _stage_fade_t < 1.0 else null
	var ray_col := Color(0.28, 0.88, 1.0, 0.045)
	if stage_id == 1:
		ray_col = Color(0.72, 0.86, 0.52, 0.04)
	elif stage_id == 2:
		ray_col = Color(0.45, 0.52, 1.0, 0.04)
	draw_set_transform(-position / s, 0.0, Vector2(1.0 / s, 1.0 / s))
	if cur_stage_tex != null:
		if _stage_fade_t < 1.0 and prev_stage_tex != null:
			draw_texture_rect(prev_stage_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, prev_stage_tex, z), false)
			draw_texture_rect(cur_stage_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, cur_stage_tex, z), false, Color(1.0, 1.0, 1.0, _stage_fade_t))
		else:
			draw_texture_rect(cur_stage_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, cur_stage_tex, z), false)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.055, 0.135, 0.64))
	else:
		var step_h: float = ceilf(vp.y / 16.0) + 2.0
		for i in range(16):
			var c: Color = Color("#0b3b5c").lerp(Color("#041426"), float(i) / 15.0)
			draw_rect(Rect2(0.0, float(i) * step_h, vp.x, step_h), c)
	GameState.draw_ocean_atmosphere(self, vp, anim_t, ray_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var f_bold: Font = GameState.ui_font_bold
	var f_reg: Font = GameState.ui_font
	var is_he: bool = (GameState.language == "he")

	# Sleek top header bar with filigree wings
	GameState.draw_ocean_card(self, Rect2(340.0, 14.0, 600.0, 52.0), Color(0.02, 0.075, 0.165, 0.86), Color(0.22, 0.74, 0.97, 0.55), 18, 2, 10)
	draw_line(Vector2(364.0, 40.0), Vector2(442.0, 40.0), Color(1.0, 0.82, 0.40, 0.50), 1.5)
	draw_line(Vector2(838.0, 40.0), Vector2(916.0, 40.0), Color(1.0, 0.82, 0.40, 0.50), 1.5)
	GameState.draw_ui_text(self, f_bold, Vector2(342.0, 52.5), GameState.t("select_title"), HORIZONTAL_ALIGNMENT_CENTER, 596.0, 32, Color(0, 0, 0, 0.75))
	GameState.draw_ui_text(self, f_bold, Vector2(340.0, 50.5), GameState.t("select_title"), HORIZONTAL_ALIGNMENT_CENTER, 600.0, 32, Color("#ffd166"))

	# Left & Right Live Fighter Showcase Panels (with full stats & elemental descriptions!)
	_draw_showcase_panel(Rect2(24.0, 82.0, 306.0, 382.0), p1_id, p1_pal, true, f_bold, f_reg, is_he, _hovered_showcase == 0)
	if GameState.game_mode == GameState.GameMode.SURVIVAL:
		_draw_survival_panel(Rect2(950.0, 82.0, 306.0, 382.0), f_bold, f_reg, is_he)
	elif GameState.game_mode == GameState.GameMode.ARCADE:
		_draw_arcade_ladder_panel(Rect2(950.0, 82.0, 306.0, 382.0), f_bold, f_reg, is_he)
	else:
		_draw_showcase_panel(Rect2(950.0, 82.0, 306.0, 382.0), p2_id, p2_pal, false, f_bold, f_reg, is_he, _hovered_showcase == 1)

	# Draw 9 Rounded Ocean-Glass Fighter Tiles in 5 + 4 Staggered Center Grid
	for i in range(roster.size()):
		var fdata: Dictionary = roster[i]
		var is_unlocked: bool = GameState.is_fighter_unlocked(i)
		var is_hover: bool = (i == _hovered_card)
		var r: Rect2 = card_rects[i]
		if is_hover and is_unlocked:
			r.position.y -= 3.0
		var cols: Dictionary = fdata["colors"]
		var is_p1: bool = (p1_id == i) and is_unlocked
		var is_p2: bool = (p2_id == i) and is_unlocked and ((GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL))

		var bg := Color(0.03, 0.095, 0.195, 0.88)
		if not is_unlocked:
			bg = Color(0.018, 0.035, 0.075, 0.86)
		elif is_p1 or is_p2:
			bg = Color(0.06, 0.16, 0.30, 0.94)
		elif is_hover:
			bg = Color(0.05, 0.14, 0.27, 0.92)

		var border_col: Color = Color("#7e22ce") if (i == 8 and is_unlocked) else Color(0.26, 0.42, 0.62, 0.72)
		if not is_unlocked:
			border_col = Color(0.36, 0.26, 0.48, 0.62)
		elif is_p1 and is_p2:
			border_col = Color("#ffd166")
		elif is_p1:
			border_col = Color("#38bdf8")
		elif is_p2:
			border_col = Color("#f43f5e")
		elif is_hover:
			border_col = Color("#bae6fd")

		var bw: int = 3 if (is_p1 or is_p2 or is_hover or (i == 8 and is_unlocked)) else 2
		GameState.draw_ocean_card(self, r, bg, border_col, 14, bw, 12 if is_hover else 7)

		var p_sz: float = 92.0
		var p_rect := Rect2(r.position.x + (r.size.x - p_sz) * 0.5, r.position.y + 10.0, p_sz, p_sz)
		var p_tex: Texture2D = portraits[i] if i < portraits.size() else null
		if p_tex != null:
			draw_texture_rect(p_tex, p_rect, false, Color.WHITE if is_unlocked else Color(0.28, 0.30, 0.40, 0.65))
			var acc_c: Color = cols["accent"] if is_unlocked else Color("#475569")
			GameState.draw_ocean_card(self, p_rect, Color(0, 0, 0, 0), Color(acc_c.r, acc_c.g, acc_c.b, 0.85), 8, 2, 0)
		else:
			GameState.draw_ocean_card(self, p_rect, cols["body"], cols["accent"], 8, 2, 0)

		if not is_unlocked:
			var lock_r := Rect2(p_rect.get_center().x - 28.0, p_rect.get_center().y - 12.0, 56.0, 24.0)
			GameState.draw_ocean_card(self, lock_r, Color(0.06, 0.03, 0.12, 0.92), Color("#a855f7"), 7, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(lock_r.position.x, lock_r.position.y + 16.5), GameState.t("abyssos_locked_tag"), HORIZONTAL_ALIGNMENT_CENTER, lock_r.size.x, 11, Color("#e9d5ff"))
		elif i == 8:
			var boss_tag := Rect2(r.position.x + (r.size.x - 46.0) * 0.5, r.position.y + 106.0, 46.0, 17.0)
			GameState.draw_ocean_card(self, boss_tag, Color("#581c87"), Color("#fde047"), 5, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(boss_tag.position.x, boss_tag.position.y + 12.5), GameState.t("abyssos_boss_tag"), HORIZONTAL_ALIGNMENT_CENTER, boss_tag.size.x, 10, Color("#fef08a"))

		if is_p1:
			var b1 := Rect2(r.position.x + 5.0, r.position.y + 5.0, 36.0, 19.0)
			GameState.draw_ocean_card(self, b1, Color("#0284c7"), Color("#bae6fd"), 6, 1, 0)
			var p1_badge_txt: String = "ש1" if is_he else "P1"
			var p1_dir: int = -1 if is_he else TextServer.DIRECTION_LTR
			GameState.draw_ui_text(self, f_bold, Vector2(b1.position.x, b1.position.y + 14.0), p1_badge_txt, HORIZONTAL_ALIGNMENT_CENTER, b1.size.x, 11, Color.WHITE, p1_dir)
		if is_p2:
			var p2_txt: String = "ש2" if is_he else "P2"
			if GameState.game_mode == GameState.GameMode.VS_AI:
				p2_txt = GameState.t("badge_cpu")
			elif GameState.game_mode == GameState.GameMode.TRAINING:
				p2_txt = GameState.t("badge_dummy")
			var b2 := Rect2(r.end.x - 48.0, r.position.y + 5.0, 43.0, 19.0)
			GameState.draw_ocean_card(self, b2, Color("#e11d48"), Color("#fecdd3"), 6, 1, 0)
			var p2_dir: int = TextServer.DIRECTION_LTR if p2_txt == "P2" else -1
			GameState.draw_ui_text(self, f_bold, Vector2(b2.position.x, b2.position.y + 14.0), p2_txt, HORIZONTAL_ALIGNMENT_CENTER, b2.size.x, 10, Color.WHITE, p2_dir)

		var cn: String = str(fdata.get("codename", ""))
		var card_nm: String = GameState.get_short_fighter_name(cn, is_he)
		var short_tag: String = card_nm
		match cn:
			"titan": short_tag = "שריון וכוח" if is_he else "Juggernaut"
			"spark": short_tag = "בזק וארס" if is_he else "Speedster"
			"mirage": short_tag = "הסוואה" if is_he else "Trickster"
			"cloud": short_tag = "בועות" if is_he else "Aerial Mage"
			"zephyr": short_tag = "אוויר" if is_he else "Air"
			"terra": short_tag = "אדמה" if is_he else "Earth"
			"blaze": short_tag = "אש" if is_he else "Fire"
			"aqua": short_tag = "מים" if is_he else "Water"
			"kraken": short_tag = "קראקן תהום" if is_he else "Void Boss"
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 4.0, r.position.y + 143.0), card_nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, 14, Color.WHITE if is_unlocked else Color("#94a3b8"))
		GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 4.0, r.position.y + 163.0), short_tag, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, 11, cols["accent"] if is_unlocked else Color("#64748b"))
		if is_unlocked and i in GameState.arcade_cleared_ids:
			var cr_badge := Rect2(r.end.x - 24.0, r.position.y + 82.0, 20.0, 18.0)
			GameState.draw_ocean_card(self, cr_badge, Color("#d97706"), Color("#fef08a"), 5, 1, 0)
			GameState.draw_star_poly(self, cr_badge.get_center(), 5.5, 2.5, 5, -PI * 0.5, Color.WHITE)

	if _lock_hint_timer > 0.0 and _lock_hint_text != "":
		var lh_a: float = clampf(_lock_hint_timer / 0.4, 0.0, 1.0)
		var lh_r := Rect2(340.0, 428.0, 600.0, 32.0)
		GameState.draw_ocean_card(self, lh_r, Color(0.08, 0.03, 0.16, 0.94 * lh_a), Color(0.75, 0.52, 0.99, lh_a), 10, 2, 6)
		GameState.draw_ui_text(self, f_bold, Vector2(lh_r.position.x + 10.0, lh_r.position.y + 21.0), _lock_hint_text, HORIZONTAL_ALIGNMENT_CENTER, lh_r.size.x - 20.0, 13, Color(0.95, 0.88, 1.0, lh_a))

	# Visual Arena Thumbnail Cards
	if (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL):
		for s_idx in range(stage_rects.size()):
			var sr: Rect2 = stage_rects[s_idx]
			var is_sel: bool = (s_idx == stage_id)
			var is_hov: bool = (s_idx == _hovered_stage)
			if is_hov:
				sr.position.y -= 2.0
			var rim_c: Color = Color("#ffd166") if is_sel else (Color("#bae6fd") if is_hov else Color(0.24, 0.38, 0.56, 0.85))
			GameState.draw_ocean_card(self, sr, Color(0.02, 0.06, 0.14, 0.92), rim_c, 12, 3 if is_sel else 2, 10 if is_sel else 4)
			var s_tex: Texture2D = stage_thumbs[s_idx] if (s_idx < stage_thumbs.size() and stage_thumbs[s_idx] != null) else (stage_bgs[s_idx] if s_idx < stage_bgs.size() else null)
			var inner := sr.grow(-3.0)
			if s_tex != null:
				draw_texture_rect(s_tex, inner, false, Color.WHITE if (is_sel or is_hov) else Color(0.72, 0.78, 0.88, 0.88))
			draw_rect(Rect2(inner.position.x, inner.end.y - 24.0, inner.size.x, 24.0), Color(0.015, 0.045, 0.11, 0.84))
			GameState.draw_ui_text(self, f_bold, Vector2(inner.position.x + 4.0, inner.end.y - 6.0), GameState.t("stage_%d" % s_idx), HORIZONTAL_ALIGNMENT_CENTER, inner.size.x - 8.0, 14, Color("#ffd166") if is_sel else Color.WHITE)

	# Calm Rounded Golden Focus Highlight for Xbox Controller / Keyboard Navigation
	var pulse: float = 0.68 + 0.24 * sin(anim_t * 4.5)
	var focus_col := Color(1.0, 0.84, 0.28, pulse)
	if nav_row == 0 and p1_btn != null:
		GameState.draw_ocean_card(self, Rect2(p1_btn.position, p1_btn.size).grow(4.0), Color(0, 0, 0, 0), focus_col, 14, 3, 0)
	elif nav_row == 1 and p2_btn != null:
		GameState.draw_ocean_card(self, Rect2(p2_btn.position, p2_btn.size).grow(4.0), Color(0, 0, 0, 0), focus_col, 14, 3, 0)
	elif nav_row == 2 and not stage_rects.is_empty():
		var sr_foc: Rect2 = stage_rects[clampi(stage_id, 0, stage_rects.size() - 1)]
		GameState.draw_ocean_card(self, sr_foc.grow(5.0), Color(0, 0, 0, 0), focus_col, 15, 3, 0)
	elif nav_row == 3:
		var target_ctrl: Button = btn_go if bottom_col == 0 else btn_back
		if target_ctrl != null:
			GameState.draw_ocean_card(self, Rect2(target_ctrl.position, target_ctrl.size).grow(5.0), Color(0, 0, 0, 0), focus_col, 15, 3, 0)

	if _is_online:
		var online_hdr: String = "%s  •  %s" % [GameState.t("online_room_code"), NetManager.room_code]
		var eff_rtt: int = NetManager.get_effective_rtt_ms()
		if NetManager.rtc_open:
			online_hdr += "  •  " + GameState.t("online_p2p_tag")
		if eff_rtt > 0:
			online_hdr += "  •  " + (GameState.t("online_ping_fmt") % eff_rtt)
		GameState.draw_ocean_card(self, Rect2(440.0, 48.0, 400.0, 28.0), Color(0.014, 0.055, 0.130, 0.90), Color("#38bdf8"), 10, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(448.0, 67.0), online_hdr, HORIZONTAL_ALIGNMENT_CENTER, 384.0, 13, Color("#7dd3fc"))
		var p1_is_me: bool = (NetManager.local_slot == 0)
		var p1_rdy: bool = _local_ready if p1_is_me else _remote_ready
		var p2_rdy: bool = _remote_ready if p1_is_me else _local_ready
		GameState.draw_ocean_card(self, Rect2(34.0, 90.0, 74.0, 22.0), Color("#0369a1") if p1_is_me else Color("#334155"), Color("#38bdf8"), 7, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(34.0, 105.0), GameState.t("online_you_tag") if p1_is_me else GameState.t("online_opponent_tag"), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 11, Color.WHITE)
		if p1_rdy:
			GameState.draw_ocean_card(self, Rect2(246.0, 90.0, 74.0, 22.0), Color("#065f46"), Color("#4ade80"), 7, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(246.0, 105.0), GameState.t("online_peer_ready"), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 11, Color("#4ade80"))
		GameState.draw_ocean_card(self, Rect2(960.0, 90.0, 74.0, 22.0), Color("#0369a1") if not p1_is_me else Color("#334155"), Color("#f43f5e"), 7, 1, 0)
		GameState.draw_ui_text(self, f_bold, Vector2(960.0, 105.0), GameState.t("online_you_tag") if not p1_is_me else GameState.t("online_opponent_tag"), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 11, Color.WHITE)
		if p2_rdy:
			GameState.draw_ocean_card(self, Rect2(1172.0, 90.0, 74.0, 22.0), Color("#065f46"), Color("#4ade80"), 7, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(1172.0, 105.0), GameState.t("online_peer_ready"), HORIZONTAL_ALIGNMENT_CENTER, 74.0, 11, Color("#4ade80"))
		if NetManager.local_slot == 1:
			var h_hint: String = GameState.t("online_host_stage_hint")
			var h_w: float = clampf(ceilf(f_bold.get_string_size(h_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 22.0, 140.0, 320.0)
			var h_pill := Rect2(640.0 - h_w * 0.5, 520.0, h_w, 18.0)
			GameState.draw_ocean_card(self, h_pill, Color(0.015, 0.048, 0.115, 0.86), Color(0.99, 0.90, 0.54, 0.55), 8, 1, 2)
			GameState.draw_ui_text(self, f_bold, Vector2(h_pill.position.x, 533.5), h_hint, HORIZONTAL_ALIGNMENT_CENTER, h_w, 12, Color("#fde68a"))

	if not GameState.is_touch_active():
		var has_pad: bool = not Input.get_connected_joypads().is_empty()
		var can_pick_stage: bool = (GameState.game_mode != GameState.GameMode.ARCADE and GameState.game_mode != GameState.GameMode.SURVIVAL) and (not _is_online or NetManager.local_slot == 0)
		var nav_items: Array = []
		if has_pad:
			nav_items = [
				{"key": "D-Pad", "label": "ניווט" if is_he else "Move", "col": Color("#94a3b8")},
				{"key": "Y", "label": "מידע" if is_he else "Info", "col": Color("#38bdf8")},
				{"key": "X", "label": "צבע" if is_he else "Color", "col": Color("#c084fc")},
			]
			if can_pick_stage:
				nav_items.append({"key": "LB/RB", "label": "זירה" if is_he else "Stage", "col": Color("#2dd4bf")})
			nav_items.append({"key": "B", "label": "חזרה" if is_he else "Back", "col": Color("#f43f5e")})
			nav_items.append({"key": "A", "label": "קרב" if is_he else "Fight", "col": Color("#4ade80")})
		else:
			nav_items = [
				{"key": "חצים" if is_he else "Arrows", "label": "ניווט" if is_he else "Move", "col": Color("#94a3b8")},
				{"key": "I", "label": "מידע" if is_he else "Info", "col": Color("#38bdf8")},
				{"key": "J", "label": "צבע" if is_he else "Color", "col": Color("#c084fc")},
			]
			if can_pick_stage:
				nav_items.append({"key": "Q / E", "label": "זירה" if is_he else "Stage", "col": Color("#2dd4bf")})
			nav_items.append({"key": "ESC", "label": "חזרה" if is_he else "Back", "col": Color("#f43f5e")})
			nav_items.append({"key": "Enter", "label": "קרב" if is_he else "Fight", "col": Color("#4ade80")})
		GameState.draw_hint_strip(self, f_bold, f_reg, 640.0, 688.0, nav_items, 12, 1180.0, true)


## Draws a fighter preview showcase panel with live pedestal aura, stat bars, and slot accent frame.
func _draw_showcase_panel(r: Rect2, fighter_id: int, pal_idx: int, is_p1: bool, f_bold: Font, _f_reg: Font, is_he: bool, is_hovered: bool = false) -> void:
	var fdata: Dictionary = roster[clampi(fighter_id, 0, roster.size() - 1)]
	var cols: Dictionary = FighterRoster.get_palette_colors(fighter_id, pal_idx)
	var acc_c: Color = cols["accent"]
	var body_c: Color = cols["body"]
	var lock_fl: float = (_p1_lock_flash if is_p1 else _p2_lock_flash) / 0.38
	var rim_col: Color = Color("#38bdf8") if is_p1 else Color("#f43f5e")
	if is_hovered:
		rim_col = rim_col.lightened(0.28)
	if lock_fl > 0.01:
		rim_col = rim_col.lerp(Color("#fef08a"), lock_fl * 0.85)
	GameState.draw_ocean_card(self, r, Color(0.025, 0.085, 0.18, 0.90), rim_col, 18, 4 if lock_fl > 0.05 else (3 if is_hovered else 2), 16 if lock_fl > 0.05 else 14)

	# Underwater Live Fighter Pedestal Bay with diagonal comic slash accent ribbon
	var bay := Rect2(r.position.x + 12.0, r.position.y + 10.0, r.size.x - 24.0, 174.0)
	GameState.draw_ocean_card(self, bay, Color(0.012, 0.04, 0.105, 0.78), Color(acc_c.r, acc_c.g, acc_c.b, 0.52), 14, 1, 0)
	var slash_dir: float = 1.0 if is_p1 else -1.0
	var slash_cx: float = bay.get_center().x
	var slash_poly := PackedVector2Array([
		Vector2(slash_cx - 48.0 * slash_dir, bay.position.y + 2.0),
		Vector2(slash_cx + 8.0 * slash_dir, bay.position.y + 2.0),
		Vector2(slash_cx + 66.0 * slash_dir, bay.end.y - 2.0),
		Vector2(slash_cx + 10.0 * slash_dir, bay.end.y - 2.0),
	])
	draw_colored_polygon(slash_poly, Color(acc_c.r, acc_c.g, acc_c.b, 0.14 + lock_fl * 0.34))
	if lock_fl > 0.05:
		draw_rect(bay, Color(1.0, 0.96, 0.80, lock_fl * 0.28))
	var ped_c := Vector2(bay.get_center().x, bay.position.y + 92.0)
	var halo_p: float = 0.85 + 0.15 * sin(anim_t * 2.5 + (0.0 if is_p1 else 1.8))
	draw_circle(ped_c, 74.0, Color(acc_c.r, acc_c.g, acc_c.b, 0.14 * halo_p))
	draw_circle(ped_c, 48.0, Color(body_c.r, body_c.g, body_c.b, 0.18 * halo_p))
	draw_set_transform(Vector2(bay.get_center().x, bay.end.y - 16.0), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, 66.0, Color(0.01, 0.02, 0.06, 0.65))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var nm: String = str(fdata["name_he"] if is_he else fdata["name_en"])
	var rl: String = str(fdata["role_he"] if is_he else fdata["role_en"])
	GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 10.0, r.position.y + 206.0), nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20.0, 19, Color.WHITE)
	GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 10.0, r.position.y + 226.0), rl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20.0, 13, acc_c)

	var stats: Dictionary = fdata["stat_bars"]
	var stat_list: Array = [
		[GameState.t("stat_hp"), int(stats["hp"]), Color("#4ade80"), "heart"],
		[GameState.t("stat_spd"), int(stats["spd"]), Color("#38bdf8"), "speed"],
		[GameState.t("stat_pwr"), int(stats["pwr"]), Color("#fb923c"), "power"],
		[GameState.t("stat_rch"), int(stats["rch"]), Color("#c084fc"), "reach"],
	]
	for s_i in range(stat_list.size()):
		var sy: float = r.position.y + 236.0 + float(s_i) * 23.0
		var s_name: String = str(stat_list[s_i][0])
		var s_val: int = int(stat_list[s_i][1])
		var s_col: Color = stat_list[s_i][2]
		var s_icon: String = str(stat_list[s_i][3])
		var bw: float = r.size.x - 122.0
		var fill_w: float = bw * (float(s_val) / 10.0)
		if is_he:
			GameState.draw_vector_icon(self, s_icon, Vector2(r.end.x - 22.0, sy + 7.0), 7.0, s_col, not OS.has_feature("web"))
			GameState.draw_ui_text(self, f_bold, Vector2(r.end.x - 96.0, sy + 12.0), s_name, HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 13, Color("#cbd5e1"))
			var bx: float = r.position.x + 16.0
			GameState.draw_ocean_card(self, Rect2(bx, sy + 2.0, bw, 10.0), Color("#0f172a"), Color(1, 1, 1, 0.14), 5, 1, 0)
			if fill_w > 2.0:
				GameState.draw_ocean_card(self, Rect2(bx + bw - fill_w, sy + 2.0, fill_w, 10.0), s_col, s_col.lightened(0.25), 5, 1, 0)
		else:
			GameState.draw_vector_icon(self, s_icon, Vector2(r.position.x + 22.0, sy + 7.0), 7.0, s_col, not OS.has_feature("web"))
			GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 36.0, sy + 12.0), s_name, HORIZONTAL_ALIGNMENT_LEFT, 62.0, 13, Color("#cbd5e1"))
			var bx: float = r.position.x + 102.0
			GameState.draw_ocean_card(self, Rect2(bx, sy + 2.0, bw, 10.0), Color("#0f172a"), Color(1, 1, 1, 0.14), 5, 1, 0)
			if fill_w > 2.0:
				GameState.draw_ocean_card(self, Rect2(bx, sy + 2.0, fill_w, 10.0), s_col, s_col.lightened(0.25), 5, 1, 0)


func _draw_survival_panel(r: Rect2, f_bold: Font, _f_reg: Font, is_he: bool) -> void:
	GameState.draw_ocean_card(self, r, Color(0.025, 0.08, 0.175, 0.90), Color("#2dd4bf"), 18, 2, 14)
	var hdr: String = "תהום אינסופית" if is_he else "ENDLESS ABYSS"
	GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 12.0, r.position.y + 40.0), hdr, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 24.0, 22, Color("#2dd4bf"))
	var diff_key: String = "diff_easy" if GameState.ai_difficulty == 0 else ("diff_hard" if GameState.ai_difficulty == 2 else "diff_medium")
	var sv_tune: Dictionary = BattleArena.get_survival_tuning(GameState.ai_difficulty, 1)
	var heal_pct_i: int = int(roundf(float(sv_tune["heal_pct"]) * 100.0))
	var steps: Array[String] = [
		("רמת קושי: %s" % GameState.t(diff_key)) if is_he else ("Difficulty: %s" % GameState.t(diff_key)),
		"סיבוב אחד לכל גל" if is_he else "1 Round per Wave",
		("ריפוי +%d%% בין גלים" % heal_pct_i) if is_he else ("+%d%% HP Heal Between Waves" % heal_pct_i),
		"בוס אביסוס בכל גל 5" if is_he else "Boss Abyssos Every 5th Wave",
		"גלים מתחזקים בהדרגה" if is_he else "Waves Escalate Gradually",
	]
	for idx in range(steps.size()):
		var sy: float = r.position.y + 74.0 + float(idx) * 48.0
		var sr := Rect2(r.position.x + 18.0, sy, r.size.x - 36.0, 38.0)
		var scol: Color = Color("#f43f5e") if idx == 3 else (Color("#ffd166") if idx == 0 else Color("#2dd4bf"))
		GameState.draw_ocean_card(self, sr, Color(0.05, 0.12, 0.24, 0.88), scol, 10, 2, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(sr.position.x + 8.0, sr.position.y + 25.0), steps[idx], HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 16.0, 13, scol if idx in [0, 3] else Color.WHITE)
	GameState.draw_stat_row(self, f_bold, _f_reg, Rect2(r.position.x + 12.0, r.position.y + 324.0, r.size.x - 24.0, 30.0), [
		{"label": "שיא גלים" if is_he else "Best Wave", "value": str(GameState.survival_best_wave), "col": Color("#2dd4bf")},
		{"label": GameState.t("trophies"), "value": str(GameState.arcade_wins), "col": Color("#ffd166")},
	], 13)


func _draw_arcade_ladder_panel(r: Rect2, f_bold: Font, _f_reg: Font, is_he: bool) -> void:
	GameState.draw_ocean_card(self, r, Color(0.025, 0.08, 0.175, 0.90), Color("#ffd166"), 18, 2, 14)
	var hdr: String = "מסע המעמקים" if is_he else "ARCADE CAMPAIGN"
	GameState.draw_ui_text(self, f_bold, Vector2(r.position.x + 12.0, r.position.y + 40.0), hdr, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 24.0, 22, Color("#ffd166"))
	var steps: Array[String] = [
		"1-2: שוניות הפתיחה (עומק 40 מ' ומטה)" if is_he else "1-2: Coral Shallows (-40m..)",
		"3-5: מקדשים ושברי מעמקים" if is_he else "3-5: Temples & Abyssal Trials",
		"6: היריב המושבע (עומק 2,050 מ')" if is_he else "6: Destined Rival (-2,050m)",
		"7: שומר השער (אחוז-תהום)" if is_he else "7: Abyss-Touched Gatekeeper",
		"8: אביסוס הקראקן (עומק 4,000 מ')" if is_he else "8: Boss Abyssos (-4,000m)",
	]
	for idx in range(steps.size()):
		var sy: float = r.position.y + 74.0 + float(idx) * 48.0
		var sr := Rect2(r.position.x + 18.0, sy, r.size.x - 36.0, 38.0)
		var scol: Color = Color("#f43f5e") if idx == 4 else (Color("#c084fc") if idx == 3 else (Color("#fb923c") if idx == 2 else Color("#38bdf8")))
		GameState.draw_ocean_card(self, sr, Color(0.05, 0.12, 0.24, 0.88), scol, 10, 2, 4)
		GameState.draw_ui_text(self, f_bold, Vector2(sr.position.x + 8.0, sr.position.y + 25.0), steps[idx], HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 16.0, 13, scol if idx >= 2 else Color.WHITE)
	GameState.draw_stat_row(self, f_bold, _f_reg, Rect2(r.position.x + 12.0, r.position.y + 324.0, r.size.x - 24.0, 30.0), [
		{"label": "הושלמו" if is_he else "Cleared", "value": "%d/8" % GameState.arcade_cleared_ids.size(), "col": Color("#4ade80")},
		{"label": GameState.t("trophies"), "value": str(GameState.arcade_wins), "col": Color("#ffd166")},
	], 13)


func _build_dossier_overlay() -> void:
	dossier_overlay = Control.new()
	dossier_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	dossier_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dossier_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	dossier_overlay.visible = false
	dossier_overlay.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			var local_in: Vector2 = ev.position - (_dossier_inner.position if _dossier_inner != null else Vector2.ZERO)
			if not Rect2(105.0, 58.0, 1070.0, 604.0).has_point(local_in):
				_close_dossier()
	)
	add_child(dossier_overlay)

	_dossier_inner = Control.new()
	_dossier_inner.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_dossier_inner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_dossier_inner.size = Vector2(1280.0, 720.0)
	_dossier_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dossier_overlay.add_child(_dossier_inner)

	dossier_canvas = _DossierDrawCanvas.new()
	dossier_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	dossier_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dossier_canvas.set_meta("sel", self)
	_dossier_inner.add_child(dossier_canvas)

	_dossier_preview_layer = Node2D.new()
	_dossier_inner.add_child(_dossier_preview_layer)

	_dossier_preview = Fighter.new()
	_dossier_preview.position = Vector2(304.0, 344.0)
	_dossier_preview.scale = Vector2(1.06, 1.06)
	_dossier_preview_layer.add_child(_dossier_preview)

	_dossier_pal_btn = _make_pill_btn(GameState.t("pal_0"), Color("#334155"), false, 14)
	_dossier_pal_btn.position = Vector2(146.0, 386.0)
	_dossier_pal_btn.size = Vector2(166.0, 36.0)
	_dossier_pal_btn.pressed.connect(func():
		info_pal_idx = _next_palette(info_pal_idx)
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_sync_dossier_palette()
	)
	_dossier_inner.add_child(_dossier_pal_btn)

	_dossier_pose_btn = _make_pill_btn(GameState.t("dossier_pose_btn"), Color("#0369a1"), false, 14)
	_dossier_pose_btn.position = Vector2(320.0, 386.0)
	_dossier_pose_btn.size = Vector2(142.0, 36.0)
	_dossier_pose_btn.pressed.connect(func():
		SfxPlayer.play("ui_confirm", 0.04, -7.0)
		if _dossier_preview != null:
			_dossier_preview.trigger_preview_pose("strike", 0.56)
	)
	_dossier_inner.add_child(_dossier_pose_btn)

	_dossier_tab_profile = _make_pill_btn(GameState.t("dossier_tab_profile"), Color("#0284c7"), true, 15)
	_dossier_tab_profile.position = Vector2(492.0, 142.0)
	_dossier_tab_profile.size = Vector2(318.0, 38.0)
	_dossier_tab_profile.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_set_dossier_tab(0)
	)
	_dossier_inner.add_child(_dossier_tab_profile)

	_dossier_tab_moves = _make_pill_btn(GameState.t("dossier_tab_moves"), Color("#334155"), false, 15)
	_dossier_tab_moves.position = Vector2(824.0, 142.0)
	_dossier_tab_moves.size = Vector2(318.0, 38.0)
	_dossier_tab_moves.pressed.connect(func():
		SfxPlayer.play("ui_move", 0.04, -7.0)
		_set_dossier_tab(1)
	)
	_dossier_inner.add_child(_dossier_tab_moves)

	dossier_prev_btn = _make_pill_btn(GameState.t("dossier_prev"), Color("#1e3a5f"), false, 15)
	dossier_prev_btn.position = Vector2(142.0, 606.0)
	dossier_prev_btn.size = Vector2(152.0, 42.0)
	dossier_prev_btn.pressed.connect(func():
		var r_cnt: int = maxi(roster.size(), 1)
		info_fighter_id = (info_fighter_id + r_cnt - 1) % r_cnt
		info_pal_idx = 0
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_sync_dossier_fighter()
	)
	_dossier_inner.add_child(dossier_prev_btn)

	dossier_close_btn = _make_pill_btn(GameState.t("dossier_close"), Color("#059669"), true, 17)
	dossier_close_btn.position = Vector2(530.0, 606.0)
	dossier_close_btn.size = Vector2(220.0, 44.0)
	dossier_close_btn.pressed.connect(_close_dossier)
	_dossier_inner.add_child(dossier_close_btn)

	dossier_next_btn = _make_pill_btn(GameState.t("dossier_next"), Color("#1e3a5f"), false, 15)
	dossier_next_btn.position = Vector2(986.0, 606.0)
	dossier_next_btn.size = Vector2(152.0, 42.0)
	dossier_next_btn.pressed.connect(func():
		var r_cnt: int = maxi(roster.size(), 1)
		info_fighter_id = (info_fighter_id + 1) % r_cnt
		info_pal_idx = 0
		SfxPlayer.play("ui_move", 0.05, -7.0)
		_sync_dossier_fighter()
	)
	_dossier_inner.add_child(dossier_next_btn)


func _set_dossier_tab(tab_idx: int) -> void:
	_dossier_tab = clampi(tab_idx, 0, 1)
	if _dossier_tab_profile != null:
		var a0: bool = (_dossier_tab == 0)
		GameState.style_ocean_button(_dossier_tab_profile, Color("#0284c7") if a0 else Color("#334155"), 11, a0, Color("#fef9c3") if a0 else Color("#f0f9ff"), 10, 6)
	if _dossier_tab_moves != null:
		var a1: bool = (_dossier_tab == 1)
		GameState.style_ocean_button(_dossier_tab_moves, Color("#0284c7") if a1 else Color("#334155"), 11, a1, Color("#fef9c3") if a1 else Color("#f0f9ff"), 10, 6)
	if dossier_canvas != null:
		dossier_canvas.queue_redraw()


func _sync_dossier_fighter() -> void:
	if _dossier_preview != null:
		_dossier_preview.setup_preview(info_fighter_id, 1, info_pal_idx, false)
		_dossier_preview.trigger_preview_pose("taunt", 0.42)
	_sync_dossier_palette()


func _sync_dossier_palette() -> void:
	if _dossier_preview != null:
		_dossier_preview.set_preview_palette(info_fighter_id, info_pal_idx, false)
	if _dossier_pal_btn != null:
		var c: Dictionary = FighterRoster.get_palette_colors(info_fighter_id, info_pal_idx)
		_dossier_pal_btn.text = GameState.t("pal_%d" % clampi(info_pal_idx, 0, 2))
		_dossier_pal_btn.add_theme_color_override("font_color", c["accent"])
	if dossier_canvas != null:
		dossier_canvas.queue_redraw()


## Opens the tabbed bio, stat bars, passive traits, and move-list dossier overlay for f_id.
func _open_dossier(f_id: int, pal_idx: int) -> void:
	info_fighter_id = clampi(f_id, 0, maxi(roster.size() - 1, 0))
	info_pal_idx = pal_idx
	info_open = true
	if _preview_layer != null:
		_preview_layer.visible = false
	SfxPlayer.set_music_muffled(true)
	if dossier_overlay != null:
		dossier_overlay.visible = true
	_set_dossier_tab(_dossier_tab)
	_sync_dossier_fighter()
	SfxPlayer.play("ui_confirm", 0.04, -5.0)


## Closes the fighter dossier overlay cleanly.
func _close_dossier() -> void:
	info_open = false
	SfxPlayer.set_music_muffled(false)
	if dossier_overlay != null:
		dossier_overlay.visible = false
	if _preview_layer != null:
		_preview_layer.visible = true
	SfxPlayer.play("ui_move", 0.04, -6.0)


class _DossierDrawCanvas extends Control:
	func _draw() -> void:
		var sel: CharacterSelect = get_meta("sel")
		if sel == null or sel.roster.is_empty():
			return
		var fid: int = clampi(sel.info_fighter_id, 0, sel.roster.size() - 1)
		var fdata: Dictionary = sel.roster[fid]
		var cols: Dictionary = FighterRoster.get_palette_colors(fid, sel.info_pal_idx)
		var style: String = str(fdata.get("style", "titan"))
		var acc: Color = cols["accent"]
		var body_c: Color = cols["body"]
		var t: float = sel.anim_t
		var is_he: bool = (GameState.language == "he")
		var f_bold: Font = GameState.ui_font_bold
		var f_reg: Font = GameState.ui_font

		# 1. Deep ocean backdrop + rounded abyssal card surface themed per octopus!
		var vp: Vector2 = get_viewport_rect().size
		if vp.x < 100.0:
			vp = Vector2(1280.0, 720.0)
		draw_rect(Rect2(-sel.position.x, -sel.position.y, vp.x, vp.y), Color(0.01, 0.025, 0.08, 0.86))
		var card := Rect2(105.0, 58.0, 1070.0, 604.0)
		var card_bg: Color = _theme_bg_color(style, body_c)
		GameState.draw_ocean_card(self, card, card_bg, acc, 22, 3, 20)

		# 2. Per-Octopus Unique Visual Background & Border Motifs!
		_draw_fighter_theme_bg(card, style, acc, body_c, cols["shadow"], t)
		GameState.draw_ocean_card(self, card.grow(-7.0), Color(0, 0, 0, 0), Color(acc.r, acc.g, acc.b, 0.32), 18, 1, 0)

		# 3. Left Live Animated Fighter Pedestal Column
		var p_rect := Rect2(146.0, 84.0, 316.0, 294.0)
		var p_center := p_rect.get_center()
		var halo_r: float = 132.0 + sin(t * 2.4) * 5.0
		GameState.draw_ocean_card(self, p_rect, Color(0.015, 0.045, 0.11, 0.78), acc, 14, 3, 8)
		draw_circle(p_center, halo_r, Color(acc.r, acc.g, acc.b, 0.14))
		draw_circle(p_center, halo_r * 0.75, Color(body_c.r, body_c.g, body_c.b, 0.16))
		draw_set_transform(Vector2(304.0, 344.0), 0.0, Vector2(1.0, 0.24))
		draw_circle(Vector2.ZERO, 92.0, Color(0.01, 0.02, 0.06, 0.68))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		GameState.draw_ocean_card(self, p_rect.grow(5.0), Color(0, 0, 0, 0), Color(1.0, 0.88, 0.35, 0.42), 16, 1, 0)
		_draw_corner_brackets(p_rect.grow(9.0), acc, 20.0)

		# Super Move Gold Emblem Card under pedestal controls
		var k_sup: String = "super_name_he" if is_he else "super_name_en"
		var sup_box := Rect2(146.0, 430.0, 316.0, 68.0)
		GameState.draw_ocean_card(self, sup_box, Color(0.04, 0.08, 0.16, 0.88), Color("#fbbf24"), 12, 2, 6)
		GameState.draw_ui_text(self, f_bold, Vector2(sup_box.position.x + 10.0, sup_box.position.y + 24.0), GameState.t("dossier_super"), HORIZONTAL_ALIGNMENT_CENTER, sup_box.size.x - 20.0, 13, Color("#fbbf24"))
		GameState.draw_ui_text(self, f_bold, Vector2(sup_box.position.x + 10.0, sup_box.position.y + 52.0), str(fdata.get(k_sup, "")), HORIZONTAL_ALIGNMENT_CENTER, sup_box.size.x - 20.0, 18, Color.WHITE)

		# Signature Battle Quote Card
		var k_quote: String = "quote_he" if is_he else "quote_en"
		var q_box := Rect2(146.0, 506.0, 316.0, 86.0)
		GameState.draw_ocean_card(self, q_box, Color(acc.r, acc.g, acc.b, 0.08), Color(acc.r, acc.g, acc.b, 0.36), 12, 1, 0)
		GameState.draw_ui_multiline(self, f_reg, Vector2(q_box.position.x + 14.0, q_box.position.y + 26.0), str(fdata.get(k_quote, "")), HORIZONTAL_ALIGNMENT_CENTER, q_box.size.x - 28.0, 15, 3, acc.lightened(0.35))

		# 4. Right Details Column (Tabbed for spacious Mobile & Desktop legibility!)
		var right_x: float = 492.0
		var right_w: float = 650.0
		var align := HORIZONTAL_ALIGNMENT_RIGHT if is_he else HORIZONTAL_ALIGNMENT_LEFT
		var nm: String = str(fdata["name_he"] if is_he else fdata["name_en"])
		var rl: String = str(fdata["role_he"] if is_he else fdata["role_en"])
		GameState.draw_ui_text(self, f_bold, Vector2(right_x, 102.0), nm, align, right_w, 28, Color.WHITE)
		GameState.draw_ui_text(self, f_bold, Vector2(right_x, 128.0), rl, align, right_w, 15, acc)

		if sel._dossier_tab == 0:
			# TAB 0: Spacious Combat Stats & Trait Badges + Readable Backstory
			var st_box := Rect2(right_x, 192.0, right_w, 196.0)
			GameState.draw_ocean_card(self, st_box, Color(0.02, 0.055, 0.13, 0.78), Color(acc.r, acc.g, acc.b, 0.48), 14, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(right_x + 16.0, st_box.position.y + 28.0), GameState.t("dossier_stats"), align, right_w - 32.0, 16, Color("#ffd166"))

			var stats: Dictionary = fdata["stat_bars"]
			var hp_val: int = int(fdata.get("max_hp", 1000))
			var stat_items: Array = [
				["%s (%d)" % [GameState.t("stat_hp"), hp_val], int(stats["hp"]), Color("#4ade80")],
				[GameState.t("stat_spd"), int(stats["spd"]), Color("#38bdf8")],
				[GameState.t("stat_pwr"), int(stats["pwr"]), Color("#fb923c")],
				[GameState.t("stat_rch"), int(stats["rch"]), Color("#c084fc")],
			]
			for s_i in range(stat_items.size()):
				var col_i: int = s_i % 2
				var row_i: int = s_i / 2
				var cell_w: float = (right_w - 48.0) * 0.5
				var cx: float = right_x + 16.0 + float(col_i) * (cell_w + 16.0)
				var cy: float = st_box.position.y + 50.0 + float(row_i) * 40.0
				var lbl_str: String = str(stat_items[s_i][0])
				var sval: int = int(stat_items[s_i][1])
				var scol: Color = stat_items[s_i][2]
				var bar_w: float = cell_w - 118.0
				var fill_w: float = bar_w * (float(sval) / 10.0)
				if is_he:
					GameState.draw_ui_text(self, f_bold, Vector2(cx + bar_w + 8.0, cy + 16.0), lbl_str, HORIZONTAL_ALIGNMENT_RIGHT, 110.0, 15, Color("#e2e8f0"))
					GameState.draw_ocean_card(self, Rect2(cx, cy + 4.0, bar_w, 15.0), Color("#0f172a"), Color(1, 1, 1, 0.16), 6, 1, 0)
					if fill_w > 2.0:
						GameState.draw_ocean_card(self, Rect2(cx + bar_w - fill_w, cy + 4.0, fill_w, 15.0), scol, scol.lightened(0.25), 6, 1, 0)
				else:
					GameState.draw_ui_text(self, f_bold, Vector2(cx, cy + 16.0), lbl_str, HORIZONTAL_ALIGNMENT_LEFT, 110.0, 15, Color("#e2e8f0"))
					var bx: float = cx + 114.0
					GameState.draw_ocean_card(self, Rect2(bx, cy + 4.0, bar_w, 15.0), Color("#0f172a"), Color(1, 1, 1, 0.16), 6, 1, 0)
					if fill_w > 2.0:
						GameState.draw_ocean_card(self, Rect2(bx, cy + 4.0, fill_w, 15.0), scol, scol.lightened(0.25), 6, 1, 0)

			var k_tr: String = "traits_he" if is_he else "traits_en"
			var traits: Array = fdata.get(k_tr, [])
			var tr_cnt: int = mini(traits.size(), 3)
			if tr_cnt > 0:
				var pill_w: float = (right_w - 32.0 - float(tr_cnt - 1) * 10.0) / float(tr_cnt)
				for t_i in range(tr_cnt):
					var draw_i: int = (tr_cnt - 1 - t_i) if is_he else t_i
					var px: float = right_x + 16.0 + float(draw_i) * (pill_w + 10.0)
					var pr := Rect2(px, st_box.end.y - 46.0, pill_w, 32.0)
					GameState.draw_ocean_card(self, pr, Color(acc.r, acc.g, acc.b, 0.18), Color(acc.r, acc.g, acc.b, 0.78), 11, 1, 0)
					GameState.draw_ui_text(self, f_bold, Vector2(px + 6.0, pr.position.y + 22.0), str(traits[t_i]), HORIZONTAL_ALIGNMENT_CENTER, pill_w - 12.0, 14, Color.WHITE)

			var bio_box := Rect2(right_x, 400.0, right_w, 192.0)
			GameState.draw_ocean_card(self, bio_box, Color(0.02, 0.055, 0.13, 0.78), Color(acc.r, acc.g, acc.b, 0.48), 14, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(right_x + 16.0, bio_box.position.y + 28.0), GameState.t("dossier_story"), align, right_w - 32.0, 16, Color("#ffd166"))
			var k_bio: String = "bio_he" if is_he else "bio_en"
			GameState.draw_ui_multiline(self, f_reg, Vector2(right_x + 16.0, bio_box.position.y + 56.0), str(fdata.get(k_bio, "")), align, right_w - 32.0, 16, 6, Color("#f0f9ff"))
		else:
			# TAB 1: Structured Command List Cards (Input Pill + Move Name + Property Tag)
			var mv_box := Rect2(right_x, 192.0, right_w, 400.0)
			GameState.draw_ocean_card(self, mv_box, Color(0.02, 0.055, 0.13, 0.78), Color(acc.r, acc.g, acc.b, 0.48), 14, 1, 0)
			GameState.draw_ui_text(self, f_bold, Vector2(right_x + 16.0, mv_box.position.y + 28.0), GameState.t("dossier_moves"), align, right_w - 32.0, 16, Color("#ffd166"))
			var cmd_list: Array = fdata.get("command_list", [])
			var k_inp: String = "input_he" if is_he else "input_en"
			var k_mv: String = "name_he" if is_he else "name_en"
			var k_tag: String = "tag_he" if is_he else "tag_en"
			var mv_cnt: int = mini(cmd_list.size(), 7)
			var row_gap: float = 7.0
			var row_h: float = floorf((340.0 - float(maxi(mv_cnt - 1, 0)) * row_gap) / float(maxi(mv_cnt, 1)))
			for m_i in range(mv_cnt):
				var entry: Dictionary = cmd_list[m_i]
				var cat: String = str(entry.get("cat", "combat"))
				var meta: Dictionary = Localization.classify_move_category(cat, is_he)
				var tcol: Color = meta["color"]
				var is_sup_row: bool = bool(meta["is_super"])
				var mr := Rect2(right_x + 14.0, mv_box.position.y + 44.0 + float(m_i) * (row_h + row_gap), right_w - 28.0, row_h)
				var row_bg := Color(0.055, 0.042, 0.014, 0.92) if is_sup_row else (Color(0.048, 0.036, 0.012, 0.90) if cat == "trait" else Color(0.014, 0.042, 0.10, 0.90))
				GameState.draw_ocean_card(self, mr, row_bg, Color(tcol.r, tcol.g, tcol.b, 0.55), 10, 1, 0)
				var inp_w: float = 126.0
				var bx: float = (mr.end.x - inp_w - 10.0) if is_he else (mr.position.x + 10.0)
				var br := Rect2(bx, mr.position.y + (row_h - 28.0) * 0.5, inp_w, 28.0)
				GameState.draw_ocean_card(self, br, Color(tcol.r * 0.22, tcol.g * 0.22, tcol.b * 0.22, 0.95), tcol, 7, 1, 0)
				GameState.draw_ui_text(self, f_bold, Vector2(br.position.x + 4.0, br.position.y + 19.0), str(entry.get(k_inp, "")), HORIZONTAL_ALIGNMENT_CENTER, br.size.x - 8.0, 12, tcol.lightened(0.32))
				var tag_txt: String = str(entry.get(k_tag, ""))
				var tag_space: float = 0.0
				if tag_txt != "":
					var tag_w: float = 82.0
					tag_space = tag_w + 12.0
					var tgx: float = (mr.position.x + 10.0) if is_he else (mr.end.x - tag_w - 10.0)
					var tgr := Rect2(tgx, mr.position.y + (row_h - 24.0) * 0.5, tag_w, 24.0)
					GameState.draw_ocean_card(self, tgr, Color(0.03, 0.08, 0.16, 0.90), Color(tcol.r, tcol.g, tcol.b, 0.58), 6, 1, 0)
					var tag_dir: int = TextServer.DIRECTION_LTR if tag_txt.begins_with("+") else -1
					GameState.draw_ui_text(self, f_bold, Vector2(tgr.position.x + 4.0, tgr.position.y + 17.0), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, tgr.size.x - 8.0, 11, Color("#e0f2fe"), tag_dir)
				var tx: float = (mr.position.x + 14.0 + tag_space) if is_he else (br.end.x + 14.0)
				var tw: float = mr.size.x - inp_w - 38.0 - tag_space
				var mv_y: float = mr.position.y + (row_h + f_bold.get_ascent(16) - f_bold.get_descent(16)) * 0.5
				GameState.draw_ui_text(self, f_bold, Vector2(tx, mv_y), str(entry.get(k_mv, "")), align, tw, 16, Color("#fef08a") if is_sup_row else Color("#f0f9ff"))

		# Bottom Palette & Navigation hint below card (hidden on touch devices)
		if not GameState.is_touch_active():
			var d_items: Array = [
				{"key": "X", "label": "צבע" if is_he else "Color", "col": Color("#c084fc")},
				{"key": "Up/Down", "label": "לשונית" if is_he else "Tab", "col": Color("#38bdf8")},
				{"key": "Left/Right", "label": "לוחם" if is_he else "Fighter", "col": Color("#fbbf24")},
				{"key": "ESC", "label": "סגירה" if is_he else "Close", "col": Color("#f43f5e")},
			]
			GameState.draw_hint_strip(self, f_bold, f_reg, 640.0, 676.0, d_items, 13, 980.0)


	func _theme_bg_color(style: String, body_c: Color) -> Color:
		match style:
			"titan": return Color("#1a0b0e")
			"blue_ringed": return Color("#08142b")
			"mimic": return Color("#09161b")
			"dumbo": return Color("#160b2e")
			"air": return Color("#071f33")
			"earth": return Color("#1c1512")
			"fire": return Color("#210907")
			"water": return Color("#041930")
		return body_c.darkened(0.75)


	func _draw_fighter_theme_bg(card: Rect2, style: String, acc: Color, body_c: Color, sh_c: Color, t: float) -> void:
		match style:
			"titan":
				# Forged dojo crimson diagonals + rising warm golden sparks
				for k in range(3):
					var ox: float = card.position.x + 28.0 + float(k) * 32.0
					draw_line(Vector2(ox, card.end.y), Vector2(ox + 95.0, card.position.y), Color(body_c.r, body_c.g, body_c.b, 0.14), 12.0)
				for e_i in range(6):
					var et: float = fmod(t * 0.45 + float(e_i) * 0.17, 1.0)
					var ex: float = card.position.x + 80.0 + float(e_i) * 180.0 + sin(t * 3.0 + float(e_i)) * 18.0
					var ey: float = card.end.y - et * (card.size.y * 0.85)
					draw_circle(Vector2(ex, ey), 3.5 * (1.0 - et), Color(1.0, 0.78, 0.25, (1.0 - et) * 0.65))
			"blue_ringed":
				# Pulsing cyan sonar rings + electric zigzag arcs in corners
				var pulse: float = 0.6 + 0.4 * sin(t * 6.0)
				for r_i in range(3):
					var rr: float = 110.0 + float(r_i) * 95.0 + sin(t * 4.0 + float(r_i)) * 8.0
					draw_arc(Vector2(card.position.x + 304.0, card.position.y + 248.0), rr, 0.0, TAU, 36, Color(acc.r, acc.g, acc.b, 0.10 * pulse), 2.5, true)
				for corner in [Vector2(card.end.x - 120.0, card.position.y + 26.0), Vector2(card.position.x + 30.0, card.end.y - 36.0)]:
					var bolt := PackedVector2Array([
						corner,
						corner + Vector2(28.0, -12.0 + sin(t * 18.0) * 5.0),
						corner + Vector2(52.0, 8.0 + cos(t * 16.0) * 5.0),
						corner + Vector2(84.0, -6.0),
					])
					draw_polyline(bolt, Color(acc.r, acc.g, acc.b, 0.45 * pulse), 2.8, true)
			"mimic":
				# Shinobi diagonal zebra watermark bands + slowly drifting ink mist
				for z_i in range(4):
					var zy: float = card.position.y + 60.0 + float(z_i) * 135.0
					draw_line(Vector2(card.position.x + 12.0, zy), Vector2(card.end.x - 12.0, zy - 42.0), Color(sh_c.r, sh_c.g, sh_c.b, 0.16), 16.0)
				for m_i in range(4):
					var mx: float = card.position.x + 140.0 + float(m_i) * 260.0 + sin(t * 0.9 + float(m_i)) * 30.0
					var my: float = card.end.y - 45.0 - cos(t * 1.1 + float(m_i)) * 18.0
					draw_circle(Vector2(mx, my), 34.0, Color(acc.r, acc.g, acc.b, 0.06))
			"dumbo":
				# Bioluminescent nebula glow + floating pearl bubbles
				draw_circle(Vector2(card.position.x + 280.0, card.position.y + 220.0), 210.0, Color(body_c.r, body_c.g, body_c.b, 0.11))
				draw_circle(Vector2(card.end.x - 220.0, card.position.y + 140.0), 150.0, Color(acc.r, acc.g, acc.b, 0.08))
				for b_i in range(10):
					var bt: float = fmod(t * 0.25 + float(b_i) * 0.11, 1.0)
					var bx: float = card.position.x + 65.0 + float(b_i) * 102.0 + sin(t * 2.2 + float(b_i)) * 12.0
					var by: float = card.end.y - bt * card.size.y
					var br: float = 5.0 + float(b_i % 3) * 3.0
					draw_arc(Vector2(bx, by), br, 0.0, TAU, 14, Color(0.85, 0.98, 1.0, (1.0 - bt) * 0.38), 1.6, true)
			"air":
				# Sweeping wind ribbons + rotating cyclone spirals
				for w_i in range(4):
					var wy: float = card.position.y + 90.0 + float(w_i) * 130.0
					var sw: float = sin(t * 3.2 + float(w_i) * 1.3) * 22.0
					var curve := PackedVector2Array([
						Vector2(card.position.x + 20.0, wy),
						Vector2(card.position.x + 360.0, wy - 28.0 + sw),
						Vector2(card.position.x + 710.0, wy + 22.0 - sw),
						Vector2(card.end.x - 20.0, wy - 10.0),
					])
					draw_polyline(curve, Color(0.86, 0.99, 1.0, 0.14), 4.0, true)
				draw_arc(Vector2(card.end.x - 85.0, card.position.y + 92.0), 34.0, t * 2.8, t * 2.8 + PI * 1.5, 16, Color(acc.r, acc.g, acc.b, 0.35), 3.0, true)
			"earth":
				# Beveled granite stone corner plates + emerald magma veins
				var c_sz: float = 42.0
				for pt in [
					PackedVector2Array([card.position, card.position + Vector2(c_sz, 0.0), card.position + Vector2(0.0, c_sz)]),
					PackedVector2Array([Vector2(card.end.x, card.position.y), Vector2(card.end.x - c_sz, card.position.y), Vector2(card.end.x, card.position.y + c_sz)]),
					PackedVector2Array([Vector2(card.position.x, card.end.y), Vector2(card.position.x + c_sz, card.end.y), Vector2(card.position.x, card.end.y - c_sz)]),
					PackedVector2Array([card.end, Vector2(card.end.x - c_sz, card.end.y), Vector2(card.end.x, card.end.y - c_sz)]),
				]:
					draw_colored_polygon(pt, Color(0.35, 0.28, 0.24, 0.72))
				draw_polyline(PackedVector2Array([
					Vector2(card.position.x + 18.0, card.end.y - 120.0),
					Vector2(card.position.x + 110.0, card.end.y - 84.0),
					Vector2(card.position.x + 185.0, card.end.y - 26.0),
				]), Color(acc.r, acc.g, acc.b, 0.45), 2.5, true)
			"fire":
				# Volcanic glow + animated rounded ember haze along bottom edge
				draw_circle(Vector2(card.position.x + 300.0, card.end.y - 20.0), 220.0, Color(1.0, 0.32, 0.05, 0.14))
				for fl_i in range(9):
					var fx: float = card.position.x + 70.0 + float(fl_i) * 116.0
					var fh: float = 28.0 + sin(t * 9.0 + float(fl_i) * 1.4) * 10.0
					var sway: float = cos(t * 7.0 + float(fl_i)) * 8.0
					var fl_p := PackedVector2Array([
						Vector2(fx - 26.0, card.end.y),
						Vector2(fx - 14.0, card.end.y - fh * 0.55),
						Vector2(fx + sway, card.end.y - fh),
						Vector2(fx + 14.0, card.end.y - fh * 0.55),
						Vector2(fx + 26.0, card.end.y),
					])
					draw_colored_polygon(fl_p, Color(1.0, 0.42, 0.06, 0.26))
			"water":
				# Deep marine caustics + graceful Hokusai curling foam wave along bottom!
				for ca_i in range(3):
					draw_arc(Vector2(card.position.x + 320.0 + float(ca_i) * 240.0, card.position.y + 220.0), 110.0 + sin(t * 2.5 + float(ca_i)) * 12.0, 0.2, 2.6, 16, Color(0.55, 0.96, 1.0, 0.10), 3.0, true)
				var w_pts := PackedVector2Array()
				w_pts.append(Vector2(card.position.x, card.end.y))
				for wx_i in range(14):
					var wx: float = card.position.x + float(wx_i) * (card.size.x / 13.0)
					var wy: float = card.end.y - 22.0 - sin(t * 3.4 + float(wx_i) * 0.75) * 10.0
					w_pts.append(Vector2(wx, wy))
				w_pts.append(Vector2(card.end.x, card.end.y))
				draw_colored_polygon(w_pts, Color(acc.r, acc.g, acc.b, 0.20))


	func _draw_corner_brackets(r: Rect2, col: Color, len_b: float) -> void:
		draw_line(r.position, r.position + Vector2(len_b, 0.0), col, 3.0)
		draw_line(r.position, r.position + Vector2(0.0, len_b), col, 3.0)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x - len_b, r.position.y), col, 3.0)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + len_b), col, 3.0)
		draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x + len_b, r.end.y), col, 3.0)
		draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - len_b), col, 3.0)
		draw_line(r.end, r.end - Vector2(len_b, 0.0), col, 3.0)
		draw_line(r.end, r.end - Vector2(0.0, len_b), col, 3.0)
