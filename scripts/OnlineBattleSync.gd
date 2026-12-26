class_name OnlineBattleSync
extends RefCounted
## Coordinates online 1v1 lockstep synchronization, signal wiring, deterministic hitstop/clash ticks,
## round-ready barriers, rematch negotiation, disconnect handling, and state checksums for BattleArena.


## Computes a lightweight deterministic state hash for periodic desync verification across online peers.
static func compute_sync_checksum(p1: Fighter, p2: Fighter) -> int:
	var h: int = 17
	h = (h * 31 + int(roundf(p1.position.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.position.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.hp))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p1.ink))) & 0x7FFFFFFF
	h = (h * 31 + int(p1.state)) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.position.x * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.position.y * 10.0))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.hp))) & 0x7FFFFFFF
	h = (h * 31 + int(roundf(p2.ink))) & 0x7FFFFFFF
	h = (h * 31 + int(p2.state)) & 0x7FFFFFFF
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
	if a.hud != null:
		a.hud.online_syncing = false
	var delay_cfg: int = int(NetManager.match_cfg.get("delay", 3))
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


## Attempts to execute one synchronized 60Hz online combat tick; returns false when stalled waiting on peer input.
static func step_fighting_tick(a: BattleArena) -> bool:
	if a._online_disconnected:
		return false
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
	var net_pair: Dictionary = NetManager.pop_tick_inputs()
	if a.clash_cooldown > 0.0:
		a.clash_cooldown = maxf(0.0, a.clash_cooldown - BattleArena.FIXED_DT)
	if a.hitstop_timer > 0.0:
		a.hitstop_timer -= BattleArena.FIXED_DT
		if a._hitstop_defender != null and is_instance_valid(a._hitstop_defender):
			a._hitstop_osc_t += BattleArena.FIXED_DT
			var decay_on: float = clampf(a.hitstop_timer / 0.12, 0.0, 1.0)
			a._hitstop_defender.hitstop_shake_x = sin(a._hitstop_osc_t * 95.0) * a._hitstop_shake_amp * maxf(0.45, decay_on)
			a._hitstop_defender._update_body_shader_uniforms()
			a._hitstop_defender._queue_all_redraws()
		if a.hitstop_timer <= 0.0:
			a._clear_hitstop_shake()
	else:
		if a._hitstop_defender != null:
			a._clear_hitstop_shake()
		var n1_bits: int = int(net_pair["p1"])
		var n2_bits: int = int(net_pair["p2"])
		if a._rec_p1.size() < ReplaySystem.MAX_REPLAY_FRAMES:
			a._rec_p1.append(n1_bits)
			a._rec_p2.append(n2_bits)
		a._step_fighting_tick(BattleArena.FIXED_DT, ReplaySystem.unpack_input(n1_bits), ReplaySystem.unpack_input(n2_bits))
	if int(net_pair["tick"]) % 30 == 0:
		NetManager.send_checksum(int(net_pair["tick"]), compute_sync_checksum(a.p1, a.p2))
	return true
