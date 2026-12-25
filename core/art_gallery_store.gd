class_name ArtGalleryStore
extends RefCounted
## 跨存档永久收藏图鉴：user://art_gallery.json，测试可注入隔离路径。
## 写盘顺序：.tmp 写入并回读校验 → 有效旧档转存 .bak → 替换正式文件。
## 读取降级顺序：正式文件 → .bak → 完整 .tmp → 空集合。

signal changed

const DEFAULT_PATH: String = "user://art_gallery.json"
const STORE_VERSION: int = 1

var _path: String = DEFAULT_PATH
var _unlocked: Dictionary = {}
var _pending_completion_rewards: Array[StringName] = []
var _dirty: bool = false
var _last_error: Error = OK


func _init(path: String = DEFAULT_PATH) -> void:
	var clean: String = path.strip_edges()
	_path = clean if clean != "" else DEFAULT_PATH


func get_path() -> String:
	return _path


func load_store() -> bool:
	_unlocked.clear()
	_dirty = false
	_last_error = OK
	var candidates: Array[String] = [_path, _path + ".bak", _path + ".tmp"]
	var loaded_ids: Variant = null
	var last_err: Error = ERR_FILE_NOT_FOUND
	for candidate: String in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		var parsed: Variant = _read_store_ids(candidate)
		if parsed == null:
			last_err = ERR_FILE_CORRUPT
			continue
		loaded_ids = parsed
		break
	if loaded_ids == null:
		_last_error = last_err
		return false
	for id_var: Variant in loaded_ids as Array:
		_unlocked[str(id_var)] = true
	_last_error = OK
	if not _unlocked.is_empty():
		changed.emit()
	return true


func save_store() -> bool:
	if _path.strip_edges() == "":
		_dirty = true
		_last_error = ERR_FILE_BAD_PATH
		return false
	if DirAccess.dir_exists_absolute(_path):
		_dirty = true
		_last_error = ERR_ALREADY_EXISTS
		return false
	# 保存前合并磁盘已有有效集合，避免覆盖其他进程/存档写入的解锁。
	var merged: Dictionary = {}
	for existing: Variant in _unlocked.keys():
		merged[str(existing)] = true
	for candidate: String in [_path, _path + ".bak", _path + ".tmp"]:
		if not FileAccess.file_exists(candidate):
			continue
		var disk_ids: Variant = _read_store_ids(candidate)
		if disk_ids != null:
			for id_var: Variant in disk_ids as Array:
				merged[str(id_var)] = true
			break
	var sorted_ids: Array[String] = []
	for key: Variant in merged.keys():
		sorted_ids.append(str(key))
	sorted_ids.sort()
	var payload: Dictionary = {"version": STORE_VERSION, "unlocked_ids": sorted_ids}
	var tmp_path: String = _path + ".tmp"
	var write_err: Error = _write_text(tmp_path, JSON.stringify(payload, "\t"))
	if write_err != OK:
		_dirty = true
		_last_error = write_err
		return false
	var readback: Variant = _read_store_ids(tmp_path)
	if readback == null or not _same_id_set(readback as Array, sorted_ids):
		_dirty = true
		_last_error = ERR_FILE_CORRUPT
		return false
	if FileAccess.file_exists(_path) and _read_store_ids(_path) != null:
		var backup_err: Error = _copy_file(_path, _path + ".bak")
		if backup_err != OK:
			_dirty = true
			_last_error = backup_err
			return false
	var rename_err: Error = DirAccess.rename_absolute(tmp_path, _path)
	if rename_err != OK and not DirAccess.dir_exists_absolute(_path):
		DirAccess.remove_absolute(_path)
		rename_err = DirAccess.rename_absolute(tmp_path, _path)
	if rename_err != OK:
		_dirty = true
		_last_error = rename_err
		return false
	var grew: bool = false
	for id_text: String in sorted_ids:
		if not _unlocked.has(id_text):
			_unlocked[id_text] = true
			grew = true
	_dirty = false
	_last_error = OK
	if grew:
		changed.emit()
	return true


func is_unlocked(id: String) -> bool:
	return _unlocked.has(id.strip_edges())


func unlock(id: String) -> bool:
	var key: String = id.strip_edges()
	if key == "":
		return false
	if _unlocked.has(key):
		return false
	_unlocked[key] = true
	_dirty = true
	changed.emit()
	return true


func get_unlocked_ids() -> Array[StringName]:
	var keys: Array[String] = []
	for key: Variant in _unlocked.keys():
		keys.append(str(key))
	keys.sort()
	var result: Array[StringName] = []
	for key: String in keys:
		result.append(StringName(key))
	return result


func is_dirty() -> bool:
	return _dirty


func get_last_error() -> Error:
	return _last_error


## 常规可收集基础名作总数（不含隐藏差分与全收集隐藏典藏）。
func get_collectible_total(registry: ArtworkCardRegistry) -> int:
	if registry == null:
		return 0
	var count: int = 0
	for cid_var: Variant in registry.get_base_cards():
		if registry.is_enabled(cid_var as StringName):
			count += 1
	return count


## 当前已解锁的常规可收集基础名作数量（不含隐藏差分与全收集隐藏典藏）。
func get_collectible_unlocked_count(registry: ArtworkCardRegistry) -> int:
	if registry == null:
		return 0
	var count: int = 0
	for cid_var: Variant in registry.get_base_cards():
		var cid: StringName = cid_var as StringName
		if registry.is_enabled(cid) and is_unlocked(String(cid)):
			count += 1
	return count


## 幂等检测全收集隐藏典藏：全部常规基础名作已集齐时自动解锁并持久化，返回本次新解锁的典藏 ID 列表。
func evaluate_completion_reward(registry: ArtworkCardRegistry) -> Array[StringName]:
	var newly_unlocked: Array[StringName] = []
	if registry == null:
		return newly_unlocked
	var total: int = get_collectible_total(registry)
	if total <= 0 or get_collectible_unlocked_count(registry) < total:
		return newly_unlocked
	var reward_ids: Array[StringName] = registry.get_hidden_completion_reward_ids()
	for rid: StringName in reward_ids:
		if unlock(String(rid)):
			newly_unlocked.append(rid)
			if not _pending_completion_rewards.has(rid):
				_pending_completion_rewards.append(rid)
	if not newly_unlocked.is_empty():
		save_store()
	return newly_unlocked


func has_pending_completion_rewards() -> bool:
	return not _pending_completion_rewards.is_empty()


func consume_pending_completion_rewards() -> Array[StringName]:
	var out: Array[StringName] = _pending_completion_rewards.duplicate()
	_pending_completion_rewards.clear()
	return out


func _read_store_ids(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	return _parse_store_text(text)


func _parse_store_text(text: String) -> Variant:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return null
	var root: Dictionary = json.data as Dictionary
	var version_raw: Variant = root.get("version", 1)
	if typeof(version_raw) not in [TYPE_INT, TYPE_FLOAT] or int(version_raw) != STORE_VERSION:
		return null
	var raw_ids: Variant = root.get("unlocked_ids", null)
	if not (raw_ids is Array):
		return null
	var ids: Array[String] = []
	for value: Variant in raw_ids as Array:
		if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
			var text_id: String = str(value).strip_edges()
			if text_id != "":
				ids.append(text_id)
	return ids


func _same_id_set(left: Array, right: Array[String]) -> bool:
	if left.size() != right.size():
		return false
	var seen: Dictionary = {}
	for value: Variant in left:
		seen[str(value)] = true
	for value: String in right:
		if not seen.has(value):
			return false
	return true


func _write_text(path: String, text: String) -> Error:
	var base: String = path.get_base_dir()
	if base != "" and not DirAccess.dir_exists_absolute(base):
		DirAccess.make_dir_recursive_absolute(base)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var err: Error = file.get_error()
	file.close()
	return OK if err == OK else err


func _copy_file(from_path: String, to_path: String) -> Error:
	var source: FileAccess = FileAccess.open(from_path, FileAccess.READ)
	if source == null:
		return FileAccess.get_open_error()
	var bytes: PackedByteArray = source.get_buffer(source.get_length())
	source.close()
	var base: String = to_path.get_base_dir()
	if base != "" and not DirAccess.dir_exists_absolute(base):
		DirAccess.make_dir_recursive_absolute(base)
	var dest: FileAccess = FileAccess.open(to_path, FileAccess.WRITE)
	if dest == null:
		return FileAccess.get_open_error()
	dest.store_buffer(bytes)
	dest.flush()
	var err: Error = dest.get_error()
	dest.close()
	return OK if err == OK else err