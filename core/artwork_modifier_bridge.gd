class_name ArtworkModifierBridge
extends RefCounted
## 画作动态词条桥：按 source_id 把收藏画作词条接入积水/灾害/船长缩放四个通道。
## 只清理本桥施加的 source_id，不干预难度/祈愿/航程/事件等其他来源词条。

var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _crew: CrewSystem = null
var _applied: Dictionary = {}
var _spatial_sources: Dictionary = {}


func setup(flood: FloodSystem, hazards: HazardManager, crew: CrewSystem) -> void:
	if not _applied.is_empty() or not _spatial_sources.is_empty():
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


func get_flood() -> FloodSystem:
	return _flood


func has_frame(occupant_id: int) -> bool:
	return _applied.has(occupant_id)


func space_source_for(comp_id: int, rule_id: String) -> StringName:
	return StringName("art_space:%d:%s" % [comp_id, rule_id])


func resonance_source_for(deck_index: int) -> StringName:
	return StringName("art_resonance:%d" % deck_index)


## 空间/共鸣局部修正：直接写入 FloodSystem 共享属性栈的真实局部消费键，不广播整船 flood_updated。
func apply_spatial_modifier(source_id: StringName, target_stat_key: StringName, op: int, value: float) -> void:
	if _flood == null or source_id == &"" or target_stat_key == &"" or not is_finite(value):
		return
	_flood.get_stat_modifier_stack().set_modifier(source_id, target_stat_key, op, value, -1.0, 0)
	_spatial_sources[source_id] = target_stat_key


func clear_spatial_source(source_id: StringName) -> void:
	if source_id == &"":
		return
	if _flood != null:
		_flood.get_stat_modifier_stack().remove_source(source_id)
	_spatial_sources.erase(source_id)


func clear_all_spatial() -> void:
	var keys: Array = _spatial_sources.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	for key: Variant in keys:
		clear_spatial_source(key as StringName)
	_spatial_sources.clear()


func get_spatial_source_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in _spatial_sources.keys():
		out.append(String(key))
	out.sort()
	return out


func clear_all() -> void:
	var keys: Array = _applied.keys()
	keys.sort()
	for key: Variant in keys:
		clear_frame(int(key))
	_applied.clear()
	clear_all_spatial()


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