extends SceneTree

var _failed: bool = false

func _init() -> void:
	call_deferred("_run")

func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true

func _run() -> void:
	await process_frame
	var gs = root.get_node("/root/GameState")
	var arena_cls = load("res://scripts/BattleArena.gd")
	var ai_cls = load("res://scripts/AIController.gd")

	# 1. Verify all 9 fighters' Ink Synergies consume the pool cleanly without error
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = 0
	gs.touch_mode = gs.TouchMode.OFF
	for fid in range(9):
		var is_b: bool = (fid == 8)
		gs.p1_fighter_id = 0 if is_b else fid
		gs.p2_fighter_id = 1 if fid != 1 else 0
		var arena = arena_cls.new()
		root.add_child(arena)
		await process_frame
		await process_frame
		arena.phase = arena.Phase.FIGHTING
		if is_b:
			arena.p1.setup(0, 0, false, 480.0, 1, 0, true)
		arena.p1.position = Vector2(540.0, 582.0)
		arena.p2.position = Vector2(640.0, 582.0)
		arena._spawn_ink_pool(arena.p1, Vector2(540.0, 570.0), 5.5)
		arena.p1.in_ink_veil = true
		_chk(arena.ink_veils.size() == 1, "Fighter %d should spawn 1 ink pool" % fid)
		arena._on_ink_synergy_requested(arena.p1)
		_chk(arena.ink_veils.size() == 0, "Fighter %d synergy must consume ink pool" % fid)
		arena.queue_free()
		await process_frame
	print("INK_SYNERGIES_ALL_9_OK")

	# 2. Verify Suction-Lock Grapple live Throw Tech & Suction Pummel damage parity
	gs.p1_fighter_id = 0
	gs.p2_fighter_id = 1
	var ar = arena_cls.new()
	root.add_child(ar)
	await process_frame
	await process_frame
	ar.phase = ar.Phase.FIGHTING
	ar.p1.finish_round_intro()
	ar.p2.finish_round_intro()
	ar.p1.position = Vector2(520.0, 582.0)
	ar.p2.position = Vector2(600.0, 582.0)
	ar.p1._start_grapple({})
	ar.p1.notify_hit_connected(true, ar.p2)
	_chk(ar.p1.state == ar.p1.State.GRAPPLE_HOLD and ar.p2.state == ar.p2.State.GRAPPLED, "Grapple must enter GRAPPLE_HOLD / GRAPPLED")
	# Defender techs during first 0.16s window!
	ar.p2.step_fighter(0.016, {"grapple_just": true}, ar.p1, true)
	_chk(ar.p1.state == ar.p1.State.IDLE and ar.p2.state == ar.p2.State.IDLE, "Live Throw Tech must break hold cleanly to IDLE")
	_chk(is_equal_approx(ar.p2.hp, ar.p2.max_hp), "Live Throw Tech must deal 0 damage")

	# Suction Pummel parity test
	var hp_no_pummel: float = 0.0
	var hp_with_pummel: float = 0.0
	for mode in range(2):
		ar.p1.reset_for_round(520.0, 1, false)
		ar.p2.reset_for_round(600.0, -1, false)
		ar.p1._start_grapple({})
		ar.p1.notify_hit_connected(true, ar.p2)
		ar.p1.grapple_hold_elapsed = 0.20
		ar.p1.state_timer = 0.18
		if mode == 1:
			var ink_before: float = ar.p1.ink
			ar.p1.step_fighter(0.016, {"light_just": true}, ar.p2, true)
			_chk(ar.p1.grapple_pummel_done, "Suction Pummel should trigger on light_just after tech window")
			_chk(ar.p1.ink >= ink_before + 5.9, "Suction Pummel must grant +6 Ink")
		ar.p1._release_grapple_throw()
		if mode == 0:
			hp_no_pummel = ar.p2.max_hp - ar.p2.hp
		else:
			hp_with_pummel = ar.p2.max_hp - ar.p2.hp
	_chk(absf(hp_no_pummel - hp_with_pummel) <= 2.0, "Suction Pummel must keep total throw damage equal (no=%.1f with=%.1f)" % [hp_no_pummel, hp_with_pummel])
	print("SUCTION_GRAPPLE_OK no_pummel_dmg=%.1f with_pummel_dmg=%.1f" % [hp_no_pummel, hp_with_pummel])

	# 3. Verify Equal Tentacle Clash resets both fighters to IDLE & grants +8 Ink
	ar.p1.reset_for_round(580.0, 1, false)
	ar.p2.reset_for_round(680.0, -1, false)
	ar.p1.ink = 20.0
	ar.p2.ink = 20.0
	ar.p1.state = ar.p1.State.ATTACK_ACTIVE
	ar.p2.state = ar.p2.State.ATTACK_ACTIVE
	ar.p1.multi_hits_left = 1
	ar.p2.multi_hits_left = 1
	ar.p1.current_move = {"arms_used": 3, "reach": 160.0, "y_offset": -54.0, "height": 80.0, "damage": 40.0}
	ar.p2.current_move = {"arms_used": 3, "reach": 160.0, "y_offset": -54.0, "height": 80.0, "damage": 40.0}
	ar.p1.facing = 1
	ar.p2.facing = -1
	ar.clash_cooldown = 0.0
	ar._check_tentacle_clash()
	_chk(ar.p1.state == ar.p1.State.IDLE and ar.p2.state == ar.p2.State.IDLE, "Equal Tentacle Clash must reset both to IDLE")
	_chk(ar.p1.ink >= 28.0 and ar.p2.ink >= 28.0, "Equal Tentacle Clash must grant +8 Ink to both")
	print("TENTACLE_CLASH_OK p1_ink=%.1f p2_ink=%.1f" % [ar.p1.ink, ar.p2.ink])

	# 4. Verify all 8 playable fighters' Supers sit inside the fair 235..280 base damage band
	for fid in range(8):
		ar.p1.setup(0, fid, false, 500.0, 1, 0, false)
		ar.p1.ink = 100.0
		ar.p1._start_super(ar.p2)
		var m: Dictionary = ar.p1.current_move
		var raw_dmg: float = float(m.get("damage", 0.0)) * float(m.get("multi_hits", 1))
		if str(m.get("spawn_proj", "")) == "super_wave":
			raw_dmg = float(m.get("proj_dmg", 0.0)) * 3.0
		elif str(m.get("spawn_proj", "")) == "double_shockwave":
			raw_dmg += float(m.get("proj_dmg", 0.0))
		_chk(raw_dmg >= 230.0 and raw_dmg <= 290.0, "Fighter %d super base dmg %.1f outside fair band [230, 290]" % [fid, raw_dmg])
	print("SUPER_BALANCE_BAND_OK")

	# 4b. Verify Command Tentacles (6L, 4L, 6H, 4H, 2H, 8H, 4S Free/EX) across all 9 fighters + ergonomics + counter rules
	var move_data_cls = load("res://scripts/MoveData.gd")
	for fid in range(9):
		var is_boss_t: bool = (fid == 8)
		ar.p1.setup(0, 0 if is_boss_t else fid, false, 500.0, 1, 0, is_boss_t)
		ar.p1.facing = 1
		var c_name: String = str(ar.p1.data["codename"])
		var cmds: Array = [
			["6L", {"light_just": true, "move_x": 1.0}],
			["4L", {"light_just": true, "move_x": -1.0}],
			["6H", {"heavy_just": true, "move_x": 1.0}],
			["4H", {"heavy_just": true, "move_x": -1.0}],
			["2H", {"heavy_just": true, "down": true}],
			["8H", {"heavy_just": true, "up_just": true, "up_held": true}],
			["4S_free", {"special_just": true, "move_x": -1.0}],
			["4S_ex", {"special_just": true, "move_x": -1.0}],
		]
		for cm in cmds:
			ar.p1.reset_for_round(500.0, 1, false)
			ar.p1.facing = 1
			ar.p1.ink = 60.0
			if str(cm[0]) == "4S_ex":
				ar.p1.ex_prime_timer = 1.5
			var ci: Dictionary = cm[1]
			if bool(ci.get("light_just", false)):
				ar.p1._start_light(ci)
			elif bool(ci.get("heavy_just", false)):
				ar.p1._start_heavy(ci)
			elif bool(ci.get("special_just", false)):
				ar.p1._start_special(ci, ar.p2)
			_chk(not ar.p1.current_move.is_empty(), "%s %s failed to start move" % [c_name, str(cm[0])])
			var m_tag: String = str(ar.p1.current_move.get("tag", ""))
			_chk(m_tag != "", "%s %s returned empty tag" % [c_name, str(cm[0])])
			if str(cm[0]) == "6H":
				_chk(int(ar.p1.current_move.get("hit_height", 0)) == move_data_cls.HIT_OVERHEAD, "%s 6H must be HIT_OVERHEAD" % c_name)
			elif str(cm[0]) == "2H":
				_chk(int(ar.p1.current_move.get("hit_height", 0)) == move_data_cls.HIT_LOW, "%s 2H must be HIT_LOW" % c_name)
			elif str(cm[0]) == "4S_ex":
				_chk(bool(ar.p1.current_move.get("is_ex_special", false)), "%s 4S_ex must set is_ex_special" % c_name)

	# Verify buf_back buffer restoration
	ar.p1.setup(0, 4, false, 500.0, 1, 0, false) # Zephyr
	ar.p1.facing = 1
	ar.p1._capture_input_buffer({"heavy_just": true, "move_x": -1.0})
	_chk(ar.p1.buf_back and ar.p1.buf_action == "heavy", "buf_back must latch on back+heavy")
	var merged_b: Dictionary = ar.p1._merge_buffered_input({"move_x": 0.0})
	_chk(float(merged_b.get("move_x", 0.0)) < -0.5, "_merge_buffered_input must restore back move_x")

	# Verify pre-jump 8H forgiveness (first 3 frames of jump snap cleanly into grounded 8H)
	ar.p1.reset_for_round(500.0, 1, false)
	ar.p1.position.y = 582.0 - 12.0
	ar.p1.velocity.y = -320.0
	ar.p1.grounded = false
	ar.p1._start_heavy({"heavy_just": true, "up_held": true})
	_chk(ar.p1.grounded and str(ar.p1.current_move.get("tag", "")) == "cmd_8h_spin_up", "Pre-jump Up+Heavy must snap to grounded 8H")

	# Verify Grapple beats Mirage 4S Mimic Counter & Terra 4S Crystal Bastion, while strikes trigger counters!
	ar.p1.setup(0, 2, false, 500.0, 1, 0, false) # Mirage
	ar.p2.setup(1, 0, false, 590.0, -1, 0, false) # Titan
	ar.p1._start_special({"special_just": true, "move_x": -1.0}, ar.p2)
	var r_strike: Dictionary = ar.p1.receive_hit(50.0, -1.0, Vector2(180, 0), 0.3, 0.16, false, false, false, false, false, false, ar.p2)
	_chk(str(r_strike["result"]) == "parried", "Mirage 4S Mimic Counter must parry incoming strike")
	ar.p1.reset_for_round(500.0, 1, false)
	ar.p1._start_special({"special_just": true, "move_x": -1.0}, ar.p2)
	var r_grab_m: Dictionary = ar.p1.receive_hit(110.0, -1.0, Vector2(180, 0), 0.3, 0.16, true, false, true, false, false, false, ar.p2)
	_chk(str(r_grab_m["result"]) == "grappled", "Grapple MUST beat Mirage 4S Mimic Counter")

	ar.p1.setup(0, 5, false, 500.0, 1, 0, false) # Terra
	ar.p1._start_special({"special_just": true, "move_x": -1.0}, ar.p2)
	var r_grab_t: Dictionary = ar.p1.receive_hit(110.0, -1.0, Vector2(180, 0), 0.3, 0.16, true, false, true, false, false, false, ar.p2)
	_chk(str(r_grab_t["result"]) == "grappled", "Grapple MUST beat Terra 4S Crystal Bastion")
	ar.p1.reset_for_round(500.0, 1, false)
	ar.p1._start_special({"special_just": true, "move_x": -1.0}, ar.p2)
	var prev_sh: float = ar.p1.trait_value
	var r_hit_t: Dictionary = ar.p1.receive_hit(50.0, -1.0, Vector2(180, 0), 0.3, 0.16, false, false, false, false, false, false, ar.p2)
	_chk(str(r_hit_t["result"]) == "armor" and ar.p1.trait_value >= prev_sh + 0.9, "Terra 4S Crystal Bastion must absorb strike & grant Shard")
	print("COMMAND_TENTACLES_ALL_9_OK")

	# 4b. Verify 8-Arm Super cinematic keeps all 8 arms actively attacking and tracks airborne grounded state
	var cine_cls = load("res://scripts/BattleCinematics.gd")
	var arm_cls = load("res://scripts/ArmSystem.gd")
	var moves_cls = load("res://scripts/FighterMoves.gd")
	ar.p1.reset_for_round(520.0, 1, false)
	ar.p2.reset_for_round(740.0, -1, false)
	ar.p1.ink = ar.p1.INK_MAX
	moves_cls.start_super(ar.p1, ar.p2)
	var startup_atk_arms: int = 0
	for ai in range(8):
		if ar.p1.arm_system.roles[ai] == arm_cls.Role.ATTACK:
			startup_atk_arms += 1
	_chk(startup_atk_arms == 8, "Super startup must immediately coil all 8 arms, got %d" % startup_atk_arms)
	ar.hitstop_timer = 0.0
	cine_cls.begin_super_cinematic(ar, ar.p1, ar.p2, ar.p1.current_move, 2, false)
	for _si in range(18):
		cine_cls.step_super_cinematic(ar, 1.0 / 60.0)
	var b1_atk_arms: int = 0
	for ai in range(8):
		if ar.p1.arm_system.roles[ai] == arm_cls.Role.ATTACK:
			b1_atk_arms += 1
	_chk(b1_atk_arms == 8, "Super Beat 1 must drive all 8 arms in ATTACK role, got %d" % b1_atk_arms)
	for _si in range(20):
		cine_cls.step_super_cinematic(ar, 1.0 / 60.0)
	var b2_atk_arms: int = 0
	for ai in range(8):
		if ar.p1.arm_system.roles[ai] == arm_cls.Role.ATTACK:
			b2_atk_arms += 1
	_chk(b2_atk_arms == 8, "Super Beat 2 must drive all 8 arms in ATTACK role, got %d" % b2_atk_arms)
	for _si in range(36):
		cine_cls.step_super_cinematic(ar, 1.0 / 60.0)
	_chk(not ar.super_cine_active, "Super cinematic must cleanly finish after SUPER_CINE_DURATION")
	# Verify all 9 fighters have valid resolved Super tags (including projectile fallback)
	var super_tags_seen: Array[String] = []
	for fid in range(9):
		ar.p1.setup(0, fid, false, 520.0, 1, 0, fid == 8)
		var cn: String = str(ar.p1.data["codename"])
		var tg: String = cine_cls._super_tag_for(cn)
		_chk(tg.begins_with("super_"), "Missing super tag for %s" % cn)
		super_tags_seen.append(tg)
	# Verify ink_veil (8S) executes without errors
	ar.p1.setup(0, 2, false, 520.0, 1, 0, false)
	ar.p1.ink = 50.0
	ar.p1._start_special({"special_just": true, "up_held": true, "move_x": 0.0}, ar.p2)
	_chk(str(ar.p1.current_move.get("tag", "")) == "ink_veil", "8S must trigger ink_veil")
	print("SUPER_ANIM_ACTIVE_OK tags=%d" % super_tags_seen.size())

	# 4c. Verify P0-P3 upgrade contracts (ink_clone, Punish Counter, Auto-Guard + frame adv, Replay Takeover, Survival)
	var proj_r_cls = load("res://scripts/ProjectileRenderer.gd")
	proj_r_cls._ensure_fighter_sprites()
	var fc_cls = load("res://scripts/FighterCombat.gd")
	ar.p1.reset_for_round(520.0, 1, false)
	ar.p2.reset_for_round(680.0, -1, false)
	ar.p2.state = ar.p2.State.ATTACK_RECOVERY
	ar.p2.state_timer = 0.25
	var p_res: Dictionary = fc_cls.receive_hit(ar.p2, 50.0, 1.0, Vector2(160.0, 0.0), 0.30, 0.16, false, false, false, false, false, false, ar.p1)
	_chk(bool(p_res.get("punish", false)) == true, "Hit during ATTACK_RECOVERY must trigger Punish Counter")
	_chk(ar.p2.state_timer >= 0.39, "Punish Counter must grant bonus hitstun")
	var tm_cls = load("res://scripts/TrainingManager.gd")
	gs.training_dummy_mode = gs.DummyMode.AUTO_GUARD
	ar.p2.state = ar.p2.State.HITSTUN
	ar.p2.state_timer = 0.25
	var ag_inp: Dictionary = tm_cls.sample_dummy_input(ar, 1.0 / 60.0)
	_chk(bool(ag_inp.get("block_held", false)) == true, "AUTO_GUARD dummy must hold block after taking a hit")
	ar.p1.state = ar.p1.State.ATTACK_RECOVERY
	ar.p1.state_timer = 0.15
	tm_cls.record_frame_advantage(ar, ar.p1, ar.p2)
	_chk(ar.hud.training_frame_adv_timer > 0.0 and ar.hud.training_frame_adv == 6, "Frame advantage must compute +6f, got %d" % ar.hud.training_frame_adv)
	ar.is_replay_mode = true
	ar.hud.is_replay_mode = true
	ar._trigger_replay_takeover()
	_chk((not ar.is_replay_mode) and (not ar.hud.is_replay_mode) and ar.ai_ctrl != null, "Replay Takeover must exit replay and spawn live AI")
	ar.is_survival = true
	ar.survival_wave = 4
	ar.p1.hp = ar.p1.max_hp * 0.5
	ar._advance_survival_wave()
	_chk(ar.survival_wave == 5 and ar.is_boss_fight and ar.p1.hp > ar.p1.max_hp * 0.70, "Survival Wave 5 must spawn Boss Abyssos and heal P1 +28%")
	ar.is_survival = false
	ar.is_boss_fight = false
	gs.training_dummy_mode = gs.DummyMode.STAND
	print("FULL_UPGRADE_P0_P3_OK")

	# 4d. Verify Advanced Combat Feedback & PWA standalone manifest config
	ar.hud.push_combat_badge(0, "BADGE_1", Color("#38bdf8"))
	ar.hud.push_combat_badge(0, "BADGE_2", Color("#fde047"))
	ar.hud.push_combat_badge(0, "BADGE_3", Color("#fb7185"))
	_chk(ar.hud.p1_combat_badges.size() == 2, "Combat badge feed must cap at 2 per side")
	ar.hud.p1_combat_badges.clear()
	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.state = ar.p1.State.HITSTUN
	ar.p1.state_timer = 0.005
	ar.p1.step_fighter(1.0 / 60.0, {}, ar.p2, true)
	_chk(ar.p1.reversal_window > 0.0, "Exiting HITSTUN must open wakeup reversal_window")
	var rev_seen: Array[bool] = [false]
	ar.p1.reversal_triggered.connect(func(_f): rev_seen[0] = true)
	ar.p1._begin_move({"tag": "special_cast", "is_special": true, "startup": 0.1, "active": 0.1, "recovery": 0.2})
	_chk(rev_seen[0], "Starting a Special inside reversal_window must emit reversal_triggered")
	ar.p1.reset_for_round(520.0, 1, false)
	ar.p2.reset_for_round(680.0, -1, false)
	ar.p1.state = ar.p1.State.ATTACK_RECOVERY
	ar.p1.state_timer = 0.30
	ar.p2.state = ar.p2.State.BLOCKSTUN
	ar.p2.state_timer = 0.16
	var adv_bad: int = tm_cls.compute_frame_advantage(ar.p1, ar.p2)
	_chk(adv_bad <= -5, "Blocked punishable move must report <= -5f advantage, got %d" % adv_bad)
	var ep_f := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var ep_txt: String = ep_f.get_as_text() if ep_f != null else ""
	if ep_f != null:
		ep_f.close()
	_chk(ep_txt.contains("progressive_web_app/display=1"), "PWA display must be set to standalone (1)")
	print("COMBAT_FEEDBACK_PWA_OK adv_bad=%df" % adv_bad)

	# 4e. Verify 8-Arm Biomechanical Reserve Bonus, Entangle Friction, and Guard Drain
	var test_mv: Dictionary = {"tag": "test_8arm", "arms_used": 3, "startup": 0.16, "active": 0.10, "recovery": 0.20, "damage": 100.0}
	ar.p1.setup(0, 0, false, 520.0, 1, 0, false)
	ar.p1.entangled_arms = 0
	ar.p1.arm_system.count_free = 2
	fc_cls.begin_move(ar.p1, test_mv)
	var base_startup: float = float(ar.p1.current_move["startup"])
	var base_dmg: float = float(ar.p1.current_move["damage"])

	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.entangled_arms = 0
	ar.p1.arm_system.count_free = 4
	fc_cls.begin_move(ar.p1, test_mv)
	_chk(float(ar.p1.current_move["startup"]) <= base_startup - 0.014, "4+ free arms must reduce startup by 0.015s")
	_chk(float(ar.p1.current_move["damage"]) >= base_dmg * 1.055, "4+ free arms must boost damage by +6%%")

	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.arm_system.count_free = 2
	ar.p1.entangled_arms = 2
	fc_cls.begin_move(ar.p1, test_mv)
	_chk(float(ar.p1.current_move["startup"]) >= base_startup + 0.055, "2 entangled arms must add +0.06s startup on 3+ arm move")

	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.entangled_arms = 0
	ar.p1.step_fighter(1.0 / 60.0, {"move_x": 1.0}, ar.p2, true)
	var norm_vx: float = ar.p1.velocity.x
	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.entangled_arms = 2
	ar.p1.entangle_timer = 3.0
	ar.p1.step_fighter(1.0 / 60.0, {"move_x": 1.0}, ar.p2, true)
	var ent_vx: float = ar.p1.velocity.x
	_chk(ent_vx < norm_vx * 0.90, "2 entangled arms must cut walk speed below 0.90x (ent=%.1f norm=%.1f)" % [ent_vx, norm_vx])

	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.block_held = true
	ar.p1.guard_hp = 100.0
	ar.p1.arm_system.count_grd = 4
	ar.p1.arm_system.count_free = 2
	fc_cls.receive_hit(ar.p1, 50.0, -1.0, Vector2(120.0, 0.0), 0.30, 0.16, true, false, false, false, false, false, ar.p2)
	var drain_full: float = 100.0 - ar.p1.guard_hp

	ar.p1.reset_for_round(520.0, 1, false)
	ar.p1.block_held = true
	ar.p1.guard_hp = 100.0
	ar.p1.arm_system.count_grd = 1
	ar.p1.arm_system.count_free = 1
	fc_cls.receive_hit(ar.p1, 50.0, -1.0, Vector2(120.0, 0.0), 0.30, 0.16, true, false, false, false, false, false, ar.p2)
	var drain_low: float = 100.0 - ar.p1.guard_hp
	_chk(drain_low >= drain_full * 1.20, "Guarding with <3 guard+free arms must drain >=1.20x guard_hp (low=%.1f full=%.1f)" % [drain_low, drain_full])
	print("EIGHT_ARM_MECHANICS_OK drain_full=%.1f drain_low=%.1f norm_vx=%.1f ent_vx=%.1f" % [drain_full, drain_low, norm_vx, ent_vx])

	# 4b. Active 8-Arm Stance mechanics & ReplaySystem 18-bit round-trip
	var rep_cls = load("res://scripts/ReplaySystem.gd")
	var packed_st: int = rep_cls.pack_input({"stance_just": true, "light_just": true})
	var unpacked_st: Dictionary = rep_cls.unpack_input(packed_st)
	_chk(bool(unpacked_st.get("stance_just", false)) and bool(unpacked_st.get("light_just", false)), "ReplaySystem BIT_STANCE round-trip failed")

	ar.p1.setup(0, 0, false, 520.0, 1, 0, false)
	ar.p1.finish_round_intro()
	_chk(ar.p1.arm_stance == ar.p1.ArmStance.BALANCED, "Initial stance must be BALANCED")
	ar.p1.step_fighter(1.0 / 60.0, {"stance_just": true}, ar.p2, true)
	_chk(ar.p1.arm_stance == ar.p1.ArmStance.BARRAGE, "First stance press must enter BARRAGE")
	_chk(ar.p1.arm_system.count_move == 2 and ar.p1.arm_system.count_free == 6, "BARRAGE must allocate 2 move / 6 free (got %d/%d)" % [ar.p1.arm_system.count_move, ar.p1.arm_system.count_free])
	var bar_mv: Dictionary = {"tag": "light", "arms_used": 2, "startup": 0.12, "active": 0.08, "recovery": 0.20, "damage": 100.0, "ink_gain": 10.0}
	fc_cls.begin_move(ar.p1, bar_mv)
	var bar_dmg: float = float(ar.p1.current_move["damage"])
	_chk(bar_dmg >= 113.0, "BARRAGE must boost strike damage by +14%% (got %.1f)" % bar_dmg)
	ar.p1.stance_cooldown = 0.0
	ar.p1.state = ar.p1.State.IDLE
	ar.p1.step_fighter(1.0 / 60.0, {"stance_just": true}, ar.p2, true)
	_chk(ar.p1.arm_stance == ar.p1.ArmStance.ANCHOR, "Second stance press must enter ANCHOR")
	_chk(ar.p1.arm_system.count_move == 6 and ar.p1.arm_system.count_free == 2, "ANCHOR must allocate 6 move / 2 free (got %d/%d)" % [ar.p1.arm_system.count_move, ar.p1.arm_system.count_free])
	ar.p1.prev_block_held = false
	ar.p1.parry_cooldown = 0.0
	ar.p1.step_fighter(1.0 / 60.0, {"block_held": true}, ar.p2, true)
	_chk(ar.p1.parry_window >= 0.17, "ANCHOR must widen parry window (got %.3f)" % ar.p1.parry_window)
	ar.p1.stance_cooldown = 0.0
	ar.p1.state = ar.p1.State.IDLE
	ar.p1.step_fighter(1.0 / 60.0, {"stance_just": true}, ar.p2, true)
	_chk(ar.p1.arm_stance == ar.p1.ArmStance.BALANCED, "Third stance press must wrap back to BALANCED")
	print("STANCE_SYSTEM_OK bar_dmg=%.1f" % bar_dmg)

	ar.queue_free()
	await process_frame

	# 5. Strict 3-Seed x 2-Difficulty (MEDIUM + HARD) = 336-round 8x8 Round-Robin + Stage Transition
	gs.game_mode = gs.GameMode.VS_AI
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var sim_ar = arena_cls.new()
	root.add_child(sim_ar)
	await process_frame

	var dt_s: float = 1.0 / 60.0
	var seeds: Array[int] = [202612, 202613, 202614]
	var fnames: Array[String] = ["titan", "spark", "mirage", "cloud", "zephyr", "terra", "blaze", "aqua"]
	var comb_wins: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	var comb_games: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	var med_wrs: Array[float] = []
	var hard_wrs: Array[float] = []
	med_wrs.resize(8)
	hard_wrs.resize(8)

	for diff_idx in [gs.AIDifficulty.MEDIUM, gs.AIDifficulty.HARD]:
		var d_name: String = "MEDIUM" if diff_idx == gs.AIDifficulty.MEDIUM else "HARD"
		var wins_rr: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
		var games_rr: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
		var ko_cnt: int = 0
		var wb_cnt: int = 0
		var total_dur: float = 0.0
		var total_rounds: int = 0
		for sd in seeds:
			for i in range(8):
				for j in range(8):
					if i == j:
						continue
					seed(sd * 100 + i * 10 + j + diff_idx * 1000)
					total_rounds += 1
					sim_ar.round_num = 1
					sim_ar.p1_wins = 0
					sim_ar.p2_wins = 0
					sim_ar.round_clock = 99.0
					sim_ar.hitstop_timer = 0.0
					sim_ar.super_cine_active = false
					sim_ar.clash_cooldown = 0.0
					sim_ar._clear_projectiles()
					sim_ar.p1.setup(0, i, true, 360.0, 1, 0, false)
					sim_ar.p2.setup(1, j, true, 920.0, -1, 1, false)
					sim_ar.p1.finish_round_intro()
					sim_ar.p2.finish_round_intro()
					sim_ar.phase = sim_ar.Phase.FIGHTING
					var ai1 = ai_cls.new(diff_idx, false)
					var ai2 = ai_cls.new(diff_idx, false)
					var t_sim: float = 0.0
					var saw_wb: bool = false
					while t_sim < 99.0 and (sim_ar.phase == sim_ar.Phase.FIGHTING or sim_ar.phase == sim_ar.Phase.STAGE_TRANSITION):
						if sim_ar.phase == sim_ar.Phase.STAGE_TRANSITION:
							saw_wb = true
							sim_ar._step_stage_transition(dt_s)
							t_sim += dt_s
							continue
						if sim_ar.hitstop_timer > 0.0:
							sim_ar.hitstop_timer = maxf(0.0, sim_ar.hitstop_timer - dt_s)
							t_sim += dt_s
							continue
						var i1: Dictionary = ai1.compute_input(dt_s, sim_ar.p1, sim_ar.p2, sim_ar.projectiles, sim_ar.stage_props)
						var i2: Dictionary = ai2.compute_input(dt_s, sim_ar.p2, sim_ar.p1, sim_ar.projectiles, sim_ar.stage_props)
						sim_ar._step_fighting_tick(dt_s, i1, i2)
						t_sim += dt_s
					if saw_wb:
						wb_cnt += 1
					if sim_ar.p1.hp <= 0.0 or sim_ar.p2.hp <= 0.0:
						ko_cnt += 1
					total_dur += t_sim
					games_rr[i] += 1
					games_rr[j] += 1
					comb_games[i] += 1
					comb_games[j] += 1
					var p1_pct: float = sim_ar.p1.hp / maxf(sim_ar.p1.max_hp, 1.0)
					var p2_pct: float = sim_ar.p2.hp / maxf(sim_ar.p2.max_hp, 1.0)
					if p1_pct >= p2_pct:
						wins_rr[i] += 1
						comb_wins[i] += 1
					else:
						wins_rr[j] += 1
						comb_wins[j] += 1
		var avg_dur: float = total_dur / maxf(1.0, float(total_rounds))
		_chk(ko_cnt >= 160, "%s KO rate too low: %d/%d" % [d_name, ko_cnt, total_rounds])
		_chk(avg_dur >= 16.0 and avg_dur <= 27.0, "%s avg_dur out of range: %.1fs" % [d_name, avg_dur])
		print("=== %s (ko=%d/%d, wb=%d, avg_dur=%.1fs) ===" % [d_name, ko_cnt, total_rounds, wb_cnt, avg_dur])
		for k in range(8):
			var wr: float = float(wins_rr[k]) / maxf(1.0, float(games_rr[k]))
			if diff_idx == gs.AIDifficulty.MEDIUM:
				med_wrs[k] = wr * 100.0
			else:
				hard_wrs[k] = wr * 100.0
			print("  %-8s: %5.1f%% (%d-%d)" % [fnames[k], wr * 100.0, wins_rr[k], games_rr[k] - wins_rr[k]])
			_chk(wr >= 0.30 and wr <= 0.70, "%s %s WR %.1f%% outside [30%%, 70%%]" % [d_name, fnames[k], wr * 100.0])

	print("=== COMBINED 336 ROUNDS ===")
	for k in range(8):
		var cwr: float = float(comb_wins[k]) / maxf(1.0, float(comb_games[k]))
		print("  %-8s: %5.1f%% (M=%.1f%% H=%.1f%%)" % [fnames[k], cwr * 100.0, med_wrs[k], hard_wrs[k]])
		_chk(cwr >= 0.38 and cwr <= 0.62, "COMBINED %s WR %.1f%% outside [38%%, 62%%]" % [fnames[k], cwr * 100.0])
	sim_ar.queue_free()
	await process_frame

	var spam_ar = arena_cls.new()
	root.add_child(spam_ar)
	await process_frame
	var spam_wins: int = 0
	seed(777)
	for opp_id in range(8):
		for rep in range(2):
			spam_ar.round_num = 1
			spam_ar.p1_wins = 0
			spam_ar.p2_wins = 0
			spam_ar.round_clock = 99.0
			spam_ar.hitstop_timer = 0.0
			spam_ar.super_cine_active = false
			spam_ar.clash_cooldown = 0.0
			spam_ar._clear_projectiles()
			spam_ar.p1.setup(0, (opp_id + 1 + rep) % 8, false, 360.0, 1, 0, false)
			spam_ar.p2.setup(1, opp_id, true, 920.0, -1, 1, false)
			spam_ar.p1.finish_round_intro()
			spam_ar.p2.finish_round_intro()
			spam_ar.phase = spam_ar.Phase.FIGHTING
			var ai_def = ai_cls.new(gs.AIDifficulty.MEDIUM, false)
			var f_idx: int = 0
			var t_sp: float = 0.0
			while t_sp < 99.0 and spam_ar.phase == spam_ar.Phase.FIGHTING:
				if spam_ar.hitstop_timer > 0.0:
					spam_ar.hitstop_timer = maxf(0.0, spam_ar.hitstop_timer - dt_s)
					t_sp += dt_s
					continue
				var dx_dir: float = 1.0 if spam_ar.p2.position.x >= spam_ar.p1.position.x else -1.0
				var spam_inp: Dictionary = {
					"move_x": dx_dir,
					"light_just": (f_idx % 4 == 0),
					"super_just": (spam_ar.p1.ink >= 100.0),
				}
				var i_def: Dictionary = ai_def.compute_input(dt_s, spam_ar.p2, spam_ar.p1, spam_ar.projectiles, spam_ar.stage_props)
				spam_ar._step_fighting_tick(dt_s, spam_inp, i_def)
				f_idx += 1
				t_sp += dt_s
			if (spam_ar.p1.hp / spam_ar.p1.max_hp) > (spam_ar.p2.hp / spam_ar.p2.max_hp):
				spam_wins += 1
	_chk(spam_wins <= 5, "Light-spam bot won too often vs Medium AI: %d/16" % spam_wins)
	print("ANTI_SPAM_BOT_OK spam_wins=%d/16" % spam_wins)

	spam_ar.queue_free()
	await process_frame

	if _failed:
		quit(1)
		return
	print("VERIFY_PHASE2_BALANCE_PASS")
	quit(0)
