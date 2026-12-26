extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _check_string_glyphs(font_reg: Font, font_bold: Font, txt: String, context_tag: String, failures: Array[String]) -> void:
	for i in range(txt.length()):
		var cp: int = txt.unicode_at(i)
		if cp <= 32 or cp == 0x200F or cp == 0x200E or (cp >= 0x2066 and cp <= 0x2069):
			continue
		if not font_reg.has_char(cp):
			failures.append("REG missing U+%04X (%s) in %s" % [cp, txt.substr(i, 1), context_tag])
		if not font_bold.has_char(cp):
			failures.append("BOLD missing U+%04X (%s) in %s" % [cp, txt.substr(i, 1), context_tag])


func _run() -> void:
	await process_frame
	await process_frame
	var gs = get_root().get_node("/root/GameState")
	var roster_cls = load("res://scripts/FighterRoster.gd")
	var arc_data_cls = load("res://scripts/ArcadeData.gd")
	var f_reg: Font = load("res://assets/fonts/ui_regular.ttf") as Font
	var f_bold: Font = load("res://assets/fonts/ui_bold.ttf") as Font
	assert(f_reg != null and f_bold != null, "UI fonts must load cleanly")

	# 1. Font glyph check across ALL localized strings (en + he), FighterRoster, and ArcadeData
	var failures: Array[String] = []
	for lang in ["en", "he"]:
		var table: Dictionary = gs.STRINGS[lang]
		for k in table.keys():
			_check_string_glyphs(f_reg, f_bold, str(table[k]), "STRINGS[%s][%s]" % [lang, k], failures)
	var all_fighters: Array = []
	all_fighters.append_array(roster_cls.get_all())
	all_fighters.append(roster_cls.get_boss_kraken())
	for fdata in all_fighters:
		var cn: String = str(fdata.get("codename", ""))
		for k in ["name_he", "name_en", "role_he", "role_en", "bio_he", "bio_en", "quote_he", "quote_en", "super_name_he", "super_name_en"]:
			if fdata.has(k):
				_check_string_glyphs(f_reg, f_bold, str(fdata.get(k, "")), "Fighter(%s).%s" % [cn, k], failures)
		for k_arr in ["moves_he", "moves_en", "traits_he", "traits_en"]:
			for item in fdata.get(k_arr, []):
				_check_string_glyphs(f_reg, f_bold, str(item), "Fighter(%s).%s" % [cn, k_arr], failures)
		for ce in fdata.get("command_list", []):
			for ck in ["input_he", "input_en", "name_he", "name_en", "tag_he", "tag_en"]:
				_check_string_glyphs(f_reg, f_bold, str(ce.get(ck, "")), "Fighter(%s).cmd.%s" % [cn, ck], failures)
	for tip_id in [0, 1, 2, 3, 4, 5, 6, 7, 99]:
		var tip: Dictionary = arc_data_cls.get_matchup_tip(tip_id)
		_check_string_glyphs(f_reg, f_bold, str(tip.get("he", "")), "MatchupTip(%d).he" % tip_id, failures)
		_check_string_glyphs(f_reg, f_bold, str(tip.get("en", "")), "MatchupTip(%d).en" % tip_id, failures)
	for end_id in range(8):
		var ed: Dictionary = arc_data_cls.get_ending(end_id)
		for ek in ["title_he", "title_en", "story_he", "story_en"]:
			_check_string_glyphs(f_reg, f_bold, str(ed.get(ek, "")), "Ending(%d).%s" % [end_id, ek], failures)
	var intros_cls = load("res://scripts/BattleIntros.gd")
	for rel in arc_data_cls.get_all_relics():
		for k_rel in ["name_he", "name_en", "stat_short_he", "stat_short_en", "desc_he", "desc_en", "tag"]:
			_check_string_glyphs(f_reg, f_bold, str(rel.get(k_rel, "")), "Relic.%s" % k_rel, failures)
	for b_str in intros_cls.get_all_banter_strings():
		_check_string_glyphs(f_reg, f_bold, str(b_str), "BattleIntros.banter", failures)
	if not failures.is_empty():
		for msg in failures:
			push_error("GLYPH_ERR: " + msg)
		quit(2)
		return
	print("GLYPH_CHECK_OK: 0 missing glyphs in ui_regular & ui_bold across EN+HE+Roster+Relics")

	# 2. Verify MainMenu + live showcase fighters + 3-tab Guide + Records + Settings
	var menu_cls = load("res://scripts/MainMenu.gd")
	var menu = menu_cls.new()
	get_root().add_child(menu)
	await process_frame
	assert(menu._left_fighter != null and menu._right_fighter != null, "MainMenu live fighters missing")
	assert(menu._btn_mute != null, "MainMenu quick-mute missing")
	menu._process(0.016)
	menu._open_modal("guide")
	for tab_i in range(3):
		menu._guide_tab = tab_i
		menu._refresh_guide_tabs()
		menu._process(0.016)
	menu._open_modal("records")
	menu._process(0.016)
	menu._open_modal("settings")
	menu._process(0.016)
	menu._close_modal()
	menu.queue_free()
	await process_frame
	print("UI_MAINMENU_OK")

	# 3. Verify CharacterSelect (VS_AI + ARCADE + Random + Palettes + Tabbed Dossier)
	var cs_cls = load("res://scripts/CharacterSelect.gd")
	gs.game_mode = gs.GameMode.VS_AI
	var cs = cs_cls.new()
	get_root().add_child(cs)
	await process_frame
	assert(cs._p1_preview != null and cs._p2_preview != null, "CharacterSelect live previews missing")
	assert(cs.btn_random != null, "CharacterSelect Random button missing")
	cs._pick_random_for_active_slot()
	cs.p1_pal = 1
	cs._refresh_labels(true)
	cs._process(0.016)
	cs._open_dossier(cs.p1_id, cs.p1_pal)
	assert(cs._dossier_preview != null, "Dossier live preview missing")
	cs._set_dossier_tab(1)
	cs._dossier_preview.trigger_preview_pose("strike", 0.56)
	cs._process(0.016)
	cs._close_dossier()
	cs.queue_free()
	await process_frame

	gs.game_mode = gs.GameMode.ARCADE
	var cs_arc = cs_cls.new()
	get_root().add_child(cs_arc)
	await process_frame
	assert(not cs_arc._p2_preview.visible, "P2 preview should be hidden in Arcade mode")
	cs_arc.queue_free()
	await process_frame
	print("UI_CHARSELECT_OK")

	# 4. Verify ArcadeMapScreen across all 4 modes (MAP, DIALOGUE, RELIC, ENDING)
	var arc_cls = load("res://scripts/ArcadeMapScreen.gd")
	gs.start_arcade_run(0)
	var arc = arc_cls.new()
	get_root().add_child(arc)
	await process_frame
	arc._process(0.016)
	arc._switch_mode(arc_cls.Mode.DIALOGUE)
	arc._process(0.5)
	arc._advance_dialogue()
	arc._switch_mode(arc_cls.Mode.RELIC)
	arc._pick_relic(0)
	arc._switch_mode(arc_cls.Mode.ENDING)
	arc._process(0.4)
	arc.queue_free()
	await process_frame
	print("UI_ARCADEMAP_OK")

	# 4b. Verify OnlineLobby instantiates cleanly without errors
	var lobby_cls = load("res://scripts/OnlineLobby.gd")
	var lobby = lobby_cls.new()
	get_root().add_child(lobby)
	await process_frame
	lobby._process(0.016)
	lobby.queue_free()
	await process_frame
	print("UI_ONLINELOBBY_OK")

	# 5. Verify BattleArena Training Mode Micro-Tip + Pause Quick Audio & Move Cards
	var arena_cls = load("res://scripts/BattleArena.gd")
	gs.game_mode = gs.GameMode.TRAINING
	var arena = arena_cls.new()
	get_root().add_child(arena)
	await process_frame
	await process_frame
	assert(arena.hud._training_tip_card != null, "Training micro-tip card missing")
	arena.hud.set_paused_ui(true)
	assert(arena.hud._pause_sfx_btn != null and arena.hud._pause_mus_btn != null, "Pause audio buttons missing")
	arena.queue_free()
	await process_frame
	print("UI_BATTLEHUD_OK")

	# 6. Verify Mobile Touch Main Menu >= 80px logical height (~44px physical at 852x393)
	gs.touch_mode = gs.TouchMode.ON
	gs.onboarding_seen = false
	var mob_menu = menu_cls.new()
	get_root().add_child(mob_menu)
	await process_frame
	assert(mob_menu._btn_arcade.custom_minimum_size.y >= 82.0, "Mobile Arcade btn must be >= 82px logical")
	assert(mob_menu._btn_ai.custom_minimum_size.y >= 80.0, "Mobile AI btn must be >= 80px logical")
	assert(mob_menu._btn_train.custom_minimum_size.y >= 80.0, "Mobile Training btn must be >= 80px logical")
	mob_menu.queue_free()
	await process_frame
	gs.touch_mode = gs.TouchMode.OFF
	print("UI_MOBILE_TOUCH_GRID_OK")

	# 7. Verify 15s Interactive Tutorial 3-step progression (0 -> 1 -> 2 -> completed)
	var tm_cls = load("res://scripts/TrainingManager.gd")
	gs.tutorial_mode = true
	gs.game_mode = gs.GameMode.TRAINING
	var tut_ar = arena_cls.new()
	get_root().add_child(tut_ar)
	await process_frame
	await process_frame
	tut_ar.phase = tut_ar.Phase.FIGHTING
	tut_ar.p1.combo_hits = 2
	tm_cls.update_tutorial(tut_ar, 0.016)
	assert(tut_ar.tutorial_step_pause > 0.0, "Tutorial Step 0 must advance on 2-hit combo")
	tm_cls.update_tutorial(tut_ar, 0.80)
	assert(tut_ar.tutorial_step == 1, "Tutorial must enter Step 1")
	tut_ar.p1.state = tut_ar.p1.State.BLOCKSTUN
	tm_cls.update_tutorial(tut_ar, 0.016)
	tm_cls.update_tutorial(tut_ar, 0.80)
	assert(tut_ar.tutorial_step == 2, "Tutorial must enter Step 2")
	tut_ar.p1.arm_stance = tut_ar.p1.ArmStance.BARRAGE
	tm_cls.update_tutorial(tut_ar, 0.016)
	tm_cls.update_tutorial(tut_ar, 0.80)
	assert(tut_ar.tutorial_completed, "Tutorial must complete after Step 2")
	tut_ar.queue_free()
	await process_frame
	gs.tutorial_mode = false
	print("UI_TUTORIAL_15S_OK")
	print("ALL_UI_OVERHAUL_CHECKS_PASSED")
	quit(0)
