class_name EmergencyItemSystem
extends RefCounted
## 蒸汽工坊应急消耗道具系统（纯数据驱动，零设施 ID / 天气 ID 硬编码）。
##
## 职责：
## - 读取 res://data/emergency_items.json；
## - 通过扫描已建格子的 BlockDefinition.enables_workshop_crafting 判定工坊是否就绪；
## - 白昼在工坊就绪时消耗废料/灵玉锻造道具并受 max_stack 上限约束；
## - 黑夜期间触发使用道具，调用 FloodSystem / HazardManager / ModifierStack 公开接口产生即时效果；
## - 无有效目标时拒绝消耗并返回友好提示文案；
## - 支持 export_state() / import_state()，接入 SaveManager 可选键 emergency_items_state。

signal inventory_changed
signal item_feedback(message: String, is_success: bool)

const DATA_PATH: String = "res://data/emergency_items.json"
const WARD_MODIFIER_SOURCE: StringName = &"emergency_wave_ward"
const STAT_HULL_DAMAGE_MULT: StringName = &"hull_damage_taken_mult"

var _items: Array[Dictionary] = []
var _items_by_id: Dictionary = {}
var _inventory: Dictionary = {}
var _ward_active: bool = false

var _grid: GridModel = null
var _catalog: Dictionary = {}
var _economy: ScrapEconomy = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _cycle: GameCycle = null


func _init(data_path: String = DATA_PATH) -> void:
	load_definitions(data_path)


func load_definitions(data_path: String = DATA_PATH) -> void:
	_items.clear()
	_items_by_id.clear()
	var data: Dictionary = ConfigLoader.load_dict(data_path)
	var raw_items: Variant = data.get("items", [])
	if raw_items is Array:
		for entry_var: Variant in raw_items as Array:
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = (entry_var as Dictionary).duplicate(true)
			var item_id: String = str(entry.get("id", "")).strip_edges()
			if item_id.is_empty():
				continue
			entry["id"] = item_id
			_items.append(entry)
			_items_by_id[item_id] = entry


func bind(
	grid: GridModel,
	catalog: Dictionary,
	economy: ScrapEconomy,
	flood: FloodSystem,
	hazards: HazardManager,
	cycle: GameCycle
) -> void:
	_grid = grid
	_catalog = catalog
	_economy = economy
	_flood = flood
	_hazards = hazards
	_cycle = cycle
	if _cycle != null and not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)


func _on_phase_changed(new_phase: int, _old_phase: int) -> void:
	if new_phase != GameCycle.Phase.NIGHT and _ward_active:
		clear_night_ward()


func get_item_definitions() -> Array[Dictionary]:
	return _items


func get_item_def(item_id: String) -> Dictionary:
	if _items_by_id.has(item_id):
		return _items_by_id[item_id] as Dictionary
	return {}


func get_count(item_id: String) -> int:
	return maxi(int(_inventory.get(item_id, 0)), 0)


func get_total_count() -> int:
	var total: int = 0
	for item_def: Dictionary in _items:
		total += get_count(str(item_def.get("id", "")))
	return total


func is_ward_active() -> bool:
	return _ward_active


## 判定船上是否至少存在 1 座启用的工坊设施（纯数据字段 enables_workshop_crafting，零硬编码 ID）。
func has_active_workshop() -> bool:
	if _grid == null or _catalog.is_empty():
		return false
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if occ == null:
			continue
		var def: BlockDefinition = BlockCatalog.get_definition(_catalog, occ.block_type)
		if def == null or not def.enables_workshop_crafting:
			continue
		# 如果供电已跳闸，工坊视作暂时离线；白天未跳闸则正常可用。
		if _flood != null and _flood.is_power_tripped():
			continue
		return true
	return false


func can_craft(item_id: String) -> Dictionary:
	var def: Dictionary = get_item_def(item_id)
	if def.is_empty():
		return {"ok": false, "reason": "未知道具"}
	if _cycle != null and _cycle.phase != GameCycle.Phase.DAY:
		return {"ok": false, "reason": "仅限白昼锻造"}
	if not has_active_workshop():
		return {"ok": false, "reason": "需先建成蒸汽工坊"}
	var max_stack: int = maxi(int(def.get("max_stack", 3)), 1)
	if get_count(item_id) >= max_stack:
		return {"ok": false, "reason": "已达携带上限"}
	var scrap_cost: int = maxi(int(def.get("craft_cost_scrap", 0)), 0)
	var jade_cost: int = maxi(int(def.get("craft_cost_jade", 0)), 0)
	if _economy != null:
		if scrap_cost > 0 and not _economy.can_afford(scrap_cost):
			return {"ok": false, "reason": "废料不足（需 %d）" % scrap_cost}
		if jade_cost > 0 and not _economy.can_spend_spirit_jade(jade_cost):
			return {"ok": false, "reason": "灵玉不足（需 %d）" % jade_cost}
	return {"ok": true, "reason": ""}


func craft_item(item_id: String) -> Dictionary:
	var check: Dictionary = can_craft(item_id)
	if not bool(check.get("ok", false)):
		var reason: String = str(check.get("reason", "无法锻造"))
		item_feedback.emit(reason, false)
		return {"ok": false, "reason": reason}
	var def: Dictionary = get_item_def(item_id)
	var scrap_cost: int = maxi(int(def.get("craft_cost_scrap", 0)), 0)
	var jade_cost: int = maxi(int(def.get("craft_cost_jade", 0)), 0)
	if _economy != null:
		if scrap_cost > 0 and not _economy.spend_scrap(scrap_cost, &"workshop_craft"):
			var msg: String = "废料扣除失败"
			item_feedback.emit(msg, false)
			return {"ok": false, "reason": msg}
		if jade_cost > 0 and not _economy.spend_spirit_jade(jade_cost, &"workshop_craft"):
			if scrap_cost > 0:
				_economy.add_scrap(scrap_cost, &"workshop_refund")
			var msg2: String = "灵玉扣除失败"
			item_feedback.emit(msg2, false)
			return {"ok": false, "reason": msg2}
	_inventory[item_id] = get_count(item_id) + 1
	var item_name: String = str(def.get("name", item_id))
	var ok_msg: String = "锻造完成：%s ×1" % item_name
	inventory_changed.emit()
	item_feedback.emit(ok_msg, true)
	return {"ok": true, "reason": ok_msg, "count": get_count(item_id)}


func use_item(item_id: String) -> Dictionary:
	var def: Dictionary = get_item_def(item_id)
	if def.is_empty():
		return {"ok": false, "reason": "未知道具"}
	if _cycle != null and _cycle.phase != GameCycle.Phase.NIGHT:
		var msg_day: String = "仅限黑夜危机期间使用应急道具"
		item_feedback.emit(msg_day, false)
		return {"ok": false, "reason": msg_day}
	var cur: int = get_count(item_id)
	if cur <= 0:
		var msg_empty: String = "库存不足"
		item_feedback.emit(msg_empty, false)
		return {"ok": false, "reason": msg_empty}

	var effect_type: String = str(def.get("effect_type", "")).strip_edges()
	var params: Dictionary = def.get("effect_params", {}) as Dictionary if def.get("effect_params") is Dictionary else {}
	var item_name: String = str(def.get("name", item_id))
	var result: Dictionary = _apply_effect(effect_type, params, item_name)
	if not bool(result.get("ok", false)):
		item_feedback.emit(str(result.get("reason", "当前无有效目标")), false)
		return result

	_inventory[item_id] = cur - 1
	inventory_changed.emit()
	item_feedback.emit(str(result.get("reason", "%s 已生效" % item_name)), true)
	return result


func _apply_effect(effect_type: String, params: Dictionary, item_name: String) -> Dictionary:
	match effect_type:
		"reset_power_trip":
			if _flood == null or not _flood.is_power_tripped():
				return {"ok": false, "reason": "当前电力正常，无需使用%s" % item_name}
			var breakers: Array[Vector2i] = _flood.get_breaker_cells()
			if breakers.is_empty():
				return {"ok": false, "reason": "未找到可复位的断路节点"}
			_flood.hold_breaker_reset(breakers[0], 999.0)
			return {"ok": true, "reason": "%s生效：全船应急复电！" % item_name}

		"repair_hull":
			if _hazards == null:
				return {"ok": false, "reason": "船体系统未就绪"}
			var hull: int = _hazards.get_hull()
			var hull_max: int = _hazards.get_hull_max()
			if hull >= hull_max:
				return {"ok": false, "reason": "船体耐久已满，无需使用%s" % item_name}
			var heal: int = maxi(int(params.get("heal_hull", 20)), 1)
			var delta: int = mini(heal, hull_max - hull)
			_hazards.modify_hull(delta, &"emergency_item", {"item_name": item_name})
			return {"ok": true, "reason": "%s生效：抢修船体 +%d 耐久！" % [item_name, delta]}

		"drain_water":
			if _flood == null:
				return {"ok": false, "reason": "排水系统未就绪"}
			var drain_pct: float = maxf(float(params.get("drain_pct", 35.0)), 1.0)
			var comps: Array = _flood.get_compartments()
			var drained_count: int = 0
			for comp in comps:
				if comp == null or comp.cells.is_empty():
					continue
				var sample_cell: Vector2i = comp.cells[0]
				var level: float = _flood.get_level_at(sample_cell)
				if level > 0.5:
					_flood.set_level_at(sample_cell, maxf(0.0, level - drain_pct))
					drained_count += 1
			if drained_count <= 0:
				return {"ok": false, "reason": "全船舱室无积水，无需使用%s" % item_name}
			return {"ok": true, "reason": "%s生效：急排 %d 个分舱积水！" % [item_name, drained_count]}

		"hull_ward":
			if _ward_active:
				return {"ok": false, "reason": "镇浪护符已生效中，无需重复使用"}
			var mult_delta: float = float(params.get("damage_reduction_mult", -0.35))
			var stack: ModifierStack = _hazards.get_shared_modifier_stack() if _hazards != null else null
			if stack == null:
				return {"ok": false, "reason": "修饰器管线未就绪"}
			stack.add_modifier(WARD_MODIFIER_SOURCE, STAT_HULL_DAMAGE_MULT, ModifierStack.Op.MULT, mult_delta)
			_ward_active = true
			return {"ok": true, "reason": "%s生效：本夜船体承伤大幅降低！" % item_name}

		_:
			return {"ok": false, "reason": "未知道具效果：%s" % effect_type}


func clear_night_ward() -> void:
	if not _ward_active:
		return
	var stack: ModifierStack = _hazards.get_shared_modifier_stack() if _hazards != null else null
	if stack != null:
		stack.remove_source(WARD_MODIFIER_SOURCE)
	_ward_active = false


## 直接发放成品应急道具（事件芯片 add_emergency_item / 双人探查战术战利品通用，遵守 max_stack 上限，未知 ID 安全告警不崩溃）。
func add_item(item_id: String, amount: int = 1) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	var def: Dictionary = get_item_def(clean_id)
	if def.is_empty():
		push_warning("EmergencyItemSystem: 未知应急道具 ID '%s'，已跳过发放" % clean_id)
		return {"ok": false, "reason": "未知道具", "item_id": clean_id, "added": 0, "count": 0}
	var add_n: int = maxi(amount, 1)
	var cur: int = get_count(clean_id)
	var max_stack: int = maxi(int(def.get("max_stack", 3)), 1)
	var next_count: int = mini(cur + add_n, max_stack)
	var actual_added: int = maxi(next_count - cur, 0)
	_inventory[clean_id] = next_count
	var item_name: String = str(def.get("name", clean_id))
	var msg: String = "获得应急道具：%s ×%d" % [item_name, actual_added] if actual_added > 0 else "%s 已达携带上限" % item_name
	if actual_added > 0:
		inventory_changed.emit()
	item_feedback.emit(msg, actual_added > 0)
	return {"ok": true, "reason": msg, "item_id": clean_id, "item_name": item_name, "added": actual_added, "count": next_count}


## F1 调试面板用：一键发放全套应急道具（遵守 max_stack 上限）。
func grant_debug_pack(amount: int = 1) -> void:
	var add_n: int = maxi(amount, 1)
	for def: Dictionary in _items:
		var item_id: String = str(def.get("id", ""))
		var max_stack: int = maxi(int(def.get("max_stack", 3)), 1)
		_inventory[item_id] = mini(get_count(item_id) + add_n, max_stack)
	inventory_changed.emit()
	item_feedback.emit("已发放全套应急道具 ×%d" % add_n, true)


func export_state() -> Dictionary:
	var inv_out: Dictionary = {}
	for def: Dictionary in _items:
		var item_id: String = str(def.get("id", ""))
		var count: int = get_count(item_id)
		if count > 0:
			inv_out[item_id] = count
	return {
		"inventory": inv_out,
		"ward_active": _ward_active,
	}


func import_state(data: Variant) -> bool:
	clear_night_ward()
	_inventory.clear()
	if not (data is Dictionary):
		inventory_changed.emit()
		return true
	var d: Dictionary = data as Dictionary
	var raw_inv: Variant = d.get("inventory", {})
	if raw_inv is Dictionary:
		for key_var: Variant in (raw_inv as Dictionary).keys():
			var item_id: String = str(key_var).strip_edges()
			if not _items_by_id.has(item_id):
				continue
			var max_stack: int = maxi(int(_items_by_id[item_id].get("max_stack", 3)), 1)
			var cnt: int = clampi(int((raw_inv as Dictionary)[key_var]), 0, max_stack)
			if cnt > 0:
				_inventory[item_id] = cnt
	_ward_active = false
	inventory_changed.emit()
	return true
