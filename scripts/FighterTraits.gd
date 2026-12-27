class_name FighterTraits
extends RefCounted

## Handles archetype signature trait resources, updates, passive triggers, and active trait payoffs.
##
## Trait archetypes fall into two HUD display models:
##   - 3-pip counters (trait_max = 3.0): cloud, zephyr, terra, aqua
##   - 100-point gauges (trait_max = 100.0): titan, spark, mirage, blaze, kraken

## Initializes or resets a fighter's trait gauge, pip count, and readiness flag for a new round.
static func reset_for_round(f: Fighter) -> void:
	var c: String = str(f.data.get("codename", "titan"))
	f.trait_timer = 0.0
	if c in ["cloud", "zephyr", "terra", "aqua"]:
		f.trait_max = 3.0
		if c == "cloud":
			f.trait_value = 2.0
			f.trait_active_flag = true
		elif c == "terra":
			f.trait_value = 1.0
			f.trait_active_flag = false
		else:
			f.trait_value = 0.0
			f.trait_active_flag = false
	else:
		f.trait_max = 100.0
		f.trait_value = 0.0
		f.trait_active_flag = false


## Builds a localized HUD snapshot dictionary (label, is_pips, value, max, ready, color) for the fighter's trait meter.
static func get_hud_info(f: Fighter) -> Dictionary:
	var c: String = str(f.data.get("codename", "titan"))
	var colors: Dictionary = f.data.get("colors", {})
	var acc: Color = colors.get("accent", Color("#38bdf8"))
	var is_pips: bool = c in ["cloud", "zephyr", "terra", "aqua"]
	return {
		"label": GameState.t("trait_%s" % c),
		"is_pips": is_pips,
		"value": f.trait_value,
		"max": f.trait_max,
		"ready": f.trait_active_flag,
		"color": acc,
	}


## Adds Magma Heat to Blaze when forcing an opponent to block an attack or projectile.
static func on_blaze_block_pressure(f: Fighter) -> void:
	if str(f.data.get("codename", "")) == "blaze":
		f.trait_value = minf(100.0, f.trait_value + 12.0)
		f.trait_timer = 2.6
		f.trait_active_flag = (f.trait_value >= 100.0)


## Awards Aqua a Tidal Flow pip, ink, and minor heal upon evading an eligible high projectile during water slide.
static func on_aqua_evade_projectile(f: Fighter) -> void:
	if str(f.data.get("codename", "")) != "aqua" or f.trait_timer > 0.0:
		return
	f.trait_timer = 0.45
	f.trait_value = minf(3.0, f.trait_value + 1.0)
	f.trait_active_flag = (f.trait_value >= 3.0)
	f.ink = minf(Fighter.INK_MAX, f.ink + 8.0)
	f.hp = minf(f.max_hp, f.hp + 15.0)
	var acc: Color = f.data.get("colors", {}).get("accent", Color("#38bdf8"))
	SfxPlayer.play("bubble", 0.08, -7.0, 1.25)
	f.spawn_vfx.emit("bubble_pop", f.position + Vector2(0.0, -32.0), acc, "")
	f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -124.0), acc, GameState.t("call_flow_evade"))


## Updates Spark Overcharge, Zephyr Tailwind, or Blaze Magma Heat when a signature projectile hits.
static func on_projectile_hit_connected(f: Fighter, proj_kind: String) -> void:
	var codename: String = str(f.data.get("codename", ""))
	if codename == "spark" and proj_kind == "volt_mine" and not f.trait_active_flag:
		f.trait_value = minf(100.0, f.trait_value + 14.0)
	elif codename == "zephyr" and proj_kind == "tornado":
		var prev_tw: float = f.trait_value
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_timer = 3.6
		f.trait_active_flag = true
		f.air_dashes_left = 1
		if f.trait_value > prev_tw:
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -126.0), f.data["colors"]["accent"], GameState.t("call_tailwind"))
	elif codename == "blaze" and proj_kind == "fireball":
		f.trait_value = minf(100.0, f.trait_value + 18.0)
		f.trait_timer = 2.6
		f.trait_active_flag = (f.trait_value >= 100.0)


## Grants trait buildup on melee hit connection for Spark, Zephyr, and Blaze.
static func on_melee_hit_connected(f: Fighter, codename: String) -> void:
	if codename == "spark" and not f.trait_active_flag:
		f.trait_value = minf(100.0, f.trait_value + 14.0)
	elif codename == "zephyr" and (not f.grounded or str(f.current_move.get("tag", "")) in ["special_updraft", "air_cutter", "anti_air"]):
		var prev_tw: float = f.trait_value
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_timer = 3.6
		f.trait_active_flag = true
		f.air_dashes_left = 1
		if f.trait_value > prev_tw:
			f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -126.0), f.data["colors"]["accent"], GameState.t("call_tailwind"))
	elif codename == "blaze":
		var heat_gain: float = 24.0 if bool(f.current_move.get("heavy", false)) else 14.0
		f.trait_value = minf(100.0, f.trait_value + heat_gain)
		f.trait_timer = 2.6
		f.trait_active_flag = (f.trait_value >= 100.0)


## Consumes charged trait stacks and emits bonus effects/projectiles when the current move enters its active frames.
static func on_active_move_triggers(f: Fighter, opponent: Fighter) -> void:
	if str(f.current_move.get("consume_trait", "")) == "titan_crush":
		f.trait_value = 0.0
		f.trait_active_flag = false
		f.spawn_vfx.emit("super_ring", f.position + Vector2(0.0, -56.0), Color("#fbbf24"), "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), Color("#fbbf24"), GameState.t("call_crush"))
	if bool(f.current_move.get("mirage_ambush", false)):
		f.trait_value = 0.0
		f.trait_active_flag = false
		f.flash_timer = 0.10
		f.flash_color = Color("#2ec4b6")
		f.spawn_vfx.emit("ink_burst", f.position + Vector2(0.0, -54.0), Color("#2ec4b6"), "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), Color("#2ec4b6"), GameState.t("call_ambush"))
	if bool(f.current_move.get("blaze_ex_consume", false)):
		f.trait_value = 0.0
		f.trait_active_flag = false
		f.spawn_vfx.emit("rage_flame", f.position + Vector2(0.0, -56.0), Color("#fb923c"), "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -142.0), Color("#fde047"), GameState.t("call_ex_inferno"))
	if bool(f.current_move.get("cloud_overpressure", false)):
		f.trait_value = maxf(0.0, f.trait_value - 1.0)
		f.trait_active_flag = (f.trait_value >= 1.0)

	# Terra 3-Shard Emerald Shatter bonus spire eruption!
	if bool(f.current_move.get("terra_shatter", false)):
		f.trait_value = 0.0
		f.trait_active_flag = false
		var sh_x: float = clampf(opponent.position.x if opponent != null else (f.position.x + float(f.facing) * 200.0), Fighter.LEFT_WALL + 20.0, Fighter.RIGHT_WALL - 20.0)
		var sh_proj := Projectile.new()
		sh_proj.setup(f.player_idx, "earth_spire", Vector2(sh_x, Fighter.FLOOR_Y - 48.0), Vector2.ZERO, 66.0 * float(f.data["power_mult"]), 44.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 1, 0.65, false)
		f.spawn_projectile.emit(sh_proj)
		f.floor_decal_requested.emit(sh_x, "crack", Color("#10b981"))
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), f.data["colors"]["accent"], GameState.t("call_emerald_shatter"))

	# Aqua 3-Flow Tsunami Surge heal + bonus tidal wave!
	if bool(f.current_move.get("aqua_tsunami", false)):
		f.trait_value = 0.0
		f.trait_active_flag = false
		f.hp = minf(f.max_hp, f.hp + 35.0)
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), f.data["colors"]["accent"], GameState.t("call_tsunami_flow"))
		var ex_wave := Projectile.new()
		var tw_start := Vector2(f.position.x + float(f.facing) * 86.0, Fighter.FLOOR_Y - 44.0)
		ex_wave.setup(f.player_idx, "tidal_wave", tw_start, Vector2(float(f.facing) * 520.0, 0.0), 46.0 * float(f.data["power_mult"]), 48.0, f.data["colors"]["accent"], f.data["colors"]["ink"], 2, 1.8, false)
		f.spawn_projectile.emit(ex_wave)


## Grants a defensive trait pip (and small heal for Aqua) when executing a timely parry.
static func on_parry(f: Fighter, codename: String) -> void:
	if codename == "terra":
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_active_flag = (f.trait_value >= 3.0)
	elif codename == "aqua":
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_active_flag = (f.trait_value >= 3.0)
		f.hp = minf(f.max_hp, f.hp + 22.0)


## Triggers Terra's Emerald Crystal reflection damage/ink gain when blocking heavy or super attacks.
static func on_terra_heavy_block(f: Fighter, attacker: Fighter, is_heavy: bool, is_super: bool) -> void:
	if str(f.data.get("codename", "")) != "terra":
		return
	if f.trait_value >= 1.0 and (is_heavy or is_super) and attacker != null and attacker != f:
		attacker.hp = maxf(1.0, attacker.hp - 12.0)
		attacker.flash_timer = 0.10
		attacker.flash_color = f.data["colors"]["accent"]
		f.ink = minf(Fighter.INK_MAX, f.ink + 10.0)
		f.spawn_vfx.emit("ring", f.position + Vector2(float(f.facing) * 28.0, -56.0), f.data["colors"]["accent"], "")
		f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), f.data["colors"]["accent"], GameState.t("call_crystal_reflect"))
	if is_heavy or is_super:
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_active_flag = (f.trait_value >= 3.0)


## Rewards Titan or Terra with trait buildup whenever super armor absorbs an incoming strike.
static func on_armor_absorb(f: Fighter, codename: String) -> void:
	if codename == "titan":
		f.trait_value = minf(100.0, f.trait_value + 35.0)
		f.trait_active_flag = (f.trait_value >= 100.0)
	elif codename == "terra":
		f.trait_value = minf(3.0, f.trait_value + 1.0)
		f.trait_active_flag = (f.trait_value >= 3.0)


## Grants Aqua one Tidal Flow pip and restores HP upon landing a throw or grapple.
static func on_aqua_throw(f: Fighter) -> void:
	f.trait_value = minf(3.0, f.trait_value + 1.0)
	f.trait_active_flag = (f.trait_value >= 3.0)
	f.hp = minf(f.max_hp, f.hp + 22.0)


## Advances per-tick passive regeneration, decay, and overdrive state updates for each fighter's trait.
static func step_trait(f: Fighter, dt: float, codename: String) -> void:
	match codename:
		"titan":
			if f.state == Fighter.State.CROUCH_ANCHOR and f.grounded:
				f.trait_value = minf(100.0, f.trait_value + 72.0 * dt)
			f.trait_active_flag = (f.trait_value >= 100.0)
		"spark":
			if f.trait_timer > 0.0:
				f.trait_timer = maxf(0.0, f.trait_timer - dt)
				f.trait_value = clampf((f.trait_timer / 5.0) * 100.0, 0.0, 100.0)
				f.trait_active_flag = (f.trait_timer > 0.0)
				f.dash_cooldown = 0.0
				f._vfx_accum_trait += dt
				if f._vfx_accum_trait >= 0.070:
					f._vfx_accum_trait = fmod(f._vfx_accum_trait, 0.070)
					f.spawn_vfx.emit("spark", f.position + Vector2(GameState.vrandf_range(-24.0, 24.0), -50.0), f.data["colors"]["accent"], "")
			else:
				f.trait_active_flag = false
				if f.state == Fighter.State.JET_DASH or absf(f.velocity.x) > 230.0:
					f.trait_value = minf(100.0, f.trait_value + 25.0 * dt)
				if f.trait_value >= 100.0:
					f.trait_timer = 5.0
					f.trait_active_flag = true
					f.air_dashes_left = 2
					SfxPlayer.play("rage", 0.05, -6.0, 1.35)
					f.spawn_vfx.emit("callout", f.position + Vector2(0.0, -138.0), f.data["colors"]["accent"], GameState.t("call_overdrive"))
		"mirage":
			if f.camo_alpha < 0.72:
				f.trait_value = minf(100.0, f.trait_value + 88.0 * dt)
			elif f.state in [Fighter.State.WALK, Fighter.State.AIRBORNE] and f.velocity.x * float(f.facing) > 40.0:
				f.trait_value = maxf(0.0, f.trait_value - 18.0 * dt)
			f.trait_active_flag = (f.trait_value >= 75.0)
		"cloud":
			if f.trait_value < 3.0:
				f.trait_timer += dt * (1.55 if not f.grounded else 1.0)
				if f.trait_timer >= 2.1:
					f.trait_timer = 0.0
					f.trait_value = minf(3.0, f.trait_value + 1.0)
			else:
				f.trait_timer = 0.0
			f.trait_active_flag = (f.trait_value >= 1.0)
		"zephyr":
			if f.trait_value > 0.0 and f.grounded and not (f.state in [Fighter.State.ATTACK_STARTUP, Fighter.State.ATTACK_ACTIVE]):
				f.trait_timer -= dt
				if f.trait_timer <= 0.0:
					f.trait_value = maxf(0.0, f.trait_value - 1.0)
					f.trait_timer = 3.2 if f.trait_value > 0.0 else 0.0
			f.trait_active_flag = (f.trait_value >= 1.0)
		"terra":
			f.trait_active_flag = (f.trait_value >= 3.0)
		"blaze":
			if f.trait_timer > 0.0:
				f.trait_timer = maxf(0.0, f.trait_timer - dt)
			elif f.trait_value > 0.0:
				f.trait_value = maxf(0.0, f.trait_value - 14.0 * dt)
			f.trait_active_flag = (f.trait_value >= 100.0)
		"aqua":
			if f.trait_timer > 0.0:
				f.trait_timer = maxf(0.0, f.trait_timer - dt)
			f.trait_active_flag = (f.trait_value >= 3.0)
		"kraken":
			if f.is_boss:
				if f.boss_phase >= 2:
					f.trait_value = 100.0
					f.trait_active_flag = true
				else:
					f.trait_value = clampf((1.0 - f.hp / maxf(f.max_hp, 1.0)) * 200.0, 0.0, 99.0)
					f.trait_active_flag = false
			else:
				f.trait_value = clampf((1.0 - f.hp / maxf(f.max_hp, 1.0)) * 155.0, 0.0, 100.0)
				f.trait_active_flag = (f.trait_value >= 100.0)
