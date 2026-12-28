extends "res://tests/test_baton35_sea_monsters_release_selfcheck.gd"


func _run() -> void:
	_water_and_rules()
	_second_beat()
	_whale(false)
	_whale(true)
	_pressure()
	_shock()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _water_and_rules() -> void:
	var g := _spawn(37000)
	var reg: SeaMonsterCardRegistry = g.sea_monster_adapter.system.registry
	var prep := {}
	for block: BlockDefinition in g._grid.block_rules.values():
		if not block.daily_prep.is_empty():
			prep[block.daily_prep.tag] = block.counter_tags
	var seen := {}
	for id in reg.get_all_ids():
		var card := reg.get_card(id)
		card.attack_side = "left"
		for rule: Dictionary in card.counter_rules:
			var sys := SeaMonsterSystem.new()
			sys.registry.load_from_array([card])
			sys.enabled = true
			var tag: String = rule.get("prep_tag", "")
			var tags: Array = rule.counter_tags if tag.is_empty() else prep.get(tag, [])
			var ctx := {"day":5,"run_seed":37,"voyage_mode":"endless","night_seconds":60.0,
				"encounter_tags":["risky"],"risky_selected":true,"candidate_sides":["left"]}
			var commands := sys.on_night_start(ctx, [{"side":"left","counter_tags":tags,
				"powered":true,"instance_key":"1","prepared_chips":[tag] if tag != "" else []}])
			commands.append_array(sys.tick(card.phases.telegraph))
			_check(commands.any(func(c): return c.type == "counter" and c.message == rule.banner), rule.banner)
			if tag != "":
				seen[tag] = true
				_check(commands.filter(func(c): return c.type == "consume_preparation").size() == 1, tag)
			if rule.has("repel_after"):
				sys.tick(rule.repel_after)
				_check(sys.get_phase() == SeaMonsterSystem.Phase.RETREAT and not commands.any(func(c): return c.get("impact", {}).get("type") == card.motion), "repelled " + rule.banner)
	_check(not prep.is_empty() and seen.size() == prep.size(), "all daily preparations covered")
	var v := SeaMonsterView.new()
	v.setup(g)
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	cfg.grid.width = 44
	var grid := GridModel.from_config(cfg)
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	g.sea.sync_state()
	var old_ops: M2DeckOps = g._ops
	g._ops = ops
	for cols in [6,12,24,32]:
		for x in range(1,grid.width-1):
			if ops.get_built_columns(0).size() >= cols:
				break
			ops.apply_expand_deck(0,x,false)
		_check(ops.get_built_columns(0).size() == cols, "columns %d" % cols)
		for id in reg.get_all_ids():
			var card := reg.get_card(id)
			var state := {"phase":SeaMonsterSystem.Phase.SUSTAINED,"elapsed":12.0,"phase_remaining":6.0,
				"durations":[10,0,10,4],"side":"left","silhouette_only":false}
			v.present(state,card,null,false)
			var h := v.sea_mid.texture.get_height() * v.sea_mid.scale.y
			var wave: Vector4 = g.sea.front.material.get_shader_parameter("front_wave")
			var water: float = v.to_local(g.sea.to_global(Vector2(0.0, wave.y))).y
			_check(is_equal_approx(water,v.water_y), "front wave baseline " + id)
			var depth := (v.sea_mid.position.y - v.water_y) / h + 0.5
			_check(depth >= 0.15 and depth <= 0.25 and v.front.position.y + v.front.texture.get_height()*v.front.scale.y*0.5 > v.water_y, "immersion " + id)
			_check(v.sea_mid.z_index == 1 and v.front.z_index == 13 and not v.sea_mid.z_as_relative and not v.front.z_as_relative, "layers " + id)
			state.phase = SeaMonsterSystem.Phase.RETREAT
			state.phase_remaining = 0.5
			v.present(state,card,null,false)
			_check(v.sea_mid.position.y > v.water_y and v.front.position.y > v.water_y, "dive " + id)
	g._ops = old_ops
	g.free()


func _second_beat() -> void:
	var sys := SeaMonsterSystem.new()
	var card := sys.registry.get_card("whale")
	sys.registry.load_from_array([card])
	sys.enabled = true
	sys.on_night_start({"day":5,"run_seed":37,"voyage_mode":"endless","night_seconds":60.0,
		"encounter_tags":["risky"],"risky_selected":true,"candidate_sides":["left","right"]})
	var hit := func(c): return c.get("impact", {}).get("type") == "slam"
	_check(sys.tick(12.0).filter(hit).size() == 1, "first beat")
	sys.import_state(JSON.parse_string(JSON.stringify(sys.export_state())))
	_check(sys.tick(3.9).filter(hit).is_empty() and sys.tick(0.2).filter(hit).size() == 1, "saved second beat")
	_check(sys.tick(10.0).filter(hit).is_empty(), "no third beat")


func _begin(g: Node, id: String) -> SeaMonsterAdapter:
	_force_single_card(g,id)
	_goto_day(g,5)
	g.confirm_route_risky()
	g._cycle.force_next_phase()
	return g.sea_monster_adapter


func _whale(defense: bool) -> void:
	var g := _spawn(37001)
	var card: Dictionary = g.sea_monster_adapter.system.registry.get_card("whale")
	card.attack_side = "left"
	g.sea_monster_adapter.system.registry.load_from_array([card])
	if defense:
		_check(_install(g, &"fortress_ironclad_ram_1x1", g._ops.hull_edges().x) > 0,"ram")
	var a := _begin(g,"whale")
	var before: int = g._hazards.get_active_count()
	a.tick_night(12)
	if defense:
		_check(a.system.get_phase() == SeaMonsterSystem.Phase.RETREAT and a.view._badge_text.text.contains(card.counter_rules[0].banner) and g._hazards.get_active_count() == before,"hard block")
	else:
		_check(g._hazards.get_active_count() == before+1 and a._battle.target[0] >= 0 and a._side(Vector2i(a._battle.target[0],a._battle.target[1])) == "left", "local slam")
		_check(g._camera.offset.length() > 0,"impact shake")
		var cap: int = g._hazards.get_max_active()
		g._hazards.spawn_directed_burst(cap,"any",null,false,cap)
		_check(g._hazards.get_active_count() == cap and a._directed_crisis("left",["leak"]).x == -1 and g._hazards.get_active_count() == cap,"cap")
	a.tick_night(14)
	_check(not a.view.visible and not a.view._effects.visible and _sources(g).is_empty() and _biases(g).is_empty() and g._camera.offset.is_zero_approx(),"retreat reset")
	_check(g.import_state(JSON.parse_string(JSON.stringify(g.export_state()))),"restore pending reward")
	var paid := [0,0]
	var log_scrap := func(_v,d,r):
		if r == &"sea_monster_reward": paid[0] += d
	var log_jade := func(_v,d,r):
		if r == &"sea_monster_reward": paid[1] += d
	EventBus.scrap_changed.connect(log_scrap)
	EventBus.spirit_jade_changed.connect(log_jade)
	g._cycle.advance(g._cycle.time_left)
	a.import_state(JSON.parse_string(JSON.stringify(a.export_state())))
	a.claim_dawn()
	EventBus.scrap_changed.disconnect(log_scrap)
	EventBus.spirit_jade_changed.disconnect(log_jade)
	_check(not a.loot_text().is_empty() and g._ledger._collect_rows().any(
		func(row): return str(row.detail).contains(a.loot_text())), "ledger")
	_check(paid == ([30,1] if defense else [18,0]),"dawn once " + str(paid))
	g.free()


func _pressure() -> void:
	var g := _spawn(37002)
	var a := _begin(g,"octopus")
	var base: float = g._flood.get_effective_pump_efficiency_multiplier()
	a.tick_night(10)
	_check(is_equal_approx(g._flood.get_effective_pump_efficiency_multiplier(),base-0.4) and a._anchor_kind != &"", "pump lock")
	for h: Interactable in g._hazards.get_active_hazards():
		if h.get_cell() == a._anchor_cell:
			g._hazards._resolve(h,HazardManager.OUTCOME_REPAIRED)
			break
	a.tick_night(0.1)
	_check(_sources(g).is_empty() and a.view._effects.attack == "", "repair releases pressure")
	g.free()


func _shock() -> void:
	var g := _spawn(37003)
	g._crew.unlock_all_slots()
	g._crew.recruit_companion(&"alice")
	var a := _begin(g,"lantern")
	var slow := func(m): return g._crew.lure_multiplier(m) < 1.0
	_check(g._crew.get_companions().filter(slow).size() == 1, "one distracted")
	a.tick_night(5)
	_check(not g._crew.get_companions().any(slow),"lure expires")
	var n: int = g._flood.get_surge_candidates().size()
	a.tick_night(3)
	_check(n > 0 and g._flood.get_surge_candidates().size() == n-1, "local trip")
	g._cycle.advance(g._cycle.time_left)
	_check(_sources(g).is_empty() and not a.view.visible,"dawn clear")
	g.free()
