extends Node
## Root scene router switching cleanly between MainMenu, CharacterSelect, ArcadeMapScreen, BattleArena, and Replay playback.

var current_screen: Node = null


func _ready() -> void:
	_show_main_menu()


## Replaces the currently mounted screen node with next_screen after queuing cleanup.
func _swap_screen(next_screen: Node) -> void:
	if current_screen != null and is_instance_valid(current_screen):
		current_screen.queue_free()
	current_screen = next_screen
	add_child(current_screen)


## Instantiates and displays MainMenu, resetting any active replay playback state.
func _show_main_menu() -> void:
	GameState.replay_playback_active = false
	var menu := MainMenu.new()
	menu.start_character_select.connect(_show_char_select)
	menu.start_replay.connect(_show_replay)
	_swap_screen(menu)


## Navigates to CharacterSelect and routes match start to ArcadeMapScreen or BattleArena.
func _show_char_select() -> void:
	GameState.replay_playback_active = false
	var cs := CharacterSelect.new()
	cs.back_to_menu.connect(_show_main_menu)
	cs.start_battle.connect(func():
		if GameState.game_mode == GameState.GameMode.ARCADE:
			_show_arcade_map(ArcadeMapScreen.Mode.MAP)
		else:
			_show_battle()
	)
	_swap_screen(cs)


## Navigates to the ArcadeMapScreen hub in the specified display mode (map, dialogue, relic, or ending).
func _show_arcade_map(initial_mode: int = ArcadeMapScreen.Mode.MAP) -> void:
	var arc := ArcadeMapScreen.new()
	arc.initial_mode = initial_mode
	arc.launch_stage_battle.connect(_show_battle)
	arc.back_to_char_select.connect(_show_char_select)
	arc.back_to_main_menu.connect(_show_main_menu)
	_swap_screen(arc)


## Launches BattleArena for the active mode, connecting screen-transition signals back to the router.
func _show_battle() -> void:
	var arena := BattleArena.new()
	arena.request_char_select.connect(_show_char_select)
	arena.request_main_menu.connect(_show_main_menu)
	arena.request_arcade_map.connect(_show_arcade_map)
	_swap_screen(arena)


## Loads the last locally saved replay from disk and launches BattleArena in deterministic playback mode.
func _show_replay() -> void:
	var rep: Dictionary = ReplaySystem.load_replay()
	if rep.is_empty():
		return
	GameState.pending_replay_data = rep
	GameState.replay_playback_active = true
	_show_battle()
