class_name HullTierSystem
extends RefCounted
## 船体三世代演进系统（纯数据驱动，支持三维进阶条件、不可逆解锁、自由选/切外观与老存档兼容）。
## 维护 unlocked_tier_index（只升不降）、visual_tier_id（从已解锁档位中选择）与 claimed_milestone_tiers。

const CONFIG_PATH := "res://data/hull_tiers.json"
const DEFAULT_TIER_ID := "t1_raft"
const FALLBACK_TIER_ID := "t2_wood"
const TIER_SLOTS: Array[String] = [
	"bow",
	"stern",
	"roof_railing",
	"back_wall",
	"beam",
	"bulkhead",
	"ladder",
	"window",
	"breach",
	"broken_window",
]

var debug_override_tier_id: String = ""
var unlocked_tier_index: int = 1
var visual_tier_id: String = DEFAULT_TIER_ID
var claimed_milestone_tiers: Array[String] = []

var _tiers_by_id: Dictionary = {}
var _tiers_ordered: Array[Dictionary] = []
var _default_tier_id: String = DEFAULT_TIER_ID
var _fallback_tier_id: String = FALLBACK_TIER_ID
var _texture_cache: Dictionary = {}


func _init() -> void:
	reload()


func reload() -> void:
	_tiers_by_id.clear()
	_tiers_ordered.clear()
	_texture_cache.clear()
	var data: Dictionary = ConfigLoader.load_dict(CONFIG_PATH)
	if data.is_empty():
		push_warning("HullTierSystem: 配置读取失败 -> %s" % CONFIG_PATH)
		return
	_default_tier_id = str(data.get("default_tier", DEFAULT_TIER_ID))
	_fallback_tier_id = str(data.get("fallback_tier", FALLBACK_TIER_ID))
	var raw_tiers: Variant = data.get("tiers", [])
	if not (raw_tiers is Array):
		push_warning("HullTierSystem: tiers 字段非数组")
		return
	for item: Variant in raw_tiers as Array:
		if not (item is Dictionary):
			continue
		var tier: Dictionary = (item as Dictionary).duplicate(true)
		var id: String = str(tier.get("id", ""))
		if id.is_empty():
			continue
		if not tier.has("tier_index"):
			tier["tier_index"] = _tiers_ordered.size() + 1
		if not tier.has("name"):
			tier["name"] = id
		if not (tier.get("unlock_rule", {}) is Dictionary):
			tier["unlock_rule"] = {}
		if not (tier.get("milestone_reward", {}) is Dictionary):
			tier["milestone_reward"] = {}
		if not (tier.get("textures", {}) is Dictionary):
			tier["textures"] = {}
		_tiers_by_id[id] = tier
		_tiers_ordered.append(tier)
	_tiers_ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("tier_index", 0)) < int(b.get("tier_index", 0)))
	reset_voyage_state()


func reset_voyage_state() -> void:
	unlocked_tier_index = 1
	visual_tier_id = _default_tier_id
	claimed_milestone_tiers.clear()
	debug_override_tier_id = ""


func is_valid() -> bool:
	return not _tiers_ordered.is_empty() and _tiers_by_id.has(_fallback_tier_id)


func get_all_tiers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for tier: Dictionary in _tiers_ordered:
		result.append(tier.duplicate(true))
	return result


func get_tier(tier_id: String) -> Dictionary:
	if _tiers_by_id.has(tier_id):
		return (_tiers_by_id[tier_id] as Dictionary).duplicate(true)
	if _tiers_by_id.has(_fallback_tier_id):
		return (_tiers_by_id[_fallback_tier_id] as Dictionary).duplicate(true)
	return {}


func get_tier_by_index(tier_index: int) -> Dictionary:
	for tier: Dictionary in _tiers_ordered:
		if int(tier.get("tier_index", 0)) == tier_index:
			return tier.duplicate(true)
	return get_tier(_default_tier_id)


func get_max_tier_index() -> int:
	if _tiers_ordered.is_empty():
		return 1
	return int((_tiers_ordered.back() as Dictionary).get("tier_index", 1))


func get_unlocked_tiers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for tier: Dictionary in _tiers_ordered:
		if int(tier.get("tier_index", 0)) <= unlocked_tier_index:
			result.append(tier.duplicate(true))
	return result


func is_tier_unlocked(tier_id: String) -> bool:
	if not _tiers_by_id.has(tier_id):
		return false
	var idx: int = int((_tiers_by_id[tier_id] as Dictionary).get("tier_index", 99))
	return idx <= unlocked_tier_index


func set_visual_tier(tier_id: String) -> bool:
	var normalized: String = tier_id.strip_edges()
	if not is_tier_unlocked(normalized):
		return false
	visual_tier_id = normalized
	return true


func get_visual_tier_id() -> String:
	if is_tier_unlocked(visual_tier_id):
		return visual_tier_id
	return _default_tier_id


## 当前实际展示的船体世代外观 ID（F1 预览覆写优先，其次为玩家选定/已解锁外观）。
func get_active_visual_tier_id() -> String:
	if not debug_override_tier_id.is_empty() and _tiers_by_id.has(debug_override_tier_id):
		return debug_override_tier_id
	return get_visual_tier_id()


func cycle_visual_tier() -> String:
	var unlocked: Array[Dictionary] = get_unlocked_tiers()
	if unlocked.size() <= 1:
		return get_visual_tier_id()
	var current_id: String = get_visual_tier_id()
	var current_pos: int = 0
	for i: int in range(unlocked.size()):
		if str(unlocked[i].get("id", "")) == current_id:
			current_pos = i
			break
	var next_tier: Dictionary = unlocked[(current_pos + 1) % unlocked.size()]
	visual_tier_id = str(next_tier.get("id", _default_tier_id))
	return visual_tier_id


func is_milestone_claimed(tier_id: String) -> bool:
	return claimed_milestone_tiers.has(tier_id)


func mark_milestone_claimed(tier_id: String) -> void:
	if not tier_id.is_empty() and not claimed_milestone_tiers.has(tier_id):
		claimed_milestone_tiers.append(tier_id)


func set_debug_override(tier_id: String) -> void:
	var normalized: String = tier_id.strip_edges()
	if normalized.is_empty() or _tiers_by_id.has(normalized):
		debug_override_tier_id = normalized
	else:
		push_warning("HullTierSystem: 未知预览世代 -> %s" % normalized)


func get_debug_override() -> String:
	return debug_override_tier_id


## 实时统计船体结构指标（仅读取 GridModel，零副作用）。
static func compute_metrics(grid: GridModel) -> Dictionary:
	var built_cells: int = 0
	var cols := {}
	var max_floor: int = 0
	if grid == null:
		return {"built_cells": 0, "built_cols": 0, "max_floor": 0}
	var bounds: Rect2i = grid.get_full_bounds()
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			var cell_type: int = grid.get_cell_type(cell)
			if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
				continue
			built_cells += 1
			cols[x] = true
			var floor_num: int = grid.deck_index(y) + 1
			if floor_num > max_floor:
				max_floor = floor_num
	return {
		"built_cells": built_cells,
		"built_cols": cols.size(),
		"max_floor": max_floor,
	}


## 纯查询：按三维规则计算当前船体 + 船员满足的最高世代（无副作用，不修改 unlocked_tier_index）。
func evaluate_auto_tier(grid: GridModel, crew_count: int = 1) -> Dictionary:
	var metrics: Dictionary = compute_metrics(grid)
	var built_cols: int = int(metrics["built_cols"])
	var max_floor: int = int(metrics["max_floor"])
	var total_crew: int = maxi(crew_count, 1)
	metrics["crew_count"] = total_crew
	var chosen: Dictionary = get_tier(_default_tier_id)
	for tier: Dictionary in _tiers_ordered:
		var id: String = str(tier.get("id", ""))
		if id == _default_tier_id:
			chosen = tier
			continue
		if _matches_rule(tier.get("unlock_rule", {}) as Dictionary, built_cols, max_floor, total_crew):
			chosen = tier
	var out: Dictionary = chosen.duplicate(true)
	out["metrics"] = metrics
	out["is_override"] = false
	return out


## 按三维条件（列数 + 层高 + 在船总人数含船长）判定是否新解锁更高阶；只升不降，拆除格子绝不降阶。
func evaluate_unlock(grid: GridModel, crew_count: int) -> Dictionary:
	var metrics: Dictionary = compute_metrics(grid)
	var built_cols: int = int(metrics["built_cols"])
	var max_floor: int = int(metrics["max_floor"])
	var total_crew: int = maxi(crew_count, 1)
	metrics["crew_count"] = total_crew
	var newly_unlocked: Array[Dictionary] = []
	for tier: Dictionary in _tiers_ordered:
		var tier_idx: int = int(tier.get("tier_index", 1))
		if tier_idx <= unlocked_tier_index:
			continue
		if _matches_rule(tier.get("unlock_rule", {}) as Dictionary, built_cols, max_floor, total_crew):
			unlocked_tier_index = tier_idx
			newly_unlocked.append(tier.duplicate(true))
	var top_tier: Dictionary = newly_unlocked.back() if not newly_unlocked.is_empty() else get_tier_by_index(unlocked_tier_index)
	return {
		"unlocked": not newly_unlocked.is_empty(),
		"newly_unlocked_tiers": newly_unlocked,
		"tier": top_tier,
		"unlocked_tier_index": unlocked_tier_index,
		"visual_tier_id": get_visual_tier_id(),
		"metrics": metrics,
	}


## 评估当前生效显示船体世代（有 F1 预览覆写时优先返回覆写世代，否则严格使用 visual_tier_id）。
func evaluate_tier(grid: GridModel) -> Dictionary:
	if not debug_override_tier_id.is_empty() and _tiers_by_id.has(debug_override_tier_id):
		var out: Dictionary = (_tiers_by_id[debug_override_tier_id] as Dictionary).duplicate(true)
		out["metrics"] = compute_metrics(grid)
		out["is_override"] = true
		return out
	var active_id: String = get_visual_tier_id()
	var active: Dictionary = get_tier(active_id)
	active["metrics"] = compute_metrics(grid)
	active["is_override"] = false
	return active


func _matches_rule(rule: Dictionary, built_cols: int, max_floor: int, crew_count: int) -> bool:
	var min_cols: int = int(rule.get("min_cols", 0))
	var min_floors: int = int(rule.get("min_floors", 0))
	var min_crew: int = int(rule.get("min_crew", 0))
	if min_cols <= 0 and min_floors <= 0 and min_crew <= 0:
		return true
	return built_cols >= min_cols and max_floor >= min_floors and crew_count >= min_crew


func export_state() -> Dictionary:
	return {
		"unlocked_tier_index": unlocked_tier_index,
		"visual_tier_id": get_visual_tier_id(),
		"claimed_milestone_tiers": claimed_milestone_tiers.duplicate(),
	}


func import_state(data: Variant, grid: GridModel = null, crew_count: int = 1) -> void:
	debug_override_tier_id = ""
	if data is Dictionary and not (data as Dictionary).is_empty():
		var d: Dictionary = data as Dictionary
		var max_idx: int = get_max_tier_index()
		unlocked_tier_index = clampi(int(d.get("unlocked_tier_index", 1)), 1, max_idx)
		var saved_visual: String = str(d.get("visual_tier_id", "")).strip_edges()
		if is_tier_unlocked(saved_visual):
			visual_tier_id = saved_visual
		else:
			visual_tier_id = str(get_tier_by_index(unlocked_tier_index).get("id", _default_tier_id))
		claimed_milestone_tiers.clear()
		var raw_claimed: Variant = d.get("claimed_milestone_tiers", [])
		if raw_claimed is Array:
			for item: Variant in raw_claimed as Array:
				var tid: String = str(item).strip_edges()
				if not tid.is_empty() and _tiers_by_id.has(tid) and not claimed_milestone_tiers.has(tid):
					claimed_milestone_tiers.append(tid)
		return
	# 老存档无缝兼容：缺少 hull_tier_state 时按当前船体与船员推导初始解锁档位，并同步外观与已领标记避免误弹窗。
	var derived: Dictionary = evaluate_auto_tier(grid, crew_count)
	unlocked_tier_index = clampi(int(derived.get("tier_index", 1)), 1, get_max_tier_index())
	visual_tier_id = str(derived.get("id", _default_tier_id))
	claimed_milestone_tiers.clear()
	for tier: Dictionary in _tiers_ordered:
		var idx: int = int(tier.get("tier_index", 1))
		var tid: String = str(tier.get("id", ""))
		if idx >= 2 and idx <= unlocked_tier_index and not tid.is_empty():
			claimed_milestone_tiers.append(tid)


## 获取指定世代与槽位的贴图路径；缺失时安全回退至 t2_wood 默认贴图。
func get_texture_path(tier_id: String, slot: String) -> String:
	var tier: Dictionary = _tiers_by_id.get(tier_id, {}) as Dictionary
	var textures: Dictionary = tier.get("textures", {}) as Dictionary
	var path: String = str(textures.get(slot, ""))
	if not path.is_empty() and ResourceLoader.exists(path, "Texture2D"):
		return path
	var fallback_tier: Dictionary = _tiers_by_id.get(_fallback_tier_id, {}) as Dictionary
	var fallback_textures: Dictionary = fallback_tier.get("textures", {}) as Dictionary
	var fallback_path: String = str(fallback_textures.get(slot, ""))
	return fallback_path


## 加载并缓存指定世代与槽位的 Texture2D；缺失时回退至 t2_wood。
func get_texture(tier_id: String, slot: String) -> Texture2D:
	var path: String = get_texture_path(tier_id, slot)
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	var tex: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D
	if tex != null:
		_texture_cache[path] = tex
	return tex
