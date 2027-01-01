class_name OnlineBattleSync
extends RefCounted
## Coordinates online 1v1 Rollback Netcode synchronization, deterministic state snapshots/restores,
## signal wiring, hitstop/clash ticks, round-ready barriers, rematch negotiation, and checksums.


## Computes a lightweight deterministic state hash for periodic desync verification across online peers.
static func compute_sync_checksum(p1: Fighter, p2: Fighter, a: BattleArena = null) -> int:
	var h: int = 17
	h = (h * 31 + int(roundf(p1.position.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.position.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.hp))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.ink))) & 0x7FFFFFFF
	h = (h * 31 + int(p1.state)) & 0x7FFFFFFF
	h = (h * 31 + int(p1.arm_stance)) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.guard_hp))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.position.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.position.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.hp))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.ink))) & 0x7FFFFFFF
	h = (h * 31 + int(p2.state)) & 0x7FFFFFFF
	h = (h * 31 + int(p2.arm_stance)) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.guard_hp))) & 0x7FFFFFFF
	if a != null:
		h = (h * 31 + int(a.p1_wins)) & 0x7FFFFFFF
		h = (h * 31 + int(a.p2_wins)) & 0x7FFFFFFF
		h = (h * 31 + int(roundf(a.round_clock * 60.0))) & 0x7FFFFFFF
		var alive_projs: Array[Projectile] = []
		for pr in a.projectiles:
			if is_instance_valid(pr) and pr.alive:
				alive_projs.append(pr)
		h = (h * 31 + alive_projs.size()) & 0x7FFFFFFF
		for pr in alive_projs:
			h = (h * 31 + int(pr.owner_idx)) & 0x7FFFFFFF
			h = (h * 31 + int(roundf(pr.position.x * 10.0))) & 0x7FFFFFFF
			h = (h * 31 + int(roundf(pr.position.y * 10.0))) & 0x7FFFFFFF
			h = (h * 31 + int(pr.hits_remaining)) & 0x7FFFFFFF
	return h


## Computes the same deterministic checksum directly from a saved arena snapshot dictionary.
static func compute_sync_checksum_from_snapshot(snap: Dictionary) -> int:
	var s1: Dictionary = snap.get("p1", {})
	var s2: Dictionary = snap.get("p2", {})
	var pos1: Vector2 = Vector2(s1.get("position", Vector2.ZERO))
	var pos2: Vector2 = Vector2(s2.get("position", Vector2.ZERO))
	var h: int = 17
	h = (h * 31 + int(roundf(pos1.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(pos1.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s1.get("hp", 0.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s1.get("ink", 0.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(s1.get("state", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(s1.get("arm_stance", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s1.get("guard_hp", 100.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(pos2.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(pos2.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s2.get("hp", 0.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s2.get("ink", 0.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(s2.get("state", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(s2.get("arm_stance", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(s2.get("guard_hp", 100.0))))) & 0x7FFFFFFF
	h = (h * 31 + int(snap.get("p1_wins", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(snap.get("p2_wins", 0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(float(snap.get("round_clock", 0.0)) * 60.0))) & 0x7FFFFFFF
	var proj_snaps: Array = snap.get("projectiles", [])
	h = (h * 31 + proj_snaps.size()) & 0x7FFFFFFF
	for pd in proj_snaps:
		var ppos: Vector2 = Vector2(pd.get("position", Vector2.ZERO))
		h = (h * 31 + int(pd.get("owner_idx", 0))) & 0x7FFFFFFF
		h = (h * 31 + int(roundf(ppos.x * 10.0))) & 0x7FFFFFFF
		h = (h * 31 + int(roundf(ppos.y * 10.0))) & 0x7FFFFFFF
		h = (h * 31 + int(pd.get("hits_remaining", 1))) & 0x7FFFFFFF
	return h


static func connect_signals(a: BattleArena) -> void:
	if a._online_signals_connected:
		return
	a._online_signals_connected = true
	if not NetManager.round_ready_both.is_connected(a._on_online_round_ready_both):
		NetManager.round_ready_both.connect(a._on_online_round_ready_both)
	if not NetManager.rematch_requested_by_peer.is_connected(a._on_online_rematch_peer):
		NetManager.rematch_requested_by_peer.connect(a._on_online_rematch_peer)
	if not NetManager.back_to_select_by_peer.is_connected(a._on_online_back_select_peer):
		NetManager.back_to_select_by_peer.connect(a._on_online_back_select_peer)
	if not NetManager.match_start_received.is_connected(a._on_online_rematch_start):
		NetManager.match_start_received.connect(a._on_online_rematch_start)
	if not NetManager.peer_left.is_connected(a._on_online_peer_left):
		NetManager.peer_left.connect(a._on_online_peer_left)


static func disconnect_signals(a: BattleArena) -> void:
	if not a._online_signals_connected:
		return
	a._online_signals_connected = false
	if NetManager.round_ready_both.is_connected(a._on_online_round_ready_both):
		NetManager.round_ready_both.disconnect(a._on_online_round_ready_both)
	if NetManager.rematch_requested_by_peer.is_connected(a._on_online_rematch_peer):
		NetManager.rematch_requested_by_peer.disconnect(a._on_online_rematch_peer)
	if NetManager.back_to_select_by_peer.is_connected(a._on_online_back_select_peer):
		NetManager.back_to_select_by_peer.disconnect(a._on_online_back_select_peer)
	if NetManager.match_start_received.is_connected(a._on_online_rematch_start):
		NetManager.match_start_received.disconnect(a._on_online_rematch_start)
	if NetManager.peer_left.is_connected(a._on_online_peer_left):
		NetManager.peer_left.disconnect(a._on_online_peer_left)


static func on_round_ready_both(a: BattleArena, r_num: int) -> void:
	if not a.is_online or r_num != a.round_num or a.phase != BattleArena.Phase.ROUND_INTRO:
		return
	a._online_waiting_round = false
	a._online_stall_timer = 0.0
	a._rb_snapshots.clear()
	a._rb_last_checksum_tick = -1
	if a.hud != null:
		a.hud.online_syncing = false
	var delay_cfg: int = int(NetManager.match_cfg.get("delay", NetManager.compute_recommended_delay()))
	NetManager.begin_round_lockstep(r_num, delay_cfg)
	a.p1.finish_round_intro()
	a.p2.finish_round_intro()
	a.phase = BattleArena.Phase.FIGHTING
	a.hud.show_banner(GameState.t("fight"), "", Color("#ffd166"), 0.85)
	SfxPlayer.play("fight_gong", 0.02, -3.5)
	SfxPlayer.play("ui_confirm", 0.03, -6.0)
	SfxPlayer.play_announcer("fight")


static func try_host_rematch(a: BattleArena) -> void:
	if not a.is_online or NetManager.local_slot != 0:
		return
	if a._online_rematch_local and a._online_rematch_remote:
		var new_cfg: Dictionary = NetManager.match_cfg.duplicate(true)
		var s_val: int = int(Time.get_ticks_usec() & 0x7FFFFFFF)
		new_cfg["seed"] = s_val if s_val != 0 else 1337
		new_cfg["delay"] = NetManager.compute_recommended_delay()
		NetManager.send_match_start(new_cfg)


static func on_peer_left(a: BattleArena) -> void:
	if not a.is_online or a._online_disconnected:
		return
	a._online_disconnected = true
	a.paused = false
	a.hud.set_paused_ui(false)
	a.hud.show_banner(GameState.t("online_disconnected_title"), GameState.t("online_disconnected_body"), Color("#fb7185"), 2.4, false)
	a.hud.show_match_over(
		GameState.t("online_disconnected_title"),
		GameState.t("online_disconnected_body"),
		false,
		"",
		"",
		"",
		false,
		false,
		true,
		false,
		false,
		true
	)


static func _serialize_projectile(proj: Projectile) -> Dictionary:
	return {
		"owner_idx": proj.owner_idx,
		"kind": proj.kind,
		"position": proj.position,
		"velocity": proj.velocity,
		"radius": proj.radius,
		"damage": proj.damage,
		"knockback": proj.knockback,
		"hitstun": proj.hitstun,
		"color_main": proj.color_main,
		"color_dark": proj.color_dark,
		"lifetime": proj.lifetime,
		"age": proj.age,
		"hits_remaining": proj.hits_remaining,
		"hit_cooldown": proj.hit_cooldown,
		"alive": proj.alive,
		"applies_ink_debuff": proj.applies_ink_debuff,
		"applies_venom": proj.applies_venom,
		"applies_burn": proj.applies_burn,
		"just_bounced": proj.just_bounced,
		"hit_target": proj.hit_target,
		"telegraph_duration": proj.telegraph_duration,
		"is_free_shot": proj.is_free_shot,
		"hit_height": proj.hit_height,
	}


static func _restore_projectile(proj: Projectile, d: Dictionary) -> void:
	proj.owner_idx = int(d["owner_idx"])
	proj.kind = str(d["kind"])
	proj.position = Vector2(d["position"])
	proj.velocity = Vector2(d["velocity"])
	proj.radius = float(d["radius"])
	proj.damage = float(d["damage"])
	proj.knockback = Vector2(d["knockback"])
	proj.hitstun = float(d["hitstun"])
	proj.color_main = d["color_main"]
	proj.color_dark = d["color_dark"]
	proj.lifetime = float(d["lifetime"])
	proj.age = float(d["age"])
	proj.hits_remaining = int(d["hits_remaining"])
	proj.hit_cooldown = float(d["hit_cooldown"])
	proj.alive = bool(d["alive"])
	proj.applies_ink_debuff = bool(d["applies_ink_debuff"])
	proj.applies_venom = bool(d["applies_venom"])
	proj.applies_burn = bool(d["applies_burn"])
	proj.just_bounced = bool(d["just_bounced"])
	proj.hit_target = bool(d["hit_target"])
	proj.telegraph_duration = float(d["telegraph_duration"])
	proj.is_free_shot = bool(d["is_free_shot"])
	proj.hit_height = int(d["hit_height"])


## Captures a full deterministic snapshot of BattleArena simulation state for rollback.
static func save_arena_state(a: BattleArena) -> Dictionary:
	var proj_snaps: Array = []
	for p in a.projectiles:
		if is_instance_valid(p) and p.alive:
			proj_snaps.append(_serialize_projectile(p))
	var sup_raw: Variant = a.cine_state.get("super", {}) if a.super_cine_active else {}
	var sup_snap: Dictionary = {}
	if sup_raw is Dictionary and not (sup_raw as Dictionary).is_empty():
		var sd: Dictionary = (sup_raw as Dictionary).duplicate(true)
		var atk_ref: Variant = sd.get("attacker", null)
		var def_ref: Variant = sd.get("defender", null)
		sd["attacker_idx"] = 0 if atk_ref == a.p1 else (1 if atk_ref == a.p2 else -1)
		sd["defender_idx"] = 0 if def_ref == a.p1 else (1 if def_ref == a.p2 else -1)
		sd.erase("attacker")
		sd.erase("defender")
		sup_snap = sd
	return {
		"p1": a.p1.save_state(),
		"p2": a.p2.save_state(),
		"round_clock": a.round_clock,
		"phase": a.phase,
		"phase_timer": a.phase_timer,
		"p1_wins": a.p1_wins,
		"p2_wins": a.p2_wins,
		"hitstop_timer": a.hitstop_timer,
		"clash_cooldown": a.clash_cooldown,
		"frame_parity": a.frame_parity,
		"active_stage_id": a.active_stage_id,
		"wall_integrity": a.wall_integrity.duplicate(),
		"wall_hit_cd": a.wall_hit_cd.duplicate(),
		"wall_break_used_match": a.wall_break_used_match,
		"stage_props": a.stage_props.duplicate(true),
		"ink_veils": a.ink_veils.duplicate(true),
		"ink_hazards": a.ink_hazards.duplicate(true),
		"first_strike_awarded": a._first_strike_awarded,
		"super_cine_active": a.super_cine_active,
		"super_cine_data": sup_snap,
		"trans_timer": a.trans_timer,
		"trans_wall_idx": a.trans_wall_idx,
		"trans_break_dir": a.trans_break_dir,
		"trans_stage_swapped": a.trans_stage_swapped,
		"trans_landed": a.trans_landed,
		"trans_target_stage": a.trans_target_stage,
		"trans_attacker_idx": 0 if a.trans_attacker == a.p1 else (1 if a.trans_attacker == a.p2 else -1),
		"trans_victim_idx": 0 if a.trans_victim == a.p1 else (1 if a.trans_victim == a.p2 else -1),
		"projectiles": proj_snaps,
		"rec_len": a._rec_p1.size(),
		"local_blocked_this_round": a._local_blocked_this_round,
		"local_last_ko_was_super": a._local_last_ko_was_super,
		"pending_online_achievements": a._pending_online_achievements.duplicate(true),
	}


## Restores BattleArena simulation state from a snapshot produced by save_arena_state(), reusing projectile nodes.
static func load_arena_state(a: BattleArena, s: Dictionary) -> void:
	var prev_phase: int = a.phase
	a.p1.load_state(s["p1"], a.p2)
	a.p2.load_state(s["p2"], a.p1)
	a.round_clock = float(s["round_clock"])
	a.phase = int(s["phase"])
	a.phase_timer = float(s["phase_timer"])
	a.p1_wins = int(s["p1_wins"])
	a.p2_wins = int(s["p2_wins"])
	a.hitstop_timer = float(s["hitstop_timer"])
	a.clash_cooldown = float(s["clash_cooldown"])
	a.frame_parity = int(s["frame_parity"])
	a.active_stage_id = int(s["active_stage_id"])
	var wi: Array = s["wall_integrity"]
	a.wall_integrity = [int(wi[0]), int(wi[1])]
	var wh: Array = s["wall_hit_cd"]
	a.wall_hit_cd = [float(wh[0]), float(wh[1])]
	a.wall_break_used_match = bool(s["wall_break_used_match"])
	a.stage_props = (s["stage_props"] as Dictionary).duplicate(true)
	a.ink_veils = (s["ink_veils"] as Array).duplicate(true)
	a.ink_hazards = (s["ink_hazards"] as Array).duplicate(true)
	a._first_strike_awarded = bool(s["first_strike_awarded"])
	a.super_cine_active = bool(s["super_cine_active"])
	if a.super_cine_active and s.has("super_cine_data"):
		var sd: Dictionary = (s["super_cine_data"] as Dictionary).duplicate(true)
		var atk_i: int = int(sd.get("attacker_idx", -1))
		var def_i: int = int(sd.get("defender_idx", -1))
		sd["attacker"] = a.p1 if atk_i == 0 else (a.p2 if atk_i == 1 else null)
		sd["defender"] = a.p1 if def_i == 0 else (a.p2 if def_i == 1 else null)
		sd.erase("attacker_idx")
		sd.erase("defender_idx")
		a.cine_state["super"] = sd
	else:
		a.cine_state["super"] = {}

	a.trans_timer = float(s["trans_timer"])
	a.trans_wall_idx = int(s["trans_wall_idx"])
	a.trans_break_dir = float(s["trans_break_dir"])
	a.trans_stage_swapped = bool(s["trans_stage_swapped"])
	a.trans_landed = bool(s["trans_landed"])
	a.trans_target_stage = int(s["trans_target_stage"])
	var ta_idx: int = int(s["trans_attacker_idx"])
	var tv_idx: int = int(s["trans_victim_idx"])
	a.trans_attacker = a.p1 if ta_idx == 0 else (a.p2 if ta_idx == 1 else null)
	a.trans_victim = a.p1 if tv_idx == 0 else (a.p2 if tv_idx == 1 else null)

	var proj_snaps: Array = s.get("projectiles", [])
	var keep_n: int = proj_snaps.size()
	while a.projectiles.size() > keep_n:
		var extra: Projectile = a.projectiles.pop_back()
		if is_instance_valid(extra):
			extra.queue_free()
	for i in range(keep_n):
		var pd: Dictionary = proj_snaps[i]
		var proj: Projectile = null
		if i < a.projectiles.size() and is_instance_valid(a.projectiles[i]):
			proj = a.projectiles[i]
		else:
			proj = Projectile.new()
			a.proj_container.add_child(proj)
			if i < a.projectiles.size():
				a.projectiles[i] = proj
			else:
				a.projectiles.append(proj)
		_restore_projectile(proj, pd)

	if a.vfx != null:
		a.vfx.set_ink_veils(a.ink_veils)
		a.vfx.set_ink_hazards(a.ink_hazards)
		if prev_phase == BattleArena.Phase.STAGE_TRANSITION and a.phase == BattleArena.Phase.FIGHTING:
			a.vfx.set_transition_tunnel({})
	if a.stage != null:
		a.stage.set_interactive_state(a.stage_props, a.ink_veils)
	if a.hud != null:
		a.hud.p1_wins = a.p1_wins
		a.hud.p2_wins = a.p2_wins
		a.hud.round_timer = a.round_clock
		if prev_phase == BattleArena.Phase.ROUND_OVER and a.phase == BattleArena.Phase.FIGHTING:
			a.hud.banner_timer = 0.0
	if s.has("rec_len"):
		var rl: int = int(s["rec_len"])
		if rl >= 0 and rl <= a._rec_p1.size():
			a._rec_p1.resize(rl)
			a._rec_p2.resize(rl)
	if s.has("local_blocked_this_round"):
		a._local_blocked_this_round = bool(s["local_blocked_this_round"])
	if s.has("local_last_ko_was_super"):
		a._local_last_ko_was_super = bool(s["local_last_ko_was_super"])
	if s.has("pending_online_achievements"):
		a._pending_online_achievements.clear()
		for pa in s["pending_online_achievements"]:
			a._pending_online_achievements.append((pa as Dictionary).duplicate(true))


static func _execute_combat_tick(a: BattleArena, net_pair: Dictionary) -> void:
	if a.clash_cooldown > 0.0:
		a.clash_cooldown = maxf(0.0, a.clash_cooldown - BattleArena.FIXED_DT)
	if a.hitstop_timer > 0.0:
		a.hitstop_timer -= BattleArena.FIXED_DT
		if not a._is_resimulating and a._hitstop_defender != null and is_instance_valid(a._hitstop_defender):
			a._hitstop_osc_t += BattleArena.FIXED_DT
			var decay_on: float = clampf(a.hitstop_timer / 0.12, 0.0, 1.0)
			a._hitstop_defender.hitstop_shake_x = sin(a._hitstop_osc_t * 95.0) * a._hitstop_shake_amp * maxf(0.45, decay_on)
			a._hitstop_defender._update_body_shader_uniforms()
			a._hitstop_defender._queue_all_redraws()
		if a.hitstop_timer <= 0.0 and not a._is_resimulating:
			a._clear_hitstop_shake()
	else:
		if not a._is_resimulating and a._hitstop_defender != null:
			a._clear_hitstop_shake()
		var n1_bits: int = int(net_pair["p1"])
		var n2_bits: int = int(net_pair["p2"])
		if a._rec_p1.size() < ReplaySystem.MAX_REPLAY_FRAMES:
			a._rec_p1.append(n1_bits)
			a._rec_p2.append(n2_bits)
		a._step_fighting_tick(BattleArena.FIXED_DT, ReplaySystem.unpack_input(n1_bits), ReplaySystem.unpack_input(n2_bits))


static func _replay_round_end_banner_after_resim(a: BattleArena) -> void:
	if a == null or a.hud == null:
		return
	a.hud.p1_wins = a.p1_wins
	a.hud.p2_wins = a.p2_wins
	a.hud.round_timer = a.round_clock
	var p1_dead: bool = (a.p1.hp <= 0.0)
	var p2_dead: bool = (a.p2.hp <= 0.0)
	var time_up: bool = (a.round_clock <= 0.0)
	var k_name: String = "name_he" if GameState.language == "he" else "name_en"
	if p1_dead and p2_dead:
		a.hud.show_banner(GameState.t("draw"), "", Color("#cbd5e1"), 2.1)
	elif p2_dead or (time_up and (a.p1.hp / maxf(a.p1.max_hp, 1.0)) > (a.p2.hp / maxf(a.p2.max_hp, 1.0))):
		var is_perf_1: bool = (not time_up) and (a.p1.hp >= a.p1.max_hp)
		var main_b1: String = GameState.t("time_over") if time_up else (GameState.t("perfect") if is_perf_1 else GameState.t("ko"))
		a.hud.show_banner(main_b1, str(a.p1.data[k_name]) + " " + GameState.t("wins"), Color("#38bdf8"), 2.2)
		SfxPlayer.play_announcer("perfect" if is_perf_1 else "ko")
	elif p1_dead or (time_up and (a.p2.hp / maxf(a.p2.max_hp, 1.0)) > (a.p1.hp / maxf(a.p1.max_hp, 1.0))):
		var is_perf_2: bool = (not time_up) and (a.p2.hp >= a.p2.max_hp)
		var main_b2: String = GameState.t("time_over") if time_up else (GameState.t("perfect") if is_perf_2 else GameState.t("ko"))
		a.hud.show_banner(main_b2, str(a.p2.data[k_name]) + " " + GameState.t("wins"), Color("#f43f5e"), 2.2)
		SfxPlayer.play_announcer("perfect" if is_perf_2 else "ko")
	else:
		a.hud.show_banner(GameState.t("draw"), "", Color("#cbd5e1"), 2.1)


## Rolls back and silently resimulates from the earliest mispredicted tick up to NetManager.match_tick.
static func perform_rollback_if_needed(a: BattleArena) -> bool:
	var rb_tick: int = NetManager.pending_rollback_tick
	if rb_tick < 0:
		return false
	if not a._rb_snapshots.has(rb_tick):
		NetManager.pending_rollback_tick = -1
		return false
	var phase_before: int = a.phase
	var target_tick: int = NetManager.match_tick
	var frames_rolled: int = maxi(1, target_tick - rb_tick)
	var prev_p1_skip: bool = a.p1.skip_visual_step
	var prev_p2_skip: bool = a.p2.skip_visual_step
	a._is_resimulating = true
	a.p1.skip_visual_step = true
	a.p2.skip_visual_step = true
	SfxPlayer.resim_muted = true
	if a.vfx != null:
		a.vfx.resim_muted = true
	if a.hud != null:
		a.hud.resim_muted = true
	load_arena_state(a, a._rb_snapshots[rb_tick])
	for t in range(rb_tick, target_tick):
		if a.phase != BattleArena.Phase.FIGHTING:
			break
		a._rb_snapshots[t] = save_arena_state(a)
		var pair: Dictionary = NetManager.get_inputs_for_tick(t)
		_execute_combat_tick(a, pair)
	a._is_resimulating = false
	a.p1.skip_visual_step = prev_p1_skip
	a.p2.skip_visual_step = prev_p2_skip
	SfxPlayer.resim_muted = false
	if a.vfx != null:
		a.vfx.resim_muted = false
	if a.hud != null:
		a.hud.resim_muted = false
	if phase_before == BattleArena.Phase.FIGHTING and a.phase == BattleArena.Phase.ROUND_OVER:
		_replay_round_end_banner_after_resim(a)
	a.p1._update_body_shader_uniforms()
	a.p1._queue_all_redraws()
	a.p2._update_body_shader_uniforms()
	a.p2._queue_all_redraws()
	NetManager.clear_pending_rollback(frames_rolled)
	return true


## Executes one rollback-capable 60Hz online combat tick; returns false only when remote drift exceeds MAX_ROLLBACK_FRAMES.
static func step_fighting_tick(a: BattleArena) -> bool:
	if a._online_disconnected:
		return false
	NetManager.poll_transport()
	perform_rollback_if_needed(a)
	if a.phase != BattleArena.Phase.FIGHTING:
		return false
	if NetManager.consume_sync_skip():
		return true
	if not NetManager.has_local_input_for_current_tick():
		var local_bits: int = 0
		if a.hud == null or not a.hud.pause_overlay.visible:
			var local_inp: Dictionary = a._build_human_tick_input(0, a._pending_just_p1)
			local_bits = ReplaySystem.pack_input(local_inp)
		NetManager.submit_local_input(local_bits)
	if not NetManager.can_step_tick():
		a._online_stall_timer += BattleArena.FIXED_DT
		if a._online_stall_timer >= 18.0:
			on_peer_left(a)
			return false
		if a.hud != null:
			a.hud.online_syncing = (a._online_stall_timer > 0.08)
		return false
	a._online_stall_timer = 0.0
	if a.hud != null:
		a.hud.online_syncing = false
	a._rb_snapshots[NetManager.match_tick] = save_arena_state(a)
	var prune_below: int = NetManager.last_confirmed_remote_tick - (NetManager.MAX_ROLLBACK_FRAMES + 3)
	if prune_below >= 0:
		for key in a._rb_snapshots.keys():
			if int(key) < prune_below:
				a._rb_snapshots.erase(key)
	var net_pair: Dictionary = NetManager.pop_tick_inputs()
	_execute_combat_tick(a, net_pair)
	a.flush_confirmed_online_achievements(false)
	var conf_top: int = NetManager.last_confirmed_remote_tick
	var next_cs: int = ((a._rb_last_checksum_tick + 30) / 30) * 30 if a._rb_last_checksum_tick >= 0 else 0
	while next_cs <= conf_top:
		if a._rb_snapshots.has(next_cs):
			NetManager.send_checksum(next_cs, compute_sync_checksum_from_snapshot(a._rb_snapshots[next_cs]))
			a._rb_last_checksum_tick = next_cs
		next_cs += 30
	return true
