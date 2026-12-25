class_name StageMechanics
extends RefCounted
## Interactive stage hazard simulation (vents, temple pillars, trench currents, throne crystals) and Wall Break transitions.

static func reset_stage_mechanics(a: BattleArena) -> void:
	a.wall_integrity = [2, 2]
	a.wall_hit_cd = [0.0, 0.0]
	a.floor_integrity = 2
	a.floor_hit_cd = 0.0
	a.trans_mode = "wall"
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
		a.stage.set_floor_cracks(0)
		a.stage.set_interactive_state(a.stage_props, a.ink_veils)
	if a.vfx != null:
		a.vfx.set_ink_veils(a.ink_veils)
		a.vfx.set_ink_hazards(a.ink_hazards)


## Advances Ink Veils, wall proximity warnings, and stage hazards (vents, currents, pillar/crystal cooldowns).
static func step_stage_mechanics(a: BattleArena, dt: float) -> void:
	a.wall_hit_cd[0] = maxf(0.0, a.wall_hit_cd[0] - dt)
	a.wall_hit_cd[1] = maxf(0.0, a.wall_hit_cd[1] - dt)
	a.floor_hit_cd = maxf(0.0, a.floor_hit_cd - dt)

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


## Damages a boundary wall on wall-bounce/impact: first hit cracks the wall; second hit triggers a cinematic Wall Break transition.
static func apply_wall_impact(a: BattleArena, victim: Fighter, attacker: Fighter, wall_idx: int) -> void:
	if victim == null or a.phase != BattleArena.Phase.FIGHTING:
		return
	if a.wall_hit_cd[wall_idx] > 0.0:
		return
	if a.wall_integrity[wall_idx] == 1 and a.stage_transition_used_round:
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

	# WALL BREAK! Enter 3-Beat Cinematic Stage Transition (Shatter -> Underwater Tunnel -> New Arena Crash)
	if attacker != null:
		attacker.grant_wall_break_momentum(8.0)
	var break_dir: float = -1.0 if wall_idx == 0 else 1.0
	var away_dir: float = -break_dir
	victim.receive_hit(65.0, away_dir, Vector2(320.0, -240.0), 0.55, 0.20, true, false, false, false, false, true, attacker)
	a.stage.trigger_wall_hit_fx(wall_idx, true, impact_y)
	a.stage.scatter_wildlife(Vector2(wall_x, impact_y), 1.5)
	a._trigger_shockwave(Vector2(wall_x, impact_y), 0.032, 0.72, 0.36)
	a._trigger_impact_frame(0.065, Color("#38bdf8"), true, 0.014)
	a.hitstop_timer = 0.16
	a.slowmo_timer = 0.0
	a.shake_mag = 22.0
	a.dramatic_zoom = 0.24
	SfxPlayer.play("wall_break_boom", 0.02, -1.5, -1.0, wall_x)
	SfxPlayer.play("clash", 0.03, -2.0, 0.82, wall_x)
	SfxPlayer.play_stinger("wall_break")
	SfxPlayer.play_announcer("wall_break")
	SfxPlayer.rumble(0, 0.8, 1.0, 0.30)
	SfxPlayer.rumble(1, 0.8, 1.0, 0.30)
	a.vfx.spawn("super_ring", Vector2(wall_x, victim.position.y - 58.0), Color("#ffd166"))
	a.vfx.spawn("hit_earth", Vector2(wall_x, victim.position.y - 58.0), Color("#38bdf8"))
	a.hud.show_banner(GameState.t("wall_break_call"), GameState.t("momentum_tag") + "!", Color("#ffd166"), 1.35, false)
	BattleCinematics.trigger_kinetic_call(a, GameState.t("cine_wall_break"), Color("#ffd166"), wall_x, GameState.t("momentum_tag"), 0.85, break_dir)
	BattleCinematics.pulse_camera(a, Vector2(wall_x, impact_y), 0.22, break_dir * 0.055, 0.52)

	a.stage_transition_used_round = true
	a.trans_mode = "wall"
	a.phase = BattleArena.Phase.STAGE_TRANSITION
	a.trans_timer = 0.0
	a.trans_wall_idx = wall_idx
	a.trans_break_dir = break_dir
	a.trans_attacker = attacker
	a.trans_victim = victim
	a.trans_stage_swapped = false
	a.trans_landed = false
	a.trans_target_stage = a.active_stage_id if a.is_boss_fight else (0 if a.active_stage_id >= GameState.StageId.KRAKEN_THRONE else ((a.active_stage_id + 1) % 3))


## Damages the central seafloor seal on heavy slams/knockdowns: first hit cracks it; second hit triggers vertical Abyss Break / Surface Surge.
static func apply_floor_impact(a: BattleArena, victim: Fighter, attacker: Fighter) -> void:
	if victim == null or a.phase != BattleArena.Phase.FIGHTING:
		return
	if a.stage_transition_used_round or a.floor_hit_cd > 0.0:
		return
	if victim.position.x < 430.0 or victim.position.x > 850.0:
		return
	a.floor_hit_cd = 0.65
	a.floor_integrity = maxi(0, a.floor_integrity - 1)
	if a.floor_integrity == 1:
		a.stage.set_floor_cracks(1)
		a.stage.trigger_floor_hit_fx(false)
		a.stage.add_battle_scar(victim.position.x, "crater", Color("#ffd166"), 1.05)
		a.stage.scatter_wildlife(Vector2(640.0, Fighter.FLOOR_Y - 18.0), 0.95)
		a._trigger_shockwave(Vector2(640.0, Fighter.FLOOR_Y - 18.0), 0.020, 0.48, 0.28)
		SfxPlayer.play("wall_bounce", 0.04, -2.0, 0.78, 640.0)
		a.vfx.spawn("hit_earth", Vector2(victim.position.x, Fighter.FLOOR_Y - 22.0), Color("#ffd166"))
		a.vfx.spawn("callout", Vector2(640.0, Fighter.FLOOR_Y - 165.0), Color("#ffd166"), GameState.t("floor_crack_call"))
		return

	# ABYSS BREAK / SURFACE SURGE! Max 1 stage transition per round.
	a.stage_transition_used_round = true
	var is_up: bool = (not a.is_boss_fight) and (a.active_stage_id == GameState.StageId.ABYSSAL_TRENCH)
	a.trans_mode = "abyss_up" if is_up else "abyss_down"
	if attacker != null:
		attacker.grant_wall_break_momentum(8.0)
	var break_dir: float = 1.0 if (attacker != null and victim.position.x >= attacker.position.x) else -1.0
	victim.receive_hit(65.0, break_dir, Vector2(120.0, -340.0 if is_up else -180.0), 0.55, 0.20, true, false, false, false, false, true, attacker)
	a.stage.set_floor_cracks(2)
	a.stage.trigger_floor_hit_fx(true)
	a.stage.scatter_wildlife(Vector2(640.0, Fighter.FLOOR_Y - 18.0), 1.55)
	a._trigger_shockwave(Vector2(640.0, Fighter.FLOOR_Y - 18.0), 0.036, 0.78, 0.38)
	a._trigger_impact_frame(0.068, Color("#38bdf8"), true, 0.015)
	a.hitstop_timer = 0.16
	a.slowmo_timer = 0.0
	a.shake_mag = 22.0
	a.dramatic_zoom = 0.24
	SfxPlayer.play("wall_break_boom", 0.02, -1.5, 0.88 if not is_up else 1.12, 640.0)
	SfxPlayer.play("clash", 0.03, -2.0, 0.80, 640.0)
	SfxPlayer.play_stinger("wall_break")
	SfxPlayer.play_announcer("wall_break")
	SfxPlayer.rumble(0, 0.85, 1.0, 0.30)
	SfxPlayer.rumble(1, 0.85, 1.0, 0.30)
	var call_key: String = "cine_surface_surge" if is_up else "cine_abyss_break"
	a.hud.show_banner(GameState.t(call_key), GameState.t("momentum_tag") + "!", Color("#38bdf8"), 1.35, false)
	BattleCinematics.trigger_kinetic_call(a, GameState.t(call_key), Color("#38bdf8"), 640.0, GameState.t("momentum_tag"), 0.88, 1.0 if is_up else -1.0)
	BattleCinematics.pulse_camera(a, Vector2(640.0, 380.0), 0.24, 0.048 if is_up else -0.048, 0.56)

	a.phase = BattleArena.Phase.STAGE_TRANSITION
	a.trans_timer = 0.0
	a.trans_wall_idx = 0
	a.trans_break_dir = break_dir
	a.trans_attacker = attacker
	a.trans_victim = victim
	a.trans_stage_swapped = false
	a.trans_landed = false
	a.trans_target_stage = a.active_stage_id if a.is_boss_fight else (0 if a.active_stage_id >= GameState.StageId.ABYSSAL_TRENCH else (a.active_stage_id + 1))


## Drives the 3-beat Wall Break or vertical Abyss Break cutscene (launch -> tunnel travel & stage swap -> landing impact).
static func step_stage_transition(a: BattleArena, dt: float) -> void:
	a.trans_timer += dt
	if a.p1 != null:
		a.p1.step_cutscene_visual(dt)
	if a.p2 != null:
		a.p2.step_cutscene_visual(dt)
	var prog: float = clampf(a.trans_timer / a.trans_duration, 0.0, 1.0)
	var t_col: Color = Color("#a855f7") if a.is_boss_fight else Color("#38bdf8")
	var tun_info: Dictionary = {"active": true, "prog": prog, "dir": a.trans_break_dir, "col": t_col, "mode": a.trans_mode}
	a.stage.set_transition_visual(tun_info)
	a.vfx.set_transition_tunnel({} if a.trans_mode != "wall" else tun_info)

	if a.trans_mode == "abyss_down" or a.trans_mode == "abyss_up":
		var v_dir: float = 1.0 if a.trans_mode == "abyss_down" else -1.0
		if prog < 0.26:
			a.dramatic_zoom = lerpf(0.24, 0.16, prog / 0.26)
			if a.trans_victim != null:
				a.trans_victim.position.y += v_dir * 720.0 * dt
		elif prog < 0.52:
			if a.trans_victim != null:
				a.trans_victim.position.y += v_dir * 1240.0 * dt
			if a.trans_attacker != null:
				a.trans_attacker.position.y += v_dir * 960.0 * dt
		else:
			if not a.trans_stage_swapped:
				a.trans_stage_swapped = true
				if not a.is_boss_fight:
					a.active_stage_id = a.trans_target_stage
					a.stage.setup(a.active_stage_id)
					a.p1.active_stage_id = a.active_stage_id
					a.p2.active_stage_id = a.active_stage_id
					a.p1._update_body_shader_uniforms()
					a.p2._update_body_shader_uniforms()
					SfxPlayer.play_bgm("stage_%d" % a.active_stage_id)
					SfxPlayer.play_stage_ambience(a.active_stage_id)
				else:
					a.stage.trigger_super_flash(Color("#a855f7"))
				a._clear_projectiles()
				reset_stage_mechanics(a)
				a.stage.set_transition_visual(tun_info)
				if a.trans_attacker != null:
					a.trans_attacker.position = Vector2(460.0, -110.0 if v_dir > 0.0 else 790.0)
					a.trans_attacker.grounded = false
					a.trans_attacker.facing = 1
				if a.trans_victim != null:
					a.trans_victim.position = Vector2(820.0, -160.0 if v_dir > 0.0 else 820.0)
					a.trans_victim.grounded = false
					a.trans_victim.facing = -1
					a.trans_victim.wall_bounce_used = false
			var p_in: float = clampf((prog - 0.52) / 0.48, 0.0, 1.0)
			var ease_out: float = 1.0 - pow(1.0 - p_in, 2.5)
			if a.trans_attacker != null and a.trans_attacker.state != Fighter.State.KO:
				a.trans_attacker.position.y = lerpf(-110.0 if v_dir > 0.0 else 790.0, Fighter.FLOOR_Y, minf(1.0, p_in * 1.4))
				if p_in >= 0.72:
					a.trans_attacker.position.y = Fighter.FLOOR_Y
					a.trans_attacker.grounded = true
					a.trans_attacker.velocity = Vector2.ZERO
					a.trans_attacker.current_move = {}
					a.trans_attacker.state = Fighter.State.IDLE
			if a.trans_victim != null:
				a.trans_victim.position.y = lerpf(-160.0 if v_dir > 0.0 else 820.0, Fighter.FLOOR_Y, ease_out)
				if p_in >= 0.72:
					a.trans_victim.position.y = Fighter.FLOOR_Y
					if a.trans_victim.state != Fighter.State.KO:
						a.trans_victim.grounded = true
						a.trans_victim.state = Fighter.State.KNOCKDOWN
						a.trans_victim.state_timer = 0.25
						a.trans_victim.velocity = Vector2.ZERO
					if not a.trans_landed:
						a.trans_landed = true
						a.shake_mag = 14.0
						SfxPlayer.play("land", 0.05, -3.0, 0.85, 640.0)
						a.stage.add_floor_decal(820.0, "crack", Color("#38bdf8"))
						a.stage.add_battle_scar(820.0, "crater", Color("#38bdf8"), 1.25)
						a.vfx.spawn("land_puff", Vector2(820.0, Fighter.FLOOR_Y), Color("#bae6fd"))
		if a.trans_timer >= a.trans_duration:
			a.stage.set_transition_visual({})
			a.vfx.set_transition_tunnel({})
			a.dramatic_zoom = 0.0
			a.cam_tilt_target = 0.0
			a.phase = BattleArena.Phase.FIGHTING
			a._check_round_end()
		return

	if prog < 0.24:
		a.dramatic_zoom = lerpf(0.24, 0.16, prog / 0.24)
		if a.trans_victim != null:
			a.trans_victim.position.x += a.trans_break_dir * 620.0 * dt
			a.trans_victim.position.y = lerpf(a.trans_victim.position.y, Fighter.FLOOR_Y - 125.0, clampf(dt * 8.0, 0.0, 1.0))
	elif prog < 0.50:
		if a.trans_victim != null:
			a.trans_victim.position.x += a.trans_break_dir * 1350.0 * dt
		if a.trans_attacker != null:
			a.trans_attacker.position.x += a.trans_break_dir * 950.0 * dt
	else:
		if not a.trans_stage_swapped:
			a.trans_stage_swapped = true
			if not a.is_boss_fight:
				a.active_stage_id = a.trans_target_stage
				a.stage.setup(a.active_stage_id)
				a.p1.active_stage_id = a.active_stage_id
				a.p2.active_stage_id = a.active_stage_id
				a.p1._update_body_shader_uniforms()
				a.p2._update_body_shader_uniforms()
				SfxPlayer.play_bgm("stage_%d" % a.active_stage_id)
				SfxPlayer.play_stage_ambience(a.active_stage_id)
			else:
				a.stage.trigger_super_flash(Color("#a855f7"))
			a._clear_projectiles()
			reset_stage_mechanics(a)
			a.stage.set_transition_visual(tun_info)
			a.vfx.set_transition_tunnel(tun_info)
			if a.trans_attacker != null:
				a.trans_attacker.position = Vector2(640.0 - a.trans_break_dir * 480.0, Fighter.FLOOR_Y - 60.0)
				a.trans_attacker.grounded = false
				a.trans_attacker.facing = int(a.trans_break_dir)
			if a.trans_victim != null:
				a.trans_victim.position = Vector2(640.0 - a.trans_break_dir * 220.0, Fighter.FLOOR_Y - 140.0)
				a.trans_victim.grounded = false
				a.trans_victim.facing = int(-a.trans_break_dir)
				a.trans_victim.wall_bounce_used = false
		var p_in: float = clampf((prog - 0.50) / 0.50, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p_in, 2.5)
		if a.trans_attacker != null and a.trans_attacker.state != Fighter.State.KO:
			var a_start_x: float = 640.0 - a.trans_break_dir * 480.0
			var a_end_x: float = 640.0 - a.trans_break_dir * 155.0
			a.trans_attacker.position.x = lerpf(a_start_x, a_end_x, ease_out)
			a.trans_attacker.position.y = lerpf(Fighter.FLOOR_Y - 60.0, Fighter.FLOOR_Y, minf(1.0, p_in * 1.4))
			if p_in >= 0.72:
				a.trans_attacker.grounded = true
				a.trans_attacker.velocity = Vector2.ZERO
				a.trans_attacker.current_move = {}
				a.trans_attacker.state = Fighter.State.IDLE
		if a.trans_victim != null:
			var v_start_x: float = 640.0 - a.trans_break_dir * 220.0
			var v_end_x: float = 640.0 + a.trans_break_dir * 185.0
			a.trans_victim.position.x = lerpf(v_start_x, v_end_x, ease_out)
			if p_in < 0.72:
				a.trans_victim.position.y = lerpf(Fighter.FLOOR_Y - 140.0, Fighter.FLOOR_Y, p_in / 0.72)
			else:
				a.trans_victim.position.y = Fighter.FLOOR_Y
				if a.trans_victim.state != Fighter.State.KO:
					a.trans_victim.grounded = true
					a.trans_victim.state = Fighter.State.KNOCKDOWN
					a.trans_victim.state_timer = 0.25
					a.trans_victim.velocity = Vector2.ZERO
				if not a.trans_landed:
					a.trans_landed = true
					a.shake_mag = 12.0
					SfxPlayer.play("land", 0.05, -3.0, 0.90, v_end_x)
					a.stage.add_floor_decal(v_end_x, "crack", Color("#38bdf8"))
					a.vfx.spawn("land_puff", Vector2(v_end_x, Fighter.FLOOR_Y), Color("#bae6fd"))

	if a.trans_timer >= a.trans_duration:
		a.stage.set_transition_visual({})
		a.vfx.set_transition_tunnel({})
		a.dramatic_zoom = 0.0
		a.phase = BattleArena.Phase.FIGHTING
		a._check_round_end()

