class_name ModifierStack
extends RefCounted
## 轻量通用属性修饰器栈（零视图依赖、零外部节点依赖、100% 无头可测）。
##
## 职责边界：
## - 按 source_id + stat_key 注册、刷新、移除修饰器，绝不直接覆写数据卡基础值；
## - 支持 Op.ADD、Op.MULT（百分比加区乘算，如 +0.25 表示 ×1.25）、Op.OVERRIDE 三类运算；
## - 支持持久/光环型（duration_sec < 0）与定时到期型（duration_sec >= 0，随 tick(dt) 自动清理）；
## - evaluate(base_value, stat_key) 纯函数确定性求值：
##   1) 若存在 OVERRIDE：按 (priority 升序, String(source_id) 字典序升序) 确定性排序取最高顺位生效值；
##   2) 否则固定按 ((base_value + sum(ADD)) * (1.0 + sum(MULT))) 计算，严禁篡改传入的 base_value；
## - 提供 export_state() / import_state() 纯数据快照接口。

enum Op {
	ADD = 0,
	MULT = 1,
	OVERRIDE = 2,
}

const SNAPSHOT_VERSION: int = 1
const TIME_EPSILON: float = 0.00001


class ModifierEntry:
	extends RefCounted

	var source_id: StringName = &""
	var stat_key: StringName = &""
	var op: int = Op.ADD
	var value: float = 0.0
	var duration_sec: float = -1.0
	var remaining_sec: float = -1.0
	var priority: int = 0


## stat_key (StringName) -> { source_id (StringName) -> ModifierEntry }
var _buckets: Dictionary = {}


## 注册或原地刷新一条修饰器（同 source_id + stat_key 覆盖刷新，绝不叠加漂移）。
## duration_sec < 0 表示持久/光环型；duration_sec >= 0 表示随 tick(dt) 倒计时自动清理。
## 返回该项修饰器的有效数值/运算/优先级是否发生实质变化（仅刷新剩余时长返回 false）。
func set_modifier(
	source_id: StringName,
	stat_key: StringName,
	op: int,
	value: float,
	duration_sec: float = -1.0,
	priority: int = 0
) -> bool:
	if source_id == &"" or stat_key == &"":
		push_warning("ModifierStack: source_id 与 stat_key 不能为空")
		return false
	var valid_op: int = _sanitize_op(op)
	if duration_sec >= 0.0 and duration_sec <= TIME_EPSILON:
		return remove_modifier(source_id, stat_key)

	var bucket: Dictionary = _buckets.get(stat_key, {}) as Dictionary
	if not _buckets.has(stat_key):
		_buckets[stat_key] = bucket

	var existing: ModifierEntry = bucket.get(source_id, null) as ModifierEntry
	if existing != null:
		var value_changed: bool = existing.op != valid_op \
			or not is_equal_approx(existing.value, value) \
			or existing.priority != priority
		existing.op = valid_op
		existing.value = value
		existing.duration_sec = duration_sec
		existing.remaining_sec = duration_sec
		existing.priority = priority
		return value_changed

	var entry: ModifierEntry = ModifierEntry.new()
	entry.source_id = source_id
	entry.stat_key = stat_key
	entry.op = valid_op
	entry.value = value
	entry.duration_sec = duration_sec
	entry.remaining_sec = duration_sec
	entry.priority = priority
	bucket[source_id] = entry
	return true


## set_modifier 的语义别名。
func add_modifier(
	source_id: StringName,
	stat_key: StringName,
	op: int,
	value: float,
	duration_sec: float = -1.0,
	priority: int = 0
) -> bool:
	return set_modifier(source_id, stat_key, op, value, duration_sec, priority)


## 移除指定 source_id 在指定 stat_key 上的修饰器。返回是否存在并成功移除。
func remove_modifier(source_id: StringName, stat_key: StringName) -> bool:
	if not _buckets.has(stat_key):
		return false
	var bucket: Dictionary = _buckets[stat_key] as Dictionary
	if not bucket.has(source_id):
		return false
	bucket.erase(source_id)
	if bucket.is_empty():
		_buckets.erase(stat_key)
	return true


## 移除某个 source_id 注册在所有属性上的全部修饰器。返回实际移除条数。
func remove_source(source_id: StringName) -> int:
	if source_id == &"":
		return 0
	var removed: int = 0
	var empty_stats: Array[StringName] = []
	for stat_var: Variant in _buckets.keys():
		var stat_key: StringName = stat_var as StringName
		var bucket: Dictionary = _buckets[stat_key] as Dictionary
		if bucket.has(source_id):
			bucket.erase(source_id)
			removed += 1
		if bucket.is_empty():
			empty_stats.append(stat_key)
	for stat_key: StringName in empty_stats:
		_buckets.erase(stat_key)
	return removed


## 清空指定 stat_key 下的全部修饰器。
func clear_stat(stat_key: StringName) -> void:
	_buckets.erase(stat_key)


## 清空全部修饰器。
func clear() -> void:
	_buckets.clear()


## 是否存在指定 (source_id, stat_key) 的修饰器。
func has_modifier(source_id: StringName, stat_key: StringName) -> bool:
	if not _buckets.has(stat_key):
		return false
	return (_buckets[stat_key] as Dictionary).has(source_id)


## 查询修饰器数量；stat_key 为空时返回全栈总条数。
func get_modifier_count(stat_key: StringName = &"") -> int:
	if stat_key != &"":
		if not _buckets.has(stat_key):
			return 0
		return (_buckets[stat_key] as Dictionary).size()
	var total: int = 0
	for stat_var: Variant in _buckets.keys():
		total += (_buckets[stat_var] as Dictionary).size()
	return total


## 推进所有定时修饰器生命周期（duration_sec >= 0）；到期自动移除。返回本次到期清理条数。
func tick(dt: float) -> int:
	if dt <= 0.0 or _buckets.is_empty():
		return 0
	var expired_count: int = 0
	var empty_stats: Array[StringName] = []
	for stat_var: Variant in _buckets.keys():
		var stat_key: StringName = stat_var as StringName
		var bucket: Dictionary = _buckets[stat_key] as Dictionary
		var expired_sources: Array[StringName] = []
		for src_var: Variant in bucket.keys():
			var entry: ModifierEntry = bucket[src_var] as ModifierEntry
			if entry == null or entry.duration_sec < 0.0:
				continue
			entry.remaining_sec -= dt
			if entry.remaining_sec <= TIME_EPSILON:
				expired_sources.append(src_var as StringName)
		for src_id: StringName in expired_sources:
			bucket.erase(src_id)
			expired_count += 1
		if bucket.is_empty():
			empty_stats.append(stat_key)
	for stat_key: StringName in empty_stats:
		_buckets.erase(stat_key)
	return expired_count


## 纯函数确定性重算：
## - 若存在 OVERRIDE，按 (priority 升序, String(source_id) 字典序升序) 取顺位最高者生效值；
## - 否则严格按 ((base_value + sum(ADD)) * (1.0 + sum(MULT))) 求值；
## - 绝不修改传入的 base_value 与内部状态。
func evaluate(base_value: float, stat_key: StringName) -> float:
	if not _buckets.has(stat_key):
		return base_value
	var bucket: Dictionary = _buckets[stat_key] as Dictionary
	if bucket.is_empty():
		return base_value

	var sorted_sources: Array[String] = []
	for src_var: Variant in bucket.keys():
		sorted_sources.append(String(src_var))
	sorted_sources.sort()

	var sum_add: float = 0.0
	var sum_mult: float = 0.0
	var has_override: bool = false
	var best_override_val: float = base_value
	var best_override_priority: int = 0
	var best_override_source: String = ""

	for src_str: String in sorted_sources:
		var entry: ModifierEntry = bucket.get(StringName(src_str), null) as ModifierEntry
		if entry == null:
			continue
		match entry.op:
			Op.ADD:
				sum_add += entry.value
			Op.MULT:
				sum_mult += entry.value
			Op.OVERRIDE:
				if not has_override \
					or entry.priority > best_override_priority \
					or (entry.priority == best_override_priority and src_str >= best_override_source):
					has_override = true
					best_override_val = entry.value
					best_override_priority = entry.priority
					best_override_source = src_str

	if has_override:
		return best_override_val
	return (base_value + sum_add) * (1.0 + sum_mult)


## 返回该键仍在栈内的修饰条目。结果可由调用方独立修改。
func entries_for(stat_key: StringName) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var bucket: Dictionary = _buckets.get(stat_key, {})
	var sources := bucket.keys()
	sources.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for source: StringName in sources:
		var entry: ModifierEntry = bucket[source]
		rows.append({
			"source_id": entry.source_id,
			"op": entry.op,
			"value": entry.value,
			"priority": entry.priority,
		})
	return rows


## 导出版本化纯数据快照。
func export_state() -> Dictionary:
	var entries_data: Array[Dictionary] = []
	var stat_names: Array[String] = []
	for stat_var: Variant in _buckets.keys():
		stat_names.append(String(stat_var))
	stat_names.sort()

	for stat_str: String in stat_names:
		var bucket: Dictionary = _buckets[StringName(stat_str)] as Dictionary
		var src_names: Array[String] = []
		for src_var: Variant in bucket.keys():
			src_names.append(String(src_var))
		src_names.sort()
		for src_str: String in src_names:
			var entry: ModifierEntry = bucket[StringName(src_str)] as ModifierEntry
			if entry == null:
				continue
			entries_data.append({
				"source_id": String(entry.source_id),
				"stat_key": String(entry.stat_key),
				"op": entry.op,
				"value": entry.value,
				"duration_sec": entry.duration_sec,
				"remaining_sec": entry.remaining_sec,
				"priority": entry.priority,
			})
	return {
		"version": SNAPSHOT_VERSION,
		"entries": entries_data,
	}


## 从纯数据快照恢复全部修饰器状态。
func import_state(data: Dictionary) -> void:
	clear()
	if data.is_empty():
		return
	var raw_entries: Variant = data.get("entries", [])
	if not (raw_entries is Array):
		return
	for item_var: Variant in raw_entries as Array:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var as Dictionary
		var src_str: String = str(item.get("source_id", "")).strip_edges()
		var stat_str: String = str(item.get("stat_key", "")).strip_edges()
		if src_str == "" or stat_str == "":
			continue
		var dur: float = float(item.get("duration_sec", -1.0))
		var rem: float = float(item.get("remaining_sec", dur))
		if dur >= 0.0 and rem <= TIME_EPSILON:
			continue
		var src_id: StringName = StringName(src_str)
		var stat_id: StringName = StringName(stat_str)
		set_modifier(
			src_id,
			stat_id,
			int(item.get("op", Op.ADD)),
			float(item.get("value", 0.0)),
			dur,
			int(item.get("priority", 0))
		)
		if dur >= 0.0 and _buckets.has(stat_id):
			var entry: ModifierEntry = (_buckets[stat_id] as Dictionary).get(src_id, null) as ModifierEntry
			if entry != null:
				entry.remaining_sec = rem


static func _sanitize_op(op: int) -> int:
	if op == Op.MULT or op == Op.OVERRIDE:
		return op
	return Op.ADD
