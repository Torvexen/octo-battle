extends Node
## Root scene router switching cleanly between MainMenu, CharacterSelect, ArcadeMapScreen, BattleArena,
## and Replay playback behind a smooth underwater ocean-ink transition curtain.

var current_screen: Node = null
var _trans_layer: CanvasLayer = null
var _curtain: _TransitionCurtain = null
var _transitioning: bool = false


func _ready() -> void:
	_trans_layer = CanvasLayer.new()
	_trans_layer.layer = 100
	add_child(_trans_layer)

	_curtain = _TransitionCurtain.new()
	_curtain.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.visible = false
	_trans_layer.add_child(_curtain)

	var url_room: String = NetManager.get_web_room_param()
	if url_room != "":
		_show_online_lobby(url_room)
	else:
		_show_main_menu()


## Replaces the currently mounted screen node with next_screen after queuing cleanup.
func _swap_screen(next_screen: Node) -> void:
	if current_screen != null and is_instance_valid(current_screen):
		current_screen.queue_free()
	current_screen = next_screen
	add_child(current_screen)


## Plays a fast underwater ink-fade transition when switching between active screens.
func _transition_to(builder: Callable) -> void:
	if current_screen == null or not is_instance_valid(current_screen):
		_swap_screen(builder.call())
		return
	if _transitioning:
		return
	_transitioning = true
	_curtain.visible = true
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain.progress = 0.0
	_curtain.queue_redraw()
	var tw_in := create_tween()
	tw_in.tween_property(_curtain, "progress", 1.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw_in.finished
	if not is_inside_tree():
		return
	if current_screen != null and is_instance_valid(current_screen):
		current_screen.queue_free()
		current_screen = null
	# Reclaim previous battle's Web textures and idle audio streams before constructing the next screen.
	GameState.purge_battle_caches_for_web()
	_swap_screen(builder.call())
	var tw_out := create_tween()
	tw_out.tween_property(_curtain, "progress", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw_out.finished
	if is_inside_tree() and _curtain != null:
		_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_curtain.visible = false
	_transitioning = false


## Instantiates and displays MainMenu, resetting any active replay playback or online session state.
func _show_main_menu() -> void:
	GameState.replay_playback_active = false
	GameState.tutorial_mode = false
	GameState.set_web_battle_active(false)
	GameState.announce_web_screen(GameState.t("title"))
	if NetManager.state != NetManager.State.OFFLINE:
		NetManager.disconnect_session()
	_transition_to(func() -> Node:
		var menu := MainMenu.new()
		menu.start_character_select.connect(_show_char_select)
		menu.start_online_lobby.connect(_show_online_lobby)
		menu.start_replay.connect(_show_replay)
		menu.start_tutorial.connect(_show_tutorial)
		return menu
	)


## Launches the 15-second interactive onboarding tutorial in Coral Reef (Titan vs Spark).
func _show_tutorial() -> void:
	GameState.replay_playback_active = false
	GameState.tutorial_mode = true
	GameState.game_mode = GameState.GameMode.TRAINING
	GameState.p1_fighter_id = 0
	GameState.p2_fighter_id = 1
	GameState.stage_id = GameState.StageId.CORAL_REEF
	GameState.announce_web_screen(GameState.t("tut_title"))
	_show_battle()


## Opens the Online 1v1 room lobby, optionally auto-joining a 4-character ?room= code.
func _show_online_lobby(auto_join_code: String = "", initial_err: String = "") -> void:
	GameState.replay_playback_active = false
	GameState.tutorial_mode = false
	GameState.game_mode = GameState.GameMode.VS_ONLINE
	GameState.set_web_battle_active(false)
	GameState.announce_web_screen(GameState.t("online_title"))
	_transition_to(func() -> Node:
		var lobby := OnlineLobby.new()
		lobby.auto_join_code = auto_join_code
		lobby.initial_error_msg = initial_err
		lobby.back_to_menu.connect(_show_main_menu)
		lobby.enter_online_select.connect(_show_char_select)
		return lobby
	)


## Navigates to CharacterSelect and routes match start to ArcadeMapScreen or BattleArena.
func _show_char_select() -> void:
	GameState.replay_playback_active = false
	GameState.tutorial_mode = false
	GameState.set_web_battle_active(false)
	GameState.announce_web_screen(GameState.t("select_title"))
	_transition_to(func() -> Node:
		var cs := CharacterSelect.new()
		cs.back_to_menu.connect(_show_main_menu)
		cs.online_peer_disconnected.connect(func(): _show_online_lobby("", GameState.t("online_disconnected_title")))
		cs.start_battle.connect(func():
			if GameState.game_mode == GameState.GameMode.ARCADE:
				_show_arcade_map(ArcadeMapScreen.Mode.MAP)
			else:
				_show_battle()
		)
		return cs
	)


## Navigates to the ArcadeMapScreen hub in the specified display mode (map, dialogue, relic, or ending).
func _show_arcade_map(initial_mode: int = ArcadeMapScreen.Mode.MAP) -> void:
	GameState.tutorial_mode = false
	GameState.set_web_battle_active(false)
	GameState.announce_web_screen(GameState.t("arcade_banner"))
	_transition_to(func() -> Node:
		var arc := ArcadeMapScreen.new()
		arc.initial_mode = initial_mode
		arc.launch_stage_battle.connect(_show_battle)
		arc.back_to_char_select.connect(_show_char_select)
		arc.back_to_main_menu.connect(_show_main_menu)
		return arc
	)


## Launches VsSplashScreen (for Arcade/Survival/VS CPU/2P) or BattleArena directly.
func _show_battle(skip_vs: bool = false) -> void:
	var use_vs_splash: bool = (
		not skip_vs
		and not GameState.tutorial_mode
		and not GameState.replay_playback_active
		and GameState.game_mode in [GameState.GameMode.VS_AI, GameState.GameMode.VS_PLAYER, GameState.GameMode.ARCADE, GameState.GameMode.SURVIVAL]
	)
	if use_vs_splash:
		GameState.set_web_battle_active(true)
		_transition_to(func() -> Node:
			var vs := VsSplashScreen.new()
			vs.splash_finished.connect(func(): _show_battle(true))
			return vs
		)
		return
	GameState.set_web_battle_active(true)
	if not GameState.tutorial_mode:
		GameState.announce_web_screen("Battle Arena")
	_transition_to(func() -> Node:
		var arena := BattleArena.new()
		arena.request_char_select.connect(_show_char_select)
		arena.request_main_menu.connect(_show_main_menu)
		arena.request_arcade_map.connect(_show_arcade_map)
		return arena
	)


## Loads the last locally saved replay from disk and launches BattleArena in deterministic playback mode.
func _show_replay() -> void:
	var rep: Dictionary = ReplaySystem.load_replay()
	if rep.is_empty():
		return
	GameState.tutorial_mode = false
	GameState.pending_replay_data = rep
	GameState.replay_playback_active = true
	_show_battle()


class _TransitionCurtain extends Control:
	var progress: float = 0.0:
		set(v):
			progress = v
			queue_redraw()

	func _draw() -> void:
		if progress <= 0.005:
			return
		var vp: Vector2 = get_viewport_rect().size
		if vp.x < 10.0:
			vp = Vector2(1280.0, 720.0)
		var alpha: float = clampf(progress, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.012, 0.042, 0.105, alpha * 0.96))
		if alpha > 0.12:
			var crest_y: float = vp.y * (0.25 + 0.50 * (1.0 - alpha))
			draw_line(Vector2(0.0, crest_y), Vector2(vp.x, crest_y), Color(0.22, 0.78, 0.98, alpha * 0.24), 4.0)
			draw_line(Vector2(0.0, crest_y + 18.0), Vector2(vp.x, crest_y + 18.0), Color(0.45, 0.90, 1.0, alpha * 0.14), 2.0)
