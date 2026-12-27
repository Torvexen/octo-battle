class_name AchievementsData
extends RefCounted
## Bilingual (EN/HE) catalog of 16 progression achievements that unlock Champion Gold,
## Neon Abyss (4 achievements), Coral Ghost (8 achievements), and Playable Abyssos.

const TOTAL_ACHIEVEMENTS: int = 16
const NEON_ABYSS_REQ: int = 4
const CORAL_GHOST_REQ: int = 8

static var _cached: Array[Dictionary] = []


## Releases cached achievement definitions during shutdown.
static func clear_static_cache() -> void:
	_cached.clear()


## Returns all 16 achievement definitions in display order.
static func get_all() -> Array[Dictionary]:
	if not _cached.is_empty():
		return _cached
	_cached = [
		{
			"id": "first_blood",
			"icon": "trophy",
			"color": Color("#38bdf8"),
			"title_en": "First Victory",
			"title_he": "ניצחון ראשון",
			"desc_en": "Win any battle against CPU or a rival",
			"desc_he": "נצח בקרב מול מחשב או שחקן",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "combo_8",
			"icon": "power",
			"color": Color("#ffd166"),
			"title_en": "Tentacle Maestro",
			"title_he": "אמן הזרועות",
			"desc_en": "Land an 8-hit combo",
			"desc_he": "בצע קומבו של 8 מכות",
			"reward_tag_en": "Gold",
			"reward_tag_he": "זהב",
		},
		{
			"id": "combo_12",
			"icon": "combo",
			"color": Color("#fb923c"),
			"title_en": "Unstoppable Flow",
			"title_he": "זרימה בלתי עצירה",
			"desc_en": "Land a 12-hit combo",
			"desc_he": "בצע קומבו של 12 מכות",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "parry_3_round",
			"icon": "shield",
			"color": Color("#14b8a6"),
			"title_en": "Reflex Master",
			"title_he": "אלוף ההדיפות",
			"desc_en": "Land 3 Perfect Parries in one match",
			"desc_he": "בצע 3 הדיפות מושלמות בקרב אחד",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "no_block_win",
			"icon": "speed",
			"color": Color("#f43f5e"),
			"title_en": "Fearless Brawler",
			"title_he": "לוחם חסר פחד",
			"desc_en": "Win a round without blocking once",
			"desc_he": "נצח בסיבוב מבלי לחסום כלל",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "perfect_round",
			"icon": "crown",
			"color": Color("#fde047"),
			"title_en": "Untouchable",
			"title_he": "בלתי פגיע",
			"desc_en": "Win a round at 100% HP",
			"desc_he": "נצח בסיבוב עם 100% חיים",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "wall_breaker",
			"icon": "power",
			"color": Color("#f59e0b"),
			"title_en": "Hull Crusher",
			"title_he": "מנפץ הקירות",
			"desc_en": "Break a wall into the Sunken Galleon",
			"desc_he": "שבור קיר אל בטן הספינה הטרופה",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "super_finisher",
			"icon": "star8",
			"color": Color("#a855f7"),
			"title_en": "8-Arm Finale",
			"title_he": "סיום 8 זרועות",
			"desc_en": "KO an opponent with an 8-Arm Super",
			"desc_he": "הכרע יריב בעזרת מתקפת סופר",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "stance_master",
			"icon": "special_orb",
			"color": Color("#2dd4bf"),
			"title_en": "Tactical Octopus",
			"title_he": "תמנון טקטי",
			"desc_en": "Use all 3 arm stances in a win",
			"desc_he": "השתמש בכל 3 העמידות בקרב מנצח",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "streak_5",
			"icon": "combo",
			"color": Color("#4ade80"),
			"title_en": "Apex Predator",
			"title_he": "טורף-על",
			"desc_en": "Reach a 5-win streak",
			"desc_he": "הגע לרצף של 5 ניצחונות",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "survival_5",
			"icon": "shield",
			"color": Color("#06b6d4"),
			"title_en": "Abyss Diver",
			"title_he": "צוללן התהום",
			"desc_en": "Reach Wave 5 in Endless Survival",
			"desc_he": "הגע לגל 5 במצב הישרדות",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "survival_10",
			"icon": "crown",
			"color": Color("#818cf8"),
			"title_en": "Deep Survivor",
			"title_he": "שורד המעמקים",
			"desc_en": "Reach Wave 10 in Endless Survival",
			"desc_he": "הגע לגל 10 במצב הישרדות",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "arcade_clear",
			"icon": "trophy",
			"color": Color("#ffd166"),
			"title_en": "Ocean Champion",
			"title_he": "אלוף האוקיינוס",
			"desc_en": "Clear Arcade mode on any difficulty",
			"desc_he": "סיים את מצב הארקייד בכל רמת קושי",
			"reward_tag_en": "Gold",
			"reward_tag_he": "זהב",
		},
		{
			"id": "arcade_hard_clear",
			"icon": "star",
			"color": Color("#c084fc"),
			"title_en": "Slayer of Abyssos",
			"title_he": "מכניע אביסוס",
			"desc_en": "Clear Arcade on Hard or with 3 fighters",
			"desc_he": "סיים ארקייד בקשה או עם 3 לוחמים",
			"reward_tag_en": "Abyssos",
			"reward_tag_he": "אביסוס",
		},
		{
			"id": "arcade_s_rank",
			"icon": "crown",
			"color": Color("#fef08a"),
			"title_en": "Mythic Rank",
			"title_he": "דירוג אגדי",
			"desc_en": "Earn an S Rank in Arcade mode",
			"desc_he": "השג דירוג S במצב הארקייד",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
		{
			"id": "online_warrior",
			"icon": "speed",
			"color": Color("#10b981"),
			"title_en": "Sea Challenger",
			"title_he": "מתחרה הימים",
			"desc_en": "Complete an Online 1v1 match",
			"desc_he": "השלם קרב אונליין 1v1",
			"reward_tag_en": "",
			"reward_tag_he": "",
		},
	]
	return _cached


## Looks up an achievement dictionary by string ID, returning an empty dictionary if not found.
static func get_by_id(ach_id: String) -> Dictionary:
	for ach in get_all():
		if str(ach.get("id", "")) == ach_id:
			return ach
	return {}
