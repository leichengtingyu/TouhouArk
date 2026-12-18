class_name ArtworkInteraction
extends Node
## 5.1B 舱内装饰框点击交互。
## 挂载为 M2Sandbox 子节点：Godot 的 _unhandled_input 传播顺序保证子节点先于父节点收到事件，
## 只有在「无建造工具 + 白昼/黑夜 + 点击命中 art_frame 占用格」时才消费事件并发出 frame_clicked；
## 未命中时直接放行，白昼点击寻路 / 夜间无缝照常。

signal frame_clicked(occupant_id: int)

var _blocked: Callable = Callable()
var _controller: BuildController = null
var _grid: GridModel = null
var _cycle: GameCycle = null
var _artworks: ArtworkSystem = null


func setup(blocked: Callable, controller: BuildController, grid: GridModel, cycle: GameCycle,
		artworks: ArtworkSystem = null) -> void:
	_blocked = blocked
	_controller = controller
	_grid = grid
	_cycle = cycle
	_artworks = artworks


func _unhandled_input(event: InputEvent) -> void:
	# 1. 全屏弹窗 / 导航菜单 / 非运行态阻塞时忽略。
	if _blocked.is_valid() and bool(_blocked.call()):
		return
	# 2. 仅响应鼠标左键按下。
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	# 3. 建造模式 / X 拆除模式激活时放行，绝不抢输入。
	if _controller == null or _controller.get_mode() != BuildController.BuildMode.NONE:
		return
	# 4. 仅在 DAY / NIGHT 阶段响应（SUMMARY 等阶段放行）。
	if _cycle == null or _grid == null:
		return
	if _cycle.phase != GameCycle.Phase.DAY and _cycle.phase != GameCycle.Phase.NIGHT:
		return
	# 5. 沿用建造同源的 pick_target 做屏幕坐标 → 网格命中。
	var cell: Vector2i = _controller.pick_target(mb.position)
	var target_id: int = GridModel.NO_OCCUPANT
	for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
		if _is_art_frame(occ):
			target_id = occ.id
			break
	if target_id == GridModel.NO_OCCUPANT:
		# 未命中装饰框：不消费、不拦截，交还父节点白昼点击寻路。
		return
	# 6. 仅命中时消费并发出信号。
	if is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()
	frame_clicked.emit(target_id)


func _is_art_frame(occ: GridModel.Occupant) -> bool:
	if occ == null:
		return false
	if _artworks != null:
		return _artworks.is_art_frame(occ.id)
	return occ.has_trait("art_frame")


## 测试辅助：直接解析某个屏幕坐标对应的装饰框 occupant id（未命中返回 NO_OCCUPANT）。
func probe_frame_at(screen_point: Vector2) -> int:
	if _controller == null or _grid == null:
		return GridModel.NO_OCCUPANT
	var cell: Vector2i = _controller.pick_target(screen_point)
	for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
		if _is_art_frame(occ):
			return occ.id
	return GridModel.NO_OCCUPANT