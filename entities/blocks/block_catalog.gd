
class_name BlockCatalog
extends RefCounted
## 方块定义目录：把 data/blocks_data.json 读成 { id: BlockDefinition }。
##
## 只做“数据供给”，不碰网格、不碰节点表现；表现见 block_visual.gd。

const DEFAULT_PATH: String = ConfigLoader.BLOCKS_DATA_PATH
const SIGNATURE_DIR := "res://data/blocks/signature"


static func owner(entry: Dictionary) -> String:
	return str(entry.get("required_crew_onboard", entry.get("owner_crew_id", entry.get("signature_for", "")))).strip_edges()


static func furniture_data(path: String = DEFAULT_PATH, directory: String = SIGNATURE_DIR) -> Dictionary:
	var data := ConfigLoader.load_dict(path)
	if path != DEFAULT_PATH and directory == SIGNATURE_DIR:
		return data
	var seen := {}
	for list: String in ["blocks", "milestone_blocks"]:
		for item: Dictionary in data.get(list, []):
			seen[item.id] = true
	var extras: Array = data.get("milestone_blocks", [])
	for entry: Dictionary in CardLoader.load_card_entries(directory).cards:
		if owner(entry).is_empty() or seen.has(entry.get("id", "")) or not entry.has("id"):
			push_error("Invalid or duplicate signature card: %s" % entry)
			continue
		seen[entry.id] = true
		entry.build_tab = "special"
		if entry.get("size") is Array and entry["size"].size() == 2:
			entry["size"] = {"x": entry["size"][0], "y": entry["size"][1]}
		extras.append(entry)
	data.milestone_blocks = extras
	return data


const MAX_SIZE: int = 16


## 读取全部方块定义，返回 { StringName id: BlockDefinition }。
## overrides 是 M2 的覆盖配置（显示名 / 槽位层 / 原子词条），不改 M1 的 blocks_data.json。
## extras 是 M2 追加的全新方块条目（同样不写进 M1 的 blocks_data.json）。
static func load_all(
	path: String = DEFAULT_PATH,
	overrides: Dictionary = {},
	extras: Array = []
) -> Dictionary:
	var data: Dictionary = ConfigLoader.load_dict(path)
	var result: Dictionary = {}

	var raw_blocks: Variant = data.get("blocks", null)
	if typeof(raw_blocks) != TYPE_ARRAY:
		push_error("BlockCatalog: %s 缺少 blocks 数组" % path)
		return result

	var blocks: Array = raw_blocks
	for entry in blocks:
		if typeof(entry) != TYPE_DICTIONARY:
			push_warning("BlockCatalog: 跳过非对象条目")
			continue
		var definition: BlockDefinition = _parse(entry as Dictionary)
		if definition == null:
			continue
		if overrides.has(definition.id):
			_apply_override(definition, overrides[definition.id] as Dictionary)
		result[definition.id] = definition

	# M2 追加的方块（不污染 M1 的 blocks_data.json）。
	for entry: Variant in extras:
		if typeof(entry) != TYPE_DICTIONARY:
			push_warning("BlockCatalog: 跳过非对象 extras 条目")
			continue
		var extra_source: Dictionary = entry as Dictionary
		var extra_definition: BlockDefinition = _parse(extra_source)
		if extra_definition == null:
			continue
		if extra_source.has("slot_layer"):
			extra_definition.slot_layer = StringName(str(extra_source["slot_layer"]))
		if extra_source.has("traits"):
			var extra_traits: Array[String] = []
			for value: Variant in extra_source["traits"] as Array:
				extra_traits.append(str(value))
			extra_definition.traits = extra_traits
		result[extra_definition.id] = extra_definition

	if result.is_empty():
		push_error("BlockCatalog: %s 没有解析出任何方块定义" % path)
	return result


## 从目录里取一个定义；不存在返回 null。
static func get_definition(catalog: Dictionary, block_id: StringName) -> BlockDefinition:
	if not catalog.has(block_id):
		return null
	return catalog[block_id] as BlockDefinition


## 套用 M2 覆盖：显示名、槽位层、原子词条。
static func _apply_override(definition: BlockDefinition, override: Dictionary) -> void:
	if override.has("display_name"):
		definition.display_name = str(override["display_name"])
	if override.has("slot_layer"):
		definition.slot_layer = StringName(str(override["slot_layer"]))
	if override.has("traits"):
		var traits: Array[String] = []
		for value: Variant in override["traits"] as Array:
			traits.append(str(value))
		definition.traits = traits


static func _parse(entry: Dictionary) -> BlockDefinition:
	var id_text: String = str(entry.get("id", ""))
	if id_text.is_empty():
		push_error("BlockCatalog: 方块条目缺少 id")
		return null

	var definition: BlockDefinition = BlockDefinition.new()
	definition.id = StringName(id_text)
	definition.display_name = str(entry.get("display_name", entry.get("name", id_text)))

	var raw_size: Variant = entry.get("size", null)
	if raw_size is Array and raw_size.size() == 2:
		raw_size = {"x": raw_size[0], "y": raw_size[1]}
	elif entry.has("width") or entry.has("height"):
		raw_size = {"x": entry.get("width", 1), "y": entry.get("height", 1)}
	if typeof(raw_size) == TYPE_DICTIONARY:
		var size_dict: Dictionary = raw_size
		definition.size = Vector2i(
			clampi(int(size_dict.get("x", 1)), 1, MAX_SIZE),
			clampi(int(size_dict.get("y", 1)), 1, MAX_SIZE)
		)
	else:
		push_error("BlockCatalog: 方块 %s 缺少 size，已按 1×1 处理" % id_text)

	definition.blocking = bool(entry.get("blocking", true))
	definition.speed_multiplier = maxf(float(entry.get("speed_multiplier", 0.0)), 0.0)

	var color_text: String = str(entry.get("color", "#FFFFFF"))
	definition.color = Color.html(color_text) if Color.html_is_valid(color_text) else Color.WHITE
	definition.note = str(entry.get("note", ""))
	for field: String in ["is_power_source", "consumes_power", "hide_from_build_bar"]:
		if typeof(entry.get(field, false)) != TYPE_BOOL:
			return null
		definition.set(field, entry.get(field, false))
	for field: String in ["power_range_x", "power_range_y", "power_capacity", "power_trip_threshold_bonus_pct"]:
		var n: Variant = entry.get(field, 0)
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or n < 0:
			return null
		if field == "power_trip_threshold_bonus_pct":
			definition.power_trip_threshold_bonus_pct = float(n)
		elif int(n) == n:
			definition.set(field, int(n))
		else:
			return null
	definition.owner_crew_id = StringName(owner(entry))
	definition.art_key = str(entry.get("sprite", entry.get("art_key", ""))).strip_edges()
	var tab_str: String = str(entry.get("build_tab", "normal")).strip_edges()
	definition.build_tab = tab_str if tab_str != "" else "normal"
	definition.short_name = str(entry.get("short_name", "")).strip_edges()
	if not entry.get("unlock_quote", "") is String:
		return null
	definition.unlock_quote = str(entry.get("unlock_quote", "")).strip_edges()
	definition.description = str(entry.get("description", "")).strip_edges()
	return definition
