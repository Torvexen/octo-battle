class_name BattleIntros
extends RefCounted
## Injustice 2-inspired 3-Act Pre-Fight Cinematic Entrance director:
## - Act 1 (0.00..1.40s): Solo zoomed spotlight on P1's signature 3-beat arrival, nameplate & opening line
## - Act 2 (1.40..2.80s): Solo zoomed spotlight on P2's signature arrival, nameplate & matchup reply
## - Act 3 (2.80..3.50s): Face-Off zoom-out, dual guard snap, letterbox retract -> ROUND 1 FIGHT!
## Reuses GameState.tex_* painted VFX & BattleCinematics Sumi-e wash (zero extra image assets).
## Uses GameState.visual_rng exclusively to preserve 100% deterministic gameplay replays.

const ACT1_END: float = 1.40
const ACT2_END: float = 2.80
const TOTAL_DUR: float = 3.50
const SKIP_GRACE: float = 0.28

const TITLES_EN: Dictionary = {
	"titan": {"name": "TITAN", "sub": "ABYSSAL BRAWLER"},
	"spark": {"name": "SPARK", "sub": "VOLT STRIKER"},
	"mirage": {"name": "MIRAGE", "sub": "INK PHANTOM"},
	"cloud": {"name": "CLOUD", "sub": "DRIFT MYSTIC"},
	"zephyr": {"name": "ZEPHYR", "sub": "GALE RONIN"},
	"terra": {"name": "TERRA", "sub": "STONE WARDEN"},
	"blaze": {"name": "BLAZE", "sub": "MAGMA FURY"},
	"aqua": {"name": "AQUA", "sub": "TIDE DUELIST"},
	"kraken": {"name": "ABYSSOS", "sub": "PRIMORDIAL KRAKEN"},
}

const TITLES_HE: Dictionary = {
	"titan": {"name": "טיטאן", "sub": "מתאבק המעמקים"},
	"spark": {"name": "ספארק", "sub": "מכת ברק"},
	"mirage": {"name": "מיראז'", "sub": "צל הדיו"},
	"cloud": {"name": "קלאוד", "sub": "מרחף הערפל"},
	"zephyr": {"name": "זפיר", "sub": "סייף הרוחות"},
	"terra": {"name": "טרה", "sub": "שומר הסלע"},
	"blaze": {"name": "בלייז", "sub": "זעם הלבה"},
	"aqua": {"name": "אקווה", "sub": "לוחמת הגאות"},
	"kraken": {"name": "אביסוס", "sub": "הקראקן הקדמון"},
}

const OPENERS_EN: Dictionary = {
	"titan": "Eight arms. Zero mercy. Step up.",
	"spark": "Blink once and you're already fried.",
	"mirage": "Which shadow strikes first? Guess.",
	"cloud": "Easy now... even bubbles hide a storm.",
	"zephyr": "The current bends to the faster blade.",
	"terra": "Carved in stone. You won't move me.",
	"blaze": "Hope you like your ocean boiling.",
	"aqua": "Flow like water. Break like a wave.",
	"kraken": "Kneel. The trench claims all kings.",
}

const OPENERS_HE: Dictionary = {
	"titan": "שמונה זרועות. אפס רחמים. בוא נראה אותך.",
	"spark": "תמצמץ פעם אחת וכבר תתחשמל.",
	"mirage": "איזה צל תוקף ראשון? נחש.",
	"cloud": "רגוע... גם הבועות מסתירות סערה.",
	"zephyr": "הזרם נשמע ללהב המהיר יותר.",
	"terra": "חצוב באבן. לא תזיז אותי מכאן.",
	"blaze": "מקווה שאתה אוהב את האוקיינוס רותח.",
	"aqua": "לזרום כמו מים. לשבור כמו גל.",
	"kraken": "כרע ברך. התהום לוקחת את כל המלכים.",
}

const REPLIES_EN: Dictionary = {
	"titan": "Big talk. Let's settle it in the sand.",
	"spark": "Too slow. I'm already past your guard.",
	"mirage": "Cute speech. Now try hitting the real me.",
	"cloud": "I'll drift right past your heaviest swing.",
	"zephyr": "Try catching the wind before it cuts.",
	"terra": "Throw everything you have. The rock holds.",
	"blaze": "More fuel for my embers.",
	"aqua": "Your roar fades against the rising tide.",
	"kraken": "Your depth means nothing inside my throne.",
}

const REPLIES_HE: Dictionary = {
	"titan": "דיבורים גדולים. נסגור את זה בקרב.",
	"spark": "איטי מדי. כבר עברתי את ההגנה שלך.",
	"mirage": "נאום חמוד. עכשיו נסה לפגוע באמיתי.",
	"cloud": "אני ארחף ישר מעל המכה הכי חזקה שלך.",
	"zephyr": "נסה לתפוס את הרוח לפני שהיא חותכת.",
	"terra": "זרוק עלי הכל. הסלע נשאר עומד.",
	"blaze": "עוד דלק ללהבות שלי.",
	"aqua": "השאגה שלך נעלמת מול הגאות העולה.",
	"kraken": "העומק שלך לא שווה כלום בכס שלי.",
}

const RIVAL_EXCHANGES_EN: Dictionary = {
	"titan|terra": ["Let's see if stone bends before my grip.", "Try crushing bedrock, giant."],
	"terra|titan": ["My roots go deeper than your pride.", "Then I'll pull up the whole floor."],
	"blaze|aqua": ["Steam clears fast. You're next.", "Even magma cools when the tide hits."],
	"aqua|blaze": ["No spark survives the deep sea.", "Watch me boil the whole ocean!"],
	"spark|zephyr": ["Your winds only carry my lightning faster.", "You can't strike what never lands."],
	"zephyr|spark": ["Static and noise. Show me real speed.", "Eat ten thousand volts, gale runner."],
	"mirage|cloud": ["All soft drift, no shadow behind it.", "You hide in ink. I see every ripple."],
	"cloud|mirage": ["No trick survives a clear mind.", "Good. Let's test those eyes."],
}

const RIVAL_EXCHANGES_HE: Dictionary = {
	"titan|terra": ["בוא נראה אם האבן נשברת לפני האחיזה שלי.", "נסה לרסק סלע אם אתה יכול, ענק."],
	"terra|titan": ["השורשים שלי עמוקים יותר מהגאווה שלך.", "אז אני אעקור את כל הרצפה."],
	"blaze|aqua": ["אדים מתפזרים מהר. אתה הבא בתור.", "גם לבה מתקררת כשהגאות מגיעה."],
	"aqua|blaze": ["אף ניצוץ לא שורד במעמקים.", "תסתכלי איך אני מרתיח את כל הים!"],
	"spark|zephyr": ["הרוחות שלך רק מוליכות את הברק שלי.", "אי אפשר לפגוע במי שלא נוחת."],
	"zephyr|spark": ["רק רעש וסטטי. תראה מהירות אמיתית.", "תטעם עשרת אלפים וולט."],
	"mirage|cloud": ["הכל רך ושקט, בלי צל מאחור.", "אתה מסתתר בדיו. אני רואה כל אדווה."],
	"cloud|mirage": ["אף תעתוע לא שורד מחשבה צלולה.", "מעולה. בוא נבדוק את העיניים שלך."],
}

const BOSS_OPENERS_EN: Dictionary = {
	"titan": "I didn't dive this deep to bow.",
	"spark": "Let's see if the Kraken handles voltage.",
	"mirage": "Even a god chases shadows down here.",
	"cloud": "The deep is quiet. Time to wake it up.",
	"zephyr": "No throne outruns the abyssal gale.",
	"terra": "I will shatter the crown of stone and bone.",
	"blaze": "I'm melting your kingdom to the seafloor.",
	"aqua": "The tides belong to the living, Abyssos.",
}

const BOSS_OPENERS_HE: Dictionary = {
	"titan": "לא צללתי עד כאן כדי להשתחוות.",
	"spark": "בוא נראה איך הקראקן מתמודד עם מתח גבוה.",
	"mirage": "גם אל רודף אחרי צללים פה למטה.",
	"cloud": "המעמקים שקטים. הגיע הזמן להעיר אותם.",
	"zephyr": "אף כס לא בורח מסערת התהום.",
	"terra": "אני אנפץ את הכתר שלך מאבן ועצם.",
	"blaze": "אני ממיס את הממלכה שלך עד הקרקעית.",
	"aqua": "הגאות שייכת לחיים, אביסוס.",
}


## Returns every English and Hebrew intro string for automated font glyph verification.
static func get_all_banter_strings() -> Array[String]:
	var out: Array[String] = []
	for td in [TITLES_EN, TITLES_HE]:
		for tv in td.values():
			var entry: Dictionary = tv
			out.append(str(entry.get("name", "")))
			out.append(str(entry.get("sub", "")))
	for d in [OPENERS_EN, OPENERS_HE, REPLIES_EN, REPLIES_HE, BOSS_OPENERS_EN, BOSS_OPENERS_HE]:
		for v in d.values():
			out.append(str(v))
	for d2 in [RIVAL_EXCHANGES_EN, RIVAL_EXCHANGES_HE]:
		for pair in d2.values():
			for line in pair:
				out.append(str(line))
	return out


## Returns the codename key used by intro choreographies (maps boss to "kraken").
static func _code_for(f: Fighter) -> String:
	if f.is_boss:
		return "kraken"
	return str(f.data.get("codename", "titan"))


## Picks matchup-aware opening and reply banter strings for the active language.
static func _pick_banter(c1: String, c2: String) -> Dictionary:
	var is_he: bool = (GameState.language == "he")
	var pair_key: String = c1 + "|" + c2
	var rival_tbl: Dictionary = RIVAL_EXCHANGES_HE if is_he else RIVAL_EXCHANGES_EN
	if rival_tbl.has(pair_key):
		var ex: Array = rival_tbl[pair_key]
		return {"p1": str(ex[0]), "p2": str(ex[1])}
	if c2 == "kraken":
		var bo: Dictionary = BOSS_OPENERS_HE if is_he else BOSS_OPENERS_EN
		var op_tbl: Dictionary = OPENERS_HE if is_he else OPENERS_EN
		return {
			"p1": str(bo.get(c1, op_tbl.get(c1, ""))),
			"p2": str(op_tbl.get("kraken", "")),
		}
	if c1 == c2:
		if is_he:
			return {"p1": "צל אחד מיותר בזירה הזאת.", "p2": "בוא נבדוק מי המקור."}
		return {"p1": "There's one too many of us here.", "p2": "Let's see who's the real one."}
	var op: Dictionary = OPENERS_HE if is_he else OPENERS_EN
	var rp: Dictionary = REPLIES_HE if is_he else REPLIES_EN
	return {
		"p1": str(op.get(c1, "")),
		"p2": str(rp.get(c2, "")),
	}


## Returns true if the player is allowed to skip the pre-fight cinematic right now.
static func can_skip(a: BattleArena) -> bool:
	return a.intro_cine_active and float(a.intro_state.get("t", 0.0)) >= SKIP_GRACE


## Starts the 3-act pre-fight cinematic entrance for Round 1 (non-training, non-replay).
static func begin_match_intro(a: BattleArena) -> void:
	var c1: String = _code_for(a.p1)
	var c2: String = _code_for(a.p2)
	var is_he: bool = (GameState.language == "he")
	var titles: Dictionary = TITLES_HE if is_he else TITLES_EN
	var banter: Dictionary = _pick_banter(c1, c2)
	var acc1: Color = a.p1.data["colors"]["accent"]
	var acc2: Color = a.p2.data["colors"]["accent"]

	a.intro_cine_active = true
	a.phase = BattleArena.Phase.ROUND_INTRO
	a.phase_timer = TOTAL_DUR
	var t1: Dictionary = titles.get(c1, {"name": c1.to_upper(), "sub": ""})
	var t2: Dictionary = titles.get(c2, {"name": c2.to_upper(), "sub": ""})
	a.intro_state = {
		"active": true,
		"t": 0.0,
		"act": 0,
		"p1_code": c1,
		"p2_code": c2,
		"p1_line": str(banter["p1"]),
		"p2_line": str(banter["p2"]),
		"p1_name": str(t1.get("name", c1.to_upper())),
		"p1_sub": str(t1.get("sub", "")),
		"p2_name": str(t2.get("name", c2.to_upper())),
		"p2_sub": str(t2.get("sub", "")),
		"p1_accent": acc1,
		"p2_accent": acc2,
		"p1_beat1_done": false,
		"p1_beat2_done": false,
		"p2_beat1_done": false,
		"p2_beat2_done": false,
		"faceoff_done": false,
		"fx": [],
	}

	# Prepare P1 spotlight; park P2 hidden off-stage until Act 2
	a.p1.visible = true
	a.p1.start_round_intro(360.0, -230.0, ACT1_END)
	a.p1._intro_alpha = 0.0 if (c1 == "mirage") else 1.0
	a.p2.visible = false
	a.p2.start_round_intro(920.0, 230.0, ACT1_END)
	a.p2._intro_alpha = 0.0

	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = true
		a.cinematic_bg_layer.queue_redraw()
	a.hud.set_intro_cinema(true, 0.0, str(a.intro_state["p1_name"]), str(a.intro_state["p1_line"]), acc1, false, str(a.intro_state["p1_sub"]))
	SfxPlayer.play("round_bell", 0.02, -5.5)
	SfxPlayer.duck_music(0.55)
	_trigger_act_start(a, true)


## Computes smooth level-horizon solo/face-off camera targets for the active intro act.
static func get_camera_target(a: BattleArena) -> Dictionary:
	var is_touch: bool = GameState.is_touch_active()
	var t: float = float(a.intro_state.get("t", 0.0))
	if is_touch:
		if t < ACT1_END:
			return {
				"pos": Vector2(435.0, 442.0),
				"zoom": 1.28,
			}
		elif t < ACT2_END:
			var is_b_t: bool = (str(a.intro_state.get("p2_code", "")) == "kraken")
			return {
				"pos": Vector2(845.0, 442.0),
				"zoom": 1.22 if is_b_t else 1.28,
			}
		return {
			"pos": Vector2(640.0, 444.0),
			"zoom": 1.04,
		}
	if t < ACT1_END:
		return {
			"pos": Vector2(395.0, 442.0 if is_touch else 402.0),
			"zoom": 1.24 if is_touch else 1.28,
		}
	elif t < ACT2_END:
		var is_b: bool = (str(a.intro_state.get("p2_code", "")) == "kraken")
		return {
			"pos": Vector2(885.0, 442.0 if is_touch else 402.0),
			"zoom": 1.18 if is_b else (1.24 if is_touch else 1.28),
		}
	return {
		"pos": Vector2(640.0, 444.0 if is_touch else 360.0),
		"zoom": 1.04,
	}


## Advances the active 3-act pre-fight intro, checks skip inputs, and updates world FX + letterbox HUD.
static func step(a: BattleArena, dt: float) -> void:
	if not a.intro_cine_active:
		return
	var st: Dictionary = a.intro_state
	var t: float = float(st.get("t", 0.0)) + dt
	st["t"] = t
	a.phase_timer = maxf(0.0, TOTAL_DUR - t)

	# Allow instant skip via keyboard/gamepad/touch actions after short grace window
	if t >= SKIP_GRACE and not a.is_replay_mode:
		var skip_hit: bool = (
			Input.is_action_just_pressed("ui_accept")
			or Input.is_action_just_pressed("ui_cancel")
			or GameState.is_player_action_just_pressed(0, "light")
			or GameState.is_player_action_just_pressed(0, "heavy")
			or GameState.is_player_action_just_pressed(0, "special")
			or GameState.is_player_action_just_pressed(0, "grapple")
		)
		if skip_hit:
			GameState.consume_touch_just_pressed()
			finish_intro(a, true)
			return

	# Advance ephemeral world-space intro VFX items
	var fx_list: Array = st.get("fx", [])
	var keep: Array = []
	for item in fx_list:
		var age: float = float(item["age"]) + dt
		if age < float(item["life"]):
			item["age"] = age
			keep.append(item)
	st["fx"] = keep

	var c1: String = str(st["p1_code"])
	var c2: String = str(st["p2_code"])
	var letterbox_k: float = clampf(t / 0.22, 0.0, 1.0)
	var speaker: String = ""
	var speaker_sub: String = ""
	var line: String = ""
	var accent: Color = st["p1_accent"]

	if t < ACT1_END:
		st["act"] = 0
		_step_fighter_entrance(a, a.p1, c1, t, dt, true)
		_tick_idle_arms(a.p1, dt)
		speaker = str(st["p1_name"])
		speaker_sub = str(st["p1_sub"])
		line = str(st["p1_line"])
		accent = st["p1_accent"]
	elif t < ACT2_END:
		if int(st["act"]) < 1:
			st["act"] = 1
			a.p1.finish_round_intro()
			a.p1.visible = true
			a.p1._intro_alpha = 1.0
			a.p2.visible = true
			a.p2._intro_alpha = 0.0 if (c2 == "mirage") else 1.0
			_trigger_act_start(a, false)
		var local_t2: float = t - ACT1_END
		_step_fighter_entrance(a, a.p2, c2, local_t2, dt, false)
		_tick_idle_arms(a.p1, dt)
		_tick_idle_arms(a.p2, dt)
		speaker = str(st["p2_name"])
		speaker_sub = str(st["p2_sub"])
		line = str(st["p2_line"])
		accent = st["p2_accent"]
	else:
		st["act"] = 2
		var f_prog: float = clampf((t - ACT2_END) / (TOTAL_DUR - ACT2_END), 0.0, 1.0)
		letterbox_k = 1.0 - f_prog
		if not bool(st["faceoff_done"]):
			st["faceoff_done"] = true
			a.p1.finish_round_intro()
			a.p2.finish_round_intro()
			a.p1.visible = true
			a.p2.visible = true
			a.p1.state = Fighter.State.TAUNT
			a.p2.state = Fighter.State.TAUNT
			a.p1.squash = Vector2(1.16, 0.88)
			a.p2.squash = Vector2(1.16, 0.88)
			SfxPlayer.play("ui_confirm", 0.04, -6.0)
			if a.stage != null:
				a.stage.scatter_wildlife(Vector2(640.0, 500.0), 0.7)
		_tick_idle_arms(a.p1, dt)
		_tick_idle_arms(a.p2, dt)

	a.hud.set_intro_cinema(true, letterbox_k, speaker, line, accent, t >= SKIP_GRACE and t < ACT2_END + 0.15, speaker_sub)
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = true
		a.cinematic_bg_layer.queue_redraw()

	if t >= TOTAL_DUR:
		finish_intro(a, false)


## Cleanly ends or skips the pre-fight intro and enters Phase.FIGHTING immediately.
static func finish_intro(a: BattleArena, skipped: bool) -> void:
	a.intro_cine_active = false
	a.intro_state["active"] = false
	a.intro_state["fx"] = []
	a.phase_timer = 0.0
	a.p1.visible = true
	a.p2.visible = true
	a.p1.finish_round_intro()
	a.p2.finish_round_intro()
	a.p1.state = Fighter.State.IDLE
	a.p2.state = Fighter.State.IDLE
	_tick_idle_arms(a.p1, 0.016)
	_tick_idle_arms(a.p2, 0.016)
	a.p1._update_body_shader_uniforms()
	a.p2._update_body_shader_uniforms()
	a.p1._queue_all_redraws()
	a.p2._queue_all_redraws()
	a.cine_state["wash_timer"] = 0.0
	a.cine_state["kinetic_timer"] = 0.0
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = false
		a.cinematic_bg_layer.queue_redraw()
	a.hud.set_intro_cinema(false, 0.0, "", "", Color.WHITE, false)
	if skipped:
		a.cam.position = Vector2(640.0, 444.0 if GameState.is_touch_active() else 360.0)
		a.cam.zoom = Vector2(1.04, 1.04)
		a.cam.rotation = 0.0
		if a.stage != null:
			a.stage.set_camera_pos(a.cam.position)
	a.phase = BattleArena.Phase.FIGHTING
	a.hud.show_banner(GameState.t("fight"), "", Color("#ffd166"), 0.85)
	SfxPlayer.play("fight_gong", 0.02, -3.5)
	SfxPlayer.play("ui_confirm", 0.03, -6.0)
	SfxPlayer.play_announcer("fight")


static func _add_fx(a: BattleArena, kind: String, pos: Vector2, col: Color, life: float, scale_v: float = 1.0, extra: float = 0.0) -> void:
	var fx_list: Array = a.intro_state.get("fx", [])
	fx_list.append({
		"kind": kind,
		"pos": pos,
		"col": col,
		"age": 0.0,
		"life": life,
		"sc": scale_v,
		"extra": extra,
	})
	a.intro_state["fx"] = fx_list


static func _trigger_act_start(a: BattleArena, is_p1: bool) -> void:
	var f: Fighter = a.p1 if is_p1 else a.p2
	var cname: String = str(a.intro_state["p1_code"] if is_p1 else a.intro_state["p2_code"])
	var acc: Color = a.intro_state["p1_accent"] if is_p1 else a.intro_state["p2_accent"]
	var tx: float = 360.0 if is_p1 else 920.0
	if cname == "kraken":
		BattleCinematics.trigger_sumi_wash(a, Vector2(tx, 390.0), Color("#f43f5e"), 1.25, 0.72)
		if a.stage != null:
			a.stage.scatter_wildlife(Vector2(tx, 420.0), 1.7)
		SfxPlayer.play("wall_break", 0.04, -5.0)
		_add_fx(a, "void_rings", Vector2(tx, 430.0), acc, 1.15, 1.35)
	elif cname == "mirage":
		BattleCinematics.trigger_sumi_wash(a, Vector2(tx, 490.0), acc, 0.92, 0.56)
		_add_fx(a, "ink_decoys", Vector2(tx, Fighter.FLOOR_Y - 56.0), acc, 0.95, 1.0)
	elif cname == "terra":
		_add_fx(a, "spire_shell", Vector2(tx, Fighter.FLOOR_Y + 8.0), acc, 0.72, 1.0)
		if a.stage != null:
			a.stage.scatter_wildlife(Vector2(tx, Fighter.FLOOR_Y), 1.0)
	elif cname == "cloud":
		_add_fx(a, "giant_bubble", Vector2(tx, Fighter.FLOOR_Y - 120.0), acc, 0.62, 1.0)
	elif cname == "zephyr":
		_add_fx(a, "tornado_sweep", Vector2(tx, Fighter.FLOOR_Y - 70.0), acc, 0.75, 1.0, 1.0 if is_p1 else -1.0)
		if a.stage != null:
			a.stage.scatter_wildlife(Vector2(tx, 500.0), 1.25)
	elif cname == "aqua":
		_add_fx(a, "tidal_wave", Vector2(tx, Fighter.FLOOR_Y - 24.0), acc, 0.72, 1.0, 1.0 if is_p1 else -1.0)
		SfxPlayer.play("water_splash", 0.04, -5.0)
	elif cname == "blaze":
		_add_fx(a, "flame_ring", Vector2(tx, Fighter.FLOOR_Y - 26.0), acc, 0.80, 1.0)
	elif cname == "spark":
		_add_fx(a, "spark_blink", Vector2(tx + (-160.0 if is_p1 else 160.0), Fighter.FLOOR_Y - 52.0), acc, 0.42, 0.85)


static func _step_fighter_entrance(a: BattleArena, f: Fighter, cname: String, lt: float, dt: float, is_p1: bool) -> void:
	var tx: float = 360.0 if is_p1 else 920.0
	var from_dir: float = -1.0 if is_p1 else 1.0
	var acc: Color = f.data["colors"]["accent"]
	var b1_key: String = "p1_beat1_done" if is_p1 else "p2_beat1_done"
	var b2_key: String = "p1_beat2_done" if is_p1 else "p2_beat2_done"
	var main_t: String = str(a.intro_state["p1_name"] if is_p1 else a.intro_state["p2_name"])
	var sub_t: String = str(a.intro_state["p1_sub"] if is_p1 else a.intro_state["p2_sub"])

	f.anim_time += dt
	f.flash_timer = maxf(0.0, f.flash_timer - dt)
	f.squash = f.squash.lerp(Vector2.ONE, minf(1.0, dt * 11.0))

	if lt < 0.52:
		var p: float = clampf(lt / 0.52, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p, 3.0)
		f.intro_bubble_cd -= dt
		match cname:
			"titan":
				f.position = Vector2(tx + from_dir * 48.0 * (1.0 - ease_out), lerpf(Fighter.FLOOR_Y - 245.0, Fighter.FLOOR_Y, p * p))
				f.grounded = false
				f._intro_alpha = 1.0
			"spark":
				var seg: float = p * 3.0
				if seg < 1.0:
					f.position = Vector2(tx + from_dir * 230.0, Fighter.FLOOR_Y - 58.0)
				elif seg < 2.0:
					f.position = Vector2(tx + from_dir * 118.0, Fighter.FLOOR_Y - 22.0)
					if not bool(a.intro_state[b1_key]):
						a.intro_state[b1_key] = true
						_add_fx(a, "spark_blink", f.position + Vector2(0.0, -40.0), acc, 0.34, 0.95)
						f.spawn_vfx.emit("hit_electric", f.position + Vector2(0.0, -40.0), acc, "")
						SfxPlayer.play("hit_electric", 0.06, -6.0)
				else:
					f.position = Vector2(lerpf(tx + from_dir * 118.0, tx, seg - 2.0), Fighter.FLOOR_Y - (1.0 - (seg - 2.0)) * 28.0)
				f.grounded = false
				f._intro_alpha = 1.0
			"mirage":
				f.position = Vector2(tx, Fighter.FLOOR_Y)
				f._intro_alpha = clampf((p - 0.18) / 0.72, 0.0, 1.0)
				f.grounded = true
			"cloud":
				f.position = Vector2(tx + from_dir * 110.0 * (1.0 - ease_out), lerpf(Fighter.FLOOR_Y - 190.0, Fighter.FLOOR_Y - 24.0, ease_out) - sin(p * TAU) * 10.0)
				f.grounded = false
				f._intro_alpha = 1.0
			"zephyr":
				f.position = Vector2(tx + from_dir * 220.0 * (1.0 - ease_out), Fighter.FLOOR_Y - sin(p * PI) * 130.0)
				f.grounded = false
				f._intro_alpha = 1.0
			"terra":
				f.position = Vector2(tx, lerpf(Fighter.FLOOR_Y + 42.0, Fighter.FLOOR_Y, ease_out))
				f.grounded = true
				f._intro_alpha = 1.0
			"blaze":
				f.position = Vector2(tx + from_dir * 195.0 * (1.0 - ease_out), lerpf(Fighter.FLOOR_Y - 220.0, Fighter.FLOOR_Y, p * p))
				f.grounded = false
				f._intro_alpha = 1.0
				if f.intro_bubble_cd <= 0.0:
					f.intro_bubble_cd = 0.09
					f.spawn_vfx.emit("rage_flame", f.position + Vector2(0.0, -36.0), acc, "")
			"aqua":
				f.position = Vector2(tx + from_dir * 240.0 * (1.0 - ease_out), Fighter.FLOOR_Y - sin(p * PI) * 38.0)
				f.grounded = (p > 0.85)
				f._intro_alpha = 1.0
				if f.intro_bubble_cd <= 0.0:
					f.intro_bubble_cd = 0.11
					f.spawn_vfx.emit("hit_water", f.position + Vector2(0.0, -16.0), acc, "")
			_: # kraken / abyssos
				f.position = Vector2(tx, lerpf(Fighter.FLOOR_Y - 210.0, Fighter.FLOOR_Y, ease_out))
				f.grounded = false
				f._intro_alpha = 1.0
				if f.intro_bubble_cd <= 0.0:
					f.intro_bubble_cd = 0.15
					f.spawn_vfx.emit("hit_void", f.position + Vector2(0.0, -58.0), acc, "")
	else:
		# Beat 2: Impact / reveal burst + behind-fighter Sumi-e brush nameplate + vocal
		f.position = Vector2(tx, Fighter.FLOOR_Y)
		f.grounded = true
		f._intro_alpha = 1.0
		if not bool(a.intro_state[b2_key]):
			a.intro_state[b2_key] = true
			f.state = Fighter.State.TAUNT
			f.squash = Vector2(1.30, 0.74) if cname in ["titan", "terra", "kraken"] else Vector2(1.20, 0.82)
			BattleCinematics.trigger_kinetic_call(a, main_t, acc, tx, sub_t, 0.72, 1.0 if is_p1 else -1.0)
			a.cine_state["kinetic_pos"] = Vector2(clampf(tx, 380.0, 900.0), 368.0 if GameState.is_touch_active() else 356.0)
			SfxPlayer.play_vocal(cname, "victory", tx)
			if a.stage != null:
				a.stage.scatter_wildlife(Vector2(tx, Fighter.FLOOR_Y - 40.0), 1.4 if cname in ["titan", "kraken", "terra"] else 0.95)
			match cname:
				"titan":
					a.shake_mag = maxf(a.shake_mag, 12.0)
					f.spawn_vfx.emit("hit_earth", f.position, acc, "")
					_add_fx(a, "crater_ring", f.position, acc, 0.72, 1.25)
					SfxPlayer.play("heavy_hit", 0.03, -4.0)
				"spark":
					a.shake_mag = maxf(a.shake_mag, 6.0)
					f.spawn_vfx.emit("hit_electric", f.position + Vector2(0.0, -44.0), acc, "")
					_add_fx(a, "spark_blink", f.position + Vector2(0.0, -48.0), acc, 0.45, 1.2)
					SfxPlayer.play("hit_electric", 0.04, -5.0)
				"mirage":
					f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -50.0), acc, "")
					SfxPlayer.play("dash", 0.05, -5.0)
				"cloud":
					f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -48.0), acc, "")
					f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -44.0), acc, "")
				"zephyr":
					f.spawn_vfx.emit("hit_air", f.position + Vector2(0.0, -44.0), acc, "")
				"terra":
					a.shake_mag = maxf(a.shake_mag, 9.5)
					f.spawn_vfx.emit("hit_earth", f.position, acc, "")
					_add_fx(a, "rock_burst", f.position + Vector2(0.0, -24.0), acc, 0.65, 1.0)
					SfxPlayer.play("heavy_hit", 0.04, -5.0)
				"blaze":
					a.shake_mag = maxf(a.shake_mag, 8.0)
					f.spawn_vfx.emit("hit_fire", f.position + Vector2(0.0, -28.0), acc, "")
					SfxPlayer.play("fire_burst", 0.04, -5.0)
				"aqua":
					f.spawn_vfx.emit("hit_water", f.position + Vector2(0.0, -26.0), acc, "")
				_:
					a.shake_mag = maxf(a.shake_mag, 14.0)
					f.spawn_vfx.emit("hit_void", f.position + Vector2(0.0, -54.0), acc, "")
					_add_fx(a, "crater_ring", f.position, acc, 0.85, 1.45)
					SfxPlayer.play("heavy_hit", 0.02, -3.5)


static func _tick_idle_arms(f: Fighter, dt: float) -> void:
	if f.data.is_empty():
		return
	f.anim_time += dt * 0.25
	f.squash = f.squash.lerp(Vector2.ONE, minf(1.0, dt * 10.0))
	f._update_cached_posture(dt)
	f.arm_system.update_arms(
		dt,
		f.facing,
		Vector2(f._vis_head_off.x, f._cached_bob_y + f._vis_head_off.y),
		f.velocity,
		f.grounded,
		maxf(0.0, Fighter.FLOOR_Y - f.position.y),
		false, false, false, false, {}, Vector2.ZERO, 0,
		float(f.data["arm_reach"]),
		float(f.data["body_scale"]),
		float(f.data.get("hover_height", 0.0)) > 0.0,
		f.state == Fighter.State.TAUNT,
		str(f.data["style"]),
		f.position,
		f._vis_head_tilt,
		f.squash,
		false, f.facing, 0, false, 0,
		FighterRenderer.get_collar_half_width(f.data),
		FighterRenderer.get_neck_height(f.data)
	)
	f._update_body_shader_uniforms()
	f._queue_all_redraws()


## Renders bespoke painted world-space entrance FX strictly using existing GameState.tex_* assets.
static func draw_world_fx(a: BattleArena, canvas: CanvasItem) -> void:
	if not a.intro_cine_active:
		return
	var fx_list: Array = a.intro_state.get("fx", [])
	for item in fx_list:
		var kind: String = str(item["kind"])
		var pos: Vector2 = item["pos"]
		var col: Color = item["col"]
		var t: float = clampf(float(item["age"]) / maxf(0.05, float(item["life"])), 0.0, 1.0)
		var fade: float = sin(t * PI) if kind in ["ink_decoys", "giant_bubble", "tidal_wave", "tornado_sweep"] else (1.0 - t)
		var sc: float = float(item["sc"])
		var extra: float = float(item["extra"])

		match kind:
			"crater_ring":
				if GameState.tex_shock_ring != null:
					var rr: float = lerpf(40.0, 210.0 * sc, 1.0 - pow(1.0 - t, 2.5))
					canvas.draw_texture_rect(GameState.tex_shock_ring, Rect2(pos.x - rr, pos.y - rr * 0.34, rr * 2.0, rr * 0.68), false, Color(col.r, col.g, col.b, fade * 0.85))
				if GameState.tex_floor_crack != null:
					canvas.draw_texture_rect(GameState.tex_floor_crack, Rect2(pos.x - 140.0 * sc, pos.y - 26.0, 280.0 * sc, 64.0), false, Color(1.0, 0.90, 0.65, fade * 0.82))
			"spark_blink":
				if GameState.tex_lightning_bolt != null:
					canvas.draw_set_transform(pos + Vector2(0.0, -70.0), sin(t * 20.0) * 0.14, Vector2(sc, 1.15 * sc))
					canvas.draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-52.0, -180.0, 104.0, 360.0), false, Color(0.95, 0.98, 0.55, fade * 0.92))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if GameState.tex_spark_star != null:
					var sr: float = (62.0 + t * 54.0) * sc
					canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(pos.x - sr, pos.y - sr, sr * 2.0, sr * 2.0), false, Color(0.45, 0.95, 1.0, fade * 0.82))
			"ink_decoys":
				if GameState.tex_ink_blot != null:
					for side in [-1.0, 1.0]:
						var dx: float = side * lerpf(16.0, 128.0, t)
						var br: float = lerpf(85.0, 130.0, t)
						canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(pos.x + dx - br, pos.y - br * 0.72, br * 2.0, br * 1.44), false, Color(0.06, 0.04, 0.14, fade * 0.78))
				if GameState.tex_slash_arc != null:
					canvas.draw_set_transform(pos, t * 4.2, Vector2(1.0, 1.0))
					canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-190.0, -44.0, 380.0, 88.0), false, Color(col.r, col.g, col.b, fade * 0.75))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"giant_bubble":
				if GameState.tex_bubble != null:
					var by: float = lerpf(pos.y - 80.0, Fighter.FLOOR_Y - 52.0, 1.0 - pow(1.0 - t, 2.5))
					var br: float = lerpf(108.0, 88.0, t)
					canvas.draw_texture_rect(GameState.tex_bubble, Rect2(pos.x - br, by - br, br * 2.0, br * 2.0), false, Color(0.86, 0.98, 1.0, fade * 0.78))
			"tornado_sweep":
				if GameState.tex_vortex_ring != null:
					for vi in range(3):
						var vy: float = Fighter.FLOOR_Y - 28.0 - float(vi) * 56.0
						var vw: float = 96.0 + float(vi) * 32.0
						var ox: float = lerpf(-130.0 * extra, 0.0, t)
						canvas.draw_set_transform(Vector2(pos.x + ox, vy), sin(t * 16.0 + float(vi)) * 0.08, Vector2(1.0, 0.32))
						canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vw, vw * 2.0, vw * 2.0), false, Color(col.r, col.g, col.b, fade * 0.78))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"spire_shell":
				if GameState.tex_earth_spire != null:
					var sh: float = lerpf(40.0, 195.0, minf(1.0, t * 2.0))
					canvas.draw_texture_rect(GameState.tex_earth_spire, Rect2(pos.x - 68.0, pos.y - sh, 136.0, sh), false, Color(0.95, 1.0, 0.94, fade * 0.92))
			"rock_burst":
				if GameState.tex_rock_shard != null:
					for ki in range(6):
						var ang: float = -PI * 0.15 - float(ki) * 0.45
						var dist: float = lerpf(16.0, 145.0, t)
						var p_rk := pos + Vector2(cos(ang), sin(ang)) * dist
						canvas.draw_set_transform(p_rk, t * 6.0 + float(ki), Vector2.ONE)
						canvas.draw_texture_rect(GameState.tex_rock_shard, Rect2(-18.0, -18.0, 36.0, 36.0), false, Color(0.92, 0.94, 0.90, fade * 0.90))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"flame_ring":
				if GameState.tex_shock_ring != null:
					var fr: float = lerpf(32.0, 185.0, t)
					canvas.draw_texture_rect(GameState.tex_shock_ring, Rect2(pos.x - fr, pos.y - fr * 0.34, fr * 2.0, fr * 0.68), false, Color(1.0, 0.56, 0.16, fade * 0.85))
			"tidal_wave":
				if GameState.tex_water_plume != null:
					var wx: float = lerpf(pos.x - 180.0 * extra, pos.x, 1.0 - pow(1.0 - t, 2.2))
					canvas.draw_set_transform(Vector2(wx, pos.y - 38.0), 0.0, Vector2(extra, 1.0))
					canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(-130.0, -110.0, 260.0, 180.0), false, Color(0.64, 0.94, 1.0, fade * 0.88))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"void_rings":
				if GameState.tex_vortex_ring != null:
					for vi in range(2):
						var vr: float = (130.0 + float(vi) * 90.0) * sc * lerpf(0.85, 1.15, t)
						canvas.draw_set_transform(pos, t * (1.8 if vi == 0 else -1.4), Vector2(1.15, 0.72))
						canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vr, -vr, vr * 2.0, vr * 2.0), false, Color(0.92, 0.24, 0.36, fade * 0.72))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if GameState.tex_lightning_bolt != null:
					for li in [-1.0, 1.0]:
						canvas.draw_set_transform(pos + Vector2(li * 84.0, -90.0), li * 0.24, Vector2(1.0, 1.25))
						canvas.draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-46.0, -180.0, 92.0, 360.0), false, Color(1.0, 0.30, 0.42, fade * 0.72))
					canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
