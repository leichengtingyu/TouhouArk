class_name BlockVisual
extends Node2D
## 单个方块的纯色占位表现：ColorRect 底色 + Label 文字（名称与尺寸）。
##
## 职责边界：
## - 只读 GridModel.Occupant 与 BlockDefinition，自己不改任何占格数据；
## - 换贴图 / 换美术只动这个文件，不影响 GridModel 的判定逻辑。
## - 视觉实例由上层按 occupant_id 索引管理。
##
## 排版约定（M2 Step 1.7）：
## - 墙面挂件（wall_mount）渲染在格子的右上 / 上半局部区域；
## - 地面物体（floor_solid / floor_mat）渲染在占地范围的下半区域；
##   两者同格共存时不再叠成一团。
## - 白盒标签只留名称与尺寸，清理掉 “通行×1.00” 这类冗余调试文本。

const INSET: int = 2
const FONT_SIZE: int = 11
## 地面物体只占占地范围的下半区域（贴底）。
const GROUND_HEIGHT_RATIO: float = 0.58
## 墙面挂件贴在右上角：只占宽度与高度的一部分。
const WALL_MOUNT_WIDTH_RATIO: float = 0.58
const WALL_MOUNT_HEIGHT_RATIO: float = 0.40

var occupant_id: int = 0
var block_id: StringName = &""

var _rect: ColorRect = null
var _label: Label = null

## 断电表现用的原始色与原始文字（视图零状态：只按外部指令切换）。
var _base_color: Color = Color.WHITE
var _base_text: String = ""
var _is_powered_device: bool = false
var _powered: bool = true


## 按占格记录与方块定义搭建视觉节点。
func setup(occupant: GridModel.Occupant, definition: BlockDefinition, cell_size: int) -> void:
	if occupant == null or definition == null:
		push_error("BlockVisual: setup 参数无效")
		return

	occupant_id = occupant.id
	block_id = definition.id

	var pixel_size: Vector2 = Vector2(
		float(occupant.size.x * cell_size),
		float(occupant.size.y * cell_size)
	)
	position = Vector2(
		float(occupant.origin.x * cell_size),
		float(occupant.origin.y * cell_size)
	)

	var full_size: Vector2 = pixel_size - Vector2(INSET * 2, INSET * 2)
	var rect_position: Vector2 = Vector2(INSET, INSET)
	var rect_size: Vector2 = full_size
	match definition.slot_layer:
		GridModel.SLOT_WALL_MOUNT:
			rect_size = Vector2(full_size.x * WALL_MOUNT_WIDTH_RATIO, full_size.y * WALL_MOUNT_HEIGHT_RATIO)
			rect_position = Vector2(INSET + full_size.x - rect_size.x, INSET)
		GridModel.SLOT_FLOOR_SOLID, GridModel.SLOT_FLOOR_MAT:
			rect_size = Vector2(full_size.x, full_size.y * GROUND_HEIGHT_RATIO)
			rect_position = Vector2(INSET, INSET + full_size.y - rect_size.y)

	_rect = ColorRect.new()
	_rect.color = definition.color
	_rect.position = rect_position
	_rect.size = rect_size
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_label = Label.new()
	_label.text = _build_text(occupant, definition)
	_label.position = rect_position
	_label.size = rect_size
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 开启文本裁剪：白盒家具名再长也不会溢出到邻格。
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)

	_base_color = definition.color
	_base_text = _label.text
	_is_powered_device = definition.traits.has("powered_pump") or definition.id == &"pump_1x1"


## 白盒标签：墙挂件只显示名称；地面物体显示名称与占地尺寸。
func _build_text(occupant: GridModel.Occupant, definition: BlockDefinition) -> String:
	if definition.slot_layer == GridModel.SLOT_WALL_MOUNT:
		return definition.display_name
	return "%s\n%d×%d" % [definition.display_name, occupant.size.x, occupant.size.y]


## 是否为带电设备（抽水泵）。
func is_powered_device() -> bool:
	return _is_powered_device


## 当前是否通电（自检与调试用）。
func is_powered() -> bool:
	return _powered


## 切换通电 / 断电表现：断电时换成暗红灰暗样式并标注「断电」。
## 非带电设备不受影响。
func set_powered(powered: bool) -> void:
	if not _is_powered_device:
		return
	_powered = powered
	if _rect == null or _label == null:
		return
	if _powered:
		_rect.color = _base_color
		_label.text = _base_text
	else:
		_rect.color = Color(0.33, 0.13, 0.13, 1.0)
		_label.text = "%s\n断电" % _base_text