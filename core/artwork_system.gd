class_name ArtworkSystem
extends RefCounted
## 收藏画作局内系统：打捞掉落（15% + 连败 4 次保底）、唯一挂载、拆框暂留与撤销恢复、存读档。
## 不硬编码任何画作或家具 ID；装饰框一律按 occupant 词条 art_frame 识别。

signal acquired(artwork_id: StringName, first_global: bool)
signal mounts_changed
signal inventory_changed

const STATE_VERSION: int = 1
const BASE_DROP_CHANCE_PERCENT: int = 15
const PITY_MISS_LIMIT: int = 4

var _registry: ArtworkCardRegistry = null
var _gallery: ArtGalleryStore = null
var _grid: GridModel = null
var _cycle: GameCycle = null
var _bridge: ArtworkModifierBridge = null
var _run_seed: int = 0
var _owned: Dictionary = {}
var _miss_streak: int = 0
var _salvage_serial: int = 0
var _mounts: Dictionary = {}
var _detached_mounts: Dictionary = {}


func setup(
	registry: ArtworkCardRegistry,
	gallery: ArtGalleryStore,
	grid: GridModel,
	cycle: GameCycle,
	bridge: ArtworkModifierBridge,
	run_seed: int
) -> void:
	_registry = registry
	_gallery = gallery
	_grid = grid
	_cycle = cycle
	_bridge = bridge
	_run_seed = run_seed
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	_mounts.clear()
	_detached_mounts.clear()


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
		first_global = _gallery.unlock(String(artwork_id))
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
	# 打捞候选池：仅基础名作（非差分）且本局同组（本体与全部差分）均未拥有。
	for card_var: Variant in _registry.get_base_cards():
		var cid: StringName = card_var as StringName
		if not _registry.is_enabled(cid):
			continue
		if _is_group_owned(cid):
			continue
		result.append(cid)
	return result


## 本局是否已拥有该组任一成员（本体或任一差分）：单局严禁同时捞出本体与差分。
func _is_group_owned(base_id: StringName) -> bool:
	if _owned.has(base_id):
		return true
	for variant_var: Variant in _registry.get_variants_of(base_id):
		if _owned.has(variant_var as StringName):
			return true
	return false


## 命中基础卡后掷骰隐藏彩蛋差分：按 variant_chance 累计区间判定替换（独立语义域 RNG，严禁裸调 randf()）。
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


## 当前已挂载名作数量（实时读取挂载表，供 HUD 账本等只读展示）。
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
	# 校验全部通过后才卸载旧画，失败分支绝不摘除原画 Buff。
	if current != &"":
		if _bridge != null:
			_bridge.clear_frame(occupant_id)
		_mounts.erase(occupant_id)
	_detached_mounts.erase(occupant_id)
	var card: Dictionary = _registry.get_card(aid)
	_mounts[occupant_id] = aid
	if _bridge != null:
		_bridge.apply_frame(occupant_id, card.get("modifiers", []) as Array)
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
	if _bridge != null:
		_bridge.clear_frame(occupant_id)
	_mounts.erase(occupant_id)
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
		if _bridge != null:
			_bridge.clear_frame(oid)
		_mounts.erase(oid)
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
			# 新建家具复用了旧 occupant_id：不得自动继承拆除前的暂留画作。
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
		var card: Dictionary = _registry.get_card(aid)
		_mounts[oid] = aid
		_detached_mounts.erase(oid)
		changed = true
		if _bridge != null:
			_bridge.clear_frame(oid)
			_bridge.apply_frame(oid, card.get("modifiers", []) as Array)
	if changed:
		mounts_changed.emit()


func rebuild_modifiers() -> void:
	if _bridge == null:
		return
	_bridge.clear_all()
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
		var card: Dictionary = _registry.get_card(aid)
		_bridge.apply_frame(oid, card.get("modifiers", []) as Array)


func on_topology_changed() -> void:
	rebuild_modifiers()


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
	if _bridge != null:
		_bridge.clear_all()
	_mounts.clear()
	_detached_mounts.clear()
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	if data.is_empty():
		inventory_changed.emit()
		mounts_changed.emit()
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
	rebuild_modifiers()
	inventory_changed.emit()
	mounts_changed.emit()


func dispose() -> void:
	if _bridge != null:
		_bridge.clear_all()
	_mounts.clear()
	_detached_mounts.clear()
	_owned.clear()
	_miss_streak = 0
	_salvage_serial = 0
	if _bridge != null:
		_bridge.dispose()
	_bridge = null
	_registry = null
	_gallery = null
	_grid = null
	_cycle = null


func _result(ok: bool, reason: StringName, holder_id: int) -> Dictionary:
	return {"ok": ok, "reason": reason, "holder_id": holder_id}


static func _read_safe_int(value: Variant) -> int:
	if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
		var f: float = float(value)
		if is_finite(f):
			return int(f)
	return 0