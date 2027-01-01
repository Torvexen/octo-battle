extends Node
## Studio-grade layered Foley SFX, spatial stereo panning, underwater ambience, vocalizations,
## 16-clip neural arcade announcer, musical stingers, and adaptive multi-layer soundtrack engine.
## On Desktop: dedicated Music low-pass filter and SFX Compressor/Limiter buses.
## On Web/iOS: PLAYBACK_TYPE_STREAM for BGM/ambience (prevents Float32 PCM buffer duplication OOM),
## PLAYBACK_TYPE_SAMPLE for short one-shot SFX, LRU BGM eviction, slow-mo pitch sweep, and ducking.

const SAMPLE_RATE: int = 44100
const BASE_BGM_DB: float = -6.8
const BASE_AMBIENCE_DB: float = -21.0
const SFX_MASTER_TRIM_DB: float = -2.8
const STINGER_DB: float = -6.2
const ANNOUNCER_DB: float = -3.8
const WEB_BGM_CACHE_MAX: int = 2

const BGM_TRACKS: Dictionary = {
	"menu": {"base": "res://assets/music/menu_title.ogg", "intense": ""},
	"menu_title": {"base": "res://assets/music/menu_title.ogg", "intense": ""},
	"menu_select": {"base": "res://assets/music/menu_select.ogg", "intense": ""},
	"stage_0": {"base": "res://assets/music/stage_0_base.ogg", "intense": "res://assets/music/stage_0_intense.ogg"},
	"stage_1": {"base": "res://assets/music/stage_1_base.ogg", "intense": "res://assets/music/stage_1_intense.ogg"},
	"stage_2": {"base": "res://assets/music/stage_2_base.ogg", "intense": "res://assets/music/stage_2_intense.ogg"},
	"boss": {"base": "res://assets/music/boss_base.ogg", "intense": "res://assets/music/boss_intense.ogg"},
	"arcade_map": {"base": "res://assets/music/arcade_map.ogg", "intense": ""},
	"arcade_rival": {"base": "res://assets/music/arcade_rival_base.ogg", "intense": "res://assets/music/arcade_rival_intense.ogg"},
	"arcade_ending": {"base": "res://assets/music/arcade_ending.ogg", "intense": ""},
	"victory": {"base": "res://assets/music/victory.ogg", "intense": ""},
}

const NON_BATTLE_BGM: Array[String] = [
	"menu", "menu_title", "menu_select", "arcade_map", "arcade_ending", "victory",
]

const STAGE_AMBIENCE: Dictionary = {
	0: "res://assets/sfx/amb_stage_0.wav",
	1: "res://assets/sfx/amb_stage_1.wav",
	2: "res://assets/sfx/amb_stage_2.wav",
	3: "res://assets/sfx/amb_stage_3.wav",
	4: "res://assets/sfx/amb_stage_4.wav",
}

const STINGER_CLIPS: Dictionary = {
	"super": "res://assets/sfx/stinger_super.wav",
	"wall_break": "res://assets/sfx/stinger_wall_break.wav",
	"ko": "res://assets/sfx/stinger_ko.wav",
}

const ANNOUNCER_CLIPS: Dictionary = {
	"round_1": "res://assets/sfx/ann_round_1.wav",
	"round_2": "res://assets/sfx/ann_round_2.wav",
	"final_round": "res://assets/sfx/ann_final_round.wav",
	"fight": "res://assets/sfx/ann_fight.wav",
	"ko": "res://assets/sfx/ann_ko.wav",
	"wall_break": "res://assets/sfx/ann_wall_break.wav",
	"super": "res://assets/sfx/ann_super.wav",
	"victory": "res://assets/sfx/ann_victory.wav",
	"counter": "res://assets/sfx/ann_counter.wav",
	"clash": "res://assets/sfx/ann_clash.wav",
	"guard_crush": "res://assets/sfx/ann_guard_crush.wav",
	"perfect": "res://assets/sfx/ann_perfect.wav",
	"first_strike": "res://assets/sfx/ann_first_strike.wav",
	"dramatic_finish": "res://assets/sfx/ann_dramatic_finish.wav",
	"punish": "res://assets/sfx/ann_punish.wav",
	"parry": "res://assets/sfx/ann_parry.wav",
}

const ANNOUNCER_PRIORITY: Dictionary = {
	"round_1": 3,
	"round_2": 3,
	"final_round": 3,
	"fight": 3,
	"ko": 3,
	"dramatic_finish": 3,
	"perfect": 3,
	"wall_break": 3,
	"super": 3,
	"victory": 3,
	"guard_crush": 2,
	"clash": 2,
	"punish": 2,
	"parry": 2,
	"counter": 1,
	"first_strike": 1,
}

const SFX_FILES: Dictionary = {
	"grapple": "res://assets/sfx/grapple.wav",
	"suction_pummel": "res://assets/sfx/suction_pummel.wav",
	"jet_dash": "res://assets/sfx/jet_dash.wav",
	"ink_splat": "res://assets/sfx/ink_splat.wav",
	"ink_synergy": "res://assets/sfx/ink_synergy.wav",
	"bubble": "res://assets/sfx/bubble.wav",
	"parry": "res://assets/sfx/parry.wav",
	"clash": "res://assets/sfx/clash.wav",
	"guard_crush": "res://assets/sfx/guard_crush.wav",
	"wall_bounce": "res://assets/sfx/wall_bounce.wav",
	"wall_break_boom": "res://assets/sfx/wall_break_boom.wav",
	"pillar_shatter": "res://assets/sfx/pillar_shatter.wav",
	"super_burst": "res://assets/sfx/super_burst.wav",
	"ko": "res://assets/sfx/ko_finish.wav",
	"ko_finish": "res://assets/sfx/ko_finish.wav",
	"counter_hit": "res://assets/sfx/counter_hit.wav",
	"land": "res://assets/sfx/land.wav",
	"fight_gong": "res://assets/sfx/fight_gong.wav",
	"round_bell": "res://assets/sfx/round_bell.wav",
	"rage": "res://assets/sfx/rage.wav",
	"burst": "res://assets/sfx/burst.wav",
	"taunt": "res://assets/sfx/taunt.wav",
	"sub_impact": "res://assets/sfx/sub_impact.wav",
	"ui_move": "res://assets/sfx/ui_move.wav",
	"ui_confirm": "res://assets/sfx/ui_confirm.wav",
	"trophy": "res://assets/sfx/trophy.wav",
	"elem_electric": "res://assets/sfx/elem_electric.wav",
	"elem_fire": "res://assets/sfx/elem_fire.wav",
	"elem_water": "res://assets/sfx/elem_water.wav",
	"elem_earth": "res://assets/sfx/elem_earth.wav",
	"elem_air": "res://assets/sfx/elem_air.wav",
	"elem_ink": "res://assets/sfx/elem_ink.wav",
	"elem_void": "res://assets/sfx/elem_void.wav",
	"voc_heavy_attack": "res://assets/sfx/voc_heavy_attack.wav",
	"voc_heavy_super": "res://assets/sfx/voc_heavy_super.wav",
	"voc_heavy_hurt": "res://assets/sfx/voc_heavy_hurt.wav",
	"voc_heavy_victory": "res://assets/sfx/voc_heavy_victory.wav",
	"voc_agile_attack": "res://assets/sfx/voc_agile_attack.wav",
	"voc_agile_super": "res://assets/sfx/voc_agile_super.wav",
	"voc_agile_hurt": "res://assets/sfx/voc_agile_hurt.wav",
	"voc_agile_victory": "res://assets/sfx/voc_agile_victory.wav",
	"voc_ethereal_attack": "res://assets/sfx/voc_ethereal_attack.wav",
	"voc_ethereal_super": "res://assets/sfx/voc_ethereal_super.wav",
	"voc_ethereal_hurt": "res://assets/sfx/voc_ethereal_hurt.wav",
	"voc_ethereal_victory": "res://assets/sfx/voc_ethereal_victory.wav",
}

const SFX_VARIANTS: Dictionary = {
	"light_hit": [
		"res://assets/sfx/light_hit_1.wav",
		"res://assets/sfx/light_hit_2.wav",
		"res://assets/sfx/light_hit_3.wav",
	],
	"heavy_hit": [
		"res://assets/sfx/heavy_hit_1.wav",
		"res://assets/sfx/heavy_hit_2.wav",
		"res://assets/sfx/heavy_hit_3.wav",
	],
	"block": [
		"res://assets/sfx/block_1.wav",
		"res://assets/sfx/block_2.wav",
		"res://assets/sfx/block_3.wav",
	],
	"whiff": [
		"res://assets/sfx/whiff_1.wav",
		"res://assets/sfx/whiff_2.wav",
	],
}

const VOCAL_ARCHETYPE: Dictionary = {
	"titan": {"arch": "heavy", "pitch": 0.96},
	"terra": {"arch": "heavy", "pitch": 0.88},
	"kraken": {"arch": "heavy", "pitch": 0.76},
	"spark": {"arch": "agile", "pitch": 1.08},
	"mirage": {"arch": "agile", "pitch": 0.94},
	"blaze": {"arch": "agile", "pitch": 1.00},
	"cloud": {"arch": "ethereal", "pitch": 1.12},
	"zephyr": {"arch": "ethereal", "pitch": 1.04},
	"aqua": {"arch": "ethereal", "pitch": 0.96},
}

var _sfx_rng := RandomNumberGenerator.new()
var resim_muted: bool = false
var _streams: Dictionary = {}
var _variant_streams: Dictionary = {}
var _variant_cursor: Dictionary = {}
var _bgm_streams: Dictionary = {}
var _bgm_lru: Array[String] = []
var _ambience_streams: Dictionary = {}
var _stinger_streams: Dictionary = {}
var _announcer_streams: Dictionary = {}
var _vocal_cd: Dictionary = {}

var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _next_player: int = 0
var _next_player_2d: int = 0
var _announcer_player: AudioStreamPlayer = null
var _stinger_player: AudioStreamPlayer = null
var _ambience_player: AudioStreamPlayer = null

var bgm_player: AudioStreamPlayer
var bgm_intense_player: AudioStreamPlayer
var _fade_base_player: AudioStreamPlayer
var _fade_intense_player: AudioStreamPlayer
var _music_bus_name: StringName = &"Master"
var _sfx_bus_name: StringName = &"Master"
var _music_lpf: AudioEffectLowPassFilter = null

var _current_bgm: String = ""
var _current_ambience_stage: int = -1
var _climax_active: bool = false
var _intensity_target: float = 0.0
var _intensity_current: float = 0.0
var _muffled_target: bool = false
var _muffle_amount: float = 0.0
var _xfade_t: float = 1.0
var _fade_old_intensity: float = 0.0
var _duck_timer: float = 0.0
var _duck_current: float = 1.0
var _duck_depth: float = 0.62
var _slowmo_target: bool = false
var _slowmo_pitch: float = 1.0
var _announcer_last_prio: int = 0
var _announcer_flavor_cd: float = 0.0
var _bgm_climax_playing: bool = false
var _web_audio_unlocked: bool = false
var _is_web: bool = false
var _cached_joypads: Array[int] = []
var _bgm_http: HTTPRequest = null
var _bgm_req_id: int = 0
var _bgm_fetching_path: String = ""
var _bgm_desired_path: String = ""
var _use_native_web_bgm: bool = false
var _native_bgm_url: String = ""
var _native_bgm_vol: float = -1.0
var _native_bgm_rate: float = 1.0


func _get_music_vol_db() -> float:
	return linear_to_db(maxf(GameState.music_volume, 0.0005))


func _get_sfx_vol_db() -> float:
	return linear_to_db(maxf(GameState.sound_volume, 0.0005))


func _is_music_audible() -> bool:
	return GameState.music_enabled and GameState.music_volume > 0.001


func _is_sfx_audible() -> bool:
	return GameState.sound_enabled and GameState.sound_volume > 0.001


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
	if GameState.sound_enabled and _current_ambience_stage >= 0:
		var amb_stage: int = _current_ambience_stage
		_current_ambience_stage = -1
		play_stage_ambience(amb_stage)


func _ensure_music_bus() -> void:
	# Single-threaded Godot 4 Web exports can go silent when using extra AudioBuses or AudioEffectLowPassFilter.
	if _is_web:
		_music_bus_name = &"Master"
		_sfx_bus_name = &"Master"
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

	var s_idx: int = AudioServer.get_bus_index("SFX")
	if s_idx == -1:
		s_idx = AudioServer.bus_count
		AudioServer.add_bus(s_idx)
		AudioServer.set_bus_name(s_idx, "SFX")
		AudioServer.set_bus_send(s_idx, &"Master")
	_sfx_bus_name = &"SFX"
	var has_comp: bool = false
	var has_lim: bool = false
	for se_i in range(AudioServer.get_bus_effect_count(s_idx)):
		var se: AudioEffect = AudioServer.get_bus_effect(s_idx, se_i)
		if se is AudioEffectCompressor:
			has_comp = true
		elif se is AudioEffectLimiter:
			has_lim = true
	if not has_comp:
		var comp := AudioEffectCompressor.new()
		comp.threshold = -10.0
		comp.ratio = 3.0
		comp.attack_us = 2000.0
		comp.release_ms = 90.0
		AudioServer.add_bus_effect(s_idx, comp)
	if not has_lim:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -0.8
		lim.threshold_db = -2.0
		AudioServer.add_bus_effect(s_idx, lim)


func _make_music_player(node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = _music_bus_name
	if _is_web:
		# PLAYBACK_TYPE_STREAM streams OGG via AudioWorklet with <1 MB RAM.
		# Avoid PLAYBACK_TYPE_SAMPLE on long BGM tracks: Godot 4.7 Web expands full Float32 PCM
		# and calls _duplicateAudioBuffer() on every play/loop, causing iOS Safari Jetsam OOM crashes.
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.volume_db = -80.0
	add_child(p)
	return p


func _ready() -> void:
	_sfx_rng.randomize()
	_is_web = OS.has_feature("web")
	if _is_web:
		_use_native_web_bgm = bool(JavaScriptBridge.eval("!!(window.octoWebBgm && window.octoWebBgm.isSupported && window.octoWebBgm.isSupported())"))
	_ensure_music_bus()
	_cached_joypads = Input.get_connected_joypads()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)

	for i in range(16):
		var p := AudioStreamPlayer.new()
		p.bus = _sfx_bus_name
		if _is_web:
			# Hardware browser WebAudio Sample keeps SFX off the single-threaded WASM mixer.
			p.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)

	for i in range(8):
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = _sfx_bus_name
		if _is_web:
			# Godot 4.7 WebAudio SampleNodeBus handles per-channel L/R stereo gains natively on hardware WebAudio.
			p2.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		p2.max_distance = 2200.0
		p2.attenuation = 0.22
		p2.panning_strength = 1.15
		p2.volume_db = -6.0
		add_child(p2)
		_players_2d.append(p2)

	bgm_player = _make_music_player("BgmBase")
	bgm_intense_player = _make_music_player("BgmIntense")
	_fade_base_player = _make_music_player("BgmFadeBase")
	_fade_intense_player = _make_music_player("BgmFadeIntense")

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "StageAmbience"
	_ambience_player.bus = _music_bus_name
	if _is_web:
		# Stream looping ambience on Web so AudioBuffer is never duplicated on every loop cycle.
		_ambience_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_ambience_player.volume_db = BASE_AMBIENCE_DB
	add_child(_ambience_player)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "Stinger"
	_stinger_player.bus = _sfx_bus_name
	if _is_web:
		_stinger_player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	_stinger_player.volume_db = STINGER_DB
	add_child(_stinger_player)

	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.name = "Announcer"
	_announcer_player.bus = _sfx_bus_name
	if _is_web:
		_announcer_player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	_announcer_player.volume_db = ANNOUNCER_DB
	add_child(_announcer_player)

	_load_sfx_samples()
	_generate_ui_sfx()


func _exit_tree() -> void:
	stop_bgm()
	stop_stage_ambience()
	if _bgm_http != null and is_instance_valid(_bgm_http):
		_bgm_http.cancel_request()
		_bgm_http.queue_free()
		_bgm_http = null
	if _announcer_player != null:
		_announcer_player.stop()
		_announcer_player.stream = null
	if _stinger_player != null:
		_stinger_player.stop()
		_stinger_player.stream = null
	if _ambience_player != null:
		_ambience_player.stop()
		_ambience_player.stream = null
	for p in _players:
		if p != null:
			p.stop()
			p.stream = null
	for p2 in _players_2d:
		if p2 != null:
			p2.stop()
			p2.stream = null
	for bp in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
		if bp != null:
			bp.stream = null
	_bgm_streams.clear()
	_bgm_lru.clear()
	_ambience_streams.clear()
	_stinger_streams.clear()
	_announcer_streams.clear()
	_variant_streams.clear()
	_variant_cursor.clear()
	_vocal_cd.clear()
	_streams.clear()
	_music_lpf = null
	if not _is_web:
		var m_idx: int = AudioServer.get_bus_index("Music")
		if m_idx != -1:
			while AudioServer.get_bus_effect_count(m_idx) > 0:
				AudioServer.remove_bus_effect(m_idx, 0)
		var s_idx: int = AudioServer.get_bus_index("SFX")
		if s_idx != -1:
			while AudioServer.get_bus_effect_count(s_idx) > 0:
				AudioServer.remove_bus_effect(s_idx, 0)


func _process(dt: float) -> void:
	if _duck_timer > 0.0:
		_duck_timer = maxf(0.0, _duck_timer - dt)
		if _duck_timer <= 0.0:
			_duck_depth = 0.62
	var duck_tgt: float = _duck_depth if _duck_timer > 0.0 else 1.0
	_duck_current = lerpf(_duck_current, duck_tgt, clampf(dt * 9.0, 0.0, 1.0))

	var slow_tgt_p: float = 0.84 if _slowmo_target else 1.0
	_slowmo_pitch = move_toward(_slowmo_pitch, slow_tgt_p, dt * (3.6 if _slowmo_target else 2.2))

	if _announcer_flavor_cd > 0.0:
		_announcer_flavor_cd = maxf(0.0, _announcer_flavor_cd - dt)
	if not _vocal_cd.is_empty():
		var expired: Array[String] = []
		for k in _vocal_cd.keys():
			var next_cd: float = float(_vocal_cd[k]) - dt
			if next_cd <= 0.0:
				expired.append(str(k))
			else:
				_vocal_cd[k] = next_cd
		for ek in expired:
			_vocal_cd.erase(ek)

	# Smooth pause/modal attenuation envelope (drives Web volume ramp smoothly without step clicks).
	var muf_tgt: float = 1.0 if _muffled_target else 0.0
	_muffle_amount = move_toward(_muffle_amount, muf_tgt, clampf(dt * 5.5, 0.0, 1.0))

	# Keep underwater ambience synced with sound mute/volume and duck/muffle state.
	if _ambience_player != null and _current_ambience_stage >= 0:
		if not _is_sfx_audible():
			if _ambience_player.playing:
				_ambience_player.stop()
		elif (not _is_web or _web_audio_unlocked):
			if not _ambience_player.playing and _ambience_streams.has(_current_ambience_stage):
				_ambience_player.stream = _ambience_streams[_current_ambience_stage]
				_ambience_player.play(0.0)
			var amb_duck_db: float = -3.0 if _duck_timer > 0.0 else 0.0
			var amb_muf_db: float = lerpf(0.0, -6.5, _muffle_amount) if _is_web else 0.0
			var amb_tgt_db: float = BASE_AMBIENCE_DB + _get_sfx_vol_db() + amb_duck_db + amb_muf_db
			if absf(amb_tgt_db - _ambience_player.volume_db) >= 0.15:
				_ambience_player.volume_db = amb_tgt_db
			if (not _is_web) or absf(_ambience_player.pitch_scale - _slowmo_pitch) >= 0.005:
				_ambience_player.pitch_scale = _slowmo_pitch

	# Smooth live underwater low-pass sweep for pause screens & dossier/guide modals
	if _music_lpf != null:
		var target_hz: float = 720.0 if _muffled_target else 20500.0
		var log_cur: float = log(maxf(_music_lpf.cutoff_hz, 80.0))
		var log_tgt: float = log(target_hz)
		_music_lpf.cutoff_hz = exp(lerpf(log_cur, log_tgt, clampf(dt * 7.5, 0.0, 1.0)))

	if not _is_music_audible() or _current_bgm == "":
		return

	var eff_target: float = 1.0 if _climax_active else _intensity_target
	var rate: float = (dt * 2.2) if eff_target >= _intensity_current else (dt * 0.9)
	_intensity_current = move_toward(_intensity_current, eff_target, rate)

	if _xfade_t < 1.0:
		_xfade_t = minf(1.0, _xfade_t + dt / 0.90)

	var muffle_db: float = lerpf(0.0, -7.5, _muffle_amount) if _is_web else 0.0
	var user_mus_db: float = _get_music_vol_db()
	if _use_native_web_bgm:
		if _web_audio_unlocked:
			var n_gain: float = maxf(_duck_current, 0.0005)
			var n_db: float = BASE_BGM_DB + user_mus_db + muffle_db + linear_to_db(n_gain)
			_native_bgm_sync(clampf(db_to_linear(n_db), 0.0, 1.0), _slowmo_pitch)
		return
	var in_fade_gain: float = sin(_xfade_t * PI * 0.5)
	var out_fade_gain: float = cos(_xfade_t * PI * 0.5)

	if bgm_player != null and bgm_player.playing:
		var gain: float = maxf(in_fade_gain * _duck_current, 0.0005)
		var target_db: float = BASE_BGM_DB + user_mus_db + muffle_db + linear_to_db(gain)
		if (not _is_web) or absf(target_db - bgm_player.volume_db) >= 0.15:
			bgm_player.volume_db = target_db
		if (not _is_web) or absf(bgm_player.pitch_scale - _slowmo_pitch) >= 0.005:
			bgm_player.pitch_scale = _slowmo_pitch

	if _fade_base_player != null and _fade_base_player.playing:
		if _xfade_t >= 1.0:
			_fade_base_player.stop()
			_fade_base_player.stream = null
		else:
			var ob_gain: float = maxf(out_fade_gain * _duck_current, 0.0005)
			var ob_db: float = BASE_BGM_DB + user_mus_db + muffle_db + linear_to_db(ob_gain)
			if (not _is_web) or absf(ob_db - _fade_base_player.volume_db) >= 0.15:
				_fade_base_player.volume_db = ob_db

	if bgm_intense_player != null and bgm_intense_player.playing:
		bgm_intense_player.stop()
	if _fade_intense_player != null and _fade_intense_player.playing:
		_fade_intense_player.stop()


func _cache_bgm_stream(res_path: String, st: AudioStream) -> void:
	if res_path == "" or st == null:
		return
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
				if _fade_base_player != null and _fade_base_player.stream == cand_st and _fade_base_player.playing:
					continue
				_bgm_lru.remove_at(i)
				_bgm_streams.erase(cand)
				evicted = true
				break
			if not evicted:
				break


func _cancel_web_bgm_http() -> void:
	_bgm_req_id += 1
	_bgm_fetching_path = ""
	if _bgm_http != null and is_instance_valid(_bgm_http):
		_bgm_http.cancel_request()
		_bgm_http.queue_free()
	_bgm_http = null


func _get_web_music_url(res_path: String) -> String:
	var file_name: String = res_path.get_file()
	var url: String = "music/" + file_name
	if _is_web:
		var base_url: String = str(JavaScriptBridge.eval("new URL('music/', window.location.href).href"))
		if base_url != "" and base_url != "null":
			url = base_url + file_name
	return url


func _native_bgm_play(res_path: String) -> void:
	if not _use_native_web_bgm or res_path == "":
		return
	var url: String = _get_web_music_url(res_path)
	var muf_db: float = lerpf(0.0, -7.5, _muffle_amount)
	var vol_lin: float = clampf(db_to_linear(BASE_BGM_DB + _get_music_vol_db() + muf_db + linear_to_db(maxf(_duck_current, 0.0005))), 0.0, 1.0)
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if win != null and win.octoWebBgm != null:
		win.octoWebBgm.play(url, vol_lin)
		_native_bgm_url = url
		_native_bgm_vol = vol_lin
		_native_bgm_rate = 1.0


func _native_bgm_sync(vol_lin: float, rate: float) -> void:
	if not _use_native_web_bgm:
		return
	var need_vol: bool = absf(vol_lin - _native_bgm_vol) >= 0.015
	var need_rate: bool = absf(rate - _native_bgm_rate) >= 0.01
	if not need_vol and not need_rate:
		return
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if win != null and win.octoWebBgm != null:
		if need_vol:
			win.octoWebBgm.setVolume(vol_lin)
			_native_bgm_vol = vol_lin
		if need_rate:
			win.octoWebBgm.setRate(rate)
			_native_bgm_rate = rate


func _native_bgm_stop() -> void:
	if not _use_native_web_bgm:
		return
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if win != null and win.octoWebBgm != null:
		win.octoWebBgm.stop()
	_native_bgm_url = ""
	_native_bgm_vol = -1.0
	_native_bgm_rate = 1.0


func _request_web_bgm(res_path: String) -> void:
	if not _is_web or res_path == "":
		return
	_bgm_desired_path = res_path
	if _bgm_fetching_path == res_path and _bgm_http != null and is_instance_valid(_bgm_http):
		return
	_cancel_web_bgm_http()
	var req_id: int = _bgm_req_id
	var http := HTTPRequest.new()
	http.name = "WebBgmFetcher_%d" % req_id
	http.timeout = 20.0
	http.request_completed.connect(_on_bgm_http_completed.bind(http, req_id, res_path))
	add_child(http)
	_bgm_http = http
	var url: String = _get_web_music_url(res_path)
	_bgm_fetching_path = res_path
	var err: int = http.request(url)
	if err != OK:
		_cancel_web_bgm_http()


func _on_bgm_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, req_node: HTTPRequest, req_id: int, fetched: String) -> void:
	if req_node != null and is_instance_valid(req_node):
		req_node.queue_free()
	if _bgm_http == req_node:
		_bgm_http = null
	if req_id != _bgm_req_id:
		return
	_bgm_fetching_path = ""
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and not body.is_empty():
		var ogg_st: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_buffer(body)
		if ogg_st != null:
			ogg_st.loop = true
			_cache_bgm_stream(fetched, ogg_st)
			if fetched == _bgm_desired_path and _is_music_audible() and (not _is_web or _web_audio_unlocked) and _current_bgm != "":
				_switch_desktop_bgm_stream(ogg_st)
	if _bgm_desired_path != "" and _bgm_desired_path != fetched and not _bgm_streams.has(_bgm_desired_path):
		_request_web_bgm(_bgm_desired_path)


## Loads a BGM stream with an LRU eviction cap (WEB_BGM_CACHE_MAX) on Web builds to conserve Safari RAM.
## On Web exports where OGG tracks are lazy-loaded outside index.pck, triggers an async fetch from music/.
func _load_bgm_stream(res_path: String) -> AudioStream:
	if res_path == "":
		return null
	_bgm_desired_path = res_path
	if _bgm_streams.has(res_path):
		_bgm_lru.erase(res_path)
		_bgm_lru.append(res_path)
		return _bgm_streams[res_path]
	if ResourceLoader.exists(res_path):
		var st: AudioStream = load(res_path) as AudioStream
		if st != null:
			_cache_bgm_stream(res_path, st)
		return st
	if _is_web:
		_request_web_bgm(res_path)
	return null


## Starts or crossfades to a named soundtrack cue from BGM_TRACKS, honoring Web unlock and mute state.
func play_bgm(track_name: String) -> void:
	var canonical: String = "menu_title" if track_name == "menu" else track_name
	if canonical in NON_BATTLE_BGM:
		stop_stage_ambience()
	if _current_bgm == canonical and bgm_player != null and bgm_player.playing:
		return

	var info: Dictionary = BGM_TRACKS.get(canonical, {})
	if info.is_empty():
		stop_bgm()
		return

	_current_bgm = canonical
	_climax_active = false
	_bgm_climax_playing = false
	_intensity_target = 0.0

	if _is_web and not _web_audio_unlocked:
		return

	if not _is_music_audible():
		if _use_native_web_bgm:
			_native_bgm_stop()
		for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
			if p != null:
				p.stop()
		return

	if _use_native_web_bgm:
		_native_bgm_play(str(info.get("base", "")))
		return

	var base_st: AudioStream = _load_bgm_stream(str(info.get("base", "")))
	if base_st == null:
		return

	_switch_desktop_bgm_stream(base_st)


func _switch_desktop_bgm_stream(next_st: AudioStream) -> void:
	if next_st == null or bgm_player == null:
		return
	var had_old: bool = bgm_player.playing
	if _is_web:
		# Avoid decoding two simultaneous OGG streams during crossfade on single-threaded Web exports.
		if had_old:
			bgm_player.stop()
			bgm_player.stream = null
		if _fade_base_player != null:
			_fade_base_player.stop()
			_fade_base_player.stream = null
		if _fade_intense_player != null:
			_fade_intense_player.stop()
			_fade_intense_player.stream = null
		_xfade_t = 0.62 if had_old else 1.0
		_fade_old_intensity = 0.0
	elif had_old:
		if _fade_base_player != null:
			_fade_base_player.stop()
			_fade_base_player.stream = null
		if _fade_intense_player != null:
			_fade_intense_player.stop()
			_fade_intense_player.stream = null
		var tmp_b: AudioStreamPlayer = _fade_base_player
		_fade_base_player = bgm_player
		bgm_player = tmp_b
		_fade_old_intensity = _intensity_current
		_xfade_t = 0.0
	else:
		if _fade_base_player != null:
			_fade_base_player.stream = null
		_xfade_t = 1.0
		_fade_old_intensity = 0.0
	if bgm_intense_player != null:
		bgm_intense_player.stop()
		bgm_intense_player.stream = null
	bgm_player.stream = next_st
	bgm_player.pitch_scale = 1.0
	var muf_db: float = lerpf(0.0, -7.5, _muffle_amount) if _is_web else 0.0
	var start_gain: float = sin(_xfade_t * PI * 0.5)
	bgm_player.volume_db = (BASE_BGM_DB + _get_music_vol_db() + muf_db + linear_to_db(maxf(start_gain, 0.0005))) if _xfade_t < 1.0 else (BASE_BGM_DB + _get_music_vol_db() + muf_db)
	bgm_player.play(0.0)


## Stops all active and fading BGM decks and resets intensity/climax tracking.
func stop_bgm() -> void:
	_current_bgm = ""
	_bgm_desired_path = ""
	_cancel_web_bgm_http()
	_native_bgm_stop()
	_climax_active = false
	_bgm_climax_playing = false
	_intensity_target = 0.0
	_intensity_current = 0.0
	_muffled_target = false
	_muffle_amount = 0.0
	_slowmo_target = false
	_slowmo_pitch = 1.0
	_duck_timer = 0.0
	_duck_depth = 0.62
	for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
		if p != null:
			p.stop()
			p.stream = null


## Starts the looping underwater stage ambience bed matching stage_id (0..4).
func play_stage_ambience(stage_id: int) -> void:
	var sid: int = clampi(stage_id, 0, 4)
	if _current_ambience_stage == sid and _ambience_player != null and _ambience_player.playing:
		return
	_current_ambience_stage = sid
	if _is_web and not _web_audio_unlocked:
		return
	# On Android Web, avoid running continuous QOA stream decoders on the single-threaded WASM main thread.
	if _use_native_web_bgm:
		return
	if not _is_sfx_audible() or _ambience_player == null:
		return
	var st: AudioStream = null
	if _ambience_streams.has(sid):
		st = _ambience_streams[sid]
	else:
		if _is_web:
			_ambience_player.stop()
			_ambience_player.stream = null
			_ambience_streams.clear()
		var path: String = str(STAGE_AMBIENCE.get(sid, ""))
		if path != "" and ResourceLoader.exists(path):
			st = load(path) as AudioStream
			if st != null:
				_ambience_streams[sid] = st
	if st == null:
		return
	_ambience_player.stop()
	_ambience_player.stream = st
	_ambience_player.volume_db = BASE_AMBIENCE_DB + _get_sfx_vol_db() + (lerpf(0.0, -6.5, _muffle_amount) if _is_web else 0.0)
	_ambience_player.play(0.0)


## Stops any active underwater stage ambience loop and releases the Web stream reference.
func stop_stage_ambience() -> void:
	_current_ambience_stage = -1
	if _ambience_player != null:
		_ambience_player.stop()
		if _is_web:
			_ambience_player.stream = null


## Releases idle cached Web audio streams (announcer and non-playing BGM) between Arcade stages.
func purge_web_transient_audio() -> void:
	if not _is_web:
		return
	if _announcer_player != null and not _announcer_player.playing:
		_announcer_player.stream = null
		_announcer_streams.clear()
	if _fade_base_player != null and not _fade_base_player.playing:
		_fade_base_player.stream = null
	if _fade_intense_player != null and not _fade_intense_player.playing:
		_fade_intense_player.stream = null
	var keep_list: Array[String] = []
	for path in _bgm_lru:
		var cand_st: AudioStream = _bgm_streams.get(path, null)
		var in_use: bool = false
		if bgm_player != null and bgm_player.stream == cand_st:
			in_use = true
		if _fade_base_player != null and _fade_base_player.stream == cand_st and _fade_base_player.playing:
			in_use = true
		if in_use:
			keep_list.append(path)
		else:
			_bgm_streams.erase(path)
	_bgm_lru = keep_list


## Plays a short musical stinger ("super", "wall_break", "ko") on the dedicated stinger channel.
func play_stinger(key: String) -> void:
	if resim_muted or not _is_sfx_audible() or _stinger_player == null:
		return
	if _is_web and not _web_audio_unlocked:
		return
	var st: AudioStream = null
	if _stinger_streams.has(key):
		st = _stinger_streams[key]
	else:
		var path: String = str(STINGER_CLIPS.get(key, ""))
		if path != "" and ResourceLoader.exists(path):
			st = load(path) as AudioStream
			if st != null:
				_stinger_streams[key] = st
	if st == null:
		return
	_stinger_player.stop()
	_stinger_player.stream = st
	_stinger_player.volume_db = STINGER_DB + _get_sfx_vol_db()
	duck_music(0.55)
	_stinger_player.play(0.0)


## Applies Music/SFX volume sliders and mute toggles immediately across BGM and ambience decks.
func refresh_audio_levels() -> void:
	refresh_bgm_mute()
	if _ambience_player != null and _current_ambience_stage >= 0:
		if not _is_sfx_audible():
			_ambience_player.stop()
		else:
			if not _ambience_player.playing and _ambience_streams.has(_current_ambience_stage):
				_ambience_player.stream = _ambience_streams[_current_ambience_stage]
				_ambience_player.play(0.0)
			_ambience_player.volume_db = BASE_AMBIENCE_DB + _get_sfx_vol_db() + (lerpf(0.0, -6.5, _muffle_amount) if _is_web else 0.0)


## Applies GameState.music_enabled and music_volume immediately, resuming or halting BGM playback cleanly.
func refresh_bgm_mute() -> void:
	if bgm_player == null:
		return
	if _use_native_web_bgm:
		if _is_music_audible() and _current_bgm != "" and _web_audio_unlocked:
			var n_info: Dictionary = BGM_TRACKS.get(_current_bgm, {})
			var n_key: String = "intense" if (_bgm_climax_playing and str(n_info.get("intense", "")) != "") else "base"
			var n_path: String = str(n_info.get(n_key, ""))
			if n_path != "":
				var n_url: String = _get_web_music_url(n_path)
				var n_muf: float = lerpf(0.0, -7.5, _muffle_amount)
				var n_vol: float = clampf(db_to_linear(BASE_BGM_DB + _get_music_vol_db() + n_muf), 0.0, 1.0)
				if n_url == _native_bgm_url:
					_native_bgm_sync(n_vol, _slowmo_pitch)
				else:
					_native_bgm_play(n_path)
		else:
			_native_bgm_stop()
		return
	if _is_music_audible():
		var muffle_db: float = lerpf(0.0, -7.5, _muffle_amount) if _is_web else 0.0
		var tgt_db: float = BASE_BGM_DB + _get_music_vol_db() + muffle_db
		if bgm_player.playing:
			bgm_player.volume_db = tgt_db
		elif _current_bgm != "":
			var info: Dictionary = BGM_TRACKS.get(_current_bgm, {})
			var key_want: String = "intense" if (_bgm_climax_playing and str(info.get("intense", "")) != "") else "base"
			var st: AudioStream = _load_bgm_stream(str(info.get(key_want, "")))
			if st != null:
				bgm_player.stream = st
				bgm_player.pitch_scale = 1.0
				bgm_player.volume_db = tgt_db
				bgm_player.play(0.0)
	else:
		for p in [bgm_player, bgm_intense_player, _fade_base_player, _fade_intense_player]:
			if p != null:
				p.stop()


## Stores normalized combat heat (0.0..1.0) for stage ambience compatibility.
func set_combat_intensity(target: float) -> void:
	_intensity_target = clampf(target, 0.0, 1.0)


## Crossfades between the current stage's standalone Base theme and its standalone Climax composition.
func set_music_climax(active: bool) -> void:
	if resim_muted:
		return
	if active == _climax_active and active == _bgm_climax_playing:
		return
	_climax_active = active
	if _current_bgm == "":
		return
	var info: Dictionary = BGM_TRACKS.get(_current_bgm, {})
	var int_path: String = str(info.get("intense", ""))
	if int_path == "":
		return
	var want_climax: bool = active
	if want_climax == _bgm_climax_playing:
		return
	_bgm_climax_playing = want_climax
	if not _is_music_audible():
		return
	if _is_web and not _web_audio_unlocked:
		return
	var target_path: String = int_path if want_climax else str(info.get("base", ""))
	if _use_native_web_bgm:
		_native_bgm_play(target_path)
		return
	var next_st: AudioStream = _load_bgm_stream(target_path)
	if next_st != null:
		_switch_desktop_bgm_stream(next_st)


## Mutes/muffles BGM subtly (via low-pass filter on Desktop or smooth -7.5 dB BGM / -6.5 dB ambience ramp on Web) while paused.
func set_music_muffled(muffled: bool) -> void:
	_muffled_target = muffled


## Temporarily dips BGM volume for dur seconds so announcer or KO cues stay crisp in the mix.
func duck_music(dur: float = 0.55, depth: float = 0.58) -> void:
	if resim_muted:
		return
	_duck_timer = maxf(_duck_timer, dur)
	_duck_depth = minf(_duck_depth, clampf(depth, 0.28, 0.85))


## Applies a gentle WebAudio-safe pitch dip during slow-motion KO and Super impact beats.
func set_slowmo_audio(active: bool) -> void:
	if resim_muted:
		return
	_slowmo_target = active


## Plays a punchy sub-bass transient sweetener layered under Heavy, Counter, Parry, Guard Crush, and KO impacts.
func play_impact_sweetener(weight: float = 1.0, world_x: float = -1.0) -> void:
	if resim_muted:
		return
	var w_t: float = clampf(weight, 0.0, 1.5) / 1.5
	var p_eff: float = lerpf(1.06, 0.82, w_t)
	var v_db: float = lerpf(-8.0, -2.5, w_t)
	play("sub_impact", 0.0, v_db, p_eff, world_x)


## Plays a voice announcer clip from ANNOUNCER_CLIPS with priority protection and flavor cooldown.
func play_announcer(key: String) -> void:
	if resim_muted or not _is_sfx_audible() or _announcer_player == null:
		return
	if _is_web and not _web_audio_unlocked:
		return
	var path: String = str(ANNOUNCER_CLIPS.get(key, ""))
	if path == "":
		return
	var prio: int = int(ANNOUNCER_PRIORITY.get(key, 1))
	if _announcer_player.playing and prio < _announcer_last_prio:
		return
	if prio <= 2 and _announcer_flavor_cd > 0.0:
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
	_announcer_last_prio = prio
	if prio <= 2:
		_announcer_flavor_cd = 1.4
	_announcer_player.stop()
	_announcer_player.stream = st
	_announcer_player.volume_db = ANNOUNCER_DB + _get_sfx_vol_db()
	duck_music(0.55)
	_announcer_player.play(0.0)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_cached_joypads = Input.get_connected_joypads()


## Triggers controller vibration on player_idx's connected gamepad when available.
func rumble(player_idx: int, weak: float, strong: float, dur: float) -> void:
	if resim_muted or _cached_joypads.is_empty():
		return
	var dev: int = -1
	if player_idx == 0:
		dev = _cached_joypads[0]
	elif GameState.game_mode == GameState.GameMode.VS_PLAYER and _cached_joypads.size() > 1:
		dev = _cached_joypads[1]
	if dev >= 0:
		Input.start_joy_vibration(dev, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), clampf(dur, 0.05, 1.0))


## Maps a fighter species style string to its matching elemental impact SFX key.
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
func play_elemental_hit(style: String, is_heavy: bool, combo_pitch: float = 1.0, world_x: float = -1.0) -> void:
	if resim_muted:
		return
	var key: String = get_elemental_hit_key(style)
	if key == "":
		return
	var pitch_mul: float = 0.85 if style == "titan" else 1.0
	var p_eff: float = clampf(combo_pitch * pitch_mul, 0.82, 1.30)
	play(key, 0.04, -7.0 if is_heavy else -9.5, p_eff, world_x)


## Plays a stylized aquatic vocalization ("attack", "super", "hurt", "victory") mapped by fighter archetype.
func play_vocal(codename: String, kind: String, world_x: float = -1.0) -> void:
	if resim_muted or not _is_sfx_audible():
		return
	if _is_web and not _web_audio_unlocked:
		return
	var info: Dictionary = VOCAL_ARCHETYPE.get(codename, {"arch": "agile", "pitch": 1.0})
	var arch: String = str(info.get("arch", "agile"))
	var base_pitch: float = float(info.get("pitch", 1.0))
	var key: String = "voc_%s_%s" % [arch, kind]
	if not _streams.has(key):
		return
	var is_major: bool = kind in ["super", "victory"]
	var cd_key: String = "%s_%s" % [codename, kind]
	if not is_major and _vocal_cd.has(cd_key):
		return
	if not is_major:
		_vocal_cd[cd_key] = 0.55
	var vol: float = -6.0 if is_major else -8.0
	var p_eff: float = clampf(base_pitch * _sfx_rng.randf_range(0.96, 1.04), 0.70, 1.28)
	play(key, 0.0, vol, p_eff, world_x)


func _resolve_sfx_stream(sfx_name: String) -> AudioStream:
	if _variant_streams.has(sfx_name):
		var arr: Array = _variant_streams[sfx_name]
		if not arr.is_empty():
			var idx: int = int(_variant_cursor.get(sfx_name, 0)) % arr.size()
			_variant_cursor[sfx_name] = (idx + 1) % arr.size()
			return arr[idx] as AudioStream
	return _streams.get(sfx_name, null) as AudioStream


## Plays a pre-baked Foley SFX (or UI tone) with variant rotation, optional pitch override, and Desktop/Web 2D stereo panning.
func play(sfx_name: String, pitch_jitter: float = 0.06, vol_db: float = -6.0, pitch_override: float = -1.0, world_x: float = -1.0) -> void:
	if resim_muted:
		return
	if _is_web and not _web_audio_unlocked:
		return
	if not _is_sfx_audible():
		return
	var st: AudioStream = _resolve_sfx_stream(sfx_name)
	if st == null:
		return
	var final_db: float = vol_db + SFX_MASTER_TRIM_DB + _get_sfx_vol_db()
	var chosen_pitch: float = pitch_override if pitch_override > 0.0 else _sfx_rng.randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)

	if world_x >= 0.0 and not _players_2d.is_empty():
		var chosen_2d: int = _next_player_2d
		for offset in range(_players_2d.size()):
			var cand: int = (_next_player_2d + offset) % _players_2d.size()
			if not _players_2d[cand].playing:
				chosen_2d = cand
				break
		var p2: AudioStreamPlayer2D = _players_2d[chosen_2d]
		_next_player_2d = (chosen_2d + 1) % _players_2d.size()
		if p2.playing:
			p2.stop()
		p2.global_position = Vector2(clampf(world_x, 80.0, 1200.0), 360.0)
		p2.stream = st
		p2.volume_db = final_db
		p2.pitch_scale = chosen_pitch
		p2.play(0.0)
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
	p.stream = st
	p.volume_db = final_db
	p.pitch_scale = chosen_pitch
	p.play(0.0)


func _load_sfx_samples() -> void:
	for k in SFX_FILES.keys():
		var path: String = str(SFX_FILES[k])
		if ResourceLoader.exists(path):
			var st: AudioStream = load(path) as AudioStream
			if st != null:
				_streams[k] = st
	for vk in SFX_VARIANTS.keys():
		var paths: Array = SFX_VARIANTS[vk]
		var loaded: Array[AudioStream] = []
		for vp in paths:
			var p_str: String = str(vp)
			if ResourceLoader.exists(p_str):
				var vst: AudioStream = load(p_str) as AudioStream
				if vst != null:
					loaded.append(vst)
		if not loaded.is_empty():
			_variant_streams[vk] = loaded
			_variant_cursor[vk] = 0
	for sk in STINGER_CLIPS.keys():
		var sp: String = str(STINGER_CLIPS[sk])
		if ResourceLoader.exists(sp):
			var sst: AudioStream = load(sp) as AudioStream
			if sst != null:
				_stinger_streams[sk] = sst
	if not _is_web:
		for aid in STAGE_AMBIENCE.keys():
			var ap: String = str(STAGE_AMBIENCE[aid])
			if ResourceLoader.exists(ap):
				var ast: AudioStream = load(ap) as AudioStream
				if ast != null:
					_ambience_streams[aid] = ast


## Synthesizes tiny crisp UI feedback tones only when pre-baked studio WAV files are missing.
func _generate_ui_sfx() -> void:
	if not _streams.has("ui_move"):
		_streams["ui_move"] = _make_tone(0.06, 520.0, 680.0, 0.35, false, 0.0)
	if not _streams.has("ui_confirm"):
		_streams["ui_confirm"] = _make_chord(0.16, [440.0, 554.0, 659.0], 0.4)
	if not _streams.has("trophy"):
		_streams["trophy"] = _make_chord(0.36, [523.25, 659.25, 783.99, 1046.50, 1318.51], 0.50)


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
			wave = lerpf(wave, _sfx_rng.randf_range(-1.0, 1.0), noise_mix)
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
