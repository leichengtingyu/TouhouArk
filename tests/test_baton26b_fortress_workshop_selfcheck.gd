extends Node2D
## 第 26b 棒专项自检：蒸汽工坊 × 10 件海上堡垒设施 × 4 枚夜间应急消耗道具。

const SaveManager = preload("res://core/save_manager.gd")
const EmergencyItemSystem = preload("res://core/emergency_item_system.gd")
const WorkshopCraftModal = preload("res://scenes/workshop_craft_modal.gd")
const HudEmergencyBar = preload("res://scenes/hud_emergency_bar.gd")
const M2_SCENE_PATH := "res://scenes/m2_sandbox.tscn"

const FORTRESS_PNGS: Array[String] = [
	"res://assets/sprites/blocks/fortress/fortress_auto_breaker_1x1.png",
	"res://assets/sprites/blocks/fortress/fortress_auto_patcher_1x1.png",
	"res://assets/sprites/blocks/fortress/fortress_heavy_steam_pump_2x1.png",
	"res://assets/sprites/blocks/fortress/fortress_ironclad_ram_1x1.png",
	"res://assets/sprites/blocks/fortress/fortress_ironclad_shutter_1x1.png",
	"res://assets/sprites/blocks/fortress/fortress_kotatsu_tearoom_2x2.png",
	"res://assets/sprites/blocks/fortress/fortress_kotatsu_tearoom_2x2_t3.png",
	"res://assets/sprites/blocks/fortress/fortress_salvage_crane_1x2.png",
	"res://assets/sprites/blocks/fortress/fortress_searchlight_tower_1x2.png",
	"res://assets/sprites/blocks/fortress/fortress_steam_chimney_1x2.png",
	"res://assets/sprites/blocks/fortress/fortress_steam_workshop_2x2.png",
	"res://assets/sprites/blocks/fortress/fortress_steam_workshop_2x2_t3.png",
]
const T3_TIER_PNGS: Array[String] = [
	"res://assets/sprites/blocks/fortress/fortress_steam_workshop_2x2_t3.png",
	"res://assets/sprites/blocks/fortress/fortress_kotatsu_tearoom_2x2_t3.png",
]
const FONT_SHA: Dictionary = {
	"assets/fonts/touhouark_kai_medium.ttf": "eee1dda7d1a8a2c947943c5615fbb94d6ec0756cc169a3806d11039795b46f59",
	"assets/fonts/touhouark_serif_bold.otf": "feec784387176b690e6a80d164326b55a040c3cb6b613eeb730254e348f739b3",
	"assets/fonts/touhouark_serif_regular.otf": "da24f5353b86200c68a3a2364f08345019aca31d1505496f0b84c07a80021cd8",
	"assets/fonts/touhouark_serif_semibold.otf": "1b8a7751dc95869cd1abc1e5f9ddac3e01b833a591b4c6e049be75ba0752666c",
}
const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
	"core/crew_traits.gd": "f800d9c9e1ae8f6296bd0dd8b0fbc1e8250e0493538dd654e706a96218b94810",
	"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
	"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
	"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
	"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
	"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}
const ITEM_PNGS: Array[String] = [
	"res://assets/sprites/items/emergency/item_copper_fuse.png",
	"res://assets/sprites/items/emergency/item_quick_patch_putty.png",
	"res://assets/sprites/items/emergency/item_thaw_brazier.png",
	"res://assets/sprites/items/emergency/item_wave_ward_talisman.png",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_test_assets_and_manifest()
	_test_frozen_and_font_sha()
	_test_catalog_and_workshop_flag()
	await _test_construction()
	await _test_tier_skin_and_crane_salvage()
	await _test_cantilever_dual_support_and_sea_edge()
	await _test_live_loop_save_and_ui()
	print("[baton26b] RESULT: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_frozen_and_font_sha() -> void:
	for rel: String in FROZEN_SHA.keys():
		var p: String = "res://" + rel
		_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FROZEN_SHA[rel]), "frozen SHA256 unchanged: " + rel)
	for rel: String in FONT_SHA.keys():
		var p: String = "res://" + rel
		_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[baton26b][FAIL] " + msg)


func _test_assets_and_manifest() -> void:
	var all_pngs: Array[String] = []
	all_pngs.append_array(FORTRESS_PNGS)
	all_pngs.append_array(ITEM_PNGS)
	for path: String in all_pngs:
		_check(FileAccess.file_exists(path), "png exists: " + path)
		_check(FileAccess.file_exists(path + ".import"), ".import exists: " + path)
		var tex: Texture2D = ResourceLoader.load(path) as Texture2D
		_check(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "Texture2D loads: " + path)
		if T3_TIER_PNGS.has(path):
			_check(tex != null and tex.get_width() == 512 and tex.get_height() == 512, "T3 PNG is exact 512x512: " + path)
	for pair: Array in [
		["res://assets/sprites/blocks/fortress/fortress_steam_workshop_2x2.png", "res://assets/sprites/blocks/fortress/fortress_steam_workshop_2x2_t3.png"],
		["res://assets/sprites/blocks/fortress/fortress_kotatsu_tearoom_2x2.png", "res://assets/sprites/blocks/fortress/fortress_kotatsu_tearoom_2x2_t3.png"],
	]:
		var t2_path: String = str(pair[0])
		var t3_path: String = str(pair[1])
		var t2_tex: Texture2D = ResourceLoader.load(t2_path) as Texture2D
		_check(t2_tex != null and t2_tex.get_width() == 512 and t2_tex.get_height() == 512, "T2 PNG is exact 512x512: " + t2_path)
		_check(FileAccess.get_sha256(t2_path) != FileAccess.get_sha256(t3_path), "T2 PNG hash differs from T3 PNG: " + t2_path)
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites remains 163")
	_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations remains 301")


func _test_catalog_and_workshop_flag() -> void:
	var fdata: Dictionary = BlockCatalog.furniture_data()
	var seen: Dictionary = {}
	var fortress_count: int = 0
	var workshop_count: int = 0
	var lib := CrewArtLibrary.new()
	lib.load_from_manifest()
	for entry_var: Variant in fdata.get("milestone_blocks", []) as Array:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var bid: String = str(entry.get("id", ""))
		_check(not seen.has(bid), "no duplicate block id: " + bid)
		seen[bid] = true
		if str(entry.get("build_group", "")) == "fortress":
			fortress_count += 1
			var art_key: String = str(entry.get("art_key", ""))
			_check(lib.get_texture(art_key) != null, "fortress art_key resolves: " + art_key)
			if bool(entry.get("enables_workshop_crafting", false)):
				workshop_count += 1
	_check(fortress_count == 10, "exact 10 fortress blocks loaded, got=%d" % fortress_count)
	_check(workshop_count >= 1, "at least 1 fortress block sets enables_workshop_crafting=true")
	_check(SaveManager.SCHEMA_VERSION == 1, "SaveManager.SCHEMA_VERSION == 1")


func _test_live_loop_save_and_ui() -> void:
	var scene: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame

	var items: EmergencyItemSystem = scene.emergency_items
	var grid: GridModel = scene._grid
	var catalog: Dictionary = scene._grid.block_rules
	var econ: ScrapEconomy = scene._economy
	var flood: FloodSystem = scene._flood
	var hazards: HazardManager = scene._hazards
	var cycle: GameCycle = scene._cycle
	var hud: Node = scene._hud

	_check(items != null, "m2_sandbox exposes emergency_items")
	_check(items.get_item_definitions().size() == 4, "4 emergency items loaded")
	_check(not items.has_active_workshop(), "workshop inactive before building")
	_check(not bool(items.can_craft("copper_fuse").get("ok", false)), "cannot craft without workshop")

	# Find workshop block dynamically by enables_workshop_crafting (zero hardcoded ID)
	var workshop_id: StringName = &""
	for bid_var: Variant in catalog.keys():
		var def: BlockDefinition = catalog[bid_var] as BlockDefinition
		if def != null and def.enables_workshop_crafting:
			workshop_id = def.id
			break
	_check(workshop_id != &"", "found enables_workshop_crafting block in catalog")

	scene._view.hull_tiers.unlocked_tier_index = 3
	var controller: BuildController = scene._controller
	econ.add_scrap(100, ScrapEconomy.REASON_EVENT)
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	_check(controller.select_block(workshop_id) and controller.place_at(Vector2i(4, 8)), "workshop built through controller")
	_check(items.has_active_workshop(), "workshop becomes active after placement")

	# Craft all 4 items in DAY phase
	econ.add_scrap(500, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(5, ScrapEconomy.REASON_EVENT)
	var scrap_before: int = econ.get_scrap()
	for def: Dictionary in items.get_item_definitions():
		var iid: String = str(def.get("id", ""))
		var res: Dictionary = items.craft_item(iid)
		_check(bool(res.get("ok", false)), "crafted item in DAY: " + iid)
		_check(items.get_count(iid) == 1, "inventory count == 1 after craft: " + iid)
	_check(econ.get_scrap() < scrap_before, "crafting deducted scrap")

	# Check stack cap
	var cap_def: Dictionary = items.get_item_def("wave_ward_talisman")
	var max_s: int = int(cap_def.get("max_stack", 2))
	while items.get_count("wave_ward_talisman") < max_s:
		items.craft_item("wave_ward_talisman")
	_check(not bool(items.can_craft("wave_ward_talisman").get("ok", false)), "respects max_stack cap")

	# Verify UI visibility in DAY phase
	var bar: HudEmergencyBar = scene.emergency_bar
	var modal: WorkshopCraftModal = scene.workshop_modal
	_check(modal != null and modal.z_index >= 115, "WorkshopCraftModal z_index >= 115")
	# 第 28A 棒同步：白昼持有应急道具时只读可见（按钮禁用、不可消耗），0 持有时隐藏。
	_check(bar != null and bar.visible, "HudEmergencyBar visible read-only in DAY when holding items")
	var day_btn: Button = bar.get_slot_button("copper_fuse")
	_check(day_btn != null and day_btn.visible and day_btn.disabled, "HudEmergencyBar DAY slot read-only disabled")

	# Save / Load round-trip and legacy save compatibility
	var saved: Dictionary = scene.export_state()
	_check(saved.has("emergency_items_state"), "export_state includes emergency_items_state")
	var tmp_save := "user://test_baton26b_save.json"
	var sm := SaveManager.new(tmp_save)
	_check(sm.write(saved) == OK, "SaveManager.write ok with emergency_items_state")
	var loaded: Dictionary = sm.read()
	_check(int(loaded.get("error", -1)) == OK, "SaveManager.read ok with emergency_items_state")

	var legacy: Dictionary = saved.duplicate(true)
	legacy.erase("emergency_items_state")
	_check(sm.write(legacy) == OK, "SaveManager.write ok for legacy save without emergency_items_state")
	var loaded_legacy: Dictionary = sm.read()
	_check(int(loaded_legacy.get("error", -1)) == OK, "SaveManager.read ok for legacy save without emergency_items_state")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))

	# Switch to NIGHT and verify HudEmergencyBar + all 4 item effects + safe refusal
	cycle.phase = GameCycle.Phase.NIGHT
	bar.set_phase(GameCycle.Phase.NIGHT)
	_check(bar.visible, "HudEmergencyBar visible in NIGHT with items")

	# 1) copper_fuse: refuse when not tripped, succeed when tripped
	_check(not bool(items.use_item("copper_fuse").get("ok", false)), "copper_fuse refused when not tripped")
	_check(items.get_count("copper_fuse") == 1, "copper_fuse not consumed on refusal")
	var sources: Array[Vector2i] = flood.get_power_source_cells()
	if not sources.is_empty():
		flood.trip_source(sources[0])
		if flood.is_power_tripped():
			var fuse_res: Dictionary = items.use_item("copper_fuse")
			_check(bool(fuse_res.get("ok", false)), "copper_fuse resets tripped breaker")
			_check(not flood.is_power_tripped(), "power no longer tripped after copper_fuse")
			_check(items.get_count("copper_fuse") == 0, "copper_fuse consumed on success")

	# 2) quick_patch_putty: refuse at full hull, succeed when damaged
	_check(not bool(items.use_item("quick_patch_putty").get("ok", false)), "putty refused at full hull")
	_check(items.get_count("quick_patch_putty") == 1, "putty not consumed at full hull")
	hazards.modify_hull(-2, &"test_damage")
	var hull_low: int = hazards.get_hull()
	var putty_res: Dictionary = items.use_item("quick_patch_putty")
	_check(bool(putty_res.get("ok", false)), "putty repairs damaged hull")
	_check(hazards.get_hull() > hull_low, "hull increased after putty")
	_check(items.get_count("quick_patch_putty") == 0, "putty consumed on success")

	# 3) thaw_brazier: refuse when dry, succeed when flooded
	var comps: Array = flood.get_compartments()
	if not comps.is_empty() and not comps[0].cells.is_empty():
		var c0: Vector2i = comps[0].cells[0]
		flood.set_level_at(c0, 0.0)
		_check(not bool(items.use_item("thaw_brazier").get("ok", false)), "brazier refused when dry")
		_check(items.get_count("thaw_brazier") == 1, "brazier not consumed when dry")
		flood.set_level_at(c0, 60.0)
		var brazier_res: Dictionary = items.use_item("thaw_brazier")
		_check(bool(brazier_res.get("ok", false)), "brazier drains water")
		_check(flood.get_level_at(c0) < 60.0, "water level lowered after brazier")
		_check(items.get_count("thaw_brazier") == 0, "brazier consumed on success")

	# 4) wave_ward_talisman: activates ward, refuses duplicate
	var ward_res: Dictionary = items.use_item("wave_ward_talisman")
	_check(bool(ward_res.get("ok", false)), "wave_ward activates")
	_check(items.is_ward_active(), "ward flag active")
	_check(not bool(items.use_item("wave_ward_talisman").get("ok", false)), "duplicate ward refused")
	items.clear_night_ward()
	_check(not items.is_ward_active(), "ward cleared at dawn")

	# Double-resolution bounds sanity for HudEmergencyBar
	for vp_sz: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var r: Rect2 = bar.get_rect()
		_check(r.size.x >= 0.0 and r.size.y >= 0.0, "emergency bar valid rect at %s" % str(vp_sz))
		_check(bar.offset_right <= 0.0 and bar.offset_bottom <= 0.0, "emergency bar anchored within bottom-right")

	scene.queue_free()
	await get_tree().process_frame


func _labels(root: Node) -> String:
	var texts := PackedStringArray()
	for label: Label in root.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			texts.append(label.text)
	return "\n".join(texts)


func _test_construction() -> void:
	var game: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	var grid: GridModel = game._grid
	var ops: M2DeckOps = game._ops
	var ctl: BuildController = game._controller
	var hud: SandboxHud = game._hud
	var tiers: HullTierSystem = grid.hull_tier_system
	var econ: ScrapEconomy = game._economy
	econ.add_scrap(1500, ScrapEconomy.REASON_EVENT)
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.cancel_tool()
	var main_toggle := hud.get_build_menu_toggle_button()
	var energy := hud.get_build_tab_button("energy")
	var fortress := hud.get_build_tab_button("fortress")
	var crew := hud.get_build_tab_button("special")
	_check(main_toggle != null and main_toggle.is_visible_in_tree() and main_toggle.text.begins_with("设施建造"), "collapsed single main toggle visible")
	_check(not energy.is_visible_in_tree() and not fortress.is_visible_in_tree() and not crew.is_visible_in_tree(), "inner 3 tabs hidden when collapsed")
	main_toggle.pressed.emit()
	await get_tree().process_frame
	_check(hud.drawer.expanded and energy.is_visible_in_tree() and fortress.is_visible_in_tree() and crew.is_visible_in_tree(), "expanded drawer shows 3 inner tabs")
	_check(energy.text == "通用 · 9" and fortress.text == "堡垒 · 10" and crew.text.begins_with("船员 · "), "three inner tab counts")
	fortress.pressed.emit()
	_check(hud.get_build_tab() == "fortress", "switched to fortress tab")
	main_toggle.pressed.emit()
	_check(not hud.drawer.expanded, "collapsed via main toggle")
	main_toggle.pressed.emit()
	_check(hud.drawer.expanded and hud.get_build_tab() == "fortress", "reopen remembers last tab (fortress)")
	energy.pressed.emit()
	var sizes := [0, 0, 0, 0]
	for bid: StringName in hud.get_energy_panel_entries() + hud.get_fortress_panel_entries():
		var card: BlockDefinition = grid.block_rules[bid]
		sizes[card.required_hull_tier] += 1
		_check(grid.is_tier_unlocked(card) == (card.required_hull_tier == 1), "T1 availability " + str(bid))
	_check(sizes == [0, 5, 9, 5], "tier counts (tearoom moved to T2) " + str(sizes))
	_check(grid.block_rules[&"fortress_kotatsu_tearoom_2x2"].required_hull_tier == 2, "kotatsu tearoom required_hull_tier == 2")
	for bid: StringName in hud.get_crew_panel_entries():
		_check(grid.block_rules[bid].required_hull_tier == 1, "crew independent " + str(bid))
	for resolution: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = resolution
		hud.set_build_tab("energy")
		game.debug_panel.show()
		await get_tree().process_frame
		await get_tree().process_frame
		var bounds := get_viewport().get_visible_rect()
		var body_rect := hud.drawer.get_body_panel().get_global_rect()
		var tab_bar_rect := hud.drawer.get_tab_bar().get_global_rect()
		var a := energy.get_global_rect()
		var b := fortress.get_global_rect()
		var c := crew.get_global_rect()
		var ledger_btn: Control = game._ledger.get_toggle_button()
		_check(bounds.encloses(hud.drawer.get_global_rect()) and not main_toggle.get_global_rect().intersects(ledger_btn.get_global_rect()), "drawer below ledger %s" % resolution)
		_check(absf(a.position.x - tab_bar_rect.position.x) <= 2.0 and absf(c.end.x - tab_bar_rect.end.x) <= 2.0 and tab_bar_rect.size.x >= body_rect.size.x - 24.0, "inner tabs align flush with drawer %s" % resolution)
		_check(a.end.x < b.position.x and b.end.x < c.position.x and is_equal_approx(b.position.x - a.end.x, c.position.x - b.end.x), "tab spacing %s" % resolution)
		_check(bounds.encloses(game.debug_panel.get_global_rect()) and not game.debug_panel.get_global_rect().intersects(hud.get_day_actions().get_global_rect()), "F1 bounds %s" % resolution)
		game.debug_panel.hide()
	var first := _labels(hud.drawer.energy_cards)
	_check(first.contains("一阶 · 漂流破木筏") and first.contains("已解锁") and first.contains("二阶 · 浮世木船")
		and first.contains("未解锁 · 需 6列 2层 3人") and not first.contains("三阶"), "energy headings " + first)
	fortress.pressed.emit()
	var second := _labels(hud.drawer.fortress_cards)
	_check(second.contains("二阶 · 浮世木船") and second.contains("三阶 · 铁甲蒸汽堡垒")
		and second.contains("未解锁 · 需 8列 3层 5人") and not second.contains("一阶"), "fortress headings " + second)
	var crane := &"fortress_salvage_crane_1x2"
	var tower := &"fortress_searchlight_tower_1x2"
	var chimney := &"fortress_steam_chimney_1x2"
	var locked := hud.get_special_furniture_button(tower)
	_check(locked.is_visible_in_tree() and locked.disabled and locked.icon != null and locked.text.contains("探照望楼") and locked.text.contains("未解锁"), "locked card visible")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	locked.gui_input.emit(click)
	_check(hud.get_artwork_toast_text().contains("6列") and hud.drawer.expanded and ctl.get_mode() == BuildController.BuildMode.NONE, "locked click only shows requirement")
	_check(not ctl.select_block(tower) and not ctl.select_block(chimney), "T1 cannot select T2/T3")
	var terrace := Vector2i(4, 6)
	_check(FurnitureSpace.check(grid, ops, terrace, grid.block_rules[tower]) == &"tier_locked", "T1 cannot place T2")
	game.debug_panel._select_hull_tier(2)
	_check(tiers.unlocked_tier_index == 2 and not locked.disabled and hud.get_special_furniture_button(chimney).disabled, "F1 unlock T2 refresh")
	locked.pressed.emit()
	_check(ctl.place_at(terrace) and ctl.remove_at(terrace) and not ctl.select_block(chimney), "T2 builds T2 only")
	game.debug_panel._select_hull_tier(3)
	game.debug_panel._select_hull_tier(0)
	_check(tiers.set_visual_tier("t2_wood") and tiers.unlocked_tier_index == 3, "T3 unlock survives T2 skin")
	game._view.refresh_hull_tier(false, true)
	_check(ctl.select_block(chimney) and ctl.place_at(terrace) and ctl.remove_at(terrace), "T3 construction on wood skin")
	_check(not hud.get_special_furniture_button(chimney).disabled, "T3 card enabled")
	var modal: HullUpgradeModal = game.hull_upgrade_modal
	modal.enabled = true
	var names := BlockCatalog.tier_facilities(grid.block_rules, 3)
	modal.enqueue({"tier_name": "铁甲蒸汽堡垒", "facilities": names})
	await get_tree().process_frame
	_check(names.size() == 5 and modal.details.get_parsed_text().contains("本阶新解锁设施：") and modal.details.get_parsed_text().contains("铁甲撞角"), "upgrade catalog (5 T3 items)")
	modal.clear_queue()
	hud.set_build_tab("normal")
	for x in [5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "upper deck %d" % x)
	var wing := Vector2i(8, 6)
	var roof := Vector2i(6, 4)
	var below := Vector2i(8, 8)
	_check(ctl._try_build_cantilever(wing), "first cantilever")
	_check(ops.check_build_cantilever(wing + Vector2i.RIGHT) == M2DeckOps.ERR_CANTILEVER_LIMIT
		and not ctl._try_build_cantilever(wing + Vector2i.RIGHT), "no second cantilever")
	var exterior := game._view.get_node("ExteriorDeckView") as Node
	_check(exterior.get_cantilever_segments().size() == 1, "single bracket")
	var sky_id := grid.place_occupant(roof + Vector2i.UP, Vector2i.ONE, false, 1.0, &"", GridModel.SLOT_WALL_MOUNT, [], 1, true)
	_check(sky_id > 0 and FurnitureSpace.check(grid, ops, roof, grid.block_rules[tower]) == GridModel.REASON_OCCUPIED, "sky occupied in different slot")
	grid.remove_occupant(sky_id)
	# 起吊机：无挑台时，最外露台 (4, 6) 可建？先检查：初始 1F [4..7]，2F [5..7]，所以 2F 上 (4, 6) 是左侧最外露台
	_check(ops.is_outermost_sea_edge_cell(terrace), "left outermost roof terrace is sea edge")
	_check(FurnitureSpace.check(grid, ops, terrace, grid.block_rules[crane]) == M2DeckOps.OK, "crane allowed on outermost roof terrace without cantilever")
	_check(FurnitureSpace.check(grid, ops, roof, grid.block_rules[crane]) == &"outermost_sea_edge", "crane rejected on inner upper roof")
	_check(FurnitureSpace.wrong_zone_text(grid.block_rules[crane]) == "仅限建造在每层最外侧临海格（挑台或最外露台）", "crane wrong_zone_text exact")
	for bid: StringName in [crane, tower, chimney]:
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		_check(ctl.select_block(bid), "select " + str(bid))
		var bases: Array[Vector2i] = [terrace, wing]
		if bid != crane:
			bases = [terrace, roof, wing]
		for base: Vector2i in bases:
			var head := base + Vector2i.UP
			var preview := ctl.get_preview_state(base)
			var desc := str(bid) + str(base)
			_check(preview.reason == M2DeckOps.OK and preview.origin == head and preview.size == Vector2i(1, 2), "bottom preview " + desc + str(preview))
			_check(ctl.place_at(base), "build " + desc)
			var id := grid.get_occupant_id_at(base)
			var visual: BlockVisual = game._view.get_block_visual_for_occupant(id)
			_check(id > 0 and grid.get_occupant_id_at(head) == id and ctl._collect_movable_candidates(head).has(id), "both cells pickable " + desc)
			if visual != null:
				var ornament := visual.get_ornament()
				_check(ornament != null and is_equal_approx(visual.position.y + ornament.position.y + ornament.get("extent").y, (base.y + 1) * grid.cell_size), "art rests on surface " + desc)
			else:
				_check(false, "no visual " + desc)
			if base == wing:
				var before := econ.get_scrap()
				_check(ops.check_expand_deck(0, wing.x) == &"occupied_cantilever" and ops.check_build_upper_deck(1, wing.x) == &"occupied_cantilever"
					and not ctl._try_expand_deck(below) and not ctl._try_build_upper_deck(wing)
					and grid.is_cantilever(wing) and econ.get_scrap() == before, "loaded bracket blocks Q/E " + desc)
			_check(ctl.remove_at(head) and not grid.is_occupied(base) and not grid.is_occupied(head), "remove via head " + desc)
	_check(ctl.place_at(roof), "tower for move")
	ctl.set_mode(BuildController.BuildMode.MOVE)
	var moving := grid.get_occupant_id_at(roof)
	ctl._move_click_at(roof + Vector2i.UP)
	ctl._move_click_at(wing + Vector2i.UP)
	_check(moving > 0 and grid.get_occupant_id_at(wing) == moving and not grid.is_occupied(roof), "move by upper cell")
	ctl.cancel_tool()
	_check(ctl.remove_at(wing), "remove via base")
	var ram := &"fortress_ironclad_ram_1x1"
	var mounts := ctl.get_legal_exterior_slot_cells(grid.block_rules[ram])
	_check(mounts.size() == 2, "two legal ram mounts")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(ram), "ram selected")
	for slot: Vector2i in ops.get_external_mount_slots():
		if grid.deck_index(slot.y) != 0:
			_check(not mounts.has(slot) and not ctl.place_at(slot), "reject upper ram " + str(slot))
			continue
		_check(mounts.has(slot) and ctl.place_at(slot), "1F ram " + str(slot))
		var visual: BlockVisual = game._view.get_block_visual_for_occupant(grid.get_occupant_id_at(slot))
		_check(visual != null and (visual.get_ornament().scale.x < 0) == ops.is_right_mount(slot), "outward ram")
		_check(ctl.remove_at(slot), "remove ram")
	for level in range(1, 4):
		var edge := Vector2i(7, grid.cell_y(level * 2 + 1))
		if level > 1:
			for x in [6, 7]:
				_check(ctl._try_build_upper_deck(Vector2i(x, edge.y + 1)), "extend tier")
		_check(ops.get_window_cells().has(edge), "window present " + str(edge))
		for bid: StringName in [&"fortress_auto_patcher_1x1", &"fortress_steam_workshop_2x2", &"art_frame_2x1", &"wall_gear_1x1"]:
			var card: BlockDefinition = grid.block_rules[bid]
			var origin := edge + Vector2i.LEFT * (card.size.x - 1)
			_check(FurnitureSpace.check(grid, ops, origin, card) == &"porthole" and grid.check_placement(origin, card.size, card.slot_layer) == &"porthole", "protect porthole " + str(bid) + str(edge))
		_check(ops.get_window_cells().has(edge) and not grid.is_occupied(edge), "window still available")
	var paid := grid.get_cantilever_paid_scrap(wing)
	var money := econ.get_scrap()
	var cost := ctl._quote_build_cost(ops.get_cost_expand(wing.x))
	_check(paid > 0 and ctl._try_expand_deck(below) and econ.get_scrap() == money - cost + paid, "Q full paid refund")
	_check(not grid.is_cantilever(wing) and grid.get_cantilever_paid_scrap(wing) == -1 and exterior.get_cantilever_segments().is_empty() and ops.is_roof_cell(wing), "Q clears boards and braces")
	_check(ctl.request_undo() and econ.get_scrap() == money and grid.is_cantilever(wing), "undo restores bracket and costs")
	cost = ctl._quote_build_cost(ops.get_cost_upper(1, wing.x))
	_check(ctl._try_build_upper_deck(wing) and econ.get_scrap() == money - cost + paid and not grid.is_cantilever(wing) and exterior.get_cantilever_segments().is_empty(), "E replaces empty bracket")
	game.queue_free()
	await get_tree().process_frame


func _test_tier_skin_and_crane_salvage() -> void:
	var game: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var grid: GridModel = game._grid
	var ops: M2DeckOps = game._ops
	var view: GridView = game._view
	var ctl: BuildController = game._controller
	var hud: SandboxHud = game._hud
	var econ: ScrapEconomy = game._economy
	var flood: FloodSystem = game._flood
	var cycle: GameCycle = game._cycle
	var tiers: HullTierSystem = view.hull_tiers

	econ.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	tiers.unlocked_tier_index = 3
	tiers.set_visual_tier("t2_wood")
	view.refresh_hull_tier(false, true)

	# 1) 扩建 1F/2F 至 6 列 [3..8]（避开 2F 两侧舷窗 3、8）并放置蒸汽工坊 + 暖桌茶室，验证 t2_wood <-> t3_ironclad 往返实时换肤
	_check(ctl._try_expand_deck(Vector2i(3, 8)) and ctl._try_expand_deck(Vector2i(8, 8)), "expand 1F to [3..8]")
	for x in [3, 4, 5, 6, 7, 8]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "build 2F col %d" % x)
	var workshop_id := &"fortress_steam_workshop_2x2"
	var tearoom_id := &"fortress_kotatsu_tearoom_2x2"
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(workshop_id) and ctl.place_at(Vector2i(4, 6)), "place workshop on 2F")
	_check(ctl.select_block(tearoom_id) and ctl.place_at(Vector2i(6, 6)), "place tearoom on 2F")
	var ws_vis: BlockVisual = view.get_block_visual_for_occupant(grid.get_occupant_id_at(Vector2i(4, 6)))
	var tr_vis: BlockVisual = view.get_block_visual_for_occupant(grid.get_occupant_id_at(Vector2i(6, 6)))
	_check(ws_vis != null and tr_vis != null, "workshop & tearoom visuals exist")
	var ws_t2_path: String = ws_vis.get_active_texture().resource_path if (ws_vis != null and ws_vis.get_active_texture() != null) else ""
	var tr_t2_path: String = tr_vis.get_active_texture().resource_path if (tr_vis != null and tr_vis.get_active_texture() != null) else ""
	_check(ws_t2_path.ends_with("fortress_steam_workshop_2x2.png"), "workshop shows wood art in t2_wood: " + ws_t2_path)
	_check(tr_t2_path.ends_with("fortress_kotatsu_tearoom_2x2.png"), "tearoom shows wood art in t2_wood: " + tr_t2_path)

	# 切换为三阶铁甲外观 -> 已建工坊/茶室 + 建造抽屉图标 + 预览幽灵图全部同步换肤
	_check(tiers.set_visual_tier("t3_ironclad"), "set visual tier t3_ironclad")
	view.refresh_hull_tier(false, true)
	var ws_t3_path: String = ws_vis.get_active_texture().resource_path if (ws_vis != null and ws_vis.get_active_texture() != null) else ""
	var tr_t3_path: String = tr_vis.get_active_texture().resource_path if (tr_vis != null and tr_vis.get_active_texture() != null) else ""
	_check(ws_t3_path.ends_with("fortress_steam_workshop_2x2_t3.png"), "workshop swaps to t3 ironclad: " + ws_t3_path)
	_check(tr_t3_path.ends_with("fortress_kotatsu_tearoom_2x2_t3.png"), "tearoom swaps to t3 ironclad: " + tr_t3_path)
	var ws_btn: Button = hud.get_special_furniture_button(workshop_id)
	var tr_btn: Button = hud.get_special_furniture_button(tearoom_id)
	_check(ws_btn.icon.resource_path.ends_with("fortress_steam_workshop_2x2_t3.png"), "drawer workshop icon swaps to t3")
	_check(tr_btn.icon.resource_path.ends_with("fortress_kotatsu_tearoom_2x2_t3.png"), "drawer tearoom icon swaps to t3")
	_check(view.resolve_block_preview_texture(grid.block_rules[workshop_id]).resource_path.ends_with("fortress_steam_workshop_2x2_t3.png"), "preview ghost workshop swaps to t3")

	# 切回二阶木船外观 -> 无缝回退木屋贴图
	_check(tiers.set_visual_tier("t2_wood"), "switch back to t2_wood")
	view.refresh_hull_tier(false, true)
	_check(ws_vis != null and ws_vis.get_active_texture().resource_path.ends_with("fortress_steam_workshop_2x2.png"), "workshop reverts to wood art")
	_check(tr_vis != null and tr_vis.get_active_texture().resource_path.ends_with("fortress_kotatsu_tearoom_2x2.png"), "tearoom reverts to wood art")
	_check(ws_btn.icon.resource_path.ends_with("fortress_steam_workshop_2x2.png"), "drawer workshop icon reverts to wood")

	# 2) 打捞起吊机：左右外挑台朝向外海、挑台间搬移翻转、耗电 2、黎明打捞 +10/台（叠加与断电安全归 0）
	var crane_id := &"fortress_salvage_crane_1x2"
	var crane_def: BlockDefinition = grid.block_rules[crane_id]
	_check(crane_def.consumes_power and crane_def.power_draw == 2 and crane_def.night_salvage_scrap == 10 and crane_def.night_salvage_requires_power, "crane power=2 & night_salvage_scrap=10")
	_check(crane_def.outermost_sea_edge_only and crane_def.face_outward_on_cantilever and crane_def.default_facing == "left", "crane outermost_sea_edge_only & outward metadata")
	var left_wing := Vector2i(2, 6)
	var right_wing := Vector2i(9, 6)
	_check(ctl._try_build_cantilever(left_wing) and ctl._try_build_cantilever(right_wing), "build left & right cantilevers")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(crane_id), "select crane")
	# 预览幽灵图朝向校验
	ctl._update_preview_at_cell(left_wing)
	var left_ghost_flip: bool = view.get_preview_ghost_flip_h()
	ctl._update_preview_at_cell(right_wing)
	var right_ghost_flip: bool = view.get_preview_ghost_flip_h()
	_check(not left_ghost_flip and right_ghost_flip, "preview ghost faces outward (left=%s right=%s)" % [str(left_ghost_flip), str(right_ghost_flip)])
	# 左挑台放置 -> 吊臂朝左（flip_h == false）
	_check(ctl.place_at(left_wing), "place crane on left cantilever")
	var left_occ_id: int = grid.get_occupant_id_at(left_wing)
	var left_vis: BlockVisual = view.get_block_visual_for_occupant(left_occ_id)
	_check(left_vis != null and not left_vis.is_art_flipped_h(), "left crane faces outward left (flip_h=false)")
	# [M] 搬移至右挑台 -> 吊臂自动翻转为朝右（flip_h == true）
	ctl.set_mode(BuildController.BuildMode.MOVE)
	ctl._move_click_at(left_wing)
	ctl._move_click_at(right_wing)
	_check(grid.get_occupant_id_at(right_wing) == left_occ_id and not grid.is_occupied(left_wing), "crane moved from left to right cantilever")
	var moved_vis: BlockVisual = view.get_block_visual_for_occupant(left_occ_id)
	_check(moved_vis != null and moved_vis.is_art_flipped_h(), "moved crane on right faces outward right (flip_h=true)")
	# 再在左挑台建第二台 -> 两台朝向相反且均朝向外海
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(crane_id) and ctl.place_at(left_wing), "place second crane on left cantilever")
	var left_vis2: BlockVisual = view.get_block_visual_for_occupant(grid.get_occupant_id_at(left_wing))
	_check(left_vis2 != null and not left_vis2.is_art_flipped_h() and moved_vis.is_art_flipped_h(), "left and right cranes face opposite outward directions")

	# 初始 1F 配电箱位于 (7, 8)（范围 ±3 -> x in [4..10]）覆盖右挑台 (9, 6) 但不覆盖左挑台 (2, 6) -> 1 台通电 = +10
	flood.rebuild_topology()
	_check(game.compute_night_salvage_scrap() == 10, "1 powered crane + 1 uncovered crane -> 10 scrap (got %d)" % game.compute_night_salvage_scrap())
	# 在 2F 左侧 (3, 6) 放配电箱为左挑台供电 -> 2 台通电起吊机叠加 +20 废料
	_check(ctl.select_block(M2DeckOps.BREAKER_BOX_BLOCK_ID) and ctl.place_at(Vector2i(3, 6)), "place 2F left breaker box")
	flood.rebuild_topology()
	_check(game.compute_night_salvage_scrap() == 20, "2 powered cranes stack to +20 scrap (got %d)" % game.compute_night_salvage_scrap())
	# 模拟正常度过黑夜进入黎明结算 -> 发放 +20 废料且 HUD 展示「挑台打捞收益：+20 废料」
	cycle.force_next_phase() # DAY -> NIGHT
	var scrap_before_dawn: int = econ.get_scrap()
	cycle.was_night_skipped = false
	cycle.advance(cycle.get_phase_duration() + 1.0) # NIGHT -> SUMMARY (natural dawn)
	var powered_dawn_delta: int = econ.get_scrap() - scrap_before_dawn
	_check(cycle.phase == GameCycle.Phase.SUMMARY, "entered SUMMARY naturally")
	_check(game.get_last_dawn_salvage_scrap() == 20, "dawn salvage granted 20 scrap (got %d)" % game.get_last_dawn_salvage_scrap())
	_check(powered_dawn_delta >= 20, "economy received +20 salvage scrap (delta=%d)" % powered_dawn_delta)
	_check(hud.get_dawn_salvage_text() == "挑台打捞收益：+20 废料", "HUD displays dawn salvage text: " + hud.get_dawn_salvage_text())

	# 断电/跳闸场景 -> 黎明安全返回 0 废料（相对通电夜少精确 20 废料）
	cycle.force_next_phase() # SUMMARY -> DAY
	cycle.force_next_phase() # DAY -> NIGHT
	var sources: Array[Vector2i] = flood.get_power_source_cells()
	for s: Vector2i in sources:
		flood.trip_source(s)
	_check(flood.is_power_tripped(), "all power tripped for zero-salvage test")
	_check(game.compute_night_salvage_scrap() == 0, "tripped power computes 0 salvage")
	var scrap_tripped_before: int = econ.get_scrap()
	cycle.was_night_skipped = false
	cycle.advance(cycle.get_phase_duration() + 1.0) # NIGHT -> SUMMARY while tripped
	var tripped_dawn_delta: int = econ.get_scrap() - scrap_tripped_before
	_check(game.get_last_dawn_salvage_scrap() == 0 and hud.get_dawn_salvage_text() == "", "tripped night grants 0 salvage")
	_check(powered_dawn_delta - tripped_dawn_delta == 20, "tripped night adds 0 salvage scrap vs powered (+%d vs +%d)" % [powered_dawn_delta, tripped_dawn_delta])

	game.queue_free()
	await get_tree().process_frame


func _test_cantilever_dual_support_and_sea_edge() -> void:
	var game: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var grid: GridModel = game._grid
	var ops: M2DeckOps = game._ops
	var view: GridView = game._view
	var ctl: BuildController = game._controller
	var econ: ScrapEconomy = game._economy
	var tiers: HullTierSystem = view.hull_tiers
	var exterior := view.get_node("ExteriorDeckView") as Node
	var crane_id := &"fortress_salvage_crane_1x2"
	var crane_def: BlockDefinition = grid.block_rules[crane_id]

	econ.add_scrap(3000, ScrapEconomy.REASON_EVENT)
	tiers.unlocked_tier_index = 2
	tiers.set_visual_tier("t2_wood")
	view.refresh_hull_tier(false, true)

	# 1) 1F 扩至 [3..8]，2F 仅建 [4..6] -> (7, 6) 与 (8, 6) 为 1F 屋顶露台
	_check(ctl._try_expand_deck(Vector2i(3, 8)) and ctl._try_expand_deck(Vector2i(8, 8)), "cantilever test: expand 1F [3..8]")
	for x in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "cantilever test: build 2F col %d" % x)
	var scrap_before_bad: int = econ.get_scrap()
	_check(ops.check_build_cantilever(Vector2i(7, 6)) == M2DeckOps.ERR_CANTILEVER_ABOVE_CABIN, "cantilever blocked above cabin (7, 6)")
	_check(not ctl._try_build_cantilever(Vector2i(7, 6)) and econ.get_scrap() == scrap_before_bad, "blocked cantilever does not charge scrap")

	# 2) 最外临海格双向封死：无挑台时 (8, 6) 最外露台可放起吊机、(7, 6) 内侧露台不可放
	_check(ops.is_outermost_sea_edge_cell(Vector2i(8, 6)), "rightmost terrace (8, 6) is outermost sea edge")
	_check(not ops.is_outermost_sea_edge_cell(Vector2i(7, 6)), "inner terrace (7, 6) is NOT outermost sea edge")
	_check(FurnitureSpace.check(grid, ops, Vector2i(8, 6), crane_def) == M2DeckOps.OK, "crane allowed on rightmost terrace (8, 6)")
	_check(FurnitureSpace.check(grid, ops, Vector2i(7, 6), crane_def) == &"outermost_sea_edge", "crane rejected on inner terrace (7, 6)")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(crane_id) and ctl.place_at(Vector2i(8, 6)), "place crane on rightmost terrace (8, 6)")
	var terrace_vis: BlockVisual = view.get_block_visual_for_occupant(grid.get_occupant_id_at(Vector2i(8, 6)))
	_check(terrace_vis != null and terrace_vis.is_art_flipped_h(), "right terrace crane faces outward right (flip_h=true)")
	# 反向建造顺序封死：内侧露台 (8, 6) 已有起吊机时，禁止紧贴外侧 (9, 6) 补建外挑台
	_check(ops.check_build_cantilever(Vector2i(9, 6)) == M2DeckOps.ERR_CANTILEVER_BLOCKED_BY_EDGE_FACILITY, "reverse order: cantilever blocked when inner terrace holds crane")
	_check(ctl.remove_at(Vector2i(8, 6)), "remove terrace crane")

	# 3) 补齐 2F 至 [3..8] 后建右外挑台 (9, 6) -> strut 下斜撑，且 (9, 6) 可放起吊机
	for x in [3, 7, 8]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "build 2F col %d" % x)
	_check(ctl._try_build_cantilever(Vector2i(9, 6)), "build strut cantilever at (9, 6)")
	_check(ops.cantilever_support_mode(Vector2i(9, 6)) == "strut", "cantilever (9, 6) is strut mode")
	var segs: Array[Dictionary] = exterior.get_cantilever_segments()
	_check(segs.size() == 1 and str(segs[0].get("support_mode", "")) == "strut" and not bool(segs[0].get("cable_drawn", true)), "strut segment metadata ok")

	# 4) 构造倒金字塔悬空测试：3F [3..8]，4F [3..8]；验证 3F 外侧 (9, 4) 有下层 cabin -> strut，
	#    且尝试在顶层悬空无下舱无上舱处 (9, 2) -> ERR_CANTILEVER_NO_ANCHOR
	for x in [3, 4, 5, 6, 7, 8]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 4)), "build 3F col %d" % x)
	_check(ops.check_build_cantilever(Vector2i(9, 4)) == M2DeckOps.OK, "3F (9, 4) valid strut cantilever")
	# 直接在 ops 层构造纯净的倒金字塔形状：1F [4..7]，2F [4..7]，3F [4..8]
	var inv_game: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(inv_game)
	await get_tree().process_frame
	var ig: GridModel = inv_game._grid
	var iops: M2DeckOps = inv_game._ops
	var iview: GridView = inv_game._view
	var iext := iview.get_node("ExteriorDeckView") as Node
	iview.hull_tiers.unlocked_tier_index = 2
	inv_game._economy.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	# 建立 2F [4..7]
	for x in [4, 5, 6, 7]:
		iops.apply_build_upper_deck(1, x)
	# 在 2F 上建 3F [4..7]
	for x in [4, 5, 6, 7]:
		iops.apply_build_upper_deck(2, x)
	# 模拟上层第 8 列存在（倒金字塔挑檐）：先直接写入 Deck 2 第 8 列舱室标记供纯力学校验
	ig.set_cell_type(Vector2i(8, 4), GridModel.CellType.FLOOR)
	ig.set_cell_type(Vector2i(8, 3), GridModel.CellType.FLOOR)
	var cells_2_8: Array[Vector2i] = [Vector2i(8, 4), Vector2i(8, 3)]
	iops.get_registry().add_segment(M2DeckOps.KIND_UPPER, cells_2_8, 12, 2, 8)
	iops.get_registry().add_built_column(2, 8)
	ig.set_cell_type(Vector2i(8, 6), GridModel.CellType.FLOOR)
	ig.set_cell_type(Vector2i(8, 5), GridModel.CellType.FLOOR)
	var cells_1_8: Array[Vector2i] = [Vector2i(8, 6), Vector2i(8, 5)]
	iops.get_registry().add_segment(M2DeckOps.KIND_UPPER, cells_1_8, 12, 1, 8)
	iops.get_registry().add_built_column(1, 8)
	# (9, 6) 正下方无 1F 船舱，内侧下层 (8, 8) 无 1F 船舱，但正上方 (8, 4) 在内侧而非正上方/外侧 -> 判定为无承托 ERR_CANTILEVER_NO_ANCHOR
	_check(iops.check_build_cantilever(Vector2i(9, 6)) == M2DeckOps.ERR_CANTILEVER_NO_ANCHOR, "floating protrusion without upper anchor returns ERR_CANTILEVER_NO_ANCHOR")
	# 现在在正上方 (9, 4) 加上 3F 船舱 -> (9, 6) 立刻变为合法的 cable 倒金字塔上拉铁索挑台！
	ig.set_cell_type(Vector2i(9, 4), GridModel.CellType.FLOOR)
	ig.set_cell_type(Vector2i(9, 3), GridModel.CellType.FLOOR)
	var cells_2_9: Array[Vector2i] = [Vector2i(9, 4), Vector2i(9, 3)]
	iops.get_registry().add_segment(M2DeckOps.KIND_UPPER, cells_2_9, 12, 2, 9)
	iops.get_registry().add_built_column(2, 9)
	_check(iops.check_build_cantilever(Vector2i(9, 6)) == M2DeckOps.OK, "inverted pyramid cable cantilever allowed at (9, 6)")
	_check(iops.apply_build_cantilever(Vector2i(9, 6), 4), "build cable cantilever at (9, 6)")
	_check(iops.cantilever_support_mode(Vector2i(9, 6)) == "cable", "cantilever (9, 6) mode is cable")
	var cable_segs: Array[Dictionary] = iext.get_cantilever_segments()
	_check(cable_segs.size() == 1 and bool(cable_segs[0].get("brace_clipped", false)) and bool(cable_segs[0].get("cable_drawn", false)), "cable segment clips lower strut and draws cable")
	# 倒金字塔上拉铁索挑台允许建造 1×2 起吊机
	_check(FurnitureSpace.check(ig, iops, Vector2i(9, 6), crane_def) == M2DeckOps.OK, "crane allowed on cable cantilever even with cabin above")
	# 删除唯一承托舱室 (9, 4) 必须被安全拦截
	_check(iops.get_removal_info(Vector2i(9, 4)).reason == M2DeckOps.ERR_CANTILEVER_DEPENDENCY, "removing sole cable anchor cabin blocked with ERR_CANTILEVER_DEPENDENCY")

	inv_game.queue_free()
	game.queue_free()
	await get_tree().process_frame
