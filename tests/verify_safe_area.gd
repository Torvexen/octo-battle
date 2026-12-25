extends SceneTree

var _failed: bool = false

func _init() -> void:
	call_deferred("_run")

func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true

func _collect_visible_buttons(node: Node, out: Array[Button]) -> void:
	if node is Control:
		if not (node as Control).is_visible_in_tree():
			return
	if node is Button:
		out.append(node as Button)
	for ch in node.get_children():
		_collect_visible_buttons(ch, out)

func _assert_buttons_in_safe(root_node: Node, safe_r: Rect2, label: String) -> void:
	var btns: Array[Button] = []
	_collect_visible_buttons(root_node, btns)
	_chk(btns.size() > 0, label + ": expected at least 1 visible button")
	var tol := safe_r.grow(1.5)
	for b in btns:
		var gr: Rect2 = b.get_global_rect()
		if gr.size.x <= 0.0 or gr.size.y <= 0.0:
			continue
		var ok: bool = tol.encloses(gr)
		_chk(ok, "%s button '%s' rect %s outside safe_rect %s" % [label, b.text, str(gr), str(safe_r)])

func _run() -> void:
	await process_frame
	var gs = root.get_node_or_null("GameState")
	_chk(gs != null, "GameState autoload must exist")
	if _failed:
		quit(1)
		return

	# Check exact layout math first
	gs._debug_safe_insets_override = Vector4(0.0, 0.0, 0.0, 0.0)
	var l_desk: Dictionary = gs.get_ui_layout(Vector2(1280.0, 720.0))
	_chk(is_equal_approx(float(l_desk["scale"]), 1.0) and (l_desk["pos"] as Vector2).is_equal_approx(Vector2.ZERO), "Desktop 1280x720 must be scale=1, pos=0")

	var l_ipad: Dictionary = gs.get_ui_layout(Vector2(1280.0, 960.0))
	_chk(is_equal_approx(float(l_ipad["scale"]), 1.0) and (l_ipad["pos"] as Vector2).is_equal_approx(Vector2(0.0, 120.0)), "iPad 4:3 must be scale=1, pos=(0,120)")

	var l_15: Dictionary = gs.get_ui_layout(Vector2(1561.0, 720.0)) # w/ 0 insets first
	gs._debug_safe_insets_override = Vector4(108.0, 0.0, 108.0, 38.0)
	l_15 = gs.get_ui_layout(Vector2(1561.0, 720.0))
	_chk(float(l_15["scale"]) < 1.0 and float(l_15["scale"]) > 0.90, "iPhone 15 layout scale expected ~0.947, got %s" % str(l_15["scale"]))

	var profiles: Array = [
		{"name": "Desktop 1280x720", "vp": Vector2i(1280, 720), "insets": Vector4(0, 0, 0, 0)},
		{"name": "iPad 1280x960", "vp": Vector2i(1280, 960), "insets": Vector4(0, 0, 0, 0)},
		{"name": "iPhone 15 1561x720", "vp": Vector2i(1561, 720), "insets": Vector4(108, 0, 108, 38)},
		{"name": "iPhone 17 Pro 1565x720", "vp": Vector2i(1565, 720), "insets": Vector4(115, 18, 115, 48)},
		{"name": "iPhone 17 Pro Narrow 1360x720", "vp": Vector2i(1360, 720), "insets": Vector4(115, 24, 115, 64)},
		{"name": "iPhone 14 Safari+TabBar 2330x720", "vp": Vector2i(2330, 720), "insets": Vector4(130, 0, 130, 32)},
		{"name": "Android 20:9 1600x720", "vp": Vector2i(1600, 720), "insets": Vector4(64, 0, 28, 24)},
		{"name": "Android 19.5:9 1560x720", "vp": Vector2i(1560, 720), "insets": Vector4(56, 0, 24, 24)},
	]

	var menu_cls = load("res://scripts/MainMenu.gd")
	var cs_cls = load("res://scripts/CharacterSelect.gd")
	var arc_cls = load("res://scripts/ArcadeMapScreen.gd")
	var arena_cls = load("res://scripts/BattleArena.gd")

	for lang in ["en", "he"]:
		gs.language = lang
		for prof in profiles:
			var pname: String = "[%s] %s" % [lang, str(prof["name"])]
			var vp: Vector2i = prof["vp"]
			var ins: Vector4 = prof["insets"]
			root.size = vp
			gs._debug_safe_insets_override = ins
			gs.touch_mode = gs.TouchMode.ON if ins.x > 0.0 else gs.TouchMode.OFF
			var lay: Dictionary = gs.get_ui_layout(Vector2(vp))
			var safe_r: Rect2 = lay["safe_rect"]

			# 1. MainMenu + Settings + Records + Guide modals
			var menu = menu_cls.new()
			root.add_child(menu)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(menu, safe_r, pname + " MainMenu")
			if menu._menu_card != null:
				var mc_cx: float = menu._menu_card.get_global_rect().get_center().x
				var sr_cx: float = safe_r.get_center().x
				_chk(absf(mc_cx - sr_cx) <= 4.0, "%s MainMenu._menu_card center %.1f != safe_rect center %.1f" % [pname, mc_cx, sr_cx])
			for mname in ["settings", "records", "guide"]:
				menu._open_modal(mname)
				await process_frame
				await process_frame
				_assert_buttons_in_safe(menu, safe_r, pname + " MainMenu." + mname)
				menu._close_modal()
			menu.queue_free()
			await process_frame

			# 2. CharacterSelect (VS_AI, ARCADE, Dossier)
			gs.game_mode = gs.GameMode.VS_AI
			var cs = cs_cls.new()
			root.add_child(cs)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(cs, safe_r, pname + " CharSelect(VS_AI)")
			cs._open_dossier(0, 0)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(cs, safe_r, pname + " CharSelect.Dossier")
			cs.queue_free()
			await process_frame

			gs.game_mode = gs.GameMode.ARCADE
			var cs_arc = cs_cls.new()
			root.add_child(cs_arc)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(cs_arc, safe_r, pname + " CharSelect(ARCADE)")
			cs_arc.queue_free()
			await process_frame

			# 3. ArcadeMapScreen (Stage 0 0 blessings, Stage 3 2 blessings + dive stamp, DIALOGUE, RELIC, ENDING + confirm modal)
			gs.start_arcade_run(0)
			gs.arcade_stage = 0
			var arc = arc_cls.new()
			root.add_child(arc)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(arc, safe_r, pname + " ArcadeMap.Stage0")
			# Now Stage 3 with 2 blessings + active dive stamp
			var all_rel: Array[Dictionary] = ArcadeData.get_all_relics()
			gs.arcade_stage = 3
			gs.arcade_score = 5400
			gs.arcade_relics.clear()
			gs.arcade_relics.append(all_rel[0])
			gs.arcade_relics.append(all_rel[1])
			gs.arcade_last_stage_gain = 1850
			gs.arcade_last_stage_combo = 7
			gs.arcade_just_advanced = true
			for m_pair in [[arc_cls.Mode.MAP, "MAP_S3"], [arc_cls.Mode.DIALOGUE, "DIALOGUE"], [arc_cls.Mode.RELIC, "RELIC"], [arc_cls.Mode.ENDING, "ENDING"]]:
				arc._switch_mode(int(m_pair[0]))
				await process_frame
				await process_frame
				_assert_buttons_in_safe(arc, safe_r, pname + " ArcadeMap." + str(m_pair[1]))
			arc._switch_mode(arc_cls.Mode.MAP)
			arc._open_quit_confirm()
			await process_frame
			await process_frame
			_assert_buttons_in_safe(arc, safe_r, pname + " ArcadeMap.Confirm")
			arc.queue_free()
			await process_frame

			# 4. BattleHUD (Training toolbar + Pause + MatchOver + Confirm)
			gs.game_mode = gs.GameMode.TRAINING
			var arena = arena_cls.new()
			root.add_child(arena)
			await process_frame
			await process_frame
			var hud = arena.hud
			_chk(hud.hud_canvas.position.is_equal_approx(Vector2.ZERO), "%s BattleHUD.hud_canvas.position %s != ZERO" % [pname, str(hud.hud_canvas.position)])
			if ins.x > 0.0:
				var tc = hud.touch_controls
				_chk(tc != null and tc.visible, "%s TouchControls must be visible" % pname)
				_chk(tc.position.is_equal_approx(Vector2.ZERO), "%s TouchControls.position %s != ZERO" % [pname, str(tc.position)])
				_chk(tc.size.is_equal_approx(Vector2(vp)), "%s TouchControls.size %s != vp %s" % [pname, str(tc.size), str(vp)])
			_assert_buttons_in_safe(hud, safe_r, pname + " BattleHUD(Training)")
			# Check StageDiorama floor/godray span covers extreme camera pan & 4:3/ultra-wide viewports
			var dio = arena.stage.diorama
			if dio != null and dio.active and dio._floor_rect != null and dio._godrays_rect != null:
				dio.set_camera_pos(Vector2(510.0, 360.0))
				var half_vis: float = (float(vp.x) * 0.5) / 0.94
				_chk(dio._floor_rect.position.x <= 510.0 - half_vis + 2.0, "%s diorama floor left %.1f misses visible %.1f" % [pname, dio._floor_rect.position.x, 510.0 - half_vis])
				dio.set_camera_pos(Vector2(770.0, 360.0))
				_chk(dio._floor_rect.position.x + dio._floor_rect.size.x >= 770.0 + half_vis - 2.0, "%s diorama floor right %.1f misses visible %.1f" % [pname, dio._floor_rect.position.x + dio._floor_rect.size.x, 770.0 + half_vis])
				_chk(dio._godrays_rect.position.y <= -160.0, "%s diorama godrays top %.1f must cover 4:3" % [pname, dio._godrays_rect.position.y])
			# Check intro cinema overlay covers full viewport and restores HUD cleanly
			hud.set_intro_cinema(true, 1.0, "TITAN", "Test intro line.", Color("#38bdf8"), true)
			await process_frame
			_chk(hud._cinema_overlay != null and hud._cinema_overlay.visible, "%s cinema overlay must be visible" % pname)
			_chk(hud._cinema_overlay.size.is_equal_approx(Vector2(vp)), "%s cinema overlay size %s != vp %s" % [pname, str(hud._cinema_overlay.size), str(vp)])
			hud.set_intro_cinema(false, 0.0, "", "", Color.WHITE, false)
			_chk(is_equal_approx(hud.hud_root.modulate.a, 1.0), "%s HUD alpha must restore to 1.0 after intro" % pname)
			hud.set_paused_ui(true)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(hud, safe_r, pname + " BattleHUD.Pause")
			hud._open_quit_confirm(Callable())
			await process_frame
			await process_frame
			_assert_buttons_in_safe(hud, safe_r, pname + " BattleHUD.Confirm")
			hud.close_confirm()
			hud.set_paused_ui(false)
			hud.show_match_over("Titan", "Damage: 1200", false)
			await process_frame
			await process_frame
			_assert_buttons_in_safe(hud, safe_r, pname + " BattleHUD.MatchOver")
			arena.queue_free()
			await process_frame

	# Clean up
	gs.language = "en"
	gs._debug_safe_insets_override = Vector4(-1.0, -1.0, -1.0, -1.0)
	gs.touch_mode = gs.TouchMode.AUTO

	if _failed:
		quit(1)
		return
	print("VERIFY_SAFE_AREA_PASS")
	quit(0)
