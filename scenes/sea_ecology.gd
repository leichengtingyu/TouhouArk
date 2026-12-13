extends Node2D
## 背景剪影在船体之后，水下物件在前浪之上。所有运动来自同一个模拟秒数。
var rules: Dictionary
var colors := {}
var underwater: bool
var storm: bool
var time: float
var world: Rect2
var keel: float
var sea: Node


func setup(config: Dictionary, deep: bool) -> void:
	rules = config
	underwater = deep
	for key: String in config.colors:
		colors[key] = Color.html(config.colors[key])


func update_sea(rect: Rect2, line: float, seconds: float, rain: bool, backdrop: Node) -> void:
	world = rect
	keel = line
	time = seconds
	storm = rain
	sea = backdrop
	queue_redraw()


# 与 ukiyoe_sea.gdshader 的 breaker 同相，略去浪尖细齿。
func surface(x: float, band: int) -> float:
	var layer: Dictionary = sea.rules.layers[band]
	var u: float = (x + world.position.x * layer.parallax) / layer.wavelength
	var a: float = TAU * (u - sea._phase[band])
	var b: float = TAU * (0.62 * u + sea._phase[band])
	var roll := a + 0.53 * sin(a) - 0.36 * cos(a) + 0.24 * sin(b)
	var swell := cos(roll) + 0.13 * sin(3 * roll) + 0.12 * sin(b)
	var lift: float = sea.lift if band == sea.rules.layers.size() - 1 else 0.0
	return keel - layer.above_keel - lift - layer.amplitude * sea.amplitude * swell


func _draw() -> void:
	if sea == null:
		return
	if underwater:
		_group(rules.ruins)
		_group(rules.fish)
	else:
		if storm:
			_weather()
		_group(rules.landmarks)
		_group(rules.debris)


func _group(group: Dictionary) -> void:
	if group.shapes.is_empty():
		return
	var spacing: float = group.spacing
	var start: float = time * group.speed + spacing * group.offset - world.position.x * group.parallax
	var first := floori(-start / spacing) - 1
	var last := ceili((world.size.x - start) / spacing) + 1
	for i in range(first, last):
		var shape: String = group.shapes[posmod(i, group.shapes.size())]
		var x := start + i * spacing
		var y: float
		var tilt := 0.0
		if underwater:
			y = lerpf(maxf(keel, 0), world.size.y, group.depth)
			if shape == "catfish":
				y += group.sway * sin(time * group.frequency)
			if y < keel or keel >= world.size.y:
				continue
		else:
			y = surface(x, group.band)
			if group.has("rock"):
				var phase: float = time * group.frequency + i
				tilt = group.rock * sin(phase)
				if shape == "charm":
					y -= group.flutter * (1 + sin(phase))
		draw_set_transform(Vector2(x,y), tilt, Vector2.ONE * group.scale)
		_shape(shape, group.get("opacity", 1.0))
	draw_set_transform(Vector2.ZERO)


func _stroke(points: PackedVector2Array, tone: Color, width: float) -> void:
	draw_polyline(points, tone, width, true)


func _shape(shape: String, opacity: float) -> void:
	var ink := Color(colors.ink, opacity)
	var red := Color(colors.red, opacity)
	var wood := Color(colors.timber, opacity)
	var gold := Color(colors.light, opacity)
	var paper := Color(colors.paper, opacity)
	match shape:
		"gate":
			for side in [-1,1]:
				var foot := Vector2(32*side,0)
				var head := Vector2(27*side,-67)
				draw_line(foot, head, ink, 10)
				draw_line(foot, head, red, 7)
			draw_line(Vector2(-40,-43), Vector2(40,-43), red, 6)
			draw_line(Vector2(0,-43),Vector2(0,-61), red, 6)
			_stroke([Vector2(-55,-69),Vector2(-32,-62),Vector2(32,-62),Vector2(55,-69)],red,8)
			_stroke([Vector2(-58,-74),Vector2(-32,-67),Vector2(32,-67),Vector2(58,-74)],ink,5)
			_stroke([Vector2(-27,-39),Vector2(0,-32),Vector2(27,-39)],wood,2)
			for x in [-13,0,13]:
				draw_line(Vector2(x,-35),Vector2(x-2,-27),paper,3)
		"shrine":
			draw_rect(Rect2(-24,-21,48,22), wood)
			draw_line(Vector2(0,-70), Vector2(0,-15),ink,4)
			for j in 3:
				var w := 49-j*11
				var y := -12-j*15
				draw_colored_polygon([Vector2(-w,y-7),Vector2(-w/2.0,y-9),Vector2(0,y-23),Vector2(w/2.0,y-9),Vector2(w,y-7),Vector2(w-11,y),Vector2(11-w,y)],ink)
				draw_line(Vector2(12-w,y),Vector2(w-12,y),red,3)
			for x in [-16,0,16]:
				draw_rect(Rect2(x-3,-8,6,7),gold)
		"wreck":
			draw_line(Vector2(-16,0),Vector2(13,-58),wood,6)
			draw_line(Vector2(-24,-49),Vector2(33,-23),ink,4)
			_stroke([Vector2(-38,0),Vector2(13,-58),Vector2(41,0)],ink,1.5)
			draw_colored_polygon([Vector2(7,-34),Vector2(33,-22),Vector2(24,-3),Vector2(17,-12),Vector2(10,-8)],paper)
			_stroke([Vector2(-35,0),Vector2(15,-4),Vector2(42,-13),Vector2(35,0)],wood,6)
		"lantern":
			draw_line(Vector2.ZERO,Vector2(0,-56),wood,7)
			draw_line(Vector2(-11,-48),Vector2(29,-48),ink,5)
			draw_line(Vector2(19,-48),Vector2(19,-37),ink,2)
			draw_circle(Vector2(19,-29),10,red)
			draw_rect(Rect2(15,-36,8,14),gold)
			for y in [-39,-20]:
				draw_rect(Rect2(13,y,12,3),ink)
		"plank":
			draw_line(Vector2(-25,-2),Vector2(25,-6),ink,8)
			draw_line(Vector2(-24,-3),Vector2(24,-7),wood,5)
			draw_line(Vector2(-19,-4),Vector2(13,-7),gold,1)
		"crate":
			draw_colored_polygon([Vector2(-12,0),Vector2(-16,-17),Vector2(9,-24),Vector2(14,0)],wood)
			_stroke([Vector2(-12,0),Vector2(-16,-17),Vector2(9,-24),Vector2(14,0)],ink,3)
			draw_line(Vector2(-10,0),Vector2(8,-21),gold,2)
			draw_line(Vector2(-13,-16),Vector2(11,-2),ink,2)
		"barrel":
			draw_circle(Vector2(10,-6),10,ink)
			draw_rect(Rect2(-13,-16,24,19),wood)
			draw_circle(Vector2(-12,-6),10,ink)
			draw_circle(Vector2(-12,-6),7,wood)
			for x in [-1,9]:
				draw_line(Vector2(x,-16),Vector2(x,1),ink,3)
			draw_line(Vector2(-16,-10),Vector2(-9,-12),gold,1.5)
		"charm":
			_stroke([Vector2(-13,-3),Vector2(-5,-10),Vector2(3,-7),Vector2(11,-14)],paper,8)
			_stroke([Vector2(-7,-9),Vector2(-4,-8),Vector2(0,-9),Vector2(3,-6)],red,2)
		"anchor":
			var s: Color = colors.silt
			draw_arc(Vector2(-10,-41),6,0,TAU,24,s,4,true)
			draw_line(Vector2(-9,-35),Vector2(4,6),s,6)
			draw_line(Vector2(-23,-24),Vector2(9,-34),s,5)
			_stroke([Vector2(-24,-6),Vector2(-16,4),Vector2(4,7),Vector2(18,-5),Vector2(20,-18)],s,6)
		"beam":
			for x in [-36,21]:
				draw_line(Vector2(x,9),Vector2(x+8,-18),colors.silt,8)
			draw_line(Vector2(-54,-29),Vector2(54,-8),colors.silt,12)
			draw_line(Vector2(-58,-38),Vector2(21,-21),colors.silt,3)
		"catfish":
			_fish()
	if not underwater and shape != "charm":
		draw_line(Vector2(-24,1),Vector2(21,1),paper,2)
		draw_line(Vector2(-9,4),Vector2(33,4),paper,1)


func _fish() -> void:
	var c: Color = colors.deep
	var wag := sin(time * rules.fish.frequency)
	draw_colored_polygon([Vector2(-116,-24*wag-15),Vector2(-76,-6),Vector2(-28,-22),Vector2(-38,-34),
		Vector2(12,-27),Vector2(52,-28),Vector2(84,-22),Vector2(105,-10),Vector2(111,1),
		Vector2(103,11),Vector2(78,20),Vector2(36,23),Vector2(8,36),Vector2(13,22),
		Vector2(-76,7),Vector2(-116,20-24*wag),Vector2(-107,-24*wag)],c)
	draw_circle(Vector2(84,-8),3,colors.silt)
	for side in [-1,1]:
		_stroke([Vector2(103,4),Vector2(123,side*9),Vector2(144,side*7+wag*7),Vector2(156,side*12+wag*9)],c,2)


func _weather() -> void:
	var r: Dictionary = rules.storm
	var t := fposmod(time, r.interval)
	if t < r.duration:
		var pulse := pow(sin(PI*t/r.duration), 2)
		var sky := maxf(keel - sea.rules.layers[0].above_keel, 0)
		var bolt := PackedVector2Array()
		for point in [Vector2(0,0),Vector2(-0.12,0.48),Vector2(-0.04,0.43),Vector2(-0.19,0.75),Vector2(-0.13,0.72),Vector2(-0.24,1)]:
			bolt.append(Vector2(world.size.x*r.location,0) + point*sky)
		for key in ["glow","flash"]:
			var c: Color = colors[key]
			_stroke(bolt, Color(c, c.a*pulse), 10 if key == "glow" else 2)
	var direction := Vector2(-r.slant,1)
	for i in int(world.size.x * world.size.y * r.streaks_per_mpx / 1e6):
		var pos: Vector2 = Vector2(i*391.0, i*173.0) + direction*time*r.speed
		pos = pos.posmodv(world.size)
		draw_line(pos, pos+direction*r.length, colors.rain, r.width, true)
