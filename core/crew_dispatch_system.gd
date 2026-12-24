class_name CrewDispatchSystem
extends RefCounted
## 第 20 棒：白昼船员派遣系统（独立领域模块）。
##
## 职责：
## - 读取 data/dispatch_config.json（槽位阶梯 / 三工位参数 / 契合规则配置）；
## - 按「当前在船实例 comp.card」实时计算契合度（实时响应进化 / 退化）；
## - 执行海上打捞 / 神社奉纳 / 异闻探查三工位结算（每人每日 1 次、每工位每日 1 次、按同伴数解锁名额）；
## - 探索工位复用 EventSystem 的 day_start 轻量见闻（快照卡，不执行原卡效果）；
## - 提供确定性 RNG 域（防 SL）、单日收益硬上限（+24 废料 或 +16 废料 + 1 玉）与存档导出 / 导入归一化。
##
## 说明：本模块不直接持有 Node，不依赖 HUD；界面通过 HUD 转发请求并读取只读状态。

const DEFAULT_CONFIG_PATH: String = "res://data/dispatch_config.json"
const STATION_SALVAGE: StringName = &"salvage"
const STATION_OFFERING: StringName = &"offering"
const STATION_INVESTIGATION: StringName = &"investigation"
const RNG_DOMAIN_OFFERING: String = "dispatch_offering"
const RNG_DOMAIN_INVESTIGATION: String = "dispatch_investigation"
const REASON_DISPATCH: StringName = ScrapEconomy.REASON_DISPATCH
## 单日直接收益硬上限：最多 +24 废料，或 +16 废料 + 1 玉（玉最多 1）。
const DAILY_SCRAP_CAP: int = 24
const DAILY_JADE_SCRAP_CAP: int = 16
const DAILY_JADE_CAP: int = 1
## 派遣探查只允许 day_start 池（当前唯一实装安全池）。
const SAFE_SOURCE_POOLS := [&"day_start"]

## 可选回调：由沙盒注入「现在是否允许派遣行动」（运行中 + 白昼 + 未处于事件模态等）。
var can_act_provider: Callable = Callable()
## 可选回调：由沙盒注入事件评估上下文（build_event_context）。
var context_provider: Callable = Callable()

var _crew: CrewSystem = null
var _economy: ScrapEconomy = null
var _event_system: EventSystem = null
var _artworks: ArtworkSystem = null
var _run_seed: int = 0

var _day: int = 1
var _day_initialized: bool = false
var _config_ok: bool = false
var _max_slots: int = 3
var _max_per_companion: int = 1
var _slot_steps: Array[Dictionary] = []
var _stations: Array[Dictionary] = []
var _station_by_id: Dictionary = {}
var _assignments: Array[Dictionary] = []
var _submit_lock: bool = false
var _last_message: String = ""


# —— 生命周期 ——


func setup(
	p_crew: CrewSystem,
	p_economy: ScrapEconomy,
	p_event_system: EventSystem,
	p_run_seed: int,
	p_config: Dictionary = {}
) -> bool:
	_crew = p_crew
	_economy = p_economy
	_event_system = p_event_system
	_run_seed = p_run_seed
	_assignments.clear()
	_submit_lock = false
	_last_message = ""
	_day = 1
	_day_initialized = false
	var cfg: Dictionary = p_config.duplicate(true) if not p_config.is_empty() else ConfigLoader.load_dict(DEFAULT_CONFIG_PATH)
	var ok: bool = _apply_config(cfg)
	if ok:
		begin_day(1)
	return ok


func is_config_valid() -> bool:
	return _config_ok


func get_run_seed() -> int:
	return _run_seed


func set_run_seed(p_run_seed: int) -> void:
	_run_seed = p_run_seed


func bind_artwork_system(artworks: ArtworkSystem) -> void:
	_artworks = artworks


## 派遣废料天数阶梯缩放：D1–D4 保持 ×1.0，D5–D8 ×1.4，D9+ ×1.8。
static func get_day_scrap_scale(day: int) -> float:
	if day <= 4:
		return 1.0
	if day <= 8:
		return 1.4
	return 1.8


## 跨日 / 幂等初始化：仅当日期变化时清空当日记录；同一天重复调用不返还任何派遣次数。
func begin_day(day: int) -> void:
	var safe_day: int = maxi(day, 1)
	if _day_initialized and safe_day == _day:
		return
	_day = safe_day
	_day_initialized = true
	_assignments.clear()
	_submit_lock = false
	_last_message = ""


func get_day() -> int:
	return _day


# —— 配置解析 ——


func _apply_config(cfg: Dictionary) -> bool:
	_config_ok = false
	_stations.clear()
	_station_by_id.clear()
	_slot_steps.clear()
	if cfg.is_empty():
		return false
	var new_max_slots: int = clampi(int(cfg.get("max_slots", 3)), 1, 8)
	var new_max_per_companion: int = maxi(int(cfg.get("max_per_companion", 1)), 1)
	var new_steps: Array[Dictionary] = []
	var new_stations: Array[Dictionary] = []
	var new_station_by_id: Dictionary = {}
	var raw_steps: Variant = cfg.get("slot_steps", [])
	if not (raw_steps is Array) or (raw_steps as Array).is_empty():
		return false
	for step_var: Variant in (raw_steps as Array):
		if not (step_var is Dictionary):
			return false
		var step: Dictionary = step_var as Dictionary
		var min_comp: int = int(step.get("min_companions", 0))
		var slots: int = int(step.get("slots", 0))
		if min_comp < 1 or slots < 1:
			return false
		new_steps.append({"min_companions": min_comp, "slots": mini(slots, new_max_slots)})
	new_steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("min_companions", 0)) < int(b.get("min_companions", 0)))
	var raw_stations: Variant = cfg.get("stations", [])
	if not (raw_stations is Array) or (raw_stations as Array).is_empty():
		return false
	for st_var: Variant in (raw_stations as Array):
		if not (st_var is Dictionary):
			return false
		var parsed: Dictionary = _parse_station(st_var as Dictionary)
		if parsed.is_empty():
			return false
		var sid: StringName = StringName(str(parsed.get("id", "")))
		if new_station_by_id.has(sid):
			return false
		new_stations.append(parsed)
		new_station_by_id[sid] = parsed
	_max_slots = new_max_slots
	_max_per_companion = new_max_per_companion
	_slot_steps = new_steps
	_stations = new_stations
	_station_by_id = new_station_by_id
	_config_ok = true
	return true


func _parse_station(raw: Dictionary) -> Dictionary:
	var sid: StringName = StringName(str(raw.get("id", "")).strip_edges())
	if sid == &"":
		return {}
	var name_text: String = str(raw.get("name", "")).strip_edges()
	if name_text == "":
		name_text = str(sid)
	var short_name: String = str(raw.get("short_name", "")).strip_edges()
	if short_name == "":
		short_name = name_text.substr(0, 1)
	var daily_limit: int = maxi(int(raw.get("daily_limit", 1)), 1)
	var out: Dictionary = {
		"id": sid,
		"name": name_text,
		"short_name": short_name,
		"daily_limit": daily_limit,
		"description": str(raw.get("description", "")),
		"fit_tags": _to_name_array(raw.get("fit_tags", [])),
		"fit_traits": _to_name_array(raw.get("fit_traits", [])),
	}
	match sid:
		STATION_SALVAGE:
			out["base_scrap"] = maxi(int(raw.get("base_scrap", 2)), 0)
			out["fit_scrap"] = maxi(int(raw.get("fit_scrap", 3)), 0)
		STATION_OFFERING:
			out["jade_chance"] = clampf(float(raw.get("jade_chance", 0.20)), 0.0, 1.0)
			out["fit_jade_chance"] = clampf(float(raw.get("fit_jade_chance", 0.25)), 0.0, 1.0)
			out["jade_amount"] = maxi(int(raw.get("jade_amount", 1)), 0)
			out["miss_scrap"] = maxi(int(raw.get("miss_scrap", 1)), 0)
		STATION_INVESTIGATION:
			out["story_scrap"] = maxi(int(raw.get("story_scrap", 5)), 0)
			out["fit_story_scrap"] = maxi(int(raw.get("fit_story_scrap", 7)), 0)
			out["fallback_scrap"] = maxi(int(raw.get("fallback_scrap", 5)), 0)
			out["fit_pity_boost"] = maxi(int(raw.get("fit_pity_boost", 1)), 0)
			var pools: Array[StringName] = []
			var raw_pools: Variant = raw.get("source_pools", ["day_start"])
			if raw_pools is Array:
				for pool_var: Variant in (raw_pools as Array):
					var pool: StringName = StringName(str(pool_var))
					if SAFE_SOURCE_POOLS.has(pool) and not pools.has(pool):
						pools.append(pool)
			if pools.is_empty():
				pools.append(&"day_start")
			out["source_pools"] = pools
		_:
			pass
	return out


func _to_name_array(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			var text: String = str(item).strip_edges()
			if text != "" and not out.has(StringName(text)):
				out.append(StringName(text))
	return out


func get_stations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st: Dictionary in _stations:
		out.append(st.duplicate(true))
	return out


func get_station_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for st: Dictionary in _stations:
		out.append(StringName(str(st.get("id", ""))))
	return out


func get_station_config(station_id: StringName) -> Dictionary:
	if not _station_by_id.has(station_id):
		return {}
	return (_station_by_id[station_id] as Dictionary).duplicate(true)


func get_station_name(station_id: StringName) -> String:
	if not _station_by_id.has(station_id):
		return str(station_id)
	return str((_station_by_id[station_id] as Dictionary).get("name", str(station_id)))


func get_station_short_name(station_id: StringName) -> String:
	if not _station_by_id.has(station_id):
		return str(station_id).substr(0, 1)
	return str((_station_by_id[station_id] as Dictionary).get("short_name", ""))


# —— 槽位与名额 ——


## 人数直接读 CrewSystem.get_companion_count()（船长不计入），跨阈值即时生效。
func get_slot_limit() -> int:
	if _crew == null or not _config_ok:
		return 0
	var count: int = _crew.get_companion_count()
	var slots: int = 0
	for step: Dictionary in _slot_steps:
		if count >= int(step.min_companions):
			slots = maxi(slots, int(step.slots))
		else:
			break
	return mini(slots, _max_slots)


func get_assignment_count() -> int:
	return _assignments.size()


func get_remaining_slots() -> int:
	return maxi(get_slot_limit() - _assignments.size(), 0)


func get_station_used_count(station_id: StringName) -> int:
	var used: int = 0
	for entry: Dictionary in _assignments:
		if StringName(str(entry.get("station_id", ""))) == station_id:
			used += 1
	return used


func get_station_remaining(station_id: StringName) -> int:
	if not _station_by_id.has(station_id):
		return 0
	var limit: int = int((_station_by_id[station_id] as Dictionary).get("daily_limit", 1))
	return maxi(limit - get_station_used_count(station_id), 0)


func is_dispatched(crew_id: StringName) -> bool:
	if crew_id == &"":
		return false
	var used: int = 0
	for entry: Dictionary in _assignments:
		if StringName(str(entry.get("crew_id", ""))) == crew_id:
			used += 1
	return used >= _max_per_companion


func is_station_used(station_id: StringName) -> bool:
	return get_station_remaining(station_id) <= 0


func get_assignment_for(crew_id: StringName) -> Dictionary:
	for entry: Dictionary in _assignments:
		if StringName(str(entry.get("crew_id", ""))) == crew_id:
			return entry.duplicate(true)
	return {}


func get_assignments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _assignments:
		out.append(entry.duplicate(true))
	return out


func get_today_total_scrap() -> int:
	var total: int = 0
	for entry: Dictionary in _assignments:
		total += maxi(int(entry.get("scrap", 0)), 0)
	return total


func get_today_total_jade() -> int:
	var total: int = 0
	for entry: Dictionary in _assignments:
		total += maxi(int(entry.get("spirit_jade", 0)), 0)
	return total


# —— 契合度 ——


## 读取当前在船实例 comp.card（含 form_id 与进化 / 退化后的 tags / traits），不读注册表基础卡。
func get_fit_score(crew_id: StringName, station_id: StringName) -> int:
	if _crew == null or not _station_by_id.has(station_id):
		return 0
	var comp: CrewSystem.CompanionState = _crew.get_companion(crew_id)
	if comp == null:
		return 0
	var card: Dictionary = comp.card
	if card.is_empty():
		return 0
	var station: Dictionary = _station_by_id[station_id]
	var tags: Dictionary = _card_tag_set(card)
	var traits: Dictionary = _card_trait_set(card)
	var base: int = 0
	for tag_var: Variant in (station.get("fit_tags", []) as Array):
		if tags.has(StringName(str(tag_var))):
			base += 2
			break
	for trait_var: Variant in (station.get("fit_traits", []) as Array):
		if traits.has(StringName(str(trait_var))):
			base += 2
			break
	if base >= 2 and str(card.get("form_id", "")).strip_edges() != "":
		base += 1
	return base


## 分档：0 普通、2 契合、≥3（统一归为 3）高度契合。
func get_fit_tier(crew_id: StringName, station_id: StringName) -> int:
	return score_to_fit_tier(get_fit_score(crew_id, station_id))


static func score_to_fit_tier(score: int) -> int:
	if score <= 0:
		return 0
	if score < 3:
		return 2
	return 3


static func fit_tier_label(tier: int) -> String:
	if tier <= 0:
		return "普通"
	if tier == 2:
		return "契合"
	return "高度契合"


static func fit_tier_badge(tier: int) -> String:
	if tier <= 0:
		return ""
	if tier == 2:
		return "契合"
	return "高度"


func _card_tag_set(card: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var raw: Variant = card.get("tags", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			var text: String = str(item).strip_edges()
			if text != "":
				out[StringName(text)] = true
	return out


func _card_trait_set(card: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var raw: Variant = card.get("traits", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Dictionary:
				var ty: String = str((item as Dictionary).get("type", "")).strip_edges()
				if ty != "":
					out[StringName(ty)] = true
			elif item is String or item is StringName:
				var text: String = str(item).strip_edges()
				if text != "":
					out[StringName(text)] = true
	return out


# —— 资格校验与预览 ——


func get_dispatch_block_reason(crew_id: StringName, station_id: StringName) -> StringName:
	if _submit_lock:
		return &"busy"
	return _block_reason_unlocked(crew_id, station_id)


func _block_reason_unlocked(crew_id: StringName, station_id: StringName) -> StringName:
	if can_act_provider.is_valid() and not bool(can_act_provider.call()):
		return &"not_now"
	if not _config_ok or not _station_by_id.has(station_id):
		return &"invalid_station"
	if _crew == null or crew_id == &"" or crew_id == _crew.get_captain_id():
		return &"not_companion"
	if _crew.get_companion(crew_id) == null:
		return &"not_companion"
	if is_dispatched(crew_id):
		return &"already_dispatched"
	if is_station_used(station_id):
		return &"station_used"
	if get_remaining_slots() <= 0:
		return &"no_slots"
	return &""


func can_dispatch(crew_id: StringName, station_id: StringName) -> bool:
	return get_dispatch_block_reason(crew_id, station_id) == &""


static func describe_reject_reason(reason: StringName) -> String:
	match reason:
		&"not_now":
			return "现在不是白昼派遣时段"
		&"invalid_station":
			return "未知工位"
		&"busy":
			return "正在结算，请稍候"
		&"not_companion":
			return "只能派遣在船同伴（船长不可派遣）"
		&"already_dispatched":
			return "该同伴今日已派遣"
		&"station_used":
			return "该工位今日已占用"
		&"no_slots":
			return "今日派遣名额已用完"
		&"story_failed":
			return "异闻线索中断，本次未消耗名额，请稍后再试"
		_:
			return "当前无法派遣"


## 工位收益预览（含契合加权后的真实数值 / 概率）。
func get_station_preview(crew_id: StringName, station_id: StringName) -> Dictionary:
	var out: Dictionary = {
		"ok": false,
		"crew_id": crew_id,
		"station_id": station_id,
		"station_name": str(station_id),
		"short_name": "",
		"fit_score": 0,
		"fit_tier": 0,
		"fit_label": "普通",
		"reward_scrap": 0,
		"reward_jade": 0,
		"jade_chance": 0.0,
		"reward_text": "",
		"block_reason": &"invalid_station",
		"block_text": "",
	}
	if not _station_by_id.has(station_id):
		out.block_text = describe_reject_reason(&"invalid_station")
		return out
	var cfg: Dictionary = _station_by_id[station_id]
	out.station_name = str(cfg.name)
	out.short_name = str(cfg.short_name)
	var score: int = get_fit_score(crew_id, station_id)
	var tier: int = score_to_fit_tier(score)
	out.fit_score = score
	out.fit_tier = tier
	out.fit_label = fit_tier_label(tier)
	var day_scale: float = get_day_scrap_scale(_day)
	match station_id:
		STATION_SALVAGE:
			var base_salvage: int = int(cfg.fit_scrap) if tier >= 2 else int(cfg.base_scrap)
			var scrap_add: int = roundi(float(base_salvage) * day_scale)
			out.reward_scrap = scrap_add
			out.reward_text = "废料 +%d" % scrap_add
		STATION_OFFERING:
			var chance: float = float(cfg.fit_jade_chance) if tier >= 2 else float(cfg.jade_chance)
			var miss_add: int = roundi(float(cfg.miss_scrap) * day_scale)
			out.jade_chance = chance
			out.reward_jade = int(cfg.jade_amount)
			out.reward_scrap = miss_add
			out.reward_text = "%d%% 得 %d 玉 / 未得 +%d 废料" % [
				roundi(chance * 100.0), int(cfg.jade_amount), miss_add
			]
		STATION_INVESTIGATION:
			var base_story: int = int(cfg.get("fit_story_scrap", cfg.story_scrap)) if tier >= 2 else int(cfg.story_scrap)
			var story_add: int = roundi(float(base_story) * day_scale)
			var fallback_add: int = roundi(float(cfg.fallback_scrap) * day_scale)
			var pity_add: int = int(cfg.get("fit_pity_boost", 0)) if tier >= 2 else 0
			out.reward_scrap = story_add
			if pity_add > 0:
				out.reward_text = "见闻 + 废料 +%d · 名作保底 +%d / 兜底 +%d" % [story_add, pity_add, fallback_add]
			else:
				out.reward_text = "见闻 + 废料 +%d / 兜底 +%d" % [story_add, fallback_add]
	var reason: StringName = get_dispatch_block_reason(crew_id, station_id)
	out.block_reason = reason
	out.block_text = describe_reject_reason(reason)
	out.ok = reason == &""
	return out


## 卡片上的三工位单日收益简洁预览（使用当前实例契合加权后的真实数值）。
func get_card_reward_lines(crew_id: StringName) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var day_scale: float = get_day_scrap_scale(_day)
	for st: Dictionary in _stations:
		var sid: StringName = StringName(str(st.get("id", "")))
		var short_name: String = str(st.get("short_name", ""))
		var tier: int = get_fit_tier(crew_id, sid)
		match sid:
			STATION_SALVAGE:
				var base_salvage: int = int(st.get("fit_scrap", 8)) if tier >= 2 else int(st.get("base_scrap", 5))
				var scrap_add: int = roundi(float(base_salvage) * day_scale)
				lines.append("%s 废料+%d" % [short_name, scrap_add])
			STATION_OFFERING:
				var chance: float = float(st.get("fit_jade_chance", 0.35)) if tier >= 2 else float(st.get("jade_chance", 0.25))
				lines.append("%s %d%%玉" % [short_name, roundi(chance * 100.0)])
			STATION_INVESTIGATION:
				var base_story: int = int(st.get("fit_story_scrap", 7)) if tier >= 2 else int(st.get("story_scrap", 5))
				var story_add: int = roundi(float(base_story) * day_scale)
				lines.append("%s 见闻+%d" % [short_name, story_add])
	return lines


## 该同伴在三工位中的最高契合档（用于卡片角标）。
func get_best_fit_tier(crew_id: StringName) -> int:
	var best: int = 0
	for st: Dictionary in _stations:
		best = maxi(best, get_fit_tier(crew_id, StringName(str(st.get("id", "")))))
	return best


func describe_assignment(assignment: Dictionary) -> String:
	var sid: StringName = StringName(str(assignment.get("station_id", "")))
	var station_name: String = get_station_name(sid)
	var jade: int = int(assignment.get("spirit_jade", 0))
	var scrap: int = int(assignment.get("scrap", 0))
	if jade > 0:
		return "%s 奉纳玉 +%d" % [station_name, jade]
	return "%s 废料 +%d" % [station_name, scrap]


func describe_assignment_short(assignment: Dictionary) -> String:
	var sid: StringName = StringName(str(assignment.get("station_id", "")))
	var short_name: String = get_station_short_name(sid)
	var jade: int = int(assignment.get("spirit_jade", 0))
	var scrap: int = int(assignment.get("scrap", 0))
	if jade > 0:
		return "%s 玉+%d" % [short_name, jade]
	return "%s 废料+%d" % [short_name, scrap]


# —— 结算 ——


## 尝试派遣：校验失败不扣次数；技术性打开失败不吞槽位；成功即记账并结算。
func try_dispatch(crew_id: StringName, station_id: StringName) -> Dictionary:
	if _submit_lock:
		return _make_reject(crew_id, station_id, &"busy")
	_submit_lock = true
	var result: Dictionary = _try_dispatch_inner(crew_id, station_id)
	_submit_lock = false
	return result


func _make_reject(crew_id: StringName, station_id: StringName, reason: StringName) -> Dictionary:
	var msg: String = describe_reject_reason(reason)
	_last_message = msg
	return {
		"ok": false,
		"reason": reason,
		"crew_id": crew_id,
		"station_id": station_id,
		"scrap": 0,
		"spirit_jade": 0,
		"pity_boost": 0,
		"fit_score": get_fit_score(crew_id, station_id) if _config_ok else 0,
		"fit_tier": get_fit_tier(crew_id, station_id) if _config_ok else 0,
		"event_id": "",
		"opened_event": false,
		"fallback": false,
		"message": msg,
		"assignment": {},
	}


func _try_dispatch_inner(crew_id: StringName, station_id: StringName) -> Dictionary:
	# 已持有 _submit_lock：此处只做其余资格复核（不再把自身锁判为 busy）。
	var reason: StringName = _block_reason_unlocked(crew_id, station_id)
	if reason != &"":
		return _make_reject(crew_id, station_id, reason)
	var comp: CrewSystem.CompanionState = _crew.get_companion(crew_id)
	var cfg: Dictionary = _station_by_id[station_id] as Dictionary
	var score: int = get_fit_score(crew_id, station_id)
	var tier: int = score_to_fit_tier(score)
	var display_name: String = comp.display_name if comp != null else str(crew_id)
	var fit_note: String = "（高度契合）" if tier >= 3 else ("（契合加成）" if tier == 2 else "")
	var scrap_granted: int = 0
	var jade_granted: int = 0
	var pity_granted: int = 0
	var event_id_str: String = ""
	var opened_event: bool = false
	var fallback: bool = false
	var message: String = ""
	var day_scale: float = get_day_scrap_scale(_day)
	match station_id:
		STATION_SALVAGE:
			var base_salvage: int = int(cfg.fit_scrap) if tier >= 2 else int(cfg.base_scrap)
			var intended: int = roundi(float(base_salvage) * day_scale)
			var granted: Dictionary = _clamp_reward(intended, 0)
			scrap_granted = int(granted.scrap)
			if scrap_granted > 0 and _economy != null:
				_economy.add_scrap(scrap_granted, REASON_DISPATCH)
			message = "海上打捞完成 · %s 带回废料 +%d%s" % [display_name, scrap_granted, fit_note if scrap_granted > 0 else ""]
		STATION_OFFERING:
			var rng: RandomNumberGenerator = EventSystem.create_domain_rng(_run_seed, _day, RNG_DOMAIN_OFFERING)
			var chance: float = float(cfg.fit_jade_chance) if tier >= 2 else float(cfg.jade_chance)
			var roll: float = rng.randf()
			if roll < chance:
				var granted_jade: Dictionary = _clamp_reward(0, int(cfg.jade_amount))
				jade_granted = int(granted_jade.spirit_jade)
				if jade_granted > 0 and _economy != null:
					_economy.add_spirit_jade(jade_granted, REASON_DISPATCH)
				message = "神社奉纳完成 · %s 带回奉纳玉 +%d%s" % [display_name, jade_granted, fit_note if jade_granted > 0 else ""]
			else:
				var scaled_miss: int = roundi(float(cfg.miss_scrap) * day_scale)
				var granted_miss: Dictionary = _clamp_reward(scaled_miss, 0)
				scrap_granted = int(granted_miss.scrap)
				if scrap_granted > 0 and _economy != null:
					_economy.add_scrap(scrap_granted, REASON_DISPATCH)
				message = "神社奉纳完成 · 未得奉纳玉，%s 带回废料 +%d" % [display_name, scrap_granted]
		STATION_INVESTIGATION:
			var base_story: int = int(cfg.get("fit_story_scrap", cfg.get("story_scrap", 5))) if tier >= 2 else int(cfg.get("story_scrap", 5))
			var scaled_story: int = roundi(float(base_story) * day_scale)
			var scaled_fallback: int = roundi(float(cfg.get("fallback_scrap", 5)) * day_scale)
			var story_scrap: int = int(_clamp_reward(scaled_story, 0).get("scrap", 0))
			var fallback_scrap: int = int(_clamp_reward(scaled_fallback, 0).get("scrap", 0))
			var story_result: Dictionary = {}
			if _event_system != null:
				var ctx: Dictionary = {}
				if context_provider.is_valid():
					var provided: Variant = context_provider.call()
					if provided is Dictionary:
						ctx = (provided as Dictionary).duplicate(true)
				ctx["day"] = _day
				ctx["fit_tier"] = tier
				ctx["fit_score"] = score
				ctx["crew_id"] = String(crew_id)
				var rng_story: RandomNumberGenerator = EventSystem.create_domain_rng(_run_seed, _day, RNG_DOMAIN_INVESTIGATION)
				story_result = _event_system.trigger_dispatch_story(crew_id, ctx, rng_story, story_scrap)
			var status: String = str(story_result.get("status", "failed"))
			if status == "opened":
				opened_event = true
				event_id_str = str(story_result.get("event_id", ""))
				scrap_granted = story_scrap
				if tier >= 2:
					var pity_boost: int = int(cfg.get("fit_pity_boost", 0))
					if pity_boost > 0 and _artworks != null and _artworks.has_method("add_salvage_pity"):
						_artworks.add_salvage_pity(pity_boost)
						pity_granted = pity_boost
				var pity_note: String = " · 名作保底 +%d" % pity_granted if pity_granted > 0 else ""
				message = "异闻探查 · %s 带回一段今日见闻，确认可得废料 +%d%s" % [display_name, story_scrap, pity_note]
			elif status == "fallback":
				fallback = true
				scrap_granted = fallback_scrap
				if scrap_granted > 0 and _economy != null:
					_economy.add_scrap(scrap_granted, REASON_DISPATCH)
				if tier >= 2:
					var pity_boost_fb: int = int(cfg.get("fit_pity_boost", 0))
					if pity_boost_fb > 0 and _artworks != null and _artworks.has_method("add_salvage_pity"):
						_artworks.add_salvage_pity(pity_boost_fb)
						pity_granted = pity_boost_fb
				var pity_note_fb: String = " · 名作保底 +%d" % pity_granted if pity_granted > 0 else ""
				message = "今日海面平静，同伴只带回了一些零散材料。废料 +%d%s。" % [scrap_granted, pity_note_fb]
			else:
				return _make_reject(crew_id, station_id, &"story_failed")
		_:
			return _make_reject(crew_id, station_id, &"invalid_station")
	var assignment: Dictionary = {
		"crew_id": crew_id,
		"station_id": station_id,
		"index": _assignments.size() + 1,
		"scrap": scrap_granted,
		"spirit_jade": jade_granted,
		"pity_boost": pity_granted,
		"event_id": event_id_str,
	}
	_assignments.append(assignment)
	_last_message = message
	return {
		"ok": true,
		"reason": &"",
		"crew_id": crew_id,
		"station_id": station_id,
		"scrap": scrap_granted,
		"spirit_jade": jade_granted,
		"pity_boost": pity_granted,
		"fit_score": score,
		"fit_tier": tier,
		"event_id": event_id_str,
		"opened_event": opened_event,
		"fallback": fallback,
		"message": message,
		"assignment": assignment.duplicate(true),
	}


func get_last_message() -> String:
	return _last_message


## 单日收益硬上限截断（只允许发放剩余额度）。
func _clamp_reward(scrap_add: int, jade_add: int) -> Dictionary:
	var cur_scrap: int = get_today_total_scrap()
	var cur_jade: int = get_today_total_jade()
	var want_scrap: int = maxi(scrap_add, 0)
	var want_jade: int = maxi(jade_add, 0)
	var jade_cap: int = DAILY_JADE_CAP
	var new_jade: int = mini(cur_jade + want_jade, jade_cap)
	# 若当日已超「带玉档」废料上限（如读入异常存档），不再额外发玉以免破坏硬顶。
	if new_jade > cur_jade and cur_jade == 0 and cur_scrap > DAILY_JADE_SCRAP_CAP:
		new_jade = cur_jade
	var new_scrap: int = cur_scrap + want_scrap
	if new_jade >= 1:
		new_scrap = mini(new_scrap, DAILY_JADE_SCRAP_CAP)
	else:
		new_scrap = mini(new_scrap, DAILY_SCRAP_CAP)
	return {
		"scrap": maxi(new_scrap - cur_scrap, 0),
		"spirit_jade": maxi(new_jade - cur_jade, 0),
	}


# —— 存档导出 / 导入 ——


func export_state() -> Dictionary:
	var list: Array[Dictionary] = []
	for entry: Dictionary in _assignments:
		list.append({
			"crew_id": String(StringName(str(entry.get("crew_id", "")))),
			"station_id": String(StringName(str(entry.get("station_id", "")))),
			"index": int(entry.get("index", 0)),
			"scrap": int(entry.get("scrap", 0)),
			"spirit_jade": int(entry.get("spirit_jade", 0)),
			"event_id": str(entry.get("event_id", "")),
		})
	return {
		"version": 1,
		"day": _day,
		"assignments": list,
	}


## 仅恢复已使用记录与展示审计数据，绝不重新发放收益；
## 对缺失 / 过去日期 / 损坏 / 重复记录保守归一化且不增加可用次数。
func import_state(data: Dictionary) -> void:
	_submit_lock = false
	_assignments.clear()
	_last_message = ""
	if data.is_empty():
		return
	if not data.has("day"):
		return
	var saved_day: int = int(data.get("day", -1))
	if saved_day != _day:
		return
	var raw: Variant = data.get("assignments", [])
	if not (raw is Array):
		return
	var seen_crew: Dictionary = {}
	var station_counts: Dictionary = {}
	var total_scrap: int = 0
	var total_jade: int = 0
	var max_records: int = maxi(_max_slots, 1)
	for item_var: Variant in (raw as Array):
		if _assignments.size() >= max_records:
			break
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var as Dictionary
		var crew_str: String = str(item.get("crew_id", "")).strip_edges()
		var station_str: String = str(item.get("station_id", "")).strip_edges()
		if crew_str == "" or station_str == "":
			continue
		var station_id: StringName = StringName(station_str)
		if not _station_by_id.has(station_id):
			continue
		if _crew != null and _crew.get_companion(StringName(crew_str)) == null:
			continue
		if seen_crew.has(crew_str):
			continue
		var used: int = int(station_counts.get(station_str, 0))
		var limit: int = int((_station_by_id[station_id] as Dictionary).get("daily_limit", 1))
		if used >= limit:
			continue
		var scrap: int = clampi(int(item.get("scrap", 0)), 0, DAILY_SCRAP_CAP)
		var jade: int = clampi(int(item.get("spirit_jade", 0)), 0, DAILY_JADE_CAP)
		if total_jade + jade > DAILY_JADE_CAP:
			jade = maxi(DAILY_JADE_CAP - total_jade, 0)
		var scrap_cap: int = DAILY_JADE_SCRAP_CAP if total_jade + jade >= 1 else DAILY_SCRAP_CAP
		if total_scrap + scrap > scrap_cap:
			scrap = maxi(scrap_cap - total_scrap, 0)
		total_scrap += scrap
		total_jade += jade
		seen_crew[crew_str] = true
		station_counts[station_str] = used + 1
		_assignments.append({
			"crew_id": StringName(crew_str),
			"station_id": station_id,
			"index": _assignments.size() + 1,
			"scrap": scrap,
			"spirit_jade": jade,
			"event_id": str(item.get("event_id", "")),
		})