class_name VsSplashScreen
extends Control
## Cinematic fighting-game VS splash screen displayed between Character Select and BattleArena.
## Features diagonal comic-slash split portraits, animated speedlines, bursting VS emblem,
## stage/mode/difficulty ribbon, and instant tap/key skip.

signal splash_finished

const DURATION: float = 1.35
const SKIP_LOCKOUT: float = 0.25

var _elapsed: float = 0.0
var _done: bool = false
var _clash_sfx_played: bool = false
var _bg_tex: Texture2D = null
var _p1_tex: Texture2D = null
var _p2_tex: Texture2D = null
var _p1_data: Dictionary = {}
var _p2_data: Dictionary = {}
var _p1_accent: Color = Color("#38bdf8")
var _p2_accent: Color = Color("#f43f5e")
var _is_boss: bool = false
var _stage_id: int = 0
var _mode_badge: String = ""
var _diff_badge: String = ""


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(1280.0, 720.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not get_viewport().size_changed.is_connected(_sync_layout):
		get_viewport().size_changed.connect(_sync_layout)
	_sync_layout()

	var is_arc: bool = (GameState.game_mode == GameState.GameMode.ARCADE)
	var p1_id: int = GameState.p1_fighter_id
	var p2_id: int = GameState.p2_fighter_id
	_stage_id = GameState.stage_id

	if is_arc and not GameState.arcade_current_node.is_empty():
		var cnode: Dictionary = GameState.arcade_current_node
		_stage_id = int(cnode.get("stage_id", _stage_id))
		var opp_fid: int = int(cnode.get("fighter_id", p2_id))
		_is_boss = bool(cnode.get("is_boss", false)) or (opp_fid == 99)
		p2_id = 8 if _is_boss else opp_fid
		_mode_badge = GameState.t("boss_intro") if _is_boss else ("%s %d/%d" % [GameState.t("arcade_banner"), GameState.arcade_stage + 1, ArcadeData.TOTAL_STAGES])
	elif GameState.game_mode == GameState.GameMode.SURVIVAL:
		_mode_badge = GameState.t("play_survival")
	elif GameState.game_mode == GameState.GameMode.VS_PLAYER:
		_mode_badge = GameState.t("play_2p")
	else:
		_mode_badge = GameState.t("play_ai")

	if GameState.game_mode in [GameState.GameMode.VS_AI, GameState.GameMode.ARCADE, GameState.GameMode.SURVIVAL]:
		var d_key: String = "diff_easy" if GameState.ai_difficulty == 0 else ("diff_medium" if GameState.ai_difficulty == 1 else "diff_hard")
		_diff_badge = GameState.t(d_key)

	_p1_data = FighterRoster.get_by_id(p1_id)
	_p2_data = FighterRoster.get_by_id(p2_id)
	var c1: Dictionary = FighterRoster.get_palette_colors(p1_id, GameState.p1_palette)
	var c2: Dictionary = FighterRoster.get_palette_colors(p2_id, GameState.p2_palette)
	_p1_accent = c1.get("accent", Color("#38bdf8"))
	_p2_accent = Color("#c084fc") if _is_boss else c2.get("accent", Color("#f43f5e"))

	var bg_paths: Array[String] = [
		"res://assets/bg_coral_reef.jpg",
		"res://assets/bg_sunken_temple.jpg",
		"res://assets/bg_abyssal_trench.jpg",
		"res://assets/bg_kraken_throne.jpg",
	]
	_bg_tex = GameState.load_texture(bg_paths[clampi(_stage_id, 0, bg_paths.size() - 1)])
	_p1_tex = GameState.load_texture(str(_p1_data.get("portrait", "")))
	_p2_tex = GameState.load_texture("res://assets/portrait_kraken.jpg" if _is_boss else str(_p2_data.get("portrait", "")))
	queue_redraw()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_layout):
		vp.size_changed.disconnect(_sync_layout)
	_bg_tex = null
	_p1_tex = null
	_p2_tex = null


func _sync_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var lay: Dictionary = GameState.get_ui_layout(vp)
	var s: float = float(lay["scale"])
	position = lay["pos"]
	scale = Vector2(s, s)
	size = Vector2(1280.0, 720.0)


func _finish() -> void:
	if _done:
		return
	_done = true
	splash_finished.emit()


func _gui_input(event: InputEvent) -> void:
	if _elapsed < SKIP_LOCKOUT:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_finish()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_finish()


func _process(dt: float) -> void:
	if _done:
		return
	_elapsed += dt
	if not _clash_sfx_played and _elapsed >= 0.16:
		_clash_sfx_played = true
		SfxPlayer.play("clash", 0.02, -4.0)
		SfxPlayer.play_impact_sweetener(0.90, 640.0)
	if _elapsed >= SKIP_LOCKOUT:
		if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("menu_start") or Input.is_action_just_pressed("ui_cancel"):
			_finish()
			return
	if _elapsed >= DURATION:
		_finish()
		return
	queue_redraw()


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var s: float = maxf(scale.x, 0.01)

	# Fullscreen tinted stage background
	draw_set_transform(-position / s, 0.0, Vector2(1.0 / s, 1.0 / s))
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, GameState.get_cover_bg_rect(vp, Vector2.ZERO, _bg_tex, 1.06), false)
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.03, 0.09, 0.72))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Subtle screen shake right when portraits clash at t = 0.16s
	var shake_x: float = 0.0
	var shake_y: float = 0.0
	if _elapsed >= 0.14 and _elapsed <= 0.34:
		var sk: float = 1.0 - ((_elapsed - 0.14) / 0.20)
		shake_x = sin(_elapsed * 110.0) * 10.0 * sk
		shake_y = cos(_elapsed * 95.0) * 6.0 * sk
	draw_set_transform(Vector2(shake_x, shake_y), 0.0, Vector2.ONE)

	# Slide-in easing for P1 (left) and P2 (right)
	var slide_t: float = clampf(_elapsed / 0.22, 0.0, 1.0)
	var ease_s: float = 1.0 - pow(1.0 - slide_t, 3.0)
	var off_l: float = (1.0 - ease_s) * -420.0
	var off_r: float = (1.0 - ease_s) * 420.0

	# Diagonal comic-slash split background halves
	var left_poly := PackedVector2Array([
		Vector2(-120.0 + off_l, 0.0),
		Vector2(692.0 + off_l, 0.0),
		Vector2(572.0 + off_l, 720.0),
		Vector2(-120.0 + off_l, 720.0),
	])
	var right_poly := PackedVector2Array([
		Vector2(708.0 + off_r, 0.0),
		Vector2(1400.0 + off_r, 0.0),
		Vector2(1400.0 + off_r, 720.0),
		Vector2(588.0 + off_r, 720.0),
	])
	draw_colored_polygon(left_poly, Color(_p1_accent.r * 0.16, _p1_accent.g * 0.22, _p1_accent.b * 0.32, 0.78))
	draw_colored_polygon(right_poly, Color(_p2_accent.r * 0.28, _p2_accent.g * 0.10, _p2_accent.b * 0.22, 0.78))

	# Speedlines radiating diagonally across both halves
	for i in range(14):
		var ly: float = float(i) * 56.0 + fmod(_elapsed * 180.0, 56.0)
		var la: float = 0.08 + 0.05 * sin(_elapsed * 12.0 + float(i))
		draw_line(Vector2(-80.0, ly + 40.0), Vector2(610.0, ly - 24.0), Color(_p1_accent.r, _p1_accent.g, _p1_accent.b, la), 3.0)
		draw_line(Vector2(670.0, ly - 24.0), Vector2(1360.0, ly + 40.0), Color(_p2_accent.r, _p2_accent.g, _p2_accent.b, la), 3.0)

	# Large framed portraits with angled comic borders
	var p1_r := Rect2(86.0 + off_l, 128.0, 396.0, 396.0)
	var p2_r := Rect2(798.0 + off_r, 128.0, 396.0, 396.0)
	if _p1_tex != null:
		draw_rect(p1_r.grow(8.0), Color(0.01, 0.03, 0.08, 0.92))
		draw_texture_rect(_p1_tex, p1_r, false)
		draw_rect(p1_r, _p1_accent, false, 5.0)
		draw_rect(p1_r.grow(8.0), Color("#ffd166"), false, 2.2)
	if _p2_tex != null:
		draw_rect(p2_r.grow(8.0), Color(0.01, 0.03, 0.08, 0.92))
		draw_texture_rect(_p2_tex, p2_r, false)
		draw_rect(p2_r, _p2_accent, false, 5.0)
		draw_rect(p2_r.grow(8.0), Color("#ffd166"), false, 2.2)

	# Bold fighter names & roles
	var f_bold: Font = GameState.ui_font_bold
	var is_he: bool = GameState.is_rtl()
	var k_name: String = "name_he" if is_he else "name_en"
	var k_role: String = "role_he" if is_he else "role_en"
	var n1: String = str(_p1_data.get(k_name, ""))
	var n2: String = GameState.t("boss_name") if _is_boss else str(_p2_data.get(k_name, ""))
	var r1: String = str(_p1_data.get(k_role, ""))
	var r2: String = GameState.t("boss_intro") if _is_boss else str(_p2_data.get(k_role, ""))

	GameState.draw_ui_text(self, f_bold, Vector2(56.0 + off_l, 566.0), n1, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 34, Color(0, 0, 0, 0.88))
	GameState.draw_ui_text(self, f_bold, Vector2(54.0 + off_l, 564.0), n1, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 34, Color.WHITE)
	GameState.draw_ui_text(self, f_bold, Vector2(54.0 + off_l, 594.0), r1, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 18, _p1_accent.lightened(0.28))

	GameState.draw_ui_text(self, f_bold, Vector2(770.0 + off_r, 566.0), n2, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 34, Color(0, 0, 0, 0.88))
	GameState.draw_ui_text(self, f_bold, Vector2(768.0 + off_r, 564.0), n2, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 34, Color.WHITE)
	GameState.draw_ui_text(self, f_bold, Vector2(768.0 + off_r, 594.0), r2, HORIZONTAL_ALIGNMENT_CENTER, 456.0, 18, _p2_accent.lightened(0.28))

	# Center diagonal electric divider line
	draw_line(Vector2(700.0, 0.0), Vector2(580.0, 720.0), Color("#ffd166"), 6.0, true)
	draw_line(Vector2(700.0, 0.0), Vector2(580.0, 720.0), Color(1.0, 1.0, 1.0, 0.85), 2.0, true)

	# Bursting VS emblem with impact scale pop
	var vs_t: float = clampf((_elapsed - 0.12) / 0.24, 0.0, 1.0)
	var vs_scale: float = lerpf(1.75, 1.0, pow(vs_t, 0.45)) if _elapsed >= 0.12 else 0.01
	var vs_c := Vector2(640.0, 336.0)
	if _elapsed >= 0.12:
		if GameState.tex_glow != null:
			var gr: float = 175.0 * vs_scale
			draw_texture_rect(GameState.tex_glow, Rect2(vs_c.x - gr, vs_c.y - gr, gr * 2.0, gr * 2.0), false, Color(1.0, 0.84, 0.30, 0.55))
		draw_set_transform(vs_c, -0.08, Vector2(vs_scale, vs_scale))
		var badge := PackedVector2Array([
			Vector2(-78.0, -56.0),
			Vector2(86.0, -64.0),
			Vector2(74.0, 60.0),
			Vector2(-90.0, 52.0),
		])
		draw_colored_polygon(badge, Color(0.02, 0.06, 0.14, 0.96))
		var badge_out := PackedVector2Array(badge)
		badge_out.append(badge[0])
		draw_polyline(badge_out, Color("#ffd166"), 5.0, true)
		GameState.draw_ui_text(self, f_bold, Vector2(-106.0, 32.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, 212.0, 86, Color(0.0, 0.0, 0.0, 0.92), TextServer.DIRECTION_LTR)
		GameState.draw_ui_text(self, f_bold, Vector2(-110.0, 28.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, 212.0, 86, Color("#ffd166"), TextServer.DIRECTION_LTR)
		draw_set_transform(Vector2(shake_x, shake_y), 0.0, Vector2.ONE)

	# Bottom Match Info Ribbon (Mode + Stage + Difficulty)
	var rib_r := Rect2(220.0, 628.0, 840.0, 48.0)
	GameState.draw_ocean_card(self, rib_r, Color(0.015, 0.048, 0.115, 0.92), Color("#ffd166"), 14, 2, 10)
	var st_name: String = GameState.t("stage_%d" % clampi(_stage_id, 0, 3))
	var info_txt: String = _mode_badge + "   -   " + st_name
	if _diff_badge != "":
		info_txt += "   -   " + _diff_badge
	GameState.draw_ui_text(self, f_bold, Vector2(rib_r.position.x + 12.0, rib_r.position.y + 31.0), info_txt, HORIZONTAL_ALIGNMENT_CENTER, rib_r.size.x - 24.0, 19, Color("#fef08a"))

	# Skip hint with translucent pill backing so diagonal divider never cuts behind text
	var skip_txt: String = GameState.t("vs_skip_hint")
	var skip_w: float = maxf(240.0, f_bold.get_string_size(skip_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 13).x + 40.0)
	var skip_r := Rect2(640.0 - skip_w * 0.5, 684.0, skip_w, 24.0)
	GameState.draw_ocean_card(self, skip_r, Color(0.012, 0.042, 0.105, 0.90), Color(0.35, 0.78, 0.96, 0.45), 10, 1, 2)
	GameState.draw_ui_text(self, f_bold, Vector2(skip_r.position.x + 10.0, skip_r.position.y + 16.5), skip_txt, HORIZONTAL_ALIGNMENT_CENTER, skip_r.size.x - 20.0, 13, Color(0.84, 0.93, 1.0, 0.90))

	# Brief clash impact flash right at t = 0.16s
	if _elapsed >= 0.14 and _elapsed <= 0.24:
		var fl: float = 1.0 - ((_elapsed - 0.14) / 0.10)
		draw_rect(Rect2(-200.0, -100.0, 1680.0, 920.0), Color(1.0, 0.96, 0.82, fl * 0.42))

	# Fade-out curtain at end of splash
	if _elapsed > DURATION - 0.18:
		var fo: float = clampf((_elapsed - (DURATION - 0.18)) / 0.18, 0.0, 1.0)
		draw_rect(Rect2(-200.0, -100.0, 1680.0, 920.0), Color(0.012, 0.042, 0.105, fo))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
