class_name ShipPhysics
extends RefCounted

const PATH := "res://data/ship_physics_config.json"
const DRAFT := &"ship.draft"
const WAVE := &"ship.wave"

var config: Dictionary
var width := 0
var height := 0
var excess := 0
var wave := 1.0
var total_weight := 0.0
var total_buoyancy := 0.0
var load_ratio := 0.0
var dry_draft_ratio := 0.0
var flood_fraction := 0.0
var depth := 1
var tier: Dictionary
## 随船体实际总高度动态计算并封顶的最大垂直下沉像素（世界像素）。
var hull_height_px := 0.0
var max_sink_px := 0.0
var outer_edge_compartments: Array[int] = []
var bottom: Array[int] = []
## 卡带化结构承重（软约束）：按楼层索引记录的 required / provided 与欠支楼层。
var support_required: Dictionary = {}
var support_provided: Dictionary = {}
var support_shortfall_floors: Array[int] = []
var _applied_support_leak_sources: Array[String] = []
## 每层已建成卡带的 structural_support 总值（供预测与自检）。
var support_by_floor: Dictionary = {}
var _dry_weight := 0.0
## 难度「吃水沉没压力」相对倍率。1.0 时与旧基线逐位一致；只放大/压低淹水吃水占比，
## 不改 draft_sink 的动态下沉像素封顶。
var sink_pressure_mult := 1.0
## 天气独立压舱乘数（鬼火灵潮等）：与难度乘数相乘，默认为 1.0，离夜/读档归位。
var _weather_sink_pressure_mult := 1.0
var _grid_ref: GridModel = null
var _left_edge_col: int = 0
var _right_edge_col: int = -1
var _comp_outer_sides: Dictionary = {}
var _outer_edge_cells: Dictionary = {}
## 1 起始楼层号 -> 该层干重 M_f（含甲板列重 2*n_f 与设施分摊重，跨层浮点均摊）。
var floor_masses: Dictionary = {}
var dry_overload_extra := 0.0
var high_load_draft_extra := 0.0
## 高空载荷力矩 J 与归一化高空指标 H。
var high_load_moment := 0.0
var high_load_ratio := 0.0
## 平均重心高度 Z 与稳性状态标签。
var center_of_gravity_z := 0.0
var stability_label := "重心平稳"
## 未经难度沉没压力修正的真实全船积水占比（体积/总格容，与倾覆口径一致）。
var real_water_fraction := 0.0


# 将可建列换成含两侧舷窗的网格。M1/M2 独立旧场景仍可按原布局装配。
static func configure(world: Dictionary, rules: Dictionary = {}) -> void:
	if rules.is_empty():
		rules = ConfigLoader.load_dict(PATH)
	world.ship_physics = rules
	world.grid.width = int(rules.canvas.max_width) + 2 * int(world.boundary.reserve_edge_columns)
	world.decks.max_decks = int(rules.canvas.max_height)
	world.grid.top_extent = 0 # DeckOps 根据最高层楼板行推导负行范围。


func _init(rules: Dictionary) -> void:
	config = rules


func surcharge(columns: Array[int], column: int) -> int:
	if columns.is_empty() or (column >= columns.front() and column <= columns.back()):
		return 0
	var span := maxi(columns.back(), column) - mini(columns.front(), column) + 1
	var stress: Dictionary = config.span_stress
	var e := maxi(0, span - int(stress.safe_span_width))
	var raw_sd: Variant = config.get("span_discount", {})
	var sd: Dictionary = raw_sd if raw_sd is Dictionary else {}
	var steps := maxi(0, int(sd.get("full_surcharge_steps", 2)))
	var per_extra := int(stress.extra_scrap_per_cell)
	var later_extra := maxi(0, int(sd.get("later_extra_scrap_per_cell", 1)))
	return mini(e, steps) * per_extra + maxi(0, e - steps) * later_extra


# 船体结构改变时重新归类。贯通中庭按一个水密舱处理。
func rebuild(grid: GridModel, ops: M2DeckOps, rooms: Array, stack: ModifierStack, catalog: Dictionary = {}) -> void:
	var draft: Dictionary = config.buoyancy_draft
	var stress: Dictionary = config.span_stress
	var left := grid.width
	var right := -1
	height = 0
	_dry_weight = 0.0
	for deck in ops.get_decks():
		var columns := ops.get_built_columns(deck.index)
		if columns.is_empty():
			continue
		left = mini(left, columns.front())
		right = maxi(right, columns.back())
		height = maxi(height, deck.index + 1)
		_dry_weight += columns.size() * float(draft.deck_column_weight)
	var flotation := 0.0
	var relief := 0.0
	floor_masses.clear()
	for deck in ops.get_decks():
		var cols: Array[int] = ops.get_built_columns(deck.index)
		if not cols.is_empty():
			floor_masses[deck.index + 1] = float(cols.size()) * float(draft.deck_column_weight)
	for block in grid.get_all_occupants():
		var card: BlockDefinition = catalog.get(block.block_type)
		var weight := get_block_weight(card, block.block_type)
		if card != null:
			flotation += card.buoyancy_bonus
			relief += card.span_stress_reduction
		_dry_weight += weight
		var shares := get_occupant_floor_shares(block.origin, block.size, block.row_step, card, weight, ops, block.cell_offsets)
		for f_key: Variant in shares.keys():
			var f_num := int(f_key)
			floor_masses[f_num] = float(floor_masses.get(f_num, 0.0)) + float(shares[f_key])
	total_buoyancy = ops.get_built_columns(0).size() * float(draft.base_buoyancy_per_hull_cell) + flotation
	width = maxi(right - left + 1, 0)
	_rebuild_draft_sink(grid)
	excess = maxi(width - int(stress.safe_span_width), 0)
	wave = 1.0
	if excess > 0:
		wave = minf(stress.max_outer_wave_mult, stress.first_outer_wave_mult + (excess - 1) * stress.wave_step)
	# 仅抵消超宽附加压力，不改变基础进水。按原 WAVE 来源登记到各外缘舱。
	wave = maxf(1.0, wave - relief)
	outer_edge_compartments.clear()
	bottom.clear()
	_grid_ref = grid
	_left_edge_col = left
	_right_edge_col = right
	_comp_outer_sides.clear()
	_outer_edge_cells.clear()
	var floor_row := ops.get_decks()[0].floor_row
	for room in rooms:
		var sides: Array[String] = []
		if room.column_spans.has(left):
			sides.append("left")
		if room.column_spans.has(right):
			sides.append("right")
		if not sides.is_empty():
			outer_edge_compartments.append(room.id)
			_comp_outer_sides[room.id] = sides
			for edge_cell: Vector2i in room.cells:
				_outer_edge_cells[edge_cell] = true
		for span: Vector2i in room.column_spans.values():
			if span.y == floor_row:
				bottom.append(room.id)
				break
	tier = {}
	_rebuild_structural_support(grid, ops, catalog)
	_refresh_dry_stability()
	update_water(rooms, stack)


func get_block_weight(card: BlockDefinition, block_type: StringName) -> float:
	var draft: Dictionary = config.buoyancy_draft
	var weight := float(draft.block_weights.get(String(block_type), draft.default_block_weight))
	if card != null and card.weight >= 0.0:
		weight = card.weight
	return weight


func get_dry_weight() -> float:
	return _dry_weight


func get_reserve_buoyancy() -> float:
	return total_buoyancy


func get_buoyancy_margin() -> float:
	return total_buoyancy - _dry_weight


func get_floor_masses() -> Dictionary:
	return floor_masses.duplicate(true)


func get_center_of_gravity() -> float:
	return center_of_gravity_z


func get_high_load_moment() -> float:
	return high_load_moment


func get_high_load_ratio() -> float:
	return high_load_ratio


func get_stability_label() -> String:
	return stability_label


func get_stability_advice() -> String:
	if stability_label == "重心平稳":
		return "高层载荷处于安全力矩内，继续保持重物靠下放"
	return "建议下放重机/重型设施到一/二层、加宽底层或安装浮筒，可降低重心与干吃水"


func _vertical_stability_config() -> Dictionary:
	var raw: Variant = config.get("vertical_stability", {})
	return raw if raw is Dictionary else {}


func _dry_overload_config() -> Dictionary:
	var raw: Variant = config.get("dry_overload", {})
	return raw if raw is Dictionary else {}


func _nearest_deck(ops: M2DeckOps, row: int) -> M2DeckOps.DeckInfo:
	if ops == null:
		return null
	var best: M2DeckOps.DeckInfo = null
	var best_dist := 1 << 30
	for d: M2DeckOps.DeckInfo in ops.get_decks():
		var dist := absi(d.floor_row - row)
		if dist < best_dist or (dist == best_dist and best != null and d.index > best.index):
			best = d
			best_dist = dist
	return best


func _resolve_floor_number(ops: M2DeckOps, row: int) -> int:
	if ops == null:
		return 1
	var deck: M2DeckOps.DeckInfo = ops.get_deck_at_row(row)
	if deck != null:
		return deck.index + 1
	var nearest := _nearest_deck(ops, row)
	return (nearest.index + 1) if nearest != null else 1


## 计算单个实例设施在各 1 起始楼层的重量分摊份额（跨层浮点均摊，末层补残差保证份额总和严格等于 weight）。
func get_occupant_floor_shares(occ_origin: Vector2i, occ_size: Vector2i, row_step: int, card: BlockDefinition, weight: float, ops: M2DeckOps, instance_mask: Variant = null) -> Dictionary:
	var result: Dictionary = {}
	var mask: Array[Vector2i] = []
	if instance_mask is Array:
		mask.assign(instance_mask)
	elif card != null:
		mask.assign(card.cell_offsets)
	if not mask.is_empty():
		var per_cell := weight / float(mask.size())
		var assigned := 0.0
		var cells := CellFootprint.cells(occ_origin, occ_size, row_step, mask)
		for index: int in cells.size():
			var cell := cells[index]
			var share := weight - assigned if index == cells.size() - 1 else per_cell
			var floor_number := _resolve_floor_number(ops, cell.y)
			result[floor_number] = float(result.get(floor_number, 0.0)) + share
			assigned += share
		return result
	var is_cross := row_step < 0 or (card != null and card.span_decks)
	if is_cross and ops != null:
		var floors: Array[int] = []
		var step := row_step if row_step != 0 else -1
		for dy in range(maxi(1, occ_size.y)):
			var fn := _resolve_floor_number(ops, occ_origin.y + dy * step)
			if not floors.has(fn):
				floors.append(fn)
		floors.sort()
		if floors.size() >= 2:
			var share := weight / float(floors.size())
			var acc := 0.0
			for i in range(floors.size() - 1):
				result[floors[i]] = share
				acc += share
			result[floors[floors.size() - 1]] = weight - acc
			return result
	var single_floor := _resolve_floor_number(ops, occ_origin.y)
	if ops != null:
		var is_roof := ops.is_roof_cell(occ_origin)
		var roof_only := card != null and card.placement_zone.has("roof") and not card.placement_zone.has("indoor")
		if is_roof or roof_only:
			var support: M2DeckOps.DeckInfo = ops.get_top_built_deck(occ_origin.x)
			if support == null:
				for d: M2DeckOps.DeckInfo in ops.get_decks():
					if d.floor_row > occ_origin.y and (support == null or d.floor_row < support.floor_row):
						support = d
			if support != null:
				single_floor = support.index + 2
			else:
				single_floor += 1
	result[single_floor] = weight
	return result


## 纯函数稳性指标计算：供正式 rebuild 与建造/搬移/拆除预览共用同一公式真源。
func compute_dry_metrics(p_floor_masses: Dictionary, dry_weight: float, reserve_buoyancy: float, flood_frac_for_tier: float = -1.0) -> Dictionary:
	var draft: Dictionary = config.buoyancy_draft
	var vs := _vertical_stability_config()
	var od := _dry_overload_config()
	var free_floor := float(vs.get("free_floor_count", 2))
	var free_high := float(vs.get("free_high_load_ratio", 0.75))
	var warn_high := float(vs.get("warning_high", 1.25))
	var warn_severe := float(vs.get("warning_severe", 2.0))
	var j_val := 0.0
	var z_num := 0.0
	for f_key: Variant in p_floor_masses.keys():
		var fv := float(int(f_key))
		var mv := float(p_floor_masses[f_key])
		j_val += mv * maxf(0.0, fv - free_floor)
		z_num += fv * mv
	var denom_b := maxf(1.0, reserve_buoyancy)
	var h_val := j_val / denom_b
	var z_val := z_num / maxf(1.0, dry_weight)
	var label := "重心平稳"
	if h_val > warn_severe:
		label = "高层过重"
	elif h_val > warn_high:
		label = "头重脚轻"
	elif h_val > free_high:
		label = "重心偏高"
	var q := dry_weight / denom_b
	var r_base := lerpf(float(draft.dry_ratio_min), float(draft.dry_ratio_limit), q / (1.0 + q))
	var free_load := float(od.get("free_load_ratio", 1.0))
	var dw := float(od.get("overload_draft_per_ratio", 0.10)) * maxf(0.0, q - free_load)
	var dh := float(vs.get("high_load_draft_per_ratio", 0.12)) * maxf(0.0, h_val - free_high)
	var max_dry := float(od.get("max_dry_draft_ratio", 0.90))
	var r_dry := minf(max_dry, r_base + dw + dh)
	var wet_ratio := lerpf(r_dry, float(draft.full_flood_ratio), flood_frac_for_tier) if flood_frac_for_tier >= 0.0 else r_dry
	return {
		"q": q, "r_base": r_base, "dw": dw, "dh": dh, "r_dry": r_dry,
		"J": j_val, "H": h_val, "Z": z_val, "label": label,
		"load_ratio": wet_ratio, "tier_label": get_tier_label_for_ratio(wet_ratio),
	}


func get_tier_label_for_ratio(ratio: float) -> String:
	var draft: Dictionary = config.buoyancy_draft
	var label := ""
	if not draft.tiers.is_empty():
		label = str(draft.tiers[0].label)
	for entry: Dictionary in draft.tiers:
		if ratio >= float(entry.min_ratio):
			label = str(entry.label)
	return label


func _refresh_dry_stability() -> void:
	var m := compute_dry_metrics(floor_masses, _dry_weight, total_buoyancy)
	dry_draft_ratio = float(m["r_dry"])
	dry_overload_extra = float(m["dw"])
	high_load_draft_extra = float(m["dh"])
	high_load_moment = float(m["J"])
	high_load_ratio = float(m["H"])
	center_of_gravity_z = float(m["Z"])
	stability_label = str(m["label"])


## 最大下沉量 = clamp(实际船体总高度 × 配置比例, 最小/最大像素封顶)。
## 单层 128px 船体在默认配置下约 51px；多层按比例增长，但不超过 safety cap。
func _rebuild_draft_sink(grid: GridModel) -> void:
	var rows: int = height * GridModel.ROWS_PER_DECK
	hull_height_px = float(rows * grid.cell_size)
	var rules: Variant = config.get("draft_sink", {})
	var sink_rules: Dictionary = rules if rules is Dictionary else {}
	var fraction: float = maxf(float(sink_rules.get("height_fraction", 0.40)), 0.0)
	var min_px: float = maxf(float(sink_rules.get("min_px", 42.0)), 0.0)
	var max_px: float = maxf(float(sink_rules.get("max_px", 136.0)), min_px)
	if height <= 0:
		max_sink_px = 0.0
		return
	max_sink_px = clampf(hull_height_px * fraction, min_px, max_px)


func get_hull_height_px() -> float:
	return hull_height_px


func get_max_sink_px() -> float:
	return max_sink_px


func set_sink_pressure_mult(value: float) -> void:
	sink_pressure_mult = clampf(value, 0.1, 4.0)


func get_sink_pressure_mult() -> float:
	return sink_pressure_mult


func set_weather_sink_pressure_mult(mult: float) -> void:
	_weather_sink_pressure_mult = clampf(mult, 0.5, 2.5)


func get_weather_sink_pressure_mult() -> float:
	return _weather_sink_pressure_mult


func is_outer_edge_compartment(comp_id: int) -> bool:
	return outer_edge_compartments.has(comp_id)


func is_outer_edge_cell(cell: Vector2i) -> bool:
	return _outer_edge_cells.has(cell)


func get_compartment_outer_sides(comp_id: int) -> Array[String]:
	var out: Array[String] = []
	if not _comp_outer_sides.has(comp_id):
		return out
	for s: String in (_comp_outer_sides[comp_id] as Array):
		out.append(s)
	return out


## 数据驱动检查外部挂载区设施：矩形占格任一点具备 placement_zone 指定域即视为存在。
func has_external_mount_with_zone(zone: String, side: String = "") -> bool:
	if zone == "" or _grid_ref == null:
		return false
	for occ: GridModel.Occupant in _grid_ref.get_all_occupants():
		var card: BlockDefinition = _grid_ref.block_rules.get(occ.block_type) as BlockDefinition
		if card == null or not card.placement_zone.has(zone):
			continue
		if side == "left" and occ.origin.x > _left_edge_col:
			continue
		if side == "right" and occ.origin.x < _right_edge_col:
			continue
		return true
	return false


## 仅聚合卡带字段：任何带 structural_support 的已建成方块都计入所在楼层，
## 第 4 层及以上（索引 >= exempt_floor_count，默认 3）按列数要求正下方紧邻楼层的支撑总值。
func _rebuild_structural_support(grid: GridModel, ops: M2DeckOps, catalog: Dictionary) -> void:
	support_required.clear()
	support_provided.clear()
	support_by_floor.clear()
	support_shortfall_floors.clear()
	if grid == null or ops == null:
		return
	var rules := get_support_config()
	var exempt := maxi(int(rules.get("exempt_floor_count", 3)), 0)
	var per_column := maxf(float(rules.get("required_per_column", 1.0)), 0.0)
	for deck in ops.get_decks():
		support_by_floor[deck.index] = 0.0
	for occupant in grid.get_all_occupants():
		var card: BlockDefinition = catalog.get(occupant.block_type)
		if card == null or card.structural_support <= 0.0:
			continue
		var deck: M2DeckOps.DeckInfo = ops.get_deck_at_row(occupant.origin.y)
		if deck == null:
			continue
		support_by_floor[deck.index] = float(support_by_floor.get(deck.index, 0.0)) + card.structural_support
	for deck in ops.get_decks():
		var required: float = 0.0
		if deck.index >= exempt:
			required = float(ops.get_built_columns(deck.index).size()) * per_column
		var provided: float = float(support_by_floor.get(deck.index - 1, 0.0))
		support_required[deck.index] = required
		support_provided[deck.index] = provided
		if deck.index >= exempt and required > provided + 0.0001:
			support_shortfall_floors.append(deck.index)


## structural_support 配置段（缺失时使用保守默认值，兼容旧 fixture）。
func get_support_config() -> Dictionary:
	var raw: Variant = config.get("structural_support", {})
	return raw if raw is Dictionary else {}


func get_exempt_floor_count() -> int:
	return maxi(int(get_support_config().get("exempt_floor_count", 3)), 0)


func get_required_support(floor_index: int) -> float:
	return float(support_required.get(floor_index, 0.0))


func get_provided_support(floor_index: int) -> float:
	return float(support_provided.get(floor_index, 0.0))


func get_floor_support_total(floor_index: int) -> float:
	return float(support_by_floor.get(floor_index, 0.0))


func is_floor_undersupported(floor_index: int) -> bool:
	return floor_index >= 0 and support_shortfall_floors.has(floor_index)


func has_structural_shortfall() -> bool:
	return not support_shortfall_floors.is_empty()


## 是否存在需要承重校验的高层（第 4 层及以上且有已建列）。
func has_structural_requirement() -> bool:
	for floor_index in support_required.keys():
		if int(floor_index) >= get_exempt_floor_count() and get_required_support(int(floor_index)) > 0.0:
			return true
	return false


func get_structural_shortfall_floors() -> Array[int]:
	return support_shortfall_floors.duplicate()


func get_undersupported_leak_inflow_mult() -> float:
	return maxf(float(get_support_config().get("undersupported_leak_inflow_mult", 0.0)), 0.0)


## 欠支层破洞进水软约束：对 support_shortfall_floors 注册唯一来源 MULT 修饰器，
## 补柱达标或拆层后下一次 rebuild/update_water 立即彻底清理；全程幂等，绝不阻断建造。
func _sync_support_shortfall_leak_modifiers(stack: ModifierStack) -> void:
	if stack == null:
		return
	var to_remove: Dictionary = {}
	for floor_key_var: Variant in support_required.keys():
		var f_idx: int = int(floor_key_var)
		var key: StringName = FloodSystem.floor_stat_key(FloodSystem.STAT_LEAK_INFLOW_RATE, f_idx)
		for entry: Dictionary in stack.entries_for(key):
			var sid: String = str(entry.get("source_id", ""))
			if sid.begins_with("ship_physics:support_shortfall:"):
				to_remove[sid] = true
	for src_old: Variant in _applied_support_leak_sources:
		to_remove[str(src_old)] = true
	for sid_var: Variant in to_remove.keys():
		stack.remove_source(StringName(str(sid_var)))
	_applied_support_leak_sources.clear()
	var mult: float = get_undersupported_leak_inflow_mult()
	if mult <= 0.0:
		return
	for deck_index: int in support_shortfall_floors:
		var src_id: String = "ship_physics:support_shortfall:%d" % deck_index
		var target_key: StringName = FloodSystem.floor_stat_key(FloodSystem.STAT_LEAK_INFLOW_RATE, deck_index)
		stack.set_modifier(StringName(src_id), target_key, ModifierStack.Op.MULT, mult, -1.0)
		_applied_support_leak_sources.append(src_id)


## 高层破洞抽取倍率：欠支楼层按配置提高，稳固高楼按配置小幅降低，免检层（默认 1~3 层）恒为 1。
func get_support_hole_weight_multiplier(floor_index: int) -> float:
	var rules := get_support_config()
	if floor_index < get_exempt_floor_count():
		return 1.0
	if is_floor_undersupported(floor_index):
		return maxf(float(rules.get("undersupported_hole_weight", 1.45)), 0.0)
	return maxf(float(rules.get("supported_hole_weight", 0.85)), 0.0)


func get_support_badge() -> String:
	return str(get_support_config().get("badge", "结构欠支"))


func get_support_warning() -> String:
	return str(get_support_config().get("warning", "高层结构欠支：破洞权重 ×2.0 · 破洞进水 +25%，建议在下层增设龙骨柱"))


func get_support_stable_text() -> String:
	return str(get_support_config().get("stable", "结构稳固"))


func get_removed_support_warning() -> String:
	return str(get_support_config().get("removed_warning", "上层结构支撑已不足（破洞进水 +25%）"))


func get_preview_shortfall_text() -> String:
	return str(get_support_config().get("preview_shortfall", "扩建后高层结构欠支：破洞进水 +25%（补建龙骨柱可解除）"))


func update_water(rooms: Array, stack: ModifierStack) -> void:
	_sync_support_shortfall_leak_modifiers(stack)
	var draft: Dictionary = config.buoyancy_draft
	var water_weight := 0.0
	var full_water_weight := 0.0
	for room in rooms:
		var capacity: float = room.cells.size() * draft.floodwater_weight_per_full_cell
		full_water_weight += capacity
		water_weight += capacity * room.level / 100.0
	total_weight = _dry_weight + water_weight
	var raw_flood_fraction: float = water_weight / maxf(0.001, full_water_weight)
	real_water_fraction = clampf(raw_flood_fraction, 0.0, 1.0)
	var combined_sink_mult: float = sink_pressure_mult * _weather_sink_pressure_mult
	if not is_equal_approx(combined_sink_mult, 1.0):
		raw_flood_fraction *= combined_sink_mult
	flood_fraction = clampf(raw_flood_fraction, 0.0, 1.0)
	load_ratio = lerpf(dry_draft_ratio, draft.full_flood_ratio, flood_fraction)
	var selected: Dictionary = draft.tiers.front()
	depth = 1
	for i in draft.tiers.size():
		var entry: Dictionary = draft.tiers[i]
		if load_ratio >= entry.min_ratio:
			selected = entry
			depth = i + 1
	if selected == tier:
		return
	tier = selected
	stack.remove_source(WAVE)
	stack.remove_source(DRAFT)
	for id in outer_edge_compartments:
		_apply(stack, WAVE, FloodSystem.leak_inflow_rate_stat_key(id), wave)
		_apply(stack, WAVE, wave_key(id), wave)
	for id in bottom:
		_apply(stack, DRAFT, FloodSystem.leak_inflow_rate_stat_key(id), tier.inflow)
		_apply(stack, DRAFT, wave_key(id), tier.inflow)
		_apply(stack, DRAFT, "hazard.repair_seconds:%d" % id, tier.repair_seconds)
		_apply(stack, DRAFT, "crew.move_speed:%d" % id, tier.move_speed)


static func wave_key(id: int) -> StringName:
	return StringName("ship.window_surge:%d" % id)


func _apply(stack: ModifierStack, source: StringName, key: StringName, factor: float) -> void:
	if not is_equal_approx(factor, 1.0):
		stack.set_modifier(source, key, ModifierStack.Op.MULT, factor - 1.0, -1.0)
