extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 13 棒发布工程就绪无头自检（零全局 class_name）：
## 1. F1 测试面板 Release 门控（is_debug_panel_allowed 三分支纯函数校验）；
## 2. 封面页 Page.COVER 存在纯 ASCII `v0.2.0` 版本号角标，在 1280x720 与 768x640 下不遮挡左侧按钮，切入 Page.TITLE 后自动隐藏；
## 3. export_presets.cfg 存在且 include_filter 包含 *.json；
## 4. 全仓核心注册表完整度（21 船员 / 235 事件 / 27 羁绊 / 99 名作 / 97 基础图鉴）+ EventModal .pck .import/.remap 剥离 + 零运行时硬编码磁盘路径；
## 5. 0 SCRIPT ERROR / 0 ObjectDB or RID leaks。

const DebugPanelScript = preload("res://scenes/debug_panel.gd")
const EventModalScript = preload("res://scenes/event_modal.gd")
const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed: int = 0
var _failed: int = 0
var _tmp_save: String = OS.get_temp_dir().path_join("touhouark-baton13-save-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var _tmp_gallery: String = OS.get_temp_dir().path_join("touhouark-baton13-gallery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else " | " + detail
		print("FAIL ", label, suffix)


func _run() -> void:
	_test_debug_panel_gate()
	_test_export_presets()
	_test_core_registries_and_pck_helpers()
	_test_no_runtime_hardcoded_disk_paths()
	await _test_cover_version_badge()
	for p: String in [_tmp_save, _tmp_gallery, _tmp_gallery + ".bak", _tmp_gallery + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_debug_panel_gate() -> void:
	_check(not DebugPanelScript.is_debug_panel_allowed(false, PackedStringArray()),
		"release build without --dev disables F1 debug panel")
	_check(DebugPanelScript.is_debug_panel_allowed(false, PackedStringArray(["--dev"])),
		"release build with --dev enables F1 debug panel")
	_check(DebugPanelScript.is_debug_panel_allowed(true, PackedStringArray()),
		"debug build enables F1 debug panel")


func _test_export_presets() -> void:
	var cfg_path := "res://export_presets.cfg"
	_check(FileAccess.file_exists(cfg_path), "export_presets.cfg exists")
	if not FileAccess.file_exists(cfg_path):
		return
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(cfg_path)
	_check(err == OK, "export_presets.cfg parses cleanly", "err=%d" % err)
	if err != OK:
		return
	_check(str(cfg.get_value("preset.0", "name", "")) == "Windows Desktop",
		"preset.0 name is Windows Desktop")
	var inc: String = str(cfg.get_value("preset.0", "include_filter", ""))
	_check(inc.contains("*.json"), "export_presets.cfg include_filter includes *.json", inc)
	var arch: String = str(cfg.get_value("preset.0.options", "binary_format/architecture", ""))
	_check(arch == "x86_64", "export_presets.cfg targets x86_64", arch)
	var exp_path: String = str(cfg.get_value("preset.0", "export_path", ""))
	_check(not exp_path.contains(":\\") and not exp_path.contains(":/"),
		"export_presets.cfg has no hardcoded local export_path", exp_path)


func _test_core_registries_and_pck_helpers() -> void:
	var crew_reg := CrewCardRegistry.new()
	var crew_ok: bool = crew_reg.load_from_file()
	var crew_count: int = crew_reg.get_card_count()
	_check(crew_ok and crew_count == Baseline.count("crews"),
		"35 crew cards loaded", "count=%d" % crew_count)

	var events_res: Dictionary = CardLoader.load_card_entries("res://data/events")
	var event_cards: Array = events_res.get("cards", [])
	# 25d 授权同步：合入 25a/25b/25c 后 319 事件 / 133 名作（130 基础）。
	_check((events_res.get("errors", []) as Array).is_empty() and event_cards.size() == Baseline.count("events_cards"),
		"676 event cards loaded with 0 errors",
		"count=%d errors=%d" % [event_cards.size(), (events_res.get("errors", []) as Array).size()])

	var syn := SynergySystem.new()
	_check(syn.load_cards() and syn.cards.size() == Baseline.count("synergies"),
		"47 synergy cards loaded", "count=%d" % syn.cards.size())

	var art_reg := ArtworkCardRegistry.new()
	var art_ok: bool = art_reg.load_from_file()
	var total_art: int = art_reg.get_all_ids().size()
	var base_art: int = art_reg.get_base_cards().size()
	_check(art_ok and total_art == Baseline.count("artworks") and base_art == Baseline.count("base_artworks"),
		"133 artworks (130 base gallery entries) loaded", "total=%d base=%d" % [total_art, base_art])

	_check(EventModalScript._normalize_pck_entry_name("evt_demo.webp.import") == "evt_demo.webp",
		"EventModal strips .import suffix for .pck compatibility")
	_check(EventModalScript._normalize_pck_entry_name("evt_demo.png.remap") == "evt_demo.png",
		"EventModal strips .remap suffix for .pck compatibility")
	_check(EventModalScript._normalize_pck_entry_name("evt_demo.webp") == "evt_demo.webp",
		"EventModal keeps plain .webp name unchanged")


func _scan_dir_for_hardcoded_paths(dir_path: String, hits: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	var rx := RegEx.new()
	rx.compile("(?i)(?:[a-z]:\\\\|c:/users/)")
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_scan_dir_for_hardcoded_paths(full, hits)
			elif entry.ends_with(".gd"):
				var text: String = FileAccess.get_file_as_string(full)
				var lines: PackedStringArray = text.split("\n")
				for i: int in range(lines.size()):
					var line: String = lines[i].strip_edges()
					if line.begins_with("#"):
						continue
					if rx.search(line) != null:
						hits.append("%s:%d: %s" % [full, i + 1, line])
		entry = dir.get_next()
	dir.list_dir_end()


func _test_no_runtime_hardcoded_disk_paths() -> void:
	var hits := PackedStringArray()
	_scan_dir_for_hardcoded_paths("res://core", hits)
	_scan_dir_for_hardcoded_paths("res://scenes", hits)
	_check(hits.is_empty(), "zero runtime hardcoded local disk paths in core/ and scenes/", "; ".join(hits))


func _test_cover_version_badge() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := SANDBOX.instantiate()
	game.show_navigation = true
	game.formal_save_path = _tmp_save
	game.artwork_gallery_path = _tmp_gallery
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = game.session._navigation
	var ver_lbl := nav.find_child("CoverVersionLabel", true, false) as Label
	_check(ver_lbl != null and ver_lbl.text == "v0.2.0" and ver_lbl.visible and nav.is_cover(),
		"CoverVersionLabel displays v0.2.0 and is visible on Page.COVER")

	if ver_lbl != null:
		var ver_rect_1280: Rect2 = ver_lbl.get_global_rect()
		var actions_rect_1280: Rect2 = nav._actions.get_global_rect()
		var vp_1280: Rect2 = get_viewport().get_visible_rect()
		_check(vp_1280.encloses(ver_rect_1280) and not ver_rect_1280.intersects(actions_rect_1280),
			"1280x720 CoverVersionLabel inside viewport and clear of left buttons",
			"ver=%s actions=%s" % [str(ver_rect_1280), str(actions_rect_1280)])

		get_window().size = Vector2i(768, 640)
		await get_tree().process_frame
		await get_tree().process_frame
		var ver_rect_768: Rect2 = ver_lbl.get_global_rect()
		var actions_rect_768: Rect2 = nav._actions.get_global_rect()
		var vp_768: Rect2 = get_viewport().get_visible_rect()
		_check(vp_768.encloses(ver_rect_768) and not ver_rect_768.intersects(actions_rect_768),
			"768x640 CoverVersionLabel inside viewport and clear of left buttons",
			"ver=%s actions=%s" % [str(ver_rect_768), str(actions_rect_768)])

	nav.show_title()
	await get_tree().process_frame
	_check(ver_lbl != null and not ver_lbl.visible,
		"CoverVersionLabel hides automatically on Page.TITLE")

	game.free()
