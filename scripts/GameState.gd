extends Node
## Global game state, bilingual localization (English / Hebrew RTL), safe-area layout helpers,
## persistent save data, touch-input bridging, and ergonomic 1P/2P/Gamepad input mapping.

signal safe_area_changed
signal achievement_unlocked(ach: Dictionary)
signal graphics_tier_changed(new_tier: int)

enum GameMode { VS_AI, VS_PLAYER, TRAINING, ARCADE, SURVIVAL, VS_ONLINE }
enum DummyMode { STAND, GUARD, AUTO_GUARD, JUMP }
enum AIDifficulty { EASY, MEDIUM, HARD }
enum StageId { CORAL_REEF, SUNKEN_TEMPLE, ABYSSAL_TRENCH, KRAKEN_THRONE, SUNKEN_GALLEON }
enum TouchMode { AUTO, ON, OFF }
enum MatchLength { QUICK, STANDARD, LONG }
enum GraphicsQuality { AUTO, HIGH, MEDIUM, LOW }

const SAVE_PATH: String = "user://octo_save.cfg"

var game_mode: int = GameMode.VS_AI
var training_dummy_mode: int = DummyMode.STAND
var training_show_hitboxes: bool = false
var ai_difficulty: int = AIDifficulty.MEDIUM
var p1_fighter_id: int = 0
var p2_fighter_id: int = 1
var p1_palette: int = 0
var p2_palette: int = 0
var stage_id: int = StageId.CORAL_REEF
var language: String = "en" # "he" or "en"
var sound_enabled: bool = true
var music_enabled: bool = true
var sound_volume: float = 0.85
var music_volume: float = 0.85
var match_length: int = MatchLength.STANDARD
var rounds_to_win: int = 2
var graphics_quality: int = GraphicsQuality.AUTO
var _detected_hw_tier: int = -1
var _runtime_auto_tier: int = -1
var _fps_low_streak: int = 0
var replay_playback_active: bool = false
var pending_replay_data: Dictionary = {}

# Full 8-Stage Single-Path Arcade Campaign State
var arcade_stage: int = 0 # 0..7 depths
var arcade_tree: Array[Dictionary] = []
var arcade_current_node: Dictionary = {}
var arcade_relics: Array[Dictionary] = []
var arcade_score: int = 0
var arcade_continues: int = 3
var arcade_continues_used: int = 0
var arcade_run_max_combo: int = 0
var arcade_run_parries: int = 0
var arcade_run_total_dmg: int = 0
var arcade_pending_relic: bool = false
var arcade_pending_ending: bool = false
var arcade_last_stage_gain: int = 0
var arcade_last_stage_combo: int = 0
var arcade_just_advanced: bool = false

# Persistent player records & unlocks
var arcade_wins: int = 0
var best_combo: int = 0
var win_streak: int = 0
var best_win_streak: int = 0
var golden_unlocked: bool = false
var unlocked_achievements: Array[String] = []
var abyssos_unlocked: bool = false
var neon_abyss_unlocked: bool = false
var coral_ghost_unlocked: bool = false
var arcade_cleared_ids: Array[int] = []
var arcade_best_rank: Dictionary = {}
var arcade_cleared_diffs: Dictionary = {}
var fighter_wins: Dictionary = {}
var arcade_skip_dialogues: bool = false
var onboarding_seen: bool = false
var tutorial_mode: bool = false
var arcade_high_score: int = 0
var survival_best_wave: int = 0

var ui_font: Font
var ui_font_bold: Font
var _tex_cache: Dictionary = {}
var _text_line_cache: Dictionary = {}
var _text_line_keys: Array[String] = []
var _draw_sb: StyleBoxFlat = null
var visual_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var tex_bubble: ImageTexture = null
var tex_sucker: ImageTexture = null
var tex_glow: ImageTexture = null
var tex_caustics: ImageTexture = null
var tex_ink_blot: ImageTexture = null
var tex_slash_arc: ImageTexture = null
var tex_shock_ring: Texture2D = null
var tex_lightning_bolt: Texture2D = null
var tex_water_plume: Texture2D = null
var tex_mist_puff: Texture2D = null
var tex_ink_puddle: Texture2D = null
var tex_floor_crack: Texture2D = null
var tex_spark_star: Texture2D = null
var tex_vortex_ring: Texture2D = null
var tex_boulder: Texture2D = null
var tex_earth_spire: Texture2D = null
var tex_rock_shard: Texture2D = null

# Mobile / Multi-Touch input state
var touch_mode: int = TouchMode.AUTO
var _touch_seen: bool = false
var touch_pressed: Dictionary = {}
var touch_just_pressed: Dictionary = {}

# Web Safe-Area & responsive UI inset state
var _web_safe_vw: float = 0.0
var _web_safe_vh: float = 0.0
var _web_safe_insets_css: Vector4 = Vector4.ZERO
var _safe_poll_accum: float = 0.0
var _debug_safe_insets_override: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)


const STRINGS: Dictionary = Localization.STRINGS


func _ready() -> void:
	# Keep Godot's internal Control coordinate system strictly LTR regardless of OS/browser locale
	# (e.g. Hebrew/Arabic iOS/Android). Octo Battle manages RTL explicitly via GameState.language,
	# apply_row_dir(), apply_font(), and draw_ui_text().
	TranslationServer.set_locale("en")
	visual_rng.randomize()
	load_save()
	sync_web_language()
	_setup_fonts()
	_setup_input_map()
	_build_baked_textures()
	if OS.has_feature("web"):
		refresh_web_safe_insets()


func _process(dt: float) -> void:
	if not OS.has_feature("web"):
		return
	_safe_poll_accum += dt
	if _safe_poll_accum >= 0.25:
		_safe_poll_accum = 0.0
		refresh_web_safe_insets()


func _exit_tree() -> void:
	_draw_sb = null
	_tex_cache.clear()
	_text_line_cache.clear()
	_text_line_keys.clear()
	VfxTextures.clear_all(self)
	UITheme.clear_static_cache()
	var ba_cls: Script = load("res://scripts/BattleArena.gd") as Script
	if ba_cls != null and ba_cls.has_method("clear_static_cache"):
		ba_cls.clear_static_cache()
	var pr_cls: Script = load("res://scripts/Projectile.gd") as Script
	if pr_cls != null and pr_cls.has_method("clear_static_cache"):
		pr_cls.clear_static_cache()
	var fr_cls: Script = load("res://scripts/FighterRoster.gd") as Script
	if fr_cls != null and fr_cls.has_method("clear_static_cache"):
		fr_cls.clear_static_cache()
	FighterRenderer.clear_static_cache()
	AchievementsData.clear_static_cache()


## Hermetic visual-only RNG helpers so VFX/stage randomness never perturbs deterministic combat replay state.
func vrandf() -> float:
	return visual_rng.randf()


func vrandf_range(from_val: float, to_val: float) -> float:
	return visual_rng.randf_range(from_val, to_val)


func vrandi_range(from_val: int, to_val: int) -> int:
	return visual_rng.randi_range(from_val, to_val)


func _build_baked_textures() -> void:
	VfxTextures.build_all(self)


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		var raw_lang: String = str(cfg.get_value("settings", "language", "en"))
		language = raw_lang if raw_lang in ["en", "he"] else "en"
		sound_enabled = bool(cfg.get_value("settings", "sound_enabled", true))
		music_enabled = bool(cfg.get_value("settings", "music_enabled", true))
		sound_volume = clampf(float(cfg.get_value("settings", "sound_volume", 0.85)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("settings", "music_volume", 0.85)), 0.0, 1.0)
		ai_difficulty = clampi(int(cfg.get_value("settings", "ai_difficulty", AIDifficulty.MEDIUM)), 0, 2)
		touch_mode = clampi(int(cfg.get_value("settings", "touch_mode", TouchMode.AUTO)), 0, 2)
		graphics_quality = clampi(int(cfg.get_value("settings", "graphics_quality", GraphicsQuality.AUTO)), 0, 3)
		match_length = clampi(int(cfg.get_value("settings", "match_length", MatchLength.STANDARD)), 0, 2)
		rounds_to_win = clampi(int(cfg.get_value("settings", "rounds_to_win", 2)), 2, 3)
		arcade_skip_dialogues = bool(cfg.get_value("settings", "arcade_skip_dialogues", false))
		onboarding_seen = bool(cfg.get_value("settings", "onboarding_seen", false))
		arcade_wins = maxi(0, int(cfg.get_value("records", "arcade_wins", 0)))
		best_combo = maxi(0, int(cfg.get_value("records", "best_combo", 0)))
		win_streak = maxi(0, int(cfg.get_value("records", "win_streak", 0)))
		best_win_streak = maxi(0, int(cfg.get_value("records", "best_win_streak", 0)))
		golden_unlocked = bool(cfg.get_value("records", "golden_unlocked", false))
		arcade_high_score = maxi(0, int(cfg.get_value("records", "arcade_high_score", 0)))
		survival_best_wave = maxi(0, int(cfg.get_value("records", "survival_best_wave", 0)))
		var raw_cleared: Variant = cfg.get_value("records", "arcade_cleared_ids", [])
		arcade_cleared_ids.clear()
		if raw_cleared is Array:
			for cid in raw_cleared:
				var id_i: int = int(cid)
				if id_i >= 0 and id_i < 9 and not (id_i in arcade_cleared_ids):
					arcade_cleared_ids.append(id_i)
		var raw_ranks: Variant = cfg.get_value("records", "arcade_best_rank", {})
		arcade_best_rank.clear()
		if raw_ranks is Dictionary:
			for rk_key in raw_ranks.keys():
				var id_s: String = str(int(str(rk_key)))
				var rk_val: String = str(raw_ranks[rk_key])
				if int(id_s) >= 0 and int(id_s) < 9 and rk_val in ArcadeData.RANK_ORDER:
					arcade_best_rank[id_s] = rk_val
		var raw_diffs: Variant = cfg.get_value("records", "arcade_cleared_diffs", {})
		arcade_cleared_diffs.clear()
		if raw_diffs is Dictionary:
			for df_key in raw_diffs.keys():
				var id_d: String = str(int(str(df_key)))
				var d_val: int = int(raw_diffs[df_key])
				if int(id_d) >= 0 and int(id_d) < 9 and d_val >= 0 and d_val <= 2:
					arcade_cleared_diffs[id_d] = d_val
		var raw_wins: Variant = cfg.get_value("records", "fighter_wins", {})
		fighter_wins.clear()
		if raw_wins is Dictionary:
			for w_key in raw_wins.keys():
				var id_w: String = str(int(str(w_key)))
				var w_val: int = maxi(0, int(raw_wins[w_key]))
				if int(id_w) >= 0 and int(id_w) < 9 and w_val > 0:
					fighter_wins[id_w] = w_val
		var raw_ach: Variant = cfg.get_value("achievements", "unlocked_ids", [])
		unlocked_achievements.clear()
		if raw_ach is Array:
			for a_id in raw_ach:
				var a_str: String = str(a_id)
				if not AchievementsData.get_by_id(a_str).is_empty() and not (a_str in unlocked_achievements):
					unlocked_achievements.append(a_str)
		abyssos_unlocked = bool(cfg.get_value("achievements", "abyssos_unlocked", false))
		neon_abyss_unlocked = bool(cfg.get_value("achievements", "neon_abyss_unlocked", false))
		coral_ghost_unlocked = bool(cfg.get_value("achievements", "coral_ghost_unlocked", false))
	_sync_progression_unlocks()
	apply_graphics_quality_to_web()


func _sync_progression_unlocks() -> void:
	if arcade_wins >= 1 or best_combo >= 8 or ("arcade_clear" in unlocked_achievements) or ("combo_8" in unlocked_achievements):
		golden_unlocked = true
	if unlocked_achievements.size() >= AchievementsData.NEON_ABYSS_REQ:
		neon_abyss_unlocked = true
	if unlocked_achievements.size() >= AchievementsData.CORAL_GHOST_REQ:
		coral_ghost_unlocked = true
	var has_hard_clear: bool = false
	for df_v in arcade_cleared_diffs.values():
		if int(df_v) >= 2:
			has_hard_clear = true
			break
	if has_hard_clear or arcade_cleared_ids.size() >= 3 or ("arcade_hard_clear" in unlocked_achievements):
		abyssos_unlocked = true


## Returns true if the specified achievement ID is currently unlocked.
func is_achievement_unlocked(ach_id: String) -> bool:
	return ach_id in unlocked_achievements


## Unlocks an achievement once, updates derived palette/Abyssos unlocks, saves, and emits achievement_unlocked.
func unlock_achievement(ach_id: String) -> bool:
	var ach_def: Dictionary = AchievementsData.get_by_id(ach_id)
	if ach_def.is_empty() or (ach_id in unlocked_achievements):
		return false
	var prev_gold: bool = golden_unlocked
	var prev_neon: bool = neon_abyss_unlocked
	var prev_ghost: bool = coral_ghost_unlocked
	var prev_abyssos: bool = abyssos_unlocked
	unlocked_achievements.append(ach_id)
	_sync_progression_unlocks()
	apply_graphics_quality_to_web()
	save_progress()
	var payload: Dictionary = ach_def.duplicate(true)
	var extra_en: String = ""
	var extra_he: String = ""
	if not prev_gold and golden_unlocked:
		extra_en = t("pal_name_2")
		extra_he = t("pal_name_2")
	elif not prev_neon and neon_abyss_unlocked:
		extra_en = t("pal_name_3")
		extra_he = t("pal_name_3")
	elif not prev_ghost and coral_ghost_unlocked:
		extra_en = t("pal_name_4")
		extra_he = t("pal_name_4")
	if not prev_abyssos and abyssos_unlocked:
		extra_en = "Abyssos"
		extra_he = "אביסוס"
	if extra_en != "":
		payload["reward_tag_en"] = extra_en
		payload["reward_tag_he"] = extra_he
	achievement_unlocked.emit(payload)
	return true


## Returns true if the given fighter roster index (0..8) is playable/unlocked.
func is_fighter_unlocked(fighter_id: int) -> bool:
	if fighter_id == 8:
		return abyssos_unlocked
	return fighter_id >= 0 and fighter_id < 8


## Returns true if the given palette index (0..4) is currently unlocked.
func is_palette_unlocked(pal_idx: int) -> bool:
	match pal_idx:
		0, 1:
			return true
		2:
			return golden_unlocked
		3:
			return neon_abyss_unlocked
		4:
			return coral_ghost_unlocked
		_:
			return false


## Returns the ordered list of currently unlocked palette indices in 0..4.
func get_unlocked_palettes() -> Array[int]:
	var out: Array[int] = [0, 1]
	if golden_unlocked:
		out.append(2)
	if neon_abyss_unlocked:
		out.append(3)
	if coral_ghost_unlocked:
		out.append(4)
	return out


## Persists current user settings, unlocks, and Arcade/combo records to SAVE_PATH.
func save_progress() -> void:
	_sync_progression_unlocks()
	apply_graphics_quality_to_web()
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "language", language)
	cfg.set_value("settings", "sound_enabled", sound_enabled)
	cfg.set_value("settings", "music_enabled", music_enabled)
	cfg.set_value("settings", "sound_volume", sound_volume)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "ai_difficulty", ai_difficulty)
	cfg.set_value("settings", "touch_mode", touch_mode)
	cfg.set_value("settings", "graphics_quality", graphics_quality)
	cfg.set_value("settings", "match_length", match_length)
	cfg.set_value("settings", "rounds_to_win", rounds_to_win)
	cfg.set_value("settings", "arcade_skip_dialogues", arcade_skip_dialogues)
	cfg.set_value("settings", "onboarding_seen", onboarding_seen)
	cfg.set_value("records", "arcade_wins", arcade_wins)
	cfg.set_value("records", "best_combo", best_combo)
	cfg.set_value("records", "win_streak", win_streak)
	cfg.set_value("records", "best_win_streak", best_win_streak)
	cfg.set_value("records", "golden_unlocked", golden_unlocked)
	cfg.set_value("records", "arcade_high_score", arcade_high_score)
	cfg.set_value("records", "survival_best_wave", survival_best_wave)
	cfg.set_value("records", "arcade_cleared_ids", arcade_cleared_ids)
	cfg.set_value("records", "arcade_best_rank", arcade_best_rank)
	cfg.set_value("records", "arcade_cleared_diffs", arcade_cleared_diffs)
	cfg.set_value("records", "fighter_wins", fighter_wins)
	cfg.set_value("achievements", "unlocked_ids", unlocked_achievements)
	cfg.set_value("achievements", "abyssos_unlocked", abyssos_unlocked)
	cfg.set_value("achievements", "neon_abyss_unlocked", neon_abyss_unlocked)
	cfg.set_value("achievements", "coral_ghost_unlocked", coral_ghost_unlocked)
	cfg.save(SAVE_PATH)


## Updates persistent best_combo and saves if hits exceeds the current record.
func record_combo(hits: int) -> void:
	if hits > best_combo:
		best_combo = hits
		save_progress()
	if hits >= 8:
		unlock_achievement("combo_8")
	if hits >= 12:
		unlock_achievement("combo_12")


## Increments win streak (and Arcade wins if applicable) and persists progress.
func record_win(is_arcade_clear: bool = false) -> void:
	win_streak += 1
	if win_streak > best_win_streak:
		best_win_streak = win_streak
	if is_arcade_clear:
		arcade_wins += 1
	save_progress()
	unlock_achievement("first_blood")
	if win_streak >= 5:
		unlock_achievement("streak_5")


## Resets the active win streak to zero and saves progress.
func record_loss() -> void:
	win_streak = 0
	save_progress()


## Increments win tally for a specific playable fighter ID (in-memory; persisted on save_progress).
func record_fighter_win(fighter_id: int) -> void:
	if fighter_id >= 0 and fighter_id < 9:
		var key: String = str(fighter_id)
		fighter_wins[key] = int(fighter_wins.get(key, 0)) + 1


## Records a completed Arcade run for fighter_id (rank, difficulty badge, high score, Champion Gold unlock) and saves.
func record_arcade_clear(fighter_id: int, rank: String, score: int) -> void:
	if not (fighter_id in arcade_cleared_ids):
		arcade_cleared_ids.append(fighter_id)
	var key: String = str(fighter_id)
	var prev_rank: String = str(arcade_best_rank.get(key, ""))
	var new_val: int = int(ArcadeData.RANK_ORDER.get(rank, 1))
	var old_val: int = int(ArcadeData.RANK_ORDER.get(prev_rank, 0))
	if new_val > old_val:
		arcade_best_rank[key] = rank
	var prev_diff: int = int(arcade_cleared_diffs.get(key, -1))
	if ai_difficulty > prev_diff:
		arcade_cleared_diffs[key] = clampi(ai_difficulty, 0, 2)
	record_fighter_win(fighter_id)
	if score > arcade_high_score:
		arcade_high_score = score
	arcade_wins += 1
	win_streak += 1
	if win_streak > best_win_streak:
		best_win_streak = win_streak
	golden_unlocked = true
	save_progress()
	unlock_achievement("first_blood")
	unlock_achievement("arcade_clear")
	if ai_difficulty == AIDifficulty.HARD or arcade_cleared_ids.size() >= 3:
		unlock_achievement("arcade_hard_clear")
	if rank == "S":
		unlock_achievement("arcade_s_rank")
	if win_streak >= 5:
		unlock_achievement("streak_5")


## Initializes a fresh 8-stage Arcade campaign run for fighter_id and resets run accumulators.
func start_arcade_run(fighter_id: int) -> void:
	p1_fighter_id = fighter_id
	arcade_stage = 0
	arcade_score = 0
	arcade_relics.clear()
	arcade_continues_used = 0
	arcade_run_max_combo = 0
	arcade_run_parries = 0
	arcade_run_total_dmg = 0
	arcade_pending_relic = false
	arcade_pending_ending = false
	arcade_last_stage_gain = 0
	arcade_last_stage_combo = 0
	arcade_just_advanced = false
	var tune: Dictionary = ArcadeData.get_difficulty_tuning(ai_difficulty, 0, false, false)
	arcade_continues = int(tune["continues"])
	arcade_tree = ArcadeData.generate_run_tree(fighter_id)
	if not arcade_tree.is_empty():
		arcade_current_node = arcade_tree[0]
	else:
		arcade_current_node = {}


func _setup_fonts() -> void:
	if ResourceLoader.exists("res://assets/fonts/ui_regular.ttf"):
		var f_reg: Resource = load("res://assets/fonts/ui_regular.ttf")
		if f_reg is Font:
			ui_font = f_reg
	if ui_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma", "DejaVu Sans", "Noto Sans Hebrew"])
		sf.font_weight = 500
		ui_font = sf

	if ResourceLoader.exists("res://assets/fonts/ui_bold.ttf"):
		var f_b: Resource = load("res://assets/fonts/ui_bold.ttf")
		if f_b is Font:
			ui_font_bold = f_b
	if ui_font_bold == null:
		var sfb := SystemFont.new()
		sfb.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma", "DejaVu Sans", "Noto Sans Hebrew"])
		sfb.font_weight = 800
		ui_font_bold = sfb


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch_seen = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		toggle_fullscreen()


var _is_android_web_cached: int = -1


## Returns true when running in a Web browser on Android (cached once at startup).
func is_android_web() -> bool:
	if not OS.has_feature("web"):
		return false
	if _is_android_web_cached == -1:
		_is_android_web_cached = 1 if bool(JavaScriptBridge.eval("!!window.octoIsAndroid")) else 0
	return _is_android_web_cached == 1


func _ensure_hw_tier() -> void:
	if _detected_hw_tier != -1:
		return
	if OS.has_feature("web"):
		var raw_t: int = int(JavaScriptBridge.eval("typeof window.octoHwTier === 'number' ? window.octoHwTier : 2"))
		_detected_hw_tier = clampi(raw_t, 0, 2)
	else:
		_detected_hw_tier = 2
	if _runtime_auto_tier == -1:
		_runtime_auto_tier = _detected_hw_tier


## Returns the active hardware graphics tier (0 = Low/Fast, 1 = Medium/Balanced, 2 = High).
func get_effective_graphics_tier() -> int:
	_ensure_hw_tier()
	match graphics_quality:
		GraphicsQuality.HIGH:
			return 2
		GraphicsQuality.MEDIUM:
			return 1
		GraphicsQuality.LOW:
			return 0
		_:
			return clampi(_runtime_auto_tier, 0, 2)


## Returns true when running at Medium or Low graphics tier (skips heavy shaders/screen copies).
func is_low_gpu() -> bool:
	return get_effective_graphics_tier() <= 1


## Returns true when running at the lowest Fast graphics tier.
func is_ultra_low_gpu() -> bool:
	return get_effective_graphics_tier() == 0


## Updates the user's graphics preference (AUTO/HIGH/MEDIUM/LOW), saves it, and notifies active renderers.
func set_graphics_quality(mode: int) -> void:
	_ensure_hw_tier()
	graphics_quality = clampi(mode, 0, 3)
	_fps_low_streak = 0
	if graphics_quality == GraphicsQuality.AUTO:
		_runtime_auto_tier = _detected_hw_tier
	apply_graphics_quality_to_web()
	save_progress()
	graphics_tier_changed.emit(get_effective_graphics_tier())


## Pushes the effective graphics tier to the Web shell so canvas DPR updates immediately.
func apply_graphics_quality_to_web() -> void:
	if not OS.has_feature("web"):
		return
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if win != null and win.octoSetQualityTier != null:
		win.octoSetQualityTier(get_effective_graphics_tier())


## Observes live combat FPS in AUTO mode and steps down one graphics tier after 3 sustained slow samples.
func report_runtime_fps_sample(fps: float) -> void:
	if graphics_quality != GraphicsQuality.AUTO:
		return
	if DisplayServer.get_name() == "headless":
		return
	_ensure_hw_tier()
	if _runtime_auto_tier <= 0:
		return
	if fps > 1.0 and fps < 46.0:
		_fps_low_streak += 1
		if _fps_low_streak >= 3:
			_runtime_auto_tier = maxi(0, _runtime_auto_tier - 1)
			_fps_low_streak = 0
			apply_graphics_quality_to_web()
			graphics_tier_changed.emit(_runtime_auto_tier)
	elif fps >= 50.0:
		_fps_low_streak = 0


## Returns true when virtual touch controls should be shown and polled for Player 1.
func is_touch_active() -> bool:
	if touch_mode == TouchMode.ON:
		return true
	if touch_mode == TouchMode.OFF:
		return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or _touch_seen


## Updates virtual touch held/just-pressed flags for an action suffix (called by TouchControls).
func set_touch_action(suffix: String, is_down: bool) -> void:
	if is_down and not bool(touch_pressed.get(suffix, false)):
		touch_just_pressed[suffix] = true
	touch_pressed[suffix] = is_down


## Clears single-frame virtual touch presses after BattleArena latches them.
func consume_touch_just_pressed() -> void:
	touch_just_pressed.clear()


func clear_touch_actions() -> void:
	touch_pressed.clear()
	touch_just_pressed.clear()


func get_match_hp_mult() -> float:
	match match_length:
		MatchLength.QUICK:
			return 0.80
		MatchLength.LONG:
			return 1.25
		_:
			return 1.00


func get_effective_rounds_to_win() -> int:
	if game_mode == GameMode.ARCADE:
		return 2
	return clampi(rounds_to_win, 2, 3)


func toggle_fullscreen() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.octoToggleFullscreen && window.octoToggleFullscreen()")
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func get_viewport_offset(vp_size: Vector2) -> Vector2:
	return Vector2(maxf(0.0, (vp_size.x - 1280.0) * 0.5), maxf(0.0, (vp_size.y - 720.0) * 0.5))


func refresh_web_safe_insets() -> void:
	if not OS.has_feature("web"):
		return
	var raw: String = str(JavaScriptBridge.eval("window.octoSafeInsetsStr || ''"))
	if raw == "":
		return
	var parts: PackedStringArray = raw.split(",")
	if parts.size() < 6:
		return
	var vw: float = float(parts[0])
	var vh: float = float(parts[1])
	if vw <= 0.0 or vh <= 0.0:
		return
	var css_vec := Vector4(float(parts[2]), float(parts[3]), float(parts[4]), float(parts[5]))
	if not is_equal_approx(vw, _web_safe_vw) or not is_equal_approx(vh, _web_safe_vh) or not css_vec.is_equal_approx(_web_safe_insets_css):
		_web_safe_vw = vw
		_web_safe_vh = vh
		_web_safe_insets_css = css_vec
		safe_area_changed.emit()


## Computes device safe-area insets (notches/browser bars) scaled into current viewport coordinates.
func get_safe_insets(vp: Vector2) -> Vector4:
	var ins := Vector4.ZERO
	if _debug_safe_insets_override.x >= 0.0:
		ins = _debug_safe_insets_override
	elif OS.has_feature("web"):
		if _web_safe_vw <= 0.0:
			refresh_web_safe_insets()
		if _web_safe_vw > 0.0 and _web_safe_vh > 0.0 and vp.x > 0.0 and vp.y > 0.0:
			var sx: float = vp.x / _web_safe_vw
			var sy: float = vp.y / _web_safe_vh
			ins = Vector4(
				_web_safe_insets_css.x * sx,
				_web_safe_insets_css.y * sy,
				_web_safe_insets_css.z * sx,
				_web_safe_insets_css.w * sy
			)
	return Vector4(
		clampf(ins.x, 0.0, vp.x * 0.22),
		clampf(ins.y, 0.0, vp.y * 0.18),
		clampf(ins.z, 0.0, vp.x * 0.22),
		clampf(ins.w, 0.0, vp.y * 0.22)
	)


## Computes centered 1280x720 menu transform metrics ("pos", "scale", "safe_rect", "insets") inside safe bounds.
func get_ui_layout(vp: Vector2) -> Dictionary:
	var use_vp: Vector2 = vp if (vp.x >= 100.0 and vp.y >= 100.0) else Vector2(1280.0, 720.0)
	var insets: Vector4 = get_safe_insets(use_vp)
	var safe_w: float = maxf(320.0, use_vp.x - insets.x - insets.z)
	var safe_h: float = maxf(240.0, use_vp.y - insets.y - insets.w)
	var safe_rect := Rect2(insets.x, insets.y, safe_w, safe_h)
	var ui_scale: float = clampf(minf(1.0, minf(safe_w / 1280.0, safe_h / 720.0)), 0.5, 1.0)
	var pos := Vector2(insets.x + (safe_w - 1280.0 * ui_scale) * 0.5, insets.y + (safe_h - 720.0 * ui_scale) * 0.5)
	return {"pos": pos, "scale": ui_scale, "safe_rect": safe_rect, "insets": insets}


func get_cover_bg_rect(vp_size: Vector2, origin_offset: Vector2, tex: Texture2D, zoom: float = 1.0) -> Rect2:
	var full_w: float = maxf(vp_size.x, 1280.0)
	var full_h: float = maxf(vp_size.y, 720.0)
	var tex_aspect: float = 16.0 / 9.0
	if tex != null and tex.get_height() > 0:
		tex_aspect = float(tex.get_width()) / float(tex.get_height())
	var draw_w: float = full_w
	var draw_h: float = full_w / tex_aspect
	if draw_h < full_h:
		draw_h = full_h
		draw_w = full_h * tex_aspect
	draw_w *= zoom
	draw_h *= zoom
	var center := Vector2(full_w * 0.5 - origin_offset.x, full_h * 0.5 - origin_offset.y)
	return Rect2(center.x - draw_w * 0.5, center.y - draw_h * 0.5, draw_w, draw_h)


func sync_web_language() -> void:
	if OS.has_feature("web"):
		var safe_lang: String = "he" if language == "he" else "en"
		var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
		if win != null and win.octoSetLang != null:
			win.octoSetLang(safe_lang)


## Updates the visually hidden ARIA live region on Web exports for screen-reader screen announcements.
func announce_web_screen(msg: String) -> void:
	if OS.has_feature("web"):
		var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
		if win != null and win.octoAnnounce != null:
			win.octoAnnounce(msg.replace("\r", " ").replace("\n", " "))


## Hides the mobile PWA/fullscreen banner during active battles so it never overlaps touch controls.
func set_web_battle_active(active: bool) -> void:
	if OS.has_feature("web"):
		var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
		if win != null and win.octoSetBattleActive != null:
			win.octoSetBattleActive(active)


## Looks up the localized string for key in the active language, falling back to key if missing.
func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(language, STRINGS["en"])
	return str(table.get(key, key))


## Returns true when the active language ("he") uses right-to-left layout and text direction.
func is_rtl() -> bool:
	return language == "he"


func text_dir() -> TextServer.Direction:
	return TextServer.DIRECTION_RTL if is_rtl() else TextServer.DIRECTION_LTR


func apply_font(ctrl: Control, size: int = 18, bold: bool = false, force_dir: int = -1) -> void:
	ctrl.add_theme_font_override("font", ui_font_bold if bold else ui_font)
	ctrl.add_theme_font_size_override("font_size", size)
	var dir_val: Control.TextDirection = Control.TEXT_DIRECTION_RTL if is_rtl() else Control.TEXT_DIRECTION_LTR
	if force_dir >= 0:
		dir_val = force_dir as Control.TextDirection
	if ctrl is Label:
		(ctrl as Label).text_direction = dir_val
	elif ctrl is Button:
		(ctrl as Button).text_direction = dir_val


func apply_body_align(lbl: Label) -> void:
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	lbl.text_direction = Control.TEXT_DIRECTION_RTL if is_rtl() else Control.TEXT_DIRECTION_LTR


func apply_row_dir(box: Control) -> void:
	box.layout_direction = Control.LAYOUT_DIRECTION_RTL if is_rtl() else Control.LAYOUT_DIRECTION_LTR


## Draws a cached TextLine onto canvas with proper RTL/LTR BiDi shaping and optional drop shadow.
func draw_ui_text(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	alignment: HorizontalAlignment,
	width: float,
	font_size: int,
	modulate: Color,
	dir_override: int = -1
) -> void:
	if font == null or text == "":
		return
	var d: TextServer.Direction = (dir_override as TextServer.Direction) if dir_override >= 0 else text_dir()
	var w_i: int = int(roundf(width))
	var key: String = "%d|%d|%d|%d|%d|%s" % [font.get_instance_id(), font_size, int(d), int(alignment), w_i, text]
	var tl: TextLine = _text_line_cache.get(key, null) as TextLine
	if tl == null:
		if _text_line_cache.size() >= 240:
			var evict_n: int = mini(40, _text_line_keys.size())
			for ei in range(evict_n):
				_text_line_cache.erase(_text_line_keys[ei])
			_text_line_keys = _text_line_keys.slice(evict_n)
		tl = TextLine.new()
		tl.direction = d
		tl.alignment = alignment
		tl.add_string(text, font, font_size)
		if width > 0.0:
			tl.width = width
		_text_line_cache[key] = tl
		_text_line_keys.append(key)
	tl.draw(canvas.get_canvas_item(), Vector2(pos.x, pos.y - tl.get_line_ascent()), modulate)


func draw_ui_multiline(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	alignment: HorizontalAlignment,
	width: float,
	font_size: int,
	max_lines: int,
	modulate: Color,
	dir_override: int = -1
) -> void:
	var d: TextServer.Direction = (dir_override as TextServer.Direction) if dir_override >= 0 else text_dir()
	canvas.draw_multiline_string(
		font,
		pos,
		text,
		alignment,
		width,
		font_size,
		max_lines,
		modulate,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND,
		TextServer.JUSTIFICATION_NONE,
		d
	)


func draw_vector_icon(canvas: CanvasItem, kind: String, c: Vector2, r: float, col: Color, aa: bool = true) -> void:
	UITheme.draw_vector_icon(canvas, kind, c, r, col, aa)


func draw_keycap_pill(canvas: CanvasItem, font: Font, pos: Vector2, key_txt: String, col: Color, font_size: int = 12, h: float = 20.0) -> float:
	return UITheme.draw_keycap_pill(canvas, font, pos, key_txt, col, font_size, h)


func draw_hint_strip(canvas: CanvasItem, f_bold: Font, f_reg: Font, center_x: float, y_top: float, items: Array, font_size: int = 12, max_w: float = 1200.0, with_backdrop: bool = false) -> void:
	UITheme.draw_hint_strip(canvas, self, f_bold, f_reg, center_x, y_top, items, font_size, is_rtl(), max_w, with_backdrop)


func draw_stat_row(canvas: CanvasItem, f_bold: Font, f_reg: Font, rect: Rect2, pairs: Array, font_size: int = 15) -> void:
	UITheme.draw_stat_row(canvas, self, f_bold, f_reg, rect, pairs, is_rtl(), font_size)


func make_keycap_badge(key_txt: String, col: Color, font_size: int = 11) -> PanelContainer:
	return UITheme.make_keycap_badge(self, key_txt, col, font_size)


func get_short_fighter_name(codename: String, is_he: bool) -> String:
	return Localization.get_short_fighter_name(codename, is_he)


func classify_move_card(move_text: String, idx: int, is_he: bool) -> Dictionary:
	return Localization.classify_move_card(move_text, idx, is_he)


func sample_cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, count: int) -> PackedVector2Array:
	return UITheme.sample_cubic_bezier(p0, p1, p2, p3, count)


func draw_flame_plume(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	base_w: float,
	sway: float,
	outer_col: Color,
	mid_col: Color,
	core_col: Color,
	horizontal_sway: bool = true
) -> void:
	UITheme.draw_flame_plume(canvas, base, tip, base_w, sway, outer_col, mid_col, core_col, horizontal_sway)


func draw_beveled_crystal(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	half_w: float,
	bright_col: Color,
	dark_col: Color,
	outline_col: Color,
	line_w: float = 1.5,
	aa: bool = true
) -> void:
	UITheme.draw_beveled_crystal(canvas, base, tip, half_w, bright_col, dark_col, outline_col, line_w, aa)


func draw_star_poly(canvas: CanvasItem, center: Vector2, outer_r: float, inner_r: float, num_pts: int, rot: float, col: Color) -> void:
	UITheme.draw_star_poly(canvas, center, outer_r, inner_r, num_pts, rot, col)


func make_ocean_panel_style(
	border_col: Color = Color("#38bdf8"),
	radius: int = 20,
	margin: int = 24,
	bg_col: Color = Color(0.024, 0.082, 0.172, 0.90)
) -> StyleBoxFlat:
	return UITheme.make_ocean_panel_style(border_col, radius, margin, bg_col)


func make_ocean_btn_style(
	accent_col: Color,
	state: String = "normal",
	radius: int = 12,
	is_primary: bool = false,
	pad_h: int = 12,
	pad_v: int = 8
) -> StyleBoxFlat:
	return UITheme.make_ocean_btn_style(accent_col, state, radius, is_primary, pad_h, pad_v, is_rtl())


func style_ocean_slider(sl: HSlider, fill_col: Color = Color("#38bdf8")) -> void:
	UITheme.style_ocean_slider(sl, fill_col)


func style_ocean_button(
	btn: Button,
	accent_col: Color,
	radius: int = 12,
	is_primary: bool = false,
	text_col: Color = Color("#f0f9ff"),
	pad_h: int = 12,
	pad_v: int = 8
) -> void:
	UITheme.style_ocean_button(btn, accent_col, radius, is_primary, text_col, pad_h, pad_v, is_rtl())


func make_focus_style(col: Color, radius: int = 12) -> StyleBoxFlat:
	return UITheme.make_focus_style(col, radius)


func draw_ocean_card(
	canvas: CanvasItem,
	rect: Rect2,
	bg: Color,
	border: Color,
	radius: int = 14,
	border_w: int = 2,
	shadow_sz: int = 10
) -> void:
	UITheme.draw_ocean_card(canvas, rect, bg, border, radius, border_w, shadow_sz)


func draw_ocean_atmosphere(
	canvas: CanvasItem,
	sz: Vector2,
	t: float,
	ray_tint: Color = Color(0.32, 0.86, 1.0, 0.05),
	mote_tint: Color = Color(0.62, 0.96, 1.0, 0.42)
) -> void:
	UITheme.draw_ocean_atmosphere(canvas, self, sz, t, ray_tint, mote_tint)


## Evicts heavy battle/stage/portrait textures and idle audio streams on Web to prevent iOS Safari Jetsam OOM.
func purge_battle_caches_for_web() -> void:
	if not OS.has_feature("web"):
		return
	var drop_keys: Array[String] = []
	for key in _tex_cache.keys():
		var k: String = str(key)
		if k.contains("/bg_") or k.contains("/props/") or k.contains("/stages/") or k.contains("/portrait_"):
			drop_keys.append(k)
	for dk in drop_keys:
		_tex_cache.erase(dk)
	FighterRenderer.clear_static_cache()
	SfxPlayer.purge_web_transient_audio()


func load_texture(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is Texture2D:
			tex = loaded
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.new()
			if img.load(abs_path) == OK:
				tex = ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


## Populates InputMap with 1P solo, 1P/2P split-keyboard, gamepad, pause, and UI navigation bindings.


func _setup_input_map() -> void:
	InputConfig.setup_input_map()


func is_player_action_pressed(player_idx: int, suffix: String) -> bool:
	return InputConfig.is_player_action_pressed(self, player_idx, suffix)


func is_player_action_just_pressed(player_idx: int, suffix: String) -> bool:
	return InputConfig.is_player_action_just_pressed(self, player_idx, suffix)
