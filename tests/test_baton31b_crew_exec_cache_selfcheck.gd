extends "res://tests/test_baton30d_path_cache_and_version_selfcheck.gd"



func _compare(g: Node) -> Dictionary:
	var grid: GridModel = g._grid
	var crew: CrewSystem = g._crew
	var bounds := grid.get_full_bounds()
	var graph := {}
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			var expected := CrewNavigator.get_neighbors(grid, g._ops, cell)
			graph[cell] = crew._nav.neighbors(grid, g._ops, cell)
			check(graph[cell] == expected, "ordered neighbors %s" % cell)
	return graph


func _run() -> void:
	var g := _fixture()
	var crew: CrewSystem = g._crew
	var ops: M2DeckOps = g._ops
	var base_row: int = ops.get_decks()[0].floor_row
	var seam := Vector2i(12, base_row)
	var foot := Vector2i(8, ops.get_decks()[1].floor_row)
	var ladder := Vector2i(6, ops.get_decks()[0].window_row)
	var original := _compare(g)
	var epoch := crew._nav.epoch
	check(ops.remove_partition(seam), "remove partition")
	EventBus.grid_changed.emit()
	check(crew._nav.epoch > epoch and crew._nav.walking.is_empty(), "partition removal invalidates")
	check(ops.edge_card_between(seam + Vector2i.LEFT, seam) == null, "partition absent")
	check(_compare(g) == original, "passable partition preserves walking order")
	check(ops.apply_build_partition(seam), "rebuild partition")
	EventBus.grid_changed.emit()
	var wall := ops.edge_card_between(seam + Vector2i.LEFT, seam)
	check(wall != null and wall.passable, "passable partition restored")
	check(_compare(g) == original, "wall restored")
	check(ops.toggle_floor(foot, false), "open floor silently")
	crew.advance(0.1)
	check(_compare(g) != original, "silent edit expires on advance")
	check(ops.toggle_floor(foot), "close floor")
	EventBus.grid_changed.emit()
	check(_compare(g) == original, "floor restored")
	ops.apply_remove_at(ladder)
	EventBus.grid_changed.emit()
	check(_compare(g) != original, "remove ladder")
	check(ops.apply_build_ladder(ladder), "rebuild ladder")
	EventBus.grid_changed.emit()
	check(_compare(g) == original, "ladder restored")
	var entrance := Vector2i(5, base_row)
	var dest := Vector2i(10, ops.get_decks()[2].floor_row)
	var member := CrewSystem.CompanionState.new()
	for cooldown in [0.0, 1.0, 0.0]:
		member.portal_cooldown = cooldown
		var edges := crew._portal_edges(member)
		check(edges.is_empty() == (cooldown > 0.0), "live cooldown")
		var map := CrewNavigator.cached_distance_map({}, g._grid, ops, entrance, edges, crew._nav)
		check(map.path_to_any([dest]) == CrewNavigator.find_path(g._grid, ops, entrance, dest, edges), "portal path")
		check(_compare(g) == original, "no portal appended to walking cache")
	check(g._controller.remove_at(dest) and crew._portal_edges(member).is_empty(), "unpair")
	_compare(g)
	EventBus.block_selection_requested.emit(&"gap_portal_1x1")
	check(g._controller.place_at(dest) and crew._portal_edges(member).size() == 2, "pair again")
	_compare(g)
	g.free()
	var voyage := _fixture()
	_night(voyage)
	voyage.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))
