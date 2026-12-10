
class_name BlockVisual
extends Node2D
## 单个方块的纯色占位表现：ColorRect 底色 + Label 文字（名称与尺寸）。
##
## 职责边界：
## - 只读 GridModel.Occupant 与 BlockDefinition，自己不改任何占格数据；
## - 换贴图 / 换美术只动这个文件，不影响 GridModel 的判定逻辑。
## - 视觉实例由上层按 occupant_id 索引管理。

const INSET: int = 2
const FONT_SIZE: int = 11

var occupant_id: int = 0
var block_id: StringName = &""

var _rect: ColorRect = null
var _label: Label = null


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

	_rect = ColorRect.new()
	_rect.color = definition.color
	_rect.position = Vector2(INSET, INSET)
	_rect.size = pixel_size - Vector2(INSET * 2, INSET * 2)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_label = Label.new()
	_label.text = _build_text(occupant, definition)
	_label.position = Vector2(INSET, INSET)
	_label.size = pixel_size - Vector2(INSET * 2, INSET * 2)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)


func _build_text(occupant: GridModel.Occupant, definition: BlockDefinition) -> String:
	var size_text: String = "%d×%d" % [occupant.size.x, occupant.size.y]
	var prop_text: String = "阻挡" if definition.blocking else "通行×%.2f" % definition.speed_multiplier
	return "%s\n%s · %s" % [definition.display_name, size_text, prop_text]
