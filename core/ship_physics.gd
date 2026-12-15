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
## 每层已建成卡带的 structural_support 总值（供预测与自检）。
var support_by_floor: Dictionary = {}
var _dry_weight := 0.0
## 难度「吃水沉没压力」相对倍率。1.0 时与旧基线逐位一致；只放大/压低淹水吃水占比，
## 不改 draft_sink 的动态下沉像素封顶。
var sink_pressure_mult := 1.0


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
	return maxi(0, span - int(config.span_stress.safe_span_width)) * int(config.span_stress.extra_scrap_per_cell)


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
	for block in grid.get_all_occupants():
		var card: BlockDefinition = catalog.get(block.block_type)
		var weight := float(draft.block_weights.get(String(block.block_type), draft.default_block_weight))
		if card != null:
			if card.weight >= 0:
				weight = card.weight
			flotation += card.buoyancy_bonus
			relief += card.span_stress_reduction
		_dry_weight += weight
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
	var floor_row := ops.get_decks()[0].floor_row
	for room in rooms:
		if room.column_spans.has(left) or room.column_spans.has(right):
			outer_edge_compartments.append(room.id)
		for span: Vector2i in room.column_spans.values():
			if span.y == floor_row:
				bottom.append(room.id)
				break
	tier = {}
	_rebuild_structural_support(grid, ops, catalog)
	update_water(rooms, stack)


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


## 仅聚合卡带字段：任何带 structural_support 的已建成方块都计入所在楼层，
## 第 3 层及以上（索引 >= exempt_floor_count）按列数要求正下方紧邻楼层的支撑总值。
func _rebuild_structural_support(grid: GridModel, ops: M2DeckOps, catalog: Dictionary) -> void:
	support_required.clear()
	support_provided.clear()
	support_by_floor.clear()
	support_shortfall_floors.clear()
	if grid == null or ops == null:
		return
	var rules := get_support_config()
	var exempt := maxi(int(rules.get("exempt_floor_count", 2)), 0)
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
	return maxi(int(get_support_config().get("exempt_floor_count", 2)), 0)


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


## 是否存在需要承重校验的高层（第 3 层及以上且有已建列）。
func has_structural_requirement() -> bool:
	for floor_index in support_required.keys():
		if int(floor_index) >= get_exempt_floor_count() and get_required_support(int(floor_index)) > 0.0:
			return true
	return false


func get_structural_shortfall_floors() -> Array[int]:
	return support_shortfall_floors.duplicate()


## 高层破洞抽取倍率：欠支楼层按配置提高，稳固高楼按配置小幅降低，1~2 层恒为 1。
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
	return str(get_support_config().get("warning", "高层结构欠支：风浪破洞风险上升，建议在下层增设承重柱"))


func get_support_stable_text() -> String:
	return str(get_support_config().get("stable", "结构稳固"))


func get_removed_support_warning() -> String:
	return str(get_support_config().get("removed_warning", "上层结构支撑已不足"))


func get_preview_shortfall_text() -> String:
	return str(get_support_config().get("preview_shortfall", "扩建后高层结构欠支"))


func update_water(rooms: Array, stack: ModifierStack) -> void:
	var draft: Dictionary = config.buoyancy_draft
	var water_weight := 0.0
	var full_water_weight := 0.0
	for room in rooms:
		var capacity: float = room.cells.size() * draft.floodwater_weight_per_full_cell
		full_water_weight += capacity
		water_weight += capacity * room.level / 100.0
	total_weight = _dry_weight + water_weight
	var dry_load := _dry_weight / maxf(1.0, total_buoyancy)
	dry_draft_ratio = lerpf(draft.dry_ratio_min, draft.dry_ratio_limit, dry_load / (1.0 + dry_load))
	var raw_flood_fraction: float = water_weight / maxf(0.001, full_water_weight)
	if not is_equal_approx(sink_pressure_mult, 1.0):
		raw_flood_fraction *= sink_pressure_mult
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
