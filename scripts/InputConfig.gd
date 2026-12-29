class_name InputConfig
extends RefCounted
## Configures 1P/2P/Gamepad/UI InputMap bindings and unified action queries including mobile touch state.

## Registers default keyboard and gamepad bindings into Godot's InputMap at startup.
static func setup_input_map() -> void:
	# --- 1P Ergonomic Right-Hand Actions (used ONLY in 1P vs AI mode alongside WASD + Controller 0) ---
	_bind_action("solo_light", [KEY_J], -2)
	_bind_action("solo_heavy", [KEY_K], -2)
	_bind_action("solo_special", [KEY_L], -2)
	_bind_action("solo_grapple", [KEY_I], -2)
	_bind_action("solo_block", [KEY_U], -2)
	_bind_action("solo_super", [KEY_O], -2)
	_bind_action("solo_ink_act", [KEY_H], -2)
	_bind_action("solo_burst", [KEY_B], -2)
	_bind_action("solo_taunt", [KEY_V], -2)
	_bind_action("solo_stance", [KEY_N], -2)
	_bind_action("solo_dash", [], -2)
	_bind_key_with_location("solo_dash", KEY_SHIFT, KEY_LOCATION_RIGHT)

	# --- Player 1: Left-Half 2x2 Block (F G / R T) + WASD + Space + Gamepad 0 ---
	# Xbox Controller Best Practice: X=Light, Y=Heavy, B=Special, A/LB=Grapple, LT=Block, RB=Dash, RT=Super
	_bind_action("p1_left", [KEY_A], 0, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind_action("p1_right", [KEY_D], 0, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind_action("p1_up", [KEY_W, KEY_SPACE], 0, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0)
	_bind_action("p1_down", [KEY_S], 0, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_bind_action("p1_light", [KEY_F], 0, [JOY_BUTTON_X])
	_bind_action("p1_heavy", [KEY_G], 0, [JOY_BUTTON_Y])
	_bind_action("p1_special", [KEY_R], 0, [JOY_BUTTON_B])
	_bind_action("p1_grapple", [KEY_T], 0, [JOY_BUTTON_A, JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("p1_block", [KEY_C], 0, [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_bind_action("p1_dash", [], 0, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_key_with_location("p1_dash", KEY_SHIFT, KEY_LOCATION_LEFT)
	_bind_action("p1_super", [KEY_Y], 0, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p1_ink_act", [KEY_Q], 0, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p1_burst", [KEY_B], 0, [JOY_BUTTON_LEFT_STICK])
	_bind_action("p1_taunt", [KEY_V], 0, [JOY_BUTTON_BACK])
	_bind_action("p1_stance", [KEY_E], 0, [JOY_BUTTON_RIGHT_STICK])

	# --- Player 2: Right-Half 2x2 Block (J K / U I) + Numpad (1 2 / 4 5) + Arrows + Gamepad 1 ---
	_bind_action("p2_left", [KEY_LEFT], 1, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind_action("p2_right", [KEY_RIGHT], 1, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind_action("p2_up", [KEY_UP], 1, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0)
	_bind_action("p2_down", [KEY_DOWN], 1, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_bind_action("p2_light", [KEY_J, KEY_KP_1], 1, [JOY_BUTTON_X])
	_bind_action("p2_heavy", [KEY_K, KEY_KP_2], 1, [JOY_BUTTON_Y])
	_bind_action("p2_special", [KEY_U, KEY_KP_4], 1, [JOY_BUTTON_B])
	_bind_action("p2_grapple", [KEY_I, KEY_KP_5], 1, [JOY_BUTTON_A, JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("p2_block", [KEY_M, KEY_KP_6], 1, [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_bind_action("p2_dash", [KEY_KP_0], 1, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_key_with_location("p2_dash", KEY_SHIFT, KEY_LOCATION_RIGHT)
	_bind_key_with_location("p2_dash", KEY_CTRL, KEY_LOCATION_RIGHT)
	_bind_action("p2_super", [KEY_O, KEY_KP_3], 1, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p2_ink_act", [KEY_P, KEY_KP_9], 1, [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_action("p2_burst", [KEY_N, KEY_KP_PERIOD], 1, [JOY_BUTTON_LEFT_STICK])
	_bind_action("p2_taunt", [KEY_SLASH, KEY_KP_SUBTRACT], 1, [JOY_BUTTON_BACK])
	_bind_action("p2_stance", [KEY_SEMICOLON, KEY_KP_7], 1, [JOY_BUTTON_RIGHT_STICK])

	# Pause / Menu (Any keyboard ESC/Tab or any controller Start)
	_bind_action("game_pause", [KEY_ESCAPE, KEY_TAB], -1, [JOY_BUTTON_START])

	# Full UI Navigation across ALL menus for Xbox / PlayStation controllers + Keyboard
	_setup_ui_actions()


## Configures shared keyboard and controller UI navigation and Training Mode shortcut actions.
static func _setup_ui_actions() -> void:
	_bind_action("ui_up", [KEY_UP, KEY_W], -1, [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0, 0.55)
	_bind_action("ui_down", [KEY_DOWN, KEY_S], -1, [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0, 0.55)
	_bind_action("ui_left", [KEY_LEFT, KEY_A], -1, [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0, 0.55)
	_bind_action("ui_right", [KEY_RIGHT, KEY_D], -1, [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0, 0.55)
	_bind_action("ui_accept", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], -1, [JOY_BUTTON_A])
	_bind_action("ui_cancel", [KEY_ESCAPE], -1, [JOY_BUTTON_B])
	_bind_action("menu_lb", [KEY_Q], -1, [JOY_BUTTON_LEFT_SHOULDER])
	_bind_action("menu_rb", [KEY_E], -1, [JOY_BUTTON_RIGHT_SHOULDER])
	_bind_action("menu_start", [KEY_ENTER, KEY_KP_ENTER], -1, [JOY_BUTTON_START])
	_bind_action("train_dummy", [KEY_F1], -1, [])
	_bind_action("train_reset", [KEY_F2], -1, [JOY_BUTTON_RIGHT_STICK])
	_bind_action("train_trial", [KEY_F3], -1, [])


static func _bind_key_with_location(action_name: String, keycode: Key, loc: KeyLocation) -> void:
	var ev_k := InputEventKey.new()
	ev_k.physical_keycode = keycode
	ev_k.location = loc
	InputMap.action_add_event(action_name, ev_k)


## Rebuilds an InputMap action cleanly with the supplied keys, gamepad buttons, and optional axis direction.
static func _bind_action(action_name: String, keys: Array, joy_device: int, joy_btns: Array = [], joy_axis: int = -1, axis_val: float = 0.0, deadzone: float = 0.35) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, deadzone)
	else:
		InputMap.action_set_deadzone(action_name, deadzone)
	InputMap.action_erase_events(action_name)

	for k in keys:
		var ev_k := InputEventKey.new()
		ev_k.physical_keycode = k
		InputMap.action_add_event(action_name, ev_k)

	if joy_device >= -1:
		for jb in joy_btns:
			var ev_b := InputEventJoypadButton.new()
			ev_b.device = joy_device
			ev_b.button_index = jb
			InputMap.action_add_event(action_name, ev_b)

		if joy_axis >= 0:
			var ev_a := InputEventJoypadMotion.new()
			ev_a.device = joy_device
			ev_a.axis = joy_axis
			ev_a.axis_value = axis_val
			InputMap.action_add_event(action_name, ev_a)


## Returns true if player_idx's action is held via keyboard, gamepad, solo 1P fallback, or touch overlay.
static func is_player_action_pressed(gs: Node, player_idx: int, suffix: String) -> bool:
	if player_idx == 0 and bool(gs.touch_pressed.get(suffix, false)):
		return true
	var prefix := "p1_" if player_idx == 0 else "p2_"
	if Input.is_action_pressed(prefix + suffix):
		return true
	# In 1P modes (VS AI / Training / Arcade): allow natural two-hand keyboard (J K L I U O B V) + Arrow keys!
	if player_idx == 0 and gs.game_mode != gs.GameMode.VS_PLAYER:
		if suffix in ["light", "heavy", "special", "grapple", "block", "super", "ink_act", "burst", "taunt", "dash", "stance"]:
			if Input.is_action_pressed("solo_" + suffix):
				return true
		elif suffix in ["left", "right", "up", "down"]:
			if Input.is_action_pressed("p2_" + suffix):
				return true
	return false


## Returns true on the edge frame where player_idx triggered the action across any supported input device.
static func is_player_action_just_pressed(gs: Node, player_idx: int, suffix: String) -> bool:
	if player_idx == 0 and bool(gs.touch_just_pressed.get(suffix, false)):
		return true
	var prefix := "p1_" if player_idx == 0 else "p2_"
	if Input.is_action_just_pressed(prefix + suffix):
		return true
	if player_idx == 0 and gs.game_mode != gs.GameMode.VS_PLAYER:
		if suffix in ["light", "heavy", "special", "grapple", "block", "super", "ink_act", "burst", "taunt", "dash", "stance"]:
			if Input.is_action_just_pressed("solo_" + suffix):
				return true
		elif suffix in ["left", "right", "up", "down"]:
			if Input.is_action_just_pressed("p2_" + suffix):
				return true
	return false

