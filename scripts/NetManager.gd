extends Node
## Lightweight WebSocket room relay client and Adaptive Input-Delay Lockstep coordinator
## for 1v1 online play across Web, desktop, and mobile devices.

const DEFAULT_SERVER_URL: String = "wss://octo-battle-relay.onrender.com"
const CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PING_INTERVAL: float = 1.2
const WAKE_TIMEOUT: float = 45.0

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

var server_url: String = DEFAULT_SERVER_URL
var state: int = State.OFFLINE
var room_code: String = ""
var local_slot: int = -1
var peer_connected: bool = false
var rtt_ms: int = 0
var match_cfg: Dictionary = {}
var match_tick: int = 0
var input_delay: int = 3
var last_error: String = ""
var desync_count: int = 0
var last_peer_sel: Dictionary = {}

var _ws: WebSocketPeer = null
var _http_wake: HTTPRequest = null
var _wake_timer: float = 0.0
var _ws_retry_pending: bool = false
var _ws_retry_timer: float = 0.0
var _had_connected_once: bool = false
var _ping_accum: float = 0.0
var _local_buf: Dictionary = {}
var _remote_buf: Dictionary = {}
var _local_checksums: Dictionary = {}
var _remote_checksums: Dictionary = {}
var _local_rr_round: int = -1
var _remote_rr_round: int = -1
var _last_connect_url: String = ""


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


## Closes any active WebSocket session and clears room and lockstep buffers.
func disconnect_session() -> void:
	if _http_wake != null:
		_http_wake.cancel_request()
	_cleanup_socket()
	room_code = ""
	local_slot = -1
	peer_connected = false
	rtt_ms = 0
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
	_local_buf.clear()
	_remote_buf.clear()
	_local_checksums.clear()
	_remote_checksums.clear()
	_local_rr_round = -1
	_remote_rr_round = -1
	desync_count = 0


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
	elif ws_st == WebSocketPeer.STATE_CLOSED:
		var is_local_url: bool = ("127.0.0.1" in _last_connect_url) or ("localhost" in _last_connect_url)
		if not _had_connected_once and not _ws_retry_pending and not is_local_url and _last_connect_url != "":
			_ws = null
			_ws_retry_pending = true
			_ws_retry_timer = 2.5
			_set_state(State.WAKING)
			return
		var was_in_room: bool = (state == State.IN_ROOM or state == State.MATCH_ACTIVE) and peer_connected
		_ws = null
		room_code = ""
		local_slot = -1
		peer_connected = false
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


func _send_ping() -> void:
	_send_json({"t": "ping", "ts": Time.get_ticks_msec()})


func create_room() -> void:
	last_error = ""
	_send_json({"t": "create"})


func join_room(code: String) -> void:
	last_error = ""
	var clean: String = code.strip_edges().to_upper()
	if clean.length() != 4:
		last_error = "not_found"
		room_error.emit("not_found")
		return
	_send_json({"t": "join", "code": clean})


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
		"p1_id": clampi(int(raw.get("p1_id", 0)), 0, 7),
		"p2_id": clampi(int(raw.get("p2_id", 1)), 0, 7),
		"p1_pal": clampi(int(raw.get("p1_pal", 0)), 0, 2),
		"p2_pal": clampi(int(raw.get("p2_pal", 0)), 0, 2),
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


## Computes recommended input delay frames from smoothed round-trip latency.
func compute_recommended_delay() -> int:
	if rtt_ms <= 25:
		return 2
	return clampi(int(ceilf((float(rtt_ms) * 0.5) / 16.67)) + 1, 2, 6)


## Initializes lockstep buffers for a new round and pre-seeds initial delay frames with neutral input.
func begin_round_lockstep(_round_num: int, delay_override: int = -1) -> void:
	match_tick = 0
	_local_buf.clear()
	_remote_buf.clear()
	_local_checksums.clear()
	_remote_checksums.clear()
	desync_count = 0
	input_delay = delay_override if delay_override >= 1 else compute_recommended_delay()
	for i in range(input_delay):
		_local_buf[i] = 0
		_remote_buf[i] = 0


func has_local_input_for_current_tick() -> bool:
	return _local_buf.has(match_tick + input_delay)


## Records local packed 17-bit input at tick + input_delay and transmits 3-frame redundancy.
func submit_local_input(bits: int) -> void:
	var target_t: int = match_tick + input_delay
	_local_buf[target_t] = bits
	var prev1: int = int(_local_buf.get(target_t - 1, 0))
	var prev2: int = int(_local_buf.get(target_t - 2, 0))
	_send_json({"t": "i", "f": target_t, "b": [bits, prev1, prev2]})


func can_step_tick() -> bool:
	return _local_buf.has(match_tick) and _remote_buf.has(match_tick)


## Consumes the synchronized P1/P2 packed inputs for match_tick and advances match_tick by 1.
func pop_tick_inputs() -> Dictionary:
	var cur: int = match_tick
	var l_bits: int = int(_local_buf.get(cur, 0))
	var r_bits: int = int(_remote_buf.get(cur, 0))
	var p1_bits: int = l_bits if local_slot == 0 else r_bits
	var p2_bits: int = r_bits if local_slot == 0 else l_bits
	var prune_below: int = cur - 12
	if prune_below >= 0:
		_local_buf.erase(prune_below)
		_remote_buf.erase(prune_below)
	match_tick += 1
	return {"tick": cur, "p1": p1_bits, "p2": p2_bits}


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
				ping_updated.emit(rtt_ms)
		"created":
			room_code = str(msg.get("code", "")).to_upper()
			local_slot = int(msg.get("slot", 0))
			peer_connected = false
			last_peer_sel.clear()
			_set_state(State.IN_ROOM)
			room_created.emit(room_code)
		"joined":
			room_code = str(msg.get("code", "")).to_upper()
			local_slot = int(msg.get("slot", 1))
			peer_connected = true
			last_peer_sel.clear()
			_set_state(State.IN_ROOM)
			room_joined.emit(room_code, local_slot)
		"peer_joined":
			peer_connected = true
			last_peer_sel.clear()
			peer_joined.emit()
		"peer_left":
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
			if arr is Array:
				var b_arr: Array = arr
				for k in range(b_arr.size()):
					var f_idx: int = rf - k
					if f_idx >= match_tick and not _remote_buf.has(f_idx):
						_remote_buf[f_idx] = int(b_arr[k])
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
