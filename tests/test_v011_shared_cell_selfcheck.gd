extends Node
## v0.1.1 选点共格与交互修复（第一步）无头回归：
## a) 0 / 1 / 5 空位船型同种子对照：破洞候选池、生成类型、超时爆发、无位跳过、满额跳过；
## b) 墙挂叠放 / 2x1 画框 / 跨层制冰机 / 断梯 / 暗礁加权 / 定向破洞 / 同伴共格抢修 / 渲染层级；
## c) 同格跳闸电箱与破洞共存：Tab 目标切换、提示名称、抢修/合闸闭环；
## d) 存读档后破窗与破洞瞬灌不重复触发。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const HullReach = preload("res://core/hull_reachability.gd")

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _breach_count: int = 0
var _furniture_crushed_count: int = 0
var _serial: int = 0
var _tmp_paths: Array[String] = []
var _baseline: Dictionary = {}


func _ready() -> void:
    EventBus.hazard_resolved.connect(_on_hazard_resolved)
    call_deferred("_run")


func _check(ok: bool, label: String) -> void:
    if ok:
        _passed += 1
    else:
        _failed += 1
        _fails.append(label)
        push_error("FAIL: " + label)


func _on_hazard_resolved(_kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
    if outcome == HazardManager.OUTCOME_BREACHED:
        _breach_count += 1


func _on_furniture_crushed(_id: int, _cell: Vector2i) -> void:
    _furniture_crushed_count += 1


func _spawn_game(seed_value: int) -> Node:
    var game := SANDBOX.instantiate()
    var base: String = OS.get_temp_dir().path_join("touhouark_v011_shared_%d_%d" % [OS.get_process_id(), _serial])
    _serial += 1
    _tmp_paths.append(base + ".json")
    _tmp_paths.append(base + "_gallery.json")
    game.formal_save_path = base + ".json"
    game.artwork_gallery_path = base + "_gallery.json"
    game.launch_seed = seed_value
    add_child(game)
    return game


func _cleanup_tmp() -> void:
    for path: String in _tmp_paths:
        if FileAccess.file_exists(path):
            DirAccess.remove_absolute(path)


func _add_scrap(game: Node, amount: int) -> void:
    var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
    if econ == null:
        return
    if econ.get_scrap() < amount:
        econ.add_scrap(amount - econ.get_scrap(), ScrapEconomy.REASON_EVENT)


func _expand_bottom(game: Node) -> void:
    var ctl: BuildController = game.get("_controller") as BuildController
    _add_scrap(game, 2000)
    for col: int in [3, 2, 8, 9]:
        ctl._try_expand_deck(Vector2i(col, 8))


func _bottom_floor_columns(grid: GridModel) -> Array[int]:
    var cols: Array[int] = []
    for x: int in range(grid.width):
        if grid.get_cell_type(Vector2i(x, 8)) == GridModel.CellType.FLOOR:
            cols.append(x)
    return cols


func _clear_cell(game: Node, cell: Vector2i) -> void:
    var grid: GridModel = game.get("_grid") as GridModel
    for occ: GridModel.Occupant in grid.get_occupants_at(cell):
        grid.remove_occupant(occ.id)


func _place_passable_crate(game: Node, cell: Vector2i) -> int:
    # 使用可通行且不带窗边防撞缓冲词条的泵作为满铺地板家具，避免破窗超时消耗干扰家具保留断言。
    var grid: GridModel = game.get("_grid") as GridModel
    return grid.place_occupant(
        cell, Vector2i.ONE, false, 1.0, &"pump_1x1",
        GridModel.SLOT_FLOOR_SOLID, ["powered_pump"]
    )


func _run() -> void:
    _test_empty_slot_variants()
    _test_water_barrier_and_unreachable_and_skip_split()
    _test_build_preview_access_warning()
    _test_wall_mount_frame_render_and_no_side_effects()
    _test_icemaker_and_broken_ladder()
    _test_reef_bias_and_directed_fallback()
    _test_companion_repairs_shared_cell_leak()
    _test_same_cell_interaction_switch_loop()
    _test_save_load_surge_idempotent()
    _test_roof_cannot_repair_upper_window_or_leak()
    _cleanup_tmp()
    if EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
        EventBus.hazard_resolved.disconnect(_on_hazard_resolved)
    print("")
    print("V011 SHARED-CELL RESULT: %d passed, %d failed" % [_passed, _failed])
    for f: String in _fails:
        print("  - " + f)
    get_tree().quit(0 if _failed == 0 else 1)


func _simulate_variant(empty_count: int) -> Dictionary:
    var game: Node = _spawn_game(4242)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var cols: Array[int] = _bottom_floor_columns(grid)
    _check(cols.size() == 8, "variant ship has 8 bottom floor columns (empty=%d got %d)" % [empty_count, cols.size()])
    var empties: Array[Vector2i] = []
    for col: int in cols:
        if col == 7:
            continue # 初始配电箱占格（可通行）
        if empties.size() < empty_count:
            empties.append(Vector2i(col, 8))
    var crate_count: int = 0
    for col: int in cols:
        var cell := Vector2i(col, 8)
        if cell == Vector2i(7, 8) or empties.has(cell):
            continue
        if grid.is_occupied(cell):
            continue
        if _place_passable_crate(game, cell) > 0:
            crate_count += 1
    _check(crate_count + empties.size() + 1 == cols.size(), "variant fill matches empty=%d" % empty_count)

    hazards.set_rng_seed(4242)
    hazards.set_phase(GameCycle.Phase.NIGHT)
    hazards.reset_spawn_diagnostics()
    hazards._spawn_timer = 9999.0
    var candidate_count: int = hazards.get_leak_candidate_cells().size()
    _check(candidate_count == cols.size(), "empty=%d candidate pool covers all %d floor cells (got %d)" % [empty_count, cols.size(), candidate_count])

    _breach_count = 0
    var leaks: int = 0
    var windows: int = 0
    for _cycle: int in range(2):
        for _i: int in range(6):
            if hazards.spawn_once():
                var active: Array[Interactable] = hazards.get_active_hazards()
                if not active.is_empty():
                    var last: Interactable = active[active.size() - 1]
                    if last.get_kind() == &"leak":
                        leaks += 1
                    else:
                        windows += 1
        hazards._spawn_timer = 9999.0
        hazards.advance(hazards.get_breach_seconds() + 1.0)
        hazards._spawn_timer = 9999.0
    var diag: Dictionary = hazards.get_spawn_diagnostics()
    var result: Dictionary = {
        "empty": empty_count,
        "candidates": candidate_count,
        "leaks": leaks,
        "windows": windows,
        "breaches": _breach_count,
        "no_slot": int(diag.get("no_slot_skips", -1)),
        "cap_full": int(diag.get("capacity_full_skips", -1)),
        "crates": crate_count,
    }
    _check(leaks > 0 and windows > 0, "empty=%d generates both leak and window types" % empty_count)
    _check(result["no_slot"] == 0, "empty=%d no-slot skips == 0 (got %d)" % [empty_count, result["no_slot"]])
    _check(result["cap_full"] > 0, "empty=%d cap-full skips recorded separately (>0)" % empty_count)
    _check(result["breaches"] > 0, "empty=%d timeout/breach count > 0" % empty_count)
    var crates_after: int = _count_passable_crates(game, cols)
    _check(crates_after == crate_count, "empty=%d no furniture crushed during wave (before=%d after=%d)" % [empty_count, crate_count, crates_after])
    game.free()
    return result


func _count_passable_crates(game: Node, cols: Array[int]) -> int:
    var grid: GridModel = game.get("_grid") as GridModel
    var total: int = 0
    for col: int in cols:
        var cell := Vector2i(col, 8)
        if grid.get_occupant_id_in_slot(cell, GridModel.SLOT_FLOOR_SOLID) == GridModel.NO_OCCUPANT:
            continue
        for occ: GridModel.Occupant in grid.get_occupants_at(cell):
            if occ.block_type == &"pump_1x1":
                total += 1
    return total


func _test_empty_slot_variants() -> void:
    print("[a) 0/1/5 empty-slot fixed-seed variants]")
    var r0: Dictionary = _simulate_variant(0)
    var r1: Dictionary = _simulate_variant(1)
    var r5: Dictionary = _simulate_variant(5)
    for r: Dictionary in [r0, r1, r5]:
        print("  VARIANT empty=%d candidates=%d types(leak=%d,window=%d) timeout_breach=%d no_slot_skip=%d cap_full_skip=%d" % [
            int(r["empty"]), int(r["candidates"]), int(r["leaks"]), int(r["windows"]),
            int(r["breaches"]), int(r["no_slot"]), int(r["cap_full"])
        ])
    _check(int(r0["candidates"]) == int(r1["candidates"]) and int(r0["candidates"]) == int(r5["candidates"]),
        "0/1/5 empty slots share same candidate count")
    _check(int(r0["leaks"]) == int(r1["leaks"]) and int(r0["leaks"]) == int(r5["leaks"]),
        "0/1/5 empty slots share same leak count under fixed seed")
    _check(int(r0["windows"]) == int(r1["windows"]) and int(r0["windows"]) == int(r5["windows"]),
        "0/1/5 empty slots share same window count under fixed seed")
    _check(int(r0["breaches"]) == int(r1["breaches"]) and int(r0["breaches"]) == int(r5["breaches"]),
        "0/1/5 empty slots share same timeout/breach count")
    _check(int(r0["cap_full"]) == int(r1["cap_full"]) and int(r0["cap_full"]) == int(r5["cap_full"]),
        "0/1/5 empty slots share same cap-full skip count")
    _baseline = r0


func _test_water_barrier_and_unreachable_and_skip_split() -> void:
    print("[a2) water barrier / sealed cell / skip reason split]")
    var game: Node = _spawn_game(4301)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    # 2x2 阻水墙放在 (3,7)-(4,8)，同时封死左侧 (2,8) 单格。
    var wall_id: int = grid.place_occupant(
        Vector2i(3, 7), Vector2i(2, 2), true, 0.0, &"bulkhead_2x2",
        GridModel.SLOT_FLOOR_SOLID, ["solid_body", "water_barrier"]
    )
    _check(wall_id > 0, "bulkhead water barrier placed")
    var pool: Array[Vector2i] = hazards.get_leak_candidate_cells()
    var diag: Dictionary = hazards.get_leak_pool_diagnostics()
    _check(not pool.has(Vector2i(3, 8)) and not pool.has(Vector2i(4, 8)), "water barrier footprint excluded from leak pool")
    _check(not pool.has(Vector2i(2, 8)), "sealed unreachable cell excluded from leak pool")
    _check(int(diag.get("excluded_water_barrier", 0)) >= 2, "water barrier exclusion counted")
    _check(int(diag.get("excluded_unreachable", 0)) >= 1, "unreachable exclusion counted")
    _check(pool.has(Vector2i(5, 8)) and pool.has(Vector2i(7, 8)), "reachable passable/empty cells remain eligible")
    game.free()

    # 强制无可刷格：全部底层格改成阻水墙且清空舷窗候选 → 无位跳过；再塞满并发 → 满额跳过，两者分开。
    var game2: Node = _spawn_game(4302)
    _expand_bottom(game2)
    var grid2: GridModel = game2.get("_grid") as GridModel
    var hazards2: HazardManager = game2.get("_hazards") as HazardManager
    for col: int in _bottom_floor_columns(grid2):
        var cell := Vector2i(col, 8)
        _clear_cell(game2, cell)
        grid2.place_occupant(cell, Vector2i.ONE, true, 0.0, &"wall_probe", GridModel.SLOT_FLOOR_SOLID, ["solid_body", "water_barrier"])
    hazards2.set_window_cells([])
    hazards2.set_phase(GameCycle.Phase.NIGHT)
    hazards2.reset_spawn_diagnostics()
    hazards2._spawn_timer = 9999.0
    _check(not hazards2.spawn_once(), "spawn_once returns false when no valid leak/window cell")
    var d1: Dictionary = hazards2.get_spawn_diagnostics()
    _check(int(d1.get("no_slot_skips", 0)) == 1 and int(d1.get("capacity_full_skips", 0)) == 0,
        "no-slot skip recorded independently from cap-full")
    _check(str(d1.get("last_skip_reason", "")).contains("pool_empty"), "no-slot skip records concrete reason: " + str(d1.get("last_skip_reason", "")))
    var detail: Dictionary = d1.get("last_skip_detail", {}) as Dictionary
    var lp: Dictionary = detail.get("leak_pool", {}) as Dictionary
    _check(str(lp.get("reason", "")) != "" and int(lp.get("excluded_water_barrier", 0)) > 0,
        "no-slot detail carries leak pool diagnostic reason")
    var cap: int = hazards2.get_max_active()
    for i: int in range(cap):
        hazards2.spawn_at(&"leak", Vector2i(2 + i, 8))
    _check(hazards2.get_active_count() == cap, "active hazards filled to cap")
    _check(not hazards2.spawn_once(), "spawn_once returns false at capacity")
    var d2: Dictionary = hazards2.get_spawn_diagnostics()
    _check(int(d2.get("capacity_full_skips", 0)) == 1 and int(d2.get("no_slot_skips", 0)) == 1,
        "cap-full skip increments separately (no-slot stays 1)")
    game2.free()


func _test_build_preview_access_warning() -> void:
    print("[a3) build preview sealed-layout warning]")
    var game: Node = _spawn_game(4303)
    _expand_bottom(game)
    var ctl: BuildController = game.get("_controller") as BuildController
    var hud: SandboxHud = game.get("_hud") as SandboxHud
    _add_scrap(game, 200)
    ctl.set_phase(GameCycle.Phase.DAY)
    ctl.set_mode(BuildController.BuildMode.FURNITURE)
    ctl.select_block(&"bulkhead_2x2")
    var state: Dictionary = ctl.get_preview_state(Vector2i(3, 8))
    _check(StringName(state.get("reason", &"")) == M2DeckOps.OK, "bulkhead placement itself is structurally legal")
    var warning: String = str(state.get("access_warning", ""))
    _check(warning.contains("封闭") and warning.contains("警告"), "preview returns clear sealed-layout warning: " + warning)
    ctl._update_preview_at_cell(Vector2i(3, 8))
    _check(hud.get_status_text().contains("封闭"), "HUD status displays sealed-layout warning")
    game.free()


func _test_wall_mount_frame_render_and_no_side_effects() -> void:
    print("[b) wall mount / 2x1 frame / render z / side effects]")
    var game: Node = _spawn_game(4401)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var view: GridView = game.get("_view") as GridView
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var ctl: BuildController = game.get("_controller") as BuildController
    var flood: FloodSystem = game.get("_flood") as FloodSystem
    var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy

    var pump_cell := Vector2i(5, 8)
    _clear_cell(game, pump_cell)
    var pump_id: int = grid.place_occupant(
        pump_cell, Vector2i.ONE, false, 1.0, &"pump_1x1",
        GridModel.SLOT_FLOOR_SOLID, ["powered_pump", "consumes_power"]
    )
    var gear_id: int = grid.place_occupant(
        pump_cell, Vector2i.ONE, false, 1.0, &"wall_gear_1x1",
        GridModel.SLOT_WALL_MOUNT, ["wall_mounted"]
    )
    _check(pump_id > 0 and gear_id > 0, "pump + wall mount stack in same cell")
    var pump_def: BlockDefinition = ctl.definition_for(&"pump_1x1")
    var pump_occ: GridModel.Occupant = grid.get_occupant(pump_id)
    if pump_def != null and pump_occ != null:
        view.add_block_visual(pump_occ, pump_def)
    var pump_sprite: Sprite2D = view._art_block_sprites.get(pump_id, null) as Sprite2D
    _check(pump_sprite != null and pump_sprite.z_index == Z_LAYER.FURNITURE,
        "floor furniture sprite stays on FURNITURE layer")

    var pool: Array[Vector2i] = hazards.get_leak_candidate_cells()
    var occurrences: int = 0
    for cell: Vector2i in pool:
        if cell == pump_cell:
            occurrences += 1
    _check(occurrences == 1, "stacked wall mount + floor furniture deduped by grid coordinate")
    _check(hazards.is_leak_cell_repairable(pump_cell), "passable furniture foot is repairable")

    var frame_cell := Vector2i(8, 8)
    _clear_cell(game, frame_cell)
    _clear_cell(game, Vector2i(9, 8))
    var frame_def: BlockDefinition = ctl.definition_for(&"art_frame_2x1")
    _check(frame_def != null, "art_frame_2x1 definition exists")
    var frame_traits: Array[String] = ["art_frame", "no_ladder_overlap", "no_floor_support_required", "no_furniture_overlap"]
    var frame_id: int = grid.place_occupant(
        frame_cell, Vector2i(2, 1), false, 1.0, &"art_frame_2x1",
        GridModel.SLOT_FLOOR_SOLID, frame_traits
    )
    _check(frame_id > 0, "2x1 art frame placed")
    if frame_def != null:
        var frame_occ: GridModel.Occupant = grid.get_occupant(frame_id)
        if frame_occ != null:
            view.add_block_visual(frame_occ, frame_def)
    var frame_sprite: Sprite2D = view._art_block_sprites.get(frame_id, null) as Sprite2D
    var pool2: Array[Vector2i] = hazards.get_leak_candidate_cells()
    _check(pool2.has(frame_cell) and pool2.has(Vector2i(9, 8)), "both cells under 2x1 passable frame enter pool")

    hazards.set_phase(GameCycle.Phase.NIGHT)
    hazards._spawn_timer = 9999.0
    var scrap_before: int = econ.get_scrap()
    var power_before: bool = flood.is_power_tripped()
    var faults_before: Array[Vector2i] = flood.get_fault_cells()
    grid.permanent_run_exclusive_locks["ice_core_specialty"] = "cirno_fumo_icemaker_2x4"
    var locks_before: Dictionary = grid.permanent_run_exclusive_locks.duplicate()
    EventBus.furniture_crushed.connect(_on_furniture_crushed)
    _furniture_crushed_count = 0
    _check(hazards.spawn_at(&"leak", pump_cell), "leak can spawn on cell with passable pump + wall mount")
    _check(grid.get_occupant(pump_id) != null and grid.get_occupant(gear_id) != null, "shared-cell spawn never removes stacked furniture")
    _check(econ.get_scrap() == scrap_before, "spawn does not refund scrap")
    _check(grid.permanent_run_exclusive_locks == locks_before, "spawn does not alter exclusive weapon locks")
    _check(flood.is_power_tripped() == power_before and flood.get_fault_cells() == faults_before, "spawn does not cut/toggle power")
    var leak_sprite: Sprite2D = view._art_leak_sprites.get(pump_cell, null) as Sprite2D
    _check(leak_sprite != null and leak_sprite.z_index == GridView.ART_LEAK_HOLE_Z and leak_sprite.z_index > Z_LAYER.FURNITURE,
        "leak overlay Z above floor furniture body")
    _check(pump_sprite == null or leak_sprite == null or leak_sprite.z_index > pump_sprite.z_index,
        "leak overlay Z above co-located pump sprite")
    _check(hazards.spawn_at(&"leak", frame_cell), "leak can spawn on cell under 2x1 art frame")
    _check(grid.get_occupant(frame_id) != null, "2x1 art frame not removed by shared-cell spawn")
    var frame_leak_sprite: Sprite2D = view._art_leak_sprites.get(frame_cell, null) as Sprite2D
    _check(frame_leak_sprite != null and frame_leak_sprite.z_index == GridView.ART_LEAK_HOLE_Z,
        "leak overlay Z above 2x1 frame")
    _check(frame_sprite == null or frame_leak_sprite == null or frame_leak_sprite.z_index > frame_sprite.z_index,
        "leak overlay Z greater than frame block sprite Z")
    EventBus.furniture_crushed.disconnect(_on_furniture_crushed)
    _check(_furniture_crushed_count == 0, "no furniture_crushed signal emitted")
    game.free()


func _test_icemaker_and_broken_ladder() -> void:
    print("[b2) cross-deck icemaker + broken ladder reachability]")
    var game: Node = _spawn_game(4402)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var ops: M2DeckOps = game.get("_ops") as M2DeckOps
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    for col: int in [3, 4, 5, 6, 7]:
        ops.apply_build_upper_deck(1, col, false)
    for col: int in [3, 4, 5, 6]:
        ops.apply_build_upper_deck(2, col, false)
    var ladder1: bool = ops.apply_build_ladder(Vector2i(6, 7), -1)
    var ladder2: bool = ops.apply_build_ladder(Vector2i(6, 5), -1)
    EventBus.grid_changed.emit()
    _check(ladder1 and ladder2, "two ladders connect deck0 -> deck1 -> deck2")
    _check(CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(5, 4)),
        "upper deck2 reachable via real path when ladder intact")
    var ice_id: int = grid.place_occupant(
        Vector2i(4, 6), Vector2i(2, 4), false, 0.0, &"cirno_fumo_icemaker_2x4",
        GridModel.SLOT_FLOOR_SOLID, [], -1
    )
    _check(ice_id > 0, "cross-deck 2x4 icemaker placed across deck1/deck2")
    var ice_occ: GridModel.Occupant = grid.get_occupant(ice_id)
    _check(ice_occ != null and ice_occ.passable, "icemaker occupant is passable")
    var pool: Array[Vector2i] = hazards.get_leak_candidate_cells()
    _check(pool.has(Vector2i(4, 4)) and pool.has(Vector2i(5, 4)),
        "upper floor cells under cross-deck icemaker enter leak candidate pool")
    hazards.set_phase(GameCycle.Phase.NIGHT)
    hazards._spawn_timer = 9999.0
    _check(hazards.spawn_at(&"leak", Vector2i(4, 4)), "leak spawns on upper deck icemaker footprint")
    _check(grid.get_occupant(ice_id) != null, "icemaker survives shared-cell leak spawn")
    hazards.clear_all_hazards()
    grid.ladders.erase(Vector2i(6, 5))
    grid.ladder_paid_scrap.erase(Vector2i(6, 5))
    _check(not CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(5, 4)),
        "broken ladder makes deck2 unreachable")
    var pool_after: Array[Vector2i] = hazards.get_leak_candidate_cells()
    var diag: Dictionary = hazards.get_leak_pool_diagnostics()
    _check(not pool_after.has(Vector2i(4, 4)) and not pool_after.has(Vector2i(5, 4)),
        "unreachable upper cells excluded after ladder breaks")
    _check(int(diag.get("excluded_unreachable", 0)) > 0, "broken ladder unreachable exclusion counted")
    game.free()


func _test_reef_bias_and_directed_fallback() -> void:
    print("[b3) reef weighted refresh + directed leak fallback on full passable deck]")
    var game: Node = _spawn_game(4403)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var cols: Array[int] = _bottom_floor_columns(grid)
    var crates: int = 0
    for col: int in cols:
        var cell := Vector2i(col, 8)
        if cell == Vector2i(7, 8) or grid.is_occupied(cell):
            continue
        if _place_passable_crate(game, cell) > 0:
            crates += 1
    hazards.set_rng_seed(777)
    hazards.set_phase(GameCycle.Phase.NIGHT)
    hazards.reset_spawn_diagnostics()
    hazards._spawn_timer = 9999.0
    hazards.set_target_bias(&"reef_probe", "bottom_deck", 3.0)
    var leak_hits: int = 0
    for _i: int in range(18):
        if hazards.spawn_once():
            var active: Array[Interactable] = hazards.get_active_hazards()
            if not active.is_empty():
                var last: Interactable = active[active.size() - 1]
                if last.get_kind() == &"leak":
                    leak_hits += 1
                    _check(last.get_cell().y == 8, "reef weighted leak lands on bottom deck")
        hazards.clear_all_hazards()
    _check(leak_hits > 0, "reef weighted refresh still generates leaks on full passable deck")
    _check(hazards.get_leak_candidate_cells().size() == cols.size(), "weighted refresh reuses unified candidate pool")
    _check(_count_passable_crates(game, cols) == crates, "weighted refresh never crushes furniture")
    hazards.remove_target_biases_by_source(&"reef_probe")
    hazards.clear_all_hazards()
    var rng := RandomNumberGenerator.new()
    rng.seed = 778
    var burst: int = hazards.spawn_directed_burst(2, "hull_leak", rng)
    _check(burst == 2, "directed leak burst uses unified pool on full passable deck (got %d)" % burst)
    _check(_count_passable_crates(game, cols) == crates, "directed leak fallback never removes furniture")
    hazards.clear_all_hazards()
    game.free()


func _test_companion_repairs_shared_cell_leak() -> void:
    print("[b4) companion AI path + repair on shared-cell passable furniture]")
    var game: Node = _spawn_game(4404)
    _expand_bottom(game)
    var grid: GridModel = game.get("_grid") as GridModel
    var ops: M2DeckOps = game.get("_ops") as M2DeckOps
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var crew: CrewSystem = game.get("_crew") as CrewSystem
    var cycle: GameCycle = game.get("_cycle") as GameCycle
    var cell := Vector2i(4, 8)
    _clear_cell(game, cell)
    var pump_id: int = grid.place_occupant(
        cell, Vector2i.ONE, false, 1.0, &"pump_1x1",
        GridModel.SLOT_FLOOR_SOLID, ["powered_pump"]
    )
    _check(pump_id > 0, "passable pump placed for shared-cell companion test")
    crew.unlock_all_slots()
    _check(crew.recruit_companion(&"nitori"), "nitori recruited for companion repair test")
    _check(crew.place_companion_at(&"nitori", Vector2i(5, 8)), "companion placed adjacent to co-located leak")
    crew.set_stance(CrewSystem.CrewStance.REPAIR)
    cycle.force_next_phase() # DAY -> NIGHT
    hazards._spawn_timer = 9999.0
    var path: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(5, 8), cell)
    _check(path.size() >= 2, "companion path reaches passable-furniture footprint cell")
    _check(hazards.spawn_at(&"leak", cell), "leak spawned under pump for companion repair")
    var comp: CrewSystem.CompanionState = crew.get_companion(&"nitori")
    var repairs_before: int = hazards.get_repairs()
    for _i: int in range(40):
        crew.advance(0.1)
        if hazards.get_active_count() == 0:
            break
    _check(comp != null and comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_cell == cell,
        "companion assigned to shared-cell leak")
    _check(hazards.get_repairs() > repairs_before and hazards.get_active_count() == 0,
        "companion completes repair of shared-cell leak")
    _check(grid.get_occupant(pump_id) != null, "pump remains after companion repair")
    game.free()


func _test_same_cell_interaction_switch_loop() -> void:
    print("[c) same-cell tripped breaker + leak interaction switch]")
    var game: Node = _spawn_game(4501)
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var flood: FloodSystem = game.get("_flood") as FloodSystem
    var player: Player = game.get("_player") as Player
    var view: GridView = game.get("_view") as GridView
    var cycle: GameCycle = game.get("_cycle") as GameCycle
    cycle.force_next_phase() # DAY -> NIGHT
    hazards._spawn_timer = 9999.0
    flood.drain_all()
    var cell := Vector2i(7, 8) # 初始配电箱格
    _check(hazards.spawn_at(&"leak", cell), "leak spawns on breaker-box cell")
    player.position = player._cell_to_position(cell)
    player._cell = cell
    player.set_active(true)
    flood.set_level_at(cell, 72.0)
    flood.advance(0.1)
    _check(flood.is_power_tripped(), "power tripped with hazard on same cell")
    var intent_default: Dictionary = player.resolve_interact_intent(hazards)
    _check(StringName(intent_default.get("kind", &"")) == &"breaker", "default priority on same cell starts at breaker")
    var label_default: String = str(intent_default.get("label", ""))
    _check(label_default.contains("合闸") and label_default.contains("基础配电箱") and label_default.contains("Tab"),
        "same-cell prompt shows locked target name/action + switch key: " + label_default)
    view._process(0.016)
    _check(view.is_interact_prompt_visible() and view.get_interact_prompt_text().contains("基础配电箱"),
        "UI prompt displays locked target name")

    var intent_switch: Dictionary = player.cycle_interact_target(hazards)
    _check(StringName(intent_switch.get("kind", &"")) == &"hazard", "Tab switch locks hazard repair target")
    var label_hazard: String = str(intent_switch.get("label", ""))
    _check(label_hazard.contains("堵漏") and label_hazard.contains("破洞漏水") and label_hazard.contains("Tab"),
        "switched prompt shows hazard action/name + switch key: " + label_hazard)
    view._process(0.016)
    _check(view.get_interact_prompt_text().contains("破洞漏水") and view.get_interact_prompt_text().contains("堵漏"),
        "UI prompt follows switched lock target")

    # 再次切换回合闸、再切回抢修，验证双向切换。
    _check(StringName(player.cycle_interact_target(hazards).get("kind", &"")) == &"breaker", "switch toggles back to breaker")
    _check(StringName(player.cycle_interact_target(hazards).get("kind", &"")) == &"hazard", "switch toggles back to hazard")
    var repairs_before: int = hazards.get_repairs()
    var p_intent_before: Dictionary = player.resolve_interact_intent(hazards)
    _check(StringName(p_intent_before.get("kind", &"")) == &"hazard", "locked intent remains hazard before holding E")
    for _i: int in range(8):
        if hazards.get_active_count() == 0:
            break
        player.hold_interact(1.0)
    _check(hazards.get_active_count() == 0 and hazards.get_repairs() > repairs_before,
        "locked hazard target repaired while breaker not stolen (active=%d repairs=%d->%d)" % [hazards.get_active_count(), repairs_before, hazards.get_repairs()])
    _check(flood.is_power_tripped(), "breaker remains tripped after repairing co-located leak")
    var intent_after: Dictionary = player.resolve_interact_intent(hazards)
    _check(StringName(intent_after.get("kind", &"")) == &"breaker" and str(intent_after.get("label", "")) == "[E] 合闸",
        "after hazard resolved focus returns to breaker with clean prompt")
    for _i: int in range(12):
        if not flood.is_power_tripped():
            break
        player.hold_interact(0.5)
    _check(not flood.is_power_tripped(), "breaker reset completes closed loop")
    game.free()


func _test_save_load_surge_idempotent() -> void:
    print("[d) save/load surge marker idempotence]")
    # 1) 定向破窗瞬灌 +20%：读档不得重复 +20%，超时爆发不得再 +20%。
    var game: Node = _spawn_game(4601)
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var flood: FloodSystem = game.get("_flood") as FloodSystem
    var cycle: GameCycle = game.get("_cycle") as GameCycle
    cycle.force_next_phase()
    hazards._spawn_timer = 9999.0
    hazards.clear_all_hazards()
    flood.drain_all()
    var rng := RandomNumberGenerator.new()
    rng.seed = 4601
    _check(hazards.spawn_directed_burst(1, "window_breach", rng) == 1, "directed window_breach spawned")
    var hz: Interactable = hazards.get_active_hazards()[0]
    var window_cell: Vector2i = hz.get_cell()
    var level_after_spawn: float = flood.get_level_at(Vector2i(5, 8))
    _check(is_equal_approx(level_after_spawn, 20.0), "window_breach injects +20%% once (got %.2f)" % level_after_spawn)
    _check(flood.is_window_surge_marked(window_cell), "window surge marker registered")
    var snapshot: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))
    var flood_snap: Dictionary = snapshot.get("ship", {}).get("flood", {}) as Dictionary
    _check(flood_snap.has("surged_windows"), "flood snapshot persists surged_windows marker")
    _check(game.import_state(snapshot), "window_breach save imports")
    _check(hazards.get_active_count() == 1 and hazards.get_active_hazards()[0].get_cell() == window_cell,
        "active window hazard restored after load")
    _check(is_equal_approx(flood.get_level_at(Vector2i(5, 8)), level_after_spawn),
        "loading does not replay +20%% window surge (got %.2f)" % flood.get_level_at(Vector2i(5, 8)))
    _check(flood.is_window_surge_marked(window_cell), "surge marker restored after load")
    hazards._spawn_timer = 9999.0
    hazards.advance(hazards.get_breach_seconds() + 1.0)
    _check(hazards.get_active_count() == 0, "restored window hazard breached on timeout")
    _check(is_equal_approx(flood.get_level_at(Vector2i(5, 8)), level_after_spawn),
        "same restored hazard timeout does not re-inject window surge (got %.2f)" % flood.get_level_at(Vector2i(5, 8)))
    game.free()

    # 2) 普通破洞生成 +4% 瞬灌：读档不得重复 +4%。
    var game2: Node = _spawn_game(4602)
    var hazards2: HazardManager = game2.get("_hazards") as HazardManager
    var flood2: FloodSystem = game2.get("_flood") as FloodSystem
    var cycle2: GameCycle = game2.get("_cycle") as GameCycle
    cycle2.force_next_phase()
    hazards2._spawn_timer = 9999.0
    hazards2.clear_all_hazards()
    flood2.drain_all()
    var leak_cell := Vector2i(5, 8)
    _check(hazards2.spawn_at(&"leak", leak_cell), "leak spawned for save/load test")
    var leak_level: float = flood2.get_level_at(leak_cell)
    _check(is_equal_approx(leak_level, 4.0), "normal leak injects +4%% once (got %.2f)" % leak_level)
    var snap2: Dictionary = JSON.parse_string(JSON.stringify(game2.export_state()))
    _check(game2.import_state(snap2), "leak save imports")
    _check(hazards2.get_active_count() == 1 and hazards2.get_active_hazards()[0].get_cell() == leak_cell,
        "active leak restored after load")
    _check(is_equal_approx(flood2.get_level_at(leak_cell), leak_level),
        "loading does not replay +4%% leak surge (got %.2f)" % flood2.get_level_at(leak_cell))
    hazards2.repair_near(leak_cell, 10.0)
    _check(hazards2.get_active_count() == 0 and is_equal_approx(flood2.get_level_at(leak_cell), leak_level),
        "resolving restored leak adds no extra surge")
    game2.free()


func _test_roof_cannot_repair_upper_window_or_leak() -> void:
    print("[e) roof cannot reach/repair upper-deck windows or leaks (6+6 two-deck + icemaker)]")
    var game: Node = _spawn_game(4701)
    var ctl: BuildController = game.get("_controller") as BuildController
    var grid: GridModel = game.get("_grid") as GridModel
    var ops: M2DeckOps = game.get("_ops") as M2DeckOps
    var hazards: HazardManager = game.get("_hazards") as HazardManager
    var flood: FloodSystem = game.get("_flood") as FloodSystem
    var cycle: GameCycle = game.get("_cycle") as GameCycle
    var player: Player = game.get("_player") as Player
    var crew: CrewSystem = game.get("_crew") as CrewSystem
    _add_scrap(game, 2000)
    # 初始 4 列（4..7）向左右各扩 1 列 => 底层 6 列（3..8），再在上层建同宽 6 列 = 6+6。
    _check(ctl._try_expand_deck(Vector2i(3, 8)) and ctl._try_expand_deck(Vector2i(8, 8)),
        "6+6 fixture expands bottom deck left/right to 6 columns")
    var bottom_cols: Array[int] = _bottom_floor_columns(grid)
    _check(bottom_cols == [3, 4, 5, 6, 7, 8], "6+6 fixture bottom deck has 6 columns (got %s)" % str(bottom_cols))
    var upper_built := 0
    for col: int in range(3, 9):
        if ops.apply_build_upper_deck(1, col, false):
            upper_built += 1
    EventBus.grid_changed.emit()
    _check(upper_built == 6 and ops.get_total_deck_columns() == 12, "6+6 fixture builds 6 upper columns (total 12)")
    _check(ops.apply_build_ladder(Vector2i(6, 7), -1), "6+6 fixture ladder connects deck0 to deck1")
    var roof_ladder_ok: bool = ops.apply_build_ladder(Vector2i(6, 5), -1)
    _check(roof_ladder_ok, "6+6 fixture ladder connects deck1 interior to walkable roof")

    # 跨层制冰机：2x4，row_step=-1，origin(4,8) 覆盖底层(7,8)与二层(5,6)。
    var ice_id: int = grid.place_occupant(
        Vector2i(4, 8), Vector2i(2, 4), false, 0.0, &"cirno_fumo_icemaker_2x4",
        GridModel.SLOT_FLOOR_SOLID, [], -1
    )
    _check(ice_id > 0, "6+6 fixture cross-deck icemaker placed across deck0/deck1")
    var ice_occ: GridModel.Occupant = grid.get_occupant(ice_id)
    _check(ice_occ != null and ice_occ.passable, "6+6 fixture cross-deck icemaker keeps passable=true")

    # 可通行屋顶（二层顶露天甲板）：屋顶格位于 y=4，与二层窗行 y=5 相邻。
    var roof_left := Vector2i(3, 4)
    var roof_right := Vector2i(8, 4)
    _check(ops.is_roof_cell(roof_left) and ops.is_roof_cell(roof_right), "6+6 fixture roof cells exist above deck1")
    _check(CrewNavigator.can_stand(grid, ops, roof_left) and CrewNavigator.can_stand(grid, ops, roof_right),
        "6+6 fixture roof cells are walkable")
    var roof_cells: Array[Vector2i] = ops.get_roof_cells()
    _check(roof_cells.size() == 6, "6+6 fixture has 6 roof cells (got %d)" % roof_cells.size())
    _check(grid.deck_index(roof_left.y) != grid.deck_index(Vector2i(3, 5).y),
        "roof row deck_index is strictly different from second-floor window row")

    # 二层左右破窗：upper deck 的 inset windows 落在已建最外列（x=3 / x=8, y=5）。
    var upper_windows: Array[Vector2i] = []
    for wc: Vector2i in ops.get_window_cells():
        if wc.y == 5:
            upper_windows.append(wc)
    upper_windows.sort()
    _check(upper_windows.size() == 2, "6+6 fixture exposes two second-floor window cells (got %s)" % str(upper_windows))
    var left_window: Vector2i = upper_windows[0] if upper_windows.size() > 0 else Vector2i(-1, -1)
    var right_window: Vector2i = upper_windows[1] if upper_windows.size() > 1 else Vector2i(-1, -1)
    _check(left_window.x == 3 and right_window.x == 8, "second-floor windows sit on left/right outer columns (got %s / %s)" % [str(left_window), str(right_window)])
    cycle.force_next_phase() # DAY -> NIGHT
    hazards._spawn_timer = 9999.0
    hazards.clear_all_hazards()
    flood.drain_all()
    _check(hazards.spawn_at(&"window_threat", left_window), "left second-floor window hazard spawns")
    _check(hazards.spawn_at(&"window_threat", right_window), "right second-floor window hazard spawns")
    var left_h: Interactable = null
    var right_h: Interactable = null
    for hz: Interactable in hazards.get_active_hazards():
        if hz.get_cell() == left_window:
            left_h = hz
        elif hz.get_cell() == right_window:
            right_h = hz
    _check(left_h != null and right_h != null, "both second-floor window hazards are active")

    # 站位白名单：屋顶格与二层窗同层判定必须拒绝；二层室内地板合法。
    _check(not HullReach.is_valid_repair_stand(grid, ops, left_window, roof_left, HazardManager.REACH_RADIUS),
        "roof cell above/diagonal to 2F window is rejected as repair stand")
    _check(not HullReach.is_valid_repair_stand(grid, ops, right_window, roof_right, HazardManager.REACH_RADIUS),
        "roof cell near 2F right window is rejected as repair stand")
    _check(not HullReach.get_repair_stand_cells(grid, ops, left_window, HazardManager.REACH_RADIUS).has(roof_left),
        "get_repair_stand_cells excludes roof cells")
    var interior_stand := Vector2i(3, 6)
    _check(HullReach.is_valid_repair_stand(grid, ops, left_window, interior_stand, HazardManager.REACH_RADIUS),
        "second-floor interior floor cell is a valid repair stand for adjacent window")
    _check(CrewNavigator.is_reachable(grid, ops, Vector2i(6, 8), interior_stand)
        and CrewNavigator.is_reachable(grid, ops, roof_left, interior_stand),
        "ladder path connects deck0/roof to second-floor interior")

    # 玩家站在屋顶：不能锁定/读条修补左右二层破窗。
    player.position = player._cell_to_position(roof_left)
    player._cell = roof_left
    player.set_active(true)
    var roof_intent: Dictionary = player.resolve_interact_intent(hazards)
    _check(StringName(roof_intent.get("kind", &"none")) != &"hazard",
        "player on roof cannot lock a 2F window hazard (intent=%s)" % str(roof_intent))
    _check(not hazards.repair_near(roof_left, 10.0), "player repair_near from roof is rejected")
    _check(not hazards.repair_hazard_at(left_window, roof_left, 10.0), "direct repair on left 2F window from roof is rejected")
    _check(not hazards.repair_hazard_at(right_window, roof_right, 10.0), "direct repair on right 2F window from roof is rejected")
    for _i: int in range(10):
        player.hold_interact(1.0)
    _check(is_equal_approx(left_h.get_progress(), 0.0) and is_equal_approx(right_h.get_progress(), 0.0)
        and hazards.get_active_count() == 2,
        "holding E on roof leaves both 2F window hazards untouched")

    # 玩家下梯进入二层室内：可以锁定并修好左侧破窗。
    player.position = player._cell_to_position(interior_stand)
    player._cell = interior_stand
    var indoor_intent: Dictionary = player.resolve_interact_intent(hazards)
    _check(StringName(indoor_intent.get("kind", &"")) == &"hazard" and indoor_intent.get("cell", Vector2i(-1, -1)) == left_window,
        "player inside second floor locks adjacent 2F window (intent=%s)" % str(indoor_intent))
    for _i: int in range(10):
        if hazards.get_active_count() <= 1:
            break
        player.hold_interact(1.0)
    _check(left_h.is_resolved() and hazards.get_active_count() == 1,
        "player repairs left 2F window only after descending into second floor")

    # AI 同伴：强制放到屋顶、给定修复任务，执行层必须拒绝隔空读条。
    crew.unlock_all_slots()
    _check(crew.recruit_companion(&"nitori"), "nitori recruited for roof AI repair regression")
    _check(crew.place_companion_at(&"nitori", roof_right), "companion placed on roof next to right 2F window")
    var comp: CrewSystem.CompanionState = crew.get_companion(&"nitori")
    _check(comp != null and comp.cell == roof_right, "companion state located on roof")
    if comp != null and right_h != null:
        comp.task_kind = CrewSystem.ACTION_REPAIR
        comp.target_hazard = right_h
        comp.target_cell = right_window
        comp.target_stand_cell = roof_right
        comp.path.clear()
        comp.action = CrewSystem.ACTION_IDLE
        var before_progress: float = right_h.get_progress()
        crew._execute_companion(comp, 0.5)
        _check(comp.action != CrewSystem.ACTION_REPAIR and is_equal_approx(right_h.get_progress(), before_progress),
            "companion on roof cannot channel repair on adjacent 2F window")
        # 同伴进入二层室内后同一任务可推进读条。
        var right_interior := Vector2i(8, 6)
        comp.cell = right_interior
        comp.world_pos = crew._cell_center(right_interior)
        comp.path.clear()
        crew._execute_companion(comp, 0.5)
        _check(comp.action == CrewSystem.ACTION_REPAIR and right_h.get_progress() > before_progress,
            "companion inside second floor can repair the adjacent 2F window")

    # AI 调度选点：二层破窗的可选站位集合永远不含任何屋顶格。
    var assign_game: Node = _spawn_game(4702)
    var assign_grid: GridModel = assign_game.get("_grid") as GridModel
    var assign_ops: M2DeckOps = assign_game.get("_ops") as M2DeckOps
    var assign_hazards: HazardManager = assign_game.get("_hazards") as HazardManager
    var assign_crew: CrewSystem = assign_game.get("_crew") as CrewSystem
    var assign_cycle: GameCycle = assign_game.get("_cycle") as GameCycle
    var assign_ctl: BuildController = assign_game.get("_controller") as BuildController
    _add_scrap(assign_game, 2000)
    assign_ctl._try_expand_deck(Vector2i(3, 8))
    assign_ctl._try_expand_deck(Vector2i(8, 8))
    for col: int in range(3, 9):
        assign_ops.apply_build_upper_deck(1, col, false)
    assign_ops.apply_build_ladder(Vector2i(6, 7), -1)
    assign_ops.apply_build_ladder(Vector2i(6, 5), -1)
    EventBus.grid_changed.emit()
    assign_cycle.force_next_phase()
    assign_hazards._spawn_timer = 9999.0
    assign_hazards.clear_all_hazards()
    assign_hazards.spawn_at(&"window_threat", left_window)
    assign_hazards.spawn_at(&"window_threat", right_window)
    assign_crew.unlock_all_slots()
    _check(assign_crew.recruit_companion(&"nitori"), "AI roof test recruits nitori")
    _check(assign_crew.place_companion_at(&"nitori", Vector2i(6, 8)), "AI roof test places nitori at deck0")
    assign_crew.advance(0.1)
    var ai_comp: CrewSystem.CompanionState = assign_crew.get_companion(&"nitori")
    _check(ai_comp != null and ai_comp.task_kind == CrewSystem.ACTION_REPAIR,
        "AI companion accepts 2F window repair task via ladder path")
    if ai_comp != null:
        var stand: Vector2i = ai_comp.target_stand_cell
        _check(not assign_ops.is_roof_cell(stand) and assign_grid.deck_index(stand.y) == assign_grid.deck_index(left_window.y),
            "AI repair stand cell stays on 2F interior layer, never roof (stand=%s)" % str(stand))
        _check(HullReach.is_valid_repair_stand(assign_grid, assign_ops, ai_comp.target_cell, stand, HazardManager.REACH_RADIUS),
            "AI assigned stand cell passes unified repair-stand validation")
    assign_game.free()
    game.free()
