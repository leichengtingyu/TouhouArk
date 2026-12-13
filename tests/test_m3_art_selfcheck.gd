extends Node
## M3 美术接入专项自检（v2 规格：纠正版尺寸表 + 背景 / 龙骨封边 / 梯子拼接 / 动态状态）。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m3_art_selfcheck.tscn
##
## 红线复核：贴图只进表现层。GridModel 的格子数据、占格数据与碰撞判定
## 一个字节都不能被美术层改动。

const M2_CONFIG_PATH: String = "res://data/m2_config.json"
const ART_MANIFEST_PATH: String = "res://data/art_manifest.json"
const ART_SPRITE_DIRS: Array[String] = [
	"res://assets/sprites/batch1",
	"res://assets/sprites/batch2",
	"res://assets/sprites/batch3",
]

## 甲板列（x = 6）：顶层封边 / 普通甲板 / 船底龙骨各占一格。
const FLOOR_TOP: Vector2i = Vector2i(6, 1)
const FLOOR_MID: Vector2i = Vector2i(6, 2)
const FLOOR_BOTTOM: Vector2i = Vector2i(6, 3)
## 梯子列（x = 3）：三段连续竖向梯子。
const LADDER_TOP: Vector2i = Vector2i(3, 2)
const LADDER_MID: Vector2i = Vector2i(3, 3)
const LADDER_BOTTOM: Vector2i = Vector2i(3, 4)
const CELL_WINDOW: Vector2i = Vector2i(10, 3)
const CELL_PARTITION: Vector2i = Vector2i(5, 3)
const CELL_HULL_WALL: Vector2i = Vector2i(7, 3)
## 清单里没配贴图的结构类型：必须回退白盒色块 + 短标签。
const CELL_SLAB: Vector2i = Vector2i(8, 3)
const CELL_PLATFORM: Vector2i = Vector2i(9, 3)
const CELL_ATRIUM: Vector2i = Vector2i(2, 3)
## 方块落位。
const CRATE_CELL: Vector2i = Vector2i(2, 5)
const MAT_CELL: Vector2i = Vector2i(4, 5)
const PUMP_CELL: Vector2i = Vector2i(8, 5)
const LEAK_CELL: Vector2i = Vector2i(5, 5)

var _passed: int = 0
var _failed: int = 0

var _grid: GridModel = null
var _view: GridView = null
var _player: Player = null
var _catalog: Dictionary = {}
var _crate_id: int = GridModel.NO_OCCUPANT
var _pump_id: int = GridModel.NO_OCCUPANT
var _mat_id: int = GridModel.NO_OCCUPANT


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	_build_world()

	_test_manifest()
	_test_import_preset()
	_test_backdrop()
	_test_cell_art()
	_test_keel_and_roof()
	_test_ladder_tiling()
	_test_fallback()
	_test_platform_art()
	_test_block_art()
	_test_pump_power_states()
	_test_dynamic_states()
	_test_player_art()
	_test_companion_art()
	_test_debug_toggle()
	_test_logic_untouched()
	_test_multideck_slab_platform_ladder()
	_test_multideck_roof_neighbor_and_badge()
	_test_readability_overlays()
	_test_step_2b3_polish()
	_test_p0_blackout_water_and_atrium_badge()
	_test_n1_water_tiers_broken_window_and_prompt()
	_test_n2_tristate_lighting_and_feedback()
	_test_n3_fix_redundant_pump_standby()
	_test_build_partition_art_and_pump_visual_recovery()
	_test_batch3_blocks_and_hud_art()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# —— 世界装配 ——

func _build_world() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	_grid = GridModel.from_config(config)
	_grid.allow_interior_windows = true
	_grid.set_cell_type(FLOOR_TOP, GridModel.CellType.FLOOR)
	_grid.set_cell_type(FLOOR_MID, GridModel.CellType.FLOOR)
	_grid.set_cell_type(FLOOR_BOTTOM, GridModel.CellType.FLOOR)
	_grid.set_cell_type(Vector2i(3, 1), GridModel.CellType.DECK_SLAB)
	_grid.set_cell_type(LADDER_TOP, GridModel.CellType.LADDER)
	_grid.set_cell_type(LADDER_MID, GridModel.CellType.LADDER)
	_grid.set_cell_type(LADDER_BOTTOM, GridModel.CellType.LADDER)
	_grid.set_cell_type(CELL_WINDOW, GridModel.CellType.WINDOW)
	_grid.set_cell_type(CELL_PARTITION, GridModel.CellType.PARTITION)
	_grid.set_cell_type(CELL_HULL_WALL, GridModel.CellType.HULL_WALL)
	_grid.set_cell_type(CELL_SLAB, GridModel.CellType.DECK_SLAB)
	_grid.set_cell_type(CELL_PLATFORM, GridModel.CellType.FLOOR)
	_grid.set_cell_type(CELL_ATRIUM, GridModel.CellType.ATRIUM_OPEN)
	_grid.set_platform(CELL_PLATFORM, true)
	for cell: Vector2i in [CRATE_CELL, MAT_CELL, MAT_CELL + Vector2i(1, 0), PUMP_CELL]:
		_grid.set_cell_type(cell, GridModel.CellType.FLOOR)

	_view = GridView.new()
	add_child(_view)
	_view.setup(_grid)

	var overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var extras: Array = config.get("blocks_extra", []) as Array
	_catalog = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	# 防撞箱 / 吸水垫 / 抽水泵：三种方块的贴图与占格都不同。
	_crate_id = _grid.place_occupant(
		CRATE_CELL, Vector2i(1, 1), true, 0.0, &"crate_1x1",
		GridModel.SLOT_FLOOR_SOLID, ["solid_body"]
	)
	_mat_id = _grid.place_occupant(
		MAT_CELL, Vector2i(2, 1), false, 0.5, &"mat_2x1",
		GridModel.SLOT_FLOOR_MAT, ["flood_walkway"]
	)
	_pump_id = _grid.place_occupant(
		PUMP_CELL, Vector2i(1, 1), true, 0.0, &"pump_1x1",
		GridModel.SLOT_FLOOR_SOLID, ["powered_pump"]
	)
	for occupant_id: int in [_crate_id, _mat_id, _pump_id]:
		var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
		if occupant == null:
			continue
		var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, occupant.block_type)
		if definition != null:
			_view.add_block_visual(occupant, definition)
	_view.refresh_cells()

	_player = Player.new()
	add_child(_player)
	_player.setup(_grid, FLOOR_BOTTOM)


# —— 用例组 ——

## 清单可读、条目齐全、贴图全部加载成功。
func _test_manifest() -> void:
	var manifest: Dictionary = ConfigLoader.load_dict(ART_MANIFEST_PATH)
	_check("美术清单可读", not manifest.is_empty())
	var sprites: Dictionary = manifest.get("sprites", {}) as Dictionary
	_check("清单里有 66 条 含专武双版本的贴图", sprites.size() == 66)
	var loaded: int = 0
	for key: Variant in sprites.keys():
		var entry: Dictionary = sprites[key] as Dictionary
		var texture_path: String = str(entry.get("texture", ""))
		if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
			if ResourceLoader.load(texture_path) is Texture2D:
				loaded += 1
	_check("66 张贴图全部加载成功", loaded == 66)
	_check("清单允许缺图回退白盒", bool(manifest.get("fallback_to_whitebox", false)))
	_check("清单指定 F3 调试切换", str(manifest.get("debug_toggle_action", "")) == "F3")
	# 灵梦五态统一 1×1 等高、底边对齐。
	var poses: int = 0
	for key: String in ["reimu_idle", "reimu_run", "reimu_hammer", "reimu_panic", "reimu_bail"]:
		var entry: Dictionary = sprites.get(key, {}) as Dictionary
		var span: Array = entry.get("grid_span", []) as Array
		if span.size() >= 2 and int(span[0]) == 1 and int(span[1]) == 1:
			if str(entry.get("anchor", "")) == "bottom_center":
				poses += 1
	_check("灵梦五态统一 1×1 底边对齐", poses == 5)
	# 荷取 / 魔理沙各五态统一 1×1 等高、底边对齐（Batch 2 同伴立绘）。
	var crew_poses: int = 0
	for key: String in [
		"nitori_idle", "nitori_walk", "nitori_work", "nitori_panic", "nitori_bail",
		"marisa_idle", "marisa_walk", "marisa_work", "marisa_slip", "marisa_bail",
	]:
		var entry: Dictionary = sprites.get(key, {}) as Dictionary
		var span: Array = entry.get("grid_span", []) as Array
		if span.size() >= 2 and int(span[0]) == 1 and int(span[1]) == 1:
			if str(entry.get("anchor", "")) == "bottom_center":
				crew_poses += 1
	_check("荷取与魔理沙共十态统一 1×1 底边对齐", crew_poses == 10)


## 导入预设：全部开启 Fix Alpha Border（防白边）。
func _test_import_preset() -> void:
	var checked: int = 0
	var all_fixed: bool = true
	for dir_path: String in ART_SPRITE_DIRS:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			all_fixed = false
			continue
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".png.import"):
				continue
			var file: FileAccess = FileAccess.open(dir_path + "/" + file_name, FileAccess.READ)
			if file == null:
				all_fixed = false
				continue
			var content: String = file.get_as_text()
			file.close()
			checked += 1
			if not content.contains("process/fix_alpha_border=true"):
				all_fixed = false
	_check("53 个导入预设全部存在", checked == 53)
	_check("导入预设全部开启 Fix Alpha Border", all_fixed)


## 和纸浮世绘背景：Z = -20 铺满视口，替掉纯黑夜空底色。
func _test_backdrop() -> void:
	_check("和纸背景已启用", _view.is_backdrop_enabled())
	var backdrop: Sprite2D = _view._art_backdrop
	_check("背景 Z = -20", backdrop != null and backdrop.z_index == GridView.ART_BACKDROP_Z)
	_check("背景铺满视口", backdrop != null and backdrop.scale.x > 0.0 and backdrop.position.x <= 0.0)
	_check("背景可见", backdrop != null and backdrop.visible)
	_check("纯黑底色矩形已让位", not _view._art_background_rect.visible)
	_check("夜空格让位给背景（白盒色块隐藏）", not _cell_rect_visible(Vector2i(0, 0)))
	_check("船舱内部底色仍然保留", _cell_rect_visible(CELL_ATRIUM))


## 有贴图的格子：画 Sprite2D，隐藏白盒色块与短标签。
func _test_cell_art() -> void:
	_check("隔墙格已换成贴图", _view.has_cell_art(CELL_PARTITION))
	_check("舱壁格已换成贴图", _view.has_cell_art(CELL_HULL_WALL))
	_check("舷窗格已换成贴图", _view.has_cell_art(CELL_WINDOW))
	_check("贴图格子隐藏了白盒色块", not _cell_rect_visible(CELL_HULL_WALL))
	_check("贴图格子隐藏了短标签", not _cell_label_visible(CELL_WINDOW))
	_check("短标签文本仍然保留", _cell_label_text(CELL_WINDOW) == "窗")


## 船底最下行渲染龙骨，顶层封边渲染屋顶，中间是普通甲板。
func _test_keel_and_roof() -> void:
	_check("船底最下行渲染龙骨", _view.get_cell_art_key(FLOOR_BOTTOM) == "hull_keel")
	_check("顶层封边渲染屋顶", _view.get_cell_art_key(FLOOR_TOP) == "deck_roof")
	_check("中间行是普通甲板", _view.get_cell_art_key(FLOOR_MID) == "deck_floor")
	_check("龙骨格已换成贴图", _view.has_cell_art(FLOOR_BOTTOM))
	_check("屋顶格已换成贴图", _view.has_cell_art(FLOOR_TOP))


## 梯子三段拼接：最上格 / 中间格 / 最下格各用一张。
func _test_ladder_tiling() -> void:
	_check("梯子最上格用 ladder_top", _view.get_cell_art_key(LADDER_TOP) == "ladder_top")
	_check("梯子中间格用 ladder_mid", _view.get_cell_art_key(LADDER_MID) == "ladder_mid")
	_check("梯子最下格用 ladder_bottom", _view.get_cell_art_key(LADDER_BOTTOM) == "ladder_bottom")
	_check("三段梯子都换成贴图", _view.has_cell_art(LADDER_TOP) and _view.has_cell_art(LADDER_MID) and _view.has_cell_art(LADDER_BOTTOM))


## 夹层板复用木梁贴图 + 缺贴图条目时自动回退白盒色块与短标签。
func _test_fallback() -> void:
	_check("夹层板已接入贴图", _view.has_cell_art(CELL_SLAB))
	_check("夹层板在美术模式下隐藏白盒色块", not _cell_rect_visible(CELL_SLAB))
	_check("夹层板在美术模式下隐藏“板”字标签", not _cell_label_visible(CELL_SLAB))
	_check("夹层板短标签文本仍然保留", _cell_label_text(CELL_SLAB) == "板")
	_check("清单开启白盒回退开关", _view.is_art_fallback_enabled())

	# 模拟缺失该条目时的白盒回退行为，测完后立即恢复。
	var saved: Dictionary = _view._art_entries[GridView.ART_DECK_SLAB_KEY] as Dictionary
	_view._art_entries.erase(GridView.ART_DECK_SLAB_KEY)
	_view.refresh_cells()
	_check("缺贴图条目时不生成贴图", not _view.has_cell_art(CELL_SLAB))
	_check("缺贴图条目时保留白盒色块", _cell_rect_visible(CELL_SLAB))
	_check("缺贴图条目时保留短标签", _cell_label_visible(CELL_SLAB))
	_check("缺贴图条目时短标签文本正确", _cell_label_text(CELL_SLAB) == "板")
	_view._art_entries[GridView.ART_DECK_SLAB_KEY] = saved
	_view.refresh_cells()
	_check("恢复清单条目后夹层板切回贴图", _view.has_cell_art(CELL_SLAB) and not _cell_label_visible(CELL_SLAB))


## 高架平台：换成 catwalk_platform 贴图并隐藏白盒踏板条与“台”字。
func _test_platform_art() -> void:
	_check("平台已换成贴图", _view.has_platform_art(CELL_PLATFORM))
	_check("平台白盒踏板条已隐藏", not _platform_bar_visible(CELL_PLATFORM))
	_check("平台“台”字短标签已隐藏", not _cell_label_visible(CELL_PLATFORM))


## 方块：防撞箱换贴图，2×1 吸水垫按占格矩形对齐。
func _test_block_art() -> void:
	_check("防撞箱已换成贴图", _view.has_block_art(_crate_id))
	_check("防撞箱白盒色块已隐藏", not _block_whitebox_visible(_crate_id))
	_check("吸水垫已换成贴图", _view.has_block_art(_mat_id))
	_check("吸水垫白盒色块已隐藏", not _block_whitebox_visible(_mat_id))
	var cell_size: float = float(_grid.cell_size)
	var expect: Vector2 = Vector2(float(MAT_CELL.x) * cell_size, float(MAT_CELL.y) * cell_size)
	var mat_sprite: Sprite2D = _view._art_block_sprites.get(_mat_id, null) as Sprite2D
	_check("吸水垫按 2×1 占格矩形对齐", mat_sprite != null and mat_sprite.position.is_equal_approx(expect))


## 抽水泵：通电 / 断电两态贴图。
func _test_pump_power_states() -> void:
	_check("抽水泵换成贴图", _view.has_block_art(_pump_id))
	_check("通电时用 water_pump_on", _view.get_block_art_key(&"pump_1x1") == "water_pump_on")
	var sprite: Sprite2D = _view._art_block_sprites.get(_pump_id, null) as Sprite2D
	_check("通电贴图是 water_pump_on", sprite != null and sprite.texture.resource_path.ends_with("water_pump_on.png"))
	_view.set_power_tripped(true)
	_check("跳闸后用 water_pump_off", _view.get_block_art_key(&"pump_1x1") == "water_pump_off")
	var off_sprite: Sprite2D = _view._art_block_sprites.get(_pump_id, null) as Sprite2D
	_check("断电贴图是 water_pump_off", off_sprite != null and off_sprite.texture.resource_path.ends_with("water_pump_off.png"))
	_view.set_power_tripped(false)
	_check("恢复供电后回到 water_pump_on", _view.get_block_art_key(&"pump_1x1") == "water_pump_on")


## 动态状态：破洞漏水叠加贴图，外缘舷窗切成破损态。
func _test_dynamic_states() -> void:
	EventBus.hazard_spawned.emit(&"leak", LEAK_CELL)
	_check("破洞漏水叠加 hull_leak_hole", _view.has_leak_art(LEAK_CELL))
	var leak_sprite: Sprite2D = _view._art_leak_sprites.get(LEAK_CELL, null) as Sprite2D
	_check("破洞贴图 Z = 19", leak_sprite != null and leak_sprite.z_index == 19)
	_check("破洞贴图用的是 hull_leak_hole", leak_sprite != null and leak_sprite.texture.resource_path.ends_with("hull_leak_hole.png"))

	EventBus.hazard_spawned.emit(&"window_threat", CELL_WINDOW)
	_check("外缘舷窗切成破损态", _view.is_cell_broken_window(CELL_WINDOW))
	_check("破损舷窗用 porthole_window_broken", _view.get_cell_art_key(CELL_WINDOW) == "porthole_window_broken")

	EventBus.hazard_resolved.emit(&"leak", LEAK_CELL, &"repaired")
	_check("危机结束后破洞贴图撤掉", not _view.has_leak_art(LEAK_CELL))
	EventBus.hazard_resolved.emit(&"window_threat", CELL_WINDOW, &"repaired")
	_check("危机结束后舷窗复原", not _view.is_cell_broken_window(CELL_WINDOW))
	_check("复原后用回 porthole_window", _view.get_cell_art_key(CELL_WINDOW) == "porthole_window")


## 灵梦立绘：五态等高贴底，向左移动水平翻转。
func _test_player_art() -> void:
	# 立绘节点在视图的每帧更新里建起来，先跑一帧再断言。
	_view._process(0.016)
	_check("灵梦立绘已生成", _view._art_player_sprite != null)
	_check("灵梦立绘等高贴底", _view._art_player_sprite != null and _view._art_player_sprite.scale.is_equal_approx(Vector2(0.5, 0.5)))
	_check("静止时用待机姿势", _view.get_player_art_key() == "reimu_idle")
	# 向左走：立绘水平翻转。
	_player.position.x -= 24.0
	_view._process(0.016)
	_check("向左移动时立绘翻转", _view.is_player_facing_left())
	_check("向左移动时用奔跑姿势", _view.get_player_art_key() == "reimu_run")
	_player.position.x += 48.0
	_view._process(0.016)
	_check("向右移动时立绘不翻转", not _view.is_player_facing_left())
	# 手动舀水：切 reimu_bail。
	_player._bailing = true
	_view._process(0.016)
	_check("手动舀水时用 reimu_bail", _view.get_player_art_key() == "reimu_bail")
	_player._bailing = false


## F3：一键在贴图视图与全白盒视图之间切换。
func _test_debug_toggle() -> void:
	_check("默认是贴图视图", not _view.is_art_whitebox_mode())

	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_F3
	event.pressed = true
	_view._unhandled_input(event)

	_check("F3 切到白盒调试视图", _view.is_art_whitebox_mode())
	_check("白盒视图隐藏了舷窗贴图", not _cell_sprite_visible(CELL_WINDOW))
	_check("白盒视图恢复舷窗色块", _cell_rect_visible(CELL_WINDOW))
	_check("白盒视图恢复短标签", _cell_label_visible(CELL_WINDOW))
	_check("白盒视图隐藏了方块贴图", not _block_sprite_visible(_crate_id))
	_check("白盒视图恢复方块色块", _block_whitebox_visible(_crate_id))
	_check("白盒视图撤下和纸背景", not _view._art_backdrop.visible)
	_check("白盒视图恢复纯黑底色", _view._art_background_rect.visible)

	_view._unhandled_input(event)
	_check("再按 F3 切回贴图视图", not _view.is_art_whitebox_mode())
	_check("贴图视图恢复舷窗贴图", _cell_sprite_visible(CELL_WINDOW))
	_check("贴图视图再次隐藏舷窗色块", not _cell_rect_visible(CELL_WINDOW))
	_check("贴图视图恢复和纸背景", _view._art_backdrop.visible)


## 表现层零副作用：GridModel 数据前后完全一致。
func _test_logic_untouched() -> void:
	var before: Dictionary = _grid.serialize()
	_view.set_art_whitebox_mode(true)
	_view.set_art_whitebox_mode(false)
	_view.refresh_cells()
	var after: Dictionary = _grid.serialize()
	_check("美术层没有改动任何格子数据", JSON.stringify(before) == JSON.stringify(after))
	_check("格子类型没被改写", _grid.get_cell_type(FLOOR_MID) == GridModel.CellType.FLOOR)
	_check("舷窗类型没被改写", _grid.get_cell_type(CELL_WINDOW) == GridModel.CellType.WINDOW)
	_check("梯子类型没被改写", _grid.get_cell_type(LADDER_MID) == GridModel.CellType.LADDER)
	_check("占格数据没被改写", _grid.get_occupant_id_at(CRATE_CELL) == _crate_id)
	_check("白盒标签文案没被改写", _view._cell_tag(CELL_WINDOW) == "窗")


## M3 表现层补丁：多楼层夹层板 + 高架平台 + 跨层梯子内壁与层级校验，及 F3 白盒回退。
func _test_multideck_slab_platform_ladder() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	# 底层 Deck 0（x=4..7, y=7..8）与外缘舷窗
	for x: int in range(4, 8):
		grid.set_cell_type(Vector2i(x, 7), GridModel.CellType.FLOOR)
		grid.set_cell_type(Vector2i(x, 8), GridModel.CellType.FLOOR)
	grid.set_cell_type(Vector2i(3, 7), GridModel.CellType.WINDOW)
	grid.set_cell_type(Vector2i(8, 7), GridModel.CellType.WINDOW)
	# 夹层 y=6：夹层板(4,6)/(6,6)/(7,6) + 跨层梯子(5,6)
	grid.set_cell_type(Vector2i(4, 6), GridModel.CellType.DECK_SLAB)
	grid.set_cell_type(Vector2i(5, 6), GridModel.CellType.LADDER)
	grid.set_cell_type(Vector2i(6, 6), GridModel.CellType.DECK_SLAB)
	grid.set_cell_type(Vector2i(7, 6), GridModel.CellType.DECK_SLAB)
	# 二层 Deck 1（x=4..7, y=4..5）与外缘舷窗
	for x: int in range(4, 8):
		grid.set_cell_type(Vector2i(x, 4), GridModel.CellType.FLOOR)
		grid.set_cell_type(Vector2i(x, 5), GridModel.CellType.FLOOR)
	grid.set_cell_type(Vector2i(3, 4), GridModel.CellType.WINDOW)
	grid.set_cell_type(Vector2i(8, 4), GridModel.CellType.WINDOW)
	# 高架平台：一格落在甲板上(6,7)，一格落在夹层旁虚空(8,6)（专测 VOID 底下的“台”字屏蔽）
	var plat_floor: Vector2i = Vector2i(6, 7)
	var plat_void: Vector2i = Vector2i(8, 6)
	grid.set_platform(plat_floor, true)
	grid.set_platform(plat_void, true)

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)

	var slab_cell: Vector2i = Vector2i(4, 6)
	var ladder_cell: Vector2i = Vector2i(5, 6)
	var slab_idx: int = view._cell_positions.find(slab_cell)
	var ladder_idx: int = view._cell_positions.find(ladder_cell)
	var plat_floor_idx: int = view._cell_positions.find(plat_floor)
	var plat_void_idx: int = view._cell_positions.find(plat_void)

	var slab_sprite: Sprite2D = view._art_cell_sprites.get(slab_cell, null) as Sprite2D
	var ladder_sprite: Sprite2D = view._art_cell_sprites.get(ladder_cell, null) as Sprite2D
	var cabin_wall_sprite: Sprite2D = view._art_cabin_sprites.get(ladder_cell, null) as Sprite2D
	var plat_floor_sprite: Sprite2D = view._art_platform_sprites.get(plat_floor, null) as Sprite2D
	var plat_void_sprite: Sprite2D = view._art_platform_sprites.get(plat_void, null) as Sprite2D

	# 1. 美术模式校验
	_check("夹层板生成有效艺术精灵", slab_sprite != null and is_instance_valid(slab_sprite) and slab_sprite.visible)
	_check("夹层板隐藏白盒底块", slab_idx >= 0 and not view._cell_rects[slab_idx].visible)
	_check("夹层板隐藏“板”字短标签", slab_idx >= 0 and not view._cell_labels[slab_idx].visible)

	_check("甲板高架平台生成有效精灵", plat_floor_sprite != null and is_instance_valid(plat_floor_sprite) and plat_floor_sprite.visible)
	_check("虚空高架平台生成有效精灵", plat_void_sprite != null and is_instance_valid(plat_void_sprite) and plat_void_sprite.visible)
	_check("高架平台隐藏白盒踏板条", not view._platform_rects[plat_floor].visible and not view._platform_rects[plat_void].visible)
	_check("甲板平台隐藏“台”字标签", plat_floor_idx >= 0 and not view._cell_labels[plat_floor_idx].visible)
	_check("虚空平台也隐藏“台”字标签", plat_void_idx >= 0 and not view._cell_labels[plat_void_idx].visible)
	var expected_plat_bottom: float = float(plat_void.y + 1) * float(grid.cell_size)
	_check("高架平台按底边对齐不盖死背景",
		plat_void_sprite != null and is_equal_approx(plat_void_sprite.position.y + plat_void_sprite.texture.get_size().y * plat_void_sprite.scale.y, expected_plat_bottom))

	_check("跨层梯子生成有效精灵", ladder_sprite != null and is_instance_valid(ladder_sprite) and ladder_sprite.visible)
	_check("梯子夹层格已铺设 Z=0 内壁背景精灵（不漏深蓝）",
		cabin_wall_sprite != null and is_instance_valid(cabin_wall_sprite) and cabin_wall_sprite.visible and cabin_wall_sprite.z_index == GridView.ART_CABIN_WALL_Z)
	_check("梯子 Z-index 高于内壁背景",
		ladder_sprite != null and cabin_wall_sprite != null and ladder_sprite.z_index > cabin_wall_sprite.z_index)
	_check("梯子 Z-index 高于夹层楼板接缝",
		ladder_sprite != null and slab_sprite != null and ladder_sprite.z_index > slab_sprite.z_index)
	_check("梯子 Z-index 高于高架平台",
		ladder_sprite != null and plat_floor_sprite != null and ladder_sprite.z_index > plat_floor_sprite.z_index)

	# 2. 切回 F3 白盒模式：相关艺术精灵隐藏并回退白盒与汉字
	view.set_art_whitebox_mode(true)
	_check("F3 白盒隐藏夹层板精灵", slab_sprite != null and not slab_sprite.visible)
	_check("F3 白盒恢复夹层板色块与“板”字", view._cell_rects[slab_idx].visible and view._cell_labels[slab_idx].visible)
	_check("F3 白盒隐藏高架平台精灵", plat_floor_sprite != null and not plat_floor_sprite.visible and plat_void_sprite != null and not plat_void_sprite.visible)
	_check("F3 白盒恢复高架平台踏板条与“台”字",
		view._platform_rects[plat_floor].visible and view._platform_rects[plat_void].visible and view._cell_labels[plat_void_idx].visible)
	_check("F3 白盒隐藏梯子与内壁精灵",
		ladder_sprite != null and not ladder_sprite.visible and cabin_wall_sprite != null and not cabin_wall_sprite.visible)
	_check("F3 白盒恢复梯子色块与“梯”字", view._cell_rects[ladder_idx].visible and view._cell_labels[ladder_idx].visible)

	# 3. 切回美术模式恢复
	view.set_art_whitebox_mode(false)
	_check("切回美术模式恢复夹层/平台/梯子/内壁精灵",
		slab_sprite.visible and plat_void_sprite.visible and ladder_sprite.visible and cabin_wall_sprite.visible)
	_check("切回美术模式再次屏蔽“板”“台”标签",
		not view._cell_labels[slab_idx].visible and not view._cell_labels[plat_void_idx].visible)

	view.free()


## M3 任务 B：多层叠建屋檐邻格感知（上方无遮挡才挂 deck_roof，拆除可恢复）+ 数值底衬样式校验。
func _test_multideck_roof_neighbor_and_badge() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)

	# 构建两层半不规则扩建：x=4..5 叠建到 Deck 1（y=4..5），x=6..7 保持仅 Deck 0（y=7..8）。
	ops.apply_build_ladder(Vector2i(5, 6))
	ops.apply_build_upper_deck(1, 4)
	ops.apply_build_upper_deck(1, 5)

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)
	view.refresh_cells()

	# 1. 上方无覆盖的顶层格生成 deck_roof；上方已有新舱室覆盖的底层格不再生成 deck_roof
	_check("二层顶格 (4,4) 正上方无覆盖 → 渲染 deck_roof", view.get_cell_art_key(Vector2i(4, 4)) == GridView.ART_ROOF_KEY)
	_check("二层顶格 (5,4) 正上方无覆盖 → 渲染 deck_roof", view.get_cell_art_key(Vector2i(5, 4)) == GridView.ART_ROOF_KEY)
	_check("露天一层的 (6,7) 正上方无覆盖 → 渲染 deck_roof", view.get_cell_art_key(Vector2i(6, 7)) == GridView.ART_ROOF_KEY)
	_check("被二层覆盖的底层 (4,7) 不再生成 deck_roof", view.get_cell_art_key(Vector2i(4, 7)) == "deck_floor")
	_check("被梯井覆盖的底层 (5,7) 不再生成 deck_roof", view.get_cell_art_key(Vector2i(5, 7)) == "deck_floor")
	_check("被覆盖的底层 (4,7) 不残留屋檐内壁精灵", not view.has_cabin_wall_art(Vector2i(4, 7)))

	# 即使只建夹层板 + 隔墙（该列上方非 FLOOR 而是 PARTITION），下方仍不能挂室外屋檐
	grid.set_cell_type(Vector2i(6, 6), GridModel.CellType.DECK_SLAB)
	grid.set_cell_type(Vector2i(6, 5), GridModel.CellType.PARTITION)
	grid.set_cell_type(Vector2i(6, 4), GridModel.CellType.PARTITION)
	view.refresh_cells()
	_check("正上方有 DECK_SLAB+隔墙覆盖时 (6,7) 不生成 deck_roof", view.get_cell_art_key(Vector2i(6, 7)) == "deck_floor")

	# 拆除上方覆盖并刷新：底层恢复 deck_roof 与内壁
	grid.set_cell_type(Vector2i(6, 4), GridModel.CellType.VOID)
	grid.set_cell_type(Vector2i(6, 5), GridModel.CellType.VOID)
	grid.set_cell_type(Vector2i(6, 6), GridModel.CellType.VOID)
	view.refresh_cells()
	_check("拆除上方结构后 (6,7) 恢复 deck_roof", view.get_cell_art_key(Vector2i(6, 7)) == GridView.ART_ROOF_KEY)
	_check("拆除上方结构后 (6,7) 恢复屋檐内壁精灵", view.has_cabin_wall_art(Vector2i(6, 7)))

	# 拆除正规二层 x=4 并刷新：x=4 底层恢复 deck_roof
	ops.apply_remove_at(Vector2i(4, 5))
	view.refresh_cells()
	_check("拆除二层 x=4 后 (4,7) 恢复 deck_roof", view.get_cell_art_key(Vector2i(4, 7)) == GridView.ART_ROOF_KEY)

	# 2. 水位数值底衬样式校验
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)
	flood.set_level_at(Vector2i(5, 8), 8.0)
	var badge_label: Label = view._water_labels.values()[0] as Label
	var badge_style: StyleBoxFlat = badge_label.get_theme_stylebox("normal") as StyleBoxFlat
	_check("水位数值标签带有深色半透明底衬",
		badge_style != null and badge_style.bg_color.a >= 0.65 and badge_style.bg_color.a <= 0.78)
	var width_short: float = badge_label.size.x
	flood.set_level_at(Vector2i(5, 8), 100.0)
	var width_long: float = badge_label.size.x
	_check("底衬宽度随两位/三位数字自适应扩展", width_long > width_short and badge_label.text == "100%")

	flood.dispose()
	view.free()


## M2 Step 2b-2 —— 通行结构视觉辨识强化（可站地板横梁 / 挑高柔化 / 实心墙与未打通隔墙立柱 / F3 白盒隔离）。
func _test_readability_overlays() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)

	# 搭建两座上层结构合拢出未打通隔墙 (6,4..5)，并在 x=5 打通挑高开口 (5,6)，x=7 建承重舱壁 (7,3)。
	ops.apply_build_ladder(Vector2i(4, 6))
	ops.apply_build_upper_deck(1, 4)
	ops.apply_build_upper_deck(1, 5)
	ops.apply_build_ladder(Vector2i(7, 6))
	ops.apply_build_upper_deck(1, 7)
	ops.apply_build_upper_deck(1, 6)
	ops.apply_remove_at(Vector2i(5, 6))
	ops.apply_build_platform(Vector2i(6, 7))
	ops.apply_build_ladder(Vector2i(4, 3))
	ops.apply_build_upper_deck(2, 4)
	ops.apply_build_upper_deck(2, 7)
	ops.apply_build_hull_wall(Vector2i(7, 3))

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)
	view.refresh_cells()

	# 1. 美术模式下可站地板横梁、高架平台横梁与挑高暗缝柔化校验。
	_check("美术模式下结构可读性强化层可见", view.is_readability_overlay_visible())
	_check("真实可站地板 (4,8) 绘制承重横梁", view.has_floor_beam_at(Vector2i(4, 8)))
	_check("真实可站地板 (4,5) 绘制承重横梁", view.has_floor_beam_at(Vector2i(4, 5)))
	_check("头顶净空行 (4,7) 不误绘地板横梁", not view.has_floor_beam_at(Vector2i(4, 7)))
	_check("头顶净空行 (5,4) 柔化室内假楼层暗缝", view.has_seam_softener_at(Vector2i(5, 4)))
	_check("挑高缺口上方悬空楼格 (5,5) 不绘制可站地板横梁", not view.has_floor_beam_at(Vector2i(5, 5)))
	_check("挑高开口 (5,6) 柔化垂直贯通暗缝", view.has_seam_softener_at(Vector2i(5, 6)))
	_check("高架平台 (6,7) 绘制平台踏面横梁", view.has_platform_beam_at(Vector2i(6, 7)))

	# 2. 实心外墙 / 未打通隔墙 / 承重舱壁厚木立柱 vs 已打通通道无立柱校验。
	_check("船体最左实心外墙 (4,5) 绘制外墙立柱", view.has_wall_pillar_at(Vector2i(4, 5), "exterior_left"))
	_check("船体最右实心外墙 (7,5) 绘制外墙立柱", view.has_wall_pillar_at(Vector2i(7, 5), "exterior_right"))
	_check("未打通隔墙 (6,5) 绘制厚木隔墙立柱", view.has_wall_pillar_at(Vector2i(6, 5), "partition"))
	_check("未打通隔墙 (6,4) 绘制厚木隔墙立柱", view.has_wall_pillar_at(Vector2i(6, 4), "partition"))
	_check("承重舱壁 (7,3) 绘制实心舱壁立柱", view.has_wall_pillar_at(Vector2i(7, 3), "hull_wall"))
	_check("已打通室内通道 (5,5) 与 (4,5) 之间不绘隔墙立柱", not view.has_wall_pillar_at(Vector2i(5, 5)))

	# 打通隔墙 (6,5) 后刷新：隔墙立柱立刻消失，形成可通行通道。
	ops.apply_remove_at(Vector2i(6, 5))
	view.refresh_cells()
	_check("打通隔墙后 (6,5) 移除隔墙立柱", not view.has_wall_pillar_at(Vector2i(6, 5), "partition"))
	_check("打通隔墙后 (6,5) 补上可站地板横梁", view.has_floor_beam_at(Vector2i(6, 5)))

	# 3. F3 切回白盒模式完全隐藏强化层，切回美术模式恢复。
	view.set_art_whitebox_mode(true)
	_check("F3 白盒模式下完全隐藏结构强化层", not view.is_readability_overlay_visible())
	view.set_art_whitebox_mode(false)
	_check("切回美术模式恢复结构强化层", view.is_readability_overlay_visible())

	view.free()


## M2 Step 2b-3 —— 破窗复原、外舷窗邻接、梯子跨格投影与平顶收口、明度分级与水密木框校验。
func _test_step_2b3_polish() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)

	# 构建：
	# - 底层 x=2..9；
	# - 左翼 x=3..4 上到二层（梯子 (4,6)）再上到三层（梯子 (4,3)，Deck 2 在 (4,2)）；
	# - 右翼 x=7..8 上到二层（梯子 (7,6)），且在 (8,6) 额外架一列正上方为空天 (8,5)=VOID 的露天梯子；
	# - 在二层 x=6 合拢出未打通隔墙 (6,4..5)，并在 (5,6) 打通挑高开口，在 (7,3) 建 HULL_WALL。
	for x: int in [3, 2, 8, 9]:
		ops.apply_expand_deck(0, x)
	ops.apply_build_ladder(Vector2i(4, 6))
	ops.apply_build_upper_deck(1, 4)
	ops.apply_build_upper_deck(1, 5)
	ops.apply_build_ladder(Vector2i(7, 6))
	ops.apply_build_upper_deck(1, 7)
	ops.apply_build_upper_deck(1, 6)
	ops.apply_remove_at(Vector2i(5, 6))
	ops.apply_build_ladder(Vector2i(4, 3))
	ops.apply_build_upper_deck(2, 4)
	ops.apply_build_upper_deck(2, 7)
	ops.apply_build_hull_wall(Vector2i(7, 3))
	# 露天梯子 (8,6)：上方 (8,5) 为 VOID 空天。
	ops.apply_build_ladder(Vector2i(8, 6))

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)
	view.refresh_cells()

	# 1. 破窗触发与黎明/白昼清场恢复
	var win_cell: Vector2i = Vector2i(1, 7)
	EventBus.hazard_spawned.emit(&"window_threat", win_cell)
	_check("2b-3 破窗触发后切为 porthole_window_broken", view.get_cell_art_key(win_cell) == "porthole_window_broken")
	EventBus.hazard_resolved.emit(&"window_threat", win_cell, &"repaired")
	_check("2b-3 修好后立即恢复 porthole_window", view.get_cell_art_key(win_cell) == "porthole_window")
	EventBus.hazard_spawned.emit(&"window_threat", win_cell)
	EventBus.phase_changed.emit(GameCycle.Phase.SUMMARY, GameCycle.Phase.NIGHT)
	_check("2b-3 夜间结束进入结算后清零破窗态", not view.is_cell_broken_window(win_cell) and view.get_cell_art_key(win_cell) == "porthole_window")

	# 2. 外舷窗邻接判定：凹字形内侧临海窗保留 porthole_window，左右被包夹后转为 hull_wall
	var concave_win: Vector2i = Vector2i(5, 1)
	grid.set_cell_type(concave_win, GridModel.CellType.WINDOW)
	view.refresh_cells()
	_check("2b-3 凹字形内侧临海窗 (5,1) 仍渲染 porthole_window", view.get_cell_art_key(concave_win) == "porthole_window")
	grid.set_cell_type(Vector2i(6, 1), GridModel.CellType.FLOOR)
	grid.set_cell_type(Vector2i(6, 2), GridModel.CellType.FLOOR)
	view.refresh_cells()
	_check("2b-3 左右被实体船舱包夹后 (5,1) 转为 hull_wall", view.get_cell_art_key(concave_win) == "hull_wall")

	# 3. 梯子垂直三格连贯投影 + 多层贯通衔接 + 空天平顶收口（不改 GridModel FLOOR 语义）
	_check("2b-3 室内投影不改底层格 FLOOR 逻辑类型", grid.get_cell_type(Vector2i(7, 7)) == GridModel.CellType.FLOOR and grid.get_cell_type(Vector2i(7, 8)) == GridModel.CellType.FLOOR)
	_check("2b-3 单层室内梯顶 (7,6) 用 ladder_top", view.get_ladder_visual_key(Vector2i(7, 6)) == "ladder_top" and not view.is_ladder_flat_top(Vector2i(7, 6)))
	_check("2b-3 室内投影中段 (7,7) 用 ladder_mid", view.get_ladder_visual_key(Vector2i(7, 7)) == "ladder_mid" and view.has_projected_ladder_art(Vector2i(7, 7)))
	_check("2b-3 室内投影底段 (7,8) 用 ladder_bottom", view.get_ladder_visual_key(Vector2i(7, 8)) == "ladder_bottom" and view.has_projected_ladder_art(Vector2i(7, 8)))
	_check("2b-3 多层连续梯列 x=4 顶格 (4,3) 用 ladder_top", view.get_ladder_visual_key(Vector2i(4, 3)) == "ladder_top")
	_check("2b-3 多层连续梯列 x=4 跨层交界 (4,5)(4,6) 均为 ladder_mid",
		view.get_ladder_visual_key(Vector2i(4, 5)) == "ladder_mid" and view.get_ladder_visual_key(Vector2i(4, 6)) == "ladder_mid")
	_check("2b-3 多层连续梯列 x=4 底层落地 (4,8) 用 ladder_bottom", view.get_ladder_visual_key(Vector2i(4, 8)) == "ladder_bottom")
	_check("2b-3 露天空天梯顶 (8,6) 启用平顶收口（不用弯钩 ladder_top）",
		view.is_ladder_flat_top(Vector2i(8, 6)) and view.get_ladder_visual_key(Vector2i(8, 6)) == "ladder_mid")
	var flat_sprite: Sprite2D = view._art_cell_sprites.get(Vector2i(8, 6), null) as Sprite2D
	_check("2b-3 空天平顶梯裁剪顶部凸出端", flat_sprite != null and flat_sprite.region_enabled)
	_check("2b-3 露天梯列向下投影 (8,7)=mid / (8,8)=bottom",
		view.get_ladder_visual_key(Vector2i(8, 7)) == "ladder_mid" and view.get_ladder_visual_key(Vector2i(8, 8)) == "ladder_bottom")

	# 4. 背景明度压暗、承重横梁过滤与未打通隔墙“水密木框 + 铁合页”（移除中央粗柱）
	var hull_mod: Color = view.get_cell_art_modulate(Vector2i(7, 3))
	var cabin_mod: Color = view.get_cabin_wall_modulate(Vector2i(4, 1))
	var atrium_mod: Color = view.get_cell_art_modulate(Vector2i(5, 6))
	_check("2b-3 hull_wall 背景精灵已压暗退后", hull_mod.r < 0.86 and hull_mod.g < 0.84 and hull_mod.b < 0.82)
	_check("2b-3 室内障子背板与挑高背景已适度压暗",
		cabin_mod.r < 0.85 and cabin_mod.g < 0.82 and cabin_mod.b < 0.78 \
		and atrium_mod.r < 0.85 and atrium_mod.g < 0.82 and atrium_mod.b < 0.78)
	_check("2b-3 挑高悬空 FLOOR (5,5) 不误绘横梁", not view.has_floor_beam_at(Vector2i(5, 5)))
	var part_entries: Array[Dictionary] = view.get_wall_pillar_entries_at(Vector2i(6, 5))
	var part_has_left_right_frames: bool = part_entries.size() == 2 \
		and (part_entries[0]["rect"] as Rect2).size.x <= GridView.ART_PARTITION_FRAME_WIDTH \
		and (part_entries[1]["rect"] as Rect2).size.x <= GridView.ART_PARTITION_FRAME_WIDTH
	_check("2b-3 未打通隔墙 (6,5) 改为两侧水密木框（移除中央 8px 粗柱）",
		part_has_left_right_frames and view.has_wall_pillar_at(Vector2i(6, 5), "partition") and view.has_wall_pillar_at(Vector2i(6, 5), "partition_right"))
	var ext_entries: Array[Dictionary] = view.get_wall_pillar_entries_at(Vector2i(7, 5))
	_check("2b-3 外墙保留 7px 厚实木立柱以区分水密框",
		not ext_entries.is_empty() and is_equal_approx((ext_entries[0]["rect"] as Rect2).size.x, GridView.ART_WALL_PILLAR_WIDTH))

	# 5. F3 白盒模式完全隐藏新增投影梯与强化层
	var proj_sprite: Sprite2D = view._art_ladder_sprites.get(Vector2i(7, 7), null) as Sprite2D
	view.set_art_whitebox_mode(true)
	_check("2b-3 F3 白盒隐藏跨格投影梯子", proj_sprite != null and not proj_sprite.visible)
	_check("2b-3 F3 白盒隐藏承重横梁与水密木框强化层", not view.is_readability_overlay_visible())
	view.set_art_whitebox_mode(false)
	_check("2b-3 切回美术模式恢复投影梯与强化层", proj_sprite != null and proj_sprite.visible and view.is_readability_overlay_visible())

	view.free()


## P0 热修美术层级核验：停电 >=65% 蓝水与水面线不被遮罩/木板吞没、ATRIUM_OPEN 百分比标签置顶、停电按 E 切挥槌。
func _test_p0_blackout_water_and_atrium_badge() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)
	ops.place_initial_breaker_box(config)

	for x: int in [3, 2, 8, 9]:
		ops.apply_expand_deck(0, x)
	ops.apply_build_ladder(Vector2i(7, 6))
	for x: int in [4, 5, 6, 7]:
		ops.apply_build_upper_deck(1, x)
	ops.apply_build_ladder(Vector2i(7, 3))
	for x: int in [4, 5, 6, 7]:
		ops.apply_build_upper_deck(2, x)
	ops.apply_remove_at(Vector2i(4, 6))

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)

	var player: Player = Player.new()
	add_child(player)
	player.setup_with_layout(grid, Vector2i(6, 8), ops.get_ground_rows(), ops.get_ladder_rows())
	player.bind_deck_ops(ops)
	player.bind_flood_system(flood)

	view.refresh_cells()
	flood.set_level_at(Vector2i(4, 6), 72.0)
	flood.advance(0.1)
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))

	_check("P0 美术态跳闸遮罩开启", view.is_power_outage_shown())
	_check("P0 美术态积水层高于 deck_floor(8) 与停电遮罩(16)", view.get_water_layer_z() > view.get_outage_layer_z() and view.get_water_layer_z() > 15)
	_check("P0 美术态 >=65% 积水矩形与水面线可见", comp != null and view.has_visible_water_rect(comp.id) and view.has_visible_water_surface_line(comp.id))
	_check("P0 水位标签层置顶于破洞贴图(19)之上", view.get_water_label_layer_z() > GridView.ART_LEAK_HOLE_Z)
	_check("P0 塞钱箱警示与合闸条置顶于所有水电与角色层之上", view.get_breaker_layer_z() > view.get_water_label_layer_z())
	_check("P0 被三层覆盖的挑高分舱 (4,4) 仍显示 72% 标签", comp != null and view.get_water_label_text(comp.id) == "72%")

	# 停电期间按 E 交互时立绘切挥槌，不一直死锁惊慌姿势。
	view._process(0.016)
	_check("P0 停电待机时为惊慌姿势", view.get_player_art_key() == "reimu_panic")
	view._on_player_repair_held(0.016)
	view._process(0.016)
	_check("P0 停电按 E 交互时切挥槌反馈", view.get_player_art_key() == "reimu_hammer")

	# F3 切白盒再切回：积水、标签与合闸条层级保持完整。
	view.set_art_whitebox_mode(true)
	_check("P0 F3 白盒模式积水与标签仍可见", comp != null and view.has_visible_water_rect(comp.id) and view.get_water_label_text(comp.id) == "72%")
	view.set_art_whitebox_mode(false)
	_check("P0 切回美术模式恢复合闸警示框", view.has_breaker_alert_frame())

	flood.dispose()
	player.free()
	view.free()


## N1 视觉与层级回归：水位五档预警配色 / 趋势符号、破窗无黑条穿帮、[E] 意图提示层 Z-index 与 F3 白盒兼容。
func _test_n1_water_tiers_broken_window_and_prompt() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)
	ops.place_initial_breaker_box(config)

	var root: Node2D = Node2D.new()
	add_child(root)

	var view: GridView = GridView.new()
	root.add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)

	var hazards: HazardManager = HazardManager.new()
	hazards.z_index = 31
	root.add_child(hazards)
	hazards.setup(config, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	hazards.bind_hull_ops(ops)

	var player: Player = Player.new()
	root.add_child(player)
	player.setup_with_layout(grid, Vector2i(5, 8), ops.get_ground_rows(), ops.get_ladder_rows())
	player.bind_deck_ops(ops)
	player.bind_flood_system(flood)
	player.bind_hazard_manager(hazards)
	player.repair_held.connect(func(d: float) -> void: player.execute_prioritized_interact(d, hazards))
	view.bind_player(player)
	view.bind_hazard_manager(hazards)

	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	_check("N1 初始化分舱有效", comp != null)

	# 1. 水位五档预警等级与底衬/文字配色区分（<30% / 35% / 58% / 70% / 85%）。
	var tier_colors: Array[Color] = []
	var tier_bgs: Array[Color] = []
	var test_levels: Array[float] = [20.0, 35.0, 58.0, 70.0, 85.0]
	for idx: int in range(test_levels.size()):
		var lv: float = test_levels[idx]
		flood.set_level_at(Vector2i(5, 8), lv)
		_check("N1 水位 %.0f%% 预警档位为 %d" % [lv, idx], view.get_water_warning_tier(lv) == idx)
		var style: StyleBoxFlat = view.get_water_label_style(comp.id)
		var font_col: Color = view.get_water_label_font_color(comp.id)
		_check("N1 水位 %.0f%% 标签样式有效" % lv, style != null)
		if style != null:
			tier_bgs.append(style.bg_color)
		tier_colors.append(font_col)
	_check("N1 五档文字颜色互有区分",
		not tier_colors[0].is_equal_approx(tier_colors[1]) \
		and not tier_colors[1].is_equal_approx(tier_colors[2]) \
		and not tier_colors[2].is_equal_approx(tier_colors[3]) \
		and not tier_colors[3].is_equal_approx(tier_colors[4]))
	_check("N1 >=65% 与 >=80% 底衬切入暗红/深红危警色",
		tier_bgs[3].r > tier_bgs[3].b and tier_bgs[4].r > tier_bgs[3].r)
	var style_85: StyleBoxFlat = view.get_water_label_style(comp.id)
	_check("N1 >=80% 红线边框加粗为 2px", style_85 != null and style_85.border_width_left == 2)
	var border_before_pulse: Color = style_85.border_color if style_85 != null else Color.BLACK
	view._process(0.25)
	var border_after_pulse: Color = style_85.border_color if style_85 != null else Color.BLACK
	_check("N1 >=80% 边框具备轻度呼吸高亮变化", not border_before_pulse.is_equal_approx(border_after_pulse))

	# 2. 底层左右破窗态（(3,7) 与 (8,7)）：未维修时不显示任何黑条底框，开始维修时居中不探出窗外海面。
	flood.set_phase(GameCycle.Phase.NIGHT)
	hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("N1 刷出左破窗 (3,7)", hazards.spawn_at(&"window_threat", Vector2i(3, 7)))
	_check("N1 刷出右破窗 (8,7)", hazards.spawn_at(&"window_threat", Vector2i(8, 7)))
	_check("N1 左右破窗均切入 porthole_window_broken",
		view.get_cell_art_key(Vector2i(3, 7)) == "porthole_window_broken" \
		and view.get_cell_art_key(Vector2i(8, 7)) == "porthole_window_broken")

	var active_hazards: Array[Interactable] = hazards.get_active_hazards()
	var bars_hidden_at_zero: bool = active_hazards.size() == 2
	var bars_centered_inside_cell: bool = true
	var cell_size: float = float(grid.cell_size)
	for h: Interactable in active_hazards:
		var bar_bg: ColorRect = h.get("_bar_bg") as ColorRect
		if bar_bg == null or bar_bg.visible:
			bars_hidden_at_zero = false
		if bar_bg != null:
			if bar_bg.position.x < 4.0 or bar_bg.position.x + bar_bg.size.x > cell_size - 4.0:
				bars_centered_inside_cell = false
	_check("N1 未开始维修破窗时进度条黑框彻底隐藏（无窗顶黑条穿帮）", bars_hidden_at_zero)
	_check("N1 破窗进度条收拢居中于窗口内部（不越界探出海面）", bars_centered_inside_cell)

	_check("N1 开始维修右破窗 (8,7)", hazards.repair_near(Vector2i(8, 7), 1.0))
	var right_win_hazard: Interactable = active_hazards[1]
	var right_bar_bg: ColorRect = right_win_hazard.get("_bar_bg") as ColorRect
	_check("N1 维修中才显示右破窗进度条", right_bar_bg != null and right_bar_bg.visible)

	# 验证 m2_sandbox 实际加载后 _hazards 坐标与缩放与 _view 完全同步（消除 48px 纵向偏移与缩放偏差）。
	var sandbox_packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	if sandbox_packed != null:
		var sandbox: Node = sandbox_packed.instantiate()
		add_child(sandbox)
		var s_view: GridView = sandbox.get_node_or_null("GridView") as GridView
		var s_hazards: HazardManager = sandbox.get_node_or_null("HazardManager") as HazardManager
		_check("N1 m2_sandbox 中 HazardManager 位置与缩放严格对齐 GridView",
			s_view != null and s_hazards != null \
			and s_hazards.position.is_equal_approx(s_view.position) \
			and s_hazards.scale.is_equal_approx(s_view.scale))
		sandbox.free()

	# 3. [E] 意图提示层 Z-index 高于停电遮罩与水位层，且 F3 切白盒模式正常可见。
	flood.set_level_at(Vector2i(5, 8), 72.0)
	flood.advance(0.1)
	player.set_active(true)
	player.position = player._cell_to_position(Vector2i(7, 8))
	player._cell = Vector2i(7, 8)
	view._process(0.016)
	_check("N1 [E] 意图提示层 Z-index 高于停电遮罩与水位层",
		view.get_interact_prompt_layer_z() > view.get_outage_layer_z() \
		and view.get_interact_prompt_layer_z() > view.get_water_layer_z())
	_check("N1 停电靠近塞钱箱时显示 [E] 合闸 胶囊",
		view.is_interact_prompt_visible() and view.get_interact_prompt_text() == "[E] 合闸")

	view.set_art_whitebox_mode(true)
	view._process(0.016)
	_check("N1 F3 切白盒模式时 [E] 意图提示仍然可见且无异常",
		view.is_interact_prompt_visible() and view.get_interact_prompt_text() == "[E] 合闸")
	view.set_art_whitebox_mode(false)

	flood.dispose()
	root.free()


## N2 昼夜/停电三态氛围光影 + F3 白盒隔离 + 涉水/舀水/水泵/危机聚焦反馈校验。
func _test_n2_tristate_lighting_and_feedback() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)
	ops.place_initial_breaker_box(config)

	var root: Node2D = Node2D.new()
	add_child(root)

	var view: GridView = GridView.new()
	root.add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)

	var overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var extras: Array = config.get("blocks_extra", []) as Array
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	# 在 (4,8) 铺 2×1 吸水垫，在 (6,8) 放 1 台抽水泵（(7,8) 为塞钱箱）。
	var mat_id: int = grid.place_occupant(Vector2i(4, 8), Vector2i(2, 1), false, 0.5, &"mat_2x1", GridModel.SLOT_FLOOR_MAT, ["flood_walkway"])
	var pump_id: int = grid.place_occupant(Vector2i(6, 8), Vector2i(1, 1), true, 0.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump"])
	for occ_id: int in [mat_id, pump_id]:
		var occ: GridModel.Occupant = grid.get_occupant(occ_id)
		var def: BlockDefinition = BlockCatalog.get_definition(catalog, occ.block_type)
		if occ != null and def != null:
			view.add_block_visual(occ, def)

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)

	var hazards: HazardManager = HazardManager.new()
	hazards.z_index = 31
	root.add_child(hazards)
	hazards.setup(config, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	hazards.bind_hull_ops(ops)

	var player: Player = Player.new()
	root.add_child(player)
	player.setup_with_layout(grid, Vector2i(5, 8), ops.get_ground_rows(), ops.get_ladder_rows())
	player.bind_deck_ops(ops)
	player.bind_flood_system(flood)
	player.bind_hazard_manager(hazards)
	player.repair_held.connect(func(d: float) -> void: player.execute_prioritized_interact(d, hazards))
	view.bind_player(player)
	view.bind_hazard_manager(hazards)

	# 1. 白昼态：无夜色压暗、无暖光与应急光晕。
	view.set_phase(GameCycle.Phase.DAY)
	_check("N2 白昼态标识为 day", view.get_lighting_state_name() == "day")
	_check("N2 白昼态背景保持纯白无夜色调制", view.get_backdrop_modulate().is_equal_approx(Color.WHITE))
	_check("N2 白昼态关闭暖光与应急光层", not view.is_atmosphere_glow_visible() and not view.is_emergency_glow_visible())

	# 2. 黑夜通电态：背景冷靛蓝压暗 + 室内暖黄灯火开启。
	flood.set_phase(GameCycle.Phase.NIGHT)
	hazards.set_phase(GameCycle.Phase.NIGHT)
	view.set_phase(GameCycle.Phase.NIGHT)
	_check("N2 黑夜通电态标识为 night_powered", view.get_lighting_state_name() == "night_powered")
	var night_mod: Color = view.get_backdrop_modulate()
	_check("N2 黑夜通电背景压暗偏冷靛蓝", night_mod.r < 0.72 and night_mod.b > night_mod.r)
	_check("N2 黑夜通电开启室内暖光层", view.is_atmosphere_glow_visible() and not view.is_emergency_glow_visible())

	# 3. 跳闸停电态：暖光熄灭，应急引导光开启，且水电分层 Z-index 保持高于遮罩。
	flood.set_level_at(Vector2i(5, 8), 72.0)
	flood.advance(0.1)
	_check("N2 跳闸停电态标识为 night_tripped", view.get_lighting_state_name() == "night_tripped")
	var tripped_mod: Color = view.get_backdrop_modulate()
	_check("N2 跳闸停电背景进一步加深偏暗蓝", tripped_mod.r < night_mod.r)
	_check("N2 跳闸后暖光熄灭并开启应急引导光", not view.is_atmosphere_glow_visible() and view.is_emergency_glow_visible())
	_check("N2 停电态水位/标签/合闸条 Z-index 高于停电遮罩",
		view.get_water_layer_z() > view.get_outage_layer_z() \
		and view.get_water_label_layer_z() > view.get_water_layer_z() \
		and view.get_breaker_layer_z() > view.get_water_label_layer_z())
	_check("N2-fix 跳闸警示框改为纯空心描边（内部填充 alpha <= 0.06 不遮挡塞钱箱与主角）",
		view.has_breaker_alert_frame() and view.get_breaker_alert_fill_alpha() <= 0.06)

	# 4. F3 白盒模式安全隔离：关闭夜色压暗与所有光影叠加。
	view.set_art_whitebox_mode(true)
	_check("N2 F3 白盒模式标识为 whitebox", view.get_lighting_state_name() == "whitebox")
	_check("N2 F3 白盒模式还原背景调制并关闭氛围/应急光层",
		view.get_backdrop_modulate().is_equal_approx(Color.WHITE) \
		and not view.is_atmosphere_glow_visible() \
		and not view.is_emergency_glow_visible())
	view.set_art_whitebox_mode(false)
	_check("N2 切回美术模式恢复当前停电氛围", view.get_lighting_state_name() == "night_tripped" and view.is_emergency_glow_visible())

	# 5. 合闸瞬间触发短促暖光回闪。
	player.set_active(true)
	player.position = player._cell_to_position(Vector2i(7, 8))
	player._cell = Vector2i(7, 8)
	player.hold_interact(1.2)
	_check("N2 合闸恢复供电触发暖光回闪", view.get_lighting_state_name() == "night_powered" and view.get_power_flash_remaining() > 0.1)

	# 6. 涉水减速脚感 vs mat_2x1 免疫开关 + 舀水/水泵运转 + 活跃危机聚焦框。
	flood.set_level_at(Vector2i(5, 8), 45.0)
	# (7,8) 无吸水垫且水位 45% >= 30% -> 显示涉水减速提示。
	view._process(0.016)
	_check("N2 普通积水格 (>=30%) 开启涉水减速提示", view.is_wading_feedback_shown())
	_check("N2 通电有水时抽水泵进入运转反馈态", view.is_pump_working_visual(pump_id))

	# 踏上 mat_2x1 ((4,8)..(5,8)) -> 涉水减速提示立即消失。
	player.position = player._cell_to_position(Vector2i(5, 8))
	player._cell = Vector2i(5, 8)
	view._process(0.016)
	_check("N2 踏上防滑垫 mat_2x1 后涉水提示立刻消失", not view.is_wading_feedback_shown())

	# 在 (5,8) 按住 E 舀水（无相邻危机、未跳闸）-> 显示舀水反馈；刷出危机后显示脉冲聚焦框。
	player.position = player._cell_to_position(Vector2i(4, 8))
	player._cell = Vector2i(4, 8)
	player.hold_interact(0.2)
	view._process(0.016)
	_check("N2 按 E 舀水时显示 -4%/s 舀水反馈", view.is_bail_feedback_shown())

	_check("N2 刷出外缘撞窗危机 (3,7)", hazards.spawn_at(&"window_threat", Vector2i(3, 7)))
	_check("N3 刷出底层破洞危机 (5,8)", hazards.spawn_at(&"leak", Vector2i(5, 8)))
	view._process(0.016)
	_check("N2 活跃危机聚焦脉冲框计数为 2 且 Z-index 高于遮罩",
		view.get_active_hazard_focus_count() == 2 and view.get_hazard_focus_layer_z() > view.get_outage_layer_z())
	var leak_sprite_n3: Sprite2D = view._art_leak_sprites.get(Vector2i(5, 8), null) as Sprite2D
	_check("N3 hull_leak_hole 精灵 Z-index == 19（高于积水/遮罩且严格低于主角 20、进度条 31 与聚焦框 33）",
		leak_sprite_n3 != null \
		and leak_sprite_n3.z_index == 19 \
		and leak_sprite_n3.z_index > view.get_outage_layer_z() \
		and leak_sprite_n3.z_index > view.get_water_layer_z() \
		and leak_sprite_n3.z_index > GridView.EMERGENCY_GLOW_LAYER_Z \
		and leak_sprite_n3.z_index < player.z_index \
		and leak_sprite_n3.z_index < hazards.z_index \
		and leak_sprite_n3.z_index < view.get_hazard_focus_layer_z())

	# 7. 过载缓冲胶囊与 [E] 意图胶囊同格重叠避让 + 进入 SUMMARY 后全屏冷暗遮罩立即隐藏。
	player.position = player._cell_to_position(Vector2i(7, 8))
	player._cell = Vector2i(7, 8)
	view._process(0.016)
	if view.is_breaker_buffer_visible() and view.is_interact_prompt_visible():
		var buf_label: Label = view.get("_breaker_buffer_label") as Label
		var prompt_label: Label = view.get("_interact_prompt_label") as Label
		var buf_rect: Rect2 = Rect2(buf_label.position, buf_label.size)
		var prompt_rect: Rect2 = Rect2(prompt_label.position, prompt_label.size)
		_check("N2-fix 过载缓冲标签与 [E] 意图胶囊上下避让无重叠", not buf_rect.intersects(prompt_rect))
	else:
		_check("N2-fix 过载缓冲与 [E] 意图胶囊均正常显示", false)

	flood.advance(15.1)
	flood.set_level_at(Vector2i(5, 8), 72.0)
	flood.advance(0.1)
	_check("N2-fix 再次跳闸后夜间停电遮罩激活", flood.is_power_tripped() and view.is_power_outage_shown())
	view.set_phase(GameCycle.Phase.SUMMARY)
	_check("N2-fix 进入 SUMMARY 结算后全屏冷暗停电遮罩已隐藏", not view.is_power_outage_shown())

	flood.dispose()
	root.free()


## N3-fix 合并双泵舱冗余待机表现：生效泵保持运转/暖光，冗余泵切 water_pump_off + 无暖光无喷水 + 待机微标 + 白盒兼容。
func _test_n3_fix_redundant_pump_standby() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)
	ops.place_initial_breaker_box(config)

	# 搭建二层左舱 (4..5, 5) 与右舱 (7, 5)，由 (6, 4..5) 隔墙分隔。
	ops.apply_build_ladder(Vector2i(4, 6))
	ops.apply_build_upper_deck(1, 4)
	ops.apply_build_upper_deck(1, 5)
	ops.apply_build_ladder(Vector2i(7, 6))
	ops.apply_build_upper_deck(1, 7)
	ops.apply_build_upper_deck(1, 6)

	var root: Node2D = Node2D.new()
	add_child(root)
	var view: GridView = GridView.new()
	root.add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)

	var overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var extras: Array = config.get("blocks_extra", []) as Array
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	var pump_left_id: int = grid.place_occupant(Vector2i(5, 5), Vector2i(1, 1), true, 0.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump"])
	var pump_right_id: int = grid.place_occupant(Vector2i(7, 5), Vector2i(1, 1), true, 0.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump"])
	for occ_id: int in [pump_left_id, pump_right_id]:
		var occ: GridModel.Occupant = grid.get_occupant(occ_id)
		var def: BlockDefinition = BlockCatalog.get_definition(catalog, occ.block_type)
		if occ != null and def != null:
			view.add_block_visual(occ, def)

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)

	flood.set_phase(GameCycle.Phase.NIGHT)
	view.set_phase(GameCycle.Phase.NIGHT)
	flood.set_level_at(Vector2i(5, 5), 40.0)
	flood.set_level_at(Vector2i(7, 5), 40.0)
	view._process(0.016)
	_check("N3-fix 合并前两独立分舱泵均渲染 water_pump_on 且发光运转",
		view.get_occupant_art_key(pump_left_id) == "water_pump_on" \
		and view.get_occupant_art_key(pump_right_id) == "water_pump_on" \
		and view.is_pump_glowing_visual(pump_left_id) \
		and view.is_pump_glowing_visual(pump_right_id) \
		and view.is_pump_working_visual(pump_left_id) \
		and view.is_pump_working_visual(pump_right_id) \
		and view.get_redundant_pump_badge_count() == 0)

	# 拆除隔墙 (6,5) 合并为大通舱：左泵 (5,5) 保持生效，右泵 (7,5) 自动切为冗余待机表现。
	var remove_res: Dictionary = ops.apply_remove_at(Vector2i(6, 5))
	_check("N3-fix 拆隔墙 (6,5) 合并两分舱", StringName(remove_res.get("reason", &"")) == M2DeckOps.OK)
	EventBus.grid_changed.emit()
	view._process(0.016)

	var left_sprite: Sprite2D = view._art_block_sprites.get(pump_left_id, null) as Sprite2D
	var right_sprite: Sprite2D = view._art_block_sprites.get(pump_right_id, null) as Sprite2D
	_check("N3-fix 合并后生效泵 (5,5) 保持 water_pump_on 且贴图正确",
		view.get_occupant_art_key(pump_left_id) == "water_pump_on" \
		and left_sprite != null and left_sprite.texture.resource_path.ends_with("water_pump_on.png"))
	_check("N3-fix 合并后生效泵 (5,5) 保持暖光与运转喷水资格",
		view.is_pump_glowing_visual(pump_left_id) \
		and view.is_pump_working_visual(pump_left_id) \
		and not view.is_pump_redundant_badge_shown(pump_left_id))

	_check("N3-fix 合并后冗余泵 (7,5) 强制切换 water_pump_off",
		view.get_occupant_art_key(pump_right_id) == "water_pump_off" \
		and right_sprite != null and right_sprite.texture.resource_path.ends_with("water_pump_off.png"))
	_check("N3-fix 合并后冗余泵 (7,5) 关闭暖光与运转喷水动效",
		not view.is_pump_glowing_visual(pump_right_id) \
		and not view.is_pump_working_visual(pump_right_id))
	_check("N3-fix 合并后冗余泵 (7,5) 显示超限待机微标",
		view.is_pump_redundant_badge_shown(pump_right_id) \
		and view.get_pump_redundant_badge_text(pump_right_id) == "超限待机")

	# F3 白盒模式兼容：仍区分生效泵与超限待机泵，且恢复美术后一致。
	view.set_art_whitebox_mode(true)
	view._process(0.016)
	var left_visual: BlockVisual = view._visuals.get(pump_left_id, null) as BlockVisual
	var right_visual: BlockVisual = view._visuals.get(pump_right_id, null) as BlockVisual
	_check("N3-fix F3 白盒模式下生效泵保持通电态、冗余泵呈待机态且微标仍可见",
		left_visual != null and left_visual.is_powered() \
		and right_visual != null and not right_visual.is_powered() \
		and view.is_pump_redundant_badge_shown(pump_right_id))
	view.set_art_whitebox_mode(false)
	view._process(0.016)

	# 补建隔墙拆回两独立分舱后，两台泵均恢复正常运转且待机微标自动撤除。
	grid.set_cell_type(Vector2i(6, 4), GridModel.CellType.PARTITION)
	grid.set_cell_type(Vector2i(6, 5), GridModel.CellType.PARTITION)
	EventBus.grid_changed.emit()
	flood.set_level_at(Vector2i(7, 5), 40.0)
	view._process(0.016)
	_check("N3-fix 补建隔墙恢复分舱后右泵 (7,5) 自动复工并撤除待机微标",
		view.get_occupant_art_key(pump_right_id) == "water_pump_on" \
		and view.is_pump_glowing_visual(pump_right_id) \
		and view.is_pump_working_visual(pump_right_id) \
		and view.get_redundant_pump_badge_count() == 0)

	flood.dispose()
	root.free()


## BUILD_PARTITION 新建隔墙在美术模式下渲染 2b-3 水密木框+铁合页+隔门贴图、白盒兼容与泵复工联动。
func _test_build_partition_art_and_pump_visual_recovery() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)

	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)
	ops.place_initial_breaker_box(config)

	ops.apply_build_ladder(Vector2i(4, 6))
	ops.apply_build_upper_deck(1, 4)
	ops.apply_build_upper_deck(1, 5)
	ops.apply_build_ladder(Vector2i(7, 6))
	ops.apply_build_upper_deck(1, 7)
	ops.apply_build_upper_deck(1, 6)

	var root: Node2D = Node2D.new()
	add_child(root)
	var view: GridView = GridView.new()
	root.add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)

	var overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var extras: Array = config.get("blocks_extra", []) as Array
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	var pump_left_id: int = grid.place_occupant(Vector2i(5, 5), Vector2i(1, 1), true, 0.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump"])
	var pump_right_id: int = grid.place_occupant(Vector2i(7, 5), Vector2i(1, 1), true, 0.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump"])
	for occ_id: int in [pump_left_id, pump_right_id]:
		var occ: GridModel.Occupant = grid.get_occupant(occ_id)
		var def: BlockDefinition = BlockCatalog.get_definition(catalog, occ.block_type)
		if occ != null and def != null:
			view.add_block_visual(occ, def)

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, config.get("flood", {}) as Dictionary)
	view.bind_flood_system(flood)

	var economy: ScrapEconomy = ScrapEconomy.new()
	root.add_child(economy)
	economy.setup(config, true)
	economy.add_scrap(500, ScrapEconomy.REASON_NIGHT_SURVIVE)

	var controller: BuildController = BuildController.new()
	root.add_child(controller)
	controller.setup(grid, view, catalog)
	controller.setup_m2(ops, economy)
	controller.set_phase(GameCycle.Phase.DAY)

	# 1. 先打通 (6,5) 让右泵 (7,5) 进入超限待机态。
	_check("BUILD_PARTITION 美术测试：打通隔墙 (6,5) 成功", controller._try_remove_m2(Vector2i(6, 5)))
	flood.set_phase(GameCycle.Phase.NIGHT)
	view.set_phase(GameCycle.Phase.NIGHT)
	flood.set_level_at(Vector2i(5, 5), 40.0)
	view._process(0.016)
	_check("打通后右泵 (7,5) 处于冗余待机态并显示超限待机微标",
		view.get_occupant_art_key(pump_right_id) == "water_pump_off" \
		and view.is_pump_redundant_badge_shown(pump_right_id))

	# 2. 切回白昼并用 BUILD_PARTITION 重新砌回 (6,5) 隔墙。
	flood.set_phase(GameCycle.Phase.DAY)
	view.set_phase(GameCycle.Phase.DAY)
	controller.set_phase(GameCycle.Phase.DAY)
	controller.set_mode(BuildController.BuildMode.BUILD_PARTITION)
	var preview: Dictionary = controller.get_preview_state(Vector2i(6, 5))
	_check("BUILD_PARTITION 预览高亮层级高于美术贴图且尺寸为 1×2",
		int(preview["state"]) == BuildController.PreviewState.OK \
		and preview["origin"] == Vector2i(6, 4) \
		and preview["size"] == Vector2i(1, 2) \
		and view._highlight_layer.z_index > 15)

	_check("通过 BuildController._try_build_partition(6,5) 砌回隔墙成功", controller._try_build_partition(Vector2i(6, 5)))
	_check("新建隔墙 (6,4..5) 渲染 wall_partition 隔门贴图",
		view.has_cell_art(Vector2i(6, 4)) \
		and view.has_cell_art(Vector2i(6, 5)) \
		and view.get_cell_art_key(Vector2i(6, 4)) == "wall_partition" \
		and view.get_cell_art_key(Vector2i(6, 5)) == "wall_partition")
	_check("新建隔墙 (6,4..5) 同步渲染 2b-3 双侧水密木框与铁合页条目",
		view.has_wall_pillar_at(Vector2i(6, 4), "partition") \
		and view.has_wall_pillar_at(Vector2i(6, 4), "partition_right") \
		and view.has_wall_pillar_at(Vector2i(6, 5), "partition") \
		and view.has_wall_pillar_at(Vector2i(6, 5), "partition_right"))

	# 入夜后两台泵均恢复亮灯/运转并撤除超限待机微标。
	flood.set_phase(GameCycle.Phase.NIGHT)
	view.set_phase(GameCycle.Phase.NIGHT)
	flood.set_level_at(Vector2i(7, 5), 40.0)
	view._process(0.016)
	_check("BUILD_PARTITION 砌回隔墙后右泵 (7,5) 恢复 water_pump_on、暖光与运转并移除超限待机微标",
		view.get_occupant_art_key(pump_right_id) == "water_pump_on" \
		and view.is_pump_glowing_visual(pump_right_id) \
		and view.is_pump_working_visual(pump_right_id) \
		and view.get_redundant_pump_badge_count() == 0)

	# 3. F3 白盒模式兼容。
	view.set_art_whitebox_mode(true)
	var idx_top: int = view._cell_positions.find(Vector2i(6, 4))
	var idx_bot: int = view._cell_positions.find(Vector2i(6, 5))
	_check("F3 白盒模式下新建隔墙隐藏 2b-3 叠层并显示白盒隔墙色块与「隔」短标签",
		not view.is_readability_overlay_visible() \
		and idx_top >= 0 and idx_bot >= 0 \
		and view._cell_rects[idx_bot].visible \
		and view._cell_rects[idx_bot].color.is_equal_approx(GridView.COLOR_PARTITION) \
		and view._cell_labels[idx_bot].visible \
		and view._cell_labels[idx_bot].text == "隔")
	view.set_art_whitebox_mode(false)
	_check("退出 F3 后新建隔墙恢复美术贴图与 2b-3 水密木框",
		view.is_readability_overlay_visible() \
		and view.has_cell_art(Vector2i(6, 5)) \
		and view.has_wall_pillar_at(Vector2i(6, 5), "partition"))

	flood.dispose()
	root.free()


## 同伴立绘接入：清单条目可解析、姿势随状态切换、几何对齐、F3 白盒兼容与虚拟卡缺图回退。
func _test_companion_art() -> void:
	var library: CrewArtLibrary = CrewArtLibrary.new()
	var cached: int = library.load_from_manifest()
	_check("同伴立绘解析器缓存全部清单条目", cached == 66)

	var registry: CrewCardRegistry = CrewCardRegistry.new()
	registry.load_from_file()
	var nitori_card: Dictionary = registry.get_card(&"nitori")
	var marisa_card: Dictionary = registry.get_card(&"marisa")
	_check("角色卡 art_key 与清单文件名前缀对齐",
		str(nitori_card.get("art_key", "")) == "nitori" and str(marisa_card.get("art_key", "")) == "marisa")

	# 1) 荷取：待命 / 赶路 / 抢修 / 合闸 / 舀水 / 停电惊慌逐态切换。
	var nitori_state: CrewSystem.CompanionState = _make_companion_state(nitori_card)
	var nitori_actor: CompanionActor = CompanionActor.new()
	add_child(nitori_actor)
	nitori_actor.setup(nitori_state, 64)
	nitori_actor.bind_art_library(library)
	_check("荷取待命显示 idle 立绘并隐藏纯色方块与短标签",
		nitori_actor.get_art_pose_key() == "nitori_idle" and nitori_actor.is_art_shown()
		and not nitori_actor._body_panel.visible and not nitori_actor._tag_label.visible)

	nitori_state.action = CrewSystem.ACTION_MOVING
	nitori_actor.sync_from_state()
	_check("荷取赶路切换 walk 立绘", nitori_actor.get_art_pose_key() == "nitori_walk")
	nitori_state.action = CrewSystem.ACTION_REPAIR
	nitori_actor.sync_from_state()
	_check("荷取抢修切换 work 立绘", nitori_actor.get_art_pose_key() == "nitori_work")
	nitori_state.action = CrewSystem.ACTION_BREAKER
	nitori_actor.sync_from_state()
	_check("荷取合闸复用 work 立绘", nitori_actor.get_art_pose_key() == "nitori_work")
	nitori_state.action = CrewSystem.ACTION_BAIL
	nitori_actor.sync_from_state()
	_check("荷取舀水切换 bail 立绘", nitori_actor.get_art_pose_key() == "nitori_bail")
	nitori_state.action = CrewSystem.ACTION_IDLE
	nitori_actor.set_panic(true)
	_check("荷取停电惊慌切换 panic 立绘", nitori_actor.get_art_pose_key() == "nitori_panic")
	nitori_actor.set_panic(false)
	nitori_actor.sync_from_state()
	_check("荷取恢复供电后回到 idle 立绘", nitori_actor.get_art_pose_key() == "nitori_idle")

	# 2) 几何：按清单 0.5 缩放、贴齐白盒身体底边中心；向左移动镜像。
	var sprite: Sprite2D = nitori_actor._art_sprite
	var art_size: Vector2 = sprite.texture.get_size() * sprite.scale
	_check("同伴立绘按清单 0.5 缩放并贴齐身体底边中心",
		sprite.scale.is_equal_approx(Vector2(0.5, 0.5))
		and sprite.texture.get_size() == Vector2(128, 128)
		and is_equal_approx(sprite.position.x + art_size.x * 0.5, 0.0)
		and is_equal_approx(sprite.position.y + art_size.y, nitori_actor._body_size.y * 0.5))
	nitori_state.world_pos = Vector2(40.0, 100.0)
	nitori_actor.sync_from_state()
	_check("同伴向左移动时水平镜像立绘", sprite.flip_h)
	nitori_state.world_pos = Vector2(200.0, 100.0)
	nitori_actor.sync_from_state()
	_check("同伴向右移动时恢复朝右", not sprite.flip_h)

	# 3) F3 白盒兼容。
	nitori_actor.set_whitebox_mode(true)
	_check("F3 白盒态隐藏同伴立绘并恢复纯色方块与短标签",
		not nitori_actor.is_art_shown() and nitori_actor._body_panel.visible and nitori_actor._tag_label.visible)
	nitori_actor.set_whitebox_mode(false)
	_check("退出 F3 后同伴恢复立绘", nitori_actor.is_art_shown())

	# 4) 魔理沙：打滑硬直切 slip 立绘。
	var marisa_state: CrewSystem.CompanionState = _make_companion_state(marisa_card)
	var marisa_actor: CompanionActor = CompanionActor.new()
	add_child(marisa_actor)
	marisa_actor.setup(marisa_state, 64)
	marisa_actor.bind_art_library(library)
	marisa_state.action = CrewSystem.ACTION_MOVING
	marisa_actor.sync_from_state()
	_check("魔理沙赶路切换 walk 立绘", marisa_actor.get_art_pose_key() == "marisa_walk")
	for chip: Dictionary in marisa_state.trait_runtime.slip_chips:
		chip["stun_remaining"] = 0.6
	marisa_actor.sync_from_state()
	_check("魔理沙深水打滑硬直切换 slip 立绘", marisa_actor.get_art_pose_key() == "marisa_slip")

	# 5) 虚拟测试卡零代码改动验收：清单里没有对应立绘时自动回退白盒。
	var ghost_card: Dictionary = CrewCardRegistry.validate_and_normalize_card({
		"id": "test_art_ghost",
		"name": "测试幽灵",
		"short_tag": "幽",
		"role_tags": ["companion"],
		"palette": {"primary": "#C064E8", "accent": "#FFE680"},
		"art_key": "crew_test_ghost",
		"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1},
	})
	var ghost_state: CrewSystem.CompanionState = _make_companion_state(ghost_card)
	var ghost_actor: CompanionActor = CompanionActor.new()
	add_child(ghost_actor)
	ghost_actor.setup(ghost_state, 64)
	ghost_actor.bind_art_library(library)
	ghost_actor.sync_from_state()
	_check("虚拟卡缺立绘时自动回退白盒方块与短标签",
		ghost_actor.get_art_pose_key() == "" and not ghost_actor.is_art_shown()
		and ghost_actor._body_panel.visible and ghost_actor._tag_label.visible
		and ghost_actor.get_short_tag() == "幽")


## 按角色卡构造一个纯逻辑同伴运行态（仅用于立绘表现层自检）。
func _make_companion_state(card: Dictionary) -> CrewSystem.CompanionState:
	var state: CrewSystem.CompanionState = CrewSystem.CompanionState.new()
	state.card = card
	state.card_id = card.get("id", &"") as StringName
	state.display_name = str(card.get("name", ""))
	state.short_tag = str(card.get("short_tag", "?"))
	state.world_pos = Vector2(100.0, 100.0)
	state.action = CrewSystem.ACTION_IDLE
	state.trait_runtime = CrewTraits.create_runtime(state.card_id, card.get("traits", []) as Array)
	return state


## Batch 3 家具贴图（wall_gear_1x1 / bulkhead_2x2）、HUD 九宫格和纸面板与 11 枚图标接入及 F3 白盒兼容。
func _test_batch3_blocks_and_hud_art() -> void:
	var library: CrewArtLibrary = CrewArtLibrary.new()
	library.load_from_manifest()

	var paper_tex: Texture2D = library.get_texture("hud_panel_paper")
	_check("Batch 3 hud_panel_paper 贴图加载成功且尺寸为 128×128",
		paper_tex != null and paper_tex.get_size() == Vector2(128, 128))
	var expected_icons: Array[String] = [
		"hud_icon_scrap", "hud_icon_hull", "hud_icon_power", "hud_icon_water",
		"hud_icon_crew_stance", "hud_icon_undo", "hud_icon_floor", "hud_icon_partition",
		"hud_icon_ladder", "hud_icon_window", "hud_icon_pump",
	]
	var icons_ok: bool = true
	for icon_key: String in expected_icons:
		var itex: Texture2D = library.get_texture(icon_key)
		if itex == null or itex.get_size() != Vector2(128, 128):
			icons_ok = false
	_check("Batch 3 全部 11 枚 HUD 图标加载成功且尺寸为 128×128", icons_ok)

	var gear_tex: Texture2D = library.get_texture("wall_gear")
	var bulkhead_tex: Texture2D = library.get_texture("bulkhead")
	_check("Batch 3 wall_gear (128×128) 与 bulkhead (256×256) 贴图尺寸合法",
		gear_tex != null and gear_tex.get_size() == Vector2(128, 128) \
		and bulkhead_tex != null and bulkhead_tex.get_size() == Vector2(256, 256))

	# 1. wall_gear_1x1 与 bulkhead_2x2 美术显示与 F3 白盒回退
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	config.merge(ConfigLoader.load_dict(M2_CONFIG_PATH), true)
	var grid: GridModel = GridModel.from_config(config)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, config)
	ops.build_initial_world(config)

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)

	var gear_id: int = grid.place_occupant(
		Vector2i(4, 8), Vector2i(1, 1), false, 1.0, &"wall_gear_1x1",
		GridModel.SLOT_WALL_MOUNT, ["wall_mounted"]
	)
	var bulkhead_id: int = grid.place_occupant(
		Vector2i(5, 7), Vector2i(2, 2), true, 0.0, &"bulkhead_2x2",
		GridModel.SLOT_FLOOR_SOLID, ["solid_body", "water_barrier"]
	)
	for occ_id: int in [gear_id, bulkhead_id]:
		var occ: GridModel.Occupant = grid.get_occupant(occ_id)
		var def: BlockDefinition = BlockCatalog.get_definition(_catalog, occ.block_type)
		_check("家具 %s 定义与占格有效" % str(occ.block_type), occ != null and def != null)
		if occ != null and def != null:
			view.add_block_visual(occ, def)

	var gear_vis: BlockVisual = view._visuals.get(gear_id, null) as BlockVisual
	var bulkhead_vis: BlockVisual = view._visuals.get(bulkhead_id, null) as BlockVisual
	_check("wall_gear_1x1 在美术模式显示 wall_gear 贴图并隐藏白盒",
		gear_vis != null and gear_vis.get_art_key() == "wall_gear" \
		and gear_vis.is_art_shown() \
		and not gear_vis._rect.visible and not gear_vis._label.visible)
	_check("bulkhead_2x2 在美术模式显示 bulkhead 贴图并隐藏白盒",
		bulkhead_vis != null and bulkhead_vis.get_art_key() == "bulkhead" \
		and bulkhead_vis.is_art_shown() \
		and not bulkhead_vis._rect.visible and not bulkhead_vis._label.visible)

	view.set_art_whitebox_mode(true)
	_check("F3 白盒模式下 wall_gear_1x1 与 bulkhead_2x2 隐藏贴图并恢复白盒与标签",
		not gear_vis.is_art_shown() and gear_vis._rect.visible and gear_vis._label.visible \
		and not bulkhead_vis.is_art_shown() and bulkhead_vis._rect.visible and bulkhead_vis._label.visible)
	view.set_art_whitebox_mode(false)
	_check("退出 F3 后 wall_gear_1x1 与 bulkhead_2x2 恢复美术贴图",
		gear_vis.is_art_shown() and not gear_vis._rect.visible \
		and bulkhead_vis.is_art_shown() and not bulkhead_vis._rect.visible)

	view.free()

	# 2. HUD 九宫格和纸面板 + 11 枚图标接入 + 安全区宽高校验
	var cycle: GameCycle = GameCycle.new()
	add_child(cycle)
	cycle.setup(config)
	var hud: SandboxHud = SandboxHud.new()
	add_child(hud)
	hud.setup(_catalog, cycle)
	hud.enable_m2(config)
	hud.refresh_now(3, 3, 120)

	_check("HUD 主面板启用了 hud_panel_paper 九宫格 StyleBoxTexture", hud.has_paper_panel_style())
	var paper_sb: StyleBoxTexture = hud._panel.get_theme_stylebox("panel") as StyleBoxTexture
	_check("HUD 九宫格边距保护四角木框（>= 20px）",
		paper_sb != null and paper_sb.texture_margin_left >= 20.0 and paper_sb.texture_margin_top >= 20.0 \
		and paper_sb.texture_margin_right >= 20.0 and paper_sb.texture_margin_bottom >= 20.0)
	var all_hud_icons_wired: bool = hud.get_hud_icon_count() == 11
	for icon_key: String in expected_icons:
		if not hud.has_hud_icon(icon_key):
			all_hud_icons_wired = false
	_check("HUD 11 枚图标全部成功接入", all_hud_icons_wired)
	_check("接入图标与和纸面板后 HUD 安全区总高度与宽度不越界",
		is_equal_approx(SandboxHud.get_total_height(), 56.0) \
		and hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0 \
		and hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)

	hud._on_breaker_tripped()
	var alert_sb: StyleBox = hud._alert_label.get_theme_stylebox("normal")
	_check("水电警示横幅同步启用九宫格底图与电源图标",
		hud.is_alert_visible() and alert_sb is StyleBoxTexture \
		and hud._alert_icon != null and hud._alert_icon.visible)

	hud.free()
	cycle.free()


# —— 辅助 ——

func _cell_index(cell: Vector2i) -> int:
	return _view._cell_positions.find(cell)


func _cell_rect_visible(cell: Vector2i) -> bool:
	var index: int = _cell_index(cell)
	if index < 0:
		return false
	return _view._cell_rects[index].visible


func _cell_label_visible(cell: Vector2i) -> bool:
	var index: int = _cell_index(cell)
	if index < 0:
		return false
	return _view._cell_labels[index].visible


func _cell_label_text(cell: Vector2i) -> String:
	var index: int = _cell_index(cell)
	if index < 0:
		return ""
	return _view._cell_labels[index].text


func _cell_sprite_visible(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _view._art_cell_sprites.get(cell, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite) and sprite.visible


func _platform_bar_visible(cell: Vector2i) -> bool:
	if not _view._platform_rects.has(cell):
		return false
	var bar: ColorRect = _view._platform_rects[cell]
	return is_instance_valid(bar) and bar.visible


func _block_sprite_visible(occupant_id: int) -> bool:
	var sprite: Sprite2D = _view._art_block_sprites.get(occupant_id, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite) and sprite.visible


func _block_whitebox_visible(occupant_id: int) -> bool:
	if not _view._visuals.has(occupant_id):
		return false
	var visual: BlockVisual = _view._visuals[occupant_id]
	var rect: Variant = visual.get("_rect")
	return rect is CanvasItem and (rect as CanvasItem).visible


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
