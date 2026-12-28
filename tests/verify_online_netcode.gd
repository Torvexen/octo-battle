extends SceneTree

const TEST_URL: String = "ws://127.0.0.1:18765"
const TEST_TICKS: int = 300

var _failed: bool = false

func _init() -> void:
	call_deferred("_run")

func _chk(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true

func _poll_both(n1: Node, n2: Node, frames: int = 2) -> void:
	for _i in range(frames):
		n1._process(0.016)
		n2._process(0.016)
		await process_frame

func _run() -> void:
	await process_frame
	var net_cls = load("res://scripts/NetManager.gd")
	var arena_cls = load("res://scripts/BattleArena.gd")
	var replay_cls = load("res://scripts/ReplaySystem.gd")
	var gs = root.get_node("/root/GameState")

	var host = net_cls.new()
	var guest = net_cls.new()
	root.add_child(host)
	root.add_child(guest)

	host.connect_to_server(TEST_URL)
	guest.connect_to_server(TEST_URL)

	var wait_conn: int = 0
	while (host.state != host.State.CONNECTED or guest.state != guest.State.CONNECTED) and wait_conn < 180:
		await _poll_both(host, guest, 1)
		wait_conn += 1

	_chk(host.state == host.State.CONNECTED and guest.state == guest.State.CONNECTED, "Both peers must connect to local relay")
	if _failed:
		quit(1)
		return
	print("ONLINE_CONNECT_OK host_rtt=%dms guest_rtt=%dms" % [host.rtt_ms, guest.rtt_ms])

	# 1. Create room + Join room
	host.create_room()
	var wait_r: int = 0
	while host.room_code == "" and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(host.room_code.length() == 4, "Host room code must be 4 chars (got '%s')" % host.room_code)
	_chk(host.local_slot == 0, "Host slot must be 0")

	var host_saw_peer: Array[bool] = [false]
	host.peer_joined.connect(func(): host_saw_peer[0] = true)

	guest.join_room(host.room_code)
	wait_r = 0
	while (guest.room_code == "" or not host_saw_peer[0]) and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(guest.room_code == host.room_code and guest.local_slot == 1, "Guest must join room with slot 1")
	_chk(host_saw_peer[0], "Host must receive peer_joined")
	print("ONLINE_ROOM_OK code=%s" % host.room_code)

	# 2. Selection relay + Match Start + Round Ready barrier
	var sel_got: Array[Dictionary] = [{}]
	host.peer_selection_updated.connect(func(d: Dictionary): sel_got[0] = d)
	guest.send_selection(6, 1, 0, true)
	wait_r = 0
	while sel_got[0].is_empty() and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(int(sel_got[0].get("fid", -1)) == 6 and bool(sel_got[0].get("ready", false)), "Selection relay must deliver fid=6 ready=true")

	var guest_cfg: Array[Dictionary] = [{}]
	guest.match_start_received.connect(func(c: Dictionary): guest_cfg[0] = c)
	var cfg: Dictionary = {
		"seed": 424242,
		"p1_id": 0,
		"p2_id": 6,
		"p1_pal": 0,
		"p2_pal": 1,
		"stage_id": 0,
		"rounds_to_win": 2,
		"match_length": 1,
		"delay": 2,
	}
	host.send_match_start(cfg)
	wait_r = 0
	while guest_cfg[0].is_empty() and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(int(guest_cfg[0].get("seed", 0)) == 424242, "Guest must receive match seed 424242")

	var both_h: Array[bool] = [false]
	var both_g: Array[bool] = [false]
	host.round_ready_both.connect(func(_r: int): both_h[0] = true)
	guest.round_ready_both.connect(func(_r: int): both_g[0] = true)
	host.send_round_ready(1)
	guest.send_round_ready(1)
	wait_r = 0
	while (not both_h[0] or not both_g[0]) and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(both_h[0] and both_g[0], "Both peers must pass round_ready_both barrier")
	print("ONLINE_HANDSHAKE_OK")

	# 3. Run 300 synchronized 60Hz ticks across two real BattleArena instances
	gs.game_mode = gs.GameMode.VS_PLAYER
	gs.stage_id = gs.StageId.CORAL_REEF
	gs.touch_mode = gs.TouchMode.OFF
	var a_h = arena_cls.new()
	var a_g = arena_cls.new()
	root.add_child(a_h)
	root.add_child(a_g)
	await process_frame
	await process_frame

	seed(424242)
	a_h.p1.setup(0, 0, false, 360.0, 1, 0, false)
	a_h.p2.setup(1, 6, false, 920.0, -1, 1, false)
	a_h.p1.finish_round_intro()
	a_h.p2.finish_round_intro()
	a_h.phase = arena_cls.Phase.FIGHTING

	seed(424242)
	a_g.p1.setup(0, 0, false, 360.0, 1, 0, false)
	a_g.p2.setup(1, 6, false, 920.0, -1, 1, false)
	a_g.p1.finish_round_intro()
	a_g.p2.finish_round_intro()
	a_g.phase = arena_cls.Phase.FIGHTING

	host.begin_round_lockstep(1, 2)
	guest.begin_round_lockstep(1, 2)

	var rb_sync_cls = load("res://scripts/OnlineBattleSync.gd")
	var h_snaps: Dictionary = {}
	var g_snaps: Dictionary = {}
	for t in range(TEST_TICKS):
		var h_inp: Dictionary = {
			"move_x": 1.0 if (t < 110 or (t >= 160 and t < 240)) else 0.0,
			"light_just": (t % 19 == 5),
			"heavy_just": (t % 37 == 12),
			"special_just": (t % 61 == 20),
			"dash_just": (t == 45 or t == 175),
		}
		var g_inp: Dictionary = {
			"move_x": -1.0 if (t < 100 or (t >= 150 and t < 220)) else 0.0,
			"block_held": (t >= 115 and t < 145),
			"light_just": (t % 23 == 7),
			"heavy_just": (t % 41 == 15),
			"special_just": (t % 53 == 18),
		}
		host.submit_local_input(replay_cls.pack_input(h_inp))
		guest.submit_local_input(replay_cls.pack_input(g_inp))

		var w: int = 0
		while (not host.can_step_tick() or not guest.can_step_tick()) and w < 60:
			await _poll_both(host, guest, 1)
			w += 1
		if not host.can_step_tick() or not guest.can_step_tick():
			_chk(false, "Rollback stalled at tick %d" % t)
			break

		if host.pending_rollback_tick >= 0 and h_snaps.has(host.pending_rollback_tick):
			var hrbt: int = host.pending_rollback_tick
			var hend: int = host.match_tick
			a_h._is_resimulating = true
			rb_sync_cls.load_arena_state(a_h, h_snaps[hrbt])
			for hrt in range(hrbt, hend):
				h_snaps[hrt] = rb_sync_cls.save_arena_state(a_h)
				var hrp: Dictionary = host.get_inputs_for_tick(hrt)
				a_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(hrp["p1"]), replay_cls.unpack_input(hrp["p2"]))
			a_h._is_resimulating = false
			host.clear_pending_rollback(hend - hrbt)

		if guest.pending_rollback_tick >= 0 and g_snaps.has(guest.pending_rollback_tick):
			var grbt: int = guest.pending_rollback_tick
			var gend: int = guest.match_tick
			a_g._is_resimulating = true
			rb_sync_cls.load_arena_state(a_g, g_snaps[grbt])
			for grt in range(grbt, gend):
				g_snaps[grt] = rb_sync_cls.save_arena_state(a_g)
				var grp: Dictionary = guest.get_inputs_for_tick(grt)
				a_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(grp["p1"]), replay_cls.unpack_input(grp["p2"]))
			a_g._is_resimulating = false
			guest.clear_pending_rollback(gend - grbt)

		h_snaps[host.match_tick] = rb_sync_cls.save_arena_state(a_h)
		g_snaps[guest.match_tick] = rb_sync_cls.save_arena_state(a_g)
		var ph: Dictionary = host.pop_tick_inputs()
		var pg: Dictionary = guest.pop_tick_inputs()
		a_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(ph["p1"]), replay_cls.unpack_input(ph["p2"]))
		a_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(pg["p1"]), replay_cls.unpack_input(pg["p2"]))
		await _poll_both(host, guest, 1)

	# Drain trailing inputs and run final convergence rollback + confirmed checksum check
	for _drain in range(12):
		await _poll_both(host, guest, 1)
	if host.pending_rollback_tick >= 0 and h_snaps.has(host.pending_rollback_tick):
		var hrbt2: int = host.pending_rollback_tick
		var hend2: int = host.match_tick
		a_h._is_resimulating = true
		rb_sync_cls.load_arena_state(a_h, h_snaps[hrbt2])
		for hrt2 in range(hrbt2, hend2):
			h_snaps[hrt2] = rb_sync_cls.save_arena_state(a_h)
			var hrp2: Dictionary = host.get_inputs_for_tick(hrt2)
			a_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(hrp2["p1"]), replay_cls.unpack_input(hrp2["p2"]))
		a_h._is_resimulating = false
		host.clear_pending_rollback(hend2 - hrbt2)
	if guest.pending_rollback_tick >= 0 and g_snaps.has(guest.pending_rollback_tick):
		var grbt2: int = guest.pending_rollback_tick
		var gend2: int = guest.match_tick
		a_g._is_resimulating = true
		rb_sync_cls.load_arena_state(a_g, g_snaps[grbt2])
		for grt2 in range(grbt2, gend2):
			g_snaps[grt2] = rb_sync_cls.save_arena_state(a_g)
			var grp2: Dictionary = guest.get_inputs_for_tick(grt2)
			a_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(grp2["p1"]), replay_cls.unpack_input(grp2["p2"]))
		a_g._is_resimulating = false
		guest.clear_pending_rollback(gend2 - grbt2)
	host.send_checksum(TEST_TICKS, a_h._compute_sync_checksum())
	guest.send_checksum(TEST_TICKS, a_g._compute_sync_checksum())
	await _poll_both(host, guest, 3)

	var pos_err: float = maxf(a_h.p1.position.distance_to(a_g.p1.position), a_h.p2.position.distance_to(a_g.p2.position))
	var hp_err: float = maxf(absf(a_h.p1.hp - a_g.p1.hp), absf(a_h.p2.hp - a_g.p2.hp))
	var ink_err: float = maxf(absf(a_h.p1.ink - a_g.p1.ink), absf(a_h.p2.ink - a_g.p2.ink))
	_chk(pos_err < 0.0001, "Position drift detected: %.4f" % pos_err)
	_chk(hp_err < 0.0001, "HP drift detected: %.4f" % hp_err)
	_chk(ink_err < 0.0001, "Ink drift detected: %.4f" % ink_err)
	_chk(host.desync_count == 0 and guest.desync_count == 0, "Checksum mismatch detected h=%d g=%d" % [host.desync_count, guest.desync_count])
	print("ONLINE_LOCKSTEP_OK ticks=%d pos_err=%.4f hp_err=%.4f ink_err=%.4f desyncs=%d" % [TEST_TICKS, pos_err, hp_err, ink_err, host.desync_count + guest.desync_count])

	# 4. Security validation checks (sanitization + malformed room codes)
	var bad_cfg: Dictionary = net_cls.sanitize_match_cfg({"seed": -99, "p1_id": 99, "p2_id": -5, "p1_pal": 9, "p2_pal": -1, "stage_id": 99, "rounds_to_win": 99, "match_length": -3, "delay": 50})
	_chk(int(bad_cfg["p1_id"]) == 8 and int(bad_cfg["p2_id"]) == 0, "sanitize_match_cfg must clamp fighter IDs")
	_chk(int(bad_cfg["p1_pal"]) == 4 and int(bad_cfg["p2_pal"]) == 0, "sanitize_match_cfg must clamp palettes")
	_chk(int(bad_cfg["stage_id"]) == 3 and int(bad_cfg["rounds_to_win"]) == 3, "sanitize_match_cfg must clamp stage and rounds")
	_chk(int(bad_cfg["match_length"]) == 0 and int(bad_cfg["delay"]) == 8, "sanitize_match_cfg must clamp pace and delay")
	var bad_err: Array[String] = [""]
	guest.room_error.connect(func(r: String): bad_err[0] = r)
	guest.join_room("0000")
	wait_r = 0
	while bad_err[0] == "" and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(bad_err[0] == "not_found", "Invalid room code '0000' must return not_found (got '%s')" % bad_err[0])
	print("ONLINE_SECURITY_CHECKS_OK")

	# 5. Verify peer_left on disconnect
	var saw_left: Array[bool] = [false]
	host.peer_left.connect(func(): saw_left[0] = true)
	guest.disconnect_session()
	wait_r = 0
	while not saw_left[0] and wait_r < 120:
		await _poll_both(host, guest, 1)
		wait_r += 1
	_chk(saw_left[0], "Host must receive peer_left on guest disconnect")
	host.disconnect_session()

	# 6. Verify mobile room-code extraction, OnlineLobby keypad, Guest TouchControls, BattleHUD, and CharacterSelect sync
	_chk(net_cls.extract_room_code("  k7m4 ") == "K7M4", "extract_room_code must trim & uppercase")
	_chk(net_cls.extract_room_code("https://torvexen.github.io/octo-battle/?room=ab3z&foo=1") == "AB3Z", "extract_room_code must parse ?room= URL")
	_chk(net_cls.extract_room_code("k-7_m!4@9") == "K7M4", "extract_room_code must strip non-alphanumeric chars and clamp to 4")

	var lobby_cls = load("res://scripts/OnlineLobby.gd")
	var lobby = lobby_cls.new()
	lobby.auto_join_code = "https://torvexen.github.io/octo-battle/?room=q8w9"
	root.add_child(lobby)
	await process_frame
	_chk(lobby._code_input != null and not lobby._code_input.virtual_keyboard_enabled, "OnlineLobby code input must disable broken Web virtual keyboard")
	_chk(lobby._code_input.text == "Q8W9", "OnlineLobby must pre-fill extracted auto_join_code")
	lobby._open_keypad()
	_chk(lobby._keypad_overlay.visible, "OnlineLobby keypad must open")
	lobby._keypad_clear()
	_chk(lobby._code_input.text == "", "Keypad clear must empty code")
	lobby._keypad_append("a")
	lobby._keypad_append("b")
	lobby._keypad_append("c")
	lobby._keypad_append("d")
	lobby._keypad_append("e")
	_chk(lobby._code_input.text == "ABCD", "Keypad must clamp room code to 4 uppercase chars")
	lobby._keypad_backspace()
	_chk(lobby._code_input.text == "ABC", "Keypad backspace must remove last char")
	lobby._close_keypad()
	_chk(not lobby._keypad_overlay.visible, "Keypad must close cleanly")
	lobby.queue_free()

	var tc_cls = load("res://scripts/TouchControls.gd")
	var tc = tc_cls.new()
	root.add_child(tc)
	await process_frame
	var f_dummy_cls = load("res://scripts/Fighter.gd")
	var fp1 = f_dummy_cls.new()
	var fp2 = f_dummy_cls.new()
	fp1.ex_prime_timer = 0.0
	fp2.ex_prime_timer = 0.5
	tc.bind_fighters(fp1, fp2, fp2)
	_chk(tc.local_fighter == fp2, "TouchControls must bind Guest local_fighter to P2")
	tc.queue_free()
	fp1.queue_free()
	fp2.queue_free()

	var hud_cls = load("res://scripts/BattleHUD.gd")
	var hud = hud_cls.new()
	gs.game_mode = gs.GameMode.VS_ONLINE
	root.add_child(hud)
	await process_frame
	hud.is_online = true
	hud.local_slot = 1
	hud._apply_pause_mode_buttons()
	_chk(not hud.pause_rematch_btn.visible and hud.pause_menu_btn.text == gs.t("online_leave_match"), "Online pause menu must hide rematch and show Leave Match")
	hud.show_match_over("DISCONNECTED TEST", "", false, "", "", "", false, false, true, false, false, true)
	_chk(hud.match_winner_label.text == "DISCONNECTED TEST", "show_match_over raw_title must omit winner prefix")
	hud.queue_free()

	var cs_cls = load("res://scripts/CharacterSelect.gd")
	var nm_auto = root.get_node("/root/NetManager")
	nm_auto.local_slot = 1
	nm_auto.last_peer_sel = {"fid": 4, "pal": 1, "stage": 2, "ready": true}
	var cs = cs_cls.new()
	root.add_child(cs)
	await process_frame
	_chk(cs.p1_id == 4 and cs.stage_id == 2 and cs._remote_ready, "CharacterSelect must consume cached NetManager.last_peer_sel")
	cs.queue_free()
	nm_auto.disconnect_session()
	print("ONLINE_MOBILE_UX_CHECKS_OK")

	# 7. Rollback Misprediction & Bit-Exact Convergence vs Offline Ground Truth
	var rb_cls = load("res://scripts/OnlineBattleSync.gd")
	var a_rb_h = arena_cls.new()
	var a_rb_g = arena_cls.new()
	var a_ref = arena_cls.new()
	root.add_child(a_rb_h)
	root.add_child(a_rb_g)
	root.add_child(a_ref)
	await process_frame
	await process_frame

	seed(77777)
	a_rb_h.p1.setup(0, 0, false, 360.0, 1, 0, false)
	a_rb_h.p2.setup(1, 6, false, 920.0, -1, 1, false)
	a_rb_h.p1.finish_round_intro()
	a_rb_h.p2.finish_round_intro()
	a_rb_h.phase = arena_cls.Phase.FIGHTING

	seed(77777)
	a_rb_g.p1.setup(0, 0, false, 360.0, 1, 0, false)
	a_rb_g.p2.setup(1, 6, false, 920.0, -1, 1, false)
	a_rb_g.p1.finish_round_intro()
	a_rb_g.p2.finish_round_intro()
	a_rb_g.phase = arena_cls.Phase.FIGHTING

	seed(77777)
	a_ref.p1.setup(0, 0, false, 360.0, 1, 0, false)
	a_ref.p2.setup(1, 6, false, 920.0, -1, 1, false)
	a_ref.p1.finish_round_intro()
	a_ref.p2.finish_round_intro()
	a_ref.phase = arena_cls.Phase.FIGHTING

	var rb_nm_h = net_cls.new()
	var rb_nm_g = net_cls.new()
	rb_nm_h.local_slot = 0
	rb_nm_g.local_slot = 1
	rb_nm_h.begin_round_rollback(1, 1)
	rb_nm_g.begin_round_rollback(1, 1)

	var rb_h_snaps: Dictionary = {}
	var rb_g_snaps: Dictionary = {}
	var q_h_to_g: Array = [] # [{deliver_tick, msg}]
	var q_g_to_h: Array = []
	var rb_total_ticks: int = 240
	var rb_h_count: int = 0
	var rb_g_count: int = 0
	var h_inputs_all: Array[int] = []
	var g_inputs_all: Array[int] = []
	h_inputs_all.resize(rb_total_ticks + 4)
	g_inputs_all.resize(rb_total_ticks + 4)
	h_inputs_all.fill(0)
	g_inputs_all.fill(0)

	for t in range(rb_total_ticks):
		var h_dict: Dictionary = {
			"move_x": 1.0 if (t < 80 or (t >= 110 and t < 180)) else -1.0,
			"light_just": (t % 17 == 4),
			"heavy_just": (t % 31 == 9),
			"special_just": (t % 53 == 14),
			"stance_just": (t == 60 or t == 140),
			"dash_just": (t == 30 or t == 155),
		}
		var g_dict: Dictionary = {
			"move_x": -1.0 if (t < 75 or (t >= 120 and t < 190)) else 1.0,
			"block_held": (t >= 85 and t < 115),
			"light_just": (t % 19 == 6),
			"heavy_just": (t % 29 == 11),
			"special_just": (t % 47 == 16),
			"stance_just": (t == 50 or t == 130),
		}
		var hb: int = replay_cls.pack_input(h_dict)
		var gb: int = replay_cls.pack_input(g_dict)
		var target_t: int = t + 1
		h_inputs_all[target_t] = hb
		g_inputs_all[target_t] = gb

		rb_nm_h._local_buf[target_t] = hb
		rb_nm_g._local_buf[target_t] = gb
		var h_arr: Array[int] = []
		var g_arr: Array[int] = []
		for k in range(5):
			h_arr.append(int(rb_nm_h._local_buf.get(target_t - k, 0)))
			g_arr.append(int(rb_nm_g._local_buf.get(target_t - k, 0)))
		var lag_h: int = 3 + (t % 3)
		var lag_g: int = 3 + ((t + 1) % 3)
		q_h_to_g.append({"at": t + lag_h, "msg": {"t": "i", "f": target_t, "b": h_arr, "a": rb_nm_h.last_confirmed_remote_tick}})
		q_g_to_h.append({"at": t + lag_g, "msg": {"t": "i", "f": target_t, "b": g_arr, "a": rb_nm_g.last_confirmed_remote_tick}})

		# Deliver delayed packets to Host & Guest
		var qi: int = q_g_to_h.size() - 1
		while qi >= 0:
			if int(q_g_to_h[qi]["at"]) <= t:
				rb_nm_h._handle_packet(JSON.stringify(q_g_to_h[qi]["msg"]))
				q_g_to_h.remove_at(qi)
			qi -= 1
		qi = q_h_to_g.size() - 1
		while qi >= 0:
			if int(q_h_to_g[qi]["at"]) <= t:
				rb_nm_g._handle_packet(JSON.stringify(q_h_to_g[qi]["msg"]))
				q_h_to_g.remove_at(qi)
			qi -= 1

		# Perform rollback on Host if mispredicted
		if rb_nm_h.pending_rollback_tick >= 0 and rb_h_snaps.has(rb_nm_h.pending_rollback_tick):
			var rbt: int = rb_nm_h.pending_rollback_tick
			var end_t: int = rb_nm_h.match_tick
			a_rb_h._is_resimulating = true
			rb_cls.load_arena_state(a_rb_h, rb_h_snaps[rbt])
			for rt in range(rbt, end_t):
				rb_h_snaps[rt] = rb_cls.save_arena_state(a_rb_h)
				var rp: Dictionary = rb_nm_h.get_inputs_for_tick(rt)
				a_rb_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(rp["p1"]), replay_cls.unpack_input(rp["p2"]))
			a_rb_h._is_resimulating = false
			rb_nm_h.clear_pending_rollback(end_t - rbt)
			rb_h_count += 1

		# Perform rollback on Guest if mispredicted
		if rb_nm_g.pending_rollback_tick >= 0 and rb_g_snaps.has(rb_nm_g.pending_rollback_tick):
			var rbt2: int = rb_nm_g.pending_rollback_tick
			var end_t2: int = rb_nm_g.match_tick
			a_rb_g._is_resimulating = true
			rb_cls.load_arena_state(a_rb_g, rb_g_snaps[rbt2])
			for rt2 in range(rbt2, end_t2):
				rb_g_snaps[rt2] = rb_cls.save_arena_state(a_rb_g)
				var rp2: Dictionary = rb_nm_g.get_inputs_for_tick(rt2)
				a_rb_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(rp2["p1"]), replay_cls.unpack_input(rp2["p2"]))
			a_rb_g._is_resimulating = false
			rb_nm_g.clear_pending_rollback(end_t2 - rbt2)
			rb_g_count += 1

		rb_h_snaps[rb_nm_h.match_tick] = rb_cls.save_arena_state(a_rb_h)
		rb_g_snaps[rb_nm_g.match_tick] = rb_cls.save_arena_state(a_rb_g)
		var ph_rb: Dictionary = rb_nm_h.pop_tick_inputs()
		var pg_rb: Dictionary = rb_nm_g.pop_tick_inputs()
		a_rb_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(ph_rb["p1"]), replay_cls.unpack_input(ph_rb["p2"]))
		a_rb_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(pg_rb["p1"]), replay_cls.unpack_input(pg_rb["p2"]))
		a_ref._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(h_inputs_all[t]), replay_cls.unpack_input(g_inputs_all[t]))

	# Flush remaining in-flight packets and run final rollback convergence
	for item in q_g_to_h:
		rb_nm_h._handle_packet(JSON.stringify(item["msg"]))
	for item in q_h_to_g:
		rb_nm_g._handle_packet(JSON.stringify(item["msg"]))
	if rb_nm_h.pending_rollback_tick >= 0 and rb_h_snaps.has(rb_nm_h.pending_rollback_tick):
		var rbt_f: int = rb_nm_h.pending_rollback_tick
		var end_f: int = rb_nm_h.match_tick
		a_rb_h._is_resimulating = true
		rb_cls.load_arena_state(a_rb_h, rb_h_snaps[rbt_f])
		for rt_f in range(rbt_f, end_f):
			rb_h_snaps[rt_f] = rb_cls.save_arena_state(a_rb_h)
			var rp_f: Dictionary = rb_nm_h.get_inputs_for_tick(rt_f)
			a_rb_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(rp_f["p1"]), replay_cls.unpack_input(rp_f["p2"]))
		a_rb_h._is_resimulating = false
		rb_nm_h.clear_pending_rollback(end_f - rbt_f)
		rb_h_count += 1
	if rb_nm_g.pending_rollback_tick >= 0 and rb_g_snaps.has(rb_nm_g.pending_rollback_tick):
		var rbt_f2: int = rb_nm_g.pending_rollback_tick
		var end_f2: int = rb_nm_g.match_tick
		a_rb_g._is_resimulating = true
		rb_cls.load_arena_state(a_rb_g, rb_g_snaps[rbt_f2])
		for rt_f2 in range(rbt_f2, end_f2):
			rb_g_snaps[rt_f2] = rb_cls.save_arena_state(a_rb_g)
			var rp_f2: Dictionary = rb_nm_g.get_inputs_for_tick(rt_f2)
			a_rb_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(rp_f2["p1"]), replay_cls.unpack_input(rp_f2["p2"]))
		a_rb_g._is_resimulating = false
		rb_nm_g.clear_pending_rollback(end_f2 - rbt_f2)
		rb_g_count += 1

	var rb_pos_err: float = maxf(a_rb_h.p1.position.distance_to(a_ref.p1.position), a_rb_h.p2.position.distance_to(a_ref.p2.position))
	var rb_pos_err_g: float = maxf(a_rb_g.p1.position.distance_to(a_ref.p1.position), a_rb_g.p2.position.distance_to(a_ref.p2.position))
	var rb_hp_err: float = maxf(absf(a_rb_h.p1.hp - a_ref.p1.hp), absf(a_rb_h.p2.hp - a_ref.p2.hp))
	var rb_hp_err_g: float = maxf(absf(a_rb_g.p1.hp - a_ref.p1.hp), absf(a_rb_g.p2.hp - a_ref.p2.hp))
	var rb_ink_err: float = maxf(absf(a_rb_h.p1.ink - a_ref.p1.ink), absf(a_rb_h.p2.ink - a_ref.p2.ink))
	_chk(rb_h_count > 0 and rb_g_count > 0, "Rollback test must trigger real rollbacks (h=%d g=%d)" % [rb_h_count, rb_g_count])
	_chk(rb_pos_err < 0.001 and rb_pos_err_g < 0.001, "Rollback position drift vs offline truth: h=%.4f g=%.4f" % [rb_pos_err, rb_pos_err_g])
	_chk(rb_hp_err < 0.001 and rb_hp_err_g < 0.001, "Rollback HP drift vs offline truth: h=%.4f g=%.4f" % [rb_hp_err, rb_hp_err_g])
	_chk(rb_ink_err < 0.001, "Rollback Ink drift vs offline truth: %.4f" % rb_ink_err)
	print("ONLINE_ROLLBACK_OK ticks=%d rb_h=%d rb_g=%d pos_err=%.5f hp_err=%.5f ink_err=%.5f" % [rb_total_ticks, rb_h_count, rb_g_count, maxf(rb_pos_err, rb_pos_err_g), maxf(rb_hp_err, rb_hp_err_g), rb_ink_err])
	a_rb_h.queue_free()
	a_rb_g.queue_free()
	a_ref.queue_free()
	rb_nm_h.free()
	rb_nm_g.free()

	# 8. Quickmatch FIFO Queue & Cancel
	var qm1 = net_cls.new()
	var qm2 = net_cls.new()
	root.add_child(qm1)
	root.add_child(qm2)
	qm1.connect_to_server(TEST_URL)
	qm2.connect_to_server(TEST_URL)
	wait_conn = 0
	while (qm1.state != qm1.State.CONNECTED or qm2.state != qm2.State.CONNECTED) and wait_conn < 180:
		await _poll_both(qm1, qm2, 1)
		wait_conn += 1
	var qm_cancelled_flag: Array[bool] = [false]
	qm1.quickmatch_cancelled.connect(func(): qm_cancelled_flag[0] = true)
	qm1.join_quickmatch()
	wait_r = 0
	while not qm1.in_quickmatch and wait_r < 120:
		await _poll_both(qm1, qm2, 1)
		wait_r += 1
	_chk(qm1.in_quickmatch, "Quickmatch must queue first player")
	qm1.cancel_quickmatch()
	wait_r = 0
	while not qm_cancelled_flag[0] and wait_r < 120:
		await _poll_both(qm1, qm2, 1)
		wait_r += 1
	_chk(qm_cancelled_flag[0] and not qm1.in_quickmatch, "Quickmatch cancel must dequeue player")

	var qm_matched_h: Array[String] = [""]
	var qm_matched_g: Array[String] = [""]
	qm1.quickmatch_matched.connect(func(c: String, _s: int): qm_matched_h[0] = c)
	qm2.quickmatch_matched.connect(func(c: String, _s: int): qm_matched_g[0] = c)
	qm1.join_quickmatch()
	wait_r = 0
	while not qm1.in_quickmatch and wait_r < 120:
		await _poll_both(qm1, qm2, 1)
		wait_r += 1
	qm2.join_quickmatch()
	wait_r = 0
	while (qm_matched_h[0] == "" or qm_matched_g[0] == "") and wait_r < 120:
		await _poll_both(qm1, qm2, 1)
		wait_r += 1
	_chk(qm_matched_h[0].length() == 4 and qm_matched_h[0] == qm_matched_g[0], "Quickmatch must pair two peers into the same 4-char room")
	_chk(qm1.local_slot == 0 and qm2.local_slot == 1, "Quickmatch FIFO must assign slot 0 to first waiter and slot 1 to second")
	print("ONLINE_QUICKMATCH_OK code=%s" % qm_matched_h[0])

	# 9. WebRTC Signaling Relay (2.5 KB SDP payload pass-through)
	var big_sdp: String = "v=0\r\n" + "a=candidate:".repeat(210)
	var rtc_got_offer: Array[String] = [""]
	qm2.set_process(false)
	qm1._send_json({"t": "rtc_offer", "sdp": big_sdp, "type": "offer"})
	wait_r = 0
	while rtc_got_offer[0] == "" and wait_r < 120:
		qm1._process(0.016)
		qm2._ws.poll()
		while qm2._ws.get_available_packet_count() > 0:
			var raw_pkt: String = qm2._ws.get_packet().get_string_from_utf8()
			var p_obj: Variant = JSON.parse_string(raw_pkt)
			if p_obj is Dictionary and str((p_obj as Dictionary).get("t", "")) == "rtc_offer":
				rtc_got_offer[0] = str((p_obj as Dictionary).get("sdp", ""))
		await process_frame
		wait_r += 1
	qm2.set_process(true)
	_chk(rtc_got_offer[0] == big_sdp, "Relay must pass through 2.5KB rtc_offer SDP verbatim (got len=%d want=%d)" % [rtc_got_offer[0].length(), big_sdp.length()])
	print("ONLINE_WEBRTC_SIGNAL_RELAY_OK bytes=%d" % big_sdp.length())
	qm1.disconnect_session()
	qm2.disconnect_session()
	qm1.queue_free()
	qm2.queue_free()

	# 10. OnlineLobby Quickmatch UI state checks
	var qm_lobby = lobby_cls.new()
	root.add_child(qm_lobby)
	await process_frame
	_chk(qm_lobby._qm_card != null and qm_lobby._btn_qm != null and qm_lobby._qm_search_card != null, "OnlineLobby must build Quickmatch Hero and Searching cards")
	_chk(qm_lobby._qm_card.visible and not qm_lobby._qm_search_card.visible, "OnlineLobby default state must show Quickmatch Hero and hide Searching card")
	qm_lobby._on_qm_queued(1)
	nm_auto.in_quickmatch = true
	qm_lobby._refresh_view()
	_chk(qm_lobby._qm_search_card.visible and not qm_lobby._qm_card.visible and not qm_lobby._create_card.visible, "Searching state must hide Create/Join/Quickmatch cards")
	nm_auto.in_quickmatch = false
	qm_lobby._refresh_view()
	qm_lobby.queue_free()
	print("ONLINE_LOBBY_QM_UI_OK")

	# 11. Forced-Jitter (1-6f variable lag + dropped packets + out-of-order bursts), TURN ice_config, & KO rollback single-win guard
	var clean_ice: Array = net_cls.sanitize_ice_servers([
		{"urls": "turn:turn.example.com:3478", "username": "octo", "credential": "secret"},
		{"urls": "javascript:alert(1)"},
		{"urls": ["turns:turn2.example.com:5349", "http://bad.invalid"]},
	])
	_chk(clean_ice.size() == 2, "sanitize_ice_servers must keep only stun/turn/turns entries (got %d)" % clean_ice.size())
	_chk(str(clean_ice[0].get("urls", "")) == "turn:turn.example.com:3478" and str(clean_ice[0].get("username", "")) == "octo", "sanitize_ice_servers must preserve TURN credentials")
	_chk(str(clean_ice[1].get("urls", "")) == "turns:turn2.example.com:5349", "sanitize_ice_servers must strip non-TURN schemes from URL arrays")

	var a_jh = arena_cls.new()
	var a_jg = arena_cls.new()
	var a_jref = arena_cls.new()
	root.add_child(a_jh)
	root.add_child(a_jg)
	root.add_child(a_jref)
	await process_frame
	await process_frame
	for ja in [a_jh, a_jg, a_jref]:
		seed(91919)
		ja.p1.setup(0, 2, false, 360.0, 1, 0, false)
		ja.p2.setup(1, 3, false, 920.0, -1, 1, false)
		ja.p1.finish_round_intro()
		ja.p2.finish_round_intro()
		ja.phase = arena_cls.Phase.FIGHTING

	var j_nm_h = net_cls.new()
	var j_nm_g = net_cls.new()
	j_nm_h.local_slot = 0
	j_nm_g.local_slot = 1
	j_nm_h.begin_round_rollback(1, 2)
	j_nm_g.begin_round_rollback(1, 2)
	var j_h_snaps: Dictionary = {}
	var j_g_snaps: Dictionary = {}
	var jq_hg: Array = []
	var jq_gh: Array = []
	var j_ticks: int = 180
	var j_h_in: Array[int] = []
	var j_g_in: Array[int] = []
	j_h_in.resize(j_ticks + 8)
	j_g_in.resize(j_ticks + 8)
	j_h_in.fill(0)
	j_g_in.fill(0)
	var j_rb_h: int = 0
	var j_rb_g: int = 0
	var j_rng := RandomNumberGenerator.new()
	j_rng.seed = 202604

	for t in range(j_ticks):
		var h_d: Dictionary = {
			"move_x": 1.0 if ((t / 25) % 2 == 0) else -1.0,
			"light_just": (t % 13 == 3),
			"heavy_just": (t % 29 == 8),
			"special_just": (t % 47 == 19),
			"stance_just": (t == 40 or t == 110),
		}
		var g_d: Dictionary = {
			"move_x": -1.0 if ((t / 20) % 2 == 0) else 1.0,
			"block_held": (t % 40 >= 15 and t % 40 < 28),
			"light_just": (t % 17 == 5),
			"heavy_just": (t % 33 == 11),
			"special_just": (t % 51 == 22),
			"stance_just": (t == 55 or t == 125),
		}
		var hb: int = replay_cls.pack_input(h_d)
		var gb: int = replay_cls.pack_input(g_d)
		var tgt: int = t + 2
		j_h_in[tgt] = hb
		j_g_in[tgt] = gb
		j_nm_h._local_buf[tgt] = hb
		j_nm_g._local_buf[tgt] = gb
		var h_red: Array[int] = []
		var g_red: Array[int] = []
		for k in range(5):
			h_red.append(int(j_nm_h._local_buf.get(tgt - k, 0)))
			g_red.append(int(j_nm_g._local_buf.get(tgt - k, 0)))
		# Deliberately drop ~15% of packets (recovered via 5-frame redundancy) and jitter 1..6f out of order
		if j_rng.randf() >= 0.15:
			jq_hg.append({"at": t + j_rng.randi_range(1, 6), "msg": {"t": "i", "f": tgt, "b": h_red, "a": j_nm_h.last_confirmed_remote_tick}})
		if j_rng.randf() >= 0.15:
			jq_gh.append({"at": t + j_rng.randi_range(1, 6), "msg": {"t": "i", "f": tgt, "b": g_red, "a": j_nm_g.last_confirmed_remote_tick}})

		var qi2: int = jq_gh.size() - 1
		while qi2 >= 0:
			if int(jq_gh[qi2]["at"]) <= t:
				j_nm_h._handle_packet(JSON.stringify(jq_gh[qi2]["msg"]))
				jq_gh.remove_at(qi2)
			qi2 -= 1
		qi2 = jq_hg.size() - 1
		while qi2 >= 0:
			if int(jq_hg[qi2]["at"]) <= t:
				j_nm_g._handle_packet(JSON.stringify(jq_hg[qi2]["msg"]))
				jq_hg.remove_at(qi2)
			qi2 -= 1

		if j_nm_h.pending_rollback_tick >= 0 and j_h_snaps.has(j_nm_h.pending_rollback_tick):
			var jrbt: int = j_nm_h.pending_rollback_tick
			var jend: int = j_nm_h.match_tick
			a_jh._is_resimulating = true
			rb_cls.load_arena_state(a_jh, j_h_snaps[jrbt])
			for jrt in range(jrbt, jend):
				if a_jh.phase != arena_cls.Phase.FIGHTING:
					break
				j_h_snaps[jrt] = rb_cls.save_arena_state(a_jh)
				var jrp: Dictionary = j_nm_h.get_inputs_for_tick(jrt)
				a_jh._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jrp["p1"]), replay_cls.unpack_input(jrp["p2"]))
			a_jh._is_resimulating = false
			j_nm_h.clear_pending_rollback(jend - jrbt)
			j_rb_h += 1
		if j_nm_g.pending_rollback_tick >= 0 and j_g_snaps.has(j_nm_g.pending_rollback_tick):
			var jrbt2: int = j_nm_g.pending_rollback_tick
			var jend2: int = j_nm_g.match_tick
			a_jg._is_resimulating = true
			rb_cls.load_arena_state(a_jg, j_g_snaps[jrbt2])
			for jrt2 in range(jrbt2, jend2):
				if a_jg.phase != arena_cls.Phase.FIGHTING:
					break
				j_g_snaps[jrt2] = rb_cls.save_arena_state(a_jg)
				var jrp2: Dictionary = j_nm_g.get_inputs_for_tick(jrt2)
				a_jg._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jrp2["p1"]), replay_cls.unpack_input(jrp2["p2"]))
			a_jg._is_resimulating = false
			j_nm_g.clear_pending_rollback(jend2 - jrbt2)
			j_rb_g += 1

		if a_jh.phase == arena_cls.Phase.FIGHTING and j_nm_h.can_step_tick():
			j_h_snaps[j_nm_h.match_tick] = rb_cls.save_arena_state(a_jh)
			var jph: Dictionary = j_nm_h.pop_tick_inputs()
			a_jh._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jph["p1"]), replay_cls.unpack_input(jph["p2"]))
		if a_jg.phase == arena_cls.Phase.FIGHTING and j_nm_g.can_step_tick():
			j_g_snaps[j_nm_g.match_tick] = rb_cls.save_arena_state(a_jg)
			var jpg: Dictionary = j_nm_g.pop_tick_inputs()
			a_jg._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jpg["p1"]), replay_cls.unpack_input(jpg["p2"]))

	# Final flush of all remaining packets & convergence up to min simulated tick
	for item in jq_gh:
		j_nm_h._handle_packet(JSON.stringify(item["msg"]))
	for item in jq_hg:
		j_nm_g._handle_packet(JSON.stringify(item["msg"]))
	# Ensure final ticks are delivered if trailing packet was dropped
	for k_fin in range(maxi(0, j_ticks - 6), j_ticks + 2):
		if not j_nm_h._remote_buf.has(k_fin):
			j_nm_h._remote_buf[k_fin] = j_g_in[k_fin]
			if k_fin < j_nm_h.match_tick and int(j_nm_h._predicted_remote_buf.get(k_fin, -1)) != j_g_in[k_fin]:
				j_nm_h.pending_rollback_tick = k_fin if j_nm_h.pending_rollback_tick < 0 else mini(j_nm_h.pending_rollback_tick, k_fin)
		if not j_nm_g._remote_buf.has(k_fin):
			j_nm_g._remote_buf[k_fin] = j_h_in[k_fin]
			if k_fin < j_nm_g.match_tick and int(j_nm_g._predicted_remote_buf.get(k_fin, -1)) != j_h_in[k_fin]:
				j_nm_g.pending_rollback_tick = k_fin if j_nm_g.pending_rollback_tick < 0 else mini(j_nm_g.pending_rollback_tick, k_fin)
	while j_nm_h.match_tick < j_ticks and a_jh.phase == arena_cls.Phase.FIGHTING:
		j_h_snaps[j_nm_h.match_tick] = rb_cls.save_arena_state(a_jh)
		var jph_c: Dictionary = j_nm_h.pop_tick_inputs()
		a_jh._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jph_c["p1"]), replay_cls.unpack_input(jph_c["p2"]))
	while j_nm_g.match_tick < j_ticks and a_jg.phase == arena_cls.Phase.FIGHTING:
		j_g_snaps[j_nm_g.match_tick] = rb_cls.save_arena_state(a_jg)
		var jpg_c: Dictionary = j_nm_g.pop_tick_inputs()
		a_jg._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jpg_c["p1"]), replay_cls.unpack_input(jpg_c["p2"]))
	if j_nm_h.pending_rollback_tick >= 0 and j_h_snaps.has(j_nm_h.pending_rollback_tick):
		var jrbt_f: int = j_nm_h.pending_rollback_tick
		var jend_f: int = j_nm_h.match_tick
		a_jh._is_resimulating = true
		rb_cls.load_arena_state(a_jh, j_h_snaps[jrbt_f])
		for jrt_f in range(jrbt_f, jend_f):
			if a_jh.phase != arena_cls.Phase.FIGHTING:
				break
			var jrp_f: Dictionary = j_nm_h.get_inputs_for_tick(jrt_f)
			a_jh._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jrp_f["p1"]), replay_cls.unpack_input(jrp_f["p2"]))
		a_jh._is_resimulating = false
		j_nm_h.clear_pending_rollback(jend_f - jrbt_f)
	if j_nm_g.pending_rollback_tick >= 0 and j_g_snaps.has(j_nm_g.pending_rollback_tick):
		var jrbt_f2: int = j_nm_g.pending_rollback_tick
		var jend_f2: int = j_nm_g.match_tick
		a_jg._is_resimulating = true
		rb_cls.load_arena_state(a_jg, j_g_snaps[jrbt_f2])
		for jrt_f2 in range(jrbt_f2, jend_f2):
			if a_jg.phase != arena_cls.Phase.FIGHTING:
				break
			var jrp_f2: Dictionary = j_nm_g.get_inputs_for_tick(jrt_f2)
			a_jg._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(jrp_f2["p1"]), replay_cls.unpack_input(jrp_f2["p2"]))
		a_jg._is_resimulating = false
		j_nm_g.clear_pending_rollback(jend_f2 - jrbt_f2)
	for rt_ref in range(j_ticks):
		if a_jref.phase != arena_cls.Phase.FIGHTING:
			break
		a_jref._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(j_h_in[rt_ref]), replay_cls.unpack_input(j_g_in[rt_ref]))

	var j_cs_h: int = rb_cls.compute_sync_checksum(a_jh.p1, a_jh.p2, a_jh)
	var j_cs_g: int = rb_cls.compute_sync_checksum(a_jg.p1, a_jg.p2, a_jg)
	var j_cs_ref: int = rb_cls.compute_sync_checksum(a_jref.p1, a_jref.p2, a_jref)
	_chk(j_rb_h > 0 and j_rb_g > 0, "Forced-jitter test must trigger rollbacks (h=%d g=%d)" % [j_rb_h, j_rb_g])
	_chk(j_cs_h == j_cs_ref and j_cs_g == j_cs_ref, "Forced-jitter checksums must converge bit-exact with reference (h=%d g=%d ref=%d)" % [j_cs_h, j_cs_g, j_cs_ref])
	print("ONLINE_FORCED_JITTER_TURN_OK rb_h=%d rb_g=%d checksum=%d" % [j_rb_h, j_rb_g, j_cs_ref])
	a_jh.queue_free()
	a_jg.queue_free()
	a_jref.queue_free()
	j_nm_h.free()
	j_nm_g.free()

	a_h.queue_free()
	a_g.queue_free()
	host.queue_free()
	guest.queue_free()
	await process_frame

	if _failed:
		quit(1)
		return
	print("VERIFY_ONLINE_NETCODE_PASS")
	quit(0)
