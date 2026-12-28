class_name CrewSystem
extends RefCounted

const HullReach = preload("res://core/hull_reachability.gd")
const EmergencyCommandSys = preload("res://core/emergency_command_system.gd")
## 完全数据驱动的角色招募、三档协同指令、词条芯片调度与黎明战报核心（零视图依赖、零角色硬编码）。
##
## 职责边界：
## - 读取 CrewCardRegistry 提供的标准角色卡（默认自机 + 可招募同伴池），严禁硬编码具体角色 ID；
## - 甲板只决定槽位，事件确认后显式招募。
## - 黑夜阶段按三档全局指令（AUTO / REPAIR / BAIL）调度所有同伴：
##   使用 CrewNavigator 过滤封闭密室、防扎堆避让自机与其他同伴、读取角色卡 stats 与 CrewTraits 芯片执行协同；
## - 按 card_id 实时记录当夜协作贡献（修补、舀水、合闸、打滑），在 SUMMARY 黎明结算输出中文战报，入夜/次日清零；
## - 白昼建造/砌隔墙覆盖同伴格时自动将同伴迁移至最近可达合法站立格。

enum CrewStance {
	AUTO = 0,
	REPAIR = 1,
	BAIL = 2,
}

const STANCE_AUTO: StringName = &"auto"
const STANCE_REPAIR: StringName = &"repair"
const STANCE_BAIL: StringName = &"bail"

const STANCE_NAMES: Dictionary = {
	CrewStance.AUTO: STANCE_AUTO,
	CrewStance.REPAIR: STANCE_REPAIR,
	CrewStance.BAIL: STANCE_BAIL,
}

const STANCE_LABELS: Dictionary = {
	CrewStance.AUTO: "自主协防",
	CrewStance.REPAIR: "全力抢修",
	CrewStance.BAIL: "专职排水",
}

## 单同伴职责覆写档位（4 档单态循环：跟全局 -> 专抢修 -> 专排水 -> 自主防 -> 跟全局）。
const OVERRIDE_FOLLOW_GLOBAL: String = "FOLLOW_GLOBAL"
const OVERRIDE_REPAIR_ONLY: String = "REPAIR_ONLY"
const OVERRIDE_BAIL_ONLY: String = "BAIL_ONLY"
const OVERRIDE_AUTO_DEFEND: String = "AUTO_DEFEND"

const OVERRIDE_CYCLE_ORDER: Array[String] = [
	OVERRIDE_FOLLOW_GLOBAL,
	OVERRIDE_REPAIR_ONLY,
	OVERRIDE_BAIL_ONLY,
	OVERRIDE_AUTO_DEFEND,
]

const OVERRIDE_LABELS: Dictionary = {
	OVERRIDE_FOLLOW_GLOBAL: "跟全局",
	OVERRIDE_REPAIR_ONLY: "专抢修",
	OVERRIDE_BAIL_ONLY: "专排水",
	OVERRIDE_AUTO_DEFEND: "自主防",
}

## 全局三档指令循环快捷键：因 KEY_Q 已被 BuildController 占用为白昼「扩建甲板」，
## 选用全阶段无冲突的 KEY_C（Crew / Command）。
const STANCE_CYCLE_KEY: Key = KEY_C
const STANCE_CYCLE_KEY_LABEL: String = "C"

const ACTION_IDLE: StringName = &"idle"
const ACTION_MOVING: StringName = &"moving"
const ACTION_REPAIR: StringName = &"repair"
const ACTION_BAIL: StringName = &"bail"
const ACTION_BREAKER: StringName = &"breaker"
const ACTION_CLEAR_PUMP: StringName = &"pump_clear"

## 定时重评目标间隔（秒）。
const RETARGET_INTERVAL_SEC: float = 0.75
const HAZARD_PATH_SHORTLIST := 3
const DAY_PATROL_SAMPLE_SIZE := 4
## AUTO 模式下触发舀水的最低水位阈值（%）。
const AUTO_BAIL_THRESHOLD: float = 20.0
## 白昼无任务时的轻度巡舱节奏与移速。
const DAY_PATROL_WAIT_SEC: float = 1.2
const DAY_PATROL_RETRY_SEC: float = 0.8
const DAY_PATROL_SPEED_MULT: float = 0.62
## 基准移动速度（与 Player.BASE_SPEED 保持一致）。
const BASE_MOVE_SPEED: float = 220.0
const SNAPSHOT_VERSION: int = 3
var forms := CrewForms.new()


func captain_form_prefix() -> String:
	return str(_captain_card.get("form_art_key", ""))


## 指令与抢修任务优先于诱灯。
var _lured_member: StringName = &""
var _lure_speed := 1.0


func set_lure(member: StringName = &"", speed_mult: float = 1.0) -> void:
	_lured_member = member
	_lure_speed = clampf(speed_mult, 0.1, 1.0)


func lure_multiplier(member: CompanionState) -> float:
	if member.card_id == _lured_member and member.task_kind in [ACTION_IDLE, ACTION_BAIL] and member.command_task_kind == &"":
		return _lure_speed
	return 1.0


## 单个在编同伴的纯逻辑运行态。
class CompanionState:
	extends RefCounted

	var card: Dictionary = {}
	var card_id: StringName = &""
	var display_name: String = ""
	var short_tag: String = ""
	var cell: Vector2i = Vector2i.ZERO
	var world_pos: Vector2 = Vector2.ZERO
	var path: Array[Vector2i] = []
	var action: StringName = &"idle"
	var action_progress: float = 0.0
	var task_kind: StringName = &"idle"
	var target_cell: Vector2i = Vector2i(-1, -1)
	var target_stand_cell: Vector2i = Vector2i(-1, -1)
	var target_hazard: Interactable = null
	var target_compartment_id: int = -1
	var last_move_speed: float = 0.0
	var portal_cooldown := 0.0
	var trait_runtime: CrewTraits.RuntimeState = null
	var same_cell_slot_index: int = 0
	var same_cell_slot_count: int = 1
	var patrol_wait: float = 0.0
	var command_task_kind: StringName = &""
	var command_preposition: bool = false
	var command_commit_key: String = ""

	func get_stat(key: String, fallback: float) -> float:
		var stats: Dictionary = card.get("stats", {}) as Dictionary
		return float(stats.get(key, fallback))

	func get_move_speed_mult() -> float:
		return get_stat("move_speed_mult", float(CrewCardRegistry.CREW_DEFAULT_STATS["move_speed_mult"]))

	func get_repair_rate_mult() -> float:
		return get_stat("repair_rate_mult", float(CrewCardRegistry.CREW_DEFAULT_STATS["repair_rate_mult"]))

	func get_bail_rate_mult() -> float:
		return get_stat("bail_rate_mult", float(CrewCardRegistry.CREW_DEFAULT_STATS["bail_rate_mult"]))

	func get_breaker_reset_sec() -> float:
		return get_stat("breaker_reset_sec", float(CrewCardRegistry.CREW_DEFAULT_STATS["breaker_reset_sec"]))

	func is_pump_aura_active() -> bool:
		return trait_runtime != null and absf(CrewTraits.get_net_pump_efficiency_delta(trait_runtime)) > CrewTraits.TIME_EPSILON

	func get_active_pump_aura_bonus() -> float:
		return CrewTraits.get_net_pump_efficiency_delta(trait_runtime) if trait_runtime != null else 0.0

	func get_pump_aura_style() -> StringName:
		return CrewTraits.get_pump_efficiency_aura_style(trait_runtime)

	func is_slip_stunned() -> bool:
		return trait_runtime != null and trait_runtime.is_slip_stunned()

	func get_slip_stun_remaining() -> float:
		return trait_runtime.get_slip_stun_remaining() if trait_runtime != null else 0.0

	func get_slip_cooldown_remaining() -> float:
		return trait_runtime.get_slip_cooldown_remaining() if trait_runtime != null else 0.0

	func get_wet_run_timer() -> float:
		return trait_runtime.get_wet_run_timer() if trait_runtime != null else 0.0

	func get_night_slip_count() -> int:
		return trait_runtime.night_slip_count if trait_runtime != null else 0

	func is_water_phobia_active() -> bool:
		return trait_runtime != null and trait_runtime.is_water_phobia_active


var _grid: GridModel = null
var _ops: M2DeckOps = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _player: Player = null
var _registry: CrewCardRegistry = null

var _captain_card: Dictionary = {}
var _captain_id: StringName = &""
var _configured_captain_id: Variant
var _initial_deck_columns: int = 0
var _stance: int = CrewStance.AUTO
var _phase: int = GameCycle.Phase.DAY
var _retarget_timer: float = 0.0
var portals: PortalNetwork
var _portal_revision := 0

var _companions: Array[CompanionState] = []
var _recruited_ids: Dictionary = {}
var synergies := SynergySystem.new()
## 空槽随甲板重算，撤销扩建不遣散已登船成员。
var _legacy_cell_slots := 0
var _max_slots := 0
var _thresholds: Array[int] = []
var _debug_unlock_all: bool = false
var _last_player_breaker_cell: Vector2i = Vector2i(-1, -1)
## 单同伴独立职责覆写：card_id (String) -> OVERRIDE_*
var _stance_overrides: Dictionary = {}
## 当夜同伴协作贡献统计：card_id (StringName) -> Dictionary
var _night_contributions: Dictionary = {}
## 全航程全部同伴累计实际舀水排出体积（vol/格），随船员快照持久化，读档按值恢复不重放累加。
var total_bail_vol_run: float = 0.0
var _day_patrol_serial: int = 0
var _assignment_maps: Dictionary = {}
var _nav := CrewNavigator.StepCache.new()
var _assignment_active := false
var _bail_candidates: Dictionary = {}
var _command_sys = null
var _weather = null
var _command_retarget_pending: bool = false
var _crew_breaker_actor_id: int = 0
var _crew_breaker_step_serial: int = 0
var _crew_in_advance_batch: bool = false


## 初始化船员协同核心。若不传 registry，默认从 res://data/crew/ 加载。
func setup(
	grid: GridModel,
	ops: M2DeckOps,
	flood: FloodSystem,
	hazards: HazardManager,
	player: Player = null,
	registry: CrewCardRegistry = null,
	captain_id: StringName = &"",
	configured_captain_id: Variant = null,
	slot_rules: Dictionary = {}
) -> bool:
	if grid == null or ops == null:
		push_error("CrewSystem: setup 需要有效的 GridModel 与 M2DeckOps")
		return false
	_grid = grid
	_ops = ops
	configure_slots(ConfigLoader.load_dict("res://data/voyage_config.json").crew_slots if slot_rules.is_empty() else slot_rules)
	_flood = flood
	_hazards = hazards
	_player = player
	if registry != null:
		_registry = registry
	else:
		_registry = CrewCardRegistry.new()
		_registry.load_from_file()

	_configured_captain_id = configured_captain_id
	var chosen := _registry.get_card(captain_id)
	_set_captain(chosen if chosen.get("playable_captain", false) else get_default_captain_card())
	if not forms.load_cards():
		push_error("Invalid evolution cards")
	if _hazards != null:
		_hazards.repair_domain = _flood
	if _flood != null:
		_flood.owner_present = is_onboard
	_initial_deck_columns = _ops.get_total_deck_columns()
	_stance = CrewStance.AUTO
	_phase = GameCycle.Phase.DAY
	_retarget_timer = 0.0
	_companions.clear()
	_recruited_ids.clear()
	_stance_overrides.clear()
	_night_contributions.clear()

	synergies.load_cards()
	refresh_synergies()
	_command_sys = EmergencyCommandSys.new()
	_command_sys.setup(self, _grid, _ops, _flood, _hazards, _player, slot_rules.get("_emergency_command_config", {}))
	_connect_bus()
	return true


## 断开所有 EventBus 订阅并清理光环修饰器（RefCounted 销毁前必须调用）。
func dispose() -> void:
	synergies.clear_effects()
	forms.events = null
	if _player != null and is_instance_valid(_player):
		_player.apply_crew_card({})
	if _flood != null:
		_flood.owner_present = Callable()
	for comp: CompanionState in _companions:
		CrewTraits.clear_pump_aura(comp.trait_runtime, _flood)
		CrewTraits.clear_stat_aura(comp.trait_runtime, _flood)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.furniture_crushed.is_connected(_on_nav_crushed):
		EventBus.furniture_crushed.disconnect(_on_nav_crushed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if EventBus.crew_stance_cycle_requested.is_connected(_on_stance_cycle_requested):
		EventBus.crew_stance_cycle_requested.disconnect(_on_stance_cycle_requested)
	if EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.disconnect(_on_hazard_spawned)
	if EventBus.breaker_tripped.is_connected(_on_power_or_topology_changed):
		EventBus.breaker_tripped.disconnect(_on_power_or_topology_changed)
	if EventBus.breaker_reset.is_connected(_on_power_or_topology_changed):
		EventBus.breaker_reset.disconnect(_on_power_or_topology_changed)
	if EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.disconnect(_on_compartment_topology_changed)


func _connect_bus() -> void:
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)
	if not EventBus.furniture_crushed.is_connected(_on_nav_crushed):
		EventBus.furniture_crushed.connect(_on_nav_crushed)
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)
	if not EventBus.crew_stance_cycle_requested.is_connected(_on_stance_cycle_requested):
		EventBus.crew_stance_cycle_requested.connect(_on_stance_cycle_requested)
	if not EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.connect(_on_hazard_spawned)
	if not EventBus.breaker_tripped.is_connected(_on_power_or_topology_changed):
		EventBus.breaker_tripped.connect(_on_power_or_topology_changed)
	if not EventBus.breaker_reset.is_connected(_on_power_or_topology_changed):
		EventBus.breaker_reset.connect(_on_power_or_topology_changed)
	if not EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.connect(_on_compartment_topology_changed)


# —— 只读查询与配置 ——

func get_registry() -> CrewCardRegistry:
	return _registry


func get_default_captain_card() -> Dictionary:
	return _registry.get_default_captain_card(_configured_captain_id)


func _set_captain(card: Dictionary) -> void:
	_captain_card = card
	_captain_id = card.get("id", &"")
	if _player != null:
		_player.apply_crew_card(card)


func get_captain_card() -> Dictionary:
	return _captain_card.duplicate(true)


func get_captain_id() -> StringName:
	return _captain_id


## 通用状态效果桥接：把船长视觉缩放倍率修饰器转发给主控实体（source_id 幂等覆盖）。
func set_captain_scale_mult_modifier(source_id: StringName, op: int, value: float) -> void:
	if _player != null and is_instance_valid(_player):
		_player.set_visual_scale_modifier(source_id, op, value)


## 移除某来源施加在船长身上的视觉缩放倍率修饰器（到期/读档/清场时调用）。
func remove_captain_scale_mult_modifier(source_id: StringName) -> void:
	if _player != null and is_instance_valid(_player):
		_player.remove_visual_scale_modifiers_by_source(source_id)


func get_initial_deck_columns() -> int:
	return _initial_deck_columns


## 当前相对初始船体的净扩建甲板列数（所有楼层累计，不低于 0）。
func get_net_expanded_columns() -> int:
	if _ops == null:
		return 0
	return maxi(_ops.get_total_deck_columns() - _initial_deck_columns, 0)


## 是否已建成任意二层及以上甲板（deck_index >= 1）。
func has_upper_deck() -> bool:
	if _ops == null:
		return false
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		if deck.index >= 1 and not _ops.get_built_columns(deck.index).is_empty():
			return true
	return false


func get_companions() -> Array[CompanionState]:
	return _companions


func get_phase() -> int:
	return _phase


func clear_member_command_state(comp: CompanionState) -> void:
	if _command_sys != null:
		_command_sys.clear_member_marker(comp)


func bind_weather_system(weather) -> void:
	_weather = weather
	if _command_sys != null:
		_command_sys.bind_weather(weather)


const HIGH_DECK_LOOKOUT_MIN_INDEX: int = 2
const HIGH_DECK_LOOKOUT_VISION_BONUS: int = 2


## 当前生效的同伴自主视野限制；未绑定天气系统或非受限天气返回空字典（原版行为）。
## 若满足 3F+ 高阁瞭望条件，自主索敌半径自动额外 +2 格。
func _get_vision_limit() -> Dictionary:
	var state: Dictionary = get_effective_fog_vision_state()
	if not bool(state.get("active", false)):
		return {}
	return {
		"active": true,
		"radius_cells": int(state.get("effective_radius_cells", 0)),
		"base_radius_cells": int(state.get("base_radius_cells", 0)),
		"lookout_bonus": int(state.get("lookout_bonus", 0)),
		"lookout_active": bool(state.get("lookout_active", false)),
		"same_compartment_always_visible": bool(state.get("same_compartment_always_visible", true)),
		"fog_visual_intensity": float(state.get("fog_visual_intensity", 0.0)),
	}


## 只读查询：当前浓雾视野状态（基础半径、高阁瞭望加成、最终半径、是否触发瞭望）。
func get_effective_fog_vision_state() -> Dictionary:
	if _weather == null or not _weather.has_method("get_crew_vision_limit"):
		return {
			"active": false,
			"base_radius_cells": 0,
			"lookout_bonus": 0,
			"effective_radius_cells": 0,
			"lookout_active": false,
			"same_compartment_always_visible": true,
			"fog_visual_intensity": 0.0,
		}
	var raw: Variant = _weather.call("get_crew_vision_limit")
	if not (raw is Dictionary):
		return {
			"active": false,
			"base_radius_cells": 0,
			"lookout_bonus": 0,
			"effective_radius_cells": 0,
			"lookout_active": false,
			"same_compartment_always_visible": true,
			"fog_visual_intensity": 0.0,
		}
	var limit: Dictionary = raw as Dictionary
	var base_radius: int = int(limit.get("radius_cells", 0))
	if not bool(limit.get("active", false)) or base_radius < 1:
		return {
			"active": false,
			"base_radius_cells": 0,
			"lookout_bonus": 0,
			"effective_radius_cells": 0,
			"lookout_active": false,
			"same_compartment_always_visible": bool(limit.get("same_compartment_always_visible", true)),
			"fog_visual_intensity": float(limit.get("fog_visual_intensity", 0.0)),
		}
	var lookout_active: bool = _is_high_deck_lookout_active()
	var bonus: int = HIGH_DECK_LOOKOUT_VISION_BONUS if lookout_active else 0
	return {
		"active": true,
		"base_radius_cells": base_radius,
		"lookout_bonus": bonus,
		"effective_radius_cells": base_radius + bonus,
		"lookout_active": lookout_active,
		"same_compartment_always_visible": bool(limit.get("same_compartment_always_visible", true)),
		"fog_visual_intensity": float(limit.get("fog_visual_intensity", 0.0)),
		"hide_distant_indicators": bool(limit.get("hide_distant_indicators", false)),
	}


## 玩家侧真实视野判定（仅用于浓雾遮蔽雾外精确危机与水位角标，不影响任何模拟逻辑）：
## 曼哈顿距离 <= 3 + lookout_bonus（船长提灯）或 <= effective_vision_radius（任一存活同伴）。
func is_cell_revealed_to_player(target_cell: Vector2i, captain_cell: Vector2i, state: Dictionary = {}) -> bool:
	var vis: Dictionary = state if not state.is_empty() else get_effective_fog_vision_state()
	if not bool(vis.get("active", false)) or not bool(vis.get("hide_distant_indicators", false)):
		return true
	var lookout_bonus: int = int(vis.get("lookout_bonus", 0))
	var captain_radius: int = 3 + lookout_bonus
	if absi(captain_cell.x - target_cell.x) + absi(captain_cell.y - target_cell.y) <= captain_radius:
		return true
	var comp_radius: int = int(vis.get("effective_radius_cells", 0))
	for comp: CompanionState in _companions:
		if comp == null or comp.cell.x < 0:
			continue
		if absi(comp.cell.x - target_cell.x) + absi(comp.cell.y - target_cell.y) <= comp_radius:
			return true
	return false


func get_player_revealed_cells(candidate_cells: Array, captain_cell: Vector2i) -> Dictionary:
	var vis: Dictionary = get_effective_fog_vision_state()
	var out: Dictionary = {}
	if not bool(vis.get("active", false)) or not bool(vis.get("hide_distant_indicators", false)):
		for c_var: Variant in candidate_cells:
			out[c_var] = true
		return out
	for c_var: Variant in candidate_cells:
		if c_var is Vector2i and is_cell_revealed_to_player(c_var as Vector2i, captain_cell, vis):
			out[c_var] = true
	return out


func get_player_revealed_compartments(captain_cell: Vector2i) -> Dictionary:
	var vis: Dictionary = get_effective_fog_vision_state()
	var out: Dictionary = {}
	if _flood == null:
		return out
	if not bool(vis.get("active", false)) or not bool(vis.get("hide_distant_indicators", false)):
		for comp_obj: FloodSystem.Compartment in _flood.get_compartments():
			out[comp_obj.id] = true
		return out
	for comp_obj: FloodSystem.Compartment in _flood.get_compartments():
		for cell: Vector2i in comp_obj.cells:
			if is_cell_revealed_to_player(cell, captain_cell, vis):
				out[comp_obj.id] = true
				break
	return out


## 高阁破雾瞭望判定（数据驱动，零设施 ID 硬编码）：
## 1. 全船存在位于 deck_index >= 2（含 3F 屋顶/挑台）且卡片 open_sky_only == true 的已建设施；或
## 2. 船长或任一存活同伴当前位于 deck_index >= 2。
func _is_high_deck_lookout_active() -> bool:
	if _grid == null:
		return false
	if _player != null and _grid.deck_index(_player.get_grid_cell().y) >= HIGH_DECK_LOOKOUT_MIN_INDEX:
		return true
	for comp: CompanionState in _companions:
		if comp != null and _grid.deck_index(comp.cell.y) >= HIGH_DECK_LOOKOUT_MIN_INDEX:
			return true
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if occ == null:
			continue
		var card: BlockDefinition = _grid.block_rules.get(occ.block_type) as BlockDefinition
		if card == null or not card.open_sky_only:
			continue
		if _grid.deck_index(occ.origin.y) >= HIGH_DECK_LOOKOUT_MIN_INDEX:
			return true
	return false


func _get_weather_slip_cfg() -> Dictionary:
	if _weather == null or not _weather.has_method("get_cold_deck_slip_config"):
		return {}
	var cfg: Variant = _weather.call("get_cold_deck_slip_config")
	return cfg as Dictionary if cfg is Dictionary else {}


func _is_cell_visible_to(comp: CompanionState, target_cell: Vector2i, vision: Dictionary) -> bool:
	if vision.is_empty():
		return true
	if _flood != null and bool(vision.get("same_compartment_always_visible", true)):
		var a_id: int = _flood.get_compartment_id_for_cell(comp.cell)
		var b_id: int = _flood.get_compartment_id_for_cell(target_cell)
		if a_id >= 0 and a_id == b_id:
			return true
	var dist: int = absi(comp.cell.x - target_cell.x) + absi(comp.cell.y - target_cell.y)
	return dist <= int(vision.get("radius_cells", 0))


func _is_compartment_visible_to(comp: CompanionState, compartment: FloodSystem.Compartment, vision: Dictionary) -> bool:
	if vision.is_empty():
		return true
	if _flood != null and bool(vision.get("same_compartment_always_visible", true)) and _flood.get_compartment_id_for_cell(comp.cell) == compartment.id:
		return true
	var radius: int = int(vision.get("radius_cells", 0))
	for c: Vector2i in compartment.cells:
		if absi(comp.cell.x - c.x) + absi(comp.cell.y - c.y) <= radius:
			return true
	return false


func configure_emergency_commands(cfg: Dictionary) -> void:
	if _command_sys != null:
		_command_sys.configure(cfg)


func set_compound_command_mode(enabled: bool) -> void:
	if _command_sys != null:
		_command_sys.set_manual_compound(enabled)


func set_command_external_warnings_provider(cb: Callable) -> void:
	if _command_sys != null:
		_command_sys.set_external_warnings_provider(cb)


func submit_emergency_command(kind: String, target: Variant = null, stage_only: bool = false) -> Dictionary:
	if _command_sys == null:
		return {"ok": false, "message": "应急指挥系统未初始化"}
	return _command_sys.submit(kind, target, stage_only)


func request_emergency_command(kind: String, target: Variant = null, stage_only: bool = false) -> Dictionary:
	return submit_emergency_command(kind, target, stage_only)


func issue_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	return submit_emergency_command(kind, target, false)


func stage_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	return submit_emergency_command(kind, target, true)


func commit_emergency_command_draft() -> Dictionary:
	if _command_sys == null:
		return {"ok": false, "message": "应急指挥系统未初始化"}
	return _command_sys.commit_draft()


func cancel_emergency_command_draft() -> void:
	if _command_sys != null:
		_command_sys.cancel_draft()


func get_emergency_command_status() -> Dictionary:
	return _command_sys.get_status() if _command_sys != null else {}


func get_command_status() -> Dictionary:
	return get_emergency_command_status()


func get_emergency_command_members() -> Array[String]:
	return _command_sys.get_command_members() if _command_sys != null else []


func preview_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	return _command_sys.preview(kind, target) if _command_sys != null else {"ok": false, "estimated_count": 0}


func clear_emergency_commands() -> void:
	if _command_sys != null:
		_command_sys.clear_active(false)
		_command_sys.cancel_draft()
	_command_retarget_pending = true
	_retarget_timer = 0.0


func export_emergency_command_state() -> Dictionary:
	return _command_sys.export_state() if _command_sys != null else {}


func import_emergency_command_state(data: Dictionary) -> void:
	if _command_sys != null:
		_command_sys.import_state(data)


func get_command_highlight_info() -> Dictionary:
	return _command_sys.get_highlight_info() if _command_sys != null else {}


func get_companion_count() -> int:
	return _companions.size()


func get_companion(card_id: StringName) -> CompanionState:
	for comp: CompanionState in _companions:
		if comp.card_id == card_id:
			return comp
	return null


func has_recruited(card_id: StringName) -> bool:
	return _recruited_ids.has(card_id)


func get_stance() -> int:
	return _stance


func get_stance_name() -> StringName:
	return STANCE_NAMES.get(_stance, STANCE_AUTO) as StringName


func get_stance_label() -> String:
	return str(STANCE_LABELS.get(_stance, "自主协防"))


static func stance_label_for_name(stance_name: StringName) -> String:
	match stance_name:
		STANCE_REPAIR:
			return str(STANCE_LABELS[CrewStance.REPAIR])
		STANCE_BAIL:
			return str(STANCE_LABELS[CrewStance.BAIL])
		_:
			return str(STANCE_LABELS[CrewStance.AUTO])


## 切换全局三档协同指令并广播 EventBus.crew_stance_changed。
func set_stance(new_stance: int) -> void:
	var clamped: int = posmod(new_stance, 3)
	if clamped == _stance:
		return
	_stance = clamped
	_retarget_timer = 0.0
	EventBus.crew_stance_changed.emit(get_stance_name())


## 循环切换三档协同指令（AUTO -> REPAIR -> BAIL -> AUTO）。
func cycle_stance() -> void:
	set_stance((_stance + 1) % 3)


## 单同伴职责覆写展示文案。
static func override_stance_label(override_stance: String) -> String:
	return str(OVERRIDE_LABELS.get(override_stance, "跟全局"))


static func _normalize_override_stance(override_stance: String) -> String:
	var normalized: String = str(override_stance).strip_edges().to_upper()
	if OVERRIDE_CYCLE_ORDER.has(normalized):
		return normalized
	return OVERRIDE_FOLLOW_GLOBAL


func _global_stance_as_effective() -> String:
	match _stance:
		CrewStance.REPAIR:
			return OVERRIDE_REPAIR_ONLY
		CrewStance.BAIL:
			return OVERRIDE_BAIL_ONLY
		_:
			return OVERRIDE_AUTO_DEFEND


func _effective_to_crew_stance(effective_stance: String) -> int:
	match effective_stance:
		OVERRIDE_REPAIR_ONLY:
			return CrewStance.REPAIR
		OVERRIDE_BAIL_ONLY:
			return CrewStance.BAIL
		_:
			return CrewStance.AUTO


## 查询指定同伴当前覆写职责（默认 FOLLOW_GLOBAL）。
func get_member_override_stance(card_id: String) -> String:
	var key: String = str(card_id).strip_edges()
	if key == "":
		return OVERRIDE_FOLLOW_GLOBAL
	return str(_stance_overrides.get(key, OVERRIDE_FOLLOW_GLOBAL))


## 设置指定同伴独立覆写职责，并立即触发重评与信号通知。
func set_member_override_stance(card_id: String, override_stance: String) -> void:
	var key: String = str(card_id).strip_edges()
	if key == "":
		return
	var raw_upper: String = str(override_stance).strip_edges().to_upper()
	if not OVERRIDE_CYCLE_ORDER.has(raw_upper):
		push_warning("CrewSystem: 无效的单同伴职责覆写 %s" % override_stance)
		return
	var prev: String = get_member_override_stance(key)
	if raw_upper == OVERRIDE_FOLLOW_GLOBAL:
		_stance_overrides.erase(key)
	else:
		_stance_overrides[key] = raw_upper
	if prev == raw_upper:
		return
	_retarget_timer = 0.0
	EventBus.crew_member_override_changed.emit(StringName(key), raw_upper)


## 按 FOLLOW_GLOBAL -> REPAIR_ONLY -> BAIL_ONLY -> AUTO_DEFEND -> FOLLOW_GLOBAL 确定性循环切换单同伴职责。
func cycle_member_override_stance(card_id: String) -> String:
	var key: String = str(card_id).strip_edges()
	if key == "":
		return OVERRIDE_FOLLOW_GLOBAL
	var current: String = get_member_override_stance(key)
	var idx: int = OVERRIDE_CYCLE_ORDER.find(current)
	var next_idx: int = (idx + 1) % OVERRIDE_CYCLE_ORDER.size() if idx >= 0 else 0
	var next_stance: String = OVERRIDE_CYCLE_ORDER[next_idx]
	set_member_override_stance(key, next_stance)
	return next_stance


## 查询指定同伴当前生效职责：FOLLOW_GLOBAL 跟随全局指令，否则返回其独立覆写职责。
func get_member_effective_stance(card_id: String) -> String:
	var ov: String = get_member_override_stance(card_id)
	if ov == OVERRIDE_FOLLOW_GLOBAL:
		return _global_stance_as_effective()
	return ov


## 显式设置阶段（测试或外部驱动用）。
func set_phase(new_phase: int) -> void:
	_phase = new_phase
	if _command_sys != null:
		if new_phase == GameCycle.Phase.NIGHT:
			_command_sys.start_night()
		else:
			_command_sys.reset_all()
	_command_retarget_pending = false
	if new_phase != GameCycle.Phase.NIGHT:
		if _player != null:
			CrewTraits.restore_streaks(_player.form_traits, [])
		for member in _companions:
			CrewTraits.restore_streaks(member.trait_runtime, [])
	refresh_synergies()
	if new_phase == GameCycle.Phase.NIGHT:
		_retarget_timer = 0.0
		_reset_night_contributions()
		relocate_displaced_companions()
		_sync_all_pump_auras()
	else:
		_retarget_timer = 0.0
		for comp: CompanionState in _companions:
			comp.path.clear()
			comp.action = ACTION_IDLE
			comp.action_progress = 0.0
			comp.task_kind = ACTION_IDLE
			comp.target_hazard = null
			comp.target_compartment_id = -1
			comp.patrol_wait = 0.0
			CrewTraits.clear_transient_slip_state(comp.trait_runtime)
		if _flood != null:
			_flood.release_crew_breaker_reset()
		if new_phase == GameCycle.Phase.DAY:
			_reset_night_contributions()
		_sync_all_pump_auras()
		if new_phase == GameCycle.Phase.SUMMARY:
			EventBus.dawn_crew_report_ready.emit(build_dawn_contribution_summary())


# —— 夜间协作贡献统计与黎明战报（零角色硬编码）——

func _reset_night_contributions() -> void:
	_night_contributions.clear()
	for comp: CompanionState in _companions:
		CrewTraits.reset_for_new_night(comp.trait_runtime)
		_ensure_contribution_entry(comp.card_id)


func _ensure_contribution_entry(card_id: StringName) -> Dictionary:
	if not _night_contributions.has(card_id):
		_night_contributions[card_id] = {
			"repairs_completed": 0,
			"water_bailed_pct": 0.0,
			"water_bailed_vol": 0.0,
			"breakers_reset": 0,
			"slip_count": 0,
		}
	return _night_contributions[card_id] as Dictionary


func _record_repair_completed(card_id: StringName, amount: int = 1) -> void:
	if card_id == &"" or amount <= 0:
		return
	var entry: Dictionary = _ensure_contribution_entry(card_id)
	entry["repairs_completed"] = int(entry["repairs_completed"]) + amount


func _record_water_bailed(card_id: StringName, bailed_pct: float, bailed_vol: float = 0.0) -> void:
	if card_id == &"" or (bailed_pct <= 0.0 and bailed_vol <= 0.0):
		return
	var entry: Dictionary = _ensure_contribution_entry(card_id)
	entry["water_bailed_pct"] = float(entry["water_bailed_pct"]) + maxf(bailed_pct, 0.0)
	entry["water_bailed_vol"] = float(entry.get("water_bailed_vol", 0.0)) + maxf(bailed_vol, 0.0)
	total_bail_vol_run += maxf(bailed_vol, 0.0)


func get_total_bail_vol_run() -> float:
	return total_bail_vol_run


func _record_breaker_reset(card_id: StringName, amount: int = 1) -> void:
	if card_id == &"" or amount <= 0:
		return
	var entry: Dictionary = _ensure_contribution_entry(card_id)
	entry["breakers_reset"] = int(entry["breakers_reset"]) + amount


func _record_slip(card_id: StringName, amount: int = 1) -> void:
	if card_id == &"" or amount <= 0:
		return
	var entry: Dictionary = _ensure_contribution_entry(card_id)
	entry["slip_count"] = int(entry["slip_count"]) + amount


## 只读查询：获取指定 card_id 当夜协作贡献副本。
func get_night_contribution(card_id: StringName) -> Dictionary:
	if not _night_contributions.has(card_id):
		return {
			"repairs_completed": 0,
			"water_bailed_pct": 0.0,
			"water_bailed_vol": 0.0,
			"breakers_reset": 0,
			"slip_count": 0,
		}
	return (_night_contributions[card_id] as Dictionary).duplicate(true)


## 只读查询：获取全部当夜贡献统计副本。
func get_all_night_contributions() -> Dictionary:
	return _night_contributions.duplicate(true)


## 生成紧凑中文黎明协作战报行（自动读取卡片 name，零角色名硬编码）。
## 若尚无同伴登船或当夜全员无战绩/无打滑，返回空串（不渲染多余空行）。
func build_dawn_contribution_summary() -> String:
	if _companions.is_empty():
		return ""
	var member_reports: PackedStringArray = PackedStringArray()
	for comp: CompanionState in _companions:
		var stats: Dictionary = get_night_contribution(comp.card_id)
		var repairs: int = int(stats.get("repairs_completed", 0))
		var bailed_raw: float = float(stats.get("water_bailed_pct", 0.0))
		var bailed_pct: int = maxi(roundi(bailed_raw), 1) if bailed_raw > 0.05 else 0
		var breakers: int = int(stats.get("breakers_reset", 0))
		var slips: int = int(stats.get("slip_count", 0))

		var actions: PackedStringArray = PackedStringArray()
		if repairs > 0:
			actions.append("修补 %d 处" % repairs)
		if bailed_pct > 0:
			var bailed_vol: float = float(stats.get("water_bailed_vol", 0.0))
			if bailed_vol > 0.05:
				actions.append("舀水 %d%%（%.1f 格）" % [bailed_pct, bailed_vol])
			else:
				actions.append("舀水 %d%%" % bailed_pct)
		if breakers > 0:
			actions.append("合闸 %d 次" % breakers)

		if actions.is_empty() and slips <= 0:
			continue

		var name_str: String = comp.display_name if comp.display_name != "" else String(comp.card_id)
		if not actions.is_empty():
			var body: String = "%s %s" % [name_str, " ".join(actions)]
			if slips > 0:
				body = "%s（打滑 %d 次）" % [body, slips]
			member_reports.append(body)
		else:
			member_reports.append("%s（打滑 %d 次）" % [name_str, slips])

	if member_reports.is_empty():
		return ""
	return "同伴战报：%s" % " · ".join(member_reports)


# —— 数据驱动招募判定 ——

func refresh_synergies() -> void:
	var ids := _recruited_ids.keys()
	ids.push_front(_captain_id)
	synergies.rebuild(_registry, ids, _flood, _ops.physics, _phase == GameCycle.Phase.NIGHT)


func configure_slots(config: Dictionary) -> void:
	_thresholds.clear()
	_legacy_cell_slots = int(config.get("legacy_cell_slots", 0))
	for i in int(config.get("base_slots", 0)):
		_thresholds.append(0)
	for threshold in config.get("unlock_deck_thresholds", []):
		if int(threshold) >= 0:
			_thresholds.append(int(threshold))
	_thresholds.sort()
	if bool(config.get("thresholds_in_columns", false)):
		# 配置统一按列递增，旧 HUD 和早期双排计格继续读原口径。
		for i in mini(_legacy_cell_slots, _thresholds.size()):
			_thresholds[i] = slot_progress(i, _thresholds[i])
	_max_slots = _thresholds.size()
	_debug_unlock_all = false


## 纯几何自然解锁槽位：只由当前真实甲板列数与门槛决定，不受调试注入、历史峰值或在船人数覆写。
func get_natural_crew_slots(columns := -1) -> int:
	if columns < 0:
		columns = deck_columns()
	var slots := 0
	for threshold in _thresholds:
		# 早期招募按上下两排计格，大船按每层实际可站立列计格。
		if slot_progress(slots, columns) < threshold:
			break
		slots += 1
	return mini(_max_slots, maxi(slots, 0))


## 当前有效解锁槽位：自然槽位与 unlock_all_slots() 调试全解锁状态。
func get_unlocked_crew_slots(columns := -1) -> int:
	if _debug_unlock_all:
		return _max_slots
	return get_natural_crew_slots(columns)


## 在船总人数（船长 + 同伴），与正式存档 meta.crew_count 口径一致。
func get_onboard_crew_count() -> int:
	return get_companion_count() + 1


func deck_columns() -> int:
	return _ops.get_total_deck_columns() if _ops != null else 0


func slot_progress(slots: int, columns: int) -> int:
	return columns * 2 if slots < _legacy_cell_slots else columns


func get_next_slot_threshold(slots: int) -> int:
	return _thresholds[slots] if slots < _max_slots else 0


## 下一槽位解锁阈值（统一按甲板列数口径返回；0 表示已满槽）。
func get_next_slot_threshold_columns(slots: int) -> int:
	var threshold: int = get_next_slot_threshold(slots)
	if threshold <= 0:
		return 0
	if slots < _legacy_cell_slots:
		return int(ceil(float(threshold) / 2.0))
	return threshold


func get_max_crew_slots() -> int:
	return _max_slots


func get_free_crew_slots() -> int:
	return maxi(get_unlocked_crew_slots() - get_companion_count(), 0)


func has_free_crew_slot() -> bool:
	return get_free_crew_slots() > 0


func can_recruit_companion(card_id: StringName) -> bool:
	return _registry != null and card_id != &"" and _registry.has_card(card_id) and card_id != _captain_id \
		and not has_recruited(card_id) and has_free_crew_slot() and _pick_spawn_cell().x >= 0


func recruit_companion(card_id: StringName) -> bool:
	return can_recruit_companion(card_id) and _spawn_companion(_registry.get_card(card_id))


func count_built_blocks(block_id: StringName) -> int:
	var count: int = 0
	if _grid != null:
		for occupant: GridModel.Occupant in _grid.get_all_occupants():
			if occupant.block_type == block_id:
				count += 1
	return count


## 是否属于隐藏/废弃旧卡：保留注册、读档与拆除兼容，不参与建造栏与进化判定。
func is_legacy_block(block_id: StringName) -> bool:
	if _grid == null:
		return false
	var card: Variant = _grid.block_rules.get(block_id)
	if card is BlockDefinition:
		return (card as BlockDefinition).hide_from_build_bar
	return false


func _spawn_companion(card: Dictionary) -> bool:
	var card_id: StringName = card.get("id", &"") as StringName
	if card_id == &"" or _recruited_ids.has(card_id):
		return false
	var spawn_cell: Vector2i = _pick_spawn_cell()
	if spawn_cell.x < 0:
		return false

	var state: CompanionState = CompanionState.new()
	state.card = card.duplicate(true)
	state.card_id = card_id
	state.display_name = str(card.get("name", str(card_id)))
	state.short_tag = str(card.get("short_tag", state.display_name.substr(0, 1)))
	state.cell = spawn_cell
	state.world_pos = _cell_center(spawn_cell)
	state.action = ACTION_IDLE
	state.task_kind = ACTION_IDLE
	state.trait_runtime = CrewTraits.create_runtime(card_id, card.get("traits", []) as Array)
	_companions.append(state)
	_recruited_ids[card_id] = true
	refresh_synergies()
	_ensure_contribution_entry(card_id)
	refresh_forms()
	_sync_companion_pump_aura(state)
	refresh_same_cell_slots()
	EventBus.companion_recruited.emit(state.card_id, state.display_name)
	return true


## 直接迁移某同伴到指定合法格（单测定位用）。
func place_companion_at(card_id: StringName, cell: Vector2i) -> bool:
	var comp: CompanionState = get_companion(card_id)
	if comp == null or not CrewNavigator.can_stand(_grid, _ops, cell):
		return false
	comp.cell = cell
	comp.world_pos = _cell_center(cell)
	comp.path.clear()
	comp.action = ACTION_IDLE
	comp.action_progress = 0.0
	comp.task_kind = ACTION_IDLE
	comp.target_hazard = null
	comp.target_compartment_id = -1
	CrewTraits.step_stationary_time(comp.trait_runtime, 0.0)
	_sync_companion_pump_aura(comp)
	refresh_same_cell_slots()
	_retarget_timer = 0.0
	return true


## 白昼防卡死：当隔墙/拆改覆盖同伴站立格时，自动迁移至最近可达合法站立格。
func relocate_displaced_companions() -> int:
	if _grid == null or _ops == null:
		return 0
	var moved: int = 0
	var anchor: Vector2i = _get_anchor_cell()
	for comp: CompanionState in _companions:
		if CrewNavigator.can_stand(_grid, _ops, comp.cell):
			continue
		var safe: Vector2i = CrewNavigator.find_nearest_standable_cell(_grid, _ops, comp.cell, anchor)
		if safe.x >= 0:
			comp.cell = safe
			comp.world_pos = _cell_center(safe)
			comp.path.clear()
			comp.action = ACTION_IDLE
			comp.action_progress = 0.0
			comp.task_kind = ACTION_IDLE
			comp.target_hazard = null
			comp.target_compartment_id = -1
			CrewTraits.step_stationary_time(comp.trait_runtime, 0.0)
			_sync_companion_pump_aura(comp)
			moved += 1
	if moved > 0:
		refresh_same_cell_slots()
	return moved


## 第 19 棒：搬移落定后清理穿过新设施的旧寻路路径（保留现有形态与传送冷却，不清贡献统计）。
func invalidate_obstructed_paths() -> int:
	if _grid == null or _ops == null:
		return 0
	var cleared: int = 0
	for comp: CompanionState in _companions:
		if comp.path.is_empty():
			continue
		var blocked: bool = false
		for step_cell: Vector2i in comp.path:
			if not CrewNavigator.can_stand(_grid, _ops, step_cell):
				blocked = true
				break
		if blocked:
			comp.path.clear()
			cleared += 1
	return cleared


## 按逻辑网格分组并依据 card_id 字典序为同格同伴分配确定性槽位（严禁修改逻辑坐标与寻路）。
func refresh_same_cell_slots() -> void:
	if _companions.is_empty():
		return
	var groups: Dictionary = {}
	for comp: CompanionState in _companions:
		var bucket: Array = groups.get(comp.cell, [])
		bucket.append(comp)
		groups[comp.cell] = bucket

	for cell_key: Variant in groups.keys():
		var bucket: Array = groups[cell_key]
		if bucket.size() <= 1:
			var single: CompanionState = bucket[0] as CompanionState
			single.same_cell_slot_index = 0
			single.same_cell_slot_count = 1
			continue
		bucket.sort_custom(func(a: CompanionState, b: CompanionState) -> bool:
			return String(a.card_id) < String(b.card_id)
		)
		var count: int = bucket.size()
		for i: int in range(count):
			var member: CompanionState = bucket[i] as CompanionState
			member.same_cell_slot_index = i
			member.same_cell_slot_count = count


func _sync_companion_pump_aura(comp: CompanionState) -> void:
	if comp == null:
		return
	CrewTraits.sync_pump_aura(comp.trait_runtime, comp.cell, _flood)
	CrewTraits.sync_stat_aura(comp.trait_runtime, comp.cell, _flood)
	CrewTraits.evaluate_water_phobia(comp.trait_runtime, comp.cell, _flood)


func _sync_all_pump_auras() -> void:
	for comp: CompanionState in _companions:
		_sync_companion_pump_aura(comp)


# —— 夜间调度与逐帧执行 ——

## 推进所有同伴的决策重评、网格插值移动、词条芯片与协同作业。测试可直接调用驱动时间。
func _invalidate_navigation() -> void:
	_nav.invalidate()
	_assignment_maps.clear()


func advance(delta: float) -> void:
	# Direct edits without a signal cannot survive a simulation step.
	_invalidate_navigation()
	if _grid == null or _ops == null or delta <= 0.0:
		return
	if _player != null:
		_player.sync_crew_auras()
	var portal_routes_changed := portals != null and portals.revision != _portal_revision
	if portal_routes_changed:
		_portal_revision = portals.revision
		_retarget_timer = 0.0
		relocate_displaced_companions()
	for comp: CompanionState in _companions:
		if comp.portal_cooldown > 0.0 and _phase in [GameCycle.Phase.NIGHT, GameCycle.Phase.DAY]:
			comp.portal_cooldown = maxf(comp.portal_cooldown - delta, 0.0)
			if comp.portal_cooldown == 0.0 and comp.task_kind == ACTION_IDLE:
				_retarget_timer = 0.0
	if _phase != GameCycle.Phase.NIGHT and _phase != GameCycle.Phase.DAY:
		_sync_all_pump_auras()
		return
	if _companions.is_empty():
		_sync_all_pump_auras()
		return
	if _phase == GameCycle.Phase.DAY and not _day_has_work():
		_bail_candidates.clear()
		_retarget_timer = 0.0
		_advance_day_patrol(delta)
		_sync_all_pump_auras()
		refresh_same_cell_slots()
		return

	_retarget_timer -= delta
	var command_commit_expired := false
	if _phase == GameCycle.Phase.NIGHT and _command_sys != null:
		command_commit_expired = bool(_command_sys.tick(delta))
	# 空闲成员在工作出现时立即参与；无新工作时避免每帧重派全员。
	var bail_candidates: Dictionary = {}
	if _flood != null:
		for room: FloodSystem.Compartment in _flood.get_compartments():
			if room.level >= 0.001:
				bail_candidates[room.id] = room.level >= AUTO_BAIL_THRESHOLD
	var need_retarget: bool = _command_retarget_pending or command_commit_expired or _retarget_timer <= 0.0 or bail_candidates != _bail_candidates
	_bail_candidates = bail_candidates
	var active_breaker_cell := _player_active_breaker_cell()
	if active_breaker_cell != _last_player_breaker_cell:
		_last_player_breaker_cell = active_breaker_cell
		need_retarget = true
	if not need_retarget:
		for comp: CompanionState in _companions:
			if not comp.is_slip_stunned() and _is_comp_task_invalid_runtime(comp):
				need_retarget = true
				break

	if need_retarget:
		_command_retarget_pending = false
		_retarget_timer = RETARGET_INTERVAL_SEC
		_assign_tasks(portal_routes_changed)

	_crew_step_serial_inc()
	_crew_in_advance_batch = true
	_crew_breaker_actor_id = _select_crew_breaker_actor()
	var exec_order: Array[CompanionState] = _companions.duplicate()
	if _crew_breaker_actor_id != 0:
		for ei: int in range(exec_order.size()):
			if exec_order[ei].get_instance_id() == _crew_breaker_actor_id:
				var pref: CompanionState = exec_order[ei]
				exec_order.remove_at(ei)
				exec_order.insert(0, pref)
				break
	var any_resetting_breaker: bool = false
	for comp: CompanionState in exec_order:
		CrewTraits.tick_streak(comp.trait_runtime, delta)
		var was_stunned := comp.is_slip_stunned()
		if _execute_companion(comp, delta):
			if comp.action == ACTION_BREAKER and not comp.is_slip_stunned() and not comp.command_preposition:
				any_resetting_breaker = true
		if was_stunned and not comp.is_slip_stunned() and comp.task_kind == ACTION_IDLE:
			_retarget_timer = 0.0
	_crew_breaker_actor_id = 0
	_crew_in_advance_batch = false

	if not any_resetting_breaker and _flood != null:
		_flood.release_crew_breaker_reset()

	_sync_all_pump_auras()
	refresh_same_cell_slots()


## 白昼是否存在需要同伴收尾的残留任务（破洞/积水/跳闸）。
func _day_has_work() -> bool:
	if _hazards != null and not _hazards.get_active_hazards().is_empty():
		return true
	if _flood == null:
		return false
	if _flood.is_power_tripped():
		return true
	for room: FloodSystem.Compartment in _flood.get_compartments():
		if room.level > 0.01:
			return true
	return false


## 白昼无任务：同伴在可达舱室间轻度巡舱，沿用现有寻路/移动与防扎堆规则。
func _advance_day_patrol(delta: float) -> void:
	var claimed: Dictionary = {}
	var maps: Dictionary = {}
	for comp: CompanionState in _companions:
		if not comp.path.is_empty() or comp.patrol_wait > 0.0:
			continue
		var path := _pick_day_patrol_path(comp, claimed, maps)
		if not path.is_empty():
			var target: Vector2i = path.back()
			claimed[target] = true
			comp.task_kind = ACTION_IDLE
			comp.target_hazard = null
			comp.target_compartment_id = -1
			comp.target_stand_cell = target
			comp.target_cell = target
			_set_companion_path(comp, path)
			comp.patrol_wait = DAY_PATROL_WAIT_SEC
		else:
			comp.patrol_wait = DAY_PATROL_RETRY_SEC
	_advance_day_patrol_step(delta)


func _advance_day_patrol_step(delta: float) -> void:
	for comp: CompanionState in _companions:
		CrewTraits.tick_streak(comp.trait_runtime, delta)
		if comp.path.is_empty():
			comp.patrol_wait = maxf(comp.patrol_wait - delta, 0.0)
			if comp.task_kind != ACTION_IDLE:
				comp.task_kind = ACTION_IDLE
				comp.target_hazard = null
				comp.target_compartment_id = -1
		_execute_companion(comp, delta)


## 按巡舱序列可复现地抽样，复用已验证的路线。
func _pick_day_patrol_path(comp: CompanionState, claimed: Dictionary, maps: Dictionary) -> Array[Vector2i]:
	if _grid == null or _ops == null or comp == null:
		return []
	var occupied: Dictionary = claimed.duplicate()
	for other: CompanionState in _companions:
		if other == comp:
			continue
		occupied[other.cell] = true
		if other.target_stand_cell.x >= 0:
			occupied[other.target_stand_cell] = true
	if _player != null and is_instance_valid(_player):
		occupied[_player.get_grid_cell()] = true
	var full: Rect2i = _grid.get_full_bounds()
	var candidates: Array[Vector2i] = []
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.position.x, full.position.x + full.size.x):
			var probe := Vector2i(x, y)
			if occupied.has(probe) or probe == comp.cell:
				continue
			if not CrewNavigator.can_stand(_grid, _ops, probe):
				continue
			if CrewNavigator.is_ladder_cell(_grid, probe) or CrewNavigator.is_well_cell(_grid, _ops, probe):
				continue
			candidates.append(probe)
	_day_patrol_serial += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([comp.card_id, _day_patrol_serial])
	var edges := _portal_edges(comp)
	var weights := PackedFloat32Array()
	weights.resize(candidates.size())
	weights.fill(1.0)
	for _sample in mini(DAY_PATROL_SAMPLE_SIZE, candidates.size()):
		var index := rng.rand_weighted(weights)
		weights[index] = 0.0
		var path := CrewNavigator.cached_distance_map(maps, _grid, _ops, comp.cell, edges).path_to_any([candidates[index]])
		if path.size() >= 2:
			return path
	return []


func _is_task_invalid(comp: CompanionState) -> bool:
	if comp.task_kind == ACTION_IDLE:
		return false
	if comp.task_kind == ACTION_REPAIR:
		return comp.target_hazard == null or not is_instance_valid(comp.target_hazard) or comp.target_hazard.is_resolved()
	if comp.task_kind == ACTION_BREAKER:
		return _flood == null or not _flood.is_reset_target(comp.target_cell)
	if comp.task_kind == ACTION_CLEAR_PUMP:
		return _flood == null or not _flood.is_pump_impaired(comp.target_cell)
	if comp.task_kind == ACTION_BAIL:
		if _flood == null:
			return true
		var target_comp: FloodSystem.Compartment = _flood.get_compartment_by_id(comp.target_compartment_id)
		if target_comp == null or target_comp.level <= 0.0:
			return true
		return not _flood.can_bail_at(comp.target_stand_cell)
	return false


func _player_active_breaker_cell() -> Vector2i:
	if _player != null and is_instance_valid(_player):
		return _player.get_active_breaker_cell(_hazards)
	return Vector2i(-1, -1)


func _is_comp_task_invalid_runtime(comp: CompanionState) -> bool:
	if _command_sys != null and _command_sys.is_active() and comp.command_task_kind != &"":
		return _command_sys.is_member_task_invalid(comp)
	return _is_task_invalid(comp)


func _crew_step_serial_inc() -> void:
	_crew_breaker_step_serial += 1
	if _flood != null:
		_flood.begin_crew_breaker_step(_crew_breaker_step_serial)


func _select_crew_breaker_actor() -> int:
	if _flood == null or not _flood.is_power_tripped():
		return 0
	var player_cell := _player_active_breaker_cell()
	var eligible: Array[CompanionState] = []
	for comp: CompanionState in _companions:
		if comp.task_kind != ACTION_BREAKER or comp.is_slip_stunned() or comp.command_preposition or not comp.path.is_empty():
			continue
		if not _flood.is_reset_target(comp.target_cell) or comp.target_cell == player_cell:
			continue
		if _flood.is_in_breaker_range(comp.cell, comp.target_cell):
			eligible.append(comp)
	if eligible.is_empty():
		return 0
	var owner_key := _flood.get_crew_breaker_owner_key()
	for c: CompanionState in eligible:
		if String(c.card_id) == owner_key:
			return c.get_instance_id()
	var current_target := _flood.get_crew_breaker_target()
	for c2: CompanionState in eligible:
		if c2.target_cell == current_target:
			return c2.get_instance_id()
	return eligible[0].get_instance_id()
func _assign_tasks_fallback(
	portal_routes_changed: bool,
	skip_ids: Dictionary,
	claims: Dictionary
) -> void:
	var auto_bail_threshold: float = AUTO_BAIL_THRESHOLD
	var player_hazard_cell: Vector2i = Vector2i(-1, -1)
	if _player != null:
		var intent: Dictionary = _player.resolve_interact_intent(_hazards)
		if (intent.get("kind", &"none") as StringName) == &"hazard":
			player_hazard_cell = intent.get("cell", Vector2i(-1, -1)) as Vector2i
	var player_breaker_cell: Vector2i = _player_active_breaker_cell()
	var claimed_hazards: Dictionary = claims.get("hazards", {})
	var claimed_compartments: Dictionary = claims.get("compartments", {})
	var claimed_standby: Dictionary = claims.get("standby", {})
	var claimed_breakers: Dictionary = claims.get("breakers", {})
	var claimed_pumps: Dictionary = claims.get("pumps", {})

	for comp: CompanionState in _companions:
		if comp.is_slip_stunned() or skip_ids.has(String(comp.card_id)):
			continue
		clear_member_command_state(comp)
		var assigned: bool = false
		var effective_stance: String = get_member_effective_stance(String(comp.card_id))
		var member_stance: int = _effective_to_crew_stance(effective_stance)
		match member_stance:
			CrewStance.AUTO:
				assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true, true)
				if not assigned:
					assigned = _try_assign_bail(comp, auto_bail_threshold, claimed_compartments)
			CrewStance.REPAIR:
				assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true, true)
				if not assigned:
					assigned = _try_assign_bail(comp, 0.001, claimed_compartments)
			CrewStance.BAIL:
				assigned = _try_assign_bail(comp, 0.001, claimed_compartments)
				if not assigned:
					assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true, true)
		if not assigned:
			_assign_standby(comp, claimed_standby, portal_routes_changed)
	_assignment_maps.clear()


func _assign_tasks(portal_routes_changed := false) -> void:
	_invalidate_navigation()
	_assignment_active = true
	_command_retarget_pending = false
	if _phase == GameCycle.Phase.NIGHT and _command_sys != null and _command_sys.is_active():
		_command_sys.assign_tasks(portal_routes_changed)
		_assignment_maps.clear()
		_nav.stands.clear()
		_assignment_active = false
		return
	var auto_bail_threshold: float = 0.001 if _phase == GameCycle.Phase.DAY else AUTO_BAIL_THRESHOLD
	var player_hazard_cell: Vector2i = Vector2i(-1, -1)
	if _player != null:
		var intent: Dictionary = _player.resolve_interact_intent(_hazards)
		if (intent.get("kind", &"none") as StringName) == &"hazard":
			player_hazard_cell = intent.get("cell", Vector2i(-1, -1)) as Vector2i
	# 仅让位船长正在长按合闸锁定的那个故障电源/联锁盘；其他故障电源与灾害照常由同伴接手。
	var player_breaker_cell: Vector2i = _player_active_breaker_cell()

	var claimed_hazards: Dictionary = {}
	var claimed_compartments: Dictionary = {}
	var claimed_standby: Dictionary = {}
	var claimed_breakers: Dictionary = {}
	var claimed_pumps: Dictionary = {}

	# 硬直中的同伴保持原任务锁定，避免 0.6s 硬直期间目标抖动或半格路径重置。
	for comp: CompanionState in _companions:
		if not comp.is_slip_stunned():
			continue
		if comp.task_kind == ACTION_REPAIR and comp.target_cell.x >= 0:
			claimed_hazards[comp.target_cell] = true
		elif comp.task_kind == ACTION_BREAKER and comp.target_cell.x >= 0:
			claimed_breakers[comp.target_cell] = true
		elif comp.task_kind == ACTION_CLEAR_PUMP and comp.target_cell.x >= 0:
			claimed_pumps[comp.target_cell] = true
		elif comp.task_kind == ACTION_BAIL and comp.target_compartment_id >= 0:
			claimed_compartments[comp.target_compartment_id] = true

	for comp: CompanionState in _companions:
		if comp.is_slip_stunned():
			continue
		var assigned: bool = false
		var effective_stance: String = get_member_effective_stance(String(comp.card_id))
		var member_stance: int = _effective_to_crew_stance(effective_stance)
		match member_stance:
			CrewStance.AUTO:
				assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true)
				if not assigned:
					assigned = _try_assign_bail(comp, auto_bail_threshold, claimed_compartments)
			CrewStance.REPAIR:
				assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true)
				if not assigned:
					assigned = _try_assign_bail(comp, 0.001, claimed_compartments)
			CrewStance.BAIL:
				assigned = _try_assign_bail(comp, 0.001, claimed_compartments)
				if not assigned:
					assigned = _try_assign_hazard(comp, player_hazard_cell, claimed_hazards, false)
				if not assigned:
					assigned = _try_assign_breaker(comp, claimed_breakers, player_breaker_cell)
				if not assigned:
					assigned = _try_assign_pump_clear(comp, claimed_pumps)
				if not assigned:
					assigned = _try_assign_hazard(comp, Vector2i(-1, -1), claimed_hazards, true)

		if not assigned:
			_assign_standby(comp, claimed_standby, portal_routes_changed)
	_assignment_maps.clear()
	_nav.stands.clear()
	_assignment_active = false


func _assignment_path(from: Vector2i, targets: Array[Vector2i], edges: Dictionary,
		local_maps: Variant = null) -> Array[Vector2i]:
	if local_maps != null:
		return CrewNavigator.cached_distance_map(local_maps, _grid, _ops, from, edges).path_to_any(targets)
	if not _assignment_active or _companions.size() <= 1:
		return CrewNavigator.find_path_to_any(_grid, _ops, from, targets, edges)
	return CrewNavigator.cached_distance_map(_assignment_maps, _grid, _ops, from, edges, _nav).path_to_any(targets)


func _portal_edges(comp: CompanionState) -> Dictionary:
	return portals.navigation_edges() if portals != null and comp.portal_cooldown <= 0.0 else {}


func _stands(kind: StringName, target: Variant, collect: Callable) -> Array[Vector2i]:
	if _assignment_active:
		return _nav.candidates(kind, target, collect)
	return collect.call()


func _device_stands(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for st: Vector2i in CrewNavigator.get_interaction_stand_cells(_grid, _ops, cell, FloodSystem.REACH_RADIUS):
		if _flood.is_in_breaker_range(st, cell):
			result.append(st)
	return result


func _try_assign_hazard(
	comp: CompanionState,
	avoid_player_cell: Vector2i,
	claimed_hazards: Dictionary,
	allow_coop: bool,
	strict_claims: bool = false
) -> bool:
	if _hazards == null:
		return false
	var best_hazard: Interactable = null
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	var edges := _portal_edges(comp)

	var vision: Dictionary = _get_vision_limit()
	var candidates: Array[Interactable] = []
	for hazard: Interactable in _hazards.get_active_hazards():
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		var h_cell: Vector2i = hazard.get_cell()
		if not _is_cell_visible_to(comp, h_cell, vision):
			continue
		if not allow_coop and h_cell == avoid_player_cell:
			continue
		if claimed_hazards.has(h_cell) and (not allow_coop or strict_claims):
			continue
		candidates.append(hazard)
	candidates.sort_custom(func(a: Interactable, b: Interactable) -> bool:
		var da := (a.get_cell() - comp.cell).abs()
		var db := (b.get_cell() - comp.cell).abs()
		if da.x + da.y != db.x + db.y:
			return da.x + da.y < db.x + db.y
		return a.get_cell() < b.get_cell()
	)
	for i in candidates.size():
		if i >= HAZARD_PATH_SHORTLIST and best_hazard != null:
			break
		var hazard := candidates[i]
		var stand_cells := _stands(&"repair", hazard.get_cell(), HullReach.get_repair_stand_cells.bind(
			_grid, _ops, hazard.get_cell(), HazardManager.REACH_RADIUS
		))
		if stand_cells.is_empty():
			continue
		var path := _assignment_path(comp.cell, stand_cells, edges)
		if path.is_empty():
			continue
		var cost := CrewNavigator.path_cost(_grid, _ops, path, edges, _nav if _assignment_active else null)
		if cost < best_cost:
			best_cost = cost
			best_hazard = hazard
			best_path = path

	if best_hazard == null:
		return false
	var target_h_cell: Vector2i = best_hazard.get_cell()
	claimed_hazards[target_h_cell] = true
	comp.task_kind = ACTION_REPAIR
	comp.target_hazard = best_hazard
	comp.target_cell = target_h_cell
	comp.target_stand_cell = best_path[best_path.size() - 1]
	comp.target_compartment_id = -1
	_set_companion_path(comp, best_path)
	return true


func _try_assign_breaker(comp: CompanionState, claimed_breakers: Dictionary, avoid_breaker_cell: Vector2i = Vector2i(-1, -1)) -> bool:
	if _flood == null or not _flood.is_power_tripped():
		return false
	var breakers: Array[Vector2i] = _flood.get_breaker_cells()
	if breakers.is_empty():
		return false
	var best_breaker: Vector2i = Vector2i(-1, -1)
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	var edges := _portal_edges(comp)
	var vision: Dictionary = _get_vision_limit()
	for breaker_cell: Vector2i in breakers:
		if breaker_cell == avoid_breaker_cell or claimed_breakers.has(breaker_cell):
			continue
		if not _is_cell_visible_to(comp, breaker_cell, vision):
			continue
		var stand_cells: Array[Vector2i] = _stands(&"breaker", breaker_cell, CrewNavigator.get_interaction_stand_cells.bind(
			_grid, _ops, breaker_cell, FloodSystem.REACH_RADIUS
		))
		var path := _assignment_path(comp.cell, stand_cells, edges)
		if path.is_empty():
			continue
		var cost := CrewNavigator.path_cost(_grid, _ops, path, edges, _nav if _assignment_active else null)
		if cost < best_cost:
			best_cost = cost
			best_breaker = breaker_cell
			best_path = path
	if best_breaker.x < 0:
		return false
	comp.task_kind = ACTION_BREAKER
	comp.target_hazard = null
	comp.target_cell = best_breaker
	comp.target_stand_cell = best_path[best_path.size() - 1]
	comp.target_compartment_id = -1
	claimed_breakers[best_breaker] = true
	_set_companion_path(comp, best_path)
	return true


## 自主清理受阻水泵：遵守 crew_vision_limit（浓雾复合夜受视野限制）。
func _try_assign_pump_clear(comp: CompanionState, claimed_pumps: Dictionary) -> bool:
	if _flood == null or not _flood.has_impaired_pump():
		return false
	var vision: Dictionary = _get_vision_limit()
	var edges := _portal_edges(comp)
	var best_cell := Vector2i(-1, -1)
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	for pump_cell: Vector2i in _flood.get_impaired_pump_cells():
		if claimed_pumps.has(pump_cell):
			continue
		if not _is_cell_visible_to(comp, pump_cell, vision):
			continue
		var stand_cells := _stands(&"device", pump_cell, _device_stands.bind(pump_cell))
		if stand_cells.is_empty():
			continue
		var path := _assignment_path(comp.cell, stand_cells, edges)
		if path.is_empty():
			continue
		var cost := CrewNavigator.path_cost(_grid, _ops, path, edges, _nav if _assignment_active else null)
		if cost < best_cost:
			best_cost = cost
			best_cell = pump_cell
			best_path = path
	if best_cell.x < 0:
		return false
	claimed_pumps[best_cell] = true
	comp.task_kind = ACTION_CLEAR_PUMP
	comp.target_hazard = null
	comp.target_cell = best_cell
	comp.target_stand_cell = best_path[best_path.size() - 1]
	comp.target_compartment_id = -1
	_set_companion_path(comp, best_path)
	return true


func _try_assign_bail(
	comp: CompanionState,
	min_level: float,
	claimed_compartments: Dictionary
) -> bool:
	if _flood == null:
		return false
	var best_comp: FloodSystem.Compartment = null
	var best_path: Array[Vector2i] = []
	var best_unclaimed: bool = false
	var best_level: float = -1.0
	var best_net_rate: float = -INF
	var best_cost := INF
	var edges := _portal_edges(comp)
	var vision: Dictionary = _get_vision_limit()

	for compartment: FloodSystem.Compartment in _flood.get_compartments():
		if compartment.level < min_level or compartment.level <= 0.0:
			continue
		if not _is_compartment_visible_to(comp, compartment, vision):
			continue
		var stand_cells: Array[Vector2i] = _stands(&"bail", compartment, _collect_compartment_stand_cells.bind(compartment))
		if stand_cells.is_empty():
			continue
		var path := _assignment_path(comp.cell, stand_cells, edges)
		if path.is_empty():
			continue
		var cost := CrewNavigator.path_cost(_grid, _ops, path, edges, _nav if _assignment_active else null)
		var is_unclaimed: bool = not claimed_compartments.has(compartment.id)
		var net_rate: float = _flood.get_compartment_passive_net_rate(compartment.id)
		var better: bool = false
		if best_comp == null:
			better = true
		elif is_unclaimed != best_unclaimed:
			better = is_unclaimed
		elif compartment.level > best_level + 0.01:
			better = true
		elif absf(compartment.level - best_level) <= 0.01:
			if net_rate > best_net_rate + 0.01:
				better = true
			elif absf(net_rate - best_net_rate) <= 0.01 and cost < best_cost:
				better = true
		if better:
			best_comp = compartment
			best_path = path
			best_unclaimed = is_unclaimed
			best_level = compartment.level
			best_net_rate = net_rate
			best_cost = cost

	if best_comp == null:
		return false
	claimed_compartments[best_comp.id] = true
	comp.task_kind = ACTION_BAIL
	comp.target_hazard = null
	comp.target_compartment_id = best_comp.id
	comp.target_stand_cell = best_path[best_path.size() - 1]
	comp.target_cell = comp.target_stand_cell
	_set_companion_path(comp, best_path)
	return true


func _assign_standby(comp: CompanionState, claimed_standby: Dictionary, portal_routes_changed := false) -> void:
	var edges := _portal_edges(comp)
	var standby_cell: Vector2i = _pick_standby_cell(comp.cell, claimed_standby, edges)
	if not portal_routes_changed and comp.task_kind == ACTION_IDLE \
			and comp.target_stand_cell == standby_cell and not comp.path.is_empty():
		claimed_standby[standby_cell] = true
		return
	comp.task_kind = ACTION_IDLE
	comp.target_hazard = null
	comp.target_compartment_id = -1
	if standby_cell.x >= 0:
		claimed_standby[standby_cell] = true
		comp.target_stand_cell = standby_cell
		comp.target_cell = standby_cell
		var path := _assignment_path(comp.cell, [standby_cell], edges)
		_set_companion_path(comp, path)
	else:
		comp.target_stand_cell = comp.cell
		comp.target_cell = comp.cell
		comp.path.clear()


func _set_companion_path(comp: CompanionState, full_path: Array[Vector2i]) -> void:
	comp.path.clear()
	if full_path.size() <= 1:
		return
	for i: int in range(1, full_path.size()):
		comp.path.append(full_path[i])


func _execute_companion(comp: CompanionState, delta: float) -> bool:
	# 0. 先处理打滑硬直（硬直期间冻结移动与一切交互推进）。
	var avail_dt: float = CrewTraits.consume_stun_time(comp.trait_runtime, delta)
	if comp.is_slip_stunned() or avail_dt <= CrewTraits.TIME_EPSILON:
		_sync_companion_pump_aura(comp)
		return true

	# 提前赴位/守备：只沿正常速度路径移动，等待期间零作业进度、零贡献、不对未故障设备合闸。
	if comp.command_preposition:
		comp.action_progress = 0.0
		if not comp.path.is_empty():
			comp.action = ACTION_MOVING
			_advance_companion_move(comp, avail_dt)
		else:
			comp.action = ACTION_IDLE
		_sync_companion_pump_aura(comp)
		return false

	# 1. 尚在寻路途中：沿网格路径插值移动（应用移速倍率 + 地块减速 + 涉水减速/免疫 + 深水打滑芯片）。
	if not comp.path.is_empty():
		comp.action = ACTION_MOVING
		comp.action_progress = 0.0
		_advance_companion_move(comp, avail_dt)
		_sync_companion_pump_aura(comp)
		if comp.is_slip_stunned() or not comp.path.is_empty():
			return true

	# 2. 已抵达站位格或停下工作：深水奔跑计时器安全归零，免疫冷却继续流逝。
	CrewTraits.step_stationary_time(comp.trait_runtime, avail_dt)
	_sync_companion_pump_aura(comp)

	match comp.task_kind:
		ACTION_REPAIR:
			var target_h: Interactable = comp.target_hazard
			if _hazards != null and target_h != null and is_instance_valid(target_h) and not target_h.is_resolved():
				var h_cell: Vector2i = target_h.get_cell()
				# 执行层同样强制同层非屋顶站位：即使存档/旧任务把同伴留在屋顶，也绝不允许隔空读条。
				if HullReach.is_valid_repair_stand(_grid, _ops, h_cell, comp.cell, HazardManager.REACH_RADIUS):
					comp.action = ACTION_REPAIR
					var was_unresolved: bool = not target_h.is_resolved()
					var dry_bonus: float = CrewTraits.get_dry_work_repair_bonus(comp.trait_runtime, comp.cell, _flood)
					var rate := CrewTraits.work_rate(comp.trait_runtime, comp.cell, _flood, &"repair", comp.get_repair_rate_mult() + dry_bonus)
					_hazards.repair_target(target_h, avail_dt, rate)
					var now_resolved: bool = not is_instance_valid(target_h) or target_h.is_resolved()
					if was_unresolved and now_resolved:
						CrewTraits.complete_work(comp.trait_runtime)
						_record_repair_completed(comp.card_id, 1)
					comp.action_progress = 1.0 if now_resolved else target_h.get_progress()
					return true
		ACTION_BREAKER:
			if _flood != null and _flood.is_power_tripped() and _flood.is_reset_target(comp.target_cell) \
					and _flood.is_in_breaker_range(comp.cell, comp.target_cell) and comp.target_cell != _player_active_breaker_cell():
				var faults_before := _flood.get_fault_cells().size()
				var duration := CrewTraits.reset_seconds(comp.trait_runtime, comp.cell, _flood, comp.get_breaker_reset_sec())
				var advanced := _flood.advance_crew_breaker_reset(comp.cell, avail_dt, duration, comp.target_cell, comp.get_instance_id(), _player_active_breaker_cell(), String(comp.card_id), (_crew_breaker_step_serial if _crew_in_advance_batch else -1))
				var now_restored := _flood.get_fault_cells().size() < faults_before
				if not advanced and not now_restored:
					comp.action = ACTION_IDLE
					comp.action_progress = _flood.get_crew_breaker_reset_progress() if _flood.get_crew_breaker_target() == comp.target_cell else 0.0
					return false
				comp.action = ACTION_BREAKER
				if now_restored:
					CrewTraits.complete_work(comp.trait_runtime)
					_record_breaker_reset(comp.card_id, 1)
				comp.action_progress = 1.0 if now_restored else _flood.get_crew_breaker_reset_progress()
				return true
		ACTION_CLEAR_PUMP:
			if _flood != null and _flood.is_pump_impaired(comp.target_cell) \
					and _flood.is_in_breaker_range(comp.cell, comp.target_cell):
				comp.action = ACTION_CLEAR_PUMP
				var clear_res: Dictionary = _flood.advance_crew_pump_clear(comp.get_instance_id(), comp.target_cell, avail_dt)
				comp.action_progress = float(clear_res.get("progress", 0.0))
				if bool(clear_res.get("cleared", false)):
					CrewTraits.complete_work(comp.trait_runtime)
					_retarget_timer = 0.0
				return true
		ACTION_BAIL:
			if _flood != null and _flood.can_bail_at(comp.cell):
				comp.action = ACTION_BAIL
				var lv_before: float = _flood.get_level_at(comp.cell)
				var rate := CrewTraits.work_rate(comp.trait_runtime, comp.cell, _flood, &"bail", comp.get_bail_rate_mult())
				if _flood.crew_bail(comp.cell, avail_dt, rate):
					var lv_after: float = _flood.get_level_at(comp.cell)
					var dropped: float = maxf(lv_before - lv_after, 0.0)
					var drained_v: float = _flood.get_last_crew_bail_volume()
					if dropped > 0.0 or drained_v > 0.0:
						_record_water_bailed(comp.card_id, dropped, drained_v)
				comp.action_progress = clampf(_flood.get_level_at(comp.cell) / 100.0, 0.0, 1.0)
				return true

	comp.action = ACTION_IDLE
	comp.action_progress = 0.0
	return false


func _advance_companion_move(comp: CompanionState, delta: float) -> void:
	var remaining: float = maxf(delta, 0.0)
	var max_steps: int = maxi(comp.path.size() + 4, 10)
	for _i: int in range(max_steps):
		if comp.path.is_empty() or remaining <= CrewTraits.TIME_EPSILON:
			break
		var next_cell: Vector2i = comp.path[0]
		var walking: bool = (_nav.neighbors(_grid, _ops, comp.cell) if _crew_in_advance_batch else CrewNavigator.get_neighbors(_grid, _ops, comp.cell)).has(next_cell)
		if portals != null:
			var edge := portals.partner_at(comp.cell) == next_cell
			if edge and comp.portal_cooldown <= 0.0 and (not walking or float(portals.navigation_edges()[comp.cell].cost) < 1.0):
				var entrance_pos := _cell_center(comp.cell)
				var speed_to_entrance := maxf(_compute_move_speed(comp, comp.cell), 1.0)
				var align_time := comp.world_pos.distance_to(entrance_pos) / speed_to_entrance
				if align_time > remaining:
					comp.world_pos = comp.world_pos.move_toward(entrance_pos, speed_to_entrance * remaining)
					break
				remaining -= align_time
				_cross_portal(comp, next_cell)
				continue
			if not walking:
				comp.path.clear()
				_retarget_timer = 0.0
				break
		elif not walking:
			comp.path.clear()
			_retarget_timer = 0.0
			break
		var target_pos: Vector2 = _cell_center(next_cell)
		var speed: float = _compute_move_speed(comp, next_cell)
		comp.last_move_speed = speed
		var dist: float = comp.world_pos.distance_to(target_pos)
		if dist <= 0.0001:
			comp.world_pos = target_pos
			comp.cell = next_cell
			comp.path.remove_at(0)
			CrewTraits.reset_wet_run_if_safe(comp.trait_runtime, comp.cell, _flood)
			_sync_companion_pump_aura(comp)
			continue

		var time_to_reach: float = dist / maxf(speed, 1.0)
		var seg_dt: float = minf(remaining, time_to_reach)
		var slip_res: Dictionary = CrewTraits.step_moving_segment(
			comp.trait_runtime, seg_dt, comp.cell, _flood, _get_weather_slip_cfg()
		)
		var move_dt: float = float(slip_res.get("move_dt", seg_dt))
		var slipped: bool = bool(slip_res.get("slipped", false))
		var slips_added: int = int(slip_res.get("slips_added", 0))

		if move_dt > 0.0:
			var step_dist: float = speed * move_dt
			if not slipped and seg_dt >= time_to_reach - 0.000001:
				comp.world_pos = target_pos
				comp.cell = next_cell
				comp.path.remove_at(0)
				CrewTraits.reset_wet_run_if_safe(comp.trait_runtime, comp.cell, _flood)
				_sync_companion_pump_aura(comp)
			else:
				comp.world_pos = comp.world_pos.move_toward(target_pos, step_dist)
				if comp.world_pos.distance_to(target_pos) <= 0.0001:
					comp.world_pos = target_pos
					comp.cell = next_cell
					comp.path.remove_at(0)
					CrewTraits.reset_wet_run_if_safe(comp.trait_runtime, comp.cell, _flood)
					_sync_companion_pump_aura(comp)

		remaining = maxf(remaining - move_dt, 0.0)
		if slipped:
			if slips_added > 0:
				_record_slip(comp.card_id, slips_added)
				EventBus.crew_slip_triggered.emit(comp.card_id, comp.cell, comp.get_night_slip_count())
			if remaining > CrewTraits.TIME_EPSILON:
				remaining = CrewTraits.consume_stun_time(comp.trait_runtime, remaining)
			if comp.is_slip_stunned():
				break


func _cross_portal(comp: CompanionState, exit: Vector2i) -> void:
	var entrance := comp.cell
	comp.portal_cooldown = portals.cooldown_at(entrance)
	comp.cell = exit
	comp.world_pos = _cell_center(exit)
	comp.path.remove_at(0)
	CrewTraits.reset_wet_run_if_safe(comp.trait_runtime, comp.cell, _flood)
	_sync_companion_pump_aura(comp)
	portals.announce_crossing(entrance, exit)


func _compute_move_speed(comp: CompanionState, next_cell: Vector2i) -> float:
	var tile_mult: float = 1.0
	if _grid != null and not _grid.is_platform(next_cell) and not _grid.is_cantilever(next_cell) \
			and not (_ops != null and _ops.is_roof_cell(next_cell)):
		tile_mult = _grid.get_speed_multiplier(next_cell)
	var wading_mult: float = 1.0
	if _flood != null:
		var has_immunity: bool = comp.trait_runtime != null and comp.trait_runtime.has_wade_immunity
		if not has_immunity:
			wading_mult = _flood.get_wading_speed_multiplier(comp.cell)
	var phobia_mult: float = CrewTraits.evaluate_water_phobia(comp.trait_runtime, comp.cell, _flood)
	var speed := BASE_MOVE_SPEED * comp.get_move_speed_mult() * tile_mult * wading_mult * phobia_mult
	if _phase == GameCycle.Phase.DAY and comp.task_kind == ACTION_IDLE and not comp.path.is_empty():
		speed *= DAY_PATROL_SPEED_MULT
	return CrewTraits.move_speed(comp.cell, _flood, speed, BASE_MOVE_SPEED) * lure_multiplier(comp)


func _collect_compartment_stand_cells(compartment: FloodSystem.Compartment) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in compartment.cells:
		if CrewNavigator.can_stand(_grid, _ops, cell) and (_flood == null or _flood.can_bail_at(cell)):
			cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y > b.y
		return a.x < b.x
	)
	return cells


func _get_anchor_cell() -> Vector2i:
	if _flood != null:
		var breakers: Array[Vector2i] = _flood.get_breaker_cells()
		for b: Vector2i in breakers:
			if CrewNavigator.can_stand(_grid, _ops, b):
				return b
	if _player != null and CrewNavigator.can_stand(_grid, _ops, _player.get_grid_cell()):
		return _player.get_grid_cell()
	return Vector2i(-1, -1)


func _pick_spawn_cell() -> Vector2i:
	var used: Dictionary = {}
	for comp: CompanionState in _companions:
		used[comp.cell] = true
	var anchor: Vector2i = _get_anchor_cell()
	if anchor.x >= 0:
		var candidates: Array[Vector2i] = CrewNavigator.get_interaction_stand_cells(_grid, _ops, anchor, 2)
		for cell: Vector2i in candidates:
			if not used.has(cell) and CrewNavigator.is_reachable(_grid, _ops, anchor, cell):
				return cell
		return anchor
	return CrewNavigator.find_nearest_standable_cell(_grid, _ops, Vector2i(5, 8))


func _pick_standby_cell(from_cell: Vector2i, claimed_standby: Dictionary, edges: Dictionary = {}) -> Vector2i:
	var anchor: Vector2i = _get_anchor_cell()
	if anchor.x < 0:
		return from_cell if CrewNavigator.can_stand(_grid, _ops, from_cell) else Vector2i(-1, -1)
	var candidates: Array[Vector2i] = _stands(&"standby", anchor, CrewNavigator.get_interaction_stand_cells.bind(_grid, _ops, anchor, 2)).duplicate()
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if claimed_standby.has(a) != claimed_standby.has(b):
			return not claimed_standby.has(a)
		var da := (a - anchor).abs()
		var db := (b - anchor).abs()
		var rank_a := da.x + da.y + (3 if _grid.is_platform(a) else 0)
		var rank_b := db.x + db.y + (3 if _grid.is_platform(b) else 0)
		if rank_a != rank_b:
			return rank_a < rank_b
		return a.x < b.x if a.y == b.y else a.y < b.y
	)
	for cell: Vector2i in candidates:
		if CrewNavigator.is_ladder_cell(_grid, cell) or CrewNavigator.is_well_cell(_grid, _ops, cell):
			continue
		if not _assignment_path(from_cell, [cell], edges).is_empty():
			return cell
	return from_cell


func _cell_center(cell: Vector2i) -> Vector2:
	if _grid == null:
		return Vector2.ZERO
	var cs: float = float(_grid.cell_size)
	return Vector2((float(cell.x) + 0.5) * cs, (float(cell.y) + 0.5) * cs)


# —— 版本化纯数据快照契约 ——

func export_state() -> Dictionary:
	var roster: Array[Dictionary] = []
	for comp: CompanionState in _companions:
		roster.append({
			"card_id": String(comp.card_id), "form_id": comp.card.get("form_id", ""),
			"cell": [comp.cell.x, comp.cell.y],
			"pos": [comp.world_pos.x, comp.world_pos.y],
			"path": comp.path.map(func(p: Vector2i) -> Array: return [p.x, p.y]),
			"action": String(comp.action), "progress": comp.action_progress, "task": String(comp.task_kind),
			"target": [comp.target_cell.x, comp.target_cell.y], "stand": [comp.target_stand_cell.x, comp.target_stand_cell.y],
			"compartment": comp.target_compartment_id, "speed": comp.last_move_speed,
			"portal_cooldown": comp.portal_cooldown,
			"streaks": CrewTraits.export_streaks(comp.trait_runtime),
			"slips": comp.trait_runtime.slip_chips.map(func(chip: Dictionary) -> Array:
				return [chip.wet_run_timer, chip.stun_remaining, chip.cooldown_remaining]),
			"override_stance": get_member_override_stance(String(comp.card_id)),
		})
	var overrides_copy: Dictionary = {}
	for key_var: Variant in _stance_overrides.keys():
		var k: String = str(key_var).strip_edges()
		if k != "":
			overrides_copy[k] = _normalize_override_stance(str(_stance_overrides[key_var]))
	var out := {
		"version": SNAPSHOT_VERSION,
		"captain_id": String(_captain_id),
		"prefer_base": forms.prefer_base.duplicate(),
		"captain_form": _captain_card.get("form_id", ""),
		"unlocked_slots": get_natural_crew_slots(),
		"stance": _stance,
		"stance_overrides": overrides_copy,
		"roster": roster,
		"contributions": get_all_night_contributions(), "retarget": _retarget_timer,
		"bail_vol_run": total_bail_vol_run,
		"emergency_command": _command_sys.export_state() if _command_sys != null else {},
	}
	# 仅供同会话内存/F1 快照往返的调试标记；unlocked_slots 始终为纯几何自然槽，SaveManager 写正式盘前会剔除本标记。
	if _debug_unlock_all:
		out["debug_unlock_all"] = true
	return out


func import_state(data: Dictionary) -> void:
	if data.is_empty() or _registry == null:
		return
	for comp: CompanionState in _companions:
		CrewTraits.clear_pump_aura(comp.trait_runtime, _flood)
		CrewTraits.clear_stat_aura(comp.trait_runtime, _flood)
	_companions.clear()
	_recruited_ids.clear()
	_stance_overrides.clear()
	_night_contributions.clear()

	# 自然槽位只由当前船体几何重算；存档 unlocked_slots 仅存自然槽不回灌。调试标记缺省为 false（正式存档已被 SaveManager 剔除）。
	_debug_unlock_all = bool(data.get("debug_unlock_all", false))
	total_bail_vol_run = maxf(0.0, float(data.get("bail_vol_run", 0.0)))
	forms.prefer_base = {}
	var saved_card := _registry.get_card(StringName(str(data.get("captain_id", "")).strip_edges()))
	_set_captain(saved_card if not saved_card.is_empty() else get_default_captain_card())
	if int(data.get("version", 1)) >= 3:
		forms.prefer_base = data.get("prefer_base", {}).duplicate()
		forms.restore_choice(String(_captain_id), str(data.get("captain_form", "")))
		for row: Dictionary in data.get("roster", []):
			forms.restore_choice(str(row.get("card_id", "")), str(row.get("form_id", "")))
	set_stance(int(data.get("stance", CrewStance.AUTO)))
	var raw_overrides: Variant = data.get("stance_overrides", {})
	if raw_overrides is Dictionary:
		for key_var: Variant in (raw_overrides as Dictionary).keys():
			var k: String = str(key_var).strip_edges()
			if k != "":
				set_member_override_stance(k, _normalize_override_stance(str((raw_overrides as Dictionary)[key_var])))

	var raw_roster: Variant = data.get("roster", [])
	if raw_roster is Array:
		for entry_var: Variant in raw_roster as Array:
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var as Dictionary
			var cid_str: String = str(entry.get("card_id", "")).strip_edges()
			if cid_str == "" or not _registry.has_card(StringName(cid_str)):
				continue
			var card: Dictionary = _registry.get_card(StringName(cid_str))
			if StringName(cid_str) != _captain_id and get_companion_count() < _max_slots and _spawn_companion(card):
				var raw_cell: Variant = entry.get("cell", [])
				if raw_cell is Array and (raw_cell as Array).size() >= 2:
					var c_arr: Array = raw_cell as Array
					place_companion_at(StringName(cid_str), Vector2i(int(c_arr[0]), int(c_arr[1])))
				if entry.has("pos"):
					_restore_task(get_companion(StringName(cid_str)), entry)
				if entry.has("override_stance"):
					set_member_override_stance(cid_str, _normalize_override_stance(str(entry.get("override_stance", OVERRIDE_FOLLOW_GLOBAL))))
	refresh_forms()
	refresh_synergies()
	_retarget_timer = float(data.get("retarget", 0.0))
	for comp: CompanionState in _companions:
		var stats: Dictionary = data.get("contributions", {}).get(String(comp.card_id), {})
		if not stats.is_empty():
			_night_contributions[comp.card_id] = stats.duplicate()
	_sync_all_pump_auras()
	refresh_same_cell_slots()
	if _command_sys != null:
		var ec_var: Variant = data.get("emergency_command", {})
		_command_sys.import_state(ec_var as Dictionary if ec_var is Dictionary else {})
	_rebind_breaker_owner_after_import()


func _rebind_breaker_owner_after_import() -> void:
	if _flood == null:
		return
	var owner_key := _flood.get_crew_breaker_owner_key()
	var target := _flood.get_crew_breaker_target()
	if owner_key == "" or not _flood.is_reset_target(target):
		return
	var comp := get_companion(StringName(owner_key))
	if comp == null:
		return
	comp.task_kind = ACTION_BREAKER
	comp.target_hazard = null
	comp.target_cell = target
	comp.target_compartment_id = -1
	var stand := _flood.get_crew_breaker_owner_cell()
	if stand.x >= 0 and CrewNavigator.can_stand(_grid, _ops, stand):
		comp.target_stand_cell = stand
	if stand.x >= 0 and comp.cell != stand:
		var p := CrewNavigator.find_path(_grid, _ops, comp.cell, stand)
		if not p.is_empty():
			_set_companion_path(comp, p)
		else:
			comp.path.clear()
	else:
		comp.path.clear()
		comp.action = ACTION_BREAKER
		comp.action_progress = _flood.get_crew_breaker_reset_progress()
	_retarget_timer = 0.0


# —— EventBus 订阅 ——

func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_nav_crushed(_id: int, _cell: Vector2i) -> void:
	_invalidate_navigation()


func _on_grid_changed() -> void:
	_invalidate_navigation()
	_retarget_timer = 0.0
	refresh_forms()
	relocate_displaced_companions()
	# 第 19 棒：[M] 原位搬移 / 拆建后清理被堵死的旧寻路缓存，让同伴立刻重新寻路。
	invalidate_obstructed_paths()
	_sync_all_pump_auras()


func _on_hazard_spawned(_kind: StringName, _cell: Vector2i) -> void:
	_retarget_timer = 0.0


func _on_power_or_topology_changed() -> void:
	_retarget_timer = 0.0
	_sync_all_pump_auras()


func _on_compartment_topology_changed(_count: int) -> void:
	_invalidate_navigation()
	refresh_synergies()
	if _player != null:
		_player.sync_crew_auras()
	_sync_all_pump_auras()


func _on_stance_cycle_requested() -> void:
	cycle_stance()


func unlock_all_slots() -> void:
	_debug_unlock_all = true


func dismiss_companion(id: StringName) -> bool:
	var comp := get_companion(id)
	if comp == null:
		return false
	CrewTraits.clear_pump_aura(comp.trait_runtime, _flood)
	CrewTraits.clear_stat_aura(comp.trait_runtime, _flood)
	_companions.erase(comp)
	_recruited_ids.erase(id)
	refresh_synergies()
	forms.prefer_base.erase(String(id))
	refresh_forms()
	_stance_overrides.erase(String(id))
	_night_contributions.erase(id)
	refresh_same_cell_slots()
	return true


func _restore_task(comp: CompanionState, entry: Dictionary) -> void:
	CrewTraits.restore_streaks(comp.trait_runtime, entry.get("streaks", []))
	comp.world_pos = Vector2(entry.pos[0], entry.pos[1])
	for point: Array in entry.path:
		comp.path.append(Vector2i(point[0], point[1]))
	comp.action = StringName(entry.action)
	comp.action_progress = entry.progress
	comp.task_kind = StringName(entry.task)
	comp.target_cell = Vector2i(entry.target[0], entry.target[1])
	comp.target_stand_cell = Vector2i(entry.stand[0], entry.stand[1])
	comp.target_compartment_id = int(entry.compartment)
	comp.last_move_speed = entry.speed
	comp.portal_cooldown = maxf(float(entry.get("portal_cooldown", 0.0)), 0.0)
	if comp.task_kind == ACTION_REPAIR and _hazards != null:
		for hazard: Interactable in _hazards.get_active_hazards():
			if hazard.get_cell() == comp.target_cell:
				comp.target_hazard = hazard
	for i: int in mini(comp.trait_runtime.slip_chips.size(), entry.slips.size()):
		var chip := comp.trait_runtime.slip_chips[i]
		chip.wet_run_timer = entry.slips[i][0]
		chip.stun_remaining = entry.slips[i][1]
		chip.cooldown_remaining = entry.slips[i][2]


func is_onboard(id: StringName) -> bool:
	return id != &"" and (id == _captain_id or has_recruited(id))


func set_evolved(id: StringName, enabled: bool) -> bool:
	if not is_onboard(id) or (enabled and not forms.available(self, id)):
		return false
	forms.prefer_base[String(id)] = not enabled
	refresh_forms()
	return true


func refresh_forms() -> void:
	if _flood != null:
		_flood.refresh_owner_passives()
	for id: StringName in forms.cards:
		if not is_onboard(id):
			continue
		var comp := get_companion(id)
		var current := comp.card if comp != null else _captain_card
		var active: bool = not forms.prefer_base.get(String(id), false) and forms.available(self, id)
		if active == (current.get("form_id", "") != ""):
			continue
		var card := forms.compose(_registry.get_card(id), active)
		if comp == null:
			_set_captain(card)
		else:
			var runtime := CrewTraits.create_runtime(id, card.traits)
			CrewTraits.clear_pump_aura(comp.trait_runtime, _flood)
			CrewTraits.clear_stat_aura(comp.trait_runtime, _flood)
			comp.card = card
			comp.trait_runtime = runtime
			_sync_companion_pump_aura(comp)
