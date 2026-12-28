extends Node

const FIXTURE_PATH := "res://.tmp_baton31e_cards"
const SYSTEM_PATH := "res://core/sea_monster_system.gd"
const REGISTRY_PATH := "res://core/sea_monster_card_registry.gd"
var passed := 0
var failed := 0


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	_registry_checks()
	_determinism_checks()
	_counter_checks()
	_save_checks()
	_no_content_ids()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _card(id: String, tag: String, telegraph: float, sustained: float, retreat: float) -> Dictionary:
	return {
		"id": id, "enabled": true, "min_day": 4, "weight": 1.0,
		"voyage_modes": ["standard", "endless"], "encounter_tags": [tag, "pool"],
		"phases": {"telegraph": telegraph, "strike": 0.0, "sustained": sustained, "retreat": retreat},
		"actions": [], "counter_rules": [], "visual_assets": {"body": "res://fixture.png"},
	}


func _pump(id: String, value: float, duration: float) -> Dictionary:
	return {"id": id, "phase": "strike", "type": "apply_flood_modifier", "stat_key": "pump_efficiency", "op": ModifierStack.Op.MULT, "value": value, "duration_sec": duration}


func _cards() -> Array:
	var lantern := _card("lantern", "lure_route", 8.0, 10.0, 4.0)
	lantern.actions = [
		{"id": "lure", "phase": "telegraph", "type": "emit_warning", "message": "lure"},
		_pump("shock", -0.15, 10.0),
	]
	lantern.counter_rules = [
		{"action_id": "shock", "counter_tags": ["conductive"], "prep_tag": "copper"},
		{"action_id": "lure", "traits": ["lit_watch"], "requires_power": true},
		{"action_id": "shock", "counter_tags": ["grounding"]},
		{"action_id": "lure", "counter_tags": ["chime"], "prep_tag": "drum"},
	]
	var octopus := _card("octopus", "tangle_route", 10.0, 10.0, 4.0)
	var tangle := _pump("tangle", -0.15, 10.0)
	tangle.ends_on_repair = true
	octopus.actions = [tangle]
	octopus.counter_rules = [
		{"action_id": "tangle", "counter_tags": ["buoyant"], "prep_tag": "air"},
		{"action_id": "tangle", "counter_tags": ["mixer"], "requires_power": true, "prep_tag": "bait", "effect": "replace", "replacement": _pump("boost", 0.20, 10.0)},
		{"action_id": "tangle", "counter_tags": ["ink"], "prep_tag": "stamp", "effect": "shorten", "duration_sec": 4.0},
	]
	var whale := _card("whale", "ram_route", 12.0, 8.0, 5.0)
	whale.attack_side = "left"
	whale.actions = [{"id": "slap", "phase": "strike", "type": "apply_target_bias", "zone": "bottom_deck", "weight_multiplier": 2.0, "duration_sec": 8.0, "requires_side_candidate": true}]
	whale.counter_rules = [
		{"action_id": "slap", "counter_tags": ["claw"], "side": "attack", "prep_tag": "clamp"},
		{"action_id": "slap", "counter_tags": ["ram"], "side": "attack"},
	]
	return [lantern, octopus, whale]


func _context(tag: String = "pool") -> Dictionary:
	return {"day": 7, "run_seed": 883711, "voyage_mode": "standard", "encounter_tags": [tag], "risky_selected": true, "night_seconds": 40.0, "candidate_sides": ["left", "right"]}


func _registry(cards: Array = []) -> SeaMonsterCardRegistry:
	var registry := SeaMonsterCardRegistry.new()
	registry.load_from_array(_cards() if cards.is_empty() else cards)
	return registry


func _system(registry: SeaMonsterCardRegistry = null) -> SeaMonsterSystem:
	var system := SeaMonsterSystem.new(_registry() if registry == null else registry)
	system.enabled = true
	return system


func _write_card(path: String, card: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "fixture file opens")
	if file != null:
		file.store_string(JSON.stringify(card))
		file.close()


func _registry_checks() -> void:
	var registry := SeaMonsterCardRegistry.new()
	check(not registry.load_from_file(FIXTURE_PATH.path_join("missing")) and registry.get_last_load_errors().is_empty(), "missing directory is silent")
	if not DirAccess.dir_exists_absolute(SeaMonsterCardRegistry.DEFAULT_DATA_PATH):
		check(not registry.load_from_file() and registry.get_last_load_errors().is_empty(), "missing default directory is silent")
	check(registry.load_from_array(_cards()), "three cards load")
	check(registry.get_all_ids() == ["lantern", "octopus", "whale"], "memory order")
	check(not registry.register_card_for_test(_cards()[0]) and registry.get_last_load_errors().size() == 1, "memory duplicate rejected")
	var invalid := _card("invalid", "pool", 1.0, 1.0, 1.0)
	invalid.actions = [{"id": "bad", "phase": "strike", "type": "apply_flood_modifier", "value": []}]
	check(not registry.register_card_for_test(invalid) and registry.get_card("invalid").is_empty(), "invalid action rejected")
	var custom := _card("custom_fourth", "custom_route", 2.0, 4.0, 1.0)
	custom.actions = [_pump("custom_pressure", -0.25, 4.0)]
	check(registry.register_card_for_test(custom), "hot card registers")
	check(registry.get_eligible_cards(_context()).size() == 4, "dynamic pool expansion")
	var early := _context()
	early.day = 2
	check(registry.get_eligible_cards(early).is_empty(), "minimum day filter")
	var cloned := registry.get_card("custom_fourth")
	cloned.actions.clear()
	check(registry.get_card("custom_fourth").actions.size() == 1, "read-only copies")
	var custom_system := _system(registry)
	custom_system.on_night_start(_context("custom_route"))
	check(_of_type(custom_system.tick(2.0), "apply_flood_modifier").size() == 1, "fourth card executes unchanged engine")
	var raw := _cards()[0] as Dictionary
	for field: String in ["id", "enabled", "min_day", "weight", "voyage_modes", "encounter_tags", "phases", "actions", "counter_rules", "visual_assets"]:
		var malformed := raw.duplicate(true)
		malformed[field] = null
		var isolated := SeaMonsterCardRegistry.new()
		check(not isolated.load_from_array([malformed, 123]) and isolated.get_last_load_errors().size() == 2, "bad field: " + field)
	check(DirAccess.make_dir_recursive_absolute(FIXTURE_PATH.path_join("nested")) == OK, "fixture directory")
	var path_a := FIXTURE_PATH.path_join("A.json")
	var path_b := FIXTURE_PATH.path_join("nested/b.json")
	var path_c := FIXTURE_PATH.path_join("z.json")
	var duplicate := _cards()[0] as Dictionary
	duplicate.weight = 99.0
	_write_card(path_c, duplicate)
	_write_card(path_b, {"version": 1, "cards": [_cards()[2]]})
	_write_card(path_a, _cards()[0])
	check(registry.load_from_file(FIXTURE_PATH), "recursive disk scan")
	check(registry.get_all_ids() == ["lantern", "whale"], "ASCII traversal and first definition retained: %s" % [registry.get_all_ids()])
	check(registry.get_card("lantern").get("weight") == 1.0, "duplicate cannot overwrite")
	var errors := registry.get_last_load_errors()
	check(errors.size() == 1 and "lantern" in errors[0] and path_a in errors[0] and path_c in errors[0], "duplicate diagnostic identifies both files: %s" % [errors])
	check(registry.load_from_file(path_b) and registry.get_all_ids() == ["whale"], "single card pack file")
	for path: String in [path_a, path_b, path_c, FIXTURE_PATH.path_join("nested"), FIXTURE_PATH]:
		check(DirAccess.remove_absolute(path) == OK, "fixture cleanup: " + path)


func _of_type(commands: Array, type: String) -> Array:
	return commands.filter(func(command: Dictionary) -> bool: return command.type == type)


func _determinism_checks() -> void:
	var disabled := SeaMonsterSystem.new(_registry())
	var before := disabled.export_state()
	seed(7123)
	var expected_random := randi()
	seed(7123)
	check(disabled.on_night_start(_context()).is_empty() and disabled.tick(100.0).is_empty(), "default-off no instructions")
	check(disabled.export_state() == before and randi() == expected_random, "default-off state and RNG unchanged")
	var jittered := _cards()
	for card: Dictionary in jittered:
		card.phase_jitter_sec = 0.5
	var a := _system(_registry(jittered))
	var b := _system(_registry(jittered))
	seed(199)
	var random_reference := randi()
	seed(199)
	check(a.on_night_start(_context()) == b.on_night_start(_context()), "same seed opening")
	check(randi() == random_reference, "enabled uses separate RNG")
	check(a.export_state() == b.export_state(), "same seed selection and beat")
	var snapshot := a.export_state()
	check(a.tick(100.0, true).is_empty() and a.export_state() == snapshot, "pause freezes phase and state")
	for i: int in 45:
		check(a.tick(1.0) == b.tick(1.0) and a.export_state() == b.export_state(), "same seed simulated tick %d" % i)
	check(a.get_phase() == SeaMonsterSystem.Phase.IDLE and a.on_night_start(_context()).is_empty(), "one encounter per night")
	var timed_card := _cards()[0] as Dictionary
	timed_card.phases.strike = 1.0
	var phased := _system(_registry([timed_card]))
	phased.on_night_start(_context("lure_route"))
	check(phased.get_phase() == SeaMonsterSystem.Phase.TELEGRAPH, "telegraph stage")
	phased.tick(8.0)
	check(phased.get_phase() == SeaMonsterSystem.Phase.STRIKE, "strike stage")
	phased.tick(1.0)
	check(phased.get_phase() == SeaMonsterSystem.Phase.SUSTAINED, "sustained stage")
	var blocked := _context("lure_route")
	blocked.risky_selected = false
	blocked.peak_night = true
	check(_system().on_night_start(blocked).is_empty(), "standard peak alone insufficient")
	blocked.voyage_mode = "endless"
	var endless := _system()
	endless.on_night_start(blocked)
	check(endless.get_phase() == SeaMonsterSystem.Phase.TELEGRAPH, "endless peak allowed")
	var compound := _context("lure_route")
	compound.compound_active = true
	var silhouette := _system()
	check(silhouette.on_night_start(compound).is_empty() and silhouette.export_state().encounter.silhouette_only, "compound silhouette")
	check(silhouette.tick(40.0).is_empty() and silhouette.get_phase() == SeaMonsterSystem.Phase.IDLE, "silhouette no pressure")
	var short_night := _context("tangle_route")
	short_night.night_seconds = 12.0
	var cut := _system()
	cut.on_night_start(short_night)
	var pressure := _of_type(cut.tick(10.0), "apply_flood_modifier")
	check(pressure.size() == 1 and pressure[0].duration_sec == 2.0, "short night clamps pressure")
	check(_of_type(cut.tick(2.0), "clear_source").size() == 1 and cut.get_phase() == SeaMonsterSystem.Phase.IDLE, "short night cleans")


func _counter_checks() -> void:
	var lure := _context("lure_route")
	var system := _system()
	var layout := [{"traits": ["lit_watch"], "powered": true}, {"counter_tags": ["conductive", "grounding"], "prepared_chips": ["copper"]}]
	var before := layout.duplicate(true)
	check(system.on_night_start(lure, layout).is_empty(), "powered permanent watch")
	check(system.tick(8.0).is_empty() and not system.export_state().encounter.preparation_used, "permanent defense before prep")
	check(layout == before, "layout remains read only")
	var single := _system()
	var prep := [{"traits": ["lit_watch"], "powered": false, "counter_tags": ["chime"], "prepared_chips": ["drum"]}, {"counter_tags": ["conductive"], "prepared_chips": ["copper"]}]
	check(_of_type(single.on_night_start(lure, prep), "consume_preparation").size() == 1, "unpowered watch falls back to one prep")
	check(_of_type(single.tick(8.0), "apply_flood_modifier").size() == 1, "second prep unavailable")
	check(single.export_state().encounter.preparation_used, "daily prep consumed only once")
	var same_side := _system()
	var whale := _context("ram_route")
	same_side.on_night_start(whale, [{"side": "left", "counter_tags": ["ram", "claw"], "prepared_chips": ["clamp"]}])
	check(same_side.tick(12.0).is_empty(), "same side permanent ram")
	var wrong_side := _system()
	wrong_side.on_night_start(whale, [{"side": "right", "counter_tags": ["ram"]}])
	var slap := _of_type(wrong_side.tick(12.0), "apply_target_bias")
	check(slap.size() == 1 and slap[0].side == "left", "wrong side cannot counter")
	check(wrong_side.get_phase() == SeaMonsterSystem.Phase.SUSTAINED, "sustained phase")
	check(_of_type(wrong_side.tick(8.0), "clear_source").size() == 1 and wrong_side.get_phase() == SeaMonsterSystem.Phase.RETREAT, "pressure ends at retreat")
	check(wrong_side.tick(5.0).is_empty() and wrong_side.get_phase() == SeaMonsterSystem.Phase.IDLE, "natural exit without residual source")
	var no_side := _system()
	whale.candidate_sides = ["right"]
	no_side.on_night_start(whale)
	check(no_side.tick(12.0).is_empty(), "missing attack side candidate")
	var tangle := _context("tangle_route")
	var powered := _system()
	powered.on_night_start(tangle, [{"counter_tags": ["mixer"], "powered": true, "prepared_chips": ["bait"]}])
	var bonus := powered.tick(10.0)
	check(_of_type(bonus, "consume_preparation").size() == 1 and _of_type(bonus, "apply_flood_modifier")[0].value == 0.20, "powered mixer replaces pressure")
	var unpowered := _system()
	unpowered.on_night_start(tangle, [{"counter_tags": ["mixer"], "powered": false, "prepared_chips": ["bait"]}])
	check(_of_type(unpowered.tick(10.0), "apply_flood_modifier")[0].value == -0.15, "unpowered mixer cannot counter")
	check(_of_type(unpowered.tick(0.0, false, false, true), "clear_source").size() == 1, "repair releases pressure early")
	var ink := _system()
	ink.on_night_start(tangle, [{"counter_tags": ["ink"], "prepared_chips": ["stamp"]}])
	check(_of_type(ink.tick(10.0), "apply_flood_modifier")[0].duration_sec == 4.0, "prepared shortening")
	check(_of_type(ink.tick(4.0), "clear_source").size() == 1, "shortened source expires")
	var air := _system()
	air.on_night_start(tangle, [{"counter_tags": ["buoyant"], "prepared_chips": ["air"]}])
	var air_commands := air.tick(10.0)
	check(air_commands.size() == 1 and air_commands[0].type == "consume_preparation", "prepared air blocks tangle")
	check(_of_type(single.tick(0.0, false, true), "clear_source").size() == 1, "compound mid-night removes effect")


func _save_checks() -> void:
	var original := _system()
	original.on_night_start(_context("lure_route"), [{"counter_tags": ["chime"], "prepared_chips": ["drum"]}])
	original.tick(9.0)
	var state := original.export_state()
	var serialized: Dictionary = JSON.parse_string(JSON.stringify(state, "", true, true))
	var restored := _system()
	check(restored.import_state(serialized).is_empty(), "restore no replay")
	check(restored.export_state() == state, "roundtrip with prep marker: %s / %s" % [restored.export_state(), state])
	check(restored.get_active_instructions() == original.get_active_instructions(), "roundtrip with active source")
	check(original.tick(9.0) == restored.tick(9.0) and original.export_state() == restored.export_state(), "restored timer and cleanup match")
	check(restored.import_state({}).is_empty() and restored.get_phase() == SeaMonsterSystem.Phase.IDLE, "missing old save keys")
	var off := SeaMonsterSystem.new(_registry())
	check(_of_type(off.import_state(serialized), "clear_source").size() == 1 and off.get_phase() == SeaMonsterSystem.Phase.IDLE, "disabled import removes saved sources")
	var closing := _system()
	closing.import_state(serialized)
	closing.enabled = false
	check(closing.get_phase() == SeaMonsterSystem.Phase.IDLE and closing.tick(1.0).is_empty(), "disable retires immediately")
	check(_of_type(closing.take_cleanup_commands(), "clear_source").size() == 1 and closing.take_cleanup_commands().is_empty(), "disable cleanup once")
	var dawn := _system()
	dawn.import_state(serialized)
	check(dawn.on_night_end().size() == 1 and dawn.on_night_end().is_empty(), "dawn clears owned sources")


func _no_content_ids() -> void:
	var ids: Array = ["lantern", "octopus", "whale", "custom_fourth", "eel_dynamo_2x1", "puffer_bag_1x1", "shark_mixer_2x2", "kappa_crab_2x1", "ryugu_shell_1x1", "squid_stamp_1x1"]
	var facilities := BlockCatalog.furniture_data()
	for key: String in ["blocks", "milestone_blocks"]:
		for facility: Dictionary in facilities.get(key, []):
			ids.append(facility.id)
	for facility: Dictionary in ConfigLoader.load_dict("res://data/m2_config.json").get("blocks_extra", []):
		ids.append(facility.id)
	for edge: BlockDefinition in BlockCatalog.load_edges().values():
		ids.append(str(edge.id))
	for path: String in [SYSTEM_PATH, REGISTRY_PATH]:
		var code := FileAccess.get_file_as_string(path)
		check(not code.is_empty(), "production source readable")
		for id: String in ids:
			check(not code.contains('"%s"' % id) and not code.contains("'%s'" % id), "no content ID " + id)
