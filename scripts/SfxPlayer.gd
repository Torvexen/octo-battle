extends Node
## Studio-grade procedural SFX + adaptive stereo multi-layer soundtrack engine.
## Supports Web Audio gesture unlocking, LRU BGM stream eviction on WebGL, dual-deck crossfades
## (Desktop) or single-track climax switching (Web), voice announcer playback with BGM ducking, and rumble.

const SAMPLE_RATE: int = 44100
const BASE_BGM_DB: float = -9.5
const BGM_TRACKS: Dictionary = {
	"menu": {"base": "res://assets/music/menu_title.wav", "intense": ""},
	"menu_title": {"base": "res://assets/music/menu_title.wav", "intense": ""},
	"menu_select": {"base": "res://assets/music/menu_select.wav", "intense": ""},
	"stage_0": {"base": "res://assets/music/stage_0_base.wav", "intense": "res://assets/music/stage_0_intense.wav"},
	"stage_1": {"base": "res://assets/music/stage_1_base.wav", "intense": "res://assets/music/stage_1_intense.wav"},
	"stage_2": {"base": "res://assets/music/stage_2_base.wav", "intense": "res://assets/music/stage_2_intense.wav"},
	"boss": {"base": "res://assets/music/boss_base.wav", "intense": "res://assets/music/boss_intense.wav"},
	"arcade_map": {"base": "res://assets/music/arcade_map.wav", "intense": ""},
	"arcade_rival": {"base": "res://assets/music/arcade_rival_base.wav", "intense": "res://assets/music/arcade_rival_intense.wav"},
	"arcade_ending": {"base": "res://assets/music/arcade_ending.wav", "intense": ""},
	"victory": {"base": "res://assets/music/victory.wav", "intense": ""},
}

const WEB_BGM_CACHE_MAX: int = 3
const ANNOUNCER_CLIPS: Dictionary = {
	"round_1": "res://assets/sfx/ann_round_1.wav",
	"round_2": "res://assets/sfx/ann_round_2.wav",
	"final_round": "res://assets/sfx/ann_final_round.wav",
	"fight": "res://assets/sfx/ann_fight.wav",
	"ko": "res://assets/sfx/ann_ko.wav",
	"wall_break": "res://assets/sfx/ann_wall_break.wav",
	"super": "res://assets/sfx/ann_super.wav",
	"victory": "res://assets/sfx/ann_victory.wav",
}

var _streams: Dictionary = {}
var _bgm_streams: Dictionary = {}
var _bgm_lru: Array[String] = []
var _announcer_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _announcer_player: AudioStreamPlayer = null

var bgm_player: AudioStreamPlayer
var bgm_intense_player: AudioStreamPlayer
var _fade_base_player: AudioStreamPlayer
var _fade_intense_player: AudioStreamPlayer
var _music_bus_name: StringName = &"Master"
var _music_lpf: AudioEffectLowPassFilter = null

var _current_bgm: String = ""
var _climax_active: bool = false
var _intensity_target: float = 0.0
var _intensity_current: float = 0.0
var _muffled_target: bool = false
var _xfade_t: float = 1.0
var _fade_old_intensity: float = 0.0
var _duck_timer: float = 0.0
var _web_intense_active: bool = false
var _web_switch_cd: float = 0.0
var _web_audio_unlocked: bool = false
var _is_web: bool = false
var _cached_joypads: Array[int] = []


## Detects the first pointer/key/gamepad press on Web to unlock browser audio before playing BGM/SFX.
func _input(event: InputEvent) -> void:
	if _web_audio_unlocked or not _is_web:
		return
	var is_press: bool = false
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		is_press = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		is_press = true
	elif event is InputEventKey and (event as InputEventKey).pressed:
		is_press = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		is_press = true
	if is_press:
		_unlock_web_audio()


func _unlock_web_audio() -> void:
	if _web_audio_unlocked:
		return
	_web_audio_unlocked = true
	call_deferred("_start_web_bgm_after_unlock")


func _start_web_bgm_after_unlock() -> void:
	if GameState.music_enabled and _current_bgm != "":
		var track_to_play: String = _current_bgm
		_current_bgm = ""
		play_bgm(track_to_play)


func _ensure_music_bus() -> void:
	# Single-threaded Godot 4 Web exports can go silent when using extra AudioBuses or AudioEffectLowPassFilter.
	if _is_web:
		_music_bus_name = &"Master"
		_music_lpf = null
		return
	var idx: int = AudioServer.get_bus_index("Music")
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, &"Master")
	_music_bus_name = &"Music"
	for e_i in range(AudioServer.get_bus_effect_count(idx)):
		var eff: AudioEffect = AudioServer.get_bus_effect(idx, e_i)
		if eff is AudioEffectLowPassFilter:
			_music_lpf = eff as AudioEffectLowPassFilter
			break
	if _music_lpf == null:
		_music_lpf = AudioEffectLowPassFilter.new()
		_music_lpf.cutoff_hz = 20500.0
		_music_lpf.resonance = 0.52
		AudioServer.add_bus_effect(idx, _music_lpf, 0)


func _make_music_player(node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = _music_bus_name
	if _is_web:
		# Hardware browser WebAudio Sample prevents battle-frame CPU dips from stuttering BGM.
		p.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	p.volume_db = -80.0
	add_child(p)
	return p


func _ready() -> void:
	_is_web = OS.has_feature("web")
	_ensure_music_bus()
	_cached_joypads = Input.get_connected_joypads()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for i in range(16):
		var p := AudioStreamPlayer.new()
		if _is_web:
			# Hardware browser WebAudio Sample keeps SFX off the single-threaded WASM mixer.
			p.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)
	bgm_player = _make_music_player("BgmBase")
	bgm_intense_player = _make_music_player("BgmIntense")
	_fade_base_player = _make_music_player("BgmFadeBase")
	_fade_intense_player = _make_music_player("BgmFadeIntense")
	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.name = "Announcer"
	_announcer_player.bus = &"Master"
	if _is_web:
		_announcer_player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	_announcer_player.volume_db = -2.0
	add_child(_announcer_player)
	_generate_all_sfx()


func _exit_tree() -> void:
	stop_bgm()
	if _announcer_player != null:
		_announcer_player.stop()
		_announcer_player.stream = null
	for p in _players:
		if p != null:
			p.stop()
			p.stream = null
	for bp in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
		if bp != null:
			bp.stream = null
	_bgm_streams.clear()
	_bgm_lru.clear()
	_announcer_streams.clear()
	_streams.clear()
	_music_lpf = null


func _process(dt: float) -> void:
	if _duck_timer > 0.0:
		_duck_timer = maxf(0.0, _duck_timer - dt)

	# Smooth live underwater low-pass sweep for pause screens & dossier/guide modals
	if _music_lpf != null:
		var target_hz: float = 720.0 if _muffled_target else 20500.0
		var log_cur: float = log(maxf(_music_lpf.cutoff_hz, 80.0))
		var log_tgt: float = log(target_hz)
		_music_lpf.cutoff_hz = exp(lerpf(log_cur, log_tgt, clampf(dt * 7.5, 0.0, 1.0)))

	if not GameState.music_enabled or _current_bgm == "":
		return

	var eff_target: float = 1.0 if _climax_active else _intensity_target
	var rate: float = (dt * 2.2) if eff_target >= _intensity_current else (dt * 0.9)
	_intensity_current = move_toward(_intensity_current, eff_target, rate)

	if _web_switch_cd > 0.0:
		_web_switch_cd = maxf(0.0, _web_switch_cd - dt)
	if _is_web and _web_switch_cd <= 0.0 and bgm_player != null and bgm_player.playing:
		var info: Dictionary = BGM_TRACKS.get(_current_bgm, {})
		var int_path: String = str(info.get("intense", ""))
		if int_path != "":
			var want_intense: bool = _web_intense_active
			if not _web_intense_active and eff_target >= 0.78:
				want_intense = true
			elif _web_intense_active and eff_target <= 0.25:
				want_intense = false
			if want_intense != _web_intense_active:
				var next_path: String = int_path if want_intense else str(info.get("base", ""))
				var next_st: AudioStream = _load_bgm_stream(next_path)
				if next_st != null:
					var pos_s: float = bgm_player.get_playback_position()
					var len_s: float = maxf(next_st.get_length(), 0.1)
					var seek_s: float = fmod(maxf(0.0, pos_s), len_s)
					bgm_player.stop()
					bgm_player.stream = next_st
					bgm_player.play(seek_s)
					_web_intense_active = want_intense
					_web_switch_cd = 2.5

	if _xfade_t < 1.0:
		_xfade_t = minf(1.0, _xfade_t + dt / 0.45)

	var duck_gain: float = 0.44 if _duck_timer > 0.0 else 1.0
	var muffle_db: float = -6.5 if (_is_web and _muffled_target) else 0.0
	var in_fade_gain: float = sin(_xfade_t * PI * 0.5)
	var out_fade_gain: float = cos(_xfade_t * PI * 0.5)

	if bgm_player != null and bgm_player.playing:
		var base_trim_db: float = 0.0 if _is_web else (-1.8 * _intensity_current)
		var gain: float = maxf(in_fade_gain * duck_gain, 0.0005)
		var target_db: float = BASE_BGM_DB + muffle_db + base_trim_db + linear_to_db(gain)
		if (not _is_web) or absf(target_db - bgm_player.volume_db) >= 0.4:
			bgm_player.volume_db = target_db

	if bgm_intense_player != null and bgm_intense_player.playing:
		var int_gain: float = maxf(_intensity_current * 0.95 * in_fade_gain * duck_gain, 0.0005)
		bgm_intense_player.volume_db = BASE_BGM_DB + muffle_db + linear_to_db(int_gain)

	if _fade_base_player != null and _fade_base_player.playing:
		if _xfade_t >= 1.0:
			_fade_base_player.stop()
		else:
			var ob_gain: float = maxf(out_fade_gain * duck_gain, 0.0005)
			_fade_base_player.volume_db = BASE_BGM_DB + muffle_db - 1.8 * _fade_old_intensity + linear_to_db(ob_gain)

	if _fade_intense_player != null and _fade_intense_player.playing:
		if _xfade_t >= 1.0:
			_fade_intense_player.stop()
		else:
			var oi_gain: float = maxf(_fade_old_intensity * 0.95 * out_fade_gain * duck_gain, 0.0005)
			_fade_intense_player.volume_db = BASE_BGM_DB + muffle_db + linear_to_db(oi_gain)


## Loads a BGM stream with an LRU eviction cap (WEB_BGM_CACHE_MAX) on Web builds to conserve Safari RAM.
func _load_bgm_stream(res_path: String) -> AudioStream:
	if res_path == "":
		return null
	if _bgm_streams.has(res_path):
		_bgm_lru.erase(res_path)
		_bgm_lru.append(res_path)
		return _bgm_streams[res_path]
	if not ResourceLoader.exists(res_path):
		return null
	var st: AudioStream = load(res_path) as AudioStream
	if st != null:
		_bgm_streams[res_path] = st
		_bgm_lru.erase(res_path)
		_bgm_lru.append(res_path)
		if _is_web:
			while _bgm_streams.size() > WEB_BGM_CACHE_MAX and _bgm_lru.size() > 1:
				var evicted: bool = false
				for i in range(_bgm_lru.size()):
					var cand: String = _bgm_lru[i]
					var cand_st: AudioStream = _bgm_streams.get(cand, null)
					if bgm_player != null and bgm_player.stream == cand_st:
						continue
					_bgm_lru.remove_at(i)
					_bgm_streams.erase(cand)
					evicted = true
					break
				if not evicted:
					break
	return st


## Starts or crossfades to a named soundtrack cue from BGM_TRACKS, honoring Web unlock and mute state.
func play_bgm(track_name: String) -> void:
	var canonical: String = "menu_title" if track_name == "menu" else track_name
	if _current_bgm == canonical and bgm_player != null and bgm_player.playing:
		return

	var info: Dictionary = BGM_TRACKS.get(canonical, {})
	if info.is_empty():
		stop_bgm()
		return

	_current_bgm = canonical
	_climax_active = false
	_intensity_target = 0.0

	if _is_web and not _web_audio_unlocked:
		return

	if not GameState.music_enabled:
		if bgm_player != null:
			bgm_player.stop()
		if bgm_intense_player != null:
			bgm_intense_player.stop()
		if _fade_base_player != null:
			_fade_base_player.stop()
		if _fade_intense_player != null:
			_fade_intense_player.stop()
		return

	var base_st: AudioStream = _load_bgm_stream(str(info.get("base", "")))
	if base_st == null:
		return

	if _is_web:
		# Single clean hardware WebAudio track (seamlessly swapped between base and intense when heated!).
		for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
			if p != null:
				p.stop()
		_xfade_t = 1.0
		_fade_old_intensity = 0.0
		_intensity_current = 0.0
		_web_intense_active = false
		_web_switch_cd = 0.0
		bgm_player.stream = base_st
		bgm_player.pitch_scale = 1.0
		bgm_player.volume_db = BASE_BGM_DB + (-6.5 if _muffled_target else 0.0)
		bgm_player.play(0.0)
		bgm_intense_player.stream = null
		return

	var int_st: AudioStream = _load_bgm_stream(str(info.get("intense", "")))

	# Swap active and fade decks so outgoing track fades out from its exact playback position!
	var had_old: bool = (bgm_player != null and bgm_player.playing)
	if had_old:
		if _fade_base_player != null:
			_fade_base_player.stop()
		if _fade_intense_player != null:
			_fade_intense_player.stop()
		var tmp_b: AudioStreamPlayer = _fade_base_player
		_fade_base_player = bgm_player
		bgm_player = tmp_b
		var tmp_i: AudioStreamPlayer = _fade_intense_player
		_fade_intense_player = bgm_intense_player
		bgm_intense_player = tmp_i
		_fade_old_intensity = _intensity_current
		_xfade_t = 0.0
	else:
		_xfade_t = 1.0
		_fade_old_intensity = 0.0

	_intensity_current = 0.0
	bgm_player.stream = base_st
	bgm_player.pitch_scale = 1.0
	bgm_player.volume_db = BASE_BGM_DB if _xfade_t >= 1.0 else -60.0
	bgm_player.play(0.0)

	if int_st != null:
		bgm_intense_player.stream = int_st
		bgm_intense_player.pitch_scale = 1.0
		bgm_intense_player.volume_db = -80.0
		bgm_intense_player.play(0.0)
	else:
		bgm_intense_player.stop()
		bgm_intense_player.stream = null


## Stops all active and fading BGM decks and resets intensity/climax tracking.
func stop_bgm() -> void:
	_current_bgm = ""
	_climax_active = false
	_intensity_target = 0.0
	_intensity_current = 0.0
	_muffled_target = false
	_web_intense_active = false
	_web_switch_cd = 0.0
	for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
		if p != null:
			p.stop()


## Applies GameState.music_enabled toggles immediately, resuming or halting BGM playback cleanly.
func refresh_bgm_mute() -> void:
	if bgm_player == null:
		return
	if GameState.music_enabled:
		if _current_bgm != "" and not bgm_player.playing:
			var info: Dictionary = BGM_TRACKS.get(_current_bgm, {})
			var base_st: AudioStream = _load_bgm_stream(str(info.get("base", "")))
			var int_st: AudioStream = _load_bgm_stream(str(info.get("intense", "")))
			if base_st != null:
				bgm_player.stream = base_st
				bgm_player.pitch_scale = 1.0
				bgm_player.volume_db = BASE_BGM_DB + (-6.5 if (_is_web and _muffled_target) else 0.0)
				bgm_player.play(0.0)
				if (not _is_web) and int_st != null and bgm_intense_player != null:
					bgm_intense_player.stream = int_st
					bgm_intense_player.pitch_scale = 1.0
					bgm_intense_player.volume_db = -80.0
					bgm_intense_player.play(0.0)
	else:
		for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
			if p != null:
				p.stop()


## Sets normalized combat heat (0.0..1.0) driving intense layer volume on Desktop and climax swapping on Web.
func set_combat_intensity(target: float) -> void:
	_intensity_target = clampf(target, 0.0, 1.0)


## Enables final-climax acceleration and intense-layer priority during decisive match moments.
func set_music_climax(active: bool) -> void:
	_climax_active = active


## Mutes/muffles BGM subtly (via low-pass filter on Desktop or -6.5 dB attenuation on Web) while paused.
func set_music_muffled(muffled: bool) -> void:
	_muffled_target = muffled


## Temporarily dips BGM volume for dur seconds so announcer or KO cues stay crisp in the mix.
func duck_music(dur: float = 0.55) -> void:
	_duck_timer = maxf(_duck_timer, dur)


## Plays a voice announcer clip from ANNOUNCER_CLIPS on the dedicated announcer channel and ducks active BGM.
func play_announcer(key: String) -> void:
	if not GameState.sound_enabled or _announcer_player == null:
		return
	if _is_web and not _web_audio_unlocked:
		return
	var path: String = str(ANNOUNCER_CLIPS.get(key, ""))
	if path == "":
		return
	var st: AudioStream = null
	if _announcer_streams.has(key):
		st = _announcer_streams[key]
	elif ResourceLoader.exists(path):
		st = load(path) as AudioStream
		if st != null:
			_announcer_streams[key] = st
	if st == null:
		return
	_announcer_player.stop()
	_announcer_player.stream = st
	_announcer_player.volume_db = -2.0
	duck_music(0.55)
	_announcer_player.play(0.0)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_cached_joypads = Input.get_connected_joypads()


## Triggers controller vibration on player_idx's connected gamepad when available.
func rumble(player_idx: int, weak: float, strong: float, dur: float) -> void:
	if _cached_joypads.is_empty():
		return
	var dev: int = -1
	if player_idx == 0:
		dev = _cached_joypads[0]
	elif GameState.game_mode == GameState.GameMode.VS_PLAYER and _cached_joypads.size() > 1:
		dev = _cached_joypads[1]
	if dev >= 0:
		Input.start_joy_vibration(dev, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), clampf(dur, 0.05, 1.0))


## Maps a fighter species style string to its matching procedural elemental impact SFX key.
func get_elemental_hit_key(style: String) -> String:
	match style:
		"blue_ringed":
			return "elem_electric"
		"fire":
			return "elem_fire"
		"water":
			return "elem_water"
		"earth", "titan":
			return "elem_earth"
		"air":
			return "elem_air"
		"mimic", "dumbo":
			return "elem_ink"
		"kraken":
			return "elem_void"
		_:
			return ""


## Plays the character-specific elemental impact layer alongside physical strike SFX.
func play_elemental_hit(style: String, is_heavy: bool, combo_pitch: float = 1.0) -> void:
	var key: String = get_elemental_hit_key(style)
	if key == "":
		return
	var pitch_mul: float = 0.85 if style == "titan" else 1.0
	var p_eff: float = clampf(combo_pitch * pitch_mul, 0.82, 1.30)
	play(key, 0.04, -6.5 if is_heavy else -9.5, p_eff)


## Plays a synthesized procedural SFX from a 16-voice pool with optional pitch jitter and volume override.
func play(sfx_name: String, pitch_jitter: float = 0.06, vol_db: float = -6.0, pitch_override: float = -1.0) -> void:
	if _is_web and not _web_audio_unlocked:
		return
	if not GameState.sound_enabled:
		return
	if not _streams.has(sfx_name):
		return
	var chosen_idx: int = _next_player
	for offset in range(_players.size()):
		var cand: int = (_next_player + offset) % _players.size()
		if not _players[cand].playing:
			chosen_idx = cand
			break
	var p: AudioStreamPlayer = _players[chosen_idx]
	_next_player = (chosen_idx + 1) % _players.size()
	if p.playing:
		p.stop()
	p.stream = _streams[sfx_name]
	p.volume_db = vol_db
	if pitch_override > 0.0:
		p.pitch_scale = pitch_override
	else:
		p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play(0.0)


## Pre-synthesizes all procedural combat, UI, and elemental sound effects into memory at startup.
func _generate_all_sfx() -> void:
	_streams["ui_move"] = _make_tone(0.06, 520.0, 680.0, 0.35, false, 0.0)
	_streams["ui_confirm"] = _make_chord(0.16, [440.0, 554.0, 659.0], 0.4)
	_streams["whiff"] = _make_noise_sweep(0.10, 480.0, 180.0, 0.25)
	_streams["light_hit"] = _make_impact(0.12, 290.0, 105.0, 0.72, 0.52)
	_streams["heavy_hit"] = _make_impact(0.24, 195.0, 56.0, 0.96, 0.78)
	_streams["block"] = _make_tone(0.09, 320.0, 140.0, 0.45, true, 0.2)
	_streams["grapple"] = _make_suction_pop(0.18)
	_streams["jet_dash"] = _make_noise_sweep(0.18, 220.0, 680.0, 0.38)
	_streams["ink_splat"] = _make_impact(0.20, 210.0, 70.0, 0.5, 0.7)
	_streams["bubble"] = _make_tone(0.14, 340.0, 780.0, 0.4, false, 0.05)
	_streams["super_burst"] = _make_super_fanfare(0.45)
	_streams["round_bell"] = _make_chord(0.45, [523.25, 659.25, 783.99, 1046.5], 0.45)
	_streams["ko"] = _make_ko_blast(0.55)
	_streams["parry"] = _make_chord(0.24, [880.0, 1174.66, 1567.98], 0.52)
	_streams["clash"] = _make_impact(0.26, 420.0, 140.0, 0.78, 0.72)
	_streams["wall_bounce"] = _make_impact(0.20, 130.0, 42.0, 0.72, 0.45)
	_streams["burst"] = _make_super_fanfare(0.30)
	_streams["rage"] = _make_tone(0.32, 180.0, 740.0, 0.52, true, 0.15)
	_streams["taunt"] = _make_suction_pop(0.14)
	_streams["trophy"] = _make_chord(0.36, [523.25, 659.25, 783.99, 1046.50, 1318.51], 0.50)
	_streams["elem_electric"] = _make_electric_crackle(0.14)
	_streams["elem_fire"] = _make_flame_whoosh(0.18)
	_streams["elem_water"] = _make_water_splash(0.17)
	_streams["elem_earth"] = _make_rock_crunch(0.20)
	_streams["elem_air"] = _make_wind_slice(0.14)
	_streams["elem_ink"] = _make_ink_splat_elem(0.16)
	_streams["elem_void"] = _make_void_shimmer(0.22)
	_streams["fight_gong"] = _make_fight_gong(0.38)
	_streams["counter_hit"] = _make_chord(0.22, [1046.50, 1396.91, 1864.66], 0.50)
	_streams["wall_break_boom"] = _make_wall_break_boom(0.52)
	_streams["ko_finish"] = _make_ko_finish_boom(0.72)
	_streams["pillar_shatter"] = _make_rock_crunch(0.34)


func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32767, 32767)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _make_tone(dur: float, f0: float, f1: float, amp: float, square: bool, noise_mix: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var freq: float = lerpf(f0, f1, t)
		phase += tau_sr * freq
		var env: float = pow(1.0 - t, 1.5)
		var wave: float = (1.0 if sin(phase) >= 0.0 else -1.0) if square else sin(phase)
		if noise_mix > 0.0:
			wave = lerpf(wave, randf_range(-1.0, 1.0), noise_mix)
		buf[i] = wave * env * amp
	return _build_wav(buf)


func _make_chord(dur: float, freqs: Array, amp: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var inv_f_cnt: float = 1.0 / float(freqs.size())
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) * inv_n
		var env: float = minf(1.0, t * 25.0) * pow(1.0 - t, 1.6)
		var s: float = 0.0
		for f in freqs:
			s += sin(tau_sr * float(f) * float(i))
		buf[i] = (s * inv_f_cnt) * env * amp
	return _build_wav(buf)


func _make_impact(dur: float, f0: float, f1: float, amp: float, noise_amt: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var freq: float = lerpf(f0, f1, pow(t, 0.5))
		phase += tau_sr * freq
		var env: float = pow(1.0 - t, 1.85)
		var body: float = sin(phase)
		var punch: float = sin(phase * 2.02) * 0.48 * pow(1.0 - t, 1.4)
		var snap: float = (sin(TAU * 680.0 * t * dur) * 0.35 + randf_range(-1.0, 1.0) * noise_amt) * pow(1.0 - t, 3.2)
		var raw: float = (body + punch + snap) * env * amp
		buf[i] = clampf(tanh(raw * 1.65), -1.0, 1.0)
	return _build_wav(buf)


func _make_noise_sweep(dur: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var inv_sr4: float = 4.0 / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var cutoff: float = clampf(lerpf(f0, f1, t) * inv_sr4, 0.02, 0.9)
		lp = lerpf(lp, randf_range(-1.0, 1.0), cutoff)
		var env: float = sin(PI * t)
		buf[i] = lp * env * amp
	return _build_wav(buf)


func _make_suction_pop(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var freq: float = 160.0 + 620.0 * pow(t, 2.2)
		phase += tau_sr * freq
		var env: float = sin(PI * t) * (1.0 - t * 0.4)
		buf[i] = sin(phase) * env * 0.65
	return _build_wav(buf)


func _make_super_fanfare(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase1: float = 0.0
	var phase2: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var f1: float = lerpf(220.0, 880.0, pow(t, 0.7))
		var f2: float = f1 * 1.5
		phase1 += tau_sr * f1
		phase2 += tau_sr * f2
		var env: float = minf(1.0, t * 15.0) * pow(1.0 - t, 0.9)
		buf[i] = clampf((sin(phase1) * 0.5 + sin(phase2) * 0.35 + randf_range(-0.2, 0.2) * (1.0 - t)) * env * 0.65, -1.0, 1.0)
	return _build_wav(buf)


func _make_ko_blast(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var freq: float = lerpf(190.0, 38.0, pow(t, 0.6))
		phase += tau_sr * freq
		var env: float = pow(1.0 - t, 1.4)
		var rumble: float = sin(phase) * 0.7 + randf_range(-0.5, 0.5) * pow(1.0 - t, 2.2)
		buf[i] = clampf(rumble * env * 0.85, -1.0, 1.0)
	return _build_wav(buf)


func _make_electric_crackle(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph_c: float = 0.0
	var ph_m: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph_c += tau_sr * lerpf(1650.0, 520.0, pow(t, 0.65))
		ph_m += tau_sr * 195.0
		var zap: float = sin(ph_c + sin(ph_m) * 2.8)
		var spike: float = randf_range(-1.0, 1.0) * (1.0 if (i % 7 < 2) else 0.25)
		var env: float = minf(1.0, t * 40.0) * pow(1.0 - t, 1.7)
		buf[i] = clampf((zap * 0.52 + spike * 0.48) * env * 0.62, -1.0, 1.0)
	return _build_wav(buf)


func _make_flame_whoosh(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.22, 0.06, t))
		ph += tau_sr * lerpf(260.0, 110.0, t)
		var pop: float = randf_range(-1.0, 1.0) * 0.45 if (i % 29 == 0) else 0.0
		var env: float = sin(PI * pow(t, 0.65)) * (1.0 - t * 0.35)
		buf[i] = clampf((lp * 0.72 + sin(ph) * 0.35 + pop) * env * 0.75, -1.0, 1.0)
	return _build_wav(buf)


func _make_water_splash(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	var ph1: float = 0.0
	var ph2: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph1 += tau_sr * (320.0 + 540.0 * pow(t, 1.4))
		ph2 += tau_sr * (510.0 + sin(t * 28.0) * 180.0)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.35)
		var env: float = minf(1.0, t * 28.0) * pow(1.0 - t, 1.35)
		buf[i] = clampf((sin(ph1) * 0.38 + sin(ph2) * 0.25 + lp * 0.55) * env * 0.68, -1.0, 1.0)
	return _build_wav(buf)


func _make_rock_crunch(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph += tau_sr * lerpf(135.0, 42.0, pow(t, 0.55))
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.42 if t < 0.35 else 0.16)
		var grit: float = (1.0 if sin(ph * 3.1) > 0.2 else -0.6) * 0.28 * pow(1.0 - t, 2.0)
		var env: float = pow(1.0 - t, 1.55)
		buf[i] = clampf(tanh((sin(ph) * 0.65 + lp * 0.55 + grit) * env * 1.4), -1.0, 1.0)
	return _build_wav(buf)


func _make_wind_slice(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var prev: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		var nz: float = randf_range(-1.0, 1.0)
		var hp: float = nz - prev * 0.72
		prev = nz
		ph += tau_sr * lerpf(1680.0, 620.0, pow(t, 0.8))
		var env: float = sin(PI * pow(t, 0.55)) * pow(1.0 - t, 0.8)
		buf[i] = clampf((hp * 0.52 + sin(ph) * 0.32) * env * 0.62, -1.0, 1.0)
	return _build_wav(buf)


func _make_ink_splat_elem(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph += tau_sr * (140.0 + 460.0 * sin(PI * pow(t, 0.7)))
		var splat: float = randf_range(-1.0, 1.0) * pow(1.0 - t, 2.4) * 0.42
		var env: float = minf(1.0, t * 24.0) * pow(1.0 - t, 1.45)
		buf[i] = clampf((sin(ph) * 0.68 + splat) * env * 0.72, -1.0, 1.0)
	return _build_wav(buf)


func _make_void_shimmer(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1: float = 0.0
	var p2: float = 0.0
	var p_sub: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		p1 += tau_sr * lerpf(580.0, 290.0, t)
		p2 += tau_sr * lerpf(603.0, 311.0, t)
		p_sub += tau_sr * lerpf(110.0, 52.0, pow(t, 0.7))
		var env: float = minf(1.0, t * 20.0) * pow(1.0 - t, 1.35)
		buf[i] = clampf((sin(p1) * 0.34 + sin(p2) * 0.34 + sin(p_sub) * 0.50) * env * 0.74, -1.0, 1.0)
	return _build_wav(buf)


func _make_fight_gong(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) * inv_n
		var tf: float = float(i)
		var env: float = minf(1.0, t * 48.0) * pow(1.0 - t, 1.35)
		var s: float = sin(tau_sr * 440.0 * tf) * 0.45 + sin(tau_sr * 659.25 * tf) * 0.32 + sin(tau_sr * 880.0 * tf) * 0.25 + sin(tau_sr * 1318.5 * tf) * 0.18 * pow(1.0 - t, 2.2)
		buf[i] = clampf(s * env * 0.68, -1.0, 1.0)
	return _build_wav(buf)


func _make_wall_break_boom(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph += tau_sr * lerpf(170.0, 34.0, pow(t, 0.55))
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.35 if t < 0.30 else 0.14)
		var crack: float = randf_range(-1.0, 1.0) * 0.65 * pow(1.0 - minf(1.0, t * 3.5), 1.6)
		var env: float = pow(1.0 - t, 1.25)
		buf[i] = clampf(tanh((sin(ph) * 0.72 + lp * 0.50 + crack) * env * 1.45), -1.0, 1.0)
	return _build_wav(buf)


func _make_ko_finish_boom(dur: float) -> AudioStreamWAV:
	var n: int = int(dur * SAMPLE_RATE)
	var inv_n: float = 1.0 / float(n)
	var tau_sr: float = TAU / float(SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph_sub: float = 0.0
	var ph_hi: float = 0.0
	for i in range(n):
		var t: float = float(i) * inv_n
		ph_sub += tau_sr * lerpf(210.0, 32.0, pow(t, 0.5))
		ph_hi += tau_sr * lerpf(440.0, 880.0, pow(t, 0.65))
		var snap: float = randf_range(-1.0, 1.0) * 0.65 * pow(1.0 - minf(1.0, t * 4.5), 1.8)
		var shimmer: float = sin(ph_hi) * 0.32 * sin(PI * clampf((t - 0.08) / 0.92, 0.0, 1.0))
		var env: float = pow(1.0 - t, 1.15)
		buf[i] = clampf(tanh((sin(ph_sub) * 0.78 + snap + shimmer) * env * 1.45), -1.0, 1.0)
	return _build_wav(buf)
