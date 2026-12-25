class_name TrainingManager
extends RefCounted
## Training Mode helper managing dummy behaviors, position resets, live input history, and combo trial checks.

## Cycles the Training dummy behavior (Stand, Crouch, Jump, Block, Attack).
static func cycle_dummy_mode(a: BattleArena) -> void:
	GameState.training_dummy_mode = (GameState.training_dummy_mode + 1) % 3
	SfxPlayer.play("ui_move", 0.05, -6.0)


## Resets both fighters to Training starting positions with full HP/ink and cleared projectiles.
static func reset_training_positions(a: BattleArena) -> void:
	a._clear_projectiles()
	a.p1.reset_for_round(360.0, 1, true)
	a.p2.reset_for_round(920.0, -1, true)
	a.p1.ink = Fighter.INK_MAX
	a.p1_prev_ink = a.p1.ink
	SfxPlayer.play("ui_confirm", 0.04, -7.0)


## Produces deterministic virtual input frames for the Training dummy based on its active behavior mode.
static func sample_dummy_input(a: BattleArena, dt: float) -> Dictionary:
	var d_inp: Dictionary = {
		"move_x": 0.0, "down": false, "up_just": false, "up_held": false,
		"light_just": false, "heavy_just": false, "grapple_just": false,
		"special_just": false, "super_just": false, "block_held": false,
		"dash_just": false, "tap_dir": 0,
	}
	if GameState.training_dummy_mode == GameState.DummyMode.GUARD:
		d_inp["block_held"] = true
	elif GameState.training_dummy_mode == GameState.DummyMode.JUMP:
		a.dummy_jump_timer -= dt
		if a.dummy_jump_timer <= 0.0 and a.p2.grounded and a.p2.state == Fighter.State.IDLE:
			d_inp["up_just"] = true
			a.dummy_jump_timer = 1.65
	return d_inp


## Refills ink and HP smoothly after idle gaps and refreshes combo/damage Training HUD readouts.
static func update_training_loop(a: BattleArena, dt: float) -> void:
	# Never KO the training dummy; keep HP at least 1 and regen smoothly after combo ends!
	if a.p2.state == Fighter.State.KO:
		a.p2.state = Fighter.State.KNOCKDOWN
		a.p2.state_timer = 0.45
	a.p2.hp = maxf(1.0, a.p2.hp)
	a.p1.hp = a.p1.max_hp

	if a.p2.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN, Fighter.State.GRAPPLED, Fighter.State.BLOCKSTUN]:
		a.dummy_idle_timer = 0.0
	else:
		a.dummy_idle_timer += dt
		if a.dummy_idle_timer >= 1.5 and a.p2.hp < a.p2.max_hp:
			a.p2.hp = minf(a.p2.max_hp, a.p2.hp + 620.0 * dt)

	# Auto-refill P1 Ink shortly after spending it so Specials & Supers can be practiced freely
	if a.p1.ink < a.p1_prev_ink - 1.0:
		a.p1_ink_refill_timer = 1.15
	a.p1_prev_ink = a.p1.ink
	if a.p1_ink_refill_timer > 0.0:
		a.p1_ink_refill_timer -= dt
	elif a.p1.ink < Fighter.INK_MAX:
		a.p1.ink = minf(Fighter.INK_MAX, a.p1.ink + 85.0 * dt)

	if a.p1.combo_hits > a.training_best_combo:
		a.training_best_combo = a.p1.combo_hits
		a.hud.training_best_combo = a.training_best_combo
	a.hud.training_last_dmg = a.training_last_dmg
	check_training_trial(a)


## Appends distinct directional/attack events from P1 input into the rolling Training input display.
static func record_input_history(a: BattleArena, inp: Dictionary) -> void:
	var dir_lbl: String = ""
	var mx_rel: float = float(inp.get("move_x", 0.0)) * float(a.p1.facing if a.p1 != null else 1)
	if bool(inp.get("down", false)):
		dir_lbl = "↓+"
	elif bool(inp.get("up_just", false)) or bool(inp.get("up_held", false)):
		if bool(inp.get("heavy_just", false)) or bool(inp.get("special_just", false)):
			dir_lbl = "↑+"
	elif mx_rel > 0.35:
		dir_lbl = "→+"
	elif mx_rel < -0.35:
		dir_lbl = "←+"
	var act: String = ""
	var col: Color = Color("#94a3b8")
	if bool(inp.get("super_just", false)):
		act = "SUPER"
		col = Color("#ffd166")
	elif bool(inp.get("burst_just", false)):
		act = "BURST"
		col = Color("#e879f9")
	elif bool(inp.get("special_just", false)):
		act = dir_lbl + ("SP" if not GameState.is_rtl() else "מיוחד")
		col = Color("#c084fc")
	elif bool(inp.get("grapple_just", false)):
		act = "GRAB" if not GameState.is_rtl() else "לפיתה"
		col = Color("#f472b6")
	elif bool(inp.get("heavy_just", false)):
		act = dir_lbl + ("H" if not GameState.is_rtl() else "חזקה")
		col = Color("#fb923c")
	elif bool(inp.get("light_just", false)):
		act = dir_lbl + ("L" if not GameState.is_rtl() else "קלה")
		col = Color("#38bdf8")
	elif bool(inp.get("up_just", false)):
		act = "↑"
		col = Color("#94a3b8")
	elif bool(inp.get("dash_just", false)):
		act = "DASH" if not GameState.is_rtl() else "סילון"
		col = Color("#4ade80")
	elif bool(inp.get("taunt_just", false)):
		act = "TAUNT" if not GameState.is_rtl() else "התגרות"
		col = Color("#2dd4bf")
	if act != "":
		a.input_history.push_front({"label": act, "col": col})
		if a.input_history.size() > 8:
			a.input_history.pop_back()
		a.hud.input_history = a.input_history


## Evaluates whether the active character-specific Training combo trial goal has been cleared.
static func check_training_trial(a: BattleArena) -> void:
	if a.trials_list.is_empty() or a.trials_cleared[a.trial_idx]:
		return
	var tr: Dictionary = a.trials_list[a.trial_idx]
	var g_type: String = str(tr.get("goal_type", ""))
	var g_val: int = int(tr.get("goal_val", 1))
	var ok: bool = false
	if g_type == "combo":
		ok = (a.p1.combo_hits >= g_val)
	elif g_type == "special_hit":
		ok = a._trial_special_landed
	elif g_type == "super_or_combo":
		ok = (a.p1.stat_supers > a._prev_p1_supers) or (a.p1.combo_hits >= g_val)
	if ok:
		a.trials_cleared[a.trial_idx] = true
		a.hud.trials_cleared = a.trials_cleared
		SfxPlayer.play("trophy", 0.03, -4.0)
		SfxPlayer.rumble(0, 0.5, 0.7, 0.20)
		a.vfx.spawn("gold_coins", a.p1.position + Vector2(0.0, -90.0), Color("#ffd166"))
		a.vfx.spawn("callout", a.p1.position + Vector2(0.0, -150.0), Color("#4ade80"), GameState.t("trial_clear"))

