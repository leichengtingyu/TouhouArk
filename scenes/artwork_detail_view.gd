class_name ArtworkDetailView
extends Control
## 5.1B 通用高清鉴赏组件：统一供奇观演出 / 装饰框面板 / 图鉴详情 / 全屏鉴赏复用。
## 展示：原图资源（绝不降采样）、中文标题、分类标签、题词、词条中文可读说明、默认折叠的原作与致敬。
## 全屏预览模式：等比完整适配、滚轮缩放 1.0x–4.0x、放大后左键拖动（边界钳位）、双击复位 1.0x。

signal origin_toggled(expanded: bool)

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const ORIGIN_COLLAPSED_TEXT: String = "[ 查看原作与致敬 ]"
const ORIGIN_EXPANDED_TEXT: String = "[ 收起原作与致敬 ]"
const EMPTY_TEXT: String = "暂无可鉴赏的名作"
const IMAGE_MISSING_TEXT: String = "原图暂缺"
const PREVIEW_HINT_TEXT: String = "滚轮缩放 1.0×–4.0× · 放大后左键拖动 · 双击复位 · Esc 返回"

const ZOOM_MIN: float = 1.0
const ZOOM_MAX: float = 4.0
const ZOOM_STEP: float = 1.1

const COLOR_POSITIVE: Color = Color(0.55, 0.95, 0.65)
const COLOR_NEGATIVE: Color = Color(0.98, 0.55, 0.50)
const COLOR_NEUTRAL: Color = Color(0.93, 0.95, 0.98)

const CATEGORY_LABELS: Dictionary = {
	"classical_art": "艺术名作",
	"film_tv": "影视漫画",
	"video_game": "电子游戏",
}

## target.stat_key → 中文可读词条名（全量 20 键零英文露出）。
const STAT_LABELS: Dictionary = {
	"flood.pump_efficiency": "抽水效率",
	"flood.power_trip_threshold_pct": "跳闸阈值",
	"flood.leak_inflow_rate": "漏水涌入速率",
	"flood.dawn_drain_ratio": "黎明排水比",
	"flood.crew.move_speed": "船员移动速度",
	"flood.crew.repair_speed": "船员修复速度",
	"flood.crew.bail_speed": "船员舀水速度",
	"flood.crew.reset_seconds": "船员复位时间",
	"flood.power_trip_delay_seconds": "跳闸延时缓冲",
	"flood.power_auto_reset_per_day": "每日自动复电",
	"flood.power_surge_trip_chance": "雷暴跳闸率",
	"flood.weather_thunderstorm_weight_mult": "雷暴天气权重",
	"flood.hull_damage_taken_mult": "船体耐久损耗",
	"flood.hull_daily_first_damage_mult": "每日首次船伤",
	"flood.hull_damage_evade_chance": "闪避船体损伤",
	"flood.hull_damage_evade_scrap_bonus": "闪避成功反捞",
	"flood.scrap_gain_mult": "废料获取",
	"flood.scrap_cost_mult": "建造废料消耗",
	"flood.scrap_daily_bonus": "日结算额外回收",
	"hazard.spawn_rate_mult": "危机生成速率",
	"hazard.spawn_rate_multiplier": "危机压力倍率",
	"hazard.max_concurrent_hazards": "同时危机上限",
	"hazard.breach_seconds": "破口持续时间",
	"hazard.repair_seconds": "危机修复时间",
	"captain.captain_scale_mult": "船长体型倍率",
}

## ADD 值为比率、需 ×100 显示为百分比的词条键（±X%）。
const STAT_PERCENT_RATIO_KEYS: Dictionary = {
	"flood.power_surge_trip_chance": true,
	"flood.hull_damage_evade_chance": true,
	"flood.dawn_drain_ratio": true,
}

const STAT_UNITS: Dictionary = {
	"flood.power_trip_threshold_pct": "%",
	"flood.power_trip_delay_seconds": "s",
	"flood.power_auto_reset_per_day": " 次",
	"flood.hull_damage_evade_scrap_bonus": " 废料",
	"flood.scrap_daily_bonus": " 废料",
	"flood.crew.reset_seconds": " 秒",
	"hazard.breach_seconds": " 秒",
	"hazard.repair_seconds": " 秒",
	"hazard.max_concurrent_hazards": " 处",
}

## 公开节点（弹窗奇观时间线直接驱动透明度和缩放）。
var image_frame: Control
var info_panel: VBoxContainer
var title_label: Label
var category_label: Label
var theme_progress_label: Label
var epigraph_label: Label
var modifier_box: VBoxContainer
var spatial_status_label: Label
var origin_button: Button
var origin_label: Label
var empty_label: Label

var _root_box: VBoxContainer
var _image_bg: ColorRect
var _image_rect: TextureRect
var _image_missing_label: Label

var _card: Dictionary = {}
var _texture: Texture2D = null
var _image_visible: bool = true
var _preview_mode: bool = false
var _passive: bool = false
var _origin_expanded: bool = false
var _origin_note_text: String = ""
var _modifier_lines: Array[Dictionary] = []
var _spatial_status_text: String = ""
var _theme_progress_text: String = ""

var _zoom: float = ZOOM_MIN
var _pan: Vector2 = Vector2.ZERO
var _max_pan: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_last_position: Vector2 = Vector2.ZERO


func _init() -> void:
	_build_ui()


func _build_ui() -> void:
	_root_box = VBoxContainer.new()
	_root_box.name = "RootBox"
	_root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_box.add_theme_constant_override("separation", 8)
	_root_box.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root_box)

	# —— 画心容器：裁剪 + 手动拟合/缩放/平移 ——
	image_frame = Control.new()
	image_frame.name = "ImageFrame"
	image_frame.clip_contents = true
	image_frame.mouse_filter = Control.MOUSE_FILTER_PASS
	image_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	image_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image_frame.custom_minimum_size = Vector2(320, 170)
	image_frame.resized.connect(_on_image_frame_resized)
	_root_box.add_child(image_frame)

	_image_bg = ColorRect.new()
	_image_bg.name = "ImageBackdrop"
	_image_bg.color = Color("080b11")
	_image_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image_frame.add_child(_image_bg)

	_image_rect = TextureRect.new()
	_image_rect.name = "ImageRect"
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_rect.position = Vector2.ZERO
	_image_rect.size = Vector2.ZERO
	image_frame.add_child(_image_rect)

	_image_missing_label = Label.new()
	_image_missing_label.name = "ImageMissingLabel"
	_image_missing_label.text = IMAGE_MISSING_TEXT
	_image_missing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_image_missing_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_image_missing_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image_missing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_missing_label.add_theme_color_override("font_color", Color(0.55, 0.60, 0.68))
	_image_missing_label.visible = false
	image_frame.add_child(_image_missing_label)

	# —— 文本信息区 ——
	info_panel = VBoxContainer.new()
	info_panel.name = "InfoPanel"
	info_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	info_panel.add_theme_constant_override("separation", 6)
	info_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_box.add_child(info_panel)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.theme_type_variation = &"HeadingLabel"
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(title_label)

	category_label = Label.new()
	category_label.name = "CategoryLabel"
	category_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	category_label.theme_type_variation = &"CaptionLabel"
	category_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(category_label)

	theme_progress_label = Label.new()
	theme_progress_label.name = "ThemeProgressLabel"
	theme_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	theme_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	theme_progress_label.theme_type_variation = &"CaptionLabel"
	theme_progress_label.add_theme_color_override("font_color", Color("d8c48f"))
	theme_progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_progress_label.visible = false
	info_panel.add_child(theme_progress_label)

	epigraph_label = Label.new()
	epigraph_label.name = "EpigraphLabel"
	epigraph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epigraph_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	epigraph_label.theme_type_variation = &"SubheadingLabel"
	epigraph_label.add_theme_color_override("font_color", Color("e8dcc0"))
	epigraph_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(epigraph_label)

	modifier_box = VBoxContainer.new()
	modifier_box.name = "ModifierBox"
	modifier_box.add_theme_constant_override("separation", 3)
	modifier_box.mouse_filter = Control.MOUSE_FILTER_PASS
	info_panel.add_child(modifier_box)

	spatial_status_label = Label.new()
	spatial_status_label.name = "SpatialStatusLabel"
	spatial_status_label.theme_type_variation = &"CaptionLabel"
	spatial_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spatial_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	spatial_status_label.add_theme_color_override("font_color", Color("e8d49b"))
	spatial_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spatial_status_label.visible = false
	info_panel.add_child(spatial_status_label)

	origin_button = Button.new()
	origin_button.name = "OriginButton"
	origin_button.text = ORIGIN_COLLAPSED_TEXT
	origin_button.focus_mode = Control.FOCUS_NONE
	origin_button.mouse_filter = Control.MOUSE_FILTER_STOP
	origin_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	origin_button.theme_type_variation = &"CaptionButton"
	origin_button.pressed.connect(_toggle_origin)
	info_panel.add_child(origin_button)

	origin_label = Label.new()
	origin_label.name = "OriginLabel"
	origin_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	origin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	origin_label.theme_type_variation = &"CaptionLabel"
	origin_label.add_theme_color_override("font_color", Color("c9bfa8"))
	origin_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	origin_label.visible = false
	origin_label.text = ""
	info_panel.add_child(origin_label)

	empty_label = Label.new()
	empty_label.name = "EmptyLabel"
	empty_label.text = EMPTY_TEXT
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	empty_label.add_theme_color_override("font_color", Color(0.55, 0.60, 0.68))
	empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty_label.visible = false
	_root_box.add_child(empty_label)

	_sync_card_visibility()


# ———————————————————————— 数据展示 ————————————————————————

static func category_display_name(category: String) -> String:
	return str(CATEGORY_LABELS.get(category, category))


## 原作与致敬折叠区文本：有结构化 origin_* 字段时按两行配对 + 简介展示；
## 旧测试假卡未填结构化字段时平滑回退仅显示 origin_note。
static func format_origin_text(card: Dictionary) -> String:
	var title: String = str(card.get("origin_title", "")).strip_edges()
	var creator: String = str(card.get("origin_creator", "")).strip_edges()
	var year: String = str(card.get("origin_year", "")).strip_edges()
	var country: String = str(card.get("origin_country", "")).strip_edges()
	var note: String = str(card.get("origin_note", "")).strip_edges()
	if title == "" and creator == "" and year == "" and country == "":
		return note
	var lines: PackedStringArray = PackedStringArray()
	if title != "" and creator != "":
		lines.append("原作：%s | 创作者：%s" % [title, creator])
	elif title != "":
		lines.append("原作：%s" % title)
	elif creator != "":
		lines.append("创作者：%s" % creator)
	if year != "" and country != "":
		lines.append("年代：%s | 国别：%s" % [year, country])
	elif year != "":
		lines.append("年代：%s" % year)
	elif country != "":
		lines.append("国别：%s" % country)
	if note != "":
		lines.append("简介：%s" % note)
	return "\n".join(lines)


## 刷新整张作品卡；每次切换作品都会强制把「原作与致敬」重置为折叠状态。
func show_card(card: Dictionary) -> void:
	_card = card.duplicate(true) if card != null else {}
	var has_card: bool = not _card.is_empty()
	var image_path: String = str(_card.get("image", ""))
	_texture = null
	if has_card and image_path != "" and ResourceLoader.exists(image_path):
		var res: Resource = load(image_path)
		if res is Texture2D:
			_texture = res as Texture2D
	_image_rect.texture = _texture

	title_label.text = str(_card.get("title", ""))
	category_label.text = category_display_name(str(_card.get("category", "")))
	epigraph_label.text = str(_card.get("epigraph", ""))
	_rebuild_modifiers(_card.get("modifiers", []) as Array if _card.get("modifiers", []) is Array else [])
	_spatial_status_text = ""
	if spatial_status_label != null:
		spatial_status_label.text = ""
	_theme_progress_text = ""
	if theme_progress_label != null:
		theme_progress_label.text = ""

	_origin_note_text = format_origin_text(_card)
	_origin_expanded = false
	_sync_origin_ui()

	_reset_view_zoom()
	_sync_card_visibility()
	_apply_image_transform.call_deferred()


## 清空为无作品状态。
func clear_card() -> void:
	show_card({})


func set_image_visible(value: bool) -> void:
	_image_visible = value
	_sync_card_visibility()
	_apply_image_transform.call_deferred()


## 全屏高清预览模式开关：开启后隐藏文字区，画心等比完整适配屏幕并启用缩放/拖动。
func set_preview_mode(enabled: bool) -> void:
	_preview_mode = enabled
	if enabled:
		mouse_filter = Control.MOUSE_FILTER_STOP
		image_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		image_frame.custom_minimum_size = Vector2.ZERO
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE if _passive else Control.MOUSE_FILTER_PASS
		image_frame.custom_minimum_size = Vector2(320, 170)
	_dragging = false
	_reset_view_zoom()
	_sync_card_visibility()
	_apply_image_transform.call_deferred()


## 奇观演出等被动展示场景：除 [查看原作与致敬] 按钮外，整块区域对鼠标透明（点击落到幕布上即跳过）。
func set_passive(passive: bool) -> void:
	_passive = passive
	var f: int = Control.MOUSE_FILTER_IGNORE if passive else Control.MOUSE_FILTER_PASS
	if _preview_mode:
		mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		mouse_filter = f
	_root_box.mouse_filter = f
	image_frame.mouse_filter = f
	info_panel.mouse_filter = f
	modifier_box.mouse_filter = f
	if spatial_status_label != null:
		spatial_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	origin_button.mouse_filter = Control.MOUSE_FILTER_STOP
	origin_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sync_card_visibility() -> void:
	var has_card: bool = not _card.is_empty()
	var show_image: bool = has_card and _image_visible
	image_frame.visible = show_image
	_image_missing_label.visible = show_image and _texture == null
	info_panel.visible = has_card and not _preview_mode
	empty_label.visible = not has_card
	_sync_spatial_status_visibility()
	_sync_theme_progress_visibility()


func _sync_theme_progress_visibility() -> void:
	if theme_progress_label != null:
		theme_progress_label.visible = _theme_progress_text != "" and not _preview_mode and not _card.is_empty()


func set_theme_progress_text(text: String) -> void:
	_theme_progress_text = text.strip_edges()
	if theme_progress_label != null:
		theme_progress_label.text = _theme_progress_text
	_sync_theme_progress_visibility()


func get_theme_progress_text() -> String:
	return _theme_progress_text


func get_theme_progress_label() -> Label:
	return theme_progress_label


func _sync_spatial_status_visibility() -> void:
	if spatial_status_label != null:
		spatial_status_label.visible = _spatial_status_text != "" and not _preview_mode


## 独立展厅状态区：绝不改动 modifier_lines 条数、顺序或描述；可见性独立于是否已挂载作品。
func set_spatial_status(text: String) -> void:
	_spatial_status_text = text
	if spatial_status_label != null:
		spatial_status_label.text = text
	if _spatial_status_text != "" and not _preview_mode and info_panel != null:
		info_panel.visible = true
	_sync_spatial_status_visibility()


func get_spatial_status_label() -> Label:
	return spatial_status_label


func get_spatial_status_text() -> String:
	return _spatial_status_text


func _rebuild_modifiers(modifiers: Array) -> void:
	_modifier_lines.clear()
	for child: Node in modifier_box.get_children():
		modifier_box.remove_child(child)
		child.queue_free()
	for raw: Variant in modifiers:
		if not (raw is Dictionary):
			continue
		var line: Dictionary = describe_modifier(raw as Dictionary)
		_modifier_lines.append(line)
		var rich_label := UkiyoRichLabel.new()
		rich_label.set_text_variation(&"SubheadingLabel")
		var line_color: Color = line.get("color", COLOR_NEUTRAL) as Color
		if str(line.get("special_text", "")) != "":
			rich_label.set_semantic_text(str(line.get("text", "")), &"dark")
		else:
			rich_label.text = UkiyoRichLabel.format_modifier_polarity_bbcode(
				str(line.get("label", "")), str(line.get("delta_text", "")), line_color)
		rich_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rich_label.add_theme_color_override("default_color", line_color)
		modifier_box.add_child(rich_label)


## 词条中文可读说明：正确翻译 MULT / ADD / OVERRIDE 增量，并按增量正负着色。
static func describe_modifier(mod: Dictionary) -> Dictionary:
	var target: String = str(mod.get("target", ""))
	var raw_stat: String = str(mod.get("stat_key", ""))
	var stat_key: String = "%s.%s" % [target, raw_stat]
	var label: String = str(STAT_LABELS.get(stat_key, stat_key))
	var op: String = str(mod.get("op", "")).to_upper()
	var value: float = float(mod.get("value", 0.0))
	var unit: String = str(STAT_UNITS.get(stat_key, ""))
	var delta_text: String = ""
	var color: Color = COLOR_NEUTRAL
	var signed_value: float = 0.0
	var special_text: String = ""
	if op == "OVERRIDE" and stat_key == "flood.hull_daily_first_damage_mult":
		# 每日首次船伤保护：0.5 → 减半 / 0.0 → 免损，其余值显示为损伤百分比。
		if is_equal_approx(value, 0.5):
			delta_text = "减半"
			special_text = "每日首次船伤减半"
		elif value <= 0.0:
			delta_text = "免损"
			special_text = "每日首次船伤免损"
		else:
			delta_text = "×%s" % _format_percent(value)
		color = COLOR_POSITIVE if value < 1.0 else COLOR_NEUTRAL
	else:
		match op:
			"MULT":
				signed_value = value
				delta_text = "%s%s" % [_sign_prefix(value), _format_percent(absf(value))]
			"ADD":
				signed_value = value
				if STAT_PERCENT_RATIO_KEYS.has(stat_key):
					delta_text = "%s%s" % [_sign_prefix(value), _format_percent(absf(value))]
				else:
					delta_text = "%s%s%s" % [_sign_prefix(value), _format_number(absf(value)), unit]
			"OVERRIDE":
				delta_text = "→ %s%s" % [_format_number(value), unit]
			_:
				delta_text = _format_number(value)
		if op != "OVERRIDE":
			var inverted: bool = INVERSE_POLARITY_KEYS.has(stat_key)
			if signed_value > 0.0:
				color = COLOR_NEGATIVE if inverted else COLOR_POSITIVE
			elif signed_value < 0.0:
				color = COLOR_POSITIVE if inverted else COLOR_NEGATIVE
	var text: String = special_text if special_text != "" else "%s %s" % [label, delta_text]
	return {
		"text": text,
		"color": color,
		"delta": signed_value,
		"stat_key": stat_key,
		"label": label,
		"delta_text": delta_text,
		"op": op,
		"special_text": special_text,
	}


## 逆极性词条（值越低越好）：负向增量为正面增益绿，正向增量为减益红。
## 不含跳闸阈值/跳闸延时/泵效/修速/闪避/废料获取等正向指标。
const INVERSE_POLARITY_KEYS: Dictionary = {
	"flood.hull_damage_taken_mult": true,
	"flood.leak_inflow_rate": true,
	"flood.crew.reset_seconds": true,
	"flood.power_surge_trip_chance": true,
	"flood.scrap_cost_mult": true,
	"hazard.spawn_rate_mult": true,
	"hazard.spawn_rate_multiplier": true,
	"hazard.max_concurrent_hazards": true,
	"hazard.repair_seconds": true,
	"hazard.breach_seconds": true,
	"flood.hull_daily_first_damage_mult": true,
}


## 兼容单条词条中文可读文本（无符号/不带颜色）。
static func describe_modifier_text(mod: Dictionary) -> String:
	return str(describe_modifier(mod).get("text", ""))


static func _sign_prefix(value: float) -> String:
	if value > 1e-9:
		return "+"
	if value < -1e-9:
		return "-"
	return ""


static func _format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d" % int(roundf(value))
	return ("%.2f" % value).rstrip("0").rstrip(".")


static func _format_percent(ratio: float) -> String:
	var pct: float = ratio * 100.0
	if is_equal_approx(pct, roundf(pct)):
		return "%d%%" % int(roundf(pct))
	return ("%.2f" % pct).rstrip("0").rstrip(".") + "%"


# ———————————————————————— 原作与致敬折叠 ————————————————————————

func _toggle_origin() -> void:
	set_origin_expanded(not _origin_expanded)


func set_origin_expanded(expanded: bool) -> void:
	_origin_expanded = expanded
	_sync_origin_ui()
	origin_toggled.emit(_origin_expanded)


## 强制折叠（关闭重开 / 切换作品时调用）。
func reset_origin_collapsed() -> void:
	_origin_expanded = false
	_sync_origin_ui()


func _sync_origin_ui() -> void:
	origin_button.text = ORIGIN_EXPANDED_TEXT if _origin_expanded else ORIGIN_COLLAPSED_TEXT
	origin_label.visible = _origin_expanded
	origin_label.text = _origin_note_text if _origin_expanded else ""


func is_origin_expanded() -> bool:
	return _origin_expanded


func get_origin_button_text() -> String:
	return origin_button.text


func get_origin_note_text() -> String:
	return _origin_note_text


func get_visible_origin_text() -> String:
	return origin_label.text if origin_label.visible else ""


# ———————————————————————— 全屏预览：缩放 / 拖动 / 复位 ————————————————————————

func is_preview_mode() -> bool:
	return _preview_mode


func get_zoom_level() -> float:
	return _zoom


func get_pan_offset() -> Vector2:
	return _pan


func get_max_pan_offset() -> Vector2:
	return _max_pan


func get_image_frame_size() -> Vector2:
	return image_frame.size


## 当前画心矩形（image_frame 局部坐标）。
func get_drawn_image_rect() -> Rect2:
	return Rect2(_image_rect.position, _image_rect.size)


## 1.0x 时的等比完整适配矩形（image_frame 局部坐标）。
func get_fitted_image_rect() -> Rect2:
	if _texture == null:
		return Rect2()
	var frame_size: Vector2 = image_frame.size
	var tex_size: Vector2 = _texture.get_size()
	if frame_size.x <= 0.0 or frame_size.y <= 0.0 or tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Rect2()
	var base_scale: float = minf(frame_size.x / tex_size.x, frame_size.y / tex_size.y)
	var fitted: Vector2 = tex_size * base_scale
	return Rect2((frame_size - fitted) * 0.5, fitted)


func _reset_view_zoom() -> void:
	_zoom = ZOOM_MIN
	_pan = Vector2.ZERO
	_dragging = false


func reset_zoom() -> void:
	_reset_view_zoom()
	_apply_image_transform()


func set_zoom_level(value: float) -> void:
	var new_zoom: float = clampf(value, ZOOM_MIN, ZOOM_MAX)
	_zoom = new_zoom
	if _zoom <= ZOOM_MIN + 0.0001:
		_zoom = ZOOM_MIN
		_pan = Vector2.ZERO
	_apply_image_transform()


func zoom_by(factor: float, anchor_frame_local: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var new_zoom: float = clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(new_zoom, _zoom):
		return
	var anchor: Vector2 = anchor_frame_local
	if anchor.x < 0.0 or anchor.y < 0.0:
		anchor = image_frame.size * 0.5
	var center: Vector2 = image_frame.size * 0.5
	var rel: Vector2 = anchor - center - _pan
	var ratio: float = new_zoom / _zoom
	_pan = anchor - center - rel * ratio
	_zoom = new_zoom
	if _zoom <= ZOOM_MIN + 0.0001:
		_zoom = ZOOM_MIN
		_pan = Vector2.ZERO
	_apply_image_transform()


func pan_by(delta: Vector2) -> void:
	if _zoom <= ZOOM_MIN + 0.0001:
		_pan = Vector2.ZERO
		_apply_image_transform()
		return
	_pan += delta
	_apply_image_transform()


func _apply_image_transform() -> void:
	if _image_rect == null or image_frame == null:
		return
	if _texture == null:
		_image_rect.size = Vector2.ZERO
		_max_pan = Vector2.ZERO
		_pan = Vector2.ZERO
		return
	var frame_size: Vector2 = image_frame.size
	var tex_size: Vector2 = _texture.get_size()
	if frame_size.x <= 0.0 or frame_size.y <= 0.0 or tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	var base_scale: float = minf(frame_size.x / tex_size.x, frame_size.y / tex_size.y)
	var fitted: Vector2 = tex_size * base_scale
	var drawn: Vector2 = fitted * _zoom
	var center: Vector2 = frame_size * 0.5
	_max_pan = Vector2(maxf(0.0, (drawn.x - frame_size.x) * 0.5),
		maxf(0.0, (drawn.y - frame_size.y) * 0.5))
	if _zoom <= ZOOM_MIN + 0.0001:
		_pan = Vector2.ZERO
	else:
		_pan = _pan.clamp(-_max_pan, _max_pan)
	_image_rect.size = drawn
	_image_rect.position = center - drawn * 0.5 + _pan


func _on_image_frame_resized() -> void:
	# 图片缩放围绕画心中心；布局变化时同步钳位平移并重绘。
	image_frame.pivot_offset = image_frame.size * 0.5
	_apply_image_transform()


func _to_frame_local(detail_point: Vector2) -> Vector2:
	if is_inside_tree() and image_frame.is_inside_tree():
		return image_frame.get_global_transform().affine_inverse() * (get_global_transform() * detail_point)
	return detail_point - image_frame.position


func _gui_input(event: InputEvent) -> void:
	if not _preview_mode:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			if mb.pressed:
				zoom_by(ZOOM_STEP, _to_frame_local(mb.position))
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				zoom_by(1.0 / ZOOM_STEP, _to_frame_local(mb.position))
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.double_click:
				reset_zoom()
				_dragging = false
			elif mb.pressed:
				if _zoom > ZOOM_MIN + 0.0001:
					_dragging = true
					_drag_last_position = mb.position
			else:
				_dragging = false
			accept_event()
			return
	elif event is InputEventMouseMotion:
		if _dragging:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var delta: Vector2 = mm.position - _drag_last_position
			_drag_last_position = mm.position
			pan_by(delta)
			accept_event()
		return


# ———————————————————————— 查询接口（测试 / 弹窗） ————————————————————————

func get_card() -> Dictionary:
	return _card.duplicate(true)


func get_texture() -> Texture2D:
	return _texture


func get_displayed_image_path() -> String:
	return str(_card.get("image", ""))


func get_title_text() -> String:
	return title_label.text


func get_category_text() -> String:
	return category_label.text


func get_epigraph_text() -> String:
	return epigraph_label.text


func get_modifier_lines() -> Array[Dictionary]:
	return _modifier_lines.duplicate(true)


func get_modifier_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for line: Dictionary in _modifier_lines:
		parts.append(str(line.get("text", "")))
	return " / ".join(parts)