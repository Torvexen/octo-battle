class_name StageMechanics
extends RefCounted
## Interactive stage hazard simulation (vents, temple pillars, trench currents, throne crystals) and Wall Break transitions.

## Resets wall integrity, Ink Veils, and interactive stage hazards/props for the active arena.
static func reset_stage_mechanics(a: BattleArena) -> void:
	a.wall_integrity = [2, 2]
	a.wall_hit_cd = [0.0, 0.0]
	a.ink_veils.clear()
	a.ink_hazards.clear()
	match a.active_stage_id:
		GameState.StageId.CORAL_REEF:
			a.stage_props = {
				"type": "vents",
				"items": [
					{"x": 340.0, "state": "idle", "timer": 2.4},
					{"x": 940.0, "state": "idle", "timer": 5.6},
				],
			}
		GameState.StageId.SUNKEN_TEMPLE:
			a.stage_props = {
				"type": "pillars",
				"items": [
					{"x": 260.0, "hp": 2, "hit_cd": 0.0},
					{"x": 1020.0, "hp": 2, "hit_cd": 0.0},
				],
			}
		GameState.StageId.ABYSSAL_TRENCH:
			a.stage_props = {
				"type": "current",
				"state": "idle",
				"timer": 4.8,
				"dir": 1,
			}
		GameState.StageId.SUNKEN_GALLEON:
			a.stage_props = {
				"type": "hull_surge",
				"state": "idle",
				"timer": 5.5,
			}
		GameState.StageId.KRAKEN_THRONE:
			a.stage_props = {
				"type": "crystals",
				"items": [
					{"x": 300.0, "ready": true, "recharge": 0.0, "hit_cd": 0.0},
					{"x": 980.0, "ready": true, "recharge": 0.0, "hit_cd": 0.0},
				],
			}
	if a.stage != null:
		a.stage.set_wall_cracks(0, 0)
		a.stage.set_interactive_state(a.stage_props, a.ink_veils)
	if a.vfx != null:
		a.vfx.set_ink_veils(a.ink_veils)
		a.vfx.set_ink_hazards(a.ink_hazards)


## Advances Ink Veils, wall proximity warnings, and stage hazards (vents, currents, pillar/crystal cooldowns).
static func step_stage_mechanics(a: BattleArena, dt: float) -> void:
	a.wall_hit_cd[0] = maxf(0.0, a.wall_hit_cd[0] - dt)
	a.wall_hit_cd[1] = maxf(0.0, a.wall_hit_cd[1] - dt)

	# 1. Step active Ink Veils and update fighter cloak & synergy-ready states
	a.p1.in_ink_veil = false
	a.p1.in_enemy_veil = false
	a.p2.in_ink_veil = false
	a.p2.in_enemy_veil = false
	var v_i: int = a.ink_veils.size() - 1
	while v_i >= 0:
		var veil: Dictionary = a.ink_veils[v_i]
		veil["age"] = float(veil["age"]) + dt
		veil["owner_inside"] = false
		if float(veil["age"]) >= float(veil["duration"]):
			a.ink_veils.remove_at(v_i)
		else:
			var vpos := Vector2(veil["pos"])
			var vrad: float = float(veil["radius"])
			var own_i: int = int(veil["owner_idx"])
			for f in [a.p1, a.p2]:
				if f.state != Fighter.State.KO and absf(f.position.x - vpos.x) <= vrad and absf((f.position.y - 50.0) - vpos.y) <= vrad:
					if f.player_idx == own_i:
						f.in_ink_veil = true
						veil["owner_inside"] = true
					else:
						f.in_enemy_veil = true
		v_i -= 1

	# 1b. Step elemental Ink Synergy hazards (Spark volt puddles / Blaze scalding steam clouds)
	var hz_i: int = a.ink_hazards.size() - 1
	while hz_i >= 0:
		var hz: Dictionary = a.ink_hazards[hz_i]
		hz["age"] = float(hz["age"]) + dt
		if float(hz["age"]) >= float(hz["life"]):
			a.ink_hazards.remove_at(hz_i)
		elif not bool(hz.get("hit_done", false)):
			var h_own: int = int(hz["owner_idx"])
			var atk_h: Fighter = a.p1 if h_own == 0 else a.p2
			var tgt_h: Fighter = a.p2 if h_own == 0 else a.p1
			var hpos := Vector2(hz["pos"])
			var hrad: float = float(hz["radius"])
			if tgt_h != null and tgt_h.state != Fighter.State.KO and tgt_h.invuln_timer <= 0.0:
				if absf(tgt_h.position.x - hpos.x) <= hrad and tgt_h.position.y >= Fighter.FLOOR_Y - 125.0:
					hz["hit_done"] = true
					var is_volt: bool = (str(hz["kind"]) == "volt_puddle")
					var kbd: float = 1.0 if tgt_h.position.x >= hpos.x else -1.0
					var hres: Dictionary = tgt_h.receive_hit(
						float(hz["dmg"]), kbd, Vector2(kbd * 120.0, 0.0),
						0.22, 0.14, false, false, false, is_volt, false, false, atk_h, not is_volt
					)
					if str(hres.get("result", "miss")) in ["hit", "ko"]:
						if not is_volt:
							tgt_h.burn_timer = maxf(tgt_h.burn_timer, 2.2)
						a.vfx.spawn("hit_electric" if is_volt else "hit_fire", tgt_h.position + Vector2(0.0, -48.0), Color("#38bdf8") if is_volt else Color("#fb923c"))
						SfxPlayer.play("light_hit", 0.05, -4.0, 1.2 if is_volt else 0.9, tgt_h.position.x)
		hz_i -= 1
	if a.vfx != null:
		a.vfx.set_ink_hazards(a.ink_hazards)

	# 2. Step signature interactive stage element
	var st_type: String = str(a.stage_props.get("type", ""))
	if st_type == "vents":
		for vent in a.stage_props.get("items", []):
			vent["timer"] = float(vent["timer"]) - dt
			var vst: String = str(vent["state"])
			if float(vent["timer"]) <= 0.0:
				if vst == "idle":
					vent["state"] = "telegraph"
					vent["timer"] = 1.25
				elif vst == "telegraph":
					vent["state"] = "active"
					vent["timer"] = 1.15
					SfxPlayer.play("bubble", 0.08, -6.0, 0.92, float(vent["x"]))
				else:
					vent["state"] = "idle"
					vent["timer"] = 4.6
			if str(vent["state"]) == "active":
				var vx: float = float(vent["x"])
				for f in [a.p1, a.p2]:
					if f.state != Fighter.State.KO and f.state != Fighter.State.GRAPPLED and f.state != Fighter.State.GRAPPLE_HOLD and f.vent_cooldown <= 0.0:
						if absf(f.position.x - vx) < 42.0 and f.position.y > Fighter.FLOOR_Y - 175.0:
							f.velocity.y = -670.0
							f.grounded = false
							f.vent_cooldown = 0.65
							if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]:
								f.state_timer = maxf(f.state_timer, 0.45)
							elif f.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
								f.state = Fighter.State.AIRBORNE
							SfxPlayer.play("bubble", 0.06, -5.0, 1.30)
							a.vfx.spawn("hit_water", Vector2(vx, Fighter.FLOOR_Y - 26.0), Color("#38bdf8"))
							a.vfx.spawn("callout", Vector2(vx, f.position.y - 120.0), Color("#38bdf8"), GameState.t("vent_lift_call"))
	elif st_type == "pillars":
		var items: Array = a.stage_props.get("items", [])
		for p_i in range(items.size()):
			var pil: Dictionary = items[p_i]
			pil["hit_cd"] = maxf(0.0, float(pil["hit_cd"]) - dt)
			if int(pil["hp"]) > 0 and float(pil["hit_cd"]) <= 0.0:
				var px_i: float = float(pil["x"])
				for f in [a.p1, a.p2]:
					if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and absf(f.velocity.x) > 140.0 and absf(f.position.x - px_i) < 38.0:
						var opp_f: Fighter = a.p2 if f == a.p1 else a.p1
						damage_temple_pillar(a, p_i, 2, opp_f, f)
						break
	elif st_type == "current":
		a.stage_props["timer"] = float(a.stage_props["timer"]) - dt
		var cst: String = str(a.stage_props["state"])
		if float(a.stage_props["timer"]) <= 0.0:
			if cst == "idle":
				a.stage_props["state"] = "telegraph"
				a.stage_props["timer"] = 1.6
			elif cst == "telegraph":
				a.stage_props["state"] = "active"
				a.stage_props["timer"] = 3.2
				SfxPlayer.play("jet_dash", 0.08, -7.0, 0.78)
				a.vfx.spawn("callout", Vector2(640.0, 235.0), Color("#38bdf8"), GameState.t("current_surge_call"))
			else:
				a.stage_props["state"] = "idle"
				a.stage_props["timer"] = 5.8
				a.stage_props["dir"] = -int(a.stage_props.get("dir", 1))
		if str(a.stage_props["state"]) == "active":
			var cdir: float = float(a.stage_props.get("dir", 1))
			for f in [a.p1, a.p2]:
				if f.state != Fighter.State.KO and not (f.state in [Fighter.State.WALL_CLING, Fighter.State.GRAPPLED, Fighter.State.GRAPPLE_HOLD]):
					var anchor_resist: float = 0.40 if f.state == Fighter.State.CROUCH_ANCHOR else 1.0
					f.position.x = clampf(f.position.x + cdir * 95.0 * anchor_resist * dt, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
			for pr in a.projectiles:
				if is_instance_valid(pr) and pr.alive and absf(pr.velocity.x) > 10.0:
					pr.velocity.x = clampf(pr.velocity.x + cdir * 140.0 * dt, -920.0, 920.0)
	elif st_type == "hull_surge":
		a.stage_props["timer"] = float(a.stage_props["timer"]) - dt
		var hst: String = str(a.stage_props["state"])
		if float(a.stage_props["timer"]) <= 0.0:
			if hst == "idle":
				a.stage_props["state"] = "telegraph"
				a.stage_props["timer"] = 1.6
			elif hst == "telegraph":
				a.stage_props["state"] = "active"
				a.stage_props["timer"] = 2.6
				SfxPlayer.play("jet_dash", 0.08, -7.0, 0.72)
				a.vfx.spawn("callout", Vector2(640.0, 235.0), Color("#34d399"), GameState.t("hull_surge_call"))
			else:
				a.stage_props["state"] = "idle"
				a.stage_props["timer"] = 6.0
		if str(a.stage_props["state"]) == "active":
			for f in [a.p1, a.p2]:
				if f.state != Fighter.State.KO and not (f.state in [Fighter.State.WALL_CLING, Fighter.State.GRAPPLED, Fighter.State.GRAPPLE_HOLD]):
					var anchor_resist: float = 0.35 if f.state == Fighter.State.CROUCH_ANCHOR else 1.0
					var to_mid: float = 640.0 - f.position.x
					if absf(to_mid) > 18.0:
						f.position.x = clampf(f.position.x + signf(to_mid) * 82.0 * anchor_resist * dt, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
	elif st_type == "crystals":
		var citems: Array = a.stage_props.get("items", [])
		for c_i in range(citems.size()):
			var cry: Dictionary = citems[c_i]
			cry["hit_cd"] = maxf(0.0, float(cry["hit_cd"]) - dt)
			if not bool(cry["ready"]):
				cry["recharge"] = float(cry["recharge"]) - dt
				if float(cry["recharge"]) <= 0.0:
					cry["recharge"] = 0.0
					cry["ready"] = true
			elif float(cry["hit_cd"]) <= 0.0:
				var cx: float = float(cry["x"])
				for f in [a.p1, a.p2]:
					if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and absf(f.velocity.x) > 140.0 and absf(f.position.x - cx) < 42.0:
						var opp_f: Fighter = a.p2 if f == a.p1 else a.p1
						detonate_throne_crystal(a, c_i, opp_f, f)
						break

	a.vfx.set_ink_veils(a.ink_veils)
	var lw: float = 0.0
	var rw: float = 0.0
	if a.wall_integrity[0] == 1:
		lw = clampf(1.0 - (minf(a.p1.position.x, a.p2.position.x) - Fighter.LEFT_WALL) / 145.0, 0.0, 1.0)
	if a.wall_integrity[1] == 1:
		rw = clampf(1.0 - (Fighter.RIGHT_WALL - maxf(a.p1.position.x, a.p2.position.x)) / 145.0, 0.0, 1.0)
	a.stage.set_wall_proximity_warn(lw, rw)
	a.stage.set_interactive_state(a.stage_props, a.ink_veils)


## Checks whether an attack hitbox collides with breakable Temple pillars or volatile Throne crystals.
static func check_stage_props_hit_by_rect(a: BattleArena, rect: Rect2, attacker: Fighter, defender: Fighter, can_trigger: bool) -> void:
	if not can_trigger or a.stage_props.is_empty():
		return
	var st_type: String = str(a.stage_props.get("type", ""))
	if st_type == "pillars":
		var items: Array = a.stage_props.get("items", [])
		for i in range(items.size()):
			var pil: Dictionary = items[i]
			if int(pil["hp"]) > 0 and float(pil["hit_cd"]) <= 0.0:
				var px_i: float = float(pil["x"])
				var p_box := Rect2(px_i - 26.0, Fighter.FLOOR_Y - 190.0, 52.0, 190.0)
				if rect.intersects(p_box):
					damage_temple_pillar(a, i, 1, attacker, defender)
	elif st_type == "crystals":
		var items: Array = a.stage_props.get("items", [])
		for i in range(items.size()):
			var cry: Dictionary = items[i]
			if bool(cry["ready"]) and float(cry["hit_cd"]) <= 0.0:
				var cx: float = float(cry["x"])
				var c_box := Rect2(cx - 32.0, Fighter.FLOOR_Y - 120.0, 64.0, 88.0)
				if rect.intersects(c_box):
					detonate_throne_crystal(a, i, attacker, defender)


## Applies damage to a Sunken Temple destructible marble pillar and triggers shock/stump debris on break.
static func damage_temple_pillar(a: BattleArena, idx: int, dmg_hits: int, attacker: Fighter, victim: Fighter) -> void:
	var items: Array = a.stage_props.get("items", [])
	if idx < 0 or idx >= items.size():
		return
	var pil: Dictionary = items[idx]
	if int(pil["hp"]) <= 0:
		return
	pil["hp"] = maxi(0, int(pil["hp"]) - dmg_hits)
	pil["hit_cd"] = 0.35
	var px_i: float = float(pil["x"])
	a.vfx.spawn("hit_earth", Vector2(px_i, Fighter.FLOOR_Y - 82.0), Color("#2dd4bf"))
	SfxPlayer.play("wall_bounce", 0.06, -3.0, 1.05 if int(pil["hp"]) > 0 else 0.78, px_i)
	a.shake_mag = maxf(a.shake_mag, 8.0 if int(pil["hp"]) > 0 else 15.0)
	if int(pil["hp"]) == 0:
		a.stage.trigger_pillar_shatter_fx(px_i)
		a.stage.add_floor_decal(px_i, "crack", Color("#2dd4bf"))
		a.stage.add_battle_scar(px_i, "rubble", Color("#bae6fd"), 1.1)
		SfxPlayer.play("pillar_shatter", 0.04, -2.5, -1.0, px_i)
		a.vfx.spawn("super_ring", Vector2(px_i, Fighter.FLOOR_Y - 72.0), Color("#fbbf24"))
		a.vfx.spawn("callout", Vector2(px_i, Fighter.FLOOR_Y - 158.0), Color("#fbbf24"), GameState.t("pillar_break_call"))
		if victim != null and victim.state != Fighter.State.KO and absf(victim.position.x - px_i) <= 135.0:
			var kb_d: float = 1.0 if victim.position.x >= px_i else -1.0
			victim.receive_hit(55.0, kb_d, Vector2(260.0, -290.0), 0.42, 0.20, true, false, false, false, false, true, attacker)


## Detonates a Kraken's Throne volatile crystal, launching nearby fighters and setting respawn cooldown.
static func detonate_throne_crystal(a: BattleArena, idx: int, attacker: Fighter, victim: Fighter) -> void:
	var items: Array = a.stage_props.get("items", [])
	if idx < 0 or idx >= items.size():
		return
	var cry: Dictionary = items[idx]
	if not bool(cry["ready"]):
		return
	cry["ready"] = false
	cry["recharge"] = 8.0
	cry["hit_cd"] = 0.40
	var cx: float = float(cry["x"])
	a.vfx.spawn("ink_burst", Vector2(cx, Fighter.FLOOR_Y - 76.0), Color("#a855f7"))
	a.vfx.spawn("super_ring", Vector2(cx, Fighter.FLOOR_Y - 76.0), Color("#fbbf24"))
	a.vfx.spawn("callout", Vector2(cx, Fighter.FLOOR_Y - 154.0), Color("#c084fc"), GameState.t("crystal_burst_call"))
	a.stage.add_battle_scar(cx, "ink_stain", Color("#a855f7"), 1.05)
	SfxPlayer.play("ink_splat", 0.04, -2.0, 0.90, cx)
	a.shake_mag = maxf(a.shake_mag, 13.0)
	if victim != null and victim.state != Fighter.State.KO and absf(victim.position.x - cx) <= 145.0:
		var kb_d: float = 1.0 if victim.position.x >= cx else -1.0
		victim.receive_hit(60.0, kb_d, Vector2(280.0, -260.0), 0.40, 0.20, true, false, false, false, true, false, attacker)


## Returns true if the active arena and match state allow a once-per-match Wall Break into Sunken Galleon Hold.
static func can_wall_break(a: BattleArena) -> bool:
	return (
		not a.is_boss_fight
		and not a.wall_break_used_match
		and a.active_stage_id != GameState.StageId.KRAKEN_THRONE
		and a.active_stage_id != GameState.StageId.SUNKEN_GALLEON
	)


## Damages a boundary wall on wall-bounce/impact: cracks then triggers a once-per-match 4-beat plunge into Sunken Galleon Hold.
static func apply_wall_impact(a: BattleArena, victim: Fighter, attacker: Fighter, wall_idx: int) -> void:
	if victim == null or a.phase != BattleArena.Phase.FIGHTING:
		return
	if not can_wall_break(a):
		return
	if a.wall_hit_cd[wall_idx] > 0.0:
		return
	a.wall_hit_cd[wall_idx] = 0.50
	a.wall_integrity[wall_idx] = maxi(0, a.wall_integrity[wall_idx] - 1)
	var wall_x: float = Fighter.LEFT_WALL if wall_idx == 0 else Fighter.RIGHT_WALL
	var impact_y: float = clampf(victim.position.y - 58.0, 180.0, Fighter.FLOOR_Y - 40.0)
	if a.wall_integrity[wall_idx] == 1:
		a.stage.set_wall_cracks(2 - a.wall_integrity[0], 2 - a.wall_integrity[1])
		a.stage.trigger_wall_hit_fx(wall_idx, false, impact_y)
		a.stage.scatter_wildlife(Vector2(wall_x, impact_y), 0.95)
		a._trigger_shockwave(Vector2(wall_x, impact_y), 0.018, 0.50, 0.28)
		SfxPlayer.play("wall_bounce", 0.04, -2.0, 0.85, wall_x)
		SfxPlayer.play("counter_hit", 0.03, -5.0, -1.0, wall_x)
		a.vfx.spawn("hit_earth", Vector2(wall_x, victim.position.y - 60.0), Color("#ffd166"))
		a.vfx.spawn("callout", Vector2(wall_x + (135.0 if wall_idx == 0 else -135.0), 275.0), Color("#ffd166"), GameState.t("wall_crack_call"))
		return

	# WALL BREAK! Enter extended 4-beat cinematic plunge into Sunken Galleon Hold (once per match!)
	if attacker != null:
		attacker.grant_wall_break_momentum(8.0)
	var break_dir: float = -1.0 if wall_idx == 0 else 1.0
	var away_dir: float = -break_dir
	victim.receive_hit(65.0, away_dir, Vector2(320.0, -240.0), 0.55, 0.20, true, false, false, false, false, true, attacker)
	a.stage.trigger_wall_hit_fx(wall_idx, true, impact_y)
	a.stage.scatter_wildlife(Vector2(wall_x, impact_y), 1.5)
	a._trigger_shockwave(Vector2(wall_x, impact_y), 0.032, 0.72, 0.36)
	a._trigger_impact_frame(0.065, Color("#f5c252"), true, 0.014)
	a.hitstop_timer = 0.16
	a.slowmo_timer = 0.0
	a.shake_mag = 22.0
	a.dramatic_zoom = 0.24
	SfxPlayer.play("wall_break_boom", 0.02, -1.5, -1.0, wall_x)
	SfxPlayer.play("clash", 0.03, -2.0, 0.82, wall_x)
	SfxPlayer.play_stinger("wall_break")
	SfxPlayer.play_announcer("wall_break")
	SfxPlayer.rumble(0, 0.8, 1.0, 0.32)
	SfxPlayer.rumble(1, 0.8, 1.0, 0.32)
	a.vfx.spawn("super_ring", Vector2(wall_x, victim.position.y - 58.0), Color("#ffd166"))
	a.vfx.spawn("hit_earth", Vector2(wall_x, victim.position.y - 58.0), Color("#38bdf8"))
	BattleCinematics.trigger_kinetic_call(a, GameState.t("cine_wall_break"), Color("#ffd166"), wall_x, GameState.t("momentum_tag"), 0.85, break_dir)
	BattleCinematics.pulse_camera(a, Vector2(wall_x, impact_y), 0.22, 0.0, 0.55)

	a.wall_break_used_match = true
	a.trans_duration = 2.45
	a.phase = BattleArena.Phase.STAGE_TRANSITION
	if not a.is_training and not a.is_replay_mode:
		var local_atk_w: Fighter = a.p2 if (a.is_online and NetManager.local_slot == 1) else a.p1
		if attacker == local_atk_w:
			a.queue_or_unlock_achievement("wall_breaker", false)
	if a.hud != null and a.hud.touch_controls != null:
		a.hud.touch_controls.reset_touches()
	else:
		GameState.clear_touch_actions()
	a.trans_timer = 0.0
	a.trans_wall_idx = wall_idx
	a.trans_break_dir = break_dir
	a.trans_attacker = attacker
	a.trans_victim = victim
	a.trans_stage_swapped = false
	a.trans_landed = false
	a.trans_target_stage = GameState.StageId.SUNKEN_GALLEON


## Drives the extended 4-beat Wall Break plunge (shatter -> abyssal fall -> deck crash -> Galleon Hold reveal).
static func step_stage_transition(a: BattleArena, dt: float) -> void:
	a.trans_timer += dt
	if a.p1 != null:
		a.p1.step_cutscene_visual(dt)
	if a.p2 != null:
		a.p2.step_cutscene_visual(dt)
	var prog: float = clampf(a.trans_timer / maxf(0.5, a.trans_duration), 0.0, 1.0)
	var tun_info: Dictionary = {"active": true, "prog": prog, "dir": a.trans_break_dir, "col": Color("#f5c252")}
	a.stage.set_transition_visual(tun_info)
	a.vfx.set_transition_tunnel(tun_info)

	# Smooth cinema letterbox bars framing the extended 4-beat plunge
	var lb_k: float = 1.0
	if prog < 0.14:
		lb_k = prog / 0.14
	elif prog > 0.84:
		lb_k = 1.0 - (prog - 0.84) / 0.16
	var show_title: bool = (prog >= 0.72 and prog <= 0.96)
	a.hud.set_intro_cinema(
		true,
		clampf(lb_k, 0.0, 1.0),
		GameState.t("stage_galleon_sub") if show_title else "",
		GameState.t("stage_galleon") if show_title else "",
		Color("#34d399"),
		false
	)

	if prog < 0.20:
		# Beat 1: Shatter launch through broken wall (victim blasts inward/upward into plunge trajectory while staying framed!)
		var b1_k: float = prog / 0.20
		a.dramatic_zoom = lerpf(0.24, 0.14, b1_k)
		if a.trans_victim != null:
			var v_t1_x: float = 640.0 + a.trans_break_dir * 210.0
			a.trans_victim.position.x = lerpf(a.trans_victim.position.x, v_t1_x, clampf(dt * 9.0, 0.0, 1.0))
			a.trans_victim.position.y = lerpf(a.trans_victim.position.y, 340.0, clampf(dt * 9.0, 0.0, 1.0))
			a.trans_victim.grounded = false
			a.trans_victim.state = Fighter.State.HITSTUN
			a.trans_victim._vis_wobble = 1.0
		if a.trans_attacker != null:
			var a_t1_x: float = 640.0 - a.trans_break_dir * 120.0
			a.trans_attacker.position.x = lerpf(a.trans_attacker.position.x, a_t1_x, clampf(dt * 7.5, 0.0, 1.0))
			a.trans_attacker.position.y = lerpf(a.trans_attacker.position.y, 370.0, clampf(dt * 7.5, 0.0, 1.0))
			a.trans_attacker.grounded = false
			a.trans_attacker.facing = int(a.trans_break_dir)
	elif prog < 0.54:
		# Beat 2: Deep underwater abyssal plunge — BOTH fighters stay visible tumbling & pursuing dynamically in-frame!
		var b2_k: float = (prog - 0.20) / 0.34
		a.dramatic_zoom = lerpf(0.14, 0.06, b2_k)
		if a.trans_victim != null:
			var vx_tgt: float = 640.0 + a.trans_break_dir * lerpf(210.0, 140.0, b2_k) + sin(b2_k * PI * 3.0) * 26.0
			var vy_tgt: float = lerpf(320.0, 415.0, b2_k) + sin(b2_k * PI * 4.0) * 24.0
			a.trans_victim.position = a.trans_victim.position.lerp(Vector2(vx_tgt, vy_tgt), clampf(dt * 12.0, 0.0, 1.0))
			a.trans_victim.grounded = false
			a.trans_victim.state = Fighter.State.HITSTUN
			a.trans_victim.facing = int(-a.trans_break_dir)
			a.trans_victim.squash = Vector2(0.86 + 0.14 * sin(b2_k * PI * 6.0), 1.14 - 0.14 * sin(b2_k * PI * 6.0))
			a.trans_victim._vis_wobble = 0.95
			a.trans_victim.step_cutscene_visual(dt, {}, Vector2(a.trans_break_dir * 420.0, 260.0), false)
		if a.trans_attacker != null:
			var ax_tgt: float = 640.0 - a.trans_break_dir * lerpf(150.0, 195.0, b2_k) + cos(b2_k * PI * 2.5) * 18.0
			var ay_tgt: float = lerpf(280.0, 355.0, b2_k) + sin(b2_k * PI * 3.0 + 1.0) * 18.0
			a.trans_attacker.position = a.trans_attacker.position.lerp(Vector2(ax_tgt, ay_tgt), clampf(dt * 11.0, 0.0, 1.0))
			a.trans_attacker.grounded = false
			a.trans_attacker.state = Fighter.State.JET_DASH
			a.trans_attacker.dash_dir = int(a.trans_break_dir)
			a.trans_attacker.facing = int(a.trans_break_dir)
			a.trans_attacker.step_cutscene_visual(dt, {}, Vector2(a.trans_break_dir * 540.0, 220.0), false)
		if int(a.trans_timer * 24.0) != int((a.trans_timer - dt) * 24.0) and a.trans_victim != null:
			a.vfx.spawn("bubble_pop", a.trans_victim.position + Vector2(-a.trans_break_dir * 26.0, -40.0), Color("#7dd3fc"))
			if a.trans_attacker != null:
				a.vfx.spawn("bubble_pop", a.trans_attacker.position + Vector2(-a.trans_break_dir * 32.0, -42.0), a.trans_attacker.data["colors"]["accent"])
	else:
		# Beat 3 & 4: Swap to Sunken Galleon Hold, crash down through shattered deck ceiling, reveal!
		if not a.trans_stage_swapped:
			a.trans_stage_swapped = true
			a.active_stage_id = GameState.StageId.SUNKEN_GALLEON
			a.stage.setup(a.active_stage_id)
			a.p1.active_stage_id = a.active_stage_id
			a.p2.active_stage_id = a.active_stage_id
			a.p1._update_body_shader_uniforms()
			a.p2._update_body_shader_uniforms()
			SfxPlayer.set_combat_intensity(0.95)
			SfxPlayer.play_stage_ambience(1)
			a._clear_projectiles()
			reset_stage_mechanics(a)
			a.stage.set_transition_visual(tun_info)
			a.vfx.set_transition_tunnel(tun_info)
			if a.trans_attacker != null:
				a.trans_attacker.position = Vector2(640.0 - a.trans_break_dir * 260.0, -90.0)
				a.trans_attacker.grounded = false
				a.trans_attacker.facing = int(a.trans_break_dir)
			if a.trans_victim != null:
				a.trans_victim.position = Vector2(640.0 + a.trans_break_dir * 120.0, -135.0)
				a.trans_victim.grounded = false
				a.trans_victim.facing = int(-a.trans_break_dir)
				a.trans_victim.wall_bounce_used = false
		var p_in: float = clampf((prog - 0.54) / 0.46, 0.0, 1.0)
		var fall_k: float = clampf(p_in / 0.46, 0.0, 1.0)
		var ease_fall: float = fall_k * fall_k
		var a_end_x: float = 640.0 - a.trans_break_dir * 155.0
		var v_end_x: float = 640.0 + a.trans_break_dir * 185.0
		if a.trans_attacker != null and a.trans_attacker.state != Fighter.State.KO:
			a.trans_attacker.position.x = lerpf(640.0 - a.trans_break_dir * 260.0, a_end_x, clampf(fall_k * 1.15, 0.0, 1.0))
			if fall_k < 1.0:
				a.trans_attacker.position.y = lerpf(-90.0, Fighter.FLOOR_Y, ease_fall)
			else:
				a.trans_attacker.position.y = Fighter.FLOOR_Y
				a.trans_attacker.grounded = true
				a.trans_attacker.velocity = Vector2.ZERO
				a.trans_attacker.current_move = {}
				a.trans_attacker.state = Fighter.State.IDLE
		if a.trans_victim != null:
			a.trans_victim.position.x = lerpf(640.0 + a.trans_break_dir * 120.0, v_end_x, clampf(fall_k * 1.15, 0.0, 1.0))
			if fall_k < 1.0:
				a.trans_victim.position.y = lerpf(-135.0, Fighter.FLOOR_Y, ease_fall)
			else:
				a.trans_victim.position.y = Fighter.FLOOR_Y
				if a.trans_victim.state != Fighter.State.KO:
					a.trans_victim.grounded = true
					a.trans_victim.state = Fighter.State.KNOCKDOWN
					a.trans_victim.state_timer = 0.25
					a.trans_victim.velocity = Vector2.ZERO
				if not a.trans_landed:
					a.trans_landed = true
					a.shake_mag = 16.0
					SfxPlayer.play("land", 0.05, -2.5, 0.84, v_end_x)
					SfxPlayer.play("heavy_hit", 0.03, -4.5, -1.0, v_end_x)
					a.stage.add_floor_decal(v_end_x, "crack", Color("#f5c252"))
					a.vfx.spawn("land_puff", Vector2(v_end_x, Fighter.FLOOR_Y), Color("#fde047"))
					for _ci in range(8):
						a.vfx.spawn("coin", Vector2(v_end_x + GameState.vrandf_range(-48.0, 48.0), Fighter.FLOOR_Y - GameState.vrandf_range(12.0, 52.0)), Color("#ffd166"))
					BattleCinematics.trigger_kinetic_call(a, GameState.t("stage_galleon"), Color("#34d399"), 640.0, GameState.t("stage_galleon_sub"), 1.05, 1.0)

	if a.trans_timer >= a.trans_duration:
		a.hud.set_intro_cinema(false, 0.0, "", "", Color.WHITE, false)
		a.stage.set_transition_visual({})
		a.vfx.set_transition_tunnel({})
		a.dramatic_zoom = 0.0
		a.phase = BattleArena.Phase.FIGHTING
		a._check_round_end()

