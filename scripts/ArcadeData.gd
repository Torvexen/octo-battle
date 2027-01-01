class_name ArcadeData
extends RefCounted
## Complete data & generator for Octo Battle's 8-Stage Single-Path Arcade Campaign:
## - Randomized non-repeating progression containing all 7 other fighters + Final Boss Abyssos
## - Destined Rival encounter (Stage 6), Abyss-Touched Gatekeeper (Stage 7), Original Boss Abyssos (Stage 8)
## - 9 Abyssal Blessings (Relics), Pre-Fight Story Dialogues, Character Epilogues & Difficulty Calibration

const TOTAL_STAGES: int = 8

const DESTINED_RIVALS: Dictionary = {
	0: 5, # Titan <-> Terra
	5: 0,
	1: 2, # Spark <-> Mirage
	2: 1,
	3: 4, # Cloud <-> Zephyr
	4: 3,
	6: 7, # Blaze <-> Aqua
	7: 6,
	8: 0, # Abyssos -> Titan
}

const RANK_ORDER: Dictionary = {"C": 1, "B": 2, "A": 3, "S": 4}


## Returns the canonical lore rival fighter ID paired with fighter_id for Arcade Stage 6.
static func get_destined_rival(fighter_id: int) -> int:
	return int(DESTINED_RIVALS.get(fighter_id, (fighter_id + 1) % 8))


## Computes difficulty-calibrated enemy HP/damage multipliers, continues, boss telegraph speed, and continuous ai_skill for a given Arcade depth.
static func get_difficulty_tuning(diff: int, depth: int, is_boss: bool, is_sub_boss: bool) -> Dictionary:
	# Smooth 3-tier calibration across 8 stages (no sudden cliff at Stage 3):
	# EASY: Kid-friendly (gentle skill ramp 0.00 -> 0.46, lower enemy stats, 5 continues, slow 0.95s boss telegraphs)
	# MEDIUM: Balanced for every player (smooth skill ramp 0.32 -> 1.20, fair openings, 3 continues)
	# HARD: Strong challenge for skilled players (skill ramp 1.05 -> 2.05, always beatable, 2 continues)
	var d_f: float = float(depth)
	match diff:
		GameState.AIDifficulty.EASY:
			var sk_e: float = clampf(0.08 + d_f * 0.075, 0.08, 0.60)
			return {
				"ai_diff": GameState.AIDifficulty.EASY,
				"ai_skill": sk_e,
				"hp_mult": 0.95 if is_sub_boss else 0.80 + d_f * 0.02,
				"dmg_mult": 0.84 if is_boss else 0.78,
				"boss_hp": 1480.0,
				"tentacle_telegraph": 0.95,
				"p1_bonus_hp": 100.0,
				"continues": 5,
			}
		GameState.AIDifficulty.HARD:
			var sk_h: float = clampf(0.95 + d_f * 0.12, 0.95, 1.79)
			return {
				"ai_diff": roundi(clampf(sk_h, 0.0, 2.0)),
				"ai_skill": sk_h,
				"hp_mult": 1.06 if is_sub_boss else 0.95 + d_f * 0.015,
				"dmg_mult": 1.06 if is_boss else 1.02,
				"boss_hp": 1850.0,
				"tentacle_telegraph": 0.60,
				"p1_bonus_hp": 0.0,
				"continues": 3,
			}
		_:
			var sk_m: float = clampf(0.36 + d_f * 0.11, 0.36, 1.13)
			return {
				"ai_diff": roundi(clampf(sk_m, 0.0, 2.0)),
				"ai_skill": sk_m,
				"hp_mult": 1.02 if is_sub_boss else 0.90 + d_f * 0.018,
				"dmg_mult": 1.0 if is_boss else 0.98,
				"boss_hp": 1720.0,
				"tentacle_telegraph": 0.74,
				"p1_bonus_hp": 40.0,
				"continues": 3,
			}


## Generates an 8-stage single-path campaign ordering all 7 opponents plus Boss Abyssos at Stage 8.
static func generate_run_tree(player_id: int) -> Array[Dictionary]:
	var rival_id: int = get_destined_rival(player_id)
	var pool: Array[int] = []
	for id in range(8):
		if id != player_id and id != rival_id:
			pool.append(id)
	pool.shuffle()

	var stage3_mod: String = "charged_tide" if randi() % 2 == 0 else "surge_speed"
	var stage5_mod: String = "high_stakes" if randi() % 2 == 0 else "iron_guard"
	var rival_stage: int = GameState.StageId.SUNKEN_TEMPLE if (rival_id % 2 == 0) else GameState.StageId.ABYSSAL_TRENCH

	return [
		{
			"depth": 0, "depth_m": "-40m",
			"fighter_id": pool[0], "stage_id": GameState.StageId.CORAL_REEF,
			"kind": "normal", "modifier": "", "rare_reward": false,
			"is_sub_boss": false, "is_boss": false, "bgm": "stage_0",
			"title_he": "שלב 1: שונית הפתיחה", "title_en": "Stage 1: Coral Outskirts",
		},
		{
			"depth": 1, "depth_m": "-260m",
			"fighter_id": pool[1], "stage_id": GameState.StageId.CORAL_REEF,
			"kind": "normal", "modifier": "", "rare_reward": false,
			"is_sub_boss": false, "is_boss": false, "bgm": "stage_0",
			"title_he": "שלב 2: לגונת הזרמים", "title_en": "Stage 2: Current Lagoon",
		},
		{
			"depth": 2, "depth_m": "-540m",
			"fighter_id": pool[2], "stage_id": GameState.StageId.SUNKEN_TEMPLE,
			"kind": "trial", "modifier": stage3_mod, "rare_reward": false,
			"is_sub_boss": false, "is_boss": false, "bgm": "stage_1",
			"title_he": "שלב 3: חורבות גועשות", "title_en": "Stage 3: Sunken Ruins",
		},
		{
			"depth": 3, "depth_m": "-920m",
			"fighter_id": pool[3], "stage_id": GameState.StageId.SUNKEN_TEMPLE,
			"kind": "normal", "modifier": "", "rare_reward": false,
			"is_sub_boss": false, "is_boss": false, "bgm": "stage_1",
			"title_he": "שלב 4: מקדש אטלנטיס", "title_en": "Stage 4: Sunken Temple",
		},
		{
			"depth": 4, "depth_m": "-1,420m",
			"fighter_id": pool[4], "stage_id": GameState.StageId.ABYSSAL_TRENCH,
			"kind": "trial", "modifier": stage5_mod, "rare_reward": false,
			"is_sub_boss": false, "is_boss": false, "bgm": "stage_2",
			"title_he": "שלב 5: שבר המעמקים", "title_en": "Stage 5: Abyssal Rift",
		},
		{
			"depth": 5, "depth_m": "-2,050m",
			"fighter_id": rival_id, "stage_id": rival_stage,
			"kind": "rival", "modifier": "", "rare_reward": true,
			"is_sub_boss": false, "is_boss": false, "bgm": "arcade_rival",
			"title_he": "שלב 6: היריב המושבע", "title_en": "Stage 6: Destined Rival",
		},
		{
			"depth": 6, "depth_m": "-2,950m",
			"fighter_id": pool[5], "stage_id": GameState.StageId.ABYSSAL_TRENCH,
			"kind": "sub_boss", "modifier": "iron_guard", "rare_reward": false,
			"is_sub_boss": true, "is_boss": false, "bgm": "arcade_rival",
			"title_he": "שלב 7: שומר השער (אחוז-תהום)", "title_en": "Stage 7: Abyss-Touched Gatekeeper",
		},
		{
			"depth": 7, "depth_m": "-4,000m",
			"fighter_id": 99, "stage_id": GameState.StageId.KRAKEN_THRONE,
			"kind": "boss", "modifier": "", "rare_reward": false,
			"is_sub_boss": false, "is_boss": true, "bgm": "boss",
			"title_he": "גמר: כס התהום", "title_en": "FINALE: Kraken's Throne",
		},
	]


## Returns true for stages that award an Abyssal Blessing draft (Stages 2, 4, and 6 -> indices 1, 3, 5).
static func grants_relic_after_stage(stage_idx: int) -> bool:
	## Milestones after Stages 2, 4, and 6 (3 meaningful drafts per 8-stage run, zero bloat).
	return stage_idx in [1, 3, 5]


## Returns localized title, description, and accent color for an Arcade Trial stage modifier ID.
static func get_modifier_info(mod_id: String) -> Dictionary:
	match mod_id:
		"charged_tide":
			return {
				"name_he": "זרם טעון (+40% דיו)",
				"name_en": "Charged Current (+40% Ink)",
				"desc_he": "שני הלוחמים צוברים דיו מהר יותר לקרבות סופר תכופים.",
				"desc_en": "Both fighters gain +40% faster Ink regen for frequent Super clashes.",
				"col": Color("#38bdf8"),
			}
		"surge_speed":
			return {
				"name_he": "מערבולת מהירה (+14% מהירות)",
				"name_en": "Riptide Surge (+14% Speed)",
				"desc_he": "תנועה וסילון מואצים לשני הצדדים ובונוס ניקוד.",
				"desc_en": "14% faster movement and Jet Dashes for both fighters plus bonus score.",
				"col": Color("#2dd4bf"),
			}
		"high_stakes":
			return {
				"name_he": "תהום לוהטת (+15% נזק)",
				"name_en": "Abyssal Heat (+15% Power)",
				"desc_he": "כל פגיעה מכאיבה יותר לשני הצדדים בקרב קצר ומסוכן.",
				"desc_en": "Both fighters deal +15% damage in a high-stakes duel.",
				"col": Color("#fb923c"),
			}
		"iron_guard":
			return {
				"name_he": "לחץ קרקעית (+15% חיים ליריב)",
				"name_en": "Deep Pressure (+15% Foe HP)",
				"desc_he": "יריב מחוזק עם +15% עמידות מעמקים. פרקו את ההגנה שלו.",
				"desc_en": "Fortified opponent with +15% deep-sea endurance. Break their guard.",
				"col": Color("#c084fc"),
			}
	return {"name_he": "", "name_en": "", "desc_he": "", "desc_en": "", "col": Color("#38bdf8")}


## Returns the full catalog of 9 Abyssal Blessings (Relics) available during Arcade milestone drafts.
static func get_all_relics() -> Array[Dictionary]:
	return [
		{
			"id": "tide_heart",
			"name_he": "לב הגאות",
			"name_en": "Heart of the Tide",
			"stat_short_he": "+150 חיים",
			"stat_short_en": "+150 HP",
			"desc_he": "חיים מרביים גבוהים יותר לכל שאר המסע",
			"desc_en": "+150 Max HP for the rest of the run",
			"icon": "heart",
			"tag": "CORE",
			"color": Color("#4ade80"),
			"rare": false,
			"bonus_hp": 150.0,
		},
		{
			"id": "titan_grip",
			"name_he": "אחיזת הלווייתן",
			"name_en": "Leviathan Might",
			"stat_short_he": "+12% נזק",
			"stat_short_en": "+12% DMG",
			"desc_he": "מכות ומתקפות סופר חזקות יותר",
			"desc_en": "+12% Damage on all strikes and Supers",
			"icon": "power",
			"tag": "CORE",
			"color": Color("#fb923c"),
			"rare": false,
			"dmg_mult": 0.12,
		},
		{
			"id": "storm_fins",
			"name_he": "תנופת הסופה",
			"name_en": "Tempest Fins",
			"stat_short_he": "+12% מהירות",
			"stat_short_en": "+12% SPD",
			"desc_he": "תנועה וסילון זריזים יותר בקרב",
			"desc_en": "+12% Move and Jet Dash speed",
			"icon": "speed",
			"tag": "CORE",
			"color": Color("#22d3ee"),
			"rare": false,
			"speed_mult": 0.12,
		},
		{
			"id": "ink_well",
			"name_he": "מעיין הדיו",
			"name_en": "Abyssal Ink Well",
			"stat_short_he": "+28% דיו",
			"stat_short_en": "+28% INK",
			"desc_he": "טעינת דיו מואצת + 35 דיו בתחילת סיבוב",
			"desc_en": "+28% Ink gain & start rounds with +35 Ink",
			"icon": "ink",
			"tag": "CORE",
			"color": Color("#38bdf8"),
			"rare": false,
			"ink_mult": 0.28,
			"start_ink": 35.0,
		},
		{
			"id": "coral_aegis",
			"name_he": "שריון האלמוג",
			"name_en": "Coral Aegis",
			"stat_short_he": "הגנה והדיפה",
			"stat_short_en": "-40% CHIP",
			"desc_he": "פחות נזק חסימה וחלון הדיפה רחב יותר",
			"desc_en": "40% less block chip & +0.06s Parry window",
			"icon": "shield",
			"tag": "CORE",
			"color": Color("#a78bfa"),
			"rare": false,
			"chip_mult": -0.40,
			"parry_bonus": 0.06,
		},
		{
			"id": "riptide_edge",
			"name_he": "זרימת קומבו",
			"name_en": "Riptide Momentum",
			"stat_short_he": "+4% לקומבו",
			"stat_short_en": "+4% COMBO",
			"desc_he": "כל פגיעה ברצף מגדילה את הנזק",
			"desc_en": "Each consecutive combo hit deals +4% damage",
			"icon": "combo",
			"tag": "CORE",
			"color": Color("#f472b6"),
			"rare": false,
			"combo_bonus": 0.04,
		},
		{
			"id": "vampiric_super",
			"name_he": "דם המעמקים",
			"name_en": "Primordial Renewal",
			"stat_short_he": "ריפוי בסופר",
			"stat_short_en": "SUPER HEAL",
			"desc_he": "נדיר! מתקפת סופר 8-זרועות מרפאת 14% חיים",
			"desc_en": "RARE! 8-Arm Super restores 14% Max HP",
			"icon": "heal",
			"tag": "RARE",
			"color": Color("#ffd166"),
			"rare": true,
			"super_heal_pct": 0.14,
		},
		{
			"id": "burst_spark",
			"name_he": "מגן הזהב",
			"name_en": "Golden Shell",
			"stat_short_he": "שריון +115 חיים",
			"stat_short_en": "ARMOR +115 HP",
			"desc_he": "נדיר! פותח כל סיבוב עם שריון-על ו-+115 חיים",
			"desc_en": "RARE! Start rounds with 1 Armor + 115 Max HP",
			"icon": "crown",
			"tag": "RARE",
			"color": Color("#facc15"),
			"rare": true,
			"bonus_hp": 115.0,
			"round_armor": true,
		},
		{
			"id": "abyss_overdrive",
			"name_he": "עוצמת התהום",
			"name_en": "Abyss Overdrive",
			"stat_short_he": "+8% נזק / +25% דיו",
			"stat_short_en": "+8% DMG / +25% INK",
			"desc_he": "נדיר! שילוב מאוזן של נזק מוגבר וטעינת דיו",
			"desc_en": "RARE! Balanced boost to Attack Power & Ink",
			"icon": "star",
			"tag": "RARE",
			"color": Color("#34d399"),
			"rare": true,
			"dmg_mult": 0.08,
			"ink_mult": 0.25,
		},
	]


## Samples up to 3 unowned Abyssal Blessings for a milestone draft, guaranteeing variety across rarities.
static func roll_relic_choices(owned: Array, rare_boost: bool) -> Array[Dictionary]:
	var owned_ids: Array[String] = []
	for r in owned:
		owned_ids.append(str(r.get("id", "")))
	var rares: Array[Dictionary] = []
	var cores: Array[Dictionary] = []
	for rel in get_all_relics():
		var rid: String = str(rel["id"])
		if rid in owned_ids:
			continue
		if bool(rel.get("rare", false)):
			rares.append(rel)
		else:
			cores.append(rel)
	rares.shuffle()
	cores.shuffle()

	var picks: Array[Dictionary] = []
	if rare_boost:
		# Milestone 3 (Stage 6 Rival): guarantee up to 2 Rare Keystones + Core variety
		while picks.size() < 2 and not rares.is_empty():
			picks.append(rares.pop_front())
		for item in cores:
			if picks.size() >= 3:
				break
			picks.append(item)
		for item in rares:
			if picks.size() >= 3:
				break
			picks.append(item)
	else:
		# Earlier milestones (Stages 2 & 4): 2 Core + 1 optional Rare mix
		for item in cores:
			if picks.size() >= 2:
				break
			picks.append(item)
		var rest: Array[Dictionary] = []
		for i in range(picks.size(), cores.size()):
			rest.append(cores[i])
		rest.append_array(rares)
		rest.shuffle()
		for item in rest:
			if picks.size() >= 3:
				break
			picks.append(item)
	return picks


## Aggregates all collected Abyssal Blessing multipliers and flags into a single stat summary for Fighter.apply_arcade_modifiers.
static func summarize_relic_bonuses(relics: Array) -> Dictionary:
	var out: Dictionary = {
		"bonus_hp": 0.0,
		"ink_mult": 1.0,
		"start_ink": 0.0,
		"speed_mult": 1.0,
		"dmg_mult": 1.0,
		"chip_mult": 1.0,
		"parry_bonus": 0.0,
		"super_heal_pct": 0.0,
		"round_armor": false,
		"combo_bonus": 0.0,
	}
	for r in relics:
		out["bonus_hp"] = float(out["bonus_hp"]) + float(r.get("bonus_hp", 0.0))
		out["ink_mult"] = float(out["ink_mult"]) + float(r.get("ink_mult", 0.0))
		out["start_ink"] = float(out["start_ink"]) + float(r.get("start_ink", 0.0))
		out["speed_mult"] = float(out["speed_mult"]) + float(r.get("speed_mult", 0.0))
		out["dmg_mult"] = float(out["dmg_mult"]) + float(r.get("dmg_mult", 0.0))
		out["chip_mult"] = maxf(0.15, float(out["chip_mult"]) + float(r.get("chip_mult", 0.0)))
		out["parry_bonus"] = float(out["parry_bonus"]) + float(r.get("parry_bonus", 0.0))
		out["super_heal_pct"] = float(out["super_heal_pct"]) + float(r.get("super_heal_pct", 0.0))
		out["combo_bonus"] = float(out["combo_bonus"]) + float(r.get("combo_bonus", 0.0))
		if bool(r.get("round_armor", false)):
			out["round_armor"] = true
	return out


## Builds localized pre-fight narrative dialogue lines tailored to the current Arcade node and rival.
static func get_prefight_dialogue(player_id: int, node: Dictionary) -> Array[Dictionary]:
	var fid: int = int(node.get("fighter_id", 1))
	var kind: String = str(node.get("kind", "normal"))

	# 1. Final Boss - Unique Confrontation for each of the 8 Octopuses vs Abyssos!
	if kind == "boss" or fid == 99:
		match player_id:
			0: # Titan
				return [
					{"speaker": "p2", "text_he": "תמנון קטן מסרט הזהב... האם זרועותיך יחזיקו את כובד הכס הקדמון?", "text_en": "Little guardian in gold... can your arms shoulder the weight of the Primordial Throne?"},
					{"speaker": "p1", "text_he": "שמונה זרועות של כבוד הפסיפיק לעולם לא נסוגות. תתכונן לקרב, אביסוס!", "text_en": "The Pacific's might never yields. Raise your crown and face me, Abyssos!"},
					{"speaker": "p2", "text_he": "מצוין. נראה אם אבן ואומץ יעמדו בזעם התהום!", "text_en": "Then come. Let us test your resolve against the wrath of the abyss."},
				]
			1: # Spark
				return [
					{"speaker": "p2", "text_he": "ניצוץ זעיר מעז להאיר את החשיכה שלי? אדרוך על הטבעות שלך!", "text_en": "A tiny glowing spark dares enter my dark sanctum? I will snuff out your rings!"},
					{"speaker": "p1", "text_he": "אתה ענק, אביסוס. אבל אני מהיר יותר משלוש העיניים שלך.", "text_en": "You're huge, Abyssos. I'll hit you five times before all three eyes blink."},
				]
			2: # Mirage
				return [
					{"speaker": "p2", "text_he": "אמן הצללים... אין מחסה מתחת לעין השלישית של התהום!", "text_en": "Master of illusions... there is nowhere to hide beneath the Third Eye of the Abyss!"},
					{"speaker": "p1", "text_he": "שליטים חושבים שהם רואים הכל, עד שהלהב מגיע מאחורי הגב.", "text_en": "Tyrants always think they see everything, until a shadow strikes from behind."},
				]
			3: # Cloud
				return [
					{"speaker": "p2", "text_he": "ייצור מוזר מן המעמקים הרכים... מה מחפש חולמני כמוך בכס הברזל?", "text_en": "Gentle drifter of the deep... what business does a dreamer have before the Throne of Bone?"},
					{"speaker": "p1", "text_he": "גם בועה שקטה יכולה לשאת כוח של סערה כשנלחמים למען הבית!", "text_en": "Even the softest bubble carries the crushing pressure of the deep when protecting home!"},
				]
			4: # Zephyr
				return [
					{"speaker": "p2", "text_he": "כאן בתחתית האוקיינוס אין רוח ואין שמיים. רק אבן ודיו.", "text_en": "Four thousand meters below the waves there is no sky and no wind. Only stone and ink."},
					{"speaker": "p1", "text_he": "הרוח שלי נולדת מהזרמים עצמם. אני אסחוף את הכס שלך בסופה!", "text_en": "My gales are born from the ocean currents themselves. Watch me lift your throne skyward!"},
				]
			5: # Terra
				return [
					{"speaker": "p2", "text_he": "אבני הקריסטל שעל גבך נולדו מסדקי הממלכה שלי, שומרת הסלע.", "text_en": "Those emerald crystals upon your shell were forged from my very rift, Earth Keeper."},
					{"speaker": "p1", "text_he": "אז הגיע הזמן שהתכשיט והכתר יחזרו לאיזון. הסלע שלי לא יישבר!", "text_en": "Then it is time the rift returned to balance. No void tentacle can shatter living granite!"},
				]
			6: # Blaze
				return [
					{"speaker": "p2", "text_he": "לוהט ופזיז! המים הקפואים של הכס הזה יכבו את להבתך לנצח!", "text_en": "Hot-blooded upstart! The freezing trench around this throne will quench your fire forever!"},
					{"speaker": "p1", "text_he": "כבה אותי אם אתה יכול! חום הדרקון שלי רותח חזק יותר מכל אוקיינוס!", "text_en": "Try putting me out! My magma burns hotter than the deep trench itself!"},
				]
			_: # Aqua
				return [
					{"speaker": "p2", "text_he": "נסיכת הזרמים... באת לטעון לכתר האוקיינוס העתיק?", "text_en": "Mistress of the Waves... have you come to reclaim the Ancient Crown of the Seas?"},
					{"speaker": "p1", "text_he": "הים שייך לכולם, לא לשליט אכזר בתהום. הצונאמי שלי יטהר את הכס!", "text_en": "The oceans belong to life, not a tyrant in the dark. My tides will wash your reign away!"},
				]

	# 2. Destined Rival Matchups (Stage 4)!
	if kind == "rival":
		if (player_id == 6 and fid == 7) or (player_id == 7 and fid == 6):
			return [
				{"speaker": "p1", "text_he": "אש מול מים. ידעתי שדרכינו יצטלבו בעומק הזה.", "text_en": "Fire against Water. I knew our currents would collide down here."},
				{"speaker": "p2", "text_he": "רק אחד מאיתנו יירד לשלב הסופי. תראה לי את כל מה שיש לך!", "text_en": "Only one of us gets to descend to the throne. Give me everything you've got!"},
			]
		elif (player_id == 0 and fid == 5) or (player_id == 5 and fid == 0):
			return [
				{"speaker": "p1", "text_he": "כוח פראי מול שריון סלע עתיק. קרב הענקים מתחיל.", "text_en": "Ocean brawn against living granite. Let's settle this."},
				{"speaker": "p2", "text_he": "לא אזוז מילימטר. בוא נבדוק מי נשבר ראשון!", "text_en": "I will not yield a single inch. Let us see whose shell cracks first!"},
			]
		elif (player_id == 1 and fid == 2) or (player_id == 2 and fid == 1):
			return [
				{"speaker": "p1", "text_he": "אשליות או ברק טהור. רק מהירות אמיתית מנצחת כאן.", "text_en": "Mirage tricks against pure lightning. Only real reflexes survive."},
				{"speaker": "p2", "text_he": "נסה לתפוס את הצל שלי... אם תצליח לראות איפה אני בכלל.", "text_en": "Try hitting my shadow first, if you can tell which one is real."},
			]
		else:
			return [
				{"speaker": "p1", "text_he": "שני אדוני הזרמים האוויריים. הגיע הזמן לקרב באוויר.", "text_en": "Two masters of sky and current. Time for an aerial showdown."},
				{"speaker": "p2", "text_he": "אין קרקע שיכולה לעצור אותנו. בוא נרקוד בין המערבולות!", "text_en": "No seafloor can anchor us. Let's dance across the whirlpool!"},
			]

	# 3. Stage 5 Abyss-Touched Gatekeeper
	if kind == "sub_boss":
		return [
			{"speaker": "narrator", "text_he": "בשער האחרון שלפני כס התהום, אפלת המעמקים אוחזת ביריב שלפניך...", "text_en": "At the final gate before the throne, dark abyssal energy surges through the guardian ahead..."},
			{"speaker": "p2", "text_he": "איש לא עובר לכס של אביסוס! עצור כאן ועכשיו!", "text_en": "None shall pass into Abyssos's sanctum! Your journey ends at this gate!"},
			{"speaker": "p1", "text_he": "עברתי יותר מדי כדי לעצור עכשיו. זוז מהדרך!", "text_en": "I've dived too deep to turn back now. Step aside!"},
		]

	# 4. Stages 1-3 Atmospheric Banter
	var lines: Array[Dictionary] = []
	var mod_id: String = str(node.get("modifier", ""))
	if mod_id != "":
		var minfo: Dictionary = get_modifier_info(mod_id)
		lines.append({
			"speaker": "narrator",
			"text_he": "תנאי זירה: %s. %s" % [str(minfo["name_he"]), str(minfo["desc_he"])],
			"text_en": "Arena Condition: %s. %s" % [str(minfo["name_en"]), str(minfo["desc_en"])],
		})
	lines.append({
		"speaker": "p2",
		"text_he": "הגעת לעומק %s מ', אבל כאן המים שייכים לי!" % str(node.get("depth_m", "")).replace("-", "").replace("m", ""),
		"text_en": "You've reached %s, challenger. These waters are mine." % str(node.get("depth_m", "")),
	})
	lines.append({
		"speaker": "p1",
		"text_he": "זה רק עוד צעד בדרך לקראקן הקדמון. קדימה!",
		"text_en": "Just one more step toward the Primordial Kraken. Let's go!",
	})
	return lines


## Returns the localized champion epilogue title and story text for fighter_id upon defeating Abyssos.
static func get_ending(fighter_id: int) -> Dictionary:
	match fighter_id:
		0:
			return {
				"title_he": "שומר שבעת הימים",
				"title_en": "Guardian of the Seven Seas",
				"story_he": "כשאביסוס נכנע לכוח שמונה הזרועות, שערי האלמוגים נפתחו באור זהוב.\nטיטאן החזיר את הכתר העתיק לשונית והפך לסמל של אומץ, סבלנות וצדק לכל יצורי הים.",
				"story_en": "As Abyssos yielded to the force of eight mighty arms, the deep coral gates blazed with golden light.\nTitan restored peace to the ocean depths, remembered forever as a symbol of honor and unbreakable resolve.",
			}
		1:
			return {
				"title_he": "אלוף הבזק האגדי",
				"title_en": "Champion of Lightning Speed",
				"story_he": "בהבזק כחול מסנוור, הוכיח ספארק שאפילו מלך המעמקים לא יכול להדביק מהירות אמיתית.\nשוניות האוקיינוס מוארות כעת באור טבעותיו הזוהרות, והגביע החדש כבר אצלו בזרוע.",
				"story_en": "In a blinding flash of neon blue, Spark proved that even an ancient colossus cannot match pure velocity.\nAcross every reef, songs celebrate the tiniest champion to conquer the four-thousand-meter abyss.",
			}
		2:
			return {
				"title_he": "האגדה שבין הצללים",
				"title_en": "Legend in the Shadows",
				"story_he": "רגע אחד עמד כס התהום על תילו. ברגע הבא נותרו רק עשן סגול וטביעת זרוע זהובה.\nמיראז' נעלם חזרה אל תוך הזרמים והותיר את המעמקים חופשיים, בלי שאף אחד יגלה את סודו.",
				"story_en": "One moment the Kraken's Throne stood defiant. The next, only violet mist and a gleaming trophy remained.\nMirage vanished back into the currents, freeing the deep ocean without leaving a single trace behind.",
			}
		3:
			return {
				"title_he": "חולם הבועות והתקווה",
				"title_en": "Dreamer of the Abyssal Sky",
				"story_he": "עם חיוך שליו ובועות קסומות, המיס קלאוד את זעמו של אביסוס והביא שלווה לתהום הקרה.\nחבריו מן המים הרדודים מביטים למעלה בגאווה. אפילו הלוחם הכי רך יכול לגעת בכוכבים.",
				"story_en": "With gentle grace and iridescent bubbles, Cloud calmed the furious abyss and brought harmony back below.\nFrom coral beds to midnight trenches, all creatures learned that kindness and strength swim together.",
			}
		4:
			return {
				"title_he": "סערה חופשית באוקיינוס",
				"title_en": "Master of the Endless Gale",
				"story_he": "משבים עוצמתיים פרצו את דממת הקרקעית ושחררו את זרמי הים הקפואים לחופשי.\nזפיר עולה בחזרה אל הגלים העליונים כמנצח בלתי מנוצח של הרוחות והמצולות.",
				"story_en": "Spiraling tempests shattered the silence of the trench, setting every frozen deep-sea current free.\nZephyr ascended toward sunlit waves as the undefeated master of both sky and sea.",
			}
		5:
			return {
				"title_he": "שומרת האזמרגד הנצחית",
				"title_en": "Eternal Emerald Sovereign",
				"story_he": "קריסטלים ירוקים צמחו סביב כס התהום והרגיעו את הסדקים הגעשיים של קרקעית הים.\nטרה הוכיחה שהסלע העתיק חזק מכל סערה, והעניקה לאוקיינוס עידן חדש של יציבות.",
				"story_en": "Radiant emerald crystals bloomed across the sunken cathedral, sealing the raging magma fissures below.\nTerra proved living stone outlasts every storm, ushering in a new age of peace across the ocean floor.",
			}
		6:
			return {
				"title_he": "להבת הדרקון של המעמקים",
				"title_en": "Abyssal Dragon Sovereign",
				"story_he": "שאגת אינפרנו הבהירה לתהום כולה ששום מים קפואים לא יכולים לכבות לב בוער.\nבלייז ניצב על הכס הלוהט כאלוף הבלתי מעורער וחימם את קרקעית הים בקרני ניצחון.",
				"story_en": "Blaze's Dragon Inferno lit up the midnight trench, proving freezing abyssal darkness can never quench true passion.\nStanding victorious atop the Throne of Bone, his magma crown shines like an underwater sun.",
			}
		8:
			return {
				"title_he": "שליט הכס המחודש",
				"title_en": "Sovereign Reborn",
				"story_he": "אביסוס הביס את ההשתקפות הקדמונית של עצמו והותיר את זעם המעמקים מאחור.\nהכתר של שמונה הימים שייך כעת ללוחם חכם ומאוזן השומר על השלום שבין השונית לתהום.",
				"story_en": "Abyssos conquered the echo of his own primordial wrath, forging a new era beneath the crushing deep.\nStanding atop the throne as a disciplined champion, he now guards the fragile peace between reef and trench.",
			}
		_:
			return {
				"title_he": "מלכת הגאות והצונאמי",
				"title_en": "Empress of the Tidal Crown",
				"story_he": "נחשול טהור וצלול שטף את אפלת כס התהום והשיב לאוקיינוס את האיזון העתיק שלו.\nאקווה מחזירה את כתרה אל מקדש הזרמים, מובילה את הימים בהרמוניה מושלמת.",
				"story_en": "A radiant tsunami swept away centuries of abyssal shadow, restoring sacred balance to every ocean depth.\nAqua brings the ancient crown back to the Sunlit Reefs, guiding the tides in timeless harmony.",
			}


## Computes final S/A/B/C Arcade run rank from total score, continues used, and difficulty preset.
static func compute_rank(score: int, continues_used: int, diff: int) -> String:
	var s_thresh: int = 11200 if diff == GameState.AIDifficulty.EASY else (12800 if diff == GameState.AIDifficulty.MEDIUM else 14200)
	var a_thresh: int = 8200 if diff == GameState.AIDifficulty.EASY else 9500
	if continues_used == 0 and score >= s_thresh:
		return "S"
	if continues_used <= 1 and score >= a_thresh:
		return "A"
	if score >= 5600 or continues_used <= 2:
		return "B"
	return "C"


## Projects a full 8-stage Arcade rank from partial run progress so the top timeline shows live S/A/B/C pace.
static func compute_projected_rank(score: int, stages_cleared: int, continues_used: int, diff: int) -> String:
	if stages_cleared <= 0 and score <= 0:
		return "--"
	var projected: int = int(roundf(float(score) * (8.0 / float(maxi(stages_cleared, 1)))))
	return compute_rank(projected, continues_used, diff)


## Returns localized arena hazard label, accent color, and vector icon name for a battle stage.
static func get_stage_hazard_info(stage_id: int) -> Dictionary:
	match stage_id:
		GameState.StageId.CORAL_REEF:
			return {"name_en": "Thermal Vents", "name_he": "פתחי גייזר תרמיים", "col": Color("#38bdf8"), "icon": "speed"}
		GameState.StageId.SUNKEN_TEMPLE:
			return {"name_en": "Breakable Pillars", "name_he": "עמודים שבירים", "col": Color("#2dd4bf"), "icon": "shield"}
		GameState.StageId.ABYSSAL_TRENCH:
			return {"name_en": "Riptide Currents", "name_he": "זרמי מעמקים", "col": Color("#60a5fa"), "icon": "ink"}
		GameState.StageId.KRAKEN_THRONE:
			return {"name_en": "Volatile Void Crystals", "name_he": "קריסטלי ריק נפיצים", "col": Color("#c084fc"), "icon": "power"}
	return {"name_en": "Open Reef", "name_he": "שונית פתוחה", "col": Color("#38bdf8"), "icon": "star"}


## Returns a concise 1-line tactical matchup tip (trait + counterplay) for each opponent fighter ID.
static func get_matchup_tip(fighter_id: int) -> Dictionary:
	match fighter_id:
		0: # Titan
			return {
				"en": "Respect his armored swings up close. Keep mid-range and jump over Bull Rush.",
				"he": "כבד את המכות המשוריינות מקרוב. שמור טווח בינוני ודלג מעל ההסתערות.",
			}
		1: # Spark
			return {
				"en": "Block low against his 5-hit blitz, then strike back right after the finisher.",
				"he": "חסימה נמוכה עוצרת את הרצף המהיר שלו. החזר מכה מיד כשהוא מסיים.",
			}
		2: # Mirage
			return {
				"en": "Don't rush blindly at the ink decoy. Wait for it to pop before chasing Mirage.",
				"he": "אל תרוץ ישר לתוך בובת הדיו. חכה שתתפוצץ ואז תלחץ על מיראז'.",
			}
		3: # Cloud
			return {
				"en": "Once Cloud floats high, hit him early with anti-airs to stop his bubble volley.",
				"he": "כשהוא עולה לריחוף, קטע אותו מוקדם במכה כלפי מעלה לפני מטח הבועות.",
			}
		4: # Zephyr
			return {
				"en": "Let his wind bursts hit your guard and punish him the moment he lands.",
				"he": "ספוג את מכות הרוח על המגן והכה מיד ברגע שהוא נוחת.",
			}
		5: # Terra
			return {
				"en": "Avoid tossing raw projectiles into his crystal shield. Pressure him up close.",
				"he": "הימנע מירי ישר על מגן הקריסטל שלו. עדיף לצמצם טווח ולפרוץ מקרוב.",
			}
		6: # Blaze
			return {
				"en": "Keep an eye on his heat gauge. Close the distance before he earns a free EX.",
				"he": "שים לב למד החום שלו. כדאי ללחוץ מקרוב לפני שיגיע ל-EX חינם.",
			}
		7: # Aqua
			return {
				"en": "Catch her low hydro slide with a crouch sweep or a well-timed grab.",
				"he": "מכה נמוכה או לפיתה בזמן עוצרות היטב את גלישת הגאות הנמוכה שלה.",
			}
		_: # Boss Abyssos (99)
			return {
				"en": "Watch the glowing floor runes before the tentacles erupt, and punish Void Orbs.",
				"he": "עקוב אחרי סימני הרצפה לפני שהזרועות מזנקות, ותקוף בזמן כדורי האופל.",
			}
