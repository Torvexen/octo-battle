class_name TrainingManager
extends RefCounted
## Training Mode helper managing dummy behaviors (Stand, Guard, Auto-Guard, Jump),
## position resets, live input history, frame-advantage calculation, hitbox debug overlay, and combo trials.

## Cycles the Training dummy behavior (Stand, Guard, Auto-Guard, Jump).
static func cycle_dummy_mode(a: BattleArena) -> void:
	GameState.training_dummy_mode = (GameState.training_dummy_mode + 1) % 4
	SfxPlayer.play("ui_move", 0.05, -6.0)


## Toggles the Training hitbox/hurtbox debug overlay and floor spacing ticks.
static func toggle_hitboxes(a: BattleArena) -> void:
	GameState.training_show_hitboxes = not GameState.training_show_hitboxes
	SfxPlayer.play("ui_move", 0.05, -6.0)
	if a.training_debug_canvas != null:
		a.training_debug_canvas.visible = GameState.training_show_hitboxes
		a.training_debug_canvas.queue_redraw()


## Resets both fighters to Training starting positions with full HP/ink and cleared projectiles.
static func reset_training_positions(a: BattleArena) -> void:
	a._clear_projectiles()
	a.p1.reset_for_round(360.0, 1, true)
	a.p2.reset_for_round(920.0, -1, true)
	a.p1.ink = Fighter.INK_MAX
	a.p1_prev_ink = a.p1.ink
	a.hud.training_frame_adv_timer = 0.0
	SfxPlayer.play("ui_confirm", 0.04, -7.0)


## Computes exact frame advantage (+adv / -disadv) on hit or block for HUD & live glint cues.
static func compute_frame_advantage(attacker: Fighter, defender: Fighter) -> int:
	if attacker == null or defender == null:
		return 0
	var def_stun: float = defender.state_timer if defender.state in [Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN, Fighter.State.KNOCKDOWN] else 0.0
	var atk_rem: float = 0.0
	if attacker.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE, Fighter.State.ATTACK_RECOVERY]:
		atk_rem = attacker.state_timer
		if attacker.state == Fighter.State.ATTACK_ACTIVE:
			atk_rem += float(attacker.current_move.get("recovery", 0.0))
	return int(roundf((def_stun - atk_rem) * 60.0))


## Computes and displays exact frame advantage (+adv / -disadv) on the Training HUD.
static func record_frame_advantage(a: BattleArena, attacker: Fighter, defender: Fighter) -> void:
	if attacker == null or defender == null or a.hud == null:
		return
	a.hud.training_frame_adv = compute_frame_advantage(attacker, defender)
	a.hud.training_frame_adv_timer = 2.6


## Draws color-coded hurtboxes (green), active hitboxes (red), projectile circles (cyan), and 100px floor ticks.
static func draw_hitbox_overlay(a: BattleArena, canvas: CanvasItem) -> void:
	if not a.is_training or not GameState.training_show_hitboxes:
		return
	# Subtle 100px floor spacing ticks for whiff-punish practice
	for tx in range(140, 1180, 100):
		var is_mid: bool = (tx == 640)
		canvas.draw_line(
			Vector2(float(tx), Fighter.FLOOR_Y - (12.0 if is_mid else 7.0)),
			Vector2(float(tx), Fighter.FLOOR_Y + 4.0),
			Color(1.0, 0.9, 0.4, 0.55) if is_mid else Color(0.7, 0.9, 1.0, 0.32),
			2.0 if is_mid else 1.2
		)
	for f in [a.p1, a.p2]:
		if f == null or not is_instance_valid(f):
			continue
		var hurt: Rect2 = f.get_hurtbox_world()
		canvas.draw_rect(hurt, Color(0.18, 0.92, 0.45, 0.18), true)
		canvas.draw_rect(hurt, Color(0.18, 0.92, 0.45, 0.85), false, 2.0)
		if f.state == Fighter.State.ATTACK_ACTIVE:
			var hb: Rect2 = f.get_active_hitbox_world()
			if hb.size.x > 1.0 and hb.size.y > 1.0:
				canvas.draw_rect(hb, Color(0.98, 0.22, 0.28, 0.28), true)
				canvas.draw_rect(hb, Color(1.0, 0.28, 0.34, 0.95), false, 2.5)
	for pr in a.projectiles:
		if is_instance_valid(pr) and pr.alive:
			canvas.draw_circle(pr.position, pr.radius, Color(0.22, 0.88, 1.0, 0.20))
			canvas.draw_arc(pr.position, pr.radius, 0.0, TAU, 24, Color(0.32, 0.92, 1.0, 0.92), 2.0, true)


## Produces deterministic virtual input frames for the Training dummy based on its active behavior mode.
static func sample_dummy_input(a: BattleArena, dt: float) -> Dictionary:
	var d_inp: Dictionary = {
		"move_x": 0.0, "down": false, "up_just": false, "up_held": false,
		"light_just": false, "heavy_just": false, "grapple_just": false,
		"special_just": false, "super_just": false, "block_held": false,
		"dash_just": false, "tap_dir": 0,
	}
	if GameState.tutorial_mode:
		if a.tutorial_completed:
			return d_inp
		if a.tutorial_step == 1 and a.tutorial_step_pause <= 0.0:
			a.tutorial_attack_cd -= dt
			var dist_t: float = absf(a.p2.position.x - a.p1.position.x)
			if dist_t > 142.0:
				d_inp["move_x"] = signf(a.p1.position.x - a.p2.position.x)
			elif a.tutorial_attack_cd <= 0.0 and a.p2.state in [Fighter.State.IDLE, Fighter.State.WALK]:
				d_inp["light_just"] = true
				a.tutorial_attack_cd = 1.45
		return d_inp
	if GameState.training_dummy_mode == GameState.DummyMode.GUARD:
		d_inp["block_held"] = true
	elif GameState.training_dummy_mode == GameState.DummyMode.AUTO_GUARD:
		if a.p2.state in [Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN]:
			a.dummy_autoguard_timer = 0.45
			d_inp["block_held"] = true
		elif a.dummy_autoguard_timer > 0.0:
			a.dummy_autoguard_timer = maxf(0.0, a.dummy_autoguard_timer - dt)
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
	if a.training_debug_canvas != null and GameState.training_show_hitboxes:
		a.training_debug_canvas.visible = true
		a.training_debug_canvas.queue_redraw()
	if GameState.tutorial_mode:
		update_tutorial(a, dt)
	else:
		check_training_trial(a)


## Drives the 3-step 15-second interactive onboarding tutorial (Combo -> Guard -> Stance/Super).
static func update_tutorial(a: BattleArena, dt: float) -> void:
	if a.tutorial_completed:
		a.hud.tutorial_step = 3
		a.hud.tutorial_completed = true
		return
	a.hud.tutorial_step = a.tutorial_step
	a.hud.tutorial_completed = false
	if a.tutorial_step_pause > 0.0:
		a.tutorial_step_pause = maxf(0.0, a.tutorial_step_pause - dt)
		if a.tutorial_step_pause <= 0.0:
			a.tutorial_step += 1
			a.hud.tutorial_step = a.tutorial_step
			if a.tutorial_step == 1:
				a.tutorial_prev_parries = a.p1.stat_parries
				a.tutorial_attack_cd = 0.55
			elif a.tutorial_step == 2:
				a.p1.ink = Fighter.INK_MAX
			elif a.tutorial_step >= 3:
				a.tutorial_completed = true
				a.hud.tutorial_completed = true
				GameState.onboarding_seen = true
				GameState.save_progress()
				SfxPlayer.play("trophy", 0.02, -4.0)
				SfxPlayer.play_announcer("victory")
		return

	var cleared: bool = false
	match a.tutorial_step:
		0:
			cleared = (a.p1.combo_hits >= 2)
		1:
			cleared = (a.p1.state == Fighter.State.BLOCKSTUN or a.p1.stat_parries > a.tutorial_prev_parries)
		2:
			cleared = (a.p1.arm_stance != Fighter.ArmStance.BALANCED or a.super_cine_active or a.p1.ex_prime_timer > 0.0 or a.p1.ink < 85.0)
	if cleared:
		a.tutorial_step_pause = 0.65
		SfxPlayer.play("trophy", 0.03, -5.0)
		a.vfx.spawn("callout", a.p1.position + Vector2(0.0, -148.0), Color("#4ade80"), GameState.t("tut_step_clear"))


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
		act = "SUPER" if not GameState.is_rtl() else "סופר"
		col = Color("#ffd166")
	elif bool(inp.get("burst_just", false)):
		act = "BURST" if not GameState.is_rtl() else "חילוץ"
		col = Color("#e879f9")
	elif bool(inp.get("stance_just", false)):
		act = "STANCE" if not GameState.is_rtl() else "עמידה"
		col = Color("#38bdf8")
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
