class_name ArtworkModifierBridge
extends RefCounted
## 画作动态词条桥：按 source_id 把收藏画作词条接入积水/灾害/船长缩放四个通道。
## 只清理本桥施加的 source_id，不干预难度/祈愿/航程/事件等其他来源词条。

var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _crew: CrewSystem = null
var _applied: Dictionary = {}


func setup(flood: FloodSystem, hazards: HazardManager, crew: CrewSystem) -> void:
	if not _applied.is_empty():
		clear_all()
	_flood = flood
	_hazards = hazards
	_crew = crew


func source_for(occupant_id: int) -> StringName:
	return StringName("art_frame:%d" % occupant_id)


func apply_frame(occupant_id: int, modifiers: Array) -> void:
	if occupant_id <= 0:
		return
	clear_frame(occupant_id)
	var copied: Array = modifiers.duplicate(true)
	var src: StringName = source_for(occupant_id)
	for mod_var: Variant in copied:
		if not (mod_var is Dictionary):
			continue
		var mod: Dictionary = mod_var as Dictionary
		var target: String = str(mod.get("target", "")).strip_edges().to_lower()
		var stat_key: StringName = StringName(str(mod.get("stat_key", "")).strip_edges())
		var op: int = _op_from_string(str(mod.get("op", "MULT")))
		var value: float = float(mod.get("value", 0.0))
		var priority_raw: Variant = mod.get("priority", 0)
		var priority: int = int(priority_raw) if typeof(priority_raw) in [TYPE_INT, TYPE_FLOAT] else 0
		if not is_finite(value) or stat_key == &"":
			continue
		match target:
			"flood":
				if _flood == null:
					continue
				if stat_key == &"pump_efficiency":
					for comp: FloodSystem.Compartment in _flood.get_compartments():
						_flood.set_compartment_pump_modifier(comp.id, src, value, -1.0)
				else:
					_flood.set_stat_modifier(src, stat_key, op, value, -1.0, priority)
			"hazard":
				if _hazards == null:
					continue
				_hazards.set_stat_modifier(src, stat_key, op, value, -1.0, priority)
			"captain":
				if _crew == null:
					continue
				if stat_key == &"captain_scale_mult":
					_crew.set_captain_scale_mult_modifier(src, op, value)
	_applied[occupant_id] = copied


func clear_frame(occupant_id: int) -> void:
	if occupant_id <= 0:
		return
	var src: StringName = source_for(occupant_id)
	if _flood != null:
		_flood.remove_stat_modifiers_by_source(src)
		_flood.remove_pump_modifiers_by_source(src)
	if _hazards != null:
		_hazards.remove_stat_modifiers_by_source(src)
	if _crew != null:
		_crew.remove_captain_scale_mult_modifier(src)
	_applied.erase(occupant_id)


func clear_all() -> void:
	var keys: Array = _applied.keys()
	keys.sort()
	for key: Variant in keys:
		clear_frame(int(key))
	_applied.clear()


func dispose() -> void:
	clear_all()
	_flood = null
	_hazards = null
	_crew = null


static func _op_from_string(op_text: String) -> int:
	match op_text.strip_edges().to_upper():
		"ADD":
			return ModifierStack.Op.ADD
		"OVERRIDE":
			return ModifierStack.Op.OVERRIDE
		_:
			return ModifierStack.Op.MULT