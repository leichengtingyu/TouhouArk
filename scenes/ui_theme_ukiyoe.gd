class_name UkiyoTheme
extends RefCounted
## 第 24.8 / 24.8b 棒：浮世绘 UI 统一主题工具（深木色九宫格 / 薄条杉木栏 / 宣纸卷轴九宫格 / 木牌与朱砂按钮 / 自适应印章键帽 / 资源图标 / 四字重字体层级）。
##
## 所有 StyleBoxTexture、Texture2D 与 Font 走静态缓存复用，避免每帧重建资源；
## 键帽徽章自动向宿主 Button 注入对应侧 content_margin 避让，确保键帽区与文字区零重叠。

const PACK_DIR: String = "res://assets/UI_Pack"
const TEX_PATHS: Dictionary = {
	"cedar": "res://assets/UI_Pack/ui_panel_cedar_hud.png",
	"washi": "res://assets/UI_Pack/ui_panel_washi_modal.png",
	"wood_normal": "res://assets/UI_Pack/ui_btn_wood_normal.png",
	"wood_hover": "res://assets/UI_Pack/ui_btn_wood_hover.png",
	"cinnabar": "res://assets/UI_Pack/ui_btn_cinnabar_primary.png",
	"keycap": "res://assets/UI_Pack/ui_keycap_stamp.png",
	"scrap": "res://assets/UI_Pack/ui_icon_scrap.png",
	"spirit_jade": "res://assets/UI_Pack/ui_icon_spirit_jade.png",
	"hull_ap": "res://assets/UI_Pack/ui_icon_hull_ap.png",
	"day_ap": "res://assets/UI_Pack/ui_icon_day_ap.png",
}

const FONT_BOLD_PATH: String = "res://assets/fonts/touhouark_serif_bold.otf"
const FONT_SEMIBOLD_PATH: String = "res://assets/fonts/touhouark_serif_semibold.otf"
const FONT_REGULAR_PATH: String = "res://assets/fonts/touhouark_serif_regular.otf"
const FONT_KAI_PATH: String = "res://assets/fonts/touhouark_kai_medium.ttf"

## 实测边缘安全九宫格边距：深木铜角框约 36px，取 40；宣纸浪纹角花约 42px，取 44。
const CEDAR_SAFE_MARGIN: float = 40.0
const WASHI_SAFE_MARGIN: float = 44.0
## 薄条杉木底板：裁取 512×512 贴图中央纯木纹暗底区域，彻底避开上下铜角碰撞挤出的黑缝。
const CEDAR_BAR_REGION: Rect2 = Rect2(56.0, 56.0, 400.0, 400.0)

## 深杉木 / 木牌 / 朱砂底协调暖色板（配 2px 深焦墨描边 + 轻阴影）。
const PAPER_TEXT: Color = Color("FFF6E2")
const GOLD_TEXT: Color = Color("F5C96B")
const CREAM_HOVER: Color = Color("FFF8E7")
const MUTED_SAND: Color = Color("DECBA8")
const WARN_CLAY: Color = Color("E89B8B")
const GOOD_SAGE: Color = Color("B9DFB0")
const BRASS_BORDER: Color = Color("9E7D4A")
const BRASS_HIGHLIGHT: Color = Color("D8B46C")

## 浅宣纸弹窗印刷色板（关闭粗重深描边）。
const INK_DARK: Color = Color("1F1510")
const INK_MID: Color = Color("35261D")
const CINNABAR_ACCENT: Color = Color("A32B22")

const OUTLINE_INK: Color = Color(0.102, 0.059, 0.039, 0.96) # #1A0F0A
const SHADOW_INK: Color = Color(0.06, 0.03, 0.02, 0.65)
const PAPER_BG_COLOR: Color = Color(0.97, 0.95, 0.88, 0.98)
const CEDAR_BG_COLOR: Color = Color(0.18, 0.14, 0.11, 0.98)

static var _textures: Dictionary = {}
static var _styleboxes: Dictionary = {}
static var _fonts: Dictionary = {}


static func _get_font(path: String) -> Font:
	if _fonts.has(path):
		return _fonts[path] as Font
	if not ResourceLoader.exists(path):
		return null
	var f: Font = load(path) as Font
	if f != null:
		_fonts[path] = f
	return f


static func get_font_bold() -> Font:
	return _get_font(FONT_BOLD_PATH)


static func get_font_semibold() -> Font:
	return _get_font(FONT_SEMIBOLD_PATH)


static func get_font_regular() -> Font:
	return _get_font(FONT_REGULAR_PATH)


static func get_font_kai() -> Font:
	return _get_font(FONT_KAI_PATH)


static func get_texture(key: String) -> Texture2D:
	var path: String = resolve_texture_path(key)
	if path == "":
		return null
	if _textures.has(path):
		return _textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_textures[path] = tex
	return tex


static func resolve_texture_path(key: String) -> String:
	var clean: String = key.strip_edges()
	if TEX_PATHS.has(clean):
		return str(TEX_PATHS[clean])
	if clean.begins_with("res://"):
		return clean
	if clean.begins_with("ui_icon_"):
		return resolve_texture_path(clean.trim_prefix("ui_icon_").get_basename())
	if clean.begins_with("ui_") and clean.ends_with(".png"):
		return PACK_DIR.path_join(clean)
	return ""


static func make_cedar_panel_style(
	margin_px: float = CEDAR_SAFE_MARGIN,
	content_margin: Vector4 = Vector4(10.0, 6.0, 10.0, 6.0)
) -> StyleBoxTexture:
	var key: String = "cedar|%.2f|%s" % [margin_px, str(content_margin)]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("cedar")
	sb.texture_margin_left = margin_px
	sb.texture_margin_right = margin_px
	sb.texture_margin_top = margin_px
	sb.texture_margin_bottom = margin_px
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = content_margin.x
	sb.content_margin_top = content_margin.y
	sb.content_margin_right = content_margin.z
	sb.content_margin_bottom = content_margin.w
	_styleboxes[key] = sb
	return sb


## 薄条杉木底板（顶栏 / 白昼行动条 / 底部编制胶囊等扁平容器专用）。
## 使用 ui_panel_cedar_hud.png 的中央暗木纹 region_rect，保持 is_cedar_stylebox()==true，
## 彻底消除原图 40px 上下铜角在 56–70px 扁条内相撞挤出的黑缝。
static func make_cedar_bar_style(
	content_margin: Vector4 = Vector4(12.0, 6.0, 12.0, 6.0),
	modulate_col: Color = Color(0.92, 0.88, 0.82, 0.97)
) -> StyleBoxTexture:
	var key: String = "cedar_bar|%s|%.3f,%.3f,%.3f,%.3f" % [
		str(content_margin), modulate_col.r, modulate_col.g, modulate_col.b, modulate_col.a
	]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("cedar")
	sb.region_rect = CEDAR_BAR_REGION
	sb.texture_margin_left = 24.0
	sb.texture_margin_right = 24.0
	sb.texture_margin_top = 24.0
	sb.texture_margin_bottom = 24.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.modulate_color = modulate_col
	sb.content_margin_left = content_margin.x
	sb.content_margin_top = content_margin.y
	sb.content_margin_right = content_margin.z
	sb.content_margin_bottom = content_margin.w
	_styleboxes[key] = sb
	return sb


static func make_washi_panel_style(
	margin_px: float = WASHI_SAFE_MARGIN,
	content_margin: Vector4 = Vector4(18.0, 14.0, 18.0, 14.0)
) -> StyleBoxTexture:
	var key: String = "washi|%.2f|%s" % [margin_px, str(content_margin)]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("washi")
	sb.texture_margin_left = margin_px
	sb.texture_margin_right = margin_px
	sb.texture_margin_top = margin_px
	sb.texture_margin_bottom = margin_px
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = content_margin.x
	sb.content_margin_top = content_margin.y
	sb.content_margin_right = content_margin.z
	sb.content_margin_bottom = content_margin.w
	_styleboxes[key] = sb
	return sb


static func apply_cedar_panel(
	panel: Control,
	content_margin: Vector4 = Vector4(10.0, 6.0, 10.0, 6.0),
	margin_px: float = CEDAR_SAFE_MARGIN
) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", make_cedar_panel_style(margin_px, content_margin))
	panel.set_meta("ukiyoe_panel_skin", "cedar")


## 为薄条容器应用杉木暗纹底板 + 精简细铜金边框（非容器子控件，MOUSE_FILTER_IGNORE，绝不挤占内部排版）。
static func apply_cedar_bar(
	panel: Control,
	content_margin: Vector4 = Vector4(12.0, 6.0, 12.0, 6.0),
	modulate_col: Color = Color(0.92, 0.88, 0.82, 0.97),
	corner_radius: int = 3
) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", make_cedar_bar_style(content_margin, modulate_col))
	panel.set_meta("ukiyoe_panel_skin", "cedar_bar")
	if panel is PanelContainer:
		return
	_ensure_thin_brass_border(panel, corner_radius)


static func _ensure_thin_brass_border(panel: Control, corner_radius: int = 3) -> void:
	var existing: Node = panel.get_node_or_null("UkiyoBarBorder")
	if existing != null:
		return
	var frame := Panel.new()
	frame.name = "UkiyoBarBorder"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.z_index = 1
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = BRASS_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(corner_radius)
	frame.add_theme_stylebox_override("panel", sb)
	panel.add_child(frame)


static func apply_washi_panel(
	panel: Control,
	content_margin: Vector4 = Vector4(18.0, 14.0, 18.0, 14.0),
	margin_px: float = WASHI_SAFE_MARGIN
) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", make_washi_panel_style(margin_px, content_margin))
	panel.set_meta("ukiyoe_panel_skin", "washi")


static func make_label_badge_style(
	bg_tint: Color = Color(0.32, 0.24, 0.17, 1.0),
	content_margin: Vector4 = Vector4(18.0, 3.0, 18.0, 3.0),
	margin_px: float = 20.0,
	hover: bool = false
) -> StyleBoxTexture:
	var key: String = "label_badge|%.3f,%.3f,%.3f|%.2f|%s|%s" % [
		bg_tint.r, bg_tint.g, bg_tint.b, margin_px, str(content_margin), str(hover)
	]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("wood_hover" if hover else "wood_normal")
	sb.texture_margin_left = margin_px
	sb.texture_margin_right = margin_px
	sb.texture_margin_top = 14.0
	sb.texture_margin_bottom = 14.0
	sb.modulate_color = bg_tint
	sb.content_margin_left = content_margin.x
	sb.content_margin_top = content_margin.y
	sb.content_margin_right = content_margin.z
	sb.content_margin_bottom = content_margin.w
	_styleboxes[key] = sb
	return sb


static func get_wood_button_style(
	state_name: String,
	margin_x: float = 8.0,
	margin_y: float = 2.0,
	variant: String = "",
	margin_left_override: float = -1.0,
	margin_right_override: float = -1.0
) -> StyleBoxTexture:
	var ml: float = margin_x if margin_left_override < 0.0 else margin_left_override
	var mr: float = margin_x if margin_right_override < 0.0 else margin_right_override
	var key: String = "wood|%s|%.2f|%.2f|%.2f|%.2f|%s" % [state_name, ml, mr, margin_y, margin_y, variant]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("wood_hover" if (state_name == "hover" or state_name == "focus" or state_name == "hover_pressed") else "wood_normal")
	sb.texture_margin_left = 22.0
	sb.texture_margin_right = 22.0
	sb.texture_margin_top = 16.0
	sb.texture_margin_bottom = 16.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = ml
	sb.content_margin_right = mr
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	sb.modulate_color = _wood_modulate(state_name, variant)
	_styleboxes[key] = sb
	return sb


static func _wood_modulate(state_name: String, variant: String) -> Color:
	match state_name:
		"hover", "focus":
			if variant == "danger":
				return Color(0.58, 0.28, 0.20, 1.0)
			if variant == "active":
				return Color(0.60, 0.42, 0.23, 1.0)
			return Color(0.49, 0.37, 0.25, 1.0)
		"pressed", "hover_pressed":
			return Color(0.24, 0.17, 0.12, 1.0)
		"disabled":
			return Color(0.27, 0.22, 0.19, 0.80)
		_:
			match variant:
				"active":
					return Color(0.54, 0.37, 0.20, 1.0)
				"danger":
					return Color(0.45, 0.21, 0.16, 1.0)
				"repair_ready":
					return Color(0.56, 0.38, 0.18, 1.0)
				"card":
					return Color(0.30, 0.22, 0.16, 0.98)
				_:
					return Color(0.34, 0.25, 0.18, 1.0)


static func apply_wood_button(
	btn: Button,
	margin_x: float = 8.0,
	margin_y: float = 2.0,
	use_bold: bool = false
) -> void:
	apply_wood_button_variant(btn, "", margin_x, margin_y, use_bold)


static func apply_wood_button_variant(
	btn: Button,
	variant: String,
	margin_x: float = 8.0,
	margin_y: float = 2.0,
	use_bold: bool = false,
	margin_left_override: float = -1.0,
	margin_right_override: float = -1.0
) -> void:
	if btn == null:
		return
	var ml: float = margin_x if margin_left_override < 0.0 else margin_left_override
	var mr: float = margin_x if margin_right_override < 0.0 else margin_right_override
	var keycap_side: String = str(btn.get_meta("keycap_side", ""))
	var keycap_reserve: float = float(btn.get_meta("keycap_reserve", 0.0))
	if keycap_side == "left":
		ml = maxf(ml, keycap_reserve)
	elif keycap_side == "right":
		mr = maxf(mr, keycap_reserve)
	for state_name: String in ["normal", "hover", "focus", "pressed", "disabled", "hover_pressed"]:
		btn.add_theme_stylebox_override(
			state_name, get_wood_button_style(state_name, margin_x, margin_y, variant, ml, mr)
		)
	var f: Font = get_font_bold() if use_bold else get_font_semibold()
	if f != null:
		btn.add_theme_font_override("font", f)
	btn.add_theme_color_override("font_color", PAPER_TEXT)
	btn.add_theme_color_override("font_hover_color", CREAM_HOVER)
	btn.add_theme_color_override("font_pressed_color", CREAM_HOVER)
	btn.add_theme_color_override("font_focus_color", CREAM_HOVER)
	btn.add_theme_color_override("font_hover_pressed_color", CREAM_HOVER)
	btn.add_theme_color_override("font_disabled_color", WARN_CLAY)
	btn.add_theme_color_override("font_outline_color", OUTLINE_INK)
	btn.add_theme_constant_override("outline_size", 2)
	btn.add_theme_color_override("font_shadow_color", SHADOW_INK)
	btn.add_theme_constant_override("shadow_offset_x", 0)
	btn.add_theme_constant_override("shadow_offset_y", 1)
	btn.set_meta("ukiyoe_button_skin", "wood")
	btn.set_meta("ukiyoe_button_font_weight", "bold" if use_bold else "semibold")
	btn.set_meta("ukiyoe_base_mx", margin_x)
	btn.set_meta("ukiyoe_base_my", margin_y)
	btn.set_meta("ukiyoe_variant", variant)


static func get_cinnabar_button_style(
	state_name: String,
	margin_x: float = 12.0,
	margin_y: float = 2.0,
	margin_left_override: float = -1.0,
	margin_right_override: float = -1.0
) -> StyleBoxTexture:
	var ml: float = margin_x if margin_left_override < 0.0 else margin_left_override
	var mr: float = margin_x if margin_right_override < 0.0 else margin_right_override
	var key: String = "cinnabar|%s|%.2f|%.2f|%.2f|%.2f" % [state_name, ml, mr, margin_y, margin_y]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = get_texture("cinnabar")
	sb.texture_margin_left = 28.0
	sb.texture_margin_right = 28.0
	sb.texture_margin_top = 20.0
	sb.texture_margin_bottom = 20.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = ml
	sb.content_margin_right = mr
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	match state_name:
		"hover", "focus":
			sb.modulate_color = Color(1.09, 1.04, 0.96, 1.0)
		"pressed", "hover_pressed":
			sb.modulate_color = Color(0.78, 0.70, 0.68, 1.0)
		"disabled":
			sb.modulate_color = Color(0.50, 0.44, 0.42, 0.80)
		_:
			sb.modulate_color = Color(0.95, 0.92, 0.90, 1.0)
	_styleboxes[key] = sb
	return sb


static func apply_cinnabar_button(btn: Button, margin_x: float = 12.0, margin_y: float = 2.0) -> void:
	if btn == null:
		return
	var ml: float = margin_x
	var mr: float = margin_x
	var keycap_side: String = str(btn.get_meta("keycap_side", ""))
	var keycap_reserve: float = float(btn.get_meta("keycap_reserve", 0.0))
	if keycap_side == "left":
		ml = maxf(ml, keycap_reserve)
	elif keycap_side == "right":
		mr = maxf(mr, keycap_reserve)
	for state_name: String in ["normal", "hover", "focus", "pressed", "disabled", "hover_pressed"]:
		btn.add_theme_stylebox_override(state_name, get_cinnabar_button_style(state_name, margin_x, margin_y, ml, mr))
	var f: Font = get_font_bold()
	if f != null:
		btn.add_theme_font_override("font", f)
	btn.add_theme_color_override("font_color", PAPER_TEXT)
	btn.add_theme_color_override("font_hover_color", CREAM_HOVER)
	btn.add_theme_color_override("font_pressed_color", CREAM_HOVER)
	btn.add_theme_color_override("font_focus_color", CREAM_HOVER)
	btn.add_theme_color_override("font_hover_pressed_color", CREAM_HOVER)
	btn.add_theme_color_override("font_disabled_color", WARN_CLAY)
	btn.add_theme_color_override("font_outline_color", OUTLINE_INK)
	btn.add_theme_constant_override("outline_size", 2)
	btn.add_theme_color_override("font_shadow_color", SHADOW_INK)
	btn.add_theme_constant_override("shadow_offset_x", 0)
	btn.add_theme_constant_override("shadow_offset_y", 1)
	btn.set_meta("ukiyoe_button_skin", "cinnabar")
	btn.set_meta("ukiyoe_button_font_weight", "bold")


static func apply_dark_label(label: Label, color: Color = PAPER_TEXT, use_bold: bool = false) -> void:
	if label == null:
		return
	var f: Font = get_font_bold() if use_bold else get_font_semibold()
	if f != null:
		label.add_theme_font_override("font", f)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", OUTLINE_INK)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_shadow_color", SHADOW_INK)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)


static func apply_washi_label(label: Label, color: Color = INK_MID, use_bold: bool = false, use_kai: bool = false) -> void:
	if label == null:
		return
	var f: Font = get_font_bold() if use_bold else (get_font_kai() if use_kai else get_font_regular())
	if f != null:
		label.add_theme_font_override("font", f)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 0)
	label.remove_theme_color_override("font_shadow_color")


## 按键帽文本长度自适应宽高：单字符 20×20，多字符（Tab / Esc / Ctrl+Z）按字体实测宽度拉宽、高度严格 18px。
static func compute_keycap_size(key_text: String) -> Vector2:
	if key_text.length() <= 1:
		return Vector2(20.0, 20.0)
	var fs: int = 10
	var f: Font = get_font_bold()
	var text_w: float = float(key_text.length()) * 7.0
	if f != null:
		text_w = f.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bw: float = clampf(ceilf(text_w) + 12.0, 28.0, 76.0)
	return Vector2(bw, 18.0)


static func make_keycap_badge(key_text: String) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "KeycapBadge"
	var sz: Vector2 = compute_keycap_size(key_text)
	badge.custom_minimum_size = sz
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.set_meta("is_keycap_badge", true)
	badge.set_meta("key_text", key_text)
	var sb_key: String = "keycap_sb|%s" % ("1" if key_text.length() <= 1 else "multi")
	var sb: StyleBoxTexture = _styleboxes.get(sb_key, null) as StyleBoxTexture
	if sb == null:
		sb = StyleBoxTexture.new()
		sb.texture = get_texture("keycap")
		sb.texture_margin_left = 8.0
		sb.texture_margin_right = 8.0
		sb.texture_margin_top = 5.0
		sb.texture_margin_bottom = 5.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.content_margin_left = 0.0
		sb.content_margin_right = 0.0
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 0.0
		_styleboxes[sb_key] = sb
	badge.add_theme_stylebox_override("panel", sb)

	var label := Label.new()
	label.name = "KeycapText"
	label.text = key_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f: Font = get_font_bold()
	if f != null:
		label.add_theme_font_override("font", f)
	label.add_theme_font_size_override("font_size", 11 if key_text.length() <= 1 else 10)
	label.add_theme_color_override("font_color", INK_DARK)
	label.add_theme_constant_override("outline_size", 0)
	badge.add_child(label)
	badge.size = sz
	badge.z_as_relative = true
	badge.z_index = 1
	badge.add_to_group("ukiyoe_keycap")
	return badge


static func attach_keycap(
	host: Control,
	key_text: String,
	corner: String = "top_left",
	inset_px: float = 5.0
) -> PanelContainer:
	if host == null:
		return null
	var eff_inset: float = maxf(inset_px, 4.0)
	var badge: PanelContainer = find_keycap(host)
	var sz: Vector2 = compute_keycap_size(key_text)
	if badge == null:
		badge = make_keycap_badge(key_text)
		host.add_child(badge)
	else:
		var existing_label: Label = badge.get_node_or_null("KeycapText") as Label
		if existing_label != null:
			existing_label.text = key_text
			existing_label.add_theme_font_size_override("font_size", 11 if key_text.length() <= 1 else 10)
		badge.custom_minimum_size = sz
		badge.set_meta("key_text", key_text)
		badge.add_to_group("ukiyoe_keycap")
	# 离树时 PanelContainer 会叠加项目默认主题的 StyleBoxFlat 边距(20,16)；直接使用实测字体尺寸 sz 避免键帽被误撑大。
	var bw: float = sz.x
	var bh: float = sz.y
	badge.custom_minimum_size = Vector2(bw, bh)
	var is_right: bool = corner.ends_with("right")
	var is_card_corner: bool = bool(host.get_meta("ukiyoe_build_card", false))
	badge.anchor_left = 1.0 if is_right else 0.0
	badge.anchor_right = 1.0 if is_right else 0.0
	if is_card_corner:
		# 左侧建造卡片：键帽贴右上角平坦区，不遮挡右侧三行文字
		badge.anchor_top = 0.0
		badge.anchor_bottom = 0.0
		badge.offset_top = 8.0
		badge.offset_bottom = 8.0 + bh
		badge.offset_left = -bw - 8.0
		badge.offset_right = -8.0
	else:
		# 常规按钮：垂直居中停靠左/右侧，绝不盖字
		badge.anchor_top = 0.5
		badge.anchor_bottom = 0.5
		badge.offset_top = -bh * 0.5
		badge.offset_bottom = bh * 0.5
		if is_right:
			badge.offset_left = -bw - eff_inset
			badge.offset_right = -eff_inset
		else:
			badge.offset_left = eff_inset
			badge.offset_right = eff_inset + bw
	badge.z_as_relative = true
	badge.z_index = 1
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 不调用 badge.size = ...，避免离树最小尺寸瞬态把 offset_bottom 撑大至 24px；严格由 anchor + offset 决定精确宽高。
	if badge.is_inside_tree():
		badge.reset_size()
	host.set_meta("keycap_text", key_text)
	var side_str: String = "right" if is_right else "left"
	var reserve_px: float = bw + eff_inset + 6.0
	host.set_meta("keycap_side", side_str)
	host.set_meta("keycap_reserve", reserve_px)
	if host is Button and not is_card_corner:
		ensure_button_keycap_margin(host as Button, side_str, reserve_px)
	return badge


## 确保按钮对应侧的 StyleBox content_margin 足够避开实体键帽（零重叠）。
static func ensure_button_keycap_margin(btn: Button, side: String, reserve_px: float) -> void:
	if btn == null:
		return
	var skin: String = str(btn.get_meta("ukiyoe_button_skin", ""))
	if skin == "wood":
		var mx: float = float(btn.get_meta("ukiyoe_base_mx", 8.0))
		var my: float = float(btn.get_meta("ukiyoe_base_my", 2.0))
		var variant: String = str(btn.get_meta("ukiyoe_variant", ""))
		var use_bold: bool = str(btn.get_meta("ukiyoe_button_font_weight", "semibold")) == "bold"
		apply_wood_button_variant(btn, variant, mx, my, use_bold)
		return
	for state_name: String in ["normal", "hover", "focus", "pressed", "disabled", "hover_pressed"]:
		var existing: StyleBox = btn.get_theme_stylebox(state_name)
		if existing == null:
			continue
		var dup: StyleBox = existing.duplicate()
		if side == "left":
			dup.content_margin_left = maxf(dup.content_margin_left, reserve_px)
		elif side == "right":
			dup.content_margin_right = maxf(dup.content_margin_right, reserve_px)
		btn.add_theme_stylebox_override(state_name, dup)


static func find_keycap(host: Node) -> PanelContainer:
	if host == null:
		return null
	for child: Node in host.get_children():
		if child is PanelContainer and bool(child.get_meta("is_keycap_badge", false)):
			return child as PanelContainer
	return null


static func make_icon_rect(icon_name: String, size_px: int = 18) -> TextureRect:
	var rect := TextureRect.new()
	var canonical: String = icon_name.strip_edges()
	if canonical.begins_with("ui_icon_"):
		canonical = canonical.trim_prefix("ui_icon_")
	if canonical.ends_with(".png"):
		canonical = canonical.get_basename()
	rect.name = "UkiyoIcon_" + canonical
	rect.texture = get_texture(canonical)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(float(size_px), float(size_px))
	rect.size = Vector2(float(size_px), float(size_px))
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_meta("ukiyoe_icon_name", canonical)
	return rect


static func is_cedar_stylebox(sb: StyleBox) -> bool:
	return sb is StyleBoxTexture and (sb as StyleBoxTexture).texture != null \
		and (sb as StyleBoxTexture).texture.resource_path == str(TEX_PATHS["cedar"])


static func is_washi_stylebox(sb: StyleBox) -> bool:
	return sb is StyleBoxTexture and (sb as StyleBoxTexture).texture != null \
		and (sb as StyleBoxTexture).texture.resource_path == str(TEX_PATHS["washi"])


## 第 24.8f 棒：全游戏唯一标准悬浮框样式（精工漆木浮雕框，严禁套用 40px 粗铜角九宫格）。
static func make_tooltip_panel_style(
	margin_x: float = 16.0,
	margin_y: float = 12.0
) -> StyleBoxFlat:
	var key: String = "tooltip_flat|%.1f|%.1f" % [margin_x, margin_y]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.110, 0.078, 0.059, 0.96) # #1C140F 深焦漆木
	sb.border_color = Color("C69C53") # 细暖古金 1px
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0.04, 0.02, 0.01, 0.58)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	_styleboxes[key] = sb
	return sb


static func make_washi_tooltip_panel_style(
	margin_x: float = 14.0,
	margin_y: float = 10.0
) -> StyleBoxFlat:
	var key: String = "tooltip_washi_flat|%.1f|%.1f" % [margin_x, margin_y]
	if _styleboxes.has(key):
		return _styleboxes[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.955, 0.922, 0.835, 0.98)
	sb.border_color = Color("8F7143")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0.06, 0.03, 0.02, 0.42)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	_styleboxes[key] = sb
	return sb


static func is_tooltip_lacquer_stylebox(sb: StyleBox) -> bool:
	if not (sb is StyleBoxFlat):
		return false
	var flat: StyleBoxFlat = sb as StyleBoxFlat
	return flat.bg_color.r >= flat.bg_color.b and flat.content_margin_left >= 12.0


static func relative_luminance(c: Color) -> float:
	var lin: Array[float] = []
	for v: float in [c.r, c.g, c.b]:
		var s: float = clampf(v, 0.0, 1.0)
		lin.append(s / 12.92 if s <= 0.03928 else pow((s + 0.055) / 1.055, 2.4))
	return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


static func contrast_ratio(a: Color, b: Color) -> float:
	var la: float = relative_luminance(a)
	var lb: float = relative_luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
