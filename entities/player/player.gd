class_name Player
extends Node2D

const HullReach = preload("res://core/hull_reachability.gd")
## 白盒玩家：格子步进 + 平滑插值移动，纯色矩形占位。
##
## 同伴与玩家共用 CrewNavigator 的站位和垂直邻接判定。
## 梯子覆盖下层头格，通向上层脚格。平台与梯子同高时可水平进出。

signal water_bailed(drop: float)
signal water_bailed_volume(drained_vol: float, rate_mult: float)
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
## 角色立绘归一化基准身高（与 CompanionActor.REFERENCE_VISUAL_HEIGHT_RATIO 严格一致）。
const REFERENCE_VISUAL_HEIGHT_RATIO: float = 50.0 / 64.0
## 通用视觉缩放倍率范围（巨大化恶搞等外部状态效果可用）。
const VISUAL_SCALE_MULT_MIN: float = 0.5
const VISUAL_SCALE_MULT_MAX: float = 2.0
## 头顶气泡相对身体顶边的默认留白。
const BUBBLE_BASE_OFFSET_Y: float = -20.0
## 长按修复交互键。
const REPAIR_KEY: Key = KEY_E
## 塞钱箱与危机的等距破平容差（占格子尺寸的比例）：距离差 <= 0.15 * cell_size 且停电时优先合闸。
const BREAKER_TIE_TOLERANCE_RATIO: float = 0.15
## 同格多目标（跳闸电箱 + 未修危机）快捷切换键：Tab。仅夜间激活时生效。
const INTERACT_SWITCH_KEY: Key = KEY_TAB
const INTERACT_SWITCH_KEY_LABEL: String = "Tab"

var _grid: GridModel = null
## M2 的甲板算法规：用来判断甲板底行脚下有没有实体地板。未接入时保持纯 M1 行为。
var _ops: M2DeckOps = null
var _ground_rows: Array[int] = []
## 可通行梯子所在的行（下层头格）。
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
## 角色卡数据驱动的立绘身高缩放（船长卡 visual_scale）。
var visual_scale: float = 1.0
## 数据驱动的通用视觉缩放倍率（默认 1.0，范围 0.5 ~ 2.0）。
var visual_scale_mult: float = 1.0:
	set(value):
		var clamped: float = clampf(value, VISUAL_SCALE_MULT_MIN, VISUAL_SCALE_MULT_MAX)
		if is_equal_approx(visual_scale_mult, clamped):
			return
		visual_scale_mult = clamped
		_update_overhead_anchors()
## 外部状态/事件效果注册的缩放倍率修饰器（source_id -> 修饰器）。
var _visual_scale_modifiers := ModifierStack.new()

var _move_speed: float = BASE_SPEED
var _active: bool = false
## 白昼自由巡舱（移动/点击寻路）开关。与夜间 _active 分离，避免改动既有夜间语义。
var _day_controllable: bool = false
var _day_path: Array[Vector2i] = []
## 外部/测试注入的持续爬梯方向（-1 向上、1 向下、0 未按住）。
var _climb_hold_dir: int = 0
var _body_size: Vector2 = Vector2.ZERO
var _relocate_tween: Tween = null

## M2 Step 2 水电核心：涉水减速、手动舀水与塞钱箱合闸。未接入时保持纯 M1 行为。
var _flood: FloodSystem = null
## 危机管理器（用于统一仲裁 E 键空间意图）。
var _hazards: HazardManager = null
## 天气系统只读引用（寒潮湿滑配置查询；未绑定则零寒潮效果）。
var weather_system = null
## 本帧的长按 E 是否已被更高优先级的交互（修补危机 / 塞钱箱合闸）接管。
var _interaction_blocked := false
var _interaction_consumed: bool = false
var _interact_held := false
var _bail_reject_toast_shown_this_hold: bool = false
var portals: PortalNetwork
var portal_cooldown := 0.0
## 当前是否正在舀水（决定「舀水中」提示的显隐）。
var _bailing: bool = false
## 同格冲突（跳闸电箱 + 未修危机）时的玩家手动偏好目标（&"" 默认 / &"breaker" / &"hazard"）。
var _interact_preferred_kind: StringName = &""
## 上一次解析时的目标上下文签名；上下文变化时自动清空手动偏好，避免偏好泄漏到别处。
var _interact_context_key: String = ""

var _rect: ColorRect = null
var _label: Label = null
var _bail_label: Label = null

func apply_crew_card(card: Dictionary) -> void:
	CrewTraits.clear_pump_aura(form_traits, _flood)
	CrewTraits.clear_stat_aura(form_traits, _flood)
	_crew_stats = card.get("stats", {})
	visual_scale = _sanitize_visual_scale(card.get("visual_scale", 1.0))
	form_traits = CrewTraits.create_runtime(card.id, card.traits) if not card.is_empty() else null
	if _label != null and not card.is_empty():
		_label.text = card.short_tag
		_rect.color = Color.html(card.palette.primary)
	_update_overhead_anchors()
	sync_crew_auras()


static func _sanitize_visual_scale(value: Variant) -> float:
	if not (value is int or value is float):
		return 1.0
	var v: float = float(value)
	return v if (not is_nan(v) and not is_inf(v) and v > 0.0) else 1.0


## 当前角色卡身高倍率 × 通用视觉缩放倍率。
func get_visual_scale_factor() -> float:
	return maxf(visual_scale, 0.01) * visual_scale_mult


## 是否与 CompanionActor 共用同一套基准身高归一化（单位：像素）。
func get_base_visual_height() -> float:
	return get_cell_size() * REFERENCE_VISUAL_HEIGHT_RATIO * maxf(visual_scale, 0.01)


func get_rendered_visual_height() -> float:
	return get_base_visual_height() * visual_scale_mult


## 头顶状态气泡 / 台词气泡需要额外抬升的像素（随视觉缩放同步，避免挡脸）。
func get_overhead_bubble_lift() -> float:
	return maxf(0.0, get_rendered_visual_height() - get_base_visual_height())


## 通用状态接口：注册一条视觉缩放倍率修饰器（source_id 幂等覆盖，随事件效果到期/读档释放）。
func set_visual_scale_modifier(source_id: StringName, op: int, value: float) -> void:
	if source_id == &"":
		return
	_visual_scale_modifiers.set_modifier(source_id, &"captain_scale_mult", op, value, -1.0)
	_refresh_visual_scale_mult()


## 移除某来源的全部视觉缩放倍率修饰器（无残留时自动回到 1.0）。
func remove_visual_scale_modifiers_by_source(source_id: StringName) -> void:
	if _visual_scale_modifiers.remove_source(source_id) > 0:
		_refresh_visual_scale_mult()


func _refresh_visual_scale_mult() -> void:
	visual_scale_mult = _visual_scale_modifiers.evaluate(1.0, &"captain_scale_mult")


func _update_overhead_anchors() -> void:
	if _bail_label != null:
		_bail_label.position = Vector2(-_body_size.x * 0.5, BUBBLE_BASE_OFFSET_Y - get_overhead_bubble_lift())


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
	z_index = Z_LAYER.CREW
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


func bind_weather_system(weather) -> void:
	weather_system = weather


func _get_weather_slip_cfg() -> Dictionary:
	if weather_system != null and weather_system.has_method("get_cold_deck_slip_config"):
		var cfg: Variant = weather_system.call("get_cold_deck_slip_config")
		if cfg is Dictionary:
			return cfg as Dictionary
	return {}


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
func _is_mid_ladder_climb() -> bool:
	if _is_climbing_move or _is_falling:
		return true
	if CrewNavigator.is_open_ladder_foot(_grid, _cell) or CrewNavigator.is_open_ladder_cap(_grid, _cell):
		return true
	if _grid != null and _is_ladder_column(_cell.x) and absf(_current_row_float() - float(_cell.y)) > 0.01:
		return true
	return false


func hold_interact(delta: float) -> void:
	_interaction_consumed = false
	repair_held.emit(delta)
	_interact_held = true
	if _interaction_consumed:
		_bailing = false
		if _flood != null:
			_flood.clear_manual_bail()
	elif _flood != null:
		var interact_cell := get_interaction_cell()
		if not _is_mid_ladder_climb() and _flood.can_bail_at(interact_cell):
			var before := _flood.get_level_at(interact_cell)
			var rate := CrewTraits.work_rate(form_traits, _cell, _flood, &"bail", _crew_stats.get("bail_rate_mult", 1.0))
			_bailing = _flood.manual_bail(interact_cell, delta, rate)
			if _bailing:
				var drained_v: float = _flood.get_last_manual_bail_volume()
				water_bailed.emit(maxf(before - _flood.get_level_at(interact_cell), 0.0))
				if drained_v > 0.0:
					water_bailed_volume.emit(drained_v, rate)
			else:
				_flood.clear_manual_bail()
		else:
			_bailing = false
			_flood.clear_manual_bail()
			if _flood.get_level_at(interact_cell) > 0.0 and not _bail_reject_toast_shown_this_hold:
				_bail_reject_toast_shown_this_hold = true
				EventBus.event_toast.emit("需下到积水层舀水", &"bail_need_wet_floor")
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
	var context_key: String = _interact_context_signature(breaker_cell, best_hazard)
	if context_key != _interact_context_key:
		_interact_context_key = context_key
		_interact_preferred_kind = &""

	if breaker_cell.x >= 0 and best_hazard != null:
		var same_cell: bool = best_hazard.get_cell() == breaker_cell
		if same_cell:
			# 同格冲突：默认仍优先合闸，但玩家可按切换键锁定抢修/合闸之一，不会被电箱永久抢焦点。
			if _interact_preferred_kind == &"hazard":
				return _make_hazard_intent(best_hazard, true, breaker_cell)
			return _make_breaker_intent(breaker_cell, true, best_hazard)
		var breaker_center: Vector2 = _cell_center(breaker_cell)
		var hazard_center: Vector2 = _cell_center(best_hazard.get_cell())
		var dist_breaker: float = absf(body_center.x - breaker_center.x)
		var dist_hazard: float = absf(body_center.x - hazard_center.x)
		var tie_tolerance: float = BREAKER_TIE_TOLERANCE_RATIO * cell_size
		if absf(dist_breaker - dist_hazard) <= tie_tolerance or dist_breaker < dist_hazard:
			return _make_breaker_intent(breaker_cell)
		return _make_hazard_intent(best_hazard)

	if breaker_cell.x >= 0:
		return _make_breaker_intent(breaker_cell)
	if best_hazard != null:
		return _make_hazard_intent(best_hazard)
	if _flood != null and not _is_mid_ladder_climb():
		var pump_cell: Vector2i = _find_reachable_impaired_pump(interact_cell, body_center)
		if pump_cell.x >= 0:
			var imp: Dictionary = _flood.get_pump_impairment(pump_cell)
			var act: String = str(imp.get("action_label", "清理"))
			return {
				"kind": &"pump_clear",
				"cell": pump_cell,
				"label": "[E] %s" % act,
				"action": act,
				"target_name": str(imp.get("label", "")),
			}
	if _flood != null and not _is_mid_ladder_climb() and _flood.can_bail_at(interact_cell):
		return {
			"kind": &"bail",
			"cell": interact_cell,
			"label": "[E] 舀水",
		}
	return {}


func _find_reachable_impaired_pump(interact_cell: Vector2i, body_center: Vector2) -> Vector2i:
	if _flood == null:
		return Vector2i(-1, -1)
	var best: Vector2i = Vector2i(-1, -1)
	var best_dx := INF
	var best_cheb := 999
	var best_dist2 := INF
	for pump_cell: Vector2i in _flood.get_impaired_pump_cells():
		var d_interact: int = maxi(absi(pump_cell.x - interact_cell.x), absi(pump_cell.y - interact_cell.y))
		var d_cell: int = maxi(absi(pump_cell.x - _cell.x), absi(pump_cell.y - _cell.y))
		var cheb: int = mini(d_interact, d_cell)
		if cheb > FloodSystem.REACH_RADIUS:
			continue
		var pc: Vector2 = _cell_center(pump_cell)
		var dx: float = absf(body_center.x - pc.x)
		var dist2: float = body_center.distance_squared_to(pc)
		if best.x < 0 or dx < best_dx - 0.01 \
				or (absf(dx - best_dx) <= 0.01 and (cheb < best_cheb or (cheb == best_cheb and dist2 < best_dist2))):
			best = pump_cell
			best_dx = dx
			best_cheb = cheb
		best_dist2 = dist2
	return best


## 船长当前是否正在实际执行合闸：按住交互键、未被打断且当前交互意图锁定为故障电源/联锁盘。
## 返回锁定的合闸目标格；仅靠近站桩或未按住交互键时返回 Vector2i(-1, -1)。
func get_active_breaker_cell(hazards: HazardManager = null) -> Vector2i:
	if _interaction_blocked or not _interact_held or is_crew_slip_stunned():
		return Vector2i(-1, -1)
	var intent: Dictionary = resolve_interact_intent(hazards)
	if (intent.get("kind", &"none") as StringName) != &"breaker":
		return Vector2i(-1, -1)
	return intent.get("cell", Vector2i(-1, -1)) as Vector2i


## 同格存在未修危机与跳闸电箱时，按 Tab 在「抢修」与「合闸」之间切换当前锁定目标。
## 不同格或只有一个候选目标时保持既有空间仲裁，不改变行为。
func cycle_interact_target(hazards: HazardManager = null) -> Dictionary:
	if _interaction_blocked or _grid == null:
		return {}
	var active_hazards: HazardManager = hazards if hazards != null else _hazards
	var interact_cell: Vector2i = get_interaction_cell()
	var body_center: Vector2 = get_body_center()
	var breaker_cell: Vector2i = Vector2i(-1, -1)
	if _flood != null:
		breaker_cell = _flood.get_reachable_breaker_cell(interact_cell, body_center)
		if breaker_cell.x < 0 and interact_cell != _cell:
			breaker_cell = _flood.get_reachable_breaker_cell(_cell, body_center)
	var best_hazard: Interactable = _find_closest_reachable_hazard(active_hazards, interact_cell, _cell, body_center)
	if breaker_cell.x < 0 or best_hazard == null or best_hazard.get_cell() != breaker_cell:
		return resolve_interact_intent(active_hazards)
	_interact_context_key = _interact_context_signature(breaker_cell, best_hazard)
	var current: Dictionary = resolve_interact_intent(active_hazards)
	var current_kind: StringName = current.get("kind", &"none") as StringName
	_interact_preferred_kind = &"hazard" if current_kind == &"breaker" else &"breaker"
	return resolve_interact_intent(active_hazards)


## 当前手动偏好（自检只读）。
func get_interact_preferred_kind() -> StringName:
	return _interact_preferred_kind


func _interact_context_signature(breaker_cell: Vector2i, best_hazard: Interactable) -> String:
	var hazard_part: String = ""
	if best_hazard != null:
		var hc: Vector2i = best_hazard.get_cell()
		hazard_part = "%d:%d,%d:%d" % [best_hazard.get_instance_id(), hc.x, hc.y, int(best_hazard.get_kind() == &"leak")]
	return "%d,%d|%s" % [breaker_cell.x, breaker_cell.y, hazard_part]


## 执行空间意图仲裁选中的优先交互（合闸或修补危机），返回是否已接管本次长按 E。
func execute_prioritized_interact(delta: float, hazards: HazardManager = null) -> bool:
	var active_hazards: HazardManager = hazards if hazards != null else _hazards
	var intent: Dictionary = resolve_interact_intent(active_hazards)
	var kind: StringName = intent.get("kind", &"none") as StringName
	if kind != &"pump_clear" and _flood != null:
		_flood.release_pump_clear()
	match kind:
		&"breaker":
			if _flood == null:
				return false
			var base := float(_flood.get_value("breaker_reset_hold_sec"))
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
		&"pump_clear":
			if _flood == null:
				return false
			_flood.release_breaker_reset()
			var res: Dictionary = _flood.hold_pump_clear_near(get_body_center(), delta)
			if bool(res.get("held", false)):
				if bool(res.get("cleared", false)):
					CrewTraits.complete_work(form_traits)
				set_interaction_consumed(true)
				return true
			return false
		&"hazard":
			if _flood != null:
				_flood.release_breaker_reset()
			var target_cell: Vector2i = intent.get("cell", get_interaction_cell()) as Vector2i
			var rate := float(_crew_stats.get("repair_rate_mult", 1.0))
			rate *= 1.0 + CrewTraits.get_dry_work_repair_bonus(form_traits, _cell, _flood)
			rate = CrewTraits.work_rate(form_traits, _cell, _flood, &"repair", rate)
			var before := active_hazards.get_repairs() if active_hazards != null else 0
			if active_hazards != null and active_hazards.repair_hazard_at(target_cell, get_interaction_cell(), delta * rate):
				if active_hazards.get_repairs() > before:
					CrewTraits.complete_work(form_traits)
				set_interaction_consumed(true)
				return true
		_:
			if _flood != null:
				_flood.release_breaker_reset()
	return false


func get_portal_crossing_hint() -> String:
	if not _active or _interaction_blocked or _is_moving or _is_falling or is_crew_slip_stunned():
		return ""
	if portals == null or portals.partner_at(_cell) == PortalNetwork.NO_CELL:
		return ""
	return "[G] 穿过隙间"


func can_cross_portal_now() -> bool:
	if get_portal_crossing_hint() == "" or portal_cooldown > 0.0:
		return false
	if not is_processing() or not can_process():
		return false
	if _flood != null and _flood.has_method("get_phase") and _flood.get_phase() != GameCycle.Phase.NIGHT:
		return false
	if simulation_clock.is_valid() and float(simulation_clock.call(1.0)) <= 0.0:
		return false
	return true


func try_cross_portal() -> bool:
	if not can_cross_portal_now():
		return false
	return _cross_portal()


func _cross_portal() -> bool:
	if portals == null:
		return false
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
		# 同层有效站位 + 非屋顶：禁止隔屋顶/跨层维修；目标格自身可站立时也纳入。
		var stands: Array[Vector2i] = HullReach.get_repair_stand_cells(
			_grid, _ops, h_cell, HazardManager.REACH_RADIUS
		)
		if not stands.has(interact_cell) and not stands.has(cell):
			continue
		var d_interact: int = maxi(absi(h_cell.x - interact_cell.x), absi(h_cell.y - interact_cell.y))
		var d_cell: int = maxi(absi(h_cell.x - cell.x), absi(h_cell.y - cell.y))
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


func _make_breaker_intent(breaker_cell: Vector2i, can_switch: bool = false, hazard: Interactable = null) -> Dictionary:
	var action: String = "复位" if _flood.is_pump_cell_effective(breaker_cell) else "合闸"
	var target_name: String = _breaker_target_name(breaker_cell)
	var prompt: String = "[E] %s" % action
	if can_switch and hazard != null:
		var alt_action: String = "堵漏" if hazard.get_kind() == &"leak" else "修窗"
		prompt = "[E] %s · %s  [%s] 切换%s" % [action, target_name, INTERACT_SWITCH_KEY_LABEL, alt_action]
	return {
		"kind": &"breaker",
		"cell": breaker_cell,
		"label": prompt,
		"action": action,
		"target_name": target_name,
		"can_switch": can_switch,
		"switch_key": INTERACT_SWITCH_KEY_LABEL,
	}


func _make_hazard_intent(hazard: Interactable, can_switch: bool = false, breaker_cell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var action: String = "堵漏" if hazard.get_kind() == &"leak" else "修窗"
	var target_name: String = hazard.get_display_name()
	var prompt: String = "[E] %s" % action
	if can_switch and breaker_cell.x >= 0:
		var alt_action: String = "复位" if _flood != null and _flood.is_pump_cell_effective(breaker_cell) else "合闸"
		prompt = "[E] %s · %s  [%s] 切换%s" % [action, target_name, INTERACT_SWITCH_KEY_LABEL, alt_action]
	return {
		"kind": &"hazard",
		"hazard_kind": hazard.get_kind(),
		"cell": hazard.get_cell(),
		"label": prompt,
		"action": action,
		"target_name": target_name,
		"can_switch": can_switch,
		"switch_key": INTERACT_SWITCH_KEY_LABEL,
	}


func _breaker_target_name(breaker_cell: Vector2i) -> String:
	if _grid != null:
		var occupant_id: int = _grid.get_occupant_id_in_slot(breaker_cell, GridModel.SLOT_FLOOR_SOLID)
		if occupant_id != GridModel.NO_OCCUPANT:
			var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
			if occupant != null:
				var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
				if card != null and not card.display_name.is_empty():
					return card.display_name
	if _flood != null and _flood.is_pump_cell_effective(breaker_cell):
		return "抽水泵"
	return "配电箱"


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
	if active:
		_day_controllable = false
	if not _active:
		_day_controllable = false
		CrewTraits.clear_transient_slip_state(form_traits)
		_is_moving = false
		_is_climbing_move = false
		_is_falling = false
		_fall_velocity = Vector2.ZERO
		_climb_hold_dir = 0
		_day_path.clear()
		_bailing = false
		_interact_held = false
		_bail_reject_toast_shown_this_hold = false
		_interaction_consumed = false
		_interact_preferred_kind = &""
		_interact_context_key = ""
		if _flood != null:
			_flood.release_breaker_reset()
			_flood.release_pump_clear()
			_flood.clear_manual_bail()
		_update_bail_label()


func is_active() -> bool:
	return _active


## 是否允许白昼移动（夜间由 _active 控制）。
func set_day_controllable(enabled: bool) -> void:
	if enabled and not _day_controllable:
		_day_controllable = true
	if not enabled:
		_day_controllable = false
		_day_path.clear()


func is_day_controllable() -> bool:
	return _day_controllable


func is_controllable() -> bool:
	return _active or _day_controllable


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


func clear_day_path() -> void:
	_day_path.clear()


func has_day_path() -> bool:
	return not _day_path.is_empty()


## 白昼点击寻路：保存路径并沿格子邻接逐步移动。仅白天可控时生效。
func set_day_path(path: Array[Vector2i]) -> bool:
	_day_path.clear()
	if not _day_controllable:
		return false
	if path.size() > 1 and path[0] == _cell:
		for i: int in range(1, path.size()):
			_day_path.append(path[i])
	else:
		_day_path = path.duplicate()
	while not _day_path.is_empty() and _day_path[0] == _cell:
		_day_path.remove_at(0)
	return not _day_path.is_empty()


func _try_follow_day_path() -> bool:
	while not _day_path.is_empty() and _day_path[0] == _cell:
		_day_path.remove_at(0)
	if _day_path.is_empty():
		return false
	var next: Vector2i = _day_path[0]
	if not CrewNavigator.get_neighbors(_grid, _ops, _cell).has(next):
		_day_path.clear()
		return false
	return _begin_step_to(next, _is_climb_step(_cell, next))


## 白昼实体建造防卡死：把主角安全移位到最近的有效可站立格（逻辑格立即生效，视觉 0.18s 平滑过渡）。
func relocate_to_cell(cell: Vector2i) -> bool:
	if _grid == null or not _can_stand(cell):
		return false
	_stop_relocate_tween()
	var previous_position: Vector2 = position
	_cell = cell
	_target_cell = cell
	_is_moving = false
	_is_climbing_move = false
	_is_falling = false
	_fall_velocity = Vector2.ZERO
	_climb_hold_dir = 0
	_day_path.clear()
	var destination: Vector2 = _cell_to_position(cell)
	if is_inside_tree() and previous_position.distance_to(destination) > 1.0:
		position = previous_position
		_relocate_tween = create_tween()
		_relocate_tween.tween_property(self, "position", destination, 0.18) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		position = destination
	_set_cell(cell)
	return true


func _stop_relocate_tween() -> void:
	if _relocate_tween != null and _relocate_tween.is_valid():
		_relocate_tween.kill()
	_relocate_tween = null


func _finish_relocate_tween() -> void:
	if _relocate_tween == null:
		return
	if _relocate_tween.is_valid():
		_relocate_tween.kill()
		position = _cell_to_position(_cell)
	_relocate_tween = null


## 回到出生点并停下（进入白昼时用）。
func reset_to_spawn() -> void:
	_stop_relocate_tween()
	var target := _spawn_cell
	if _ops != null and not _can_stand(target):
		target = CrewNavigator.find_nearest_standable_cell(_grid, _ops, _cell)
		if target.x < 0:
			return
	_set_cell(target)
	_target_cell = target
	_is_moving = false
	_is_climbing_move = false
	_is_falling = false
	_fall_velocity = Vector2.ZERO
	_climb_hold_dir = 0
	position = _cell_to_position(_cell)


## 当前所在格是否仍是甲板 / 梯子 / 高架平台（极端异常掉进虚空时返回 false）。
func is_on_solid_cell() -> bool:
	return _can_stand(_cell)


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


func _input(event: InputEvent) -> void:
	if not is_processing() or not can_process() or not is_controllable() or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if key_event.ctrl_pressed or key_event.meta_pressed or key_event.alt_pressed:
		return
	if key_event.keycode == INTERACT_SWITCH_KEY:
		if _active and not _interaction_blocked:
			cycle_interact_target()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
		return
	if key_event.keycode == KEY_G:
		if try_cross_portal() and is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	match key_event.keycode:
		KEY_LEFT, KEY_A:
			clear_day_path()
			try_move(Vector2i(-1, 0))
		KEY_RIGHT, KEY_D:
			clear_day_path()
			try_move(Vector2i(1, 0))
		KEY_UP:
			clear_day_path()
			try_move(Vector2i(0, -1))
		KEY_W:
			# W 恒为向上攀爬/移动键：即使上方暂无可落脚点也由角色消费，绝不穿透触发建造工具切换。
			clear_day_path()
			try_move(Vector2i(0, -1))
		KEY_DOWN, KEY_S:
			clear_day_path()
			try_move(Vector2i(0, 1))
		_:
			return
	if is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()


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
			if _day_controllable and not _is_moving and not _day_path.is_empty():
				_try_follow_day_path()
			_advance_movement(delta)
	if _active and not _interaction_blocked and _is_repair_key_pressed() and not is_crew_slip_stunned():
		hold_interact(delta)
	else:
		_interact_held = false
		_bail_reject_toast_shown_this_hold = false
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
		var motion := CrewTraits.step_moving_segment(form_traits, segment, _cell, _flood, _get_weather_slip_cfg())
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
	return _is_ladder_cell(from) or _is_well_cell(from) or _is_ladder_cell(to) or _is_well_cell(to) or CrewNavigator.is_open_ladder_foot(_grid, from) or CrewNavigator.is_open_ladder_foot(_grid, to) or CrewNavigator.is_open_ladder_cap(_grid, from) or CrewNavigator.is_open_ladder_cap(_grid, to)


## 若持续按住上下方向键且下一步仍是有效爬梯步，自动衔接到下一格。
func _try_continue_climb() -> bool:
	if not is_controllable() or _grid == null or _is_moving or _is_falling:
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
	if not is_controllable() or _grid == null or _is_moving or _is_falling:
		return false
	if _get_held_climb_direction() != 0:
		return false
	var dir_x: int = _get_held_horizontal_direction()
	if dir_x == 0:
		return false
	return try_move(Vector2i(dir_x, 0))


## 尝试朝某个方向移动。返回是否真的触发了移动 / 吸附 / 离梯下落。
func try_move(direction: Vector2i) -> bool:
	if not is_controllable() or _grid == null or _is_falling:
		return false

	if _is_moving:
		if direction.x != 0 and direction.y == 0 and _is_climbing_move:
			return _try_ladder_horizontal_exit(signi(direction.x))
		if direction.y != 0 and direction.x == 0 and _is_climbing_move:
			return _try_reverse_climb(signi(direction.y))
		return false

	if direction.x != 0 and direction.y == 0:
		# 手动 A/D 与鼠标寻路共用 get_neighbors 口径：邻接格合法即可直接水平跨步
		# （含室内⇄露台、室内⇄挑台、开洞梯口⇄邻格地板/露台与高架平台跨步）。
		var horizontal_target: Vector2i = _horizontal_target(direction)
		if horizontal_target != _cell:
			return _begin_step_to(horizontal_target, false)
		# 梯上/高架无同层水平邻格时，仍保留原梯口吸附与半空松梯下落语义。
		if _is_on_ladder_context():
			return _try_ladder_horizontal_exit(signi(direction.x))
		return false

	if direction.y == 0:
		return false

	var target: Vector2i = _vertical_target(direction)
	if target == _cell or not _can_stand(target) or not _has_foot_support(target):
		return false

	return _begin_step_to(target, _is_climb_step(_cell, target))


func _begin_step_to(target: Vector2i, climbing: bool) -> bool:
	_finish_relocate_tween()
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
	_move_speed = CrewTraits.move_speed(_cell, _flood, speed, BASE_SPEED)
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


func get_cell_size() -> float:
	return float(_grid.cell_size) if _grid != null else 64.0


## 脚底中心（世界像素坐标），立绘缩放时以此锚点贴地不浮空。
func get_feet_center() -> Vector2:
	return position + Vector2(_body_size.x * 0.5, _body_size.y)


## 角色当前是否处于梯子 / 梯井 / 攀爬上下文中（包含未完全对齐地板的过渡状态）。
func _is_on_ladder_context() -> bool:
	if _is_climbing_move:
		return true
	if _is_ladder_cell(_cell) or _is_well_cell(_cell) or CrewNavigator.is_open_ladder_foot(_grid, _cell) or CrewNavigator.is_open_ladder_cap(_grid, _cell):
		return true
	if _is_ladder_column(_cell.x) and absf(_current_row_float() - float(_cell.y)) > 0.01:
		return true
	return false


## 在梯子 / 梯井 / 攀爬途中按下 A/D：
## 1. 若目标列同行附近（<= LADDER_FLOOR_SNAP_TOLERANCE）存在可站立楼层/平台，平滑吸附并走出；
## 2. 否则若横向非实心墙阻挡且下方存在可达地板/平台，松梯脱离并以轻度横向初速度下落；
## 3. 正对实心外墙/阻挡物或船外虚空时拒绝迈出，保持梯上即时攀爬响应。
## A/D 不授予额外一格的垂直攀爬能力：严禁跨整格吸附到上层楼板。
func _try_ladder_horizontal_exit(dir_x: int) -> bool:
	var col: int = _current_col_int()
	var target_col: int = col + dir_x
	if target_col < 0 or target_col >= _grid.width:
		return false

	var row_f: float = _current_row_float()
	# 1. 梯口楼层吸附容错（0.45 格内自动吸附对齐到最近可站立楼层或高架平台）。
	var best_snap: Vector2i = _find_floor_snap_target(col, target_col, row_f)
	if best_snap.x == target_col:
		return _begin_step_to(best_snap, false)

	var row: int = roundi(row_f)
	if not CrewNavigator.can_cross_edge(_ops, Vector2i(col, row), Vector2i(target_col, row)):
		return false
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


## 离梯横向踏入候选格的统一合法性检查：支撑面与 CrewNavigator 同源、无障碍、舱壁可通行。
func _can_ladder_exit_to(from_col: int, candidate: Vector2i) -> bool:
	if not _grid.is_in_bounds(candidate):
		return false
	if not _has_foot_support(candidate) or _is_horizontal_barrier(candidate):
		return false
	return CrewNavigator.can_cross_edge(_ops, Vector2i(from_col, candidate.y), candidate)


## 在目标列查找纵向偏移在容差内的最近可站立楼层或高架平台。
func _find_floor_snap_target(from_col: int, target_col: int, row_f: float) -> Vector2i:
	var best_dist: float = LADDER_FLOOR_SNAP_TOLERANCE + 0.001
	var best_cell: Vector2i = Vector2i(-1, 0)
	for r: int in range(-_grid.top_extent, _grid.height):
		var dist: float = absf(float(r) - row_f)
		if dist >= best_dist or dist > LADDER_FLOOR_SNAP_TOLERANCE:
			continue
		var candidate: Vector2i = Vector2i(target_col, r)
		if not _can_ladder_exit_to(from_col, candidate):
			continue
		best_dist = dist
		best_cell = candidate
	return best_cell


## 判断这一格是否属于实心墙体/不可横穿障碍（舷窗、未建船舱或阻挡型家具）。
func _is_horizontal_barrier(cell: Vector2i) -> bool:
	if not _grid.is_in_bounds(cell):
		return true
	var cell_type: int = _grid.get_cell_type(cell)
	if cell_type == GridModel.CellType.WINDOW or (_ops != null and not _ops.is_built_column_at(cell)):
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
## 若先撞到船壳或阻挡物，或直达网格底部仍只有虚空，返回 (-1, 0)。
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
		return _has_foot_support(cell)
	if _grid.get_cell_type(cell) == GridModel.CellType.FLOOR and _is_ground_row(cell.y):
		return _has_foot_support(cell)
	return false


func _horizontal_target(direction: Vector2i) -> Vector2i:
	var side := _cell + direction
	var neighbors := CrewNavigator.get_neighbors(_grid, _ops, _cell)
	if neighbors.has(side):
		return side
	for target in neighbors:
		if target.x == side.x:
			return target
	return _cell


func _vertical_target(direction: Vector2i) -> Vector2i:
	var neighbors := CrewNavigator.get_neighbors(_grid, _ops, _cell)
	var dir_y: int = signi(direction.y)
	if dir_y == 0:
		return _cell
	var target := _cell + Vector2i(0, dir_y)
	if neighbors.has(target):
		return target
	var preferred_side := _get_held_horizontal_direction()
	var best := _cell
	var best_gap: int = 999999
	for neighbor: Vector2i in neighbors:
		var gap: int = neighbor.y - _cell.y
		if dir_y > 0 and gap <= 0:
			continue
		if dir_y < 0 and gap >= 0:
			continue
		var distance: int = absi(gap)
		if distance > best_gap:
			continue
		if distance == best_gap and preferred_side != 0 and neighbor.x != _cell.x + preferred_side:
			continue
		best = neighbor
		best_gap = distance
	return best


func _is_ladder_column(column: int) -> bool:
	for row: int in _ladder_rows:
		if _grid.is_ladder(Vector2i(column, row)):
			return true
	return false


func _is_well_cell(cell: Vector2i) -> bool:
	return CrewNavigator.is_well_cell(_grid, _ops, cell)


func _is_ladder_cell(cell: Vector2i) -> bool:
	return CrewNavigator.is_ladder_cell(_grid, cell)


func _can_stand(cell: Vector2i) -> bool:
	return CrewNavigator.can_stand(_grid, _ops, cell)


## 手动移动脚底支撑判定：与 CrewNavigator 完全同源（含拆板位平台 / 挑高区平台）。
func _has_foot_support(cell: Vector2i) -> bool:
	return CrewNavigator.is_walkable_support(_grid, _ops, cell)


## 这一格上的移动速度倍率（高架平台恒为原速）。
func _speed_multiplier(cell: Vector2i) -> float:
	if _grid.is_platform(cell) or _grid.is_cantilever(cell) \
			or (_ops != null and _ops.is_roof_cell(cell)):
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
	_update_overhead_anchors()


## 「舀水中」提示只跟随当前交互状态，视图零状态。
func _update_bail_label() -> void:
	if _bail_label != null:
		_bail_label.visible = _bailing

func export_state() -> Dictionary:
	return {"cell": [_cell.x, _cell.y], "position": [position.x, position.y],
		"target": [_target_cell.x, _target_cell.y], "moving": _is_moving, "climb": _is_climbing_move,
		"fall": _is_falling, "landing": [_fall_target_cell.x, _fall_target_cell.y],
		"velocity": [_fall_velocity.x, _fall_velocity.y], "speed": _move_speed,
		"portal_cooldown": portal_cooldown, "visual_scale_mult": visual_scale_mult,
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
	if data.has("visual_scale_mult"):
		visual_scale_mult = float(data.get("visual_scale_mult", 1.0))
	_update_overhead_anchors()
	_interact_held = false
	_bail_reject_toast_shown_this_hold = false
	_interact_preferred_kind = &""
	_interact_context_key = ""
	CrewTraits.restore_streaks(form_traits, data.get("streaks", []))
	var slips: Variant = data.get("slips", [])
	if form_traits != null and slips is Array:
		for i: int in mini(form_traits.slip_chips.size(), slips.size()):
			var timing: Variant = slips[i]
			if timing is Array and timing.size() == 3:
				form_traits.slip_chips[i].wet_run_timer = float(timing[0])
				form_traits.slip_chips[i].stun_remaining = float(timing[1])
				form_traits.slip_chips[i].cooldown_remaining = float(timing[2])
