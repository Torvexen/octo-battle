class_name VfxManager
extends Node2D
## High-energy anime arcade VFX: spiky starburst impacts, directional slash streaks,
## glowing shockwaves, glossy ink splatters, volumetric bubble pops, and styled callouts.

const MAX_PARTICLES: int = 180
const MAX_SLASHES: int = 18
const MAX_LIGHT_PULSES: int = 12

var particles: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var starbursts: Array[Dictionary] = []
var crescents: Array[Dictionary] = []
var slashes: Array[Dictionary] = []
var light_pulses: Array[Dictionary] = []
var dynamic_lights: Array[Dictionary] = []
var callouts: Array[Dictionary] = []
var ink_veils: Array[Dictionary] = []
var ink_hazards: Array[Dictionary] = []
var transition_tunnel: Dictionary = {}
var _was_non_empty: bool = false
var _is_web: bool = false
var paused: bool = false
var resim_muted: bool = false
var _shard_poly: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	_is_web = OS.has_feature("web")


## Clears all transient impact bursts, rings, slashes, and floating callouts.
func clear_transient() -> void:
	particles.clear()
	rings.clear()
	starbursts.clear()
	crescents.clear()
	slashes.clear()
	light_pulses.clear()
	callouts.clear()
	queue_redraw()


## Updates active Ink Veil overlays from BattleArena and queues a redraw.
func set_ink_veils(veils: Array[Dictionary]) -> void:
	ink_veils = veils
	if not ink_veils.is_empty():
		_was_non_empty = true
		queue_redraw()


## Updates active elemental Ink Synergy hazards (volt puddles, scalding steam clouds).
func set_ink_hazards(hazards: Array[Dictionary]) -> void:
	ink_hazards = hazards
	if not ink_hazards.is_empty():
		_was_non_empty = true
		queue_redraw()


## Updates active Wall-Break transition tunnel VFX state.
func set_transition_tunnel(st: Dictionary) -> void:
	transition_tunnel = st
	if bool(st.get("active", false)):
		_was_non_empty = true
	queue_redraw()


## Updates active dynamic elemental light pools (projectiles and charged fighters) from BattleArena.
func set_dynamic_lights(lights: Array[Dictionary]) -> void:
	dynamic_lights = lights
	if not dynamic_lights.is_empty():
		_was_non_empty = true
		queue_redraw()


## Spawns a calligraphy brush-slash arc rendered with GameState.tex_slash_arc.
func _spawn_slash(pos: Vector2, col: Color, length: float, thickness: float, angle: float, life: float = 0.20, flip_y: bool = false) -> void:
	slashes.append({
		"pos": pos,
		"col": col,
		"len": length,
		"thick": thickness,
		"ang": angle,
		"life": life,
		"age": 0.0,
		"flip_y": flip_y,
	})
	if slashes.size() > MAX_SLASHES:
		slashes = slashes.slice(slashes.size() - MAX_SLASHES)


## Spawns a brief colored underwater light flash pool with optional ground reflection.
func _spawn_light_pulse(pos: Vector2, col: Color, radius: float, alpha: float, life: float = 0.24) -> void:
	light_pulses.append({
		"pos": pos,
		"col": col,
		"r": radius,
		"alpha": alpha,
		"life": life,
		"age": 0.0,
	})
	if light_pulses.size() > MAX_LIGHT_PULSES:
		light_pulses = light_pulses.slice(light_pulses.size() - MAX_LIGHT_PULSES)


## Spawns a named VFX burst, ring, streak cluster, elemental explosion, or styled combat callout at pos.
func spawn(kind: String, pos: Vector2, col: Color, text: String = "") -> void:
	if resim_muted:
		return
	match kind:
		"hit_light":
			_spawn_streaks(pos, col, 9, 340.0)
			_spawn_slash(pos, col, 118.0, 30.0, GameState.vrandf_range(-0.85, 0.85), 0.16, GameState.vrandf() < 0.5)
			_spawn_light_pulse(pos, col, 96.0, 0.28, 0.18)
			starbursts.append({"pos": pos, "r": 36.0, "col": col, "life": 0.14, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 6})
			rings.append({"pos": pos, "r": 10.0, "max_r": 62.0, "col": Color.WHITE, "life": 0.18, "age": 0.0, "w": 4.5})
		"swing_light":
			_spawn_slash(pos, col.lightened(0.18), 115.0, 26.0, GameState.vrandf_range(-0.55, 0.55), 0.14, GameState.vrandf() < 0.5)
			_spawn_streaks(pos, col, 4, 210.0)
		"heavy_charge":
			_spawn_light_pulse(pos, col.lerp(Color("#fde047"), 0.5), 110.0, 0.36, 0.20)
			rings.append({"pos": pos, "r": 58.0, "max_r": 14.0, "col": Color("#fde047"), "life": 0.18, "age": 0.0, "w": 4.2})
			_spawn_streaks(pos, Color("#fde047"), 5, 160.0)
		"swing_heavy":
			var sh_a: float = GameState.vrandf_range(-0.35, 0.35)
			_spawn_slash(pos, col, 195.0, 52.0, sh_a, 0.22, false)
			_spawn_slash(pos, Color.WHITE, 148.0, 26.0, sh_a, 0.16, false)
			_spawn_light_pulse(pos, col, 145.0, 0.36, 0.22)
		"sweep_wave":
			_spawn_slash(pos, col, 205.0, 38.0, 0.0, 0.22, true)
			_spawn_light_pulse(pos, col, 125.0, 0.30, 0.20)
			for sw_i in range(7):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-38.0, 38.0), GameState.vrandf_range(-8.0, 4.0)),
					"vel": Vector2(GameState.vrandf_range(-210.0, 210.0), GameState.vrandf_range(-90.0, -25.0)),
					"r": GameState.vrandf_range(5.0, 10.0),
					"col": col.lightened(0.35),
					"life": GameState.vrandf_range(0.18, 0.32),
					"age": 0.0,
					"mode": "bubble",
				})
		"launch_pillar":
			_spawn_slash(pos, col, 190.0, 46.0, -PI * 0.5, 0.24, false)
			_spawn_slash(pos, Color.WHITE, 150.0, 24.0, -PI * 0.5, 0.18, true)
			_spawn_light_pulse(pos, col, 140.0, 0.38, 0.24)
			rings.append({"pos": pos + Vector2(0.0, 24.0), "r": 12.0, "max_r": 92.0, "col": col, "life": 0.22, "age": 0.0, "w": 5.2})
			for lp_i in range(8):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-22.0, 22.0), GameState.vrandf_range(0.0, 30.0)),
					"vel": Vector2(GameState.vrandf_range(-65.0, 65.0), GameState.vrandf_range(-380.0, -210.0)),
					"r": GameState.vrandf_range(4.0, 8.0),
					"col": Color.WHITE if lp_i % 2 == 0 else col.lightened(0.25),
					"life": GameState.vrandf_range(0.18, 0.32),
					"age": 0.0,
					"mode": "streak",
				})
		"overhead_smash":
			_spawn_slash(pos, Color("#fb7185"), 185.0, 50.0, 0.65, 0.24, false)
			_spawn_slash(pos, Color("#fde047"), 155.0, 32.0, 0.65, 0.20, true)
			_spawn_light_pulse(pos, Color("#fbbf24"), 150.0, 0.42, 0.24)
			starbursts.append({"pos": pos, "r": 54.0, "col": Color("#fde047"), "life": 0.18, "age": 0.0, "rot": 0.3, "pts": 7})
		"grab_vortex":
			rings.append({"pos": pos, "r": 76.0, "max_r": 18.0, "col": Color("#f43f5e"), "life": 0.22, "age": 0.0, "w": 5.5})
			rings.append({"pos": pos, "r": 48.0, "max_r": 10.0, "col": Color("#f0abfc"), "life": 0.18, "age": 0.0, "w": 3.8})
			_spawn_streaks(pos, Color("#f43f5e"), 8, 190.0)
		"hit_heavy":
			_spawn_streaks(pos, col, 16, 520.0)
			_spawn_streaks(pos, Color.WHITE, 9, 410.0)
			var base_a: float = GameState.vrandf_range(-0.65, 0.65)
			_spawn_slash(pos, col, 178.0, 46.0, base_a, 0.22, false)
			_spawn_slash(pos, col.lightened(0.35), 146.0, 32.0, base_a + 1.05, 0.18, true)
			_spawn_light_pulse(pos, col, 165.0, 0.42, 0.26)
			starbursts.append({"pos": pos, "r": 64.0, "col": col, "life": 0.20, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 8})
			rings.append({"pos": pos, "r": 16.0, "max_r": 115.0, "col": col, "life": 0.25, "age": 0.0, "w": 7.0})
			rings.append({"pos": pos, "r": 10.0, "max_r": 78.0, "col": Color.WHITE, "life": 0.18, "age": 0.0, "w": 4.0})
		"counter_flash":
			_spawn_streaks(pos, Color("#fde047"), 14, 540.0)
			_spawn_slash(pos, Color("#fde047"), 215.0, 44.0, -0.58, 0.26, false)
			_spawn_slash(pos, Color.WHITE, 215.0, 38.0, 0.62, 0.24, true)
			_spawn_light_pulse(pos, Color("#fde047"), 210.0, 0.50, 0.28)
			starbursts.append({"pos": pos, "r": 84.0, "col": Color("#fde047"), "life": 0.24, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 8})
			rings.append({"pos": pos, "r": 14.0, "max_r": 145.0, "col": Color("#fde047"), "life": 0.28, "age": 0.0, "w": 7.5})
		"guard_crush_burst":
			_spawn_slash(pos, Color("#fb7185"), 198.0, 48.0, -0.35, 0.26, false)
			_spawn_slash(pos, Color("#fbbf24"), 172.0, 36.0, 0.78, 0.22, true)
			_spawn_light_pulse(pos, Color("#fb7185"), 190.0, 0.48, 0.30)
			for gc_i in range(10):
				var ga: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(ga), sin(ga)) * GameState.vrandf_range(180.0, 440.0),
					"r": GameState.vrandf_range(7.0, 14.0),
					"col": Color("#fbbf24") if gc_i % 2 == 0 else Color("#fb7185"),
					"life": GameState.vrandf_range(0.28, 0.48),
					"age": 0.0,
					"mode": "shard",
					"rot": GameState.vrandf() * TAU,
				})
			rings.append({"pos": pos, "r": 16.0, "max_r": 152.0, "col": Color("#fb7185"), "life": 0.30, "age": 0.0, "w": 8.0})
			rings.append({"pos": pos, "r": 10.0, "max_r": 102.0, "col": Color("#fef08a"), "life": 0.22, "age": 0.0, "w": 4.5})
		"hit_crit_burst":
			var ca_cr: float = GameState.vrandf_range(-0.45, 0.45)
			_spawn_slash(pos, col, 168.0, 26.0, ca_cr, 0.19, false)
			_spawn_slash(pos, Color.WHITE, 146.0, 16.0, ca_cr + PI * 0.5, 0.16, true)
			_spawn_light_pulse(pos, col, 150.0, 0.40, 0.22)
			rings.append({"pos": pos, "r": 12.0, "max_r": 108.0, "col": Color.WHITE, "life": 0.18, "age": 0.0, "w": 5.0})
			rings.append({"pos": pos, "r": 18.0, "max_r": 138.0, "col": col, "life": 0.24, "age": 0.0, "w": 4.2})
			for cb_cr in range(6):
				var ba_cr: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos + Vector2(cos(ba_cr), sin(ba_cr)) * GameState.vrandf_range(6.0, 18.0),
					"vel": Vector2(cos(ba_cr), sin(ba_cr)) * GameState.vrandf_range(120.0, 290.0) + Vector2(0.0, -55.0),
					"r": GameState.vrandf_range(4.0, 8.5),
					"col": Color("#e0f2fe") if cb_cr % 2 == 0 else col.lightened(0.35),
					"life": GameState.vrandf_range(0.24, 0.42),
					"age": 0.0,
					"mode": "bubble",
				})
		"water_splash":
			rings.append({"pos": pos, "r": 10.0, "max_r": 64.0, "col": col.lightened(0.30), "life": 0.22, "age": 0.0, "w": 4.0})
			for ws_i in range(6):
				var wa_s: float = GameState.vrandf_range(-PI * 0.90, -PI * 0.10)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-16.0, 16.0), GameState.vrandf_range(-4.0, 2.0)),
					"vel": Vector2(cos(wa_s), sin(wa_s)) * GameState.vrandf_range(95.0, 220.0),
					"r": GameState.vrandf_range(4.0, 8.0),
					"col": Color("#e0f2fe") if ws_i % 2 == 0 else col,
					"life": GameState.vrandf_range(0.24, 0.40),
					"age": 0.0,
					"mode": "bubble" if ws_i % 3 == 0 else "droplet",
				})
		"block":
			rings.append({"pos": pos, "r": 14.0, "max_r": 74.0, "col": col, "life": 0.22, "age": 0.0, "w": 5.5})
			rings.append({"pos": pos, "r": 8.0, "max_r": 50.0, "col": Color("#e0f2fe"), "life": 0.16, "age": 0.0, "w": 3.2})
			_spawn_slash(pos, col.lightened(0.35), 96.0, 20.0, -0.78, 0.15, false)
			_spawn_slash(pos, Color.WHITE, 82.0, 14.0, 0.78, 0.13, true)
			starbursts.append({"pos": pos, "r": 34.0, "col": col, "life": 0.14, "age": 0.0, "rot": 0.0, "pts": 4})
			_spawn_streaks(pos, col, 7, 230.0)
		"ring":
			rings.append({"pos": pos, "r": 12.0, "max_r": 84.0, "col": col, "life": 0.26, "age": 0.0, "w": 5.0})
		"overhead_flash":
			rings.append({"pos": pos, "r": 8.0, "max_r": 54.0, "col": Color("#fbbf24"), "life": 0.22, "age": 0.0, "w": 5.0})
			crescents.append({"pos": pos, "r": 32.0, "ang": -PI * 0.4, "spin": 10.0, "col": Color("#fde047"), "life": 0.20, "age": 0.0})
			_spawn_slash(pos, Color("#fbbf24"), 118.0, 22.0, 0.72, 0.20, false)
			_spawn_light_pulse(pos, Color("#fde047"), 82.0, 0.32, 0.16)
		"low_flash":
			rings.append({"pos": pos, "r": 6.0, "max_r": 46.0, "col": Color("#38bdf8"), "life": 0.18, "age": 0.0, "w": 4.2})
			_spawn_slash(pos, Color("#38bdf8"), 126.0, 20.0, 0.0, 0.18, true)
			_spawn_streaks(pos, Color("#7dd3fc"), 5, 220.0)
		"grab_telegraph":
			rings.append({"pos": pos, "r": 54.0, "max_r": 12.0, "col": col, "life": 0.18, "age": 0.0, "w": 4.5})
			_spawn_streaks(pos, col, 4, 150.0)
		"overwhelm_surge":
			rings.append({"pos": pos, "r": 12.0, "max_r": 86.0, "col": col, "life": 0.22, "age": 0.0, "w": 5.0})
			_spawn_slash(pos, Color.WHITE, 138.0, 22.0, 0.0, 0.16, false)
			_spawn_streaks(pos, col, 7, 320.0)
		"air_chase_ring":
			rings.append({"pos": pos, "r": 14.0, "max_r": 76.0, "col": col, "life": 0.20, "age": 0.0, "w": 4.6})
			_spawn_streaks(pos, Color.WHITE, 6, 260.0)
		"bounce_lift":
			rings.append({"pos": pos, "r": 16.0, "max_r": 108.0, "col": col, "life": 0.26, "age": 0.0, "w": 5.5})
			_spawn_slash(pos + Vector2(0.0, -18.0), Color.WHITE, 132.0, 24.0, -PI * 0.5, 0.20, false)
			_spawn_streaks(pos, col, 8, 300.0)
		"combo_milestone":
			rings.append({"pos": pos, "r": 18.0, "max_r": 124.0, "col": col, "life": 0.24, "age": 0.0, "w": 5.2})
			starbursts.append({"pos": pos, "r": 56.0, "col": col, "life": 0.18, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 7})
		"adv_plus":
			rings.append({"pos": pos, "r": 12.0, "max_r": 56.0, "col": Color("#38bdf8"), "life": 0.22, "age": 0.0, "w": 4.2})
			_spawn_streaks(pos, Color("#7dd3fc"), 5, 210.0)
		"adv_minus":
			rings.append({"pos": pos, "r": 10.0, "max_r": 52.0, "col": Color("#fb7185"), "life": 0.24, "age": 0.0, "w": 4.5})
			_spawn_streaks(pos, Color("#fb7185"), 5, 195.0)
		"super_ring":
			rings.append({"pos": pos, "r": 20.0, "max_r": 150.0, "col": col, "life": 0.36, "age": 0.0, "w": 6.5})
			rings.append({"pos": pos, "r": 14.0, "max_r": 110.0, "col": Color.WHITE, "life": 0.24, "age": 0.0, "w": 4.0})
			starbursts.append({"pos": pos, "r": 76.0, "col": col, "life": 0.24, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 10})
			_spawn_streaks(pos, col, 22, 600.0)
		"ink_burst":
			for i in range(16):
				var a: float = GameState.vrandf() * TAU
				var spd: float = GameState.vrandf_range(75.0, 270.0)
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(a), sin(a)) * spd,
					"r": GameState.vrandf_range(9.0, 23.0),
					"col": col,
					"life": GameState.vrandf_range(0.32, 0.58),
					"age": 0.0,
					"mode": "ink",
					"rot": GameState.vrandf() * TAU,
				})
		"bubble_pop":
			for i in range(6):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-16, 16), GameState.vrandf_range(-10, 10)),
					"vel": Vector2(GameState.vrandf_range(-65, 65), GameState.vrandf_range(-160, -55)),
					"r": GameState.vrandf_range(4.5, 11.0),
					"col": col,
					"life": GameState.vrandf_range(0.35, 0.68),
					"age": 0.0,
					"mode": "bubble",
				})
		"foot_dust":
			for fd_i in range(3):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-8.0, 8.0), GameState.vrandf_range(-4.0, 0.0)),
					"vel": Vector2(GameState.vrandf_range(-48.0, 48.0), GameState.vrandf_range(-38.0, -12.0)),
					"r": GameState.vrandf_range(4.0, 7.5),
					"col": Color(0.82, 0.88, 0.92).lerp(col, 0.25),
					"life": GameState.vrandf_range(0.22, 0.36),
					"age": 0.0,
					"mode": "dust",
				})
		"land_puff":
			for lp_i in range(7):
				var side_l: float = -1.0 if lp_i % 2 == 0 else 1.0
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-20.0, 20.0), GameState.vrandf_range(-6.0, 0.0)),
					"vel": Vector2(side_l * GameState.vrandf_range(55.0, 155.0), GameState.vrandf_range(-42.0, -10.0)),
					"r": GameState.vrandf_range(6.0, 11.0),
					"col": Color(0.84, 0.90, 0.96).lerp(col, 0.28),
					"life": GameState.vrandf_range(0.26, 0.44),
					"age": 0.0,
					"mode": "dust",
				})
			for lb_i in range(4):
				var l_ang: float = GameState.vrandf_range(-PI * 0.88, -PI * 0.12)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-18.0, 18.0), -2.0),
					"vel": Vector2(cos(l_ang), sin(l_ang)) * GameState.vrandf_range(75.0, 185.0),
					"r": GameState.vrandf_range(3.8, 7.2),
					"col": Color("#e0f2fe") if lb_i % 2 == 0 else col.lightened(0.32),
					"life": GameState.vrandf_range(0.24, 0.42),
					"age": 0.0,
					"mode": "bubble" if lb_i < 2 else "droplet",
				})
		"cast_fire":
			rings.append({"pos": pos, "r": 8.0, "max_r": 46.0, "col": Color("#fb923c"), "life": 0.16, "age": 0.0, "w": 4.5})
			for cf_i in range(6):
				var ca: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(ca) * GameState.vrandf_range(70.0, 180.0), sin(ca) * GameState.vrandf_range(70.0, 160.0) - 50.0),
					"r": GameState.vrandf_range(5.0, 10.0),
					"col": Color("#f97316") if cf_i % 2 == 0 else Color("#fde047"),
					"life": GameState.vrandf_range(0.18, 0.32),
					"age": 0.0,
					"mode": "flame",
				})
		"cast_water":
			rings.append({"pos": pos, "r": 10.0, "max_r": 52.0, "col": Color("#38bdf8"), "life": 0.18, "age": 0.0, "w": 4.5})
			for cw_i in range(6):
				var wa: float = GameState.vrandf_range(-PI * 0.9, -PI * 0.1)
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(wa), sin(wa)) * GameState.vrandf_range(110.0, 240.0),
					"r": GameState.vrandf_range(4.5, 8.5),
					"col": Color("#38bdf8") if cw_i % 2 == 0 else Color("#e0f2fe"),
					"life": GameState.vrandf_range(0.22, 0.36),
					"age": 0.0,
					"mode": "droplet",
				})
		"cast_earth":
			rings.append({"pos": pos, "r": 10.0, "max_r": 54.0, "col": col, "life": 0.18, "age": 0.0, "w": 5.0})
			for ce_i in range(6):
				var ea: float = GameState.vrandf_range(-PI * 0.9, -PI * 0.1)
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(ea), sin(ea)) * GameState.vrandf_range(110.0, 250.0),
					"r": GameState.vrandf_range(5.0, 9.0),
					"col": col if ce_i % 3 == 0 else Color(0.42, 0.33, 0.28),
					"life": GameState.vrandf_range(0.24, 0.38),
					"age": 0.0,
					"mode": "shard",
					"rot": GameState.vrandf() * TAU,
				})
		"cast_air":
			crescents.append({"pos": pos, "r": 36.0, "ang": GameState.vrandf() * TAU, "spin": 10.0, "col": col, "life": 0.18, "age": 0.0})
			rings.append({"pos": pos, "r": 10.0, "max_r": 54.0, "col": Color(0.88, 0.99, 1.0), "life": 0.18, "age": 0.0, "w": 4.0})
		"cast_electric":
			_spawn_streaks(pos, col, 8, 280.0)
			rings.append({"pos": pos, "r": 8.0, "max_r": 46.0, "col": Color.WHITE, "life": 0.16, "age": 0.0, "w": 3.5})
		"cast_ink":
			rings.append({"pos": pos, "r": 10.0, "max_r": 48.0, "col": col, "life": 0.18, "age": 0.0, "w": 4.0})
			for ci_i in range(6):
				var ia: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos,
					"vel": Vector2(cos(ia), sin(ia)) * GameState.vrandf_range(60.0, 170.0),
					"r": GameState.vrandf_range(6.0, 12.0),
					"col": Color("#1b1336") if ci_i % 2 == 0 else col,
					"life": GameState.vrandf_range(0.22, 0.36),
					"age": 0.0,
					"mode": "ink",
					"rot": GameState.vrandf() * TAU,
				})
		"cast_bubble":
			rings.append({"pos": pos, "r": 8.0, "max_r": 40.0, "col": col, "life": 0.16, "age": 0.0, "w": 3.5})
			for cb_i in range(4):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-10.0, 10.0), GameState.vrandf_range(-10.0, 10.0)),
					"vel": Vector2(GameState.vrandf_range(-55.0, 55.0), GameState.vrandf_range(-120.0, -40.0)),
					"r": GameState.vrandf_range(4.0, 8.0),
					"col": col,
					"life": GameState.vrandf_range(0.26, 0.44),
					"age": 0.0,
					"mode": "bubble",
				})
		"proj_explode_electric":
			_spawn_streaks(pos, col, 12, 420.0)
			_spawn_streaks(pos, Color.WHITE, 6, 320.0)
			starbursts.append({"pos": pos, "r": 52.0, "col": col, "life": 0.18, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 7})
			rings.append({"pos": pos, "r": 12.0, "max_r": 86.0, "col": col, "life": 0.22, "age": 0.0, "w": 5.5})
			rings.append({"pos": pos, "r": 8.0, "max_r": 56.0, "col": Color.WHITE, "life": 0.16, "age": 0.0, "w": 3.5})
		"spark":
			_spawn_streaks(pos, col, 6, 260.0)
		"hit_air":
			for c_i in range(3):
				crescents.append({
					"pos": pos + Vector2(GameState.vrandf_range(-14.0, 14.0), GameState.vrandf_range(-14.0, 14.0)),
					"r": GameState.vrandf_range(34.0, 56.0),
					"ang": GameState.vrandf() * TAU,
					"spin": GameState.vrandf_range(5.0, 11.0) * (1.0 if c_i % 2 == 0 else -1.0),
					"col": col.lerp(Color.WHITE, 0.35),
					"life": 0.24,
					"age": 0.0,
				})
			_spawn_streaks(pos, Color(0.88, 0.99, 1.0), 8, 380.0)
			rings.append({"pos": pos, "r": 12.0, "max_r": 76.0, "col": Color(0.85, 0.99, 1.0), "life": 0.20, "age": 0.0, "w": 4.0})
		"hit_earth":
			_spawn_slash(pos, Color("#22c55e").lerp(col, 0.4), 142.0, 36.0, GameState.vrandf_range(-0.5, 0.5), 0.20, false)
			_spawn_light_pulse(pos, col, 130.0, 0.34, 0.24)
			for sh_i in range(9):
				var sa: float = GameState.vrandf_range(-PI * 0.95, -PI * 0.05) if sh_i < 6 else GameState.vrandf() * TAU
				var spd: float = GameState.vrandf_range(160.0, 390.0)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-12, 12), GameState.vrandf_range(-12, 12)),
					"vel": Vector2(cos(sa), sin(sa)) * spd,
					"r": GameState.vrandf_range(6.0, 12.0),
					"col": Color("#22c55e") if sh_i % 3 == 0 else Color(0.38, 0.30, 0.26),
					"life": GameState.vrandf_range(0.28, 0.48),
					"age": 0.0,
					"mode": "shard",
					"rot": GameState.vrandf() * TAU,
				})
			rings.append({"pos": pos, "r": 14.0, "max_r": 92.0, "col": col, "life": 0.24, "age": 0.0, "w": 6.5})
		"hit_fire":
			_spawn_slash(pos, Color("#fb923c"), 154.0, 38.0, GameState.vrandf_range(-0.7, 0.7), 0.20, GameState.vrandf() < 0.5)
			_spawn_light_pulse(pos, Color("#fb923c"), 165.0, 0.42, 0.26)
			for fl_i in range(11):
				var fa: float = GameState.vrandf() * TAU
				var f_spd: float = GameState.vrandf_range(90.0, 310.0)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-14, 14), GameState.vrandf_range(-14, 14)),
					"vel": Vector2(cos(fa) * f_spd, sin(fa) * f_spd - 90.0),
					"r": GameState.vrandf_range(7.0, 15.0),
					"col": Color("#ef4444") if fl_i % 3 == 0 else (Color("#f97316") if fl_i % 3 == 1 else Color("#fde047")),
					"life": GameState.vrandf_range(0.26, 0.44),
					"age": 0.0,
					"mode": "flame",
				})
			starbursts.append({"pos": pos, "r": 48.0, "col": Color("#fb923c"), "life": 0.16, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 7})
			rings.append({"pos": pos, "r": 14.0, "max_r": 86.0, "col": Color("#fb923c"), "life": 0.22, "age": 0.0, "w": 5.5})
		"hit_water":
			_spawn_slash(pos, Color("#38bdf8"), 148.0, 36.0, GameState.vrandf_range(-0.6, 0.6), 0.20, GameState.vrandf() < 0.5)
			_spawn_light_pulse(pos, Color("#38bdf8"), 140.0, 0.36, 0.24)
			for dr_i in range(11):
				var da: float = GameState.vrandf_range(-PI * 0.96, -PI * 0.04) if dr_i < 7 else GameState.vrandf() * TAU
				var d_spd: float = GameState.vrandf_range(150.0, 380.0)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-10, 10), GameState.vrandf_range(-10, 10)),
					"vel": Vector2(cos(da), sin(da)) * d_spd,
					"r": GameState.vrandf_range(5.0, 10.5),
					"col": Color("#38bdf8") if dr_i % 2 == 0 else Color("#bae6fd"),
					"life": GameState.vrandf_range(0.28, 0.48),
					"age": 0.0,
					"mode": "droplet",
				})
			crescents.append({"pos": pos, "r": 42.0, "ang": GameState.vrandf() * TAU, "spin": 6.5, "col": Color("#bae6fd"), "life": 0.22, "age": 0.0})
			rings.append({"pos": pos, "r": 12.0, "max_r": 88.0, "col": Color("#38bdf8"), "life": 0.25, "age": 0.0, "w": 5.0})
			rings.append({"pos": pos, "r": 8.0, "max_r": 58.0, "col": Color.WHITE, "life": 0.18, "age": 0.0, "w": 3.0})
		"hit_electric":
			_spawn_slash(pos, Color("#38bdf8"), 152.0, 32.0, GameState.vrandf_range(-0.9, 0.9), 0.17, false)
			_spawn_slash(pos, Color("#fde047"), 124.0, 22.0, GameState.vrandf_range(-0.9, 0.9), 0.14, true)
			_spawn_light_pulse(pos, Color("#38bdf8"), 155.0, 0.44, 0.22)
			_spawn_streaks(pos, Color("#38bdf8"), 12, 460.0)
			_spawn_streaks(pos, Color("#fde047"), 7, 360.0)
			starbursts.append({"pos": pos, "r": 54.0, "col": Color("#38bdf8"), "life": 0.17, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 8})
			rings.append({"pos": pos, "r": 10.0, "max_r": 86.0, "col": Color("#fde047"), "life": 0.20, "age": 0.0, "w": 4.8})
			rings.append({"pos": pos, "r": 8.0, "max_r": 54.0, "col": Color.WHITE, "life": 0.15, "age": 0.0, "w": 3.0})
		"hit_ink":
			for ik_i in range(10):
				var ia: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-10.0, 10.0), GameState.vrandf_range(-10.0, 10.0)),
					"vel": Vector2(cos(ia), sin(ia)) * GameState.vrandf_range(95.0, 260.0),
					"r": GameState.vrandf_range(7.0, 15.0),
					"col": Color("#1b1336") if ik_i % 2 == 0 else col,
					"life": GameState.vrandf_range(0.28, 0.48),
					"age": 0.0,
					"mode": "ink",
					"rot": GameState.vrandf() * TAU,
				})
			rings.append({"pos": pos, "r": 12.0, "max_r": 82.0, "col": col, "life": 0.22, "age": 0.0, "w": 5.0})
		"hit_void":
			_spawn_slash(pos, Color("#c084fc"), 168.0, 42.0, GameState.vrandf_range(-0.8, 0.8), 0.22, GameState.vrandf() < 0.5)
			_spawn_light_pulse(pos, Color("#a855f7"), 175.0, 0.44, 0.28)
			for vd_i in range(8):
				var va: float = GameState.vrandf() * TAU
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-12.0, 12.0), GameState.vrandf_range(-12.0, 12.0)),
					"vel": Vector2(cos(va), sin(va)) * GameState.vrandf_range(130.0, 340.0),
					"r": GameState.vrandf_range(6.0, 12.0),
					"col": Color("#a855f7") if vd_i % 2 == 0 else Color("#f43f5e"),
					"life": GameState.vrandf_range(0.28, 0.46),
					"age": 0.0,
					"mode": "shard",
					"rot": GameState.vrandf() * TAU,
				})
			starbursts.append({"pos": pos, "r": 58.0, "col": Color("#c084fc"), "life": 0.19, "age": 0.0, "rot": GameState.vrandf() * TAU, "pts": 9})
			rings.append({"pos": pos, "r": 14.0, "max_r": 96.0, "col": Color("#ffd166"), "life": 0.25, "age": 0.0, "w": 6.0})
		"gold_coins":
			for i in range(12):
				var a: float = GameState.vrandf_range(-PI * 0.92, -PI * 0.08)
				var spd: float = GameState.vrandf_range(180.0, 420.0)
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-28, 28), GameState.vrandf_range(-20, 10)),
					"vel": Vector2(cos(a) * spd, sin(a) * spd),
					"r": GameState.vrandf_range(6.0, 11.0),
					"col": Color("#fbbf24") if i % 3 != 0 else Color("#fef08a"),
					"life": GameState.vrandf_range(0.42, 0.75),
					"age": 0.0,
					"mode": "coin",
				})
		"rage_flame":
			for i in range(5):
				particles.append({
					"pos": pos + Vector2(GameState.vrandf_range(-26, 26), GameState.vrandf_range(-12, 16)),
					"vel": Vector2(GameState.vrandf_range(-40, 40), GameState.vrandf_range(-170, -80)),
					"r": GameState.vrandf_range(6.0, 12.0),
					"col": Color("#f43f5e") if i % 2 == 0 else Color("#fbbf24"),
					"life": GameState.vrandf_range(0.28, 0.50),
					"age": 0.0,
					"mode": "flame",
				})
		"guts_glint":
			rings.append({"pos": pos, "r": 18.0, "max_r": 62.0, "col": Color("#fde047"), "life": 0.20, "age": 0.0, "w": 3.5})
			_spawn_streaks(pos, Color("#fde047"), 5, 220.0)
		"callout":
			# Deduplicate identical rapid callouts in place to prevent spam stacks
			for existing in callouts:
				if str(existing["text"]) == text and float(existing["age"]) < 0.35:
					existing["age"] = 0.0
					return
			# Keep at most 1 active callout per horizontal half (max 2 total on screen)
			var is_left_half: bool = (pos.x < 640.0)
			var rem_idx: int = callouts.size() - 1
			while rem_idx >= 0:
				var ep: Vector2 = Vector2(callouts[rem_idx]["pos"])
				if (ep.x < 640.0) == is_left_half:
					callouts.remove_at(rem_idx)
				rem_idx -= 1
			var c_pos := Vector2(clampf(pos.x, 185.0, 1095.0), clampf(pos.y, 205.0, 440.0))
			callouts.append({
				"pos": c_pos,
				"text": text,
				"col": col,
				"life": 0.85,
				"age": 0.0,
			})
			if callouts.size() > 2:
				callouts.remove_at(0)
	_trim_particles()


## Caps active particle count at MAX_PARTICLES by trimming the oldest entries first for stable 60 FPS on Web/Mobile.
func _trim_particles() -> void:
	if particles.size() > MAX_PARTICLES:
		particles = particles.slice(particles.size() - MAX_PARTICLES)
	if rings.size() > 6:
		rings = rings.slice(rings.size() - 6)
	if starbursts.size() > 4:
		starbursts = starbursts.slice(starbursts.size() - 4)


func _spawn_streaks(pos: Vector2, col: Color, count: int, max_spd: float) -> void:
	for i in range(count):
		var a: float = GameState.vrandf() * TAU
		var spd: float = GameState.vrandf_range(max_spd * 0.38, max_spd)
		particles.append({
			"pos": pos,
			"vel": Vector2(cos(a), sin(a)) * spd,
			"r": GameState.vrandf_range(4.0, 9.0),
			"col": col,
			"life": GameState.vrandf_range(0.16, 0.30),
			"age": 0.0,
			"mode": "streak",
		})
	_trim_particles()


func _process(dt: float) -> void:
	if paused:
		return
	var i: int = particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p["age"] = float(p["age"]) + dt
		if float(p["age"]) >= float(p["life"]):
			particles.remove_at(i)
		else:
			var m_str: String = str(p["mode"])
			if m_str in ["shard", "droplet", "coin"]:
				p["vel"] = Vector2(p["vel"]) + Vector2(0.0, 920.0 * dt)
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * dt
			var damp: float = maxf(0.0, 1.0 - (0.8 if m_str in ["shard", "droplet", "coin"] else 2.4) * dt)
			p["vel"] = Vector2(p["vel"]) * damp
		i -= 1

	var cr_idx: int = crescents.size() - 1
	while cr_idx >= 0:
		var cr: Dictionary = crescents[cr_idx]
		cr["age"] = float(cr["age"]) + dt
		cr["ang"] = float(cr["ang"]) + float(cr["spin"]) * dt
		if float(cr["age"]) >= float(cr["life"]):
			crescents.remove_at(cr_idx)
		cr_idx -= 1

	var r_idx: int = rings.size() - 1
	while r_idx >= 0:
		var r: Dictionary = rings[r_idx]
		r["age"] = float(r["age"]) + dt
		if float(r["age"]) >= float(r["life"]):
			rings.remove_at(r_idx)
		r_idx -= 1

	var s_idx: int = starbursts.size() - 1
	while s_idx >= 0:
		var sb: Dictionary = starbursts[s_idx]
		sb["age"] = float(sb["age"]) + dt
		if float(sb["age"]) >= float(sb["life"]):
			starbursts.remove_at(s_idx)
		s_idx -= 1

	var sl_idx: int = slashes.size() - 1
	while sl_idx >= 0:
		var sl: Dictionary = slashes[sl_idx]
		sl["age"] = float(sl["age"]) + dt
		if float(sl["age"]) >= float(sl["life"]):
			slashes.remove_at(sl_idx)
		sl_idx -= 1

	var lp_idx: int = light_pulses.size() - 1
	while lp_idx >= 0:
		var lp: Dictionary = light_pulses[lp_idx]
		lp["age"] = float(lp["age"]) + dt
		if float(lp["age"]) >= float(lp["life"]):
			light_pulses.remove_at(lp_idx)
		lp_idx -= 1

	var c_idx: int = callouts.size() - 1
	while c_idx >= 0:
		var c: Dictionary = callouts[c_idx]
		c["age"] = float(c["age"]) + dt
		c["pos"] = Vector2(c["pos"]) + Vector2(0.0, -46.0 * dt)
		if float(c["age"]) >= float(c["life"]):
			callouts.remove_at(c_idx)
		c_idx -= 1

	var has_any: bool = not (particles.is_empty() and rings.is_empty() and starbursts.is_empty() and crescents.is_empty() and slashes.is_empty() and light_pulses.is_empty() and dynamic_lights.is_empty() and callouts.is_empty() and ink_veils.is_empty() and ink_hazards.is_empty() and not bool(transition_tunnel.get("active", false)))
	if has_any or _was_non_empty:
		queue_redraw()
		_was_non_empty = has_any


func _draw() -> void:
	var aa: bool = not _is_web
	var ring_segs: int = 18 if _is_web else 28
	var arc_segs: int = 10 if _is_web else 16
	var arc_inner_segs: int = 8 if _is_web else 14

	# 0a. Soft Dynamic Underwater Light Pools & Ground Reflections (projectiles + active attacks + impact flashes)
	if GameState.tex_glow != null:
		for dl in dynamic_lights:
			var dl_p: Vector2 = Vector2(dl.get("pos", Vector2.ZERO))
			var dl_r: float = float(dl.get("r", 90.0))
			var dl_c: Color = dl.get("col", Color.WHITE)
			var dl_a: float = float(dl.get("alpha", 0.24))
			draw_texture_rect(GameState.tex_glow, Rect2(dl_p.x - dl_r, dl_p.y - dl_r, dl_r * 2.0, dl_r * 2.0), false, Color(dl_c.r, dl_c.g, dl_c.b, dl_a))
			var floor_d: float = Fighter.FLOOR_Y - dl_p.y
			if floor_d >= -30.0 and floor_d <= 220.0:
				var refl_k: float = clampf(1.0 - maxf(0.0, floor_d) / 220.0, 0.0, 1.0)
				var rx: float = dl_r * 0.96
				var ry: float = dl_r * 0.24
				draw_texture_rect(GameState.tex_glow, Rect2(dl_p.x - rx, Fighter.FLOOR_Y - ry * 0.65, rx * 2.0, ry * 2.0), false, Color(dl_c.r, dl_c.g, dl_c.b, dl_a * 0.72 * refl_k))
				var crx: float = rx * 0.55
				var cry: float = dl_r * 0.14
				draw_texture_rect(GameState.tex_glow, Rect2(dl_p.x - crx, Fighter.FLOOR_Y - cry * 0.60, crx * 2.0, cry * 2.0), false, Color(minf(1.0, dl_c.r + 0.35), minf(1.0, dl_c.g + 0.35), minf(1.0, dl_c.b + 0.35), dl_a * 0.56 * refl_k))
		for lp in light_pulses:
			var lpt: float = clampf(float(lp["age"]) / float(lp["life"]), 0.0, 1.0)
			var lpp: Vector2 = Vector2(lp["pos"])
			var lpr: float = float(lp["r"]) * lerpf(0.75, 1.35, pow(lpt, 0.45))
			var lpc: Color = lp["col"]
			var lpa: float = float(lp["alpha"]) * (1.0 - lpt)
			draw_texture_rect(GameState.tex_glow, Rect2(lpp.x - lpr, lpp.y - lpr, lpr * 2.0, lpr * 2.0), false, Color(lpc.r, lpc.g, lpc.b, lpa))

	# 0. Foreground Billowing Ink Veil Shroud (painterly mist wisps + ink blots, zero wireframe arcs)
	for v in ink_veils:
		var vpos: Vector2 = Vector2(v.get("pos", Vector2.ZERO))
		var vrad: float = float(v.get("radius", 138.0))
		var vage: float = float(v.get("age", 0.0))
		var vdur: float = maxf(0.1, float(v.get("duration", 2.6)))
		var vfade: float = minf(1.0, vage / 0.16) * (1.0 if vage < vdur - 0.32 else maxf(0.0, (vdur - vage) / 0.32))
		var own_idx: int = int(v.get("owner_idx", 0))
		var rim_c: Color = Color("#38bdf8") if own_idx == 0 else Color("#e879f9")
		var b_col: Color = v.get("ink_col", Color("#1b1336"))
		var a_col: Color = v.get("accent_col", rim_c).lerp(rim_c, 0.45)
		for f_i in range(4):
			var ang_f: float = float(f_i) * (TAU / 4.0) - vage * 1.15
			var off_f: Vector2 = Vector2(cos(ang_f) * vrad * 0.42, -18.0 + sin(ang_f * 1.3) * 14.0)
			var puff_r: float = vrad * (0.44 if f_i % 2 == 0 else 0.36)
			if GameState.tex_mist_puff != null:
				draw_set_transform(vpos + off_f, vage * (0.5 if f_i % 2 == 0 else -0.4), Vector2(1.18, 0.78))
				draw_texture_rect(GameState.tex_mist_puff, Rect2(-puff_r, -puff_r, puff_r * 2.0, puff_r * 2.0), false, Color(b_col.r, b_col.g, b_col.b, 0.34 * vfade))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			elif GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(vpos.x + off_f.x - puff_r, vpos.y + off_f.y - puff_r, puff_r * 2.0, puff_r * 2.0), false, Color(b_col.r, b_col.g, b_col.b, 0.28 * vfade))
			var drop_p: Vector2 = vpos + Vector2(cos(ang_f * 1.7 + 0.8) * vrad * 0.56, -12.0 - fposmod(vage * 28.0 + float(f_i) * 19.0, 56.0))
			if GameState.tex_ink_blot != null:
				draw_set_transform(drop_p, ang_f, Vector2.ONE)
				draw_texture_rect(GameState.tex_ink_blot, Rect2(-7.0, -7.0, 14.0, 14.0), false, Color(a_col.r, a_col.g, a_col.b, 0.42 * vfade))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			elif GameState.tex_spark_star != null:
				draw_texture_rect(GameState.tex_spark_star, Rect2(drop_p.x - 8.0, drop_p.y - 8.0, 16.0, 16.0), false, Color(a_col.r, a_col.g, a_col.b, 0.46 * vfade))

	# 0b. Active Elemental Ink Synergy Hazards (Volt Puddle lightning arcs / Scalding Steam mist plumes)
	for hz in ink_hazards:
		var hp: Vector2 = Vector2(hz.get("pos", Vector2.ZERO))
		var hrad: float = float(hz.get("radius", 115.0))
		var hage: float = float(hz.get("age", 0.0))
		var hlife: float = maxf(0.1, float(hz.get("life", 1.2)))
		var hfade: float = clampf(1.0 - maxf(0.0, hage - hlife * 0.65) / (hlife * 0.35), 0.0, 1.0)
		var hkind: String = str(hz.get("kind", "volt_puddle"))
		if hkind == "volt_puddle":
			if GameState.tex_ink_puddle != null:
				draw_texture_rect(GameState.tex_ink_puddle, Rect2(hp.x - hrad * 1.12, Fighter.FLOOR_Y - 26.0, hrad * 2.24, 58.0), false, Color(0.06, 0.38, 0.62, 0.80 * hfade))
			if GameState.tex_glow != null:
				draw_texture_rect(GameState.tex_glow, Rect2(hp.x - hrad * 1.05, Fighter.FLOOR_Y - 46.0, hrad * 2.1, 92.0), false, Color(0.22, 0.88, 1.0, 0.56 * hfade))
			if GameState.tex_vortex_ring != null:
				var vr_sc: float = 0.88 + 0.14 * sin(hage * 16.0)
				draw_texture_rect(GameState.tex_vortex_ring, Rect2(hp.x - hrad * vr_sc, Fighter.FLOOR_Y - 28.0, hrad * 2.0 * vr_sc, 60.0), false, Color(0.99, 0.90, 0.32, 0.78 * hfade))
			if GameState.tex_lightning_bolt != null:
				for b_i in range(3):
					var bx_o: float = sin(hage * 19.0 + float(b_i) * 2.1) * hrad * 0.28
					var by_o: float = Fighter.FLOOR_Y - 12.0 - float(b_i) * 14.0
					var b_ang: float = sin(hage * 27.0 + float(b_i) * 1.7) * 0.28
					var b_len: float = hrad * (1.25 - float(b_i) * 0.16)
					var b_fy: float = -1.0 if ((int(hage * 18.0) + b_i) % 2 == 0) else 1.0
					draw_set_transform(Vector2(hp.x + bx_o, by_o), b_ang, Vector2(1.0, b_fy))
					var b_col: Color = Color(0.22, 0.88, 1.0, 0.92 * hfade) if b_i != 1 else Color(1.0, 0.95, 0.45, 0.95 * hfade)
					draw_texture_rect(GameState.tex_lightning_bolt, Rect2(-b_len * 0.5, -24.0, b_len, 48.0), false, b_col)
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_spark_star != null:
				for sp_i in range(3):
					var sp_p: float = fposmod(hage * 5.2 + float(sp_i) * 0.33, 1.0)
					var sp_x: float = hp.x + sin(float(sp_i) * 2.9 + floorf(hage * 5.2) * 1.7) * hrad * 0.72
					var sp_y: float = Fighter.FLOOR_Y - 6.0 - sp_p * 34.0
					var sp_r: float = (18.0 + sin(sp_p * PI) * 16.0)
					draw_texture_rect(GameState.tex_spark_star, Rect2(sp_x - sp_r, sp_y - sp_r, sp_r * 2.0, sp_r * 2.0), false, Color(1.0, 0.96, 0.55, sin(sp_p * PI) * 0.92 * hfade))
		else:
			if GameState.tex_ink_puddle != null:
				draw_texture_rect(GameState.tex_ink_puddle, Rect2(hp.x - hrad, Fighter.FLOOR_Y - 22.0, hrad * 2.0, 50.0), false, Color(0.45, 0.14, 0.06, 0.65 * hfade))
			for s_i in range(6):
				var frac_s: float = fposmod(hage * 0.85 + float(s_i) * 0.17, 1.0)
				var sx: float = hp.x + lerpf(-hrad * 0.70, hrad * 0.70, float(s_i) / 5.0) + sin(hage * 4.5 + float(s_i) * 1.6) * 14.0
				var sy: float = Fighter.FLOOR_Y - 14.0 - frac_s * 135.0
				var sr: float = lerpf(36.0, 68.0, frac_s)
				var s_tint: Color = Color(1.0, 0.45, 0.14).lerp(Color(0.95, 0.94, 0.92), clampf(frac_s * 1.35, 0.0, 1.0))
				var s_a: float = sin(frac_s * PI) * 0.62 * hfade
				if GameState.tex_mist_puff != null:
					draw_set_transform(Vector2(sx, sy), hage * 0.6 + float(s_i), Vector2.ONE)
					draw_texture_rect(GameState.tex_mist_puff, Rect2(-sr, -sr, sr * 2.0, sr * 2.0), false, Color(s_tint.r, s_tint.g, s_tint.b, s_a))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				elif GameState.tex_glow != null:
					draw_texture_rect(GameState.tex_glow, Rect2(sx - sr, sy - sr, sr * 2.0, sr * 2.0), false, Color(s_tint.r, s_tint.g, s_tint.b, s_a))

	if bool(transition_tunnel.get("active", false)):
		var tprog: float = clampf(float(transition_tunnel.get("prog", 0.0)), 0.0, 1.0)
		if tprog >= 0.18 and tprog <= 0.88:
			var tdir: float = float(transition_tunnel.get("dir", 1.0))
			var tfade: float = sin(clampf((tprog - 0.18) / 0.70, 0.0, 1.0) * PI)
			var tcol: Color = transition_tunnel.get("col", Color("#38bdf8"))
			var flow_v := Vector2(-tdir, 0.34).normalized()
			for k in range(12):
				var py: float = 82.0 + float(k) * 52.0
				var px_t: float = fmod(tprog * 2650.0 * (-tdir) + float(k) * 290.0 + 4800.0, 1740.0) - 220.0
				var p0 := Vector2(px_t, py)
				var p1: Vector2 = p0 + flow_v * (145.0 + float(k % 3) * 65.0)
				draw_line(p0, p1, Color(tcol.r, tcol.g, tcol.b, 0.44 * tfade), 4.0 if k % 2 == 0 else 2.2, aa)
				draw_line(p0, p0 + flow_v * 70.0, Color(1.0, 1.0, 1.0, 0.62 * tfade), 1.8, aa)
				if GameState.tex_mist_puff != null and k % 2 == 0:
					var mr_f: float = 34.0 + float(k % 3) * 14.0
					draw_texture_rect(GameState.tex_mist_puff, Rect2(px_t - mr_f, py - mr_f * 0.6, mr_f * 2.0, mr_f * 1.2), false, Color(0.84, 0.98, 1.0, 0.30 * tfade))
				if GameState.tex_bubble != null:
					var br_f: float = 7.0 + float(k % 4) * 3.5
					draw_texture_rect(GameState.tex_bubble, Rect2(px_t - br_f, py - br_f, br_f * 2.0, br_f * 2.0), false, Color(0.94, 0.99, 1.0, 0.86 * tfade))
			if GameState.tex_rock_shard != null:
				for s_i in range(6):
					var sy_d: float = 110.0 + float(s_i) * 92.0
					var sx_d: float = fmod(tprog * 2100.0 * (-tdir) + float(s_i) * 340.0 + 4800.0, 1680.0) - 180.0
					var sr_d: float = 10.0 + float(s_i % 3) * 5.0
					draw_set_transform(Vector2(sx_d, sy_d), tprog * 14.0 * (-tdir) + float(s_i), Vector2.ONE)
					draw_texture_rect(GameState.tex_rock_shard, Rect2(-sr_d, -sr_d, sr_d * 2.0, sr_d * 2.0), false, Color(0.72, 0.64, 0.54, 0.78 * tfade))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 1. Spiky Anime Impact Starbursts & Calligraphy Ink-Brush Slashes!
	if GameState.tex_slash_arc != null:
		for sl in slashes:
			var st: float = clampf(float(sl["age"]) / float(sl["life"]), 0.0, 1.0)
			var sa: float = 1.0 - pow(st, 1.35)
			var sp: Vector2 = Vector2(sl["pos"])
			var sl_len: float = float(sl["len"]) * lerpf(0.72, 1.24, pow(st, 0.45))
			var sl_th: float = float(sl["thick"]) * lerpf(1.18, 0.42, st)
			var s_col: Color = sl["col"]
			var fy: float = -1.0 if bool(sl.get("flip_y", false)) else 1.0
			draw_set_transform(sp, float(sl["ang"]), Vector2(1.0, fy))
			# Dark ink outer border for crisp anime contrast
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sl_len * 0.5, -sl_th * 0.62, sl_len, sl_th * 1.24), false, Color(0.03, 0.04, 0.10, sa * 0.62))
			# Main elemental brush stroke
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sl_len * 0.48, -sl_th * 0.48, sl_len * 0.96, sl_th * 0.96), false, Color(s_col.r, s_col.g, s_col.b, sa * 0.92))
			# Hot white core flash in first 38% of lifetime
			if st < 0.38:
				var wk: float = (1.0 - st / 0.38) * 0.92
				draw_texture_rect(GameState.tex_slash_arc, Rect2(-sl_len * 0.38, -sl_th * 0.24, sl_len * 0.76, sl_th * 0.48), false, Color(1.0, 1.0, 1.0, wk))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for sb in starbursts:
		var t: float = clampf(float(sb["age"]) / float(sb["life"]), 0.0, 1.0)
		var pos: Vector2 = Vector2(sb["pos"])
		var max_r: float = float(sb["r"]) * lerpf(0.75, 1.48, pow(t, 0.45))
		var alpha: float = 1.0 - pow(t, 1.3)
		var col: Color = sb["col"]
		var rot: float = float(sb["rot"])
		if GameState.tex_glow != null:
			var gr_sb: float = max_r * 1.05
			draw_texture_rect(GameState.tex_glow, Rect2(pos.x - gr_sb, pos.y - gr_sb, gr_sb * 2.0, gr_sb * 2.0), false, Color(col.r, col.g, col.b, alpha * 0.22))
		if GameState.tex_spark_star != null:
			draw_set_transform(pos, rot, Vector2.ONE)
			draw_texture_rect(GameState.tex_spark_star, Rect2(-max_r, -max_r, max_r * 2.0, max_r * 2.0), false, Color(col.r, col.g, col.b, alpha * 0.72))
			var ir: float = max_r * 0.66
			draw_set_transform(pos, rot + 0.42, Vector2.ONE)
			draw_texture_rect(GameState.tex_spark_star, Rect2(-ir, -ir, ir * 2.0, ir * 2.0), false, Color(1.0, 1.0, 1.0, alpha * 0.66))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var n_pts: int = int(sb["pts"])
			GameState.draw_star_poly(self, pos, max_r, max_r * 0.30, n_pts, rot, Color(col.r, col.g, col.b, alpha * 0.9))

	# 2. Silky Feathered Expanding Shockwave Rings (zero low-poly edges!)
	for r in rings:
		var t: float = clampf(float(r["age"]) / float(r["life"]), 0.0, 1.0)
		var rad: float = lerpf(float(r["r"]), float(r["max_r"]), pow(t, 0.46))
		var c: Color = r["col"]
		var a_r: float = (1.0 - pow(t, 1.25)) * 0.54
		var rp := Vector2(r["pos"])
		if GameState.tex_shock_ring != null:
			var dr: float = minf(rad * 1.12, 160.0)
			draw_set_transform(rp, t * 0.9, Vector2.ONE)
			draw_texture_rect(GameState.tex_shock_ring, Rect2(-dr, -dr, dr * 2.0, dr * 2.0), false, Color(c.r, c.g, c.b, a_r))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_arc(rp, rad, 0.0, TAU, ring_segs, Color(c.r, c.g, c.b, a_r), float(r["w"]) * (1.0 - t * 0.6), aa)

	# 2b. Sweeping Calligraphy Elemental Slash Crescents
	for cr in crescents:
		var ct: float = clampf(float(cr["age"]) / float(cr["life"]), 0.0, 1.0)
		var ca: float = 1.0 - pow(ct, 1.3)
		var cr_pos := Vector2(cr["pos"])
		var cr_r: float = float(cr["r"]) * lerpf(0.70, 1.42, pow(ct, 0.48))
		var cr_ang: float = float(cr["ang"])
		var cr_col: Color = cr["col"]
		if GameState.tex_slash_arc != null:
			var sw_len: float = cr_r * 2.6
			var sw_h: float = cr_r * 0.95
			draw_set_transform(cr_pos, cr_ang, Vector2.ONE)
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sw_len * 0.5, -sw_h * 0.5, sw_len, sw_h), false, Color(cr_col.r, cr_col.g, cr_col.b, ca * 0.88))
			draw_texture_rect(GameState.tex_slash_arc, Rect2(-sw_len * 0.40, -sw_h * 0.24, sw_len * 0.80, sw_h * 0.48), false, Color(1.0, 1.0, 1.0, ca * 0.86))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_arc(cr_pos, cr_r, cr_ang, cr_ang + PI * 1.15, arc_segs, Color(cr_col.r, cr_col.g, cr_col.b, ca * 0.85), 5.5 * ca, aa)

	# 3. Directional Speed-Streaks, Volumetric Bubbles, Shards, Droplets, and Glossy Ink Splatters
	for p in particles:
		var t: float = clampf(float(p["age"]) / float(p["life"]), 0.0, 1.0)
		var c: Color = p["col"]
		var pos: Vector2 = Vector2(p["pos"])
		var vel: Vector2 = Vector2(p["vel"])
		var rad: float = float(p["r"]) * (1.0 - t * 0.6)
		var mode: String = str(p["mode"])
		if mode == "bubble":
			var a: float = 0.85 * (1.0 - t)
			if GameState.tex_bubble != null:
				draw_texture_rect(GameState.tex_bubble, Rect2(pos.x - rad, pos.y - rad, rad * 2.0, rad * 2.0), false, Color(c.r, c.g, c.b, a))
			else:
				draw_circle(pos, rad, Color(c.r, c.g, c.b, a * 0.22))
				draw_arc(pos, rad, 0.0, TAU, 14, Color(0.88, 0.98, 1.0, a), 2.0, aa)
				draw_circle(pos + Vector2(-rad * 0.3, -rad * 0.3), rad * 0.25, Color(1.0, 1.0, 1.0, a))
		elif mode == "ink":
			var a: float = 1.0 - t
			if GameState.tex_ink_blot != null:
				var br: float = rad * 1.45
				draw_set_transform(pos, float(p.get("rot", 0.0)), Vector2.ONE)
				draw_texture_rect(GameState.tex_ink_blot, Rect2(-br, -br, br * 2.0, br * 2.0), false, Color(c.r, c.g, c.b, a * 0.95))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_circle(pos, rad, Color(c.r, c.g, c.b, a * 0.92))
				draw_circle(pos + Vector2(-rad * 0.28, -rad * 0.28), rad * 0.26, Color(0.75, 0.85, 1.0, a * 0.5))
		elif mode == "coin":
			var a: float = 1.0 - t
			draw_circle(pos, rad, Color(c.r, c.g, c.b, a))
			if GameState.tex_spark_star != null:
				var sg: float = rad * 1.9
				draw_texture_rect(GameState.tex_spark_star, Rect2(pos.x - sg, pos.y - sg, sg * 2.0, sg * 2.0), false, Color(1.0, 0.98, 0.72, a * 0.82))
		elif mode == "flame":
			var a: float = 1.0 - t
			if GameState.tex_glow != null:
				var gr: float = rad * 1.45
				draw_texture_rect(GameState.tex_glow, Rect2(pos.x - gr, pos.y - gr, gr * 2.0, gr * 2.0), false, Color(c.r, c.g, c.b, a * 0.92))
			else:
				draw_circle(pos, rad, Color(c.r, c.g, c.b, a * 0.75))
				draw_circle(pos, rad * 0.45, Color(1.0, 0.96, 0.7, a * 0.9))
		elif mode == "shard":
			var a: float = 1.0 - t
			var rot_s: float = float(p.get("rot", 0.0)) + t * 8.0
			if GameState.tex_rock_shard != null:
				var sr_s: float = rad * 1.55
				var tint_s: Color = c.lerp(Color.WHITE, 0.30)
				draw_set_transform(pos, rot_s, Vector2.ONE)
				draw_texture_rect(GameState.tex_rock_shard, Rect2(-sr_s, -sr_s, sr_s * 2.0, sr_s * 2.0), false, Color(tint_s.r, tint_s.g, tint_s.b, a))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				var c0: float = cos(rot_s)
				var s0: float = sin(rot_s)
				var ux := Vector2(c0, s0) * rad
				var uy := Vector2(-s0, c0) * (rad * 0.75)
				_shard_poly[0] = pos + ux
				_shard_poly[1] = pos + uy
				_shard_poly[2] = pos - ux
				_shard_poly[3] = pos - uy
				draw_colored_polygon(_shard_poly, Color(c.r, c.g, c.b, a))
				draw_polyline(_shard_poly, Color(0.12, 0.10, 0.08, a), 1.8, aa)
		elif mode == "dust":
			var a: float = (1.0 - t) * 0.46
			var d_rad: float = float(p["r"]) * (0.95 + t * 0.95)
			if GameState.tex_mist_puff != null:
				draw_texture_rect(GameState.tex_mist_puff, Rect2(pos.x - d_rad, pos.y - d_rad, d_rad * 2.0, d_rad * 2.0), false, Color(c.r, c.g, c.b, a))
			elif GameState.tex_glow != null:
				var dr: float = d_rad * 1.35
				draw_texture_rect(GameState.tex_glow, Rect2(pos.x - dr, pos.y - dr, dr * 2.0, dr * 2.0), false, Color(c.r, c.g, c.b, a))
			else:
				draw_circle(pos, d_rad, Color(c.r, c.g, c.b, a))
		elif mode == "droplet":
			var a: float = 1.0 - t
			var dir_d: Vector2 = vel.normalized() if vel.length_squared() > 1.0 else Vector2.UP
			if GameState.tex_slash_arc != null:
				var d_len: float = rad * 3.4
				var d_w: float = rad * 1.35
				draw_set_transform(pos, dir_d.angle(), Vector2.ONE)
				draw_texture_rect(GameState.tex_slash_arc, Rect2(-d_len * 0.5, -d_w * 0.5, d_len, d_w), false, Color(c.r, c.g, c.b, a * 0.88))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_glow != null:
				var gr: float = rad * 0.95
				draw_texture_rect(GameState.tex_glow, Rect2(pos.x - gr, pos.y - gr, gr * 2.0, gr * 2.0), false, Color(1.0, 1.0, 1.0, a * 0.80))
		else:
			var a: float = 1.0 - t
			var dir_s: Vector2 = vel.normalized() if vel.length_squared() > 1.0 else Vector2.RIGHT
			var s_len: float = clampf(vel.length() * 0.11, 14.0, 48.0)
			if GameState.tex_slash_arc != null:
				draw_set_transform(pos, dir_s.angle(), Vector2.ONE)
				draw_texture_rect(GameState.tex_slash_arc, Rect2(-s_len * 0.72, -rad * 0.85, s_len, rad * 1.7), false, Color(c.r, c.g, c.b, a * 0.92))
				draw_texture_rect(GameState.tex_slash_arc, Rect2(-s_len * 0.45, -rad * 0.40, s_len * 0.72, rad * 0.80), false, Color(1.0, 1.0, 1.0, a * 0.90))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if GameState.tex_glow != null:
				var gr: float = rad * 0.92
				draw_texture_rect(GameState.tex_glow, Rect2(pos.x - gr, pos.y - gr, gr * 2.0, gr * 2.0), false, Color(1.0, 1.0, 1.0, a * 0.86))

	# 4. Crisp Anime Outlined Callout Text (capped to 1 per side, clamped below HUD)
	var font: Font = GameState.ui_font_bold
	if font != null:
		var is_t_callout: bool = GameState.is_touch_active()
		for c in callouts:
			var t: float = clampf(float(c["age"]) / float(c["life"]), 0.0, 1.0)
			var alpha: float = 1.0 if t < 0.62 else (1.0 - (t - 0.62) / 0.38)
			var pos: Vector2 = Vector2(c["pos"])
			var txt: String = str(c["text"])
			var col: Color = c["col"]
			var fsz: int = (22 if t < 0.14 else 19) if is_t_callout else (26 if t < 0.14 else 23)
			for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 3)]:
				GameState.draw_ui_text(self, font, pos + Vector2(-140.0, 0.0) + off, txt, HORIZONTAL_ALIGNMENT_CENTER, 280.0, fsz, Color(0.02, 0.04, 0.1, alpha * 0.92))
			GameState.draw_ui_text(self, font, pos + Vector2(-140.0, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 280.0, fsz, Color(col.r, col.g, col.b, alpha))
