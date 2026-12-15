class_name ShipReadout
extends Label

var _physics: ShipPhysics
var _controller: BuildController


func _init(physics: ShipPhysics, controller: BuildController) -> void:
	_physics = physics
	_controller = controller
	name = "ShipReadout"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = SandboxHud.HUD_HEIGHT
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
	text = "%s吃水 %s %d%% · 深度 %d · %s" % [price, p.tier.label, roundi(p.load_ratio * 100), p.depth, span]
	if p.has_structural_shortfall():
		text += " · %s" % p.get_support_badge()
	var limits := PackedStringArray()
	for level: Dictionary in p.config.buoyancy_draft.tiers:
		if level.min_ratio > 0:
			limits.append("%s ≥ %d%%" % [level.label, roundi(level.min_ratio * 100)])
	tooltip_text = "干船吃水 %.0f%% · 全船进水 %.0f%%\n总重 %.1f / 总浮力 %.1f\n%s" % [
		p.dry_draft_ratio * 100.0, p.flood_fraction * 100.0, p.total_weight, p.total_buoyancy, "  ·  ".join(limits)]
	if p.has_structural_shortfall():
		tooltip_text += "\n%s" % p.get_support_warning()
	elif p.has_structural_requirement():
		tooltip_text += "\n%s" % p.get_support_stable_text()
	modulate = Color(p.tier.color)
