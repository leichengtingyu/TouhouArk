class_name ShipReadout
extends Label

var _physics: ShipPhysics
var _controller: BuildController


func _init(physics: ShipPhysics, controller: BuildController) -> void:
	_physics = physics
	_controller = controller
	name = "ShipReadout"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -8
	offset_bottom = -34
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_theme_font_size_override("font_size", 14)
	add_theme_constant_override("outline_size", 5)
	add_theme_color_override("font_outline_color", Color("101d2a"))
	EventBus.flood_updated.connect(_refresh)
	EventBus.build_preview_changed.connect(_preview)
	_refresh()


func _preview(_state: int, _cell: Vector2i, _reason: StringName, _detail: StringName) -> void:
	_refresh()


func _refresh(_level := 0.0, _power := false) -> void:
	var p := _physics
	var span := "跨度 %d" % p.width
	if p.excess > 0:
		span += "（超出 %d）" % p.excess
	var price := "建造 %d 废料  ·  " % _controller.deck_quote if _controller.deck_quote > 0 else ""
	text = "%s%s  ·  %s" % [price, p.tier.label, span]
	modulate = Color(p.tier.color)
