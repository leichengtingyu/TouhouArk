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
var tier: Dictionary
var outer_edge_compartments: Array[int] = []
var bottom: Array[int] = []
var _dry_weight := 0.0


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
	update_water(rooms, stack)


func update_water(rooms: Array, stack: ModifierStack) -> void:
	var draft: Dictionary = config.buoyancy_draft
	total_weight = _dry_weight
	for room in rooms:
		total_weight += room.cells.size() * room.level / 100.0 * draft.floodwater_weight_per_full_cell
	load_ratio = total_weight / maxf(1.0, total_buoyancy)
	var selected: Dictionary = draft.tiers.front()
	for entry: Dictionary in draft.tiers:
		if load_ratio >= entry.min_ratio:
			selected = entry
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
