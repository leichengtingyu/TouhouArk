extends Node
## 第 10A 棒专项无头自检：
## 1. 全局浮世绘和纸 Theme 已加载，4 份子集字体均有效加载，4 级语义变体与 Tooltip 配置正确；
## 2. data/ 全部 JSON 展示字符串在正文字体（kai_medium）与标题字体（serif_bold）中 0 缺字；
## 3. 多档羁绊 2/4 铜描边、中间档银描边、满档与单档金描边、白昼休眠与未激活色值及分母/档位文案正确。

const THEME_PATH := "res://assets/ui/touhou_ark_theme.tres"
const FONT_PATHS := {
	"serif_bold": "res://assets/fonts/touhouark_serif_bold.otf",
	"serif_semibold": "res://assets/fonts/touhouark_serif_semibold.otf",
	"serif_regular": "res://assets/fonts/touhouark_serif_regular.otf",
	"kai_medium": "res://assets/fonts/touhouark_kai_medium.ttf",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_test_theme_and_fonts()
	_test_data_glyph_coverage()
	_test_synergy_denominator_and_tier_colors()
	print("[Baton10AThemeSynergySelfCheck] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else " | " + detail
		push_error("[FAIL] %s%s" % [label, suffix])


func _test_theme_and_fonts() -> void:
	var project_theme: Theme = ThemeDB.get_project_theme()
	_check("global project theme is loaded", project_theme != null)
	if project_theme == null:
		return
	_check("project theme path matches touhou_ark_theme.tres",
		project_theme.resource_path == THEME_PATH,
		"actual=%s" % project_theme.resource_path)
	for key: String in FONT_PATHS:
		var path: String = FONT_PATHS[key]
		var font: Font = load(path) as Font
		_check("subset font loads cleanly: %s" % key,
			font != null and font.has_char("东".unicode_at(0)) and font.has_char("A".unicode_at(0)),
			path)
	_check("default font is kai_medium @ 14px",
		project_theme.default_font != null
		and project_theme.default_font.resource_path == FONT_PATHS["kai_medium"]
		and project_theme.default_font_size == 14)
	_check("HeadingLabel variation = serif_bold @ 26px e6cf96",
		project_theme.get_font("font", "HeadingLabel").resource_path == FONT_PATHS["serif_bold"]
		and project_theme.get_font_size("font_size", "HeadingLabel") == 26
		and project_theme.get_color("font_color", "HeadingLabel").is_equal_approx(Color("e6cf96")))
	_check("SubheadingLabel variation = serif_semibold @ 16px d6c49c",
		project_theme.get_font("font", "SubheadingLabel").resource_path == FONT_PATHS["serif_semibold"]
		and project_theme.get_font_size("font_size", "SubheadingLabel") == 16
		and project_theme.get_color("font_color", "SubheadingLabel").is_equal_approx(Color("d6c49c")))
	_check("BodyLabel variation = kai_medium @ 14px e8dcc0",
		project_theme.get_font("font", "BodyLabel").resource_path == FONT_PATHS["kai_medium"]
		and project_theme.get_font_size("font_size", "BodyLabel") == 14
		and project_theme.get_color("font_color", "BodyLabel").is_equal_approx(Color("e8dcc0")))
	_check("InkBodyLabel variation = kai_medium @ 14px 202737",
		project_theme.get_font("font", "InkBodyLabel").resource_path == FONT_PATHS["kai_medium"]
		and project_theme.get_font_size("font_size", "InkBodyLabel") == 14
		and project_theme.get_color("font_color", "InkBodyLabel").is_equal_approx(Color("202737")))
	_check("CaptionLabel variation = serif_regular @ 12px 9aa7ba",
		project_theme.get_font("font", "CaptionLabel").resource_path == FONT_PATHS["serif_regular"]
		and project_theme.get_font_size("font_size", "CaptionLabel") == 12
		and project_theme.get_color("font_color", "CaptionLabel").is_equal_approx(Color("9aa7ba")))
	_check("TooltipPanel and TooltipLabel configured in global theme",
		project_theme.has_stylebox("panel", "TooltipPanel")
		and project_theme.get_font("font", "TooltipLabel").resource_path == FONT_PATHS["kai_medium"])


func _collect_json_strings(node: Variant, out_chars: Dictionary) -> void:
	if node is String:
		var text: String = node
		for i: int in text.length():
			var cp: int = text.unicode_at(i)
			if cp >= 0x20 and cp != 0x7F and cp != 0xFEFF:
				out_chars[cp] = true
	elif node is Dictionary:
		for key in (node as Dictionary):
			_collect_json_strings((node as Dictionary)[key], out_chars)
	elif node is Array:
		for item in (node as Array):
			_collect_json_strings(item, out_chars)


func _walk_json_files(dir_path: String, out_files: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_walk_json_files(full, out_files)
			elif entry.ends_with(".json"):
				out_files.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_data_glyph_coverage() -> void:
	var files: Array[String] = []
	_walk_json_files("res://data", files)
	_check("data/ contains json files to audit", files.size() > 0, "files=%d" % files.size())
	var chars: Dictionary = {}
	for path: String in files:
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
		_collect_json_strings(parsed, chars)
	_check("collected unique display characters from data/", chars.size() > 500, "chars=%d" % chars.size())

	var body_font: Font = load(FONT_PATHS["kai_medium"]) as Font
	var title_font: Font = load(FONT_PATHS["serif_bold"]) as Font
	var missing_body: Array[String] = []
	var missing_title: Array[String] = []
	for cp: int in chars:
		if not body_font.has_char(cp):
			missing_body.append("%s(U+%04X)" % [char(cp), cp])
		if not title_font.has_char(cp):
			missing_title.append("%s(U+%04X)" % [char(cp), cp])
	_check("data/ strings 0 missing glyphs in body font (touhouark_kai_medium.ttf)",
		missing_body.is_empty(),
		"missing=%d sample=%s" % [missing_body.size(), str(missing_body.slice(0, 10))])
	_check("data/ strings 0 missing glyphs in title font (touhouark_serif_bold.otf)",
		missing_title.is_empty(),
		"missing=%d sample=%s" % [missing_title.size(), str(missing_title.slice(0, 10))])


func _border_color(label: Label) -> Color:
	var sb: StyleBoxFlat = label.get_theme_stylebox("normal") as StyleBoxFlat
	return sb.border_color if sb != null else Color.TRANSPARENT


func _find_badge(badges: Array[Dictionary], id: String) -> Dictionary:
	for item: Dictionary in badges:
		if str(item.get("id", "")) == id:
			return item
	return {}


func _test_synergy_denominator_and_tier_colors() -> void:
	var registry: CrewCardRegistry = CrewCardRegistry.new()
	_check("crew registry loads", registry.load_from_file())
	var sys: SynergySystem = SynergySystem.new()
	_check("synergy cards load", sys.load_cards())
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops)

	var view: SynergyBadges = SynergyBadges.new()
	add_child(view)

	# 1) 多档羁绊（自机组 2/3/4）：2 人时显示 2/4、铜描边 b4714d / 字色 ffd9a8；单档（最初主角 2/2）金描边 d5a451 / 字色 ffdf96
	sys.rebuild(registry, [&"reimu", &"marisa"], flood, null, false)
	var playable_2 := _find_badge(sys.badges, "tag_playable_cast")
	_check("multi-tier badge exposes top=4, tier_index=0, tier_count=3",
		int(playable_2.get("top", 0)) == 4
		and int(playable_2.get("tier_index", -9)) == 0
		and int(playable_2.get("tier_count", 0)) == 3)
	view.refresh(sys.badges, 600.0)
	var lbl_playable_2: Label = view.get_node_or_null("SynergyBadge_tag_playable_cast") as Label
	_check("multi-tier 2/4 displays 2/4 with copper border and tier tooltip",
		lbl_playable_2 != null
		and lbl_playable_2.text == "自机组 2/4"
		and lbl_playable_2.tooltip_text.contains("第 1 / 3 档")
		and _border_color(lbl_playable_2).is_equal_approx(Color("b4714d"))
		and lbl_playable_2.get_theme_color("font_color").is_equal_approx(Color("ffd9a8")))

	var lbl_pair: Label = view.get_node_or_null("SynergyBadge_pair_reimari") as Label
	_check("single-tier 2/2 displays gold border and font color",
		lbl_pair != null
		and lbl_pair.text == "最初主角 2/2"
		and lbl_pair.tooltip_text.contains("第 1 / 1 档")
		and _border_color(lbl_pair).is_equal_approx(Color("d5a451"))
		and lbl_pair.get_theme_color("font_color").is_equal_approx(Color("ffdf96")))

	var lbl_dormant: Label = view.get_node_or_null("SynergyBadge_tag_scarlet_mist") as Label
	_check("day dormant night_only badge keeps 2/3 denominator and dormant colors",
		lbl_dormant != null
		and lbl_dormant.text == "东方红魔乡 2/3"
		and _border_color(lbl_dormant).is_equal_approx(Color("7d93a8"))
		and lbl_dormant.get_theme_color("font_color").is_equal_approx(Color("c4d0dc")))

	# 2) 多档中间档（3 人）：显示 3/4、银描边 b9c4cf / 字色 eef3f7
	sys.rebuild(registry, [&"reimu", &"marisa", &"sanae"], flood, null, false)
	var playable_3 := _find_badge(sys.badges, "tag_playable_cast")
	_check("multi-tier 3/4 exposes tier_index=1",
		int(playable_3.get("top", 0)) == 4 and int(playable_3.get("tier_index", -9)) == 1)
	view.refresh(sys.badges, 600.0)
	var lbl_playable_3: Label = view.get_node_or_null("SynergyBadge_tag_playable_cast") as Label
	_check("multi-tier 3/4 displays silver border and font color",
		lbl_playable_3 != null
		and lbl_playable_3.text == "自机组 3/4"
		and lbl_playable_3.tooltip_text.contains("第 2 / 3 档")
		and _border_color(lbl_playable_3).is_equal_approx(Color("b9c4cf"))
		and lbl_playable_3.get_theme_color("font_color").is_equal_approx(Color("eef3f7")))

	# 3) 多档满档（4 人）：显示 4/4、金描边 d5a451 / 字色 ffdf96
	sys.rebuild(registry, [&"reimu", &"marisa", &"sanae", &"reisen"], flood, null, false)
	var playable_4 := _find_badge(sys.badges, "tag_playable_cast")
	_check("multi-tier 4/4 exposes tier_index=2",
		int(playable_4.get("top", 0)) == 4 and int(playable_4.get("tier_index", -9)) == 2)
	view.refresh(sys.badges, 600.0)
	var lbl_playable_4: Label = view.get_node_or_null("SynergyBadge_tag_playable_cast") as Label
	_check("multi-tier 4/4 displays gold border and font color",
		lbl_playable_4 != null
		and lbl_playable_4.text == "自机组 4/4"
		and lbl_playable_4.tooltip_text.contains("第 3 / 3 档")
		and _border_color(lbl_playable_4).is_equal_approx(Color("d5a451"))
		and lbl_playable_4.get_theme_color("font_color").is_equal_approx(Color("ffdf96")))

	# 4) 未激活态：边框 536474 / 字色 b0bdc7
	sys.rebuild(registry, [&"reimu"], flood, null, false)
	var inactive_item := _find_badge(sys.badges, "tag_playable_cast")
	_check("inactive badge exposes tier_index=-1",
		int(inactive_item.get("tier_index", 99)) == -1 and int(inactive_item.get("top", 0)) == 4)
	var inactive_label: Label = view._badge(inactive_item)
	_check("inactive badge uses muted gray border 536474 and font b0bdc7",
		inactive_label.text == "自机组 1/4"
		and _border_color(inactive_label).is_equal_approx(Color("536474"))
		and inactive_label.get_theme_color("font_color").is_equal_approx(Color("b0bdc7")))
	inactive_label.free()

	sys.clear_effects()
	remove_child(view)
	view.free()
