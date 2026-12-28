extends RefCounted
## The legacy voyage multiplier still feeds the normal hazard timer. This layer
## accounts for extra attempts beyond that timer, never advancing repairs twice.
const SOURCE := &"endless_seas"
static var tiers: Dictionary = {}
var rate := 0.0
var credit := 0.0
var base_interval := 6.0
var since_spawn := 99.0


static func profile(mode: String, day: int, target: int, difficulty: String) -> Dictionary:
	if mode != "endless" or day <= target or day < 10 or difficulty.is_empty():
		return {}
	if tiers.is_empty():
		tiers = ConfigLoader.load_dict("res://data/voyage_config.json").endless_nights
	return tiers.get(difficulty, {})


static func triple_chance(tier: Dictionary, day: int) -> float:
	return float(tier.get("triple", 0.0)) * clampf((day - 10) / 2.0, 0.0, 1.0)


static func compatible(card: Dictionary, group: Array[Dictionary]) -> bool:
	if not card.get("compound", {}).get("enabled", false):
		return false
	for other: Dictionary in group:
		if not WeatherCardRegistry.are_compound_pair_compatible(card, other):
			return false
	return true


## Search in weighted order, backtracking if an exclusive pair has no third.
static func draw(pool: Array[Dictionary], group: Array[Dictionary], count: int,
		rng: RandomNumberGenerator, weight: Callable, cooling: Callable) -> Array[Dictionary]:
	if group.size() == count:
		return group
	var options: Array[Dictionary] = []
	var total := 0.0
	for card: Dictionary in pool:
		if not compatible(card, group):
			continue
		if group.any(func(c): return cooling.call(c.id, card.id)):
			continue
		var w := float(weight.call(card, not group.is_empty()))
		if w > 0.0:
			total += w
			options.append({"card":card,"w":w})
	while not options.is_empty():
		var roll := rng.randf() * total
		var i := 0
		while i < options.size() - 1 and roll >= options[i].w:
			roll -= options[i].w
			i += 1
		var choice: Dictionary = options.pop_at(i)
		total -= choice.w
		group.append(choice.card)
		var result := draw(pool, group, count, rng, weight, cooling)
		if not result.is_empty():
			return result
		group.pop_back()
	return []


func clear(h: HazardManager, f: FloodSystem) -> void:
	if rate > 0.0:
		if h != null:
			h.remove_stat_modifiers_by_source(SOURCE)
		if f != null:
			f.remove_stat_modifiers_by_source(SOURCE)
	rate = 0.0
	credit = 0.0
	since_spawn = 99.0


func start(tier: Dictionary, day: int, peak: bool, h: HazardManager, f: FloodSystem) -> void:
	if not tier.has("rate") or h == null:
		return
	base_interval = ConfigLoader.load_dict("res://data/m2_config.json").crisis.spawn_interval_seconds
	var n := day - 10
	rate = tier.rate + n * tier.daily + (0.15 if peak else 0.0)
	credit = 0.0
	since_spawn = 99.0
	var extra := int(tier.slots) + mini(2, int(n / 4.0))
	if extra > 0:
		h.set_stat_modifier(SOURCE, &"max_concurrent_hazards", ModifierStack.Op.ADD, extra)
	if f != null:
		var phys := f.get_ship_physics()
		var stress := 0.0
		if phys != null:
			var span := float(phys.config.span_stress.safe_span_width)
			stress = clampf((phys.width - span) * 0.006 + phys.dry_overload_extra, 0.0, 0.18)
		var leak := minf(float(tier.inflow + n * tier.leak_step), float(tier.get("leak_max", tier.inflow + n * tier.leak_step)))
		f.set_stat_modifier(SOURCE, FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, leak + stress)


func relief_factor(h: HazardManager) -> float:
	if h == null:
		return 1.0
	var stack: ModifierStack = h.get_stat_modifier_stack()
	if stack == null:
		return 1.0
	var hazard_mult := 0.0
	for e: Dictionary in stack.entries_for(&"spawn_rate_mult"):
		if int(e.get("op", -1)) == ModifierStack.Op.MULT and float(e.get("value", 0.0)) < 0.0:
			hazard_mult += float(e.value)
	var event_mult := 0.0
	for e: Dictionary in stack.entries_for(&"spawn_rate_multiplier"):
		if int(e.get("op", -1)) == ModifierStack.Op.MULT and float(e.get("value", 0.0)) < 0.0:
			event_mult += float(e.value)
	return clampf(1.0 + hazard_mult, 0.25, 1.0) * clampf(1.0 + event_mult, 0.5, 1.0)


func effective(h: HazardManager) -> float:
	return maxf(rate * relief_factor(h), base_interval / h.get_spawn_interval() * h.get_compound_spawn_rate_mult())


func tick(dt: float, h: HazardManager) -> void:
	if rate <= 0.0 or dt <= 0.0 or h == null or h.voyage_frozen or not bool(h.get("_running")):
		return
	since_spawn += dt
	var target := rate * relief_factor(h)
	var native := h.get_compound_spawn_rate_mult() / h.get_spawn_interval()
	credit = minf(credit + dt * maxf(0.0, target / base_interval - native), 2.0)
	var spacing := maxf(0.15, base_interval / maxf(target, 0.1) * 0.35)
	if credit < 1.0 or since_spawn < spacing:
		return
	var native_gap := float(h.get("_spawn_timer")) / maxf(h.get_compound_spawn_rate_mult(), 0.01)
	if native_gap < minf(0.2, spacing * 0.5):
		return
	# Discard attempts blocked by capacity, never bank a burst after repairs.
	if h.get_max_active() - h.get_active_count() <= 0:
		credit = minf(credit, 1.0)
		return
	if h.spawn_once():
		credit = maxf(0.0, credit - 1.0)
		since_spawn = 0.0
