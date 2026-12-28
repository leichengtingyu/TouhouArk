class_name EventSystem
extends RefCounted
## 通用声明式事件引擎主板（Trigger -> Condition -> Effect）。
##
## 职责边界：
## - 零具体事件 ID、天气 ID 或角色 ID 硬编码；
## - 严禁裸调全局随机函数，所有抽选使用基于 (run_seed, day, domain) 的分域 RandomNumberGenerator；
## - 全部数值增减益均通过 FloodSystem / HazardManager 的 ModifierStack 注册与到期释放；
## - 完整支持纯数据状态 export_state() / import_state() 版本化快照。

const SNAPSHOT_VERSION: int = 1
const EventPoolBalancer = preload("res://core/event_pool_balancer.gd")
const DEFAULT_RUN_SEED: int = 20261211
const STAT_PUMP_EFFICIENCY: String = "pump_efficiency"
const GALLERY_VISIT_SHARED_COOLDOWN_KEY: String = "gallery_visit:shared"
const GALLERY_VISIT_MIN_DAY: int = 5
const GALLERY_VISIT_SHARED_COOLDOWN_DAYS: int = 2
const GALLERY_VISIT_BASE_QUOTA: int = 2
const GALLERY_VISIT_GRAND_QUOTA: int = 3
const GALLERY_VISIT_PICK_DOMAIN: String = "gallery_visit_pick"
const GALLERY_QUOTA_RESONANCE_RULE: String = "three_arts"
## 船长通用视觉缩放倍率状态键（巨大化恶搞等外部效果）。
const STAT_CAPTAIN_SCALE_MULT: String = "captain_scale_mult"

var _registry: EventCardRegistry = null
var oddity_adapter: OddityContraptionAdapter = null
var _economy: ScrapEconomy = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var block_catalog: Dictionary = {}
var _crew: CrewSystem = null
var _weather: WeatherSystem = null
var _ops: M2DeckOps = null

var _run_seed: int = DEFAULT_RUN_SEED
var _current_day: int = 1
var _last_auto_popup_day: int = 1
var _auto_popups_today: int = 0
var _draw_serial: int = 0

var _triggered_unique_ids: Array[String] = []
var _cooldown_until_day: Dictionary = {}
var _flags: Dictionary = {}
var _active_event_id: StringName = &""
var _active_card_snapshot: Dictionary = {}
var voyage_frozen := false
var _modal_open: bool = false
var _timed_modifiers: Array[Dictionary] = []
## 第 20 棒：当日正常打开过的事件（探查候选显式排除）与派遣见闻保护域（普通抽取额外排除）。
var opened_today: Array[StringName] = []
var dispatch_opened_today: Array[StringName] = []
var _dispatch_deck = preload("res://core/dispatch_story_deck.gd").new()
## 派遣见闻待结算奖励（仅 resolve_option 安全通道一次性发放）。
var _active_dispatch_reward_pending: int = 0
var _guest_chronicle: Variant = null
var _gallery_source: Variant = null
var _hull_tier: Variant = null
var _emergency_items: Variant = null
var _artworks_ref: Variant = null
var _weather_item_map_cache: Dictionary = {}
var _weather_item_map_loaded: bool = false

## 频道 B：舷边候船（3 选 1 招募）当日状态与阶段机。
const DOCKSIDE_RNG_DOMAIN: String = "day_dockside_recruits"
const DOCKSIDE_MAX_CANDIDATES: int = 3
const DOCKSIDE_ROSTER_EVENT_ID: StringName = &"dockside_roster"
const DOCKSIDE_OPT_LEAVE: StringName = &"dockside_leave"
const DOCKSIDE_OPT_BACK: StringName = &"dockside_back"
const DOCKSIDE_OPT_PICK_PREFIX: String = "dockside_pick:"

var _dockside_day: int = 0
var _dockside_candidate_ids: Array[StringName] = []
var _dockside_recruited_today: bool = false
var _dockside_stage: int = 0

## 频道 D：双人探查方案 B 温和保底计数（默认 0，可选持久化）。
var _duo_dispatch_pity_count: int = 0
## 频道 A：主线节点独立配额（不占当日 day_start 晨间位）与双桶均衡历史（均走可选缺省键）。
var _story_milestone_triggered_today: bool = false
var _day_start_last_bucket: String = ""
var _day_start_bucket_streak: int = 0
var _seen_day_start_ids: Array[String] = []
var _last_closed_was_story_milestone: bool = false

const DISPATCH_LAYER_ONBOARD: int = 1
const DISPATCH_LAYER_SPEAKER: int = 2
const DISPATCH_LAYER_ROSTER: int = 3
const DISPATCH_LAYER_GENERIC: int = 4
const DISPATCH_CONFIRM_OPTION_ID: StringName = &"dispatch_confirm"


## 初始化事件主板；若不传 registry，默认从 res://data/events 目录分层加载。
func setup(
	economy: ScrapEconomy,
	flood: FloodSystem,
	hazards: HazardManager,
	crew: CrewSystem = null,
	weather: WeatherSystem = null,
	ops: M2DeckOps = null,
	registry: EventCardRegistry = null,
	run_seed: int = DEFAULT_RUN_SEED
) -> bool:
	_economy = economy
	_flood = flood
	_hazards = hazards
	_crew = crew
	_weather = weather
	_ops = ops
	if registry != null:
		_registry = registry
	else:
		_registry = EventCardRegistry.new()
		_registry.load_from_file()

	_run_seed = run_seed
	_current_day = 1
	_last_auto_popup_day = 1
	_auto_popups_today = 0
	_draw_serial = 0
	_triggered_unique_ids.clear()
	_cooldown_until_day.clear()
	_flags.clear()
	_active_event_id = &""
	_active_card_snapshot.clear()
	_modal_open = false
	opened_today.clear()
	dispatch_opened_today.clear()
	_dispatch_deck.restore()
	_active_dispatch_reward_pending = 0
	_dockside_day = 0
	_dockside_candidate_ids.clear()
	_dockside_recruited_today = false
	_dockside_stage = 0
	_duo_dispatch_pity_count = 0
	_story_milestone_triggered_today = false
	_day_start_last_bucket = ""
	_day_start_bucket_streak = 0
	_seen_day_start_ids.clear()
	_last_closed_was_story_milestone = false
	_clear_all_timed_modifiers()
	_connect_bus()
	return true


## 断开总线订阅并释放全部由事件注册的修饰器。
func dispose() -> void:
	_clear_all_timed_modifiers()
	if EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.disconnect(_on_compartment_topology_changed)
	_economy = null
	_flood = null
	_hazards = null
	_crew = null
	_weather = null
	_ops = null


func _connect_bus() -> void:
	if not EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.connect(_on_compartment_topology_changed)


func _on_compartment_topology_changed(_compartment_count: int) -> void:
	_sync_all_timed_modifiers()


## 创建分域确定性随机数生成器（基于 run_seed + day + domain 哈希）。
static func create_domain_rng(run_seed: int, day: int, domain: String) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var h_hi: int = ("%d|%s" % [run_seed, domain]).hash()
	var h_lo: int = ("%d|%d|%s" % [day, run_seed, domain]).hash()
	rng.seed = (h_hi << 32) | (h_lo & 0xFFFFFFFF)
	return rng


func set_run_seed(run_seed: int) -> void:
	_run_seed = run_seed


func get_run_seed() -> int:
	return _run_seed


func get_current_day() -> int:
	return _current_day


func get_captain_speaker_id() -> StringName:
	if _crew == null:
		return &""
	var captain := _crew.get_captain_id()
	if captain != &"" and _crew.get_registry().has_card(captain):
		return captain
	for member: CrewSystem.CompanionState in _crew.get_companions():
		if _crew.get_registry().has_card(member.card_id):
			return member.card_id
	return &""


func get_registry() -> EventCardRegistry:
	return _registry


func set_guest_chronicle_store(store: Variant) -> void:
	_guest_chronicle = store


func get_guest_chronicle_store() -> Variant:
	return _guest_chronicle


func set_gallery_source(source: Variant) -> void:
	_gallery_source = source
	if source != null and source.has_method("add_salvage_pity"):
		_artworks_ref = source


func set_hull_tier_system(hull_tier: Variant) -> void:
	_hull_tier = hull_tier


func set_emergency_item_system(emergency_items: Variant) -> void:
	_emergency_items = emergency_items


func set_artwork_system(artworks: Variant) -> void:
	_artworks_ref = artworks


func get_duo_dispatch_pity_count() -> int:
	return _duo_dispatch_pity_count


func set_duo_dispatch_pity_count(val: int) -> void:
	_duo_dispatch_pity_count = maxi(val, 0)


func is_duo_pity_ready(threshold: int = 1) -> bool:
	return _duo_dispatch_pity_count >= maxi(threshold, 1)


func is_modal_open() -> bool:
	return _modal_open


func get_active_event_id() -> StringName:
	return _active_event_id


func get_active_card() -> Dictionary:
	return _active_card_snapshot.duplicate(true)


func get_auto_popups_today() -> int:
	return _auto_popups_today


func get_flag(flag_name: String, fallback: Variant = null) -> Variant:
	return _flags.get(flag_name, fallback)


func has_flag(flag_name: String) -> bool:
	return _flags.has(flag_name)


func get_flags() -> Dictionary:
	return _flags.duplicate(true)


func get_triggered_unique_ids() -> Array[String]:
	return _triggered_unique_ids.duplicate()


func get_opened_today() -> Array[StringName]:
	return opened_today.duplicate()


func get_dispatch_opened_today() -> Array[StringName]:
	return dispatch_opened_today.duplicate()


func get_timed_modifiers() -> Array[Dictionary]:
	return _timed_modifiers.duplicate(true)


## 跨天推进：重置当日自动弹窗计数，按天数扣减临时修饰器并清理到期条目。
func on_day_started(day: int) -> void:
	var safe_day: int = maxi(day, 1)
	if safe_day > _current_day:
		var elapsed_days: int = safe_day - _current_day
		_tick_timed_modifiers(elapsed_days)
		_current_day = safe_day
	if safe_day != _last_auto_popup_day:
		_last_auto_popup_day = safe_day
		_auto_popups_today = 0
		_story_milestone_triggered_today = false
		_last_closed_was_story_milestone = false
		# 跨日清空当日打开记录与派遣见闻保护域（在黎明自动事件抽取之前完成）。
		opened_today.clear()
		dispatch_opened_today.clear()
	if safe_day != _dockside_day:
		_dockside_day = 0
		_dockside_candidate_ids.clear()
		_dockside_recruited_today = false
		_dockside_stage = 0


func was_last_closed_story_milestone() -> bool:
	return _last_closed_was_story_milestone


func consume_last_closed_story_milestone() -> bool:
	var flag: bool = _last_closed_was_story_milestone
	_last_closed_was_story_milestone = false
	return flag


func get_day_start_last_bucket() -> String:
	return _day_start_last_bucket


func get_day_start_bucket_streak() -> int:
	return _day_start_bucket_streak


## 进入白昼自动触发入口（频道 A）：
## 1) 非招募主线 milestone 拥有独立触发位（必定触发且不消耗当日 day_start 晨间配额）；
## 2) 普通 day_start 严格封顶单日 <= 1，并经 EventPoolBalancer 双桶均衡抽选（50/50 + 防连抽）。
func try_trigger_day_start(context: Dictionary = {}) -> Dictionary:
	var day: int = _resolve_day(context)
	if day > _current_day or day != _last_auto_popup_day:
		on_day_started(day)
	if _modal_open:
		return {}

	var eval_ctx: Dictionary = _build_eval_context(day, context)
	if not _story_milestone_triggered_today:
		var story_card: Dictionary = _pick_from_pool(EventCardRegistry.POOL_MILESTONE, day, eval_ctx, "event_milestone", true)
		if not story_card.is_empty():
			_story_milestone_triggered_today = true
			var story_copy: Dictionary = story_card.duplicate(true)
			story_copy["is_story_milestone"] = true
			return _open_event(story_copy, day, eval_ctx)

	if _auto_popups_today >= 1:
		return {}

	var chosen: Dictionary = _pick_balanced_day_start(day, eval_ctx)
	if chosen.is_empty():
		return {}

	_auto_popups_today += 1
	return _open_event(chosen, day, eval_ctx)


func _pick_balanced_day_start(day: int, eval_ctx: Dictionary) -> Dictionary:
	if _registry == null:
		return {}
	var pool_cards: Array[Dictionary] = _registry.get_cards_by_pool(EventCardRegistry.POOL_DAY_START)
	var eligible: Array[Dictionary] = []
	var best_priority: int = -2147483648
	for card: Dictionary in pool_cards:
		if not _is_card_eligible(card, day, eval_ctx):
			continue
		if dispatch_opened_today.has(StringName(str(card.get("id", "")))):
			continue
		var p: int = int(card.get("priority", 0))
		if p > best_priority:
			best_priority = p
			eligible.clear()
			eligible.append(card)
		elif p == best_priority:
			eligible.append(card)
	if eligible.is_empty():
		return {}
	_draw_serial += 1
	var rng: RandomNumberGenerator = create_domain_rng(_run_seed, day, "event_day_start_bal_%d" % _draw_serial)
	var roster: CrewSystem = eval_ctx.get("crew", _crew) as CrewSystem
	var onboard_lookup := func(member_id: StringName) -> bool:
		return _roster_has_member(roster, member_id)
	var res: Dictionary = EventPoolBalancer.pick_balanced_day_start(
		eligible, _day_start_last_bucket, _day_start_bucket_streak, rng,
		EventPoolBalancer.DEFAULT_STREAK_LIMIT, onboard_lookup, _seen_day_start_ids
	)
	var picked: Dictionary = res.get("card", {}) as Dictionary
	if not picked.is_empty():
		_day_start_last_bucket = str(res.get("bucket", _day_start_last_bucket))
		_day_start_bucket_streak = int(res.get("streak", _day_start_bucket_streak))
	return picked


## 主动触发指定事件池（如 "salvage"）：按优先级与分域 Seeded RNG 抽取并打开弹窗。
func trigger_pool(pool: String, context: Dictionary = {}) -> Dictionary:
	if pool == EventCardRegistry.POOL_GALLERY_VISIT:
		return {}
	if _modal_open or not EventCardRegistry.is_allowed_pool(pool):
		return {}
	var day: int = _resolve_day(context)
	if day > _current_day:
		on_day_started(day)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	var chosen: Dictionary = _pick_from_pool(pool, day, eval_ctx, "event_%s" % pool)
	if chosen.is_empty():
		return {}
	if pool == EventCardRegistry.POOL_SALVAGE and oddity_adapter != null and not voyage_frozen:
		oddity_adapter.stage_salvage(chosen)
	return _open_event(chosen, day, eval_ctx)


## 结算玩家选中的选项并关闭弹窗；若弹窗未开、选项不存在或未解锁，返回 false。
func resolve_option(option_id: StringName, context: Dictionary = {}) -> bool:
	if not _modal_open or _active_event_id == &"" or _active_card_snapshot.is_empty():
		return false
	# 第 20 棒：派遣轻量见闻 / 双人探查战术二选一走专用一次性安全结算（不执行原卡任何效果）。
	var snap_source: String = str(_active_card_snapshot.get("source", ""))
	if snap_source == "dispatch":
		return _resolve_dispatch_story_option(option_id)
	# 频道 B：舷边候船两段式无损浏览与正式结算。
	if snap_source == "dockside_roster":
		return _resolve_dockside_roster_option(option_id, context)
	if snap_source == "dockside_candidate":
		return _resolve_dockside_candidate_option(option_id, context)

	var eval_ctx: Dictionary = _build_eval_context(_current_day, context)
	var target_opt: Dictionary = {}
	for opt_var: Variant in _active_card_snapshot.get("options", []) as Array:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		if (opt.get("id", &"") as StringName) == option_id:
			target_opt = opt
			break

	if target_opt.is_empty():
		return false
	if not bool(target_opt.get("unlocked", true)):
		return false
	if not evaluate_conditions(target_opt.get("conditions", []) as Array, eval_ctx):
		return false

	var event_id_str: String = String(_active_event_id)
	var opt_id_str: String = String(option_id)
	var effects: Array = target_opt.get("effects", []) as Array
	# 招募失败时整组选项不扣费。
	for effect: Dictionary in effects:
		if effect.type == EventCardRegistry.EFF_RECRUIT:
			if _crew == null or not _crew.can_recruit_companion(StringName(effect.params.card_id)) or not preload("res://core/recruitment_pricing.gd").can_pay(target_opt, _economy):
				return false
	var flags_before: Dictionary = get_flags() if oddity_adapter != null else {}
	for eff_idx: int in range(effects.size()):
		var eff_var: Variant = effects[eff_idx]
		if eff_var is Dictionary:
			_execute_effect(eff_var as Dictionary, event_id_str, opt_id_str, eff_idx)
			if voyage_frozen:
				close_modal_without_option()
				return true

	var resolved_event_id: StringName = _active_event_id
	var resolved_card: Dictionary = _active_card_snapshot.duplicate(true)
	_last_closed_was_story_milestone = bool(resolved_card.get("is_story_milestone", false))
	_modal_open = false
	_active_event_id = &""
	_active_card_snapshot.clear()
	if oddity_adapter != null:
		oddity_adapter.on_option_resolved(flags_before, resolved_card)

	EventBus.event_option_resolved.emit(resolved_event_id, option_id, resolved_card)
	EventBus.event_modal_closed.emit(resolved_event_id, option_id)
	return true


## 强制关闭当前事件弹窗（不结算选项效果）。
func close_modal_without_option() -> void:
	if not _modal_open:
		return
	if oddity_adapter != null:
		oddity_adapter.cancel_salvage()
	var closed_id: StringName = _active_event_id
	_last_closed_was_story_milestone = bool(_active_card_snapshot.get("is_story_milestone", false))
	_modal_open = false
	_active_event_id = &""
	_active_card_snapshot.clear()
	_active_dispatch_reward_pending = 0
	_dockside_stage = 0
	EventBus.event_modal_closed.emit(closed_id, &"")


## 派遣轻量见闻 / 双人探查战术二选一确认项：原子关闭并一次性发放选定战利品，严防重复点击双结算。
func _resolve_dispatch_story_option(option_id: StringName) -> bool:
	var target_opt: Dictionary = {}
	var raw_opts: Variant = _active_card_snapshot.get("options", [])
	if raw_opts is Array:
		for opt_var: Variant in (raw_opts as Array):
			if not (opt_var is Dictionary):
				continue
			var opt: Dictionary = opt_var as Dictionary
			if StringName(str(opt.get("id", ""))) == option_id:
				target_opt = opt
				break
	if target_opt.is_empty() or not bool(target_opt.get("unlocked", true)):
		return false
	# 先原子关闭弹窗并清空待发奖励，再发放一次奖励，确保二击 / 重入不再发奖。
	var resolved_event_id: StringName = _active_event_id
	var resolved_card: Dictionary = _active_card_snapshot.duplicate(true)
	var reward: int = maxi(_active_dispatch_reward_pending, 0)
	_active_dispatch_reward_pending = 0
	_modal_open = false
	_active_event_id = &""
	_active_card_snapshot.clear()

	var payload_var: Variant = target_opt.get("dispatch_payload", null)
	if payload_var is Dictionary and not (payload_var as Dictionary).is_empty():
		var payload: Dictionary = payload_var as Dictionary
		var p_scrap: int = maxi(int(payload.get("scrap", 0)), 0)
		var p_jade: int = maxi(int(payload.get("spirit_jade", 0)), 0)
		var p_hull: int = maxi(int(payload.get("hull_heal", 0)), 0)
		var p_item_id: String = str(payload.get("emergency_item_id", "")).strip_edges()
		var p_item_amt: int = maxi(int(payload.get("emergency_item_amount", 0)), 0)
		var p_art_pity: int = maxi(int(payload.get("artwork_pity", 0)), 0)
		if p_scrap > 0 and _economy != null:
			_economy.add_scrap(p_scrap, ScrapEconomy.REASON_DISPATCH)
		if p_jade > 0 and _economy != null:
			_economy.add_spirit_jade(p_jade, ScrapEconomy.REASON_DISPATCH)
		if p_hull > 0 and _hazards != null and _hazards.has_method("modify_hull"):
			var cur_h: int = int(_hazards.get_hull())
			var max_h: int = int(_hazards.get_hull_max())
			if cur_h < max_h:
				_hazards.modify_hull(mini(p_hull, max_h - cur_h), &"dispatch", {"event_id": String(resolved_event_id), "option_id": String(option_id)})
		if p_item_id != "" and p_item_amt > 0 and _emergency_items != null and _emergency_items.has_method("add_item"):
			var item_res: Dictionary = _emergency_items.call("add_item", p_item_id, p_item_amt)
			var item_msg: String = str(item_res.get("reason", "")).strip_edges()
			if item_msg != "":
				EventBus.event_toast.emit(item_msg, resolved_event_id)
		if p_art_pity > 0 and _artworks_ref != null and _artworks_ref.has_method("add_salvage_pity"):
			_artworks_ref.call("add_salvage_pity", p_art_pity)
		resolved_card["resolved_dispatch_payload"] = payload.duplicate(true)
	elif reward > 0 and _economy != null:
		_economy.add_scrap(reward, ScrapEconomy.REASON_DISPATCH)

	EventBus.event_option_resolved.emit(resolved_event_id, option_id, resolved_card)
	EventBus.event_modal_closed.emit(resolved_event_id, option_id)
	return true


## 求值条件数组（全部满足返回 true；空数组返回 true）。
func evaluate_conditions(conditions: Array, context: Dictionary) -> bool:
	for cond_var: Variant in conditions:
		if not (cond_var is Dictionary):
			continue
		if not evaluate_condition(cond_var as Dictionary, context):
			return false
	return true


## 求值单个通用条件芯片（零具体 ID 硬编码）。
func evaluate_condition(cond: Dictionary, context: Dictionary) -> bool:
	var cond_type: String = str(cond.get("type", "")).strip_edges()
	var params: Dictionary = cond.get("params", {}) as Dictionary
	var day: int = int(context.get("day", _current_day))
	var scrap: int = int(context.get("scrap", 0))
	var spirit_jade: int = int(context.get("spirit_jade", 0))
	var deck_cells: int = int(context.get("deck_cells", 0))

	match cond_type:
		EventCardRegistry.COND_MIN_DAY:
			return day >= int(params.get("day", 1))
		EventCardRegistry.COND_MAX_DAY:
			return day <= int(params.get("day", 1))
		EventCardRegistry.COND_MIN_SCRAP:
			return scrap >= int(params.get("amount", 0))
		EventCardRegistry.COND_MIN_SPIRIT_JADE:
			return spirit_jade >= int(params.get("amount", 0))
		EventCardRegistry.COND_MIN_DECK_CELLS:
			return deck_cells >= int(params.get("cells", 0))
		EventCardRegistry.COND_FORECAST_HAS_CHIP:
			var target_chip: String = str(params.get("chip_type", "")).strip_edges()
			var target_chip_kind: String = str(params.get("chip_kind", "")).strip_edges()
			return _context_forecast_has_chip(target_chip, context, target_chip_kind)
		EventCardRegistry.COND_HAS_CREW_TRAIT:
			var target_trait: String = str(params.get("trait_type", "")).strip_edges()
			return _context_has_crew_trait(target_trait, context)
		EventCardRegistry.COND_FREE_SLOT:
			var roster: CrewSystem = context.get("crew", _crew) as CrewSystem
			return roster != null and roster.has_free_crew_slot()
		EventCardRegistry.COND_BLOCK_COUNT:
			var roster: CrewSystem = context.get("crew", _crew) as CrewSystem
			return roster != null and roster.count_built_blocks(StringName(params["block_id"])) >= int(params["count"])
		EventCardRegistry.COND_CREW_ONBOARD, EventCardRegistry.COND_CREW_NOT_ONBOARD:
			var member: Variant = params.get("card_id")
			if not (member is String) or String(member).strip_edges().is_empty():
				return false
			var member_id: StringName = StringName(String(member).strip_edges())
			var roster: CrewSystem = context.get("crew", _crew) as CrewSystem
			var onboard: bool = _roster_has_member(roster, member_id)
			return onboard if cond_type == EventCardRegistry.COND_CREW_ONBOARD else not onboard
		EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM:
			var group := EventCardRegistry.normalize_group_condition_params(params)
			if group.is_empty():
				return false
			var roster: CrewSystem = context.get("crew", _crew) as CrewSystem
			var onboard_count := 0
			for member_id: String in group.card_ids:
				if _roster_has_member(roster, StringName(member_id)):
					onboard_count += 1
			return onboard_count >= int(group.min)
		EventCardRegistry.COND_FLAG_IS:
			var flag_name: String = str(params.get("flag", "")).strip_edges()
			if flag_name == "" or not _flags.has(flag_name):
				return false
			return _flags[flag_name] == params.get("value", true)
		EventCardRegistry.COND_FLAG_NOT_SET:
			var flag_name: String = str(params.get("flag", "")).strip_edges()
			if flag_name == "":
				return false
			return not _flags.has(flag_name) or not bool(_flags[flag_name])
		EventCardRegistry.COND_MIN_MOUNTED_ARTWORKS:
			var g_m: Dictionary = _context_gallery_dict(context)
			var req_m: int = int(params.get("count", 0))
			if g_m.is_empty() or req_m < 1:
				return false
			return int(g_m.get("mounted_groups", 0)) >= req_m
		EventCardRegistry.COND_MIN_THEME_COUNT:
			var g_t: Dictionary = _context_gallery_dict(context)
			var req_t: int = int(params.get("count", 0))
			if g_t.is_empty() or req_t < 1 or not (g_t.get("theme_counts", null) is Dictionary):
				return false
			var tc: Dictionary = g_t["theme_counts"] as Dictionary
			var tid: String = str(params.get("theme_id", "")).strip_edges()
			if tid != "":
				return int(tc.get(tid, 0)) >= req_t
			var best_count: int = 0
			for v: Variant in tc.values():
				best_count = maxi(best_count, int(v))
			return best_count >= req_t
		EventCardRegistry.COND_HAS_GALLERY_ENV:
			var g_e: Dictionary = _context_gallery_dict(context)
			var env_rule_id: String = str(params.get("rule_id", "")).strip_edges()
			if g_e.is_empty() or env_rule_id == "" or not (g_e.get("environment_ids", null) is Array):
				return false
			for item: Variant in (g_e["environment_ids"] as Array):
				if str(item) == env_rule_id:
					return true
			return false
		EventCardRegistry.COND_HAS_EXHIBITION_RESONANCE:
			var g_r: Dictionary = _context_gallery_dict(context)
			var res_rule_id: String = str(params.get("rule_id", "")).strip_edges()
			if g_r.is_empty() or res_rule_id == "" or not (g_r.get("resonance_ids", null) is Array):
				return false
			for item2: Variant in (g_r["resonance_ids"] as Array):
				if str(item2) == res_rule_id:
					return true
			return false
		EventCardRegistry.COND_MIN_HULL_TIER:
			return _context_hull_tier(context) >= int(params.get("tier", 1))
		EventCardRegistry.COND_MAX_HULL_TIER:
			return _context_hull_tier(context) <= int(params.get("tier", 1))
		EventCardRegistry.COND_VOYAGE_MODE:
			return _context_voyage_mode(context) == str(params.get("mode", "")).strip_edges().to_lower()
		EventCardRegistry.COND_HAS_WORKSHOP:
			return _context_has_workshop(context) == bool(params.get("value", true))
		EventCardRegistry.COND_MIN_EMERGENCY_ITEM:
			var req_min: int = maxi(int(params.get("min", 1)), 1)
			var item_id: String = str(params.get("item_id", "")).strip_edges()
			return _context_emergency_item_count(item_id, context) >= req_min
	return false


func _context_hull_tier(context: Dictionary) -> int:
	if context.has("hull_tier"):
		return maxi(int(context["hull_tier"]), 1)
	if _hull_tier != null:
		return maxi(int(_hull_tier.get("unlocked_tier_index")), 1)
	return 1


func _context_voyage_mode(context: Dictionary) -> String:
	if context.has("voyage_mode"):
		return str(context["voyage_mode"]).strip_edges().to_lower()
	var w_ref: WeatherSystem = context.get("weather", _weather) as WeatherSystem
	if w_ref != null and w_ref.has_method("get_voyage_mode"):
		return str(w_ref.get_voyage_mode()).strip_edges().to_lower()
	return "standard"


func _context_has_workshop(context: Dictionary) -> bool:
	if context.has("has_workshop"):
		return bool(context["has_workshop"])
	var eis: Variant = context.get("emergency_items", _emergency_items)
	if eis != null and eis.has_method("has_active_workshop"):
		return bool(eis.call("has_active_workshop"))
	return false


func _context_emergency_item_count(item_id: String, context: Dictionary) -> int:
	if context.has("emergency_item_counts") and context["emergency_item_counts"] is Dictionary:
		var counts: Dictionary = context["emergency_item_counts"] as Dictionary
		if item_id == "":
			var total: int = 0
			for v: Variant in counts.values():
				total += maxi(int(v), 0)
			return total
		return maxi(int(counts.get(item_id, 0)), 0)
	var eis: Variant = context.get("emergency_items", _emergency_items)
	if eis == null:
		return 0
	if item_id == "":
		return int(eis.call("get_total_count")) if eis.has_method("get_total_count") else 0
	return int(eis.call("get_count", item_id)) if eis.has_method("get_count") else 0


static func _context_gallery_dict(context: Dictionary) -> Dictionary:
	if context.get("gallery", null) is Dictionary:
		return context["gallery"] as Dictionary
	return {}


func _resolve_day(context: Dictionary) -> int:
	return maxi(int(context.get("day", _current_day)), 1)


func _build_eval_context(day: int, overrides: Dictionary) -> Dictionary:
	var scrap: int = _economy.get_scrap() if _economy != null else 0
	var jade: int = _economy.get_spirit_jade() if _economy != null else 0
	var deck_cells: int = (_ops.get_total_deck_columns() * 2) if _ops != null else 0
	var ctx: Dictionary = {
		"day": day,
		"scrap": int(overrides.get("scrap", scrap)),
		"spirit_jade": int(overrides.get("spirit_jade", jade)),
		"deck_cells": int(overrides.get("deck_cells", deck_cells)),
		"weather": overrides.get("weather", _weather),
		"crew": overrides.get("crew", _crew),
	}
	if overrides.has("forecast_chips"):
		ctx["forecast_chips"] = overrides["forecast_chips"]
	if overrides.has("crew_traits"):
		ctx["crew_traits"] = overrides["crew_traits"]
	var gallery_dict: Dictionary = {}
	if overrides.has("gallery") and overrides["gallery"] is Dictionary:
		gallery_dict = (overrides["gallery"] as Dictionary).duplicate(true)
	elif _gallery_source != null and is_instance_valid(_gallery_source) and _gallery_source.has_method("get_curation_snapshot"):
		var snap: Variant = _gallery_source.call("get_curation_snapshot")
		if snap is Dictionary:
			gallery_dict = (snap as Dictionary).duplicate(true)
	if not gallery_dict.is_empty():
		ctx["gallery"] = gallery_dict
	for pass_key: String in ["phase", "dawn_handled", "modal_conflict", "modal_open", "run_state", "hull_tier", "voyage_mode", "has_workshop", "emergency_items", "emergency_item_counts"]:
		if overrides.has(pass_key):
			ctx[pass_key] = overrides[pass_key]
	if not ctx.has("hull_tier") and _hull_tier != null:
		ctx["hull_tier"] = maxi(int(_hull_tier.get("unlocked_tier_index")), 1)
	if not ctx.has("emergency_items") and _emergency_items != null:
		ctx["emergency_items"] = _emergency_items
	return ctx


func _context_forecast_has_chip(target_chip: String, context: Dictionary, target_chip_kind: String = "") -> bool:
	if target_chip == "":
		return false
	if context.has("forecast_chips") and (context["forecast_chips"] is Array):
		for item: Variant in context["forecast_chips"] as Array:
			if item is String and str(item) == target_chip and target_chip_kind == "":
				return true
			if item is Dictionary and str((item as Dictionary).get("type", "")) == target_chip:
				if target_chip_kind == "":
					return true
				var ip: Variant = (item as Dictionary).get("params", {})
				if ip is Dictionary and str((ip as Dictionary).get("kind", "")).strip_edges() == target_chip_kind:
					return true
		return false

	var weather_ref: WeatherSystem = context.get("weather", _weather) as WeatherSystem
	if weather_ref == null:
		return false
	var cards_to_check: Array[Dictionary] = []
	if weather_ref.has_method("get_forecast_effective_cards"):
		cards_to_check = weather_ref.get_forecast_effective_cards()
	if cards_to_check.is_empty() and weather_ref.has_method("get_active_effective_cards"):
		cards_to_check = weather_ref.get_active_effective_cards()
	if cards_to_check.is_empty():
		var fallback_card: Dictionary = weather_ref.get_forecast_card()
		if fallback_card.is_empty():
			fallback_card = weather_ref.get_active_card()
		if not fallback_card.is_empty():
			cards_to_check.append(fallback_card)
	for card: Dictionary in cards_to_check:
		for chip_var: Variant in card.get("chips", []) as Array:
			if chip_var is Dictionary and str((chip_var as Dictionary).get("type", "")) == target_chip:
				if target_chip_kind == "":
					return true
				var cp: Variant = (chip_var as Dictionary).get("params", {})
				if cp is Dictionary and str((cp as Dictionary).get("kind", "")).strip_edges() == target_chip_kind:
					return true
	return false


func _context_has_crew_trait(target_trait: String, context: Dictionary) -> bool:
	if target_trait == "":
		return false
	if context.has("crew_traits") and (context["crew_traits"] is Array):
		for item: Variant in context["crew_traits"] as Array:
			if item is String and str(item) == target_trait:
				return true
			if item is Dictionary and str((item as Dictionary).get("type", "")) == target_trait:
				return true
		return false

	var crew_ref: CrewSystem = context.get("crew", _crew) as CrewSystem
	if crew_ref == null:
		return false
	var captain: Dictionary = crew_ref.get_captain_card()
	if _card_has_trait(captain, target_trait):
		return true
	for comp: CrewSystem.CompanionState in crew_ref.get_companions():
		if comp != null and _card_has_trait(comp.card, target_trait):
			return true
	return false


static func _card_has_trait(card: Dictionary, target_trait: String) -> bool:
	if card.is_empty():
		return false
	var raw_traits: Variant = card.get("traits", [])
	if not (raw_traits is Array):
		return false
	for t_var: Variant in raw_traits as Array:
		if t_var is String and str(t_var) == target_trait:
			return true
		if t_var is Dictionary and str((t_var as Dictionary).get("type", "")) == target_trait:
			return true
	return false


func _is_card_eligible(card: Dictionary, day: int, eval_ctx: Dictionary) -> bool:
	var id_str: String = String(card.get("id", &""))
	if id_str == "":
		return false
	if bool(card.get("unique_per_run", false)) and _triggered_unique_ids.has(id_str):
		return false
	if _cooldown_until_day.has(id_str) and day < int(_cooldown_until_day[id_str]):
		return false
	return evaluate_conditions(card.get("conditions", []) as Array, eval_ctx)


static func _card_has_recruit_effect(card: Dictionary) -> bool:
	var raw_opts: Variant = card.get("options", [])
	if not (raw_opts is Array):
		return false
	for opt_var: Variant in (raw_opts as Array):
		if not (opt_var is Dictionary):
			continue
		var raw_effs: Variant = (opt_var as Dictionary).get("effects", [])
		if not (raw_effs is Array):
			continue
		for eff_var: Variant in (raw_effs as Array):
			if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == EventCardRegistry.EFF_RECRUIT:
				return true
	return false


static func _get_card_recruit_crew_id(card: Dictionary) -> StringName:
	var raw_opts: Variant = card.get("options", [])
	if not (raw_opts is Array):
		return &""
	for opt_var: Variant in (raw_opts as Array):
		if not (opt_var is Dictionary):
			continue
		var raw_effs: Variant = (opt_var as Dictionary).get("effects", [])
		if not (raw_effs is Array):
			continue
		for eff_var: Variant in (raw_effs as Array):
			if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == EventCardRegistry.EFF_RECRUIT:
				var p: Dictionary = (eff_var as Dictionary).get("params", {}) as Dictionary
				var cid: String = str(p.get("card_id", "")).strip_edges()
				if cid != "":
					return StringName(cid)
	return &""


func _pick_from_pool(pool: String, day: int, eval_ctx: Dictionary, domain: String, exclude_recruit: bool = false) -> Dictionary:
	if _registry == null:
		return {}
	var pool_cards: Array[Dictionary] = _registry.get_cards_by_pool(pool)
	var eligible: Array[Dictionary] = []
	var best_priority: int = -2147483648
	var oddity_round: bool = pool == EventCardRegistry.POOL_SALVAGE and oddity_adapter != null
	var guarantee_due: bool = oddity_round and oddity_adapter.guarantee_due()
	var guarantee_candidates: Array[Dictionary] = []
	for card: Dictionary in pool_cards:
		if exclude_recruit and _card_has_recruit_effect(card):
			continue
		if not _is_card_eligible(card, day, eval_ctx):
			continue
		# 普通抽取额外排除派遣见闻保护域（保护未来 cooldown_days == 0 的新卡）；普通事件间保持既有语义。
		if dispatch_opened_today.has(StringName(str(card.get("id", "")))):
			continue
		if oddity_round and oddity_adapter.is_unlocked_oddity(card):
			continue
		if guarantee_due:
			guarantee_candidates.append(card)
		var p: int = int(card.get("priority", 0))
		if p > best_priority:
			best_priority = p
			eligible.clear()
			eligible.append(card)
		elif p == best_priority:
			eligible.append(card)

	if guarantee_due:
		var guaranteed := oddity_adapter.pick_salvage_guarantee(guarantee_candidates, _run_seed, day)
		if not guaranteed.is_empty():
			return guaranteed
	if eligible.is_empty():
		return {}
	if eligible.size() == 1:
		return eligible[0]

	var total_weight: int = 0
	for card: Dictionary in eligible:
		total_weight += maxi(int(card.get("weight", 1)), 1)
	_draw_serial += 1
	var rng: RandomNumberGenerator = create_domain_rng(_run_seed, day, "%s_%d" % [domain, _draw_serial])
	var roll: int = rng.randi_range(1, total_weight)
	var acc: int = 0
	for card: Dictionary in eligible:
		acc += maxi(int(card.get("weight", 1)), 1)
		if acc >= roll:
			return card
	return eligible[eligible.size() - 1]


func _lock_reason(chip: Dictionary, context: Dictionary) -> String:
	var p: Dictionary = chip.params
	match chip.type:
		EventCardRegistry.COND_MIN_SCRAP:
			return "废料不足：需 %d" % p.amount
		EventCardRegistry.COND_MIN_SPIRIT_JADE:
			return "奉纳玉不足：需 %d" % p.amount
		EventCardRegistry.COND_MIN_DECK_CELLS:
			return "甲板不足：需 %d 格" % p.cells
		EventCardRegistry.COND_FREE_SLOT:
			return "需空余同伴席位"
		EventCardRegistry.COND_BLOCK_COUNT:
			var block := BlockCatalog.get_definition(block_catalog, StringName(p.block_id))
			return "需建成 %s × %d" % [block.display_name if block else "指定设施", p.count]
		EventCardRegistry.COND_CREW_ONBOARD, EventCardRegistry.COND_CREW_NOT_ONBOARD:
			var roster: CrewSystem = context.get("crew", _crew)
			var card := roster.get_registry().get_card(StringName(p.card_id)) if roster else {}
			return "需 %s %s" % [card.get("name", "指定同伴"), "在船" if chip.type == EventCardRegistry.COND_CREW_ONBOARD else "不在船"]
		EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM:
			return "需指定同伴 %d 人在船" % p.min
		EventCardRegistry.COND_MIN_DAY:
			return "需第 %d 天起" % p.day
		EventCardRegistry.COND_MAX_DAY:
			return "仅限前 %d 天" % p.day
		EventCardRegistry.COND_FORECAST_HAS_CHIP:
			return "当前海况不符"
		EventCardRegistry.COND_HAS_CREW_TRAIT:
			return "缺少所需的船员特性"
		EventCardRegistry.COND_MIN_MOUNTED_ARTWORKS:
			return "展品数量不足"
		EventCardRegistry.COND_MIN_THEME_COUNT:
			return "主题展品数量不足"
		EventCardRegistry.COND_HAS_GALLERY_ENV:
			return "展厅环境未达成"
		EventCardRegistry.COND_HAS_EXHIBITION_RESONANCE:
			return "同层联展未达成"
		EventCardRegistry.COND_MIN_HULL_TIER:
			return "需第 %d 世代船体" % int(p.get("tier", 1))
		EventCardRegistry.COND_MAX_HULL_TIER:
			return "仅限第 %d 世代及以下" % int(p.get("tier", 1))
		EventCardRegistry.COND_VOYAGE_MODE:
			return "当前航程模式不符"
		EventCardRegistry.COND_HAS_WORKSHOP:
			return "需建成蒸汽工坊" if bool(p.get("value", true)) else "未建工坊方可触发"
		EventCardRegistry.COND_MIN_EMERGENCY_ITEM:
			var req_i: String = str(p.get("item_id", "")).strip_edges()
			var req_n: int = maxi(int(p.get("min", 1)), 1)
			if req_i != "" and _emergency_items != null and _emergency_items.has_method("get_item_def"):
				var idef: Dictionary = _emergency_items.call("get_item_def", req_i)
				var iname: String = str(idef.get("name", "应急道具"))
				return "需持有 %s × %d" % [iname, req_n]
			return "需持有应急道具 × %d" % req_n
	return ""


## 该选项是否包含会扣减船体耐久的 modify_hull 效果。
func _option_reduces_hull(opt: Dictionary) -> bool:
	var raw_effects: Variant = opt.get("effects", [])
	if not (raw_effects is Array):
		return false
	for effect_var: Variant in raw_effects as Array:
		if not (effect_var is Dictionary):
			continue
		var effect: Dictionary = effect_var as Dictionary
		if str(effect.get("type", "")) != "modify_hull":
			continue
		var params: Dictionary = effect.get("params", {}) as Dictionary
		if int(params.get("delta", 0)) < 0:
			return true
	return false


## 随机选项事件正废料奖励天数阶梯缩放（画廊参访与负向消耗不缩放）。
static func get_scrap_day_scale(day: int, pool: String = "") -> float:
	if pool == "gallery_visit":
		return 1.0
	if day <= 4:
		return 1.0
	if day <= 8:
		return 1.35
	if day <= 12:
		return 1.75
	return 2.15


static func _option_has_positive_scrap(opt: Dictionary) -> bool:
	var effects: Variant = opt.get("effects", [])
	if not (effects is Array):
		return false
	for eff_var: Variant in (effects as Array):
		if not (eff_var is Dictionary):
			continue
		var eff: Dictionary = eff_var as Dictionary
		if str(eff.get("type", "")) != EventCardRegistry.EFF_ADD_SCRAP:
			continue
		var params: Dictionary = eff.get("params", {}) as Dictionary
		if int(params.get("amount", 0)) > 0:
			return true
	return false


func _open_event(card: Dictionary, day: int, eval_ctx: Dictionary) -> Dictionary:
	if voyage_frozen:
		return {}
	var evaluated: Dictionary = card.duplicate(true)
	var scrap_scale: float = get_scrap_day_scale(day, str(evaluated.get("pool", "")))
	var raw_opts: Array = evaluated.get("options", []) as Array
	var eval_opts: Array[Dictionary] = []
	for opt_var: Variant in raw_opts:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = (opt_var as Dictionary).duplicate(true)
		if _crew != null:
			preload("res://core/recruitment_pricing.gd").apply(opt, _crew.get_onboard_crew_count())
		var reasons := PackedStringArray()
		var internal := false
		for chip: Dictionary in opt.get("conditions", []):
			if evaluate_condition(chip, eval_ctx):
				continue
			var reason := _lock_reason(chip, eval_ctx)
			if reason.is_empty():
				internal = true
			else:
				reasons.append("[%s]" % reason)
		opt["unlocked"] = reasons.is_empty() and not internal
		opt["visible"] = opt.unlocked or (not internal and not opt.get("hide_if_locked", false))
		opt["lock_reason"] = " ".join(reasons)
		if scrap_scale > 1.0 and _option_has_positive_scrap(opt):
			var hint: String = str(opt.get("effect_hint", ""))
			var scale_note: String = "（航程废料 ×%.2f）" % scrap_scale
			if hint.is_empty():
				opt["effect_hint"] = scale_note
			elif not hint.contains("航程废料"):
				opt["effect_hint"] = hint + scale_note
		# 1 血防呆：船体仅剩 1 点时，任何会扣船体的选项自动追加醒目沉船警告（不锁死点击）。
		if _hazards != null and _hazards.get_hull() <= 1 and _option_reduces_hull(opt):
			opt["lethal_hull_warning"] = "【警告：选择此项将直接沉船】"
		eval_opts.append(opt)
	evaluated["options"] = eval_opts

	var card_id: StringName = evaluated.get("id", &"") as StringName
	var id_str: String = String(card_id)
	_record_day_start_seen(evaluated)
	if bool(evaluated.get("unique_per_run", false)) and not _triggered_unique_ids.has(id_str):
		_triggered_unique_ids.append(id_str)
	var cd_days: int = int(evaluated.get("cooldown_days", 0))
	if cd_days > 0:
		_cooldown_until_day[id_str] = day + cd_days

	_active_event_id = card_id
	_active_card_snapshot = evaluated.duplicate(true)
	_active_dispatch_reward_pending = 0
	_modal_open = true
	if not opened_today.has(card_id):
		opened_today.append(card_id)

	EventBus.event_triggered.emit(_active_event_id, evaluated.duplicate(true))
	EventBus.event_modal_opened.emit(_active_event_id, evaluated.duplicate(true))
	return evaluated


func _execute_effect(eff: Dictionary, event_id_str: String, opt_id_str: String, eff_idx: int) -> void:
	var eff_type: String = str(eff.get("type", ""))
	var params: Dictionary = eff.get("params", {}) as Dictionary

	match eff_type:
		EventCardRegistry.EFF_ADD_SCRAP:
			if _economy != null:
				var amt: int = int(params.get("amount", 0))
				if amt > 0:
					var scale: float = get_scrap_day_scale(_current_day, str(_active_card_snapshot.get("pool", "")))
					amt = roundi(float(amt) * scale)
					_economy.add_scrap(amt, ScrapEconomy.REASON_EVENT)
				elif amt < 0:
					_economy.spend_scrap(mini(-amt, _economy.get_scrap()), ScrapEconomy.REASON_EVENT)
		EventCardRegistry.EFF_ADD_SPIRIT_JADE:
			if _economy != null:
				var amt: int = int(params.get("amount", 0))
				_economy.add_spirit_jade(amt, ScrapEconomy.REASON_EVENT)
		EventCardRegistry.EFF_MODIFY_HULL:
			if _hazards != null:
				var delta: int = int(params.get("delta", 0))
				if delta != 0:
					# 正负耐久变更统一走 modify_hull（正向恢复不经闪避/首次保护/减伤池；
					# 负向遵守原 lethal_flood / 致命规则；若已沉船/冻结则在循环处立即终止后续效果）。
					_hazards.modify_hull(delta, &"event", {"event_id": event_id_str, "option_id": opt_id_str})
		EventCardRegistry.EFF_ADD_TEMP_MODIFIER:
			var target: String = str(params.get("target", "")).to_lower()
			var stat_key: String = str(params.get("stat_key", ""))
			var op_str: String = str(params.get("op", "ADD")).to_upper()
			var value: float = float(params.get("value", 0.0))
			var duration_days: int = maxi(int(params.get("duration_days", 1)), 1)
			var src_id: String = "event:%s:%s:%s:%d:%d" % [
				event_id_str, opt_id_str, stat_key, _current_day, eff_idx
			]
			apply_status_effect(target, stat_key, op_str, value, duration_days, src_id)
		EventCardRegistry.EFF_SET_FLAG:
			var flag_name: String = str(params.get("flag", "")).strip_edges()
			if flag_name != "":
				_flags[flag_name] = params.get("value", true)
		EventCardRegistry.EFF_RECRUIT:
			if _crew != null:
				_crew.recruit_companion(StringName(params["card_id"]))
		EventCardRegistry.EFF_EMIT_TOAST:
			var msg: String = str(params.get("message", "")).strip_edges()
			if msg != "":
				EventBus.event_toast.emit(msg, StringName(event_id_str))
		EventCardRegistry.EFF_RECORD_GUEST_VISIT:
			if _guest_chronicle != null and is_instance_valid(_guest_chronicle) and _guest_chronicle.has_method("record_visit"):
				_guest_chronicle.call("record_visit", str(params.get("guest_key", "")), str(params.get("display_name", "")))
		EventCardRegistry.EFF_ADD_EMERGENCY_ITEM:
			if _emergency_items != null and _emergency_items.has_method("add_item"):
				var raw_item_id: String = str(params.get("item_id", "")).strip_edges()
				var resolved_id: String = resolve_forecast_matched_item_id() if raw_item_id == "forecast_match" else raw_item_id
				var amount: int = maxi(int(params.get("amount", 1)), 1)
				var res: Dictionary = _emergency_items.call("add_item", resolved_id, amount)
				var toast_msg: String = str(res.get("reason", "")).strip_edges()
				if toast_msg != "":
					EventBus.event_toast.emit(toast_msg, StringName(event_id_str))


func _ensure_weather_item_map() -> Dictionary:
	if not _weather_item_map_loaded:
		_weather_item_map_loaded = true
		_weather_item_map_cache.clear()
		var cfg: Dictionary = ConfigLoader.load_dict("res://data/dispatch_config.json")
		var raw_stations: Variant = cfg.get("stations", [])
		if raw_stations is Array:
			for st_var: Variant in (raw_stations as Array):
				if st_var is Dictionary:
					var dtl: Variant = (st_var as Dictionary).get("duo_tactical_loot", null)
					if dtl is Dictionary:
						var wmap: Variant = (dtl as Dictionary).get("weather_item_map", null)
						if wmap is Dictionary:
							_weather_item_map_cache = (wmap as Dictionary).duplicate(true)
							break
	return _weather_item_map_cache


## 纯数据驱动：根据今夜全部预报/生效天气卡的芯片类型与 dispatch_config.json 的映射表匹配最对口应急道具 ID。
func resolve_forecast_matched_item_id(weather_item_map_override: Dictionary = {}) -> String:
	var wmap: Dictionary = weather_item_map_override if not weather_item_map_override.is_empty() else _ensure_weather_item_map()
	if wmap.is_empty():
		return ""
	var cards_to_check: Array[Dictionary] = []
	if _weather != null:
		if _weather.has_method("get_forecast_effective_cards"):
			cards_to_check = _weather.get_forecast_effective_cards()
		if cards_to_check.is_empty() and _weather.has_method("get_active_effective_cards"):
			cards_to_check = _weather.get_active_effective_cards()
		if cards_to_check.is_empty():
			var c: Dictionary = _weather.get_forecast_card()
			if c.is_empty():
				c = _weather.get_active_card()
			if not c.is_empty():
				cards_to_check.append(c)
	for card: Dictionary in cards_to_check:
		for chip_var: Variant in (card.get("chips", []) as Array):
			if not (chip_var is Dictionary):
				continue
			var ctype: String = str((chip_var as Dictionary).get("type", "")).strip_edges()
			if ctype != "" and ctype != "default" and wmap.has(ctype):
				var mapped: String = str(wmap[ctype]).strip_edges()
				if mapped != "":
					return mapped
	return str(wmap.get("default", "")).strip_edges()


## 通用状态/事件效果入口：登记一条带持续天数的临时修饰器并立即生效。
## 支持 target = flood / hazard / captain；其中 captain + captain_scale_mult 驱动主控船长 visual_scale_mult。
func apply_status_effect(
	target: String,
	stat_key: String,
	op_str: String,
	value: float,
	duration_days: int,
	source_id: String = ""
) -> bool:
	var norm_target: String = target.strip_edges().to_lower()
	var key: String = stat_key.strip_edges()
	var norm_op: String = op_str.strip_edges().to_upper()
	if norm_target == "" or key == "" or not EventCardRegistry.ALLOWED_MODIFIER_TARGETS.has(norm_target):
		return false
	if not EventCardRegistry.ALLOWED_MODIFIER_OPS.has(norm_op) or not is_finite(value):
		return false
	var days: int = maxi(duration_days, 1)
	var src: String = source_id.strip_edges()
	if src == "":
		src = "status:%s:%s:%d:%d" % [norm_target, key, _current_day, _timed_modifiers.size()]
	var entry: Dictionary = {
		"source_id": src,
		"target": norm_target,
		"stat_key": key,
		"op": norm_op,
		"value": value,
		"remaining_days": days,
	}
	_timed_modifiers.append(entry)
	_apply_timed_modifier(entry)
	return true


## 预判 hull_patch 是否会发生满血转化（只读无副作用，供结算前计算兜底/总额度）。
func is_hull_patch_overflow() -> bool:
	if _hazards == null:
		return true
	return int(_hazards.get_hull()) >= int(_hazards.get_hull_max())


## 第 24.8 棒：异闻探查随机实用 Buff 落效入口（数据驱动，复用既有修饰器栈与船体管线）。
## - temp_modifier：走 apply_status_effect 登记定时修饰器并立即写入 FloodSystem / HazardManager；
## - hull_patch：船体未满时经 HazardManager.modify_hull 免费回血（不扣废料），满血或船体不可用返回 overflow=true 由派遣层安全转废料；
## 返回执行明细字典，绝不调用全局随机。
func apply_investigation_buff_effect(buff: Dictionary, value: float, source_id: String = "") -> Dictionary:
	var effect_type: String = str(buff.get("effect_type", "temp_modifier")).strip_edges()
	var duration_days: int = maxi(int(buff.get("duration_days", 1)), 1)
	if effect_type == "temp_modifier":
		var target: String = str(buff.get("target", "flood")).strip_edges()
		var stat_key: String = str(buff.get("stat_key", "")).strip_edges()
		var op_str: String = str(buff.get("op", "ADD")).strip_edges()
		if target == "" or stat_key == "":
			return {"applied": false, "effect_type": effect_type, "value": value}
		var ok: bool = apply_status_effect(target, stat_key, op_str, value, duration_days, source_id)
		return {
			"applied": ok,
			"effect_type": effect_type,
			"target": target,
			"stat_key": stat_key,
			"op": op_str.to_upper(),
			"value": value,
			"duration_days": duration_days,
		}
	elif effect_type == "hull_patch":
		if _hazards != null and _hazards.has_method("modify_hull"):
			var cur_hull: int = int(_hazards.get_hull())
			var hull_max: int = int(_hazards.get_hull_max())
			if cur_hull < hull_max:
				var heal_amt: int = clampi(int(round(value)), 1, hull_max - cur_hull)
				_hazards.modify_hull(heal_amt, &"investigation", {"reason": "investigation_hull_patch"})
				return {
					"applied": true,
					"effect_type": effect_type,
					"healed": heal_amt,
					"hull": int(_hazards.get_hull()),
					"hull_max": hull_max,
					"overflow": false,
				}
			return {
				"applied": true,
				"effect_type": effect_type,
				"healed": 0,
				"hull": cur_hull,
				"hull_max": hull_max,
				"overflow": true,
			}
		return {"applied": false, "effect_type": effect_type, "healed": 0, "overflow": true}
	return {"applied": false, "effect_type": effect_type}


func _apply_timed_modifier(entry: Dictionary) -> void:
	var src_id: StringName = StringName(str(entry.get("source_id", "")))
	if src_id == &"":
		return
	var target: String = str(entry.get("target", "")).to_lower()
	var stat_key_str: String = str(entry.get("stat_key", ""))
	var op_str: String = str(entry.get("op", "ADD")).to_upper()
	var value: float = float(entry.get("value", 0.0))

	if target == "flood" and _flood != null:
		if stat_key_str == STAT_PUMP_EFFICIENCY:
			var bonus: float = (value - 1.0) if op_str == "OVERRIDE" else value
			for comp: FloodSystem.Compartment in _flood.get_compartments():
				_flood.set_compartment_pump_modifier(comp.id, src_id, bonus, -1.0)
		else:
			_flood.set_stat_modifier(src_id, StringName(stat_key_str), _parse_modifier_op(op_str), value, -1.0)
	elif target == "hazard" and _hazards != null:
		_hazards.set_stat_modifier(src_id, StringName(stat_key_str), _parse_modifier_op(op_str), value, -1.0)
	elif target == "captain" and _crew != null:
		if stat_key_str == STAT_CAPTAIN_SCALE_MULT or stat_key_str == "visual_scale_mult":
			_crew.set_captain_scale_mult_modifier(src_id, _parse_modifier_op(op_str), value)


func _remove_timed_modifier(entry: Dictionary) -> void:
	var src_id: StringName = StringName(str(entry.get("source_id", "")))
	if src_id == &"":
		return
	if _flood != null:
		_flood.remove_stat_modifiers_by_source(src_id)
		_flood.remove_pump_modifiers_by_source(src_id)
	if _hazards != null:
		_hazards.remove_stat_modifiers_by_source(src_id)
	if _crew != null and str(entry.get("target", "")).to_lower() == "captain":
		_crew.remove_captain_scale_mult_modifier(src_id)


func _sync_all_timed_modifiers() -> void:
	for entry: Dictionary in _timed_modifiers:
		_apply_timed_modifier(entry)


func _clear_all_timed_modifiers() -> void:
	for entry: Dictionary in _timed_modifiers:
		_remove_timed_modifier(entry)
	_timed_modifiers.clear()


func _tick_timed_modifiers(elapsed_days: int) -> void:
	if elapsed_days <= 0 or _timed_modifiers.is_empty():
		return
	var kept: Array[Dictionary] = []
	for entry: Dictionary in _timed_modifiers:
		var rem: int = int(entry.get("remaining_days", 0)) - elapsed_days
		if rem <= 0:
			_remove_timed_modifier(entry)
		else:
			entry["remaining_days"] = rem
			kept.append(entry)
	_timed_modifiers = kept


static func _parse_modifier_op(op_str: String) -> int:
	match op_str.strip_edges().to_upper():
		"MULT":
			return ModifierStack.Op.MULT
		"OVERRIDE":
			return ModifierStack.Op.OVERRIDE
		_:
			return ModifierStack.Op.ADD


## 导出版本化纯数据状态快照。
func export_state() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"run_seed": _run_seed,
		"current_day": _current_day,
		"last_auto_popup_day": _last_auto_popup_day,
		"auto_popups_today": _auto_popups_today,
		"draw_serial": _draw_serial,
		"triggered_unique_ids": _triggered_unique_ids.duplicate(),
		"cooldown_until_day": _cooldown_until_day.duplicate(true),
		"flags": _flags.duplicate(true),
		"active_event_id": String(_active_event_id),
		"active_card_snapshot": _active_card_snapshot.duplicate(true),
		"modal_open": _modal_open,
		"timed_modifiers": _timed_modifiers.duplicate(true),
		"opened_today": _name_array_to_strings(opened_today),
		"dispatch_opened_today": _name_array_to_strings(dispatch_opened_today),
		"dispatch_seen": _dispatch_deck.seen.duplicate(),
		"dispatch_recent": _dispatch_deck.recent.duplicate(),
		"dockside_day": _dockside_day,
		"dockside_candidate_ids": _name_array_to_strings(_dockside_candidate_ids),
		"dockside_recruited_today": _dockside_recruited_today,
		"duo_dispatch_pity_count": _duo_dispatch_pity_count,
		"story_milestone_triggered_today": _story_milestone_triggered_today,
		"day_start_last_bucket": _day_start_last_bucket,
		"day_start_bucket_streak": _day_start_bucket_streak,
		"seen_day_start_ids": _seen_day_start_ids.duplicate(),
	}


static func _name_array_to_strings(names: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for name_item: StringName in names:
		out.append(String(name_item))
	return out


## 从版本化纯数据状态快照恢复事件记录、旗标、定时修饰器与当前弹窗态。
func import_state(data: Dictionary) -> void:
	_clear_all_timed_modifiers()
	_triggered_unique_ids.clear()
	_cooldown_until_day.clear()
	_flags.clear()
	_active_event_id = &""
	_active_card_snapshot.clear()
	_modal_open = false
	opened_today.clear()
	dispatch_opened_today.clear()
	_dispatch_deck.restore(data.get("dispatch_seen", {}), data.get("dispatch_recent", []))
	_active_dispatch_reward_pending = 0
	_dockside_day = 0
	_dockside_candidate_ids.clear()
	_dockside_recruited_today = false
	_dockside_stage = 0
	_duo_dispatch_pity_count = 0
	_story_milestone_triggered_today = false
	_day_start_last_bucket = ""
	_day_start_bucket_streak = 0
	_seen_day_start_ids.clear()
	_last_closed_was_story_milestone = false

	if data.is_empty():
		return

	_run_seed = int(data.get("run_seed", _run_seed))
	_current_day = maxi(int(data.get("current_day", 1)), 1)
	_last_auto_popup_day = maxi(int(data.get("last_auto_popup_day", _current_day)), 1)
	_auto_popups_today = maxi(int(data.get("auto_popups_today", 0)), 0)
	_draw_serial = maxi(int(data.get("draw_serial", 0)), 0)

	var raw_unique: Variant = data.get("triggered_unique_ids", [])
	if raw_unique is Array:
		for u: Variant in raw_unique as Array:
			var u_str: String = str(u).strip_edges()
			if u_str != "" and not _triggered_unique_ids.has(u_str):
				_triggered_unique_ids.append(u_str)

	var raw_cd: Variant = data.get("cooldown_until_day", {})
	if raw_cd is Dictionary:
		for k: Variant in (raw_cd as Dictionary).keys():
			_cooldown_until_day[str(k)] = int((raw_cd as Dictionary)[k])

	var raw_flags: Variant = data.get("flags", {})
	if raw_flags is Dictionary:
		_flags = (raw_flags as Dictionary).duplicate(true)

	# 旧档缺失 opened_today / dispatch_opened_today 时默认空数组。
	var raw_opened: Variant = data.get("opened_today", [])
	if raw_opened is Array:
		for item: Variant in (raw_opened as Array):
			var opened_str: String = str(item).strip_edges()
			if opened_str != "" and not opened_today.has(StringName(opened_str)):
				opened_today.append(StringName(opened_str))
	var raw_dispatch_opened: Variant = data.get("dispatch_opened_today", [])
	if raw_dispatch_opened is Array:
		for item: Variant in (raw_dispatch_opened as Array):
			var dispatch_str: String = str(item).strip_edges()
			if dispatch_str != "" and not dispatch_opened_today.has(StringName(dispatch_str)):
				dispatch_opened_today.append(StringName(dispatch_str))

	# v0.5 可选字段：旧档缺失时自动保持安全默认值。
	_dockside_day = maxi(int(data.get("dockside_day", 0)), 0)
	_dockside_recruited_today = bool(data.get("dockside_recruited_today", false))
	_duo_dispatch_pity_count = maxi(int(data.get("duo_dispatch_pity_count", 0)), 0)
	_story_milestone_triggered_today = bool(data.get("story_milestone_triggered_today", false))
	_day_start_last_bucket = str(data.get("day_start_last_bucket", "")).strip_edges()
	_day_start_bucket_streak = maxi(int(data.get("day_start_bucket_streak", 0)), 0)
	var raw_seen: Variant = data.get("seen_day_start_ids", [])
	if raw_seen is Array:
		for item: Variant in raw_seen:
			if item is String:
				var seen_id: String = item.strip_edges()
				if not seen_id.is_empty() and not _seen_day_start_ids.has(seen_id):
					_seen_day_start_ids.append(seen_id)
	var raw_dockside: Variant = data.get("dockside_candidate_ids", [])
	if raw_dockside is Array:
		for item_d: Variant in (raw_dockside as Array):
			var d_str: String = str(item_d).strip_edges()
			if d_str != "" and not _dockside_candidate_ids.has(StringName(d_str)):
				_dockside_candidate_ids.append(StringName(d_str))

	var raw_mods: Variant = data.get("timed_modifiers", [])
	if raw_mods is Array:
		for m_var: Variant in raw_mods as Array:
			if m_var is Dictionary:
				var m: Dictionary = (m_var as Dictionary).duplicate(true)
				if int(m.get("remaining_days", 0)) > 0:
					_timed_modifiers.append(m)
					_apply_timed_modifier(m)

	var active_str: String = str(data.get("active_event_id", "")).strip_edges()
	var modal_flag: bool = bool(data.get("modal_open", false))
	if modal_flag and active_str != "":
		_active_event_id = StringName(active_str)
		var snap_card: Variant = data.get("active_card_snapshot", {})
		if snap_card is Dictionary and not (snap_card as Dictionary).is_empty():
			_active_card_snapshot = (snap_card as Dictionary).duplicate(true)
		elif _registry != null and _registry.has_card(_active_event_id):
			_active_card_snapshot = _registry.get_card(_active_event_id)
		if not _active_card_snapshot.is_empty():
			_modal_open = true
			EventBus.event_modal_opened.emit(_active_event_id, _active_card_snapshot.duplicate(true))
			return

	EventBus.event_modal_closed.emit(&"", &"")


func trigger_card(id: StringName, context: Dictionary) -> Dictionary:
	if _registry != null and _registry.has_card(id) and str(_registry.get_card(id).get("pool", "")) == EventCardRegistry.POOL_GALLERY_VISIT:
		return {}
	if _modal_open or not _registry.has_card(id):
		return {}
	var day := _resolve_day(context)
	return _open_event(_registry.get_card(id), day, _build_eval_context(day, context))


# —— 第 20 棒：白昼船员派遣 · 轻量见闻复用（只读候选筛选 + 快照安全结算） ——


## 读取某同伴的派遣探查候选：4 层优先候选、安全过滤、最高 priority + 稳定 ID 排序，
## 并按本人关联与契合档写入加权（普通 / 契合 ×2，高度契合 ×3）。
func get_dispatch_candidates(companion_id: StringName, context: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _registry == null or companion_id == &"":
		return out
	var day: int = _resolve_day(context)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	# 第 25 棒预留挂点：context["dispatch_pool_ids"] 可指定优先/候选事件池列表（缺省 day_start）；
	# context["dispatch_preferred_pools"] 可为指定池候选提供权重倾斜，无需改动本函数结构。
	var pool_ids: Array[StringName] = [EventCardRegistry.POOL_DAY_START]
	var raw_pids: Variant = context.get("dispatch_pool_ids", null)
	if raw_pids is Array and not (raw_pids as Array).is_empty():
		pool_ids.clear()
		for pid_var: Variant in (raw_pids as Array):
			var pid: StringName = StringName(str(pid_var).strip_edges())
			if pid != &"" and not pool_ids.has(pid):
				pool_ids.append(pid)
	var preferred_set: Dictionary = {}
	var raw_pref: Variant = context.get("dispatch_preferred_pools", null)
	if raw_pref is Array:
		for pref_var: Variant in (raw_pref as Array):
			var pref_id: String = str(pref_var).strip_edges()
			if pref_id != "":
				preferred_set[pref_id] = true
	var preferred_mult: float = maxf(float(context.get("dispatch_preferred_weight_mult", 4.0)), 1.0)
	var duo_base_mult: float = maxf(float(context.get("dispatch_duo_base_weight_mult", 1.0)), 1.0)
	var duo_both_mult: float = maxf(float(context.get("dispatch_duo_both_weight_mult", 4.5)), 1.0)
	var pity_threshold: int = maxi(int(context.get("duo_pity_threshold", 1)), 1)
	var card_pool_map: Dictionary = {}
	var duo_safe: Array[Dictionary] = []
	var solo_safe: Array[Dictionary] = []
	var companion_str: String = String(companion_id)
	for pid: StringName in pool_ids:
		for card: Dictionary in _registry.get_cards_by_pool(StringName(pid)):
			var cid_key: String = str(card.get("id", &""))
			if cid_key != "" and card_pool_map.has(cid_key):
				continue
			# 双人探查专属池按 dispatch_crew_ids 精准筛选：派遣任意一位主角时方可入池。
			var dci: Array = card.get("dispatch_crew_ids", []) as Array
			if not dci.is_empty() and not dci.has(companion_str):
				continue
			if _is_dispatch_safe_card(card, day, eval_ctx):
				var pid_str: String = String(pid)
				card_pool_map[cid_key] = pid_str
				if pid_str == EventCardRegistry.POOL_DISPATCH_DUO:
					duo_safe.append(card)
				else:
					solo_safe.append(card)
	if duo_safe.is_empty() and solo_safe.is_empty() and pool_ids != [EventCardRegistry.POOL_DAY_START]:
		for card: Dictionary in _registry.get_cards_by_pool(EventCardRegistry.POOL_DAY_START):
			if _is_dispatch_safe_card(card, day, eval_ctx):
				solo_safe.append(card)
				card_pool_map[str(card.get("id", &""))] = String(EventCardRegistry.POOL_DAY_START)
	if duo_safe.is_empty() and solo_safe.is_empty():
		return out

	if bool(context.get("dispatch_no_repeat", false)):
		var selection: Dictionary = _dispatch_deck.select(duo_safe, solo_safe, day, _is_member_onboard)
		duo_safe = selection["duo"]
		solo_safe = selection["solo"]

	var tier: int = int(context.get("fit_tier", 0))
	var force_duo: bool = (not duo_safe.is_empty()) and (_duo_dispatch_pity_count >= pity_threshold)

	if not duo_safe.is_empty():
		var duo_selected: Array[Dictionary] = _select_dispatch_pool_tier(duo_safe, companion_id)
		for card: Dictionary in duo_selected:
			out.append(_decorate_dispatch_candidate(
				card, companion_id, tier, DISPATCH_LAYER_ONBOARD,
				str(card_pool_map.get(str(card.get("id", &"")), EventCardRegistry.POOL_DISPATCH_DUO)),
				preferred_set, preferred_mult, duo_base_mult, duo_both_mult
			))

	if not force_duo and not solo_safe.is_empty():
		var solo_res: Dictionary = _select_dispatch_solo_layer_and_tier(solo_safe, companion_id)
		var solo_layer: int = int(solo_res.get("layer", DISPATCH_LAYER_GENERIC))
		var solo_selected: Array = solo_res.get("cards", []) as Array
		for card_var: Variant in solo_selected:
			var card: Dictionary = card_var as Dictionary
			out.append(_decorate_dispatch_candidate(
				card, companion_id, tier, solo_layer,
				str(card_pool_map.get(str(card.get("id", &"")), EventCardRegistry.POOL_DAY_START)),
				preferred_set, preferred_mult, duo_base_mult, duo_both_mult
			))

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("id", &"")) < String(b.get("id", &"")))
	return out


func _select_dispatch_pool_tier(cards: Array[Dictionary], _companion_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cards.is_empty():
		return out
	var best_priority: int = -2147483648
	for card: Dictionary in cards:
		best_priority = maxi(best_priority, int(card.get("priority", 0)))
	for card: Dictionary in cards:
		if int(card.get("priority", 0)) == best_priority:
			out.append(card)
	return out


func _select_dispatch_solo_layer_and_tier(cards: Array[Dictionary], companion_id: StringName) -> Dictionary:
	var layers: Array = [[], [], [], []]
	for card: Dictionary in cards:
		var layer: int = _classify_dispatch_layer(card, companion_id)
		(layers[clampi(layer - 1, 0, 3)] as Array).append(card)
	var chosen_layer: int = DISPATCH_LAYER_GENERIC
	var chosen: Array = []
	for i: int in range(4):
		if not (layers[i] as Array).is_empty():
			chosen_layer = i + 1
			chosen = layers[i] as Array
			break
	if chosen.is_empty():
		return {"layer": chosen_layer, "cards": []}
	var best_priority: int = -2147483648
	for card_var: Variant in chosen:
		best_priority = maxi(best_priority, int((card_var as Dictionary).get("priority", 0)))
	var filtered: Array = []
	for card_var2: Variant in chosen:
		var c: Dictionary = card_var2 as Dictionary
		if int(c.get("priority", 0)) == best_priority:
			filtered.append(c)
	return {"layer": chosen_layer, "cards": filtered}


func _decorate_dispatch_candidate(
	card: Dictionary,
	companion_id: StringName,
	tier: int,
	chosen_layer: int,
	pool_str: String,
	preferred_set: Dictionary,
	preferred_mult: float,
	duo_base_mult: float,
	duo_full_mult: float
) -> Dictionary:
	var copy: Dictionary = card.duplicate(true)
	copy["dispatch_layer"] = chosen_layer
	var related: bool = _is_card_personal_to(card, companion_id)
	var relation_mult: float = 1.0
	if related:
		relation_mult = 3.0 if tier >= 3 else 2.0
	copy["dispatch_relation"] = related
	copy["dispatch_relation_mult"] = relation_mult
	var pool_weight_mult: float = preferred_mult if preferred_set.has(pool_str) else 1.0
	var dci_card: Array = card.get("dispatch_crew_ids", []) as Array
	var step_info: Dictionary = EventPoolBalancer.compute_dispatch_onboard_mult(
		dci_card, companion_id, Callable(self, "_is_member_onboard"), duo_base_mult, duo_full_mult
	)
	var duo_mult: float = float(step_info.get("mult", 1.0))
	copy["dispatch_duo_both_onboard"] = bool(step_info.get("all_onboard", false))
	copy["dispatch_duo_onboard_ratio"] = float(step_info.get("ratio", 0.0))
	copy["dispatch_pool"] = pool_str
	copy["dispatch_weight"] = maxf(float(card.get("weight", 1)), 1.0) * relation_mult * pool_weight_mult * duo_mult
	return copy


## 只读查询：指定同伴今日是否存在至少 1 张合法可用的双人探查卡（供 UI 保底就绪提示判定）。
func has_duo_dispatch_candidates(companion_id: StringName, context: Dictionary = {}) -> bool:
	var probe: Dictionary = context.duplicate(true)
	probe["dispatch_pool_ids"] = [EventCardRegistry.POOL_DISPATCH_DUO, EventCardRegistry.POOL_DAY_START]
	probe["dispatch_no_repeat"] = true
	for card: Dictionary in get_dispatch_candidates(companion_id, probe):
		if str(card.get("dispatch_pool", "")) == EventCardRegistry.POOL_DISPATCH_DUO:
			return true
	return false


func _is_dispatch_safe_card(card: Dictionary, day: int, eval_ctx: Dictionary) -> bool:
	var id_str: String = String(card.get("id", &""))
	if id_str == "":
		return false
	if bool(card.get("unique_per_run", false)):
		return false
	if _card_has_forbidden_dispatch_effect(card):
		return false
	var card_id: StringName = StringName(id_str)
	if opened_today.has(card_id) or dispatch_opened_today.has(card_id):
		return false
	if not _is_card_eligible(card, day, eval_ctx):
		return false
	return _card_has_legal_option(card, eval_ctx)


func _card_has_forbidden_dispatch_effect(card: Dictionary) -> bool:
	var raw_opts: Variant = card.get("options", [])
	if not (raw_opts is Array):
		return false
	for opt_var: Variant in (raw_opts as Array):
		if not (opt_var is Dictionary):
			continue
		var raw_eff: Variant = (opt_var as Dictionary).get("effects", [])
		if not (raw_eff is Array):
			continue
		for eff_var: Variant in (raw_eff as Array):
			if not (eff_var is Dictionary):
				continue
			var eff_type: String = str((eff_var as Dictionary).get("type", ""))
			if eff_type == EventCardRegistry.EFF_SET_FLAG or eff_type == EventCardRegistry.EFF_RECRUIT:
				return true
	return false


func _card_has_legal_option(card: Dictionary, eval_ctx: Dictionary) -> bool:
	var raw_opts: Variant = card.get("options", [])
	if not (raw_opts is Array):
		return false
	for opt_var: Variant in (raw_opts as Array):
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		var raw_conds: Variant = opt.get("conditions", [])
		if not (raw_conds is Array):
			continue
		if evaluate_conditions(raw_conds as Array, eval_ctx):
			return true
	return false


func _classify_dispatch_layer(card: Dictionary, companion_id: StringName) -> int:
	var self_onboard: bool = false
	var other_onboard: bool = false
	var raw_dci: Variant = card.get("dispatch_crew_ids", [])
	if raw_dci is Array and not (raw_dci as Array).is_empty():
		var dci_arr: Array = raw_dci as Array
		if dci_arr.has(String(companion_id)):
			self_onboard = true
			for m_var: Variant in dci_arr:
				var m_id: StringName = StringName(str(m_var).strip_edges())
				if m_id != &"" and m_id != companion_id and _is_member_onboard(m_id):
					other_onboard = true
		if self_onboard:
			return DISPATCH_LAYER_ONBOARD
	var raw_conds: Variant = card.get("conditions", [])
	if raw_conds is Array:
		for cond_var: Variant in (raw_conds as Array):
			if not (cond_var is Dictionary):
				continue
			var cond: Dictionary = cond_var as Dictionary
			if str(cond.get("type", "")) != EventCardRegistry.COND_CREW_ONBOARD:
				continue
			var params: Dictionary = cond.get("params", {}) as Dictionary
			var member_str: String = str(params.get("card_id", "")).strip_edges()
			if member_str == "" or member_str == "captain":
				continue
			var member_id: StringName = StringName(member_str)
			if member_id == companion_id:
				self_onboard = true
			elif _is_member_onboard(member_id):
				other_onboard = true
	if self_onboard:
		return DISPATCH_LAYER_ONBOARD
	var speaker: String = str(card.get("speaker_card_id", "")).strip_edges()
	if speaker != "" and speaker != "captain" and StringName(speaker) == companion_id:
		return DISPATCH_LAYER_SPEAKER
	if other_onboard:
		return DISPATCH_LAYER_ROSTER
	if speaker != "" and _is_speaker_onboard(speaker):
		return DISPATCH_LAYER_ROSTER
	return DISPATCH_LAYER_GENERIC


static func _roster_has_member(roster: CrewSystem, member_id: StringName) -> bool:
	if roster == null or member_id == &"":
		return false
	return roster.get_captain_id() == member_id or roster.get_companion(member_id) != null


func _is_member_onboard(member_id: StringName) -> bool:
	return _roster_has_member(_crew, member_id)


func _record_day_start_seen(card: Dictionary) -> void:
	var id := str(card.get("id", "")).strip_edges()
	if str(card.get("pool", "")) == EventCardRegistry.POOL_DAY_START and not id.is_empty():
		if not _seen_day_start_ids.has(id):
			_seen_day_start_ids.append(id)


func _is_speaker_onboard(speaker: String) -> bool:
	if _crew == null:
		return false
	if speaker == "captain":
		return _crew.get_captain_id() != &"" or get_captain_speaker_id() != &""
	return _is_member_onboard(StringName(speaker))


func _is_card_personal_to(card: Dictionary, companion_id: StringName) -> bool:
	var companion_str: String = String(companion_id)
	var raw_dci: Variant = card.get("dispatch_crew_ids", [])
	if raw_dci is Array and (raw_dci as Array).has(companion_str):
		return true
	if str(card.get("speaker_card_id", "")).strip_edges() == companion_str:
		return true
	var raw_conds: Variant = card.get("conditions", [])
	if raw_conds is Array:
		for cond_var: Variant in (raw_conds as Array):
			if not (cond_var is Dictionary):
				continue
			var cond: Dictionary = cond_var as Dictionary
			if str(cond.get("type", "")) != EventCardRegistry.COND_CREW_ONBOARD:
				continue
			var params: Dictionary = cond.get("params", {}) as Dictionary
			if str(params.get("card_id", "")).strip_edges() == companion_str:
				return true
	return false


## 尝试用轻量见闻复用一张 day_start 安全日常卡：
## - 返回 {"status": "opened" | "fallback" | "failed", "event_id": StringName, "card": Dictionary}；
## - "fallback" = 候选耗尽（不弹空窗，由派遣系统发兜底废料）；
## - "failed" = 技术性打开失败（模态占用 / 冻结 / 无注册表，不消耗派遣槽位）；
## - 成功打开：深拷贝快照、options 替换为单一确认项、写入 opened_today / dispatch_opened_today / 原卡冷却，
##   不递增 _auto_popups_today 与 _draw_serial，绝不执行原卡任何效果。
func trigger_dispatch_story(
	companion_id: StringName,
	context: Dictionary = {},
	rng: RandomNumberGenerator = null,
	story_scrap: int = 1
) -> Dictionary:
	if _modal_open or voyage_frozen or _registry == null:
		return {"status": "failed", "event_id": &"", "card": {}}
	var day: int = _resolve_day(context)
	var draw_context: Dictionary = context.duplicate(true)
	draw_context["dispatch_no_repeat"] = true
	var candidates: Array[Dictionary] = get_dispatch_candidates(companion_id, draw_context)
	if candidates.is_empty():
		return {"status": "fallback", "event_id": &"", "card": {}}
	var has_duo_available: bool = false
	for c_check: Dictionary in candidates:
		if str(c_check.get("dispatch_pool", c_check.get("pool", ""))) == EventCardRegistry.POOL_DISPATCH_DUO:
			has_duo_available = true
			break
	var chosen: Dictionary = {}
	if candidates.size() == 1:
		chosen = candidates[0]
	else:
		var total_weight: float = 0.0
		for cand: Dictionary in candidates:
			total_weight += maxf(float(cand.get("dispatch_weight", 1.0)), 0.001)
		var rng_use: RandomNumberGenerator = rng
		if rng_use == null:
			rng_use = create_domain_rng(_run_seed, day, "dispatch_investigation")
		var roll: float = rng_use.randf_range(0.0, total_weight)
		var acc: float = 0.0
		for cand: Dictionary in candidates:
			acc += maxf(float(cand.get("dispatch_weight", 1.0)), 0.001)
			if acc >= roll:
				chosen = cand
				break
		if chosen.is_empty():
			chosen = candidates[candidates.size() - 1]
	var chosen_pool: String = str(chosen.get("dispatch_pool", chosen.get("pool", "")))
	var is_duo_card: bool = chosen_pool == EventCardRegistry.POOL_DISPATCH_DUO
	var snap: Dictionary = chosen.duplicate(true)
	snap.erase("dispatch_layer")
	snap.erase("dispatch_relation")
	snap.erase("dispatch_relation_mult")
	snap.erase("dispatch_weight")
	var card_id: StringName = StringName(str(snap.get("id", "")))
	if card_id == &"":
		return {"status": "failed", "event_id": &"", "card": {}}
	var reward: int = maxi(story_scrap, 0)
	var confirm_label: String = ("记下这段见闻（废料 +%d）" % reward) if reward > 0 else "记下这段见闻"
	snap["source"] = "dispatch"
	snap["is_duo_dispatch"] = is_duo_card
	# 第 24.8 棒：派遣确认弹窗展示实得废料与随机增益摘要（只写快照，原卡正文/字段不变）。
	var dispatch_reward_text: String = str(context.get("dispatch_reward_text", "")).strip_edges()
	if dispatch_reward_text != "":
		snap["dispatch_reward_text"] = dispatch_reward_text
	# 第 25 棒预留挂点：卡带字段 dispatch_illustration_path / illustration_path 或上下文同名字段可直接指定插图路径。
	var ill_path_override: String = str(context.get("dispatch_illustration_path", "")).strip_edges()
	if ill_path_override == "":
		ill_path_override = str(chosen.get("dispatch_illustration_path", chosen.get("illustration_path", ""))).strip_edges()
	if ill_path_override != "":
		snap["illustration_path"] = ill_path_override
	var raw_tactical_opts: Variant = context.get("duo_tactical_options", null)
	if is_duo_card and raw_tactical_opts is Array and (raw_tactical_opts as Array).size() >= 2:
		snap["options"] = (raw_tactical_opts as Array).duplicate(true)
		_active_dispatch_reward_pending = 0
	else:
		snap["options"] = [{
			"id": DISPATCH_CONFIRM_OPTION_ID,
			"label": confirm_label,
			"effect_hint": "",
			"conditions": [],
			"hide_if_locked": false,
			"unlocked": true,
			"visible": true,
			"lock_reason": "",
			"effects": [],
		}]
		_active_dispatch_reward_pending = reward
	if is_duo_card:
		_duo_dispatch_pity_count = 0
	elif has_duo_available:
		_duo_dispatch_pity_count += 1
	if not opened_today.has(card_id):
		opened_today.append(card_id)
	if not dispatch_opened_today.has(card_id):
		dispatch_opened_today.append(card_id)
	_dispatch_deck.record(String(card_id), day)
	_record_day_start_seen(chosen)
	var cd_days: int = int(chosen.get("cooldown_days", 0))
	if cd_days > 0:
		_cooldown_until_day[String(card_id)] = maxi(day, _current_day) + cd_days
	_active_event_id = card_id
	_active_card_snapshot = snap.duplicate(true)
	_modal_open = true
	EventBus.event_triggered.emit(_active_event_id, snap.duplicate(true))
	EventBus.event_modal_opened.emit(_active_event_id, snap.duplicate(true))
	return {"status": "opened", "event_id": card_id, "card": snap.duplicate(true), "is_duo": is_duo_card}


# —— 画廊访客独立接待入口（不占自动弹窗、不进派遣/打捞链、不递增 _draw_serial） ——

func get_gallery_visited_card_ids() -> Array[String]:
	var out: Array[String] = []
	if _registry == null:
		return out
	var pool_set: Dictionary = {}
	for card: Dictionary in _registry.get_cards_by_pool(EventCardRegistry.POOL_GALLERY_VISIT):
		pool_set[String(card.get("id", &""))] = true
	var seen: Dictionary = {}
	for uid: String in _triggered_unique_ids:
		if pool_set.has(uid) and not seen.has(uid):
			seen[uid] = true
			out.append(uid)
	return out


func get_gallery_visited_names() -> Array[String]:
	var out: Array[String] = []
	if _registry == null:
		return out
	for cid_text: String in get_gallery_visited_card_ids():
		var card: Dictionary = _registry.get_card(StringName(cid_text))
		var name_text: String = str(card.get("speaker_name", "")).strip_edges()
		if name_text == "":
			var spk: String = str(card.get("speaker_card_id", "")).strip_edges()
			if spk != "" and _crew != null:
				var crew_reg: CrewCardRegistry = _crew.get_registry()
				if crew_reg != null:
					name_text = str(crew_reg.get_card(StringName(spk)).get("name", "")).strip_edges()
		if name_text == "":
			name_text = str(card.get("title", "")).strip_edges()
		if name_text != "":
			out.append(name_text)
	return out


func get_gallery_visit_status(ctx: Dictionary = {}) -> Dictionary:
	var day: int = _resolve_day(ctx)
	var eval_ctx: Dictionary = _build_eval_context(day, ctx)
	var g_dict: Dictionary = _context_gallery_dict(eval_ctx)
	var phase_ok: bool = _gallery_phase_ok(eval_ctx)
	var run_ok: bool = str(eval_ctx.get("run_state", "running")) == "running"
	var dawn_ok: bool = bool(eval_ctx.get("dawn_handled", true))
	var modal_clear: bool = not _modal_open and not voyage_frozen and not bool(eval_ctx.get("modal_conflict", false)) and not bool(eval_ctx.get("modal_open", false))
	var cooldown_until: int = int(_cooldown_until_day.get(GALLERY_VISIT_SHARED_COOLDOWN_KEY, 0))
	var cooldown_ok: bool = day >= cooldown_until and not _has_gallery_opened_today()

	var completed: int = get_gallery_visited_card_ids().size()
	var grand_threshold: int = int(g_dict.get("grand_threshold", 3))
	var grand_unlocked: bool = false
	if not g_dict.is_empty():
		var tc: Variant = g_dict.get("theme_counts", {})
		if tc is Dictionary:
			for v: Variant in (tc as Dictionary).values():
				if int(v) >= maxi(grand_threshold, 1):
					grand_unlocked = true
					break
		if not grand_unlocked and g_dict.get("resonance_ids", null) is Array:
			for r_item: Variant in (g_dict["resonance_ids"] as Array):
				if str(r_item) == GALLERY_QUOTA_RESONANCE_RULE:
					grand_unlocked = true
					break
	var limit: int = GALLERY_VISIT_GRAND_QUOTA if grand_unlocked else GALLERY_VISIT_BASE_QUOTA
	var remaining: int = maxi(0, limit - completed)

	var candidates: Array[Dictionary] = _get_eligible_gallery_candidates(day, eval_ctx)
	var candidate_ids: Array[String] = []
	for c: Dictionary in candidates:
		candidate_ids.append(String(c.get("id", &"")))
	var next_day: int = maxi(maxi(day, GALLERY_VISIT_MIN_DAY), cooldown_until)
	if _has_gallery_opened_today() and cooldown_until <= day:
		next_day = day + 1

	var reason: String = "ok"
	var reason_text: String = "有客来访，可接待"
	if _registry == null:
		reason = "no_registry"
		reason_text = "事件卡库未就绪"
	elif not run_ok:
		reason = "run_state"
		reason_text = "当前航程不在运行中"
	elif not phase_ok:
		reason = "phase"
		reason_text = "白昼时段方可接待访客"
	elif day < GALLERY_VISIT_MIN_DAY:
		reason = "min_day"
		reason_text = "第 %d 天起有访客到访" % GALLERY_VISIT_MIN_DAY
	elif not dawn_ok:
		reason = "dawn"
		reason_text = "待黎明事务处理完毕后再接待"
	elif not modal_clear:
		reason = "modal"
		reason_text = "当前正有其他弹窗进行中"
	elif not cooldown_ok:
		reason = "cooldown"
		reason_text = "访客尚未回访，请稍候再邀请"
	elif remaining <= 0:
		reason = "quota"
		reason_text = "本局接待额度已用完"
	elif candidates.is_empty():
		reason = "no_candidate"
		reason_text = "当前暂无满足条件的来客"

	return {
		"can_receive": reason == "ok",
		"open": reason == "ok",
		"reason": reason,
		"reason_text": reason_text,
		"day": day,
		"min_day": GALLERY_VISIT_MIN_DAY,
		"phase_ok": phase_ok,
		"dawn_handled": dawn_ok,
		"modal_clear": modal_clear,
		"cooldown_ok": cooldown_ok,
		"cooldown_until_day": cooldown_until,
		"cooldown_remaining": maxi(0, cooldown_until - day),
		"next_available_day": next_day,
		"completed": completed,
		"completed_count": completed,
		"base_quota": GALLERY_VISIT_BASE_QUOTA,
		"limit": limit,
		"max_quota": limit,
		"grand_unlocked": grand_unlocked,
		"remaining": remaining,
		"remaining_quota": remaining,
		"candidate_ids": candidate_ids,
		"candidate_count": candidates.size(),
		"visited_names": get_gallery_visited_names(),
	}


func can_open_gallery_visit(ctx: Dictionary = {}) -> bool:
	return bool(get_gallery_visit_status(ctx).get("can_receive", false))


func try_open_gallery_visit(ctx: Dictionary = {}) -> Dictionary:
	if _registry == null or voyage_frozen:
		return {}
	var day: int = _resolve_day(ctx)
	if day > _current_day:
		on_day_started(day)
	var ctx_use: Dictionary = ctx.duplicate(true)
	ctx_use["day"] = day
	var st: Dictionary = get_gallery_visit_status(ctx_use)
	if not bool(st.get("can_receive", false)):
		return {}
	var eval_ctx: Dictionary = _build_eval_context(day, ctx_use)
	var candidates: Array[Dictionary] = _get_eligible_gallery_candidates(day, eval_ctx)
	if candidates.is_empty():
		return {}
	var best_priority: int = -2147483648
	for card: Dictionary in candidates:
		best_priority = maxi(best_priority, int(card.get("priority", 0)))
	var top_tier: Array[Dictionary] = []
	for card2: Dictionary in candidates:
		if int(card2.get("priority", 0)) == best_priority:
			top_tier.append(card2)
	var chosen: Dictionary = top_tier[0]
	if top_tier.size() > 1:
		var total_weight: int = 0
		for c3: Dictionary in top_tier:
			total_weight += maxi(int(c3.get("weight", 1)), 1)
		var rng: RandomNumberGenerator = create_domain_rng(_run_seed, day, GALLERY_VISIT_PICK_DOMAIN)
		var roll: int = rng.randi_range(1, maxi(total_weight, 1))
		var acc: int = 0
		for c4: Dictionary in top_tier:
			acc += maxi(int(c4.get("weight", 1)), 1)
			if acc >= roll:
				chosen = c4
				break

	var chosen_for_open: Dictionary = chosen.duplicate(true)
	_apply_gallery_visit_illustration_variant(chosen_for_open)
	var opened: Dictionary = _open_event(chosen_for_open, day, eval_ctx)
	if opened.is_empty():
		return {}
	_cooldown_until_day[GALLERY_VISIT_SHARED_COOLDOWN_KEY] = day + GALLERY_VISIT_SHARED_COOLDOWN_DAYS
	return opened


func _apply_gallery_visit_illustration_variant(card_snapshot: Dictionary) -> void:
	var raw_variants: Variant = card_snapshot.get("illustration_variants", [])
	var raw_stages: Variant = card_snapshot.get("stage_variants", [])
	var variants: Array = (raw_variants as Array) if raw_variants is Array else []
	var stages: Array = (raw_stages as Array) if raw_stages is Array else []
	if variants.is_empty() and stages.is_empty():
		return
	var guest_key: String = str(card_snapshot.get("variant_guest_key", "")).strip_edges()
	var count: int = 0
	if guest_key != "" and _guest_chronicle != null and is_instance_valid(_guest_chronicle) and _guest_chronicle.has_method("get_visit_count"):
		count = maxi(0, int(_guest_chronicle.call("get_visit_count", guest_key)))
	var ref_size: int = variants.size() if not variants.is_empty() else stages.size()
	var idx: int = clampi(count, 0, ref_size - 1)
	if not variants.is_empty():
		var target_key: String = str(variants[idx]).strip_edges()
		if target_key != "":
			card_snapshot["illustration_key"] = target_key
	if idx < stages.size() and stages[idx] is Dictionary:
		var stg: Dictionary = stages[idx] as Dictionary
		card_snapshot["stage_label"] = str(stg.get("stage_label", ""))
		card_snapshot["title"] = str(stg.get("title", ""))
		card_snapshot["body"] = str(stg.get("body", ""))
		var toasts_v: Variant = stg.get("option_toasts", {})
		if toasts_v is Dictionary:
			var toasts: Dictionary = toasts_v as Dictionary
			for opt_var: Variant in (card_snapshot.get("options", []) as Array):
				if not (opt_var is Dictionary):
					continue
				var opt: Dictionary = opt_var as Dictionary
				var oid: String = str(opt.get("id", ""))
				if not toasts.has(oid):
					continue
				for eff_var: Variant in (opt.get("effects", []) as Array):
					if not (eff_var is Dictionary):
						continue
					var eff: Dictionary = eff_var as Dictionary
					if str(eff.get("type", "")) != "emit_toast":
						continue
					if eff.get("params") is Dictionary:
						(eff["params"] as Dictionary)["message"] = str(toasts[oid])


func _get_eligible_gallery_candidates(day: int, eval_ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _registry == null:
		return out
	for card: Dictionary in _registry.get_cards_by_pool(EventCardRegistry.POOL_GALLERY_VISIT):
		if not _is_card_eligible(card, day, eval_ctx):
			continue
		var has_legal_option: bool = false
		for opt_var: Variant in (card.get("options", []) as Array):
			if opt_var is Dictionary:
				var opt: Dictionary = opt_var as Dictionary
				if bool(opt.get("visible", true)) and evaluate_conditions(opt.get("conditions", []) as Array, eval_ctx):
					has_legal_option = true
					break
		if has_legal_option:
			out.append(card)
	return out


func _has_gallery_opened_today() -> bool:
	if _registry == null:
		return false
	for name_item: StringName in opened_today:
		var card: Dictionary = _registry.get_card(name_item)
		if not card.is_empty() and str(card.get("pool", "")) == EventCardRegistry.POOL_GALLERY_VISIT:
			return true
	return false


static func _gallery_phase_ok(eval_ctx: Dictionary) -> bool:
	if not eval_ctx.has("phase"):
		return true
	var pv: Variant = eval_ctx["phase"]
	if pv is int or pv is float:
		return int(pv) == GameCycle.Phase.DAY
	var text: String = str(pv).strip_edges().to_upper()
	if text == "DAY":
		return true
	if text.is_valid_int():
		return int(text) == GameCycle.Phase.DAY
	return false


# —— 频道 B：舷边候船（3 选 1 招募）后端抽选、亲和计算与两段式无损浏览 ——


func get_dockside_stage() -> int:
	return _dockside_stage


func is_dockside_recruited_today() -> bool:
	return _dockside_recruited_today


func get_dockside_candidate_ids(context: Dictionary = {}) -> Array[StringName]:
	var day: int = _resolve_day(context)
	if day > _current_day or day != _last_auto_popup_day:
		on_day_started(day)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	ensure_dockside_recruits(day, eval_ctx)
	return _dockside_candidate_ids.duplicate()


## 确保当日候船名单已生成并锁存；同一天内重复调用绝不重抽。
func ensure_dockside_recruits(day: int, eval_ctx: Dictionary) -> Array[StringName]:
	var safe_day: int = maxi(day, 1)
	if _dockside_day == safe_day:
		return _dockside_candidate_ids.duplicate()
	_dockside_day = safe_day
	_dockside_candidate_ids.clear()
	_dockside_recruited_today = false
	if _registry == null:
		return _dockside_candidate_ids.duplicate()

	var eligible: Array[Dictionary] = []
	for card: Dictionary in _registry.get_cards_by_pool(EventCardRegistry.POOL_MILESTONE):
		if not _card_has_recruit_effect(card):
			continue
		if dispatch_opened_today.has(StringName(str(card.get("id", "")))):
			continue
		if not _is_card_eligible(card, safe_day, eval_ctx):
			continue
		eligible.append(card)
	if eligible.is_empty():
		return _dockside_candidate_ids.duplicate()

	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("priority", 0))
		var pb: int = int(b.get("priority", 0))
		if pa != pb:
			return pa > pb
		return String(a.get("id", &"")) < String(b.get("id", &"")))

	if eligible.size() <= DOCKSIDE_MAX_CANDIDATES:
		for card: Dictionary in eligible:
			_dockside_candidate_ids.append(StringName(str(card.get("id", ""))))
		return _dockside_candidate_ids.duplicate()

	var rng: RandomNumberGenerator = create_domain_rng(_run_seed, safe_day, DOCKSIDE_RNG_DOMAIN)
	var selected: Array[Dictionary] = []
	var remaining: Array[Dictionary] = eligible.duplicate()

	# 1) 高优保席（不垄断清场）：存在多个 priority 档位时，最高档按权重至多占 1 席。
	var max_prio: int = -2147483648
	var min_prio: int = 2147483647
	for c: Dictionary in remaining:
		var p: int = int(c.get("priority", 0))
		max_prio = maxi(max_prio, p)
		min_prio = mini(min_prio, p)
	if max_prio > min_prio:
		var top_tier: Array[Dictionary] = []
		for c2: Dictionary in remaining:
			if int(c2.get("priority", 0)) == max_prio:
				top_tier.append(c2)
		var picked_top: Dictionary = _weighted_pick_card(top_tier, rng)
		if not picked_top.is_empty():
			selected.append(picked_top)
			_erase_card_by_id(remaining, StringName(str(picked_top.get("id", ""))))

	# 2) 1 席阵营/羁绊亲和：若已选席位尚无亲和候选，则从剩余亲和候选中按权重抽 1 席。
	var has_affinity: bool = false
	for sc: Dictionary in selected:
		if _is_card_affinity_match(sc, eval_ctx):
			has_affinity = true
			break
	if not has_affinity and selected.size() < DOCKSIDE_MAX_CANDIDATES:
		var affinity_pool: Array[Dictionary] = []
		for rc: Dictionary in remaining:
			if _is_card_affinity_match(rc, eval_ctx):
				affinity_pool.append(rc)
		if not affinity_pool.is_empty():
			var picked_aff: Dictionary = _weighted_pick_card(affinity_pool, rng)
			if not picked_aff.is_empty():
				selected.append(picked_aff)
				_erase_card_by_id(remaining, StringName(str(picked_aff.get("id", ""))))

	# 3) 常规补齐：其余席位从剩余未入选池按权重不放回抽满至 3 席。
	while selected.size() < DOCKSIDE_MAX_CANDIDATES and not remaining.is_empty():
		var picked_reg: Dictionary = _weighted_pick_card(remaining, rng)
		if picked_reg.is_empty():
			break
		selected.append(picked_reg)
		_erase_card_by_id(remaining, StringName(str(picked_reg.get("id", ""))))

	for sel_c: Dictionary in selected:
		_dockside_candidate_ids.append(StringName(str(sel_c.get("id", ""))))
	return _dockside_candidate_ids.duplicate()


static func _weighted_pick_card(cards: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	if cards.is_empty():
		return {}
	if cards.size() == 1:
		return cards[0]
	var total_w: int = 0
	for c: Dictionary in cards:
		total_w += maxi(int(c.get("weight", 1)), 1)
	var roll: int = rng.randi_range(1, maxi(total_w, 1))
	var acc: int = 0
	for c2: Dictionary in cards:
		acc += maxi(int(c2.get("weight", 1)), 1)
		if acc >= roll:
			return c2
	return cards[cards.size() - 1]


static func _erase_card_by_id(cards: Array[Dictionary], target_id: StringName) -> void:
	for i: int in range(cards.size() - 1, -1, -1):
		if StringName(str(cards[i].get("id", ""))) == target_id:
			cards.remove_at(i)
			return


func _get_onboard_crew_ids(roster: CrewSystem) -> Array[String]:
	var ids: Array[String] = []
	if roster == null:
		return ids
	var cap: StringName = roster.get_captain_id()
	if cap != &"":
		ids.append(String(cap))
	for comp: CrewSystem.CompanionState in roster.get_companions():
		if comp != null and comp.card_id != &"" and not ids.has(String(comp.card_id)):
			ids.append(String(comp.card_id))
	return ids


func _compute_crew_affinity_labels(target_crew_id: StringName, eval_ctx: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var roster: CrewSystem = eval_ctx.get("crew", _crew) as CrewSystem
	if roster == null or target_crew_id == &"":
		return out
	var crew_reg: CrewCardRegistry = roster.get_registry()
	if crew_reg == null or not crew_reg.has_card(target_crew_id):
		return out
	var target_card: Dictionary = crew_reg.get_card(target_crew_id)
	var target_str: String = String(target_crew_id)
	var target_tags: Array = target_card.get("tags", []) as Array if target_card.get("tags", []) is Array else []
	var onboard_ids: Array[String] = _get_onboard_crew_ids(roster)
	if onboard_ids.is_empty():
		return out
	var onboard_tags: Dictionary = {}
	for oid: String in onboard_ids:
		var ocard: Dictionary = crew_reg.get_card(StringName(oid))
		var otags: Variant = ocard.get("tags", [])
		if otags is Array:
			for tv: Variant in (otags as Array):
				var ts: String = str(tv).strip_edges()
				if ts != "":
					onboard_tags[ts] = true
	var syn: SynergySystem = roster.synergies
	if syn != null:
		for syn_card: Dictionary in syn.cards:
			var mtype: String = str(syn_card.get("match_type", ""))
			var sname: String = str(syn_card.get("name", "")).strip_edges()
			if mtype == "crew_pair":
				var req: Array = syn_card.get("required_crew_ids", []) as Array
				if req.has(target_str):
					for oid2: String in onboard_ids:
						if oid2 != target_str and req.has(oid2):
							if sname != "" and not out.has(sname):
								out.append(sname)
							break
			elif mtype == "tag":
				var tag_k: String = str(syn_card.get("tag", "")).strip_edges()
				if tag_k != "" and target_tags.has(tag_k) and onboard_tags.has(tag_k):
					if sname != "" and not out.has(sname):
						out.append(sname)
	# 兜底：若共享非空 tag 但未命中已加载羁绊名，仍记录共享标签以保证亲和判定准确。
	if out.is_empty():
		for tv2: Variant in target_tags:
			var ts2: String = str(tv2).strip_edges()
			if ts2 != "" and onboard_tags.has(ts2):
				out.append(ts2)
				break
	return out


func _is_card_affinity_match(card: Dictionary, eval_ctx: Dictionary) -> bool:
	var target_crew_id: StringName = _get_card_recruit_crew_id(card)
	if target_crew_id == &"":
		return false
	return not _compute_crew_affinity_labels(target_crew_id, eval_ctx).is_empty()


func _compute_dockside_slot_info(eval_ctx: Dictionary) -> Dictionary:
	var roster: CrewSystem = eval_ctx.get("crew", _crew) as CrewSystem
	if roster == null:
		return {"has_free_slot": true, "free_slots": 1, "cols_to_next_slot": 0, "at_max_slots": false}
	var free_slots: int = roster.get_free_crew_slots()
	var unlocked: int = roster.get_unlocked_crew_slots()
	var max_slots: int = roster.get_max_crew_slots()
	var next_cols: int = roster.get_next_slot_threshold_columns(unlocked)
	var cur_cols: int = roster.deck_columns()
	var at_max: bool = (unlocked >= max_slots) or (next_cols <= 0)
	var diff_cols: int = 0 if (free_slots > 0 or at_max) else maxi(next_cols - cur_cols, 1)
	return {
		"has_free_slot": free_slots > 0,
		"free_slots": free_slots,
		"cols_to_next_slot": diff_cols,
		"at_max_slots": at_max,
	}


## 只读查询：当日舷边候船完整状态（供 HUD 入口按钮、文案及测试读取）。
func get_dockside_status(context: Dictionary = {}) -> Dictionary:
	var day: int = _resolve_day(context)
	if day > _current_day or day != _last_auto_popup_day:
		on_day_started(day)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	var cands: Array[StringName] = ensure_dockside_recruits(day, eval_ctx)
	var slot_info: Dictionary = _compute_dockside_slot_info(eval_ctx)
	var cand_strs: Array[String] = _name_array_to_strings(cands)
	var quotes := PackedStringArray()
	for cid: StringName in cands:
		var candidate: Dictionary = _registry.get_card(cid)
		var price: Vector2i = preload("res://core/recruitment_pricing.gd").card_quote(candidate, _crew.get_onboard_crew_count() if _crew != null else 0)
		var person: Dictionary = _crew.get_registry().get_card(_get_card_recruit_crew_id(candidate)) if _crew != null else {}
		quotes.append("%s：废料 %d · 奉纳玉 %d" % [str(person.get("name", "")), price.x, price.y])
	return {
		"recruitment_quotes": "\n".join(quotes),
		"day": day,
		"candidate_ids": cand_strs,
		"candidate_count": cand_strs.size(),
		"available": not cand_strs.is_empty(),
		"recruited_today": _dockside_recruited_today,
		"has_free_slot": bool(slot_info["has_free_slot"]),
		"free_slots": int(slot_info["free_slots"]),
		"cols_to_next_slot": int(slot_info["cols_to_next_slot"]),
		"at_max_slots": bool(slot_info["at_max_slots"]),
	}


## 打开舷边候船第一段：候船名录页（零副作用，不记冷却、不写旗标、不耗配额）。
func open_dockside_roster(context: Dictionary = {}) -> Dictionary:
	if voyage_frozen or _registry == null:
		return {}
	if _modal_open and _dockside_stage == 0:
		return {}
	var day: int = _resolve_day(context)
	if day > _current_day or day != _last_auto_popup_day:
		on_day_started(day)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	var cands: Array[StringName] = ensure_dockside_recruits(day, eval_ctx)
	if cands.is_empty():
		return {}
	var slot_info: Dictionary = _compute_dockside_slot_info(eval_ctx)
	var body_lines: PackedStringArray = PackedStringArray()
	if not bool(slot_info["has_free_slot"]):
		if bool(slot_info["at_max_slots"]):
			body_lines.append("当前编制已达上限，仍可先行结识来访同伴。")
		else:
			body_lines.append("当前编制已满（再扩建 %d 列甲板即可解锁下一席）。" % int(slot_info["cols_to_next_slot"]))
	if _dockside_recruited_today:
		body_lines.append("今日已迎入一位同伴，其余候船同伴可先查看，明日再邀。")
	if body_lines.is_empty():
		body_lines.append("今日有 %d 位同伴在舷边候船，择一登门详谈（查看不消耗机会）：" % cands.size())

	var roster: CrewSystem = eval_ctx.get("crew", _crew) as CrewSystem
	var crew_reg: CrewCardRegistry = roster.get_registry() if roster != null else null
	var options: Array[Dictionary] = []
	for cand_id: StringName in cands:
		if not _registry.has_card(cand_id):
			continue
		var card: Dictionary = _registry.get_card(cand_id)
		var target_cid: StringName = _get_card_recruit_crew_id(card)
		var crew_card: Dictionary = crew_reg.get_card(target_cid) if (crew_reg != null and target_cid != &"") else {}
		var full_name: String = str(crew_card.get("name", card.get("title", String(cand_id)))).strip_edges()
		var title_txt: String = str(crew_card.get("title", "")).strip_edges()
		var role_txt: String = str(crew_card.get("role_summary", "")).strip_edges()
		var label_str: String = full_name if title_txt == "" else ("%s · %s" % [full_name, title_txt])
		var hint_parts: PackedStringArray = PackedStringArray()
		if role_txt != "":
			hint_parts.append(role_txt)
		var price: Vector2i = preload("res://core/recruitment_pricing.gd").card_quote(card, roster.get_onboard_crew_count() if roster != null else 0)
		hint_parts.append("废料 %d · 奉纳玉 %d" % [price.x, price.y])
		var aff_labels: PackedStringArray = _compute_crew_affinity_labels(target_cid, eval_ctx)
		if not aff_labels.is_empty():
			hint_parts.append("可激活羁绊：" + " · ".join(aff_labels))
		options.append({
			"id": StringName(DOCKSIDE_OPT_PICK_PREFIX + String(cand_id)),
			"label": label_str,
			"effect_hint": "  ·  ".join(hint_parts),
			"conditions": [],
			"hide_if_locked": false,
			"unlocked": true,
			"visible": true,
			"lock_reason": "",
			"effects": [],
			"dockside_card_id": String(cand_id),
			"dockside_crew_id": String(target_cid),
		})

	options.append({
		"id": DOCKSIDE_OPT_LEAVE,
		"label": "暂先离开",
		"effect_hint": "",
		"conditions": [],
		"hide_if_locked": false,
		"unlocked": true,
		"visible": true,
		"lock_reason": "",
		"effects": [],
	})

	var snap: Dictionary = {
		"id": DOCKSIDE_ROSTER_EVENT_ID,
		"pool": EventCardRegistry.POOL_MILESTONE,
		"source": "dockside_roster",
		"dockside_stage": 1,
		"title": "舷边候船名录",
		"body": "\n".join(body_lines),
		"illustration_key": "",
		"speaker_card_id": "",
		"options": options,
	}
	_active_event_id = DOCKSIDE_ROSTER_EVENT_ID
	_active_card_snapshot = snap.duplicate(true)
	_active_dispatch_reward_pending = 0
	_dockside_stage = 1
	_modal_open = true
	EventBus.event_modal_opened.emit(_active_event_id, snap.duplicate(true))
	return snap


## 进入舷边候船第二段：单人 800×450 登船 CG 剧情页（零冷却/零旗标，可无损返回名录页）。
func open_dockside_candidate(card_id: StringName, context: Dictionary = {}) -> Dictionary:
	if voyage_frozen or _registry == null or not _registry.has_card(card_id):
		return {}
	if not _dockside_candidate_ids.has(card_id):
		return {}
	var day: int = _resolve_day(context)
	var eval_ctx: Dictionary = _build_eval_context(day, context)
	var slot_info: Dictionary = _compute_dockside_slot_info(eval_ctx)
	var card: Dictionary = _registry.get_card(card_id)
	var evaluated: Dictionary = card.duplicate(true)
	evaluated["source"] = "dockside_candidate"
	evaluated["dockside_stage"] = 2
	evaluated["dockside_card_id"] = String(card_id)

	var eval_opts: Array[Dictionary] = []
	for opt_var: Variant in (evaluated.get("options", []) as Array):
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = (opt_var as Dictionary).duplicate(true)
		if _crew != null:
			preload("res://core/recruitment_pricing.gd").apply(opt, _crew.get_onboard_crew_count())
		var is_recruit_opt: bool = false
		for eff_v: Variant in (opt.get("effects", []) as Array):
			if eff_v is Dictionary and str((eff_v as Dictionary).get("type", "")) == EventCardRegistry.EFF_RECRUIT:
				is_recruit_opt = true
				break
		var reasons := PackedStringArray()
		var internal := false
		var missing_slot_only: bool = false
		for chip: Dictionary in opt.get("conditions", []):
			if evaluate_condition(chip, eval_ctx):
				continue
			if str(chip.get("type", "")) == EventCardRegistry.COND_FREE_SLOT:
				missing_slot_only = true
				continue
			var reason := _lock_reason(chip, eval_ctx)
			if reason.is_empty():
				internal = true
			else:
				reasons.append("[%s]" % reason)
		var unlocked: bool = reasons.is_empty() and not internal and not missing_slot_only
		if is_recruit_opt and _dockside_recruited_today:
			unlocked = false
			opt["label"] = str(opt.get("label", "")) + "（今日已迎客）"
		elif is_recruit_opt and (missing_slot_only or not bool(slot_info["has_free_slot"])):
			unlocked = false
			if bool(slot_info["at_max_slots"]):
				opt["label"] = str(opt.get("label", "")) + "（编制已达上限）"
			else:
				opt["label"] = str(opt.get("label", "")) + ("（编制已满，再扩建 %d 列甲板可招募）" % int(slot_info["cols_to_next_slot"]))
		opt["unlocked"] = unlocked
		opt["visible"] = true if is_recruit_opt else (unlocked or (not internal and not bool(opt.get("hide_if_locked", false))))
		opt["lock_reason"] = " ".join(reasons)
		eval_opts.append(opt)

	eval_opts.append({
		"id": DOCKSIDE_OPT_BACK,
		"label": "返回候船名录",
		"effect_hint": "",
		"conditions": [],
		"hide_if_locked": false,
		"unlocked": true,
		"visible": true,
		"lock_reason": "",
		"effects": [],
	})
	evaluated["options"] = eval_opts

	_active_event_id = card_id
	_active_card_snapshot = evaluated.duplicate(true)
	_active_dispatch_reward_pending = 0
	_dockside_stage = 2
	_modal_open = true
	EventBus.event_modal_opened.emit(_active_event_id, evaluated.duplicate(true))
	return evaluated


func _resolve_dockside_roster_option(option_id: StringName, context: Dictionary) -> bool:
	if option_id == DOCKSIDE_OPT_LEAVE:
		close_modal_without_option()
		return true
	var opt_str: String = String(option_id)
	if opt_str.begins_with(DOCKSIDE_OPT_PICK_PREFIX):
		var cand_id: StringName = StringName(opt_str.trim_prefix(DOCKSIDE_OPT_PICK_PREFIX))
		return not open_dockside_candidate(cand_id, context).is_empty()
	return false


func _resolve_dockside_candidate_option(option_id: StringName, context: Dictionary) -> bool:
	if option_id == DOCKSIDE_OPT_BACK:
		return not open_dockside_roster(context).is_empty()

	var eval_ctx: Dictionary = _build_eval_context(_current_day, context)
	var target_opt: Dictionary = {}
	for opt_var: Variant in (_active_card_snapshot.get("options", []) as Array):
		if opt_var is Dictionary and StringName(str((opt_var as Dictionary).get("id", ""))) == option_id:
			target_opt = opt_var as Dictionary
			break
	if target_opt.is_empty() or not bool(target_opt.get("unlocked", true)):
		return false
	if not evaluate_conditions(target_opt.get("conditions", []) as Array, eval_ctx):
		return false

	var effects: Array = target_opt.get("effects", []) as Array
	var has_recruit: bool = false
	for effect: Dictionary in effects:
		if effect.type == EventCardRegistry.EFF_RECRUIT:
			has_recruit = true
			if _dockside_recruited_today:
				return false
			if _crew == null or not _crew.can_recruit_companion(StringName(effect.params.card_id)) or not preload("res://core/recruitment_pricing.gd").can_pay(target_opt, _economy):
				return false

	var event_id_str: String = String(_active_event_id)
	var opt_id_str: String = String(option_id)
	for eff_idx: int in range(effects.size()):
		var eff_var: Variant = effects[eff_idx]
		if eff_var is Dictionary:
			_execute_effect(eff_var as Dictionary, event_id_str, opt_id_str, eff_idx)
			if voyage_frozen:
				close_modal_without_option()
				return true

	# 仅在正式结算业务选项后记入冷却、已触发唯一卡、当日记录并移出当日候船名单。
	if bool(_active_card_snapshot.get("unique_per_run", false)) and not _triggered_unique_ids.has(event_id_str):
		_triggered_unique_ids.append(event_id_str)
	var cd_days: int = int(_active_card_snapshot.get("cooldown_days", 0))
	if cd_days > 0:
		_cooldown_until_day[event_id_str] = _current_day + cd_days
	if not opened_today.has(_active_event_id):
		opened_today.append(_active_event_id)
	_dockside_candidate_ids.erase(_active_event_id)
	if has_recruit:
		_dockside_recruited_today = true

	var resolved_event_id: StringName = _active_event_id
	var resolved_card: Dictionary = _active_card_snapshot.duplicate(true)
	_modal_open = false
	_active_event_id = &""
	_active_card_snapshot.clear()
	_dockside_stage = 0

	EventBus.event_option_resolved.emit(resolved_event_id, option_id, resolved_card)
	EventBus.event_modal_closed.emit(resolved_event_id, option_id)
	return true
