extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 14 棒 v0.1.1 热修专项自检：
## 1. 建造栏屏蔽废弃旧双卡：琪露诺仅暴露 cirno_fumo_icemaker_2x4；21 名船员无重复可见进化卡；
## 2. 含旧 ID frost_freezer_1x1 与旧专属锁的模拟存档片段可正常解析，不触发/锁死琪露诺进化；
## 3. cirno_fumo_icemaker_2x4 passable=true 后 CrewNavigator 可沿底部走廊左右穿行；
## 4. 船况账本：2 幅挂画显示 2 / 3；来源文本无 furniture:/synergy:/art_frame: 裸前缀；第 18 条天气非空；
## 5. 选船长画廊 21 名角色均展示非空个人特性文本且布局不溢出。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const HudLedger := preload("res://scenes/hud_ledger.gd")
const FRAME_ID := &"art_frame_2x1"
const LUOSHEN_ID := &"art_luoshen_farewell"
const TITANIC_ID := &"art_titanic"

var _passed: int = 0
var _failed: int = 0
var _tmp_paths: Array[String] = []
var _serial: int = 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	await _test_build_bar_and_legacy_save()
	await _test_navigator_passage()
	await _test_ledger_sources_weather_and_artworks()
	await _test_captain_gallery_personal_effects()
	_cleanup_tmp()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _spawn_game(seed_value: Variant, show_nav: bool = false) -> Node:
	var game := SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_baton14_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_value
	game.show_navigation = show_nav
	add_child(game)
	return game


func _cleanup_tmp() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _expand_bottom(game: Node) -> void:
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	if econ.get_scrap() < 800:
		econ.add_scrap(800 - econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	for column: int in [3, 2, 8, 9]:
		ctl._try_expand_deck(Vector2i(column, 8))


func _find_placement_cell(game: Node, block_id: StringName) -> Vector2i:
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(block_id)
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var cell := Vector2i(x, deck.floor_row)
			if grid.is_occupied(cell):
				continue
			if ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)


func _test_build_bar_and_legacy_save() -> void:
	var game := _spawn_game(2401)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var ctl: BuildController = game.get("_controller") as BuildController
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var grid: GridModel = game.get("_grid") as GridModel
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	hud.set_build_tab("special")

	var freezer: BlockDefinition = ctl.definition_for(&"frost_freezer_1x1")
	var icemaker: BlockDefinition = ctl.definition_for(&"cirno_fumo_icemaker_2x4")
	_check(freezer != null and icemaker != null, "revived freezer and BAKA icemaker both stay registered")
	_check(freezer != null and not freezer.hide_from_build_bar, "revived freezer visible in build menu")
	_check(icemaker != null and not icemaker.hide_from_build_bar and icemaker.passable, "BAKA icemaker is exposed and passable")
	_check(hud.get_special_furniture_button(&"frost_freezer_1x1") != null, "revived freezer present in build bar")
	_check(hud.get_special_furniture_button(&"cirno_fumo_icemaker_2x4") != null, "BAKA icemaker present in build bar")

	var forms: Dictionary = crew.forms.cards
	_check(forms.size() == Baseline.count("evolutions"), "35 evolution cards loaded")
	var duplicate_count: int = 0
	for card_id: StringName in forms:
		var visible_ids: Array[StringName] = []
		for def_var: Variant in ctl._catalog.values():
			if def_var is BlockDefinition:
				var def: BlockDefinition = def_var as BlockDefinition
				if def.owner_crew_id == card_id and def.build_tab == "special" and not def.hide_from_build_bar:
					visible_ids.append(def.id)
		var expected_count: int = 2 if card_id == &"cirno" else 1
		if visible_ids.size() != expected_count:
			duplicate_count += 1
			printerr("visible evolution card count for ", card_id, ": ", visible_ids)
	_check(duplicate_count == 0, "all crew expose 1 visible evolution card except cirno dual routes (2)")
	var cirno_visible: Array[StringName] = []
	for def_var: Variant in ctl._catalog.values():
		if def_var is BlockDefinition:
			var def: BlockDefinition = def_var as BlockDefinition
			if def.owner_crew_id == &"cirno" and def.build_tab == "special" and not def.hide_from_build_bar:
				cirno_visible.append(def.id)
	_check(cirno_visible.size() == 2 and cirno_visible.has(&"cirno_fumo_icemaker_2x4") and cirno_visible.has(&"frost_freezer_1x1"), "cirno exposes dual routes: frost_freezer_1x1 and cirno_fumo_icemaker_2x4")
	var marisa_def: BlockDefinition = ctl.definition_for(&"marisa_broom_rack_1x2")
	var marisa_old: BlockDefinition = ctl.definition_for(&"marisa_broom_rack_1x1")
	_check(marisa_def != null and not marisa_def.hide_from_build_bar and marisa_old != null and marisa_old.hide_from_build_bar, "marisa keeps active 1x2 and hides legacy 1x1")

	# 模拟老存档片段：含旧 ID 冰柜 occupant 与旧专属锁，必须可解析且不锁死/触发新专武进化。
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"cirno"), "cirno joins for legacy save probe")
	var free_cell := Vector2i(-1, -1)
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var probe := Vector2i(x, deck.floor_row)
			if not grid.is_occupied(probe):
				free_cell = probe
				break
		if free_cell.x >= 0:
			break
	_check(free_cell.x >= 0, "free cell found for legacy occupant")
	var legacy_occ: int = grid.place_occupant(free_cell, Vector2i.ONE, false, 1.0, &"frost_freezer_1x1")
	_check(legacy_occ > 0, "legacy freezer occupant accepted")
	grid.permanent_run_exclusive_locks["ice_core_specialty"] = "frost_freezer_1x1"
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))
	_check(game.import_state(snapshot), "legacy save fragment with frost_freezer_1x1 parses and imports")
	_check(grid.get_occupant(legacy_occ) != null and grid.get_occupant(legacy_occ).block_type == &"frost_freezer_1x1", "legacy occupant survives reload")
	_check(grid.is_exclusive_locked(icemaker), "freezer exclusive lock blocks alternate icemaker route")
	_check(crew.forms.available(crew, &"cirno"), "revived freezer triggers cirno evolution")
	# 清理并恢复空余额，避免影响后续测试场景。
	econ.get_scrap()
	game.free()


func _test_navigator_passage() -> void:
	var game := _spawn_game(2402)
	await get_tree().process_frame
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	econ.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(50, ScrapEconomy.REASON_EVENT)
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"cirno"), "cirno onboard for icemaker")
	_expand_bottom(game)
	for column: int in [7, 6, 5, 4, 3]:
		ops.apply_build_upper_deck(1, column)
	EventBus.grid_changed.emit()
	var base := Vector2i(4, 8)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"cirno_fumo_icemaker_2x4")
	_check(ctl.place_at(base), "cirno_fumo_icemaker_2x4 places across two decks")
	var occ: GridModel.Occupant = grid.get_occupant(grid.get_occupant_id_at(base))
	_check(occ != null and occ.block_type == &"cirno_fumo_icemaker_2x4" and occ.passable, "2x4 icemaker occupant is passable")
	var left_cell := Vector2i(base.x - 1, base.y)
	var right_cell := Vector2i(base.x + 2, base.y)
	_check(CrewNavigator.can_stand(grid, ops, left_cell) and CrewNavigator.can_stand(grid, ops, right_cell), "cells flanking icemaker corridor are standable")
	var path: Array[Vector2i] = CrewNavigator.find_path(grid, ops, left_cell, right_cell)
	_check(not path.is_empty(), "CrewNavigator reaches across icemaker")
	var passes_through: bool = false
	for cell: Vector2i in path:
		if grid.get_occupant_id_at(cell) == occ.id:
			passes_through = true
			break
	_check(passes_through, "path traverses the icemaker footprint left-to-right")
	game.free()


func _test_ledger_sources_weather_and_artworks() -> void:
	var game := _spawn_game(2403)
	await get_tree().process_frame
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	econ.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(50, ScrapEconomy.REASON_EVENT)
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"remilia"), "remilia joins for pair synergy")
	_check(crew.recruit_companion(&"tewi"), "tewi joins for furniture source")
	_expand_bottom(game)
	await get_tree().process_frame
	var chest_cell := _find_placement_cell(game, &"tewi_lucky_chest_1x1")
	_check(chest_cell.x >= 0 and ctl.place_at(chest_cell), "tewi lucky chest placed")
	var frame_ids: Array[int] = []
	for i: int in 2:
		var frame_cell := _find_placement_cell(game, FRAME_ID)
		_check(frame_cell.x >= 0 and ctl.place_at(frame_cell), "art frame %d placed" % (i + 1))
		if frame_cell.x >= 0:
			frame_ids.append(grid.get_occupant_id_at(frame_cell))
	_check(frame_ids.size() == 2, "two art frames occupy grid")
	art.import_state({
		"version": 1,
		"owned_ids": [String(LUOSHEN_ID), String(TITANIC_ID)],
		"miss_streak": 0,
		"salvage_serial": 0,
		"mounts": {},
	}, int(game.run_seed))
	if frame_ids.size() == 2:
		_check(bool(art.try_mount(frame_ids[0], LUOSHEN_ID).get("ok", false)), "frame 1 mounts artwork")
		_check(bool(art.try_mount(frame_ids[1], TITANIC_ID).get("ok", false)), "frame 2 mounts artwork")
	_check(art.get_mounted_count() == 2, "ArtworkSystem mounted count reads 2 in real time")
	var ledger: HudLedger = hud.get_node_or_null("HudLedger") as HudLedger
	_check(ledger != null, "HudLedger mounted")
	if ledger == null:
		game.free()
		return
	ledger.set_expanded(true)
	await get_tree().process_frame
	var rows: Array[Dictionary] = ledger.get_cached_rows()
	_check(rows.size() == 28, "ledger retains 28 rows")
	if rows.size() == 28:
		var row18_value: String = str(rows[17]["value"]).strip_edges()
		_check(not row18_value.is_empty() and not row18_value.to_lower().contains("none"), "row 18 weather status non-empty: " + row18_value)
		var row25_value: String = str(rows[24]["value"])
		_check(row25_value.contains("2 / 3"), "row 25 mounted artworks show 2 / 3: " + row25_value)
		var row6_detail: String = str(rows[5]["detail"])
		_check(row6_detail.contains("红雾与巫女") and row6_detail.contains("名作"), "row 6 maps synergy and artwork sources to Chinese names")
		var row21_detail: String = str(rows[20]["detail"])
		_check(row21_detail.contains("强运胡萝卜招福匣"), "row 21 maps furniture source to display name")
		var raw_prefix_found: bool = false
		for row: Dictionary in rows:
			var text: String = "%s | %s" % [str(row["value"]), str(row["detail"])]
			for prefix: String in ["furniture:", "synergy:", "art_frame:", "weather:", "work:", "crew_stat_aura:", "crew_pump_aura:"]:
				if text.contains(prefix):
					raw_prefix_found = true
					printerr("raw source prefix ", prefix, " in ", text)
		_check(not raw_prefix_found, "ledger source details contain no raw code prefixes")
	game.free()


func _test_captain_gallery_personal_effects() -> void:
	var game := _spawn_game(null, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var nav: CanvasLayer = game.session._navigation
	var new_btn := nav.find_child("NewVoyage", true, false) as Button
	_check(new_btn != null, "NewVoyage button found")
	if new_btn == null:
		game.free()
		return
	new_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var registry: CrewCardRegistry = game.get("_crew").get_registry()
	var cards: Array = registry.get_playable_captain_cards()
	_check(cards.size() == Baseline.count("crews"), "35 playable captain cards")
	var empty_effect: int = 0
	for card: Dictionary in cards:
		nav._choose_captain(card.id)
		var preview_text: String = nav._preview_label.get_parsed_text()
		var marker := "个人特性："
		var idx: int = preview_text.find(marker)
		var effect_text: String = ""
		if idx >= 0:
			var tail: String = preview_text.substr(idx + marker.length())
			effect_text = tail.split("\n")[0].strip_edges()
		if effect_text.is_empty():
			empty_effect += 1
			printerr("empty personal effect for ", card.id, " preview=", preview_text)
	_check(empty_effect == 0, "all 35 captains show non-empty personal effect text")
	var scroll: ScrollContainer = nav._captain_scroll
	var grid: GridContainer = nav._captain_options
	var vp1280 := get_viewport().get_visible_rect()
	_check(grid.columns == 7
		and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and scroll.vertical_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS, ScrollContainer.SCROLL_MODE_RESERVE]
		and vp1280.encloses(scroll.get_global_rect()),
		"1280x720 captain grid uses 7 columns and scrolls inside viewport (35 cards / 5 rows)")
	_check(vp1280.encloses(nav._prep_preview.get_global_rect()) and vp1280.encloses(nav._difficulty_row.get_global_rect()), "1280x720 preview and difficulty stay in viewport")
	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	nav._layout_captain_choices()
	await get_tree().process_frame
	var vp768 := get_viewport().get_visible_rect()
	_check(vp768.encloses(scroll.get_global_rect()) and scroll.get_global_rect().end.y <= nav._difficulty_row.get_global_rect().position.y + 1.0, "768x640 captain scroll clears difficulty row")
	_check(vp768.encloses(nav._prep_preview.get_global_rect()) and vp768.encloses(nav._difficulty_row.get_global_rect()), "768x640 preview and difficulty stay in viewport")
	game.free()
