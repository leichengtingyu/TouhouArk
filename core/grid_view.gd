class_name GridView
extends Node2D
## 网格的可视化层：把 GridModel 的格子类型、平台覆盖与占格数据画成色块与贴图。
##
## 职责边界：
## - 只读 GridModel，绝不修改格子数据；一切修改由建造交互层发起。
## - M3 Batch 1 美术接入：清单（res://data/art_manifest.json）里配了贴图且贴图加载成功
##   的格子 / 方块改画 Sprite2D（按清单的 scale 与 anchor 对齐），并隐藏该处的白盒色块
##   与短标签；没配贴图的类型（Batch 2 动态物件）自动回退白盒；F3 一键强制切回全白盒。
## - 方块视觉按 occupant_id 索引管理实例（_visuals），与占格记录一一对应。
## - 向上加盖到 5 层时，网格会出现负 y 行；本层按“活跃楼层包络框”自动
##   留顶部留白 / 缩放适配，保证船体与外缘舷窗完整显示在视口内。
## - 视觉分层（M2 Step 1.7b）：船体外部是夜空（#0d1117），船体内部舱室与
##   挑高开口用深暖灰舱壁底色（#1e2430）加细内框线，打通挑高后不会像被凿穿。
## - 按列独立判定（M2 Step 1.7e）：只有该列真的建了甲板才渲染舱室底色，
##   两座独立塔楼之间的空隙保持夜空，不会渲染出"幽灵密室"。
## - 结构块中心带 1 字短标签（窗 / 壁 / 隔 / 板 / 梯 / 台），不用死记颜色。
## - 换美术只改这里与 BlockVisual，不影响 GridModel 的判定逻辑。

## 船体外部夜空背景（#0d1117）。
const COLOR_VOID: Color = Color(0.051, 0.067, 0.090, 1.0)
const COLOR_FLOOR: Color = Color(0.23, 0.27, 0.34, 1.0)
const COLOR_FLOOR_OCCUPIED: Color = Color(0.17, 0.20, 0.26, 1.0)
const COLOR_LADDER: Color = Color(0.46, 0.30, 0.12, 1.0)
## 舷窗用高辨识度的浅青/天蓝，与深蓝的破洞漏水危机区分开。
const COLOR_WINDOW: Color = Color(0.45, 0.85, 0.95, 1.0)
## 舱内隔墙：暖灰紫，和外缘舷窗一眼就能分开。
const COLOR_PARTITION: Color = Color(0.52, 0.44, 0.60, 1.0)
## 默认楼板：比地板略亮的钢灰。
const COLOR_DECK_SLAB: Color = Color(0.34, 0.38, 0.47, 1.0)
## 承重舱壁：锈红钢梁。
const COLOR_HULL_WALL: Color = Color(0.58, 0.33, 0.26, 1.0)
## 船体内部舱壁底色（#1e2430）：舱内背景与挑高开口共用。
const COLOR_INTERIOR: Color = Color(0.118, 0.141, 0.188, 1.0)
## 舱壁细内框线。
const COLOR_INTERIOR_FRAME: Color = Color(0.204, 0.239, 0.318, 1.0)
## 挑高开口：与舱内背景同色，靠内框线区分。
const COLOR_ATRIUM_OPEN: Color = COLOR_INTERIOR
## 高架平台：琥珀色踏板条。
const COLOR_PLATFORM: Color = Color(0.88, 0.70, 0.30, 0.92)
## 预览三态：绿 = 合法且够钱，琥珀黄 = 合法但缺废料，红 = 结构非法。
const PREVIEW_STATE_OK: int = 0
const PREVIEW_STATE_NO_SCRAP: int = 1
const PREVIEW_STATE_BAD: int = 2
const PREVIEW_OK: Color = Color(0.25, 0.90, 0.35, 0.35)
const PREVIEW_NO_SCRAP: Color = Color(0.95, 0.72, 0.15, 0.55)
const PREVIEW_BAD: Color = Color(0.95, 0.25, 0.25, 0.35)
const CELL_INSET: int = 1
## 高架平台踏板占格子高度的比例（贴底）。
const PLATFORM_HEIGHT_RATIO: float = 0.28
## 可建位置的高亮色（半透明黄）。
const COLOR_HIGHLIGHT: Color = Color(0.95, 0.85, 0.25, 0.22)
## 结构块短标签的字号与颜色。
const TAG_FONT_SIZE: int = 18
const TAG_COLOR: Color = Color(0.96, 0.97, 1.0, 0.92)

## —— M2 Step 2 水位与断电表现 ——
## 水位三档：< 30% 浅蓝，30% ~ 64% 警示蓝，>= 65% 危险深青蓝。
const COLOR_WATER_LIGHT: Color = Color(0.42, 0.74, 0.96, 0.34)
const COLOR_WATER_WARN: Color = Color(0.20, 0.50, 0.92, 0.46)
const COLOR_WATER_DANGER: Color = Color(0.04, 0.28, 0.46, 0.62)
## 停电警示色调：室内照明变暗并叠加冷蓝。
const COLOR_OUTAGE: Color = Color(0.03, 0.08, 0.24, 0.58)
## 塞钱箱跳闸闪烁警示框。
const COLOR_BREAKER_ALERT: Color = Color(1.0, 0.28, 0.22, 0.85)
const WATER_LABEL_FONT_SIZE: int = 12
const BREAKER_BAR_HEIGHT: float = 6.0
const BREAKER_FLASH_SPEED: float = 8.0

## —— M3 Batch 1 美术接入（纯表现层）——
##
## 红线：这一层只读 GridModel 与美术清单，绝不修改格子数据、占格数据、
## 碰撞判定与任何逻辑；GridModel / M2DeckOps 一个字都没动。
##
## 规则：
## - 清单（res://data/art_manifest.json）里配了贴图且贴图加载成功 → 在对应格子
##   画 Sprite2D（按清单的 scale 与 anchor 对齐），并隐藏该格的白盒色块与短标签；
## - 没配贴图的类型（Batch 2 动态物件：抽水泵、水位、破洞喷水……）自动回退到
##   原白盒色块 + 短标签，行为与接入美术前完全一致；
## - F3 一键强制切回全白盒调试视图（键名读清单的 debug_toggle_action）。
const ART_MANIFEST_PATH: String = "res://data/art_manifest.json"
## 和纸浮世绘海浪背景：清单外的固定背景图，Z = -20 铺满视口，替掉纯黑夜空底色。
const ART_BACKDROP_PATH: String = "res://assets/sprites/batch1/backdrop_ukiyoe.png"
const ART_BACKDROP_Z: int = -20
## 高架平台（覆盖层）专用贴图键。
const ART_PLATFORM_KEY: String = "catwalk_platform"
## 梯子三段拼接：连续竖向梯子段的最上格 / 中间格 / 最下格各用一张。
const ART_LADDER_TOP_KEY: String = "ladder_top"
const ART_LADDER_MID_KEY: String = "ladder_mid"
const ART_LADDER_BOTTOM_KEY: String = "ladder_bottom"
## 船体封边：船底最下行渲染龙骨，顶层封边渲染屋顶。
const ART_KEEL_KEY: String = "hull_keel"
const ART_ROOF_KEY: String = "deck_roof"
## 舱内上排背板：铺在顶层封边背后的障子内壁（Z = 0，位于 _cell_layer 之后、deck_roof Z=10 之下）。
const ART_CABIN_WALL_KEY: String = "hull_wall"
const ART_CABIN_WALL_Z: int = 0
## 视口底边留白（让船底龙骨略浮于海面上，不紧贴屏幕最底边）。
const VIEWPORT_BOTTOM_MARGIN: float = 16.0
## Step 2 动态状态贴图。
const ART_PUMP_ON_KEY: String = "water_pump_on"
const ART_PUMP_OFF_KEY: String = "water_pump_off"
const ART_BROKEN_WINDOW_KEY: String = "porthole_window_broken"
const ART_LEAK_HOLE_KEY: String = "hull_leak_hole"
## 灵梦立绘五态（全部 1×1 等高，底边对齐）。
const ART_PLAYER_IDLE: String = "reimu_idle"
const ART_PLAYER_RUN: String = "reimu_run"
const ART_PLAYER_HAMMER: String = "reimu_hammer"
const ART_PLAYER_PANIC: String = "reimu_panic"
const ART_PLAYER_BAIL: String = "reimu_bail"
## 方块 id -> 贴图键。没列入的方块（水密壁 / 墙挂件）走白盒回退。
const ART_BLOCK_KEYS: Dictionary = {
	&"crate_1x1": "crash_crate",
	&"mat_2x1": "anti_slip_mat",
	&"donation_box_1x1": "saisen_box",
}
## 带电方块的通电 / 断电两态贴图。
const ART_BLOCK_STATE_KEYS: Dictionary = {
	&"pump_1x1": {"on": ART_PUMP_ON_KEY, "off": ART_PUMP_OFF_KEY},
}
## F1 ~ F12 键码表：清单里的 debug_toggle_action 用字符串描述调试切换键。
const ART_DEBUG_KEYS: Array[int] = [
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
	KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
]
## 立绘切姿势的宽限时间（毫秒）：按住 E 的那几帧要立刻切到挥槌姿势。
const ART_POSE_GRACE_MS: int = 200

var _grid: GridModel = null
## M2 甲板算算法（可选）：按列独立判定船体内部。未接入时退回行包络判定，M1 行为不变。
var _ops: M2DeckOps = null
var _cell_layer: Node2D = null
var _frame_layer: Node2D = null
var _platform_layer: Node2D = null
var _label_layer: Node2D = null
var _block_layer: Node2D = null
var _highlight_layer: Node2D = null
var _highlight_rects: Array[ColorRect] = []
var _preview: ColorRect = null
var _preview_state: int = PREVIEW_STATE_OK
var _cell_positions: Array[Vector2i] = []
var _cell_rects: Array[ColorRect] = []
var _cell_frames: Array[ColorRect] = []
var _cell_labels: Array[Label] = []
var _platform_rects: Dictionary = {}
var _visuals: Dictionary = {}

## —— M2 Step 2 水电表现（视图零状态：只读 FloodSystem）——
var _flood: FloodSystem = null
var _water_layer: Node2D = null
var _outage_layer: Node2D = null
var _outage_rect: ColorRect = null
var _breaker_layer: Node2D = null
var _breaker_frames: Array[ColorRect] = []
var _breaker_bar_bg: ColorRect = null
var _breaker_bar_fill: ColorRect = null
## 分舱 id -> 水体矩形 / 水位百分比标签。
var _water_rects: Dictionary = {}
var _water_labels: Dictionary = {}
var _power_tripped: bool = false
var _flash_time: float = 0.0

## —— M3 美术层状态（视图零状态：只读清单与外部指令）——
## 贴图键 -> {texture, scale, anchor, span, z_index}
var _art_entries: Dictionary = {}
var _art_layer: Node2D = null
## 格子 -> Sprite2D / 平台 -> Sprite2D / occupant_id -> Sprite2D
var _art_cell_sprites: Dictionary = {}
var _art_cabin_sprites: Dictionary = {}
var _art_platform_sprites: Dictionary = {}
var _art_block_sprites: Dictionary = {}
var _art_player_sprite: Sprite2D = null
## F3 强制白盒调试视图。
var _art_whitebox: bool = false
var _art_debug_key: Key = KEY_F3
var _art_fallback_to_whitebox: bool = true
var _art_player_ref: Player = null
var _art_player_body: CanvasItem = null
var _art_player_tag: CanvasItem = null
var _art_player_pose: String = ""
var _art_player_last_pos: Vector2 = Vector2.ZERO
var _art_player_repair_until: int = 0
## 灵梦朝向左时立绘水平翻转。
var _art_player_facing_left: bool = false
## 和纸浮世绘背景（Z = -20 铺满视口）。
var _art_backdrop: Sprite2D = null
## 纯黑夜空底色矩形（背景贴图开启时让位）。
var _art_background_rect: ColorRect = null
## 每列船体地板的最上行 / 最下行（龙骨与顶层封边用）。
var _art_column_bounds: Dictionary = {}
## 破洞漏水的叠加贴图：格子 -> Sprite2D。
var _art_leak_sprites: Dictionary = {}
## 正在被撞窗危机威胁的外缘舷窗：格子 -> true。
var _art_broken_windows: Dictionary = {}
## 场景里的危机系统（表现层只读它的活跃危机列表）。
var _art_hazard_manager: HazardManager = null


## 绑定网格并搭出格子底板。
func setup(grid: GridModel) -> void:
	if grid == null:
		push_error("GridView: setup 需要有效的 GridModel")
		return
	_grid = grid

	_cell_layer = Node2D.new()
	_cell_layer.name = "CellLayer"
	add_child(_cell_layer)

	# 美术层夹在格子底板之上、水位与断电之下：结构贴图盖住白盒色块，
	# 水位 / 停电遮罩仍然压在贴图上面（ART_SPEC 的 Z=10 结构层 / Z=30 水位层）。
	_art_layer = Node2D.new()
	_art_layer.name = "ArtLayer"
	add_child(_art_layer)
	_load_art_manifest()
	_setup_backdrop()

	_platform_layer = Node2D.new()
	_platform_layer.name = "PlatformLayer"
	add_child(_platform_layer)

	_label_layer = Node2D.new()
	_label_layer.name = "LabelLayer"
	add_child(_label_layer)

	_block_layer = Node2D.new()
	_block_layer.name = "BlockLayer"
	add_child(_block_layer)

	_highlight_layer = Node2D.new()
	_highlight_layer.name = "HighlightLayer"
	add_child(_highlight_layer)

	_water_layer = Node2D.new()
	_water_layer.name = "WaterLayer"
	add_child(_water_layer)

	_outage_layer = Node2D.new()
	_outage_layer.name = "OutageLayer"
	add_child(_outage_layer)

	_breaker_layer = Node2D.new()
	_breaker_layer.name = "BreakerLayer"
	add_child(_breaker_layer)

	_build_cells()
	_build_preview()
	_build_outage_overlay()
	refresh_cells()

	# 视图单向订阅水电信号：自己不改任何数据，只做刷新。
	EventBus.flood_updated.connect(_on_flood_updated)
	EventBus.compartment_topology_changed.connect(_on_topology_changed)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.breaker_reset.connect(_on_breaker_reset)
	# 危机信号：破洞漏水的叠加贴图 + 外缘舷窗的破损态。
	EventBus.hazard_spawned.connect(_on_hazard_spawned)
	EventBus.hazard_resolved.connect(_on_hazard_resolved)


## 接入 M2 甲板算算法：视图据此按列独立判定船体内部。
func bind_deck_ops(ops: M2DeckOps) -> void:
	_ops = ops


## 按当前格子类型与占格情况刷新底色、舱壁分层与短标签。
func refresh_cells() -> void:
	if _grid == null:
		return
	var hull_ranges: Dictionary = _compute_row_hull_ranges()
	# 每列地板的最上行 / 最下行：船底龙骨与顶层封边要用。
	_art_column_bounds = _compute_column_floor_bounds()
	for index: int in range(_cell_rects.size()):
		var cell: Vector2i = _cell_positions[index]
		var rect: ColorRect = _cell_rects[index]
		var frame: ColorRect = _cell_frames[index]
		var label: Label = _cell_labels[index]
		var cell_type: int = _grid.get_cell_type(cell)
		var interior: bool = _is_interior_cell(cell, hull_ranges)
		var color: Color = COLOR_VOID
		match cell_type:
			GridModel.CellType.FLOOR:
				color = COLOR_FLOOR
			GridModel.CellType.LADDER:
				color = COLOR_LADDER
			GridModel.CellType.WINDOW:
				color = COLOR_WINDOW
			GridModel.CellType.PARTITION:
				color = COLOR_PARTITION
			GridModel.CellType.DECK_SLAB:
				color = COLOR_DECK_SLAB
			GridModel.CellType.HULL_WALL:
				color = COLOR_HULL_WALL
			GridModel.CellType.ATRIUM_OPEN:
				color = COLOR_INTERIOR
			_:
				color = COLOR_INTERIOR if interior else COLOR_VOID
		if cell_type == GridModel.CellType.FLOOR and _grid.is_occupied(cell):
			color = COLOR_FLOOR_OCCUPIED
		rect.color = color
		# 舱内背景套一圈细内框线；挑高开口不再套独立浅色内框，
		# 打通楼板后底色与船舱内部背景自然融为一体。
		frame.visible = interior and cell_type != GridModel.CellType.ATRIUM_OPEN
		var tag: String = _cell_tag(cell)
		label.text = tag
		label.visible = tag != ""
		# 美术：有贴图就画 Sprite2D 并隐藏白盒色块与短标签；没贴图保持白盒。
		_refresh_cell_art(cell, index)
	_refresh_platforms()
	_refresh_platform_art()
	if _art_background_rect != null:
		_art_background_rect.visible = not _backdrop_active()


## 这一格的结构短标签（没有标签的结构格返回空串）。平台标签优先。
func _cell_tag(cell: Vector2i) -> String:
	if _grid.is_platform(cell):
		return "台"
	match _grid.get_cell_type(cell):
		GridModel.CellType.WINDOW:
			return "窗"
		GridModel.CellType.HULL_WALL:
			return "壁"
		GridModel.CellType.PARTITION:
			return "隔"
		GridModel.CellType.DECK_SLAB:
			return "板"
		GridModel.CellType.LADDER:
			return "梯"
	return ""


## 这一格是否属于船体内部（该行 row_min_x < x < row_max_x 的空气格）。
func is_interior_cell(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	return _is_interior_cell(cell, _compute_row_hull_ranges())


func _is_interior_cell(cell: Vector2i, hull_ranges: Dictionary) -> bool:
	if not hull_ranges.has(cell.y):
		return false
	var bounds: Vector2i = hull_ranges[cell.y]
	if not (cell.x > bounds.x and cell.x < bounds.y):
		return false
	# M2 Step 1.7e：按列独立判定 —— 该列必须真的建了甲板。
	# 两座独立塔楼之间的空隙保持夜空，绝不渲染成"幽灵密室"。
	if _ops != null and not _ops.is_built_column_at(cell):
		return false
	return true


## 每一行“已建船体”的最左 / 最右列（没有船体的行不进字典）。
func _compute_row_hull_ranges() -> Dictionary:
	var ranges: Dictionary = {}
	for y: int in range(-_grid.top_extent, _grid.height):
		var min_x: int = _grid.width
		var max_x: int = -1
		for x: int in range(_grid.width):
			if _is_hull_type(_grid.get_cell_type(Vector2i(x, y))):
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
		if max_x >= 0:
			ranges[y] = Vector2i(min_x, max_x)
	return ranges


## 这一格类型算不算船体结构（舷窗是外缘装饰，不算船体）。
func _is_hull_type(cell_type: int) -> bool:
	return cell_type == GridModel.CellType.FLOOR \
			or cell_type == GridModel.CellType.PARTITION \
			or cell_type == GridModel.CellType.LADDER \
			or cell_type == GridModel.CellType.DECK_SLAB \
			or cell_type == GridModel.CellType.HULL_WALL \
			or cell_type == GridModel.CellType.ATRIUM_OPEN


## 高架平台是覆盖层：单独画一条贴底踏板，不改底下的格子语义。
func _refresh_platforms() -> void:
	var wanted: Dictionary = {}
	for cell: Vector2i in _grid.get_platform_cells():
		wanted[cell] = true
		if _platform_rects.has(cell):
			continue
		var rect: ColorRect = ColorRect.new()
		rect.color = COLOR_PLATFORM
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cell_size: float = float(_grid.cell_size)
		rect.position = Vector2(
			float(cell.x) * cell_size + float(CELL_INSET * 2),
			float(cell.y) * cell_size + cell_size * (1.0 - PLATFORM_HEIGHT_RATIO)
		)
		rect.size = Vector2(
			cell_size - float(CELL_INSET * 4),
			cell_size * PLATFORM_HEIGHT_RATIO
		)
		_platform_layer.add_child(rect)
		_platform_rects[cell] = rect
	for key: Variant in _platform_rects.keys():
		if wanted.has(key):
			continue
		var stale: ColorRect = _platform_rects[key]
		_platform_rects.erase(key)
		if is_instance_valid(stale):
			stale.queue_free()


## 生成一个方块的视觉实例，并按 occupant_id 登记。
func add_block_visual(occupant: GridModel.Occupant, definition: BlockDefinition) -> bool:
	if occupant == null or definition == null:
		push_error("GridView: add_block_visual 参数无效")
		return false
	if _visuals.has(occupant.id):
		push_warning("GridView: occupant_id %d 已有视觉实例" % occupant.id)
		return false

	var visual: BlockVisual = BlockVisual.new()
	_block_layer.add_child(visual)
	visual.setup(occupant, definition, _grid.cell_size)
	if _power_tripped:
		visual.set_powered(false)
	_visuals[occupant.id] = visual
	_refresh_block_art()
	return true


## 销毁某个 occupant_id 对应的视觉实例。
func remove_block_visual(occupant_id: int) -> bool:
	if not _visuals.has(occupant_id):
		return false
	var visual: BlockVisual = _visuals[occupant_id]
	_visuals.erase(occupant_id)
	if _art_block_sprites.has(occupant_id):
		var sprite: Sprite2D = _art_block_sprites[occupant_id]
		_art_block_sprites.erase(occupant_id)
		if is_instance_valid(sprite):
			sprite.queue_free()
	if is_instance_valid(visual):
		visual.queue_free()
	return true


## 显示半透明预览框：绿 = 合法且够钱，琥珀黄 = 合法但缺废料，红 = 结构非法。
## state 取值见 PREVIEW_STATE_*。
func set_preview(cell: Vector2i, size: Vector2i, state: int) -> void:
	if _preview == null or _grid == null:
		return
	if not _grid.is_in_bounds(cell):
		hide_preview()
		return
	_preview.position = Vector2(
		float(cell.x * _grid.cell_size),
		float(cell.y * _grid.cell_size)
	)
	_preview.size = Vector2(
		float(size.x * _grid.cell_size),
		float(size.y * _grid.cell_size)
	)
	_preview_state = state
	match state:
		PREVIEW_STATE_OK:
			_preview.color = PREVIEW_OK
		PREVIEW_STATE_NO_SCRAP:
			_preview.color = PREVIEW_NO_SCRAP
		_:
			_preview.color = PREVIEW_BAD
	_preview.visible = true


## 当前预览框的语义状态（自检与调试用）。
func get_preview_state() -> int:
	return _preview_state


## 当前预览框的颜色（自检与调试用）。
func get_preview_color() -> Color:
	if _preview == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	return _preview.color


func hide_preview() -> void:
	if _preview != null:
		_preview.visible = false


## 某个 occupant_id 是否已有视觉实例。
func has_block_visual(occupant_id: int) -> bool:
	return _visuals.has(occupant_id)


## —— 屏幕坐标 → 网格坐标（唯一入口）——
##
## 所有鼠标点击与悬停的网格换算都收口在这里，内部基于 get_global_mouse_position()，
## 因此后续挂载 Camera2D 平移 / 滚轮缩放时，交互层不需要改任何像素偏移。
func screen_to_grid() -> Vector2i:
	return point_to_grid(get_global_mouse_position())


## 把一个全局坐标点换算成网格坐标（screen_to_grid 的可测试版本）。
func point_to_grid(global_point: Vector2) -> Vector2i:
	if _grid == null:
		return Vector2i(-1, -1)
	return _grid.world_to_cell(to_local(global_point))


## 标记当前可建造的格子（半透明高亮）。传空数组即清除。
func set_highlight_cells(cells: Array[Vector2i]) -> void:
	for rect: ColorRect in _highlight_rects:
		if is_instance_valid(rect):
			rect.queue_free()
	_highlight_rects.clear()
	if _grid == null or _highlight_layer == null:
		return
	for cell: Vector2i in cells:
		if not _grid.is_in_bounds(cell):
			continue
		var rect: ColorRect = ColorRect.new()
		rect.color = COLOR_HIGHLIGHT
		rect.position = Vector2(
			float(cell.x * _grid.cell_size + CELL_INSET * 2),
			float(cell.y * _grid.cell_size + CELL_INSET * 2)
		)
		rect.size = Vector2(
			float(_grid.cell_size - CELL_INSET * 4),
			float(_grid.cell_size - CELL_INSET * 4)
		)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_highlight_layer.add_child(rect)
		_highlight_rects.append(rect)


## —— 视图自适应（负 y 行 / 5 层加盖）——

## 当前活跃船体的包络框（格坐标）。没有任何结构时返回整张画布。
func get_active_envelope() -> Rect2i:
	var min_x: int = _grid.width
	var max_x: int = -1
	var min_y: int = _grid.height
	var max_y: int = -_grid.top_extent - 1
	var found: bool = false
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_grid.width):
			var pos: Vector2i = Vector2i(x, y)
			if _grid.get_cell_type(pos) == GridModel.CellType.VOID and not _grid.is_platform(pos):
				continue
			found = true
			min_x = mini(min_x, x)
			max_x = maxi(max_x, x)
			min_y = mini(min_y, y)
			max_y = maxi(max_y, y)
	if not found:
		return _grid.get_bounds()
	# 外缘舷窗还要再占一格，包络框向外各扩一格。
	min_x = maxi(min_x - 1, 0)
	max_x = mini(max_x + 1, _grid.width - 1)
	min_y = maxi(min_y - 1, -_grid.top_extent)
	max_y = mini(max_y + 1, _grid.height - 1)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


## 按活跃楼层包络框自动留顶部留白 / 缩放适配。
## top_reserved 是 HUD 占掉的顶部像素，viewport_size 是整个视口尺寸。
## 船体底边贴着可用区域底边，左右居中；包络框超出可用区域时等比缩小。
func fit_to_viewport(top_reserved: float, viewport_size: Vector2) -> void:
	if _grid == null:
		return
	var envelope: Rect2i = get_active_envelope()
	var cell_size: float = float(_grid.cell_size)
	var hull_left: float = float(envelope.position.x) * cell_size
	var hull_top: float = float(envelope.position.y) * cell_size
	var hull_width: float = float(envelope.size.x) * cell_size
	var hull_height: float = float(envelope.size.y) * cell_size
	var available_width: float = maxf(viewport_size.x, 1.0)
	var available_height: float = maxf(viewport_size.y - top_reserved - VIEWPORT_BOTTOM_MARGIN, 1.0)
	var factor: float = minf(1.0, minf(available_width / hull_width, available_height / hull_height))
	scale = Vector2(factor, factor)
	position = Vector2(
		(available_width - hull_width * factor) * 0.5 - hull_left * factor,
		top_reserved + available_height - (hull_top + hull_height) * factor
	)


## 当前视图缩放系数（自检与调试用）。
func get_fit_scale() -> float:
	return scale.x


func _build_cells() -> void:
	var full: Rect2i = _grid.get_full_bounds()
	var background: ColorRect = ColorRect.new()
	background.color = COLOR_VOID
	background.position = Vector2(float(full.position.x) * float(_grid.cell_size), float(full.position.y) * float(_grid.cell_size))
	background.size = Vector2(float(full.size.x * _grid.cell_size), float(full.size.y * _grid.cell_size))
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_layer.add_child(background)
	# 纯黑夜空底色：和纸背景开启时让位给背景贴图。
	_art_background_rect = background

	# 舱壁内框线层夹在背景与格子矩形之间：整格线色矩形 + 内缩的填充矩形。
	_frame_layer = Node2D.new()
	_frame_layer.name = "FrameLayer"
	_cell_layer.add_child(_frame_layer)

	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.position.x, full.position.x + full.size.x):
			var frame: ColorRect = ColorRect.new()
			frame.color = COLOR_INTERIOR_FRAME
			frame.position = Vector2(
				float(x * _grid.cell_size),
				float(y * _grid.cell_size)
			)
			frame.size = Vector2(
				float(_grid.cell_size),
				float(_grid.cell_size)
			)
			frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.visible = false
			_frame_layer.add_child(frame)
			_cell_frames.append(frame)

			var rect: ColorRect = ColorRect.new()
			rect.position = Vector2(
				float(x * _grid.cell_size + CELL_INSET),
				float(y * _grid.cell_size + CELL_INSET)
			)
			rect.size = Vector2(
				float(_grid.cell_size - CELL_INSET * 2),
				float(_grid.cell_size - CELL_INSET * 2)
			)
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cell_layer.add_child(rect)
			_cell_positions.append(Vector2i(x, y))
			_cell_rects.append(rect)
			_cell_labels.append(_make_cell_label(Vector2i(x, y)))


## 结构块中心的短标签：默认隐藏，refresh_cells 按格子类型点亮。
func _make_cell_label(cell: Vector2i) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", TAG_FONT_SIZE)
	label.add_theme_color_override("font_color", TAG_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.position = Vector2(
		float(cell.x * _grid.cell_size),
		float(cell.y * _grid.cell_size)
	)
	label.size = Vector2(float(_grid.cell_size), float(_grid.cell_size))
	label.text = ""
	label.visible = false
	_label_layer.add_child(label)
	return label


func _build_preview() -> void:
	_preview = ColorRect.new()
	_preview.color = PREVIEW_OK
	_preview.visible = false
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_layer.add_child(_preview)


# —— M2 Step 2：水位渲染层、断电遮罩与塞钱箱警示 ——

## 接入水电核心：视图只读它的分舱与水位，自己不改任何数据。
func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood
	refresh_water()


## 停电遮罩：覆盖整张画布的冷蓝色半透明矩形，跳闸时才显示。
func _build_outage_overlay() -> void:
	if _outage_layer == null or _grid == null:
		return
	var full: Rect2i = _grid.get_full_bounds()
	_outage_rect = ColorRect.new()
	_outage_rect.color = COLOR_OUTAGE
	_outage_rect.position = Vector2(
		float(full.position.x) * float(_grid.cell_size),
		float(full.position.y) * float(_grid.cell_size)
	)
	_outage_rect.size = Vector2(
		float(full.size.x * _grid.cell_size),
		float(full.size.y * _grid.cell_size)
	)
	_outage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outage_rect.visible = false
	_outage_layer.add_child(_outage_rect)


## 按每个水密分舱的实际水位从分舱底部向上重绘水体矩形与百分比标签。
func refresh_water() -> void:
	if _water_layer == null:
		return
	var wanted: Dictionary = {}
	if _flood != null:
		for compartment: FloodSystem.Compartment in _flood.get_compartments():
			wanted[compartment.id] = true
			_update_compartment_water(compartment)
	for key: Variant in _water_rects.keys():
		if wanted.has(key):
			continue
		_free_compartment_water(int(key))
	for key: Variant in _water_labels.keys():
		if wanted.has(key):
			continue
		_free_compartment_water(int(key))


func _update_compartment_water(compartment: FloodSystem.Compartment) -> void:
	if _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)
	var columns: Array = compartment.column_spans.keys()
	columns.sort()

	var rects: Array = _water_rects.get(compartment.id, [])
	while rects.size() < columns.size():
		var created: ColorRect = ColorRect.new()
		created.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_water_layer.add_child(created)
		rects.append(created)
	while rects.size() > columns.size():
		var stale: ColorRect = rects.pop_back()
		if is_instance_valid(stale):
			stale.queue_free()
	_water_rects[compartment.id] = rects

	var total_rows: float = float(compartment.max_row - compartment.min_row + 1)
	var bottom: float = float(compartment.max_row + 1)
	var surface: float = bottom - (compartment.level / 100.0) * total_rows
	var color: Color = _water_color(compartment.level)
	for index: int in range(columns.size()):
		var column: int = int(columns[index])
		var span: Vector2i = compartment.column_spans[column]
		var rect: ColorRect = rects[index]
		var top: float = maxf(surface, float(span.x))
		var height: float = float(span.y + 1) - top
		if height <= 0.0:
			rect.visible = false
			continue
		rect.visible = true
		rect.color = color
		rect.position = Vector2(float(column) * cell_size, top * cell_size)
		rect.size = Vector2(cell_size, height * cell_size)

	var label: Label = _water_labels.get(compartment.id, null)
	if label == null or not is_instance_valid(label):
		label = _make_water_label()
		_water_layer.add_child(label)
		_water_labels[compartment.id] = label
	label.text = "%d%%" % roundi(compartment.level)
	label.position = Vector2(
		float(int(columns[0])) * cell_size + 6.0,
		float(compartment.min_row) * cell_size + 18.0
	)
	label.visible = true


func _make_water_label() -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", WATER_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0, 0.95))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.size = Vector2(48.0, 16.0)
	return label


func _free_compartment_water(compartment_id: int) -> void:
	if _water_rects.has(compartment_id):
		var rects: Array = _water_rects[compartment_id]
		for value: Variant in rects:
			var rect: ColorRect = value as ColorRect
			if is_instance_valid(rect):
				rect.queue_free()
		_water_rects.erase(compartment_id)
	if _water_labels.has(compartment_id):
		var label: Label = _water_labels[compartment_id]
		if is_instance_valid(label):
			label.queue_free()
		_water_labels.erase(compartment_id)


func _water_color(level: float) -> Color:
	if _flood == null:
		return COLOR_WATER_LIGHT
	if level >= _flood.get_value("breaker_trip_threshold"):
		return COLOR_WATER_DANGER
	if level >= _flood.get_value("wading_threshold"):
		return COLOR_WATER_WARN
	return COLOR_WATER_LIGHT


## 切换全船断电表现：抽水泵换断电样式、室内照明变暗、塞钱箱闪烁警示框。
func set_power_tripped(tripped: bool) -> void:
	_power_tripped = tripped
	if _outage_rect != null:
		_outage_rect.visible = tripped
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key]
		if is_instance_valid(visual):
			visual.set_powered(not tripped)
	_rebuild_breaker_alert()
	# 抽水泵等带电方块的贴图随通电状态切换。
	_refresh_block_art()


func _rebuild_breaker_alert() -> void:
	for frame: ColorRect in _breaker_frames:
		if is_instance_valid(frame):
			frame.queue_free()
	_breaker_frames.clear()
	if _breaker_bar_bg != null and is_instance_valid(_breaker_bar_bg):
		_breaker_bar_bg.queue_free()
	_breaker_bar_bg = null
	_breaker_bar_fill = null
	if not _power_tripped or _flood == null or _grid == null:
		return

	var cell_size: float = float(_grid.cell_size)
	for cell: Vector2i in _flood.get_breaker_cells():
		var frame: ColorRect = ColorRect.new()
		frame.color = COLOR_BREAKER_ALERT
		frame.position = Vector2(float(cell.x) * cell_size + 2.0, float(cell.y) * cell_size + 2.0)
		frame.size = Vector2(cell_size - 4.0, cell_size - 4.0)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_breaker_layer.add_child(frame)
		_breaker_frames.append(frame)

	var breaker_cells: Array[Vector2i] = _flood.get_breaker_cells()
	if breaker_cells.is_empty():
		return
	var anchor: Vector2i = breaker_cells[0]
	_breaker_bar_bg = ColorRect.new()
	_breaker_bar_bg.color = Color(0.0, 0.0, 0.0, 0.75)
	_breaker_bar_bg.position = Vector2(float(anchor.x) * cell_size + 2.0, float(anchor.y) * cell_size - BREAKER_BAR_HEIGHT - 2.0)
	_breaker_bar_bg.size = Vector2(cell_size - 4.0, BREAKER_BAR_HEIGHT)
	_breaker_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breaker_layer.add_child(_breaker_bar_bg)

	_breaker_bar_fill = ColorRect.new()
	_breaker_bar_fill.color = Color(0.35, 0.95, 0.45, 1.0)
	_breaker_bar_fill.size = Vector2(0.0, BREAKER_BAR_HEIGHT)
	_breaker_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breaker_bar_bg.add_child(_breaker_bar_fill)


func _process(delta: float) -> void:
	# 立绘跟随每帧更新（与断电表现无关）。
	_update_player_art()
	# 背景铺满视口：窗口尺寸变化时自动跟随。
	_update_backdrop_fit()
	if not _power_tripped:
		return
	_flash_time += delta
	var pulse: float = 0.45 + 0.45 * sin(_flash_time * BREAKER_FLASH_SPEED)
	for frame: ColorRect in _breaker_frames:
		if is_instance_valid(frame):
			frame.modulate.a = pulse
	refresh_breaker_progress()


## 按水电核心的合闸进度刷新塞钱箱读条（视图零状态）。
func refresh_breaker_progress() -> void:
	if _breaker_bar_fill == null or not is_instance_valid(_breaker_bar_fill):
		return
	if _breaker_bar_bg == null or not is_instance_valid(_breaker_bar_bg) or _flood == null:
		return
	var width: float = _breaker_bar_bg.size.x
	_breaker_bar_fill.size = Vector2(
		width * clampf(_flood.get_breaker_reset_progress(), 0.0, 1.0),
		BREAKER_BAR_HEIGHT
	)


func _on_flood_updated(_max_level: float, _tripped: bool) -> void:
	refresh_water()


func _on_topology_changed(_count: int) -> void:
	refresh_water()
	_rebuild_breaker_alert()


func _on_breaker_tripped() -> void:
	set_power_tripped(true)


func _on_breaker_reset() -> void:
	set_power_tripped(false)


## 停电遮罩当前是否显示（自检与调试用）。
func is_power_outage_shown() -> bool:
	return _outage_rect != null and _outage_rect.visible


## 当前水体矩形数量（自检与调试用）。
func get_water_rect_count() -> int:
	var total: int = 0
	for key: Variant in _water_rects.keys():
		total += (_water_rects[key] as Array).size()
	return total


## 某个分舱的水位百分比标签文本（自检与调试用）。
func get_water_label_text(compartment_id: int) -> String:
	if not _water_labels.has(compartment_id):
		return ""
	var label: Label = _water_labels[compartment_id]
	if not is_instance_valid(label):
		return ""
	return label.text


## 塞钱箱警示框是否已挂上（自检与调试用）。
func has_breaker_alert_frame() -> bool:
	return not _breaker_frames.is_empty()


## 合闸进度条当前填充比例（自检与调试用）。
func get_breaker_progress_ratio() -> float:
	if _breaker_bar_bg == null or not is_instance_valid(_breaker_bar_bg):
		return 0.0
	if _breaker_bar_bg.size.x <= 0.0 or _breaker_bar_fill == null or not is_instance_valid(_breaker_bar_fill):
		return 0.0
	return _breaker_bar_fill.size.x / _breaker_bar_bg.size.x


# ============================================================
# M3 Batch 1 美术接入（纯表现层；不改任何逻辑与碰撞判定）
# ============================================================

## 读取美术清单并建立贴图缓存。清单缺条目或贴图加载失败 → 该类型回退白盒。
func _load_art_manifest() -> void:
	_art_entries.clear()
	var manifest: Dictionary = ConfigLoader.load_dict(ART_MANIFEST_PATH)
	if manifest.is_empty():
		push_warning("GridView: 美术清单读取失败，全部回退白盒")
		return
	_art_fallback_to_whitebox = bool(manifest.get("fallback_to_whitebox", true))
	_art_debug_key = _action_to_key(str(manifest.get("debug_toggle_action", "F3")))
	var sprites: Dictionary = ConfigLoader.get_dict(manifest, "sprites")
	for raw_key: Variant in sprites.keys():
		var key: String = str(raw_key)
		var raw_entry: Variant = sprites[raw_key]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var texture_path: String = str(entry.get("texture", ""))
		if texture_path.is_empty():
			continue
		if not ResourceLoader.exists(texture_path):
			push_warning("GridView: 贴图不存在，回退白盒 -> %s" % texture_path)
			continue
		var texture: Texture2D = ResourceLoader.load(texture_path) as Texture2D
		if texture == null:
			push_warning("GridView: 贴图加载失败，回退白盒 -> %s" % texture_path)
			continue
		var art_scale: Vector2 = Vector2.ONE
		var scale_value: Variant = entry.get("scale", [1.0, 1.0])
		if scale_value is Array and (scale_value as Array).size() >= 2:
			var scale_array: Array = scale_value as Array
			art_scale = Vector2(float(scale_array[0]), float(scale_array[1]))
		var art_span: Vector2i = Vector2i.ONE
		var span_value: Variant = entry.get("grid_span", [1, 1])
		if span_value is Array and (span_value as Array).size() >= 2:
			var span_array: Array = span_value as Array
			art_span = Vector2i(int(span_array[0]), int(span_array[1]))
		_art_entries[key] = {
			"texture": texture,
			"scale": art_scale,
			"anchor": str(entry.get("anchor", "bottom_center")),
			"span": art_span,
			"z_index": int(entry.get("z_index", 10)),
		}


## 清单里的调试切换键名（"F3"）转成键码。
func _action_to_key(action: String) -> Key:
	var action_name: String = action.strip_edges().to_upper()
	if action_name.begins_with("F") and action_name.length() >= 2:
		var index: int = int(action_name.substr(1)) - 1
		if index >= 0 and index < ART_DEBUG_KEYS.size():
			return ART_DEBUG_KEYS[index]
	return KEY_F3


## 这一格该用哪张贴图（没有对应贴图返回空串 → 白盒回退）。
func _cell_art_key(cell: Vector2i) -> String:
	if _grid == null:
		return ""
	match _grid.get_cell_type(cell):
		GridModel.CellType.FLOOR:
			return _floor_art_key(cell)
		GridModel.CellType.LADDER:
			return _ladder_art_key(cell)
		GridModel.CellType.WINDOW:
			if _art_broken_windows.has(cell):
				return ART_BROKEN_WINDOW_KEY
			return "porthole_window"
		GridModel.CellType.PARTITION:
			return "wall_partition"
		GridModel.CellType.HULL_WALL:
			return "hull_wall"
		GridModel.CellType.ATRIUM_OPEN:
			return "atrium_wall"
	return ""


## 地板格贴图：船底最下行渲染龙骨（hull_keel），顶层封边渲染屋顶（deck_roof），
## 其余是普通甲板。龙骨优先于封边（同格既是顶又是底时按龙骨算）。
func _floor_art_key(cell: Vector2i) -> String:
	var bounds: Dictionary = _art_column_bounds.get(cell.x, {})
	if bounds.is_empty():
		return "deck_floor"
	if cell.y == int(bounds["bottom"]):
		return ART_KEEL_KEY
	if cell.y == int(bounds["top"]):
		return ART_ROOF_KEY
	return "deck_floor"


## 梯子三段拼接：连续竖向梯子段的最上格用 ladder_top、中间格用 ladder_mid、
## 最下格用 ladder_bottom。孤立单格梯子按这段梯子的最上格处理。
func _ladder_art_key(cell: Vector2i) -> String:
	var has_above: bool = _is_ladder_cell(cell + Vector2i(0, -1))
	var has_below: bool = _is_ladder_cell(cell + Vector2i(0, 1))
	if has_above and has_below:
		return ART_LADDER_MID_KEY
	if has_below:
		return ART_LADDER_TOP_KEY
	if has_above:
		return ART_LADDER_BOTTOM_KEY
	return ART_LADDER_TOP_KEY


## 这一格是不是梯子格（越界按不是算）。
func _is_ladder_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	return _grid.get_cell_type(cell) == GridModel.CellType.LADDER


## 每列船体地板（甲板格）的最上行与最下行：列号 -> {"top": 行, "bottom": 行}。
func _compute_column_floor_bounds() -> Dictionary:
	var bounds: Dictionary = {}
	if _grid == null:
		return bounds
	for x: int in range(_grid.width):
		var top_row: int = _grid.height
		var bottom_row: int = -1
		for y: int in range(-_grid.top_extent, _grid.height):
			if _grid.get_cell_type(Vector2i(x, y)) != GridModel.CellType.FLOOR:
				continue
			top_row = mini(top_row, y)
			bottom_row = maxi(bottom_row, y)
		if bottom_row >= 0:
			bounds[x] = {"top": top_row, "bottom": bottom_row}
	return bounds


## 方块该用哪张贴图（没有对应贴图返回空串 → 白盒回退）。
## 带电方块按当前供电状态返回通电 / 断电两态贴图。
func _block_art_key(block_id: StringName) -> String:
	if ART_BLOCK_STATE_KEYS.has(block_id):
		var states: Dictionary = ART_BLOCK_STATE_KEYS[block_id]
		return str(states["off"]) if _power_tripped else str(states["on"])
	if not ART_BLOCK_KEYS.has(block_id):
		return ""
	return str(ART_BLOCK_KEYS[block_id])


## 新建一个贴图节点（清单缺条目返回 null）。
func _make_art_sprite(key: String) -> Sprite2D:
	if not _art_entries.has(key):
		return null
	var entry: Dictionary = _art_entries[key]
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = "Art_" + key
	sprite.texture = entry["texture"]
	sprite.centered = false
	sprite.scale = entry["scale"]
	sprite.z_index = int(entry["z_index"])
	return sprite


## 和纸浮世绘背景：Z = -20 铺满视口，替掉纯黑夜空底色。
func _setup_backdrop() -> void:
	if _art_layer == null:
		return
	if not ResourceLoader.exists(ART_BACKDROP_PATH):
		push_warning("GridView: 背景贴图不存在，回退纯黑底色 -> %s" % ART_BACKDROP_PATH)
		return
	var texture: Texture2D = ResourceLoader.load(ART_BACKDROP_PATH) as Texture2D
	if texture == null:
		push_warning("GridView: 背景贴图加载失败，回退纯黑底色 -> %s" % ART_BACKDROP_PATH)
		return
	_art_backdrop = Sprite2D.new()
	_art_backdrop.name = "BackdropUkiyoe"
	_art_backdrop.texture = texture
	_art_backdrop.centered = false
	_art_backdrop.z_index = ART_BACKDROP_Z
	# 背景不跟随 GridView 的视图缩放：始终铺满视口。
	_art_backdrop.top_level = true
	_art_layer.add_child(_art_backdrop)
	_update_backdrop_fit()
	_update_backdrop_visibility()


## 背景铺满视口：等比放大后居中裁切，窗口尺寸变化时自动跟随。
func _update_backdrop_fit() -> void:
	if _art_backdrop == null or _art_backdrop.texture == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var texture_size: Vector2 = _art_backdrop.texture.get_size()
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var factor: float = maxf(viewport_size.x / texture_size.x, viewport_size.y / texture_size.y)
	_art_backdrop.scale = Vector2(factor, factor)
	_art_backdrop.position = (viewport_size - texture_size * factor) * 0.5


## 和纸背景当前是否正在显示（贴图可用且不在白盒调试视图）。
func _backdrop_active() -> bool:
	return _art_backdrop != null and is_instance_valid(_art_backdrop) and not _art_whitebox


## 背景显隐跟随白盒调试视图。
func _update_backdrop_visibility() -> void:
	if _art_backdrop == null or not is_instance_valid(_art_backdrop):
		return
	_art_backdrop.visible = not _art_whitebox


## 按清单的 anchor 把贴图对齐到锚点（原始网格像素坐标）。
func _place_art_sprite(sprite: Sprite2D, key: String, pivot: Vector2) -> void:
	if sprite == null or not _art_entries.has(key):
		return
	var entry: Dictionary = _art_entries[key]
	var texture: Texture2D = entry["texture"]
	if sprite.texture != texture:
		sprite.texture = texture
	var art_scale: Vector2 = entry["scale"]
	sprite.centered = false
	sprite.scale = art_scale
	sprite.z_index = int(entry["z_index"])
	var art_size: Vector2 = texture.get_size() * art_scale
	var anchor: String = entry["anchor"]
	sprite.position = pivot - _anchor_offset(anchor, art_size)


## 锚点在贴图自身坐标系里的位置（底边中心 / 正中心 / ……）。
func _anchor_offset(anchor: String, art_size: Vector2) -> Vector2:
	match anchor:
		"center":
			return art_size * 0.5
		"top_center":
			return Vector2(art_size.x * 0.5, 0.0)
		"bottom_left":
			return Vector2(0.0, art_size.y)
		"top_left":
			return Vector2.ZERO
		"center_left":
			return Vector2(0.0, art_size.y * 0.5)
		"center_right":
			return Vector2(art_size.x, art_size.y * 0.5)
		_:
			return Vector2(art_size.x * 0.5, art_size.y)


## 锚点在目标矩形里的位置（底边中心 / 正中心 / ……）。
func _rect_anchor_point(anchor: String, rect: Rect2) -> Vector2:
	match anchor:
		"center":
			return rect.position + rect.size * 0.5
		"top_center":
			return Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y)
		"bottom_left":
			return Vector2(rect.position.x, rect.end.y)
		"top_left":
			return rect.position
		"center_left":
			return Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5)
		"center_right":
			return Vector2(rect.end.x, rect.position.y + rect.size.y * 0.5)
		_:
			return Vector2(rect.position.x + rect.size.x * 0.5, rect.end.y)


## 结构类格子的占位矩形：清单里的 grid_span 向上生长（贴底）。
func _cell_footprint(cell: Vector2i, span: Vector2i) -> Rect2:
	var cell_size: float = float(_grid.cell_size)
	return Rect2(
		Vector2(float(cell.x) * cell_size, float(cell.y - span.y + 1) * cell_size),
		Vector2(float(span.x) * cell_size, float(span.y) * cell_size)
	)


## 刷新格子的贴图与白盒显隐：有贴图就画 Sprite2D 并藏掉白盒色块与短标签。
func _refresh_cell_art(cell: Vector2i, index: int) -> void:
	if _art_layer == null or _grid == null:
		return
	var rect: ColorRect = _cell_rects[index]
	var label: Label = _cell_labels[index]
	var key: String = _cell_art_key(cell)
	var sprite: Sprite2D = _art_cell_sprites.get(cell, null) as Sprite2D
	if key != "" and _art_entries.has(key):
		if sprite == null or not is_instance_valid(sprite):
			sprite = _make_art_sprite(key)
			if sprite != null:
				_art_layer.add_child(sprite)
				_art_cell_sprites[cell] = sprite
		if sprite != null and is_instance_valid(sprite):
			_place_cell_sprite(sprite, key, cell)
	else:
		if sprite != null and is_instance_valid(sprite):
			_art_cell_sprites.erase(cell)
			sprite.queue_free()
			sprite = null
	var art_shown: bool = sprite != null and is_instance_valid(sprite) and not _art_whitebox
	if sprite != null and is_instance_valid(sprite):
		sprite.visible = art_shown
	_refresh_cabin_wall_art(cell, key == ART_ROOF_KEY)
	# 挑高开口的白盒底色其实是舱内背景（不是结构色块），必须保留，
	# 否则船舱会被"挖穿"；只有结构类格子才用贴图替换白盒色块。
	var is_backdrop: bool = _grid.get_cell_type(cell) == GridModel.CellType.ATRIUM_OPEN
	# 纯黑夜空格在和纸背景开启时让位给背景贴图，露出海浪。
	var is_sea: bool = rect.color.is_equal_approx(COLOR_VOID)
	var hidden_by_art: bool = art_shown and not is_backdrop
	var hidden_by_sea: bool = _backdrop_active() and is_sea
	rect.visible = not (hidden_by_art or hidden_by_sea)
	label.visible = not art_shown and _cell_tag(cell) != ""


## 只刷新一格的贴图（危机落地 / 结束时用）。
func _refresh_cell_art_at(cell: Vector2i) -> void:
	var index: int = _cell_positions.find(cell)
	if index < 0:
		return
	_refresh_cell_art(cell, index)


## 舱内上排背板：在顶层封边（deck_roof）背后铺障子内壁，避免露出白盒深蓝内框线或透出背景海浪。
func _refresh_cabin_wall_art(cell: Vector2i, is_roof_cell: bool) -> void:
	if _art_layer == null:
		return
	var need_wall: bool = is_roof_cell and _art_entries.has(ART_CABIN_WALL_KEY)
	var wall_sprite: Sprite2D = _art_cabin_sprites.get(cell, null) as Sprite2D
	if need_wall:
		if wall_sprite == null or not is_instance_valid(wall_sprite):
			wall_sprite = _make_art_sprite(ART_CABIN_WALL_KEY)
			if wall_sprite != null:
				wall_sprite.name = "Art_cabin_wall"
				_art_layer.add_child(wall_sprite)
				_art_cabin_sprites[cell] = wall_sprite
		if wall_sprite != null and is_instance_valid(wall_sprite):
			_place_cell_sprite(wall_sprite, ART_CABIN_WALL_KEY, cell)
			wall_sprite.z_index = ART_CABIN_WALL_Z
			wall_sprite.visible = not _art_whitebox
	elif wall_sprite != null and is_instance_valid(wall_sprite):
		_art_cabin_sprites.erase(cell)
		wall_sprite.queue_free()


## 把结构贴图按清单对齐到格子（底边中心贴甲板上表面）。
func _place_cell_sprite(sprite: Sprite2D, key: String, cell: Vector2i) -> void:
	var entry: Dictionary = _art_entries[key]
	var span: Vector2i = entry["span"]
	var anchor: String = entry["anchor"]
	var rect: Rect2 = _cell_footprint(cell, span)
	_place_art_sprite(sprite, key, _rect_anchor_point(anchor, rect))


## 高架平台贴图：有贴图就画并隐藏白盒踏板条；没有则回退白盒。
func _refresh_platform_art() -> void:
	if _art_layer == null or _grid == null:
		return
	var has_art: bool = _art_entries.has(ART_PLATFORM_KEY)
	var wanted: Dictionary = {}
	for cell: Vector2i in _grid.get_platform_cells():
		wanted[cell] = true
		var sprite: Sprite2D = _art_platform_sprites.get(cell, null) as Sprite2D
		if has_art:
			if sprite == null or not is_instance_valid(sprite):
				sprite = _make_art_sprite(ART_PLATFORM_KEY)
				if sprite != null:
					_art_layer.add_child(sprite)
					_art_platform_sprites[cell] = sprite
			if sprite != null and is_instance_valid(sprite):
				# 平台在游戏里是逐格放置的，占位一律按 1×1 格算。
				var entry: Dictionary = _art_entries[ART_PLATFORM_KEY]
				var anchor: String = entry["anchor"]
				_place_art_sprite(sprite, ART_PLATFORM_KEY, _rect_anchor_point(anchor, _cell_footprint(cell, Vector2i.ONE)))
		else:
			if sprite != null and is_instance_valid(sprite):
				_art_platform_sprites.erase(cell)
				sprite.queue_free()
				sprite = null
		var art_shown: bool = sprite != null and is_instance_valid(sprite) and not _art_whitebox
		if sprite != null and is_instance_valid(sprite):
			sprite.visible = art_shown
		if _platform_rects.has(cell):
			var bar: ColorRect = _platform_rects[cell]
			if is_instance_valid(bar):
				bar.visible = not art_shown
	for key: Variant in _art_platform_sprites.keys():
		if wanted.has(key):
			continue
		var stale: Sprite2D = _art_platform_sprites[key]
		_art_platform_sprites.erase(key)
		if is_instance_valid(stale):
			stale.queue_free()


## 刷新所有方块的贴图 / 白盒显隐：贴图键随供电状态切换（抽水泵通电 / 断电两态）。
func _refresh_block_art() -> void:
	if _art_layer == null or _grid == null:
		return
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key]
		if not is_instance_valid(visual):
			continue
		var art_key: String = _block_art_key(visual.block_id)
		var sprite: Sprite2D = _art_block_sprites.get(key, null) as Sprite2D
		var has_art: bool = art_key != "" and _art_entries.has(art_key)
		if has_art:
			if sprite == null or not is_instance_valid(sprite):
				sprite = _make_art_sprite(art_key)
				if sprite == null:
					has_art = false
				else:
					_art_layer.add_child(sprite)
					_art_block_sprites[key] = sprite
			if has_art:
				var occupant: GridModel.Occupant = _grid.get_occupant(int(key))
				if occupant != null:
					_place_block_sprite(sprite, art_key, occupant)
				sprite.visible = not _art_whitebox
		else:
			if sprite != null and is_instance_valid(sprite):
				_art_block_sprites.erase(key)
				sprite.queue_free()
				sprite = null
		_set_whitebox_visible(visual, not (has_art and not _art_whitebox))


## 方块贴图按占格矩形对齐（底边中心贴占格下沿）。
func _place_block_sprite(sprite: Sprite2D, key: String, occupant: GridModel.Occupant) -> void:
	var entry: Dictionary = _art_entries[key]
	var anchor: String = entry["anchor"]
	var cell_size: float = float(_grid.cell_size)
	var rect: Rect2 = Rect2(
		Vector2(float(occupant.origin.x) * cell_size, float(occupant.origin.y) * cell_size),
		Vector2(float(occupant.size.x) * cell_size, float(occupant.size.y) * cell_size)
	)
	_place_art_sprite(sprite, key, _rect_anchor_point(anchor, rect))


## 隐藏 / 显示某个视觉节点里的白盒部件（色块 + 短标签），节点本身保留。
func _set_whitebox_visible(visual: Node, visible: bool) -> void:
	if visual == null:
		return
	var rect: Variant = visual.get("_rect")
	if rect is CanvasItem:
		(rect as CanvasItem).visible = visible
	var label: Variant = visual.get("_label")
	if label is CanvasItem:
		(label as CanvasItem).visible = visible


## 找到场景里的主角节点（表现层只读它的位置与状态，不改任何行为）。
func _resolve_player() -> Player:
	if is_instance_valid(_art_player_ref):
		return _art_player_ref
	_art_player_ref = null
	var parent: Node = get_parent()
	if parent == null:
		return null
	for child: Node in parent.get_children():
		if child is Player:
			_art_player_ref = child as Player
			_art_player_body = _art_player_ref.get("_rect") as CanvasItem
			_art_player_tag = _art_player_ref.get("_label") as CanvasItem
			if not _art_player_ref.repair_held.is_connected(_on_player_repair_held):
				_art_player_ref.repair_held.connect(_on_player_repair_held)
			return _art_player_ref
	return null


## 危机落地：破洞漏水叠加破洞贴图（Z = 30），外缘舷窗切成破损贴图。
func _on_hazard_spawned(kind: StringName, cell: Vector2i) -> void:
	match kind:
		&"leak":
			_add_leak_overlay(cell)
		&"window_threat":
			_art_broken_windows[cell] = true
			_refresh_cell_art_at(cell)
	_hide_hazard_whitebox(cell)


## 危机结束：破洞贴图撤掉，破损舷窗复原。
func _on_hazard_resolved(kind: StringName, cell: Vector2i, _outcome: StringName) -> void:
	match kind:
		&"leak":
			_remove_leak_overlay(cell)
		&"window_threat":
			_art_broken_windows.erase(cell)
			_refresh_cell_art_at(cell)


## 破洞漏水的叠加贴图（Z = 30）：危机结束即撤掉。
func _add_leak_overlay(cell: Vector2i) -> void:
	if _art_layer == null or not _art_entries.has(ART_LEAK_HOLE_KEY):
		return
	var sprite: Sprite2D = _art_leak_sprites.get(cell, null) as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		sprite = _make_art_sprite(ART_LEAK_HOLE_KEY)
		if sprite == null:
			return
		_art_layer.add_child(sprite)
		_art_leak_sprites[cell] = sprite
	_place_cell_sprite(sprite, ART_LEAK_HOLE_KEY, cell)
	sprite.visible = not _art_whitebox


## 撤掉破洞漏水的叠加贴图。
func _remove_leak_overlay(cell: Vector2i) -> void:
	if not _art_leak_sprites.has(cell):
		return
	var sprite: Sprite2D = _art_leak_sprites[cell]
	_art_leak_sprites.erase(cell)
	if is_instance_valid(sprite):
		sprite.queue_free()


## 刷新全部破洞叠加贴图的显隐（F3 白盒切换用）。
func _refresh_leak_overlays() -> void:
	for key: Variant in _art_leak_sprites.keys():
		var sprite: Sprite2D = _art_leak_sprites[key]
		if is_instance_valid(sprite):
			sprite.visible = not _art_whitebox


## 危机自带的白盒色块 / 短标签在贴图到位后让位（修复进度条保留）。
func _hide_hazard_whitebox(cell: Vector2i) -> void:
	var has_art: bool = false
	if _art_broken_windows.has(cell):
		has_art = _art_entries.has(ART_BROKEN_WINDOW_KEY)
	elif _art_leak_sprites.has(cell):
		has_art = _art_entries.has(ART_LEAK_HOLE_KEY)
	if not has_art:
		return
	var hazard: Node = _find_hazard_at(cell)
	if hazard == null:
		return
	_set_whitebox_visible(hazard, false)


## 场景里的危机系统（表现层只读它的活跃危机列表）。
func _resolve_hazard_manager() -> HazardManager:
	if is_instance_valid(_art_hazard_manager):
		return _art_hazard_manager
	_art_hazard_manager = null
	var parent: Node = get_parent()
	if parent == null:
		return null
	for child: Node in parent.get_children():
		if child is HazardManager:
			_art_hazard_manager = child as HazardManager
			return _art_hazard_manager
	return null


## 找到该格上活跃的危机节点（只读，不改危机数据）。
func _find_hazard_at(cell: Vector2i) -> Node:
	var manager: HazardManager = _resolve_hazard_manager()
	if manager == null:
		return null
	for item: Interactable in manager.get_active_hazards():
		if is_instance_valid(item) and item.get_cell() == cell:
			return item
	return null


## 主角立绘：跟随位置并按状态切换姿势（待机 / 奔跑 / 挥槌 / 惊慌 / 舀水）。
func _update_player_art() -> void:
	if _art_layer == null or _grid == null:
		return
	var player: Player = _resolve_player()
	if player == null:
		return
	if _art_player_sprite == null or not is_instance_valid(_art_player_sprite):
		_art_player_sprite = _make_art_sprite(ART_PLAYER_IDLE)
		if _art_player_sprite == null:
			return
		_art_layer.add_child(_art_player_sprite)
		_art_player_last_pos = player.position
	var key: String = _player_pose_key(player)
	if not _art_entries.has(key):
		key = ART_PLAYER_IDLE
	var art_available: bool = _art_entries.has(key)
	if key != _art_player_pose:
		_art_player_pose = key
	# 立绘按清单的底边中心贴到主角脚下（原始网格像素，与甲板格子同尺度）。
	var body: Vector2 = Vector2(
		float(_grid.cell_size) * Player.BODY_RATIO.x,
		float(_grid.cell_size) * Player.BODY_RATIO.y
	)
	var pivot: Vector2 = player.position + Vector2(body.x * 0.5, body.y)
	if art_available:
		_place_art_sprite(_art_player_sprite, key, pivot)
	var art_shown: bool = art_available and not _art_whitebox
	_art_player_sprite.visible = art_shown
	# 向左移动时水平翻转立绘（锚点不变，只镜像贴图本身）。
	_art_player_sprite.flip_h = _art_player_facing_left
	if _art_player_body != null:
		_art_player_body.visible = not art_shown
	if _art_player_tag != null:
		_art_player_tag.visible = not art_shown


## 主角当前该用哪张立绘：舀水 > 停电惊慌 > 挥槌 > 奔跑 > 待机。
func _player_pose_key(player: Player) -> String:
	if player.is_bailing():
		return ART_PLAYER_BAIL
	if _power_tripped:
		return ART_PLAYER_PANIC
	if Time.get_ticks_msec() < _art_player_repair_until:
		return ART_PLAYER_HAMMER
	var delta_x: float = player.position.x - _art_player_last_pos.x
	if absf(delta_x) > 0.01:
		_art_player_facing_left = delta_x < 0.0
	var moved: bool = player.position.distance_to(_art_player_last_pos) > 0.5
	_art_player_last_pos = player.position
	if moved:
		return ART_PLAYER_RUN
	return ART_PLAYER_IDLE


## 主角按住 E 修东西时切挥槌姿势。
func _on_player_repair_held(_delta: float) -> void:
	_art_player_repair_until = Time.get_ticks_msec() + ART_POSE_GRACE_MS


## F3 调试切换：一键在"贴图视图 / 全白盒视图"之间来回切。
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode != _art_debug_key:
		return
	set_art_whitebox_mode(not _art_whitebox)


## 切换白盒调试视图：true = 全部退回白盒色块 + 短标签。
func set_art_whitebox_mode(whitebox: bool) -> void:
	if _art_whitebox == whitebox:
		return
	_art_whitebox = whitebox
	refresh_cells()
	_refresh_block_art()
	_refresh_leak_overlays()
	_update_backdrop_visibility()
	_update_player_art()


## 当前是否处于强制白盒调试视图（自检与调试用）。
func is_art_whitebox_mode() -> bool:
	return _art_whitebox


## 清单是否允许缺图回退白盒（自检与调试用）。
func is_art_fallback_enabled() -> bool:
	return _art_fallback_to_whitebox


## 当前画出来的贴图数量（自检与调试用）。
func get_art_sprite_count() -> int:
	var total: int = 0
	for key: Variant in _art_cell_sprites.keys():
		if is_instance_valid(_art_cell_sprites[key]):
			total += 1
	for key: Variant in _art_platform_sprites.keys():
		if is_instance_valid(_art_platform_sprites[key]):
			total += 1
	for key: Variant in _art_block_sprites.keys():
		if is_instance_valid(_art_block_sprites[key]):
			total += 1
	for key: Variant in _art_leak_sprites.keys():
		if is_instance_valid(_art_leak_sprites[key]):
			total += 1
	if _art_player_sprite != null and is_instance_valid(_art_player_sprite):
		total += 1
	return total


## 某一格是否已经用上贴图（自检与调试用）。
func has_cell_art(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _art_cell_sprites.get(cell, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite)


## 某个方块是否已经用上贴图（自检与调试用）。
func has_block_art(occupant_id: int) -> bool:
	var sprite: Sprite2D = _art_block_sprites.get(occupant_id, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite)


## 和纸背景是否已启用（自检与调试用）。
func is_backdrop_enabled() -> bool:
	return _art_backdrop != null and is_instance_valid(_art_backdrop)


## 某一格当前用的贴图键（自检与调试用；空串 = 白盒回退）。
func get_cell_art_key(cell: Vector2i) -> String:
	return _cell_art_key(cell)


## 某个方块当前用的贴图键（自检与调试用；空串 = 白盒回退）。
func get_block_art_key(block_id: StringName) -> String:
	return _block_art_key(block_id)


## 某一格是否正在叠加破洞贴图（自检与调试用）。
func has_leak_art(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _art_leak_sprites.get(cell, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite)


## 某一扇舷窗是否处于破损态（自检与调试用）。
func is_cell_broken_window(cell: Vector2i) -> bool:
	return _art_broken_windows.has(cell)


## 主角立绘当前用的贴图键（自检与调试用）。
func get_player_art_key() -> String:
	return _art_player_pose


## 主角是否朝左（立绘需要水平翻转，自检与调试用）。
func is_player_facing_left() -> bool:
	return _art_player_facing_left
