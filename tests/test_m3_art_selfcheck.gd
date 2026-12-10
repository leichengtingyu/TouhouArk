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
]

## 甲板列（x = 6）：顶层封边 / 普通甲板 / 船底龙骨各占一格。
const FLOOR_TOP: Vector2i = Vector2i(6, 1)
const FLOOR_MID: Vector2i = Vector2i(6, 2)
const FLOOR_BOTTOM: Vector2i = Vector2i(6, 3)
## 梯子列（x = 3）：三段连续竖向梯子。
const LADDER_TOP: Vector2i = Vector2i(3, 2)
const LADDER_MID: Vector2i = Vector2i(3, 3)
const LADDER_BOTTOM: Vector2i = Vector2i(3, 4)
const CELL_WINDOW: Vector2i = Vector2i(4, 3)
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
	_test_debug_toggle()
	_test_logic_untouched()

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
	_check("清单里有 23 条 Batch 1+2 贴图", sprites.size() == 23)
	var loaded: int = 0
	for key: Variant in sprites.keys():
		var entry: Dictionary = sprites[key] as Dictionary
		var texture_path: String = str(entry.get("texture", ""))
		if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
			if ResourceLoader.load(texture_path) is Texture2D:
				loaded += 1
	_check("23 张贴图全部加载成功", loaded == 23)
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
	_check("25 个导入预设全部存在", checked == 25)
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


## 没配贴图的类型：自动回退白盒色块 + 短标签。
func _test_fallback() -> void:
	_check("无贴图类型不生成贴图", not _view.has_cell_art(CELL_SLAB))
	_check("无贴图类型保留白盒色块", _cell_rect_visible(CELL_SLAB))
	_check("无贴图类型保留短标签", _cell_label_visible(CELL_SLAB))
	_check("无贴图类型短标签文本正确", _cell_label_text(CELL_SLAB) == "板")
	_check("清单开启白盒回退开关", _view.is_art_fallback_enabled())


## 高架平台：换成 catwalk_platform 贴图并隐藏白盒踏板条。
func _test_platform_art() -> void:
	_check("平台已换成贴图", _view.has_cell_art(CELL_PLATFORM))
	_check("平台白盒踏板条已隐藏", not _platform_bar_visible(CELL_PLATFORM))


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
	_check("破洞贴图 Z = 30", leak_sprite != null and leak_sprite.z_index == 30)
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
