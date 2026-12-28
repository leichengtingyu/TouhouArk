extends Node
## Baton 36: Playtest UX/Visual Fixes Self-Check.
## Covers all 5 fixes:
##   1. Wall-mounted textured facility aspect ratio & size (remote_power_interlock_1x1 etc.)
##   2. Prompt-leak & character typo cleanup in events + signature block notes
##   3A. Sea monster transparent PNG enclosed white background holes cleared
##   3B. Sea monster view positioning, aspect-preserving scale, facing & Z layers across 6/12/24/32 cols
##   4. Daytime oddity prep panel omits raw (col,row) coordinates
##   5. Initial power source demolition allowed when another real is_power_source exists

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

const MONSTER_SPECS := {
	"lantern": {"limb": "lure.png"},
	"octopus": {"limb": "arm.png"},
	"whale": {"limb": "fluke.png"},
}

var _passed := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: baton36 timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _spawn(seed_val: int) -> Node:
	var g := SANDBOX.instantiate()
	g.launch_seed = seed_val
	g.artwork_gallery_path = "user://baton36_gallery_%d.json" % seed_val
	g.guest_chronicle_path = "user://baton36_guest_%d.json" % seed_val
	g.formal_save_path = "user://baton36_save_%d.json" % seed_val
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	return g


func _expand_to_width(g: Node, target_cols: int) -> void:
	var ops: M2DeckOps = g._ops
	var edges: Vector2i = ops.hull_edges()
	var current_w: int = edges.y - edges.x + 1
	if current_w < target_cols:
		var next_x: int = edges.y + 1
		while (edges.y - edges.x + 1) < target_cols and next_x < g._grid.width:
			ops.apply_expand_deck(0, next_x)
			next_x += 1
			edges = ops.hull_edges()
		if (edges.y - edges.x + 1) < target_cols:
			var left_x: int = edges.x - 1
			while (edges.y - edges.x + 1) < target_cols and left_x >= 0:
				ops.apply_expand_deck(0, left_x)
				left_x -= 1
				edges = ops.hull_edges()
	EventBus.grid_changed.emit()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	_test_fix1_wall_mounted_aspect()
	_test_fix2_prompt_leak_cleanup()
	_test_fix3a_sea_monster_png_holes()
	_test_fix3b_sea_monster_view_widths()
	await _test_fix4_prep_panel_no_coordinates()
	_test_fix5_initial_power_demolition()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_fix1_wall_mounted_aspect() -> void:
	var g := _spawn(36001)
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	var ctl: BuildController = g._controller
	var ops: M2DeckOps = g._ops
	# Expand 1F and build a 2F cell so we also test placing on upper deck.
	ops.apply_expand_deck(0, 8)
	ops.apply_build_upper_deck(1, 5)
	EventBus.grid_changed.emit()
	var upper_floor: int = ops.get_decks()[1].floor_row
	for bid: StringName in [&"remote_power_interlock_1x1", &"fortress_auto_breaker_1x1", &"gap_portal_1x1"]:
		var cell := Vector2i(5, upper_floor) if bid == &"remote_power_interlock_1x1" else (Vector2i(5, 8) if bid == &"fortress_auto_breaker_1x1" else Vector2i(6, 8))
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		_check(ctl.select_block(bid) and ctl.place_at(cell), "fix1 place %s at %s" % [bid, cell])
		var occ_id: int = g._grid.get_occupant_id_in_slot(cell, GridModel.SLOT_WALL_MOUNT)
		if occ_id == GridModel.NO_OCCUPANT:
			occ_id = g._grid.get_occupant_id_at(cell)
		var vis: BlockVisual = g._view.get_block_visual_for_occupant(occ_id)
		_check(vis != null, "fix1 BlockVisual exists for %s" % bid)
		if vis != null:
			var orn: Node2D = vis.get_ornament()
			_check(orn != null and orn.get("texture") != null, "fix1 ornament texture mounted for %s" % bid)
			if orn != null and orn.get("texture") != null:
				var tex: Texture2D = orn.get("texture") as Texture2D
				var ext: Vector2 = orn.get("extent") as Vector2
				var tex_aspect: float = tex.get_size().x / maxf(1.0, tex.get_size().y)
				var ext_aspect: float = ext.x / maxf(1.0, ext.y)
				_check(absf(ext_aspect - tex_aspect) < 0.02, "fix1 %s aspect preserved (ext=%.3f tex=%.3f)" % [bid, ext_aspect, tex_aspect])
				_check(ext.y >= 48.0, "fix1 %s not squashed vertically (h=%.1f)" % [bid, ext.y])
	g.free()


func _collect_json_files(dir_path: String, out: Array[String]) -> void:
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".json"):
			out.append(dir_path.path_join(f))
	for d: String in DirAccess.get_directories_at(dir_path):
		_collect_json_files(dir_path.path_join(d), out)


func _test_fix2_prompt_leak_cleanup() -> void:
	var event_files: Array[String] = []
	_collect_json_files("res://data/events", event_files)
	_check(event_files.size() > 100, "fix2 collected event files: %d" % event_files.size())
	var banned := ["Q版", "魔理莎", "三头身", "二头身", "SD版", "浮世绘浪花", "浮世绘荧光浪纹"]
	var found_comet := false
	for fp: String in event_files:
		var text: String = FileAccess.get_file_as_string(fp)
		for term: String in banned:
			_check(not text.contains(term), "fix2 no '%s' in %s" % [term, fp])
		if fp.ends_with("sea_encounters_v05_19.json"):
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				for c: Dictionary in parsed.get("cards", []):
					if str(c.get("id", "")) == "sea_enc_marisa_comet_broom":
						found_comet = true
						_check(str(c.get("title", "")) == "迷你彗星扫帚", "fix2 comet title unchanged")
						_check(c.get("options", []).size() == 3, "fix2 comet keeps 3 options")
						_check(str(c.get("body", "")).begins_with("魔理沙抱着比身子还长的扫帚"), "fix2 comet body natural narrative")
	_check(found_comet, "fix2 sea_enc_marisa_comet_broom verified")

	var sig_files: Array[String] = []
	_collect_json_files("res://data/blocks/signature", sig_files)
	for sp: String in sig_files:
		var stext: String = FileAccess.get_file_as_string(sp)
		_check(not stext.contains("零透视正立面平视"), "fix2 no perspective directive in %s" % sp)


func _pixel_alpha(path: String, x: int, y: int) -> float:
	var tex := ResourceLoader.load(path) as Texture2D
	if tex == null:
		return -1.0
	var img: Image = tex.get_image()
	if img == null:
		return -1.0
	return img.get_pixel(x, y).a


func _test_fix3a_sea_monster_png_holes() -> void:
	for mid: String in MONSTER_SPECS:
		var base := "res://assets/sprites/sea_monsters/" + mid + "/"
		var body := ResourceLoader.load(base + "body.png") as Texture2D
		var limb := ResourceLoader.load(base + str(MONSTER_SPECS[mid].limb)) as Texture2D
		var badge := ResourceLoader.load(base + "badge.png") as Texture2D
		_check(body != null and body.get_width() == 1280 and body.get_height() == 640, "fix3a body size: " + mid)
		_check(limb != null and limb.get_width() == 768 and limb.get_height() == 512, "fix3a limb size: " + mid)
		_check(badge != null and badge.get_width() == 128 and badge.get_height() == 128, "fix3a badge size: " + mid)
		if limb != null:
			var limg: Image = limb.get_image()
			_check(limg.get_pixel(0, 0).a == 0.0 and limg.get_pixel(767, 0).a == 0.0 and limg.get_pixel(0, 511).a == 0.0 and limg.get_pixel(767, 511).a == 0.0,
				"fix3a limb 4 corners transparent: " + mid)

	# Confirm previously enclosed white background holes are now transparent.
	var hole_points := [
		["res://assets/sprites/sea_monsters/whale/body.png", 645, 200],
		["res://assets/sprites/sea_monsters/whale/body.png", 645, 136],
		["res://assets/sprites/sea_monsters/whale/body.png", 605, 95],
		["res://assets/sprites/sea_monsters/whale/body.png", 682, 95],
		["res://assets/sprites/sea_monsters/whale/fluke.png", 430, 280],
		["res://assets/sprites/sea_monsters/whale/badge.png", 60, 49],
		["res://assets/sprites/sea_monsters/octopus/body.png", 975, 305],
		["res://assets/sprites/sea_monsters/octopus/body.png", 926, 453],
		["res://assets/sprites/sea_monsters/octopus/body.png", 207, 424],
		["res://assets/sprites/sea_monsters/lantern/body.png", 1156, 95],
		["res://assets/sprites/sea_monsters/lantern/lure.png", 468, 156],
	]
	for pt: Array in hole_points:
		var a := _pixel_alpha(str(pt[0]), int(pt[1]), int(pt[2]))
		_check(a == 0.0, "fix3a hole cleared %s (%d,%d) alpha=%.3f" % [pt[0], pt[1], pt[2], a])

	# Confirm genuine warm-cream artwork features (shide / shimenawa / whale body) remain opaque.
	var keep_points := [
		["res://assets/sprites/sea_monsters/octopus/body.png", 597, 166], # shide paper
		["res://assets/sprites/sea_monsters/whale/body.png", 640, 400],   # whale body
	]
	for pt: Array in keep_points:
		var a := _pixel_alpha(str(pt[0]), int(pt[1]), int(pt[2]))
		_check(a > 0.9, "fix3a artwork preserved %s (%d,%d) alpha=%.3f" % [pt[0], pt[1], pt[2], a])


func _test_fix3b_sea_monster_view_widths() -> void:
	var reg := SeaMonsterCardRegistry.new()
	_check(reg.load_from_file(), "fix3b load official monster registry")
	for width_cols: int in [6, 12, 24, 32]:
		var g := _spawn(36100 + width_cols)
		_expand_to_width(g, width_cols)
		var v := SeaMonsterView.new()
		v.setup(g)
		var hull: Rect2 = v._hull_bounds()
		var cell_size: float = g._grid.cell_size
		for mid: String in MONSTER_SPECS:
			var card: Dictionary = reg.get_card(mid)
			for side: String in ["left", "right"]:
				var state := {
					"side": side,
					"phase": SeaMonsterSystem.Phase.SUSTAINED,
					"elapsed": 12.0,
					"phase_remaining": 5.0,
					"durations": [8.0, 0.0, 10.0, 4.0],
					"silhouette_only": false,
				}
				v.present(state, card, null, false)
				_check(v.sea_mid.z_index == 1 and v.front.z_index == 13 and not v.z_as_relative and not v.sea_mid.z_as_relative and not v.front.z_as_relative,
					"fix3b z layers 1/13 %s w=%d %s" % [mid, width_cols, side])
				var m_mid := v.sea_mid.material as ShaderMaterial
				var m_front := v.front.material as ShaderMaterial
				_check(m_mid != null and m_front != null and m_mid.get_shader_parameter("feather_px") == 8.0 and m_front.get_shader_parameter("clip_interior") == true,
					"fix3b shader contract %s w=%d %s" % [mid, width_cols, side])
				_check(absf(v.sea_mid.scale.x - v.sea_mid.scale.y) < 0.001,
					"fix3b body aspect preserved %s w=%d %s" % [mid, width_cols, side])
				_check(absf(v.front.scale.x - v.front.scale.y) < 0.001,
					"fix3b front aspect preserved %s w=%d %s" % [mid, width_cols, side])
				var body_px: Vector2 = v.sea_mid.texture.get_size() * v.sea_mid.scale
				_check(body_px.y >= cell_size * 4.8 and body_px.y <= cell_size * 7.5,
					"fix3b imposing body height %.1f %s w=%d %s" % [body_px.y, mid, width_cols, side])
				var dir: float = -1.0 if side == "left" else 1.0
				var edge_x: float = hull.position.x if dir < 0.0 else hull.end.x
				var outside_delta: float = (v.sea_mid.position.x - edge_x) * dir
				_check(outside_delta > 0.0 and v.sea_mid.position.y - body_px.y * 0.5 < hull.position.y,
					"fix3b looms outside & above hull %s w=%d %s" % [mid, width_cols, side])
				_check(v.sea_mid.flip_h == (side == "right") and v.front.flip_h == (side == "right"),
					"fix3b faces inward toward ship %s w=%d %s" % [mid, width_cols, side])
		v.dispose()
		g.free()


func _test_fix4_prep_panel_no_coordinates() -> void:
	var g := _spawn(36201)
	var row: int = g._ops.get_decks()[0].floor_row
	var frog_card: BlockDefinition = g._grid.block_rules[&"suwako_frog_bellows"]
	g._view.hull_tiers.unlocked_tier_index = maxi(g._view.hull_tiers.unlocked_tier_index, frog_card.required_hull_tier)
	var oid: int = g._grid.place_occupant(Vector2i(4, row), frog_card.size, false, 1.0, &"suwako_frog_bellows", frog_card.slot_layer, frog_card.traits)
	EventBus.grid_changed.emit()
	g.oddity_adapter.refresh_ui()
	await get_tree().process_frame
	var panel: HudOddityPrep = g.oddity_adapter.panel
	_check(oid > 0 and panel != null and panel.visible,
		"fix4 prep panel visible for single suwako_frog_bellows (oid=%d panel=%s vis=%s modal=%s state=%s phase=%s)" % [
			oid, str(panel != null), str(panel != null and panel.visible), str(g.is_event_modal_open()), str(g.voyage.run_state), str(g._cycle.phase)])
	var rx := RegEx.new()
	rx.compile("\\(\\s*\\d+\\s*,\\s*\\d+\\s*\\)")
	if panel != null:
		_check(panel.choice.item_count == 1 and panel.choice.get_item_text(0) == "青蛙造氧机",
			"fix4 single item displays clean name: '%s'" % (panel.choice.get_item_text(0) if panel.choice.item_count > 0 else ""))
		_check(rx.search(panel.choice.get_item_text(0)) == null and rx.search(panel.cost_label.text) == null,
			"fix4 no coordinates in single-item UI")

		# Multi-instance natural location naming test
		_expand_to_width(g, 12)
		var oid2: int = g._grid.place_occupant(Vector2i(10, row), frog_card.size, false, 1.0, &"suwako_frog_bellows", frog_card.slot_layer, frog_card.traits)
		EventBus.grid_changed.emit()
		g.oddity_adapter.refresh_ui()
		_check(oid2 > 0 and panel.choice.item_count == 2, "fix4 multi-instance shows 2 entries")
		for i: int in panel.choice.item_count:
			var t: String = panel.choice.get_item_text(i)
			_check(rx.search(t) == null and t.begins_with("青蛙造氧机（"), "fix4 multi-instance natural label: '%s'" % t)

		# Guard sanitize helper directly
		_check(HudOddityPrep._sanitize_display_name("青蛙造氧机 (7,6)") == "青蛙造氧机", "fix4 sanitize strips coordinate suffix")
	g.free()


func _test_fix5_initial_power_demolition() -> void:
	# Case A: Initial breaker alone -> blocked with ERR_BREAKER_BOX and clear Chinese toast/hint.
	var g := _spawn(36301)
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	var ctl: BuildController = g._controller
	var initial_cell := Vector2i(7, 8)
	var init_id: int = g._grid.get_occupant_id_at(initial_cell)
	_check(init_id > 0 and g._flood.get_sources().has(initial_cell), "fix5 initial breaker present at (7,8)")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(not ctl.remove_at(initial_cell) and StringName(ctl.get_removal_info_at(initial_cell).reason) == M2DeckOps.ERR_BREAKER_BOX,
		"fix5 sole initial breaker blocked with ERR_BREAKER_BOX")
	_check(str(g._hud._reason_text(M2DeckOps.ERR_BREAKER_BOX)) == "需保留至少一座电源",
		"fix5 HUD ERR_BREAKER_BOX text says 需保留至少一座电源")
	_check(str(g._hud._reason_text(M2DeckOps.ERR_KEY_FACILITY_PROTECTED)) == "需保留至少一座电源",
		"fix5 HUD ERR_KEY_FACILITY_PROTECTED text says 需保留至少一座电源")

	# Case B: Adding remote_power_interlock_1x1 (NOT a power source) must STILL block demolition.
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(&"remote_power_interlock_1x1") and ctl.place_at(Vector2i(5, 8)), "fix5 place non-power interlock")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(not ctl.remove_at(initial_cell) and StringName(ctl.get_removal_info_at(initial_cell).reason) == M2DeckOps.ERR_BREAKER_BOX,
		"fix5 interlock does NOT unlock initial breaker demolition")

	# Case C: Adding a 2nd donation_box_1x1 allows demolishing initial breaker, with undo + save/load consistency.
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(&"donation_box_1x1") and ctl.place_at(Vector2i(4, 8)), "fix5 place 2nd donation_box_1x1")
	_check(StringName(ctl.get_removal_info_at(initial_cell).reason) == M2DeckOps.OK, "fix5 initial breaker removable with 2nd power box")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	var scrap_before_demo: int = g._economy.get_scrap()
	_check(ctl.remove_at(initial_cell), "fix5 demolish initial breaker succeeds")
	_check(not g._flood.get_sources().has(initial_cell) and g._flood.get_sources().has(Vector2i(4, 8)),
		"fix5 power grid recalculated after removing initial breaker")
	_check(g._economy.get_scrap() >= scrap_before_demo, "fix5 refund logic non-negative")

	# Save/load consistency after demolition
	var saved_state: Dictionary = g.export_state()
	var mgr = SaveManagerScript.new(g.formal_save_path)
	_check(mgr.write(saved_state) == OK, "fix5 save after demolition")
	_check(ctl.request_undo(), "fix5 undo restores initial breaker")
	_check(g._grid.get_occupant_id_at(initial_cell) > 0 and g._flood.get_sources().has(initial_cell) and g._flood.get_sources().has(Vector2i(4, 8)),
		"fix5 undo restored both power sources")
	var loaded: Dictionary = mgr.read()
	_check(loaded.get("error") == OK and g.import_state(loaded.state), "fix5 reload post-demolition save")
	_check(not g._flood.get_sources().has(initial_cell) and g._flood.get_sources().has(Vector2i(4, 8)),
		"fix5 reloaded state keeps only 2nd power source")
	g.free()

	# Case D: Oddity power source (iku_oarfish_generator) unlocks demolition of initial breaker.
	var g2 := _spawn(36302)
	g2._view.hull_tiers.unlocked_tier_index = 2
	g2._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	var iku_card: BlockDefinition = g2._grid.block_rules[&"iku_oarfish_generator"]
	var iku_cell := Vector2i(4, g2._ops.get_decks()[0].floor_row)
	var iku_id: int = g2._grid.place_occupant(iku_cell, iku_card.size, false, 1.0, &"iku_oarfish_generator", iku_card.slot_layer, iku_card.traits)
	EventBus.grid_changed.emit()
	_check(iku_id > 0 and g2._flood.get_sources().has(iku_cell), "fix5 iku_oarfish_generator registered as power source")
	var ctl2: BuildController = g2._controller
	ctl2.set_mode(BuildController.BuildMode.REMOVE)
	_check(StringName(ctl2.get_removal_info_at(initial_cell).reason) == M2DeckOps.OK and ctl2.remove_at(initial_cell),
		"fix5 oddity power source allows demolishing initial breaker")
	_check(not g2._flood.get_sources().has(initial_cell) and g2._flood.get_sources().has(iku_cell),
		"fix5 grid retains iku_oarfish_generator after removing initial breaker")
	_check(StringName(ctl2.get_removal_info_at(iku_cell).reason) == M2DeckOps.ERR_KEY_FACILITY_PROTECTED and not ctl2.remove_at(iku_cell),
		"fix5 last remaining iku_oarfish_generator protected with ERR_KEY_FACILITY_PROTECTED")
	g2.free()
