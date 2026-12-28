class_name ArtworkSystem
extends RefCounted
## 收藏画作局内系统：打捞掉落（15% + 连败 4 次保底）、唯一挂载、拆框暂留与撤销恢复、存读档。
## 并含纯局内派生的夜间展厅湿态迟滞、分舱环境适配与同层策展共鸣（不写入正式日间存档、不碰永久图鉴）。
## 不硬编码任何画作或家具 ID；装饰框一律按 occupant 词条 art_frame 识别。

signal acquired(artwork_id: StringName, first_global: bool)
signal mounts_changed
signal inventory_changed
signal spatial_state_changed
signal gallery_alert(comp_id: int, level: float, alert_kind: StringName)

const STATE_VERSION: int = 1
const BASE_DROP_CHANCE_PERCENT: int = 15
const PITY_MISS_LIMIT: int = 4
const WET_HINT_TEXT: String = "展厅进水，画作效果暂时失效，排水后自动恢复，不会损毁"

const SpatialRulesScript = preload("res://core/artwork_spatial_rules.gd")
const CurationRulesScript = preload("res://core/artwork_curation_rules.gd")

var _registry: ArtworkCardRegistry = null
var _gallery: ArtGalleryStore = null
var _grid: GridModel = null
var _cycle: GameCycle = null
var _bridge: ArtworkModifierBridge = null
var _flood: FloodSystem = null
var _run_seed: int = 0
var _owned: Dictionary = {}
var _miss_streak: int = 0
var _salvage_serial: int = 0
var _mounts: Dictionary = {}
var _detached_mounts: Dictionary = {}

var _spatial_rules: RefCounted = null
var _curation_rules: RefCounted = null
var _curation_snapshot: Dictionary = {}
var _spatial_runtime_enabled: bool = true
var _frame_bindings: Dictionary = {}
var _wet_frames: Dictionary = {}
var _spatial_effects: Dictionary = {}
var _resonance_effects: Dictionary = {}
var _warning_latches: Dictionary = {}
var _frame_spatial_rules: Dictionary = {}
var _applied_base_oids: Dictionary = {}
var _applied_base_card: Dictionary = {}
var _comp_caps_cache: Dictionary = {}
var _summary_locked: bool = false
var _syncing_effects: bool = false
var _bindings_dirty: bool = true
var _pump_cache_dirty: bool = false
var _in_dispose: bool = false
var _last_visual_sig: String = ""
var _cb_flood_step: Callable
var _cb_phase: Callable
var _cb_topology: Callable
var _topology_callback_count: int = 0


func setup(
	registry: ArtworkCardRegistry,
	gallery: ArtGalleryStore,
	grid: GridModel,
	cycle: GameCycle,
	bridge: ArtworkModifierBridge,
	run_seed: int
) -> void:
	_disconnect_runtime_signals()
	_in_dispose = false
	_registry = registry
	_gallery = gallery
	_grid = grid
	_cycle = cycle
	_bridge = bridge
	_flood = _bridge.get_flood() if _bridge != null else null
	_run_seed = run_seed
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	_mounts.clear()
	_detached_mounts.clear()
	_clear_derived_caches()
	_spatial_rules = SpatialRulesScript.new()
	_spatial_rules.load_from_file(SpatialRulesScript.DEFAULT_PATH, _registry)
	_curation_rules = CurationRulesScript.new()
	_curation_rules.load_from_file(CurationRulesScript.DEFAULT_PATH, _registry)
	_spatial_runtime_enabled = true
	_refresh_curation_snapshot()
	_connect_runtime_signals()


func _connect_runtime_signals() -> void:
	_disconnect_runtime_signals()
	var wr: WeakRef = weakref(self)
	_cb_flood_step = func() -> void:
		var s: ArtworkSystem = wr.get_ref() as ArtworkSystem
		if s != null:
			s._on_flood_step_completed()
	_cb_phase = func(new_phase: int, previous_phase: int) -> void:
		var s: ArtworkSystem = wr.get_ref() as ArtworkSystem
		if s != null:
			s.on_phase_transition(new_phase, previous_phase)
	_cb_topology = func(_count: int) -> void:
		var s: ArtworkSystem = wr.get_ref() as ArtworkSystem
		if s != null and not s._in_dispose and not s._syncing_effects:
			s.on_topology_changed()
	if _flood != null and not _flood.flood_step_completed.is_connected(_cb_flood_step):
		_flood.flood_step_completed.connect(_cb_flood_step)
	if not EventBus.phase_changed.is_connected(_cb_phase):
		EventBus.phase_changed.connect(_cb_phase)
	if not EventBus.compartment_topology_changed.is_connected(_cb_topology):
		EventBus.compartment_topology_changed.connect(_cb_topology)


func _disconnect_runtime_signals() -> void:
	if _cb_flood_step.is_valid() and _flood != null and _flood.flood_step_completed.is_connected(_cb_flood_step):
		_flood.flood_step_completed.disconnect(_cb_flood_step)
	if _cb_phase.is_valid() and EventBus.phase_changed.is_connected(_cb_phase):
		EventBus.phase_changed.disconnect(_cb_phase)
	if _cb_topology.is_valid() and EventBus.compartment_topology_changed.is_connected(_cb_topology):
		EventBus.compartment_topology_changed.disconnect(_cb_topology)
	_cb_flood_step = Callable()
	_cb_phase = Callable()
	_cb_topology = Callable()


func _clear_derived_caches() -> void:
	_curation_snapshot = {}
	_frame_bindings.clear()
	_wet_frames.clear()
	_spatial_effects.clear()
	_resonance_effects.clear()
	_warning_latches.clear()
	_frame_spatial_rules.clear()
	_applied_base_oids.clear()
	_applied_base_card.clear()
	_comp_caps_cache.clear()
	_summary_locked = false
	_syncing_effects = false
	_bindings_dirty = true
	_pump_cache_dirty = false
	_last_visual_sig = ""
	_topology_callback_count = 0


static func roll_succeeds(roll: int, miss_streak: int) -> bool:
	return miss_streak >= PITY_MISS_LIMIT or roll < BASE_DROP_CHANCE_PERCENT


func resolve_salvage(day_index: int) -> Dictionary:
	if _registry == null:
		return {}
	var remaining: Array[StringName] = get_remaining_ids()
	if remaining.is_empty():
		return {}
	_salvage_serial += 1
	var serial: int = _salvage_serial
	var drop_rng: RandomNumberGenerator = EventSystem.create_domain_rng(_run_seed, day_index, "artwork_drop_%d" % serial)
	var roll: int = drop_rng.randi_range(0, 99)
	if not roll_succeeds(roll, _miss_streak):
		_miss_streak += 1
		return {}
	var pick_rng: RandomNumberGenerator = EventSystem.create_domain_rng(_run_seed, day_index, "artwork_pick_%d" % serial)
	var pick_index: int = pick_rng.randi_range(0, remaining.size() - 1)
	# 实际命中卡：基础卡掷骰差分后可能替换为隐藏彩蛋差分卡。
	var artwork_id: StringName = _roll_variant(remaining[pick_index], day_index, serial)
	_owned[artwork_id] = true
	_miss_streak = 0
	var first_global: bool = true
	if _gallery != null:
		first_global = not _gallery.is_unlocked(String(artwork_id))
		_gallery.unlock(String(artwork_id))
		_gallery.evaluate_completion_reward(_registry)
		if _gallery.is_dirty():
			_gallery.save_store()
	var card: Dictionary = _registry.get_card(artwork_id)
	var result: Dictionary = {
		"artwork_id": artwork_id,
		"id": artwork_id,
		"title": str(card.get("title", "")),
		"first_global": first_global,
		"card": card,
	}
	acquired.emit(artwork_id, first_global)
	inventory_changed.emit()
	return result


## 第 24a 棒：航线赏格等外部途径增加次日海上打捞名作保底进度（累加到连败保底计数，随存档导出导入）。
func add_salvage_pity(amount: int) -> void:
	if amount <= 0:
		return
	_miss_streak += amount


func get_salvage_pity() -> int:
	return _miss_streak


func get_owned_ids() -> Array[StringName]:
	var keys: Array[String] = []
	for key: Variant in _owned.keys():
		keys.append(str(key))
	keys.sort()
	var result: Array[StringName] = []
	for key: String in keys:
		result.append(StringName(key))
	return result


func owns(id: StringName) -> bool:
	return _owned.has(StringName(str(id)))


func get_remaining_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	if _registry == null:
		return result
	for card_var: Variant in _registry.get_base_cards():
		var cid: StringName = card_var as StringName
		if not _registry.is_enabled(cid):
			continue
		if _is_group_owned(cid):
			continue
		result.append(cid)
	return result


func _is_group_owned(base_id: StringName) -> bool:
	if _owned.has(base_id):
		return true
	for variant_var: Variant in _registry.get_variants_of(base_id):
		if _owned.has(variant_var as StringName):
			return true
	return false


func _roll_variant(base_id: StringName, day_index: int, serial: int) -> StringName:
	if _registry == null:
		return base_id
	var variants: Array = _registry.get_variants_of(base_id)
	if variants.is_empty():
		return base_id
	var rng: RandomNumberGenerator = EventSystem.create_domain_rng(_run_seed, day_index, "artwork_variant_%d" % serial)
	var roll: float = rng.randf_range(0.0, 1.0)
	var acc: float = 0.0
	for variant_var: Variant in variants:
		var vid: StringName = variant_var as StringName
		acc += maxf(0.0, float(_registry.get_card(vid).get("variant_chance", 0.0)))
		if roll < acc:
			return vid
	return base_id


func get_mounted_artwork(occupant_id: int) -> StringName:
	if not _mounts.has(occupant_id):
		return &""
	return _mounts[occupant_id] as StringName


func get_artwork_holder(artwork_id: StringName) -> int:
	var wanted: StringName = StringName(str(artwork_id))
	var keys: Array = _mounts.keys()
	keys.sort()
	for key: Variant in keys:
		if (_mounts[key] as StringName) == wanted:
			return int(key)
	return GridModel.NO_OCCUPANT


func get_active_mounts() -> Dictionary:
	return _mounts.duplicate()


func get_mounted_count() -> int:
	return _mounts.size()


func is_art_frame(occupant_id: int) -> bool:
	if _grid == null or occupant_id <= 0:
		return false
	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant == null:
		return false
	return occupant.has_trait("art_frame")


func can_edit() -> bool:
	return _cycle != null and _cycle.phase == GameCycle.Phase.DAY


func try_mount(occupant_id: int, artwork_id: StringName) -> Dictionary:
	if not can_edit():
		return _result(false, &"phase_locked", GridModel.NO_OCCUPANT)
	if not is_art_frame(occupant_id):
		return _result(false, &"invalid_frame", GridModel.NO_OCCUPANT)
	var aid: StringName = StringName(str(artwork_id))
	if _registry == null or not _registry.has_card(aid):
		return _result(false, &"unknown_artwork", GridModel.NO_OCCUPANT)
	if not _registry.is_enabled(aid):
		return _result(false, &"disabled_artwork", GridModel.NO_OCCUPANT)
	if not _owned.has(aid):
		return _result(false, &"not_owned", GridModel.NO_OCCUPANT)
	var current: StringName = get_mounted_artwork(occupant_id)
	if current == aid:
		return _result(true, &"ok", occupant_id)
	var holder: int = get_artwork_holder(aid)
	if holder != GridModel.NO_OCCUPANT:
		return _result(false, &"already_mounted", holder)
	if current != &"":
		_clear_base_for(occupant_id)
		_mounts.erase(occupant_id)
	_detached_mounts.erase(occupant_id)
	_wet_frames.erase(occupant_id)
	_mounts[occupant_id] = aid
	_bindings_dirty = true
	_evaluate_and_commit(false)
	mounts_changed.emit()
	return _result(true, &"ok", occupant_id)


func try_unmount(occupant_id: int) -> Dictionary:
	if not can_edit():
		return _result(false, &"phase_locked", GridModel.NO_OCCUPANT)
	if not is_art_frame(occupant_id):
		return _result(false, &"invalid_frame", GridModel.NO_OCCUPANT)
	_detached_mounts.erase(occupant_id)
	if not _mounts.has(occupant_id):
		return _result(true, &"ok", GridModel.NO_OCCUPANT)
	_clear_base_for(occupant_id)
	_mounts.erase(occupant_id)
	_wet_frames.erase(occupant_id)
	_frame_spatial_rules.erase(occupant_id)
	_bindings_dirty = true
	_evaluate_and_commit(false)
	mounts_changed.emit()
	return _result(true, &"ok", GridModel.NO_OCCUPANT)


func reconcile_frames(is_undo_restore: bool = false) -> void:
	if _grid == null:
		return
	var changed: bool = false
	var mount_keys: Array = _mounts.keys()
	mount_keys.sort()
	for key: Variant in mount_keys:
		var oid: int = int(key)
		var aid: StringName = _mounts[key] as StringName
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		var still_frame: bool = occ != null and occ.has_trait("art_frame")
		if still_frame:
			continue
		_clear_base_for(oid)
		_mounts.erase(oid)
		_wet_frames.erase(oid)
		changed = true
		if not is_undo_restore and not _detached_mounts.has(oid):
			_detached_mounts[oid] = aid
	var detached_keys: Array = _detached_mounts.keys()
	detached_keys.sort()
	for key: Variant in detached_keys:
		var oid: int = int(key)
		if not _detached_mounts.has(oid):
			continue
		var aid: StringName = _detached_mounts[key] as StringName
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		if occ == null:
			continue
		if not occ.has_trait("art_frame"):
			_detached_mounts.erase(oid)
			continue
		if not is_undo_restore:
			_detached_mounts.erase(oid)
			continue
		if _owned.has(aid) == false or _registry == null or not _registry.has_card(aid) or not _registry.is_enabled(aid):
			_detached_mounts.erase(oid)
			continue
		var holder: int = get_artwork_holder(aid)
		if holder != GridModel.NO_OCCUPANT and holder != oid:
			_detached_mounts.erase(oid)
			continue
		if _mounts.has(oid):
			_detached_mounts.erase(oid)
			continue
		_mounts[oid] = aid
		_detached_mounts.erase(oid)
		_wet_frames.erase(oid)
		changed = true
	_bindings_dirty = true
	_evaluate_and_commit(false)
	if changed:
		mounts_changed.emit()


func rebuild_modifiers() -> void:
	_clear_tracked_applied_effects()
	_bindings_dirty = true
	_pump_cache_dirty = true
	_evaluate_and_commit(false)


func on_topology_changed() -> void:
	if _in_dispose or _bridge == null:
		return
	_topology_callback_count += 1
	_pump_cache_dirty = true
	_comp_caps_cache.clear()
	_bindings_dirty = true
	_evaluate_and_commit(false)


func get_topology_callback_count() -> int:
	return _topology_callback_count


# ———————————————————————— 派生状态查询（只读） ————————————————————————

func is_spatial_enabled() -> bool:
	return _is_spatial_active()


func get_spatial_validation_errors() -> PackedStringArray:
	if _spatial_rules == null:
		return PackedStringArray(["not initialized"])
	return _spatial_rules.get_validation_errors()


## 仅供诊断夹具切换第 22 棒派生模块（非玩家开关；关闭后全部基础词条恢复、无湿态无空间/共鸣）。
func set_spatial_runtime_enabled(enabled: bool) -> void:
	if _spatial_runtime_enabled == enabled:
		return
	_spatial_runtime_enabled = enabled
	if not enabled:
		_wet_frames.clear()
		_warning_latches.clear()
		_summary_locked = false
	_clear_tracked_spatial_and_resonance()
	_clear_tracked_base()
	_bindings_dirty = true
	_pump_cache_dirty = true
	_evaluate_and_commit(false)
	spatial_state_changed.emit()


func reload_spatial_rules_from_data(data: Dictionary) -> bool:
	if _spatial_rules == null:
		_spatial_rules = SpatialRulesScript.new()
	var ok: bool = _spatial_rules.load_from_data(data, _registry)
	if not ok:
		push_warning("ArtworkSystem: spatial rules config invalid, spatial rewards disabled: %s" % str(_spatial_rules.get_validation_errors()))
	_wet_frames.clear()
	_warning_latches.clear()
	_summary_locked = false
	_clear_tracked_spatial_and_resonance()
	_bindings_dirty = true
	_pump_cache_dirty = true
	_evaluate_and_commit(true)
	spatial_state_changed.emit()
	return ok


func is_frame_wet(occupant_id: int) -> bool:
	return bool(_wet_frames.get(occupant_id, false))


func get_wet_count() -> int:
	var count: int = 0
	for oid: Variant in _mounts.keys():
		if is_frame_wet(int(oid)):
			count += 1
	return count


func get_effective_mounted_count() -> int:
	return maxi(0, _mounts.size() - get_wet_count())


func is_frame_warning(occupant_id: int) -> bool:
	if _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT or is_frame_wet(occupant_id):
		return false
	if not _is_spatial_active() or _spatial_rules == null:
		return false
	var info: Dictionary = _get_frame_level_and_room(occupant_id)
	var level: float = float(info.get("level", -1.0))
	return float(info.get("comp_id", -1)) >= 0 and level >= _spatial_rules.warning_pct() and level < _spatial_rules.disable_pct()


func get_frame_gallery_state(occupant_id: int) -> Dictionary:
	var mounted: bool = _mounts.has(occupant_id)
	var info: Dictionary = _get_frame_level_and_room(occupant_id) if mounted else {}
	var wet: bool = mounted and is_frame_wet(occupant_id)
	var rule: Dictionary = _frame_spatial_rules.get(occupant_id, {}) as Dictionary
	if rule.is_empty() and mounted and _is_spatial_active() and _spatial_rules != null and _registry != null:
		var card: Dictionary = _registry.get_card(_mounts[occupant_id] as StringName)
		var comp_id_q: int = int(info.get("comp_id", -1))
		var deck_q: int = int(info.get("deck_index", -1))
		if comp_id_q >= 0 and deck_q >= 0:
			rule = _spatial_rules.match_environment_rule(str(card.get("category", "")), deck_q, _get_comp_caps(comp_id_q))
	var spatial_rule_id: String = str(rule.get("id", ""))
	var comp_id: int = int(info.get("comp_id", -1))
	var spatial_src: String = "art_space:%d:%s" % [comp_id, spatial_rule_id] if spatial_rule_id != "" else ""
	var spatial_active: bool = mounted and spatial_rule_id != "" and not wet and _spatial_effects.has(spatial_src) and _is_night_phase()
	var deck_index: int = int(info.get("deck_index", -1))
	var res_state: Dictionary = get_deck_resonance_state(deck_index) if deck_index >= 0 else {}
	return {
		"occupant_id": occupant_id,
		"mounted": mounted,
		"artwork_id": _mounts.get(occupant_id, &""),
		"wet": wet,
		"warning": is_frame_warning(occupant_id),
		"level": float(info.get("level", 0.0)) if mounted else 0.0,
		"comp_id": comp_id,
		"deck_index": deck_index,
		"spatial_rule_id": spatial_rule_id,
		"spatial_rule_name": str(rule.get("name", "")) if not rule.is_empty() else "",
		"spatial_active": spatial_active,
		"resonance_rule_id": str(res_state.get("rule_id", "")) if not res_state.is_empty() else "",
		"resonance_rule_name": str(res_state.get("name", "")) if not res_state.is_empty() else "",
		"status_text": get_frame_status_text(occupant_id),
	}


func get_deck_resonance_state(deck_index: int) -> Dictionary:
	var src: String = "art_resonance:%d" % deck_index
	if not _resonance_effects.has(src):
		return {}
	return (_resonance_effects[src] as Dictionary).duplicate(true)


func get_active_deck_resonances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array = _resonance_effects.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: int = int((_resonance_effects[a] as Dictionary).get("deck_index", -1))
		var db: int = int((_resonance_effects[b] as Dictionary).get("deck_index", -1))
		return da < db)
	for key: Variant in keys:
		out.append((_resonance_effects[key] as Dictionary).duplicate(true))
	return out


func get_active_spatial_effects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array = _spatial_effects.keys()
	keys.sort()
	for key: Variant in keys:
		out.append((_spatial_effects[key] as Dictionary).duplicate(true))
	return out


# ———————————————————————— 策展主题派生快照与纯只读预览 ————————————————————————

func is_curation_enabled() -> bool:
	return _curation_rules != null and bool(_curation_rules.call("is_enabled"))


func get_curation_snapshot() -> Dictionary:
	return _curation_snapshot.duplicate(true)


func get_curation_validation_errors() -> PackedStringArray:
	if _curation_rules == null:
		return PackedStringArray(["curation not initialized"])
	return _curation_rules.call("get_validation_errors") as PackedStringArray


func preview_mount_curation(frame_occupant_id: int, candidate_art_id: StringName) -> Dictionary:
	var empty_result: Dictionary = {"ok": false, "lines": PackedStringArray(), "dissolved_theme_ids": []}
	if _registry == null or _curation_rules == null or not _curation_rules.call("is_enabled"):
		return empty_result
	if not _registry.has_card(candidate_art_id):
		return empty_result
	var cand_base: String = String(_registry.get_group_base_id(candidate_art_id))
	if cand_base == "":
		return empty_result
	var cand_card: Dictionary = _registry.get_card(candidate_art_id)
	var sim_wet: Dictionary = _wet_frames.duplicate()
	sim_wet.erase(frame_occupant_id)

	var before_bindings: Array[Dictionary] = _collect_local_effective_bindings(_wet_frames)
	var before_info: Dictionary = _compute_env_and_res_for_bindings(before_bindings, _wet_frames)
	var before_counts: Dictionary = _curation_rules.call("compute_theme_counts", before_info.get("base_ids", [])) as Dictionary

	var after_bindings: Array[Dictionary] = []
	for b: Dictionary in before_bindings:
		if int(b.get("occupant_id", -1)) != frame_occupant_id:
			after_bindings.append(b)
	var comp_id: int = -1
	var deck_index: int = -1
	if _grid != null and _flood != null:
		var occ: GridModel.Occupant = _grid.get_occupant(frame_occupant_id)
		if occ != null:
			comp_id = _flood.get_compartment_id_for_cell(occ.origin)
			deck_index = _flood.get_cell_deck_index(occ.origin)
	after_bindings.append({
		"occupant_id": frame_occupant_id,
		"comp_id": comp_id,
		"deck_index": deck_index,
		"group_base_id": cand_base,
		"category": str(cand_card.get("category", "")),
	})
	var after_info: Dictionary = _compute_env_and_res_for_bindings(after_bindings, sim_wet)
	var after_counts: Dictionary = _curation_rules.call("compute_theme_counts", after_info.get("base_ids", [])) as Dictionary

	var ex: int = int(_curation_rules.call("get_exhibition_threshold"))
	var grand: int = int(_curation_rules.call("get_grand_threshold"))
	var lines: PackedStringArray = PackedStringArray()
	var dissolved: Array[String] = []
	var changed_theme_ids: Array[String] = []
	for t_var: Variant in (_curation_rules.call("get_themes") as Array):
		var t: Dictionary = t_var as Dictionary
		var tid: String = str(t.get("id", ""))
		var b_cnt: int = int(before_counts.get(tid, 0))
		var a_cnt: int = int(after_counts.get(tid, 0))
		if b_cnt != a_cnt:
			changed_theme_ids.append(tid)
			lines.append("%s %s → %s" % [
				str(t.get("name", "")),
				CurationRulesScript.format_progress_compact(b_cnt, ex, grand),
				CurationRulesScript.format_progress_compact(a_cnt, ex, grand),
			])
		if b_cnt >= ex and a_cnt < ex:
			dissolved.append(tid)
			lines.append("换入后，%s暂时散展" % str(t.get("name", "")))

	return {
		"ok": true,
		"frame_id": frame_occupant_id,
		"candidate_art_id": candidate_art_id,
		"candidate_base_id": cand_base,
		"candidate_theme_ids": _curation_rules.call("get_themes_for_base", cand_base),
		"before_counts": before_counts,
		"after_counts": after_counts,
		"theme_counts": after_counts.duplicate(true),
		"mounted_groups_before": int(before_info.get("mounted_groups", 0)),
		"mounted_groups_after": int(after_info.get("mounted_groups", 0)),
		"environment_ids": after_info.get("environment_ids", []),
		"resonance_ids": after_info.get("resonance_ids", []),
		"changed_theme_ids": changed_theme_ids,
		"dissolved_theme_ids": dissolved,
		"lines": lines,
	}


func get_mount_theme_tag_text(frame_occupant_id: int, candidate_artwork_id: StringName) -> String:
	if _registry == null or _curation_rules == null or not _curation_rules.call("is_enabled"):
		return ""
	if not _registry.has_card(candidate_artwork_id):
		return ""
	var base_id: String = String(_registry.get_group_base_id(candidate_artwork_id))
	if base_id == "":
		return ""
	var theme_counts: Dictionary = _curation_snapshot.get("theme_counts", {}) as Dictionary
	return str(_curation_rules.call("format_tag_text_for_base", base_id, theme_counts))


func get_theme_progress_text_for_art(artwork_id: StringName) -> String:
	if _registry == null or _curation_rules == null or not _curation_rules.call("is_enabled"):
		return ""
	if not _registry.has_card(artwork_id):
		return ""
	var base_id: String = String(_registry.get_group_base_id(artwork_id))
	if base_id == "":
		return ""
	var theme_counts: Dictionary = _curation_snapshot.get("theme_counts", {}) as Dictionary
	return str(_curation_rules.call("format_curation_text_for_base", base_id, theme_counts))


func _curation_signature(snapshot: Dictionary) -> String:
	return JSON.stringify([
		snapshot.get("mounted_groups", 0),
		snapshot.get("theme_counts", {}),
		snapshot.get("environment_ids", []),
		snapshot.get("resonance_ids", []),
	])


func _refresh_curation_snapshot() -> void:
	if _curation_rules == null:
		_curation_snapshot = {}
		return
	_curation_snapshot = _build_curation_snapshot_data()


func _collect_local_effective_bindings(wet_map: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _registry == null:
		return out
	var keys: Array = _mounts.keys()
	keys.sort()
	for key: Variant in keys:
		var oid: int = int(key)
		var aid: StringName = _mounts[key] as StringName
		if bool(wet_map.get(oid, false)):
			continue
		if not is_art_frame(oid) or not _registry.has_card(aid):
			continue
		if _grid == null:
			continue
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		if occ == null:
			continue
		var comp_id: int = _flood.get_compartment_id_for_cell(occ.origin) if _flood != null else -1
		var deck_index: int = _flood.get_cell_deck_index(occ.origin) if _flood != null else -1
		if comp_id < 0 or deck_index < 0:
			continue
		var group_base: String = String(_registry.get_group_base_id(aid))
		if group_base == "":
			continue
		out.append({
			"occupant_id": oid,
			"comp_id": comp_id,
			"deck_index": deck_index,
			"group_base_id": group_base,
			"category": str(_registry.get_card(aid).get("category", "")),
		})
	return out


func _comp_caps_pure(comp_id: int) -> Dictionary:
	if _comp_caps_cache.has(comp_id):
		return (_comp_caps_cache[comp_id] as Dictionary).duplicate(true)
	var caps: Array = SpatialRulesScript.all_rule_capabilities(_spatial_rules.get_environment_rules()) if _spatial_rules != null else []
	var catalog: Dictionary = {}
	if _flood != null:
		var raw_cat: Variant = _flood.get("_catalog")
		if raw_cat is Dictionary:
			catalog = raw_cat as Dictionary
	return SpatialRulesScript.compartment_capabilities(_flood, _grid, comp_id, caps, catalog)


func _compute_env_and_res_for_bindings(bindings: Array[Dictionary], wet_map: Dictionary) -> Dictionary:
	var out: Dictionary = {"base_ids": [], "mounted_groups": 0, "environment_ids": [], "resonance_ids": []}
	if _spatial_rules == null or _curation_rules == null or not _curation_rules.call("is_enabled"):
		return out
	var env_set: Dictionary = {}
	var deck_groups: Dictionary = {}
	var deck_cats: Dictionary = {}
	var used_groups: Dictionary = {}
	var base_ids: Array = []
	for b: Dictionary in bindings:
		var oid: int = int(b.get("occupant_id", -1))
		var comp_id: int = int(b.get("comp_id", -1))
		var deck_idx: int = int(b.get("deck_index", -1))
		if comp_id < 0 or deck_idx < 0 or bool(wet_map.get(oid, false)):
			continue
		var rule: Dictionary = _spatial_rules.match_environment_rule(str(b.get("category", "")), deck_idx, _comp_caps_pure(comp_id))
		if not rule.is_empty():
			env_set[str(rule.get("id", ""))] = true
		var g: String = str(b.get("group_base_id", ""))
		if g == "" or used_groups.has(g):
			continue
		used_groups[g] = true
		base_ids.append(g)
		var dkey: String = str(deck_idx)
		if not deck_groups.has(dkey):
			deck_groups[dkey] = {}
			deck_cats[dkey] = {}
		(deck_groups[dkey] as Dictionary)[g] = true
		(deck_cats[dkey] as Dictionary)[str(b.get("category", ""))] = true

	var res_set: Dictionary = {}
	for dkey_var: Variant in deck_groups.keys():
		var dkey: String = str(dkey_var)
		var rrule: Dictionary = _spatial_rules.pick_resonance_rule((deck_groups[dkey] as Dictionary).size(), (deck_cats[dkey] as Dictionary).size())
		if not rrule.is_empty():
			res_set[str(rrule.get("id", ""))] = true

	var env_ids: Array[String] = []
	for k: Variant in env_set.keys():
		if str(k) != "":
			env_ids.append(str(k))
	env_ids.sort()
	var res_ids: Array[String] = []
	for k: Variant in res_set.keys():
		if str(k) != "":
			res_ids.append(str(k))
	res_ids.sort()

	out["base_ids"] = base_ids
	out["mounted_groups"] = base_ids.size()
	out["environment_ids"] = env_ids
	out["resonance_ids"] = res_ids
	return out


func _build_curation_snapshot_data() -> Dictionary:
	if _curation_rules == null or not _curation_rules.call("is_enabled"):
		return {}
	if _bindings_dirty and not _syncing_effects:
		_rebuild_bindings()
	var bindings: Array[Dictionary] = []
	for key: Variant in _frame_bindings.keys():
		bindings.append((_frame_bindings[key] as Dictionary).duplicate(true))
	bindings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("occupant_id", 0)) < int(b.get("occupant_id", 0)))
	var info: Dictionary = _compute_env_and_res_for_bindings(bindings, _wet_frames)
	var theme_counts: Dictionary = _curation_rules.call("compute_theme_counts", info.get("base_ids", [])) as Dictionary
	var ex: int = int(_curation_rules.call("get_exhibition_threshold"))
	var grand: int = int(_curation_rules.call("get_grand_threshold"))
	var themes_list: Array[Dictionary] = []
	for t_var: Variant in (_curation_rules.call("get_themes") as Array):
		var t: Dictionary = t_var as Dictionary
		var tid: String = str(t.get("id", ""))
		var c: int = int(theme_counts.get(tid, 0))
		var stage: String = "none"
		if c >= grand:
			stage = "grand_exhibition"
		elif c >= ex:
			stage = "exhibition"
		elif c == 1:
			stage = "initial"
		themes_list.append({
			"id": tid,
			"name": str(t.get("name", "")),
			"order": int(t.get("order", 0)),
			"count": c,
			"progress": CurationRulesScript.format_progress(c, ex, grand),
			"compact_progress": CurationRulesScript.format_progress_compact(c, ex, grand),
			"stage": stage,
		})
	return {
		"mounted_groups": int(info.get("mounted_groups", 0)),
		"theme_counts": theme_counts,
		"environment_ids": info.get("environment_ids", []),
		"resonance_ids": info.get("resonance_ids", []),
		"themes": themes_list,
		"exhibition_threshold": ex,
		"grand_threshold": grand,
	}


func get_frame_status_text(occupant_id: int) -> String:
	if not _mounts.has(occupant_id) or _cycle == null:
		return ""
	if _cycle.phase == GameCycle.Phase.DAY or not _is_spatial_active():
		return "白昼基础词条生效，展厅适配与联展夜间生效"
	var info: Dictionary = _get_frame_level_and_room(occupant_id)
	var level: float = float(info.get("level", 0.0))
	var wet: bool = is_frame_wet(occupant_id)
	if wet:
		return "%s（当前水位 %.1f%%）" % [WET_HINT_TEXT, level]
	var comp_id: int = int(info.get("comp_id", -1))
	var matched: Dictionary = _frame_spatial_rules.get(occupant_id, {}) as Dictionary
	var sp_src: String = "art_space:%d:%s" % [comp_id, str(matched.get("id", ""))] if not matched.is_empty() else ""
	var sp_name: String = str(matched.get("name", "")) if sp_src != "" and _spatial_effects.has(sp_src) else ""
	var deck_idx: int = int(info.get("deck_index", -1))
	var res_name: String = str(get_deck_resonance_state(deck_idx).get("name", "")) if deck_idx >= 0 and _is_night_phase() else ""
	var parts: PackedStringArray = PackedStringArray(["当前水位 %.1f%% · 画作生效" % level])
	if sp_name != "":
		parts.append("展厅：%s" % sp_name)
	if res_name != "" and _is_night_phase():
		parts.append("联展：%s" % res_name)
	return " · ".join(parts)


## 白昼选画实时预览：模拟把 candidate_artwork_id 挂入 frame_occupant_id（替换其原画）后夜间将激活的适配与联展（不改任何运行态）。
func get_mount_preview(frame_occupant_id: int, candidate_artwork_id: StringName) -> Dictionary:
	if _registry == null or _spatial_rules == null or not _registry.has_card(candidate_artwork_id):
		return {"ok": false, "lines": PackedStringArray()}
	if _grid == null or _flood == null:
		return {"ok": false, "lines": PackedStringArray()}
	var occ: GridModel.Occupant = _grid.get_occupant(frame_occupant_id)
	if occ == null:
		return {"ok": false, "lines": PackedStringArray()}
	var comp_id: int = _flood.get_compartment_id_for_cell(occ.origin)
	var deck_index: int = _flood.get_cell_deck_index(occ.origin)
	if _bindings_dirty:
		_rebuild_bindings()
	var card: Dictionary = _registry.get_card(candidate_artwork_id)
	var category: String = str(card.get("category", ""))
	var group_base: String = str(_registry.get_group_base_id(candidate_artwork_id))
	if group_base == "":
		group_base = String(candidate_artwork_id)
	var env_rule: Dictionary = {}
	if comp_id >= 0 and deck_index >= 0:
		env_rule = _spatial_rules.match_environment_rule(category, deck_index, _get_comp_caps(comp_id))

	var lines: PackedStringArray = PackedStringArray()
	lines.append("挂入后展厅预览（夜间生效）：")
	if not env_rule.is_empty():
		var hint: String = SpatialRulesScript.capability_hint(env_rule)
		var mid: String = ("，%s，" % hint) if hint != "" else "，"
		lines.append("将激活展厅适配：%s（%s%s %s，夜间生效）" % [
			str(env_rule.get("name", "")),
			mid,
			SpatialRulesScript.stat_display_name(str(env_rule.get("stat_key", ""))),
			SpatialRulesScript.format_bonus_pct(float(env_rule.get("value", 0.0))),
		])
	else:
		lines.append("当前分舱无匹配展厅适配，夜间仅基础词条生效")

	var res_rule: Dictionary = {}
	var group_count: int = 0
	var cat_count: int = 0
	if deck_index >= 0:
		# 真正排除 frame_occupant_id 原有挂画后，再并入候选名作基础组，按基础组全层去重与类别集合计档。
		var groups_set: Dictionary = {}
		var cat_set: Dictionary = {}
		var bind_keys: Array = _frame_bindings.keys()
		bind_keys.sort()
		for key: Variant in bind_keys:
			var other_oid: int = int(key)
			if other_oid == frame_occupant_id or bool(_wet_frames.get(other_oid, false)):
				continue
			var other_b: Dictionary = _frame_bindings[key] as Dictionary
			if int(other_b.get("deck_index", -1)) != deck_index:
				continue
			var g_other: String = str(other_b.get("group_base_id", ""))
			if g_other == "" or groups_set.has(g_other):
				continue
			groups_set[g_other] = true
			cat_set[str(other_b.get("category", ""))] = true
		if group_base != "" and not groups_set.has(group_base):
			groups_set[group_base] = true
			cat_set[category] = true
		group_count = groups_set.size()
		cat_count = cat_set.size()
		if _spatial_rules != null:
			res_rule = _spatial_rules.pick_resonance_rule(group_count, cat_count)
	if not res_rule.is_empty():
		lines.append("同层联展：将激活 %s（%s %s，夜间生效）" % [
			str(res_rule.get("name", "")),
			SpatialRulesScript.stat_display_name(str(res_rule.get("stat_key", ""))),
			SpatialRulesScript.format_bonus_pct(float(res_rule.get("value", 0.0))),
		])
	else:
		lines.append("同层联展：暂不激活（需同层更多有效基础组，夜间生效）")

	return {
		"ok": true,
		"comp_id": comp_id,
		"deck_index": deck_index,
		"env_rule_id": str(env_rule.get("id", "")),
		"env_rule_name": str(env_rule.get("name", "")),
		"env_rule_value": float(env_rule.get("value", 0.0)),
		"resonance_rule_id": str(res_rule.get("id", "")),
		"resonance_rule_name": str(res_rule.get("name", "")),
		"group_count": group_count,
		"category_count": cat_count,
		"lines": lines,
	}


## 画框列表行内短标签：如 [灯影展厅 +5%] [双画联展]（无适配且无联展时返回空串）。
func get_mount_short_tag_text(frame_occupant_id: int, candidate_artwork_id: StringName) -> String:
	var prev: Dictionary = get_mount_preview(frame_occupant_id, candidate_artwork_id)
	if not bool(prev.get("ok", false)):
		return ""
	var tags: PackedStringArray = PackedStringArray()
	var env_name: String = str(prev.get("env_rule_name", ""))
	if env_name != "":
		tags.append("[%s %s]" % [env_name, SpatialRulesScript.format_bonus_pct(float(prev.get("env_rule_value", 0.0)))])
	var res_name: String = str(prev.get("resonance_rule_name", ""))
	if str(prev.get("resonance_rule_id", "")) != "" and res_name != "":
		tags.append("[%s]" % res_name)
	return " ".join(tags)


## 空框打开时的默认首画候选：首张未挂于任何画框且可挂载的已拥有名作。
func get_first_mountable_owned_id() -> StringName:
	if _registry == null:
		return &""
	for aid: StringName in get_owned_ids():
		if not _registry.is_enabled(aid):
			continue
		if get_artwork_holder(aid) != GridModel.NO_OCCUPANT:
			continue
		return aid
	return &""


# ———————————————————————— 建造/搬移/拆除展厅适配软预览（纯只读） ————————————————————————

func _sim_comp_caps(comp_id: int, excluded_occ_ids: Dictionary, added_caps: Dictionary) -> Dictionary:
	var caps: Array = SpatialRulesScript.all_rule_capabilities(_spatial_rules.get_environment_rules() if _spatial_rules != null else [])
	var present: Dictionary = {}
	for cap_var: Variant in caps:
		present[str(cap_var)] = false
	if comp_id < 0 or _grid == null or _flood == null:
		return present
	var catalog: Dictionary = {}
	var raw_cat: Variant = _flood.get("_catalog")
	if raw_cat is Dictionary:
		catalog = raw_cat as Dictionary
	var seen: Dictionary = {}
	for occ_var: Variant in _grid.get_all_occupants():
		var occ: GridModel.Occupant = occ_var as GridModel.Occupant
		if occ == null or seen.has(occ.id) or excluded_occ_ids.has(occ.id):
			continue
		if _flood.get_compartment_id_for_cell(occ.origin) != comp_id:
			continue
		seen[occ.id] = true
		var def: BlockDefinition = catalog.get(occ.block_type, _grid.block_rules.get(occ.block_type)) as BlockDefinition
		for cap: String in caps:
			if not bool(present.get(cap, false)) and SpatialRulesScript.occupant_has_capability(cap, occ, def):
				present[cap] = true
	for key_var: Variant in added_caps.keys():
		if bool(added_caps[key_var]):
			present[str(key_var)] = true
	return present


static func _gallery_stat_short_label(stat_key: String) -> String:
	match stat_key:
		"crew.move_speed":
			return "同舱移速"
		"crew.repair_speed":
			return "同舱抢修"
		"crew.bail_speed":
			return "同舱舀水"
	return SpatialRulesScript.stat_display_name(stat_key)


## 单分舱内已挂名作的展厅适配变化软提示（cause_is_removal 区分移出电源与放入电源文案）。
func get_facility_gallery_hint_for_comp(comp_id: int, added_caps: Dictionary, excluded_occ_ids: Dictionary, cause_is_removal: bool) -> String:
	if comp_id < 0 or _spatial_rules == null or _registry == null or _flood == null or _grid == null or not _is_spatial_active():
		return ""
	var cur_caps: Dictionary = _sim_comp_caps(comp_id, {}, {})
	var sim_caps: Dictionary = _sim_comp_caps(comp_id, excluded_occ_ids, added_caps)
	var lost_add: PackedStringArray = PackedStringArray()
	var lost_rem: PackedStringArray = PackedStringArray()
	var gains: PackedStringArray = PackedStringArray()
	var oids: Array = _mounts.keys()
	oids.sort()
	for key: Variant in oids:
		var oid: int = int(key)
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		if occ == null or _flood.get_compartment_id_for_cell(occ.origin) != comp_id:
			continue
		var deck_idx: int = _flood.get_cell_deck_index(occ.origin)
		if deck_idx < 0:
			continue
		var card: Dictionary = _registry.get_card(_mounts[oid] as StringName)
		var cat: String = str(card.get("category", ""))
		var r_before: Dictionary = _spatial_rules.match_environment_rule(cat, deck_idx, cur_caps)
		var r_after: Dictionary = _spatial_rules.match_environment_rule(cat, deck_idx, sim_caps)
		var name_b: String = str(r_before.get("name", "")) if not r_before.is_empty() else ""
		var name_a: String = str(r_after.get("name", "")) if not r_after.is_empty() else ""
		if name_b != "" and name_b != name_a:
			if cause_is_removal and not lost_rem.has(name_b):
				lost_rem.append(name_b)
			elif not cause_is_removal and not lost_add.has(name_b):
				lost_add.append(name_b)
		if name_a != "" and name_b != name_a:
			var line: String = "本舱将激活「%s」：%s %s" % [
				name_a,
				_gallery_stat_short_label(str(r_after.get("stat_key", ""))),
				SpatialRulesScript.format_bonus_pct(float(r_after.get("value", 0.0))),
			]
			if not gains.has(line):
				gains.append(line)
	var parts: PackedStringArray = PackedStringArray()
	if not lost_add.is_empty():
		parts.append("本舱挂有艺术名作，放入后将失去「%s」加成" % " / ".join(lost_add))
	if not lost_rem.is_empty():
		parts.append("移走后本舱将失去「%s」加成" % " / ".join(lost_rem))
	for gline: String in gains:
		parts.append(gline)
	return " · ".join(parts)


## 已挂画框搬入新分舱的正向/损失软提示。
func get_frame_move_gallery_hint(frame_occupant_id: int, dest_cell: Vector2i) -> String:
	if _spatial_rules == null or _registry == null or _flood == null or _grid == null or not _is_spatial_active():
		return ""
	var aid: StringName = get_mounted_artwork(frame_occupant_id)
	if aid == &"" or not _registry.has_card(aid):
		return ""
	var occ: GridModel.Occupant = _grid.get_occupant(frame_occupant_id)
	if occ == null or _flood.get_compartment_id_for_cell(dest_cell) < 0:
		return ""
	var cat: String = str(_registry.get_card(aid).get("category", ""))
	var old_comp: int = _flood.get_compartment_id_for_cell(occ.origin)
	var new_comp: int = _flood.get_compartment_id_for_cell(dest_cell)
	var old_deck: int = _flood.get_cell_deck_index(occ.origin)
	var new_deck: int = _flood.get_cell_deck_index(dest_cell)
	var r_before: Dictionary = _spatial_rules.match_environment_rule(cat, old_deck, _get_comp_caps(old_comp))
	var r_after: Dictionary = _spatial_rules.match_environment_rule(cat, new_deck, _get_comp_caps(new_comp))
	var name_b: String = str(r_before.get("name", "")) if not r_before.is_empty() else ""
	var name_a: String = str(r_after.get("name", "")) if not r_after.is_empty() else ""
	if name_a != "" and name_b != name_a:
		return "本舱将激活「%s」：%s %s" % [
			name_a,
			_gallery_stat_short_label(str(r_after.get("stat_key", ""))),
			SpatialRulesScript.format_bonus_pct(float(r_after.get("value", 0.0))),
		]
	if name_b != "" and name_a == "":
		return "搬走后本框将失去「%s」加成" % name_b
	return ""


## 阶段预钩子：由 m2_sandbox._on_pre_phase_changed 调用，保证黎明结算与次日预报/自动存档前完成锁定/清理。
func on_pre_phase_changed(new_phase: int, previous_phase: int) -> void:
	if _in_dispose:
		return
	if new_phase == GameCycle.Phase.SUMMARY and previous_phase == GameCycle.Phase.NIGHT:
		force_pre_dawn_night_sample()
		_lock_summary()
	elif new_phase == GameCycle.Phase.DAY:
		_reset_to_day_effects()


## 显式强制夜间末次采样（仅限 NIGHT->SUMMARY 预钩子在 _lock_summary 之前调用）：
## GameCycle 先赋 phase=SUMMARY 再广播，故此处绕过“当前阶段须仍为 NIGHT”的门禁，
## 按真实当前分舱水位严格执行 >=disable / <=recover 迟滞并立即提交基础词条差分，随后由 _lock_summary 锁定。
func force_pre_dawn_night_sample() -> void:
	if _in_dispose or _bridge == null or _flood == null or not _is_spatial_active() or _summary_locked:
		return
	if _bindings_dirty:
		_rebuild_bindings()
	_commit_with_specific_wet(_sample_hysteresis_wet_levels())


## 阶段切换处理：幂等；仅响应本实例 GameCycle 的真实阶段。
func on_phase_transition(new_phase: int, _previous_phase: int) -> void:
	if _in_dispose or _cycle == null:
		return
	if int(_cycle.phase) != new_phase:
		return
	match new_phase:
		GameCycle.Phase.NIGHT:
			_summary_locked = false
			_warning_latches.clear()
			_bindings_dirty = true
			_evaluate_and_commit(true)
		GameCycle.Phase.SUMMARY:
			_lock_summary()
		GameCycle.Phase.DAY:
			_reset_to_day_effects()


func _lock_summary() -> void:
	_summary_locked = true
	_warning_latches.clear()
	_bindings_dirty = true
	# SUMMARY 锁定夜间湿态：不重采样黎明排水后的水位，仅按既有湿态维持基础词条撤/复。
	_evaluate_and_commit(false, true)


func _reset_to_day_effects() -> void:
	_summary_locked = false
	_wet_frames.clear()
	_warning_latches.clear()
	_bindings_dirty = true
	_evaluate_and_commit(false)


# ———————————————————————— 核心步进与差分提交 ————————————————————————

func _is_spatial_active() -> bool:
	return _spatial_runtime_enabled and _spatial_rules != null and _spatial_rules.is_enabled()


func _is_night_phase() -> bool:
	return _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT


func _is_night_effective() -> bool:
	return _is_night_phase() and _is_spatial_active() and not _summary_locked and _flood != null


func _rebuild_bindings() -> void:
	_frame_bindings.clear()
	if _grid == null:
		_bindings_dirty = false
		return
	var keys: Array = _mounts.keys()
	keys.sort()
	for key: Variant in keys:
		var oid: int = int(key)
		var aid: StringName = _mounts[key] as StringName
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		if occ == null or not occ.has_trait("art_frame"):
			continue
		var comp_id: int = _flood.get_compartment_id_for_cell(occ.origin) if _flood != null else -1
		var deck_index: int = _flood.get_cell_deck_index(occ.origin) if _flood != null else -1
		var group_base: StringName = _registry.get_group_base_id(aid) if _registry != null else aid
		if group_base == &"":
			group_base = aid
		var card: Dictionary = _registry.get_card(aid) if _registry != null else {}
		_frame_bindings[oid] = {
			"occupant_id": oid,
			"comp_id": comp_id,
			"deck_index": deck_index,
			"group_base_id": String(group_base),
			"category": str(card.get("category", "")),
			"artwork_id": aid,
		}
	_wet_frames = _filtered_wet_to_mounts()
	_bindings_dirty = false


func _filtered_wet_to_mounts() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in _wet_frames.keys():
		if _mounts.has(int(key)):
			out[int(key)] = true
	return out


func _get_frame_level_and_room(occupant_id: int) -> Dictionary:
	if _flood == null or _grid == null:
		return {}
	var occ: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occ == null:
		return {}
	var comp_id: int = _flood.get_compartment_id_for_cell(occ.origin)
	var room: FloodSystem.Compartment = _flood.get_compartment_by_id(comp_id) if comp_id >= 0 else null
	return {
		"comp_id": comp_id,
		"deck_index": _flood.get_cell_deck_index(occ.origin),
		"level": room.level if room != null else 0.0,
		"room_ok": room != null,
	}


func _get_comp_caps(comp_id: int) -> Dictionary:
	if _comp_caps_cache.has(comp_id):
		return _comp_caps_cache[comp_id] as Dictionary
	var caps: Array = SpatialRulesScript.all_rule_capabilities(_spatial_rules.get_environment_rules()) if _spatial_rules != null else []
	var catalog: Dictionary = {}
	if _flood != null:
		var raw_cat: Variant = _flood.get("_catalog")
		if raw_cat is Dictionary:
			catalog = raw_cat as Dictionary
	var present: Dictionary = SpatialRulesScript.compartment_capabilities(_flood, _grid, comp_id, caps, catalog)
	_comp_caps_cache[comp_id] = present
	return present


func _compute_want_wet(sample_levels: bool) -> Dictionary:
	if not _is_spatial_active() or _cycle == null or _cycle.phase == GameCycle.Phase.DAY:
		return {}
	if _cycle.phase == GameCycle.Phase.SUMMARY or _summary_locked or not sample_levels or _flood == null:
		return _filtered_wet_to_mounts()
	return _sample_hysteresis_wet_levels()


func _sample_hysteresis_wet_levels() -> Dictionary:
	var next_wet: Dictionary = {}
	if _spatial_rules == null or _flood == null:
		return next_wet
	var dis_pct: float = _spatial_rules.disable_pct()
	var rec_pct: float = _spatial_rules.recover_pct()
	for key: Variant in _frame_bindings.keys():
		var oid: int = int(key)
		var binding: Dictionary = _frame_bindings[key] as Dictionary
		var comp_id: int = int(binding.get("comp_id", -1))
		if comp_id < 0:
			continue
		var room: FloodSystem.Compartment = _flood.get_compartment_by_id(comp_id)
		if room == null:
			continue
		var level: float = room.level
		var prev: bool = bool(_wet_frames.get(oid, false))
		var wet: bool = prev
		if not prev and level >= dis_pct:
			wet = true
		elif prev and level <= rec_pct:
			wet = false
		if wet:
			next_wet[oid] = true
	return next_wet


func _compute_representatives(wet_map: Dictionary) -> Array[Dictionary]:
	var oids: Array[int] = []
	for key: Variant in _frame_bindings.keys():
		var oid: int = int(key)
		var binding: Dictionary = _frame_bindings[key] as Dictionary
		if int(binding.get("comp_id", -1)) < 0 or int(binding.get("deck_index", -1)) < 0:
			continue
		if bool(wet_map.get(oid, false)):
			continue
		oids.append(oid)
	oids.sort()
	var used_groups: Dictionary = {}
	var out: Array[Dictionary] = []
	for oid: int in oids:
		var binding: Dictionary = (_frame_bindings[oid] as Dictionary).duplicate(true)
		var g: String = str(binding.get("group_base_id", ""))
		if g == "" or used_groups.has(g):
			continue
		used_groups[g] = true
		out.append(binding)
	return out


func _spatial_target_key(rule: Dictionary, comp_id: int, deck_index: int) -> StringName:
	var base_stat: String = str(rule.get("stat_key", ""))
	if str(rule.get("scope", "compartment")) == "deck":
		return FloodSystem.floor_stat_key(StringName(base_stat), deck_index)
	return StringName("%s:%d" % [base_stat, comp_id])


func _compute_want_spatial_and_res(want_wet: Dictionary) -> Dictionary:
	_frame_spatial_rules.clear()
	var want_spatial: Dictionary = {}
	var want_res: Dictionary = {}
	if not _is_spatial_active() or not _is_night_phase() or _summary_locked or _spatial_rules == null:
		return {"spatial": want_spatial, "resonance": want_res}
	var reps: Array[Dictionary] = _compute_representatives(want_wet)
	var deck_groups: Dictionary = {}
	var deck_cats: Dictionary = {}
	for rep: Dictionary in reps:
		var oid: int = int(rep.get("occupant_id", -1))
		var comp_id: int = int(rep.get("comp_id", -1))
		var deck_index: int = int(rep.get("deck_index", -1))
		var rule: Dictionary = _spatial_rules.match_environment_rule(str(rep.get("category", "")), deck_index, _get_comp_caps(comp_id))
		_frame_spatial_rules[oid] = rule
		if not rule.is_empty():
			var src: String = "art_space:%d:%s" % [comp_id, str(rule.get("id", ""))]
			var target_key: String = String(_spatial_target_key(rule, comp_id, deck_index))
			var val: float = float(rule.get("value", 0.0))
			want_spatial[src] = {
				"source_id": src,
				"stat_key": target_key,
				"value": val,
				"rule_id": str(rule.get("id", "")),
				"name": str(rule.get("name", "")),
				"comp_id": comp_id,
				"deck_index": deck_index,
			}
		var dkey: String = str(deck_index)
		if not deck_groups.has(dkey):
			deck_groups[dkey] = {}
			deck_cats[dkey] = {}
		(deck_groups[dkey] as Dictionary)[str(rep.get("group_base_id", ""))] = true
		(deck_cats[dkey] as Dictionary)[str(rep.get("category", ""))] = true
	for dkey_var: Variant in deck_groups.keys():
		var dkey: String = str(dkey_var)
		var deck_idx: int = int(dkey)
		var groups_n: int = (deck_groups[dkey] as Dictionary).size()
		var cats_n: int = (deck_cats[dkey] as Dictionary).size()
		var rrule: Dictionary = _spatial_rules.pick_resonance_rule(groups_n, cats_n)
		if rrule.is_empty():
			continue
		var src: String = "art_resonance:%d" % deck_idx
		var target_key: String = String(FloodSystem.floor_stat_key(StringName(str(rrule.get("stat_key", ""))), deck_idx))
		want_res[src] = {
			"source_id": src,
			"stat_key": target_key,
			"value": float(rrule.get("value", 0.0)),
			"rule_id": str(rrule.get("id", "")),
			"name": str(rrule.get("name", "")),
			"deck_index": deck_idx,
			"groups": groups_n,
			"categories": cats_n,
		}
	return {"spatial": want_spatial, "resonance": want_res}


func _evaluate_and_commit(force_base_reapply: bool = false, sample_levels: bool = true) -> void:
	if _bridge == null or _in_dispose or _syncing_effects:
		return
	if _bindings_dirty:
		_rebuild_bindings()
	_syncing_effects = true
	_commit_impl(force_base_reapply or _pump_cache_dirty, sample_levels)
	_pump_cache_dirty = false
	_syncing_effects = false


func _commit_impl(force_base: bool, sample_levels: bool) -> void:
	var next_wet: Dictionary = _compute_want_wet(sample_levels)
	var wanted: Dictionary = _compute_want_spatial_and_res(next_wet)
	var want_spatial: Dictionary = wanted["spatial"] as Dictionary
	var want_res: Dictionary = wanted["resonance"] as Dictionary

	var changed_derived: bool = _wet_map_differs(next_wet, _wet_frames)

	# 1) 先撤不再生效或参数变化的旧空间/共鸣来源（避免同舱多画切换时残留）。
	var old_spatial_keys: Array = _spatial_effects.keys()
	for key_var: Variant in old_spatial_keys:
		var k: String = str(key_var)
		if not want_spatial.has(k) or _effect_entry_changed(_spatial_effects[k] as Dictionary, want_spatial[k] as Dictionary):
			_bridge.clear_spatial_source(StringName(k))
			_spatial_effects.erase(k)
	var old_res_keys: Array = _resonance_effects.keys()
	for key_var: Variant in old_res_keys:
		var k: String = str(key_var)
		if not want_res.has(k) or _effect_entry_changed(_resonance_effects[k] as Dictionary, want_res[k] as Dictionary):
			_bridge.clear_spatial_source(StringName(k))
			_resonance_effects.erase(k)

	# 2) 计算基础词条目标集并撤销失效（湿画/卸画）基础来源。
	var want_base: Dictionary = {}
	var oids: Array = _frame_bindings.keys()
	oids.sort()
	for key: Variant in oids:
		var oid: int = int(key)
		if bool(next_wet.get(oid, false)):
			continue
		var aid: StringName = _mounts.get(oid, &"")
		if aid == &"" or _registry == null or not _registry.has_card(aid) or not _owned.has(aid):
			continue
		if not is_art_frame(oid):
			continue
		want_base[oid] = aid
	var applied_keys: Array = _applied_base_oids.keys()
	applied_keys.sort()
	for key: Variant in applied_keys:
		var oid: int = int(key)
		if not want_base.has(oid):
			_clear_base_for(oid)
			changed_derived = true

	# 3) 应用新空间/共鸣与基础差分。
	for src_var: Variant in want_spatial.keys():
		var src: String = str(src_var)
		if not _spatial_effects.has(src):
			var entry: Dictionary = want_spatial[src] as Dictionary
			_bridge.apply_spatial_modifier(StringName(src), StringName(str(entry["stat_key"])), ModifierStack.Op.MULT, float(entry["value"]))
			_spatial_effects[src] = entry.duplicate(true)
	for src_var: Variant in want_res.keys():
		var src: String = str(src_var)
		if not _resonance_effects.has(src):
			var entry: Dictionary = want_res[src] as Dictionary
			_bridge.apply_spatial_modifier(StringName(src), StringName(str(entry["stat_key"])), ModifierStack.Op.MULT, float(entry["value"]))
			_resonance_effects[src] = entry.duplicate(true)

	for key: Variant in oids:
		var oid: int = int(key)
		if not want_base.has(oid):
			continue
		var aid: StringName = want_base[oid] as StringName
		if force_base or not _applied_base_oids.has(oid) or _applied_base_card.get(oid, &"") != aid or _bridge == null or not _bridge.has_frame(oid):
			var card: Dictionary = _registry.get_card(aid)
			_bridge.apply_frame(oid, card.get("modifiers", []) as Array)
			_applied_base_oids[oid] = true
			_applied_base_card[oid] = aid

	_wet_frames = next_wet
	var old_curation_sig: String = _curation_signature(_curation_snapshot)
	_curation_snapshot = _build_curation_snapshot_data()
	if _curation_signature(_curation_snapshot) != old_curation_sig:
		changed_derived = true
	var vis_sig: String = _compute_visual_signature()
	if vis_sig != _last_visual_sig:
		_last_visual_sig = vis_sig
		changed_derived = true
	if changed_derived:
		spatial_state_changed.emit()


static func _effect_entry_changed(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("stat_key", "")) != str(b.get("stat_key", "")) or not is_equal_approx(float(a.get("value", 0.0)), float(b.get("value", 0.0)))


static func _wet_map_differs(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return true
	for key: Variant in a.keys():
		if not b.has(key) or bool(a[key]) != bool(b[key]):
			return true
	return false


func _compute_visual_signature() -> String:
	if _cycle != null and _cycle.phase == GameCycle.Phase.DAY:
		return "DAY"
	var parts: PackedStringArray = PackedStringArray()
	var oids: Array = _frame_bindings.keys()
	oids.sort()
	for key: Variant in oids:
		var oid: int = int(key)
		var code: int = 0
		if is_frame_wet(oid):
			code = 2
		elif is_frame_warning(oid):
			code = 1
		parts.append("%d:%d" % [oid, code])
	return ",".join(parts)


func _on_flood_step_completed(force_sample: bool = false) -> void:
	if _syncing_effects or _in_dispose:
		return
	if not _is_night_effective():
		return
	if _bindings_dirty:
		_rebuild_bindings()
	if _frame_bindings.is_empty():
		return

	# 普通水务步进仅查缓存的画框引用，不做整船扫描或重建。
	var next_wet: Dictionary = _compute_want_wet(true)
	var alert_events: Array[Dictionary] = []
	var comp_mounted: Dictionary = {}
	for key: Variant in _frame_bindings.keys():
		var binding: Dictionary = _frame_bindings[key] as Dictionary
		var comp_id: int = int(binding.get("comp_id", -1))
		if comp_id < 0:
			continue
		comp_mounted[comp_id] = true
	var comp_levels: Dictionary = {}
	for comp_key: Variant in comp_mounted.keys():
		var comp_id: int = int(comp_key)
		var room: FloodSystem.Compartment = _flood.get_compartment_by_id(comp_id) if _flood != null else null
		if room == null:
			continue
		var level: float = room.level
		comp_levels[comp_id] = level
		if level <= _spatial_rules.recover_pct():
			_warning_latches[comp_id] = false

	var comp_prev_wet_count: Dictionary = {}
	for key: Variant in _frame_bindings.keys():
		var oid: int = int(key)
		if bool(_wet_frames.get(oid, false)):
			var cid: int = int((_frame_bindings[key] as Dictionary).get("comp_id", -1))
			comp_prev_wet_count[cid] = int(comp_prev_wet_count.get(cid, 0)) + 1
	var comp_next_wet_count: Dictionary = {}
	for key: Variant in next_wet.keys():
		var cid: int = int((_frame_bindings[key] as Dictionary).get("comp_id", -1))
		comp_next_wet_count[cid] = int(comp_next_wet_count.get(cid, 0)) + 1

	for comp_key: Variant in comp_mounted.keys():
		var comp_id: int = int(comp_key)
		if not comp_levels.has(comp_id):
			continue
		var level: float = float(comp_levels[comp_id])
		var prev_wet_n: int = int(comp_prev_wet_count.get(comp_id, 0))
		var next_wet_n: int = int(comp_next_wet_count.get(comp_id, 0))
		if level >= _spatial_rules.disable_pct() and next_wet_n > prev_wet_n:
			_warning_latches[comp_id] = true
			alert_events.append({"comp_id": comp_id, "level": level, "kind": &"wet"})
		elif level >= _spatial_rules.warning_pct() and level < _spatial_rules.disable_pct() and not bool(_warning_latches.get(comp_id, false)):
			_warning_latches[comp_id] = true
			alert_events.append({"comp_id": comp_id, "level": level, "kind": &"warning"})

	if _wet_map_differs(next_wet, _wet_frames):
		_commit_with_specific_wet(next_wet)
	elif force_sample:
		_evaluate_and_commit(false, true)
	else:
		var vis_sig: String = _compute_visual_signature()
		if vis_sig != _last_visual_sig:
			_last_visual_sig = vis_sig
			spatial_state_changed.emit()

	for alert: Dictionary in alert_events:
		gallery_alert.emit(int(alert["comp_id"]), float(alert["level"]), alert["kind"] as StringName)


func _commit_with_specific_wet(target_wet: Dictionary) -> void:
	if _bridge == null or _syncing_effects:
		return
	_syncing_effects = true
	var wanted: Dictionary = _compute_want_spatial_and_res(target_wet)
	var want_spatial: Dictionary = wanted["spatial"] as Dictionary
	var want_res: Dictionary = wanted["resonance"] as Dictionary

	for key_var: Variant in _spatial_effects.keys():
		var k: String = str(key_var)
		if not want_spatial.has(k) or _effect_entry_changed(_spatial_effects[k] as Dictionary, want_spatial[k] as Dictionary):
			_bridge.clear_spatial_source(StringName(k))
			_spatial_effects.erase(k)
	for key_var: Variant in _resonance_effects.keys():
		var k: String = str(key_var)
		if not want_res.has(k) or _effect_entry_changed(_resonance_effects[k] as Dictionary, want_res[k] as Dictionary):
			_bridge.clear_spatial_source(StringName(k))
			_resonance_effects.erase(k)

	var want_base: Dictionary = {}
	var oids: Array = _frame_bindings.keys()
	oids.sort()
	for key: Variant in oids:
		var oid: int = int(key)
		if bool(target_wet.get(oid, false)):
			continue
		var aid: StringName = _mounts.get(oid, &"")
		if aid == &"" or _registry == null or not _registry.has_card(aid) or not _owned.has(aid) or not is_art_frame(oid):
			continue
		want_base[oid] = aid
	for key_var: Variant in _applied_base_oids.keys():
		var oid: int = int(key_var)
		if not want_base.has(oid):
			_clear_base_for(oid)

	for src_var: Variant in want_spatial.keys():
		var src: String = str(src_var)
		if not _spatial_effects.has(src):
			var entry: Dictionary = want_spatial[src] as Dictionary
			_bridge.apply_spatial_modifier(StringName(src), StringName(str(entry["stat_key"])), ModifierStack.Op.MULT, float(entry["value"]))
			_spatial_effects[src] = entry.duplicate(true)
	for src_var: Variant in want_res.keys():
		var src: String = str(src_var)
		if not _resonance_effects.has(src):
			var entry: Dictionary = want_res[src] as Dictionary
			_bridge.apply_spatial_modifier(StringName(src), StringName(str(entry["stat_key"])), ModifierStack.Op.MULT, float(entry["value"]))
			_resonance_effects[src] = entry.duplicate(true)
	for key: Variant in oids:
		var oid: int = int(key)
		if not want_base.has(oid):
			continue
		var aid: StringName = want_base[oid] as StringName
		if not _applied_base_oids.has(oid) or _applied_base_card.get(oid, &"") != aid or not _bridge.has_frame(oid):
			var card: Dictionary = _registry.get_card(aid)
			_bridge.apply_frame(oid, card.get("modifiers", []) as Array)
			_applied_base_oids[oid] = true
			_applied_base_card[oid] = aid

	_wet_frames = target_wet.duplicate()
	_curation_snapshot = _build_curation_snapshot_data()
	_last_visual_sig = _compute_visual_signature()
	_syncing_effects = false
	spatial_state_changed.emit()


func _clear_base_for(occupant_id: int) -> void:
	if _bridge != null:
		_bridge.clear_frame(occupant_id)
	_applied_base_oids.erase(occupant_id)
	_applied_base_card.erase(occupant_id)


func _clear_tracked_base() -> void:
	var keys: Array = _applied_base_oids.keys()
	keys.sort()
	for key: Variant in keys:
		_clear_base_for(int(key))
	_applied_base_oids.clear()
	_applied_base_card.clear()


func _clear_tracked_spatial_and_resonance() -> void:
	if _bridge != null:
		for key_var: Variant in _spatial_effects.keys():
			_bridge.clear_spatial_source(StringName(str(key_var)))
		for key_var: Variant in _resonance_effects.keys():
			_bridge.clear_spatial_source(StringName(str(key_var)))
		_bridge.clear_all_spatial()
	_spatial_effects.clear()
	_resonance_effects.clear()


func _clear_tracked_applied_effects() -> void:
	_clear_tracked_spatial_and_resonance()
	_clear_tracked_base()


func export_state() -> Dictionary:
	var owned_out: Array[String] = []
	for id: StringName in get_owned_ids():
		owned_out.append(String(id))
	var mounts_out: Dictionary = {}
	var keys: Array = _mounts.keys()
	keys.sort()
	for key: Variant in keys:
		var oid: int = int(key)
		var aid: StringName = _mounts[key] as StringName
		if _grid == null:
			continue
		var occ: GridModel.Occupant = _grid.get_occupant(oid)
		if occ == null or not occ.has_trait("art_frame"):
			continue
		if not _owned.has(aid) or _registry == null or not _registry.has_card(aid):
			continue
		mounts_out[str(oid)] = String(aid)
	return {
		"version": STATE_VERSION,
		"owned_ids": owned_out,
		"miss_streak": _miss_streak,
		"salvage_serial": _salvage_serial,
		"mounts": mounts_out,
	}


func import_state(data: Dictionary, run_seed: int) -> void:
	_run_seed = run_seed
	_clear_tracked_applied_effects()
	if _bridge != null:
		_bridge.clear_all()
	_clear_derived_caches()
	_mounts.clear()
	_detached_mounts.clear()
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	if data.is_empty():
		_bindings_dirty = true
		_evaluate_and_commit(true)
		inventory_changed.emit()
		mounts_changed.emit()
		spatial_state_changed.emit()
		return
	var raw_owned: Variant = data.get("owned_ids", [])
	if raw_owned is Array:
		for value: Variant in raw_owned as Array:
			if typeof(value) != TYPE_STRING and typeof(value) != TYPE_STRING_NAME:
				continue
			var raw_text: String = str(value).strip_edges()
			if raw_text == "":
				continue
			var sid: StringName = StringName(raw_text)
			if _registry != null and not _registry.has_card(sid):
				continue
			_owned[sid] = true
	_miss_streak = maxi(_read_safe_int(data.get("miss_streak", 0)), 0)
	_salvage_serial = maxi(_read_safe_int(data.get("salvage_serial", 0)), 0)
	var raw_mounts: Variant = data.get("mounts", {})
	if raw_mounts is Dictionary:
		var candidates: Array[Dictionary] = []
		for raw_key: Variant in (raw_mounts as Dictionary).keys():
			var key_text: String = str(raw_key).strip_edges()
			if not key_text.is_valid_int():
				continue
			var oid: int = int(key_text)
			if oid <= 0 or not is_art_frame(oid):
				continue
			var value: Variant = (raw_mounts as Dictionary)[raw_key]
			if typeof(value) != TYPE_STRING and typeof(value) != TYPE_STRING_NAME:
				continue
			var aid: StringName = StringName(str(value).strip_edges())
			if aid == &"":
				continue
			if _registry == null or not _registry.has_card(aid) or not _registry.is_enabled(aid):
				continue
			if not _owned.has(aid):
				continue
			candidates.append({"occupant_id": oid, "artwork_id": aid})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var oa: int = int(a["occupant_id"])
			var ob: int = int(b["occupant_id"])
			if oa != ob:
				return oa < ob
			return String(a["artwork_id"]) < String(b["artwork_id"]))
		var used_occupants: Dictionary = {}
		var used_artworks: Dictionary = {}
		for entry: Dictionary in candidates:
			var oid: int = int(entry["occupant_id"])
			var aid: StringName = entry["artwork_id"] as StringName
			if used_occupants.has(oid) or used_artworks.has(aid):
				continue
			used_occupants[oid] = true
			used_artworks[aid] = true
			_mounts[oid] = aid
	_cold_start_wet_from_levels()
	_bindings_dirty = true
	_pump_cache_dirty = true
	_evaluate_and_commit(true, false)
	inventory_changed.emit()
	mounts_changed.emit()


func _cold_start_wet_from_levels() -> void:
	_wet_frames.clear()
	_summary_locked = false
	if _cycle == null or _cycle.phase == GameCycle.Phase.DAY or not _is_spatial_active() or _flood == null:
		return
	_rebuild_bindings()
	for key: Variant in _frame_bindings.keys():
		var oid: int = int(key)
		var binding: Dictionary = _frame_bindings[key] as Dictionary
		var comp_id: int = int(binding.get("comp_id", -1))
		if comp_id < 0:
			continue
		var room: FloodSystem.Compartment = _flood.get_compartment_by_id(comp_id)
		if room != null and room.level >= _spatial_rules.disable_pct():
			_wet_frames[oid] = true
	if _cycle.phase == GameCycle.Phase.SUMMARY:
		_summary_locked = true


func dispose() -> void:
	_in_dispose = true
	_disconnect_runtime_signals()
	_clear_tracked_applied_effects()
	if _bridge != null:
		_bridge.clear_all()
	_mounts.clear()
	_detached_mounts.clear()
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	_clear_derived_caches()
	if _bridge != null:
		_bridge.dispose()
	_bridge = null
	_flood = null
	_registry = null
	_gallery = null
	_grid = null
	_cycle = null
	_spatial_rules = null


func _result(ok: bool, reason: StringName, holder_id: int) -> Dictionary:
	return {"ok": ok, "reason": reason, "holder_id": holder_id}


static func _read_safe_int(value: Variant) -> int:
	if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
		var f: float = float(value)
		if is_finite(f):
			return int(f)
	return 0
