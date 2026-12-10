
class_name Player
extends Node2D
## 白盒玩家：格子步进 + 平滑插值移动，纯色矩形占位。
##
## 站位约定：
## - 可行走地面 = 两层甲板的下排（DeckLayout.get_ground_rows()，即 y=2 与 y=5）；
## - 甲板上排是头顶净空，不作为地面。
## - 梯子列（DeckLayout.get_ladder_column()）中间那一排是梯子格，
##   在上下两层地面之间按上下方向键攀爬切换。
##
## 移动规则：
## - 目标格必须可站立（地板 / 梯子）且未被阻挡；阻挡型方块真的会挡路。
## - 经过减速方块时按 GridModel.get_speed_multiplier() 缩放移动速度。
## - 只有 NIGHT 阶段可操作，DAY / SUMMARY 阶段冻结。

signal repair_held(delta: float)

## 基准移动速度（像素 / 秒）。
const BASE_SPEED: float = 220.0
## 身体相对格子的尺寸比例。
const BODY_RATIO: Vector2 = Vector2(0.72, 0.92)
## 长按修复交互键。
const REPAIR_KEY: Key = KEY_E

var _grid: GridModel = null
var _ground_rows: Array[int] = []
var _ladder_column: int = 0
var _ladder_row: int = 0
var _spawn_cell: Vector2i = Vector2i.ZERO
var _cell: Vector2i = Vector2i.ZERO
var _target_cell: Vector2i = Vector2i.ZERO
var _is_moving: bool = false
var _move_speed: float = BASE_SPEED
var _active: bool = false
var _body_size: Vector2 = Vector2.ZERO

var _rect: ColorRect = null
var _label: Label = null


## 绑定网格与出生点。
func setup(grid: GridModel, spawn_cell: Vector2i) -> void:
	_grid = grid
	_ground_rows = DeckLayout.get_ground_rows(grid)
	_ladder_column = DeckLayout.get_ladder_column(grid)
	_ladder_row = DeckLayout.get_ladder_row(grid)
	_spawn_cell = spawn_cell
	_cell = spawn_cell
	_target_cell = spawn_cell
	_body_size = Vector2(
		float(grid.cell_size) * BODY_RATIO.x,
		float(grid.cell_size) * BODY_RATIO.y
	)
	_build_visual()
	position = _cell_to_position(_cell)


## 是否处于可操作状态（仅 NIGHT）。
func set_active(active: bool) -> void:
	_active = active
	if not _active:
		_is_moving = false


func is_active() -> bool:
	return _active


## 回到出生点并停下（进入白昼时用）。
func reset_to_spawn() -> void:
	_cell = _spawn_cell
	_target_cell = _spawn_cell
	_is_moving = false
	position = _cell_to_position(_cell)


## 玩家当前所在格。
func get_grid_cell() -> Vector2i:
	return _cell


## 本次移动使用的速度（像素 / 秒），用于观察减速方块效果。
func get_move_speed() -> float:
	return _move_speed


func _unhandled_input(event: InputEvent) -> void:
	if not _active or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_LEFT, KEY_A:
			try_move(Vector2i(-1, 0))
		KEY_RIGHT, KEY_D:
			try_move(Vector2i(1, 0))
		KEY_UP, KEY_W:
			try_move(Vector2i(0, -1))
		KEY_DOWN, KEY_S:
			try_move(Vector2i(0, 1))


func _process(delta: float) -> void:
	advance(delta)


## 推进移动插值与交互状态。测试可直接调用它来手动驱动时间。
func advance(delta: float) -> void:
	if _is_moving:
		var target_position: Vector2 = _cell_to_position(_target_cell)
		var next_position: Vector2 = position.move_toward(target_position, _move_speed * delta)
		position = next_position
		if next_position.is_equal_approx(target_position):
			_cell = _target_cell
			_is_moving = false
	if _active and Input.is_key_pressed(REPAIR_KEY):
		repair_held.emit(delta)


## 尝试朝某个方向走一格。返回是否真的迈步了。
func try_move(direction: Vector2i) -> bool:
	if not _active or _grid == null or _is_moving:
		return false

	var target: Vector2i = _cell
	if direction.x != 0:
		if not _is_ground_row(_cell.y):
			return false
		target = _cell + direction
	elif direction.y != 0:
		if _cell.x != _ladder_column:
			return false
		target = _vertical_target(direction)
	else:
		return false

	if target == _cell or not _can_stand(target):
		return false

	_target_cell = target
	_is_moving = true
	_move_speed = maxf(BASE_SPEED * _grid.get_speed_multiplier(target), 1.0)
	return true


## 垂直方向的目标格：地面 <-> 梯子格 <-> 另一层地面。
func _vertical_target(direction: Vector2i) -> Vector2i:
	if _cell.y == _ladder_row:
		var ground_row: int = _ground_rows[0] if direction.y < 0 else _ground_rows[1]
		return Vector2i(_ladder_column, ground_row)
	if _cell.y == _ground_rows[0]:
		if direction.y > 0:
			return Vector2i(_ladder_column, _ladder_row)
		return _cell
	if direction.y < 0:
		return Vector2i(_ladder_column, _ladder_row)
	return _cell


## 目标格能不能站人：必须是地板 / 梯子，且没被阻挡型方块占住。
func _can_stand(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	var cell_type: int = _grid.get_cell_type(cell)
	if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
		return false
	return not _grid.is_blocked(cell)


func _is_ground_row(row: int) -> bool:
	for ground_row: int in _ground_rows:
		if ground_row == row:
			return true
	return false


func _cell_to_position(cell: Vector2i) -> Vector2:
	var rect: Rect2 = _grid.cell_to_world_rect(cell)
	return rect.position + (rect.size - _body_size) * 0.5


func _build_visual() -> void:
	_rect = ColorRect.new()
	_rect.color = Color(0.30, 0.85, 0.95)
	_rect.size = _body_size
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_label = Label.new()
	_label.text = "你"
	_label.size = _body_size
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)
