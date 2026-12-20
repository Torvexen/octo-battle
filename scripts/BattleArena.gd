class_name BattleArena
extends Node2D
## Orchestrates a full match across Arcade, VS CPU, 2P Local, Training, and Replay modes:
## fixed-step 60Hz combat simulation, edge-input latching, deterministic replay recording/playback,
## fighters, adaptive AI, projectiles, Tentacle Clashes, interactive stage hazards, Wall Break
## transitions, hitstop freeze frames, dynamic camera with screen-shake, VFX, announcer cues, and HUD.

signal request_char_select
signal request_main_menu
signal request_arcade_map(mode: int)

enum Phase { ROUND_INTRO, FIGHTING, STAGE_TRANSITION, ROUND_OVER, MATCH_OVER }

const FIXED_DT: float = 1.0 / 60.0

var stage: StageRenderer
var vfx: VfxManager
var hud: BattleHUD
var cam: Camera2D
var proj_container: Node2D

var p1: Fighter
var p2: Fighter
var ai_ctrl: AIController
var projectiles: Array[Projectile] = []

var phase: int = Phase.ROUND_INTRO
var phase_timer: float = 0.0
var round_num: int = 1
var p1_wins: int = 0
var p2_wins: int = 0
var round_clock: float = 99.0

var hitstop_timer: float = 0.0
var shake_mag: float = 0.0
var slowmo_timer: float = 0.0
var clash_cooldown: float = 0.0
var dramatic_zoom: float = 0.0
var ko_focus_timer: float = 0.0
var ko_focus_pos: Vector2 = Vector2(640.0, 360.0)
var frame_parity: int = 0
var paused: bool = false
var active_stage_id: int = GameState.StageId.CORAL_REEF
var wall_integrity: Array[int] = [2, 2]
var wall_hit_cd: Array[float] = [0.0, 0.0]
var stage_props: Dictionary = {}
var ink_veils: Array[Dictionary] = []
var ink_hazards: Array[Dictionary] = []
var rounds_to_win: int = 2

# Cinematic Wall-Break transition state
var trans_timer: float = 0.0
var trans_duration: float = 1.25
var trans_wall_idx: int = 0
var trans_break_dir: float = 1.0
var trans_attacker: Fighter = null
var trans_victim: Fighter = null
var trans_stage_swapped: bool = false
var trans_landed: bool = false
var trans_target_stage: int = 0

# Training Mode state
var is_training: bool = false
var dummy_jump_timer: float = 1.2
var dummy_idle_timer: float = 0.0
var p1_ink_refill_timer: float = 0.0
var p1_prev_ink: float = 25.0
var training_best_combo: int = 0
var training_last_dmg: int = 0
var input_history: Array[Dictionary] = []
var trials_list: Array[Dictionary] = []
var trial_idx: int = 0
var trials_cleared: Array[bool] = [false, false, false]
var _trial_special_landed: bool = false
var _prev_p1_supers: int = 0

# Arcade state
var is_arcade: bool = false
var is_boss_fight: bool = false
var _had_gold_before_match: bool = false
var _first_strike_awarded: bool = false

# Deterministic Input Replay state
var _sim_accum: float = 0.0
var is_replay_mode: bool = false
var _replay_seed: int = 0
var _rec_p1: PackedInt32Array = PackedInt32Array()
var _rec_p2: PackedInt32Array = PackedInt32Array()
var _replay_cursor: int = 0
var _replay_data: Dictionary = {}
var _replay_f1: PackedInt32Array = PackedInt32Array()
var _replay_f2: PackedInt32Array = PackedInt32Array()
var _rec_meta: Dictionary = {}
var _pending_just_p1: Dictionary = {}
var _pending_just_p2: Dictionary = {}

# Phase 1 Cinematic Post-FX, Foreground Parallax & Lens Ink state
var fg_layer: _ForegroundLayer = null
var post_fx_layer: CanvasLayer = null
var post_fx_rect: ColorRect = null
var post_fx_mat: ShaderMaterial = null
var lens_fx_node: _LensInkCanvas = null
var _shockwaves: Array[Dictionary] = []
var _impact_timer: float = 0.0
var _impact_dur: float = 0.06
var _impact_invert: float = 0.0
var _impact_tint: Color = Color("#fde047")
var _chroma_timer: float = 0.0
var _chroma_peak: float = 0.0
var _chroma_dur: float = 0.22
var _vignette_timer: float = 0.0
var _vignette_peak: float = 0.0
var _vignette_dur: float = 0.35
var _lens_splats: Array[Dictionary] = []
var _hitstop_defender: Fighter = null
var _hitstop_shake_amp: float = 0.0
var _hitstop_osc_t: float = 0.0
var _is_match_ko_slowmo: bool = false

const JUST_INPUT_ACTIONS: Array[String] = ["up", "light", "heavy", "grapple", "special", "super", "dash", "burst", "ink_act", "taunt"]


## Initializes stage, fighters, camera, HUD layers, signal wiring, and starts the match.
func _ready() -> void:
	stage = StageRenderer.new()
	add_child(stage)

	proj_container = Node2D.new()
	add_child(proj_container)

	p1 = Fighter.new()
	p2 = Fighter.new()
	add_child(p1)
	add_child(p2)

	vfx = VfxManager.new()
	add_child(vfx)

	fg_layer = _ForegroundLayer.new()
	fg_layer.z_index = 12
	fg_layer.arena = self
	add_child(fg_layer)

	cam = Camera2D.new()
	cam.position = Vector2(640.0, 360.0)
	cam.enabled = true
	add_child(cam)

	post_fx_layer = CanvasLayer.new()
	post_fx_layer.layer = 2
	add_child(post_fx_layer)

	post_fx_rect = ColorRect.new()
	post_fx_rect.layout_direction = Control.LAYOUT_DIRECTION_LTR
	post_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_fx_rect.visible = false
	var ip_sh := load("res://shaders/impact_post.gdshader") as Shader
	if ip_sh != null:
		post_fx_mat = ShaderMaterial.new()
		post_fx_mat.shader = ip_sh
		post_fx_rect.material = post_fx_mat
	post_fx_layer.add_child(post_fx_rect)

	lens_fx_node = _LensInkCanvas.new()
	lens_fx_node.layout_direction = Control.LAYOUT_DIRECTION_LTR
	lens_fx_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens_fx_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens_fx_node.visible = false
	lens_fx_node.arena = self
	post_fx_layer.add_child(lens_fx_node)

	hud = BattleHUD.new()
	add_child(hud)
	hud.resume_requested.connect(_on_resume)
	hud.rematch_requested.connect(_on_rematch)
	hud.watch_replay_requested.connect(_on_watch_replay)
	hud.char_select_requested.connect(func():
		GameState.replay_playback_active = false
		request_char_select.emit()
	)
	hud.main_menu_requested.connect(func():
		GameState.replay_playback_active = false
		request_main_menu.emit()
	)
	hud.pause_toggle_requested.connect(_toggle_pause)
	hud.cycle_dummy_requested.connect(_cycle_dummy_mode)
	hud.reset_pos_requested.connect(_reset_training_positions)
	hud.next_stage_requested.connect(_on_next_arcade_stage)
	hud.cycle_trial_requested.connect(_cycle_trial)

	for f in [p1, p2]:
		f.attack_hit_attempt.connect(_on_attack_hit_attempt)
		f.spawn_projectile.connect(_on_spawn_projectile)
		f.spawn_vfx.connect(_on_spawn_vfx)
		f.super_triggered.connect(_on_super_triggered)
		f.wall_bounced.connect(_on_wall_bounced)
		f.burst_triggered.connect(_on_burst_triggered)
		f.floor_decal_requested.connect(_on_floor_decal)
		f.ink_veil_requested.connect(_on_ink_veil_requested)
		f.ink_synergy_requested.connect(_on_ink_synergy_requested)
		f.surge_triggered.connect(_on_surge_triggered)
		f.projectile_shield_triggered.connect(_on_projectile_shield)
	p2.boss_phase2_triggered.connect(_on_boss_phase2_triggered)

	_start_new_match()


## Configures a fresh match (or deterministic replay), resetting fighters, AI, stage props, and BGM.
func _start_new_match() -> void:
	paused = false
	_sim_accum = 0.0
	_replay_cursor = 0
	_clear_pending_inputs()
	hud.set_paused_ui(false)
	hud.hide_match_over()
	round_num = 1
	p1_wins = 0
	p2_wins = 0
	_had_gold_before_match = GameState.golden_unlocked

	is_replay_mode = GameState.replay_playback_active and not GameState.pending_replay_data.is_empty()
	if is_replay_mode:
		_replay_data = GameState.pending_replay_data
		_replay_f1 = _replay_data.get("frames_p1", PackedInt32Array())
		_replay_f2 = _replay_data.get("frames_p2", PackedInt32Array())
		_replay_seed = int(_replay_data.get("seed", 1337))
		seed(_replay_seed)
		is_training = false
		is_arcade = false
		is_boss_fight = bool(_replay_data.get("is_boss", false))
		var r_stage: int = int(_replay_data.get("stage_id", GameState.StageId.CORAL_REEF))
		active_stage_id = r_stage
		rounds_to_win = int(_replay_data.get("rounds_to_win", 2))
		hud.is_replay_mode = true
		hud.rounds_to_win = rounds_to_win
		stage.setup(r_stage)
		stage.paused = false
		vfx.paused = false
		hud.paused = false
		SfxPlayer.set_music_muffled(false)
		SfxPlayer.set_combat_intensity(0.0)
		var rep_bgm: String = "boss" if r_stage == GameState.StageId.KRAKEN_THRONE else ("stage_%d" % clampi(r_stage, 0, 2))
		SfxPlayer.play_bgm(rep_bgm)
		SfxPlayer.play_stage_ambience(r_stage)
		var rp1_id: int = int(_replay_data.get("p1_id", 0))
		var rp2_id: int = int(_replay_data.get("p2_id", 1))
		var rp1_pal: int = int(_replay_data.get("p1_pal", 0))
		var rp2_pal: int = int(_replay_data.get("p2_pal", 0))
		var rp2_ai: bool = bool(_replay_data.get("p2_is_ai", true))
		ai_ctrl = null
		p1.setup(0, rp1_id, false, 360.0, 1, rp1_pal, false)
		p2.setup(1, rp2_id, rp2_ai, 920.0, -1, rp2_pal, is_boss_fight)
		if _replay_data.has("p1_max_hp"):
			p1.max_hp = float(_replay_data["p1_max_hp"])
			p1.hp = p1.max_hp
		if _replay_data.has("p2_max_hp"):
			p2.max_hp = float(_replay_data["p2_max_hp"])
			p2.hp = p2.max_hp
		p1.dmg_deal_mult = float(_replay_data.get("p1_dmg_mult", p1.dmg_deal_mult))
		p2.dmg_deal_mult = float(_replay_data.get("p2_dmg_mult", p2.dmg_deal_mult))
		p1.training_dummy_immortal = false
		p2.training_dummy_immortal = false
		p1.active_stage_id = r_stage
		p2.active_stage_id = r_stage
		p1._update_body_shader_uniforms()
		p2._update_body_shader_uniforms()
		hud.bind_fighters(p1, p2)
		_start_round(true)
		return

	hud.is_replay_mode = false
	_replay_seed = int(Time.get_ticks_usec() & 0x7FFFFFFF)
	if _replay_seed == 0:
		_replay_seed = 1337
	seed(_replay_seed)
	_rec_p1.clear()
	_rec_p2.clear()

	is_training = (GameState.game_mode == GameState.GameMode.TRAINING)
	is_arcade = (GameState.game_mode == GameState.GameMode.ARCADE)
	var arc_node: Dictionary = GameState.arcade_current_node
	if is_arcade and arc_node.is_empty():
		GameState.start_arcade_run(GameState.p1_fighter_id)
		arc_node = GameState.arcade_current_node
	is_boss_fight = is_arcade and (bool(arc_node.get("is_boss", false)) or GameState.arcade_stage >= ArcadeData.TOTAL_STAGES - 1)

	var active_stage: int = GameState.stage_id
	var stage_mod: String = ""
	var arc_bgm: String = "stage_%d" % clampi(active_stage, 0, 2)
	if is_arcade:
		active_stage = int(arc_node.get("stage_id", GameState.arcade_stage % 3))
		stage_mod = str(arc_node.get("modifier", ""))
		arc_bgm = str(arc_node.get("bgm", "stage_%d" % clampi(active_stage, 0, 2)))
	active_stage_id = active_stage
	rounds_to_win = GameState.get_effective_rounds_to_win()
	hud.rounds_to_win = rounds_to_win
	stage.setup(active_stage)
	stage.paused = false
	vfx.paused = false
	hud.paused = false
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.set_combat_intensity(0.0)
	var non_arc_bgm: String = "boss" if active_stage == GameState.StageId.KRAKEN_THRONE else ("stage_%d" % clampi(active_stage, 0, 2))
	SfxPlayer.play_bgm(arc_bgm if is_arcade else non_arc_bgm)
	SfxPlayer.play_stage_ambience(active_stage)

	p1.setup(0, GameState.p1_fighter_id, false, 360.0, 1, GameState.p1_palette, false)
	p1.training_dummy_immortal = false

	p2.visible = true
	var p2_is_ai: bool = (GameState.game_mode == GameState.GameMode.VS_AI or is_arcade)
	var p2_fid: int = GameState.p2_fighter_id
	var p2_pal: int = GameState.p2_palette
	var diff_use: int = GameState.ai_difficulty
	var is_sub_boss: bool = false
	var arc_tune: Dictionary = {}
	if is_arcade:
		p2_fid = int(arc_node.get("fighter_id", 1))
		is_sub_boss = bool(arc_node.get("is_sub_boss", false))
		arc_tune = ArcadeData.get_difficulty_tuning(GameState.ai_difficulty, GameState.arcade_stage, is_boss_fight, is_sub_boss)
		diff_use = int(arc_tune["ai_diff"])
		if not is_boss_fight and p2_fid == GameState.p1_fighter_id and p2_pal == GameState.p1_palette:
			p2_pal = 1 if GameState.p1_palette == 0 else 0
	elif p2_fid == GameState.p1_fighter_id and p2_pal == GameState.p1_palette:
		p2_pal = 1 if GameState.p1_palette == 0 else 0

	ai_ctrl = AIController.new(diff_use, is_boss_fight) if p2_is_ai else null
	p2.setup(1, p2_fid, p2_is_ai, 920.0, -1, p2_pal, is_boss_fight)
	p2.ai_difficulty_level = diff_use
	if is_arcade:
		var rel_bonus: Dictionary = ArcadeData.summarize_relic_bonuses(GameState.arcade_relics)
		p1.apply_arcade_modifiers(rel_bonus, stage_mod, 1.0, 1.0, float(arc_tune["p1_bonus_hp"]), float(arc_tune["tentacle_telegraph"]), false, 0.0)
		p2.apply_arcade_modifiers({}, stage_mod, float(arc_tune["hp_mult"]), float(arc_tune["dmg_mult"]), 0.0, float(arc_tune["tentacle_telegraph"]), is_sub_boss, float(arc_tune["boss_hp"]))
	p1.training_dummy_immortal = false
	p2.training_dummy_immortal = is_training
	p1.active_stage_id = active_stage
	p2.active_stage_id = active_stage
	p1._update_body_shader_uniforms()
	p2._update_body_shader_uniforms()
	_rec_meta = {
		"seed": _replay_seed,
		"stage_id": active_stage,
		"p1_id": GameState.p1_fighter_id,
		"p2_id": p2_fid,
		"p1_pal": GameState.p1_palette,
		"p2_pal": p2_pal,
		"p2_is_ai": p2_is_ai,
		"is_boss": is_boss_fight,
		"rounds_to_win": rounds_to_win,
		"p1_max_hp": p1.max_hp,
		"p2_max_hp": p2.max_hp,
		"p1_dmg_mult": p1.dmg_deal_mult,
		"p2_dmg_mult": p2.dmg_deal_mult,
	}

	if is_training:
		p1.ink = Fighter.INK_MAX
		p1_prev_ink = p1.ink
		training_best_combo = 0
		training_last_dmg = 0
		hud.training_best_combo = 0
		hud.training_last_dmg = 0
		input_history.clear()
		trials_list = FighterRoster.get_trials(str(p1.data.get("codename", "titan")))
		trial_idx = 0
		trials_cleared = [false, false, false]
		_trial_special_landed = false
		_prev_p1_supers = 0
		hud.input_history = input_history
		hud.current_trial = trials_list[trial_idx] if not trials_list.is_empty() else {}
		hud.trial_idx = trial_idx
		hud.trials_cleared = trials_cleared

	hud.bind_fighters(p1, p2)
	_start_round(true)


func _on_next_arcade_stage() -> void:
	SfxPlayer.play("ui_confirm", 0.04, -5.0)
	if is_boss_fight or GameState.arcade_pending_ending:
		GameState.arcade_pending_ending = false
		request_arcade_map.emit(ArcadeMapScreen.Mode.ENDING)
	elif GameState.arcade_pending_relic:
		GameState.arcade_pending_relic = false
		request_arcade_map.emit(ArcadeMapScreen.Mode.RELIC)
	else:
		if GameState.arcade_stage < ArcadeData.TOTAL_STAGES - 1:
			GameState.arcade_stage += 1
		request_arcade_map.emit(ArcadeMapScreen.Mode.MAP)


func _on_boss_phase2_triggered(boss: Fighter) -> void:
	hitstop_timer = 0.36
	shake_mag = 16.0
	dramatic_zoom = 0.14
	stage.set_boss_phase2(true)
	SfxPlayer.set_music_climax(true)
	SfxPlayer.play("rage", 0.02, -2.0)
	SfxPlayer.duck_music(0.7)
	vfx.spawn("super_ring", boss.position + Vector2(0.0, -64.0), Color("#f43f5e"))
	vfx.spawn("rage_flame", boss.position + Vector2(0.0, -72.0), Color("#fbbf24"))
	hud.show_banner(GameState.t("boss_phase2"), "", Color("#f43f5e"), 1.6, false)
	if p1 != null and absf(p1.position.x - boss.position.x) < 185.0:
		var push_d: float = 1.0 if p1.position.x >= boss.position.x else -1.0
		p1.velocity.x = push_d * 340.0


func _cycle_trial() -> void:
	if not is_training or trials_list.is_empty():
		return
	trial_idx = (trial_idx + 1) % trials_list.size()
	_trial_special_landed = false
	_prev_p1_supers = p1.stat_supers
	hud.current_trial = trials_list[trial_idx]
	hud.trial_idx = trial_idx
	SfxPlayer.play("ui_move", 0.05, -6.0)


## Resets both fighters, clears active projectiles, resets stage mechanics, and triggers the round intro banner and announcer.
func _start_round(is_first: bool) -> void:
	_sim_accum = 0.0
	_clear_pending_inputs()
	_clear_projectiles()
	_reset_stage_mechanics()
	if stage != null:
		stage.set_transition_visual({})
	if vfx != null:
		vfx.set_transition_tunnel({})
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.set_music_climax(false)
	stage.set_boss_phase2(false)
	SfxPlayer.set_combat_intensity(0.0)
	if ai_ctrl != null:
		ai_ctrl.reset_for_round()
	if cam != null:
		cam.offset = Vector2.ZERO
	p1.reset_for_round(360.0, 1, is_first)
	p2.reset_for_round(920.0, -1, is_first)
	round_clock = 99.0
	hitstop_timer = 0.0
	slowmo_timer = 0.0
	_is_match_ko_slowmo = false
	clash_cooldown = 0.0
	dramatic_zoom = 0.0
	ko_focus_timer = 0.0
	ko_focus_pos = Vector2(640.0, 360.0)
	_first_strike_awarded = false
	_reset_post_fx()
	hud.round_num = round_num
	hud.p1_wins = p1_wins
	hud.p2_wins = p2_wins
	hud.round_timer = round_clock
	if is_training:
		p1.ink = Fighter.INK_MAX
		p1_prev_ink = p1.ink
		phase = Phase.FIGHTING
		phase_timer = 0.0
		hud.show_banner(GameState.t("training_title"), "", Color("#a855f7"), 0.85, false)
		return
	p1.start_round_intro(360.0, -230.0 if is_first else -45.0, 0.72 if is_first else 0.36)
	p2.start_round_intro(920.0, 230.0 if is_first else 45.0, 0.72 if is_first else 0.36)
	phase = Phase.ROUND_INTRO
	phase_timer = 1.45
	var sub_vs: String = ""
	if is_first:
		var k_name: String = "name_he" if GameState.language == "he" else "name_en"
		if GameState.is_rtl():
			sub_vs = str(p2.data[k_name]) + "  " + GameState.t("vs_word") + "  " + str(p1.data[k_name])
		else:
			sub_vs = str(p1.data[k_name]) + "  " + GameState.t("vs_word") + "  " + str(p2.data[k_name])
	var main_banner: String = GameState.t("boss_intro") if (is_boss_fight and is_first) else ("%s %d" % [GameState.t("round"), round_num])
	var b_col: Color = Color("#f43f5e") if (is_boss_fight and is_first) else Color("#38bdf8")
	hud.show_banner(main_banner, sub_vs, b_col, 1.35, is_first)
	SfxPlayer.play("round_bell", 0.02, -5.0)
	SfxPlayer.duck_music(0.6)
	var ann_r: String = "final_round" if (p1_wins == rounds_to_win - 1 and p2_wins == rounds_to_win - 1) else ("round_2" if round_num == 2 else "round_1")
	SfxPlayer.play_announcer(ann_r)


## Frees all active Projectile nodes and clears the arena projectile list.
func _clear_projectiles() -> void:
	for p in projectiles:
		if is_instance_valid(p):
			p.queue_free()
	projectiles.clear()


## Clears active touch holds, restores music low-pass filter, and resets combat intensity on scene exit.
func _exit_tree() -> void:
	GameState.clear_touch_actions()
	SfxPlayer.set_music_muffled(false)
	SfxPlayer.set_combat_intensity(0.0)
	SfxPlayer.stop_stage_ambience()


## Toggles pause across arena, stage, VFX, HUD, and audio bus; clears pending inputs when pausing.
func _toggle_pause() -> void:
	if phase == Phase.MATCH_OVER:
		return
	paused = not paused
	if paused:
		GameState.clear_touch_actions()
		_clear_pending_inputs()
	stage.paused = paused
	vfx.paused = paused
	hud.paused = paused
	SfxPlayer.set_music_muffled(paused)
	hud.set_paused_ui(paused)
	SfxPlayer.play("ui_move", 0.04, -8.0)


func _on_resume() -> void:
	paused = false
	stage.paused = false
	vfx.paused = false
	hud.paused = false
	SfxPlayer.set_music_muffled(false)
	hud.set_paused_ui(false)


func _on_watch_replay() -> void:
	SfxPlayer.play("ui_confirm", 0.04, -5.0)
	var rep: Dictionary = ReplaySystem.load_replay()
	if rep.is_empty():
		return
	GameState.pending_replay_data = rep
	GameState.replay_playback_active = true
	_start_new_match()


## Restarts the current match, consuming an Arcade continue or restarting the run if out of continues.
func _on_rematch() -> void:
	GameState.replay_playback_active = false
	SfxPlayer.play("ui_confirm", 0.04, -6.0)
	if is_arcade and phase == Phase.MATCH_OVER and p2_wins >= rounds_to_win:
		if GameState.arcade_continues > 0:
			GameState.arcade_continues -= 1
			GameState.arcade_continues_used += 1
		else:
			GameState.start_arcade_run(GameState.p1_fighter_id)
			request_arcade_map.emit(ArcadeMapScreen.Mode.MAP)
			return
	_start_new_match()


## Handles pause toggles, pre-substep edge-input latching, hitstop/slow-mo scaling, and fixed-step simulation ticks.
func _process(raw_dt: float) -> void:
	if hud != null and hud.is_confirm_open():
		if Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("game_pause"):
			hud.close_confirm()
		return
	if Input.is_action_just_pressed("game_pause"):
		_toggle_pause()
	elif paused and Input.is_action_just_pressed("ui_cancel"):
		_toggle_pause()

	if paused:
		return

	_step_post_fx(raw_dt)
	_update_dynamic_lights()

	# Always latch 1-frame edge presses (keyboard/gamepad/touch) before hitstop or fixed-step substeps,
	# otherwise 120Hz/144Hz monitors or 60Hz browser frame jitter (<16.67ms) drop inputs silently.
	if phase == Phase.FIGHTING and not is_replay_mode:
		_latch_human_just_inputs(0, _pending_just_p1)
		if not is_training and ai_ctrl == null:
			_latch_human_just_inputs(1, _pending_just_p2)
		GameState.consume_touch_just_pressed()

	var dt: float = minf(raw_dt, 0.033)
	if clash_cooldown > 0.0:
		clash_cooldown = maxf(0.0, clash_cooldown - raw_dt)
	if dramatic_zoom > 0.0:
		dramatic_zoom = maxf(0.0, dramatic_zoom - raw_dt * 0.24)
	if ko_focus_timer > 0.0:
		ko_focus_timer = maxf(0.0, ko_focus_timer - raw_dt)
	if slowmo_timer > 0.0:
		slowmo_timer -= dt
		dt *= (0.26 if _is_match_ko_slowmo else 0.35)
	elif _is_match_ko_slowmo:
		_is_match_ko_slowmo = false

	_update_camera(dt)

	if hitstop_timer > 0.0:
		hitstop_timer -= raw_dt
		if _hitstop_defender != null and is_instance_valid(_hitstop_defender):
			_hitstop_osc_t += raw_dt
			var decay_h: float = clampf(hitstop_timer / 0.12, 0.0, 1.0)
			_hitstop_defender.hitstop_shake_x = sin(_hitstop_osc_t * 95.0) * _hitstop_shake_amp * maxf(0.45, decay_h)
			_hitstop_defender._update_body_shader_uniforms()
			_hitstop_defender._queue_all_redraws()
		if hitstop_timer <= 0.0:
			_clear_hitstop_shake()
		return
	elif _hitstop_defender != null:
		_clear_hitstop_shake()

	# Round state machine
	match phase:
		Phase.ROUND_INTRO:
			phase_timer -= dt
			if not is_replay_mode and phase_timer < 1.05:
				var skip_pressed: bool = Input.is_action_just_pressed("ui_accept") or GameState.is_player_action_just_pressed(0, "light") or GameState.is_player_action_just_pressed(0, "heavy")
				if skip_pressed:
					GameState.consume_touch_just_pressed()
					phase_timer = 0.0
			p1.step_intro_visual(dt)
			p2.step_intro_visual(dt)
			if phase_timer <= 0.0:
				p1.finish_round_intro()
				p2.finish_round_intro()
				phase = Phase.FIGHTING
				hud.show_banner(GameState.t("fight"), "", Color("#ffd166"), 0.85)
				SfxPlayer.play("fight_gong", 0.02, -3.5)
				SfxPlayer.play("ui_confirm", 0.03, -6.0)
				SfxPlayer.play_announcer("fight")

		Phase.FIGHTING:
			if is_training:
				if Input.is_action_just_pressed("train_dummy"):
					_cycle_dummy_mode()
				if Input.is_action_just_pressed("train_reset"):
					_reset_training_positions()
				if Input.is_action_just_pressed("train_trial"):
					_cycle_trial()

			_sim_accum += dt
			var substeps: int = 0
			while _sim_accum >= FIXED_DT and substeps < 3 and phase == Phase.FIGHTING:
				_sim_accum -= FIXED_DT
				substeps += 1
				var f_inp1: Dictionary
				var f_inp2: Dictionary
				if is_replay_mode:
					if _replay_cursor < _replay_f1.size():
						f_inp1 = ReplaySystem.unpack_input(_replay_f1[_replay_cursor])
						f_inp2 = ReplaySystem.unpack_input(_replay_f2[_replay_cursor])
					else:
						f_inp1 = ReplaySystem.unpack_input(0)
						f_inp2 = ReplaySystem.unpack_input(0)
					_replay_cursor += 1
				else:
					f_inp1 = _build_human_tick_input(0, _pending_just_p1)
					if is_training:
						_record_input_history(f_inp1)
						f_inp2 = _sample_dummy_input(FIXED_DT)
					elif ai_ctrl != null:
						f_inp2 = ai_ctrl.compute_input(FIXED_DT, p2, p1, projectiles, stage_props)
					else:
						f_inp2 = _build_human_tick_input(1, _pending_just_p2)
					if not is_training and _rec_p1.size() < ReplaySystem.MAX_REPLAY_FRAMES:
						_rec_p1.append(ReplaySystem.pack_input(f_inp1))
						_rec_p2.append(ReplaySystem.pack_input(f_inp2))
				_step_fighting_tick(FIXED_DT, f_inp1, f_inp2)

		Phase.STAGE_TRANSITION:
			_step_stage_transition(dt)

		Phase.ROUND_OVER:
			phase_timer -= dt
			p1.step_fighter(dt, {}, p2, false)
			p2.step_fighter(dt, {}, p1, false)
			_step_projectiles(dt)
			if phase_timer <= 0.0:
				if p1_wins >= rounds_to_win or p2_wins >= rounds_to_win:
					phase = Phase.MATCH_OVER
					_present_match_over()
				else:
					round_num += 1
					_start_round(false)

		Phase.MATCH_OVER:
			p1.step_fighter(dt, {}, p2, false)
			p2.step_fighter(dt, {}, p1, false)


## Advances a single deterministic 60Hz combat tick: clock, BGM intensity, stage hazards, fighters, clashes, hits, pushboxes, and projectiles.
func _step_fighting_tick(step_dt: float, inp1: Dictionary, inp2: Dictionary) -> void:
	if not is_training:
		round_clock = maxf(0.0, round_clock - step_dt)
	hud.round_timer = round_clock

	var music_intensity: float = 0.0
	if not is_training and (p1.rage_active or p2.rage_active or (p1_wins == rounds_to_win - 1 and p2_wins == rounds_to_win - 1) or round_clock <= 20.0):
		music_intensity = 1.0
	else:
		if maxi(p1.combo_hits, p2.combo_hits) >= 3:
			music_intensity += 0.38
		if p1.ink >= Fighter.INK_MAX or p2.ink >= Fighter.INK_MAX:
			music_intensity += 0.22
		if not is_training and (p1.hp < p1.max_hp * 0.55 or p2.hp < p2.max_hp * 0.55):
			music_intensity += 0.20
		music_intensity = clampf(music_intensity, 0.0, 0.72)
	SfxPlayer.set_combat_intensity(music_intensity)
	if not is_training:
		var is_climax_moment: bool = (
			p1.rage_active or p2.rage_active
			or (p1_wins == rounds_to_win - 1 and p2_wins == rounds_to_win - 1)
			or p1.hp <= p1.max_hp * 0.35 or p2.hp <= p2.max_hp * 0.35
			or round_clock <= 20.0
		)
		if is_climax_moment:
			SfxPlayer.set_music_climax(true)
	if stage != null:
		stage.set_climax_heat(music_intensity)

	inp1["proj_threat"] = _has_incoming_projectile(p1)
	inp2["proj_threat"] = _has_incoming_projectile(p2)
	_step_stage_mechanics(step_dt)
	p1.step_fighter(step_dt, inp1, p2, true)
	p2.step_fighter(step_dt, inp2, p1, true)
	_check_tentacle_clash()
	if hitstop_timer <= 0.0:
		frame_parity = 1 - frame_parity
		if frame_parity == 0:
			p1.emit_active_hit_if_ready(step_dt)
			p2.emit_active_hit_if_ready(step_dt)
		else:
			p2.emit_active_hit_if_ready(step_dt)
			p1.emit_active_hit_if_ready(step_dt)
	_resolve_pushboxes()
	_step_projectiles(step_dt)
	if is_training:
		_update_training_loop(step_dt)
	else:
		_check_round_end()


func _cycle_dummy_mode() -> void:
	GameState.training_dummy_mode = (GameState.training_dummy_mode + 1) % 3
	SfxPlayer.play("ui_move", 0.05, -6.0)


func _reset_training_positions() -> void:
	_clear_projectiles()
	p1.reset_for_round(360.0, 1, true)
	p2.reset_for_round(920.0, -1, true)
	p1.ink = Fighter.INK_MAX
	p1_prev_ink = p1.ink
	SfxPlayer.play("ui_confirm", 0.04, -7.0)


func _sample_dummy_input(dt: float) -> Dictionary:
	var d_inp: Dictionary = {
		"move_x": 0.0, "down": false, "up_just": false, "up_held": false,
		"light_just": false, "heavy_just": false, "grapple_just": false,
		"special_just": false, "super_just": false, "block_held": false,
		"dash_just": false, "tap_dir": 0,
	}
	if GameState.training_dummy_mode == GameState.DummyMode.GUARD:
		d_inp["block_held"] = true
	elif GameState.training_dummy_mode == GameState.DummyMode.JUMP:
		dummy_jump_timer -= dt
		if dummy_jump_timer <= 0.0 and p2.grounded and p2.state == Fighter.State.IDLE:
			d_inp["up_just"] = true
			dummy_jump_timer = 1.65
	return d_inp


func _update_training_loop(dt: float) -> void:
	# Never KO the training dummy; keep HP at least 1 and regen smoothly after combo ends!
	if p2.state == Fighter.State.KO:
		p2.state = Fighter.State.KNOCKDOWN
		p2.state_timer = 0.45
	p2.hp = maxf(1.0, p2.hp)
	p1.hp = p1.max_hp

	if p2.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN, Fighter.State.GRAPPLED, Fighter.State.BLOCKSTUN]:
		dummy_idle_timer = 0.0
	else:
		dummy_idle_timer += dt
		if dummy_idle_timer >= 1.5 and p2.hp < p2.max_hp:
			p2.hp = minf(p2.max_hp, p2.hp + 620.0 * dt)

	# Auto-refill P1 Ink shortly after spending it so Specials & Supers can be practiced freely
	if p1.ink < p1_prev_ink - 1.0:
		p1_ink_refill_timer = 1.15
	p1_prev_ink = p1.ink
	if p1_ink_refill_timer > 0.0:
		p1_ink_refill_timer -= dt
	elif p1.ink < Fighter.INK_MAX:
		p1.ink = minf(Fighter.INK_MAX, p1.ink + 85.0 * dt)

	if p1.combo_hits > training_best_combo:
		training_best_combo = p1.combo_hits
		hud.training_best_combo = training_best_combo
	hud.training_last_dmg = training_last_dmg
	_check_training_trial()


func _record_input_history(inp: Dictionary) -> void:
	var dir_lbl: String = ""
	if bool(inp.get("up_just", false)):
		dir_lbl = "↑"
	elif bool(inp.get("down", false)) and (bool(inp.get("light_just", false)) or bool(inp.get("special_just", false))):
		dir_lbl = "↓+"
	var act: String = ""
	var col: Color = Color("#94a3b8")
	if bool(inp.get("super_just", false)):
		act = "SUPER"
		col = Color("#ffd166")
	elif bool(inp.get("burst_just", false)):
		act = "BURST"
		col = Color("#e879f9")
	elif bool(inp.get("special_just", false)):
		act = dir_lbl + ("SP" if not GameState.is_rtl() else "מיוחד")
		col = Color("#c084fc")
	elif bool(inp.get("grapple_just", false)):
		act = "GRAB" if not GameState.is_rtl() else "לפיתה"
		col = Color("#f472b6")
	elif bool(inp.get("heavy_just", false)):
		act = dir_lbl + ("H" if not GameState.is_rtl() else "חזקה")
		col = Color("#fb923c")
	elif bool(inp.get("light_just", false)):
		act = dir_lbl + ("L" if not GameState.is_rtl() else "קלה")
		col = Color("#38bdf8")
	elif bool(inp.get("dash_just", false)):
		act = "DASH" if not GameState.is_rtl() else "סילון"
		col = Color("#4ade80")
	elif bool(inp.get("taunt_just", false)):
		act = "TAUNT" if not GameState.is_rtl() else "התגרות"
		col = Color("#2dd4bf")
	if act != "":
		input_history.push_front({"label": act, "col": col})
		if input_history.size() > 8:
			input_history.pop_back()
		hud.input_history = input_history


func _check_training_trial() -> void:
	if trials_list.is_empty() or trials_cleared[trial_idx]:
		return
	var tr: Dictionary = trials_list[trial_idx]
	var g_type: String = str(tr.get("goal_type", ""))
	var g_val: int = int(tr.get("goal_val", 1))
	var ok: bool = false
	if g_type == "combo":
		ok = (p1.combo_hits >= g_val)
	elif g_type == "special_hit":
		ok = _trial_special_landed
	elif g_type == "super_or_combo":
		ok = (p1.stat_supers > _prev_p1_supers) or (p1.combo_hits >= g_val)
	if ok:
		trials_cleared[trial_idx] = true
		hud.trials_cleared = trials_cleared
		SfxPlayer.play("trophy", 0.03, -4.0)
		SfxPlayer.rumble(0, 0.5, 0.7, 0.20)
		vfx.spawn("gold_coins", p1.position + Vector2(0.0, -90.0), Color("#ffd166"))
		vfx.spawn("callout", p1.position + Vector2(0.0, -150.0), Color("#4ade80"), GameState.t("trial_clear"))


## Evaluates match result, updates Arcade/persistent records, saves the deterministic replay, and opens the match-over HUD.
func _present_match_over() -> void:
	SfxPlayer.set_combat_intensity(0.0)
	SfxPlayer.play_bgm("victory")
	SfxPlayer.play_announcer("victory")
	var k_name: String = "name_he" if GameState.language == "he" else "name_en"
	var p1_won: bool = (p1_wins >= rounds_to_win)
	var champ: String = str(p1.data[k_name]) if p1_won else str(p2.data[k_name])

	if is_replay_mode:
		var rp1_lbl: String = GameState.t("p1_label")
		var rp2_lbl: String = GameState.t("boss_name") if is_boss_fight else (GameState.t("cpu_short") if p2.is_ai else GameState.t("p2_label"))
		var r_txt: String = "%s: %d %s | %s %d | %s %d\n%s: %d %s | %s %d | %s %d" % [
			rp1_lbl, p1.stat_total_dmg, GameState.t("dmg"),
			GameState.t("max_combo"), p1.stat_max_combo,
			GameState.t("stat_parries"), p1.stat_parries,
			rp2_lbl, p2.stat_total_dmg, GameState.t("dmg"),
			GameState.t("max_combo"), p2.stat_max_combo,
			GameState.t("stat_parries"), p2.stat_parries,
		]
		hud.show_match_over(champ, r_txt, false, GameState.t("replay_badge"), "", "", false, false, true, false, true)
		return

	if not is_training and _rec_p1.size() > 10 and not _rec_meta.is_empty():
		var save_rep: Dictionary = _rec_meta.duplicate()
		save_rep["winner_p1"] = p1_won
		save_rep["frames_p1"] = _rec_p1
		save_rep["frames_p2"] = _rec_p2
		ReplaySystem.save_replay(save_rep)

	GameState.record_combo(maxi(p1.stat_max_combo, p2.stat_max_combo if not is_arcade else 0))

	var show_next: bool = false
	var allow_rematch: bool = true
	var allow_chars: bool = true
	var allow_menu: bool = true
	var confirm_exit: bool = false
	var next_lbl: String = ""
	var rematch_lbl: String = ""
	var extra: String = ""
	if p1_won:
		if is_arcade:
			var cur_node: Dictionary = GameState.arcade_current_node
			var mod_bonus: int = 350 if str(cur_node.get("modifier", "")) != "" else 0
			var hp_bonus: int = int(roundf((p1.hp / maxf(p1.max_hp, 1.0)) * 1000.0))
			var stage_gain: int = 1100 + hp_bonus + mod_bonus + p1.stat_max_combo * 35
			GameState.arcade_score += stage_gain
			GameState.arcade_last_stage_gain = stage_gain
			GameState.arcade_last_stage_combo = p1.stat_max_combo
			GameState.arcade_just_advanced = true
			GameState.arcade_run_max_combo = maxi(GameState.arcade_run_max_combo, p1.stat_max_combo)
			GameState.arcade_run_parries += p1.stat_parries
			GameState.arcade_run_total_dmg += p1.stat_total_dmg
			allow_chars = false
			if is_boss_fight:
				var rank: String = ArcadeData.compute_rank(GameState.arcade_score, GameState.arcade_continues_used, GameState.ai_difficulty)
				GameState.record_arcade_clear(GameState.p1_fighter_id, rank, GameState.arcade_score)
				GameState.arcade_pending_ending = true
				show_next = true
				allow_menu = false
				next_lbl = GameState.t("to_ending")
				SfxPlayer.play("trophy", 0.02, -3.0)
				extra = "%s  |  %s: %s  |  %s: %d" % [GameState.t("arcade_champion"), GameState.t("ending_rank"), rank, GameState.t("score"), GameState.arcade_score]
			else:
				GameState.record_fighter_win(GameState.p1_fighter_id)
				GameState.record_win(false)
				var grants_blessing: bool = ArcadeData.grants_relic_after_stage(GameState.arcade_stage)
				GameState.arcade_pending_relic = grants_blessing
				show_next = true
				confirm_exit = true
				next_lbl = GameState.t("to_relics") if grants_blessing else GameState.t("next_stage")
				extra = "%s %d/%d  |  %s: %d" % [GameState.t("arcade_banner"), GameState.arcade_stage + 1, ArcadeData.TOTAL_STAGES, GameState.t("score"), GameState.arcade_score]
		elif GameState.game_mode == GameState.GameMode.VS_AI:
			GameState.record_fighter_win(GameState.p1_fighter_id)
			GameState.record_win(false)
	else:
		if is_arcade:
			GameState.record_loss()
			if GameState.arcade_continues > 0:
				allow_chars = false
				confirm_exit = true
				rematch_lbl = "%s (%d)" % [GameState.t("continue_btn"), GameState.arcade_continues]
				extra = "%s: %d" % [GameState.t("continues_left"), GameState.arcade_continues]
			else:
				rematch_lbl = GameState.t("restart_arcade")
				extra = GameState.t("game_over_arcade")
		elif GameState.game_mode == GameState.GameMode.VS_AI:
			GameState.record_loss()

	if not _had_gold_before_match and GameState.golden_unlocked:
		if extra != "":
			extra += "\n"
		extra += GameState.t("gold_unlocked")

	var p1_lbl: String = GameState.t("p1_label")
	var p2_lbl: String = GameState.t("boss_name") if is_boss_fight else (GameState.t("cpu_short") if p2.is_ai else GameState.t("p2_label"))
	var st_txt: String = "%s: %d %s | %s %d | %s %d\n%s: %d %s | %s %d | %s %d" % [
		p1_lbl, p1.stat_total_dmg, GameState.t("dmg"),
		GameState.t("max_combo"), p1.stat_max_combo,
		GameState.t("stat_parries"), p1.stat_parries,
		p2_lbl, p2.stat_total_dmg, GameState.t("dmg"),
		GameState.t("max_combo"), p2.stat_max_combo,
		GameState.t("stat_parries"), p2.stat_parries,
	]
	var can_watch_rep: bool = (not is_arcade) and (_rec_p1.size() > 10)
	hud.show_match_over(champ, st_txt, show_next, extra, next_lbl, rematch_lbl, allow_rematch, allow_chars, allow_menu, confirm_exit, can_watch_rep)


func _has_incoming_projectile(target: Fighter) -> bool:
	for p in projectiles:
		if is_instance_valid(p) and p.alive and p.owner_idx != target.player_idx:
			if absf(p.position.x - target.position.x) < 340.0:
				return true
	return false


## Clears all buffered one-frame human action latches for both players.
func _clear_pending_inputs() -> void:
	_pending_just_p1.clear()
	_pending_just_p2.clear()


## Records one-frame "just pressed" edges into dest once per render frame so sub-16.67ms ticks and hitstop never drop taps.
func _latch_human_just_inputs(p_idx: int, dest: Dictionary) -> void:
	for act in JUST_INPUT_ACTIONS:
		if GameState.is_player_action_just_pressed(p_idx, act):
			dest[act + "_just"] = true
	if GameState.is_player_action_just_pressed(p_idx, "left"):
		dest["tap_dir"] = -1
	elif GameState.is_player_action_just_pressed(p_idx, "right"):
		dest["tap_dir"] = 1


## Builds a full fighter input dictionary for one FIXED_DT tick by combining held states with latched edges, then clears pending.
func _build_human_tick_input(p_idx: int, pending: Dictionary) -> Dictionary:
	var left: bool = GameState.is_player_action_pressed(p_idx, "left")
	var right: bool = GameState.is_player_action_pressed(p_idx, "right")
	var inp: Dictionary = {
		"move_x": (-1.0 if left else 0.0) + (1.0 if right else 0.0),
		"down": GameState.is_player_action_pressed(p_idx, "down"),
		"up_held": GameState.is_player_action_pressed(p_idx, "up"),
		"block_held": GameState.is_player_action_pressed(p_idx, "block"),
		"tap_dir": int(pending.get("tap_dir", 0)),
	}
	for act in JUST_INPUT_ACTIONS:
		var key: String = act + "_just"
		inp[key] = bool(pending.get(key, false))
	pending.clear()
	return inp


## Separates overlapping fighters along X while allowing throws and Mirage shadow dashes to pass cleanly.
func _resolve_pushboxes() -> void:
	if p1.state in [Fighter.State.GRAPPLE_HOLD, Fighter.State.GRAPPLED] or p2.state in [Fighter.State.GRAPPLE_HOLD, Fighter.State.GRAPPLED]:
		return
	if (p1.state == Fighter.State.JET_DASH and str(p1.data.get("codename", "")) == "mirage") or (p2.state == Fighter.State.JET_DASH and str(p2.data.get("codename", "")) == "mirage"):
		return
	var min_sep: float = 68.0
	var dx: float = p2.position.x - p1.position.x
	var dy: float = absf(p2.position.y - p1.position.y)
	if absf(dx) < min_sep and dy < 88.0:
		var push: float = (min_sep - absf(dx)) * 0.5
		var sgn: float = 1.0 if dx >= 0.0 else -1.0
		p1.position.x = clampf(p1.position.x - sgn * push, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
		p2.position.x = clampf(p2.position.x + sgn * push, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)


## Detects simultaneous overlapping strikes and resolves Tentacle Clash winners by move arm count (+2 arms wins outright).
func _check_tentacle_clash() -> void:
	if clash_cooldown > 0.0:
		return
	if p1.state != Fighter.State.ATTACK_ACTIVE or p2.state != Fighter.State.ATTACK_ACTIVE:
		return
	if p1.multi_hits_left <= 0 or p2.multi_hits_left <= 0:
		return
	if bool(p1.current_move.get("is_grapple", false)) or bool(p2.current_move.get("is_grapple", false)):
		return
	var hb1: Rect2 = p1.get_active_hitbox_world()
	var hb2: Rect2 = p2.get_active_hitbox_world()
	if hb1.size.x > 0.0 and hb2.size.x > 0.0 and hb1.intersects(hb2):
		clash_cooldown = 0.35
		var p1_arms: int = int(p1.current_move.get("arms_used", 2))
		var p2_arms: int = int(p2.current_move.get("arms_used", 2))
		p1.multi_hits_left = 0
		p2.multi_hits_left = 0
		p1.cancel_window = true
		p2.cancel_window = true
		var dir_x: float = 1.0 if p2.position.x >= p1.position.x else -1.0
		if p1_arms >= p2_arms + 2:
			p1.velocity.x = -dir_x * 120.0
			p2.velocity.x = dir_x * 340.0
			p2.apply_entangle(2.0, 1)
			hitstop_timer = 0.08
			slowmo_timer = 0.0
		elif p2_arms >= p1_arms + 2:
			p1.velocity.x = -dir_x * 340.0
			p2.velocity.x = dir_x * 120.0
			p1.apply_entangle(2.0, 1)
			hitstop_timer = 0.08
			slowmo_timer = 0.0
		else:
			p1.velocity.x = -dir_x * 260.0
			p2.velocity.x = dir_x * 260.0
			p1.state = Fighter.State.IDLE
			p2.state = Fighter.State.IDLE
			p1.current_move = {}
			p2.current_move = {}
			p1.ink = minf(Fighter.INK_MAX, p1.ink + 8.0)
			p2.ink = minf(Fighter.INK_MAX, p2.ink + 8.0)
			hitstop_timer = 0.13
			slowmo_timer = 0.12
		var mid: Vector2 = p1.get_strike_visual_point().lerp(p2.get_strike_visual_point(), 0.5)
		vfx.spawn("super_ring", mid, Color("#ffd166"))
		vfx.spawn("counter_flash", mid, Color("#ffd166"))
		vfx.spawn("callout", mid + Vector2(0.0, -78.0), Color("#ffd166"), GameState.t("clash"))
		_trigger_impact_frame(0.050, Color("#ffd166"), false, 0.010)
		_trigger_shockwave(mid, 0.028, 0.56, 0.30)
		stage.scatter_wildlife(mid, 1.15)
		SfxPlayer.play("clash", 0.05, -3.0, -1.0, mid.x)
		SfxPlayer.rumble(0, 0.5, 0.7, 0.16)
		SfxPlayer.rumble(1, 0.5, 0.7, 0.16)
		shake_mag = 12.0
		dramatic_zoom = 0.10


func _on_burst_triggered(attacker: Fighter) -> void:
	var opp: Fighter = p2 if attacker == p1 else p1
	if opp == null:
		return
	var dx: float = opp.position.x - attacker.position.x
	if absf(dx) < 235.0:
		var push_dir: float = 1.0 if dx >= 0.0 else -1.0
		opp.velocity = Vector2(push_dir * 480.0, -240.0)
		opp.grounded = false
		opp.state = Fighter.State.HITSTUN
		opp.state_timer = 0.24
		opp.current_move = {}
		opp.combo_hits = 0
		opp.combo_damage = 0
		opp.combo_display_timer = 0.0
		hitstop_timer = 0.08
		shake_mag = 14.0
		dramatic_zoom = 0.10
		SfxPlayer.rumble(opp.player_idx, 0.6, 0.8, 0.22)


func _on_floor_decal(x_pos: float, kind: String, col: Color) -> void:
	stage.add_floor_decal(x_pos, kind, col)


func _on_wall_bounced(fighter: Fighter) -> void:
	SfxPlayer.rumble(fighter.player_idx, 0.4, 0.7, 0.16)
	hitstop_timer = 0.055
	shake_mag = 11.0
	var wall_idx: int = 0 if fighter.position.x < 640.0 else 1
	var atk: Fighter = p2 if fighter == p1 else p1
	_apply_wall_impact(fighter, atk, wall_idx)


func _spawn_ink_pool(fighter: Fighter, world_pos: Vector2, dur: float = 5.5) -> void:
	ink_veils.append({
		"owner_idx": fighter.player_idx,
		"codename": str(fighter.data.get("codename", "")),
		"pos": Vector2(clampf(world_pos.x, Fighter.LEFT_WALL + 40.0, Fighter.RIGHT_WALL - 40.0), Fighter.FLOOR_Y - 12.0),
		"radius": 132.0,
		"age": 0.0,
		"duration": dur,
		"owner_inside": true,
		"ink_col": fighter.data["colors"]["ink"],
		"accent_col": fighter.data["colors"]["accent"],
	})
	if ink_veils.size() > 3:
		ink_veils.remove_at(0)
	vfx.set_ink_veils(ink_veils)
	stage.set_interactive_state(stage_props, ink_veils)


func _on_ink_veil_requested(fighter: Fighter) -> void:
	fighter.in_ink_veil = true
	var is_mirage: bool = (str(fighter.data.get("codename", "")) == "mirage")
	_spawn_ink_pool(fighter, Vector2(fighter.position.x, Fighter.FLOOR_Y - 12.0), 6.2 if is_mirage else 5.5)
	var lw: float = 0.0
	var rw: float = 0.0
	if wall_integrity[0] == 1:
		lw = clampf(1.0 - (minf(p1.position.x, p2.position.x) - Fighter.LEFT_WALL) / 145.0, 0.0, 1.0)
	if wall_integrity[1] == 1:
		rw = clampf(1.0 - (Fighter.RIGHT_WALL - maxf(p1.position.x, p2.position.x)) / 145.0, 0.0, 1.0)
	stage.set_wall_proximity_warn(lw, rw)


## Consumes the owning fighter's nearest Ink Pool to unleash a balanced character-unique elemental synergy.
func _on_ink_synergy_requested(fighter: Fighter) -> void:
	var best_idx: int = -1
	var best_dist: float = 155.0
	for i in range(ink_veils.size()):
		var v: Dictionary = ink_veils[i]
		if int(v.get("owner_idx", -1)) == fighter.player_idx:
			var d: float = absf(fighter.position.x - Vector2(v["pos"]).x)
			if d <= best_dist:
				best_dist = d
				best_idx = i
	if best_idx < 0:
		return
	var pool: Dictionary = ink_veils[best_idx]
	ink_veils.remove_at(best_idx)
	vfx.set_ink_veils(ink_veils)
	stage.set_interactive_state(stage_props, ink_veils)

	var vpos: Vector2 = Vector2(pool["pos"])
	var opp: Fighter = p2 if fighter == p1 else p1
	var cname: String = str(fighter.data.get("codename", "titan"))
	var pwr: float = float(fighter.data.get("power_mult", 1.0))
	var acc: Color = fighter.data["colors"]["accent"]
	var drk: Color = fighter.data["colors"]["ink"]
	vfx.spawn("ink_burst", vpos + Vector2(0.0, -34.0), drk)
	vfx.spawn("callout", vpos + Vector2(0.0, -138.0), acc, GameState.t("ink_syn_" + cname))
	SfxPlayer.play("ink_synergy", 0.04, -3.0, 1.0, vpos.x)
	SfxPlayer.play_elemental_hit(str(fighter.data.get("style", "")), false, 1.05, vpos.x)

	match cname:
		"titan":
			var p_q := Projectile.new()
			p_q.setup(fighter.player_idx, "shockwave", Vector2(vpos.x + float(fighter.facing) * 32.0, Fighter.FLOOR_Y - 22.0), Vector2(float(fighter.facing) * 460.0, 0.0), 54.0 * pwr, 38.0, acc, drk, 1, 1.1, false, false, false)
			_on_spawn_projectile(p_q)
			stage.add_floor_decal(vpos.x, "crack", acc)
			_trigger_shockwave(vpos, 0.018, 0.38, 0.24)
		"spark":
			ink_hazards.append({"kind": "volt_puddle", "owner_idx": fighter.player_idx, "pos": vpos, "radius": 115.0, "age": 0.0, "life": 1.25, "dmg": 42.0 * pwr, "hit_done": false})
			if ink_hazards.size() > 2:
				ink_hazards.remove_at(0)
			vfx.set_ink_hazards(ink_hazards)
			vfx.spawn("hit_electric", vpos + Vector2(0.0, -24.0), Color("#38bdf8"))
		"mirage":
			vfx.spawn("ink_burst", fighter.position + Vector2(0.0, -48.0), acc)
			fighter.position.x = clampf(fighter.position.x + float(fighter.facing) * 195.0, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
			if opp != null:
				fighter.facing = 1 if opp.position.x >= fighter.position.x else -1
			fighter.camo_alpha = 0.35
			vfx.spawn("ink_burst", fighter.position + Vector2(0.0, -48.0), drk)
		"cloud":
			fighter.velocity.y = -520.0
			fighter.grounded = false
			fighter.air_flaps_left = int(fighter.data.get("air_flaps", 2))
			fighter.air_dashes_left = int(fighter.data.get("air_dash", 1))
			vfx.spawn("bubble_pop", vpos + Vector2(0.0, -26.0), acc)
			vfx.spawn("hit_water", vpos + Vector2(0.0, -26.0), Color("#bae6fd"))
		"zephyr":
			if opp != null and opp.state != Fighter.State.KO and opp.invuln_timer <= 0.0:
				var dx_z: float = vpos.x - opp.position.x
				if absf(dx_z) <= 340.0 and absf(dx_z) > 12.0:
					opp.velocity.x += signf(dx_z) * 320.0
			vfx.spawn("hit_air", vpos + Vector2(0.0, -48.0), acc)
		"terra":
			var tx: float = clampf(opp.position.x if opp != null else vpos.x + float(fighter.facing) * 120.0, vpos.x - 140.0, vpos.x + 140.0)
			tx = clampf(tx, Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0)
			var p_t := Projectile.new()
			p_t.setup(fighter.player_idx, "earth_spire", Vector2(tx, Fighter.FLOOR_Y - 10.0), Vector2.ZERO, 56.0 * pwr, 32.0, acc, drk, 1, 0.72, false, false, false)
			_on_spawn_projectile(p_t)
			vfx.spawn("hit_earth", Vector2(tx, Fighter.FLOOR_Y - 24.0), acc)
		"blaze":
			ink_hazards.append({"kind": "steam_cloud", "owner_idx": fighter.player_idx, "pos": vpos, "radius": 120.0, "age": 0.0, "life": 1.20, "dmg": 38.0 * pwr, "hit_done": false})
			if ink_hazards.size() > 2:
				ink_hazards.remove_at(0)
			vfx.set_ink_hazards(ink_hazards)
			vfx.spawn("hit_fire", vpos + Vector2(0.0, -34.0), Color("#fb923c"))
		"aqua":
			fighter.ink = minf(Fighter.INK_MAX, fighter.ink + 14.0)
			fighter.trait_value = minf(100.0, fighter.trait_value + 25.0)
			fighter.velocity.x += float(fighter.facing) * 240.0
			vfx.spawn("hit_water", vpos + Vector2(0.0, -28.0), Color("#38bdf8"))
		_: # kraken
			if opp != null and opp.grounded and absf(opp.position.x - vpos.x) <= 190.0:
				opp.ink_slow_timer = maxf(opp.ink_slow_timer, 1.1)
			vfx.spawn("hit_void", vpos + Vector2(0.0, -36.0), acc)


## Resolves melee/grapple hit attempts against stage props and the defender hurtbox, driving VFX, SFX, and hitstop.
func _on_attack_hit_attempt(attacker: Fighter, move_data: Dictionary, hitbox_world: Rect2) -> void:
	var defender: Fighter = p2 if attacker == p1 else p1
	# Check for simultaneous Tentacle Clash before resolving damage!
	if clash_cooldown <= 0.0 and defender.state == Fighter.State.ATTACK_ACTIVE and defender.multi_hits_left > 0:
		if not bool(move_data.get("is_grapple", false)) and not bool(defender.current_move.get("is_grapple", false)):
			var def_hb: Rect2 = defender.get_active_hitbox_world()
			if def_hb.size.x > 0.0 and hitbox_world.intersects(def_hb):
				_check_tentacle_clash()
				return

	_check_stage_props_hit_by_rect(hitbox_world, attacker, defender, bool(move_data.get("heavy", false)) or bool(move_data.get("is_super", false)) or bool(move_data.get("is_special", false)))

	if not hitbox_world.intersects(defender.get_hurtbox_world()):
		return

	var kb_dir: float = float(attacker.facing)
	if bool(move_data.get("centered", false)):
		kb_dir = 1.0 if defender.position.x >= attacker.position.x else -1.0
	var kb_vec: Vector2 = move_data.get("knockback", Vector2(200.0, 0.0))

	var res: Dictionary = defender.receive_hit(
		float(move_data.get("damage", 45.0)),
		kb_dir,
		kb_vec,
		float(move_data.get("hitstun", 0.28)),
		float(move_data.get("blockstun", 0.16)),
		bool(move_data.get("heavy", false)),
		bool(move_data.get("is_super", false)),
		bool(move_data.get("is_grapple", false)),
		bool(move_data.get("venom", false)),
		bool(move_data.get("ink_debuff", false)),
		bool(move_data.get("knockdown", false)),
		attacker,
		bool(move_data.get("burn", false)),
		bool(move_data.get("guard_crush", false)),
		int(move_data.get("hit_height", Fighter.HitHeight.MID)),
		float(move_data.get("starter_scale", 1.0))
	)

	var outcome: String = str(res["result"])
	if outcome == "miss":
		return

	if outcome == "teched":
		hitstop_timer = 0.07
		shake_mag = 6.0
		return

	if outcome == "parried":
		attacker.multi_hits_left = 0
		attacker.cancel_window = false
		attacker.velocity.x = -kb_dir * 180.0
		attacker.apply_entangle(3.0, 2)
		hitstop_timer = 0.09
		shake_mag = 7.0
		dramatic_zoom = 0.08
		return

	attacker.notify_hit_connected(outcome == "grappled", defender)

	# Corner Pushback: if defender is pinned at the wall, recoil the attacker cleanly!
	var near_left_wall: bool = defender.position.x <= Fighter.LEFT_WALL + 26.0 and kb_dir < 0.0
	var near_right_wall: bool = defender.position.x >= Fighter.RIGHT_WALL - 26.0 and kb_dir > 0.0
	if (near_left_wall or near_right_wall) and outcome in ["hit", "blocked"] and not bool(move_data.get("pull_in", false)):
		attacker.velocity.x = -kb_dir * clampf(absf(kb_vec.x) * 0.65, 110.0, 260.0)
	if (near_left_wall or near_right_wall) and outcome in ["hit", "ko"] and (bool(move_data.get("heavy", false)) or bool(move_data.get("is_super", false)) or bool(move_data.get("knockdown", false))):
		_apply_wall_impact(defender, attacker, 0 if near_left_wall else 1)

	# Sync hit spark directly with striking tentacle tip!
	var tip_pt: Vector2 = attacker.get_strike_visual_point()
	var hit_pt: Vector2 = tip_pt.lerp(defender.get_hurtbox_world().get_center(), 0.42)
	if outcome == "hit" or outcome == "ko":
		if is_training:
			training_last_dmg = int(res.get("damage", 0))
			if bool(move_data.get("is_special", false)) or str(move_data.get("tag", "")).begins_with("special_"):
				_trial_special_landed = true
		var is_heavy: bool = bool(move_data.get("heavy", false))
		var is_super: bool = bool(move_data.get("is_super", false))
		var combo_pitch: float = 1.0 + minf(float(maxi(attacker.combo_hits - 1, 0)) * 0.06, 0.42)
		var atk_style: String = str(attacker.data.get("style", ""))
		SfxPlayer.play(str(move_data.get("sfx", "light_hit")), 0.04, -1.5 if is_heavy else -4.0, combo_pitch, hit_pt.x)
		SfxPlayer.play_elemental_hit(atk_style, is_heavy, combo_pitch, hit_pt.x)
		var is_counter: bool = bool(res.get("counter", false))
		var is_gc: bool = bool(move_data.get("guard_crush", false))
		if is_counter:
			SfxPlayer.play("counter_hit", 0.03, -4.5, -1.0, hit_pt.x)
		if is_gc:
			SfxPlayer.play("guard_crush", 0.04, -2.5, 1.0, hit_pt.x)
		elif (not is_training) and (not _first_strike_awarded) and outcome == "hit":
			_first_strike_awarded = true
		if is_heavy or is_super or outcome == "ko":
			SfxPlayer.play_vocal(str(defender.data.get("codename", "")), "hurt", defender.position.x)
		SfxPlayer.rumble(defender.player_idx, 0.7 if outcome == "ko" else (0.45 if is_heavy else 0.2), 0.9 if outcome == "ko" else (0.65 if is_heavy else 0.25), 0.28 if outcome == "ko" else (0.14 if is_heavy else 0.08))
		var elem_vfx: String = ""
		match atk_style:
			"air": elem_vfx = "hit_air"
			"earth", "titan": elem_vfx = "hit_earth"
			"fire": elem_vfx = "hit_fire"
			"water": elem_vfx = "hit_water"
			"blue_ringed": elem_vfx = "hit_electric"
			"mimic", "dumbo": elem_vfx = "hit_ink"
			"kraken": elem_vfx = "hit_void"
		defender.trigger_element_reaction(atk_style, 0.42 if is_heavy else 0.28)
		if elem_vfx != "":
			vfx.spawn(elem_vfx, hit_pt, attacker.data["colors"]["accent"])
		if is_heavy or is_super or elem_vfx == "":
			vfx.spawn("hit_heavy" if is_heavy else "hit_light", hit_pt, attacker.data["colors"]["accent"])
		if is_gc:
			vfx.spawn("guard_crush_burst", hit_pt, Color("#fb7185"))
			_trigger_impact_frame(0.055, Color("#fb7185"), false, 0.008)
			_trigger_shockwave(hit_pt, 0.018, 0.36, 0.24)
			stage.scatter_wildlife(hit_pt, 1.0)
		elif is_heavy and is_counter:
			vfx.spawn("counter_flash", hit_pt, Color("#fde047"))
			_trigger_impact_frame(0.050, Color("#fde047"), false, 0.007)
			_trigger_shockwave(hit_pt, 0.024, 0.42, 0.26)
			stage.scatter_wildlife(hit_pt, 1.0)
		elif is_heavy or is_super:
			stage.scatter_wildlife(hit_pt, 0.75)
			if is_super:
				_trigger_shockwave(hit_pt, 0.022, 0.48, 0.28)
		# Passive Ink Pool splash on heavy/special hits (4.5s cooldown per fighter, max 3 pools)
		if outcome == "hit" and (is_heavy or bool(move_data.get("is_special", false))) and not is_super and attacker.ink_drop_cd <= 0.0:
			attacker.ink_drop_cd = 4.5
			_spawn_ink_pool(attacker, Vector2(defender.position.x, Fighter.FLOOR_Y - 12.0), 5.5)
		# Cinematic Super Finisher Beat on the final hit of melee multi-hit Supers!
		if is_super and attacker.multi_hits_left == 0 and outcome == "hit":
			_trigger_super_finisher(attacker, defender, hit_pt)
		hitstop_timer = 0.14 if outcome == "ko" else (0.08 if is_super else (0.06 if is_heavy else 0.032))
		_begin_hitstop_shake(defender, 7.5 if (outcome == "ko" or is_super) else (5.5 if is_heavy else 3.2))
		shake_mag = 18.0 if outcome == "ko" else (12.0 if is_heavy else 5.0)
		if outcome == "ko":
			var atk_wins_after: int = (p1_wins + 1) if attacker == p1 else (p2_wins + 1)
			var is_match_ko: bool = (not is_training) and (atk_wins_after >= rounds_to_win)
			stage.trigger_ko_finish(hit_pt, attacker.data["colors"]["accent"])
			stage.scatter_wildlife(hit_pt, 1.4)
			_trigger_impact_frame(0.085 if is_match_ko else 0.055, attacker.data["colors"]["accent"], is_match_ko, 0.016 if is_match_ko else 0.010)
			_trigger_shockwave(hit_pt, 0.038 if is_match_ko else 0.026, 0.85, 0.42)
			_trigger_lens_ink(attacker.data["colors"]["ink"], 7 if is_match_ko else 4)
			ko_focus_timer = 0.95 if is_match_ko else 0.78
			ko_focus_pos = hit_pt
			hitstop_timer = 0.20 if is_match_ko else 0.18
			SfxPlayer.duck_music(0.95)
			SfxPlayer.play("ko_finish", 0.02, -1.5, -1.0, hit_pt.x)
			if is_match_ko:
				SfxPlayer.play_stinger("ko")
				SfxPlayer.play_announcer("dramatic_finish")
			elif attacker != null and attacker.hp >= attacker.max_hp:
				SfxPlayer.play_announcer("perfect")
			else:
				SfxPlayer.play_announcer("ko")
			_is_match_ko_slowmo = is_match_ko
			slowmo_timer = 1.15 if is_match_ko else 0.95
			dramatic_zoom = 0.30 if is_match_ko else 0.24
			shake_mag = 22.0
	elif outcome == "blocked" or outcome == "armor":
		if outcome == "blocked":
			attacker.on_blaze_block_pressure()
		hitstop_timer = 0.035
		shake_mag = 4.0


func _on_spawn_projectile(proj: Projectile) -> void:
	proj_container.add_child(proj)
	projectiles.append(proj)


func _on_spawn_vfx(kind: String, pos: Vector2, col: Color, txt: String) -> void:
	vfx.spawn(kind, pos, col, txt)


func _on_super_triggered(attacker: Fighter) -> void:
	hitstop_timer = 0.34
	shake_mag = 12.0
	dramatic_zoom = 0.16
	var sup_pt: Vector2 = attacker.position + Vector2(0.0, -56.0)
	_trigger_shockwave(sup_pt, 0.030, 0.72, 0.36)
	_trigger_impact_frame(0.075, attacker.data["colors"]["accent"], false, 0.012)
	_trigger_lens_ink(attacker.data["colors"]["ink"], 5)
	stage.scatter_wildlife(sup_pt, 1.35)
	SfxPlayer.duck_music(0.95)
	SfxPlayer.rumble(attacker.player_idx, 0.5, 0.8, 0.26)
	stage.trigger_super_flash(attacker.data["colors"]["accent"])
	SfxPlayer.play_stinger("super")
	SfxPlayer.play_vocal(str(attacker.data.get("codename", "")), "super", attacker.position.x)
	hud.trigger_super_cutin(attacker)


func _on_surge_triggered(attacker: Fighter) -> void:
	hitstop_timer = 0.075
	slowmo_timer = 0.16
	shake_mag = 9.0
	dramatic_zoom = 0.08
	SfxPlayer.rumble(attacker.player_idx, 0.4, 0.65, 0.16)


func _on_projectile_shield(attacker: Fighter, radius: float) -> void:
	var shield_c: Vector2 = attacker.position + Vector2(float(attacker.facing) * 36.0, -56.0)
	for proj in projectiles:
		if is_instance_valid(proj) and proj.alive and proj.owner_idx != attacker.player_idx and proj.kind != "super_wave" and proj.kind != "abyss_tentacle":
			if proj.position.distance_to(shield_c) <= radius + proj.radius:
				proj.alive = false
				vfx.spawn("bubble_pop", proj.position, attacker.data["colors"]["accent"])
				SfxPlayer.play("bubble", 0.08, -7.0, 1.35)


## Updates projectile movement, stage prop interactions, Aqua slide evasions, blocks/parries, elemental traits, and KO finishes.
func _step_projectiles(dt: float) -> void:
	var p1_free_proj: bool = false
	var p2_free_proj: bool = false
	var i: int = projectiles.size() - 1
	while i >= 0:
		var proj: Projectile = projectiles[i]
		if not is_instance_valid(proj) or not proj.alive:
			if is_instance_valid(proj):
				if not proj.hit_target and proj.position.x > 40.0 and proj.position.x < 1240.0:
					var exp_vfx: String = ""
					match proj.kind:
						"fireball": exp_vfx = "hit_fire"
						"boulder": exp_vfx = "hit_earth"
						"earth_spire", "shockwave": exp_vfx = "land_puff"
						"tornado": exp_vfx = "hit_air"
						"tidal_wave", "super_wave": exp_vfx = "hit_water"
						"ink_cloud", "ink_blade", "ink_clone", "void_orb", "abyss_tentacle": exp_vfx = "ink_burst"
						"volt_mine": exp_vfx = "proj_explode_electric"
						"bubble": exp_vfx = "bubble_pop"
					if exp_vfx != "":
						vfx.spawn(exp_vfx, proj.position, proj.color_main)
				proj.queue_free()
			projectiles.remove_at(i)
			i -= 1
			continue

		if proj.is_free_shot and proj.kind != "ink_clone":
			if proj.owner_idx == 0:
				p1_free_proj = true
			elif proj.owner_idx == 1:
				p2_free_proj = true

		proj.step(dt)
		if proj.just_bounced:
			vfx.spawn("hit_earth", Vector2(proj.position.x, Fighter.FLOOR_Y - 4.0), proj.color_main)
			SfxPlayer.play("wall_bounce", 0.12, -12.0, 1.3)
		var p_rect := Rect2(proj.position.x - proj.radius, proj.position.y - proj.radius, proj.radius * 2.0, proj.radius * 2.0)
		if proj.kind == "abyss_tentacle":
			p_rect = Rect2(proj.position.x - proj.radius, Fighter.FLOOR_Y - 178.0, proj.radius * 2.0, 178.0)
		elif proj.kind == "geyser":
			p_rect = Rect2(proj.position.x - proj.radius, Fighter.FLOOR_Y - 196.0, proj.radius * 2.0, 196.0)
		elif proj.kind == "earth_spire":
			p_rect = Rect2(proj.position.x - proj.radius, Fighter.FLOOR_Y - 142.0, proj.radius * 2.0, 142.0)

		var target: Fighter = p2 if proj.owner_idx == 0 else p1
		var owner_f: Fighter = p1 if proj.owner_idx == 0 else p2
		_check_stage_props_hit_by_rect(p_rect, owner_f, target, true)
		if proj.can_hit():
			var hb: Rect2 = target.get_hurtbox_world()
			if p_rect.intersects(hb):
				var is_sup: bool = (proj.kind == "super_wave")
				var is_ground_hazard: bool = proj.kind in ["earth_spire", "geyser", "shockwave", "abyss_tentacle"]
				var target_sliding: bool = (not is_sup and not is_ground_hazard and str(target.data.get("codename", "")) == "aqua" and target.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE] and str(target.current_move.get("tag", "")) == "water_slide")
				if target_sliding:
					target.on_aqua_evade_projectile()
					i -= 1
					continue
				var kb_dir: float = signf(proj.velocity.x)
				if kb_dir == 0.0:
					var src_x: float = proj.position.x if proj.kind == "abyss_tentacle" else owner_f.position.x
					kb_dir = 1.0 if target.position.x >= src_x else -1.0
				var res: Dictionary = target.receive_hit(
					proj.damage,
					kb_dir,
					proj.knockback,
					proj.hitstun,
					0.18,
					true,
					is_sup,
					false,
					proj.applies_venom,
					proj.applies_ink_debuff,
					is_sup,
					owner_f,
					proj.applies_burn
				)
				var p_out: String = str(res["result"])
				if p_out != "miss":
					proj.on_hit_registered()
					if p_out == "parried":
						hitstop_timer = 0.07
						shake_mag = 5.0
					elif p_out == "blocked" or p_out == "armor":
						if p_out == "blocked":
							owner_f.on_blaze_block_pressure()
						hitstop_timer = 0.035
						shake_mag = 4.0
					else:
						owner_f.on_projectile_hit_connected(proj.kind)
						if is_training:
							training_last_dmg = int(res.get("damage", 0))
							if owner_f == p1 and proj.kind in ["ink_cloud", "ink_clone", "volt_mine", "ink_blade", "shockwave", "geyser", "tornado", "boulder", "earth_spire", "fireball", "tidal_wave"]:
								_trial_special_landed = true
						if proj.kind == "ink_clone":
							vfx.spawn("callout", proj.position + Vector2(0.0, -68.0), Color("#2ec4b6"), GameState.t("decoy_boom"))
						var pvfx: String = "hit_heavy"
						if proj.kind in ["ink_cloud", "ink_clone", "ink_blade"]:
							pvfx = "hit_ink"
						elif proj.kind in ["void_orb", "abyss_tentacle"]:
							pvfx = "hit_void"
						elif proj.kind == "volt_mine":
							pvfx = "proj_explode_electric"
						elif proj.kind == "bubble":
							pvfx = "bubble_pop"
						elif proj.kind == "tornado":
							pvfx = "hit_air"
						elif proj.kind in ["boulder", "earth_spire"]:
							pvfx = "hit_earth"
						elif proj.kind == "fireball":
							pvfx = "hit_fire"
						elif proj.kind in ["tidal_wave", "geyser", "super_wave"]:
							pvfx = "hit_water"
						vfx.spawn(pvfx, proj.position, proj.color_main)
						if pvfx != "hit_heavy" and pvfx != "hit_ink" and pvfx != "hit_void" and pvfx != "proj_explode_electric":
							vfx.spawn("hit_heavy", proj.position, proj.color_main)
						SfxPlayer.play("ink_splat" if proj.kind in ["ink_cloud", "ink_clone", "void_orb", "abyss_tentacle"] else "heavy_hit", 0.08, -2.5, -1.0, proj.position.x)
						if owner_f != null:
							var p_style: String = str(owner_f.data.get("style", ""))
							SfxPlayer.play_elemental_hit(p_style, true, 1.0, proj.position.x)
							target.trigger_element_reaction(p_style, 0.34)
						if proj.kind == "super_wave" and proj.hits_remaining <= 0 and owner_f != null and p_out == "hit":
							_trigger_super_finisher(owner_f, target, proj.position)
						if bool(res.get("counter", false)):
							SfxPlayer.play("counter_hit", 0.03, -4.5, -1.0, proj.position.x)
						elif (not is_training) and (not _first_strike_awarded) and p_out == "hit":
							_first_strike_awarded = true
						SfxPlayer.play_vocal(str(target.data.get("codename", "")), "hurt", target.position.x)
						SfxPlayer.rumble(target.player_idx, 0.4, 0.6, 0.14)
						shake_mag = 10.0 if is_sup else 6.0
						if p_out == "ko":
							var k_acc: Color = owner_f.data["colors"]["accent"] if owner_f != null else proj.color_main
							var k_ink: Color = owner_f.data["colors"]["ink"] if owner_f != null else Color("#1b1336")
							var p_wins_after: int = (p1_wins + 1) if owner_f == p1 else (p2_wins + 1)
							var p_is_match_ko: bool = (not is_training) and (p_wins_after >= rounds_to_win)
							stage.trigger_ko_finish(proj.position, k_acc)
							stage.scatter_wildlife(proj.position, 1.4)
							_trigger_impact_frame(0.085 if p_is_match_ko else 0.055, k_acc, p_is_match_ko, 0.016 if p_is_match_ko else 0.010)
							_trigger_shockwave(proj.position, 0.038 if p_is_match_ko else 0.026, 0.85, 0.42)
							_trigger_lens_ink(k_ink, 7 if p_is_match_ko else 4)
							ko_focus_timer = 0.95 if p_is_match_ko else 0.78
							ko_focus_pos = proj.position
							hitstop_timer = 0.20 if p_is_match_ko else 0.18
							SfxPlayer.duck_music(0.95)
							SfxPlayer.play("ko_finish", 0.02, -1.5, -1.0, proj.position.x)
							if p_is_match_ko:
								SfxPlayer.play_stinger("ko")
								SfxPlayer.play_announcer("dramatic_finish")
							elif owner_f != null and owner_f.hp >= owner_f.max_hp:
								SfxPlayer.play_announcer("perfect")
							else:
								SfxPlayer.play_announcer("ko")
							_is_match_ko_slowmo = p_is_match_ko
							slowmo_timer = 1.15 if p_is_match_ko else 0.95
							dramatic_zoom = 0.30 if p_is_match_ko else 0.24
							shake_mag = 22.0
		i -= 1
	if p1 != null:
		p1.free_proj_active = p1_free_proj
	if p2 != null:
		p2.free_proj_active = p2_free_proj


## Checks KO or clock expiration and transitions into ROUND_OVER with winner pose and HUD announcement.
func _check_round_end() -> void:
	var p1_dead: bool = (p1.hp <= 0.0)
	var p2_dead: bool = (p2.hp <= 0.0)
	var time_up: bool = (round_clock <= 0.0)
	if not p1_dead and not p2_dead and not time_up:
		return

	phase = Phase.ROUND_OVER
	phase_timer = 2.4
	var k_name: String = "name_he" if GameState.language == "he" else "name_en"

	if p1_dead and p2_dead:
		hud.show_banner(GameState.t("draw"), "", Color("#cbd5e1"), 2.1)
	elif p2_dead or (time_up and (p1.hp / p1.max_hp) > (p2.hp / p2.max_hp)):
		p1_wins += 1
		p1.state = Fighter.State.VICTORY
		var is_perf_1: bool = (not time_up) and (p1.hp >= p1.max_hp)
		SfxPlayer.play_vocal(str(p1.data.get("codename", "")), "victory", p1.position.x)
		var main_b: String = GameState.t("time_over") if time_up else (GameState.t("perfect") if is_perf_1 else GameState.t("ko"))
		hud.show_banner(main_b, str(p1.data[k_name]) + " " + GameState.t("wins"), Color("#38bdf8"), 2.2)
	elif p1_dead or (time_up and (p2.hp / p2.max_hp) > (p1.hp / p1.max_hp)):
		p2_wins += 1
		p2.state = Fighter.State.VICTORY
		var is_perf_2: bool = (not time_up) and (p2.hp >= p2.max_hp)
		SfxPlayer.play_vocal(str(p2.data.get("codename", "")), "victory", p2.position.x)
		var main_b: String = GameState.t("time_over") if time_up else (GameState.t("perfect") if is_perf_2 else GameState.t("ko"))
		hud.show_banner(main_b, str(p2.data[k_name]) + " " + GameState.t("wins"), Color("#f43f5e"), 2.2)
	else:
		hud.show_banner(GameState.t("draw"), "", Color("#cbd5e1"), 2.1)

	hud.p1_wins = p1_wins
	hud.p2_wins = p2_wins


## Smoothly tracks both fighters (with touch-screen upward framing offset and KO zoom focus) and applies screen shake via cam.offset.
func _update_camera(dt: float) -> void:
	if p1 == null or p2 == null:
		return
	var is_touch: bool = GameState.is_touch_active()
	var target_x: float = (p1.position.x + p2.position.x) * 0.5
	var mid_x: float = clampf(target_x, 475.0, 805.0) if is_touch else clampf(target_x, 560.0, 720.0)
	if ko_focus_timer > 0.0:
		var focus_w: float = clampf(ko_focus_timer / 0.78, 0.0, 1.0) * 0.48
		mid_x = lerpf(mid_x, clampf(ko_focus_pos.x, 520.0, 760.0), focus_w)
	var dist: float = absf(p1.position.x - p2.position.x)
	var base_zoom: float = clampf(1.12 - dist * 0.00022, 0.94, 1.09) if is_touch else clampf(1.12 - dist * 0.00018, 0.98, 1.10)
	var target_zoom: float = base_zoom + dramatic_zoom
	var shake_off := Vector2.ZERO
	if shake_mag > 0.2:
		shake_off = Vector2(randf_range(-shake_mag, shake_mag), randf_range(-shake_mag, shake_mag))
		shake_mag = lerpf(shake_mag, 0.0, clampf(dt * 14.0, 0.0, 1.0))
	else:
		shake_mag = 0.0

	var z: float = lerpf(cam.zoom.x, target_zoom, clampf(dt * 5.0, 0.0, 1.0))
	var zoom_y_bias: float = lerpf(436.0, 456.0, clampf((z - 0.94) / 0.18, 0.0, 1.0)) if is_touch else 360.0
	cam.position = cam.position.lerp(Vector2(mid_x, zoom_y_bias), clampf(dt * 7.0, 0.0, 1.0))
	cam.offset = shake_off
	cam.zoom = Vector2(z, z)
	stage.set_camera_x(cam.position.x)
	if fg_layer != null:
		fg_layer.queue_redraw()


## Resets wall integrity ([2, 2]), active Ink Veils, and stage-specific interactive props for the current arena.
func _reset_stage_mechanics() -> void:
	wall_integrity = [2, 2]
	wall_hit_cd = [0.0, 0.0]
	ink_veils.clear()
	ink_hazards.clear()
	match active_stage_id:
		GameState.StageId.CORAL_REEF:
			stage_props = {
				"type": "vents",
				"items": [
					{"x": 340.0, "state": "idle", "timer": 2.4},
					{"x": 940.0, "state": "idle", "timer": 5.6},
				],
			}
		GameState.StageId.SUNKEN_TEMPLE:
			stage_props = {
				"type": "pillars",
				"items": [
					{"x": 260.0, "hp": 2, "hit_cd": 0.0},
					{"x": 1020.0, "hp": 2, "hit_cd": 0.0},
				],
			}
		GameState.StageId.ABYSSAL_TRENCH:
			stage_props = {
				"type": "current",
				"state": "idle",
				"timer": 4.8,
				"dir": 1,
			}
		GameState.StageId.KRAKEN_THRONE:
			stage_props = {
				"type": "crystals",
				"items": [
					{"x": 300.0, "ready": true, "recharge": 0.0, "hit_cd": 0.0},
					{"x": 980.0, "ready": true, "recharge": 0.0, "hit_cd": 0.0},
				],
			}
	if stage != null:
		stage.set_wall_cracks(0, 0)
		stage.set_interactive_state(stage_props, ink_veils)
	if vfx != null:
		vfx.set_ink_veils(ink_veils)
		vfx.set_ink_hazards(ink_hazards)


## Advances Ink Veils, wall proximity warnings, and stage hazards (vents, currents, pillar/crystal cooldowns).
func _step_stage_mechanics(dt: float) -> void:
	wall_hit_cd[0] = maxf(0.0, wall_hit_cd[0] - dt)
	wall_hit_cd[1] = maxf(0.0, wall_hit_cd[1] - dt)

	# 1. Step active Ink Veils and update fighter cloak & synergy-ready states
	p1.in_ink_veil = false
	p1.in_enemy_veil = false
	p2.in_ink_veil = false
	p2.in_enemy_veil = false
	var v_i: int = ink_veils.size() - 1
	while v_i >= 0:
		var veil: Dictionary = ink_veils[v_i]
		veil["age"] = float(veil["age"]) + dt
		veil["owner_inside"] = false
		if float(veil["age"]) >= float(veil["duration"]):
			ink_veils.remove_at(v_i)
		else:
			var vpos := Vector2(veil["pos"])
			var vrad: float = float(veil["radius"])
			var own_i: int = int(veil["owner_idx"])
			for f in [p1, p2]:
				if f.state != Fighter.State.KO and absf(f.position.x - vpos.x) <= vrad and absf((f.position.y - 50.0) - vpos.y) <= vrad:
					if f.player_idx == own_i:
						f.in_ink_veil = true
						veil["owner_inside"] = true
					else:
						f.in_enemy_veil = true
		v_i -= 1

	# 1b. Step elemental Ink Synergy hazards (Spark volt puddles / Blaze scalding steam clouds)
	var hz_i: int = ink_hazards.size() - 1
	while hz_i >= 0:
		var hz: Dictionary = ink_hazards[hz_i]
		hz["age"] = float(hz["age"]) + dt
		if float(hz["age"]) >= float(hz["life"]):
			ink_hazards.remove_at(hz_i)
		elif not bool(hz.get("hit_done", false)):
			var h_own: int = int(hz["owner_idx"])
			var atk_h: Fighter = p1 if h_own == 0 else p2
			var tgt_h: Fighter = p2 if h_own == 0 else p1
			var hpos := Vector2(hz["pos"])
			var hrad: float = float(hz["radius"])
			if tgt_h != null and tgt_h.state != Fighter.State.KO and tgt_h.invuln_timer <= 0.0:
				if absf(tgt_h.position.x - hpos.x) <= hrad and tgt_h.position.y >= Fighter.FLOOR_Y - 125.0:
					hz["hit_done"] = true
					var is_volt: bool = (str(hz["kind"]) == "volt_puddle")
					var kbd: float = 1.0 if tgt_h.position.x >= hpos.x else -1.0
					var hres: Dictionary = tgt_h.receive_hit(
						float(hz["dmg"]), kbd, Vector2(kbd * 120.0, 0.0),
						0.22, 0.14, false, false, false, is_volt, false, false, atk_h, not is_volt
					)
					if str(hres.get("result", "miss")) in ["hit", "ko"]:
						if not is_volt:
							tgt_h.burn_timer = maxf(tgt_h.burn_timer, 2.2)
						vfx.spawn("hit_electric" if is_volt else "hit_fire", tgt_h.position + Vector2(0.0, -48.0), Color("#38bdf8") if is_volt else Color("#fb923c"))
						SfxPlayer.play("light_hit", 0.05, -4.0, 1.2 if is_volt else 0.9, tgt_h.position.x)
		hz_i -= 1
	if vfx != null:
		vfx.set_ink_hazards(ink_hazards)

	# 2. Step signature interactive stage element
	var st_type: String = str(stage_props.get("type", ""))
	if st_type == "vents":
		for vent in stage_props.get("items", []):
			vent["timer"] = float(vent["timer"]) - dt
			var vst: String = str(vent["state"])
			if float(vent["timer"]) <= 0.0:
				if vst == "idle":
					vent["state"] = "telegraph"
					vent["timer"] = 1.25
				elif vst == "telegraph":
					vent["state"] = "active"
					vent["timer"] = 1.15
					SfxPlayer.play("bubble", 0.08, -6.0, 0.92, float(vent["x"]))
				else:
					vent["state"] = "idle"
					vent["timer"] = 4.6
			if str(vent["state"]) == "active":
				var vx: float = float(vent["x"])
				for f in [p1, p2]:
					if f.state != Fighter.State.KO and f.state != Fighter.State.GRAPPLED and f.state != Fighter.State.GRAPPLE_HOLD and f.vent_cooldown <= 0.0:
						if absf(f.position.x - vx) < 42.0 and f.position.y > Fighter.FLOOR_Y - 175.0:
							f.velocity.y = -670.0
							f.grounded = false
							f.vent_cooldown = 0.65
							if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN]:
								f.state_timer = maxf(f.state_timer, 0.45)
							elif f.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH_ANCHOR]:
								f.state = Fighter.State.AIRBORNE
							SfxPlayer.play("bubble", 0.06, -5.0, 1.30)
							vfx.spawn("hit_water", Vector2(vx, Fighter.FLOOR_Y - 26.0), Color("#38bdf8"))
							vfx.spawn("callout", Vector2(vx, f.position.y - 120.0), Color("#38bdf8"), GameState.t("vent_lift_call"))
	elif st_type == "pillars":
		var items: Array = stage_props.get("items", [])
		for p_i in range(items.size()):
			var pil: Dictionary = items[p_i]
			pil["hit_cd"] = maxf(0.0, float(pil["hit_cd"]) - dt)
			if int(pil["hp"]) > 0 and float(pil["hit_cd"]) <= 0.0:
				var px_i: float = float(pil["x"])
				for f in [p1, p2]:
					if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and absf(f.velocity.x) > 140.0 and absf(f.position.x - px_i) < 38.0:
						var opp_f: Fighter = p2 if f == p1 else p1
						_damage_temple_pillar(p_i, 2, opp_f, f)
						break
	elif st_type == "current":
		stage_props["timer"] = float(stage_props["timer"]) - dt
		var cst: String = str(stage_props["state"])
		if float(stage_props["timer"]) <= 0.0:
			if cst == "idle":
				stage_props["state"] = "telegraph"
				stage_props["timer"] = 1.6
			elif cst == "telegraph":
				stage_props["state"] = "active"
				stage_props["timer"] = 3.2
				SfxPlayer.play("jet_dash", 0.08, -7.0, 0.78)
				vfx.spawn("callout", Vector2(640.0, 235.0), Color("#38bdf8"), GameState.t("current_surge_call"))
			else:
				stage_props["state"] = "idle"
				stage_props["timer"] = 5.8
				stage_props["dir"] = -int(stage_props.get("dir", 1))
		if str(stage_props["state"]) == "active":
			var cdir: float = float(stage_props.get("dir", 1))
			for f in [p1, p2]:
				if f.state != Fighter.State.KO and not (f.state in [Fighter.State.WALL_CLING, Fighter.State.GRAPPLED, Fighter.State.GRAPPLE_HOLD]):
					var anchor_resist: float = 0.40 if f.state == Fighter.State.CROUCH_ANCHOR else 1.0
					f.position.x = clampf(f.position.x + cdir * 95.0 * anchor_resist * dt, Fighter.LEFT_WALL, Fighter.RIGHT_WALL)
			for pr in projectiles:
				if is_instance_valid(pr) and pr.alive and absf(pr.velocity.x) > 10.0:
					pr.velocity.x = clampf(pr.velocity.x + cdir * 140.0 * dt, -920.0, 920.0)
	elif st_type == "crystals":
		var citems: Array = stage_props.get("items", [])
		for c_i in range(citems.size()):
			var cry: Dictionary = citems[c_i]
			cry["hit_cd"] = maxf(0.0, float(cry["hit_cd"]) - dt)
			if not bool(cry["ready"]):
				cry["recharge"] = float(cry["recharge"]) - dt
				if float(cry["recharge"]) <= 0.0:
					cry["recharge"] = 0.0
					cry["ready"] = true
			elif float(cry["hit_cd"]) <= 0.0:
				var cx: float = float(cry["x"])
				for f in [p1, p2]:
					if f.state in [Fighter.State.HITSTUN, Fighter.State.KNOCKDOWN] and absf(f.velocity.x) > 140.0 and absf(f.position.x - cx) < 42.0:
						var opp_f: Fighter = p2 if f == p1 else p1
						_detonate_throne_crystal(c_i, opp_f, f)
						break

	vfx.set_ink_veils(ink_veils)
	var lw: float = 0.0
	var rw: float = 0.0
	if wall_integrity[0] == 1:
		lw = clampf(1.0 - (minf(p1.position.x, p2.position.x) - Fighter.LEFT_WALL) / 145.0, 0.0, 1.0)
	if wall_integrity[1] == 1:
		rw = clampf(1.0 - (Fighter.RIGHT_WALL - maxf(p1.position.x, p2.position.x)) / 145.0, 0.0, 1.0)
	stage.set_wall_proximity_warn(lw, rw)
	stage.set_interactive_state(stage_props, ink_veils)


func _check_stage_props_hit_by_rect(rect: Rect2, attacker: Fighter, defender: Fighter, can_trigger: bool) -> void:
	if not can_trigger or stage_props.is_empty():
		return
	var st_type: String = str(stage_props.get("type", ""))
	if st_type == "pillars":
		var items: Array = stage_props.get("items", [])
		for i in range(items.size()):
			var pil: Dictionary = items[i]
			if int(pil["hp"]) > 0 and float(pil["hit_cd"]) <= 0.0:
				var px_i: float = float(pil["x"])
				var p_box := Rect2(px_i - 26.0, Fighter.FLOOR_Y - 190.0, 52.0, 190.0)
				if rect.intersects(p_box):
					_damage_temple_pillar(i, 1, attacker, defender)
	elif st_type == "crystals":
		var items: Array = stage_props.get("items", [])
		for i in range(items.size()):
			var cry: Dictionary = items[i]
			if bool(cry["ready"]) and float(cry["hit_cd"]) <= 0.0:
				var cx: float = float(cry["x"])
				var c_box := Rect2(cx - 32.0, Fighter.FLOOR_Y - 120.0, 64.0, 88.0)
				if rect.intersects(c_box):
					_detonate_throne_crystal(i, attacker, defender)


func _damage_temple_pillar(idx: int, dmg_hits: int, attacker: Fighter, victim: Fighter) -> void:
	var items: Array = stage_props.get("items", [])
	if idx < 0 or idx >= items.size():
		return
	var pil: Dictionary = items[idx]
	if int(pil["hp"]) <= 0:
		return
	pil["hp"] = maxi(0, int(pil["hp"]) - dmg_hits)
	pil["hit_cd"] = 0.35
	var px_i: float = float(pil["x"])
	vfx.spawn("hit_earth", Vector2(px_i, Fighter.FLOOR_Y - 82.0), Color("#2dd4bf"))
	SfxPlayer.play("wall_bounce", 0.06, -3.0, 1.05 if int(pil["hp"]) > 0 else 0.78, px_i)
	shake_mag = maxf(shake_mag, 8.0 if int(pil["hp"]) > 0 else 15.0)
	if int(pil["hp"]) == 0:
		stage.trigger_pillar_shatter_fx(px_i)
		stage.add_floor_decal(px_i, "crack", Color("#2dd4bf"))
		SfxPlayer.play("pillar_shatter", 0.04, -2.5, -1.0, px_i)
		vfx.spawn("super_ring", Vector2(px_i, Fighter.FLOOR_Y - 72.0), Color("#fbbf24"))
		vfx.spawn("callout", Vector2(px_i, Fighter.FLOOR_Y - 158.0), Color("#fbbf24"), GameState.t("pillar_break_call"))
		if victim != null and victim.state != Fighter.State.KO and absf(victim.position.x - px_i) <= 135.0:
			var kb_d: float = 1.0 if victim.position.x >= px_i else -1.0
			victim.receive_hit(55.0, kb_d, Vector2(260.0, -290.0), 0.42, 0.20, true, false, false, false, false, true, attacker)


func _detonate_throne_crystal(idx: int, attacker: Fighter, victim: Fighter) -> void:
	var items: Array = stage_props.get("items", [])
	if idx < 0 or idx >= items.size():
		return
	var cry: Dictionary = items[idx]
	if not bool(cry["ready"]):
		return
	cry["ready"] = false
	cry["recharge"] = 8.0
	cry["hit_cd"] = 0.40
	var cx: float = float(cry["x"])
	vfx.spawn("ink_burst", Vector2(cx, Fighter.FLOOR_Y - 76.0), Color("#a855f7"))
	vfx.spawn("super_ring", Vector2(cx, Fighter.FLOOR_Y - 76.0), Color("#fbbf24"))
	vfx.spawn("callout", Vector2(cx, Fighter.FLOOR_Y - 154.0), Color("#c084fc"), GameState.t("crystal_burst_call"))
	SfxPlayer.play("ink_splat", 0.04, -2.0, 0.90, cx)
	shake_mag = maxf(shake_mag, 13.0)
	if victim != null and victim.state != Fighter.State.KO and absf(victim.position.x - cx) <= 145.0:
		var kb_d: float = 1.0 if victim.position.x >= cx else -1.0
		victim.receive_hit(60.0, kb_d, Vector2(280.0, -260.0), 0.40, 0.20, true, false, false, false, true, false, attacker)


## Damages a boundary wall on wall-bounce/impact: first hit cracks the wall; second hit triggers a cinematic Wall Break transition.
func _apply_wall_impact(victim: Fighter, attacker: Fighter, wall_idx: int) -> void:
	if victim == null or phase != Phase.FIGHTING:
		return
	if wall_hit_cd[wall_idx] > 0.0:
		return
	wall_hit_cd[wall_idx] = 0.50
	wall_integrity[wall_idx] = maxi(0, wall_integrity[wall_idx] - 1)
	var wall_x: float = Fighter.LEFT_WALL if wall_idx == 0 else Fighter.RIGHT_WALL
	var impact_y: float = clampf(victim.position.y - 58.0, 180.0, Fighter.FLOOR_Y - 40.0)
	if wall_integrity[wall_idx] == 1:
		stage.set_wall_cracks(2 - wall_integrity[0], 2 - wall_integrity[1])
		stage.trigger_wall_hit_fx(wall_idx, false, impact_y)
		stage.scatter_wildlife(Vector2(wall_x, impact_y), 0.95)
		_trigger_shockwave(Vector2(wall_x, impact_y), 0.018, 0.50, 0.28)
		SfxPlayer.play("wall_bounce", 0.04, -2.0, 0.85, wall_x)
		SfxPlayer.play("counter_hit", 0.03, -5.0, -1.0, wall_x)
		vfx.spawn("hit_earth", Vector2(wall_x, victim.position.y - 60.0), Color("#ffd166"))
		vfx.spawn("callout", Vector2(wall_x + (135.0 if wall_idx == 0 else -135.0), 275.0), Color("#ffd166"), GameState.t("wall_crack_call"))
		return

	# WALL BREAK! Enter 3-Beat Cinematic Stage Transition (Shatter -> Underwater Tunnel -> New Arena Crash)
	if attacker != null:
		attacker.grant_wall_break_momentum(8.0)
	var break_dir: float = -1.0 if wall_idx == 0 else 1.0
	var away_dir: float = -break_dir
	victim.receive_hit(65.0, away_dir, Vector2(320.0, -240.0), 0.55, 0.20, true, false, false, false, false, true, attacker)
	stage.trigger_wall_hit_fx(wall_idx, true, impact_y)
	stage.scatter_wildlife(Vector2(wall_x, impact_y), 1.5)
	_trigger_shockwave(Vector2(wall_x, impact_y), 0.032, 0.72, 0.36)
	_trigger_impact_frame(0.065, Color("#38bdf8"), true, 0.014)
	hitstop_timer = 0.16
	slowmo_timer = 0.0
	shake_mag = 22.0
	dramatic_zoom = 0.24
	SfxPlayer.play("wall_break_boom", 0.02, -1.5, -1.0, wall_x)
	SfxPlayer.play("clash", 0.03, -2.0, 0.82, wall_x)
	SfxPlayer.play_stinger("wall_break")
	SfxPlayer.play_announcer("wall_break")
	SfxPlayer.rumble(0, 0.8, 1.0, 0.30)
	SfxPlayer.rumble(1, 0.8, 1.0, 0.30)
	vfx.spawn("super_ring", Vector2(wall_x, victim.position.y - 58.0), Color("#ffd166"))
	vfx.spawn("hit_earth", Vector2(wall_x, victim.position.y - 58.0), Color("#38bdf8"))
	hud.show_banner(GameState.t("wall_break_call"), GameState.t("momentum_tag") + "!", Color("#ffd166"), 1.35, false)

	phase = Phase.STAGE_TRANSITION
	trans_timer = 0.0
	trans_wall_idx = wall_idx
	trans_break_dir = break_dir
	trans_attacker = attacker
	trans_victim = victim
	trans_stage_swapped = false
	trans_landed = false
	trans_target_stage = active_stage_id if is_boss_fight else (0 if active_stage_id >= GameState.StageId.KRAKEN_THRONE else ((active_stage_id + 1) % 3))


## Drives the 3-beat Wall Break cutscene (wall launch -> underwater tunnel travel & stage swap -> landing impact).
func _step_stage_transition(dt: float) -> void:
	trans_timer += dt
	if p1 != null:
		p1.step_cutscene_visual(dt)
	if p2 != null:
		p2.step_cutscene_visual(dt)
	var prog: float = clampf(trans_timer / trans_duration, 0.0, 1.0)
	var t_col: Color = Color("#a855f7") if is_boss_fight else Color("#38bdf8")
	var tun_info: Dictionary = {"active": true, "prog": prog, "dir": trans_break_dir, "col": t_col}
	stage.set_transition_visual(tun_info)
	vfx.set_transition_tunnel(tun_info)

	if prog < 0.24:
		dramatic_zoom = lerpf(0.24, 0.16, prog / 0.24)
		if trans_victim != null:
			trans_victim.position.x += trans_break_dir * 620.0 * dt
			trans_victim.position.y = lerpf(trans_victim.position.y, Fighter.FLOOR_Y - 125.0, clampf(dt * 8.0, 0.0, 1.0))
	elif prog < 0.50:
		if trans_victim != null:
			trans_victim.position.x += trans_break_dir * 1350.0 * dt
		if trans_attacker != null:
			trans_attacker.position.x += trans_break_dir * 950.0 * dt
	else:
		if not trans_stage_swapped:
			trans_stage_swapped = true
			if not is_boss_fight:
				active_stage_id = trans_target_stage
				stage.setup(active_stage_id)
				p1.active_stage_id = active_stage_id
				p2.active_stage_id = active_stage_id
				p1._update_body_shader_uniforms()
				p2._update_body_shader_uniforms()
				SfxPlayer.play_bgm("stage_%d" % active_stage_id)
				SfxPlayer.play_stage_ambience(active_stage_id)
			else:
				stage.trigger_super_flash(Color("#a855f7"))
			_clear_projectiles()
			_reset_stage_mechanics()
			stage.set_transition_visual(tun_info)
			vfx.set_transition_tunnel(tun_info)
			if trans_attacker != null:
				trans_attacker.position = Vector2(640.0 - trans_break_dir * 480.0, Fighter.FLOOR_Y - 60.0)
				trans_attacker.grounded = false
				trans_attacker.facing = int(trans_break_dir)
			if trans_victim != null:
				trans_victim.position = Vector2(640.0 - trans_break_dir * 220.0, Fighter.FLOOR_Y - 140.0)
				trans_victim.grounded = false
				trans_victim.facing = int(-trans_break_dir)
				trans_victim.wall_bounce_used = false
		var p_in: float = clampf((prog - 0.50) / 0.50, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p_in, 2.5)
		if trans_attacker != null and trans_attacker.state != Fighter.State.KO:
			var a_start_x: float = 640.0 - trans_break_dir * 480.0
			var a_end_x: float = 640.0 - trans_break_dir * 155.0
			trans_attacker.position.x = lerpf(a_start_x, a_end_x, ease_out)
			trans_attacker.position.y = lerpf(Fighter.FLOOR_Y - 60.0, Fighter.FLOOR_Y, minf(1.0, p_in * 1.4))
			if p_in >= 0.72:
				trans_attacker.grounded = true
				trans_attacker.velocity = Vector2.ZERO
				trans_attacker.current_move = {}
				trans_attacker.state = Fighter.State.IDLE
		if trans_victim != null:
			var v_start_x: float = 640.0 - trans_break_dir * 220.0
			var v_end_x: float = 640.0 + trans_break_dir * 185.0
			trans_victim.position.x = lerpf(v_start_x, v_end_x, ease_out)
			if p_in < 0.72:
				trans_victim.position.y = lerpf(Fighter.FLOOR_Y - 140.0, Fighter.FLOOR_Y, p_in / 0.72)
			else:
				trans_victim.position.y = Fighter.FLOOR_Y
				if trans_victim.state != Fighter.State.KO:
					trans_victim.grounded = true
					trans_victim.state = Fighter.State.KNOCKDOWN
					trans_victim.state_timer = 0.25
					trans_victim.velocity = Vector2.ZERO
				if not trans_landed:
					trans_landed = true
					shake_mag = 12.0
					SfxPlayer.play("land", 0.05, -3.0, 0.90, v_end_x)
					stage.add_floor_decal(v_end_x, "crack", Color("#38bdf8"))
					vfx.spawn("land_puff", Vector2(v_end_x, Fighter.FLOOR_Y), Color("#bae6fd"))

	if trans_timer >= trans_duration:
		stage.set_transition_visual({})
		vfx.set_transition_tunnel({})
		dramatic_zoom = 0.0
		phase = Phase.FIGHTING
		_check_round_end()


## Starts visual-only horizontal micro-vibration on the struck defender during hitstop freeze frames.
func _begin_hitstop_shake(defender: Fighter, amp: float) -> void:
	_clear_hitstop_shake()
	_hitstop_defender = defender
	_hitstop_shake_amp = amp
	_hitstop_osc_t = 0.0


func _clear_hitstop_shake() -> void:
	if _hitstop_defender != null and is_instance_valid(_hitstop_defender):
		_hitstop_defender.hitstop_shake_x = 0.0
		_hitstop_defender._update_body_shader_uniforms()
		_hitstop_defender._queue_all_redraws()
	_hitstop_defender = null
	_hitstop_shake_amp = 0.0
	_hitstop_osc_t = 0.0


## Converts a world coordinate into normalized [0, 1] screen UV for the impact post-FX shader.
func _world_to_screen_uv(world_pos: Vector2) -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2(0.5, 0.5)
	var vp_sz: Vector2 = vp.get_visible_rect().size
	if vp_sz.x < 1.0 or vp_sz.y < 1.0:
		return Vector2(0.5, 0.5)
	var sp: Vector2 = vp.get_canvas_transform() * world_pos
	return Vector2(clampf(sp.x / vp_sz.x, 0.0, 1.0), clampf(sp.y / vp_sz.y, 0.0, 1.0))


## Triggers a ring-shaped underwater shockwave refraction ripple (max 2 concurrent slots).
func _trigger_shockwave(world_pos: Vector2, strength: float, max_r: float = 0.65, dur: float = 0.32) -> void:
	_shockwaves.append({
		"center": _world_to_screen_uv(world_pos),
		"age": 0.0,
		"life": maxf(0.08, dur),
		"max_r": max_r,
		"strength": strength,
		"width": 0.09,
	})
	if _shockwaves.size() > 2:
		_shockwaves = _shockwaves.slice(_shockwaves.size() - 2)
	if post_fx_rect != null:
		post_fx_rect.visible = true


## Triggers a 2-3 frame high-contrast anime impact flash with optional radial chromatic aberration.
func _trigger_impact_frame(dur: float, tint: Color, invert: bool = false, chroma: float = 0.008) -> void:
	_impact_dur = maxf(0.03, dur)
	_impact_timer = _impact_dur
	_impact_tint = tint
	_impact_invert = 1.0 if invert else 0.0
	_chroma_peak = maxf(_chroma_peak, chroma)
	_chroma_dur = maxf(0.16, dur * 3.0)
	_chroma_timer = _chroma_dur
	_vignette_peak = maxf(_vignette_peak, 0.42 if invert else 0.28)
	_vignette_dur = 0.34
	_vignette_timer = _vignette_dur
	if post_fx_rect != null:
		post_fx_rect.visible = true


## Spawns edge-anchored camera-lens ink splatters that never obscure center combat.
func _trigger_lens_ink(col: Color, count: int = 5) -> void:
	for k in range(count):
		var edge: int = k % 4
		var ux: float = 0.08
		var uy: float = 0.50
		match edge:
			0:
				ux = randf_range(0.02, 0.14)
				uy = randf_range(0.16, 0.84)
			1:
				ux = randf_range(0.86, 0.98)
				uy = randf_range(0.16, 0.84)
			2:
				ux = randf_range(0.08, 0.92)
				uy = randf_range(0.04, 0.14)
			_:
				ux = randf_range(0.08, 0.92)
				uy = randf_range(0.86, 0.96)
		_lens_splats.append({
			"uv": Vector2(ux, uy),
			"r": randf_range(34.0, 68.0),
			"col": col,
			"rot": randf() * TAU,
			"age": 0.0,
			"life": randf_range(1.25, 1.95),
			"drip_spd": randf_range(8.0, 22.0),
		})
	if _lens_splats.size() > 10:
		_lens_splats = _lens_splats.slice(_lens_splats.size() - 10)
	if lens_fx_node != null:
		lens_fx_node.visible = true
		lens_fx_node.queue_redraw()


func _reset_post_fx() -> void:
	_clear_hitstop_shake()
	_shockwaves.clear()
	_impact_timer = 0.0
	_chroma_timer = 0.0
	_chroma_peak = 0.0
	_vignette_timer = 0.0
	_vignette_peak = 0.0
	_lens_splats.clear()
	if post_fx_rect != null:
		post_fx_rect.visible = false
	if lens_fx_node != null:
		lens_fx_node.visible = false


## Triggers the cinematic impact beat and character-specific flourish on the finishing hit of an 8-Arm Super.
func _trigger_super_finisher(attacker: Fighter, defender: Fighter, hit_pt: Vector2) -> void:
	var acc: Color = attacker.data["colors"]["accent"]
	var cname: String = str(attacker.data.get("codename", ""))
	_trigger_impact_frame(0.060, acc, false, 0.012)
	_trigger_shockwave(hit_pt, 0.032, 0.68, 0.34)
	vfx.spawn("counter_flash", hit_pt, acc)
	vfx.spawn("super_ring", hit_pt, acc)
	dramatic_zoom = maxf(dramatic_zoom, 0.24)
	stage.scatter_wildlife(hit_pt, 1.35)
	match cname:
		"titan", "terra", "blaze":
			stage.add_floor_decal(defender.position.x, "crack", acc)
		"mirage", "kraken":
			_spawn_ink_pool(attacker, Vector2(defender.position.x, Fighter.FLOOR_Y - 12.0), 4.5)
		"spark":
			vfx.spawn("hit_electric", hit_pt, Color("#fde047"))
		"cloud", "aqua":
			vfx.spawn("bubble_pop", hit_pt, Color("#bae6fd"))
			vfx.spawn("hit_water", hit_pt, acc)
		"zephyr":
			vfx.spawn("hit_air", hit_pt, acc)


func _step_post_fx(dt: float) -> void:
	var sw_i: int = _shockwaves.size() - 1
	while sw_i >= 0:
		var sw: Dictionary = _shockwaves[sw_i]
		sw["age"] = float(sw["age"]) + dt
		if float(sw["age"]) >= float(sw["life"]):
			_shockwaves.remove_at(sw_i)
		sw_i -= 1

	if _impact_timer > 0.0:
		_impact_timer = maxf(0.0, _impact_timer - dt)
	if _chroma_timer > 0.0:
		_chroma_timer = maxf(0.0, _chroma_timer - dt)
		if _chroma_timer <= 0.0:
			_chroma_peak = 0.0
	if _vignette_timer > 0.0:
		_vignette_timer = maxf(0.0, _vignette_timer - dt)
		if _vignette_timer <= 0.0:
			_vignette_peak = 0.0

	var any_shader: bool = (not _shockwaves.is_empty()) or _impact_timer > 0.0 or _chroma_timer > 0.0 or _vignette_timer > 0.0
	if post_fx_rect != null and post_fx_mat != null:
		post_fx_rect.visible = any_shader
		if any_shader:
			if _shockwaves.size() >= 1:
				var s1: Dictionary = _shockwaves[0]
				var t1: float = clampf(float(s1["age"]) / float(s1["life"]), 0.0, 1.0)
				post_fx_mat.set_shader_parameter("shock1_center", s1["center"])
				post_fx_mat.set_shader_parameter("shock1_radius", lerpf(0.03, float(s1["max_r"]), pow(t1, 0.72)))
				post_fx_mat.set_shader_parameter("shock1_strength", float(s1["strength"]) * (1.0 - t1))
				post_fx_mat.set_shader_parameter("shock1_width", float(s1["width"]))
			else:
				post_fx_mat.set_shader_parameter("shock1_strength", 0.0)
			if _shockwaves.size() >= 2:
				var s2: Dictionary = _shockwaves[1]
				var t2: float = clampf(float(s2["age"]) / float(s2["life"]), 0.0, 1.0)
				post_fx_mat.set_shader_parameter("shock2_center", s2["center"])
				post_fx_mat.set_shader_parameter("shock2_radius", lerpf(0.03, float(s2["max_r"]), pow(t2, 0.72)))
				post_fx_mat.set_shader_parameter("shock2_strength", float(s2["strength"]) * (1.0 - t2))
				post_fx_mat.set_shader_parameter("shock2_width", float(s2["width"]))
			else:
				post_fx_mat.set_shader_parameter("shock2_strength", 0.0)
			var imp_k: float = clampf(_impact_timer / maxf(0.01, _impact_dur), 0.0, 1.0)
			post_fx_mat.set_shader_parameter("impact_amount", imp_k * 0.78)
			post_fx_mat.set_shader_parameter("impact_invert", _impact_invert)
			post_fx_mat.set_shader_parameter("impact_tint", _impact_tint)
			var chr_k: float = clampf(_chroma_timer / maxf(0.01, _chroma_dur), 0.0, 1.0)
			post_fx_mat.set_shader_parameter("chroma_strength", _chroma_peak * chr_k)
			var vig_k: float = clampf(_vignette_timer / maxf(0.01, _vignette_dur), 0.0, 1.0)
			post_fx_mat.set_shader_parameter("vignette_strength", _vignette_peak * vig_k)

	var ls_i: int = _lens_splats.size() - 1
	while ls_i >= 0:
		var ls: Dictionary = _lens_splats[ls_i]
		ls["age"] = float(ls["age"]) + dt
		if float(ls["age"]) >= float(ls["life"]):
			_lens_splats.remove_at(ls_i)
		ls_i -= 1
	if lens_fx_node != null:
		var has_lens: bool = not _lens_splats.is_empty()
		lens_fx_node.visible = has_lens
		if has_lens:
			lens_fx_node.queue_redraw()


## Collects up to 6 lightweight elemental light pools from active projectiles and charged/attacking fighters.
func _update_dynamic_lights() -> void:
	if vfx == null:
		return
	var lights: Array[Dictionary] = []
	for proj in projectiles:
		if lights.size() >= 4:
			break
		if is_instance_valid(proj) and proj.alive:
			lights.append({
				"pos": proj.position,
				"r": maxf(76.0, proj.radius * 3.1),
				"col": proj.color_main,
				"alpha": 0.28,
			})
	for f in [p1, p2]:
		if lights.size() >= 6:
			break
		if f != null and is_instance_valid(f):
			var is_sup_act: bool = bool(f.current_move.get("is_super", false)) and f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]
			if f.rage_active or is_sup_act or f.state == Fighter.State.ATTACK_ACTIVE:
				lights.append({
					"pos": f.position + Vector2(0.0, -56.0),
					"r": 124.0 if is_sup_act else 94.0,
					"col": f.data["colors"]["accent"],
					"alpha": 0.24 if is_sup_act else 0.16,
				})
	vfx.set_dynamic_lights(lights)


class _ForegroundLayer extends Node2D:
	var arena: BattleArena = null

	func _draw() -> void:
		if arena != null and arena.stage != null and arena.cam != null:
			arena.stage.draw_foreground_layer(self, arena.cam.position.x)


class _LensInkCanvas extends Control:
	var arena: BattleArena = null

	func _draw() -> void:
		if arena == null or GameState.tex_ink_blot == null:
			return
		var sz: Vector2 = size
		if sz.x < 10.0 or sz.y < 10.0:
			return
		for ls in arena._lens_splats:
			var age: float = float(ls["age"])
			var life: float = maxf(0.1, float(ls["life"]))
			var t: float = clampf(age / life, 0.0, 1.0)
			var a: float = minf(1.0, age / 0.06) * (1.0 - pow(maxf(0.0, t - 0.35) / 0.65, 1.5)) * 0.72
			var uv: Vector2 = ls["uv"]
			var p := Vector2(uv.x * sz.x, uv.y * sz.y + age * float(ls["drip_spd"]))
			var r: float = float(ls["r"]) * lerpf(0.75, 1.12, minf(1.0, age / 0.16))
			var col: Color = ls["col"]
			draw_set_transform(p, float(ls["rot"]), Vector2.ONE)
			draw_texture_rect(GameState.tex_ink_blot, Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(col.r, col.g, col.b, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
