
class_name Interactable
extends Node2D
## 可交互对象契约：所有危机节点都实现它，玩家与危机系统只通过这一套接口打交道。
##
## 统一接口：
## - get_cell() / get_kind() / get_display_name() / get_color()
## - repair(delta) -> bool    推进修复进度，返回是否已修满
## - get_progress() -> float
## - is_resolved() -> bool
## - tick(delta) -> void      由危机系统驱动（闪烁动画）

const FONT_SIZE: int = 11
const FLASH_SPEED: float = 7.0
const BAR_HEIGHT: float = 6.0
const INSET: float = 2.0

var _cell: Vector2i = Vector2i.ZERO
var _progress: float = 0.0
var _resolved: bool = false
var _flash_time: float = 0.0

var _rect: ColorRect = null
var _label: Label = null
var _bar_bg: ColorRect = null
var _bar_fill: ColorRect = null
var _bar_width: float = 0.0
var _fog_masked: bool = false


## 绑定所在格并搭建白盒视觉（闪烁色块 + 进度条占位）。
func setup(cell: Vector2i, cell_size: int) -> void:
	_cell = cell
	_build_visual(cell_size)


func get_cell() -> Vector2i:
	return _cell


## 危机种类：&"leak" / &"window_threat"。
func get_kind() -> StringName:
	return &"interactable"


func get_display_name() -> String:
	return "可交互物"


func get_color() -> Color:
	return Color.WHITE


## 推进修复进度（delta 为进度增量，1.0 即修满）。返回是否已修满。
func repair(delta: float) -> bool:
	if _resolved:
		return false
	_progress = clampf(_progress + delta, 0.0, 1.0)
	_update_bar()
	return _progress >= 1.0


func get_progress() -> float:
	return _progress


func is_resolved() -> bool:
	return _resolved


## 危机结束（修好或爆发），停止闪烁。
func mark_resolved() -> void:
	_resolved = true
	if _rect != null:
		_rect.modulate.a = 1.0


## 纯视觉浓雾遮蔽开关：仅控制图标/标签/进度条可见性，不影响任何危机逻辑。
func set_fog_masked(masked: bool) -> void:
	_fog_masked = masked
	var vis: bool = not masked
	if _rect != null:
		_rect.visible = vis
	if _label != null:
		_label.visible = vis
	if _bar_bg != null:
		_bar_bg.visible = vis


func is_fog_masked() -> bool:
	return _fog_masked


## 由危机系统驱动的逐帧逻辑（闪烁）。
func tick(delta: float) -> void:
	if _resolved:
		return
	_flash_time += delta
	var pulse: float = 0.55 + 0.45 * sin(_flash_time * FLASH_SPEED)
	if _rect != null:
		_rect.modulate.a = pulse


func _build_visual(cell_size: int) -> void:
	var size: float = float(cell_size)
	position = Vector2(float(_cell.x * cell_size), float(_cell.y * cell_size))

	_rect = ColorRect.new()
	_rect.color = get_color()
	_rect.position = Vector2(INSET, INSET)
	_rect.size = Vector2(size - INSET * 2.0, size - INSET * 2.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_label = Label.new()
	_label.text = get_display_name()
	_label.position = Vector2(INSET, INSET)
	_label.size = Vector2(size - INSET * 2.0, size - INSET * 2.0 - BAR_HEIGHT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)

	_bar_width = size - INSET * 2.0
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0, 0, 0, 0.7)
	_bar_bg.position = Vector2(INSET, size - INSET - BAR_HEIGHT)
	_bar_bg.size = Vector2(_bar_width, BAR_HEIGHT)
	_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.35, 0.95, 0.45)
	_bar_fill.size = Vector2(0.0, BAR_HEIGHT)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_bg.add_child(_bar_fill)


func _update_bar() -> void:
	if _bar_fill != null:
		_bar_fill.size = Vector2(_bar_width * _progress, BAR_HEIGHT)
