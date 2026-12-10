class_name Player
extends Node2D
## 白盒玩家：格子步进 + 平滑插值移动，纯色矩形占位。
##
## 站位约定：
## - 可行走地面 = 各层甲板的下排（M2DeckOps.get_ground_rows()）；
## - 甲板上排是头顶净空，不作为地面。
## - 梯子格在层间过渡行，在上下两层地面之间按上下方向键攀爬切换。
## - 高架平台（M2 Step 1.7）：零跳跃设计。角色在梯子上经过对应 y 行时，
##   按左右方向键即可直接水平走上紧邻梯子的平台，并沿连续平台通行，
##   也可以随时水平走回梯子。不引入任何跳跃物理。
## - 高架平台是半透栈道（M2 Step 1.7e / 1.7f）：站在平台上按 S 可以单向落穿到
##   正下方的可行走格；按 W 可以沿平台栈道向上穿梭，或从层间开口的平台上到
##   已建上层甲板。向上跨层仍然只认 LADDER 列。
## - 梯子只连紧邻的甲板底行，爬不到没有实体甲板的露天顶棚。
## - 梯井（M2 Step 1.7c）贯通舱室上半格（y_slab + 1）与过渡层（y_slab）：
##   角色可以停在梯井格，再水平踏上舱内二层的高架平台。
## - 梯口辅助跨层与持续爬梯（M2 Step 2b）：
##   站在层间过渡行的 LADDER 格上按左右键时，若邻格是 DECK_SLAB 且其正上方有可站立的
##   上层地板（或高架平台），自动协助跨上该上层格；按住上下方向键持续爬梯时顺滑连步。
##
## 移动规则：
## - 目标格必须可站立（地板 / 梯子 / 高架平台）且未被阻挡；阻挡型方块真的会挡路。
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
## M2 的甲板算法规：用来判断甲板底行脚下有没有实体地板。未接入时保持纯 M1 行为。
var _ops: M2DeckOps = null
var _ground_rows: Array[int] = []
## 可通行梯子所在的行（层间过渡行）。
var _ladder_rows: Array[int] = []
var _spawn_cell: Vector2i = Vector2i.ZERO
var _cell: Vector2i = Vector2i.ZERO
var _target_cell: Vector2i = Vector2i.ZERO
var _is_moving: bool = false
var _move_speed: float = BASE_SPEED
var _active: bool = false
## 外部/测试注入的持续爬梯方向（-1 向上、1 向下、0 未按住）。
var _climb_hold_dir: int = 0
var _body_size: Vector2 = Vector2.ZERO

## M2 Step 2 水电核心：涉水减速、手动舀水与塞钱箱合闸。未接入时保持纯 M1 行为。
var _flood: FloodSystem = null
## 本帧的长按 E 是否已被更高优先级的交互（修补危机 / 塞钱箱合闸）接管。
var _interaction_consumed: bool = false
## 当前是否正在舀水（决定「舀水中」提示的显隐）。
var _bailing: bool = false

var _rect: ColorRect = null
var _label: Label = null
var _bail_label: Label = null


## 绑定网格与出生点（M1 布局：地面行与梯子行由甲板布局给出）。
func setup(grid: GridModel, spawn_cell: Vector2i) -> void:
	var m1_ladder_rows: Array[int] = []
	m1_ladder_rows.append(DeckLayout.get_ladder_row(grid))
	setup_with_layout(grid, spawn_cell, DeckLayout.get_ground_rows(grid), m1_ladder_rows)


## 绑定网格、出生点与层级规则（M2 用：多层甲板、任意列的梯子）。
func setup_with_layout(
	grid: GridModel,
	spawn_cell: Vector2i,
	ground_rows: Array[int],
	ladder_rows: Array[int]
) -> void:
	_grid = grid
	_ground_rows = ground_rows.duplicate()
	_ladder_rows = ladder_rows.duplicate()
	_spawn_cell = spawn_cell
	_cell = spawn_cell
	_target_cell = spawn_cell
	_body_size = Vector2(
		float(grid.cell_size) * BODY_RATIO.x,
		float(grid.cell_size) * BODY_RATIO.y
	)
	_build_visual()
	position = _cell_to_position(_cell)
	EventBus.player_cell_changed.emit(_cell)


## 接入 M2 甲板算法规（用于“脚下有没有实体地板”的判定）。
func bind_deck_ops(ops: M2DeckOps) -> void:
	_ops = ops


## 接入 M2 Step 2 水电核心（涉水减速 + 手动舀水）。
func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood


## 由场景在长按 E 的回调里标记“这次长按已被更高优先级交互接管”。
func set_interaction_consumed(consumed: bool) -> void:
	_interaction_consumed = consumed


## 当前是否正在舀水（自检与调试用）。
func is_bailing() -> bool:
	return _bailing


## 长按 E 的交互链：先交给场景处理更高优先级目标（修补危机 / 塞钱箱合闸），
## 都没接管时才手动舀水。测试可直接调用它来手动驱动交互。
func hold_interact(delta: float) -> void:
	_interaction_consumed = false
	repair_held.emit(delta)
	if _interaction_consumed:
		_bailing = false
	elif _flood != null:
		_bailing = _flood.manual_bail(_cell, delta)
	else:
		_bailing = false
	_update_bail_label()


## 是否处于可操作状态（仅 NIGHT）。
func set_active(active: bool) -> void:
	_active = active
	if not _active:
		_is_moving = false
		_climb_hold_dir = 0


func is_active() -> bool:
	return _active


## 设置持续爬梯方向（-1 向上、1 向下、0 松开），供测试模拟长按上下方向键。
## 实际运行期也会直接读取 Input.is_key_pressed（W/S/上/下）。
func set_climb_hold(direction_y: int) -> void:
	_climb_hold_dir = clampi(direction_y, -1, 1)


## 当前是否正处于格间移动插值中。
func is_moving() -> bool:
	return _is_moving


## 回到出生点并停下（进入白昼时用）。
func reset_to_spawn() -> void:
	_set_cell(_spawn_cell)
	_target_cell = _spawn_cell
	_is_moving = false
	_climb_hold_dir = 0
	position = _cell_to_position(_cell)


## 当前所在格是否仍是甲板 / 梯子 / 高架平台（极端异常掉进虚空时返回 false）。
func is_on_solid_cell() -> bool:
	if _grid == null or not _grid.is_in_bounds(_cell):
		return false
	if _grid.is_platform(_cell):
		return true
	var cell_type: int = _grid.get_cell_type(_cell)
	return cell_type == GridModel.CellType.FLOOR or cell_type == GridModel.CellType.LADDER


## 进入新白昼时的站位处理：主角只在首次开局出生，日常切入白昼保持原地不动；
## 只有极端异常掉进虚空格时才兜底复位。返回是否发生了兜底复位。
func settle_for_new_day() -> bool:
	if is_on_solid_cell():
		return false
	reset_to_spawn()
	return true


## 更新所在格并广播（建造系统据此禁止把地面实体盖在角色脚下）。
func _set_cell(cell: Vector2i) -> void:
	_cell = cell
	EventBus.player_cell_changed.emit(_cell)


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
	if _grid != null:
		_advance_movement(delta)
	if _active and Input.is_key_pressed(REPAIR_KEY):
		hold_interact(delta)
	else:
		_bailing = false
		if _flood != null:
			_flood.release_breaker_reset()
		_update_bail_label()


## 推进格间移动插值；按住上下方向键持续爬梯时在到格瞬间顺滑衔接下一步。
func _advance_movement(delta: float) -> void:
	var remaining: float = maxf(delta, 0.0)
	var max_steps: int = maxi((_grid.height + _grid.top_extent + 2) * 2, 16)
	for _step: int in range(max_steps):
		if not _is_moving:
			if remaining <= 0.00001 or not _try_continue_climb():
				break
		var target_position: Vector2 = _cell_to_position(_target_cell)
		var distance: float = position.distance_to(target_position)
		var step_dist: float = _move_speed * remaining
		if distance <= 0.0001:
			position = target_position
			_set_cell(_target_cell)
			_is_moving = false
			continue
		if step_dist >= distance:
			var used_time: float = distance / maxf(_move_speed, 1.0)
			remaining = maxf(remaining - used_time, 0.0)
			position = target_position
			_set_cell(_target_cell)
			_is_moving = false
			if remaining <= 0.00001:
				break
		else:
			position = position.move_toward(target_position, step_dist)
			break


## 读取当前按住的垂直爬梯方向（-1 上、1 下、0 未按住）。
func _get_held_climb_direction() -> int:
	if _climb_hold_dir != 0:
		return _climb_hold_dir
	var up_held: bool = Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
	var down_held: bool = Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)
	if up_held and not down_held:
		return -1
	if down_held and not up_held:
		return 1
	return 0


## 这一步垂直移动是否属于爬梯（起点或终点在梯子格 / 梯井格，且不把平台落穿当成连步爬梯）。
func _is_climb_step(from: Vector2i, to: Vector2i) -> bool:
	if _grid == null or to == from:
		return false
	if _grid.is_platform(from):
		return false
	return _is_ladder_cell(from) or _is_well_cell(from) or _is_ladder_cell(to) or _is_well_cell(to)


## 若持续按住上下方向键且下一步仍是有效爬梯步，自动衔接到下一格。
func _try_continue_climb() -> bool:
	if not _active or _grid == null or _is_moving:
		return false
	var dir_y: int = _get_held_climb_direction()
	if dir_y == 0:
		return false
	var direction: Vector2i = Vector2i(0, dir_y)
	var next: Vector2i = _vertical_target(direction)
	if not _is_climb_step(_cell, next):
		return false
	return try_move(direction)


## 尝试朝某个方向走一格。返回是否真的迈步了。
func try_move(direction: Vector2i) -> bool:
	if not _active or _grid == null or _is_moving:
		return false

	var target: Vector2i = _cell
	if direction.x != 0:
		target = _horizontal_target(direction)
	elif direction.y != 0:
		target = _vertical_target(direction)
	else:
		return false

	if target == _cell or not _can_stand(target):
		return false

	_target_cell = target
	_is_moving = true
	# 涉水减速按主角当前所在分舱判定；站在高架平台 / 防滑垫上完全免疫。
	var wading: float = 1.0
	if _flood != null:
		wading = _flood.get_wading_speed_multiplier(_cell)
	_move_speed = maxf(BASE_SPEED * _speed_multiplier(target) * wading, 1.0)
	return true


## 水平方向的目标格：优先按同高度规则横移，否则在层间过渡行梯子格上尝试协助跨上邻侧上层格。
func _horizontal_target(direction: Vector2i) -> Vector2i:
	var side: Vector2i = _cell + direction
	if _can_step_sideways(_cell, side):
		return side
	if direction.y == 0:
		return _ladder_step_up_target(signi(direction.x))
	return _cell


## 站在层间过渡行的 LADDER 格上按左右方向键时：
## 若左右邻格是 DECK_SLAB 且其正上方一格有合法可站立的上层地板（或 PLATFORM），
## 自动协助跨上该上层格。
func _ladder_step_up_target(step_x: int) -> Vector2i:
	if step_x == 0 or not _ladder_rows.has(_cell.y) or not _is_ladder_cell(_cell):
		return _cell
	var side: Vector2i = Vector2i(_cell.x + step_x, _cell.y)
	if not _grid.is_in_bounds(side):
		return _cell
	if _grid.get_cell_type(side) != GridModel.CellType.DECK_SLAB:
		return _cell
	var upper: Vector2i = Vector2i(side.x, side.y - 1)
	if not _can_stand(upper):
		return _cell
	if _grid.is_platform(upper):
		return upper
	if _grid.get_cell_type(upper) == GridModel.CellType.FLOOR and _is_ground_row(upper.y):
		return upper
	return _cell


## 水平方向能不能迈步。
## - 站在高架平台上：只能沿同 y 行的连续平台通行，或水平走回紧邻的梯子 / 梯井格；
## - 站在梯子格上：只有迈向紧邻的高架平台才放行（零跳跃，不引入跳跃物理）；
## - 站在梯井格上：只有迈向紧邻的高架平台才放行；
## - 站在地面行上：保持 M1 行为。
func _can_step_sideways(from: Vector2i, to: Vector2i) -> bool:
	if not _grid.is_in_bounds(to):
		return false
	if _grid.is_platform(from):
		return _grid.is_platform(to) or _is_ladder_cell(to) or _is_well_cell(to)
	if _grid.get_cell_type(from) == GridModel.CellType.LADDER:
		return _grid.is_platform(to)
	if _is_well_cell(from):
		return _grid.is_platform(to)
	return _is_ground_row(from.y)


## 垂直方向的目标格（一次一格，绝不跨层跳）。
## - 站在高架平台上：单向半透栈道 —— 向上永远穿不过去（上行只认 LADDER 列），
##   向下可以按 S 落穿到正下方的可行走格；
## - 站在梯子格上：上 = y-1（上层甲板底行，必须真的站得住，爬不到露天顶棚）；
##   下 = 先落到梯井格（y_slab + 1），没有梯井格才直落下层甲板底行；
## - 站在梯井格上：上 = 梯子，下 = 甲板底行；
## - 站在地面上：上 = 先进梯井格（没有梯井格才直上过渡行梯子），下 = 紧邻过渡行梯子。
func _vertical_target(direction: Vector2i) -> Vector2i:
	# 高架平台是半透栈道：向下能落穿；向上只能沿平台栈道或踏上已建上层甲板。
	if _grid.is_platform(_cell):
		if direction.y > 0:
			var fall: Vector2i = _fall_through_target()
			if fall != _cell:
				return fall
		else:
			var up: Vector2i = _platform_up_target()
			if up != _cell:
				return up
		return _cell

	if _is_ladder_cell(_cell):
		if direction.y < 0:
			var up: Vector2i = Vector2i(_cell.x, _cell.y - 1)
			if _is_ground_row(up.y) and _can_stand(up) and not _blocks_upward_platform(up):
				return up
			return _cell
		var well: Vector2i = Vector2i(_cell.x, _cell.y + 1)
		if _is_well_cell(well) and _can_stand(well):
			return well
		var down: Vector2i = Vector2i(_cell.x, _cell.y + 2)
		if _is_ground_row(down.y) and _can_stand(down):
			return down
		return _cell

	if _is_well_cell(_cell):
		var next: Vector2i = Vector2i(_cell.x, _cell.y + direction.y)
		if _is_ladder_cell(next) or _is_ground_row(next.y):
			if _can_stand(next) and not _blocks_upward_platform(next):
				return next
		return _cell

	if direction.y < 0:
		var well_up: Vector2i = Vector2i(_cell.x, _cell.y - 1)
		if _is_well_cell(well_up) and _can_stand(well_up) and not _blocks_upward_platform(well_up):
			return well_up
		var ladder_up: Vector2i = Vector2i(_cell.x, _cell.y - 2)
		if _ladder_rows.has(ladder_up.y) and _is_ladder_cell(ladder_up):
			return ladder_up
		return _cell
	var ladder_down: Vector2i = Vector2i(_cell.x, _cell.y + 1)
	if _ladder_rows.has(ladder_down.y) and _is_ladder_cell(ladder_down):
		return ladder_down
	return _cell


## 穿过半透平台向下的落点：同列往下最多 2 格，取第一块真正站得住的地面。
## 已建舱室底行（y_bottom）与铺着 PLATFORM 的格子都算有效落点。
## 没有站得住的落点就不动 —— 绝不掉进虚空。
func _fall_through_target() -> Vector2i:
	for dy: int in range(1, 3):
		var probe: Vector2i = Vector2i(_cell.x, _cell.y + dy)
		if not _grid.is_in_bounds(probe):
			return _cell
		if _can_stand(probe):
			return probe
	return _cell


## 站在高架平台上按 W：沿平台栈道向上穿梭。
## - 正上方 1 格就是另一个 PLATFORM：直接踏上（平台栈道）；
## - 脚下是层间开口 y_slab 上的 PLATFORM，正上方是已建上层甲板的实体承重底行：
##   踏上二层地板（非挑高缺口 ATRIUM_OPEN、非未建露天屋顶）。
## 其余情况一律不动：向上跨层仍然只认 LADDER 列。
func _platform_up_target() -> Vector2i:
	var up: Vector2i = Vector2i(_cell.x, _cell.y - 1)
	if not _grid.is_in_bounds(up):
		return _cell
	if _grid.is_platform(up):
		return up
	if _ops == null or not _ops.is_slab_row(_cell.y):
		return _cell
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(up.y)
	if deck == null or deck.floor_row != up.y:
		return _cell
	if _grid.get_cell_type(up) != GridModel.CellType.FLOOR:
		return _cell
	return up


## 向上攀爬的唯一通道是 LADDER 列：
## 非梯子列的角色即便正下方压着半透平台，也不许直接上到栈道上。
func _blocks_upward_platform(target: Vector2i) -> bool:
	if not _grid.is_platform(target):
		return false
	return not _is_ladder_column(_cell.x)


## 这一列是不是梯子列（该列的过渡行上有梯子）。
func _is_ladder_column(column: int) -> bool:
	for row: int in _ladder_rows:
		if _grid.get_cell_type(Vector2i(column, row)) == GridModel.CellType.LADDER:
			return true
	return false


## 这一格是不是梯井格：正上方 (x, y - 1) 是过渡行梯子。
## 梯井在空间上同时贯通舱室上半格（y_slab + 1）与过渡层（y_slab），
## 角色可以停在这一格，再水平踏上相邻的高架平台。仅 M2 生效。
func _is_well_cell(cell: Vector2i) -> bool:
	if _grid == null or _ops == null:
		return false
	if not _grid.is_in_bounds(cell):
		return false
	if not _ladder_rows.has(cell.y - 1):
		return false
	return _grid.get_cell_type(Vector2i(cell.x, cell.y - 1)) == GridModel.CellType.LADDER


## 这一格是不是梯子格。
func _is_ladder_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	return _grid.get_cell_type(cell) == GridModel.CellType.LADDER


## 目标格能不能站人：必须是地板 / 梯子 / 高架平台，且没被阻挡型方块占住。
## 地板还必须落在地面行上，并且脚下有实体地板（挑高开口上方是空的）。
func _can_stand(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _grid.is_platform(cell):
		return not _grid.has_blocking_occupant(cell)
	var cell_type: int = _grid.get_cell_type(cell)
	if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
		return false
	if _grid.is_blocked(cell):
		return false
	if cell_type == GridModel.CellType.FLOOR:
		# 梯井格（舱室上半格）允许停留：脚下是甲板底行，可以从这一格水平踏上平台。
		if _is_well_cell(cell):
			return true
		if not _is_ground_row(cell.y):
			return false
		# 脚下必须有站得住的表面：实体地板，或者玩家自己铺的半透平台。
		if _ops != null and not _ops.has_stand_surface_below(cell):
			return false
	return true


## 这一格上的移动速度倍率（高架平台恒为原速）。
func _speed_multiplier(cell: Vector2i) -> float:
	if _grid.is_platform(cell):
		return 1.0
	return _grid.get_speed_multiplier(cell)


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

	_bail_label = Label.new()
	_bail_label.text = "舀水中"
	_bail_label.size = Vector2(_body_size.x * 2.0, 18.0)
	_bail_label.position = Vector2(-_body_size.x * 0.5, -20.0)
	_bail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bail_label.add_theme_font_size_override("font_size", 12)
	_bail_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	_bail_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_bail_label.add_theme_constant_override("outline_size", 3)
	_bail_label.visible = false
	add_child(_bail_label)


## 「舀水中」提示只跟随当前交互状态，视图零状态。
func _update_bail_label() -> void:
	if _bail_label != null:
		_bail_label.visible = _bailing