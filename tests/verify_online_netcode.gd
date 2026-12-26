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
			_chk(false, "Lockstep stalled at tick %d" % t)
			break

		var ph: Dictionary = host.pop_tick_inputs()
		var pg: Dictionary = guest.pop_tick_inputs()
		a_h._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(ph["p1"]), replay_cls.unpack_input(ph["p2"]))
		a_g._step_fighting_tick(arena_cls.FIXED_DT, replay_cls.unpack_input(pg["p1"]), replay_cls.unpack_input(pg["p2"]))
		if t % 30 == 0:
			host.send_checksum(t, a_h._compute_sync_checksum())
			guest.send_checksum(t, a_g._compute_sync_checksum())
			await _poll_both(host, guest, 1)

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
	_chk(int(bad_cfg["p1_id"]) == 7 and int(bad_cfg["p2_id"]) == 0, "sanitize_match_cfg must clamp fighter IDs")
	_chk(int(bad_cfg["p1_pal"]) == 2 and int(bad_cfg["p2_pal"]) == 0, "sanitize_match_cfg must clamp palettes")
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
