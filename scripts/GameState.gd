extends Node
## Global game state, bilingual localization (English / Hebrew RTL), safe-area layout helpers,
## persistent save data, touch-input bridging, and ergonomic 1P/2P/Gamepad input mapping.

signal safe_area_changed

enum GameMode { VS_AI, VS_PLAYER, TRAINING, ARCADE }
enum DummyMode { STAND, GUARD, JUMP }
enum AIDifficulty { EASY, MEDIUM, HARD }
enum StageId { CORAL_REEF, SUNKEN_TEMPLE, ABYSSAL_TRENCH, KRAKEN_THRONE }
enum TouchMode { AUTO, ON, OFF }
enum MatchLength { QUICK, STANDARD, LONG }

const SAVE_PATH: String = "user://octo_save.cfg"

var game_mode: int = GameMode.VS_AI
var training_dummy_mode: int = DummyMode.STAND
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
var arcade_cleared_ids: Array[int] = []
var arcade_best_rank: Dictionary = {}
var arcade_cleared_diffs: Dictionary = {}
var fighter_wins: Dictionary = {}
var arcade_skip_dialogues: bool = false
var arcade_high_score: int = 0

var ui_font: Font
var ui_font_bold: Font
var _tex_cache: Dictionary = {}
var _text_line_cache: Dictionary = {}
var _text_line_keys: Array[String] = []
var _draw_sb: StyleBoxFlat = null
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

const STRINGS: Dictionary = {
	"he": {
		"title": "OCTO BATTLE",
		"subtitle": "קרב שמונה הזרועות",
		"play_ai": "קרב מהיר",
		"play_2p": "2 שחקנים",
		"play_training": "אימון",
		"play_arcade": "ארקייד",
		"lang_toggle": "English",
		"records_btn": "שיאים",
		"guide_btn": "מדריך",
		"settings_btn": "הגדרות",
		"settings_title": "הגדרות",
		"vol_music": "מוזיקה",
		"vol_sfx": "אפקטים",
		"vol_off": "כבוי",
		"records_title": "שיאים והישגים",
		"guide_tab_controls": "שליטה",
		"guide_tab_mechanics": "חוקי הקרב",
		"guide_tab_ink_arms": "דיו וזרועות",
		"guide_tab_defense_arena": "הגנה וזירות",
		"mastery_wins": "נצ'",
		"diff_badge_0": "קל",
		"diff_badge_1": "בינוני",
		"diff_badge_2": "קשה",
		"cleared_count_fmt": "הושלמו %d/8",
		"skip_dialogues_on": "דיאלוגים: דלג",
		"skip_dialogues_off": "דיאלוגים: הצג",
		"random_btn": "אקראי",
		"dossier_tab_profile": "פרופיל ונתונים",
		"dossier_tab_moves": "מהלכים וסופר",
		"dossier_pose_btn": "תנוחת קרב",
		"pal_cycle_short": "החלף צבע",
		"next_encounter": "הקרב הבא",
		"active_blessings": "ברכות פעילות",
		"no_blessings_yet": "טרם נאספו ברכות — ברכה ראשונה ממתינה אחרי שלב 2!",
		"depth_label": "עומק",
		"ending_build_title": "ברכות שליוו את הניצחון",
		"tap_blessing_hint": "לחץ או רחף על ברכה לצפייה בבונוס",
		"blessing_ahead": "ברכה אחרי הקרב!",
		"arcade_hazard_lbl": "סכנת זירה",
		"arcade_tactic_lbl": "מודיעין קרב",
		"arcade_trial_lbl": "אתגר מעמקים",
		"arcade_rival_lbl": "יריב מושבע",
		"arcade_gatekeeper_lbl": "שומר השער",
		"arcade_boss_lbl": "בוס סופי",
		"arcade_rank_est": "קצב",
		"arcade_stage_cleared_fmt": "שלב %d הושלם  •  +%d נק'  •  קומבו %d",
		"arcade_unknown_foe": "חבוי במעמקים",
		"arcade_next_up": "היריב הבא",
		"pause_moves_p1": "רשימת מהלכים",
		"pause_opponent": "סקירת יריב",
		"training_tip_title": "טיפים מהירים לאימון",
		"training_tip_1": "קלה -> חזקה -> מיוחד יוצרים קומבו בסיסי מהיר",
		"training_tip_2": "כפתור הדיו: לחץ ל-EX (25) או לביטול Surge (50) באמצע פגיעה",
		"training_tip_3": "תכונת הלוחם נטענת מפגיעות והתקפות מיוחדות",
		"dismiss_tip": "סגור",
		"high_score": "שיא ניקוד",
		"gold_status_on": "סקין זהב: פתוח!",
		"gold_status_off": "סקין זהב: סיים ארקייד או קומבו 8",
		"cleared_roster": "תמנונים שסיימו ארקייד",
		"sound_on": "אפקטים: פעיל",
		"sound_off": "אפקטים: מושתק",
		"music_on": "מוזיקה: פעילה",
		"music_off": "מוזיקה: כבויה",
		"pal_0": "קלאסי",
		"pal_1": "ניאון",
		"pal_2": "זהב אלופים",
		"pal_locked": "זהב (נעול)",
		"color_btn": "צבע",
		"p1_info_btn": "מידע שחקן 1",
		"p2_info_btn": "מידע יריב",
		"dossier_story": "סיפור רקע",
		"dossier_stats": "נתוני קרב ויכולות פסיביות",
		"dossier_moves": "מהלכים ויכולות מיוחדות",
		"dossier_super": "מתקפת סופר 8 זרועות",
		"dossier_close": "סגור [ESC / B]",
		"dossier_prev": "קודם ◄",
		"dossier_next": "► הבא",
		"click_info_hint": "לחץ לתיק לוחם ומהלכים",
		"arcade_banner": "מסע ארקייד",
		"boss_intro": "בוס סופי!",
		"boss_name": "אביסוס — הקראקן הקדמון",
		"boss_phase2": "שלב 2: זעם התהום!",
		"trait_kraken": "זעם התהום",
		"sub_boss_tag": "אחוז-תהום",
		"continue_btn": "המשך",
		"continues_left": "המשכים",
		"game_over_arcade": "נגמרו ההמשכים",
		"restart_arcade": "מסע חדש",
		"to_relics": "בחר ברכת מעמקים!",
		"to_ending": "לסיום ולאפילוג!",
		"map_title": "מסלול המעמקים — 8 שלבים עד כס הקראקן",
		"map_pick_path": "השלב הבא מוכן — לחץ על הכרטיס או Enter ליציאה לקרב!",
		"map_descend": "צא לקרב הבא!",
		"skip_dialogue": "דלג",
		"next_line": "המשך ◄",
		"relic_title": "ברכות המעמקים — בחר שדרוג למסע",
		"relic_sub": "הברכה נשמרת איתך עד סוף המסע",
		"rare_tag": "נדיר ♦",
		"ending_rank": "דירוג המסע",
		"ending_cleared": "המסע הושלם!",
		"back_menu": "תפריט ראשי",
		"next_stage": "לשלב הבא!",
		"arcade_champion": "אלוף הטורניר!",
		"gold_unlocked": "נפתח סקין זהב אלופים לכל התמנונים!",
		"rage_call": "זעם מעמקים!",
		"burn": "כווייה!",
		"burst_call": "פיצוץ חילוץ!",
		"burst_ready": "חילוץ",
		"taunt_call": "בוא הנה!",
		"trial_clear": "אתגר הושלם!",
		"trial_title": "אתגר קומבו",
		"next_trial": "אתגר [F3]",
		"stat_parries": "הדיפות",
		"trophies": "גביעים",
		"streak": "רצף",
		"score": "ניקוד",
		"diff_label": "רמת קושי:",
		"diff_easy": "קל",
		"diff_medium": "בינוני",
		"diff_hard": "קשה",
		"select_title": "בחירת לוחמי תמנון",
		"p1_label": "שחקן 1",
		"p2_label": "שחקן 2",
		"cpu_short": "מחשב",
		"dummy_label": "בובת אימון",
		"dummy_short": "בובה",
		"badge_cpu": "מחשב",
		"badge_dummy": "בובה",
		"vs_word": "נגד",
		"training_title": "מצב אימון",
		"dummy_stand": "בובה: עומדת",
		"dummy_guard": "בובה: חוסמת",
		"dummy_jump": "בובה: קופצת",
		"reset_pos": "איפוס מיקום [F2]",
		"cycle_dummy": "מצב בובה [F1]",
		"cycle_dummy_touch": "בובה",
		"reset_pos_touch": "איפוס",
		"next_trial_touch": "אתגר",
		"max_combo": "שיא קומבו",
		"last_hit": "מכה אחרונה",
		"ready": "מוכן!",
		"stage_label": "זירה:",
		"stage_0": "שונית האלמוגים",
		"stage_1": "מקדש אטלנטיס",
		"stage_2": "תהום המעמקים",
		"stage_3": "כס התהום",
		"start_fight": "התחל קרב!",
		"back": "חזרה",
		"stat_hp": "חיים",
		"stat_spd": "מהירות",
		"stat_pwr": "כוח",
		"stat_rch": "טווח",
		"round": "סיבוב",
		"fight": "הילחמו!",
		"ko": "נוקאאוט!",
		"perfect": "מושלם!",
		"time_over": "נגמר הזמן!",
		"draw": "תיקו!",
		"wins": "ניצח!",
		"match_winner": "אלוף הקרב:",
		"rematch": "קרב חוזר",
		"char_select": "בחירת לוחמים",
		"main_menu": "תפריט ראשי",
		"quit_arcade_btn": "יציאה לתפריט",
		"confirm_quit_title": "לצאת ממסע הארקייד?",
		"confirm_quit_body": "ההתקדמות, הניקוד והברכות במסע הנוכחי יאבדו.\nהאם אתה בטוח שברצונך לצאת?",
		"confirm_stay": "הישאר במסע",
		"confirm_leave": "צא ואפס מסע",
		"resume": "המשך קרב",
		"paused": "הפסקה ורשימת מהלכים",
		"moves_btn": "מהלכים [ESC]",
		"moves_btn_touch": "‖  תפריט",
		"ink_ready": "סופר 8 זרועות מוכן!",
		"ink_meter": "דיו",
		"arms_move": "תזוזה",
		"arms_free": "פנויות",
		"arms_atk": "התקפה",
		"hits": "מכות",
		"dmg": "נזק",
		"counter": "נגד!",
		"guard_break": "שבירת הגנה!",
		"armor": "שריון עוגן!",
		"super_call": "סופר 8 זרועות!",
		"venom": "ארס!",
		"inked": "ענן דיו!",
		"clash": "התנגשות זרועות!",
		"parry": "הדיפה מושלמת!",
		"wall_bounce": "קפיצת קיר!",
		"tech_break": "שחרור לפיתה!",
		"venom_burst": "פיצוץ ארס!",
		"bull_rush": "אייל ניגוח!",
		"decoy_boom": "מלכודת דיו!",
		"trait_titan": "כוח גאות",
		"trait_spark": "טעינת ברק",
		"trait_mirage": "הסוואת צל",
		"trait_cloud": "בועות לחץ",
		"trait_zephyr": "רוח גבית",
		"trait_terra": "קריסטלים",
		"trait_blaze": "חום געשי",
		"trait_aqua": "זרימת גאות",
		"call_crush": "ריסוק הגנה!",
		"call_overdrive": "הילוך ברק!",
		"call_ambush": "מארב צל!",
		"call_overpressure": "לחץ על!",
		"call_tailwind": "רוח גבית!",
		"call_crystal_reflect": "החזרת קריסטל!",
		"call_emerald_shatter": "ניפוץ אזמרגד!",
		"call_ex_inferno": "אינפרנו EX!",
		"call_tsunami_flow": "זרימת צונאמי!",
		"call_flow_evade": "חמיקת זרם!",
		"pad_connected": "בקר משחק מחובר:",
		"pad_none": "מקלדת מוכנה (ניתן לחבר בקר Xbox / PlayStation בכל רגע)",
		"pad_touch": "מצב מגע פעיל — ג'ויסטיק וכפתורי קרב יופיעו בקרב",
		"touch_auto": "מגע: אוטומטי",
		"touch_on": "מגע: פעיל",
		"touch_off": "מגע: כבוי",
		"fullscreen_btn": "מסך מלא [F11]",
		"fullscreen_btn_touch": "מסך מלא",
		"t_light": "קלה",
		"t_heavy": "חזקה",
		"t_special": "מיוחד",
		"t_grab": "לפיתה",
		"t_block": "הגנה",
		"t_super": "סופר",
		"t_dash": "סילון",
		"t_burst": "חילוץ",
		"match_length_label": "אורך קרב:",
		"pace_quick": "מהיר",
		"pace_standard": "רגיל",
		"pace_long": "ארוך",
		"rounds_bo3": "סיבובים: הטוב מ-3",
		"rounds_bo5": "סיבובים: הטוב מ-5",
		"wall_cling_call": "הצמדות קיר!",
		"entangled_call": "זרועות סבוכות!",
		"ink_veil_call": "מסך דיו!",
		"wall_crack_call": "קיר סדוק!",
		"wall_break_call": "שבירת קיר!",
		"momentum_tag": "מומנטום",
		"arms_locked": "סבוכות",
		"vent_lift_call": "סילון בועות!",
		"pillar_break_call": "ניפוץ עמוד!",
		"current_surge_call": "זרם מעמקים!",
		"crystal_burst_call": "פיצוץ קריסטל!",
		"overhead_call": "מכה עילית!",
		"low_call": "נמוכה!",
		"ink_surge_call": "זינוק דיו!",
		"ex_call": "EX מוכן!",
		"air_throw_call": "הטלה אווירית!",
		"overwhelm_call": "שטף 8 זרועות!",
		"t_ink_ex": "EX",
		"t_ink_surge": "זינוק",
		"t_ink_super": "סופר",
		"t_ink_burst": "חילוץ",
		"ink_syn_titan": "רעש דיו!",
		"ink_syn_spark": "שלולית ברק!",
		"ink_syn_mirage": "הבזק אשליה!",
		"ink_syn_cloud": "משב דיו!",
		"ink_syn_zephyr": "מערבולת רוח!",
		"ink_syn_terra": "קוץ אובסידיאן!",
		"ink_syn_blaze": "קיטור רותח!",
		"ink_syn_aqua": "זינוק גל!",
		"ink_syn_kraken": "ערפל תהום!",
		"pummel_call": "מכת יניקה!",
		"watch_replay": "צפה בהילוך חוזר",
		"watch_last_replay": "צפה בקרב האחרון",
		"replay_badge": "שידור חוזר",
		"replay_exit": "צא משידור חוזר",
		"replay_no_data": "אין שידור שמור עדיין",
		"close": "הבנתי, בואו נשחק!"
	},
	"en": {
		"title": "OCTO BATTLE",
		"subtitle": "8-Arm Underwater Fighter",
		"play_ai": "VS CPU",
		"play_2p": "2P LOCAL",
		"play_training": "TRAINING",
		"play_arcade": "ARCADE",
		"lang_toggle": "עברית",
		"records_btn": "Records",
		"guide_btn": "Guide",
		"settings_btn": "Settings",
		"settings_title": "SETTINGS",
		"vol_music": "Music",
		"vol_sfx": "SFX",
		"vol_off": "OFF",
		"records_title": "RECORDS & TROPHIES",
		"guide_tab_controls": "Controls",
		"guide_tab_mechanics": "Mechanics",
		"guide_tab_ink_arms": "Ink & 8-Arms",
		"guide_tab_defense_arena": "Defense & Arenas",
		"mastery_wins": "W",
		"diff_badge_0": "E",
		"diff_badge_1": "M",
		"diff_badge_2": "H",
		"cleared_count_fmt": "Cleared %d/8",
		"skip_dialogues_on": "Dialogues: Skip",
		"skip_dialogues_off": "Dialogues: On",
		"random_btn": "Random",
		"dossier_tab_profile": "Profile & Stats",
		"dossier_tab_moves": "Moves & Super",
		"dossier_pose_btn": "Action Pose",
		"pal_cycle_short": "Palette",
		"next_encounter": "NEXT ENCOUNTER",
		"active_blessings": "Active Blessings",
		"no_blessings_yet": "No blessings yet — your first draft unlocks after Stage 2!",
		"depth_label": "Depth",
		"ending_build_title": "WINNING BUILD BLESSINGS",
		"tap_blessing_hint": "Hover or tap a blessing icon for details",
		"blessing_ahead": "Blessing Draft After Stage!",
		"arcade_hazard_lbl": "ARENA HAZARD",
		"arcade_tactic_lbl": "MATCHUP INTEL",
		"arcade_trial_lbl": "ABYSSAL TRIAL",
		"arcade_rival_lbl": "DESTINED RIVAL",
		"arcade_gatekeeper_lbl": "GATEKEEPER",
		"arcade_boss_lbl": "FINAL BOSS",
		"arcade_rank_est": "PACE",
		"arcade_stage_cleared_fmt": "STAGE %d CLEARED  •  +%d PTS  •  COMBO %d",
		"arcade_unknown_foe": "Lurking in the Abyss",
		"arcade_next_up": "UP NEXT",
		"pause_moves_p1": "ACTIVE MOVE LIST",
		"pause_opponent": "OPPONENT INTEL",
		"training_tip_title": "TRAINING QUICK TIPS",
		"training_tip_1": "Chain Light -> Heavy -> Special for a crisp starter combo",
		"training_tip_2": "Smart INK primes EX (25) or cancels hits with Surge (50)",
		"training_tip_3": "Watch your unique Trait gauge beneath your Ink meter",
		"dismiss_tip": "Hide",
		"high_score": "Best Score",
		"gold_status_on": "Champion Gold: Unlocked!",
		"gold_status_off": "Champion Gold: Clear Arcade or 8-Hit Combo",
		"cleared_roster": "ARCADE CLEARS",
		"sound_on": "SFX: ON",
		"sound_off": "SFX: OFF",
		"music_on": "Music: ON",
		"music_off": "Music: OFF",
		"pal_0": "Classic",
		"pal_1": "Neon",
		"pal_2": "Champion Gold",
		"pal_locked": "Gold (Locked)",
		"color_btn": "Color",
		"p1_info_btn": "P1 Info",
		"p2_info_btn": "P2 Info",
		"dossier_story": "BACKSTORY",
		"dossier_stats": "COMBAT STATS & TRAITS",
		"dossier_moves": "SPECIAL MOVES & ABILITIES",
		"dossier_super": "8-ARM SUPER MOVE",
		"dossier_close": "Close [ESC / B]",
		"dossier_prev": "◄ Prev",
		"dossier_next": "Next ►",
		"click_info_hint": "Click for Fighter Dossier",
		"arcade_banner": "ARCADE QUEST",
		"boss_intro": "FINAL BOSS!",
		"boss_name": "ABYSSOS — PRIMORDIAL KRAKEN",
		"boss_phase2": "PHASE 2: PRIMORDIAL WRATH!",
		"trait_kraken": "ABYSSAL WRATH",
		"sub_boss_tag": "ABYSS-TOUCHED",
		"continue_btn": "Continue",
		"continues_left": "Continues",
		"game_over_arcade": "OUT OF CONTINUES",
		"restart_arcade": "New Run",
		"to_relics": "Claim Blessing!",
		"to_ending": "View Ending!",
		"map_title": "ABYSSAL GAUNTLET — 8 STAGES TO THE THRONE",
		"map_pick_path": "Next stage ready — click the active card or press Enter to fight!",
		"map_descend": "Start Next Battle!",
		"skip_dialogue": "Skip",
		"next_line": "Next ►",
		"relic_title": "ABYSSAL BLESSINGS — CHOOSE ONE UPGRADE",
		"relic_sub": "Your blessing remains active for the entire campaign",
		"rare_tag": "RARE ♦",
		"ending_rank": "CAMPAIGN RANK",
		"ending_cleared": "CAMPAIGN COMPLETE!",
		"back_menu": "Main Menu",
		"next_stage": "Next Stage!",
		"arcade_champion": "ARCADE CHAMPION!",
		"gold_unlocked": "Champion Gold Skins Unlocked!",
		"rage_call": "ABYSSAL RAGE!",
		"burn": "BURN!",
		"burst_call": "INK BURST!",
		"burst_ready": "BURST",
		"taunt_call": "BRING IT!",
		"trial_clear": "TRIAL CLEAR!",
		"trial_title": "COMBO TRIAL",
		"next_trial": "Trial [F3]",
		"stat_parries": "Parries",
		"trophies": "Trophies",
		"streak": "Streak",
		"score": "Score",
		"diff_label": "CPU Difficulty:",
		"diff_easy": "Easy",
		"diff_medium": "Medium",
		"diff_hard": "Hard",
		"select_title": "CHOOSE YOUR OCTOPUS",
		"p1_label": "PLAYER 1",
		"p2_label": "PLAYER 2",
		"cpu_short": "CPU",
		"dummy_label": "TRAINING DUMMY",
		"dummy_short": "Dummy",
		"badge_cpu": "CPU",
		"badge_dummy": "DUMMY",
		"vs_word": "VS",
		"training_title": "TRAINING",
		"dummy_stand": "Dummy: Stand",
		"dummy_guard": "Dummy: Guard",
		"dummy_jump": "Dummy: Jump",
		"reset_pos": "Reset Pos [F2]",
		"cycle_dummy": "Dummy Mode [F1]",
		"cycle_dummy_touch": "Dummy",
		"reset_pos_touch": "Reset",
		"next_trial_touch": "Trial",
		"max_combo": "BEST COMBO",
		"last_hit": "LAST HIT",
		"ready": "READY!",
		"stage_label": "Arena:",
		"stage_0": "Coral Reef",
		"stage_1": "Sunken Temple",
		"stage_2": "Abyssal Trench",
		"stage_3": "Kraken's Throne",
		"start_fight": "FIGHT!",
		"back": "Back",
		"stat_hp": "HP",
		"stat_spd": "SPEED",
		"stat_pwr": "POWER",
		"stat_rch": "REACH",
		"round": "ROUND",
		"fight": "FIGHT!",
		"ko": "K.O.!",
		"perfect": "PERFECT!",
		"time_over": "TIME OVER!",
		"draw": "DRAW!",
		"wins": "WINS!",
		"match_winner": "CHAMPION:",
		"rematch": "Rematch",
		"char_select": "Character Select",
		"main_menu": "Main Menu",
		"quit_arcade_btn": "Quit to Menu",
		"confirm_quit_title": "Leave Arcade Run?",
		"confirm_quit_body": "Your current stage progress, score, and blessings will be lost.\nAre you sure you want to leave?",
		"confirm_stay": "Stay in Run",
		"confirm_leave": "Leave & Reset",
		"resume": "Resume",
		"paused": "PAUSED & MOVE LIST",
		"moves_btn": "Moves [ESC]",
		"moves_btn_touch": "‖  Menu",
		"ink_ready": "8-ARM SUPER READY!",
		"ink_meter": "INK",
		"arms_move": "Move",
		"arms_free": "Free",
		"arms_atk": "Atk",
		"hits": "HITS",
		"dmg": "DMG",
		"counter": "COUNTER!",
		"guard_break": "GUARD BREAK!",
		"armor": "ANCHOR ARMOR!",
		"super_call": "8-ARM SUPER!",
		"venom": "VENOM!",
		"inked": "INKED!",
		"clash": "TENTACLE CLASH!",
		"parry": "PERFECT PARRY!",
		"wall_bounce": "WALL BOUNCE!",
		"tech_break": "TECH BREAK!",
		"venom_burst": "VENOM BURST!",
		"bull_rush": "BULL RUSH!",
		"decoy_boom": "DECOY TRAP!",
		"trait_titan": "TIDAL MIGHT",
		"trait_spark": "OVERCHARGE",
		"trait_mirage": "SHADOW STEALTH",
		"trait_cloud": "BUBBLE ORBS",
		"trait_zephyr": "TAILWIND",
		"trait_terra": "CRYSTAL SHARDS",
		"trait_blaze": "MAGMA HEAT",
		"trait_aqua": "TIDAL FLOW",
		"call_crush": "GUARD CRUSH!",
		"call_overdrive": "VOLT OVERDRIVE!",
		"call_ambush": "SHADOW AMBUSH!",
		"call_overpressure": "OVERPRESSURE!",
		"call_tailwind": "TAILWIND!",
		"call_crystal_reflect": "CRYSTAL REFLECT!",
		"call_emerald_shatter": "EMERALD SHATTER!",
		"call_ex_inferno": "EX INFERNO!",
		"call_tsunami_flow": "TSUNAMI FLOW!",
		"call_flow_evade": "FLOW EVADE!",
		"pad_connected": "Controller Connected:",
		"pad_none": "Keyboard Ready (Plug in Xbox / PS Gamepads Anytime)",
		"pad_touch": "Touch Controls Active — On-Screen Stick & Buttons Ready",
		"touch_auto": "Touch: Auto",
		"touch_on": "Touch: ON",
		"touch_off": "Touch: OFF",
		"fullscreen_btn": "Fullscreen [F11]",
		"fullscreen_btn_touch": "Fullscreen",
		"t_light": "LIGHT",
		"t_heavy": "HEAVY",
		"t_special": "SPEC",
		"t_grab": "GRAB",
		"t_block": "GUARD",
		"t_super": "SUPER",
		"t_dash": "DASH",
		"t_burst": "BURST",
		"match_length_label": "Match Pace:",
		"pace_quick": "Quick",
		"pace_standard": "Standard",
		"pace_long": "Long",
		"rounds_bo3": "Rounds: Best of 3",
		"rounds_bo5": "Rounds: Best of 5",
		"wall_cling_call": "WALL CLING!",
		"entangled_call": "ENTANGLED!",
		"ink_veil_call": "INK VEIL!",
		"wall_crack_call": "WALL CRACK!",
		"wall_break_call": "WALL BREAK!",
		"momentum_tag": "MOMENTUM",
		"arms_locked": "Tied",
		"vent_lift_call": "BUBBLE LIFT!",
		"pillar_break_call": "PILLAR SHATTER!",
		"current_surge_call": "DEEP CURRENT!",
		"crystal_burst_call": "VOID CRYSTAL!",
		"overhead_call": "OVERHEAD!",
		"low_call": "LOW HIT!",
		"ink_surge_call": "INK SURGE!",
		"ex_call": "EX READY!",
		"air_throw_call": "AIR THROW!",
		"overwhelm_call": "8-ARM FLOW!",
		"t_ink_ex": "EX",
		"t_ink_surge": "SURGE",
		"t_ink_super": "SUPER",
		"t_ink_burst": "BURST",
		"ink_syn_titan": "INK QUAKE!",
		"ink_syn_spark": "VOLT PUDDLE!",
		"ink_syn_mirage": "PHANTOM BLINK!",
		"ink_syn_cloud": "INK UPDRAFT!",
		"ink_syn_zephyr": "GALE SWIRL!",
		"ink_syn_terra": "OBSIDIAN SPIKE!",
		"ink_syn_blaze": "SCALDING STEAM!",
		"ink_syn_aqua": "HYDRO SURGE!",
		"ink_syn_kraken": "ABYSSAL MIASMA!",
		"pummel_call": "SUCTION PUMMEL!",
		"watch_replay": "Watch Replay",
		"watch_last_replay": "Watch Last Match",
		"replay_badge": "REPLAY",
		"replay_exit": "Exit Replay",
		"replay_no_data": "No Saved Replay Yet",
		"close": "Got it!"
	}
}


func _ready() -> void:
	# Keep Godot's internal Control coordinate system strictly LTR regardless of OS/browser locale
	# (e.g. Hebrew/Arabic iOS/Android). Octo Battle manages RTL explicitly via GameState.language,
	# apply_row_dir(), apply_font(), and draw_ui_text().
	TranslationServer.set_locale("en")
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
	tex_bubble = null
	tex_sucker = null
	tex_glow = null
	tex_caustics = null
	tex_ink_blot = null
	tex_slash_arc = null
	tex_shock_ring = null
	tex_lightning_bolt = null
	tex_water_plume = null
	tex_mist_puff = null
	tex_ink_puddle = null
	tex_floor_crack = null
	tex_spark_star = null
	tex_vortex_ring = null
	tex_boulder = null
	tex_earth_spire = null
	tex_rock_shard = null


func _build_baked_textures() -> void:
	# 1. Translucent glossy bubble sprite (32x32 RGBA8)
	var b_sz: int = 32
	var b_img := Image.create(b_sz, b_sz, false, Image.FORMAT_RGBA8)
	var b_half: float = (float(b_sz) - 1.0) * 0.5
	var b_rad: float = b_half - 1.5
	for y in range(b_sz):
		for x in range(b_sz):
			var dx: float = (float(x) - b_half) / b_rad
			var dy: float = (float(y) - b_half) / b_rad
			var r: float = sqrt(dx * dx + dy * dy)
			if r >= 1.05:
				b_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge_fade: float = clampf((1.05 - r) * 8.0, 0.0, 1.0)
			var rim: float = smoothstep(0.68, 0.90, r) * edge_fade
			var spec_d: float = Vector2(dx + 0.34, dy + 0.34).length()
			var spec: float = clampf(1.0 - spec_d / 0.28, 0.0, 1.0)
			spec = spec * spec
			var fill_a: float = 0.20 * edge_fade
			var a: float = clampf(maxf(fill_a, maxf(rim * 0.62, spec * 0.85)), 0.0, 1.0)
			var col := Color(0.84, 0.98, 1.0, a).lerp(Color(1.0, 1.0, 1.0, a), clampf(rim * 0.5 + spec, 0.0, 1.0))
			b_img.set_pixel(x, y, col)
	tex_bubble = ImageTexture.create_from_image(b_img)

	# 2. Detailed white-tintable suction cup sprite (24x24 RGBA8)
	var s_sz: int = 24
	var s_img := Image.create(s_sz, s_sz, false, Image.FORMAT_RGBA8)
	var s_half: float = (float(s_sz) - 1.0) * 0.5
	var s_rad: float = s_half - 1.2
	for y in range(s_sz):
		for x in range(s_sz):
			var dx: float = (float(x) - s_half) / s_rad
			var dy: float = (float(y) - s_half) / s_rad
			var r: float = sqrt(dx * dx + dy * dy)
			if r >= 1.08:
				s_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge_fade: float = clampf((1.08 - r) * 8.0, 0.0, 1.0)
			var inner_d: float = Vector2(dx, dy - 0.14).length()
			var spec_d: float = Vector2(dx + 0.02, dy + 0.32).length()
			var cup_col := Color(1.0, 1.0, 1.0, edge_fade)
			if r > 0.78:
				cup_col = Color(0.22, 0.20, 0.26, 0.78 * edge_fade)
			elif inner_d < 0.48:
				cup_col = Color(0.58, 0.60, 0.66, 0.96 * edge_fade)
			elif spec_d < 0.24:
				var sp_k: float = 1.0 - spec_d / 0.24
				cup_col = cup_col.lerp(Color(1.0, 1.0, 1.0, edge_fade), sp_k * 0.9)
			s_img.set_pixel(x, y, cup_col)
	tex_sucker = ImageTexture.create_from_image(s_img)

	# 3. Radial soft glow sprite (64x64 RGBA8)
	var g_sz: int = 64
	var g_img := Image.create(g_sz, g_sz, false, Image.FORMAT_RGBA8)
	var g_half: float = (float(g_sz) - 1.0) * 0.5
	for y in range(g_sz):
		for x in range(g_sz):
			var dx: float = (float(x) - g_half) / g_half
			var dy: float = (float(y) - g_half) / g_half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - r, 0.0, 1.0), 2.1)
			g_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	tex_glow = ImageTexture.create_from_image(g_img)

	# 4. Seamless tileable dual-layer underwater caustics web (256x256 RGBA8, Web fallback only)
	if OS.has_feature("web"):
		var c_sz: int = 256
		var c_img := Image.create(c_sz, c_sz, false, Image.FORMAT_RGBA8)
		for y in range(c_sz):
			var v: float = (float(y) / float(c_sz)) * TAU
			for x in range(c_sz):
				var u: float = (float(x) / float(c_sz)) * TAU
				var w1: float = sin(u * 2.0 + sin(v * 2.0))
				var w2: float = cos(v * 3.0 + cos(u * 2.0))
				var w3: float = sin((u + v) * 2.0)
				var web1: float = pow(clampf(1.0 - absf(w1 + w2 + w3) * 0.333, 0.0, 1.0), 3.6)
				var p1: float = sin(u * 3.0 - v * 2.0 + cos(v * 3.0))
				var p2: float = cos(u * 2.0 + v * 3.0)
				var web2: float = pow(clampf(1.0 - absf(p1 + p2) * 0.5, 0.0, 1.0), 4.0)
				var alpha: float = clampf((web1 * 0.65 + web2 * 0.45) * 0.34, 0.0, 0.40)
				c_img.set_pixel(x, y, Color(0.86, 0.99, 1.0, alpha))
		tex_caustics = ImageTexture.create_from_image(c_img)

	# 5. Organic white-tintable ink blot sprite with ragged lobes and satellite drops (64x64 RGBA8)
	var ib_sz: int = 64
	var ib_img := Image.create(ib_sz, ib_sz, false, Image.FORMAT_RGBA8)
	var ib_half: float = (float(ib_sz) - 1.0) * 0.5
	var sat_drops: Array = [
		[Vector2(0.76, -0.34), 0.14],
		[Vector2(-0.74, 0.28), 0.12],
		[Vector2(0.32, 0.78), 0.11],
		[Vector2(-0.28, -0.78), 0.10],
	]
	for y in range(ib_sz):
		for x in range(ib_sz):
			var dx: float = (float(x) - ib_half) / ib_half
			var dy: float = (float(y) - ib_half) / ib_half
			var r: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			var lobe: float = 0.60 + 0.14 * sin(ang * 5.0) + 0.09 * cos(ang * 8.0 + 1.2)
			var a: float = clampf((lobe - r) * 14.0, 0.0, 1.0)
			for sd in sat_drops:
				var sd_p: Vector2 = sd[0]
				var sd_r: float = float(sd[1])
				var sd_d: float = Vector2(dx, dy).distance_to(sd_p)
				a = maxf(a, clampf((sd_r - sd_d) * 18.0, 0.0, 1.0))
			if a <= 0.01:
				ib_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var hi_d: float = Vector2(dx + 0.20, dy + 0.22).length()
			var hi_k: float = clampf(1.0 - hi_d / 0.30, 0.0, 1.0) * 0.28
			var lum: float = minf(1.0, 0.86 + hi_k)
			ib_img.set_pixel(x, y, Color(lum, lum, lum, a))
	tex_ink_blot = ImageTexture.create_from_image(ib_img)

	# 6. Sweeping tapered calligraphy brush-slash arc (128x48 RGBA8, white-tintable)
	var sl_w: int = 128
	var sl_h: int = 48
	var sl_img := Image.create(sl_w, sl_h, false, Image.FORMAT_RGBA8)
	for y in range(sl_h):
		var v: float = float(y) / float(sl_h - 1)
		for x in range(sl_w):
			var u: float = float(x) / float(sl_w - 1)
			var curve_y: float = 0.72 - sin(u * PI) * 0.42
			var half_thick: float = pow(sin(u * PI), 1.15) * 0.34
			var dy: float = v - curve_y
			var dist: float = absf(dy)
			if dist > half_thick + 0.05:
				sl_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge: float = clampf((half_thick - dist) / maxf(half_thick * 0.38, 0.025), 0.0, 1.0)
			# Subtle dry-brush bristle streaks along the trailing edge
			if dy > 0.0:
				var bristle: float = 0.76 + 0.24 * sin(v * 68.0 + u * 5.0)
				edge *= lerpf(1.0, bristle, clampf(dy / maxf(half_thick, 0.01), 0.0, 1.0))
			var core: float = clampf(1.0 - dist / maxf(half_thick * 0.48, 0.02), 0.0, 1.0)
			var lum: float = lerpf(0.84, 1.0, core)
			sl_img.set_pixel(x, y, Color(lum, lum, lum, clampf(edge, 0.0, 1.0)))
	tex_slash_arc = ImageTexture.create_from_image(sl_img)

	# 7. Pre-baked painterly VFX textures (loaded once, zero startup CPU synthesis)
	tex_shock_ring = _load_vfx_tex("res://assets/vfx/vfx_shock_ring.png")
	tex_lightning_bolt = _load_vfx_tex("res://assets/vfx/vfx_lightning_bolt.png")
	tex_water_plume = _load_vfx_tex("res://assets/vfx/vfx_water_plume.png")
	tex_mist_puff = _load_vfx_tex("res://assets/vfx/vfx_mist_puff.png")
	tex_ink_puddle = _load_vfx_tex("res://assets/vfx/vfx_ink_puddle.png")
	tex_floor_crack = _load_vfx_tex("res://assets/vfx/vfx_floor_crack.png")
	tex_spark_star = _load_vfx_tex("res://assets/vfx/vfx_spark_star.png")
	tex_vortex_ring = _load_vfx_tex("res://assets/vfx/vfx_vortex_ring.png")
	tex_boulder = _load_vfx_tex("res://assets/vfx/vfx_boulder.png")
	tex_earth_spire = _load_vfx_tex("res://assets/vfx/vfx_earth_spire.png")
	tex_rock_shard = _load_vfx_tex("res://assets/vfx/vfx_rock_shard.png")


func _load_vfx_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		return load(res_path) as Texture2D
	return null


## Loads settings and player records from SAVE_PATH with strict type/range validation.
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
		match_length = clampi(int(cfg.get_value("settings", "match_length", MatchLength.STANDARD)), 0, 2)
		rounds_to_win = clampi(int(cfg.get_value("settings", "rounds_to_win", 2)), 2, 3)
		arcade_skip_dialogues = bool(cfg.get_value("settings", "arcade_skip_dialogues", false))
		arcade_wins = maxi(0, int(cfg.get_value("records", "arcade_wins", 0)))
		best_combo = maxi(0, int(cfg.get_value("records", "best_combo", 0)))
		win_streak = maxi(0, int(cfg.get_value("records", "win_streak", 0)))
		best_win_streak = maxi(0, int(cfg.get_value("records", "best_win_streak", 0)))
		golden_unlocked = bool(cfg.get_value("records", "golden_unlocked", false))
		arcade_high_score = maxi(0, int(cfg.get_value("records", "arcade_high_score", 0)))
		var raw_cleared = cfg.get_value("records", "arcade_cleared_ids", [])
		arcade_cleared_ids.clear()
		if raw_cleared is Array:
			for cid in raw_cleared:
				var id_i: int = int(cid)
				if id_i >= 0 and id_i < 8 and not (id_i in arcade_cleared_ids):
					arcade_cleared_ids.append(id_i)
		var raw_ranks = cfg.get_value("records", "arcade_best_rank", {})
		arcade_best_rank.clear()
		if raw_ranks is Dictionary:
			for rk_key in raw_ranks.keys():
				var id_s: String = str(int(str(rk_key)))
				var rk_val: String = str(raw_ranks[rk_key])
				if int(id_s) >= 0 and int(id_s) < 8 and rk_val in ArcadeData.RANK_ORDER:
					arcade_best_rank[id_s] = rk_val
		var raw_diffs = cfg.get_value("records", "arcade_cleared_diffs", {})
		arcade_cleared_diffs.clear()
		if raw_diffs is Dictionary:
			for df_key in raw_diffs.keys():
				var id_d: String = str(int(str(df_key)))
				var d_val: int = int(raw_diffs[df_key])
				if int(id_d) >= 0 and int(id_d) < 8 and d_val >= 0 and d_val <= 2:
					arcade_cleared_diffs[id_d] = d_val
		var raw_wins = cfg.get_value("records", "fighter_wins", {})
		fighter_wins.clear()
		if raw_wins is Dictionary:
			for w_key in raw_wins.keys():
				var id_w: String = str(int(str(w_key)))
				var w_val: int = maxi(0, int(raw_wins[w_key]))
				if int(id_w) >= 0 and int(id_w) < 8 and w_val > 0:
					fighter_wins[id_w] = w_val
	if arcade_wins >= 1 or best_combo >= 8:
		golden_unlocked = true


## Persists current user settings, unlocks, and Arcade/combo records to SAVE_PATH.
func save_progress() -> void:
	if arcade_wins >= 1 or best_combo >= 8:
		golden_unlocked = true
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "language", language)
	cfg.set_value("settings", "sound_enabled", sound_enabled)
	cfg.set_value("settings", "music_enabled", music_enabled)
	cfg.set_value("settings", "sound_volume", sound_volume)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "ai_difficulty", ai_difficulty)
	cfg.set_value("settings", "touch_mode", touch_mode)
	cfg.set_value("settings", "match_length", match_length)
	cfg.set_value("settings", "rounds_to_win", rounds_to_win)
	cfg.set_value("settings", "arcade_skip_dialogues", arcade_skip_dialogues)
	cfg.set_value("records", "arcade_wins", arcade_wins)
	cfg.set_value("records", "best_combo", best_combo)
	cfg.set_value("records", "win_streak", win_streak)
	cfg.set_value("records", "best_win_streak", best_win_streak)
	cfg.set_value("records", "golden_unlocked", golden_unlocked)
	cfg.set_value("records", "arcade_high_score", arcade_high_score)
	cfg.set_value("records", "arcade_cleared_ids", arcade_cleared_ids)
	cfg.set_value("records", "arcade_best_rank", arcade_best_rank)
	cfg.set_value("records", "arcade_cleared_diffs", arcade_cleared_diffs)
	cfg.set_value("records", "fighter_wins", fighter_wins)
	cfg.save(SAVE_PATH)


## Updates persistent best_combo and saves if hits exceeds the current record.
func record_combo(hits: int) -> void:
	if hits > best_combo:
		best_combo = hits
		save_progress()


## Increments win streak (and Arcade wins if applicable) and persists progress.
func record_win(is_arcade_clear: bool = false) -> void:
	win_streak += 1
	if win_streak > best_win_streak:
		best_win_streak = win_streak
	if is_arcade_clear:
		arcade_wins += 1
	save_progress()


## Resets the active win streak to zero and saves progress.
func record_loss() -> void:
	win_streak = 0
	save_progress()


## Increments win tally for a specific playable fighter ID (in-memory; persisted on save_progress).
func record_fighter_win(fighter_id: int) -> void:
	if fighter_id >= 0 and fighter_id < 8:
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
		var f_reg = load("res://assets/fonts/ui_regular.ttf")
		if f_reg is Font:
			ui_font = f_reg
	if ui_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma", "DejaVu Sans", "Noto Sans Hebrew"])
		sf.font_weight = 500
		ui_font = sf

	if ResourceLoader.exists("res://assets/fonts/ui_bold.ttf"):
		var f_b = load("res://assets/fonts/ui_bold.ttf")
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
		JavaScriptBridge.eval("window.octoSetLang && window.octoSetLang('%s')" % language)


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
	else:
		_text_line_keys.erase(key)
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
	var w: float = maxf(1.8, r * 0.16)
	match kind:
		"globe":
			canvas.draw_arc(c, r * 0.88, 0.0, TAU, 20, col, w, aa)
			canvas.draw_line(c + Vector2(-r * 0.86, 0.0), c + Vector2(r * 0.86, 0.0), col, w * 0.8, aa)
			canvas.draw_line(c + Vector2(0.0, -r * 0.86), c + Vector2(0.0, r * 0.86), col, w * 0.8, aa)
			var rx_pts := PackedVector2Array()
			var lx_pts := PackedVector2Array()
			for k in range(13):
				var ang: float = -PI * 0.5 + (float(k) / 12.0) * PI
				rx_pts.append(c + Vector2(cos(ang) * r * 0.44, sin(ang) * r * 0.86))
				lx_pts.append(c + Vector2(-cos(ang) * r * 0.44, sin(ang) * r * 0.86))
			canvas.draw_polyline(rx_pts, col, w * 0.78, aa)
			canvas.draw_polyline(lx_pts, col, w * 0.78, aa)
		"trophy":
			var cup := PackedVector2Array([
				c + Vector2(-r * 0.62, -r * 0.75),
				c + Vector2(r * 0.62, -r * 0.75),
				c + Vector2(r * 0.44, r * 0.08),
				c + Vector2(0.0, r * 0.34),
				c + Vector2(-r * 0.44, r * 0.08),
			])
			canvas.draw_colored_polygon(cup, col)
			canvas.draw_arc(c + Vector2(-r * 0.58, -r * 0.36), r * 0.28, PI * 0.45, PI * 1.65, 8, col, w * 0.8, aa)
			canvas.draw_arc(c + Vector2(r * 0.58, -r * 0.36), r * 0.28, -PI * 0.65, PI * 0.55, 8, col, w * 0.8, aa)
			canvas.draw_line(c + Vector2(0.0, r * 0.28), c + Vector2(0.0, r * 0.76), col, w * 1.25, aa)
			canvas.draw_line(c + Vector2(-r * 0.48, r * 0.80), c + Vector2(r * 0.48, r * 0.80), col, w * 1.25, aa)
		"help":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 20, col, w, aa)
			canvas.draw_arc(c + Vector2(0.0, -r * 0.16), r * 0.30, PI * 0.95, PI * 2.25, 10, col, w, aa)
			canvas.draw_line(c + Vector2(0.0, r * 0.10), c + Vector2(0.0, r * 0.32), col, w, aa)
			canvas.draw_circle(c + Vector2(0.0, r * 0.54), maxf(1.8, r * 0.12), col)
		"gear":
			canvas.draw_arc(c, r * 0.52, 0.0, TAU, 16, col, w * 1.35, aa)
			for i in range(8):
				var a: float = float(i) * (TAU / 8.0)
				var dv := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dv * (r * 0.58), c + dv * (r * 0.92), col, w * 1.25, aa)
		"crown":
			var cr := PackedVector2Array([
				c + Vector2(-r * 0.86, r * 0.56),
				c + Vector2(-r * 0.92, -r * 0.42),
				c + Vector2(-r * 0.36, r * 0.06),
				c + Vector2(0.0, -r * 0.74),
				c + Vector2(r * 0.36, r * 0.06),
				c + Vector2(r * 0.92, -r * 0.42),
				c + Vector2(r * 0.86, r * 0.56),
			])
			canvas.draw_colored_polygon(cr, col)
		"sword":
			canvas.draw_line(c + Vector2(-r * 0.76, -r * 0.76), c + Vector2(r * 0.78, r * 0.78), col, w * 1.35, aa)
			canvas.draw_line(c + Vector2(r * 0.76, -r * 0.76), c + Vector2(-r * 0.78, r * 0.78), col, w * 1.35, aa)
			canvas.draw_line(c + Vector2(-r * 0.68, r * 0.32), c + Vector2(-r * 0.32, r * 0.68), col, w, aa)
			canvas.draw_line(c + Vector2(r * 0.68, r * 0.32), c + Vector2(r * 0.32, r * 0.68), col, w, aa)
		"cpu":
			var r_box := Rect2(c.x - r * 0.58, c.y - r * 0.58, r * 1.16, r * 1.16)
			canvas.draw_rect(r_box, col, false, w)
			canvas.draw_rect(Rect2(c.x - r * 0.28, c.y - r * 0.28, r * 0.56, r * 0.56), col)
			for p in [-0.30, 0.30]:
				canvas.draw_line(c + Vector2(r * p, -r * 0.58), c + Vector2(r * p, -r * 0.88), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(r * p, r * 0.58), c + Vector2(r * p, r * 0.88), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(-r * 0.58, r * p), c + Vector2(-r * 0.88, r * p), col, w * 0.8, aa)
				canvas.draw_line(c + Vector2(r * 0.58, r * p), c + Vector2(r * 0.88, r * p), col, w * 0.8, aa)
		"players":
			for side in [-0.42, 0.42]:
				var cx: float = c.x + r * side
				canvas.draw_circle(Vector2(cx, c.y - r * 0.32), r * 0.28, col)
				canvas.draw_arc(Vector2(cx, c.y + r * 0.58), r * 0.44, PI, TAU, 10, col, w * 1.1, aa)
		"target":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 18, col, w, aa)
			canvas.draw_arc(c, r * 0.48, 0.0, TAU, 14, col, w * 0.9, aa)
			canvas.draw_circle(c, maxf(2.5, r * 0.20), col)
		"heart":
			canvas.draw_circle(c + Vector2(-r * 0.34, -r * 0.22), r * 0.40, col)
			canvas.draw_circle(c + Vector2(r * 0.34, -r * 0.22), r * 0.40, col)
			var tri := PackedVector2Array([
				c + Vector2(-r * 0.72, -r * 0.06),
				c + Vector2(r * 0.72, -r * 0.06),
				c + Vector2(0.0, r * 0.82),
			])
			canvas.draw_colored_polygon(tri, col)
		"power":
			var pts := PackedVector2Array()
			pts.resize(12)
			for i in range(12):
				var a: float = -PI * 0.5 + float(i) * (TAU / 12.0)
				var rr: float = r * 0.95 if i % 2 == 0 else r * 0.44
				pts[i] = c + Vector2(cos(a) * rr, sin(a) * rr)
			canvas.draw_colored_polygon(pts, col)
		"speed":
			var bolt := PackedVector2Array([
				c + Vector2(r * 0.22, -r * 0.92),
				c + Vector2(-r * 0.56, r * 0.06),
				c + Vector2(r * 0.04, r * 0.06),
				c + Vector2(-r * 0.24, r * 0.92),
				c + Vector2(r * 0.58, -r * 0.08),
				c + Vector2(-r * 0.02, -r * 0.08),
			])
			canvas.draw_colored_polygon(bolt, col)
		"ink":
			var drop := PackedVector2Array([
				c + Vector2(0.0, -r * 0.92),
				c + Vector2(r * 0.64, r * 0.14),
				c + Vector2(r * 0.42, r * 0.72),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.42, r * 0.72),
				c + Vector2(-r * 0.64, r * 0.14),
			])
			canvas.draw_colored_polygon(drop, col)
		"shield":
			var sh := PackedVector2Array([
				c + Vector2(-r * 0.70, -r * 0.70),
				c + Vector2(0.0, -r * 0.90),
				c + Vector2(r * 0.70, -r * 0.70),
				c + Vector2(r * 0.62, r * 0.18),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.62, r * 0.18),
			])
			canvas.draw_colored_polygon(sh, col)
		"combo":
			for k in [-0.34, 0.30]:
				var ox: float = r * k
				var chev := PackedVector2Array([
					c + Vector2(ox - r * 0.38, -r * 0.64),
					c + Vector2(ox + r * 0.36, 0.0),
					c + Vector2(ox - r * 0.38, r * 0.64),
				])
				canvas.draw_polyline(chev, col, w * 1.4, aa)
		"heal":
			var t_bar: float = r * 0.28
			canvas.draw_rect(Rect2(c.x - t_bar, c.y - r * 0.78, t_bar * 2.0, r * 1.56), col)
			canvas.draw_rect(Rect2(c.x - r * 0.78, c.y - t_bar, r * 1.56, t_bar * 2.0), col)
		"reach":
			canvas.draw_line(c + Vector2(-r * 0.78, 0.0), c + Vector2(r * 0.78, 0.0), col, w * 1.15, aa)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.38, -r * 0.42), c + Vector2(-r * 0.84, 0.0), c + Vector2(-r * 0.38, r * 0.42)]), col, w * 1.1, aa)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(r * 0.38, -r * 0.42), c + Vector2(r * 0.84, 0.0), c + Vector2(r * 0.38, r * 0.42)]), col, w * 1.1, aa)
		"special_orb":
			canvas.draw_circle(c, r * 0.44, col)
			canvas.draw_arc(c, r * 0.88, -PI * 0.82, PI * 0.18, 12, col, maxf(2.2, w * 1.25), aa)
			canvas.draw_arc(c, r * 0.88, PI * 0.18, PI * 1.18, 12, Color(1.0, 1.0, 1.0, col.a * 0.55), maxf(1.8, w), aa)
		"grab_claw":
			canvas.draw_arc(c + Vector2(-r * 0.30, 0.0), r * 0.62, PI * 0.55, PI * 1.55, 10, col, maxf(2.4, w * 1.3), aa)
			canvas.draw_arc(c + Vector2(r * 0.30, 0.0), r * 0.62, -PI * 0.55, PI * 0.45, 10, col, maxf(2.4, w * 1.3), aa)
			canvas.draw_circle(c + Vector2(-r * 0.18, -r * 0.58), r * 0.20, col)
			canvas.draw_circle(c + Vector2(r * 0.18, -r * 0.58), r * 0.20, col)
		"burst_ring":
			canvas.draw_arc(c, r * 0.68, 0.0, TAU, 16, col, maxf(2.2, w * 1.2), aa)
			for i in range(4):
				var a: float = float(i) * (PI * 0.5) + PI * 0.25
				var dir := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dir * (r * 0.30), c + dir * (r * 0.98), col, maxf(2.2, w * 1.2), aa)
		"sound_on":
			var spk := PackedVector2Array([
				c + Vector2(-r * 0.78, -r * 0.28),
				c + Vector2(-r * 0.34, -r * 0.28),
				c + Vector2(r * 0.14, -r * 0.68),
				c + Vector2(r * 0.14, r * 0.68),
				c + Vector2(-r * 0.34, r * 0.28),
				c + Vector2(-r * 0.78, r * 0.28),
			])
			canvas.draw_colored_polygon(spk, col)
			canvas.draw_arc(c + Vector2(r * 0.18, 0.0), r * 0.36, -0.75, 0.75, 8, col, w * 1.15, aa)
			canvas.draw_arc(c + Vector2(r * 0.18, 0.0), r * 0.68, -0.75, 0.75, 10, col, w * 1.15, aa)
		"sound_off":
			var spk_m := PackedVector2Array([
				c + Vector2(-r * 0.78, -r * 0.28),
				c + Vector2(-r * 0.34, -r * 0.28),
				c + Vector2(r * 0.14, -r * 0.68),
				c + Vector2(r * 0.14, r * 0.68),
				c + Vector2(-r * 0.34, r * 0.28),
				c + Vector2(-r * 0.78, r * 0.28),
			])
			canvas.draw_colored_polygon(spk_m, col)
			canvas.draw_line(c + Vector2(r * 0.28, -r * 0.34), c + Vector2(r * 0.84, r * 0.34), Color("#f87171"), w * 1.35, aa)
			canvas.draw_line(c + Vector2(r * 0.84, -r * 0.34), c + Vector2(r * 0.28, r * 0.34), Color("#f87171"), w * 1.35, aa)
		"palette":
			canvas.draw_arc(c, r * 0.82, 0.35, TAU - 0.15, 20, col, w * 1.25, aa)
			canvas.draw_circle(c + Vector2(-r * 0.34, -r * 0.22), maxf(2.0, r * 0.20), Color("#38bdf8"))
			canvas.draw_circle(c + Vector2(r * 0.18, -r * 0.38), maxf(2.0, r * 0.20), Color("#fbbf24"))
			canvas.draw_circle(c + Vector2(r * 0.36, r * 0.12), maxf(2.0, r * 0.20), Color("#f43f5e"))
			canvas.draw_circle(c + Vector2(-r * 0.18, r * 0.36), maxf(2.0, r * 0.18), Color("#4ade80"))
		"random":
			var die_r := Rect2(c.x - r * 0.76, c.y - r * 0.76, r * 1.52, r * 1.52)
			canvas.draw_rect(die_r, col, false, w * 1.15)
			var pip_r: float = maxf(2.0, r * 0.16)
			for dp in [Vector2(-0.36, -0.36), Vector2(0.36, -0.36), Vector2(0.0, 0.0), Vector2(-0.36, 0.36), Vector2(0.36, 0.36)]:
				canvas.draw_circle(c + dp * r, pip_r, col)
		"info":
			canvas.draw_arc(c, r * 0.86, 0.0, TAU, 20, col, w, aa)
			canvas.draw_circle(c + Vector2(0.0, -r * 0.42), maxf(2.0, r * 0.14), col)
			canvas.draw_line(c + Vector2(0.0, -r * 0.10), c + Vector2(0.0, r * 0.52), col, w * 1.25, aa)
		"skip":
			for sx in [-0.34, 0.22]:
				var tri := PackedVector2Array([
					c + Vector2(r * (sx - 0.36), -r * 0.56),
					c + Vector2(r * (sx + 0.34), 0.0),
					c + Vector2(r * (sx - 0.36), r * 0.56),
				])
				canvas.draw_colored_polygon(tri, col)
		"moves":
			for ly in [-0.46, 0.0, 0.46]:
				canvas.draw_circle(c + Vector2(-r * 0.62, r * ly), maxf(2.0, r * 0.14), col)
				canvas.draw_line(c + Vector2(-r * 0.26, r * ly), c + Vector2(r * 0.74, r * ly), col, w * 1.15, aa)
		"check":
			var ck_pts := PackedVector2Array([
				c + Vector2(-r * 0.65, r * 0.04),
				c + Vector2(-r * 0.16, r * 0.56),
				c + Vector2(r * 0.72, -r * 0.52),
			])
			canvas.draw_polyline(ck_pts, col, maxf(2.2, r * 0.24), aa)
		"diamond":
			var dm := PackedVector2Array([
				c + Vector2(0.0, -r * 0.88),
				c + Vector2(r * 0.68, 0.0),
				c + Vector2(0.0, r * 0.88),
				c + Vector2(-r * 0.68, 0.0),
			])
			canvas.draw_colored_polygon(dm, col)
		"star8":
			draw_star_poly(canvas, c, r * 1.02, r * 0.45, 8, -PI * 0.5, col)
		"star", _:
			draw_star_poly(canvas, c, r * 0.94, r * 0.42, 5, -PI * 0.5, col)


func get_short_fighter_name(codename: String, is_he: bool) -> String:
	match codename:
		"titan": return "טיטאן" if is_he else "TITAN"
		"spark": return "ספארק" if is_he else "SPARK"
		"mirage": return "מיראז'" if is_he else "MIRAGE"
		"cloud": return "קלאוד" if is_he else "CLOUD"
		"zephyr": return "זפיר" if is_he else "ZEPHYR"
		"terra": return "טרה" if is_he else "TERRA"
		"blaze": return "בלייז" if is_he else "BLAZE"
		"aqua": return "אקווה" if is_he else "AQUA"
	return codename.to_upper()


## Classifies a fighter's move-list entry into a consistent badge label and accent color.
func classify_move_card(move_text: String, idx: int, is_he: bool) -> Dictionary:
	if idx == 0:
		return {"label": "תכונה" if is_he else "TRAIT", "color": Color("#f59e0b"), "is_super": false}
	var low: String = move_text.to_lower()
	if "super" in low or "סופר" in move_text:
		return {"label": "סופר" if is_he else "SUPER", "color": Color("#ffd166"), "is_super": true}
	if low.begins_with("spec") or move_text.begins_with("מיוחד"):
		return {"label": "מיוחדים" if is_he else "SPECIALS", "color": Color("#38bdf8"), "is_super": false}
	return {"label": "קרב" if is_he else "COMBAT", "color": Color("#a855f7"), "is_super": false}


func sample_cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, count: int) -> PackedVector2Array:
	var arr := PackedVector2Array()
	arr.resize(count)
	var denom: float = float(maxi(count - 1, 1))
	for j in range(count):
		var t: float = float(j) / denom
		var omt: float = 1.0 - t
		arr[j] = p0 * (omt * omt * omt) + p1 * (3.0 * omt * omt * t) + p2 * (3.0 * omt * t * t) + p3 * (t * t * t)
	return arr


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
	var axis: Vector2 = tip - base
	var len_f: float = maxf(axis.length(), 4.0)
	var dir: Vector2 = axis / len_f
	var perp := Vector2(-dir.y, dir.x)
	var sw_vec := Vector2(sway, 0.0) if horizontal_sway else Vector2(0.0, sway)
	for pass_i in range(3):
		var scale_w: float = 1.0 if pass_i == 0 else (0.64 if pass_i == 1 else 0.34)
		var scale_h: float = 1.0 if pass_i == 0 else (0.76 if pass_i == 1 else 0.50)
		var col: Color = outer_col if pass_i == 0 else (mid_col if pass_i == 1 else core_col)
		var cur_tip: Vector2 = base + axis * scale_h
		var left_curve: PackedVector2Array = sample_cubic_bezier(
			base - perp * (base_w * scale_w),
			base + axis * (0.28 * scale_h) - perp * (base_w * 0.92 * scale_w) + sw_vec * 0.25,
			base + axis * (0.65 * scale_h) - perp * (base_w * 0.36 * scale_w) - sw_vec * 0.15,
			cur_tip,
			6
		)
		var right_curve: PackedVector2Array = sample_cubic_bezier(
			cur_tip,
			base + axis * (0.65 * scale_h) + perp * (base_w * 0.36 * scale_w) - sw_vec * 0.15,
			base + axis * (0.28 * scale_h) + perp * (base_w * 0.92 * scale_w) + sw_vec * 0.25,
			base + perp * (base_w * scale_w),
			6
		)
		var f_poly := PackedVector2Array()
		f_poly.append_array(left_curve)
		f_poly.append_array(right_curve)
		canvas.draw_colored_polygon(f_poly, col)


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
	var axis: Vector2 = tip - base
	var len_c: float = maxf(axis.length(), 4.0)
	var dir: Vector2 = axis / len_c
	var perp := Vector2(-dir.y, dir.x)
	var mid_l: Vector2 = base + axis * 0.42 - perp * half_w
	var mid_r: Vector2 = base + axis * 0.42 + perp * half_w
	var ridge: Vector2 = base + axis * 0.35
	var b_l: Vector2 = base - perp * (half_w * 0.65)
	var b_r: Vector2 = base + perp * (half_w * 0.65)
	var full_poly := PackedVector2Array([b_l, mid_l, tip, mid_r, b_r])
	var left_face := PackedVector2Array([b_l, mid_l, tip, ridge])
	var right_face := PackedVector2Array([ridge, tip, mid_r, b_r])
	canvas.draw_colored_polygon(full_poly, dark_col)
	canvas.draw_colored_polygon(left_face, bright_col)
	canvas.draw_colored_polygon(right_face, dark_col)
	canvas.draw_polyline(full_poly, outline_col, line_w, aa)
	canvas.draw_line(ridge, tip, Color(1.0, 1.0, 1.0, 0.72), 1.4, aa)


func draw_star_poly(canvas: CanvasItem, center: Vector2, outer_r: float, inner_r: float, num_pts: int, rot: float, col: Color) -> void:
	var n: int = maxi(num_pts, 3) * 2
	var pts := PackedVector2Array()
	pts.resize(n)
	for i in range(n):
		var a: float = rot + float(i) * (TAU / float(n))
		var rr: float = outer_r if i % 2 == 0 else inner_r
		pts[i] = center + Vector2(cos(a) * rr, sin(a) * rr)
	canvas.draw_colored_polygon(pts, col)


func make_ocean_panel_style(
	border_col: Color = Color("#38bdf8"),
	radius: int = 20,
	margin: int = 24,
	bg_col: Color = Color(0.024, 0.082, 0.172, 0.90)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = Color(border_col.r, border_col.g, border_col.b, 0.85)
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.0, 0.025, 0.075, 0.62)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0.0, 8.0)
	return sb


func make_ocean_btn_style(
	accent_col: Color,
	state: String = "normal",
	radius: int = 12,
	is_primary: bool = false,
	pad_h: int = 12,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var deep_base := Color(0.035, 0.105, 0.215, 0.90)
	if is_primary:
		match state:
			"hover":
				sb.bg_color = deep_base.lerp(accent_col, 0.88)
				sb.border_color = Color("#fef08a")
			"pressed":
				sb.bg_color = deep_base.lerp(accent_col, 0.56)
				sb.border_color = accent_col.lightened(0.20)
			"focus":
				sb.bg_color = deep_base.lerp(accent_col, 0.84)
				sb.border_color = Color("#ffd166")
			_:
				sb.bg_color = deep_base.lerp(accent_col, 0.72)
				sb.border_color = accent_col.lightened(0.40)
	else:
		match state:
			"hover":
				sb.bg_color = deep_base.lerp(accent_col, 0.42)
				sb.border_color = accent_col.lightened(0.28)
			"pressed":
				sb.bg_color = deep_base.lerp(accent_col, 0.18)
				sb.border_color = accent_col.lightened(0.10)
			"focus":
				sb.bg_color = deep_base.lerp(accent_col, 0.40)
				sb.border_color = Color("#ffd166")
			_:
				sb.bg_color = deep_base.lerp(accent_col, 0.24)
				sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.68)

	if state == "focus":
		sb.set_border_width_all(3)
		sb.shadow_color = Color(1.0, 0.82, 0.28, 0.42)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2.ZERO
	else:
		if is_primary:
			sb.set_border_width_all(2)
		else:
			sb.border_width_top = 1
			sb.border_width_bottom = 2
			if is_rtl():
				sb.border_width_right = 5
				sb.border_width_left = 1
			else:
				sb.border_width_left = 5
				sb.border_width_right = 1
		sb.shadow_color = Color(0.0, 0.02, 0.06, 0.42)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0.0, 3.0)

	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


## Applies rounded ocean-themed track, fill bar, and focus styles to an HSlider control.
func style_ocean_slider(sl: HSlider, fill_col: Color = Color("#38bdf8")) -> void:
	sl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	sl.custom_minimum_size = Vector2(maxf(sl.custom_minimum_size.x, 140.0), maxf(sl.custom_minimum_size.y, 28.0))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.12, 0.22, 0.92)
	track.border_color = Color(fill_col.r, fill_col.g, fill_col.b, 0.42)
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(fill_col.r, fill_col.g, fill_col.b, 0.88)
	fill.set_corner_radius_all(6)
	var fill_hi := StyleBoxFlat.new()
	fill_hi.bg_color = fill_col.lightened(0.22)
	fill_hi.set_corner_radius_all(6)
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


func style_ocean_button(
	btn: Button,
	accent_col: Color,
	radius: int = 12,
	is_primary: bool = false,
	text_col: Color = Color("#f0f9ff"),
	pad_h: int = 12,
	pad_v: int = 8
) -> void:
	btn.add_theme_stylebox_override("normal", make_ocean_btn_style(accent_col, "normal", radius, is_primary, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", make_ocean_btn_style(accent_col, "hover", radius, is_primary, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", make_ocean_btn_style(accent_col, "pressed", radius, is_primary, pad_h, pad_v))
	btn.add_theme_stylebox_override("focus", make_ocean_btn_style(accent_col, "focus", radius, is_primary, pad_h, pad_v))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color("#fef9c3"))
	btn.add_theme_color_override("font_pressed_color", text_col.darkened(0.08))


func make_focus_style(col: Color, radius: int = 12) -> StyleBoxFlat:
	return make_ocean_btn_style(col, "focus", radius, false)


func draw_ocean_card(
	canvas: CanvasItem,
	rect: Rect2,
	bg: Color,
	border: Color,
	radius: int = 14,
	border_w: int = 2,
	shadow_sz: int = 10
) -> void:
	if _draw_sb == null:
		_draw_sb = StyleBoxFlat.new()
	_draw_sb.bg_color = bg
	_draw_sb.border_color = border
	_draw_sb.set_border_width_all(border_w)
	_draw_sb.set_corner_radius_all(radius)
	_draw_sb.shadow_color = Color(0.0, 0.02, 0.06, 0.48 if shadow_sz > 0 else 0.0)
	_draw_sb.shadow_size = shadow_sz
	_draw_sb.shadow_offset = Vector2(0.0, 4.0 if shadow_sz > 0 else 0.0)
	_draw_sb.draw(canvas.get_canvas_item(), rect)


func draw_ocean_atmosphere(
	canvas: CanvasItem,
	sz: Vector2,
	t: float,
	ray_tint: Color = Color(0.32, 0.86, 1.0, 0.05),
	mote_tint: Color = Color(0.62, 0.96, 1.0, 0.42)
) -> void:
	# Soft diagonal sunlit underwater light shafts
	for i in range(5):
		var sway: float = sin(t * 0.32 + float(i) * 1.35) * 28.0
		var base_x: float = sz.x * (0.12 + float(i) * 0.19) + sway
		var top_w: float = 54.0 + float(i % 2) * 26.0
		var bot_w: float = 135.0 + float(i % 3) * 32.0
		var bot_x: float = base_x + 110.0 + sway * 0.65
		var bot_y: float = sz.y * 0.85
		var pulse_a: float = ray_tint.a * (0.78 + 0.22 * sin(t * 0.55 + float(i) * 1.1))
		var ray_poly := PackedVector2Array([
			Vector2(base_x - top_w * 0.5, 0.0),
			Vector2(base_x + top_w * 0.5, 0.0),
			Vector2(bot_x + bot_w * 0.5, bot_y),
			Vector2(bot_x - bot_w * 0.5, bot_y),
		])
		canvas.draw_colored_polygon(ray_poly, Color(ray_tint.r, ray_tint.g, ray_tint.b, pulse_a))

	# Subtle top & bottom depth vignette framing
	for b_i in range(4):
		var a: float = (4 - b_i) * 0.055
		var top_h: float = 16.0
		var bot_h: float = 18.0
		canvas.draw_rect(Rect2(0.0, float(b_i) * top_h, sz.x, top_h), Color(0.01, 0.03, 0.08, a))
		canvas.draw_rect(Rect2(0.0, sz.y - float(b_i + 1) * bot_h, sz.x, bot_h), Color(0.01, 0.03, 0.08, a))

	# Calm drifting bioluminescent plankton motes
	for m_i in range(16):
		var fi: float = float(m_i)
		var speed: float = 0.035 + float(m_i % 4) * 0.012
		var prog: float = fmod(t * speed + fi * 0.193, 1.0)
		var mx: float = fmod(fi * 97.3 + 48.0, sz.x - 40.0) + 20.0 + sin(t * 0.85 + fi * 1.7) * 18.0
		var my: float = sz.y - prog * (sz.y + 40.0) + 20.0
		var fade_edge: float = sin(prog * PI)
		var ma: float = clampf(mote_tint.a * fade_edge, 0.0, 0.38)
		var mr: float = 1.4 + float(m_i % 3) * 0.7
		canvas.draw_circle(Vector2(mx, my), mr * 2.4, Color(mote_tint.r, mote_tint.g, mote_tint.b, ma * 0.28))
		canvas.draw_circle(Vector2(mx, my), mr, Color(0.88, 0.99, 1.0, ma))


## Loads and caches a Texture2D from res_path with raw Image fallback for unimported paths.
func load_texture(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var loaded = load(res_path)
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
	# --- 1P Ergonomic Right-Hand Actions (used ONLY in 1P vs AI mode alongside WASD + Controller 0) ---
	_bind_action("solo_light", [KEY_J], -2)
	_bind_action("solo_heavy", [KEY_K], -2)
	_bind_action("solo_special", [KEY_L], -2)
	_bind_action("solo_grapple", [KEY_I], -2)
	_bind_action("solo_block", [KEY_U], -2)
	_bind_action("solo_super", [KEY_O], -2)
	_bind_action("solo_ink_act", [KEY_H], -2)
	_bind_action("solo_burst", [KEY_B], -2)
	_bind_action("solo_taunt", [KEY_V], -2)
	_bind_action("solo_dash", [], -2)
	_bind_key_with_location("solo_dash", KEY_SHIFT, KEY_LOCATION_RIGHT)

	# --- Player 1: Left-Half 2x2 Block (F G / R T) + WASD + Space + Gamepad 0 ---
	# Xbox Controller Best Practice: X=Light, Y=Heavy, B=Special, A/LB=Grapple, LT=Block, RB=Dash, RT=Super
	_bind_action("p1_left", [KEY_A], 0, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind_action("p1_right", [KEY_D], 0, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind_action("p1_up", [KEY_W, KEY_SPACE], 0, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0)
	_bind_action("p1_down", [KEY_S], 0, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_bind_action("p1_light", [KEY_F], 0, [JOY_BUTTON_X])
	_bind_action("p1_heavy", [KEY_G], 0, [JOY_BUTTON_Y])
	_bind_action("p1_special", [KEY_R], 0, [JOY_BUTTON_B])
	_bind_action("p1_grapple", [KEY_T], 0, [JOY_BUTTON_A, JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("p1_block", [KEY_C], 0, [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_bind_action("p1_dash", [], 0, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_key_with_location("p1_dash", KEY_SHIFT, KEY_LOCATION_LEFT)
	_bind_action("p1_super", [KEY_Y], 0, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p1_ink_act", [KEY_Q], 0, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p1_burst", [KEY_B], 0, [JOY_BUTTON_LEFT_STICK])
	_bind_action("p1_taunt", [KEY_V], 0, [JOY_BUTTON_BACK])

	# --- Player 2: Right-Half 2x2 Block (J K / U I) + Numpad (1 2 / 4 5) + Arrows + Gamepad 1 ---
	_bind_action("p2_left", [KEY_LEFT], 1, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind_action("p2_right", [KEY_RIGHT], 1, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind_action("p2_up", [KEY_UP], 1, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0)
	_bind_action("p2_down", [KEY_DOWN], 1, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_bind_action("p2_light", [KEY_J, KEY_KP_1], 1, [JOY_BUTTON_X])
	_bind_action("p2_heavy", [KEY_K, KEY_KP_2], 1, [JOY_BUTTON_Y])
	_bind_action("p2_special", [KEY_U, KEY_KP_4], 1, [JOY_BUTTON_B])
	_bind_action("p2_grapple", [KEY_I, KEY_KP_5], 1, [JOY_BUTTON_A, JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("p2_block", [KEY_M, KEY_KP_6], 1, [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_bind_action("p2_dash", [KEY_KP_0], 1, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_key_with_location("p2_dash", KEY_SHIFT, KEY_LOCATION_RIGHT)
	_bind_key_with_location("p2_dash", KEY_CTRL, KEY_LOCATION_RIGHT)
	_bind_action("p2_super", [KEY_O, KEY_KP_3], 1, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p2_ink_act", [KEY_P, KEY_KP_9], 1, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p2_burst", [KEY_N, KEY_KP_PERIOD], 1, [JOY_BUTTON_LEFT_STICK])
	_bind_action("p2_taunt", [KEY_SLASH, KEY_KP_SUBTRACT], 1, [JOY_BUTTON_BACK])

	# Pause / Menu (Any keyboard ESC/Tab or any controller Start)
	_bind_action("game_pause", [KEY_ESCAPE, KEY_TAB], -1, [JOY_BUTTON_START])

	# Full UI Navigation across ALL menus for Xbox / PlayStation controllers + Keyboard
	_setup_ui_actions()


## Configures shared keyboard and controller UI navigation and Training Mode shortcut actions.
func _setup_ui_actions() -> void:
	_bind_action("ui_up", [KEY_UP, KEY_W], -1, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0, 0.55)
	_bind_action("ui_down", [KEY_DOWN, KEY_S], -1, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0, 0.55)
	_bind_action("ui_left", [KEY_LEFT, KEY_A], -1, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0, 0.55)
	_bind_action("ui_right", [KEY_RIGHT, KEY_D], -1, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0, 0.55)
	_bind_action("ui_accept", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], -1, [JOY_BUTTON_A])
	_bind_action("ui_cancel", [KEY_ESCAPE], -1, [JOY_BUTTON_B])
	_bind_action("menu_lb", [KEY_Q], -1, [JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("menu_rb", [KEY_E], -1, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_action("menu_start", [KEY_ENTER, KEY_KP_ENTER], -1, [JOY_BUTTON_START])
	_bind_action("train_dummy", [KEY_F1], -1, [])
	_bind_action("train_reset", [KEY_F2], -1, [JOY_BUTTON_RIGHT_STICK])
	_bind_action("train_trial", [KEY_F3], -1, [])


func _bind_key_with_location(action_name: String, keycode: Key, loc: KeyLocation) -> void:
	var ev_k := InputEventKey.new()
	ev_k.physical_keycode = keycode
	ev_k.location = loc
	InputMap.action_add_event(action_name, ev_k)


## Rebuilds an InputMap action cleanly with the supplied keys, gamepad buttons, and optional axis direction.
func _bind_action(action_name: String, keys: Array, joy_device: int, joy_btns: Array = [], joy_axis: int = -1, axis_val: float = 0.0, deadzone: float = 0.35) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, deadzone)
	else:
		InputMap.action_set_deadzone(action_name, deadzone)
	InputMap.action_erase_events(action_name)

	for k in keys:
		var ev_k := InputEventKey.new()
		ev_k.physical_keycode = k
		InputMap.action_add_event(action_name, ev_k)

	if joy_device >= -1:
		for jb in joy_btns:
			var ev_b := InputEventJoypadButton.new()
			ev_b.device = joy_device
			ev_b.button_index = jb
			InputMap.action_add_event(action_name, ev_b)

		if joy_axis >= 0:
			var ev_a := InputEventJoypadMotion.new()
			ev_a.device = joy_device
			ev_a.axis = joy_axis
			ev_a.axis_value = axis_val
			InputMap.action_add_event(action_name, ev_a)


## Returns true if player_idx's action is held via keyboard, gamepad, solo 1P fallback, or touch overlay.
func is_player_action_pressed(player_idx: int, suffix: String) -> bool:
	if player_idx == 0 and bool(touch_pressed.get(suffix, false)):
		return true
	var prefix := "p1_" if player_idx == 0 else "p2_"
	if Input.is_action_pressed(prefix + suffix):
		return true
	# In 1P modes (VS AI / Training / Arcade): allow natural two-hand keyboard (J K L I U O B V) + Arrow keys!
	if player_idx == 0 and game_mode != GameMode.VS_PLAYER:
		if suffix in ["light", "heavy", "special", "grapple", "block", "super", "ink_act", "burst", "taunt", "dash"]:
			if Input.is_action_pressed("solo_" + suffix):
				return true
		elif suffix in ["left", "right", "up", "down"]:
			if Input.is_action_pressed("p2_" + suffix):
				return true
	return false


## Returns true on the edge frame where player_idx triggered the action across any supported input device.
func is_player_action_just_pressed(player_idx: int, suffix: String) -> bool:
	if player_idx == 0 and bool(touch_just_pressed.get(suffix, false)):
		return true
	var prefix := "p1_" if player_idx == 0 else "p2_"
	if Input.is_action_just_pressed(prefix + suffix):
		return true
	if player_idx == 0 and game_mode != GameMode.VS_PLAYER:
		if suffix in ["light", "heavy", "special", "grapple", "block", "super", "ink_act", "burst", "taunt", "dash"]:
			if Input.is_action_just_pressed("solo_" + suffix):
				return true
		elif suffix in ["left", "right", "up", "down"]:
			if Input.is_action_just_pressed("p2_" + suffix):
				return true
	return false
