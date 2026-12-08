class_name BonusChest
extends Node2D
## Arcade Bonus Stage breakable Sunken Treasure Chest with progressive cracks & golden sheen.

var max_hp: float = 1200.0
var hp: float = 1200.0
var shake_t: float = 0.0
var flash_t: float = 0.0
var squash: Vector2 = Vector2.ONE
var anim_t: float = 0.0
var broken: bool = false


func setup(start_pos: Vector2) -> void:
	position = start_pos
	max_hp = 1200.0
	hp = max_hp
	broken = false
	shake_t = 0.0
	flash_t = 0.0
	squash = Vector2.ONE


func get_hurtbox_world() -> Rect2:
	if broken:
		return Rect2()
	return Rect2(position.x - 68.0, position.y - 114.0, 136.0, 114.0)


func take_hit(raw_damage: float) -> Dictionary:
	if broken:
		return {"damage": 0, "broken": true}
	var dmg: int = int(roundf(maxf(25.0, raw_damage)))
	hp = maxf(0.0, hp - float(dmg))
	shake_t = 0.22
	flash_t = 0.14
	squash = Vector2(1.22, 0.80)
	if hp <= 0.0:
		broken = true
	queue_redraw()
	return {"damage": dmg, "broken": broken}


func _process(dt: float) -> void:
	anim_t += dt
	if shake_t > 0.0:
		shake_t = maxf(0.0, shake_t - dt)
	if flash_t > 0.0:
		flash_t = maxf(0.0, flash_t - dt)
	squash = squash.lerp(Vector2.ONE, clampf(dt * 12.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	# Floor shadow
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.4, 0.30))
	draw_circle(Vector2.ZERO, 66.0, Color(0.0, 0.04, 0.10, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var off_x: float = sin(anim_t * 60.0) * 7.0 if shake_t > 0.0 else 0.0
	draw_set_transform(Vector2(off_x, 0.0), 0.0, squash)

	var wood: Color = Color("#92400e")
	var wood_dark: Color = Color("#451a03")
	var gold: Color = Color("#fbbf24")
	var gold_hi: Color = Color("#fef08a")
	if flash_t > 0.0:
		wood = wood.lerp(Color.WHITE, 0.68)
		gold = gold.lerp(Color.WHITE, 0.72)

	if broken:
		# Wide-open shattered treasure chest overflowing with gold!
		draw_rect(Rect2(-64.0, -58.0, 128.0, 58.0), wood_dark)
		draw_rect(Rect2(-60.0, -54.0, 120.0, 50.0), wood)
		for c_i in range(7):
			var cx: float = -45.0 + float(c_i) * 15.0
			var cy: float = -60.0 - absf(sin(float(c_i) * 1.4)) * 12.0
			draw_circle(Vector2(cx, cy), 11.0, gold)
			draw_circle(Vector2(cx - 2.0, cy - 2.0), 4.0, gold_hi)
		draw_rect(Rect2(-64.0, -58.0, 128.0, 58.0), gold, false, 4.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Chest Body
	draw_rect(Rect2(-66.0, -68.0, 132.0, 68.0), wood_dark)
	draw_rect(Rect2(-61.0, -63.0, 122.0, 58.0), wood)
	# Domed Lid
	var lid := PackedVector2Array([
		Vector2(-68.0, -66.0),
		Vector2(-56.0, -108.0),
		Vector2(56.0, -108.0),
		Vector2(68.0, -66.0),
	])
	draw_colored_polygon(lid, wood.lightened(0.08))
	draw_polyline(lid, wood_dark, 5.0, true)

	# Gold Straps & Center Lock Plate
	for bx in [-46.0, 34.0]:
		draw_rect(Rect2(bx, -106.0, 12.0, 106.0), gold)
		draw_rect(Rect2(bx + 2.0, -104.0, 4.0, 102.0), gold_hi)
	draw_rect(Rect2(-66.0, -70.0, 132.0, 10.0), gold)
	draw_rect(Rect2(-16.0, -80.0, 32.0, 30.0), wood_dark)
	draw_rect(Rect2(-13.0, -77.0, 26.0, 24.0), gold)
	draw_circle(Vector2(0.0, -65.0), 5.0, wood_dark)

	# Glowing underwater pearl shimmer along lock
	var glint: float = 0.5 + 0.5 * sin(anim_t * 5.0)
	draw_circle(Vector2(-32.0, -90.0), 4.5, Color(1.0, 0.98, 0.7, glint))

	# Progressive Cracks as HP drops!
	var ratio: float = hp / max_hp
	if ratio < 0.72:
		draw_line(Vector2(-30.0, -98.0), Vector2(-12.0, -76.0), wood_dark, 3.5, true)
		draw_line(Vector2(22.0, -54.0), Vector2(44.0, -32.0), wood_dark, 3.5, true)
	if ratio < 0.40:
		draw_line(Vector2(-50.0, -48.0), Vector2(-18.0, -16.0), Color("#1e1b4b"), 4.2, true)
		draw_line(Vector2(14.0, -96.0), Vector2(36.0, -64.0), Color("#1e1b4b"), 4.2, true)
		draw_line(Vector2(-10.0, -36.0), Vector2(18.0, -10.0), Color("#fde047"), 2.5, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
