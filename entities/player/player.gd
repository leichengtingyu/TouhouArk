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

signal water_bailed(drop: float)
signal repair_held(delta: float)

## 基准移动速度（像素 / 秒）。
const BASE_SPEED: float = 220.0
## 梯口楼层吸附纵向容差（占格高的比例，0.40–0.50 之间）。
const LADDER_FLOOR_SNAP_TOLERANCE: float = 0.45
## 半空主动离梯时的横向初速度（像素 / 秒）。
const DETACH_HORIZONTAL_SPEED: float = 180.0
## 半空离梯后下落重力加速度（像素 / 秒²）。
const FALL_GRAVITY: float = 980.0
## 下落最大终端速度（像素 / 秒）。
const MAX_FALL_SPEED: float = 520.0
## 自由落体积分最大子步长（秒），保证大小 delta 行为一致。
const FALL_SUBSTEP_SEC: float = 0.016
## 身体相对格子的尺寸比例。
const BODY_RATIO: Vector2 = Vector2(0.72, 0.92)
## 长按修复交互键。
const REPAIR_KEY: Key = KEY_E
## 塞钱箱与危机的等距破平容差（占格子尺寸的比例）：距离差 <= 0.15 * cell_size 且停电时优先合闸。
const BREAKER_TIE_TOLERANCE_RATIO: float = 0.15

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
var _is_climbing_move: bool = false
var _is_falling: bool = false
var _fall_target_cell: Vector2i = Vector2i.ZERO
var _fall_velocity: Vector2 = Vector2.ZERO
var form_traits: CrewTraits.RuntimeState
var _crew_stats: Dictionary = {}

var _move_speed: float = BASE_SPEED
var _active: bool = false
## 外部/测试注入的持续爬梯方向（-1 向上、1 向下、0 未按住）。
var _climb_hold_dir: int = 0
var _body_size: Vector2 = Vector2.ZERO

## M2 Step 2 水电核心：涉水减速、手动舀水与塞钱箱合闸。未接入时保持纯 M1 行为。
var _flood: FloodSystem = null
## 危机管理器（用于统一仲裁 E 键空间意图）。
var _hazards: HazardManager = null
## 本帧的长按 E 是否已被更高优先级的交互（修补危机 / 塞钱箱合闸）接管。
var _interaction_blocked := false
var _interaction_consumed: bool = false
var _interact_held := false
var portals: PortalNetwork
var portal_cooldown := 0.0
## 当前是否正在舀水（决定「舀水中」提示的显隐）。
var _bailing: bool = false

var _rect: ColorRect = null
var _label: Label = null
var _bail_label: Label = null

func apply_crew_card(card: Dictionary) -> void:
	CrewTraits.clear_pump_aura(form_traits, _flood)
	CrewTraits.clear_stat_aura(form_traits, _flood)
	_crew_stats = card.get("stats", {})
	form_traits = CrewTraits.create_runtime(card.id, card.traits) if not card.is_empty() else null
	if _label != null and not card.is_empty():
		_label.text = card.short_tag
		_rect.color = Color.html(card.palette.primary)
	sync_crew_auras()


func sync_crew_auras() -> void:
	CrewTraits.sync_pump_aura(form_traits, _cell, _flood)
	CrewTraits.sync_stat_aura(form_traits, _cell, _flood)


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
	# 确保白盒玩家节点与美术立绘同层级（Z = 20），始终处于积水与停电遮罩之上。
	z_index = 20
	_build_visual()
	position = _cell_to_position(_cell)
	EventBus.player_cell_changed.emit(_cell)


## 接入 M2 甲板算法规（用于“脚下有没有实体地板”的判定）。
func bind_deck_ops(ops: M2DeckOps) -> void:
	_ops = ops


## 接入 M2 Step 2 水电核心（涉水减速 + 手动舀水）。
func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood


## 接入危机系统（用于统一仲裁 E 键空间意图与浮动提示）。
func bind_hazard_manager(hazards: HazardManager) -> void:
	_hazards = hazards


## 由场景在长按 E 的回调里标记“这次长按已被更高优先级交互接管”。
func set_interaction_blocked(value: bool) -> void:
	_interaction_blocked = value


func set_interaction_consumed(consumed: bool) -> void:
	_interaction_consumed = consumed


## 当前是否正在舀水（自检与调试用）。
func is_bailing() -> bool:
	return _bailing


## 长按 E 的交互链：先交给场景处理更高优先级目标（空间意图仲裁后的合闸 / 修补危机），
## 都没接管时才手动舀水。测试可直接调用它来手动驱动交互。
func hold_interact(delta: float) -> void:
	_interaction_consumed = false
	repair_held.emit(delta)
	_interact_held = true
	if _interaction_consumed:
		_bailing = false
		if _flood != null:
			_flood.clear_manual_bail()
	elif _flood != null:
		var before := _flood.get_level_at(get_interaction_cell())
		var rate := CrewTraits.work_rate(form_traits, _cell, _flood, &"bail", _crew_stats.get("bail_rate_mult", 1.0))
		_bailing = _flood.manual_bail(get_interaction_cell(), delta * rate)
		if _bailing:
			water_bailed.emit(before - _flood.get_level_at(get_interaction_cell()))
		else:
			_flood.clear_manual_bail()
	else:
		_bailing = false
	_update_bail_label()


## 空间意图优先的 E 键目标仲裁（只读）：
## - 跳闸停电且同时够得着塞钱箱与危机时，比较 body_center 到塞钱箱中心与最近可修危机中心的水平距离：离谁更近先响应谁；
## - 同格或距离差 <= 0.15 * cell_size 且停电时，严格优先 塞钱箱合闸 > 修补危机 > 手动舀水；
## - 只要处于合闸或修补范围内，绝不被手动舀水抢占。
func resolve_interact_intent(hazards: HazardManager = null) -> Dictionary:
	if _interaction_blocked or _grid == null:
		return {}
	var active_hazards: HazardManager = hazards if hazards != null else _hazards
	var interact_cell: Vector2i = get_interaction_cell()
	var body_center: Vector2 = get_body_center()
	var cell_size: float = float(_grid.cell_size)

	var breaker_cell: Vector2i = Vector2i(-1, -1)
	if _flood != null:
		breaker_cell = _flood.get_reachable_breaker_cell(interact_cell, body_center)
		if breaker_cell.x < 0 and interact_cell != _cell:
			breaker_cell = _flood.get_reachable_breaker_cell(_cell, body_center)

	var best_hazard: Interactable = _find_closest_reachable_hazard(active_hazards, interact_cell, _cell, body_center)

	if breaker_cell.x >= 0 and best_hazard != null:
		var breaker_center: Vector2 = _cell_center(breaker_cell)
		var hazard_center: Vector2 = _cell_center(best_hazard.get_cell())
		var dist_breaker: float = absf(body_center.x - breaker_center.x)
		var dist_hazard: float = absf(body_center.x - hazard_center.x)
		var tie_tolerance: float = BREAKER_TIE_TOLERANCE_RATIO * cell_size
		if best_hazard.get_cell() == breaker_cell or absf(dist_breaker - dist_hazard) <= tie_tolerance or dist_breaker < dist_hazard:
			return _make_breaker_intent(breaker_cell)
		return _make_hazard_intent(best_hazard)

	if breaker_cell.x >= 0:
		return _make_breaker_intent(breaker_cell)
	if best_hazard != null:
		return _make_hazard_intent(best_hazard)
	if _flood != null and _flood.get_level_at(interact_cell) > 0.0:
		return {
			"kind": &"bail",
			"cell": interact_cell,
			"label": "[E] 舀水",
		}
	if _active and portals != null and not _is_moving and not _is_falling and portals.partner_at(_cell) != PortalNetwork.NO_CELL:
		var label := "[E] 穿过隙间" if portal_cooldown <= 0.0 else "隙间冷却中"
		return {"kind": &"portal", "cell": _cell, "label": label}
	return {}


## 执行空间意图仲裁选中的优先交互（合闸或修补危机），返回是否已接管本次长按 E。
func execute_prioritized_interact(delta: float, hazards: HazardManager = null) -> bool:
	var active_hazards: HazardManager = hazards if hazards != null else _hazards
	var intent: Dictionary = resolve_interact_intent(active_hazards)
	var kind: StringName = intent.get("kind", &"none") as StringName
	match kind:
		&"breaker":
			if _flood == null:
				return false
			var base := float(_crew_stats.get("breaker_reset_sec", _flood.get_value("breaker_reset_hold_sec")))
			var duration := CrewTraits.reset_seconds(form_traits, _cell, _flood, base)
			var before := _flood.get_fault_cells().size()
			var held := _flood.hold_breaker_reset_near(get_interaction_cell(), get_body_center(), delta, duration)
			if not held and get_interaction_cell() != _cell:
				held = _flood.hold_breaker_reset_near(_cell, get_body_center(), delta, duration)
			if held:
				if _flood.get_fault_cells().size() < before:
					CrewTraits.complete_work(form_traits)
				set_interaction_consumed(true)
				return true
			_flood.release_breaker_reset()
		&"hazard":
			if _flood != null:
				_flood.release_breaker_reset()
			var target_cell: Vector2i = intent.get("cell", get_interaction_cell()) as Vector2i
			var rate := float(_crew_stats.get("repair_rate_mult", 1.0))
			rate *= 1.0 + CrewTraits.get_dry_work_repair_bonus(form_traits, _cell, _flood)
			rate = CrewTraits.work_rate(form_traits, _cell, _flood, &"repair", rate)
			var before := active_hazards.get_repairs() if active_hazards != null else 0
			if active_hazards != null and active_hazards.repair_near(target_cell, delta * rate):
				if active_hazards.get_repairs() > before:
					CrewTraits.complete_work(form_traits)
				set_interaction_consumed(true)
				return true
		&"portal":
			if _flood != null:
				_flood.release_breaker_reset()
			if not _interact_held and delta > 0.0 and not is_crew_slip_stunned() \
					and (not simulation_clock.is_valid() or simulation_clock.call(1.0) > 0.0):
				return _cross_portal()
		_:
			if _flood != null:
				_flood.release_breaker_reset()
	return false


func _cross_portal() -> bool:
	var entrance := _cell
	var exit := portals.partner_at(entrance)
	if portal_cooldown > 0.0 or exit == PortalNetwork.NO_CELL:
		return false
	portal_cooldown = portals.cooldown_at(entrance)
	_target_cell = exit
	_climb_hold_dir = 0
	position = _cell_to_position(exit)
	_set_cell(exit)
	CrewTraits.reset_wet_run_if_safe(form_traits, exit, _flood)
	set_interaction_consumed(true)
	portals.announce_crossing(entrance, exit)
	return true


func _find_closest_reachable_hazard(
	hazards: HazardManager,
	interact_cell: Vector2i,
	cell: Vector2i,
	body_center: Vector2
) -> Interactable:
	if hazards == null:
		return null
	var best: Interactable = null
	var best_dx: float = INF
	var best_cheb: int = 999
	var best_dist2: float = INF
	for item: Interactable in hazards.get_active_hazards():
		if not is_instance_valid(item) or item.is_resolved():
			continue
		var h_cell: Vector2i = item.get_cell()
		var d_interact: int = maxi(absi(h_cell.x - interact_cell.x), absi(h_cell.y - interact_cell.y))
		var d_cell: int = maxi(absi(h_cell.x - cell.x), absi(h_cell.y - cell.y))
		if d_interact > HazardManager.REACH_RADIUS and d_cell > HazardManager.REACH_RADIUS:
			continue
		var h_center: Vector2 = _cell_center(h_cell)
		var dx: float = absf(body_center.x - h_center.x)
		var cheb: int = mini(d_interact, d_cell)
		var dist2: float = body_center.distance_squared_to(h_center)
		if best == null \
			or dx < best_dx - 0.01 \
			or (absf(dx - best_dx) <= 0.01 and (cheb < best_cheb or (cheb == best_cheb and dist2 < best_dist2))):
			best = item
			best_dx = dx
			best_cheb = cheb
			best_dist2 = dist2
	return best


func _cell_center(cell: Vector2i) -> Vector2:
	var cell_size: float = float(_grid.cell_size) if _grid != null else 64.0
	return Vector2((float(cell.x) + 0.5) * cell_size, (float(cell.y) + 0.5) * cell_size)


func _make_breaker_intent(breaker_cell: Vector2i) -> Dictionary:
	return {
		"kind": &"breaker",
		"cell": breaker_cell,
		"label": "[E] 复位" if _flood.is_pump_cell_effective(breaker_cell) else "[E] 合闸",
	}


func _make_hazard_intent(hazard: Interactable) -> Dictionary:
	var prompt: String = "[E] 堵漏" if hazard.get_kind() == &"leak" else "[E] 修窗"
	return {
		"kind": &"hazard",
		"hazard_kind": hazard.get_kind(),
		"cell": hazard.get_cell(),
		"label": prompt,
	}


## 玩家当前实际交互判定格：移动/涉水插值途中按身体中心所在格实时判定，静止时等同 get_grid_cell()。
func get_interaction_cell() -> Vector2i:
	if _grid == null:
		return _cell
	var probe: Vector2i = _grid.world_to_cell(get_body_center())
	if _grid.is_in_bounds(probe):
		return probe
	return _cell


## 玩家身体几何中心（世界像素坐标），供贴近交互容差判定。
func get_body_center() -> Vector2:
	return position + _body_size * 0.5


func _is_repair_key_pressed() -> bool:
	return Input.is_key_pressed(REPAIR_KEY) or Input.is_physical_key_pressed(REPAIR_KEY)


## 是否处于可操作状态（仅 NIGHT）。
func set_active(active: bool) -> void:
	if active and not _active:
		CrewTraits.reset_for_new_night(form_traits)
	_active = active
	if not _active:
		CrewTraits.clear_transient_slip_state(form_traits)
		_is_moving = false
		_is_climbing_move = false
		_is_falling = false
		_fall_velocity = Vector2.ZERO
		_climb_hold_dir = 0
		_bailing = false
		_interact_held = false
		_interaction_consumed = false
		if _flood != null:
			_flood.release_breaker_reset()
			_flood.clear_manual_bail()
		_update_bail_label()


func is_active() -> bool:
	return _active


## 设置持续爬梯方向（-1 向上、1 向下、0 松开），供测试模拟长按上下方向键。
## 实际运行期也会直接读取 Input.is_key_pressed（W/S/上/下）。
func set_climb_hold(direction_y: int) -> void:
	_climb_hold_dir = clampi(direction_y, -1, 1)


## 当前是否正处于格间移动插值或离梯下落中。
func is_moving() -> bool:
	return _is_moving or _is_falling


## 当前是否正处于半空松梯后的重力下落过程中。
func is_falling() -> bool:
	return _is_falling


## 回到出生点并停下（进入白昼时用）。
func reset_to_spawn() -> void:
	_set_cell(_spawn_cell)
	_target_cell = _spawn_cell
	_is_moving = false
	_is_climbing_move = false
	_is_falling = false
	_fall_velocity = Vector2.ZERO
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
	sync_crew_auras()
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


var simulation_clock: Callable


func _process(delta: float) -> void:
	if simulation_clock.is_valid():
		delta = simulation_clock.call(delta)
		if delta <= 0.0:
			return
	advance(delta)


## 推进移动插值与交互状态。测试可直接调用它来手动驱动时间。
func advance(delta: float) -> void:
	if _active and delta > 0.0:
		portal_cooldown = maxf(portal_cooldown - delta, 0.0)
	CrewTraits.tick_streak(form_traits, delta)
	if _grid != null:
		if _is_falling:
			_advance_falling(delta)
		else:
			_advance_movement(delta)
	if _active and not _interaction_blocked and _is_repair_key_pressed() and not is_crew_slip_stunned():
		hold_interact(delta)
	else:
		_interact_held = false
		_bailing = false
		if _flood != null:
			_flood.release_breaker_reset()
			_flood.clear_manual_bail()
		_update_bail_label()


func is_crew_slip_stunned() -> bool:
	return form_traits != null and form_traits.is_slip_stunned()


## 推进格间移动插值；按住上下方向键持续爬梯时在到格瞬间顺滑衔接下一步。
func _advance_movement(delta: float) -> void:
	var remaining := CrewTraits.consume_stun_time(form_traits, maxf(delta, 0.0))
	var max_steps: int = maxi((_grid.height + _grid.top_extent + 2) * 2, 16)
	for _step: int in range(max_steps):
		if not _is_moving:
			if remaining <= 0.00001:
				break
			if not _try_continue_climb() and not _try_continue_horizontal():
				CrewTraits.step_stationary_time(form_traits, remaining)
				break
		if remaining <= CrewTraits.TIME_EPSILON:
			break
		var target_position: Vector2 = _cell_to_position(_target_cell)
		var distance: float = position.distance_to(target_position)
		if distance <= 0.0001:
			position = target_position
			_set_cell(_target_cell)
			_is_moving = false
			_is_climbing_move = false
			continue
		var segment := minf(remaining, distance / maxf(_move_speed, 1.0))
		var motion := CrewTraits.step_moving_segment(form_traits, segment, _cell, _flood)
		var used_time: float = motion.move_dt
		if motion.slipped:
			position = position.move_toward(target_position, _move_speed * used_time)
			EventBus.crew_slip_triggered.emit(form_traits.owner_id, _cell, form_traits.night_slip_count)
			remaining = CrewTraits.consume_stun_time(form_traits, remaining - used_time)
			continue
		if _move_speed * used_time + 0.0001 >= distance:
			remaining = maxf(remaining - used_time, 0.0)
			position = target_position
			_set_cell(_target_cell)
			_is_moving = false
			_is_climbing_move = false
			if remaining <= 0.00001:
				break
		else:
			position = position.move_toward(target_position, _move_speed * used_time)
			break


## 推进半空松梯后的自由下落与横向初速度过渡，直至稳稳落回最近地板/平台。
func _advance_falling(delta: float) -> void:
	var remaining: float = maxf(delta, 0.0)
	var landing_pos: Vector2 = _cell_to_position(_fall_target_cell)
	while remaining > 0.00001 and _is_falling:
		var dt: float = minf(remaining, FALL_SUBSTEP_SEC)
		remaining -= dt
		position.x = move_toward(position.x, landing_pos.x, absf(_fall_velocity.x) * dt)
		if position.y < landing_pos.y:
			_fall_velocity.y = minf(_fall_velocity.y + FALL_GRAVITY * dt, MAX_FALL_SPEED)
			position.y = minf(position.y + _fall_velocity.y * dt, landing_pos.y)
		else:
			position.y = landing_pos.y
			_fall_velocity.y = 0.0

		var mid_cell: Vector2i = _grid.world_to_cell(position + _body_size * 0.5)
		if _grid.is_in_bounds(mid_cell) and mid_cell != _cell:
			_set_cell(mid_cell)

		if position.y >= landing_pos.y - 0.001:
			position.y = landing_pos.y
			_fall_velocity.y = 0.0
			if absf(position.x - landing_pos.x) <= 0.01:
				position = landing_pos
				_set_cell(_fall_target_cell)
				_target_cell = _fall_target_cell
				_is_falling = false
				_fall_velocity = Vector2.ZERO
			else:
				_fall_velocity.x = signf(landing_pos.x - position.x) * maxf(absf(_fall_velocity.x), BASE_SPEED)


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


## 读取当前按住的水平移动方向（-1 左、1 右、0 未按住）。
func _get_held_horizontal_direction() -> int:
	var left_held: bool = Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right_held: bool = Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	if left_held and not right_held:
		return -1
	if right_held and not left_held:
		return 1
	return 0


## 这一步垂直移动是否属于爬梯（起点或终点在梯子格 / 梯井格，且不把独立平台落穿当成连步爬梯）。
func _is_climb_step(from: Vector2i, to: Vector2i) -> bool:
	if _grid == null or to == from:
		return false
	if _grid.is_platform(from) and not _is_ladder_cell(from) and not _is_well_cell(from) and not _is_ladder_cell(to) and not _is_well_cell(to):
		return false
	return _is_ladder_cell(from) or _is_well_cell(from) or _is_ladder_cell(to) or _is_well_cell(to)


## 若持续按住上下方向键且下一步仍是有效爬梯步，自动衔接到下一格。
func _try_continue_climb() -> bool:
	if not _active or _grid == null or _is_moving or _is_falling:
		return false
	var dir_y: int = _get_held_climb_direction()
	if dir_y == 0:
		return false
	var direction: Vector2i = Vector2i(0, dir_y)
	var next: Vector2i = _vertical_target(direction)
	if not _is_climb_step(_cell, next):
		return false
	return try_move(direction)


## 若持续按住左右方向键且当前未按住垂直爬梯，顺滑衔接到下一格（仅响应真实按键）。
func _try_continue_horizontal() -> bool:
	if not _active or _grid == null or _is_moving or _is_falling:
		return false
	if _get_held_climb_direction() != 0:
		return false
	var dir_x: int = _get_held_horizontal_direction()
	if dir_x == 0:
		return false
	return try_move(Vector2i(dir_x, 0))


## 尝试朝某个方向移动。返回是否真的触发了移动 / 吸附 / 离梯下落。
func try_move(direction: Vector2i) -> bool:
	if not _active or _grid == null or _is_falling:
		return false

	if _is_moving:
		if direction.x != 0 and direction.y == 0 and _is_climbing_move:
			return _try_ladder_horizontal_exit(signi(direction.x))
		if direction.y != 0 and direction.x == 0 and _is_climbing_move:
			return _try_reverse_climb(signi(direction.y))
		return false

	if direction.x != 0 and direction.y == 0 and _is_on_ladder_context():
		return _try_ladder_horizontal_exit(signi(direction.x))

	var target: Vector2i = _cell
	if direction.x != 0:
		target = _horizontal_target(direction)
	elif direction.y != 0:
		target = _vertical_target(direction)
	else:
		return false

	if target == _cell or not _can_stand(target):
		return false

	return _begin_step_to(target, direction.y != 0 and _is_climb_step(_cell, target))


func _begin_step_to(target: Vector2i, climbing: bool) -> bool:
	_target_cell = target
	_is_moving = true
	_is_climbing_move = climbing
	# 涉水减速按主角当前所在分舱判定；站在高架平台 / 防滑垫上完全免疫。
	var wading: float = 1.0
	if _flood != null:
		if form_traits == null or not form_traits.has_wade_immunity:
			wading = _flood.get_wading_speed_multiplier(_cell)
	var speed := BASE_SPEED * _speed_multiplier(target) * wading
	speed *= float(_crew_stats.get("move_speed_mult", 1.0))
	speed *= CrewTraits.evaluate_water_phobia(form_traits, _cell, _flood)
	_move_speed = maxf(_flood.local_stat(_cell, "crew.move_speed", speed) if _flood != null else speed, 1.0)
	return true


## 攀爬中途按下反向垂直键时即时调头，不必等当前整格插值结束。
func _try_reverse_climb(dir_y: int) -> bool:
	var current_dir_y: int = signi(_target_cell.y - _cell.y)
	if dir_y == 0 or current_dir_y == 0 or dir_y == current_dir_y:
		return false
	_target_cell = _cell
	_is_climbing_move = true
	return true


## 当前浮点行坐标（0.0 表示居中在第 0 行，5.35 表示在第 5 行中心下方 0.35 格）。
func _current_row_float() -> float:
	var cell_h: float = float(_grid.cell_size)
	return (position.y + _body_size.y * 0.5) / cell_h - 0.5


## 当前所在列号。
func _current_col_int() -> int:
	var cell_w: float = float(_grid.cell_size)
	return clampi(roundi((position.x + _body_size.x * 0.5) / cell_w - 0.5), 0, _grid.width - 1)


## 角色当前是否处于梯子 / 梯井 / 攀爬上下文中（包含未完全对齐地板的过渡状态）。
func _is_on_ladder_context() -> bool:
	if _is_climbing_move:
		return true
	if _is_ladder_cell(_cell) or _is_well_cell(_cell):
		return true
	if _is_ladder_column(_cell.x) and absf(_current_row_float() - float(_cell.y)) > 0.01:
		return true
	return false


## 在梯子 / 梯井 / 攀爬途中按下 A/D：
## 1. 若目标列存在纵向距离 <= LADDER_FLOOR_SNAP_TOLERANCE 的可站立楼层/平台，平滑吸附并走出；
## 2. 否则若贴近 y_slab 梯口且邻侧 DECK_SLAB 上方或 ATRIUM_OPEN 上方平台可站立，协助跨上；
## 3. 否则若横向非实心墙阻挡且下方存在可达地板/平台，松梯脱离并以轻度横向初速度下落；
## 4. 正对实心外墙/隔墙/阻挡物或船外虚空时拒绝迈出，保持梯上即时攀爬响应。
func _try_ladder_horizontal_exit(dir_x: int) -> bool:
	var col: int = _current_col_int()
	var target_col: int = col + dir_x
	if target_col < 0 or target_col >= _grid.width:
		return false

	var row_f: float = _current_row_float()

	# 1. 梯口楼层吸附容错（0.45 格内自动吸附对齐到最近可站立楼层或高架平台）。
	var best_snap: Vector2i = _find_floor_snap_target(target_col, row_f)
	if best_snap.x == target_col:
		return _begin_step_to(best_snap, false)

	# 2. 层间过渡行梯口跨上（允许从 y_slab 梯格顺滑跨上邻侧 DECK_SLAB 上方地板或平台）。
	var cur_row: int = roundi(row_f)
	if absf(float(cur_row) - row_f) <= LADDER_FLOOR_SNAP_TOLERANCE:
		var side: Vector2i = Vector2i(target_col, cur_row)
		if _grid.is_in_bounds(side) and (_grid.is_platform(side) or _is_ladder_cell(side)) and _can_stand(side):
			return _begin_step_to(side, false)
		var step_up: Vector2i = _ladder_step_up_target_from(Vector2i(col, cur_row), dir_x)
		if step_up != Vector2i(col, cur_row) and _can_stand(step_up):
			return _begin_step_to(step_up, false)

	# 3. 半空/非楼层格主动离梯：非实心墙阻挡且下方有可达地板/平台时，松梯下落。
	if _has_horizontal_exit_barrier(target_col, row_f):
		return false

	var landing: Vector2i = _find_detach_landing_cell(target_col, row_f)
	if landing.x != target_col:
		return false

	_is_moving = false
	_is_climbing_move = false
	_is_falling = true
	_fall_target_cell = landing
	_fall_velocity = Vector2(float(dir_x) * DETACH_HORIZONTAL_SPEED, 0.0)
	return true


## 在目标列查找纵向偏移在容差内的最近可站立楼层或高架平台。
func _find_floor_snap_target(target_col: int, row_f: float) -> Vector2i:
	var best_dist: float = LADDER_FLOOR_SNAP_TOLERANCE + 0.001
	var best_cell: Vector2i = Vector2i(-1, 0)
	for r: int in range(-_grid.top_extent, _grid.height):
		var dist: float = absf(float(r) - row_f)
		if dist > LADDER_FLOOR_SNAP_TOLERANCE:
			continue
		var candidate: Vector2i = Vector2i(target_col, r)
		if not _can_stand(candidate) or _is_horizontal_barrier(candidate):
			continue
		if dist < best_dist:
			best_dist = dist
			best_cell = candidate
	return best_cell


## 判断这一格是否属于实心墙体/不可横穿障碍（舷窗、隔墙、楼板、舱壁或阻挡型家具）。
func _is_horizontal_barrier(cell: Vector2i) -> bool:
	if not _grid.is_in_bounds(cell):
		return true
	var cell_type: int = _grid.get_cell_type(cell)
	if cell_type == GridModel.CellType.WINDOW \
		or cell_type == GridModel.CellType.PARTITION \
		or cell_type == GridModel.CellType.HULL_WALL \
		or cell_type == GridModel.CellType.DECK_SLAB:
		return true
	return _grid.has_blocking_occupant(cell)


## 角色当前身体纵向覆盖的行范围在目标列是否存在横向阻挡墙体。
func _has_horizontal_exit_barrier(target_col: int, row_f: float) -> bool:
	var top_row: int = floori(row_f + 0.04)
	var bot_row: int = floori(row_f + 0.96)
	for r: int in range(top_row, bot_row + 1):
		if _is_horizontal_barrier(Vector2i(target_col, r)):
			return true
	return false


## 半空松梯后沿目标列向下探测最近的可站立落点（FLOOR 承重底行或 PLATFORM）。
## 若先撞到实心楼板/舱壁/隔墙/阻挡物，或直达网格底部仍只有虚空，返回 (-1, 0)。
func _find_detach_landing_cell(target_col: int, row_f: float) -> Vector2i:
	var start_row: int = maxi(floori(row_f + 0.5), -_grid.top_extent)
	for r: int in range(start_row, _grid.height):
		var probe: Vector2i = Vector2i(target_col, r)
		if _is_landing_surface(probe):
			return probe
		if _is_horizontal_barrier(probe):
			return Vector2i(-1, 0)
	return Vector2i(-1, 0)


## 这一格能否作为自由下落的稳固落脚点（实际地面底行或高架平台，不含半空梯井）。
func _is_landing_surface(cell: Vector2i) -> bool:
	if not _grid.is_in_bounds(cell):
		return false
	if _grid.is_platform(cell):
		return not _grid.has_blocking_occupant(cell)
	if _grid.get_cell_type(cell) == GridModel.CellType.FLOOR and _is_ground_row(cell.y):
		return _can_stand(cell)
	return false


## 水平方向的目标格：优先按同高度规则横移，否则在层间过渡行梯子格上尝试协助跨上邻侧上层格。
func _horizontal_target(direction: Vector2i) -> Vector2i:
	var side: Vector2i = _cell + direction
	if _can_step_sideways(_cell, side):
		return side
	if direction.y == 0:
		return _ladder_step_up_target(signi(direction.x))
	return _cell


## 站在层间过渡行的 LADDER 格上按左右方向键时：
## 若左右邻格是 DECK_SLAB（或铺了上层平台的 ATRIUM_OPEN）且其正上方一格可站立，
## 自动协助跨上该上层格。
func _ladder_step_up_target(step_x: int) -> Vector2i:
	return _ladder_step_up_target_from(_cell, step_x)


func _ladder_step_up_target_from(origin: Vector2i, step_x: int) -> Vector2i:
	if step_x == 0 or not _ladder_rows.has(origin.y) or not _is_ladder_cell(origin):
		return origin
	var side: Vector2i = Vector2i(origin.x + step_x, origin.y)
	if not _grid.is_in_bounds(side):
		return origin
	var side_type: int = _grid.get_cell_type(side)
	if side_type != GridModel.CellType.DECK_SLAB and side_type != GridModel.CellType.ATRIUM_OPEN:
		return origin
	var upper: Vector2i = Vector2i(side.x, side.y - 1)
	if not _can_stand(upper):
		return origin
	if _grid.is_platform(upper):
		return upper
	if side_type == GridModel.CellType.DECK_SLAB and _grid.get_cell_type(upper) == GridModel.CellType.FLOOR and _is_ground_row(upper.y):
		return upper
	return origin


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
		if not _is_ladder_column(_cell.x):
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

func export_state() -> Dictionary:
	return {"cell": [_cell.x, _cell.y], "position": [position.x, position.y],
		"target": [_target_cell.x, _target_cell.y], "moving": _is_moving, "climb": _is_climbing_move,
		"fall": _is_falling, "landing": [_fall_target_cell.x, _fall_target_cell.y],
		"velocity": [_fall_velocity.x, _fall_velocity.y], "speed": _move_speed,
		"portal_cooldown": portal_cooldown,
		"streaks": CrewTraits.export_streaks(form_traits),
		"slips": form_traits.slip_chips.map(func(chip: Dictionary) -> Array:
			return [chip.wet_run_timer, chip.stun_remaining, chip.cooldown_remaining]) if form_traits != null else []}


func import_state(data: Dictionary) -> void:
	_set_cell(Vector2i(data.cell[0], data.cell[1]))
	position = Vector2(data.position[0], data.position[1])
	_target_cell = Vector2i(data.target[0], data.target[1])
	_is_moving = data.moving
	_is_climbing_move = data.climb
	_is_falling = data.fall
	_fall_target_cell = Vector2i(data.landing[0], data.landing[1])
	_fall_velocity = Vector2(data.velocity[0], data.velocity[1])
	_move_speed = data.speed
	portal_cooldown = maxf(float(data.get("portal_cooldown", 0.0)), 0.0)
	_interact_held = false
	CrewTraits.restore_streaks(form_traits, data.get("streaks", []))
	var slips: Variant = data.get("slips", [])
	if form_traits != null and slips is Array:
		for i: int in mini(form_traits.slip_chips.size(), slips.size()):
			var timing: Variant = slips[i]
			if timing is Array and timing.size() == 3:
				form_traits.slip_chips[i].wet_run_timer = float(timing[0])
				form_traits.slip_chips[i].stun_remaining = float(timing[1])
				form_traits.slip_chips[i].cooldown_remaining = float(timing[2])
