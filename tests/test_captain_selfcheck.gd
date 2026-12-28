extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManager = preload("res://core/save_manager.gd")
const DEFAULT_ID := &"reimu"
const TEST_ID := &"test_captain_drifter"
const REIMU_EVENT := &"milestone_recruit_reimu"
const VIEWPORT_SIZE := Vector2i(768, 640)

# Keep the first ship's loaded textures alive for ResourceLoader. Each ship still
# builds its own scene, crew, event state, UI and save bindings.
var _art_refs: Array[RefCounted] = []

var _passed := 0
var _failed := 0
var _path := OS.get_temp_dir().path_join("touhouark-m4-1-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = VIEWPORT_SIZE
	var registry := CrewCardRegistry.new()
	_check("official cards load", registry.load_from_file())
	var cards := registry.get_playable_captain_cards()
	_check("all thirty-five official cards are playable", registry.get_card_count() == Baseline.count("crews") and cards.size() == Baseline.count("crews"))
	var baseline := _boot(registry, DEFAULT_ID)
	_art_refs = [
		baseline._crew_art, ResourceLoader.get_cached_ref(GridView.ART_BACKDROP_PATH),
		baseline.sea.storm_sky.texture, baseline.hull.bow_texture, baseline.hull.stern_texture,
	]
	_art_refs.append_array(baseline.sea.props._pool)
	_art_refs.append_array(baseline.sea.landmarks._pool)
	_art_refs.append_array(baseline.sea.distant_wonders._pool)
	var ship: Dictionary = baseline._grid.serialize()
	var scrap: int = baseline._economy.get_scrap()
	var jade: int = baseline._economy.get_spirit_jade()
	baseline.free()
	for card: Dictionary in cards:
		var game := _boot(registry, card.id)
		var crew: CrewSystem = game._crew
		_check("%s starts as the sole onboard crew member" % card.id,
			crew.get_captain_id() == card.id and crew.is_onboard(card.id) and crew.get_companion_count() == 0)
		_check("%s keeps the unified opening ship and resources" % card.id,
			game._grid.serialize() == ship and game._economy.get_scrap() == scrap and game._economy.get_spirit_jade() == jade)
		_check("%s receives the base stats and trait runtime" % card.id,
			game._player._crew_stats == card.stats and game._player.form_traits.owner_id == card.id)
		_check("%s has five resolvable captain poses" % card.id, _has_five_poses(game, card))
		_check("%s qualifies as the owner of their signature furniture" % card.id, crew.forms.cards.has(card.id)
			and game._controller.crew.is_onboard(card.id))
		var events: EventSystem = game._event_system
		if card.id != crew.get_default_captain_card().id:
			_probe_speaker(game, card)
		var arrival := events.get_registry().get_card(StringName("milestone_recruit_" + String(card.id)))
		_check("%s arrival is excluded by the onboard gate" % card.id,
			_has_onboard_gate(arrival, card.id) and not events.evaluate_conditions(arrival.conditions, {"day": 10, "deck_cells": 30}))
		if card.id == &"marisa" or card.id == &"sanae":
			_probe_reimu_arrival(game)
		game.free()

	_check("data-only captain with bonus registers", registry.register_card_override({
		"id": TEST_ID, "name": "漂流旅客", "playable_captain": true,
		"captain_start_bonus": {"scrap": 7, "spirit_jade": 2},
		"stats": {"move_speed_mult": 1.32},
		"traits": [{"type": "flood_wade_immunity"}],
	}))
	_check("opt-out card registers", registry.register_card_override({
		"id": "test_passenger", "name": "乘客", "playable_captain": false,
	}))
	var first: Dictionary = cards.front()
	_check("missing or opted-out default picks the first playable card",
		registry.get_default_captain_card(&"").id == first.id and registry.get_default_captain_card(&"test_passenger").id == first.id)
	var title := SANDBOX.instantiate()
	title.crew_registry_override = registry
	title.show_navigation = true
	title.formal_save_path = _path
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	var nav: CanvasLayer = title.session._navigation
	await get_tree().process_frame
	_button(nav, "NewVoyage").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll := nav.find_child("CaptainScroll", true, false) as ScrollContainer
	var standard := _button(nav, "NewStandard")
	var endless := _button(nav, "NewEndless")
	_check("768×640 title includes all playable choices and excludes opt-out",
		get_window().size == VIEWPORT_SIZE and nav._captain_options.get_child_count() == cards.size() + 1
		and _button(nav, "Captain_test_passenger") == null and _button(nav, "Captain_reimu").button_pressed
		and _button(nav, "Captain_reimu").icon != null)
	var bounds := get_viewport().get_visible_rect()
	_check("captain grid leaves both mode buttons visible",
		nav._captain_options.columns > 1 and bounds.encloses(scroll.get_global_rect())
		and bounds.encloses(standard.get_global_rect()) and bounds.encloses(endless.get_global_rect())
		and scroll.get_global_rect().end.y <= standard.get_global_rect().position.y)
	var fixture := _button(nav, "Captain_" + String(TEST_ID))
	fixture.grab_focus()
	await get_tree().process_frame
	_check("keyboard focus reveals the last captain", fixture.has_focus()
		and scroll.get_global_rect().encloses(fixture.get_global_rect()))
	fixture.pressed.emit()
	standard.pressed.emit()
	await get_tree().scene_changed
	var game := get_tree().current_scene
	_check("fixture launches via the standard title button with exact start bonus",
		game.voyage.voyage_mode == "standard" and game._crew.get_captain_id() == TEST_ID
		and game._economy.get_scrap() == scrap + 7 and game._economy.get_spirit_jade() == jade + 2
		and game._grid.serialize() == ship and game._player.form_traits.has_wade_immunity)
	game._player.set_active(true)
	_check("fixture movement uses its card multiplier",
		game._player.try_move(Vector2i.RIGHT) and is_equal_approx(game._player.get_move_speed(), Player.BASE_SPEED * 1.32))
	game.session.return_to_title()
	nav = game.session._navigation
	_button(nav, "NewVoyage").pressed.emit()
	_button(nav, "Captain_marisa").pressed.emit()
	_button(nav, "NewEndless").pressed.emit()
	_button(nav, "ConfirmNew").pressed.emit()
	await get_tree().scene_changed
	game = get_tree().current_scene
	_check("endless confirmation launches the selected captain",
		game.voyage.voyage_mode == "endless" and game._crew.get_captain_id() == &"marisa")
	game.debug_panel.show()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("F1 displays current captain ID", game.debug_panel._voyage_info.text.contains("marisa"))
	game.session.restart_with_seed(-7401)
	_button(game.session._navigation, "ConfirmNew").pressed.emit()
	await get_tree().scene_changed
	game = get_tree().current_scene
	_check("specified-seed restart preserves the selected captain", game.run_seed == -7401 and game._crew.get_captain_id() == &"marisa")
	var slot: Dictionary = game.session.formal_slot()
	_check("formal slot persists the captain in payload and meta",
		slot.error == OK and slot.state.crew.captain_id == "marisa" and slot.meta.captain_id == "marisa")
	var snapshot: Dictionary = game.export_state()
	game.free()

	game = _boot(registry, DEFAULT_ID, _path, true)
	_check("cold title restores the saved non-default captain and the complete snapshot",
		game.session.continue_from_title() and game._crew.get_captain_id() == &"marisa"
		and JSON.stringify(game.export_state()) == JSON.stringify(snapshot))
	var old := snapshot.duplicate(true)
	old.crew.erase("captain_id")
	old.player.erase("slips")
	var saver := SaveManager.new(_path)
	_check("legacy slot without captain or slip state remains readable",
		saver.write(old) == OK and saver.read().error == OK and not saver.read().meta.has("captain_id"))
	_check("legacy slot restores configured captain and leaves the economy and ship intact",
		game.session.load_formal() and game._crew.get_captain_id() == DEFAULT_ID
		and game._economy.get_scrap() == scrap and game._economy.get_spirit_jade() == jade and game._grid.serialize() == ship)
	_check("raw snapshot restore also falls back to the configured captain",
		game.import_state(snapshot) and game._crew.get_captain_id() == &"marisa"
		and game.import_state(old) and game._crew.get_captain_id() == DEFAULT_ID)
	game.free()
	DirAccess.remove_absolute(_path)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _boot(registry: CrewCardRegistry, captain: StringName, path: String = "", title: bool = false) -> Node:
	var game := SANDBOX.instantiate()
	game.launch_captain_id = captain
	game.crew_registry_override = registry
	game.formal_save_path = path
	game.show_navigation = title
	add_child(game)
	return game


func _has_five_poses(game: Node, card: Dictionary) -> bool:
	var view: Node
	for child: Node in game.get_children():
		if child.has_method("_resolve_pose"):
			view = child
			break
	if view == null:
		return false
	var paths := {}
	for pose: String in ["idle", "run", "hammer", "panic", "bail"]:
		var key: String = view._resolve_pose(card, pose)
		if game._crew_art.get_texture(key) == null:
			return false
		paths[key] = true
	return paths.size() == 5


func _has_onboard_gate(card: Dictionary, id: StringName) -> bool:
	for gate: Dictionary in card.get("conditions", []):
		if gate.type == "crew_not_onboard" and StringName(gate.params.card_id) == id:
			return true
	return false


func _probe_speaker(game: Node, captain: Dictionary) -> void:
	var events: EventSystem = game._event_system
	var modal: EventModal = game._hud.get_event_modal()
	var portrait := modal.find_child("SpeakerPortrait", true, false) as TextureRect
	var expected: Texture2D = game._crew_art.get_texture(captain.art_key + "_idle")
	var morning := events.trigger_card(&"day_morning_offering", game.build_event_context())
	_check("%s morning event uses the current captain portrait" % captain.id,
		not morning.is_empty() and modal.is_modal_visible() and modal.is_speaker_badge_visible()
		and portrait.visible and expected != null and portrait.texture == expected)
	events.close_modal_without_option()
	var guest: Dictionary = game._crew.get_default_captain_card()
	modal.show_card(events.get_registry().get_card(StringName("milestone_recruit_" + String(guest.id))))
	_check("%s guest keeps their own portrait" % captain.id,
		portrait.texture == game._crew_art.get_texture(guest.art_key + "_idle") and portrait.texture != expected)
	morning.speaker_card_id = ""
	modal.show_card(morning)
	_check("%s empty speaker resolves back to captain" % captain.id, portrait.visible and portrait.texture == expected)
	modal.hide()


func _probe_reimu_arrival(game: Node) -> void:
	# 第 16 棒：6 列才解锁首同伴槽，先扩建两列再测付费招募选项。
	var ops: M2DeckOps = game._ops
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 8)
	var events: EventSystem = game._event_system
	var registry := events.get_registry()
	var card := registry.get_card(REIMU_EVENT)
	var context := {"day": 5, "deck_cells": 20}
	_check("Reimu is eligible with %s onboard" % game._crew.get_captain_id(),
		events.evaluate_conditions(card.conditions, context))
	var cards: Array = [card]
	var captain_arrival := registry.get_card(StringName("milestone_recruit_" + String(game._crew.get_captain_id())))
	captain_arrival.priority = card.priority + 1
	cards.append(captain_arrival)
	_check("milestone pool contains Reimu and the selected captain", registry.load_from_array(cards))
	game._economy.add_scrap(10, &"test")
	game._economy.add_spirit_jade(1)
	var before: int = game._economy.get_scrap()
	var drawn := events.trigger_pool("milestone", context)
	_check("Reimu is drawn and uses the committed v3 texture", drawn.get("id") == REIMU_EVENT
		and game._hud.get_event_modal().get_illustration_path(card.illustration_key) == "res://assets/sprites/events/evt_crew_reimu_arrival.png")
	_check("paid option recruits Reimu once and charges the card price",
		events.resolve_option(&"recruit_reimu", context) and game._crew.has_recruited(DEFAULT_ID)
		and game._economy.get_scrap() == before - 10 and game._economy.get_spirit_jade() == 0
		and events.trigger_pool("milestone", {"day": 10, "deck_cells": 30}).is_empty())


func _button(parent: Node, name: String) -> Button:
	return parent.find_child(name, true, false) as Button


func _check(label: String, success: bool) -> void:
	if success:
		_passed += 1
	else:
		_failed += 1
		printerr("FAILED: " + label)
