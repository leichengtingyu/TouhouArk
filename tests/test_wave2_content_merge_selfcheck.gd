extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

const SAVE := preload("res://core/save_manager.gd")
const GAME := preload("res://scenes/m2_sandbox.tscn")
const NEW_CREW := [&"youmu", &"reisen", &"seija", &"koishi", &"flandre", &"orin"]
const CABINET := &"flandre_crystal_cabinet_2x2"
const PILLAR := &"keel_pillar_1x2"
const BASE := Vector2i(10, 8)
const MID := Vector2i(10, 6)
const TOP := Vector2i(10, 4)
const ADOPTED := ["evt_daily_remilia_koishi_raft", "evt_daily_satori_flandre_chest",
	"evt_daily_satori_koishi_deck", "evt_special_quartet_sunset_tea"]
const PAIRS := {
	"pair_reimari": [["reimu", "marisa"], ["crew.repair_speed", "crew.move_speed"]],
	"pair_reimuseija": [["reimu", "seija"], ["crew.repair_speed", "crew.bail_speed"]],
	"pair_reiremi": [["reimu", "remilia"], ["leak_inflow_rate", "power_trip_threshold_pct"]],
	"pair_remiflan": [["remilia", "flandre"], ["leak_inflow_rate", "crew.repair_speed"]],
	"pair_satorikoishi": [["satori", "koishi"], []],
	"pair_youreisen": [["youmu", "reisen"], ["crew.repair_speed", "crew.reset_seconds"]],
}

var game: Node
var crew: CrewSystem
var grid: GridModel
var ctl: BuildController
var flood: FloodSystem
var ops: M2DeckOps
var passed := 0
var failed := 0
var path := OS.get_temp_dir().path_join("ark-wave2-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	game = GAME.instantiate()
	game.launch_seed = 4210
	game.show_navigation = true
	game.formal_save_path = path
	game.blueprints.enabled = true
	add_child(game)
	game.session._navigation.show_title()
	crew = game._crew
	grid = game._grid
	ctl = game._controller
	flood = game._flood
	ops = game._ops
	await get_tree().process_frame
	await get_tree().process_frame
	_captains()
	_events()
	game.session._navigation.close_overlay()
	_traits_and_synergies()
	_blueprints()
	_furniture()
	_furniture_art_audit()
	game.free()
	for file in [path, path + ".debug"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + label)


func _captains() -> void:
	var nav: CanvasLayer = game.session._navigation
	var viewport := get_viewport().get_visible_rect()
	var picker: ScrollContainer = nav.find_child("CaptainScroll", true, false)
	var standard: Button = nav.find_child("NewStandard", true, false)
	var endless: Button = nav.find_child("NewEndless", true, false)
	var back: Button = nav.find_child("BackToCover", true, false)
	var captain_view: Node = game.get_children().filter(func(child: Node) -> bool: return child.has_method("_resolve_pose")).front()
	var cards := crew.get_registry().get_playable_captain_cards()
	var manifest := ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
	_check(viewport.size == Vector2(1280, 720) and cards.size() == Baseline.count("crews") and crew.forms.cards.size() == Baseline.count("evolutions")
		and nav._captain_options.get_child_count() == Baseline.count("crews"), "35 crew, evolutions and captain choices at 1280×720")
	_check(viewport.encloses(picker.get_global_rect()) and viewport.encloses(standard.get_global_rect())
		and viewport.encloses(endless.get_global_rect()) and back != null and viewport.encloses(back.get_global_rect())
		and picker.get_global_rect().end.y <= standard.get_global_rect().position.y, "title actions clear of the captain grid")
	var rects: Array[Rect2] = []
	for card: Dictionary in cards:
		var button: Button = nav._captain_options.get_node("Captain_" + str(card.id))
		var syn_names: PackedStringArray = crew.synergies.synergy_names_for_card(card)
		var rect := button.get_global_rect()
		var portrait := button.find_child("Portrait", true, false) as TextureRect
		var name_lbl := button.find_child("NameLabel", true, false) as Label
		var portrait_ok: bool = portrait != null and portrait.texture is AtlasTexture \
			and (portrait.texture as AtlasTexture).region.size.x > 0.0 \
			and (portrait.texture as AtlasTexture).region.size.y > 0.0
		nav._choose_captain(card.id)
		var preview_text: String = nav._preview_label.get_parsed_text()
		_check(portrait_ok and name_lbl != null and name_lbl.text == str(card.name) and not syn_names.is_empty()
			and Array(syn_names).all(func(tag: String) -> bool:
				return not tag.is_empty() and button.tooltip_text.contains(tag) and preview_text.contains(tag)),
			"captain portrait, name and tags " + str(card.id))
		var name_font := name_lbl.get_theme_font("font") if name_lbl != null else button.get_theme_font("font")
		var name_font_size := name_lbl.get_theme_font_size("font_size") if name_lbl != null else button.get_theme_font_size("font_size")
		var grid_rect := Rect2(Vector2.ZERO, nav._captain_options.size)
		var local_rect := Rect2(button.position, button.size)
		_check(grid_rect.encloses(local_rect) and viewport.encloses(picker.get_global_rect())
			and rects.all(func(other: Rect2) -> bool: return not other.intersects(local_rect))
			and name_lbl != null
			and name_font.get_string_size(name_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_font_size).x < rect.size.x - 8,
			"captain rectangle and text fit " + str(card.id))
		rects.append(local_rect)
		_check(crew.forms.cards.has(card.id), "evolution loaded " + str(card.id))
		var pose_keys := {}
		for pose in ["idle", "run", "hammer", "panic", "bail"]:
			var key: String = captain_view._resolve_pose(card, pose)
			var pose_tex: Texture2D = game._crew_art.get_texture(key)
			var entry: Dictionary = manifest.sprites.get(key, {})
			var pixels := pose_tex.get_image() if pose_tex != null else null
			_check(pixels != null and pose_tex.get_size() == Vector2(128, 128)
				and pose_tex.resource_path == entry.get("texture", "") and pixels.get_used_rect().has_area(),
				"crew sprite %s %s" % [card.id, pose])
			pose_keys[key] = true
		_check(pose_keys.size() == 5, "five distinct pose keys " + str(card.id))
	var remilia: Button = nav._captain_options.get_node("Captain_remilia")
	var remilia_rect := remilia.get_global_rect()
	var remilia_portrait := remilia.find_child("Portrait", true, false) as TextureRect
	var remilia_name := remilia.find_child("NameLabel", true, false) as Label
	var remilia_font := remilia_name.get_theme_font("font") if remilia_name != null else remilia.get_theme_font("font")
	var remilia_font_size := remilia_name.get_theme_font_size("font_size") if remilia_name != null else remilia.get_theme_font_size("font_size")
	nav._choose_captain(&"remilia")
	var remilia_preview: String = nav._preview_label.get_parsed_text()
	_check(remilia_portrait != null and remilia_portrait.texture is AtlasTexture
		and remilia_name != null and remilia_name.text == "蕾米莉亚·斯卡雷特"
		and remilia_font.get_string_size(remilia_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, remilia_font_size).x < remilia_rect.size.x - 8
		and remilia.tooltip_text.contains("红地姊妹交流会") and remilia.tooltip_text.contains("东方红魔乡") and remilia.tooltip_text.contains("红魔馆")
		and remilia_preview.contains("红地姊妹交流会") and remilia_preview.contains("东方红魔乡") and remilia_preview.contains("红魔馆"),
		"Remilia full name and three synergy tags fit the captain card")


func _events() -> void:
	var entries := CardLoader.load_card_entries(EventCardRegistry.DEFAULT_DATA_PATH)
	var registry: EventCardRegistry = game._event_system.get_registry()
	var modal := EventModal.new()
	var index := modal.rebuild_illustration_index()
	var manifest := ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
	var used := {}
	var ids := {}
	_check(entries.errors.is_empty() and registry.get_last_load_errors().is_empty()
		and entries.cards.size() == Baseline.count("events_cards") and registry.get_card_count() == entries.cards.size(), "27 baseline + 65 Wave 2 + 7 Baton 7A crew arrival + 125 Baton 7B + 11 gallery visit + 4 Baton 25a + 80 Baton 25c + 14 arrivals + 11 recycled + 103 dispatch + 104 ship daily + 125 sea encounter events, zero loader errors")
	for raw: Dictionary in entries.cards:
		var data := registry.get_card(StringName(raw.id))
		var key: String = raw.illustration_key
		var art_path: String = index.get(key, "")
		var tex := load(art_path) as Texture2D if ResourceLoader.exists(art_path, "Texture2D") else null
		_check(not ids.has(raw.id) and not data.is_empty() and _event_chips_survived(raw, data), "unique ID and valid chips " + raw.id)
		# 25d 授权同步：允许 25a 新海况打捞图 1344×756，事件插图总数 301。
		_check(tex != null and (tex.get_size() == Vector2(800, 450) or tex.get_size() == Vector2(1344, 756)) and data.get("illustration_key") == key,
			"illustration resolves at 800×450/1344×756 " + raw.id)
		used[key] = true
		for vk_var: Variant in (data.get("illustration_variants", []) as Array):
			var vk: String = str(vk_var)
			used[vk] = true
			var vpath: String = str(index.get(vk, ""))
			var vtex: Texture2D = load(vpath) as Texture2D if ResourceLoader.exists(vpath, "Texture2D") else null
			_check(vpath != "" and manifest.event_illustrations.get(vk, "") == vpath and vtex != null and vtex.get_size() == Vector2(800, 450), "variant illustration resolves at 800×450 " + vk)
		ids[raw.id] = true
	_check(index.size() == Baseline.count("manifest_event_illustrations") and index.keys().all(func(key: String) -> bool: return used.has(key))
		and modal.get_illustration_duplicates().is_empty(), "301 used event illustrations, no orphan or duplicate key")
	var image_files: Array[String] = []
	EventModal._collect_image_files_recursive("res://assets/sprites/events", "", image_files)
	_check(image_files.size() == index.size() and image_files.all(func(file: String) -> bool:
		return index.get(file.get_file().get_basename()) == "res://assets/sprites/events/" + file),
		"each raw event image is the sole file selected for its key")
	_check(manifest.event_illustrations.keys().all(func(key: String) -> bool:
		return used.has(key) and index.get(key) == manifest.event_illustrations[key])
		and manifest.event_illustrations.size() == index.size(), "all 217 event paths are declared and resolve")
	for adopted: String in ADOPTED:
		_check(index.has(adopted) and manifest.event_illustrations.has(adopted) and used.has(adopted),
			"adopted orphan key now wired to a real card " + adopted)
	_check(FileAccess.get_sha256("res://data/events/salvage/touhou_satori.json") ==
		Baseline.hashes()["data/events/salvage/touhou_satori.json"]
		and FileAccess.get_sha256("res://assets/sprites/events/special/evt_crew_satori_arrival.png") ==
		"0dfaed24c27806617cfa6dc63a37d3336e9d646dfd0991ec5596ea234904aa8e"
		and FileAccess.get_sha256("res://assets/sprites/events/recycled/evt_recycled_satori_arrival.png") ==
		"bf2eefb053480a2e38690cb01bdebfa27c7df885db1d415af0857251cfa54517", "original Satori event and restored arrival art fingerprints")
	modal.free()


func _event_chips_survived(raw: Dictionary, data: Dictionary) -> bool:
	if raw.get("conditions", []).size() != data.conditions.size() or raw.options.size() != data.options.size():
		return false
	for i in raw.options.size():
		var source: Dictionary = raw.options[i]
		var normalized: Dictionary = data.options[i]
		if source.get("conditions", []).size() != normalized.conditions.size() or source.get("effects", []).size() != normalized.effects.size():
			return false
	return true


func _traits_and_synergies() -> void:
	var registry := crew.get_registry()
	var cell := Vector2i(5, 8)
	var streak := CrewTraits.create_runtime(&"youmu", registry.get_card(&"youmu").traits)
	_check(is_equal_approx(CrewTraits.work_rate(streak, cell, flood, &"repair", 1.0), 1.0), "Youmu starts without a stack")
	CrewTraits.complete_work(streak)
	_check(is_equal_approx(CrewTraits.work_rate(streak, cell, flood, &"repair", 1.0), 1.05), "Youmu gets haste from repair")
	CrewTraits.tick_streak(streak, 18.0)
	_check(is_equal_approx(CrewTraits.work_rate(streak, cell, flood, &"repair", 1.0), 1.0), "Youmu haste expires")
	var guardian := CrewTraits.create_runtime(&"reisen", registry.get_card(&"reisen").traits)
	var room := flood.get_compartment_at(cell)
	var threshold := flood.get_compartment_effective_power_trip_threshold_pct(room.id)
	CrewTraits.sync_stat_aura(guardian, cell, flood)
	_check(is_equal_approx(CrewTraits.reset_seconds(guardian, cell, flood, 2.4), 2.4 / 1.12)
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(room.id), threshold + 10),
		"Reisen improves reset and raises only the local trip threshold")
	CrewTraits.clear_stat_aura(guardian, flood)
	_check(is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(room.id), threshold), "Reisen threshold clears")
	var surge := CrewTraits.create_runtime(&"seija", registry.get_card(&"seija").traits)
	_check(is_equal_approx(CrewTraits.work_rate(surge, cell, flood, &"repair", 1.0), 1.0), "Seija has no dry surge")
	flood.set_level_at(cell, 70.0)
	_check(is_equal_approx(CrewTraits.work_rate(surge, cell, flood, &"repair", 1.0), 1.12)
		and is_equal_approx(CrewTraits.work_rate(surge, cell, flood, &"bail", 1.0), 1.08), "Seija surges in dangerous water")
	flood.set_level_at(cell, 0.0)
	_check(is_equal_approx(CrewTraits.work_rate(surge, cell, flood, &"repair", 1.0), 1.0), "Seija surge clears")
	var synergy := SynergySystem.new()
	var stack := flood.get_stat_modifier_stack()
	_check(synergy.load_cards() and synergy.cards.size() == Baseline.count("synergies"), "47 synergy cards load")
	for id: String in PAIRS:
		var source := StringName("synergy:" + id)
		var members: Array = PAIRS[id][0]
		var stats: Array = PAIRS[id][1]
		if id == "pair_satorikoishi":
			stats = [FloodSystem.leak_inflow_rate_stat_key(room.id), ShipPhysics.wave_key(room.id)]
		synergy.rebuild(registry, members, flood, ops.physics, false)
		if id == "pair_reimuseija":
			_check(stats.all(func(key: String) -> bool: return not stack.has_modifier(source, key)), "night pair stays dormant by day")
		synergy.rebuild(registry, members, flood, ops.physics, true)
		_check(stats.all(func(key: Variant) -> bool: return stack.has_modifier(source, StringName(key))), "both modifiers registered " + id)
		if id == "pair_satorikoishi":
			_check(is_equal_approx(stack.evaluate(0.0, &"power_trip_threshold_pct"), 5.0)
				and is_equal_approx(stack.evaluate(1.0, &"hull_damage_taken_mult"), 0.96),
				"Komeiji sisters also activate mansion sisters and chireiden tiers")
		synergy.rebuild(registry, members.slice(0, 1), flood, ops.physics, true)
		_check(stats.all(func(key: Variant) -> bool: return not stack.has_modifier(source, StringName(key))), "modifiers removed " + id)
	var quartet := &"synergy:tag_mansion_sisters"
	synergy.rebuild(registry, ["remilia", "flandre", "satori", "koishi"], flood, ops.physics, true)
	_check(is_equal_approx(stack.evaluate(0.0, &"power_trip_threshold_pct"), 7.0)
		and is_equal_approx(stack.evaluate(1.0, &"crew.reset_seconds"), 0.92), "quartet reaches four-person tier alongside sister pair and chireiden")
	_check(is_equal_approx(stack.evaluate(1.0, &"hull_damage_taken_mult"), 0.96)
		and is_equal_approx(stack.evaluate(0.0, &"power_trip_delay_seconds"), 1.0)
		and is_equal_approx(stack.evaluate(0.0, &"scrap_daily_bonus"), 1.0)
		and is_equal_approx(stack.evaluate(1.0, &"crew.repair_speed"), 1.05)
		and is_equal_approx(stack.evaluate(1.0, &"crew.move_speed"), 1.02), "quartet aggregates chireiden and scarlet mansion")
	synergy.clear_effects()
	_check(not stack.has_modifier(quartet, &"power_trip_threshold_pct")
		and not stack.has_modifier(quartet, &"crew.reset_seconds")
		and not stack.has_modifier(&"synergy:tag_chireiden", &"hull_damage_taken_mult")
		and not stack.has_modifier(&"synergy:tag_scarlet_mansion", &"power_trip_delay_seconds"), "quartet modifiers removed")


func _blueprints() -> void:
	crew.unlock_all_slots()
	game._hud.set_build_tab("special")
	for id: StringName in NEW_CREW:
		var bid := StringName(crew.forms.cards[id].required_block_id)
		var card := ctl.definition_for(bid)
		var button: Button = game._hud.get_special_furniture_button(bid)
		_check(card != null and not card.unlock_quote.is_empty() and button.icon != null and not button.visible,
			"locked blueprint has quote and thumbnail " + str(bid))
		_check(crew.recruit_companion(id), "recruit " + str(id))
		_check(button.visible and game.blueprints.visible and game.blueprints.picture.texture == button.icon
			and game.blueprints.details.get_parsed_text().contains(card.unlock_quote), "unlock modal with quote and thumbnail " + str(bid))
		game.blueprints.confirm.pressed.emit()
		_check(not game.blueprints.visible, "dismiss blueprint " + str(bid))
		if id != &"flandre":
			crew.dismiss_companion(id)
	game._hud.set_build_tab("normal")


func _furniture() -> void:
	game._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	game._economy.add_spirit_jade(10, ScrapEconomy.REASON_EVENT)
	for x in range(8, 15):
		if not ops.has_built_column(0, x):
			_check(ctl._try_expand_deck(Vector2i(x, 8)), "extend test hull %d" % x)
	var flat := BlockCatalog._parse({"id": "wave2_probe_flat", "size": [2, 2]})
	var cross := BlockCatalog._parse({"id": "wave2_probe_cross", "size": [2, 4], "span_decks": true})
	var tall := BlockCatalog._parse({"id": "wave2_probe_tall", "size": [1, 2]})
	_check(ops.furniture_step(flat) == 1 and ops.furniture_step(tall) == 1 and ops.furniture_step(cross) == -1
		and BlockCatalog._parse({"id": "wave2_probe_invalid", "span_decks": 1}) == null,
		"only a boolean span_decks opts in regardless of width or height")
	ctl._catalog[flat.id] = flat
	ctl._catalog[cross.id] = cross
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(cross.id)
	_check(ops.get_built_columns(1).is_empty() and ctl.get_preview_state(BASE).reason == &"two_decks"
		and not ctl.place_at(BASE), "fictional cross-deck card requires a second deck")
	ctl.select_block(flat.id)
	_check(ctl.get_preview_state(BASE).size == Vector2i(2, 2) and ctl.place_at(BASE)
		and grid.get_occupant_at(BASE).row_step == 1, "fictional default card fits on one deck")
	_check(ctl.remove_at(BASE), "clear default fixture")

	ctl.select_block(CABINET)
	var ceiling := BASE + Vector2i.UP
	var preview := ctl.get_preview_state(BASE)
	var upper_hover := ctl.get_preview_state(ceiling)
	_check(preview.origin == ceiling and preview.size == Vector2i(2, 2) and preview.state == BuildController.PreviewState.OK
		and upper_hover.origin == ceiling and upper_hover.state == BuildController.PreviewState.OK,
		"both cabin rows preview the same single-deck square")
	_check(ctl.get_preview_state(Vector2i(14, 8)).reason == &"flat_support", "square cabinet needs two continuous deck columns")
	var blocker := grid.place_occupant(ceiling + Vector2i.RIGHT, Vector2i.ONE, false, 1.0, flat.id, GridModel.SLOT_FLOOR_MAT)
	_check(blocker != GridModel.NO_OCCUPANT and ctl.get_preview_state(BASE).reason == GridModel.REASON_OCCUPIED
		and not ctl.place_at(BASE), "same-deck furniture blocks the square cabinet")
	grid.remove_occupant(blocker)
	var scrap: int = game._economy.get_scrap()
	var jade: int = game._economy.get_spirit_jade()
	var meta := ctl.get_block_meta(CABINET)
	_check(ops.get_built_columns(1).is_empty() and ctl.place_at(BASE) and game._economy.get_scrap() == scrap - meta.cost
		and game._economy.get_spirit_jade() == jade - meta.spirit_jade_cost, "single-deck cabinet charged once")
	var oid := grid.get_occupant_id_at(BASE)
	if oid == GridModel.NO_OCCUPANT:
		return
	var footprint := [BASE, BASE + Vector2i.RIGHT, ceiling, ceiling + Vector2i.RIGHT]
	_check(footprint.all(func(cell: Vector2i) -> bool: return grid.get_occupant_id_at(cell) == oid)
		and grid.get_occupant(oid).row_step == 1 and not grid.is_occupied(MID), "four cells on the same deck share one ID")
	var expected := Rect2(Vector2(ceiling) * grid.cell_size, Vector2(128, 128))
	var visual: BlockVisual = game._view._visuals[oid]
	_check(_furniture_rect(oid) == expected and visual.ornament == null and visual._art_sprite.texture.get_size() == Vector2(256, 256)
		and visual._art_sprite.scale == Vector2(0.5, 0.5) and visual.is_art_shown(), "square current artwork is drawn at 128×128")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	for cell: Vector2i in footprint:
		var remove_preview := ctl.get_preview_state(cell)
		_check(remove_preview.origin == ceiling and remove_preview.size == Vector2i(2, 2)
			and ctl._removal_info_at(cell).occupant_ids == [oid], "removal hits single-deck square at " + str(cell))
	_check(ctl._removal_info_at(ceiling + Vector2i.UP).occupant_ids.is_empty(), "removal stops at the cabin ceiling")
	var slot := SAVE.new(path)
	_check(slot.write(game.export_state()) == OK and game.debug_panel.save_snapshot(path + ".debug"), "write formal and F1 slots")
	_check(ctl.remove_at(ceiling + Vector2i.RIGHT) and game._economy.get_scrap() == scrap
		and game._economy.get_spirit_jade() == jade and not game._view.has_block_visual(oid), "top row removal refunds once")
	_check(footprint.all(func(cell: Vector2i) -> bool: return not grid.is_occupied(cell)), "all four cells released")
	var undo := InputEventKey.new()
	undo.keycode = KEY_Z
	undo.ctrl_pressed = true
	undo.pressed = true
	get_viewport().push_input(undo)
	_check(grid.get_occupant_id_at(ceiling + Vector2i.RIGHT) == oid
		and game._economy.get_scrap() == scrap - meta.cost and _furniture_rect(oid) == expected, "Ctrl+Z restores one square instance")
	_check(ctl.request_undo() and not grid.is_occupied(BASE) and game._economy.get_scrap() == scrap, "undo placement restores economy")
	var disk := slot.read()
	_check(disk.error == OK and game.import_state(disk.state) and grid.get_occupant_id_at(ceiling + Vector2i.RIGHT) == oid
		and _furniture_rect(oid) == expected and game._economy.get_spirit_jade() == jade - meta.spirit_jade_cost,
		"formal save rebuilds the square footprint and economy")
	_check(not game.blueprints.visible, "restoring the owner's roster does not replay the unlock modal")
	_check(ctl.remove_at(BASE) and game._economy.get_scrap() == scrap and game._economy.get_spirit_jade() == jade,
		"bottom row removal refunds once")
	_check(game.debug_panel.load_snapshot(path + ".debug") and grid.get_occupant_id_at(ceiling + Vector2i.RIGHT) == oid
		and _furniture_rect(oid) == expected, "F1 restores the same square")
	_check(ctl._try_build_upper_deck(Vector2i(12, 6)) and ctl._try_build_ladder(Vector2i(12, 7))
		and ctl._try_build_upper_deck(MID + Vector2i.RIGHT) and ctl._try_build_upper_deck(MID),
		"build the second deck directly over the placed cabinet")
	_check(grid.get_occupant_id_at(BASE) == oid and not grid.is_occupied(MID) and _furniture_rect(oid) == expected
		and ops.has_floor_below(MID), "new deck and cabinet keep separate envelopes")
	_check(ctl.remove_at(BASE), "clear cabinet for legacy and pillar checks")
	_legacy_cabinet_layout(flat, expected)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(PILLAR)
	_check(ctl.place_at(BASE) and grid.get_occupant_id_at(ceiling) == grid.get_occupant_id_at(BASE), "single story pillar")
	var post := _furniture_rect(grid.get_occupant_id_at(BASE))
	_check(is_equal_approx(post.size.x, grid.cell_size * 0.86) and post.size.y == 2 * grid.cell_size and post.end.y == expected.end.y - CabinEdgesView.FLOOR_SURFACE_INSET,
		"single story pillar")
	_check(ctl.remove_at(ceiling), "remove pillar through head cell")
	_check(ops.apply_build_upper_deck(1, 9) and ops.apply_build_upper_deck(2, 12) and ops.apply_build_ladder(Vector2i(12, 5))
		and ops.apply_build_upper_deck(2, 11) and ops.apply_build_upper_deck(2, 10) and ops.apply_build_upper_deck(2, 9), "third deck supports fictional 2×2 fixture")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(cross.id)
	_check(ctl.get_preview_state(MID).origin == TOP + Vector2i.UP and ctl.get_preview_state(MID).size == Vector2i(2, 4)
		and ctl.place_at(MID), "fictional declared cross-deck card works above the first deck")
	var fx := grid.get_occupant_id_at(MID)
	_check(fx != GridModel.NO_OCCUPANT and grid.get_occupant_id_at(TOP + Vector2i.RIGHT) == fx
		and grid.is_occupied(TOP + Vector2i.DOWN), "continuous footprint")
	_check(ctl.remove_at(TOP + Vector2i.DOWN), "cross-deck visual hitbox can remove the fictional instance")
	ctl._catalog.erase(flat.id)
	ctl._catalog.erase(cross.id)


func _legacy_cabinet_layout(flat: BlockDefinition, expected: Rect2) -> void:
	var legacy_id := grid.place_occupant(BASE, Vector2i(2, 2), true, 0.0, CABINET,
		GridModel.SLOT_FLOOR_SOLID, [], (MID - BASE).y)
	if legacy_id == GridModel.NO_OCCUPANT:
		_check(false, "prepare existing cross-deck cabinet snapshot")
		return
	var archived: Dictionary = game.export_state()
	var blocker_cell := BASE + Vector2i(1, -1)
	var blocker := grid.place_occupant(blocker_cell, Vector2i.ONE, false, 1.0, flat.id)
	var obstructed: Dictionary = game.export_state()
	_check(blocker != GridModel.NO_OCCUPANT and game.import_state(obstructed)
		and grid.get_occupant_id_at(MID) == legacy_id and grid.get_occupant_id_at(blocker_cell) == blocker,
		"obstructed old snapshot preserves both instances without overlap")
	_check(game.import_state(archived) and grid.get_occupant_id_at(blocker_cell) == legacy_id
		and not grid.is_occupied(MID) and _furniture_rect(legacy_id) == expected,
		"unobstructed old snapshot migrates the cabinet to its lower deck with the same ID")
	_check(ctl.remove_at(blocker_cell), "remove migrated cabinet from its upper row")


func _furniture_rect(id: int) -> Rect2:
	var visual: BlockVisual = game._view._visuals.get(id)
	if visual == null:
		return Rect2()
	if visual.ornament != null:
		return Rect2(visual.position + visual.ornament.position, visual.ornament.extent)
	var sprite := visual._art_sprite
	return Rect2(visual.position + sprite.position, sprite.texture.get_size() * sprite.scale) if sprite != null else Rect2()


func _furniture_art_audit() -> void:
	var signatures := CardLoader.load_card_entries(BlockCatalog.SIGNATURE_DIR)
	var general := CardLoader.load_card_entries(BlockCatalog.GENERAL_DIR)
	var manifest := ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
	_check(signatures.errors.is_empty() and general.errors.is_empty() and signatures.cards.size() == Baseline.count("crews")
		and general.cards.size() == 7, "audit all twenty-one signature and seven general furniture cards")
	game._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	game._economy.add_spirit_jade(30, ScrapEconomy.REASON_EVENT)
	game._hud.set_build_tab("special")
	for raw: Dictionary in signatures.cards:
		var id := StringName(raw.id)
		var card := ctl.definition_for(id)
		if card.hide_from_build_bar:
			_check(game._hud.get_special_furniture_button(id) == null and game._crew_art.get_texture(card.art_key) != null,
				"legacy card stays loadable with its original sprite " + str(id))
			continue
		var owner := card.owner_crew_id
		var recruited := not crew.is_onboard(owner)
		if recruited:
			_check(crew.recruit_companion(owner), "unlock owner of " + str(id))
		if not game.blueprints.visible:
			game.blueprints.recruited(owner, false)
		var button: Button = game._hud.get_special_furniture_button(id)
		var texture: Texture2D = game._crew_art.get_texture(card.art_key)
		_check(texture != null and texture.get_size() == Vector2(card.size) * 128, "signature PNG registration and dimensions " + str(id))
		var found := false
		while game.blueprints.visible:
			found = found or game.blueprints.picture.texture == texture
			game.blueprints.confirm.pressed.emit()
		_check(button.icon == texture and found, "drawer and unlock modal use the same signature PNG " + str(id))
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(id)
		var cell := _available_deck_cell()
		var seams: Array[Vector2i] = []
		for dy in range(GridModel.ROWS_PER_DECK, card.size.y, GridModel.ROWS_PER_DECK):
			for dx in card.size.x:
				var seam := cell + Vector2i(dx, -dy)
				if grid.open_floors.has(seam):
					ctl._try_toggle_floor(seam)
				_check(ops.has_floor_below(seam) and game._view.has_floor_beam_at(seam),
					"solid before installation %s %s" % [id, seam])
				seams.append(seam)
		_check(cell != Vector2i(-1, -1) and ctl.place_at(cell), "place signature in the ship " + str(id))
		_audit_world_furniture(grid.get_occupant_id_at(cell), id, texture, true)
		for seam in seams:
			_check(grid.open_floors.has(seam) and not game._view.has_floor_beam_at(seam)
				and ops.check_floor_toggle(seam) == &"crossing_floor", "internal seam cleared and locked %s %s" % [id, seam])
		_check(ctl.remove_at(cell), "remove audited signature " + str(id))
		for seam in seams:
			_check(grid.open_floors.has(seam) and ctl._try_toggle_floor(seam)
				and game._view.has_floor_beam_at(seam), "manual floor restoration %s %s" % [id, seam])
		# This independent art audit exercises every card on a fresh ledger.
		grid.permanent_run_exclusive_locks.clear()
		if recruited:
			crew.dismiss_companion(owner)
	for raw: Dictionary in general.cards:
		var id := StringName(raw.id)
		var card := ctl.definition_for(id)
		var png: String = manifest.general_furniture.get(card.art_key, "")
		var texture: Texture2D
		if ResourceLoader.exists(png, "Texture2D"):
			texture = load(png)
		_check(not png.is_empty() and (texture == null or texture.get_size() == Vector2(card.size) * 128),
			"general asset registration and optional PNG dimensions " + str(id))
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(id)
		var cell := _available_card_cell(card)
		_check(cell != Vector2i(-1, -1) and ctl.place_at(cell), "place general furniture in the ship " + str(id))
		_audit_world_furniture(grid.get_occupant_id_in_slot(cell, card.slot_layer), id, texture, false)
		_check(ctl.remove_at(cell), "remove audited general furniture " + str(id))


func _available_deck_cell() -> Vector2i:
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var cell := Vector2i(x, deck.floor_row)
			if not grid.is_occupied(cell) and ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)


func _available_card_cell(card: BlockDefinition) -> Vector2i:
	if card.placement_zone.has("indoor"):
		return _available_deck_cell()
	if card.placement_zone.has("roof"):
		for cell: Vector2i in ops.get_roof_cells():
			if not grid.is_occupied(cell) and ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	if card.placement_zone.has("external_mount"):
		for cell: Vector2i in ops.get_external_mount_slots():
			if not grid.is_occupied(cell) and ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	if card.placement_zone.has("cantilever"):
		for cell: Vector2i in ops.get_buildable_cantilever_cells():
			if not grid.is_occupied(cell) and ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)


func _audit_world_furniture(oid: int, id: StringName, texture: Texture2D, signature: bool) -> void:
	var visual: BlockVisual = game._view._visuals.get(oid)
	if visual == null or (visual.ornament == null and visual._art_sprite == null):
		_check(false, "world visual exists " + str(id))
		return
	var art: Node2D = visual.ornament if visual.ornament != null else visual._art_sprite
	var drawn_texture: Texture2D = art.texture
	var extent: Vector2 = art.extent if visual.ornament != null else drawn_texture.get_size() * art.scale
	_check(visual.block_id == id and art.is_visible_in_tree() and visual.is_art_shown() and extent.x > 0 and extent.y > 0
		and art.z_index == Z_LAYER.facility(ctl.definition_for(id)) and art.z_index >= Z_LAYER.STRUCTURE_BACK and art.z_index <= Z_LAYER.PORTAL
		and art.z_index < Z_LAYER.LEAK_DECAL and art.z_index < CompanionActor.BODY_Z_INDEX
		and art.z_index < game.sea.front.z_index, "visible world visual in the furniture layer " + str(id))
	_check(drawn_texture == texture and (texture != null if signature else visual.ornament != null)
		and not game._view._art_block_sprites.has(oid) and not visual._rect.visible
		and (visual.ornament == null or visual._art_sprite == null), "exactly one world visual with the selected art " + str(id))
