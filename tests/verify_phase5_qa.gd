extends SceneTree

var _failed: bool = false

func _init() -> void:
	call_deferred("_run")

func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true

func _run() -> void:
	await process_frame
	var gs = root.get_node("/root/GameState")
	var loc_cls = load("res://scripts/Localization.gd")
	var roster_cls = load("res://scripts/FighterRoster.gd")
	var cs_cls = load("res://scripts/CharacterSelect.gd")
	var mm_cls = load("res://scripts/MainMenu.gd")
	var hud_cls = load("res://scripts/BattleHUD.gd")
	var tc_cls = load("res://scripts/TouchControls.gd")
	var nm = root.get_node("/root/NetManager")

	# 1. Abyssos Lock across ALL input channels (mouse, P1/P2 arrows, Online Host/Guest arrows, _confirm_start)
	var prev_abyssos: bool = gs.abyssos_unlocked
	gs.abyssos_unlocked = false
	_chk(not gs.is_fighter_unlocked(8), "Abyssos (id=8) must be locked when abyssos_unlocked is false")

	# Offline VS_AI
	gs.game_mode = gs.GameMode.VS_AI
	var cs = cs_cls.new()
	root.add_child(cs)
	await process_frame
	_chk(cs._step_unlocked_fighter(7, 1) == 0, "Step +1 from id=7 must wrap to 0 and skip locked Abyssos")
	_chk(cs._step_unlocked_fighter(0, -1) == 7, "Step -1 from id=0 must wrap to 7 and skip locked Abyssos")
	cs.p1_id = 8
	cs._confirm_start()
	_chk(cs._lock_hint_text != "", "Offline _confirm_start must block locked Abyssos and display lock hint")
	cs.queue_free()
	await process_frame

	# Online Host (slot 0) & Guest (slot 1)
	gs.game_mode = gs.GameMode.VS_ONLINE
	nm.local_slot = 0
	var cs_h = cs_cls.new()
	root.add_child(cs_h)
	await process_frame
	cs_h.p1_id = 8
	cs_h._local_ready = false
	cs_h._confirm_start()
	_chk(not cs_h._local_ready and cs_h._lock_hint_text != "", "Online Host _confirm_start must block locked Abyssos")
	cs_h.queue_free()
	await process_frame

	nm.local_slot = 1
	var cs_g = cs_cls.new()
	root.add_child(cs_g)
	await process_frame
	cs_g.p2_id = 8
	cs_g._local_ready = false
	cs_g._confirm_start()
	_chk(not cs_g._local_ready and cs_g._lock_hint_text != "", "Online Guest _confirm_start must block locked Abyssos")
	cs_g.queue_free()
	await process_frame

	nm.local_slot = -1
	gs.abyssos_unlocked = prev_abyssos
	print("QA_ABYSSOS_LOCK_OK")

	# 2. UNTYPED_VARS == 0 across scripts/*.gd
	var untyped_hits: Array[String] = []
	var re_untyped := RegEx.new()
	re_untyped.compile("^\\s*(?:@export\\s+)?(?:static\\s+)?var\\s+[A-Za-z_][A-Za-z0-9_]*\\s*=(?!=)")
	var sdir := DirAccess.open("res://scripts")
	var script_count: int = 0
	if sdir != null:
		sdir.list_dir_begin()
		var fname: String = sdir.get_next()
		while fname != "":
			if fname.ends_with(".gd"):
				script_count += 1
				var f := FileAccess.open("res://scripts/" + fname, FileAccess.READ)
				if f != null:
					var ln_num: int = 0
					while not f.eof_reached():
						ln_num += 1
						var line: String = f.get_line()
						if re_untyped.search(line) != null:
							untyped_hits.append("%s:%d: %s" % [fname, ln_num, line.strip_edges()])
			fname = sdir.get_next()
		sdir.list_dir_end()
	for h in untyped_hits:
		printerr("UNTYPED_VAR: " + h)
	_chk(untyped_hits.is_empty(), "Expected UNTYPED_VARS=0 across %d scripts, found %d" % [script_count, untyped_hits.size()])
	print("QA_UNTYPED_VARS_OK scripts=%d untyped=%d" % [script_count, untyped_hits.size()])

	# 3. 100% EN/HE key parity in Localization.gd + Stance documentation
	var en_dict: Dictionary = loc_cls.STRINGS["en"]
	var he_dict: Dictionary = loc_cls.STRINGS["he"]
	var missing_in_he: Array[String] = []
	var missing_in_en: Array[String] = []
	for k in en_dict.keys():
		if not he_dict.has(k) or str(he_dict[k]).strip_edges() == "":
			missing_in_he.append(str(k))
	for k in he_dict.keys():
		if not en_dict.has(k) or str(en_dict[k]).strip_edges() == "":
			missing_in_en.append(str(k))
	_chk(missing_in_he.is_empty(), "Keys missing/empty in HE: %s" % str(missing_in_he))
	_chk(missing_in_en.is_empty(), "Keys missing/empty in EN: %s" % str(missing_in_en))
	_chk("Stance" in str(en_dict.get("onboard_bar", "")), "EN onboard_bar must document Stance")
	_chk("Stance" in str(en_dict.get("onboard_bar_touch", "")), "EN onboard_bar_touch must document Stance")
	_chk("עמידה" in str(he_dict.get("onboard_bar", "")), "HE onboard_bar must document Stance (עמידה)")
	_chk("עמידה" in str(he_dict.get("onboard_bar_touch", "")), "HE onboard_bar_touch must document Stance (עמידה)")
	print("QA_LOC_PARITY_OK keys=%d" % en_dict.size())

	# 4. Zero missing font glyphs across Localization + FighterRoster
	var font_en: Font = gs.ui_font
	var font_he: Font = gs.ui_font_bold
	var missing_glyphs: Dictionary = {}
	var _check_str = func(txt: String, fnt: Font, src: String) -> void:
		if fnt == null:
			return
		for i in range(txt.length()):
			var cp: int = txt.unicode_at(i)
			if cp <= 32 or cp in [0x200E, 0x200F, 0x2066, 0x2067, 0x2068, 0x2069, 0xFEFF]:
				continue
			if not fnt.has_char(cp):
				var key: String = "U+%04X (%s)" % [cp, src]
				if not missing_glyphs.has(key):
					missing_glyphs[key] = txt.substr(i, 1)
	for k in en_dict.keys():
		_check_str.call(str(en_dict[k]), font_en, "EN:" + str(k))
	for k in he_dict.keys():
		_check_str.call(str(he_dict[k]), font_he, "HE:" + str(k))
	for fid in range(9):
		var fd: Dictionary = roster_cls.get_by_id(fid)
		for field in ["name_en", "role_en", "desc_en", "quote_en", "bio_en", "super_name_en"]:
			_check_str.call(str(fd.get(field, "")), font_en, "F%d:%s" % [fid, field])
		for field_he in ["name_he", "role_he", "desc_he", "quote_he", "bio_he", "super_name_he"]:
			_check_str.call(str(fd.get(field_he, "")), font_he, "F%d:%s" % [fid, field_he])
	for mg in missing_glyphs.keys():
		printerr("MISSING_GLYPH: %s '%s'" % [mg, str(missing_glyphs[mg])])
	_chk(missing_glyphs.is_empty(), "Found %d missing font glyphs" % missing_glyphs.size())
	print("QA_FONT_GLYPHS_OK missing=%d" % missing_glyphs.size())

	# 5. Calibrated stat_bars sanity check
	var cloud_sb: Dictionary = roster_cls.get_by_id(3).get("stat_bars", {})
	var blaze_sb: Dictionary = roster_cls.get_by_id(6).get("stat_bars", {})
	var titan_sb: Dictionary = roster_cls.get_by_id(0).get("stat_bars", {})
	var spark_sb: Dictionary = roster_cls.get_by_id(1).get("stat_bars", {})
	_chk(int(cloud_sb.get("pwr", 0)) >= 7, "Cloud stat_bars.pwr must reflect high move damage (got %s)" % str(cloud_sb))
	_chk(int(blaze_sb.get("pwr", 99)) <= 7, "Blaze stat_bars.pwr must reflect actual damage (got %s)" % str(blaze_sb))
	_chk(int(titan_sb.get("hp", 0)) >= 9 and int(spark_sb.get("hp", 99)) <= 5, "HP stat_bars must reflect tank vs lightweight spread")
	print("QA_STAT_BARS_OK")

	# 6. Mobile >= 44 CSS px touch targets at 852x393 (1 logical px = 0.54583 CSS px -> need >= 80.61 logical px)
	var css_scale: float = 393.0 / 720.0
	var prev_tm: int = gs.touch_mode
	gs.touch_mode = gs.TouchMode.ON
	gs.game_mode = gs.GameMode.VS_AI

	var mm = mm_cls.new()
	root.add_child(mm)
	await process_frame
	var mm_lang_h: float = mm._btn_lang.size.y * css_scale
	var mm_rec_h: float = mm._btn_records.size.y * css_scale
	var mm_guide_h: float = mm._btn_guide.size.y * css_scale
	var mm_set_h: float = mm._btn_settings.size.y * css_scale
	_chk(mm_lang_h >= 44.0 and mm_rec_h >= 44.0 and mm_guide_h >= 44.0 and mm_set_h >= 44.0, "MainMenu touch top bar buttons must be >= 44 CSS px (got %.1f)" % minf(mm_lang_h, mm_rec_h))
	mm.queue_free()
	await process_frame

	var hud = hud_cls.new()
	root.add_child(hud)
	await process_frame
	var hud_menu_h: float = hud.pause_btn.size.y * css_scale
	_chk(hud_menu_h >= 44.0, "BattleHUD touch Menu button must be >= 44 CSS px (got %.1f)" % hud_menu_h)
	hud.queue_free()
	await process_frame

	var tc = tc_cls.new()
	root.add_child(tc)
	await process_frame
	tc._update_layout()
	var tc_map: Dictionary = {}
	for b_item in tc._buttons:
		tc_map[str(b_item.get("act", ""))] = float(b_item.get("r", 0.0))
	# Scale radius from default headless viewport (16:9 -> sc=0.909) to 852x393 (aspect 2.168 -> sc=0.94)
	var sc_ratio: float = 0.94 / maxf(float(tc._btn_scale), 0.1)
	for bname in ["light", "heavy", "special", "grapple", "dash", "stance", "block", "ink_act"]:
		_chk(tc_map.has(bname), "TouchControls must define '%s' button" % bname)
		var b_diam_css: float = float(tc_map.get(bname, 0.0)) * sc_ratio * 2.0 * css_scale
		_chk(b_diam_css >= 44.0, "TouchControls '%s' diameter must be >= 44 CSS px at 852x393 (got %.1f)" % [bname, b_diam_css])
	tc.queue_free()
	gs.touch_mode = prev_tm
	print("QA_MOBILE_44PX_OK")

	# 7. Export config checks (Web BGM lazy-loading & TURN ICE server support)
	var exp_f := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var exp_txt: String = exp_f.get_as_text() if exp_f != null else ""
	_chk("assets/music/*" in exp_txt, "export_presets.cfg must exclude assets/music/* for Web BGM lazy-loading")
	_chk("setIceServers" in exp_txt, "export_presets.cfg window.octoRtc must expose setIceServers for TURN support")
	print("QA_EXPORT_CONFIG_OK")

	if _failed:
		print("PHASE5_QA=FAIL")
		quit(1)
		return
	print("PHASE5_QA=PASS")
	quit(0)
