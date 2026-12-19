class_name CardLoader
extends RefCounted
## 全项目通用确定性 JSON 卡带加载器（主板通用底座，零内容 ID 硬编码）。
##
## 能力边界：
## - 同时支持单文件（*.json）与递归目录加载（如 res://data/events）；
## - 目录加载严格按相对路径小写/ASCII 字典序排序，确保 Seeded RNG 跨平台零漂移；
## - 兼容 { "version": 1, "cards": [...] } 多卡包与 { "id": "..." } 单卡对象；
## - 跨文件全局检测重复 card.id，记录来源冲突错误并跳过重复项，绝不静默覆盖。


## 加载指定文件或递归目录下的全部 JSON 卡带条目。
## 返回：{ "cards": Array[Dictionary], "files_loaded": Array[String], "errors": Array[String], "sources": Dictionary }
static func load_card_entries(path: String) -> Dictionary:
	var cards: Array[Dictionary] = []
	var files_loaded: Array[String] = []
	var errors: Array[String] = []
	var sources: Dictionary = {}

	var clean_path: String = path.strip_edges().trim_suffix("/")
	if clean_path == "":
		errors.append("CardLoader: 路径为空")
		return {"cards": cards, "files_loaded": files_loaded, "errors": errors, "sources": sources}

	var target_files: Array[String] = []
	if clean_path.to_lower().ends_with(".json") and FileAccess.file_exists(clean_path):
		target_files.append(clean_path)
	else:
		var dir: DirAccess = DirAccess.open(clean_path)
		if dir == null:
			var err_msg: String = "CardLoader: 路径不存在或无法打开 -> %s" % clean_path
			errors.append(err_msg)
			push_error(err_msg)
			return {"cards": cards, "files_loaded": files_loaded, "errors": errors, "sources": sources}
		var rel_paths: Array[String] = []
		_collect_json_files_recursive(clean_path, "", rel_paths)
		rel_paths.sort_custom(func(a: String, b: String) -> bool:
			var la: String = a.to_lower()
			var lb: String = b.to_lower()
			return (a < b) if la == lb else (la < lb)
		)
		for rel: String in rel_paths:
			target_files.append("%s/%s" % [clean_path, rel])

	for file_path: String in target_files:
		var raw_data: Variant = _read_json_variant(file_path, errors)
		if not (raw_data is Dictionary):
			if raw_data != null:
				errors.append("CardLoader: %s 顶层必须为 JSON 对象" % file_path)
			continue
		var root: Dictionary = raw_data as Dictionary
		var file_entries: Array = []
		if root.has("cards"):
			if not (root.get("cards") is Array):
				errors.append("CardLoader: %s 的 cards 字段必须为数组" % file_path)
				continue
			file_entries = root.get("cards") as Array
		elif root.has("id") or root.has("card_id"):
			file_entries = [root]
		else:
			errors.append("CardLoader: %s 缺少 cards 数组或单卡 id 字段" % file_path)
			continue

		files_loaded.append(file_path)
		for entry: Variant in file_entries:
			if not (entry is Dictionary):
				cards.append({})
				continue
			var card_dict: Dictionary = (entry as Dictionary).duplicate(true)
			var card_id: String = str(card_dict.get("id", "")).strip_edges()
			if card_id != "":
				if sources.has(card_id):
					var dup_msg: String = "CardLoader: 检测到重复卡片 ID '%s'（首见于 %s，跳过重复定义 %s）" % [
						card_id, str(sources[card_id]), file_path
					]
					errors.append(dup_msg)
					push_error(dup_msg)
					continue
				sources[card_id] = file_path
			cards.append(card_dict)

	return {
		"cards": cards,
		"files_loaded": files_loaded,
		"errors": errors,
		"sources": sources,
	}


static func _collect_json_files_recursive(base_dir: String, rel_prefix: String, out_rel_paths: Array[String]) -> void:
	var full_dir: String = base_dir if rel_prefix == "" else "%s/%s" % [base_dir, rel_prefix]
	var dir: DirAccess = DirAccess.open(full_dir)
	if dir == null:
		return
	var seen: Dictionary = {}
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			if dir.current_is_dir():
				var next_dir_rel: String = entry_name if rel_prefix == "" else "%s/%s" % [rel_prefix, entry_name]
				_collect_json_files_recursive(base_dir, next_dir_rel, out_rel_paths)
			else:
				var normalized: String = entry_name
				if normalized.ends_with(".remap"):
					normalized = normalized.trim_suffix(".remap")
				elif normalized.ends_with(".import"):
					normalized = normalized.trim_suffix(".import")
				if normalized.to_lower().ends_with(".json") and not seen.has(normalized):
					seen[normalized] = true
					var next_rel: String = normalized if rel_prefix == "" else "%s/%s" % [rel_prefix, normalized]
					out_rel_paths.append(next_rel)
		entry_name = dir.get_next()
	dir.list_dir_end()


static func _read_json_variant(file_path: String, errors: Array[String]) -> Variant:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		errors.append("CardLoader: 无法读取文件 -> %s" % file_path)
		return null
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		errors.append("CardLoader: JSON 解析失败 %s (line %d: %s)" % [
			file_path, json.get_error_line(), json.get_error_message()
		])
		return null
	return json.data
