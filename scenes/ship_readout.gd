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
	theme_type_variation = &"BodyLabel"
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
	var stab_label := p.get_stability_label()
	if stab_label != "重心平稳":
		text += " · %s" % stab_label
	var limits := PackedStringArray()
	for level: Dictionary in p.config.buoyancy_draft.tiers:
		if level.min_ratio > 0:
			limits.append("%s ≥ %d%%" % [level.label, roundi(level.min_ratio * 100)])
	tooltip_text = "干船吃水 %.2f%% · 吃水载荷 %.1f%% · 实际积水占比 %.1f%%（真实总水量/总格容）\n船体干重 %.1f / 底层浮力 %.1f（总重 %.1f）\n%s" % [
		p.dry_draft_ratio * 100.0, p.load_ratio * 100.0, p.real_water_fraction * 100.0,
		p.get_dry_weight(), p.get_reserve_buoyancy(), p.total_weight, "  ·  ".join(limits)]
	tooltip_text += "\n重心状态：%s（%s）" % [stab_label, p.get_stability_advice()]
	if stab_label == "重心平稳":
		tooltip_text += "；加宽底层或两侧安装浮筒可进一步降低吃水"
	if p.has_structural_shortfall():
		tooltip_text += "\n%s" % p.get_support_warning()
	elif p.has_structural_requirement():
		tooltip_text += "\n%s" % p.get_support_stable_text()
	modulate = Color(p.tier.color)
