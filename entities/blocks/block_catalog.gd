
class_name BlockCatalog
extends RefCounted
## 方块定义目录：把 data/blocks_data.json 读成 { id: BlockDefinition }。
##
## 只做“数据供给”，不碰网格、不碰节点表现；表现见 block_visual.gd。

const DEFAULT_PATH: String = ConfigLoader.BLOCKS_DATA_PATH
const MAX_SIZE: int = 16


## 读取全部方块定义，返回 { StringName id: BlockDefinition }。
static func load_all(path: String = DEFAULT_PATH) -> Dictionary:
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
		result[definition.id] = definition

	if result.is_empty():
		push_error("BlockCatalog: %s 没有解析出任何方块定义" % path)
	return result


## 从目录里取一个定义；不存在返回 null。
static func get_definition(catalog: Dictionary, block_id: StringName) -> BlockDefinition:
	if not catalog.has(block_id):
		return null
	return catalog[block_id] as BlockDefinition


static func _parse(entry: Dictionary) -> BlockDefinition:
	var id_text: String = str(entry.get("id", ""))
	if id_text.is_empty():
		push_error("BlockCatalog: 方块条目缺少 id")
		return null

	var definition: BlockDefinition = BlockDefinition.new()
	definition.id = StringName(id_text)
	definition.display_name = str(entry.get("display_name", id_text))

	var raw_size: Variant = entry.get("size", null)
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
	return definition
