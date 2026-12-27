extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## v0.1.1-rc1 只读资源完整性 / 导出配置自检：
## 1. 扫描 data/*.json 与 core/entities/scenes *.gd 中全部 res:// 资源引用（设施/角色/名作/UI 贴图）；
## 2. 磁盘存在性 + 精确大小写比对 + 每张图片 .import 完整性与 source_file/path 校验；
## 3. export_presets.cfg 导出模式与 include_filter/exclude_filter 校验（动态 png/webp/json 稳定进 PCK）；
## 4. 区块卡/角色/名作贴图可加载覆盖率；PCK 目录扫描 .remap 归一化回归。

const OPTIONAL_FALLBACK_PATHS := {
	"res://assets/sprites/blocks/general/art_frame_2x1.png": "装饰画框缺图回退程序铭牌（manifest 保留键位供主题审计）",
	"res://assets/sprites/hull/thin_bulkhead_v.png": "预留独立水密门贴图，缺图回退程序绘制",
	"res://assets/sprites/blocks/general/art_frame_empty.png": "画框空态语义贴图预留键，缺图回退程序绘制",
	"res://assets/sprites/blocks/general/art_frame_border.png": "画框边框语义贴图预留键，缺图回退程序绘制",
}

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _actual_files: Dictionary = {}
var _actual_dirs: Dictionary = {}
var _actual_lower: Dictionary = {}


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		_fails.append(label)
		push_error("FAIL: " + label)


func _run() -> void:
	print("[asset-integrity] walking project files")
	_walk("res://", "")
	print("  actual files=%d dirs=%d" % [_actual_files.size(), _actual_dirs.size()])
	_test_export_preset()
	_test_referenced_paths()
	_test_image_imports()
	_test_content_art_coverage()
	_test_pck_scan_helpers()
	print("")
	print("V011 ASSET INTEGRITY RESULT: %d passed, %d failed" % [_passed, _failed])
	for f: String in _fails:
		print("  - " + f)
	get_tree().quit(0 if _failed == 0 else 1)


func _is_skipped_dir(dir_name: String) -> bool:
	return dir_name.begins_with(".") or dir_name in ["tests", "docs", "releases", "Microsoft"]


func _walk(res_dir: String, rel_prefix: String) -> void:
	var dir: DirAccess = DirAccess.open(res_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var rel: String = name if rel_prefix == "" else ("%s/%s" % [rel_prefix, name])
		if dir.current_is_dir():
			if not _is_skipped_dir(name):
				_actual_dirs[rel] = true
				_walk(res_dir.path_join(name), rel)
		else:
			_actual_files[rel] = true
			_actual_lower[rel.to_lower()] = rel
		name = dir.get_next()
	dir.list_dir_end()


func _test_export_preset() -> void:
	print("[asset-integrity] export_presets.cfg")
	var preset_text: String = _read_text("res://export_presets.cfg")
	_check(not preset_text.is_empty(), "export_presets.cfg readable")
	var export_all: bool = preset_text.contains('export_filter="all_resources"')
	_check(export_all, "export_filter is all_resources")
	var include_line: String = ""
	for line: String in preset_text.split("\n"):
		if line.strip_edges().begins_with("include_filter="):
			include_line = line
			break
	_check(include_line.contains("*.json"), "include_filter packs JSON cards: " + include_line)
	_check(include_line.contains("*.png"), "include_filter packs PNG assets: " + include_line)
	_check(include_line.contains("*.webp"), "include_filter packs WebP assets: " + include_line)
	var exclude_lines: Array[String] = []
	for line: String in preset_text.split("\n"):
		if line.strip_edges().begins_with("exclude_filter="):
			exclude_lines.append(line)
	var excludes_assets: bool = false
	for line: String in exclude_lines:
		if line.contains("assets/") or line.contains("*.png") or line.contains("*.webp") or line.contains("*.json"):
			excludes_assets = true
	_check(not excludes_assets, "exclude_filter never drops assets/json")


func _read_text(res_path: String) -> String:
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var text: String = f.get_as_text()
	f.close()
	return text


func _collect_files(dir_path: String, exts: Array[String], out_files: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if not name.begins_with("."):
			var full: String = dir_path.path_join(name)
			if dir.current_is_dir():
				_collect_files(full, exts, out_files)
			elif exts.has(name.get_extension().to_lower()):
				out_files.append(full)
		name = dir.get_next()
	dir.list_dir_end()


func _test_referenced_paths() -> void:
	print("[asset-integrity] referenced res:// paths (exact case)")
	var scan_files: Array[String] = []
	for dir_path: String in ["res://data", "res://core", "res://entities", "res://scenes"]:
		_collect_files(dir_path, ["json", "gd", "tscn", "tres"], scan_files)
	scan_files.sort()
	var rx := RegEx.new()
	rx.compile("res://[A-Za-z0-9_./%-]+")
	var checked_refs: Dictionary = {}
	var missing: Array[String] = []
	var case_mismatch: Array[String] = []
	var optional_missing: Array[String] = []
	var image_refs: Array[String] = []
	for file_path: String in scan_files:
		var text: String = _read_text(file_path)
		for m: RegExMatch in rx.search_all(text):
			var raw: String = m.get_string().rstrip(".,;:)")
			if raw.length() <= "res://".length():
				continue
			var rel: String = raw.trim_prefix("res://")
			if raw.ends_with("/"):
				rel = rel.trim_suffix("/")
			var ext: String = rel.get_extension().to_lower()
			var is_asset_dir: bool = rel in ["assets/sprites/blocks", "assets/sprites/crew", "assets/sprites/events", "assets/sprites/sea_props"]
			if ext == "" and not is_asset_dir:
				continue
			if ext != "" and not ["png", "webp", "jpg", "jpeg", "json", "otf", "ttf", "tres", "tscn"].has(ext):
				continue
			if checked_refs.has(raw):
				continue
			checked_refs[raw] = true
			if raw in OPTIONAL_FALLBACK_PATHS:
				if not _actual_files.has(rel) and not _actual_dirs.has(rel):
					optional_missing.append(raw)
				continue
			if _actual_files.has(rel) or _actual_dirs.has(rel):
				if ["png", "webp", "jpg", "jpeg"].has(ext):
					image_refs.append(raw)
				continue
			var lower_key: String = rel.to_lower()
			if _actual_lower.has(lower_key):
				case_mismatch.append("%s -> %s (ref in %s)" % [raw, "res://" + str(_actual_lower[lower_key]), file_path])
			else:
				missing.append("%s (ref in %s)" % [raw, file_path])
	_check(missing.is_empty(), "all non-optional res:// references exist on disk (%d missing) %s" % [missing.size(), str(missing.slice(0, 6))])
	_check(case_mismatch.is_empty(), "all res:// references match exact on-disk filename case (%d mismatch) %s" % [case_mismatch.size(), str(case_mismatch.slice(0, 6))])
	_check((checked_refs.size() > 150), "scanner covered a meaningful set of res:// references (%d)" % checked_refs.size())
	print("  refs=%d image_refs=%d optional_fallback=%d %s" % [checked_refs.size(), image_refs.size(), optional_missing.size(), str(optional_missing)])


func _test_image_imports() -> void:
	print("[asset-integrity] .import completeness for all image assets")
	var images: Array[String] = []
	_collect_under_rel("assets", ["png", "webp", "jpg", "jpeg"], images)
	images.sort()
	_check(images.size() > 450, "scanned image asset count=%d" % images.size())
	var missing_import: Array[String] = []
	var bad_import: Array[String] = []
	for res_path: String in images:
		var imp_path: String = res_path + ".import"
		var imp_rel: String = imp_path.trim_prefix("res://")
		if not _actual_files.has(imp_rel):
			missing_import.append(res_path)
			continue
		var imp_text: String = _read_text(imp_path)
		var rel: String = res_path.trim_prefix("res://")
		if not imp_text.contains('source_file="res://%s"' % rel) or not imp_text.contains('path="res://.godot/imported/') or not imp_text.contains('type="CompressedTexture2D"'):
			bad_import.append(res_path)
	_check(missing_import.is_empty(), "all image assets have sibling .import (%d missing) %s" % [missing_import.size(), str(missing_import.slice(0, 6))])
	_check(bad_import.is_empty(), "all .import files have valid source_file/path/type (%d bad) %s" % [bad_import.size(), str(bad_import.slice(0, 6))])
	print("  images=%d import_ok=%d" % [images.size(), images.size() - missing_import.size() - bad_import.size()])


func _collect_under_rel(rel_dir: String, exts: Array[String], out_files: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://" + rel_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if not name.begins_with("."):
			var rel: String = rel_dir.path_join(name)
			if dir.current_is_dir():
				_collect_under_rel(rel, exts, out_files)
			elif exts.has(name.get_extension().to_lower()):
				out_files.append("res://" + rel)
		name = dir.get_next()
	dir.list_dir_end()


func _test_content_art_coverage() -> void:
	print("[asset-integrity] content art coverage (facilities / 21 crew / 99 artworks)")
	var lib := CrewArtLibrary.new()
	var loaded: int = lib.load_from_manifest()
	_check(loaded >= 160 and lib.get_domain_entry_count() >= 10, "CrewArtLibrary manifest=%d domain=%d" % [loaded, lib.get_domain_entry_count()])
	# 1) 21 角色 5 姿势贴图全部可加载（idle/walk|run/work|hammer/panic/bail）。
	var crew_reg := CrewCardRegistry.new()
	_check(crew_reg.load_from_file() and crew_reg.get_card_count() == Baseline.count("crews"), "crew registry loads 35 cards")
	var missing_crew_art: Array[String] = []
	for card: Dictionary in crew_reg.get_all_cards():
		var art_key: String = str(card.get("art_key", card.get("id", "")))
		var tex: Texture2D = lib.get_texture(art_key + "_idle")
		if tex == null:
			missing_crew_art.append(art_key + "_idle")
		var alt_pairs: Dictionary = {"walk": "run", "work": "hammer", "panic": "slip"}
		for pose: String in ["walk", "work", "panic", "bail"]:
			if lib.get_texture(art_key + "_" + pose) == null:
				var alt: String = str(alt_pairs.get(pose, ""))
				if alt == "" or lib.get_texture(art_key + "_" + alt) == null:
					missing_crew_art.append(art_key + "_" + pose)
	_check(missing_crew_art.is_empty(), "all 21 crew action sprites loadable (%s)" % str(missing_crew_art.slice(0, 8)))
	# 2) 名作 99 张 webp 可加载；若只是文件存在也校验路径精确。
	var art_reg := ArtworkCardRegistry.new()
	_check(art_reg.load_from_file(), "artwork registry loads")
	var missing_art: Array[String] = []
	for art_id: StringName in art_reg.get_all_ids():
		var card: Dictionary = art_reg.get_card(art_id)
		var image_path: String = str(card.get("image", ""))
		if image_path == "" or not _actual_files.has(image_path.trim_prefix("res://")):
			missing_art.append(image_path)
	_check(missing_art.is_empty(), "all artwork images exist with exact case (%d missing)" % missing_art.size())
	# 3) 设施卡 art_key 全部可由清单/域级扫描解析（程序绘制回退的 art_frame 除外）。
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var raw_blocks: Dictionary = BlockCatalog.furniture_data()
	var extras: Array = (raw_blocks.get("milestone_blocks", []) as Array).duplicate(true)
	for extra: Variant in (m2_cfg.get("blocks_extra", []) as Array):
		if extra is Dictionary:
			extras.append((extra as Dictionary).duplicate(true))
	var catalog: Dictionary = BlockCatalog.load_all(
		ConfigLoader.BLOCKS_DATA_PATH, m2_cfg.get("blocks", {}) as Dictionary, extras
	)
	var missing_blocks: Array[String] = []
	var total_cards: int = 0
	for bid_var: Variant in catalog.keys():
		var def: BlockDefinition = catalog[bid_var] as BlockDefinition
		if def == null or def.art_key.strip_edges() == "":
			continue
		total_cards += 1
		if def.art_key == "art_frame_2x1":
			continue
		if lib.get_texture(def.art_key) == null:
			missing_blocks.append("%s -> %s" % [str(def.id), def.art_key])
	_check(total_cards >= 30, "facility catalog art cards scanned=%d" % total_cards)
	_check(missing_blocks.is_empty(), "all facility art_key textures resolve (%d missing) %s" % [missing_blocks.size(), str(missing_blocks.slice(0, 8))])
	# 4) general_furniture manifest keys except documented optional fallback.
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	var gen_slots: Dictionary = manifest.get("general_furniture", {}) as Dictionary
	for key: Variant in gen_slots.keys():
		var p: String = str(gen_slots[key])
		if p in OPTIONAL_FALLBACK_PATHS:
			continue
		_check(_actual_files.has(p.trim_prefix("res://")), "general_furniture texture exists: " + p)
	# 5) sea_props 动态池非空（PCK remap 兼容后仍需可加载）。
	var sea_props = preload("res://scenes/sea_props.gd").new()
	add_child(sea_props)
	sea_props.setup([{"spacing": 300.0, "speed": 0.0, "scale": 1.0, "opacity": 1.0}], func(_x: float, _band: int) -> float: return 0.0)
	_check(sea_props._pool.size() > 10, "sea props pool loads %d textures" % sea_props._pool.size())
	sea_props.queue_free()


func _test_pck_scan_helpers() -> void:
	print("[asset-integrity] PCK .remap normalization regression")
	_check(CrewArtLibrary._normalize_scan_entry("seawater_filter.png.remap") == "seawater_filter.png", "strip .remap suffix")
	_check(CrewArtLibrary._normalize_scan_entry("seawater_filter.png.import") == "seawater_filter.png", "strip .import suffix")
	_check(CrewArtLibrary._normalize_scan_entry("remilia_idle.webp.remap") == "remilia_idle.webp", "strip .remap on webp")
	# 域级扫描在编辑器/PCK 两种目录枚举实现下都应得到同样的关键设施贴图键。
	var lib := CrewArtLibrary.new()
	lib.load_from_manifest()
	for key: String in ["seawater_filter", "emergency_capacitor", "big_fat_fish_pot", "palanquin_anchor", "frost_freezer", "shrine_bell"]:
		_check(lib.has_entry(key) and lib.get_texture(key) != null, "domain scan exposes facility sprite: " + key)
	_check(not lib.get_duplicate_warnings().size() > 0, "domain scan has no duplicate key warnings: " + str(lib.get_duplicate_warnings()))
