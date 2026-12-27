extends Node

const Baseline = preload("res://tests/baseline_helper.gd")
const Save = preload("res://core/save_manager.gd")
const BAD_TOKENS := ["TODO", "FIXME", "DEBUG", "占位", "待补", "测试", "Baton", "v0.5", "placeholder", "WIP"]
var errors: Array[String] = []
var actual := {}
var ids := {}
var chars := {}
var parsed_chars := {}
var json_files: Array[String] = []
var need_tag := RegEx.new()


func _ready() -> void:
	var baseline := Baseline.manifest
	_check(baseline.frozen_files.size() == 10 and baseline.fonts.size() == 4, "baseline shape")
	for path: String in baseline.frozen_files:
		var file := "res://" + path
		_check(FileAccess.get_sha256(file) == baseline.frozen_files[path]
			and not FileAccess.get_file_as_bytes(file).has(13), "LF/hash " + file)
	need_tag.compile("\\[需[^\\]]*\\]")
	actual.need_hints = 0
	_walk("res://")
	for file: String in json_files:
		_json(file)
	_fonts()
	var crew_ids := Baseline.crew_ids()
	_check(crew_ids.size() == actual.crews, "crew ID baseline")
	for cid: String in crew_ids:
		_check(ids.has("crews/" + cid), "missing crew " + cid)
	var events := EventCardRegistry.new()
	_check(events.load_from_file() and events.get_last_load_errors().is_empty(), "event registry")
	_check(events.get_card_count() == actual.events_cards and events.get_loaded_files().size() == actual.events_files, "event load totals")
	var art := ConfigLoader.load_dict("res://data/art_manifest.json")
	for key: String in ["sprites", "event_illustrations", "guest_portraits"]:
		actual["manifest_" + key] = art[key].size()
	var keys: Array = art.event_illustrations.keys()
	keys.sort()
	_check(keys == events.get_all_referenced_illustration_keys(), "illustration reference set")
	var paths := {}
	for key: String in keys:
		var path: String = art.event_illustrations[key]
		_check(not paths.has(path) and FileAccess.file_exists(path) and FileAccess.file_exists(path + ".import"), path)
		paths[path] = true
	actual.save_schema_version = Save.SCHEMA_VERSION
	for key: String in baseline.counts:
		_check(actual.get(key, -1) == Baseline.count(key), "%s expected %d got %s" % [key, Baseline.count(key), actual.get(key)])
	_check(actual.size() == baseline.counts.size(), "unexpected count keys: " + str(actual.keys()))
	print("GLOBAL INTEGRITY ", actual, " failed=", errors.size())
	get_tree().quit(0 if errors.is_empty() else 1)


func _check(ok: bool, label: String) -> void:
	if not ok:
		errors.append(label)
		printerr("FAIL ", label)


func _bump(key: String) -> void:
	actual[key] = int(actual.get(key, 0)) + 1


func _record(group: String, id: String) -> void:
	var key := group + "/" + id
	_check(not id.is_empty() and not ids.has(key), "empty or duplicate " + key)
	ids[key] = true
	_bump(group)


func _text(s: String, into: Dictionary) -> void:
	for i: int in s.length():
		var cp := s.unicode_at(i)
		if cp >= 32 and cp != 127:
			into[cp] = true


func _values(value: Variant) -> void:
	if value is String:
		_text(value, parsed_chars)
	elif value is Dictionary:
		for child: Variant in value.values():
			_values(child)
	elif value is Array:
		for child: Variant in value:
			_values(child)


# Raw source audit in the headless checkout, including non-resource JSON.
func _walk(folder: String) -> void:
	for child: String in DirAccess.get_directories_at(folder):
		if not child.begins_with("."):
			_walk(folder.path_join(child))
	for name: String in DirAccess.get_files_at(folder):
		var file := folder.path_join(name)
		if name.ends_with(".json"):
			json_files.append(file)
		elif name.ends_with(".gd") and file.get_slice("/", 2) in ["core", "scenes", "entities"]:
			for literal: String in _extract_gd_literals(FileAccess.get_file_as_string(file)):
				_text(literal, chars)
				if file == "res://scenes/debug_panel.gd" and literal == "F1   测试面板":
					continue
				for token: String in BAD_TOKENS:
					if literal.contains(token):
						_check(false, token + " in " + file)


func _json(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var parsed := JSON.new()
	if parsed.parse(text) != OK:
		_check(false, "JSON " + path)
		return
	_text(text, chars)
	if not path.begins_with("res://data/"):
		return
	_values(parsed.data)
	for token: String in BAD_TOKENS:
		_check(not text.contains(token), token + " in " + path)
	var data: Variant = parsed.data
	if path.begins_with("res://data/crew/"):
		_record("crews", data.id)
	elif path.begins_with("res://data/crew_evolutions/"):
		for card: Dictionary in data.cards:
			_record("evolutions", card.card_id)
	elif path.begins_with("res://data/synergies/"):
		_record("synergies", data.id)
		_bump(data.match_type)
	elif path == "res://data/artworks/artwork_cards.json":
		for card: Dictionary in data.cards:
			_record("artworks", card.id)
			if not card.has("variant_of") and not card.get("is_hidden_completion_reward", false):
				_bump("base_artworks")
				_bump(card.category)
	elif path.begins_with("res://data/events/"):
		_check(text.trim_suffix("\n").count("\n") < 500, "line limit " + path)
		_bump("events_files")
		actual.need_hints += need_tag.search_all(text).size()
		var gallery := false
		for card: Dictionary in data.cards:
			_record("events_cards", card.id)
			_bump(card.pool)
			if card.pool == "gallery_visit":
				gallery = true
			else:
				_bump("non_gallery_cards")
		if not gallery:
			_bump("non_gallery_files")


func _fonts() -> void:
	_check(not json_files.is_empty() and parsed_chars.size() > 500, "data string coverage")
	chars.merge(parsed_chars)
	for path: String in Baseline.manifest.fonts:
		var file := "res://" + path
		var font := FontFile.new()
		_check(FileAccess.get_sha256(file) == Baseline.manifest.fonts[path].sha256, file + " hash")
		_check(font.load_dynamic_font(ProjectSettings.globalize_path(file)) == OK, file + " load")
		_check(font.get_supported_chars().length() == Baseline.cmap(file), file + " cmap")
		var missing: Array[String] = []
		for cp: int in chars:
			if not font.has_char(cp):
				missing.append("U+%04X" % cp)
		print(path, " missing=", missing)
		_check(missing.is_empty(), file + " glyphs")
		if path.ends_with("kai_medium.ttf") or path.ends_with("serif_bold.otf"):
			var imported := load(file) as Font
			for cp: int in parsed_chars:
				_check(imported.has_char(cp), "%s imported U+%04X" % [file, cp])


func _extract_gd_literals(src: String) -> Array[String]:
	var out: Array[String] = []
	var i: int = 0
	var n: int = src.length()
	while i < n:
		var ch: String = src[i]
		if ch == "#":
			while i < n and src[i] != "\n":
				i += 1
			continue
		if ch == "\"" or ch == "'":
			var quote: String = ch
			var triple: bool = (i + 2 < n and src[i + 1] == quote and src[i + 2] == quote)
			i += 3 if triple else 1
			var buf: String = ""
			while i < n:
				var c: String = src[i]
				if c == "\\" and i + 1 < n:
					var nxt: String = src[i + 1]
					if nxt == "n" or nxt == "t" or nxt == "r":
						buf += " "
					else:
						buf += nxt
					i += 2
					continue
				if triple and c == quote and i + 2 < n and src[i + 1] == quote and src[i + 2] == quote:
					i += 3
					break
				if not triple and c == quote:
					i += 1
					break
				buf += c
				i += 1
			out.append(buf)
			continue
		i += 1
	return out
