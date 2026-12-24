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
var fog_intensity: float = 0.0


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


## 第 24a 棒：浓雾视觉强度（0.0 关闭；独立接入，保持 update_sea 旧签名向后兼容）。
func set_fog_intensity(v: float) -> void:
	var clamped: float = clampf(v, 0.0, 1.0) if is_finite(v) else 0.0
	if is_equal_approx(clamped, fog_intensity):
		return
	fog_intensity = clamped
	queue_redraw()


func get_fog_intensity() -> float:
	return fog_intensity


# 与 ukiyoe_sea.gdshader 的 breaker 同相，略去浪尖细齿。
func surface(x: float, band: int) -> float:
	var layer: Dictionary = sea.rules.layers[band]
	var u: float = (x + world.position.x * layer.parallax) / layer.wavelength
	var a: float = TAU * (u - sea._phase[band])
	var b: float = TAU * (0.62 * u + sea._phase[band])
	var roll := a + 0.53 * sin(a) - 0.36 * cos(a) + 0.24 * sin(b)
	var swell := cos(roll) + 0.13 * sin(3 * roll) + 0.12 * sin(b)
	return keel - layer.above_keel - layer.amplitude * sea.amplitude * swell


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
		if fog_intensity > 0.0:
			_draw_fog()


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
		if underwater:
			y = lerpf(maxf(keel, 0), world.size.y, group.depth)
			if shape == "catfish":
				y += group.sway * sin(time * group.frequency)
			if y < keel or keel >= world.size.y:
				continue
		else:
			y = surface(x, group.band)
		draw_set_transform(Vector2(x,y), 0.0, Vector2.ONE * group.scale)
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
	if not underwater:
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


## 浮世绘淡青灰雾气条带：多层缓慢飘动，仅绘制在海面与舱周，不创建任何鼠标拦截节点。
func _draw_fog() -> void:
	if world.size.x <= 0.0 or world.size.y <= 0.0 or fog_intensity <= 0.0:
		return
	var w: float = world.size.x
	var h: float = world.size.y
	var steps: int = 16
	for layer_i: int in range(4):
		var drift: float = time * (10.0 + float(layer_i) * 4.0) * (1.0 if layer_i % 2 == 0 else -1.0)
		var top_raw: float = keel - 170.0 + float(layer_i) * 58.0
		var top_y: float = clampf(top_raw, 0.0, maxf(h - 40.0, 0.0))
		var thickness: float = 34.0 + float(layer_i) * 9.0
		var pulse: float = 0.72 + 0.28 * sin(time * 0.65 + float(layer_i) * 1.25)
		var alpha: float = clampf(fog_intensity * (0.24 - float(layer_i) * 0.03) * pulse, 0.0, 0.55)
		if alpha <= 0.01:
			continue
		var band := Color(0.62, 0.73, 0.77, alpha)
		var pts := PackedVector2Array()
		for s: int in range(steps + 1):
			var x: float = -60.0 + (w + 120.0) * float(s) / float(steps)
			var wobble: float = sin((x + drift) * 0.012 + float(layer_i) * 0.9) * 8.0
			pts.append(Vector2(x, top_y + wobble))
		for s2: int in range(steps, -1, -1):
			var x2: float = -60.0 + (w + 120.0) * float(s2) / float(steps)
			var wobble2: float = sin((x2 + drift * 1.15) * 0.016 + float(layer_i) * 1.45 + 1.2) * 10.0
			pts.append(Vector2(x2, top_y + thickness + wobble2))
		draw_colored_polygon(pts, band)
