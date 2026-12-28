extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	var game: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(game)
	var crew: CrewSystem = game._crew
	var ctl: BuildController = game._controller
	var flood: FloodSystem = game._flood
	# 第 16 棒：首同伴槽门槛 0 -> 6 列；先扩建两列至 6 列再测专武角色招募。
	var ops: M2DeckOps = game._ops
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 8)
	var cell := Vector2i(4, 8)
	game._economy.add_scrap(300, ScrapEconomy.REASON_EVENT)
	game._economy.add_spirit_jade(20)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	check("thirty-five forms", crew.forms.cards.size() == Baseline.count("evolutions"))
	for id: StringName in crew.forms.cards:
		var key := StringName(crew.forms.cards[id].required_block_id)
		check("owner + cost " + str(id), ctl._catalog[key].owner_crew_id == id and ctl.get_furniture_jade_cost(key) > 0)
		if not crew.is_onboard(id):
			ctl.select_block(key)
			check("owner gate", not ctl.place_at(cell))
	for id: StringName in [&"reimu", &"marisa", &"remilia", &"satori"]:
		if not crew.is_onboard(id):
			check("recruit", crew.recruit_companion(id))
		var spec: Dictionary = crew.forms.cards[id]
		var key := StringName(spec.required_block_id)
		if ctl.definition_for(key).hide_from_build_bar:
			check("old card absent from drawer", game._hud.get_special_furniture_button(key) == null)
			key = StringName(spec.alternate_block_ids.front())
		ctl.select_block(key)
		var jade: int = game._economy.get_spirit_jade()
		check("place " + str(key), ctl.place_at(cell))
		check("cost", game._economy.get_spirit_jade() == jade - ctl.get_furniture_jade_cost(key))
		var button: Button = game._hud.get_special_furniture_button(key)
		var visual: BlockVisual = game._view._visuals[game._grid.get_occupant_id_at(cell)]
		var tex: Texture2D = load("res://assets/sprites/blocks/signature/%s.png" % key)
		check("world uses current signature texture", visual._art_sprite.texture == tex)
		check("drawer uses current signature texture", button != null and button.icon == tex)
		check("archival version is a separate resource", game._crew_art.get_texture(str(key) + "_v1") != tex)
		var card := crew.get_captain_card() if id == crew.get_captain_id() else crew.get_companion(id).card
		check("active", card.get("form_id", "") != "")
		check("remove", ctl.remove_at(cell))
		check("refund", game._economy.get_spirit_jade() == jade)
		check("gate after removal", not crew.set_evolved(id, true))
		if id != crew.get_captain_id():
			crew.dismiss_companion(id)
			game.refresh_roster()

	# Two same-type auras must retain their independent stat keys.
	var ice := crew.forms.compose(crew.get_registry().get_card(&"cirno"), true)
	var runtime := CrewTraits.create_runtime(&"cirno", ice.traits)
	check("independent aura keys", runtime.stat_aura_chips.size() == 2 and is_equal_approx(runtime.stat_aura_chips[0].value, -0.35) and is_equal_approx(runtime.stat_aura_chips[1].value, 0.05))
	check("width and sprite", BlockCatalog._parse({"id": "test", "width": 2, "height": 1, "sprite": "alt"}).size == Vector2i(2, 1))
	var marker := FileAccess.create_temp(FileAccess.READ_WRITE, "ta_forms_", "tmp")
	var root := marker.get_path_absolute() + "_cards"
	marker.close()
	var fixture := {"id": "probe", "name": "Test", "role_tags": ["companion"], "traits": [{"type": "wading_slip_timer"}]}
	var block := {"id": "probe_station", "owner_crew_id": "probe", "size": [1, 1], "cost": 5, "spirit_jade_cost": 1,
		"passive_modifiers": [
			{"scope": "compartment", "target": "crew", "stat_key": "move_speed", "op": "MULT", "value": 0.1},
			{"scope": "compartment", "target": "hazard", "stat_key": "repair_seconds", "op": "ADD", "value": -0.5}]}
	var evolution := {"card_id": "probe", "signature_evolution": {"required_block_id": "probe_station",
		"remove_trait_types": ["wading_slip_timer"], "add_or_replace_traits": [
			{"type": "flood_wade_immunity"}, {"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.3}]}}
	var files := {"crew": fixture, "blocks": block, "forms": evolution}
	for dir: String in files:
		var path := root + "/" + dir + "/nested"
		DirAccess.make_dir_recursive_absolute(path)
		var file := FileAccess.open(path + "/card.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(files[dir]))
		file.close()
	var reg := CrewCardRegistry.new()
	check("nested crew", reg.load_from_file(root + "/crew"))
	crew.get_registry().register_card_override(reg.get_card(&"probe"))
	check("nested form", crew.forms.load_cards(root + "/forms"))
	var data := BlockCatalog.furniture_data(BlockCatalog.DEFAULT_PATH, root + "/blocks")
	var entry: Dictionary = {}
	for candidate: Dictionary in data.milestone_blocks:
		if str(candidate.get("id", "")) == "probe_station":
			entry = candidate
			break
	var def := BlockCatalog._parse(entry)
	check("nested furniture", def.id == &"probe_station" and def.size == Vector2i.ONE)
	ctl._catalog[def.id] = def
	ctl.register_block_meta(entry)
	flood.register_furniture_spec(entry)
	ctl.select_block(def.id)
	check("locked", not ctl.place_at(cell))
	check("recruit probe", crew.recruit_companion(&"probe"))
	for col: int in [8, 9, 10]:
		game._ops.apply_expand_deck(0, col)
	game._ops.apply_build_partition(Vector2i(8, 8))
	flood.rebuild_topology()
	var here := Vector2i(5, 8)
	var there := Vector2i(9, 8)
	crew.place_companion_at(&"probe", here)
	var comp := crew.get_companion(&"probe")
	var speed := crew._compute_move_speed(comp, here)
	var seconds: float = game._hazards.get_repair_seconds()
	for candidate: BlockDefinition in ctl._catalog.values():
		if candidate.traits.has("powered_pump"):
			ctl.select_block(candidate.id)
			check("powered pump", ctl.place_at(Vector2i(6, 8)) and flood.is_pump_cell_effective(Vector2i(6, 8)))
			break
	ctl.select_block(def.id)
	check("place probe", ctl.place_at(cell))
	check("move", is_equal_approx(crew._compute_move_speed(comp, here), speed * 1.1))
	check("repair", is_equal_approx(game._hazards.repair_seconds_at(here), seconds - 0.5))
	check("other room", is_equal_approx(game._hazards.repair_seconds_at(there), seconds) and is_equal_approx(flood.local_stat(there, "crew.move_speed", 10), 10))
	var room := flood.get_compartment_at(here).id
	crew.forms.cards[&"probe"].min_stats = {"move_speed_mult": 2.0}
	crew.refresh_forms()
	check("threshold", not comp.trait_runtime.has_wade_immunity)
	crew.forms.cards[&"probe"].min_stats = {"move_speed_mult": 1.0}
	crew.forms.cards[&"probe"].required_flag = "fixture_flag"
	check("flag gate", not crew.set_evolved(&"probe", true))
	var events: EventSystem = game.get_event_system()
	var saved := events.export_state()
	saved.flags.fixture_flag = true
	events.import_state(saved)
	crew.refresh_forms()
	for i: int in 3:
		check("evolved", comp.trait_runtime.has_wade_immunity and comp.trait_runtime.slip_chips.is_empty() and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(room), 1.3))
		crew.set_evolved(&"probe", false)
		check("base", not comp.trait_runtime.has_wade_immunity and comp.trait_runtime.slip_chips.size() == 1 and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(room), 1.0))
		crew.set_evolved(&"probe", true)
	for active: bool in [false, true]:
		crew.set_evolved(&"probe", active)
		var snap: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))
		crew.set_evolved(&"probe", not active)
		check("restore", game.import_state(snap) and crew.get_companion(&"probe").trait_runtime.has_wade_immunity == active)
	check("restored aura", is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(room), 1.3))
	check("undo removal", ctl.remove_at(cell) and not crew.get_companion(&"probe").trait_runtime.has_wade_immunity and ctl.request_undo() and crew.get_companion(&"probe").trait_runtime.has_wade_immunity)
	for dir: String in files:
		var path := root + "/" + dir
		DirAccess.remove_absolute(path + "/nested/card.json")
		DirAccess.remove_absolute(path + "/nested")
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(root)
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
