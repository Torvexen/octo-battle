class_name ReplaySystem
extends RefCounted

## Deterministic 60Hz input bitmask recorder and player stored locally at user://octo_replay.dat.
##
## Replay binary payload dictionary schema:
##   version   (int)              - Serialization format version (REPLAY_VERSION)
##   seed      (int)              - Deterministic RNG seed shared across playback
##   stage_id  (int)              - Initial GameState.StageId
##   p1_id     (int), p2_id (int) - Fighter roster IDs
##   p1_pal    (int), p2_pal (int)- Fighter palette indices
##   is_boss   (bool)             - True if opponent is Boss Abyssos
##   winner_p1 (bool)             - Recorded match winner flag for summary previews
##   frames_p1 (PackedInt32Array) - Per-tick 17-bit packed input bitmasks for Player 1
##   frames_p2 (PackedInt32Array) - Per-tick 17-bit packed input bitmasks for Player 2

const REPLAY_PATH: String = "user://octo_replay.dat"
const REPLAY_VERSION: int = 1
const MAX_REPLAY_FRAMES: int = 60 * 60 * 6 # 6 minutes max cap per match

# 18-bit packed input bitmask layout (bits 0..17 fit cleanly inside signed 32-bit ints)

const BIT_LEFT: int       = 1 << 0
const BIT_RIGHT: int      = 1 << 1
const BIT_DOWN: int       = 1 << 2
const BIT_UP_JUST: int    = 1 << 3
const BIT_UP_HELD: int    = 1 << 4
const BIT_LIGHT: int      = 1 << 5
const BIT_HEAVY: int      = 1 << 6
const BIT_GRAPPLE: int    = 1 << 7
const BIT_SPECIAL: int    = 1 << 8
const BIT_SUPER: int      = 1 << 9
const BIT_BLOCK: int      = 1 << 10
const BIT_DASH: int       = 1 << 11
const BIT_BURST: int      = 1 << 12
const BIT_INK_ACT: int    = 1 << 13
const BIT_TAUNT: int      = 1 << 14
const BIT_TAP_LEFT: int   = 1 << 15
const BIT_TAP_RIGHT: int  = 1 << 16
const BIT_STANCE: int     = 1 << 17
const BIT_SPECIAL_HELD: int = 1 << 18


## Encodes a single-tick fighter input dictionary into a compact 19-bit integer mask.
static func pack_input(inp: Dictionary) -> int:
	var bits: int = 0
	var mx: float = float(inp.get("move_x", 0.0))
	if mx < -0.2:
		bits |= BIT_LEFT
	elif mx > 0.2:
		bits |= BIT_RIGHT
	if bool(inp.get("down", false)):
		bits |= BIT_DOWN
	if bool(inp.get("up_just", false)):
		bits |= BIT_UP_JUST
	if bool(inp.get("up_held", false)):
		bits |= BIT_UP_HELD
	if bool(inp.get("light_just", false)):
		bits |= BIT_LIGHT
	if bool(inp.get("heavy_just", false)):
		bits |= BIT_HEAVY
	if bool(inp.get("grapple_just", false)):
		bits |= BIT_GRAPPLE
	if bool(inp.get("special_just", false)):
		bits |= BIT_SPECIAL
	if bool(inp.get("super_just", false)):
		bits |= BIT_SUPER
	if bool(inp.get("block_held", false)):
		bits |= BIT_BLOCK
	if bool(inp.get("dash_just", false)):
		bits |= BIT_DASH
	if bool(inp.get("burst_just", false)):
		bits |= BIT_BURST
	if bool(inp.get("ink_act_just", false)):
		bits |= BIT_INK_ACT
	if bool(inp.get("taunt_just", false)):
		bits |= BIT_TAUNT
	if bool(inp.get("stance_just", false)):
		bits |= BIT_STANCE
	if bool(inp.get("special_held", false)):
		bits |= BIT_SPECIAL_HELD
	var tap: int = int(inp.get("tap_dir", 0))
	if tap < 0:
		bits |= BIT_TAP_LEFT
	elif tap > 0:
		bits |= BIT_TAP_RIGHT
	return bits


## Decodes a 17-bit integer mask back into the full fighter tick input dictionary.
static func unpack_input(bits: int) -> Dictionary:
	var mx: float = (-1.0 if (bits & BIT_LEFT) != 0 else 0.0) + (1.0 if (bits & BIT_RIGHT) != 0 else 0.0)
	var tap: int = -1 if (bits & BIT_TAP_LEFT) != 0 else (1 if (bits & BIT_TAP_RIGHT) != 0 else 0)
	return {
		"move_x": mx,
		"down": (bits & BIT_DOWN) != 0,
		"up_just": (bits & BIT_UP_JUST) != 0,
		"up_held": (bits & BIT_UP_HELD) != 0,
		"light_just": (bits & BIT_LIGHT) != 0,
		"heavy_just": (bits & BIT_HEAVY) != 0,
		"grapple_just": (bits & BIT_GRAPPLE) != 0,
		"special_just": (bits & BIT_SPECIAL) != 0,
		"super_just": (bits & BIT_SUPER) != 0,
		"block_held": (bits & BIT_BLOCK) != 0,
		"dash_just": (bits & BIT_DASH) != 0,
		"burst_just": (bits & BIT_BURST) != 0,
		"ink_act_just": (bits & BIT_INK_ACT) != 0,
		"taunt_just": (bits & BIT_TAUNT) != 0,
		"stance_just": (bits & BIT_STANCE) != 0,
		"special_held": (bits & BIT_SPECIAL_HELD) != 0,
		"tap_dir": tap,
	}


## Writes a stamped replay payload dictionary to local binary storage; returns true on success.
static func save_replay(replay_data: Dictionary, path: String = REPLAY_PATH) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var payload: Dictionary = replay_data.duplicate(true)
	payload["version"] = REPLAY_VERSION
	f.store_var(payload, false)
	f.close()
	return true


## Reads and validates a stored replay payload from disk, returning an empty Dictionary if missing or incompatible.
static func load_replay(path: String = REPLAY_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw: Variant = f.get_var(false)
	f.close()
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	if int(d.get("version", 0)) != REPLAY_VERSION:
		return {}
	if not (d.get("frames_p1", null) is PackedInt32Array) or not (d.get("frames_p2", null) is PackedInt32Array):
		return {}
	var f1: PackedInt32Array = d["frames_p1"]
	var f2: PackedInt32Array = d["frames_p2"]
	if f1.size() > MAX_REPLAY_FRAMES or f2.size() > MAX_REPLAY_FRAMES:
		return {}
	d["p1_id"] = clampi(int(d.get("p1_id", 0)), 0, 8)
	d["p2_id"] = clampi(int(d.get("p2_id", 1)), 0, 8)
	d["p1_pal"] = clampi(int(d.get("p1_pal", 0)), 0, 4)
	d["p2_pal"] = clampi(int(d.get("p2_pal", 0)), 0, 4)
	d["stage_id"] = clampi(int(d.get("stage_id", 0)), 0, 4)
	d["rounds_to_win"] = clampi(int(d.get("rounds_to_win", 2)), 1, 3)
	return d


## Returns true if a valid replay with more than 10 recorded ticks exists at path.
static func has_replay(path: String = REPLAY_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var d: Dictionary = load_replay(path)
	if d.is_empty():
		return false
	var f1: PackedInt32Array = d.get("frames_p1", PackedInt32Array())
	return f1.size() > 10


## Extracts lightweight match metadata (fighter IDs, boss flag, winner, frame count) for UI summaries.
static func get_replay_summary(path: String = REPLAY_PATH) -> Dictionary:
	var d: Dictionary = load_replay(path)
	if d.is_empty():
		return {}
	var f1: PackedInt32Array = d.get("frames_p1", PackedInt32Array())
	return {
		"p1_id": int(d.get("p1_id", 0)),
		"p2_id": int(d.get("p2_id", 1)),
		"is_boss": bool(d.get("is_boss", false)),
		"winner_p1": bool(d.get("winner_p1", true)),
		"frames": f1.size(),
	}
