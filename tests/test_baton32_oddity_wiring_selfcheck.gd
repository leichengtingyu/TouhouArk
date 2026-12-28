extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const FACILITY := &"fixture_oddity_prep"
const SECOND := &"fixture_oddity_second"
const FLAG := "fixture_oddity_flag"
const EVENT := &"fixture_oddity_salvage"
const HIGH := &"fixture_high_weather"
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(45.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: 32 timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _facility(id: StringName, flag: String = "") -> Dictionary:
	return {"id": str(id), "display_name": "备料设施", "size": [1, 1], "build_tab": "special", "general": true,
		"cost": 1, "required_hull_tier": 1, "required_flag": flag, "daily_prep": {"tag": "charge", "scrap_cost": 20}, "counter_tags": ["fixture_defense"],
		"contraption_chips": [{"id": "boost", "type": "stat_modifier", "trigger": "night_start", "stat_key": "pump_efficiency", "op": 1, "value": 0.2, "duration_sec": 30.0, "requires_prep": true}]}


func _spawn(with_cards: bool) -> Node:
	var g := SANDBOX.instantiate()
	g.launch_seed = 32123
	g.artwork_gallery_path = "user://baton32_gallery.json"
	g.formal_save_path = "user://baton32_save.json"
	g.set_auto_day_events_enabled(false)
	if with_cards:
		g.additional_block_cards.assign([_facility(FACILITY, FLAG), _facility(SECOND)])
		g.additional_block_cards[1].contraption_chips.append({"id": "paid_hull", "type": "repair_hull", "trigger": "prepared", "amount": 1, "requires_prep": true})
	add_child(g)
	g.set_process(false)
	# Keep the fixture's event sequence independent from wonder presentations;
	# actual artwork acquisition and the rest of the salvage chain still run.
	g._artworks.acquired.disconnect(g._on_artwork_acquired)
	g.blueprints.enabled = true
	return g


func _baseline() -> Array:
	var g := _spawn(false)
	check(not OddityContraptionAdapter.has_cards({}), "empty catalog disables adapter")
	check(g.oddity_adapter != null and g.export_state().has("oddity_contraptions"), "formal oddity cartridges activate adapter")
	var output: Array = []
	for day: int in range(4, 8):
		var context: Dictionary = g.build_event_context()
		context.day = day
		var card: Dictionary = g._event_system.trigger_pool("salvage", context)
		output.append(str(card.get("id", "")))
		g._event_system.close_modal_without_option()
	output.append(g._event_system.export_state().draw_serial)
	g.free()
	return output


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	check(_baseline() == _baseline(), "default-off sequence and draw serial match")
	var g := _spawn(true)
	var registry: EventCardRegistry = g._event_system.get_registry()
	var high := {"id": str(HIGH), "title": "海况", "pool": "salvage", "priority": 100, "weight": 1, "options": [{"id": "ok", "label": "好", "effects": []}, {"id": "skip", "label": "放弃", "effects": []}]}
	var oddity := {"id": str(EVENT), "title": "设施蓝图", "pool": "salvage", "priority": 0, "weight": 1, "cooldown_days": 3,
		"conditions": [{"type": "flag_not_set", "params": {"flag": FLAG}}],
		"options": [{"id": "a", "label": "收下", "effects": [{"type": "set_flag", "params": {"flag": FLAG, "value": true}}]}, {"id": "b", "label": "放弃", "effects": []}]}
	check(registry.load_from_array([high, oddity]), "event fixture registered")
	check(g.oddity_adapter != null and g.oddity_adapter.panel == null, "catalog alone creates no visible panel")
	var adapter: OddityContraptionAdapter = g.oddity_adapter
	g._day_ap_remaining = 0
	check(not g.perform_day_salvage() and adapter.runtime.export_state().salvage_count == 0, "AP shortage does not advance")
	g._day_ap_remaining = 8
	check(g.perform_day_salvage() and not g.perform_day_salvage(), "open and conflict")
	g._event_system.close_modal_without_option()
	check(adapter.runtime.export_state().salvage_count == 0, "cancelled opening not counted")
	for i: int in 2:
		check(g.perform_day_salvage() and g._event_system.get_active_event_id() == HIGH, "normal high priority seat")
		check(g._event_system.resolve_option(&"ok", g.build_event_context()), "normal resolved")
	check(g.perform_day_salvage() and g._event_system.get_active_event_id() == EVENT, "third seat precedes priority trim")
	check(g._event_system.resolve_option(&"b", g.build_event_context()) and not g._event_system.has_flag(FLAG), "decline does not unlock")
	check(adapter.runtime.export_state().salvage_count == 3 and adapter.runtime.export_state().seen == [str(EVENT)], "observed declined card retained")
	for i: int in 3:
		check(g.perform_day_salvage() and g._event_system.get_active_event_id() == HIGH, "cooldown falls back even on third seat")
		g._event_system.resolve_option(&"ok", g.build_event_context())
	for day: int in 3:
		for phase: int in 3:
			g._cycle.force_next_phase()
	for i: int in 2:
		check(not g.trigger_salvage_event().is_empty() and g._event_system.get_active_event_id() == HIGH, "normal after cooldown")
		g._event_system.resolve_option(&"ok", g.build_event_context())
	check(not g.trigger_salvage_event().is_empty() and g._event_system.get_active_event_id() == EVENT, "rejected card reappears after cooldown")
	check(g._event_system.resolve_option(&"a", g.build_event_context()), "accept flag")
	check(g._event_system.has_flag(FLAG) and g.blueprints.visible and not g._event_system.is_modal_open(), "unowned blueprint after modal closes")
	g._hud.set_build_tab("energy")
	var button: Button = g._hud.get_special_furniture_button(FACILITY)
	check(button != null and button.visible and not button.disabled, "construction entry immediately available")
	g.blueprints._advance()
	check(not g.blueprints.visible, "one blueprint only")
	g._economy.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	var row: int = g._ops.get_decks()[0].floor_row
	var cell := Vector2i(4, row)
	var ctl: BuildController = g._controller
	ctl.select_block(FACILITY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	check(ctl.place_at(cell), "actual build")
	var id: int = g._grid.get_occupant_id_at(cell)
	ctl.select_block(SECOND)
	check(ctl.place_at(Vector2i(5, row)), "second actual build")
	var second: int = g._grid.get_occupant_id_at(Vector2i(5, row))
	check(adapter.panel != null and adapter.panel.visible, "prep UI visible in daylight")
	if adapter.panel == null:
		g.free()
		print("RESULT: %d passed, %d failed" % [passed, failed])
		get_tree().quit(1)
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var rect: Rect2 = adapter.panel.get_global_rect()
	check(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(rect) and rect.position.y >= 56 and not rect.intersects(g._hud.get_day_actions().get_global_rect()) and not rect.intersects(g._hud.get_camera_capsule_rect()), "1280x720 panel bounds %s" % rect)
	print("ODDITY PREP RECT ", rect)
	var cash: int = g._economy.get_scrap()
	check(g._economy.spend_scrap(cash - 19, &"fixture"), "set insufficient balance")
	check(not adapter.try_prepare(id) and g._economy.get_scrap() == 19, "insufficient balance conserved")
	g._economy.add_scrap(100, ScrapEconomy.REASON_EVENT)
	check(adapter.try_prepare(id) and g._economy.get_scrap() == 99, "paid prep once")
	check(not adapter.try_prepare(second) and g._economy.get_scrap() == 99, "ship daily cap")
	ctl.set_mode(BuildController.BuildMode.MOVE)
	check(ctl._enter_move_place(id, cell) and ctl._commit_move(Vector2i(6, row)) and not adapter.try_prepare(id), "move does not reset preparation")
	check(ctl.request_undo() and g._grid.get_occupant_id_at(cell) == id and not adapter.try_prepare(second), "move undo preserves ledger")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	check(ctl.remove_at(cell) and not adapter.try_prepare(second), "demolition does not refresh prep")
	check(ctl.request_undo() and g._grid.get_occupant_id_at(cell) == id and g._economy.get_scrap() == 99, "undo demolition without refunding prep")
	var state: Dictionary = g.export_state()
	var manager = preload("res://core/save_manager.gd").new(g.formal_save_path)
	check(manager.write(state) == OK, "save written")
	var loaded: Dictionary = manager.read()
	check(loaded.get("error") == OK and g.import_state(loaded.state), "save reload")
	check(adapter.runtime.export_state().salvage_count == 9 and adapter.runtime.export_state().seen == [str(EVENT)], "salvage count and seen restored")
	check(adapter.runtime.export_state().prep == state.oddity_contraptions.prep and g._economy.get_scrap() == 99 and not adapter.try_prepare(second), "prep restored without charge")
	var pump_before: float = g._flood.get_effective_pump_efficiency_multiplier()
	g._cycle.force_next_phase()
	check(g._cycle.phase == GameCycle.Phase.NIGHT and not adapter.panel.visible, "panel hidden in night")
	check(g._flood.get_effective_pump_efficiency_multiplier() > pump_before, "pump chip reaches public modifier stack")
	g._cycle.force_next_phase()
	var remains: Array = g._flood.get_stat_modifier_stack().export_state().entries.filter(func(e: Dictionary) -> bool: return str(e.source_id).begins_with("contraption/"))
	check(remains.is_empty() and adapter.runtime.export_state().prep.is_empty(), "dawn removes sources and marker")
	g._cycle.force_next_phase()
	g._hazards.modify_hull(-1, &"fixture")
	var hp_before: int = g._hazards.get_hull()
	var next_cash: int = g._economy.get_scrap()
	check(adapter.try_prepare(second), "next day new prep")
	check(g._hazards.get_hull() == mini(hp_before + 1, g._hazards.get_hull_max()) and g._economy.get_scrap() == next_cash - 20, "paid hull repair via public transaction without extra charge")
	var old: Dictionary = g.export_state()
	old.erase("oddity_contraptions")
	check(g.import_state(old) and adapter.runtime.export_state().salvage_count == 0 and adapter.runtime.export_state().prep.is_empty(), "old save safe defaults")
	var forbidden: Array[String] = [str(FACILITY), str(SECOND), str(EVENT), str(HIGH), "lantern"]
	for block_id: Variant in g._grid.block_rules:
		forbidden.append(str(block_id))
	for card: Dictionary in g._crew.get_registry().get_all_cards():
		forbidden.append(str(card.id))
	g.free()
	for path: String in ["res://core/oddity_contraption_adapter.gd", "res://scenes/hud_oddity_prep.gd"]:
		var source := FileAccess.get_file_as_string(path)
		for literal: String in forbidden:
			check(not source.contains('"%s"' % literal), "no literal ID " + literal)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))
