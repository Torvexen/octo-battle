extends Node
## Lightweight WebSocket room relay client, WebRTC UDP DataChannel bridge,
## Quickmatch client, and Rollback Netcode coordinator for 1v1 online play.

const DEFAULT_SERVER_URL: String = "wss://octo-battle-relay.onrender.com"
const CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PING_INTERVAL: float = 1.2
const P2P_PING_INTERVAL: float = 1.0
const WAKE_TIMEOUT: float = 45.0
const MAX_ROLLBACK_FRAMES: int = 7
const INPUT_REDUNDANCY: int = 5
const HOLD_MASK: int = (
	ReplaySystem.BIT_LEFT
	| ReplaySystem.BIT_RIGHT
	| ReplaySystem.BIT_DOWN
	| ReplaySystem.BIT_UP_HELD
	| ReplaySystem.BIT_BLOCK
)

enum State { OFFLINE, WAKING, CONNECTING, CONNECTED, IN_ROOM, MATCH_ACTIVE }

signal state_changed(new_state: int)
signal room_created(code: String)
signal room_joined(code: String, slot: int)
signal peer_joined()
signal peer_left()
signal room_error(reason: String)
signal peer_selection_updated(data: Dictionary)
signal match_start_received(cfg: Dictionary)
signal round_ready_both(round_num: int)
signal rematch_requested_by_peer()
signal back_to_select_by_peer()
signal desync_detected(tick: int)
signal ping_updated(rtt: int)
signal quickmatch_queued(waiting: int)
signal quickmatch_cancelled()
signal quickmatch_matched(code: String, slot: int)
signal rtc_state_changed(is_p2p: bool)

var server_url: String = DEFAULT_SERVER_URL
var state: int = State.OFFLINE
var room_code: String = ""
var local_slot: int = -1
var peer_connected: bool = false
var in_quickmatch: bool = false
var rtc_open: bool = false
var rtt_ms: int = 0
var p2p_rtt_ms: int = 0
var match_cfg: Dictionary = {}
var match_tick: int = 0
var input_delay: int = 2
var last_error: String = ""
var desync_count: int = 0
var last_peer_sel: Dictionary = {}
var custom_ice_servers: Array = []
var last_confirmed_remote_tick: int = -1
var remote_latest_tick: int = -1
var pending_rollback_tick: int = -1
var last_rollback_frames: int = 0
var total_rollbacks: int = 0

var _ws: WebSocketPeer = null
var _http_wake: HTTPRequest = null
var _prewarm_req: HTTPRequest = null
var _prewarmed: bool = false
var _wake_timer: float = 0.0
var _ws_retry_pending: bool = false
var _ws_retry_timer: float = 0.0
var _had_connected_once: bool = false
var _ping_accum: float = 0.0
var _p2p_ping_accum: float = 0.0
var _local_buf: Dictionary = {}
var _remote_buf: Dictionary = {}
var _predicted_remote_buf: Dictionary = {}
var _local_checksums: Dictionary = {}
var _remote_checksums: Dictionary = {}
var _local_rr_round: int = -1
var _remote_rr_round: int = -1
var _last_connect_url: String = ""
var _frame_adv_accum: float = 0.0
var _skip_next_tick: bool = false


func _ready() -> void:
	set_process(true)


func _set_state(new_state: int) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


## Returns true if the active WebSocket connection is open and ready to exchange messages.
func is_connected_to_server() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


## Returns smoothed WebRTC P2P round-trip latency when open, otherwise relay WebSocket RTT.
func get_effective_rtt_ms() -> int:
	if rtc_open and p2p_rtt_ms > 0:
		return p2p_rtt_ms
	return rtt_ms


## Fires a single silent /health request on launch so Render Free Tier wakes before the user enters Online.
func prewarm_server() -> void:
	if _prewarmed or state != State.OFFLINE:
		return
	if DisplayServer.get_name() == "headless":
		return
	var target: String = server_url
	var web_srv: String = get_web_server_param()
	if web_srv != "":
		target = web_srv
	if ("127.0.0.1" in target) or ("localhost" in target):
		return
	_prewarmed = true
	if _prewarm_req == null:
		_prewarm_req = HTTPRequest.new()
		_prewarm_req.timeout = WAKE_TIMEOUT
		add_child(_prewarm_req)
	_prewarm_req.request(_ws_to_http_health(target))


## Connects to the relay server. For remote wss/https URLs, fires a /health wake-up ping first
## so sleeping Render free-tier instances wake cleanly before the WebSocket handshake.
func connect_to_server(custom_url: String = "") -> void:
	var target: String = custom_url.strip_edges()
	if target == "":
		var web_srv: String = get_web_server_param()
		target = web_srv if web_srv != "" else server_url
	server_url = target
	_last_connect_url = target
	last_error = ""
	_had_connected_once = false
	_ws_retry_pending = false
	_ws_retry_timer = 0.0
	_cleanup_socket()

	var is_local: bool = ("127.0.0.1" in target) or ("localhost" in target)
	if is_local:
		_open_websocket(target)
		return

	_set_state(State.WAKING)
	_wake_timer = WAKE_TIMEOUT
	if _http_wake == null:
		_http_wake = HTTPRequest.new()
		_http_wake.timeout = WAKE_TIMEOUT
		_http_wake.request_completed.connect(_on_wake_completed)
		add_child(_http_wake)
	else:
		_http_wake.cancel_request()
	var health_url: String = _ws_to_http_health(target)
	var err: int = _http_wake.request(health_url)
	if err != OK:
		_open_websocket(target)


func _ws_to_http_health(ws_url: String) -> String:
	var u: String = ws_url
	if u.begins_with("wss://"):
		u = "https://" + u.substr(6)
	elif u.begins_with("ws://"):
		u = "http://" + u.substr(5)
	if u.ends_with("/"):
		u = u.substr(0, u.length() - 1)
	return u + "/health"


func _on_wake_completed(_result: int, _response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if state == State.WAKING:
		_open_websocket(_last_connect_url)


func _open_websocket(ws_url: String) -> void:
	_cleanup_socket()
	_ws = WebSocketPeer.new()
	var err: int = _ws.connect_to_url(ws_url)
	if err != OK:
		last_error = "offline"
		_ws = null
		_set_state(State.OFFLINE)
		room_error.emit("offline")
		return
	_ping_accum = 0.0
	_set_state(State.CONNECTING)


func _cleanup_socket() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN or _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
			_ws.close()
		_ws = null


## Closes any active WebSocket/WebRTC session and clears room, Quickmatch, and rollback buffers.
func disconnect_session() -> void:
	if _http_wake != null:
		_http_wake.cancel_request()
	_rtc_close()
	_cleanup_socket()
	room_code = ""
	local_slot = -1
	peer_connected = false
	in_quickmatch = false
	rtt_ms = 0
	p2p_rtt_ms = 0
	match_cfg = {}
	last_error = ""
	last_peer_sel.clear()
	_had_connected_once = false
	_ws_retry_pending = false
	_ws_retry_timer = 0.0
	reset_lockstep_buffers()
	_set_state(State.OFFLINE)


func reset_lockstep_buffers() -> void:
	match_tick = 0
	last_confirmed_remote_tick = -1
	remote_latest_tick = -1
	pending_rollback_tick = -1
	last_rollback_frames = 0
	total_rollbacks = 0
	_frame_adv_accum = 0.0
	_skip_next_tick = false
	_local_buf.clear()
	_remote_buf.clear()
	_predicted_remote_buf.clear()
	_local_checksums.clear()
	_remote_checksums.clear()
	_local_rr_round = -1
	_remote_rr_round = -1
	desync_count = 0


## Polls WebSocket and WebRTC DataChannel immediately to drain fresh packets before stepping a tick.
func poll_transport() -> void:
	if _ws != null:
		_ws.poll()
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				var pkt: PackedByteArray = _ws.get_packet()
				_handle_packet(pkt.get_string_from_utf8())
	_poll_rtc()


func _rtc_set_ice_servers(servers: Array) -> void:
	custom_ice_servers = sanitize_ice_servers(servers)
	if not OS.has_feature("web") or custom_ice_servers.is_empty():
		return
	var win: Variant = JavaScriptBridge.get_interface("window")
	if win != null and win.octoRtc != null and win.octoRtc.setIceServers != null:
		win.octoRtc.setIceServers(JSON.stringify(custom_ice_servers))


static func sanitize_ice_servers(raw_list: Variant) -> Array:
	var out: Array = []
	if not (raw_list is Array):
		return out
	for item in (raw_list as Array):
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var urls_val: Variant = d.get("urls", null)
		var valid_urls: Array[String] = []
		if urls_val is String:
			var u: String = (urls_val as String).strip_edges()
			if u.begins_with("stun:") or u.begins_with("turn:") or u.begins_with("turns:"):
				valid_urls.append(u)
		elif urls_val is Array:
			for u_item in (urls_val as Array):
				var us: String = str(u_item).strip_edges()
				if us.begins_with("stun:") or us.begins_with("turn:") or us.begins_with("turns:"):
					valid_urls.append(us)
		if valid_urls.is_empty():
			continue
		var clean_entry: Dictionary = {"urls": valid_urls[0] if valid_urls.size() == 1 else valid_urls}
		var uname: String = str(d.get("username", "")).strip_edges()
		var cred: String = str(d.get("credential", "")).strip_edges()
		if uname != "":
			clean_entry["username"] = uname
		if cred != "":
			clean_entry["credential"] = cred
		out.append(clean_entry)
		if out.size() >= 8:
			break
	return out


func _rtc_start(is_host: bool) -> void:
	if not OS.has_feature("web"):
		return
	var win: Variant = JavaScriptBridge.get_interface("window")
	if win != null and win.octoRtc != null:
		win.octoRtc.start(is_host)


func _rtc_close() -> void:
	var was_open: bool = rtc_open
	rtc_open = false
	p2p_rtt_ms = 0
	_p2p_ping_accum = 0.0
	if OS.has_feature("web"):
		var win: Variant = JavaScriptBridge.get_interface("window")
		if win != null and win.octoRtc != null:
			win.octoRtc.close()
	if was_open:
		rtc_state_changed.emit(false)


func _rtc_handle_signal(raw: String) -> void:
	if not OS.has_feature("web"):
		return
	var win: Variant = JavaScriptBridge.get_interface("window")
	if win != null and win.octoRtc != null:
		win.octoRtc.handleSignal(raw)


func _poll_rtc() -> void:
	if not OS.has_feature("web"):
		return
	var win: Variant = JavaScriptBridge.get_interface("window")
	if win == null or win.octoRtc == null:
		return
	var sig_raw: String = str(win.octoRtc.drainSignals())
	if sig_raw != "" and is_connected_to_server():
		var sig_parsed: Variant = JSON.parse_string(sig_raw)
		if sig_parsed is Array:
			for s_item in (sig_parsed as Array):
				_ws.send_text(str(s_item))
	var now_open: bool = bool(win.octoRtc.isOpen())
	if now_open != rtc_open:
		rtc_open = now_open
		_p2p_ping_accum = 0.0
		if rtc_open:
			_send_p2p_ping()
		else:
			p2p_rtt_ms = 0
		rtc_state_changed.emit(rtc_open)
		ping_updated.emit(get_effective_rtt_ms())
	var pkt_raw: String = str(win.octoRtc.drainPackets())
	if pkt_raw != "":
		var pkt_parsed: Variant = JSON.parse_string(pkt_raw)
		if pkt_parsed is Array:
			for p_item in (pkt_parsed as Array):
				_handle_packet(str(p_item))


func _process(dt: float) -> void:
	if _ws_retry_pending:
		_ws_retry_timer -= dt
		if _ws_retry_timer <= 0.0:
			_ws_retry_pending = false
			_open_websocket(_last_connect_url)
		return

	if state == State.WAKING:
		_wake_timer -= dt
		if _wake_timer <= 0.0:
			_open_websocket(_last_connect_url)
		return

	if _ws == null:
		return

	_ws.poll()
	var ws_st: int = _ws.get_ready_state()
	if ws_st == WebSocketPeer.STATE_OPEN:
		if state == State.CONNECTING:
			_had_connected_once = true
			_ws_retry_pending = false
			_set_state(State.CONNECTED)
			_send_ping()
		while _ws.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _ws.get_packet()
			_handle_packet(pkt.get_string_from_utf8())
		_ping_accum += dt
		if _ping_accum >= PING_INTERVAL:
			_ping_accum = 0.0
			_send_ping()
		_poll_rtc()
		if rtc_open:
			_p2p_ping_accum += dt
			if _p2p_ping_accum >= P2P_PING_INTERVAL:
				_p2p_ping_accum = 0.0
				_send_p2p_ping()
	elif ws_st == WebSocketPeer.STATE_CLOSED:
		var is_local_url: bool = ("127.0.0.1" in _last_connect_url) or ("localhost" in _last_connect_url)
		if not _had_connected_once and not _ws_retry_pending and not is_local_url and _last_connect_url != "":
			_ws = null
			_ws_retry_pending = true
			_ws_retry_timer = 2.5
			_set_state(State.WAKING)
			return
		var was_in_room: bool = (state == State.IN_ROOM or state == State.MATCH_ACTIVE) and peer_connected
		_rtc_close()
		_ws = null
		room_code = ""
		local_slot = -1
		peer_connected = false
		in_quickmatch = false
		last_peer_sel.clear()
		last_error = "offline"
		_set_state(State.OFFLINE)
		if was_in_room:
			peer_left.emit()
		else:
			room_error.emit("offline")


func _send_json(obj: Dictionary) -> bool:
	if not is_connected_to_server():
		return false
	var txt: String = JSON.stringify(obj)
	return _ws.send_text(txt) == OK


func _send_realtime(obj: Dictionary) -> bool:
	if rtc_open and OS.has_feature("web"):
		var win: Variant = JavaScriptBridge.get_interface("window")
		if win != null and win.octoRtc != null:
			var txt: String = JSON.stringify(obj)
			if bool(win.octoRtc.send(txt)):
				return true
	return _send_json(obj)


func _send_ping() -> void:
	_send_json({"t": "ping", "ts": Time.get_ticks_msec()})


func _send_p2p_ping() -> void:
	_send_realtime({"t": "p2p_ping", "ts": Time.get_ticks_msec()})


func create_room() -> void:
	last_error = ""
	in_quickmatch = false
	_send_json({"t": "create"})


func join_room(code: String) -> void:
	last_error = ""
	in_quickmatch = false
	var clean: String = code.strip_edges().to_upper()
	if clean.length() != 4:
		last_error = "not_found"
		room_error.emit("not_found")
		return
	_send_json({"t": "join", "code": clean})


func join_quickmatch() -> void:
	last_error = ""
	_send_json({"t": "qm_join"})


func cancel_quickmatch() -> void:
	in_quickmatch = false
	_send_json({"t": "qm_cancel"})


func send_selection(fid: int, pal: int, stage_id: int, ready: bool) -> void:
	_send_json({
		"t": "sel",
		"fid": fid,
		"pal": pal,
		"stage": stage_id,
		"ready": ready,
	})


## Sanitizes and clamps a received or outgoing online match configuration dictionary.
static func sanitize_match_cfg(raw: Dictionary) -> Dictionary:
	var s_val: int = int(raw.get("seed", 1337)) & 0x7FFFFFFF
	if s_val == 0:
		s_val = 1337
	return {
		"seed": s_val,
		"p1_id": clampi(int(raw.get("p1_id", 0)), 0, 8),
		"p2_id": clampi(int(raw.get("p2_id", 1)), 0, 8),
		"p1_pal": clampi(int(raw.get("p1_pal", 0)), 0, 4),
		"p2_pal": clampi(int(raw.get("p2_pal", 0)), 0, 4),
		"stage_id": clampi(int(raw.get("stage_id", 0)), 0, 3),
		"rounds_to_win": clampi(int(raw.get("rounds_to_win", 2)), 1, 3),
		"match_length": clampi(int(raw.get("match_length", 1)), 0, 2),
		"delay": clampi(int(raw.get("delay", 3)), 1, 8),
	}


func send_match_start(cfg: Dictionary) -> void:
	reset_lockstep_buffers()
	match_cfg = sanitize_match_cfg(cfg)
	_set_state(State.MATCH_ACTIVE)
	_send_json({"t": "start", "cfg": match_cfg})
	match_start_received.emit(match_cfg)


func send_round_ready(round_num: int) -> void:
	_local_rr_round = round_num
	_send_json({"t": "rr", "r": round_num})
	_check_round_ready_both()


func _check_round_ready_both() -> void:
	if _local_rr_round >= 1 and _local_rr_round == _remote_rr_round:
		var r_ready: int = _local_rr_round
		_local_rr_round = -1
		_remote_rr_round = -1
		round_ready_both.emit(r_ready)


func send_rematch() -> void:
	_send_json({"t": "rematch"})


func send_back_to_select() -> void:
	reset_lockstep_buffers()
	last_peer_sel.clear()
	_send_json({"t": "back_select"})


## Computes recommended minimal input delay frames from effective RTT (P2P UDP vs full-RTT Relay).
func compute_recommended_delay() -> int:
	var eff: int = get_effective_rtt_ms()
	if rtc_open:
		if eff <= 45:
			return 1
		return 2 if eff <= 100 else 3
	if eff <= 95:
		return 2
	return 3 if eff <= 155 else 4


## Initializes rollback buffers for a new round and pre-seeds initial delay frames with neutral input.
func begin_round_lockstep(_round_num: int, delay_override: int = -1) -> void:
	match_tick = 0
	_local_buf.clear()
	_remote_buf.clear()
	_predicted_remote_buf.clear()
	_local_checksums.clear()
	_remote_checksums.clear()
	desync_count = 0
	pending_rollback_tick = -1
	last_rollback_frames = 0
	total_rollbacks = 0
	_frame_adv_accum = 0.0
	_skip_next_tick = false
	input_delay = delay_override if delay_override >= 1 else compute_recommended_delay()
	for i in range(input_delay):
		_local_buf[i] = 0
		_remote_buf[i] = 0
		_predicted_remote_buf[i] = 0
	last_confirmed_remote_tick = input_delay - 1
	remote_latest_tick = input_delay - 1


## Alias matching the rollback netcode naming.
func begin_round_rollback(round_num: int, delay_override: int = -1) -> void:
	begin_round_lockstep(round_num, delay_override)


func has_local_input_for_current_tick() -> bool:
	return _local_buf.has(match_tick + input_delay)


## Records local packed 18-bit input at tick + input_delay and transmits 5-frame redundancy + ack.
func submit_local_input(bits: int) -> void:
	var target_t: int = match_tick + input_delay
	_local_buf[target_t] = bits
	var b_arr: Array[int] = []
	for k in range(INPUT_REDUNDANCY):
		b_arr.append(int(_local_buf.get(target_t - k, 0)))
	_send_realtime({"t": "i", "f": target_t, "b": b_arr, "a": last_confirmed_remote_tick})


## Returns true if the local input is ready and remote drift is within MAX_ROLLBACK_FRAMES.
func can_step_tick() -> bool:
	if not _local_buf.has(match_tick):
		return false
	return (match_tick - last_confirmed_remote_tick) <= MAX_ROLLBACK_FRAMES


## Predicts remote held directional/block inputs while suppressing one-shot buttons (attacks/supers/dashes).
func predict_remote_input(tick: int) -> int:
	var src_tick: int = mini(tick, last_confirmed_remote_tick)
	while src_tick >= 0:
		if _remote_buf.has(src_tick):
			return int(_remote_buf[src_tick]) & HOLD_MASK
		src_tick -= 1
	return 0


## Returns P1/P2 packed inputs for any tick (used by both live advance and rollback resimulation).
func get_inputs_for_tick(tick: int) -> Dictionary:
	var l_bits: int = int(_local_buf.get(tick, 0))
	var is_pred: bool = not _remote_buf.has(tick)
	var r_bits: int = predict_remote_input(tick) if is_pred else int(_remote_buf[tick])
	_predicted_remote_buf[tick] = r_bits
	var p1_bits: int = l_bits if local_slot == 0 else r_bits
	var p2_bits: int = r_bits if local_slot == 0 else l_bits
	return {"tick": tick, "p1": p1_bits, "p2": p2_bits, "predicted": is_pred}


## Consumes the local/predicted/confirmed P1/P2 inputs for match_tick and advances match_tick by 1.
func pop_tick_inputs() -> Dictionary:
	var cur: int = match_tick
	var res: Dictionary = get_inputs_for_tick(cur)
	var prune_below: int = last_confirmed_remote_tick - (MAX_ROLLBACK_FRAMES + 4)
	if prune_below >= 0:
		for key in _local_buf.keys():
			if int(key) < prune_below:
				_local_buf.erase(key)
		for key in _remote_buf.keys():
			if int(key) < prune_below:
				_remote_buf.erase(key)
		for key in _predicted_remote_buf.keys():
			if int(key) < prune_below:
				_predicted_remote_buf.erase(key)
	match_tick += 1
	return res


## Returns and clears the frame-advantage clock-sync skip flag.
func consume_sync_skip() -> bool:
	if _skip_next_tick:
		_skip_next_tick = false
		return true
	return false


## Clears the pending rollback marker after OnlineBattleSync completes resimulation.
func clear_pending_rollback(frames_rolled: int) -> void:
	pending_rollback_tick = -1
	last_rollback_frames = frames_rolled
	total_rollbacks += 1


func send_checksum(tick: int, h: int) -> void:
	_local_checksums[tick] = h
	_send_json({"t": "cs", "f": tick, "h": h})
	_compare_checksum(tick)


func _compare_checksum(tick: int) -> void:
	if _local_checksums.has(tick) and _remote_checksums.has(tick):
		var lh: int = int(_local_checksums[tick])
		var rh: int = int(_remote_checksums[tick])
		_local_checksums.erase(tick)
		_remote_checksums.erase(tick)
		if lh != rh:
			desync_count += 1
			desync_detected.emit(tick)


func _handle_packet(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	var t: String = str(msg.get("t", ""))
	match t:
		"pong":
			var ts: int = int(msg.get("ts", 0))
			if ts > 0:
				var sample: int = maxi(0, Time.get_ticks_msec() - ts)
				rtt_ms = sample if rtt_ms <= 0 else int(roundf(lerpf(float(rtt_ms), float(sample), 0.35)))
				ping_updated.emit(get_effective_rtt_ms())
		"p2p_ping":
			_send_realtime({"t": "p2p_pong", "ts": int(msg.get("ts", 0))})
		"p2p_pong":
			var pts: int = int(msg.get("ts", 0))
			if pts > 0:
				var psample: int = maxi(0, Time.get_ticks_msec() - pts)
				p2p_rtt_ms = psample if p2p_rtt_ms <= 0 else int(roundf(lerpf(float(p2p_rtt_ms), float(psample), 0.35)))
				ping_updated.emit(get_effective_rtt_ms())
		"rtc_offer", "rtc_answer", "rtc_ice":
			_rtc_handle_signal(raw)
		"ice_config":
			if msg.has("iceServers") and msg["iceServers"] is Array:
				_rtc_set_ice_servers(msg["iceServers"] as Array)
		"qm_queued":
			in_quickmatch = true
			quickmatch_queued.emit(int(msg.get("waiting", 1)))
		"qm_cancelled":
			in_quickmatch = false
			quickmatch_cancelled.emit()
		"qm_matched":
			in_quickmatch = false
			room_code = str(msg.get("code", "")).to_upper()
			local_slot = int(msg.get("slot", 0))
			peer_connected = true
			last_peer_sel.clear()
			_set_state(State.IN_ROOM)
			_rtc_start(local_slot == 0)
			quickmatch_matched.emit(room_code, local_slot)
		"created":
			in_quickmatch = false
			room_code = str(msg.get("code", "")).to_upper()
			local_slot = int(msg.get("slot", 0))
			peer_connected = false
			last_peer_sel.clear()
			_set_state(State.IN_ROOM)
			room_created.emit(room_code)
		"joined":
			in_quickmatch = false
			room_code = str(msg.get("code", "")).to_upper()
			local_slot = int(msg.get("slot", 1))
			peer_connected = true
			last_peer_sel.clear()
			_set_state(State.IN_ROOM)
			_rtc_start(false)
			room_joined.emit(room_code, local_slot)
		"peer_joined":
			peer_connected = true
			last_peer_sel.clear()
			_rtc_start(true)
			peer_joined.emit()
		"peer_left":
			_rtc_close()
			peer_connected = false
			last_peer_sel.clear()
			peer_left.emit()
		"error":
			last_error = str(msg.get("reason", "offline"))
			room_error.emit(last_error)
		"sel":
			last_peer_sel = msg.duplicate(true)
			peer_selection_updated.emit(msg)
		"start":
			if msg.has("cfg") and msg["cfg"] is Dictionary:
				reset_lockstep_buffers()
				match_cfg = sanitize_match_cfg(msg["cfg"] as Dictionary)
				_set_state(State.MATCH_ACTIVE)
				match_start_received.emit(match_cfg)
		"rr":
			_remote_rr_round = int(msg.get("r", -1))
			_check_round_ready_both()
		"i":
			var rf: int = int(msg.get("f", -1))
			var arr: Variant = msg.get("b", [])
			var peer_ack: int = int(msg.get("a", -1))
			if rf > remote_latest_tick:
				remote_latest_tick = rf
			if arr is Array:
				var b_arr: Array = arr
				for k in range(b_arr.size()):
					var f_idx: int = rf - k
					if f_idx >= 0 and not _remote_buf.has(f_idx):
						var confirmed_bits: int = int(b_arr[k])
						_remote_buf[f_idx] = confirmed_bits
						if f_idx < match_tick and _predicted_remote_buf.has(f_idx):
							if int(_predicted_remote_buf[f_idx]) != confirmed_bits:
								pending_rollback_tick = f_idx if pending_rollback_tick < 0 else mini(pending_rollback_tick, f_idx)
				while _remote_buf.has(last_confirmed_remote_tick + 1):
					last_confirmed_remote_tick += 1
				if peer_ack >= 0:
					var local_adv: int = match_tick - (last_confirmed_remote_tick + 1)
					var remote_adv: int = (rf - input_delay) - peer_ack
					var sync_diff: float = float(local_adv - remote_adv) * 0.5
					_frame_adv_accum = lerpf(_frame_adv_accum, sync_diff, 0.15)
					if _frame_adv_accum >= 1.5:
						_skip_next_tick = true
						_frame_adv_accum -= 1.0
		"cs":
			var c_tick: int = int(msg.get("f", -1))
			var c_hash: int = int(msg.get("h", 0))
			if c_tick >= 0:
				_remote_checksums[c_tick] = c_hash
				_compare_checksum(c_tick)
		"rematch":
			rematch_requested_by_peer.emit()
		"back_select":
			reset_lockstep_buffers()
			last_peer_sel.clear()
			back_to_select_by_peer.emit()


## Extracts up to 4 uppercase ASCII alphanumeric room-code characters from a raw code or full invite URL.
static func extract_room_code(raw: String) -> String:
	var src: String = raw.strip_edges()
	var low: String = src.to_lower()
	var r_idx: int = low.find("room=")
	if r_idx >= 0:
		src = src.substr(r_idx + 5)
		var cut_end: int = src.length()
		for sep in ["&", "#", " ", "\t", "\n", "\r", "/"]:
			var s_pos: int = src.find(sep)
			if s_pos >= 0 and s_pos < cut_end:
				cut_end = s_pos
		src = src.substr(0, cut_end)
	src = src.to_upper()
	var out: String = ""
	for i in range(src.length()):
		var ch: int = src.unicode_at(i)
		var is_digit: bool = (ch >= 48 and ch <= 57)
		var is_upper: bool = (ch >= 65 and ch <= 90)
		if is_digit or is_upper:
			out += src.substr(i, 1)
			if out.length() >= 4:
				break
	return out


## Reads the ?room=XXXX query parameter when running in a web browser and clears it from history.
func get_web_room_param() -> String:
	if not OS.has_feature("web"):
		return ""
	var raw: String = str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''"))
	var clean: String = extract_room_code(raw)
	if clean.length() == 4:
		JavaScriptBridge.eval("window.octoClearRoomParam && window.octoClearRoomParam()")
		return clean
	return ""


## Reads an optional ?server=wss://... override query parameter when running in a web browser,
## restricted to localhost development endpoints and *.onrender.com relay hosts.
func get_web_server_param() -> String:
	if not OS.has_feature("web"):
		return ""
	var raw: String = str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('server') || ''")).strip_edges()
	if raw == "":
		return ""
	var low: String = raw.to_lower()
	if low.begins_with("ws://127.0.0.1") or low.begins_with("ws://localhost"):
		return raw
	if low.begins_with("wss://"):
		var after_scheme: String = low.substr(6)
		var host_part: String = after_scheme.split("/")[0].split(":")[0]
		if host_part.ends_with(".onrender.com") and not ("@" in host_part):
			return raw
	return ""


## Builds a shareable invite link containing ?room=CODE.
func build_invite_url(code: String) -> String:
	var clean: String = code.strip_edges().to_upper()
	if OS.has_feature("web"):
		var base: String = str(JavaScriptBridge.eval("window.location.origin + window.location.pathname"))
		if base != "" and base != "null":
			return "%s?room=%s" % [base, clean]
	return "https://torvexen.github.io/octo-battle/?room=%s" % clean


## Copies the shareable invite URL to clipboard using the Web helper with execCommand fallback.
func copy_invite_link(code: String) -> bool:
	var url: String = build_invite_url(code)
	DisplayServer.clipboard_set(url)
	if OS.has_feature("web"):
		var win: Variant = JavaScriptBridge.get_interface("window")
		if win != null and win.octoCopyText != null:
			win.octoCopyText(url)
			return true
		var nav: Variant = JavaScriptBridge.get_interface("navigator")
		if nav != null and nav.clipboard != null:
			nav.clipboard.writeText(url)
	return true


## Returns true on mobile web browsers that expose the native Web Share API.
func can_web_share() -> bool:
	if not OS.has_feature("web"):
		return false
	var win: Variant = JavaScriptBridge.get_interface("window")
	if win != null and win.octoCanShare != null:
		return bool(win.octoCanShare())
	return false


## Opens the native mobile share sheet for an invite link, falling back to clipboard copy on desktop.
func share_invite_link(code: String) -> void:
	var url: String = build_invite_url(code)
	if OS.has_feature("web"):
		var win: Variant = JavaScriptBridge.get_interface("window")
		if win != null and win.octoShareInvite != null:
			win.octoShareInvite(GameState.t("online_title"), code.strip_edges().to_upper(), url)
			return
	copy_invite_link(code)
