class_name BattleCinematics
extends RefCounted
## Cinematic direction engine rendered behind fighters (z_index = -1):
## - Painterly Sumi-e Ink Wash backdrop using existing feathered VFX textures (zero extra shaders)
## - Behind-fighter kinetic typography (COUNTER!, GUARD CRUSH!, PERFECT PARRY!, CLASH!, WALL/ABYSS BREAK!)
## - 9 bespoke 3-beat hit-confirmed 8-Arm Super choreographies with exact balance-safe damage splitting.
## Uses GameState.visual_rng exclusively for all purely visual strokes/debris to preserve replay determinism.

const SUPER_CINE_DURATION: float = 1.18
const BEAT2_TIME: float = 0.42
const BEAT3_TIME: float = 0.86


## Initializes or clears the arena's cinematic state dictionary.
static func reset(a: BattleArena) -> void:
	a.super_cine_active = false
	a.cine_focus_timer = 0.0
	a.cine_focus_dur = 0.35
	a.cine_focus_zoom = 0.0
	a.cine_state = {
		"wash_timer": 0.0,
		"wash_dur": 0.45,
		"wash_alpha_peak": 0.0,
		"wash_col": Color("#38bdf8"),
		"wash_focus": Vector2(640.0, 360.0),
		"wash_time": 0.0,
		"strokes": [],
		"kinetic_timer": 0.0,
		"kinetic_dur": 0.72,
		"kinetic_text": "",
		"kinetic_sub": "",
		"kinetic_col": Color("#fde047"),
		"kinetic_pos": Vector2(640.0, 290.0),
		"kinetic_tilt": 1.0,
		"super": {},
	}
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = false


## Triggers a behind-fighter painterly Sumi-e Ink Wash backdrop around focus_pos.
static func trigger_sumi_wash(a: BattleArena, focus_pos: Vector2, col: Color, dur: float = 0.48, alpha_peak: float = 0.82) -> void:
	if a._is_resimulating:
		return
	if a.cine_state.is_empty():
		reset(a)
	var strokes: Array = []
	var count: int = 8 if OS.has_feature("web") else 12
	for i in range(count):
		var ang: float = (float(i) / float(count)) * TAU + GameState.vrandf_range(-0.18, 0.18)
		strokes.append({
			"ang": ang,
			"dist": GameState.vrandf_range(95.0, 240.0),
			"len": GameState.vrandf_range(260.0, 520.0),
			"h": GameState.vrandf_range(28.0, 68.0),
			"spd": GameState.vrandf_range(0.6, 1.3),
			"is_light": (i % 3 == 0),
			"flip": (i % 2 == 0),
		})
	a.cine_state["wash_timer"] = maxf(0.08, dur)
	a.cine_state["wash_dur"] = maxf(0.08, dur)
	a.cine_state["wash_alpha_peak"] = clampf(alpha_peak, 0.1, 1.0)
	a.cine_state["wash_col"] = col
	a.cine_state["wash_focus"] = focus_pos
	a.cine_state["wash_time"] = 0.0
	a.cine_state["strokes"] = strokes
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = true
		a.cinematic_bg_layer.queue_redraw()


## Triggers a dramatic behind-fighter kinetic typography callout with a painterly ink-brush ribbon.
static func trigger_kinetic_call(
	a: BattleArena,
	text: String,
	col: Color,
	focus_x: float = 640.0,
	sub_text: String = "",
	dur: float = 0.72,
	tilt_dir: float = 1.0
) -> void:
	if a._is_resimulating:
		return
	if a.cine_state.is_empty():
		reset(a)
	var is_touch: bool = GameState.is_touch_active()
	var ky: float = (224.0 if is_touch else 236.0) if a.super_cine_active else (258.0 if is_touch else 288.0)
	var kx: float = clampf(focus_x, 380.0, 900.0)
	a.cine_state["kinetic_timer"] = maxf(0.18, dur)
	a.cine_state["kinetic_dur"] = maxf(0.18, dur)
	a.cine_state["kinetic_text"] = text
	a.cine_state["kinetic_sub"] = sub_text
	a.cine_state["kinetic_col"] = col
	a.cine_state["kinetic_pos"] = Vector2(kx, ky)
	a.cine_state["kinetic_tilt"] = -1.0 if tilt_dir < 0.0 else 1.0
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = true
		a.cinematic_bg_layer.queue_redraw()


## Requests a brief camera focus and zoom pulse on a dramatic combat beat (horizon stays level).
static func pulse_camera(a: BattleArena, focus_pos: Vector2, zoom_boost: float, _tilt_rad: float = 0.0, dur: float = 0.34) -> void:
	if a._is_resimulating:
		return
	a.cine_focus_pos = focus_pos
	a.cine_focus_zoom = maxf(a.cine_focus_zoom, zoom_boost)
	a.cine_focus_dur = maxf(0.10, dur)
	a.cine_focus_timer = maxf(a.cine_focus_timer, dur)


## Advances non-simulation cinematic visuals (wash decay, kinetic callout decay, camera focus pulse).
static func step_visuals(a: BattleArena, raw_dt: float) -> void:
	if a.cine_focus_timer > 0.0:
		a.cine_focus_timer = maxf(0.0, a.cine_focus_timer - raw_dt)
		if a.cine_focus_timer <= 0.0:
			a.cine_focus_zoom = 0.0

	if a.cine_state.is_empty():
		return
	var active: bool = a.super_cine_active
	if float(a.cine_state.get("wash_timer", 0.0)) > 0.0:
		a.cine_state["wash_timer"] = maxf(0.0, float(a.cine_state["wash_timer"]) - raw_dt)
		a.cine_state["wash_time"] = float(a.cine_state.get("wash_time", 0.0)) + raw_dt
		active = true
	if float(a.cine_state.get("kinetic_timer", 0.0)) > 0.0:
		a.cine_state["kinetic_timer"] = maxf(0.0, float(a.cine_state["kinetic_timer"]) - raw_dt)
		active = true
	if a.cinematic_bg_layer != null:
		a.cinematic_bg_layer.visible = active
		if active:
			a.cinematic_bg_layer.queue_redraw()


static func _super_tag_for(cname: String) -> String:
	match cname:
		"titan":
			return "super_vortex"
		"spark":
			return "super_blitz"
		"mirage":
			return "super_sweep"
		"cloud":
			return "super_nova"
		"zephyr":
			return "super_hurricane"
		"terra":
			return "super_tectonic"
		"blaze":
			return "super_inferno"
		"aqua":
			return "super_tsunami"
		_:
			return "super_abyss"


## Begins a hit-confirmed 3-beat bespoke 8-Arm Super choreography without changing total Super damage.
static func begin_super_cinematic(
	a: BattleArena,
	attacker: Fighter,
	defender: Fighter,
	move_data: Dictionary,
	remaining_hits: int,
	is_projectile_super: bool = false
) -> void:
	if a.super_cine_active or attacker == null or defender == null:
		return
	if attacker.state == Fighter.State.KO or defender.state == Fighter.State.KO:
		return
	if a.cine_state.is_empty():
		reset(a)

	var cname: String = str(attacker.data.get("codename", "titan"))
	var super_tag: String = str(move_data.get("tag", ""))
	if super_tag == "":
		super_tag = _super_tag_for(cname)
	var acc: Color = attacker.data["colors"]["accent"]
	var ink_c: Color = attacker.data["colors"]["ink"]
	var per_hit_raw: float = maxf(0.0, float(move_data.get("damage", 56.0)))
	var total_rem_dmg: float = per_hit_raw * float(maxi(1, remaining_hits))
	var atk_dir: float = 1.0 if defender.position.x >= attacker.position.x else -1.0
	var mid_pt: Vector2 = attacker.position.lerp(defender.position, 0.52) + Vector2(0.0, -78.0)
	mid_pt.x = clampf(mid_pt.x, 300.0, 980.0)
	mid_pt.y = clampf(mid_pt.y, 260.0, 520.0)

	# Anchor spacing slightly so both fighters stay framed cleanly on all aspect ratios
	var def_anchor: Vector2 = Vector2(clampf(mid_pt.x + atk_dir * 96.0, Fighter.LEFT_WALL + 75.0, Fighter.RIGHT_WALL - 75.0), Fighter.FLOOR_Y)
	var atk_anchor: Vector2 = Vector2(clampf(mid_pt.x - atk_dir * 112.0, Fighter.LEFT_WALL + 75.0, Fighter.RIGHT_WALL - 75.0), Fighter.FLOOR_Y)

	a.super_cine_active = true
	attacker.multi_hits_left = 0
	attacker.cancel_window = false
	attacker.invuln_timer = maxf(attacker.invuln_timer, SUPER_CINE_DURATION + 0.12)
	attacker.velocity = Vector2.ZERO
	defender.velocity = Vector2.ZERO
	defender.state = Fighter.State.HITSTUN
	defender.state_timer = SUPER_CINE_DURATION + 0.15

	var kb_final: Vector2 = move_data.get("knockback", Vector2(390.0, -260.0))
	a.cine_state["super"] = {
		"codename": cname,
		"super_tag": super_tag,
		"attacker": attacker,
		"defender": defender,
		"acc": acc,
		"ink": ink_c,
		"dir": atk_dir,
		"mid": mid_pt,
		"atk_start": attacker.position,
		"def_start": defender.position,
		"atk_anchor": atk_anchor,
		"def_anchor": def_anchor,
		"total_dmg": total_rem_dmg,
		"kb_final": kb_final,
		"applies_venom": bool(move_data.get("venom", false)),
		"applies_burn": bool(move_data.get("burn", false)),
		"is_proj": is_projectile_super,
		"timer": 0.0,
		"beat2_done": false,
		"beat3_done": false,
	}

	var sub_title: String = GameState.t("super_sub_" + cname)
	trigger_sumi_wash(a, mid_pt, acc, SUPER_CINE_DURATION + 0.18, 0.62)
	trigger_kinetic_call(a, sub_title, acc, mid_pt.x, GameState.t("super_call"), SUPER_CINE_DURATION - 0.08, atk_dir)
	pulse_camera(a, mid_pt, 0.22, atk_dir * 0.052, SUPER_CINE_DURATION)
	a.dramatic_zoom = maxf(a.dramatic_zoom, 0.18)
	a.stage.scatter_wildlife(mid_pt, 1.35)


## Advances the active 3-beat Super cinematic deterministically on FIXED_DT.
static func step_super_cinematic(a: BattleArena, dt: float) -> void:
	if not a.super_cine_active:
		return
	var sc: Dictionary = a.cine_state.get("super", {})
	if sc.is_empty():
		a.super_cine_active = false
		return

	var atk: Fighter = sc.get("attacker", null)
	var def: Fighter = sc.get("defender", null)
	if atk == null or not is_instance_valid(atk) or def == null or not is_instance_valid(def):
		a.super_cine_active = false
		a.cine_state["super"] = {}
		return

	sc["timer"] = float(sc["timer"]) + dt
	var t: float = float(sc["timer"])
	var prog: float = clampf(t / SUPER_CINE_DURATION, 0.0, 1.0)
	var cname: String = str(sc["codename"])
	var dir_x: float = float(sc["dir"])
	var mid_pt: Vector2 = sc["mid"]
	var acc: Color = sc["acc"]
	var atk_a: Vector2 = sc["atk_anchor"]
	var def_a: Vector2 = sc["def_anchor"]

	var prev_atk_pos: Vector2 = atk.position
	var prev_def_pos: Vector2 = def.position

	# Keep Sumi-e wash focused on live action midpoint
	a.cine_state["wash_focus"] = mid_pt
	a.cine_state["wash_timer"] = maxf(float(a.cine_state.get("wash_timer", 0.0)), 0.18)
	a.cine_state["wash_time"] = float(a.cine_state.get("wash_time", 0.0)) + dt

	# --- Character-Specific Motion Choreography ---
	var atk_phase: String = "active"
	var atk_phase_prog: float = 0.0
	if t < BEAT2_TIME:
		var k1: float = clampf(t / BEAT2_TIME, 0.0, 1.0)
		var e1: float = 1.0 - pow(1.0 - k1, 2.2)
		if k1 < 0.22:
			atk_phase = "startup"
			atk_phase_prog = clampf(k1 / 0.22, 0.0, 1.0)
		else:
			atk_phase = "active"
			atk_phase_prog = clampf((k1 - 0.22) / 0.78, 0.0, 1.0)
		match cname:
			"titan":
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(dir_x * 26.0, -28.0), e1)
				def.position = sc["def_start"].lerp(Vector2(def_a.x - dir_x * 16.0, Fighter.FLOOR_Y - 125.0 * e1), e1)
			"spark":
				var zig: float = sin(k1 * PI * 4.0) * 145.0
				atk.position = Vector2(clampf(def_a.x + zig, Fighter.LEFT_WALL + 60.0, Fighter.RIGHT_WALL - 60.0), Fighter.FLOOR_Y - absf(cos(k1 * PI * 2.0)) * 42.0)
				def.position = sc["def_start"].lerp(def_a, e1)
			"mirage":
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(-dir_x * 38.0, -18.0), e1)
				atk.camo_alpha = lerpf(1.0, 0.45, sin(k1 * PI))
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -34.0 * e1), e1)
			"cloud":
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(0.0, -110.0 * e1), e1)
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -68.0 * sin(k1 * PI * 0.5)), e1)
			"zephyr":
				atk.position = sc["atk_start"].lerp(Vector2(mid_pt.x - dir_x * 74.0, Fighter.FLOOR_Y - 140.0 * e1), e1)
				def.position = sc["def_start"].lerp(Vector2(def_a.x, Fighter.FLOOR_Y - 175.0 * e1), e1)
			"terra":
				atk.position = sc["atk_start"].lerp(atk_a, e1)
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -24.0 * e1), e1)
			"blaze":
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(dir_x * 16.0, -30.0 * sin(k1 * PI)), e1)
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -56.0 * e1), e1)
			"aqua":
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(-dir_x * 20.0, -64.0 * e1), e1)
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -32.0 * e1), e1)
			_: # kraken
				atk.position = sc["atk_start"].lerp(atk_a + Vector2(-dir_x * 12.0, -52.0 * e1), e1)
				def.position = sc["def_start"].lerp(def_a + Vector2(0.0, -96.0 * e1), e1)
	elif t < BEAT3_TIME:
		var k2: float = clampf((t - BEAT2_TIME) / (BEAT3_TIME - BEAT2_TIME), 0.0, 1.0)
		var e2: float = k2 * k2
		atk_phase = "active"
		atk_phase_prog = k2
		match cname:
			"titan":
				atk.position = Vector2(atk_a.x + dir_x * 46.0, lerpf(Fighter.FLOOR_Y - 28.0, Fighter.FLOOR_Y, e2))
				def.position = Vector2(def_a.x - dir_x * 10.0, lerpf(Fighter.FLOOR_Y - 125.0, Fighter.FLOOR_Y - 12.0, e2))
			"spark":
				var zig2: float = cos(k2 * PI * 3.0) * 125.0
				atk.position = Vector2(clampf(def_a.x + zig2, Fighter.LEFT_WALL + 60.0, Fighter.RIGHT_WALL - 60.0), Fighter.FLOOR_Y - 36.0 * sin(k2 * PI))
				def.position = def_a + Vector2(0.0, -28.0 * sin(k2 * PI))
			"mirage":
				atk.position = Vector2(lerpf(atk_a.x - dir_x * 38.0, def_a.x + dir_x * 92.0, e2), Fighter.FLOOR_Y - 24.0 * sin(k2 * PI))
				atk.camo_alpha = 1.0
				def.position = def_a + Vector2(0.0, -34.0)
			"zephyr":
				atk.position = Vector2(lerpf(mid_pt.x - dir_x * 74.0, def_a.x - dir_x * 48.0, e2), lerpf(Fighter.FLOOR_Y - 140.0, Fighter.FLOOR_Y - 26.0, e2))
				def.position = Vector2(def_a.x, lerpf(Fighter.FLOOR_Y - 175.0, Fighter.FLOOR_Y - 10.0, e2))
			"aqua":
				atk.position = Vector2(lerpf(atk_a.x - dir_x * 20.0, atk_a.x + dir_x * 42.0, e2), lerpf(Fighter.FLOOR_Y - 64.0, Fighter.FLOOR_Y, e2))
				def.position = def_a + Vector2(dir_x * 28.0 * e2, -48.0 * sin(k2 * PI))
			_:
				atk.position = atk_a + Vector2(dir_x * 32.0 * k2, 0.0)
				def.position = def_a + Vector2(0.0, lerpf(-60.0, -14.0, e2))
	else:
		var k3: float = clampf((t - BEAT3_TIME) / maxf(0.01, SUPER_CINE_DURATION - BEAT3_TIME), 0.0, 1.0)
		if k3 < 0.38:
			atk_phase = "active"
			atk_phase_prog = 0.72 + 0.28 * (k3 / 0.38)
		else:
			atk_phase = "recovery"
			atk_phase_prog = (k3 - 0.38) / 0.62
		atk.position.y = lerpf(atk.position.y, Fighter.FLOOR_Y, minf(1.0, dt * 8.0))
		if bool(sc["beat3_done"]):
			def.velocity.y += Fighter.GRAVITY * 0.55 * dt
			def.position += def.velocity * dt * 0.65
			def.position.x = clampf(def.position.x, Fighter.LEFT_WALL + 44.0, Fighter.RIGHT_WALL - 44.0)
			if def.position.y >= Fighter.FLOOR_Y:
				def.position.y = Fighter.FLOOR_Y
				def.velocity.y = 0.0

	# Update facing after choreography moves so teleport/zigzag strikes always swing at the opponent
	atk.facing = 1 if def.position.x >= atk.position.x else -1
	def.facing = -atk.facing

	# Drive live 8-arm Super poses, visual velocity, and grounded flags every tick
	var atk_info: Dictionary = {
		"arms_used": 8,
		"phase": atk_phase,
		"progress": atk_phase_prog,
		"tag": str(sc.get("super_tag", _super_tag_for(cname))),
		"spawn_proj": "",
	}
	var inv_dt: float = 1.0 / maxf(dt, 0.001)
	var atk_vis_vel: Vector2 = (atk.position - prev_atk_pos) * inv_dt
	var def_vis_vel: Vector2 = (def.position - prev_def_pos) * inv_dt
	var atk_g: bool = (atk.position.y >= Fighter.FLOOR_Y - 3.0)
	var def_g: bool = (def.position.y >= Fighter.FLOOR_Y - 3.0)
	atk.step_cutscene_visual(dt, atk_info, atk_vis_vel, atk_g)
	def.step_cutscene_visual(dt, {}, def_vis_vel, def_g)

	# --- BEAT 2: Mid-Climax Hit (38% of remaining Super damage, non-lethal clamp if > 1 HP so KO lands on Beat 3!) ---
	if not bool(sc["beat2_done"]) and t >= BEAT2_TIME:
		sc["beat2_done"] = true
		var raw_b2: float = float(sc["total_dmg"]) * 0.38
		var dmg_b2: int = int(roundf(raw_b2 * atk.dmg_deal_mult * float(def.data.get("dmg_taken_mult", 1.0))))
		if def.hp > 1.0:
			var applied_b2: int = mini(dmg_b2, maxi(0, int(ceilf(def.hp)) - 1))
			if applied_b2 > 0:
				def.hp = maxf(1.0, def.hp - float(applied_b2))
				atk.register_combo_hit(applied_b2)
		def.flash_timer = 0.14
		def.flash_color = acc
		def._vis_wobble = 1.0
		atk.squash = Vector2(1.14, 0.88)
		def.squash = Vector2(0.86, 1.14)
		var hit_p2: Vector2 = def.position + Vector2(0.0, -56.0)
		_spawn_character_beat_vfx(a, cname, mid_pt, def.position, acc, false)
		BattlePostFX.trigger_shockwave(a, hit_p2, 0.018, 0.44, 0.24)
		pulse_camera(a, hit_p2, 0.24, -dir_x * 0.055, 0.44)
		a.shake_mag = 12.0
		SfxPlayer.play("heavy_hit", 0.03, -1.5, 1.12, hit_p2.x)
		SfxPlayer.play_elemental_hit(str(atk.data.get("style", "")), true, 1.10, hit_p2.x)
		SfxPlayer.rumble(def.player_idx, 0.55, 0.78, 0.16)

	# --- BEAT 3: Grand Finisher Impact (62% of remaining Super damage + Permanent Battle Scar + KO Slow-Mo!) ---
	if not bool(sc["beat3_done"]) and t >= BEAT3_TIME:
		sc["beat3_done"] = true
		var raw_b3: float = float(sc["total_dmg"]) * 0.62
		var kb_f: Vector2 = Vector2(dir_x * absf(Vector2(sc["kb_final"]).x), Vector2(sc["kb_final"]).y)
		if bool(sc["applies_venom"]):
			def.venom_stacks = mini(3, def.venom_stacks + 1)
		if bool(sc["applies_burn"]):
			def.burn_timer = maxf(def.burn_timer, 2.8)
		var dmg_b3: float = raw_b3 * atk.dmg_deal_mult * float(def.data.get("dmg_taken_mult", 1.0))
		def.apply_direct_throw_damage(dmg_b3, kb_f, atk)
		var hit_p3: Vector2 = def.position + Vector2(0.0, -56.0)
		atk.squash = Vector2(1.20, 0.84)
		def.squash = Vector2(0.80, 1.22)
		_spawn_character_beat_vfx(a, cname, mid_pt, def.position, acc, true)
		BattlePostFX.trigger_super_finisher(a, atk, def, hit_p3)
		# Clear transient foreground bursts before Beat 3 so the behind-fighter kinetic title stays razor-sharp
		if a.vfx != null:
			a.vfx.clear_transient()
		a.stage.add_battle_scar(def.position.x, _scar_kind_for(cname), acc, 1.25)
		BattlePostFX.trigger_lens_ink(a, sc["ink"], 4)
		pulse_camera(a, hit_p3, 0.30, dir_x * 0.048, 0.38)
		a.shake_mag = 22.0
		SfxPlayer.play("heavy_hit", 0.02, -0.5, 0.92, hit_p3.x)
		SfxPlayer.play_vocal(str(def.data.get("codename", "")), "hurt", def.position.x)
		SfxPlayer.rumble(def.player_idx, 0.85, 1.0, 0.28)
		if def.hp <= 0.0:
			var wins_after: int = (a.p1_wins + 1) if atk == a.p1 else (a.p2_wins + 1)
			var is_match_ko: bool = (not a.is_training) and (wins_after >= a.rounds_to_win)
			a.stage.trigger_ko_finish(hit_p3, acc)
			BattlePostFX.trigger_impact_frame(a, 0.085 if is_match_ko else 0.055, acc, is_match_ko, 0.009)
			BattlePostFX.trigger_shockwave(a, hit_p3, 0.032, 0.82, 0.40)
			a.ko_focus_timer = 0.95 if is_match_ko else 0.78
			a.ko_focus_pos = hit_p3
			a._is_match_ko_slowmo = is_match_ko
			a.slowmo_timer = 1.15 if is_match_ko else 0.90
			SfxPlayer.duck_music(0.95)
			SfxPlayer.play("ko_finish", 0.02, -1.5, -1.0, hit_p3.x)
			if is_match_ko:
				SfxPlayer.play_stinger("ko")
				SfxPlayer.play_announcer("dramatic_finish")
			elif atk.hp >= atk.max_hp:
				SfxPlayer.play_announcer("perfect")
			else:
				SfxPlayer.play_announcer("ko")
		else:
			BattlePostFX.trigger_impact_frame(a, 0.042, acc, false, 0.006)

	# --- Settle back to live arena ---
	if prog >= 1.0:
		a.super_cine_active = false
		a.cine_state["super"] = {}
		atk.camo_alpha = 1.0
		atk.position.y = Fighter.FLOOR_Y
		atk.grounded = true
		atk.current_move = {}
		atk.state = Fighter.State.IDLE
		atk.velocity = Vector2.ZERO
		if def.state != Fighter.State.KO:
			def.position.x = clampf(def.position.x, Fighter.LEFT_WALL + 40.0, Fighter.RIGHT_WALL - 40.0)
			if def.position.y >= Fighter.FLOOR_Y:
				def.position.y = Fighter.FLOOR_Y
				def.grounded = true
		if not a.is_training:
			a._check_round_end()


static func _scar_kind_for(cname: String) -> String:
	match cname:
		"blaze", "spark":
			return "scorch"
		"mirage", "kraken", "aqua", "cloud":
			return "ink_stain"
		_:
			return "crater"


static func _spawn_character_beat_vfx(a: BattleArena, cname: String, _mid_pt: Vector2, def_pos: Vector2, acc: Color, is_finisher: bool) -> void:
	var pt: Vector2 = def_pos + Vector2(0.0, -54.0)
	match cname:
		"titan":
			a.vfx.spawn("hit_earth", pt, acc)
			if is_finisher:
				a.vfx.spawn("land_puff", Vector2(def_pos.x, Fighter.FLOOR_Y), Color("#fde68a"))
		"spark":
			a.vfx.spawn("hit_electric", pt, Color("#fde047"))
		"mirage":
			a.vfx.spawn("ink_burst", pt, acc)
			a.vfx.spawn("hit_ink", pt, Color("#2dd4bf"))
		"cloud":
			a.vfx.spawn("bubble_pop", pt, Color("#bae6fd"))
			if is_finisher:
				a.vfx.spawn("hit_water", pt, acc)
		"zephyr":
			a.vfx.spawn("hit_air", pt, acc)
		"terra":
			a.vfx.spawn("hit_earth", pt, acc)
			if is_finisher:
				a.vfx.spawn("land_puff", Vector2(def_pos.x, Fighter.FLOOR_Y), Color("#a7f3d0"))
		"blaze":
			a.vfx.spawn("hit_fire", pt, Color("#fb923c"))
		"aqua":
			a.vfx.spawn("hit_water", pt, Color("#38bdf8"))
		_:
			a.vfx.spawn("hit_void", pt, Color("#a855f7"))
			a.vfx.spawn("ink_burst", pt, acc)


## Renders the behind-fighter cinematic layer (Sumi-e Ink Wash, bespoke Super backdrops, and kinetic typography).
static func draw_bg_layer(a: BattleArena, canvas: CanvasItem) -> void:
	if a.cine_state.is_empty():
		return
	var wash_t: float = float(a.cine_state.get("wash_timer", 0.0))
	var kin_t: float = float(a.cine_state.get("kinetic_timer", 0.0))
	if wash_t <= 0.0 and kin_t <= 0.0 and not a.super_cine_active:
		return

	var wb: Vector2 = a.stage._get_world_x_bounds() if a.stage != null else Vector2(-640.0, 1920.0)
	var min_x: float = wb.x - 160.0
	var max_x: float = wb.y + 160.0
	var span_w: float = max_x - min_x

	# 1. Sumi-e Ink Wash Backdrop (behind fighters, above stage!)
	if wash_t > 0.0 or a.super_cine_active:
		var dur: float = maxf(0.08, float(a.cine_state.get("wash_dur", 0.48)))
		var peak: float = float(a.cine_state.get("wash_alpha_peak", 0.82))
		var fade: float = clampf(wash_t / minf(0.18, dur), 0.0, 1.0)
		var wa: float = maxf(0.86 if a.super_cine_active else 0.0, fade * peak)
		var w_col: Color = a.cine_state.get("wash_col", Color("#38bdf8"))
		var w_foc: Vector2 = a.cine_state.get("wash_focus", Vector2(640.0, 360.0))
		var wt: float = float(a.cine_state.get("wash_time", 0.0))

		# Deep desaturated ocean-ink wash veil covering full overscanned arena (kept translucent so fighters pop)
		canvas.draw_rect(Rect2(min_x, -420.0, span_w, 1520.0), Color(0.012, 0.018, 0.042, 0.56 * wa))

		# Feathered ink blot & mist clouds expanding behind fighters
		if GameState.tex_ink_blot != null:
			for bi in range(3):
				var br: float = 280.0 + float(bi) * 140.0 + sin(wt * 3.0 + float(bi)) * 18.0
				var ba: float = (0.36 - float(bi) * 0.08) * wa
				canvas.draw_set_transform(w_foc + Vector2(float(bi - 1) * 130.0, float(bi % 2) * 32.0 - 16.0), wt * (0.25 if bi % 2 == 0 else -0.20), Vector2(1.45, 0.92))
				canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(w_col.r * 0.25, w_col.g * 0.25, w_col.b * 0.32, ba))
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if GameState.tex_glow != null:
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(w_foc.x - 420.0, w_foc.y - 340.0, 840.0, 680.0), false, Color(w_col.r, w_col.g, w_col.b, 0.32 * wa))
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(w_foc.x - 220.0, w_foc.y - 190.0, 440.0, 380.0), false, Color(0.96, 0.98, 1.0, 0.20 * wa))

		if GameState.tex_vortex_ring != null:
			var vr: float = 240.0 + sin(wt * 6.0) * 14.0
			canvas.draw_set_transform(w_foc, wt * 1.4, Vector2(1.2, 0.88))
			canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vr, -vr, vr * 2.0, vr * 2.0), false, Color(w_col.r, w_col.g, w_col.b, 0.44 * wa))
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Sweeping calligraphy brush strokes radiating from focal point
		if GameState.tex_slash_arc != null:
			var strokes: Array = a.cine_state.get("strokes", [])
			for st in strokes:
				var ang: float = float(st["ang"]) + wt * float(st["spd"]) * 0.10
				var dist: float = float(st["dist"]) + sin(wt * 4.5 + ang) * 16.0
				var slen: float = float(st["len"])
				var sh: float = float(st["h"])
				var sc_pos: Vector2 = w_foc + Vector2(cos(ang), sin(ang)) * dist
				var s_col: Color = Color(0.96, 0.98, 1.0, 0.30 * wa) if bool(st["is_light"]) else Color(w_col.r, w_col.g, w_col.b, 0.48 * wa)
				canvas.draw_set_transform(sc_pos, ang, Vector2(1.0, -1.0 if bool(st["flip"]) else 1.0))
				canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-slen * 0.5, -sh * 0.5, slen, sh), false, s_col)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Bespoke Painterly Super Finisher Backdrop Art (strictly using assets/vfx/ kit!)
	if a.super_cine_active:
		_draw_super_backdrop(canvas, a.cine_state.get("super", {}))

	# 3. Behind-Fighter Kinetic Typography (COUNTER!, GUARD CRUSH!, PERFECT PARRY!, CLASH!, Super title)
	if kin_t > 0.0:
		var k_dur: float = maxf(0.18, float(a.cine_state.get("kinetic_dur", 0.72)))
		var k_prog: float = 1.0 - clampf(kin_t / k_dur, 0.0, 1.0)
		var k_fade: float = 1.0 if k_prog < 0.70 else (1.0 - (k_prog - 0.70) / 0.30)
		var slam: float = 1.0
		if k_prog < 0.14:
			slam = lerpf(1.72, 0.95, k_prog / 0.14)
		elif k_prog < 0.24:
			slam = lerpf(0.95, 1.03, (k_prog - 0.14) / 0.10)
		else:
			slam = lerpf(1.03, 1.0, clampf((k_prog - 0.24) / 0.18, 0.0, 1.0))
		var k_pos: Vector2 = a.cine_state.get("kinetic_pos", Vector2(640.0, 290.0))
		var k_col: Color = a.cine_state.get("kinetic_col", Color("#fde047"))
		var k_txt: String = str(a.cine_state.get("kinetic_text", ""))
		var k_sub: String = str(a.cine_state.get("kinetic_sub", ""))
		var k_tilt: float = float(a.cine_state.get("kinetic_tilt", 1.0)) * -0.055

		canvas.draw_set_transform(k_pos, k_tilt, Vector2(slam, slam))
		# Painterly brushed ribbon backdrop (tex_slash_arc + tex_ink_blot + tex_glow)
		if GameState.tex_glow != null:
			canvas.draw_texture_rect(GameState.tex_glow, Rect2(-380.0, -90.0, 760.0, 180.0), false, Color(k_col.r, k_col.g, k_col.b, 0.34 * k_fade))
		if GameState.tex_ink_blot != null:
			canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(-330.0, -68.0, 660.0, 136.0), false, Color(0.015, 0.025, 0.06, 0.72 * k_fade))
		if GameState.tex_slash_arc != null:
			canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-410.0, -56.0, 820.0, 118.0), false, Color(0.02, 0.03, 0.08, 0.86 * k_fade))
			canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-385.0, -62.0, 770.0, 42.0), false, Color(k_col.r, k_col.g, k_col.b, 0.78 * k_fade))
			canvas.draw_set_transform(k_pos, k_tilt, Vector2(slam, -slam))
			canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-385.0, -56.0, 770.0, 38.0), false, Color(1.0, 0.96, 0.82, 0.56 * k_fade))
			canvas.draw_set_transform(k_pos, k_tilt, Vector2(slam, slam))

		var f_bold: Font = GameState.ui_font_bold
		if k_sub != "":
			GameState.draw_ui_text(canvas, f_bold, Vector2(-360.0, -34.0), k_sub, HORIZONTAL_ALIGNMENT_CENTER, 720.0, 20, Color(0.95, 0.98, 1.0, 0.92 * k_fade))
		var main_sz: int = 66 if k_txt.length() <= 14 else 52
		# Thick offset ink drop-shadow + bright elemental face text
		GameState.draw_ui_text(canvas, f_bold, Vector2(-395.0, 28.0), k_txt, HORIZONTAL_ALIGNMENT_CENTER, 790.0, main_sz, Color(0.01, 0.02, 0.05, 0.96 * k_fade))
		GameState.draw_ui_text(canvas, f_bold, Vector2(-401.0, 22.0), k_txt, HORIZONTAL_ALIGNMENT_CENTER, 790.0, main_sz, Color(0.01, 0.02, 0.05, 0.85 * k_fade))
		GameState.draw_ui_text(canvas, f_bold, Vector2(-398.0, 25.0), k_txt, HORIZONTAL_ALIGNMENT_CENTER, 790.0, main_sz, Color(k_col.r, k_col.g, k_col.b, k_fade))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_super_backdrop(canvas: CanvasItem, sc: Dictionary) -> void:
	if sc.is_empty():
		return
	var cname: String = str(sc.get("codename", "titan"))
	var mid_pt: Vector2 = sc.get("mid", Vector2(640.0, 360.0))
	var acc: Color = sc.get("acc", Color("#38bdf8"))
	var t: float = float(sc.get("timer", 0.0))
	var prog: float = clampf(t / SUPER_CINE_DURATION, 0.0, 1.0)
	var intensity: float = sin(clampf(prog, 0.0, 1.0) * PI)
	var def_a: Vector2 = sc.get("def_anchor", Vector2(720.0, Fighter.FLOOR_Y))

	match cname:
		"titan":
			if GameState.tex_shock_ring != null:
				for ri in range(2):
					var rp: float = fmod(t * 2.2 + float(ri) * 0.5, 1.0)
					var rr: float = lerpf(80.0, 360.0, rp)
					canvas.draw_texture_rect(GameState.tex_shock_ring, Rect2(def_a.x - rr, Fighter.FLOOR_Y - rr * 0.55 - 24.0, rr * 2.0, rr * 1.1), false, Color(acc.r, acc.g, acc.b, (1.0 - rp) * 0.72 * intensity))
			if GameState.tex_floor_crack != null and t > BEAT2_TIME:
				canvas.draw_texture_rect(GameState.tex_floor_crack, Rect2(def_a.x - 240.0, Fighter.FLOOR_Y - 38.0, 480.0, 118.0), false, Color(1.0, 0.85, 0.45, 0.85 * intensity))
		"spark":
			if GameState.tex_lightning_bolt != null:
				for li in range(3):
					var la: float = -0.65 + float(li) * 0.65 + sin(t * 28.0 + float(li)) * 0.12
					var pulse: float = 0.45 + 0.55 * absf(sin(t * 32.0 + float(li) * 1.7))
					canvas.draw_set_transform(mid_pt + Vector2(float(li - 1) * 140.0, -30.0), la, Vector2(1.0, 1.35))
					canvas.draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-64.0, -240.0, 128.0, 480.0), false, Color(0.98, 0.96, 0.42, pulse * 0.82 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_spark_star != null:
				var ss: float = 120.0 + sin(t * 24.0) * 35.0
				canvas.draw_texture_rect(GameState.tex_spark_star, Rect2(mid_pt.x - ss, mid_pt.y - ss, ss * 2.0, ss * 2.0), false, Color(0.35, 0.92, 1.0, 0.65 * intensity))
		"mirage":
			if GameState.tex_ink_blot != null:
				canvas.draw_texture_rect(GameState.tex_ink_blot, Rect2(mid_pt.x - 320.0, mid_pt.y - 260.0, 640.0, 520.0), false, Color(0.08, 0.04, 0.18, 0.84 * intensity))
			if GameState.tex_slash_arc != null:
				for si in range(2):
					var sx: float = 1.0 if si == 0 else -1.0
					canvas.draw_set_transform(mid_pt, sx * 0.42, Vector2(sx, 1.15))
					canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-320.0, -58.0, 640.0, 116.0), false, Color(0.18, 0.95, 0.84, 0.72 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"cloud":
			if GameState.tex_vortex_ring != null:
				var cr: float = 280.0 + sin(t * 8.0) * 26.0
				canvas.draw_set_transform(mid_pt, -t * 2.2, Vector2.ONE)
				canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-cr, -cr, cr * 2.0, cr * 2.0), false, Color(0.72, 0.90, 1.0, 0.65 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_bubble != null:
				for bi in range(6):
					var ba: float = t * 2.4 + float(bi) * (TAU / 6.0)
					var bp: Vector2 = mid_pt + Vector2(cos(ba) * 190.0, sin(ba) * 120.0)
					var br: float = 34.0 + float(bi % 3) * 14.0
					canvas.draw_texture_rect(GameState.tex_bubble, Rect2(bp.x - br, bp.y - br, br * 2.0, br * 2.0), false, Color(0.88, 0.98, 1.0, 0.72 * intensity))
		"zephyr":
			if GameState.tex_vortex_ring != null:
				for vi in range(3):
					var vy: float = Fighter.FLOOR_Y - 50.0 - float(vi) * 110.0
					var vw: float = 175.0 + float(vi) * 58.0
					canvas.draw_set_transform(Vector2(def_a.x, vy), sin(t * 9.0 + float(vi)) * 0.10, Vector2(1.0, 0.34))
					canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-vw, -vw, vw * 2.0, vw * 2.0), false, Color(0.32, 0.96, 0.88, 0.68 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"terra":
			if GameState.tex_earth_spire != null:
				var rise: float = clampf(t / 0.34, 0.0, 1.0)
				var sp_h: float = 285.0 * (1.0 - pow(1.0 - rise, 2.5))
				var close_x: float = lerpf(190.0, 74.0, clampf((t - 0.30) / 0.55, 0.0, 1.0))
				for side in [-1.0, 1.0]:
					var sx: float = def_a.x + side * close_x
					canvas.draw_set_transform(Vector2(sx, Fighter.FLOOR_Y + 8.0), side * -0.14, Vector2(side, 1.0))
					canvas.draw_texture_rect(GameState.tex_earth_spire, Rect2(-92.0, -sp_h, 184.0, sp_h), false, Color(0.95, 1.0, 0.95, 0.92 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_rock_shard != null:
				for ki in range(6):
					var ka: float = t * 3.0 + float(ki) * (TAU / 6.0)
					var kp: Vector2 = mid_pt + Vector2(cos(ka) * 195.0, sin(ka) * 105.0)
					canvas.draw_set_transform(kp, ka * 2.0, Vector2.ONE)
					canvas.draw_texture_rect(GameState.tex_rock_shard, Rect2(-22.0, -22.0, 44.0, 44.0), false, Color(1.0, 1.0, 1.0, 0.85 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"blaze":
			if GameState.tex_water_plume != null:
				var bh: float = 340.0 * clampf(t / 0.32, 0.0, 1.0)
				canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(def_a.x - 190.0, Fighter.FLOOR_Y - bh + 24.0, 380.0, bh), false, Color(1.0, 0.42, 0.10, 0.78 * intensity))
				canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(def_a.x - 115.0, Fighter.FLOOR_Y - bh * 0.86 + 24.0, 230.0, bh * 0.86), false, Color(1.0, 0.88, 0.32, 0.68 * intensity))
			if GameState.tex_mist_puff != null:
				canvas.draw_texture_rect(GameState.tex_mist_puff, Rect2(def_a.x - 240.0, Fighter.FLOOR_Y - 120.0, 480.0, 180.0), false, Color(1.0, 0.32, 0.08, 0.56 * intensity))
		"aqua":
			var dir_x: float = float(sc.get("dir", 1.0))
			var wx: float = lerpf(mid_pt.x - dir_x * 260.0, def_a.x + dir_x * 120.0, prog)
			if GameState.tex_water_plume != null:
				canvas.draw_set_transform(Vector2(wx, Fighter.FLOOR_Y - 140.0), 0.0, Vector2(dir_x, 1.0))
				canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(-240.0, -210.0, 480.0, 405.0), false, Color(0.10, 0.54, 0.88, 0.82 * intensity))
				canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(-165.0, -160.0, 330.0, 310.0), false, Color(0.36, 0.86, 1.0, 0.72 * intensity))
				canvas.draw_texture_rect(GameState.tex_water_plume, Rect2(-115.0, -118.0, 230.0, 230.0), false, Color(0.88, 0.99, 1.0, 0.54 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_slash_arc != null:
				# Dual curling Hokusai foam crests sweeping overhead and forward
				canvas.draw_set_transform(Vector2(wx + dir_x * 36.0, Fighter.FLOOR_Y - 220.0), dir_x * 0.42, Vector2(dir_x * 1.18, 0.92))
				canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-260.0, -90.0, 520.0, 180.0), false, Color(0.84, 0.98, 1.0, 0.86 * intensity))
				canvas.draw_set_transform(Vector2(wx + dir_x * 84.0, Fighter.FLOOR_Y - 165.0), dir_x * 0.72, Vector2(dir_x * 0.95, 0.78))
				canvas.draw_texture_rect(GameState.tex_slash_arc, Rect2(-210.0, -78.0, 420.0, 156.0), false, Color(1.0, 1.0, 1.0, 0.78 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_mist_puff != null:
				canvas.draw_texture_rect(GameState.tex_mist_puff, Rect2(wx - 250.0, Fighter.FLOOR_Y - 108.0, 500.0, 152.0), false, Color(0.86, 0.98, 1.0, 0.68 * intensity))
				canvas.draw_texture_rect(GameState.tex_mist_puff, Rect2(wx + dir_x * 95.0 - 150.0, Fighter.FLOOR_Y - 235.0, 300.0, 160.0), false, Color(0.92, 0.99, 1.0, 0.56 * intensity))
		_: # kraken
			if GameState.tex_vortex_ring != null:
				var mr: float = 310.0 + sin(t * 7.0) * 24.0
				canvas.draw_set_transform(mid_pt, t * 2.5, Vector2(1.15, 0.92))
				canvas.draw_texture_rect(GameState.tex_vortex_ring, Rect2(-mr, -mr, mr * 2.0, mr * 2.0), false, Color(0.68, 0.24, 1.0, 0.78 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_lightning_bolt != null:
				for ki in range(2):
					var side: float = -1.0 if ki == 0 else 1.0
					canvas.draw_set_transform(def_a + Vector2(side * 120.0, -160.0), side * 0.22, Vector2.ONE)
					canvas.draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-52.0, -180.0, 104.0, 360.0), false, Color(0.76, 0.36, 1.0, 0.70 * intensity))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
