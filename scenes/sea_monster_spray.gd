extends Node2D

var clock := 0.0
var surface := Vector2.ZERO
var limb := Vector2.ZERO
var aim := Vector2.ZERO
var attack := ""
var age := 0.0
var flash := 0.0
var side := 1.0


func render(time: float, water: Vector2, tip: Vector2, target: Vector2, opacity: float,
		motion: String, since: float, counter_age: float, direction: float) -> void:
	clock = time
	surface = water
	limb = tip
	aim = target
	attack = motion
	age = since
	flash = counter_age
	side = direction
	modulate.a = opacity
	queue_redraw()


func _draw() -> void:
	var foam := Color("e4f8f5")
	var gold := Color("ffbd48")
	for i in 24:
		var u := float(i) / 24.0
		var wave := sin(clock * 4.5 + u * 16.0)
		var point := surface + Vector2((u - 0.5) * 220.0, wave * 5.0)
		draw_arc(point, 4.0 + 3.0 * sin(i + clock), PI, TAU, 8, foam, 2.0, true)
		if attack == "slam" and age < 0.85:
			var drop := Vector2((u - 0.5) * 350.0 * age, age * (450.0 * age - 300.0 - 90.0 * sin(i)))
			draw_circle(point + drop, 4.0 * (1.0 - age), foam)
		if flash < 1.0:
			var ray := Vector2.RIGHT.rotated(u * TAU)
			draw_line(limb + ray * flash * 110.0, limb + ray * flash * 140.0, gold, 3.0 * (1.0 - flash))
	if flash < 0.55:
		draw_line(aim, limb, Color(1.0, 0.8, 0.3, 1.0 - flash * 1.8), 7.0, true)
	if attack == "tangle":
		for i in 3:
			draw_arc(aim, 19.0 + i * 5.0 + 4.0 * sin(clock * 8.0), clock + i, clock + i + 4.8, 32, Color("ce80ff"), 3.0, true)
		draw_line(limb, aim, Color("aa65de"), 3.0, true)
	if attack in ["power_disrupt", "lure"] and limb.y < surface.y:
		var start := limb + Vector2(-side * 25.0, -28.0)
		draw_circle(start, 32.0 + sin(clock * 7.0) * 9.0, Color(1.0, 0.52, 0.1, 0.4))
		if attack == "power_disrupt" and age < 0.9:
			var arc := PackedVector2Array([start])
			for i in range(1, 10):
				arc.append(start.lerp(aim, i * 0.1) + Vector2(0, 22.0 * sin(i * 8.0 + clock * 46.0)))
			arc.append(aim)
			draw_polyline(arc, gold, 7.0, true)
			draw_polyline(arc, Color.WHITE, 2.0, true)
