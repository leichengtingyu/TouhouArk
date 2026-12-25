extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript := preload("res://core/save_manager.gd")

const T1_ASSETS: Array[String] = [
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_bow.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_stern.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_railing.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_wall.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_floor_beam.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_bulkhead.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_ladder.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_window.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_breach.png",
	"res://assets/sprites/hull_tiers/t1_raft/hull_t1_raft_window_broken.png",
]

const T3_ASSETS: Array[String] = [
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_bow.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_stern.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_railing.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_wall.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_floor_beam.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_bulkhead.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_ladder.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_window.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_breach.png",
	"res://assets/sprites/hull_tiers/t3_ironclad/hull_t3_ironclad_window_broken.png",
]

const OPAQUE_WALL_FILES: Array[String] = [
	"hull_t1_raft_wall.png",
	"hull_t3_ironclad_wall.png",
]

const FONT_SHA: Dictionary = {
	"assets/fonts/touhouark_kai_medium.ttf": "eee1dda7d1a8a2c947943c5615fbb94d6ec0756cc169a3806d11039795b46f59",
	"assets/fonts/touhouark_serif_bold.otf": "feec784387176b690e6a80d164326b55a040c3cb6b613eeb730254e348f739b3",
	"assets/fonts/touhouark_serif_regular.otf": "da24f5353b86200c68a3a2364f08345019aca31d1505496f0b84c07a80021cd8",
	"assets/fonts/touhouark_serif_semibold.otf": "1b8a7751dc95869cd1abc1e5f9ddac3e01b833a591b4c6e049be75ba0752666c",
}

const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _run() -> void:
	_test_schema_and_manifest()
	_test_frozen_and_font_sha()
	_test_20_assets_and_imports()
	_test_hull_tier_system_3d_and_irreversible()
	await _test_sandbox_progression_modal_save_and_visuals()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _sha256_file(res_path: String) -> String:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(f.get_buffer(f.get_length()))
	f.close()
	return ctx.finish().hex_encode()


func _test_frozen_and_font_sha() -> void:
	for rel: String in FROZEN_SHA.keys():
		var actual: String = _sha256_file("res://" + rel)
		_check(actual == str(FROZEN_SHA[rel]), "frozen SHA256 unchanged: " + rel)
	for rel: String in FONT_SHA.keys():
		var actual: String = _sha256_file("res://" + rel)
		_check(actual == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)


func _test_schema_and_manifest() -> void:
	_check(SaveManagerScript.SCHEMA_VERSION == 1, "SaveManager.SCHEMA_VERSION == 1")
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites == 163")
	_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations == 301")


func _test_20_assets_and_imports() -> void:
	var all_assets: Array[String] = []
	all_assets.append_array(T1_ASSETS)
	all_assets.append_array(T3_ASSETS)
	_check(all_assets.size() == 20, "total new hull tier PNG count == 20")
	for path: String in all_assets:
		var abs_path: String = ProjectSettings.globalize_path(path)
		_check(FileAccess.file_exists(abs_path), "file exists: " + path)
		_check(FileAccess.file_exists(abs_path + ".import"), ".import exists: " + path)
		var tex: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D
		_check(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "ResourceLoader loads valid Texture2D: " + path)
		if tex != null:
			var img: Image = tex.get_image()
			_check(img != null and not img.is_empty(), "image valid: " + path)
			if img != null and not OPAQUE_WALL_FILES.has(path.get_file()):
				_check(img.detect_alpha() != Image.ALPHA_NONE, "cutout PNG has alpha: " + path)


func _build_test_grid(cols: int, floors: int) -> GridModel:
	var g := GridModel.new(12, 8, 64)
	for f: int in range(floors):
		for x: int in range(2, 2 + cols):
			g.set_cell_type(Vector2i(x, g.cell_y(f * 2)), GridModel.CellType.FLOOR)
			g.set_cell_type(Vector2i(x, g.cell_y(f * 2 + 1)), GridModel.CellType.FLOOR)
	return g


func _test_hull_tier_system_3d_and_irreversible() -> void:
	var sys := HullTierSystem.new()
	_check(sys.is_valid(), "HullTierSystem config valid")
	var tiers: Array[Dictionary] = sys.get_all_tiers()
	_check(tiers.size() == 3, "three hull tiers defined")
	_check(sys.unlocked_tier_index == 1 and sys.get_visual_tier_id() == "t1_raft", "initial unlocked=1, visual=t1_raft")

	# All 10 slots return valid Texture2D for all 3 tiers.
	for tier_id: String in ["t1_raft", "t2_wood", "t3_ironclad"]:
		for slot: String in HullTierSystem.TIER_SLOTS:
			var p: String = sys.get_texture_path(tier_id, slot)
			_check(not p.is_empty(), "%s.%s path non-empty" % [tier_id, slot])
			var tex: Texture2D = sys.get_texture(tier_id, slot)
			_check(tex != null, "%s.%s Texture2D valid" % [tier_id, slot])

	# Fallback on unknown tier/slot returns t2_wood default without crashing.
	var fb_path: String = sys.get_texture_path("unknown_tier", "bow")
	_check(fb_path == sys.get_texture_path("t2_wood", "bow"), "unknown tier falls back to t2_wood")

	# 三维条件判定：列数+层高够但船员不足 -> 不解锁 T2
	var g_t2 := _build_test_grid(6, 2)
	var r1: Dictionary = sys.evaluate_unlock(g_t2, 2)
	_check(not bool(r1.get("unlocked", false)) and sys.unlocked_tier_index == 1,
		"6 cols + 2 floors + 2 crew stays locked at T1")

	# 船员够、层高够，但列数不足 -> 不解锁 T2
	var g_narrow := _build_test_grid(5, 2)
	var r2: Dictionary = sys.evaluate_unlock(g_narrow, 3)
	_check(not bool(r2.get("unlocked", false)) and sys.unlocked_tier_index == 1,
		"5 cols + 2 floors + 3 crew stays locked at T1")

	# 满足 6 列 + 2 层 + 3 人 -> 解锁 T2（且 visual_tier_id 保持玩家原选择直到显式切换）
	var r3: Dictionary = sys.evaluate_unlock(g_t2, 3)
	_check(bool(r3.get("unlocked", false)) and sys.unlocked_tier_index == 2,
		"6 cols + 2 floors + 3 crew unlocks T2")
	_check(sys.get_visual_tier_id() == "t1_raft", "unlocking T2 does not force visual override before player choice")
	_check(sys.set_visual_tier("t2_wood") and sys.get_visual_tier_id() == "t2_wood", "player can switch visual to unlocked T2")
	_check(not sys.set_visual_tier("t3_ironclad"), "player cannot switch visual to locked T3")

	# 不可逆性：拆除甲板回到 4 列 1 层、船员 1 人 -> unlocked_tier_index 与 visual_tier_id 均不降阶
	var g_shrunk := _build_test_grid(4, 1)
	var r_shrink: Dictionary = sys.evaluate_unlock(g_shrunk, 1)
	_check(not bool(r_shrink.get("unlocked", false)) and sys.unlocked_tier_index == 2 and sys.get_visual_tier_id() == "t2_wood",
		"shrinking ship never downgrades unlocked_tier_index or visual_tier_id")

	# T3 条件：8 列 + 3 层 + 4 人 -> 仍停留在 T2
	var g_t3 := _build_test_grid(8, 3)
	var r4: Dictionary = sys.evaluate_unlock(g_t3, 4)
	_check(not bool(r4.get("unlocked", false)) and sys.unlocked_tier_index == 2,
		"8 cols + 3 floors + 4 crew stays at T2")

	# 满足 8 列 + 3 层 + 5 人 -> 解锁 T3
	var r5: Dictionary = sys.evaluate_unlock(g_t3, 5)
	_check(bool(r5.get("unlocked", false)) and sys.unlocked_tier_index == 3,
		"8 cols + 3 floors + 5 crew unlocks T3")
	_check(sys.set_visual_tier("t3_ironclad"), "player can equip unlocked T3")

	# 拆光甲板后依然保持 unlocked_tier_index == 3 & visual_tier_id == t3_ironclad
	sys.evaluate_unlock(g_shrunk, 1)
	_check(sys.unlocked_tier_index == 3 and sys.get_visual_tier_id() == "t3_ironclad",
		"T3 unlock & visual remain irreversible after demolition")

	# Debug override & clear restores visual_tier_id
	sys.set_debug_override("t1_raft")
	_check(str(sys.evaluate_tier(g_shrunk).get("id", "")) == "t1_raft", "override forces t1_raft")
	sys.set_debug_override("")
	_check(str(sys.evaluate_tier(g_shrunk).get("id", "")) == "t3_ironclad", "clearing override restores visual_tier_id")


func _test_sandbox_progression_modal_save_and_visuals() -> void:
	var game: Node = GAME.instantiate()
	game.launch_seed = 1729
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var view: GridView = game._view
	var hull: Node = game.hull
	var deck: Node = view.get_node_or_null("ExteriorDeckView")
	var edges: CabinEdgesView = view.edges
	var ledger: Control = game._ledger
	var modal: Control = game.hull_upgrade_modal
	var debug_panel: PanelContainer = game.debug_panel

	_check(view != null and hull != null and deck != null and edges != null, "core visual nodes present")
	_check(modal != null and modal.z_index == 115, "HullUpgradeModal present with z_index == 115")
	_check(view.get_hull_tier_id() == "t1_raft", "initial Day 1 hull tier is t1_raft")
	_check(ledger != null and ledger.get_hull_tier_button() != null and not ledger.get_hull_tier_button().visible,
		"HudLedger appearance button hidden at T1")

	# --- 1) 窗户缩比、1F 外凸窗背墙衬底与托架配色校验 ---
	var win_cells: Array[Vector2i] = game._ops.get_window_cells()
	_check(not win_cells.is_empty(), "ship has window cells")
	var first_win: Vector2i = win_cells[0]
	var cs: float = float(game._grid.cell_size)

	# T1 校验：缩比 0.75、1F 窗箱背墙衬底、T1 托架配色
	view.set_hull_tier_override("t1_raft")
	_check(is_equal_approx(view.get_window_scale_factor("t1_raft"), 0.75), "T1 window scale factor == 0.75")
	_check(view.has_window_backing_at(first_win), "T1 1F outboard window has back_wall backing")
	var t1_win_sp: Sprite2D = view._art_cell_sprites.get(first_win, null) as Sprite2D
	_check(t1_win_sp != null and is_equal_approx(t1_win_sp.texture.get_size().x * t1_win_sp.scale.x, cs * 0.75),
		"T1 rendered window width == 0.75 * cell_size")
	var t1_broken_entry: Dictionary = view._art_entries.get(GridView.ART_BROKEN_WINDOW_KEY, {}) as Dictionary
	var t1_broken_tex: Texture2D = t1_broken_entry.get("texture", null) as Texture2D
	var t1_broken_scale: Vector2 = t1_broken_entry.get("scale", Vector2.ZERO) as Vector2
	_check(t1_broken_tex != null and is_equal_approx(t1_broken_tex.get_size().x * t1_broken_scale.x, cs * 0.75),
		"T1 broken_window width matches 0.75 * cell_size")
	var pal_t1: Dictionary = hull.get_sill_palette("t1_raft")
	_check((pal_t1["main"] as Color).is_equal_approx(Color("#6D543C")), "T1 bracket uses weathered wood palette")

	# T2 校验：无额外背墙、原版托架配色不变
	view.set_hull_tier_override("t2_wood")
	_check(is_equal_approx(view.get_window_scale_factor("t2_wood"), 1.0), "T2 window scale factor == 1.0")
	_check(not view.has_window_backing_at(first_win), "T2 preserves original window without extra backing")
	var pal_t2: Dictionary = hull.get_sill_palette("t2_wood")
	_check((pal_t2["outline"] as Color).is_equal_approx(hull._wood.outline) and (pal_t2["main"] as Color).is_equal_approx(hull._wood.shadow),
		"T2 bracket preserves original _wood palette")

	# T3 校验：缩比 0.66（完好与碎窗一致）、1F 窗箱背墙衬底、暗枪灰铁板托架配色
	view.set_hull_tier_override("t3_ironclad")
	_check(is_equal_approx(view.get_window_scale_factor("t3_ironclad"), 0.66), "T3 window scale factor == 0.66")
	_check(view.has_window_backing_at(first_win), "T3 1F outboard window has back_wall backing")
	var t3_win_sp: Sprite2D = view._art_cell_sprites.get(first_win, null) as Sprite2D
	_check(t3_win_sp != null and is_equal_approx(t3_win_sp.texture.get_size().x * t3_win_sp.scale.x, cs * 0.66),
		"T3 rendered window width == 0.66 * cell_size")
	var t3_broken_entry: Dictionary = view._art_entries.get(GridView.ART_BROKEN_WINDOW_KEY, {}) as Dictionary
	var t3_broken_tex: Texture2D = t3_broken_entry.get("texture", null) as Texture2D
	var t3_broken_scale: Vector2 = t3_broken_entry.get("scale", Vector2.ZERO) as Vector2
	_check(t3_broken_tex != null and is_equal_approx(t3_broken_tex.get_size().x * t3_broken_scale.x, cs * 0.66),
		"T3 broken_window width matches 0.66 * cell_size")
	var pal_t3: Dictionary = hull.get_sill_palette("t3_ironclad")
	_check((pal_t3["main"] as Color).is_equal_approx(Color("#3F454C")) and (pal_t3["outline"] as Color).is_equal_approx(Color("#1A1D21")),
		"T3 bracket uses ironclad steel palette")
	_check(hull.get_sill_mode("t1_raft") == "l_frame_strut" and hull.get_sill_mode("t2_wood") == "l_frame_strut",
		"T1 and T2 preserve original L-frame + strut sill mode")
	_check(hull.get_sill_mode("t3_ironclad") == "t3_bow_pedestal_strut",
		"T3 restores left L-frame + strut and adds armored pedestal + extended strut on right bow")
	var t3_ped: Rect2 = hull.get_t3_bow_pedestal_rect()
	_check(is_equal_approx(t3_ped.position.x, -64.0) and is_equal_approx(t3_ped.end.x, 0.0) and t3_ped.size.y >= 32.0 and t3_ped.size.y <= 40.0,
		"T3 right bow pedestal is flush [-64, 0] and extends 32..40px downward")
	_check(hull.get_t3_strut_end_y(false) == -71.0 and hull.get_t3_strut_end_y(true) > -71.0,
		"T3 left strut kept at -71 and right strut extended downward onto lower bow bulwark")

	view.set_hull_tier_override("")

	# --- 2) 沙盒内三维解锁 + 奖励与外观解耦 + 账本顶栏自由切换 ---
	modal.enabled = true
	# 扩建到 6 列 2 层，但此时仅 1 人（船长）-> 不解锁 T2
	var g: GridModel = game._grid
	for x: int in range(3, 9):
		g.set_cell_type(Vector2i(x, g.cell_y(0)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(1)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(2)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(3)), GridModel.CellType.FLOOR)
	game.evaluate_hull_tier_progression(true)
	_check(view.hull_tiers.unlocked_tier_index == 1 and not modal.is_open(),
		"6 cols + 2 floors with only captain does not unlock T2")

	# 招募 2 名同伴（总人数 = 3），且船体满血 -> 触发 T2 解锁：发废料 12 + 满血转废料 4 = +16，弹确认窗
	game._crew.unlock_all_slots()
	var scrap_before_t2: int = game._economy.get_scrap()
	var pool: Array[Dictionary] = game._crew.get_registry().get_recruitable_companion_cards()
	_check(pool.size() >= 4, "recruitable crew pool >= 4")
	game._crew.recruit_companion(pool[0]["id"] as StringName)
	game._crew.recruit_companion(pool[1]["id"] as StringName)
	game.evaluate_hull_tier_progression(true)
	var scrap_after_t2: int = game._economy.get_scrap()
	_check(view.hull_tiers.unlocked_tier_index == 2, "6 cols + 2 floors + 3 crew unlocks T2 in sandbox")
	_check(scrap_after_t2 - scrap_before_t2 == 16,
		"T2 full-hull milestone grants +12 scrap and +4 full-hull bonus (got +%d)" % (scrap_after_t2 - scrap_before_t2))
	_check(modal.is_open(), "HullUpgradeModal opens on T2 unlock")

	# 选择「暂保当前外观」：外观保持 t1_raft，但奖励保留且账本顶栏切换按钮显示
	modal.keep_button.pressed.emit()
	_check(not modal.is_open(), "modal closes after choosing keep current")
	_check(view.get_hull_tier_id() == "t1_raft", "keep current preserves t1_raft visual")
	_check(game._economy.get_scrap() == scrap_after_t2, "keeping visual keeps full milestone reward")
	_check(ledger.get_hull_tier_button().visible, "HudLedger appearance button visible when unlocked >= 2")

	# 重复评估绝不重复发奖
	game.evaluate_hull_tier_progression(true)
	_check(game._economy.get_scrap() == scrap_after_t2 and not modal.is_open(),
		"re-evaluating T2 does not duplicate rewards or modal")

	# 账本顶栏切换按钮：从 t1_raft 切到 t2_wood 再切回 t1_raft
	ledger.get_hull_tier_button().pressed.emit()
	_check(view.get_hull_tier_id() == "t2_wood", "HudLedger button cycles t1_raft -> t2_wood")
	_check(ledger.get_hull_tier_button().text.contains("浮世木船"), "HudLedger button shows 浮世木船")

	# 扩建到 8 列 3 层 + 招募至 5 人 -> 触发 T3 解锁（废料 +20 + 满血转 +6 = +26，奉纳玉 +1）
	for x: int in range(2, 10):
		g.set_cell_type(Vector2i(x, g.cell_y(0)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(1)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(2)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(3)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(4)), GridModel.CellType.FLOOR)
		g.set_cell_type(Vector2i(x, g.cell_y(5)), GridModel.CellType.FLOOR)
	var scrap_before_t3: int = game._economy.get_scrap()
	var jade_before_t3: int = game._economy.get_spirit_jade()
	game._crew.recruit_companion(pool[2]["id"] as StringName)
	game._crew.recruit_companion(pool[3]["id"] as StringName)
	game.evaluate_hull_tier_progression(true)
	_check(view.hull_tiers.unlocked_tier_index == 3, "8 cols + 3 floors + 5 crew unlocks T3")
	_check(game._economy.get_scrap() - scrap_before_t3 == 26,
		"T3 full-hull milestone grants +26 scrap (got +%d)" % (game._economy.get_scrap() - scrap_before_t3))
	_check(game._economy.get_spirit_jade() - jade_before_t3 == 1, "T3 milestone grants +1 spirit jade")
	_check(modal.is_open(), "HullUpgradeModal opens on T3 unlock")
	modal.equip_button.pressed.emit()
	_check(view.get_hull_tier_id() == "t3_ironclad", "choosing equip switches visual to t3_ironclad")

	# --- 3) 存档持久化与老存档兼容 ---
	var saved_state: Dictionary = game.export_state()
	_check(saved_state.has("hull_tier_state"), "export_state includes hull_tier_state")
	var save_path := "user://test_baton26a4_save.json"
	var sm := SaveManagerScript.new(save_path)
	var write_err: Error = sm.write(saved_state)
	_check(write_err == OK, "SaveManager.write succeeds with hull_tier_state")
	var loaded: Dictionary = sm.read()
	_check(loaded.get("error", ERR_CANT_OPEN) == OK, "SaveManager.read validates hull_tier_state")

	# 切回 t1_raft 再读档，确认恢复为 unlocked=3 & visual=t3_ironclad
	game.set_hull_visual_tier("t1_raft")
	_check(view.get_hull_tier_id() == "t1_raft", "switched to t1_raft before reload")
	_check(game.import_state(loaded["state"] as Dictionary), "import_state succeeds")
	_check(view.hull_tiers.unlocked_tier_index == 3 and view.get_hull_tier_id() == "t3_ironclad",
		"reloaded save restores unlocked_tier_index=3 and visual_tier_id=t3_ironclad")

	# 老存档兼容：删除 hull_tier_state 字段后仍可通过 SaveManager 校验并安全读档且不误弹窗
	var legacy_state: Dictionary = (loaded["state"] as Dictionary).duplicate(true)
	legacy_state.erase("hull_tier_state")
	_check(sm.write(legacy_state) == OK, "SaveManager.write succeeds for legacy state without hull_tier_state")
	var loaded_legacy: Dictionary = sm.read()
	_check(loaded_legacy.get("error", ERR_CANT_OPEN) == OK, "SaveManager.read accepts legacy save without hull_tier_state")
	_check(game.import_state(loaded_legacy["state"] as Dictionary), "import_state succeeds for legacy save")
	_check(view.hull_tiers.unlocked_tier_index == 3 and view.get_hull_tier_id() == "t3_ironclad" and not modal.is_open(),
		"legacy save derives unlocked=3 & visual=t3_ironclad without false modal")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	# F1 下拉预览仍正常可用
	if debug_panel != null and debug_panel._hull_tier_list != null:
		_check(debug_panel._hull_tier_list.item_count == 4, "F1 hull tier dropdown has 4 items")
		debug_panel._select_hull_tier(1)
		_check(view.get_hull_tier_id() == "t1_raft", "F1 dropdown selects t1_raft")
		debug_panel._select_hull_tier(0)
		_check(view.get_hull_tier_id() == "t3_ironclad", "F1 dropdown restores visual_tier_id")

	game.free()
