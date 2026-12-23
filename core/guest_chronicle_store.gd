class_name GuestChronicleStore
extends RefCounted
## 跨局永久结缘记录：默认 user://guest_chronicle.json，支持注入隔离路径。
## 写盘顺序：.tmp 写入并回读校验 → 有效旧档备份 .bak → 原子替换正式文件。
## 读取降级顺序：正式文件 → .bak → 完整 .tmp → 空记录。

signal changed

const DEFAULT_PATH: String = "user://guest_chronicle.json"
const STORE_VERSION: int = 1

var _path: String = DEFAULT_PATH
var _visited: Dictionary = {}
var _dirty: bool = false
var _last_error: Error = OK


func _init(path: String = DEFAULT_PATH) -> void:
	var clean: String = path.strip_edges()
	_path = clean if clean != "" else DEFAULT_PATH


func get_path() -> String:
	return _path


func load_store() -> bool:
	_visited.clear()
	_dirty = false
	_last_error = OK
	var candidates: Array[String] = [_path, _path + ".bak", _path + ".tmp"]
	var loaded: Variant = null
	var last_err: Error = ERR_FILE_NOT_FOUND
	for candidate: String in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		var parsed: Variant = _read_store_visits(candidate)
		if parsed == null:
			last_err = ERR_FILE_CORRUPT
			continue
		loaded = parsed
		break
	if loaded == null:
		_last_error = last_err
		return false
	_visited = (loaded as Dictionary).duplicate(true)
	_last_error = OK
	if not _visited.is_empty():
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

	var merged: Dictionary = {}
	for candidate: String in [_path, _path + ".bak", _path + ".tmp"]:
		if not FileAccess.file_exists(candidate):
			continue
		var disk: Variant = _read_store_visits(candidate)
		if disk != null:
			merged = (disk as Dictionary).duplicate(true)
			break
	for key_var: Variant in _visited.keys():
		var key: String = str(key_var)
		var local_rec: Dictionary = _visited[key_var] as Dictionary
		if not merged.has(key):
			merged[key] = local_rec.duplicate(true)
		else:
			var disk_rec: Dictionary = merged[key] as Dictionary
			var disk_first: int = int(disk_rec.get("first_visited_unix", 0))
			var local_first: int = int(local_rec.get("first_visited_unix", 0))
			var first_ts: int = local_first
			if disk_first > 0 and (first_ts <= 0 or disk_first < first_ts):
				first_ts = disk_first
			var disp: String = str(local_rec.get("display_name", ""))
			if disp == "":
				disp = str(disk_rec.get("display_name", ""))
			merged[key] = {
				"first_visited_unix": first_ts,
				"visit_count": maxi(int(disk_rec.get("visit_count", 1)), int(local_rec.get("visit_count", 1))),
				"display_name": disp,
			}

	var normalized: Dictionary = {}
	for key_var: Variant in merged.keys():
		var key: String = str(key_var)
		var rec: Dictionary = merged[key_var] as Dictionary
		normalized[key] = {
			"first_visited_unix": int(rec.get("first_visited_unix", 0)),
			"visit_count": int(rec.get("visit_count", 0)),
			"display_name": str(rec.get("display_name", "")),
		}
	var payload: Dictionary = {"version": STORE_VERSION, "visited_guests": normalized}
	var tmp_path: String = _path + ".tmp"
	var write_err: Error = _write_text(tmp_path, JSON.stringify(payload, "\t"))
	if write_err != OK:
		_dirty = true
		_last_error = write_err
		return false
	var readback: Variant = _read_store_visits(tmp_path)
	if readback == null or not _same_visits(readback as Dictionary, normalized):
		_dirty = true
		_last_error = ERR_FILE_CORRUPT
		return false
	if FileAccess.file_exists(_path) and _read_store_visits(_path) != null:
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

	var had_changes: bool = not _same_visits(_visited, normalized)
	_visited = normalized
	_dirty = false
	_last_error = OK
	if had_changes:
		changed.emit()
	return true


func has_visited(guest_key: String) -> bool:
	return _visited.has(guest_key.strip_edges())


func get_visit_count(guest_key: String) -> int:
	var key: String = guest_key.strip_edges()
	if not _visited.has(key):
		return 0
	return int((_visited[key] as Dictionary).get("visit_count", 0))


func get_visited_keys() -> Array[String]:
	var keys: Array[String] = []
	for key_var: Variant in _visited.keys():
		keys.append(str(key_var))
	keys.sort()
	return keys


func get_record(guest_key: String) -> Dictionary:
	var key: String = guest_key.strip_edges()
	if not _visited.has(key):
		return {}
	return (_visited[key] as Dictionary).duplicate(true)


func record_visit(guest_key: String, display_name: String) -> bool:
	var key: String = guest_key.strip_edges()
	if key == "":
		_last_error = ERR_INVALID_DATA
		return false
	var now_ts: int = int(Time.get_unix_time_from_system())
	var disp: String = display_name.strip_edges()
	if _visited.has(key):
		var rec: Dictionary = (_visited[key] as Dictionary).duplicate(true)
		rec["visit_count"] = int(rec.get("visit_count", 0)) + 1
		if int(rec.get("first_visited_unix", 0)) <= 0:
			rec["first_visited_unix"] = now_ts
		if disp != "":
			rec["display_name"] = disp
		_visited[key] = rec
	else:
		_visited[key] = {
			"first_visited_unix": now_ts,
			"visit_count": 1,
			"display_name": disp if disp != "" else key,
		}
	_dirty = true
	return save_store()


func is_dirty() -> bool:
	return _dirty


func get_last_error() -> Error:
	return _last_error


func _read_store_visits(path: String) -> Variant:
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
	var version_raw: Variant = root.get("version", null)
	if typeof(version_raw) not in [TYPE_INT, TYPE_FLOAT] or int(version_raw) != STORE_VERSION:
		return null
	var raw_visits: Variant = root.get("visited_guests", null)
	if not (raw_visits is Dictionary):
		return null
	var out: Dictionary = {}
	for key_var: Variant in (raw_visits as Dictionary).keys():
		var key: String = str(key_var).strip_edges()
		if key == "" or not ((raw_visits as Dictionary)[key_var] is Dictionary):
			return null
		var rec: Dictionary = (raw_visits as Dictionary)[key_var] as Dictionary
		var first_raw: Variant = rec.get("first_visited_unix", null)
		var count_raw: Variant = rec.get("visit_count", null)
		var disp_raw: Variant = rec.get("display_name", null)
		if typeof(first_raw) not in [TYPE_INT, TYPE_FLOAT] or typeof(count_raw) not in [TYPE_INT, TYPE_FLOAT]:
			return null
		if int(first_raw) < 0 or int(count_raw) < 1:
			return null
		if not (disp_raw is String) and not (disp_raw is StringName):
			return null
		out[key] = {
			"first_visited_unix": int(first_raw),
			"visit_count": int(count_raw),
			"display_name": str(disp_raw),
		}
	return out


func _same_visits(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key_var: Variant in a.keys():
		var k: String = str(key_var)
		if not b.has(k):
			return false
		var ra: Dictionary = a[key_var] as Dictionary
		var rb: Dictionary = b[k] as Dictionary
		if int(ra.get("first_visited_unix", -1)) != int(rb.get("first_visited_unix", -2)):
			return false
		if int(ra.get("visit_count", -1)) != int(rb.get("visit_count", -2)):
			return false
		if str(ra.get("display_name", "")) != str(rb.get("display_name", "")):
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
